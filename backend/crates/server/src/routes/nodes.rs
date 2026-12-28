use std::io::SeekFrom;
use std::path::PathBuf;

use axum::body::{Body, Bytes};
use axum::extract::{Path, Query, State};
use axum::http::header::{
    ACCEPT_RANGES, CACHE_CONTROL, CONTENT_LENGTH, CONTENT_RANGE, CONTENT_TYPE, ETAG, IF_NONE_MATCH,
    RANGE,
};
use axum::http::{HeaderMap, HeaderValue, Method, StatusCode};
use axum::response::{IntoResponse, Response};
use axum::Json;
use base64::engine::general_purpose::URL_SAFE_NO_PAD;
use base64::Engine;
use chrono::{DateTime, Utc};
use cloud_core::models::{BreadcrumbDto, FolderStatsDto, NodeDto, NodesPageDto, PatchField};
use cloud_core::SERVER_OP_SCHEMA_VERSION;
use serde::{Deserialize, Serialize};
use serde_json::{json, Value};
use sqlx::{FromRow, Postgres, Transaction};
use tokio::fs::File;
use tokio::io::{AsyncReadExt, AsyncSeekExt};
use tokio_util::io::ReaderStream;
use uuid::Uuid;

use crate::auth::AuthUser;
use crate::error::{AppError, AppResult};
use crate::state::AppState;
use crate::sync_log::{append_sync_event, TREE_MOVE_ADVISORY_KEY};

/// Buffer de 256 KiB para streaming de arquivos (64x menos syscalls FUSE/MergerFS que 4 KiB).
pub const STREAM_CHUNK_BYTES: usize = 256 * 1024;

#[derive(Debug, FromRow)]
struct NodeRow {
    id: Uuid,
    parent_id: Option<Uuid>,
    kind: String,
    name: String,
    mime_type: Option<String>,
    size_bytes: i64,
    blake3_hash: Option<String>,
    processing_state: String,
    thumbhash: Option<String>,
    width: Option<i32>,
    height: Option<i32>,
    duration_ms: Option<i64>,
    page_count: Option<i32>,
    has_preview: bool,
    has_higher_quality: bool,
    is_attachment: bool,
    is_pinned: bool,
    pinned_order: Option<i32>,
    folder_style: Value,
    extracted_metadata: Value,
    custom_props: Value,
    version: i64,
    last_opened_at: Option<DateTime<Utc>>,
    created_at: DateTime<Utc>,
    updated_at: DateTime<Utc>,
    deleted_at: Option<DateTime<Utc>>,
    item_count: i64,
    preview_hashes: Vec<String>,
}

impl From<NodeRow> for NodeDto {
    fn from(r: NodeRow) -> Self {
        Self {
            id: r.id,
            parent_id: r.parent_id,
            kind: r.kind,
            name: r.name,
            mime_type: r.mime_type,
            size_bytes: r.size_bytes,
            blake3_hash: r.blake3_hash,
            processing_state: r.processing_state,
            thumbhash: r.thumbhash,
            width: r.width,
            height: r.height,
            duration_ms: r.duration_ms,
            page_count: r.page_count,
            has_preview: r.has_preview,
            has_higher_quality: r.has_higher_quality,
            is_attachment: r.is_attachment,
            is_pinned: r.is_pinned,
            pinned_order: r.pinned_order,
            folder_style: r.folder_style,
            extracted_metadata: r.extracted_metadata,
            custom_props: r.custom_props,
            version: r.version,
            last_opened_at: r.last_opened_at,
            created_at: r.created_at,
            updated_at: r.updated_at,
            deleted_at: r.deleted_at,
            item_count: r.item_count,
            preview_hashes: r.preview_hashes,
        }
    }
}

#[derive(Debug, FromRow)]
struct NodeContentMeta {
    storage_key: Option<String>,
    mime_type: Option<String>,
    blake3_hash: Option<String>,
    name: String,
}

#[derive(Debug, Serialize, Deserialize)]
struct NodesCursor {
    kind: String,
    name: String,
    id: Uuid,
}

#[derive(Debug, Deserialize)]
pub struct ListNodesQuery {
    pub parent_id: Option<Uuid>,
    #[serde(default)]
    pub include_attachments: bool,
    #[serde(default = "default_nodes_limit")]
    pub limit: i64,
    pub cursor: Option<String>,
}

fn default_nodes_limit() -> i64 {
    200
}

#[derive(Debug, Deserialize)]
pub struct CreateFolderRequest {
    pub id: Option<Uuid>,
    pub parent_id: Option<Uuid>,
    pub name: String,
    #[serde(default = "default_empty_obj")]
    pub folder_style: Value,
}

#[derive(Debug, Deserialize)]
pub struct PatchNodeRequest {
    pub name: Option<String>,
    #[serde(default)]
    pub parent_id: PatchField<Uuid>,
    pub is_pinned: Option<bool>,
    #[serde(default)]
    pub pinned_order: PatchField<i32>,
    pub folder_style: Option<Value>,
    pub custom_props: Option<Value>,
    pub base_version: Option<i64>,
}

#[derive(Debug, Serialize, FromRow)]
pub struct PropertyDefDto {
    pub id: Uuid,
    pub scope_node_id: Option<Uuid>,
    pub inherit_to_subfolders: bool,
    pub name: String,
    pub prop_type: String,
    pub config: Value,
    pub sort_order: i32,
    pub version: i64,
    pub created_at: DateTime<Utc>,
    pub updated_at: DateTime<Utc>,
}

#[derive(Debug, Deserialize)]
pub struct CreatePropertyRequest {
    pub scope_node_id: Option<Uuid>,
    #[serde(default = "default_true")]
    pub inherit_to_subfolders: bool,
    pub name: String,
    pub prop_type: String,
    #[serde(default = "default_empty_obj")]
    pub config: Value,
    #[serde(default)]
    pub sort_order: i32,
}

#[derive(Debug, Deserialize)]
pub struct ListPropertiesQuery {
    pub scope_node_id: Option<Uuid>,
}

