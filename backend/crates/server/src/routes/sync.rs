use axum::extract::{Query, State};
use axum::Json;
use chrono::{DateTime, Utc};
use cloud_core::sync::{
    OpApplyStatus, OutboxOp, SyncEventDto, SyncOpResult, SyncPullResponse, SyncPushRequest,
    SyncPushResponse,
};
use cloud_core::SERVER_OP_SCHEMA_VERSION;
use serde::Deserialize;
use serde_json::{json, Value};
use sqlx::{Acquire, FromRow, Postgres, Transaction};
use uuid::Uuid;

use crate::auth::AuthUser;
use crate::calendar_engine::{extract_plain_text_from_doc, parse_note_date};
use crate::error::{AppError, AppResult};
use crate::routes::nodes::validate_move_target;
use crate::routes::notes::compute_has_date_column;
use crate::state::AppState;
use crate::sync_log::{SYNC_SEQ_ADVISORY_KEY, TREE_MOVE_ADVISORY_KEY};

const MAX_SYNC_PUSH_BATCH: usize = 500;
const SYNC_TX_CHUNK_SIZE: usize = 100;

#[derive(Debug, Deserialize)]
pub struct SyncPullQuery {
    #[serde(default)]
    pub since: i64,
    #[serde(default = "default_limit")]
    pub limit: i64,
}

fn default_limit() -> i64 {
    500
}

#[derive(Debug, FromRow)]
struct SyncEventRow {
    seq: i64,
    entity_type: String,
    entity_id: Uuid,
    action: String,
    schema_version: i32,
    payload: Value,
    device_id: Option<Uuid>,
    created_at: DateTime<Utc>,
}

/// Pull incremental paginado sobre `sync_events` (commit-ordered via advisory lock).
pub async fn pull_events(
    State(state): State<AppState>,
    _auth: AuthUser,
    Query(q): Query<SyncPullQuery>,
) -> AppResult<Json<SyncPullResponse>> {
    let limit = q.limit.clamp(1, 500);
    let fetch_limit = limit + 1;

    let mut rows = sqlx::query_as::<_, SyncEventRow>(
        r#"
        SELECT seq, entity_type, entity_id, action, schema_version, payload, device_id, created_at
        FROM sync_events
        WHERE seq > $1
        ORDER BY seq ASC
        LIMIT $2
        "#,
    )
    .bind(q.since)
    .bind(fetch_limit)
    .fetch_all(&state.pool)
    .await?;

    let has_more = rows.len() as i64 > limit;
    if has_more {
        rows.truncate(limit as usize);
    }

    let next_seq = rows.last().map(|r| r.seq).unwrap_or(q.since);
    let events = rows
        .into_iter()
        .map(|r| SyncEventDto {
            seq: r.seq,
            entity_type: r.entity_type,
            entity_id: r.entity_id,
            action: r.action,
            schema_version: r.schema_version,
            payload: r.payload,
            device_id: r.device_id,
            created_at: r.created_at,
        })
        .collect();

    Ok(Json(SyncPullResponse {
        events,
        next_seq,
        has_more,
        server_op_schema_version: SERVER_OP_SCHEMA_VERSION,
    }))
}

/// Push em lote com chunking transacional (até 100 ops por WAL fsync):
/// - Limite de 500 ops/request
/// - Idempotência atômica dentro da tx via `INSERT INTO applied_ops ... ON CONFLICT DO NOTHING`
///   (zero falsos positivos em `sync_quarantine` sob retries concorrentes!)
/// - `SAVEPOINT` por operação isolando falhas inesperadas para `sync_quarantine`
/// - Preserva ordem global de locks (`TREE_MOVE_ADVISORY_KEY -> SYNC_SEQ_ADVISORY_KEY`)
pub async fn push_ops(
    State(state): State<AppState>,
    auth: AuthUser,
    Json(req): Json<SyncPushRequest>,
) -> AppResult<Json<SyncPushResponse>> {
    if req.ops.len() > MAX_SYNC_PUSH_BATCH {
        return Err(AppError::BadRequest(format!(
            "Lote excede o máximo permitido de {MAX_SYNC_PUSH_BATCH} operações por requisição"
        )));
    }

    let mut results = Vec::with_capacity(req.ops.len());
    for chunk in req.ops.chunks(SYNC_TX_CHUNK_SIZE) {
        let mut chunk_results = apply_chunk(&state, auth.device_id, chunk).await?;
        results.append(&mut chunk_results);
    }

    Ok(Json(SyncPushResponse {
        results,
        server_op_schema_version: SERVER_OP_SCHEMA_VERSION,
    }))
}

fn upcast_op(op: &OutboxOp) -> Result<Value, String> {
    if op.schema_version > SERVER_OP_SCHEMA_VERSION {
        return Err(format!(
            "Operação com schema_version={} superior ao servidor ({})",
            op.schema_version, SERVER_OP_SCHEMA_VERSION
        ));
    }
    if op.schema_version < 1 {
        return Err(format!("schema_version inválido: {}", op.schema_version));
    }
    Ok(op.payload.clone())
}

