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
use sqlx::FromRow;
use uuid::Uuid;

use crate::auth::AuthUser;
use crate::error::AppResult;
use crate::state::AppState;
use crate::sync_log::append_sync_event;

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

/// Push do Outbox offline do cliente com:
/// 1. Idempotência por `op_id` (`applied_ops`)
/// 2. Pipeline de upcasting (`schema_version -> SERVER_OP_SCHEMA_VERSION`)
/// 3. Detecção otimista de conflito por `base_version`
/// 4. Quarentena zero-perda (`sync_quarantine`) para erros inesperados
pub async fn push_ops(
    State(state): State<AppState>,
    auth: AuthUser,
    Json(req): Json<SyncPushRequest>,
) -> AppResult<Json<SyncPushResponse>> {
    let mut results = Vec::with_capacity(req.ops.len());

    for op in req.ops {
        let res = apply_single_op(&state, auth.device_id, op).await?;
        results.push(res);
    }

    Ok(Json(SyncPushResponse {
        results,
        server_op_schema_version: SERVER_OP_SCHEMA_VERSION,
    }))
}

/// Ponto único para encadear traduções (`v1 -> v2 -> v3`) quando uma tabela core evoluir.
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
    // Na v1 o payload já está na versão atual; futuros upcasts entram em cadeia aqui.
    Ok(op.payload.clone())
}

async fn apply_single_op(
    state: &AppState,
    device_id: Uuid,
    op: OutboxOp,
) -> AppResult<SyncOpResult> {
    // 1. Checa idempotência antes de abrir qualquer alteração
    let existing: Option<Option<i64>> =
        sqlx::query_scalar("SELECT server_seq FROM applied_ops WHERE op_id = $1")
            .bind(op.op_id)
            .fetch_optional(&state.pool)
            .await?;

    if let Some(seq) = existing {
        return Ok(SyncOpResult {
            op_id: op.op_id,
            status: OpApplyStatus::Duplicate,
            server_seq: seq,
            server_version: None,
            message: Some("Operação já aplicada anteriormente".to_string()),
        });
    }

    // 2. Upcast de versão de schema (em falha, quarentena sem descartar o payload bruto)
    let payload = match upcast_op(&op) {
        Ok(p) => p,
        Err(reason) => {
            quarantine_op(state, device_id, &op, &reason).await?;
            return Ok(SyncOpResult {
                op_id: op.op_id,
                status: OpApplyStatus::Quarantined,
                server_seq: None,
                server_version: None,
                message: Some(reason),
            });
        }
    };

    // 3. Executa operação dentro de transação com detecção de conflito por `base_version`
    let apply_outcome = execute_entity_op(state, device_id, &op, &payload).await;
    match apply_outcome {
        Ok(result) => Ok(result),
        Err(reason) => {
            quarantine_op(state, device_id, &op, &reason).await?;
            Ok(SyncOpResult {
                op_id: op.op_id,
                status: OpApplyStatus::Quarantined,
                server_seq: None,
                server_version: None,
                message: Some(reason),
            })
        }
    }
}