#[derive(Debug, FromRow)]
struct BreadcrumbRow {
    id: Uuid,
    name: String,
    depth: i32,
}

fn default_empty_obj() -> Value {
    json!({})
}

fn default_true() -> bool {
    true
}

fn decode_cursor(raw: &str) -> AppResult<NodesCursor> {
    let bytes = URL_SAFE_NO_PAD
        .decode(raw)
        .map_err(|_| AppError::BadRequest("Cursor de paginação inválido".to_string()))?;
    serde_json::from_slice(&bytes)
        .map_err(|_| AppError::BadRequest("Cursor de paginação corrompido".to_string()))
}

fn encode_cursor(node: &NodeDto) -> String {
    let c = NodesCursor {
        kind: node.kind.clone(),
        name: node.name.clone(),
        id: node.id,
    };
    let bytes = serde_json::to_vec(&c).unwrap_or_default();
    URL_SAFE_NO_PAD.encode(bytes)
}

/// Lista itens de uma pasta com paginação keyset (`limit` default 200, máx 500),
/// queries separadas `IS NULL` vs `= $1` e `LATERAL` em Index-Only Scan.
pub async fn list_nodes(
    State(state): State<AppState>,
    _auth: AuthUser,
    Query(query): Query<ListNodesQuery>,
) -> AppResult<Json<NodesPageDto>> {
    let limit = query.limit.clamp(1, 500);
    let fetch_limit = limit + 1;
    let cursor = match query.cursor.as_deref() {
        Some(raw) if !raw.is_empty() => Some(decode_cursor(raw)?),
        _ => None,
    };

    let mut rows = match (query.parent_id, &cursor) {
        (None, None) => {
            sqlx::query_as::<_, NodeRow>(
                r#"
                SELECT
                    n.id, n.parent_id, n.kind, n.name, n.mime_type, n.size_bytes,
                    n.blake3_hash, n.processing_state, n.thumbhash, n.width, n.height,
                    n.duration_ms, n.page_count, n.has_preview, n.has_higher_quality,
                    n.is_attachment, n.is_pinned, n.pinned_order, n.folder_style,
                    n.extracted_metadata, n.custom_props, n.version, n.last_opened_at,
                    n.created_at, n.updated_at, n.deleted_at,
                    COALESCE(stats.item_count, 0) AS item_count,
                    COALESCE(stats.preview_hashes, ARRAY[]::TEXT[]) AS preview_hashes
                FROM nodes n
                LEFT JOIN LATERAL (
                    SELECT
                        (SELECT COUNT(*) FROM nodes c
                         WHERE c.parent_id = n.id AND c.deleted_at IS NULL AND c.is_attachment = FALSE) AS item_count,
                        ARRAY(
                            SELECT c.blake3_hash
                            FROM nodes c
                            WHERE c.parent_id = n.id
                              AND c.deleted_at IS NULL
                              AND c.kind = 'file'
                              AND c.blake3_hash IS NOT NULL
                              AND c.has_preview = TRUE
                            ORDER BY c.updated_at DESC
                            LIMIT 3
                        ) AS preview_hashes
                    WHERE n.kind = 'folder'
                ) stats ON TRUE
                WHERE n.deleted_at IS NULL
                  AND n.parent_id IS NULL
                  AND ($1 = TRUE OR n.is_attachment = FALSE)
                ORDER BY n.kind DESC, n.name ASC, n.id ASC
                LIMIT $2
                "#,
            )
            .bind(query.include_attachments)
            .bind(fetch_limit)
            .fetch_all(&state.pool)
            .await?
        }
        (None, Some(cur)) => {
            sqlx::query_as::<_, NodeRow>(
                r#"
                SELECT
                    n.id, n.parent_id, n.kind, n.name, n.mime_type, n.size_bytes,
                    n.blake3_hash, n.processing_state, n.thumbhash, n.width, n.height,
                    n.duration_ms, n.page_count, n.has_preview, n.has_higher_quality,
                    n.is_attachment, n.is_pinned, n.pinned_order, n.folder_style,
                    n.extracted_metadata, n.custom_props, n.version, n.last_opened_at,
                    n.created_at, n.updated_at, n.deleted_at,
                    COALESCE(stats.item_count, 0) AS item_count,
                    COALESCE(stats.preview_hashes, ARRAY[]::TEXT[]) AS preview_hashes
                FROM nodes n
                LEFT JOIN LATERAL (
                    SELECT
                        (SELECT COUNT(*) FROM nodes c
                         WHERE c.parent_id = n.id AND c.deleted_at IS NULL AND c.is_attachment = FALSE) AS item_count,
                        ARRAY(
                            SELECT c.blake3_hash
                            FROM nodes c
                            WHERE c.parent_id = n.id
                              AND c.deleted_at IS NULL
                              AND c.kind = 'file'
                              AND c.blake3_hash IS NOT NULL
                              AND c.has_preview = TRUE
                            ORDER BY c.updated_at DESC
                            LIMIT 3
                        ) AS preview_hashes
                    WHERE n.kind = 'folder'
                ) stats ON TRUE
                WHERE n.deleted_at IS NULL
                  AND n.parent_id IS NULL
                  AND ($1 = TRUE OR n.is_attachment = FALSE)
                  AND (
                      n.kind < $2
                      OR (n.kind = $2 AND (n.name, n.id) > ($3, $4))
                  )
                ORDER BY n.kind DESC, n.name ASC, n.id ASC
                LIMIT $5
                "#,
            )
            .bind(query.include_attachments)
            .bind(&cur.kind)
            .bind(&cur.name)
            .bind(cur.id)
            .bind(fetch_limit)
            .fetch_all(&state.pool)
            .await?
        }
        (Some(pid), None) => {
            sqlx::query_as::<_, NodeRow>(
                r#"
                SELECT
                    n.id, n.parent_id, n.kind, n.name, n.mime_type, n.size_bytes,
                    n.blake3_hash, n.processing_state, n.thumbhash, n.width, n.height,
                    n.duration_ms, n.page_count, n.has_preview, n.has_higher_quality,
                    n.is_attachment, n.is_pinned, n.pinned_order, n.folder_style,
                    n.extracted_metadata, n.custom_props, n.version, n.last_opened_at,
                    n.created_at, n.updated_at, n.deleted_at,
                    COALESCE(stats.item_count, 0) AS item_count,
                    COALESCE(stats.preview_hashes, ARRAY[]::TEXT[]) AS preview_hashes
                FROM nodes n
                LEFT JOIN LATERAL (
                    SELECT
                        (SELECT COUNT(*) FROM nodes c
                         WHERE c.parent_id = n.id AND c.deleted_at IS NULL AND c.is_attachment = FALSE) AS item_count,
                        ARRAY(
                            SELECT c.blake3_hash
                            FROM nodes c
                            WHERE c.parent_id = n.id
                              AND c.deleted_at IS NULL
                              AND c.kind = 'file'
                              AND c.blake3_hash IS NOT NULL
                              AND c.has_preview = TRUE
                            ORDER BY c.updated_at DESC
                            LIMIT 3
                        ) AS preview_hashes
                    WHERE n.kind = 'folder'
                ) stats ON TRUE
                WHERE n.deleted_at IS NULL
                  AND n.parent_id = $1
                  AND ($2 = TRUE OR n.is_attachment = FALSE)
                ORDER BY n.kind DESC, n.name ASC, n.id ASC
                LIMIT $3
                "#,
            )
            .bind(pid)
            .bind(query.include_attachments)
            .bind(fetch_limit)
            .fetch_all(&state.pool)
            .await?
        }
        (Some(pid), Some(cur)) => {
            sqlx::query_as::<_, NodeRow>(
                r#"
                SELECT
                    n.id, n.parent_id, n.kind, n.name, n.mime_type, n.size_bytes,
                    n.blake3_hash, n.processing_state, n.thumbhash, n.width, n.height,
                    n.duration_ms, n.page_count, n.has_preview, n.has_higher_quality,
                    n.is_attachment, n.is_pinned, n.pinned_order, n.folder_style,
                    n.extracted_metadata, n.custom_props, n.version, n.last_opened_at,
                    n.created_at, n.updated_at, n.deleted_at,
                    COALESCE(stats.item_count, 0) AS item_count,
                    COALESCE(stats.preview_hashes, ARRAY[]::TEXT[]) AS preview_hashes
                FROM nodes n
                LEFT JOIN LATERAL (
                    SELECT
                        (SELECT COUNT(*) FROM nodes c
                         WHERE c.parent_id = n.id AND c.deleted_at IS NULL AND c.is_attachment = FALSE) AS item_count,
                        ARRAY(
                            SELECT c.blake3_hash
                            FROM nodes c
                            WHERE c.parent_id = n.id
                              AND c.deleted_at IS NULL
                              AND c.kind = 'file'
                              AND c.blake3_hash IS NOT NULL
                              AND c.has_preview = TRUE
                            ORDER BY c.updated_at DESC
                            LIMIT 3
                        ) AS preview_hashes
                    WHERE n.kind = 'folder'
                ) stats ON TRUE
                WHERE n.deleted_at IS NULL
                  AND n.parent_id = $1
                  AND ($2 = TRUE OR n.is_attachment = FALSE)
                  AND (
                      n.kind < $3
                      OR (n.kind = $3 AND (n.name, n.id) > ($4, $5))
                  )
                ORDER BY n.kind DESC, n.name ASC, n.id ASC
                LIMIT $6
                "#,
            )
            .bind(pid)
            .bind(query.include_attachments)
            .bind(&cur.kind)
            .bind(&cur.name)
            .bind(cur.id)
            .bind(fetch_limit)
            .fetch_all(&state.pool)
            .await?
        }
    };

    let has_more = rows.len() as i64 > limit;
    if has_more {
        rows.truncate(limit as usize);
    }

    let items: Vec<NodeDto> = rows.into_iter().map(NodeDto::from).collect();
    let next_cursor = if has_more {
        items.last().map(encode_cursor)
    } else {
        None
    };

    Ok(Json(NodesPageDto {
        items,
        next_cursor,
        has_more,
    }))
}