async fn apply_chunk(
    state: &AppState,
    device_id: Uuid,
    chunk: &[OutboxOp],
) -> AppResult<Vec<SyncOpResult>> {
    let mut tx = state.pool.begin().await?;

    let needs_tree_lock = chunk.iter().any(|op| {
        op.entity_type == "node"
            && op.action == "upsert"
            && op.payload.as_object().is_some_and(|m| m.contains_key("parent_id"))
    });

    if needs_tree_lock {
        sqlx::query("SELECT pg_advisory_xact_lock($1)")
            .bind(TREE_MOVE_ADVISORY_KEY)
            .execute(&mut *tx)
            .await?;
    }

    // Adquire lock global de `sync_events` UMA única vez para todo o chunk de até 100 ops
    sqlx::query("SELECT pg_advisory_xact_lock($1)")
        .bind(SYNC_SEQ_ADVISORY_KEY)
        .execute(&mut *tx)
        .await?;

    let mut results = Vec::with_capacity(chunk.len());
    let mut quarantined: Vec<(OutboxOp, String)> = Vec::new();

    for op in chunk {
        let payload = match upcast_op(op) {
            Ok(p) => p,
            Err(reason) => {
                quarantined.push((op.clone(), reason.clone()));
                results.push(SyncOpResult {
                    op_id: op.op_id,
                    status: OpApplyStatus::Quarantined,
                    server_seq: None,
                    server_version: None,
                    message: Some(reason),
                });
                continue;
            }
        };

        let mut sp = tx.begin().await?;

        // Idempotência atômica dentro da transação (elimina race condition sob retries concorrentes)
        let claimed: Option<Uuid> = sqlx::query_scalar(
            r#"
            INSERT INTO applied_ops (op_id, device_id, status)
            VALUES ($1, $2, 'pending')
            ON CONFLICT (op_id) DO NOTHING
            RETURNING op_id
            "#,
        )
        .bind(op.op_id)
        .bind(device_id)
        .fetch_optional(&mut *sp)
        .await?;

        if claimed.is_none() {
            sp.rollback().await?;
            let existing_seq: Option<i64> = sqlx::query_scalar(
                "SELECT server_seq FROM applied_ops WHERE op_id = $1",
            )
            .bind(op.op_id)
            .fetch_optional(&mut *tx)
            .await?
            .flatten();

            results.push(SyncOpResult {
                op_id: op.op_id,
                status: OpApplyStatus::Duplicate,
                server_seq: existing_seq,
                server_version: None,
                message: Some("Operação já aplicada anteriormente".to_string()),
            });
            continue;
        }

        match execute_entity_op(&mut sp, device_id, op, &payload).await {
            Ok(OpOutcome::Applied {
                server_version,
                event_action,
                event_payload,
            }) => {
                // Já estamos sob SYNC_SEQ_ADVISORY_KEY neste chunk: INSERT direto sem 2º lock
                let seq: i64 = sqlx::query_scalar(
                    r#"
                    INSERT INTO sync_events (entity_type, entity_id, action, schema_version, payload, device_id)
                    VALUES ($1, $2, $3, $4, $5, $6)
                    RETURNING seq
                    "#,
                )
                .bind(&op.entity_type)
                .bind(op.entity_id)
                .bind(event_action)
                .bind(SERVER_OP_SCHEMA_VERSION)
                .bind(event_payload)
                .bind(Some(device_id))
                .fetch_one(&mut *sp)
                .await?;

                sqlx::query(
                    "UPDATE applied_ops SET server_seq = $2, status = 'applied' WHERE op_id = $1",
                )
                .bind(op.op_id)
                .bind(seq)
                .execute(&mut *sp)
                .await?;

                sp.commit().await?;
                results.push(SyncOpResult {
                    op_id: op.op_id,
                    status: OpApplyStatus::Applied,
                    server_seq: Some(seq),
                    server_version: Some(server_version),
                    message: None,
                });
            }
            Ok(OpOutcome::Conflict {
                current_version,
                message,
            }) => {
                sp.rollback().await?;
                results.push(SyncOpResult {
                    op_id: op.op_id,
                    status: OpApplyStatus::Conflict,
                    server_seq: None,
                    server_version: Some(current_version),
                    message: Some(message),
                });
            }
            Err(reason) => {
                sp.rollback().await?;
                quarantined.push((op.clone(), reason.clone()));
                results.push(SyncOpResult {
                    op_id: op.op_id,
                    status: OpApplyStatus::Quarantined,
                    server_seq: None,
                    server_version: None,
                    message: Some(reason),
                });
            }
        }
    }

    tx.commit().await?;

    // Persiste eventuais quarentenas fora da tx principal (idempotente por UNIQUE op_id)
    for (op, reason) in quarantined {
        let raw = serde_json::to_value(&op).unwrap_or_else(|_| json!({}));
        let _ = sqlx::query(
            r#"
            INSERT INTO sync_quarantine (id, op_id, device_id, entity_type, entity_id, schema_version, raw_op, error_reason)
            VALUES ($1, $2, $3, $4, $5, $6, $7, $8)
            ON CONFLICT (op_id) DO NOTHING
            "#,
        )
        .bind(Uuid::now_v7())
        .bind(op.op_id)
        .bind(device_id)
        .bind(&op.entity_type)
        .bind(op.entity_id)
        .bind(op.schema_version)
        .bind(raw)
        .bind(&reason)
        .execute(&state.pool)
        .await;
    }

    Ok(results)
}

enum OpOutcome {
    Applied {
        server_version: i64,
        event_action: &'static str,
        event_payload: Value,
    },
    Conflict {
        current_version: i64,
        message: String,
    },
}