async fn execute_entity_op(
    state: &AppState,
    device_id: Uuid,
    op: &OutboxOp,
    payload: &Value,
) -> Result<SyncOpResult, String> {
    let mut tx = state
        .pool
        .begin()
        .await
        .map_err(|e| format!("Falha ao iniciar transação: {e}"))?;

    let (server_version, event_action, event_payload) = match (op.entity_type.as_str(), op.action.as_str()) {
        ("node", "upsert") => {
            let current_ver: Option<i64> =
                sqlx::query_scalar("SELECT version FROM nodes WHERE id = $1 FOR UPDATE")
                    .bind(op.entity_id)
                    .fetch_optional(&mut *tx)
                    .await
                    .map_err(|e| e.to_string())?;

            if let (Some(curr), Some(base)) = (current_ver, op.base_version) {
                if curr != base {
                    tx.rollback().await.ok();
                    return Ok(SyncOpResult {
                        op_id: op.op_id,
                        status: OpApplyStatus::Conflict,
                        server_seq: None,
                        server_version: Some(curr),
                        message: Some(format!("Conflito de versão em node: base={base}, atual={curr}")),
                    });
                }
            }

            let kind = payload
                .get("kind")
                .and_then(Value::as_str)
                .unwrap_or("folder");
            let name = payload
                .get("name")
                .and_then(Value::as_str)
                .ok_or_else(|| "Campo obrigatório 'name' ausente em node.upsert".to_string())?;
            let parent_id = payload
                .get("parent_id")
                .and_then(Value::as_str)
                .and_then(|s| Uuid::parse_str(s).ok());
            let is_pinned = payload
                .get("is_pinned")
                .and_then(Value::as_bool)
                .unwrap_or(false);
            let folder_style = payload
                .get("folder_style")
                .cloned()
                .unwrap_or_else(|| json!({}));
            let custom_props = payload
                .get("custom_props")
                .cloned()
                .unwrap_or_else(|| json!({}));

            let ver: i64 = sqlx::query_scalar(
                r#"
                INSERT INTO nodes (id, parent_id, kind, name, is_pinned, folder_style, custom_props)
                VALUES ($1, $2, $3, $4, $5, $6, $7)
                ON CONFLICT (id) DO UPDATE SET
                    parent_id = EXCLUDED.parent_id,
                    name = EXCLUDED.name,
                    is_pinned = EXCLUDED.is_pinned,
                    folder_style = EXCLUDED.folder_style,
                    custom_props = nodes.custom_props || EXCLUDED.custom_props,
                    version = nodes.version + 1,
                    updated_at = now(),
                    deleted_at = NULL
                RETURNING version
                "#,
            )
            .bind(op.entity_id)
            .bind(parent_id)
            .bind(kind)
            .bind(name)
            .bind(is_pinned)
            .bind(&folder_style)
            .bind(&custom_props)
            .fetch_one(&mut *tx)
            .await
            .map_err(|e| e.to_string())?;

            (ver, "upsert", payload.clone())
        }
        ("node", "delete") => {
            let ver: Option<i64> = sqlx::query_scalar(
                "UPDATE nodes SET deleted_at = now(), version = version + 1, updated_at = now() WHERE id = $1 RETURNING version",
            )
            .bind(op.entity_id)
            .fetch_optional(&mut *tx)
            .await
            .map_err(|e| e.to_string())?;
            (ver.unwrap_or(1), "delete", json!({ "id": op.entity_id, "deleted": true }))
        }
        ("media_entry", "upsert") => {
            let title = payload
                .get("title")
                .and_then(Value::as_str)
                .unwrap_or("Sem título");
            let kind = payload
                .get("kind")
                .and_then(Value::as_str)
                .unwrap_or("anime");
            let user_status = payload
                .get("user_status")
                .and_then(Value::as_str)
                .unwrap_or("watching");
            let current_season = payload
                .get("current_season")
                .and_then(Value::as_i64)
                .unwrap_or(1) as i32;
            let current_progress = payload
                .get("current_progress")
                .and_then(Value::as_i64)
                .unwrap_or(0) as i32;
            let progress_unit = payload
                .get("progress_unit")
                .and_then(Value::as_str)
                .unwrap_or("ep");
            let rating = payload.get("rating").and_then(Value::as_f64).map(|r| r as f32);
            let is_pinned = payload
                .get("is_pinned")
                .and_then(Value::as_bool)
                .unwrap_or(false);

            let ver: i64 = sqlx::query_scalar(
                r#"
                INSERT INTO media_entries (id, kind, title, user_status, current_season, current_progress, progress_unit, rating, is_pinned)
                VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9)
                ON CONFLICT (id) DO UPDATE SET
                    title = COALESCE(EXCLUDED.title, media_entries.title),
                    user_status = EXCLUDED.user_status,
                    current_season = EXCLUDED.current_season,
                    current_progress = EXCLUDED.current_progress,
                    progress_unit = EXCLUDED.progress_unit,
                    rating = COALESCE(EXCLUDED.rating, media_entries.rating),
                    is_pinned = EXCLUDED.is_pinned,
                    version = media_entries.version + 1,
                    updated_at = now(),
                    deleted_at = NULL
                RETURNING version
                "#,
            )
            .bind(op.entity_id)
            .bind(kind)
            .bind(title)
            .bind(user_status)
            .bind(current_season)
            .bind(current_progress)
            .bind(progress_unit)
            .bind(rating)
            .bind(is_pinned)
            .fetch_one(&mut *tx)
            .await
            .map_err(|e| e.to_string())?;

            (ver, "upsert", payload.clone())
        }
        ("note_block", "upsert") => {
            let current_ver: Option<i64> =
                sqlx::query_scalar("SELECT version FROM note_blocks WHERE id = $1 FOR UPDATE")
                    .bind(op.entity_id)
                    .fetch_optional(&mut *tx)
                    .await
                    .map_err(|e| e.to_string())?;

            if let (Some(curr), Some(base)) = (current_ver, op.base_version) {
                if curr != base {
                    tx.rollback().await.ok();
                    return Ok(SyncOpResult {
                        op_id: op.op_id,
                        status: OpApplyStatus::Conflict,
                        server_seq: None,
                        server_version: Some(curr),
                        message: Some(format!(
                            "Conflito em note_block (base={base}, atual={curr}): cliente deve criar conflict copy"
                        )),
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
            let sort_key = payload
                .get("sort_key")
                .and_then(Value::as_str)
                .unwrap_or("a0");
            let block_type = payload
                .get("block_type")
                .and_then(Value::as_str)
                .unwrap_or("paragraph");
            let content = payload
                .get("content")
                .cloned()
                .unwrap_or_else(|| json!({}));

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
                RETURNING version
                "#,
            )
            .bind(op.entity_id)
            .bind(note_id)
            .bind(parent_block_id)
            .bind(sort_key)
            .bind(block_type)
            .bind(&content)
            .fetch_one(&mut *tx)
            .await
            .map_err(|e| e.to_string())?;

            (ver, "upsert", payload.clone())
        }
        (other_entity, other_action) => {
            return Err(format!(
                "Tipo/ação de operação não suportado: {other_entity}.{other_action}"
            ));
        }
    };

    let seq = append_sync_event(
        &mut tx,
        &op.entity_type,
        op.entity_id,
        event_action,
        SERVER_OP_SCHEMA_VERSION,
        event_payload,
        Some(device_id),
    )
    .await
    .map_err(|e| e.to_string())?;

    sqlx::query(
        "INSERT INTO applied_ops (op_id, device_id, server_seq, status) VALUES ($1, $2, $3, 'applied')",
    )
    .bind(op.op_id)
    .bind(device_id)
    .bind(seq)
    .execute(&mut *tx)
    .await
    .map_err(|e| e.to_string())?;

    tx.commit().await.map_err(|e| e.to_string())?;

    Ok(SyncOpResult {
        op_id: op.op_id,
        status: OpApplyStatus::Applied,
        server_seq: Some(seq),
        server_version: Some(server_version),
        message: None,
    })
}

async fn quarantine_op(
    state: &AppState,
    device_id: Uuid,
    op: &OutboxOp,
    reason: &str,
) -> AppResult<()> {
    let raw = serde_json::to_value(op).unwrap_or_else(|_| json!({}));
    sqlx::query(
        r#"
        INSERT INTO sync_quarantine (id, op_id, device_id, entity_type, entity_id, schema_version, raw_op, error_reason)
        VALUES ($1, $2, $3, $4, $5, $6, $7, $8)
        "#,
    )
    .bind(Uuid::now_v7())
    .bind(op.op_id)
    .bind(device_id)
    .bind(&op.entity_type)
    .bind(op.entity_id)
    .bind(op.schema_version)
    .bind(raw)
    .bind(reason)
    .execute(&state.pool)
    .await?;

    tracing::warn!(op_id = %op.op_id, entity_type = %op.entity_type, reason, "Operação offline enviada para sync_quarantine");
    Ok(())
}