pub async fn get_node(
    State(state): State<AppState>,
    _auth: AuthUser,
    Path(node_id): Path<Uuid>,
) -> AppResult<Json<NodeDto>> {
    let row = fetch_node_dto_by_id(&state.pool, node_id)
        .await?
        .ok_or_else(|| AppError::NotFound("Item não encontrado".to_string()))?;
    Ok(Json(row))
}

async fn fetch_node_dto_by_id(pool: &sqlx::PgPool, node_id: Uuid) -> AppResult<Option<NodeDto>> {
    let row = sqlx::query_as::<_, NodeRow>(
        r#"
        SELECT
            n.id, n.parent_id, n.kind, n.name, n.mime_type, n.size_bytes,
            n.blake3_hash, n.processing_state, n.thumbhash, n.width, n.height,
            n.duration_ms, n.page_count, n.has_preview, n.has_higher_quality,
            n.is_attachment, n.is_pinned, n.pinned_order, n.folder_style,
            n.extracted_metadata, n.custom_props, n.version, n.last_opened_at,
            n.created_at, n.updated_at, n.deleted_at,
            COALESCE((
                SELECT COUNT(*) FROM nodes c
                WHERE n.kind = 'folder' AND c.parent_id = n.id AND c.deleted_at IS NULL AND c.is_attachment = FALSE
            ), 0) AS item_count,
            COALESCE(ARRAY(
                SELECT c.blake3_hash FROM nodes c
                WHERE n.kind = 'folder' AND c.parent_id = n.id AND c.deleted_at IS NULL
                  AND c.kind = 'file' AND c.blake3_hash IS NOT NULL AND c.has_preview = TRUE
                ORDER BY c.updated_at DESC LIMIT 3
            ), ARRAY[]::TEXT[]) AS preview_hashes
        FROM nodes n
        WHERE n.id = $1 AND n.deleted_at IS NULL
        "#,
    )
    .bind(node_id)
    .fetch_optional(pool)
    .await?;
    Ok(row.map(NodeDto::from))
}