async fn execute_entity_op(
    tx: &mut Transaction<'_, Postgres>,
    _device_id: Uuid,
    op: &OutboxOp,
    payload: &Value,
) -> Result<OpOutcome, String> {
    let map = payload.as_object();

    match (op.entity_type.as_str(), op.action.as_str()) {
        ("node", "upsert" | "patch_props") => {
            let current: Option<(i64, Option<Uuid>)> = sqlx::query_as(
                "SELECT version, parent_id FROM nodes WHERE id = $1 FOR UPDATE",
            )
            .bind(op.entity_id)
            .fetch_optional(&mut **tx)
            .await
            .map_err(|e| e.to_string())?;

            if let (Some((curr_ver, _)), Some(base)) = (current, op.base_version) {
                if curr_ver != base {
                    return Ok(OpOutcome::Conflict {
                        current_version: curr_ver,
                        message: format!("Conflito de versão em node: base={base}, atual={curr_ver}"),
                    });
                }
            }

            let has_parent_key = map.is_some_and(|m| m.contains_key("parent_id"));
            let explicit_parent: Option<Uuid> = payload
                .get("parent_id")
                .and_then(Value::as_str)
                .and_then(|s| Uuid::parse_str(s).ok());

            if has_parent_key {
                if let Some(new_pid) = explicit_parent {
                    validate_move_target(tx, op.entity_id, new_pid)
                        .await
                        .map_err(|e| e.to_string())?;
                }
            }

            let name_opt = payload.get("name").and_then(Value::as_str).map(str::trim);
            let kind = payload
                .get("kind")
                .and_then(Value::as_str)
                .unwrap_or("folder");
            let is_pinned_opt = payload.get("is_pinned").and_then(Value::as_bool);
            let folder_style_opt = payload.get("folder_style").cloned();
            let custom_props_opt = payload.get("custom_props").cloned();

            if let Some(ref props) = custom_props_opt {
                if !props.is_object() {
                    return Err("custom_props deve ser um objeto JSON".to_string());
                }
            }

            let ver: i64 = if current.is_some() {
                sqlx::query_scalar(
                    r#"
                    UPDATE nodes
                    SET name = COALESCE($2, name),
                        parent_id = CASE WHEN $3::bool THEN $4 ELSE parent_id END,
                        is_pinned = COALESCE($5, is_pinned),
                        folder_style = COALESCE($6, folder_style),
                        custom_props = CASE
                            WHEN $7::jsonb IS NOT NULL THEN jsonb_strip_nulls(custom_props || $7::jsonb)
                            ELSE custom_props
                        END,
                        version = version + 1,
                        updated_at = now(),
                        deleted_at = NULL,
                        deleted_by_ancestor_id = NULL
                    WHERE id = $1
                    RETURNING version
                    "#,
                )
                .bind(op.entity_id)
                .bind(name_opt)
                .bind(has_parent_key)
                .bind(explicit_parent)
                .bind(is_pinned_opt)
                .bind(&folder_style_opt)
                .bind(&custom_props_opt)
                .fetch_one(&mut **tx)
                .await
                .map_err(|e| e.to_string())?
            } else {
                let insert_name = name_opt
                    .filter(|s| !s.is_empty())
                    .ok_or_else(|| "Campo obrigatório 'name' ausente em node.upsert".to_string())?;
                sqlx::query_scalar(
                    r#"
                    INSERT INTO nodes (id, parent_id, kind, name, is_pinned, folder_style, custom_props)
                    VALUES ($1, $2, $3, $4, $5, $6, $7)
                    RETURNING version
                    "#,
                )
                .bind(op.entity_id)
                .bind(explicit_parent)
                .bind(kind)
                .bind(insert_name)
                .bind(is_pinned_opt.unwrap_or(false))
                .bind(folder_style_opt.unwrap_or_else(|| json!({})))
                .bind(custom_props_opt.unwrap_or_else(|| json!({})))
                .fetch_one(&mut **tx)
                .await
                .map_err(|e| e.to_string())?
            };

            let mut ev = payload.clone();
            if let Some(obj) = ev.as_object_mut() {
                obj.insert("id".to_string(), json!(op.entity_id));
                obj.insert("version".to_string(), json!(ver));
            }
            Ok(OpOutcome::Applied {
                server_version: ver,
                event_action: "upsert",
                event_payload: ev,
            })
        }
        ("node", "delete" | "delete_subtree") => {
            let now = Utc::now();
            let ver: Option<i64> = sqlx::query_scalar(
                r#"
                UPDATE nodes
                SET deleted_at = $2, deleted_by_ancestor_id = NULL, version = version + 1, updated_at = $2
                WHERE id = $1
                RETURNING version
                "#,
            )
            .bind(op.entity_id)
            .bind(now)
            .fetch_optional(&mut **tx)
            .await
            .map_err(|e| e.to_string())?;

            let _ = sqlx::query(
                r#"
                WITH RECURSIVE sub(id) AS (
                    SELECT id FROM nodes WHERE parent_id = $1 AND deleted_at IS NULL
                    UNION ALL
                    SELECT n.id FROM nodes n JOIN sub s ON n.parent_id = s.id WHERE n.deleted_at IS NULL
                )
                UPDATE nodes
                SET deleted_at = $2, deleted_by_ancestor_id = $1, version = version + 1, updated_at = $2
                WHERE id IN (SELECT id FROM sub)
                "#,
            )
            .bind(op.entity_id)
            .bind(now)
            .execute(&mut **tx)
            .await
            .map_err(|e| e.to_string())?;

            Ok(OpOutcome::Applied {
                server_version: ver.unwrap_or(1),
                event_action: "delete_subtree",
                event_payload: json!({ "id": op.entity_id, "deleted_at": now }),
            })
        }
        ("media_entry", "upsert") => {
            let current_ver: Option<i64> =
                sqlx::query_scalar("SELECT version FROM media_entries WHERE id = $1 FOR UPDATE")
                    .bind(op.entity_id)
                    .fetch_optional(&mut **tx)
                    .await
                    .map_err(|e| e.to_string())?;

            if let (Some(curr), Some(base)) = (current_ver, op.base_version) {
                if curr != base {
                    return Ok(OpOutcome::Conflict {
                        current_version: curr,
                        message: format!("Conflito de versão em media_entry: base={base}, atual={curr}"),
                    });
                }
            }

            let title_opt = payload.get("title").and_then(Value::as_str);
            let kind_opt = payload.get("kind").and_then(Value::as_str);
            let user_status_opt = payload.get("user_status").and_then(Value::as_str);
            let current_season_opt = payload
                .get("current_season")
                .and_then(Value::as_i64)
                .map(|v| v as i32);
            let current_progress_opt = payload
                .get("current_progress")
                .and_then(Value::as_i64)
                .map(|v| v as i32);
            let current_volume_opt = payload
                .get("current_volume")
                .and_then(Value::as_i64)
                .map(|v| v as i32);
            let current_page_opt = payload
                .get("current_page")
                .and_then(Value::as_i64)
                .map(|v| v as i32);
            let total_pages_opt = payload
                .get("total_pages")
                .and_then(Value::as_i64)
                .map(|v| v as i32);
            let progress_unit_opt = payload.get("progress_unit").and_then(Value::as_str);
            let rating_opt = payload.get("rating").and_then(Value::as_f64).map(|r| r as f32);
            let is_pinned_opt = payload.get("is_pinned").and_then(Value::as_bool);
            let notify_releases_opt = payload.get("notify_releases").and_then(Value::as_bool);
            let spine_style_opt = payload.get("spine_style").cloned();
            let shelf_order_opt = payload
                .get("shelf_order")
                .and_then(Value::as_i64)
                .map(|v| v as i32);

            // UPDATE parcial seguro: nunca sobrescreve título/campos omitidos por defaults!
            let ver: i64 = if current_ver.is_some() {
                sqlx::query_scalar(
                    r#"
                    UPDATE media_entries
                    SET title = COALESCE($2, title),
                        user_status = COALESCE($3, user_status),
                        current_season = COALESCE($4, current_season),
                        current_progress = COALESCE($5, current_progress),
                        current_volume = COALESCE($6, current_volume),
                        current_page = COALESCE($7, current_page),
                        total_pages = COALESCE($8, total_pages),
                        progress_unit = COALESCE($9, progress_unit),
                        rating = COALESCE($10, rating),
                        is_pinned = COALESCE($11, is_pinned),
                        notify_releases = COALESCE($12, notify_releases),
                        spine_style = COALESCE($13, spine_style),
                        shelf_order = COALESCE($14, shelf_order),
                        version = version + 1,
                        updated_at = now(),
                        deleted_at = NULL
                    WHERE id = $1
                    RETURNING version
                    "#,
                )
                .bind(op.entity_id)
                .bind(title_opt)
                .bind(user_status_opt)
                .bind(current_season_opt)
                .bind(current_progress_opt)
                .bind(current_volume_opt)
                .bind(current_page_opt)
                .bind(total_pages_opt)
                .bind(progress_unit_opt)
                .bind(rating_opt)
                .bind(is_pinned_opt)
                .bind(notify_releases_opt)
                .bind(&spine_style_opt)
                .bind(shelf_order_opt)
                .fetch_one(&mut **tx)
                .await
                .map_err(|e| e.to_string())?
            } else {
                sqlx::query_scalar(
                    r#"
                    INSERT INTO media_entries (
                        id, kind, title, user_status, current_season, current_progress,
                        current_volume, current_page, total_pages, progress_unit,
                        rating, is_pinned, notify_releases, spine_style, shelf_order
                    )
                    VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $14, $15)
                    RETURNING version
                    "#,
                )
                .bind(op.entity_id)
                .bind(kind_opt.unwrap_or("anime"))
                .bind(title_opt.unwrap_or("Sem título"))
                .bind(user_status_opt.unwrap_or("watching"))
                .bind(current_season_opt.unwrap_or(1))
                .bind(current_progress_opt.unwrap_or(0))
                .bind(current_volume_opt.unwrap_or(1))
                .bind(current_page_opt.unwrap_or(0))
                .bind(total_pages_opt)
                .bind(progress_unit_opt.unwrap_or("ep"))
                .bind(rating_opt)
                .bind(is_pinned_opt.unwrap_or(false))
                .bind(notify_releases_opt.unwrap_or(false))
                .bind(spine_style_opt.unwrap_or_else(|| json!({})))
                .bind(shelf_order_opt)
                .fetch_one(&mut **tx)
                .await
                .map_err(|e| e.to_string())?
            };

            let mut ev = payload.clone();
            if let Some(obj) = ev.as_object_mut() {
                obj.insert("id".to_string(), json!(op.entity_id));
                obj.insert("version".to_string(), json!(ver));
            }
            Ok(OpOutcome::Applied {
                server_version: ver,
                event_action: "upsert",
                event_payload: ev,
            })
        }
        ("media_entry", "delete") => {
            let ver: Option<i64> = sqlx::query_scalar(
                "UPDATE media_entries SET deleted_at = now(), version = version + 1, updated_at = now() WHERE id = $1 RETURNING version",
            )
            .bind(op.entity_id)
            .fetch_optional(&mut **tx)
            .await
            .map_err(|e| e.to_string())?;
            Ok(OpOutcome::Applied {
                server_version: ver.unwrap_or(1),
                event_action: "delete",
                event_payload: json!({ "id": op.entity_id, "deleted": true }),
            })
        }
        ("media_episode", "mark_watched" | "upsert") => {
            let watched = payload
                .get("watched")
                .and_then(Value::as_bool)
                .unwrap_or(true);
            let ver: Option<i64> = sqlx::query_scalar(
                r#"
                UPDATE media_episodes
                SET watched = $2,
                    watched_at = CASE WHEN $2 THEN now() ELSE NULL END,
                    version = version + 1
                WHERE id = $1
                RETURNING version
                "#,
            )
            .bind(op.entity_id)
            .bind(watched)
            .fetch_optional(&mut **tx)
            .await
            .map_err(|e| e.to_string())?;
            Ok(OpOutcome::Applied {
                server_version: ver.unwrap_or(1),
                event_action: "upsert",
                event_payload: json!({ "id": op.entity_id, "watched": watched }),
            })
        }
        ("note", "upsert") => {
            let title_opt = payload.get("title").and_then(Value::as_str);
            let kind = payload.get("kind").and_then(Value::as_str).unwrap_or("notion");
            let icon_opt = payload.get("icon").and_then(Value::as_str);
            let color_opt = payload.get("color").and_then(Value::as_str);
            let is_pinned_opt = payload.get("is_pinned").and_then(Value::as_bool);
            let parent_note_id = payload
                .get("parent_note_id")
                .and_then(Value::as_str)
                .and_then(|s| Uuid::parse_str(s).ok());
            let has_folder_key = map.is_some_and(|m| m.contains_key("folder_id"));
            let folder_id = payload
                .get("folder_id")
                .and_then(Value::as_str)
                .and_then(|s| Uuid::parse_str(s).ok());
            let database_id = payload
                .get("database_id")
                .and_then(Value::as_str)
                .and_then(|s| Uuid::parse_str(s).ok());
            let doc_json_opt = payload.get("doc_json").cloned();
            let plain_opt = doc_json_opt.as_ref().map(extract_plain_text_from_doc);
            let custom_props_opt = payload.get("custom_props").cloned();
            let event_type_opt = payload.get("event_type").and_then(Value::as_str);
            let has_ev_date = map.is_some_and(|m| m.contains_key("event_date_raw"));
            let event_date_raw = payload.get("event_date_raw").and_then(Value::as_str);
            let parsed_date = event_date_raw.and_then(parse_note_date);
            let event_fields_opt = payload.get("event_fields").cloned();
            let linked_media_id = payload
                .get("linked_media_entry_id")
                .and_then(Value::as_str)
                .and_then(|s| Uuid::parse_str(s).ok());
            let has_rec = map.is_some_and(|m| m.contains_key("recurrence"));
            let recurrence_opt = payload.get("recurrence").filter(|v| !v.is_null()).cloned();
            let is_completed_opt = payload.get("is_completed").and_then(Value::as_bool);

            let ver: i64 = sqlx::query_scalar(
                r#"
                INSERT INTO notes (
                    id, parent_note_id, folder_id, database_id, kind, title, icon, color,
                    plain_text, doc_json, custom_props,
                    event_type, event_date_raw, event_start_date, event_end_date, event_start_min, event_end_min,
                    event_fields, linked_media_entry_id, recurrence, is_completed, is_pinned
                )
                VALUES (
                    $1, $2, $3, $4, $5, $6, $7, $8,
                    COALESCE($9, ''), $10, COALESCE($11, '{}'::jsonb),
                    $12, $13, $14, $15, $16, $17,
                    COALESCE($18, '{}'::jsonb), $19, $20, COALESCE($21, FALSE), COALESCE($22, FALSE)
                )
                ON CONFLICT (id) DO UPDATE SET
                    title = COALESCE($23, notes.title),
                    folder_id = CASE WHEN $24::bool THEN $3 ELSE notes.folder_id END,
                    database_id = COALESCE($4, notes.database_id),
                    icon = COALESCE($7, notes.icon),
                    color = COALESCE($8, notes.color),
                    plain_text = COALESCE($9, notes.plain_text),
                    doc_json = COALESCE($10, notes.doc_json),
                    custom_props = CASE
                        WHEN $11::jsonb IS NOT NULL THEN jsonb_strip_nulls(notes.custom_props || $11::jsonb)
                        ELSE notes.custom_props
                    END,
                    event_type = COALESCE($12, notes.event_type),
                    event_date_raw = CASE WHEN $25::bool THEN $13 ELSE notes.event_date_raw END,
                    event_start_date = CASE WHEN $25::bool THEN $14 ELSE notes.event_start_date END,
                    event_end_date = CASE WHEN $25::bool THEN $15 ELSE notes.event_end_date END,
                    event_start_min = CASE WHEN $25::bool THEN $16 ELSE notes.event_start_min END,
                    event_end_min = CASE WHEN $25::bool THEN $17 ELSE notes.event_end_min END,
                    event_fields = CASE
                        WHEN $18::jsonb IS NOT NULL THEN jsonb_strip_nulls(notes.event_fields || $18::jsonb)
                        ELSE notes.event_fields
                    END,
                    linked_media_entry_id = COALESCE($19, notes.linked_media_entry_id),
                    recurrence = CASE WHEN $26::bool THEN $20 ELSE notes.recurrence END,
                    is_completed = COALESCE($21, notes.is_completed),
                    is_pinned = COALESCE($22, notes.is_pinned),
                    version = notes.version + 1,
                    updated_at = now(),
                    deleted_at = NULL
                RETURNING version
                "#,
            )
            .bind(op.entity_id)
            .bind(parent_note_id)
            .bind(folder_id)
            .bind(database_id)
            .bind(kind)
            .bind(title_opt.unwrap_or(""))
            .bind(icon_opt)
            .bind(color_opt)
            .bind(plain_opt.as_deref())
            .bind(&doc_json_opt)
            .bind(&custom_props_opt)
            .bind(event_type_opt)
            .bind(event_date_raw)
            .bind(parsed_date.as_ref().map(|p| p.d))
            .bind(parsed_date.as_ref().and_then(|p| p.df))
            .bind(parsed_date.as_ref().and_then(|p| p.h))
            .bind(parsed_date.as_ref().and_then(|p| p.hf))
            .bind(&event_fields_opt)
            .bind(linked_media_id)
            .bind(&recurrence_opt)
            .bind(is_completed_opt)
            .bind(is_pinned_opt)
            .bind(title_opt)
            .bind(has_folder_key)
            .bind(has_ev_date)
            .bind(has_rec)
            .fetch_one(&mut **tx)
            .await
            .map_err(|e| e.to_string())?;

            Ok(OpOutcome::Applied {
                server_version: ver,
                event_action: "upsert",
                event_payload: payload.clone(),
            })
        }
        ("note", "delete") => {
            let ver: Option<i64> = sqlx::query_scalar(
                "UPDATE notes SET deleted_at = now(), version = version + 1, updated_at = now() WHERE id = $1 RETURNING version",
            )
            .bind(op.entity_id)
            .fetch_optional(&mut **tx)
            .await
            .map_err(|e| e.to_string())?;
            Ok(OpOutcome::Applied {
                server_version: ver.unwrap_or(1),
                event_action: "delete",
                event_payload: json!({ "id": op.entity_id, "deleted": true }),
            })
        }
        ("note_block", "upsert") => {
            let current_ver: Option<i64> =
                sqlx::query_scalar("SELECT version FROM note_blocks WHERE id = $1 FOR UPDATE")
                    .bind(op.entity_id)
                    .fetch_optional(&mut **tx)
                    .await
                    .map_err(|e| e.to_string())?;

            if let (Some(curr), Some(base)) = (current_ver, op.base_version) {
                if curr != base {
                    return Ok(OpOutcome::Conflict {
                        current_version: curr,
                        message: format!(
                            "Conflito em note_block (base={base}, atual={curr}): cliente deve criar conflict copy"
                        ),
                    });
                }
            }

            let note_id = payload
                .get("note_id")
                .and_then(Value::as_str)
                .and_then(|s| Uuid::parse_str(s).ok())
                .ok_or_else(|| "Campo obrigatório 'note_id' ausente em note_block.upsert".to_string())?;
            let parent_block_id = payload
                .get("parent_block_id")
                .and_then(Value::as_str)
                .and_then(|s| Uuid::parse_str(s).ok());
            let sort_key = payload.get("sort_key").and_then(Value::as_str).unwrap_or("a0");
            let block_type = payload
                .get("block_type")
                .and_then(Value::as_str)
                .unwrap_or("paragraph");
            let content = payload.get("content").cloned().unwrap_or_else(|| json!({}));

            let ver: i64 = sqlx::query_scalar(
                r#"
                INSERT INTO note_blocks (id, note_id, parent_block_id, sort_key, block_type, content)
                VALUES ($1, $2, $3, $4, $5, $6)
                ON CONFLICT (id) DO UPDATE SET
                    parent_block_id = EXCLUDED.parent_block_id,
                    sort_key = EXCLUDED.sort_key,
                    block_type = EXCLUDED.block_type,
                    content = EXCLUDED.content,
                    version = note_blocks.version + 1,
                    updated_at = now(),
                    deleted_at = NULL
                WHERE note_blocks.note_id = $2
                RETURNING version
                "#,
            )
            .bind(op.entity_id)
            .bind(note_id)
            .bind(parent_block_id)
            .bind(sort_key)
            .bind(block_type)
            .bind(&content)
            .fetch_one(&mut **tx)
            .await
            .map_err(|e| e.to_string())?;

            // Atualiza plain_text da nota pai (aciona trigger para search_documents!)
            let _ = sqlx::query(
                r#"
                UPDATE notes
                SET plain_text = COALESCE((
                    SELECT string_agg(COALESCE(content->>'text', ''), E'\n' ORDER BY sort_key ASC, id ASC)
                    FROM note_blocks
                    WHERE note_id = $1 AND deleted_at IS NULL
                ), ''),
                updated_at = now()
                WHERE id = $1
                "#,
            )
            .bind(note_id)
            .execute(&mut **tx)
            .await;

            Ok(OpOutcome::Applied {
                server_version: ver,
                event_action: "upsert",
                event_payload: payload.clone(),
            })
        }
        ("note_block", "delete") => {
            let ver: Option<i64> = sqlx::query_scalar(
                "UPDATE note_blocks SET deleted_at = now(), version = version + 1, updated_at = now() WHERE id = $1 RETURNING version",
            )
            .bind(op.entity_id)
            .fetch_optional(&mut **tx)
            .await
            .map_err(|e| e.to_string())?;
            Ok(OpOutcome::Applied {
                server_version: ver.unwrap_or(1),
                event_action: "delete",
                event_payload: json!({ "id": op.entity_id, "deleted": true }),
            })
        }
        ("property_definition", "upsert") => {
            let name = payload
                .get("name")
                .and_then(Value::as_str)
                .ok_or_else(|| "Campo 'name' obrigatório em property_definition".to_string())?;
            let prop_type = payload
                .get("prop_type")
                .and_then(Value::as_str)
                .unwrap_or("text");
            let scope_node_id = payload
                .get("scope_node_id")
                .and_then(Value::as_str)
                .and_then(|s| Uuid::parse_str(s).ok());
            let inherit = payload
                .get("inherit_to_subfolders")
                .and_then(Value::as_bool)
                .unwrap_or(true);
            let config = payload.get("config").cloned().unwrap_or_else(|| json!({}));
            let sort_order = payload
                .get("sort_order")
                .and_then(Value::as_i64)
                .unwrap_or(0) as i32;

            let ver: i64 = sqlx::query_scalar(
                r#"
                INSERT INTO property_definitions (id, scope_node_id, inherit_to_subfolders, name, prop_type, config, sort_order)
                VALUES ($1, $2, $3, $4, $5, $6, $7)
                ON CONFLICT (id) DO UPDATE SET
                    name = EXCLUDED.name,
                    inherit_to_subfolders = EXCLUDED.inherit_to_subfolders,
                    config = EXCLUDED.config,
                    sort_order = EXCLUDED.sort_order,
                    version = property_definitions.version + 1,
                    updated_at = now(),
                    deleted_at = NULL
                RETURNING version
                "#,
            )
            .bind(op.entity_id)
            .bind(scope_node_id)
            .bind(inherit)
            .bind(name)
            .bind(prop_type)
            .bind(&config)
            .bind(sort_order)
            .fetch_one(&mut **tx)
            .await
            .map_err(|e| e.to_string())?;

            Ok(OpOutcome::Applied {
                server_version: ver,
                event_action: "upsert",
                event_payload: payload.clone(),
            })
        }
        ("entity_link", "upsert") => {
            let source_type = payload
                .get("source_type")
                .and_then(Value::as_str)
                .ok_or_else(|| "source_type ausente".to_string())?;
            let source_id = payload
                .get("source_id")
                .and_then(Value::as_str)
                .and_then(|s| Uuid::parse_str(s).ok())
                .ok_or_else(|| "source_id ausente".to_string())?;
            let target_type = payload
                .get("target_type")
                .and_then(Value::as_str)
                .ok_or_else(|| "target_type ausente".to_string())?;
            let target_id = payload
                .get("target_id")
                .and_then(Value::as_str)
                .and_then(|s| Uuid::parse_str(s).ok())
                .ok_or_else(|| "target_id ausente".to_string())?;
            let relation_type = payload
                .get("relation_type")
                .and_then(Value::as_str)
                .unwrap_or("references");

            sqlx::query(
                r#"
                INSERT INTO entity_links (id, source_type, source_id, target_type, target_id, relation_type)
                VALUES ($1, $2, $3, $4, $5, $6)
                ON CONFLICT (id) DO UPDATE SET deleted_at = NULL
                "#,
            )
            .bind(op.entity_id)
            .bind(source_type)
            .bind(source_id)
            .bind(target_type)
            .bind(target_id)
            .bind(relation_type)
            .execute(&mut **tx)
            .await
            .map_err(|e| e.to_string())?;

            Ok(OpOutcome::Applied {
                server_version: 1,
                event_action: "upsert",
                event_payload: payload.clone(),
            })
        }
        ("entity_link", "delete") => {
            let _ = sqlx::query("UPDATE entity_links SET deleted_at = now() WHERE id = $1")
                .bind(op.entity_id)
                .execute(&mut **tx)
                .await
                .map_err(|e| e.to_string())?;
            Ok(OpOutcome::Applied {
                server_version: 1,
                event_action: "delete",
                event_payload: json!({ "id": op.entity_id, "deleted": true }),
            })
        }
        ("media_volume", "upsert") => {
            let entry_id = payload
                .get("entry_id")
                .and_then(Value::as_str)
                .and_then(|s| Uuid::parse_str(s).ok())
                .ok_or_else(|| "entry_id ausente em media_volume".to_string())?;
            let volume_number = payload
                .get("volume_number")
                .and_then(Value::as_i64)
                .ok_or_else(|| "volume_number ausente em media_volume".to_string())?
                as i32;
            let title_opt = payload.get("title").and_then(Value::as_str);
            let isbn_opt = payload.get("isbn").and_then(Value::as_str);
            let total_pages_opt = payload
                .get("total_pages")
                .and_then(Value::as_i64)
                .map(|v| v as i32);
            let is_owned_opt = payload.get("is_owned").and_then(Value::as_bool);
            let is_read_opt = payload.get("is_read").and_then(Value::as_bool);

            let ver: i64 = sqlx::query_scalar(
                r#"
                INSERT INTO media_volumes (id, entry_id, volume_number, title, isbn, total_pages, is_owned, is_read)
                VALUES ($1, $2, $3, $4, $5, $6, COALESCE($7, FALSE), COALESCE($8, FALSE))
                ON CONFLICT (entry_id, volume_number) DO UPDATE SET
                    title = COALESCE($4, media_volumes.title),
                    isbn = COALESCE($5, media_volumes.isbn),
                    total_pages = COALESCE($6, media_volumes.total_pages),
                    is_owned = COALESCE($7, media_volumes.is_owned),
                    is_read = COALESCE($8, media_volumes.is_read),
                    version = media_volumes.version + 1,
                    updated_at = now()
                RETURNING version
                "#,
            )
            .bind(op.entity_id)
            .bind(entry_id)
            .bind(volume_number)
            .bind(title_opt)
            .bind(isbn_opt)
            .bind(total_pages_opt)
            .bind(is_owned_opt)
            .bind(is_read_opt)
            .fetch_one(&mut **tx)
            .await
            .map_err(|e| e.to_string())?;

            Ok(OpOutcome::Applied {
                server_version: ver,
                event_action: "upsert",
                event_payload: payload.clone(),
            })
        }
        ("shelf_decoration", "upsert") => {
            let shelf_group = payload
                .get("shelf_group")
                .and_then(Value::as_str)
                .unwrap_or("reading");
            let decoration_key = payload
                .get("decoration_key")
                .and_then(Value::as_str)
                .ok_or_else(|| "decoration_key ausente em shelf_decoration".to_string())?;
            let position_index = payload
                .get("position_index")
                .and_then(Value::as_i64)
                .unwrap_or(0) as i32;
            let metadata = payload.get("metadata").cloned().unwrap_or_else(|| json!({}));

            let ver: i64 = sqlx::query_scalar(
                r#"
                INSERT INTO shelf_decorations (id, shelf_group, decoration_key, position_index, metadata)
                VALUES ($1, $2, $3, $4, $5)
                ON CONFLICT (id) DO UPDATE SET
                    shelf_group = EXCLUDED.shelf_group,
                    decoration_key = EXCLUDED.decoration_key,
                    position_index = EXCLUDED.position_index,
                    metadata = EXCLUDED.metadata,
                    version = shelf_decorations.version + 1,
                    updated_at = now(),
                    deleted_at = NULL
                RETURNING version
                "#,
            )
            .bind(op.entity_id)
            .bind(shelf_group)
            .bind(decoration_key)
            .bind(position_index)
            .bind(&metadata)
            .fetch_one(&mut **tx)
            .await
            .map_err(|e| e.to_string())?;

            Ok(OpOutcome::Applied {
                server_version: ver,
                event_action: "upsert",
                event_payload: payload.clone(),
            })
        }
        ("shelf_decoration", "delete") => {
            let ver: Option<i64> = sqlx::query_scalar(
                "UPDATE shelf_decorations SET deleted_at = now(), version = version + 1, updated_at = now() WHERE id = $1 RETURNING version",
            )
            .bind(op.entity_id)
            .fetch_optional(&mut **tx)
            .await
            .map_err(|e| e.to_string())?;
            Ok(OpOutcome::Applied {
                server_version: ver.unwrap_or(1),
                event_action: "delete",
                event_payload: json!({ "id": op.entity_id, "deleted": true }),
            })
        }
        ("dismissed_recommendation", "upsert") => {
            let provider = payload
                .get("provider")
                .and_then(Value::as_str)
                .ok_or_else(|| "provider ausente".to_string())?;
            let kind = payload
                .get("kind")
                .and_then(Value::as_str)
                .ok_or_else(|| "kind ausente".to_string())?;
            let external_id = payload
                .get("external_id")
                .and_then(Value::as_str)
                .ok_or_else(|| "external_id ausente".to_string())?;

            let _ = sqlx::query(
                r#"
                INSERT INTO dismissed_recommendations (id, provider, kind, external_id)
                VALUES ($1, $2, $3, $4)
                ON CONFLICT (provider, kind, external_id) DO UPDATE SET dismissed_at = now()
                "#,
            )
            .bind(op.entity_id)
            .bind(provider)
            .bind(kind)
            .bind(external_id)
            .execute(&mut **tx)
            .await
            .map_err(|e| e.to_string())?;

            Ok(OpOutcome::Applied {
                server_version: 1,
                event_action: "upsert",
                event_payload: payload.clone(),
            })
        }
        ("note_folder", "upsert") => {
            let name = payload
                .get("name")
                .and_then(Value::as_str)
                .unwrap_or("Sem nome");
            let style = payload
                .get("style")
                .and_then(Value::as_str)
                .unwrap_or("caderno");
            let color = payload
                .get("color")
                .and_then(Value::as_str)
                .unwrap_or("azul");
            let parent_id = payload
                .get("parent_id")
                .and_then(Value::as_str)
                .and_then(|s| Uuid::parse_str(s).ok());
            let cover_node_id = payload
                .get("cover_node_id")
                .and_then(Value::as_str)
                .and_then(|s| Uuid::parse_str(s).ok());
            let show_label = payload
                .get("show_label")
                .and_then(Value::as_bool)
                .unwrap_or(true);
            let sort_order = payload
                .get("sort_order")
                .and_then(Value::as_i64)
                .unwrap_or(0) as i32;

            let ver: i64 = sqlx::query_scalar(
                r#"
                INSERT INTO note_folders (id, parent_id, name, style, color, cover_node_id, show_label, sort_order)
                VALUES ($1, $2, $3, $4, $5, $6, $7, $8)
                ON CONFLICT (id) DO UPDATE SET
                    parent_id = EXCLUDED.parent_id,
                    name = EXCLUDED.name,
                    style = EXCLUDED.style,
                    color = EXCLUDED.color,
                    cover_node_id = EXCLUDED.cover_node_id,
                    show_label = EXCLUDED.show_label,
                    sort_order = EXCLUDED.sort_order,
                    version = note_folders.version + 1,
                    updated_at = now(),
                    deleted_at = NULL
                RETURNING version
                "#,
            )
            .bind(op.entity_id)
            .bind(parent_id)
            .bind(name)
            .bind(style)
            .bind(color)
            .bind(cover_node_id)
            .bind(show_label)
            .bind(sort_order)
            .fetch_one(&mut **tx)
            .await
            .map_err(|e| e.to_string())?;

            Ok(OpOutcome::Applied {
                server_version: ver,
                event_action: "upsert",
                event_payload: payload.clone(),
            })
        }
        ("note_folder", "delete") => {
            let ver: Option<i64> = sqlx::query_scalar(
                "UPDATE note_folders SET deleted_at = now(), version = version + 1, updated_at = now() WHERE id = $1 RETURNING version",
            )
            .bind(op.entity_id)
            .fetch_optional(&mut **tx)
            .await
            .map_err(|e| e.to_string())?;
            Ok(OpOutcome::Applied {
                server_version: ver.unwrap_or(1),
                event_action: "delete",
                event_payload: json!({ "id": op.entity_id, "deleted": true }),
            })
        }
        ("note_database", "upsert") => {
            let name = payload.get("name").and_then(Value::as_str).unwrap_or("");
            let color = payload.get("color").and_then(Value::as_str).unwrap_or("azul");
            let default_view = payload
                .get("default_view")
                .and_then(Value::as_str)
                .unwrap_or("tabela");
            let owner_note_id = payload
                .get("owner_note_id")
                .and_then(Value::as_str)
                .and_then(|s| Uuid::parse_str(s).ok());
            let calendar_visible = payload
                .get("calendar_visible")
                .and_then(Value::as_bool)
                .unwrap_or(true);
            let columns = payload
                .get("columns")
                .cloned()
                .unwrap_or_else(|| json!([]));
            let has_date = compute_has_date_column(&columns);
            let filters = payload.get("filters").cloned().unwrap_or_else(|| json!([]));
            let calculations = payload
                .get("calculations")
                .cloned()
                .unwrap_or_else(|| json!({}));

            let ver: i64 = sqlx::query_scalar(
                r#"
                INSERT INTO note_databases (
                    id, owner_note_id, name, color, default_view,
                    calendar_visible, has_date_column, columns, filters, calculations
                )
                VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10)
                ON CONFLICT (id) DO UPDATE SET
                    owner_note_id = COALESCE($2, note_databases.owner_note_id),
                    name = EXCLUDED.name,
                    color = EXCLUDED.color,
                    default_view = EXCLUDED.default_view,
                    calendar_visible = EXCLUDED.calendar_visible,
                    has_date_column = EXCLUDED.has_date_column,
                    columns = EXCLUDED.columns,
                    filters = EXCLUDED.filters,
                    calculations = EXCLUDED.calculations,
                    version = note_databases.version + 1,
                    updated_at = now(),
                    deleted_at = NULL
                RETURNING version
                "#,
            )
            .bind(op.entity_id)
            .bind(owner_note_id)
            .bind(name)
            .bind(color)
            .bind(default_view)
            .bind(calendar_visible)
            .bind(has_date)
            .bind(&columns)
            .bind(&filters)
            .bind(&calculations)
            .fetch_one(&mut **tx)
            .await
            .map_err(|e| e.to_string())?;

            Ok(OpOutcome::Applied {
                server_version: ver,
                event_action: "upsert",
                event_payload: payload.clone(),
            })
        }
        ("note_database", "delete") => {
            let ver: Option<i64> = sqlx::query_scalar(
                "UPDATE note_databases SET deleted_at = now(), version = version + 1, updated_at = now() WHERE id = $1 RETURNING version",
            )
            .bind(op.entity_id)
            .fetch_optional(&mut **tx)
            .await
            .map_err(|e| e.to_string())?;
            Ok(OpOutcome::Applied {
                server_version: ver.unwrap_or(1),
                event_action: "delete",
                event_payload: json!({ "id": op.entity_id, "deleted": true }),
            })
        }
        ("calendar_setting", "upsert") => {
            let key = payload
                .get("calendar_key")
                .and_then(Value::as_str)
                .ok_or_else(|| "calendar_key ausente em calendar_setting".to_string())?;
            let enabled = payload.get("enabled").and_then(Value::as_bool);
            let color = payload.get("color").and_then(Value::as_str);

            let ver: i64 = sqlx::query_scalar(
                r#"
                INSERT INTO calendar_settings (calendar_key, enabled, color)
                VALUES ($1, COALESCE($2, TRUE), COALESCE($3, 'coral'))
                ON CONFLICT (calendar_key) DO UPDATE SET
                    enabled = COALESCE($2, calendar_settings.enabled),
                    color = COALESCE($3, calendar_settings.color),
                    version = calendar_settings.version + 1,
                    updated_at = now()
                RETURNING version
                "#,
            )
            .bind(key)
            .bind(enabled)
            .bind(color)
            .fetch_one(&mut **tx)
            .await
            .map_err(|e| e.to_string())?;

            Ok(OpOutcome::Applied {
                server_version: ver,
                event_action: "upsert",
                event_payload: payload.clone(),
            })
        }
        (other_entity, other_action) => Err(format!(
            "Tipo/ação de operação não suportado: {other_entity}.{other_action}"
        )),
    }
}