/// Valida que `new_parent_id` é uma pasta ativa e não cria ciclo indireto na árvore.
/// Deve ser chamada dentro de uma transação já sob `TREE_MOVE_ADVISORY_KEY`.
pub async fn validate_move_target(
    tx: &mut Transaction<'_, Postgres>,
    moving_node_id: Uuid,
    new_parent_id: Uuid,
) -> AppResult<()> {
    if new_parent_id == moving_node_id {
        return Err(AppError::BadRequest(
            "Uma pasta não pode ser movida para dentro de si mesma".to_string(),
        ));
    }

    let parent_kind: Option<String> = sqlx::query_scalar(
        "SELECT kind FROM nodes WHERE id = $1 AND deleted_at IS NULL",
    )
    .bind(new_parent_id)
    .fetch_optional(&mut **tx)
    .await?;

    if parent_kind.as_deref() != Some("folder") {
        return Err(AppError::BadRequest(
            "Destino inválido: pasta inexistente, deletada ou não é pasta".to_string(),
        ));
    }

    let creates_cycle: bool = sqlx::query_scalar(
        r#"
        WITH RECURSIVE ancestors(id, parent_id, depth) AS (
            SELECT id, parent_id, 1 FROM nodes WHERE id = $1
            UNION ALL
            SELECT n.id, n.parent_id, a.depth + 1
            FROM nodes n
            JOIN ancestors a ON n.id = a.parent_id
            WHERE a.depth < 64
        )
        SELECT EXISTS (SELECT 1 FROM ancestors WHERE id = $2)
        "#,
    )
    .bind(new_parent_id)
    .bind(moving_node_id)
    .fetch_one(&mut **tx)
    .await?;

    if creates_cycle {
        return Err(AppError::BadRequest(
            "Movimentação bloqueada: criaria ciclo na árvore de pastas".to_string(),
        ));
    }

    Ok(())
}

pub async fn create_folder(
    State(state): State<AppState>,
    auth: AuthUser,
    Json(req): Json<CreateFolderRequest>,
) -> AppResult<Json<NodeDto>> {
    let name = req.name.trim();
    if name.is_empty() {
        return Err(AppError::BadRequest(
            "Nome da pasta não pode ser vazio".to_string(),
        ));
    }

    let id = req.id.unwrap_or_else(Uuid::now_v7);
    let mut tx = state.pool.begin().await?;

    if let Some(pid) = req.parent_id {
        let parent_kind: Option<String> = sqlx::query_scalar(
            "SELECT kind FROM nodes WHERE id = $1 AND deleted_at IS NULL",
        )
        .bind(pid)
        .fetch_optional(&mut *tx)
        .await?;
        if parent_kind.as_deref() != Some("folder") {
            return Err(AppError::BadRequest(
                "Pasta pai inexistente ou não é uma pasta".to_string(),
            ));
        }
    }

    let row = sqlx::query_as::<_, NodeRow>(
        r#"
        INSERT INTO nodes (id, parent_id, kind, name, folder_style, processing_state)
        VALUES ($1, $2, 'folder', $3, $4, 'ready')
        RETURNING
            id, parent_id, kind, name, mime_type, size_bytes,
            blake3_hash, processing_state, thumbhash, width, height,
            duration_ms, page_count, has_preview, has_higher_quality,
            is_attachment, is_pinned, pinned_order, folder_style,
            extracted_metadata, custom_props, version, last_opened_at,
            created_at, updated_at, deleted_at,
            0::bigint AS item_count,
            ARRAY[]::TEXT[] AS preview_hashes
        "#,
    )
    .bind(id)
    .bind(req.parent_id)
    .bind(name)
    .bind(&req.folder_style)
    .fetch_one(&mut *tx)
    .await?;

    let dto = NodeDto::from(row);
    append_sync_event(
        &mut tx,
        "node",
        dto.id,
        "upsert",
        SERVER_OP_SCHEMA_VERSION,
        serde_json::to_value(&dto).unwrap_or_else(|_| json!({})),
        Some(auth.device_id),
    )
    .await?;

    tx.commit().await?;
    Ok(Json(dto))
}

pub async fn patch_node(
    State(state): State<AppState>,
    auth: AuthUser,
    Path(node_id): Path<Uuid>,
    Json(req): Json<PatchNodeRequest>,
) -> AppResult<Json<NodeDto>> {
    if let Some(ref raw_name) = req.name {
        if raw_name.trim().is_empty() {
            return Err(AppError::BadRequest(
                "Nome não pode ser vazio".to_string(),
            ));
        }
    }
    if let Some(ref props) = req.custom_props {
        if !props.is_object() {
            return Err(AppError::BadRequest(
                "custom_props deve ser um objeto JSON".to_string(),
            ));
        }
    }

    let mut tx = state.pool.begin().await?;

    let is_moving = !matches!(req.parent_id, PatchField::Absent);
    if is_moving {
        // Ordem fixa de locks: TREE_MOVE_ADVISORY_KEY -> SYNC_SEQ_ADVISORY_KEY (zero deadlocks)
        sqlx::query("SELECT pg_advisory_xact_lock($1)")
            .bind(TREE_MOVE_ADVISORY_KEY)
            .execute(&mut *tx)
            .await?;
    }

    let current: Option<(i64, Option<Uuid>, String)> = sqlx::query_as(
        "SELECT version, parent_id, kind FROM nodes WHERE id = $1 AND deleted_at IS NULL FOR UPDATE",
    )
    .bind(node_id)
    .fetch_optional(&mut *tx)
    .await?;

    let (current_version, current_parent_id, _kind) =
        current.ok_or_else(|| AppError::NotFound("Item não encontrado".to_string()))?;

    if let Some(expected) = req.base_version {
        if expected != current_version {
            return Err(AppError::Conflict(format!(
                "Conflito de versão: esperado {expected}, atual no servidor {current_version}"
            )));
        }
    }

    let next_parent = match req.parent_id {
        PatchField::Absent => current_parent_id,
        PatchField::Null => None,
        PatchField::Value(new_parent) => {
            validate_move_target(&mut tx, node_id, new_parent).await?;
            Some(new_parent)
        }
    };

    let (update_pinned_order, next_pinned_order) = match req.pinned_order {
        PatchField::Absent => (false, None),
        PatchField::Null => (true, None),
        PatchField::Value(v) => (true, Some(v)),
    };

    let row = sqlx::query_as::<_, NodeRow>(
        r#"
        WITH updated AS (
            UPDATE nodes
            SET name = COALESCE($2, name),
                parent_id = $3,
                is_pinned = COALESCE($4, is_pinned),
                pinned_order = CASE WHEN $5::bool THEN $6 ELSE pinned_order END,
                folder_style = COALESCE($7, folder_style),
                custom_props = CASE
                    WHEN $8::jsonb IS NOT NULL THEN jsonb_strip_nulls(custom_props || $8::jsonb)
                    ELSE custom_props
                END,
                version = version + 1,
                updated_at = now()
            WHERE id = $1
            RETURNING *
        )
        SELECT
            n.id, n.parent_id, n.kind, n.name, n.mime_type, n.size_bytes,
            n.blake3_hash, n.processing_state, n.thumbhash, n.width, n.height,
            n.duration_ms, n.page_count, n.has_preview, n.has_higher_quality,
            n.is_attachment, n.is_pinned, n.pinned_order, n.folder_style,
            n.extracted_metadata, n.custom_props, n.version, n.last_opened_at,
            n.created_at, n.updated_at, n.deleted_at,
            COALESCE((
                SELECT COUNT(*) FROM nodes c
                WHERE n.kind = 'folder' AND c.parent_id = n.id AND c.deleted_at IS NULL AND c.is_attachment = FALSE
            ), 0) AS item_count,
            COALESCE(ARRAY(
                SELECT c.blake3_hash FROM nodes c
                WHERE n.kind = 'folder' AND c.parent_id = n.id AND c.deleted_at IS NULL
                  AND c.kind = 'file' AND c.blake3_hash IS NOT NULL AND c.has_preview = TRUE
                ORDER BY c.updated_at DESC LIMIT 3
            ), ARRAY[]::TEXT[]) AS preview_hashes
        FROM updated n
        "#,
    )
    .bind(node_id)
    .bind(req.name.as_deref().map(str::trim))
    .bind(next_parent)
    .bind(req.is_pinned)
    .bind(update_pinned_order)
    .bind(next_pinned_order)
    .bind(&req.folder_style)
    .bind(&req.custom_props)
    .fetch_one(&mut *tx)
    .await?;

    let dto = NodeDto::from(row);
    append_sync_event(
        &mut tx,
        "node",
        dto.id,
        "upsert",
        SERVER_OP_SCHEMA_VERSION,
        serde_json::to_value(&dto).unwrap_or_else(|_| json!({})),
        Some(auth.device_id),
    )
    .await?;

    tx.commit().await?;
    Ok(Json(dto))
}

/// Soft-delete recursivo com `deleted_by_ancestor_id` e 1 único evento semântico `delete_subtree`.
pub async fn delete_node(
    State(state): State<AppState>,
    auth: AuthUser,
    Path(node_id): Path<Uuid>,
) -> AppResult<Json<Value>> {
    let mut tx = state.pool.begin().await?;
    let now = Utc::now();

    let affected = sqlx::query(
        r#"
        UPDATE nodes
        SET deleted_at = $2,
            deleted_by_ancestor_id = NULL,
            version = version + 1,
            updated_at = $2
        WHERE id = $1 AND deleted_at IS NULL
        "#,
    )
    .bind(node_id)
    .bind(now)
    .execute(&mut *tx)
    .await?
    .rows_affected();

    if affected == 0 {
        return Err(AppError::NotFound("Item não encontrado".to_string()));
    }

    // Marca descendentes ainda ativos com deleted_by_ancestor_id (preserva itens já na lixeira)
    let cascade_count = sqlx::query(
        r#"
        WITH RECURSIVE sub(id) AS (
            SELECT id FROM nodes WHERE parent_id = $1 AND deleted_at IS NULL
            UNION ALL
            SELECT n.id FROM nodes n
            JOIN sub s ON n.parent_id = s.id
            WHERE n.deleted_at IS NULL
        )
        UPDATE nodes
        SET deleted_at = $2,
            deleted_by_ancestor_id = $1,
            version = version + 1,
            updated_at = $2
        WHERE id IN (SELECT id FROM sub)
        "#,
    )
    .bind(node_id)
    .bind(now)
    .execute(&mut *tx)
    .await?
    .rows_affected();

    let seq = append_sync_event(
        &mut tx,
        "node",
        node_id,
        "delete_subtree",
        SERVER_OP_SCHEMA_VERSION,
        json!({ "id": node_id, "deleted_at": now }),
        Some(auth.device_id),
    )
    .await?;

    tx.commit().await?;
    Ok(Json(json!({
        "deleted_id": node_id,
        "cascaded_descendants": cascade_count,
        "sync_seq": seq
    })))
}

pub async fn list_trash(
    State(state): State<AppState>,
    _auth: AuthUser,
) -> AppResult<Json<Vec<NodeDto>>> {
    let rows = sqlx::query_as::<_, NodeRow>(
        r#"
        SELECT
            n.id, n.parent_id, n.kind, n.name, n.mime_type, n.size_bytes,
            n.blake3_hash, n.processing_state, n.thumbhash, n.width, n.height,
            n.duration_ms, n.page_count, n.has_preview, n.has_higher_quality,
            n.is_attachment, n.is_pinned, n.pinned_order, n.folder_style,
            n.extracted_metadata, n.custom_props, n.version, n.last_opened_at,
            n.created_at, n.updated_at, n.deleted_at,
            0::bigint AS item_count,
            ARRAY[]::TEXT[] AS preview_hashes
        FROM nodes n
        WHERE n.deleted_at IS NOT NULL
          AND n.deleted_by_ancestor_id IS NULL
        ORDER BY n.deleted_at DESC
        LIMIT 200
        "#,
    )
    .fetch_all(&state.pool)
    .await?;

    Ok(Json(rows.into_iter().map(NodeDto::from).collect()))
}

pub async fn restore_node(
    State(state): State<AppState>,
    auth: AuthUser,
    Path(node_id): Path<Uuid>,
) -> AppResult<Json<Value>> {
    let mut tx = state.pool.begin().await?;

    // Se o pai original estiver deletado, restaura na raiz
    let parent_deleted: Option<bool> = sqlx::query_scalar(
        r#"
        SELECT p.deleted_at IS NOT NULL
        FROM nodes n
        LEFT JOIN nodes p ON p.id = n.parent_id
        WHERE n.id = $1 AND n.deleted_at IS NOT NULL AND n.deleted_by_ancestor_id IS NULL
        "#,
    )
    .bind(node_id)
    .fetch_optional(&mut *tx)
    .await?;

    let move_to_root = parent_deleted
        .ok_or_else(|| AppError::NotFound("Item não encontrado na raiz da lixeira".to_string()))?;

    sqlx::query(
        r#"
        UPDATE nodes
        SET deleted_at = NULL,
            deleted_by_ancestor_id = NULL,
            parent_id = CASE WHEN $2 THEN NULL ELSE parent_id END,
            version = version + 1,
            updated_at = now()
        WHERE id = $1
        "#,
    )
    .bind(node_id)
    .bind(move_to_root)
    .execute(&mut *tx)
    .await?;

    let restored_children = sqlx::query(
        r#"
        UPDATE nodes
        SET deleted_at = NULL,
            deleted_by_ancestor_id = NULL,
            version = version + 1,
            updated_at = now()
        WHERE deleted_by_ancestor_id = $1
        "#,
    )
    .bind(node_id)
    .execute(&mut *tx)
    .await?
    .rows_affected();

    let seq = append_sync_event(
        &mut tx,
        "node",
        node_id,
        "restore_subtree",
        SERVER_OP_SCHEMA_VERSION,
        json!({ "id": node_id, "moved_to_root": move_to_root }),
        Some(auth.device_id),
    )
    .await?;

    tx.commit().await?;
    Ok(Json(json!({
        "restored_id": node_id,
        "restored_descendants": restored_children,
        "moved_to_root": move_to_root,
        "sync_seq": seq
    })))
}

pub async fn get_breadcrumbs(
    State(state): State<AppState>,
    _auth: AuthUser,
    Path(node_id): Path<Uuid>,
) -> AppResult<Json<Vec<BreadcrumbDto>>> {
    let rows = sqlx::query_as::<_, BreadcrumbRow>(
        r#"
        WITH RECURSIVE ancestors(id, parent_id, name, depth) AS (
            SELECT id, parent_id, name, 0 FROM nodes WHERE id = $1 AND deleted_at IS NULL
            UNION ALL
            SELECT n.id, n.parent_id, n.name, a.depth + 1
            FROM nodes n
            JOIN ancestors a ON n.id = a.parent_id
            WHERE n.deleted_at IS NULL AND a.depth < 64
        )
        SELECT id, name, depth
        FROM ancestors
        ORDER BY depth DESC
        "#,
    )
    .bind(node_id)
    .fetch_all(&state.pool)
    .await?;

    if rows.is_empty() {
        return Err(AppError::NotFound("Item não encontrado".to_string()));
    }

    Ok(Json(
        rows.into_iter()
            .map(|r| BreadcrumbDto {
                id: r.id,
                name: r.name,
                depth: r.depth,
            })
            .collect(),
    ))
}

pub async fn get_folder_stats(
    State(state): State<AppState>,
    _auth: AuthUser,
    Path(folder_id): Path<Uuid>,
) -> AppResult<Json<FolderStatsDto>> {
    let stats: (i64, i64, i64) = sqlx::query_as(
        r#"
        WITH RECURSIVE sub(id, kind, size_bytes) AS (
            SELECT id, kind, size_bytes
            FROM nodes
            WHERE parent_id = $1 AND deleted_at IS NULL AND is_attachment = FALSE
            UNION ALL
            SELECT n.id, n.kind, n.size_bytes
            FROM nodes n
            JOIN sub s ON n.parent_id = s.id
            WHERE n.deleted_at IS NULL AND n.is_attachment = FALSE
        )
        SELECT
            COALESCE(SUM(CASE WHEN kind = 'file' THEN size_bytes ELSE 0 END), 0)::bigint,
            COUNT(*) FILTER (WHERE kind = 'file')::bigint,
            COUNT(*) FILTER (WHERE kind = 'folder')::bigint
        FROM sub
        "#,
    )
    .bind(folder_id)
    .fetch_one(&state.pool)
    .await?;

    Ok(Json(FolderStatsDto {
        folder_id,
        total_bytes: stats.0,
        file_count: stats.1,
        folder_count: stats.2,
    }))
}

/// Download/streaming (GET e HEAD) do Nível 4 com `ReaderStream` de **256 KiB**,
/// `ETag` (304) e `HTTP Range (206)`.
pub async fn download_node_content(
    State(state): State<AppState>,
    _auth: AuthUser,
    method: Method,
    Path(node_id): Path<Uuid>,
    headers: HeaderMap,
) -> AppResult<Response> {
    let meta = sqlx::query_as::<_, NodeContentMeta>(
        r#"
        SELECT storage_key, mime_type, blake3_hash, name
        FROM nodes
        WHERE id = $1 AND kind = 'file' AND deleted_at IS NULL
        "#,
    )
    .bind(node_id)
    .fetch_optional(&state.pool)
    .await?
    .ok_or_else(|| AppError::NotFound("Arquivo não encontrado".to_string()))?;

    let rel_key = meta
        .storage_key
        .ok_or_else(|| AppError::NotFound("Conteúdo físico ainda indisponível".to_string()))?;

    if let Some(ref hash) = meta.blake3_hash {
        let etag = format!("\"{hash}\"");
        if let Some(inm) = headers.get(IF_NONE_MATCH).and_then(|v| v.to_str().ok()) {
            if inm.trim() == etag {
                return Ok((
                    StatusCode::NOT_MODIFIED,
                    [(ETAG, etag), (CACHE_CONTROL, "private, no-cache".to_string())],
                )
                    .into_response());
            }
        }
    }

    let full_path = safe_join_storage(&state.config.storage_root, &rel_key)?;
    let mut file = match File::open(&full_path).await {
        Ok(f) => f,
        Err(err) if err.kind() == std::io::ErrorKind::NotFound => {
            return Err(AppError::NotFound(
                "Arquivo físico não localizado no storage".to_string(),
            ));
        }
        Err(err) => return Err(AppError::Io(err)),
    };
    let total_size = file.metadata().await?.len();

    let content_type = meta.mime_type.unwrap_or_else(|| {
        mime_guess::from_path(&meta.name)
            .first_or_octet_stream()
            .essence_str()
            .to_string()
    });

    if let Some(range_hdr) = headers.get(RANGE).and_then(|v| v.to_str().ok()) {
        if let Some((start, end)) = parse_byte_range(range_hdr, total_size) {
            let chunk_len = end - start + 1;

            let mut resp_headers = HeaderMap::new();
            resp_headers.insert(ACCEPT_RANGES, HeaderValue::from_static("bytes"));
            resp_headers.insert(CACHE_CONTROL, HeaderValue::from_static("private, no-cache"));
            resp_headers.insert(
                CONTENT_TYPE,
                HeaderValue::from_str(&content_type)
                    .unwrap_or_else(|_| HeaderValue::from_static("application/octet-stream")),
            );
            resp_headers.insert(CONTENT_LENGTH, HeaderValue::from(chunk_len));
            resp_headers.insert(
                CONTENT_RANGE,
                HeaderValue::from_str(&format!("bytes {start}-{end}/{total_size}"))
                    .map_err(|e| AppError::Internal(e.to_string()))?,
            );
            if let Some(hash) = meta.blake3_hash {
                if let Ok(val) = HeaderValue::from_str(&format!("\"{hash}\"")) {
                    resp_headers.insert(ETAG, val);
                }
            }

            if method == Method::HEAD {
                return Ok((StatusCode::PARTIAL_CONTENT, resp_headers, Body::empty()).into_response());
            }

            file.seek(SeekFrom::Start(start)).await?;
            let stream = ReaderStream::with_capacity(file.take(chunk_len), STREAM_CHUNK_BYTES);
            return Ok((StatusCode::PARTIAL_CONTENT, resp_headers, Body::from_stream(stream))
                .into_response());
        } else {
            return Ok((
                StatusCode::RANGE_NOT_SATISFIABLE,
                [(CONTENT_RANGE, format!("bytes */{total_size}"))],
            )
                .into_response());
        }
    }

    let mut resp_headers = HeaderMap::new();
    resp_headers.insert(ACCEPT_RANGES, HeaderValue::from_static("bytes"));
    resp_headers.insert(CACHE_CONTROL, HeaderValue::from_static("private, no-cache"));
    resp_headers.insert(
        CONTENT_TYPE,
        HeaderValue::from_str(&content_type)
            .unwrap_or_else(|_| HeaderValue::from_static("application/octet-stream")),
    );
    resp_headers.insert(CONTENT_LENGTH, HeaderValue::from(total_size));
    if let Some(hash) = meta.blake3_hash {
        if let Ok(val) = HeaderValue::from_str(&format!("\"{hash}\"")) {
            resp_headers.insert(ETAG, val);
        }
    }

    if method == Method::HEAD {
        return Ok((StatusCode::OK, resp_headers, Body::empty()).into_response());
    }

    let stream = ReaderStream::with_capacity(file, STREAM_CHUNK_BYTES);
    Ok((StatusCode::OK, resp_headers, Body::from_stream(stream)).into_response())
}

/// Serve previews imutáveis por hash BLAKE3 com:
/// - `If-None-Match` -> `304 Not Modified` (0 I/O de disco)
/// - Cache LRU em RAM de 32 MiB para `thumb.webp` quentes
/// - Normalização de hash hex para minúsculas
pub async fn get_thumbnail(
    State(state): State<AppState>,
    _auth: AuthUser,
    headers: HeaderMap,
    Path((hash_raw, variant)): Path<(String, String)>,
) -> AppResult<Response> {
    if hash_raw.len() != 64 || !hash_raw.chars().all(|c| c.is_ascii_hexdigit()) {
        return Err(AppError::BadRequest("Hash BLAKE3 inválido".to_string()));
    }
    let hash = hash_raw.to_ascii_lowercase();
    let filename = match variant.as_str() {
        "thumb" => "thumb.webp",
        "preview" => "preview.webp",
        _ => {
            return Err(AppError::BadRequest(
                "Variante inválida (esperado: thumb ou preview)".to_string(),
            ))
        }
    };

    let etag_val = format!("\"{hash}-{variant}\"");
    if let Some(inm) = headers.get(IF_NONE_MATCH).and_then(|v| v.to_str().ok()) {
        if inm.trim() == etag_val {
            return Ok((
                StatusCode::NOT_MODIFIED,
                [
                    (ETAG, etag_val),
                    (
                        CACHE_CONTROL,
                        "private, max-age=31536000, immutable".to_string(),
                    ),
                ],
            )
                .into_response());
        }
    }

    let cache_key = format!("{hash}:{variant}");
    let bytes: Bytes = if let Some(cached) = state.get_cached_thumb(&cache_key).await {
        cached
    } else {
        let prefix = &hash[..2];
        let path = state
            .config
            .storage_root
            .join("thumbnails")
            .join(prefix)
            .join(&hash)
            .join(filename);

        let raw = match tokio::fs::read(&path).await {
            Ok(b) => b,
            Err(err) if err.kind() == std::io::ErrorKind::NotFound => {
                return Err(AppError::NotFound("Preview ainda não gerado".to_string()));
            }
            Err(err) => return Err(AppError::Io(err)),
        };
        let shared = Bytes::from(raw);
        if variant == "thumb" {
            state.put_cached_thumb(cache_key, shared.clone()).await;
        }
        shared
    };

    let mut resp_headers = HeaderMap::new();
    resp_headers.insert(CONTENT_TYPE, HeaderValue::from_static("image/webp"));
    resp_headers.insert(CONTENT_LENGTH, HeaderValue::from(bytes.len()));
    resp_headers.insert(
        CACHE_CONTROL,
        HeaderValue::from_static("private, max-age=31536000, immutable"),
    );
    if let Ok(etag) = HeaderValue::from_str(&etag_val) {
        resp_headers.insert(ETAG, etag);
    }

    Ok((StatusCode::OK, resp_headers, Body::from(bytes)).into_response())
}

/// Lista propriedades globais, da pasta informada E herdadas de ancestrais (`inherit_to_subfolders = TRUE`).
pub async fn list_properties(
    State(state): State<AppState>,
    _auth: AuthUser,
    Query(q): Query<ListPropertiesQuery>,
) -> AppResult<Json<Vec<PropertyDefDto>>> {
    let defs = if let Some(folder_id) = q.scope_node_id {
        sqlx::query_as::<_, PropertyDefDto>(
            r#"
            WITH RECURSIVE ancestors(id, parent_id, depth) AS (
                SELECT id, parent_id, 0 FROM nodes WHERE id = $1 AND deleted_at IS NULL
                UNION ALL
                SELECT n.id, n.parent_id, a.depth + 1
                FROM nodes n
                JOIN ancestors a ON n.id = a.parent_id
                WHERE n.deleted_at IS NULL AND a.depth < 64
            )
            SELECT p.id, p.scope_node_id, p.inherit_to_subfolders, p.name, p.prop_type,
                   p.config, p.sort_order, p.version, p.created_at, p.updated_at
            FROM property_definitions p
            LEFT JOIN ancestors a ON p.scope_node_id = a.id
            WHERE p.deleted_at IS NULL
              AND (
                  p.scope_node_id IS NULL
                  OR a.depth = 0
                  OR (a.depth > 0 AND p.inherit_to_subfolders = TRUE)
              )
            ORDER BY COALESCE(a.depth, 9999) DESC, p.sort_order ASC, p.name ASC
            "#,
        )
        .bind(folder_id)
        .fetch_all(&state.pool)
        .await?
    } else {
        sqlx::query_as::<_, PropertyDefDto>(
            r#"
            SELECT id, scope_node_id, inherit_to_subfolders, name, prop_type, config, sort_order, version, created_at, updated_at
            FROM property_definitions
            WHERE deleted_at IS NULL AND scope_node_id IS NULL
            ORDER BY sort_order ASC, name ASC
            "#,
        )
        .fetch_all(&state.pool)
        .await?
    };

    Ok(Json(defs))
}

pub async fn create_property(
    State(state): State<AppState>,
    auth: AuthUser,
    Json(req): Json<CreatePropertyRequest>,
) -> AppResult<Json<PropertyDefDto>> {
    let id = Uuid::now_v7();
    let mut tx = state.pool.begin().await?;

    let def = sqlx::query_as::<_, PropertyDefDto>(
        r#"
        INSERT INTO property_definitions (id, scope_node_id, inherit_to_subfolders, name, prop_type, config, sort_order)
        VALUES ($1, $2, $3, $4, $5, $6, $7)
        RETURNING id, scope_node_id, inherit_to_subfolders, name, prop_type, config, sort_order, version, created_at, updated_at
        "#,
    )
    .bind(id)
    .bind(req.scope_node_id)
    .bind(req.inherit_to_subfolders)
    .bind(req.name.trim())
    .bind(req.prop_type.trim())
    .bind(&req.config)
    .bind(req.sort_order)
    .fetch_one(&mut *tx)
    .await?;

    append_sync_event(
        &mut tx,
        "property_definition",
        def.id,
        "upsert",
        SERVER_OP_SCHEMA_VERSION,
        serde_json::to_value(&def).unwrap_or_else(|_| json!({})),
        Some(auth.device_id),
    )
    .await?;

    tx.commit().await?;
    Ok(Json(def))
}

pub fn safe_join_storage(root: &std::path::Path, rel: &str) -> AppResult<PathBuf> {
    let rel_path = std::path::Path::new(rel);
    if rel_path.is_absolute()
        || rel_path
            .components()
            .any(|c| matches!(c, std::path::Component::ParentDir))
    {
        return Err(AppError::BadRequest(
            "Caminho de storage inválido".to_string(),
        ));
    }
    Ok(root.join(rel_path))
}

pub fn parse_byte_range(header: &str, total_size: u64) -> Option<(u64, u64)> {
    if total_size == 0 {
        return None;
    }
    let spec = header.strip_prefix("bytes=")?;
    let first = spec.split(',').next()?.trim();
    let (start_s, end_s) = first.split_once('-')?;

    if start_s.is_empty() {
        let suffix: u64 = end_s.parse().ok()?;
        if suffix == 0 {
            return None;
        }
        let start = total_size.saturating_sub(suffix);
        return Some((start, total_size - 1));
    }

    let start: u64 = start_s.parse().ok()?;
    if start >= total_size {
        return None;
    }
    let end = if end_s.is_empty() {
        total_size - 1
    } else {
        end_s.parse::<u64>().ok()?.min(total_size - 1)
    };
    if start > end {
        return None;
    }
    Some((start, end))
}
