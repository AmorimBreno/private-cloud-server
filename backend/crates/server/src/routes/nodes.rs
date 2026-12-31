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
use cloud_core::models::{
    ActivityEventDto, BreadcrumbDto, FolderStatsDto, NodeDto, NodesPageDto, PatchField,
};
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
use crate::routes::system::record_activity;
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
    preview_size_bytes: Option<i64>,
    thumb_size_bytes: Option<i64>,
    blake3_hash: Option<String>,
    processing_state: String,
    thumbhash: Option<String>,
    width: Option<i32>,
    height: Option<i32>,
    duration_ms: Option<i64>,
    page_count: Option<i32>,
    taken_at: Option<DateTime<Utc>>,
    gps_lat: Option<f64>,
    gps_lng: Option<f64>,
    location_name: Option<String>,
    created_by_device_name: Option<String>,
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
            preview_size_bytes: r.preview_size_bytes,
            thumb_size_bytes: r.thumb_size_bytes,
            blake3_hash: r.blake3_hash,
            processing_state: r.processing_state,
            thumbhash: r.thumbhash,
            width: r.width,
            height: r.height,
            duration_ms: r.duration_ms,
            page_count: r.page_count,
            taken_at: r.taken_at,
            gps_lat: r.gps_lat,
            gps_lng: r.gps_lng,
            location_name: r.location_name,
            created_by_device_name: r.created_by_device_name,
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

#[derive(Debug, Serialize, Deserialize)]
struct GalleryCursor {
    ts: DateTime<Utc>,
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
    /// `default` | `name` | `updated_at` | `size_bytes` | `taken_at`
    pub sort_by: Option<String>,
    /// `asc` | `desc`
    pub sort_dir: Option<String>,
    /// Modo Galeria: retorna apenas imagens e vídeos (usa índice `idx_nodes_parent_gallery`).
    #[serde(default)]
    pub media_only: bool,
    /// Filtro opcional por tipo (`folder` | `file`)
    pub kind: Option<String>,
    /// Prefixo MIME opcional (ex.: `image/`, `video/`, `application/pdf`)
    pub mime_prefix: Option<String>,
    /// Offset usado apenas quando ordenação customizada ou filtros extras estão ativos.
    #[serde(default)]
    pub offset: i64,
}

#[derive(Debug, Deserialize)]
pub struct CopyNodeRequest {
    pub target_parent_id: Option<Uuid>,
    pub new_name: Option<String>,
}

#[derive(Debug, FromRow)]
struct ActivityRow {
    id: Uuid,
    entity_type: String,
    entity_id: Uuid,
    device_id: Option<Uuid>,
    device_name: String,
    action: String,
    details: Value,
    created_at: DateTime<Utc>,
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

fn decode_gallery_cursor(raw: &str) -> AppResult<GalleryCursor> {
    let bytes = URL_SAFE_NO_PAD
        .decode(raw)
        .map_err(|_| AppError::BadRequest("Cursor de galeria inválido".to_string()))?;
    serde_json::from_slice(&bytes)
        .map_err(|_| AppError::BadRequest("Cursor de galeria corrompido".to_string()))
}

fn encode_gallery_cursor(node: &NodeDto) -> String {
    let c = GalleryCursor {
        ts: node.taken_at.unwrap_or(node.created_at),
        id: node.id,
    };
    let bytes = serde_json::to_vec(&c).unwrap_or_default();
    URL_SAFE_NO_PAD.encode(bytes)
}

/// Caminho rápido O(1) para o Modo Galeria (`media_only=true`) com cursor keyset sobre
/// `idx_nodes_parent_gallery (parent_id, COALESCE(taken_at, created_at) DESC, id ASC)`.
async fn list_nodes_gallery_keyset(
    state: &AppState,
    query: &ListNodesQuery,
    limit: i64,
    fetch_limit: i64,
) -> AppResult<Json<NodesPageDto>> {
    let cursor = match query.cursor.as_deref() {
        Some(raw) if !raw.is_empty() => Some(decode_gallery_cursor(raw)?),
        _ => None,
    };

    let parent_clause = if query.parent_id.is_some() {
        "n.parent_id = $1"
    } else {
        "n.parent_id IS NULL"
    };

    let mut rows = if let Some(cur) = cursor {
        let sql = format!(
            r#"
            SELECT
                n.id, n.parent_id, n.kind, n.name, n.mime_type, n.size_bytes,
                n.preview_size_bytes, n.thumb_size_bytes, n.blake3_hash, n.processing_state,
                n.thumbhash, n.width, n.height, n.duration_ms, n.page_count,
                n.taken_at, n.gps_lat, n.gps_lng, n.location_name, n.created_by_device_name,
                n.has_preview, n.has_higher_quality,
                n.is_attachment, n.is_pinned, n.pinned_order, n.folder_style,
                n.extracted_metadata, n.custom_props, n.version, n.last_opened_at,
                n.created_at, n.updated_at, n.deleted_at,
                0::bigint AS item_count,
                ARRAY[]::TEXT[] AS preview_hashes
            FROM nodes n
            WHERE n.deleted_at IS NULL
              AND n.is_attachment = FALSE
              AND n.kind = 'file'
              AND (n.mime_type LIKE 'image/%' OR n.mime_type LIKE 'video/%')
              AND {parent_clause}
              AND (
                  COALESCE(n.taken_at, n.created_at) < $2
                  OR (COALESCE(n.taken_at, n.created_at) = $2 AND n.id > $3)
              )
            ORDER BY COALESCE(n.taken_at, n.created_at) DESC, n.id ASC
            LIMIT $4
            "#
        );
        sqlx::query_as::<_, NodeRow>(&sql)
            .bind(query.parent_id)
            .bind(cur.ts)
            .bind(cur.id)
            .bind(fetch_limit)
            .fetch_all(&state.pool)
            .await?
    } else {
        let sql = format!(
            r#"
            SELECT
                n.id, n.parent_id, n.kind, n.name, n.mime_type, n.size_bytes,
                n.preview_size_bytes, n.thumb_size_bytes, n.blake3_hash, n.processing_state,
                n.thumbhash, n.width, n.height, n.duration_ms, n.page_count,
                n.taken_at, n.gps_lat, n.gps_lng, n.location_name, n.created_by_device_name,
                n.has_preview, n.has_higher_quality,
                n.is_attachment, n.is_pinned, n.pinned_order, n.folder_style,
                n.extracted_metadata, n.custom_props, n.version, n.last_opened_at,
                n.created_at, n.updated_at, n.deleted_at,
                0::bigint AS item_count,
                ARRAY[]::TEXT[] AS preview_hashes
            FROM nodes n
            WHERE n.deleted_at IS NULL
              AND n.is_attachment = FALSE
              AND n.kind = 'file'
              AND (n.mime_type LIKE 'image/%' OR n.mime_type LIKE 'video/%')
              AND {parent_clause}
            ORDER BY COALESCE(n.taken_at, n.created_at) DESC, n.id ASC
            LIMIT $2
            "#
        );
        sqlx::query_as::<_, NodeRow>(&sql)
            .bind(query.parent_id)
            .bind(fetch_limit)
            .fetch_all(&state.pool)
            .await?
    };

    let has_more = rows.len() as i64 > limit;
    if has_more {
        rows.truncate(limit as usize);
    }
    let items: Vec<NodeDto> = rows.into_iter().map(NodeDto::from).collect();
    let next_cursor = if has_more {
        items.last().map(encode_gallery_cursor)
    } else {
        None
    };

    Ok(Json(NodesPageDto {
        items,
        next_cursor,
        has_more,
    }))
}

/// Lista itens de uma pasta com paginação keyset (`limit` default 200, máx 500),
/// queries separadas `IS NULL` vs `= $1` e `LATERAL` em Index-Only Scan.
/// Suporta também Modo Galeria (`media_only=true`) e ordenação/filtros opcionais.
pub async fn list_nodes(
    State(state): State<AppState>,
    _auth: AuthUser,
    Query(query): Query<ListNodesQuery>,
) -> AppResult<Json<NodesPageDto>> {
    let limit = query.limit.clamp(1, 500);
    let fetch_limit = limit + 1;

    // Modo Galeria padrão (sem sort customizado / offset): Keyset O(1) em idx_nodes_parent_gallery!
    let is_pure_gallery = query.media_only
        && query.kind.is_none()
        && query.mime_prefix.is_none()
        && query.offset == 0
        && !query.include_attachments
        && query
            .sort_by
            .as_deref()
            .is_none_or(|s| s.is_empty() || s == "default" || s == "taken_at")
        && !query
            .sort_dir
            .as_deref()
            .is_some_and(|s| s.eq_ignore_ascii_case("asc"));

    if is_pure_gallery {
        return list_nodes_gallery_keyset(&state, &query, limit, fetch_limit).await;
    }

    let has_custom_query = query.media_only
        || query.kind.is_some()
        || query.mime_prefix.is_some()
        || query
            .sort_by
            .as_deref()
            .is_some_and(|s| !s.is_empty() && s != "default")
        || query
            .sort_dir
            .as_deref()
            .is_some_and(|s| s.eq_ignore_ascii_case("desc"))
        || query.offset > 0;

    if has_custom_query {
        return list_nodes_filtered(&state, &query, limit, fetch_limit).await;
    }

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
                    n.preview_size_bytes, n.thumb_size_bytes, n.blake3_hash, n.processing_state,
                    n.thumbhash, n.width, n.height, n.duration_ms, n.page_count,
                    n.taken_at, n.gps_lat, n.gps_lng, n.location_name, n.created_by_device_name,
                    n.has_preview, n.has_higher_quality,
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
                    n.preview_size_bytes, n.thumb_size_bytes, n.blake3_hash, n.processing_state,
                    n.thumbhash, n.width, n.height, n.duration_ms, n.page_count,
                    n.taken_at, n.gps_lat, n.gps_lng, n.location_name, n.created_by_device_name,
                    n.has_preview, n.has_higher_quality,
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
                    n.preview_size_bytes, n.thumb_size_bytes, n.blake3_hash, n.processing_state,
                    n.thumbhash, n.width, n.height, n.duration_ms, n.page_count,
                    n.taken_at, n.gps_lat, n.gps_lng, n.location_name, n.created_by_device_name,
                    n.has_preview, n.has_higher_quality,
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
                    n.preview_size_bytes, n.thumb_size_bytes, n.blake3_hash, n.processing_state,
                    n.thumbhash, n.width, n.height, n.duration_ms, n.page_count,
                    n.taken_at, n.gps_lat, n.gps_lng, n.location_name, n.created_by_device_name,
                    n.has_preview, n.has_higher_quality,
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

async fn list_nodes_filtered(
    state: &AppState,
    query: &ListNodesQuery,
    limit: i64,
    fetch_limit: i64,
) -> AppResult<Json<NodesPageDto>> {
    let sort_key = match query.sort_by.as_deref() {
        Some("name") => "name",
        Some("updated_at") => "updated_at",
        Some("size_bytes") => "size_bytes",
        Some("taken_at") => "taken_at",
        _ if query.media_only => "taken_at",
        _ => "default",
    };
    let desc = match query.sort_dir.as_deref() {
        Some(d) if d.eq_ignore_ascii_case("desc") => true,
        Some(d) if d.eq_ignore_ascii_case("asc") => false,
        _ => matches!(sort_key, "updated_at" | "size_bytes" | "taken_at"),
    };

    let order_clause = match (sort_key, desc) {
        ("name", false) => "n.kind DESC, n.name ASC, n.id ASC",
        ("name", true) => "n.kind DESC, n.name DESC, n.id DESC",
        ("updated_at", false) => "n.kind DESC, n.updated_at ASC, n.id ASC",
        ("updated_at", true) => "n.kind DESC, n.updated_at DESC, n.id DESC",
        ("size_bytes", false) => "n.kind DESC, n.size_bytes ASC, n.id ASC",
        ("size_bytes", true) => "n.kind DESC, n.size_bytes DESC, n.id DESC",
        ("taken_at", false) => "COALESCE(n.taken_at, n.created_at) ASC, n.id ASC",
        ("taken_at", true) => "COALESCE(n.taken_at, n.created_at) DESC, n.id ASC",
        (_, false) => "n.kind DESC, n.name ASC, n.id ASC",
        (_, true) => "n.kind DESC, n.name DESC, n.id DESC",
    };

    let parent_clause = if query.parent_id.is_some() {
        "n.parent_id = $1"
    } else {
        "n.parent_id IS NULL"
    };
    let mime_like = query
        .mime_prefix
        .as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(|p| format!("{p}%"));
    let offset = query.offset.max(0);

    let sql = format!(
        r#"
        SELECT
            n.id, n.parent_id, n.kind, n.name, n.mime_type, n.size_bytes,
            n.preview_size_bytes, n.thumb_size_bytes, n.blake3_hash, n.processing_state,
            n.thumbhash, n.width, n.height, n.duration_ms, n.page_count,
            n.taken_at, n.gps_lat, n.gps_lng, n.location_name, n.created_by_device_name,
            n.has_preview, n.has_higher_quality,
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
          AND {parent_clause}
          AND ($2 = TRUE OR n.is_attachment = FALSE)
          AND ($3::text IS NULL OR n.kind = $3)
          AND ($4 = FALSE OR (n.kind = 'file' AND (n.mime_type LIKE 'image/%' OR n.mime_type LIKE 'video/%')))
          AND ($5::text IS NULL OR n.mime_type LIKE $5)
        ORDER BY {order_clause}
        LIMIT $6 OFFSET $7
        "#
    );

    let mut rows = sqlx::query_as::<_, NodeRow>(&sql)
        .bind(query.parent_id)
        .bind(query.include_attachments)
        .bind(query.kind.as_deref())
        .bind(query.media_only)
        .bind(mime_like.as_deref())
        .bind(fetch_limit)
        .bind(offset)
        .fetch_all(&state.pool)
        .await?;

    let has_more = rows.len() as i64 > limit;
    if has_more {
        rows.truncate(limit as usize);
    }

    Ok(Json(NodesPageDto {
        items: rows.into_iter().map(NodeDto::from).collect(),
        next_cursor: None,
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
            n.preview_size_bytes, n.thumb_size_bytes, n.blake3_hash, n.processing_state,
            n.thumbhash, n.width, n.height, n.duration_ms, n.page_count,
            n.taken_at, n.gps_lat, n.gps_lng, n.location_name, n.created_by_device_name,
            n.has_preview, n.has_higher_quality,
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

    let device_name: String = sqlx::query_scalar("SELECT name FROM devices WHERE id = $1")
        .bind(auth.device_id)
        .fetch_optional(&mut *tx)
        .await?
        .unwrap_or_else(|| "Dispositivo".to_string());

    let row = sqlx::query_as::<_, NodeRow>(
        r#"
        INSERT INTO nodes (
            id, parent_id, kind, name, folder_style, processing_state,
            created_by_device_id, created_by_device_name
        )
        VALUES ($1, $2, 'folder', $3, $4, 'ready', $5, $6)
        RETURNING
            id, parent_id, kind, name, mime_type, size_bytes,
            preview_size_bytes, thumb_size_bytes, blake3_hash, processing_state,
            thumbhash, width, height, duration_ms, page_count,
            taken_at, gps_lat, gps_lng, location_name, created_by_device_name,
            has_preview, has_higher_quality,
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
    .bind(auth.device_id)
    .bind(&device_name)
    .fetch_one(&mut *tx)
    .await?;

    let dto = NodeDto::from(row);
    let _ = record_activity(
        &mut tx,
        "node",
        dto.id,
        Some(auth.device_id),
        "created",
        json!({ "kind": "folder", "name": dto.name }),
    )
    .await;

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
            n.preview_size_bytes, n.thumb_size_bytes, n.blake3_hash, n.processing_state,
            n.thumbhash, n.width, n.height, n.duration_ms, n.page_count,
            n.taken_at, n.gps_lat, n.gps_lng, n.location_name, n.created_by_device_name,
            n.has_preview, n.has_higher_quality,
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
    let activity_action = if is_moving && next_parent != current_parent_id {
        "moved"
    } else if req.name.is_some() {
        "renamed"
    } else {
        "updated"
    };
    let _ = record_activity(
        &mut tx,
        "node",
        dto.id,
        Some(auth.device_id),
        activity_action,
        json!({ "name": dto.name, "parent_id": dto.parent_id }),
    )
    .await;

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

    let _ = record_activity(
        &mut tx,
        "node",
        node_id,
        Some(auth.device_id),
        "deleted",
        json!({ "cascaded_descendants": cascade_count }),
    )
    .await;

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
            n.preview_size_bytes, n.thumb_size_bytes, n.blake3_hash, n.processing_state,
            n.thumbhash, n.width, n.height, n.duration_ms, n.page_count,
            n.taken_at, n.gps_lat, n.gps_lng, n.location_name, n.created_by_device_name,
            n.has_preview, n.has_higher_quality,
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

    let _ = record_activity(
        &mut tx,
        "node",
        node_id,
        Some(auth.device_id),
        "restored",
        json!({ "restored_descendants": restored_children, "moved_to_root": move_to_root }),
    )
    .await;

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

/// Copia arquivo ou subárvore de pasta (até 500 itens) para outra pasta:
/// - Arquivos físicos são duplicados atomicamente (`.part` -> rename)
/// - Reaproveita `blake3_hash`, thumbnails e metadados instantaneamente (sem reprocessar mídia!)
pub async fn copy_node(
    State(state): State<AppState>,
    auth: AuthUser,
    Path(source_id): Path<Uuid>,
    Json(req): Json<CopyNodeRequest>,
) -> AppResult<Json<NodeDto>> {
    #[derive(Debug, FromRow)]
    struct CopySourceRow {
        id: Uuid,
        parent_id: Option<Uuid>,
        kind: String,
        name: String,
        mime_type: Option<String>,
        size_bytes: i64,
        preview_size_bytes: Option<i64>,
        thumb_size_bytes: Option<i64>,
        storage_key: Option<String>,
        blake3_hash: Option<String>,
        processing_state: String,
        thumbhash: Option<String>,
        width: Option<i32>,
        height: Option<i32>,
        duration_ms: Option<i64>,
        page_count: Option<i32>,
        taken_at: Option<DateTime<Utc>>,
        gps_lat: Option<f64>,
        gps_lng: Option<f64>,
        location_name: Option<String>,
        has_preview: bool,
        has_higher_quality: bool,
        is_attachment: bool,
        folder_style: Value,
        extracted_metadata: Value,
        custom_props: Value,
        #[allow(dead_code)]
        depth: i32,
    }

    let items = sqlx::query_as::<_, CopySourceRow>(
        r#"
        WITH RECURSIVE sub AS (
            SELECT
                id, parent_id, kind, name, mime_type, size_bytes, preview_size_bytes,
                thumb_size_bytes, storage_key, blake3_hash, processing_state, thumbhash,
                width, height, duration_ms, page_count, taken_at, gps_lat, gps_lng,
                location_name, has_preview, has_higher_quality, is_attachment,
                folder_style, extracted_metadata, custom_props, 0 AS depth
            FROM nodes
            WHERE id = $1 AND deleted_at IS NULL
            UNION ALL
            SELECT
                n.id, n.parent_id, n.kind, n.name, n.mime_type, n.size_bytes, n.preview_size_bytes,
                n.thumb_size_bytes, n.storage_key, n.blake3_hash, n.processing_state, n.thumbhash,
                n.width, n.height, n.duration_ms, n.page_count, n.taken_at, n.gps_lat, n.gps_lng,
                n.location_name, n.has_preview, n.has_higher_quality, n.is_attachment,
                n.folder_style, n.extracted_metadata, n.custom_props, s.depth + 1
            FROM nodes n
            JOIN sub s ON n.parent_id = s.id
            WHERE n.deleted_at IS NULL AND s.depth < 32
        )
        SELECT * FROM sub ORDER BY depth ASC LIMIT 501
        "#,
    )
    .bind(source_id)
    .fetch_all(&state.pool)
    .await?;

    if items.is_empty() {
        return Err(AppError::NotFound("Item de origem não encontrado".to_string()));
    }
    if items.len() > 500 {
        return Err(AppError::BadRequest(
            "Pasta muito grande para cópia síncrona (limite: 500 itens por operação)".to_string(),
        ));
    }

    let target_parent_id = req.target_parent_id;
    if let Some(pid) = target_parent_id {
        if items.iter().any(|i| i.id == pid) {
            return Err(AppError::BadRequest(
                "Não é possível copiar uma pasta para dentro dela mesma".to_string(),
            ));
        }
        let parent_kind: Option<String> = sqlx::query_scalar(
            "SELECT kind FROM nodes WHERE id = $1 AND deleted_at IS NULL",
        )
        .bind(pid)
        .fetch_optional(&state.pool)
        .await?;
        if parent_kind.as_deref() != Some("folder") {
            return Err(AppError::BadRequest(
                "Pasta de destino inexistente".to_string(),
            ));
        }
    }

    let mut id_map = std::collections::HashMap::<Uuid, Uuid>::with_capacity(items.len());
    for item in &items {
        id_map.insert(item.id, Uuid::now_v7());
    }

    // Copia arquivos físicos fora da transação SQL (mantém lock do Postgres mínimo!)
    let now = Utc::now();
    let mut new_storage_keys = std::collections::HashMap::<Uuid, String>::new();
    let mut created_files: Vec<PathBuf> = Vec::new();
    for item in &items {
        if item.kind == "file" {
            if let Some(ref src_key) = item.storage_key {
                let new_id = id_map[&item.id];
                let src_path = safe_join_storage(&state.config.storage_root, src_key)?;
                let slug = sanitize_copy_slug(&item.name);
                let dst_key = format!("files/{}/{}_{}", now.format("%Y/%m"), new_id, slug);
                let dst_path = state.config.storage_root.join(&dst_key);
                if let Some(parent_dir) = dst_path.parent() {
                    tokio::fs::create_dir_all(parent_dir).await?;
                }
                let mut tmp_os = dst_path.as_os_str().to_os_string();
                tmp_os.push(".part");
                let tmp_path = PathBuf::from(tmp_os);
                if let Err(e) = tokio::fs::copy(&src_path, &tmp_path).await {
                    let _ = tokio::fs::remove_file(&tmp_path).await;
                    for p in &created_files {
                        let _ = tokio::fs::remove_file(p).await;
                    }
                    return Err(AppError::Io(e));
                }
                tokio::fs::rename(&tmp_path, &dst_path).await?;
                created_files.push(dst_path);
                new_storage_keys.insert(new_id, dst_key);
            }
        }
    }

    let mut tx = state.pool.begin().await?;
    let device_name: String = sqlx::query_scalar("SELECT name FROM devices WHERE id = $1")
        .bind(auth.device_id)
        .fetch_optional(&mut *tx)
        .await?
        .unwrap_or_else(|| "Dispositivo".to_string());

    let root_new_id = id_map[&source_id];
    for item in &items {
        let new_id = id_map[&item.id];
        let new_parent = if item.id == source_id {
            target_parent_id
        } else {
            item.parent_id.and_then(|old_p| id_map.get(&old_p).copied())
        };
        let new_name = if item.id == source_id {
            req.new_name
                .as_deref()
                .map(str::trim)
                .filter(|s| !s.is_empty())
                .map(ToOwned::to_owned)
                .unwrap_or_else(|| {
                    if target_parent_id == item.parent_id {
                        make_copy_name(&item.name)
                    } else {
                        item.name.clone()
                    }
                })
        } else {
            item.name.clone()
        };
        let storage_key = new_storage_keys.get(&new_id).cloned();

        sqlx::query(
            r#"
            INSERT INTO nodes (
                id, parent_id, kind, name, mime_type, size_bytes, preview_size_bytes,
                thumb_size_bytes, storage_key, blake3_hash, processing_state, thumbhash,
                width, height, duration_ms, page_count, taken_at, gps_lat, gps_lng,
                location_name, created_by_device_id, created_by_device_name,
                has_preview, has_higher_quality, is_attachment, folder_style,
                extracted_metadata, custom_props
            )
            VALUES (
                $1, $2, $3, $4, $5, $6, $7,
                $8, $9, $10, $11, $12,
                $13, $14, $15, $16, $17, $18, $19,
                $20, $21, $22,
                $23, $24, $25, $26,
                $27, $28
            )
            "#,
        )
        .bind(new_id)
        .bind(new_parent)
        .bind(&item.kind)
        .bind(&new_name)
        .bind(&item.mime_type)
        .bind(item.size_bytes)
        .bind(item.preview_size_bytes)
        .bind(item.thumb_size_bytes)
        .bind(&storage_key)
        .bind(&item.blake3_hash)
        .bind(&item.processing_state)
        .bind(&item.thumbhash)
        .bind(item.width)
        .bind(item.height)
        .bind(item.duration_ms)
        .bind(item.page_count)
        .bind(item.taken_at)
        .bind(item.gps_lat)
        .bind(item.gps_lng)
        .bind(&item.location_name)
        .bind(auth.device_id)
        .bind(&device_name)
        .bind(item.has_preview)
        .bind(item.has_higher_quality)
        .bind(item.is_attachment)
        .bind(&item.folder_style)
        .bind(&item.extracted_metadata)
        .bind(&item.custom_props)
        .execute(&mut *tx)
        .await?;

        append_sync_event(
            &mut tx,
            "node",
            new_id,
            "upsert",
            SERVER_OP_SCHEMA_VERSION,
            json!({
                "id": new_id,
                "parent_id": new_parent,
                "kind": item.kind,
                "name": new_name,
                "size_bytes": item.size_bytes,
                "blake3_hash": item.blake3_hash,
                "has_preview": item.has_preview,
                "copied_from": item.id,
            }),
            Some(auth.device_id),
        )
        .await?;
    }

    let _ = record_activity(
        &mut tx,
        "node",
        root_new_id,
        Some(auth.device_id),
        "copied",
        json!({ "source_id": source_id, "copied_items": items.len() }),
    )
    .await;

    tx.commit().await?;

    let root_dto = fetch_node_dto_by_id(&state.pool, root_new_id)
        .await?
        .ok_or_else(|| AppError::Internal("Falha ao carregar item copiado".to_string()))?;
    Ok(Json(root_dto))
}

/// Timeline "Atividade" no painel de Propriedades / Detalhes da foto.
pub async fn list_node_activity(
    State(state): State<AppState>,
    _auth: AuthUser,
    Path(node_id): Path<Uuid>,
) -> AppResult<Json<Vec<ActivityEventDto>>> {
    let rows = sqlx::query_as::<_, ActivityRow>(
        r#"
        SELECT id, entity_type, entity_id, device_id, device_name, action, details, created_at
        FROM activity_events
        WHERE entity_type = 'node' AND entity_id = $1
        ORDER BY created_at DESC
        LIMIT 50
        "#,
    )
    .bind(node_id)
    .fetch_all(&state.pool)
    .await?;

    Ok(Json(
        rows.into_iter()
            .map(|r| ActivityEventDto {
                id: r.id,
                entity_type: r.entity_type,
                entity_id: r.entity_id,
                device_id: r.device_id,
                device_name: r.device_name,
                action: r.action,
                details: r.details,
                created_at: r.created_at,
            })
            .collect(),
    ))
}

fn make_copy_name(name: &str) -> String {
    let p = std::path::Path::new(name);
    match (
        p.file_stem().and_then(|s| s.to_str()),
        p.extension().and_then(|s| s.to_str()),
    ) {
        (Some(stem), Some(ext)) if !stem.is_empty() && !ext.is_empty() => {
            format!("{stem} (cópia).{ext}")
        }
        _ => format!("{name} (cópia)"),
    }
}

fn sanitize_copy_slug(filename: &str) -> String {
    let p = std::path::Path::new(filename);
    let clean = |s: &str, max_len: usize| -> String {
        s.chars()
            .map(|c| {
                if c.is_ascii_alphanumeric() || c == '-' || c == '_' {
                    c
                } else {
                    '_'
                }
            })
            .take(max_len)
            .collect()
    };
    let stem = clean(
        p.file_stem().and_then(|s| s.to_str()).unwrap_or("file"),
        64,
    );
    let stem = if stem.trim_matches('_').is_empty() {
        "file".to_string()
    } else {
        stem
    };
    match p
        .extension()
        .and_then(|s| s.to_str())
        .map(|e| clean(e, 16))
        .filter(|e| !e.is_empty())
    {
        Some(ext) => format!("{stem}.{ext}"),
        None => stem,
    }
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

/// Renderiza e cacheia sob demanda uma página específica (`1..=60`) de um arquivo PDF em WebP
/// para o bloco `pdf` embutido em Anotações e o leitor em tela cheia.
pub async fn get_pdf_page(
    State(state): State<AppState>,
    _auth: AuthUser,
    headers: HeaderMap,
    Path((node_id, page)): Path<(Uuid, i32)>,
) -> AppResult<Response> {
    if !(1..=200).contains(&page) {
        return Err(AppError::BadRequest(
            "Número da página deve estar entre 1 e 200".to_string(),
        ));
    }

    type PdfNodeRow = (Option<String>, Option<String>, Option<String>, Option<i32>);
    let row: Option<PdfNodeRow> =
        sqlx::query_as(
            "SELECT storage_key, mime_type, blake3_hash, page_count FROM nodes WHERE id = $1 AND kind = 'file' AND deleted_at IS NULL",
        )
        .bind(node_id)
        .fetch_optional(&state.pool)
        .await?;

    let (Some(storage_key), mime_type, blake3_hash, page_count) =
        row.ok_or_else(|| AppError::NotFound("Arquivo PDF não encontrado".to_string()))?
    else {
        return Err(AppError::NotFound("Arquivo sem conteúdo físico".to_string()));
    };

    if mime_type.as_deref() != Some("application/pdf") && !storage_key.to_ascii_lowercase().ends_with(".pdf") {
        return Err(AppError::BadRequest("O arquivo informado não é um PDF".to_string()));
    }
    if let Some(total) = page_count {
        if page > total {
            return Err(AppError::NotFound(format!(
                "Página {page} fora do intervalo (total: {total})"
            )));
        }
    }

    let hash_key = blake3_hash
        .filter(|h| h.len() == 64 && h.bytes().all(|b| b.is_ascii_hexdigit()))
        .unwrap_or_else(|| node_id.simple().to_string());
    let etag_val = format!("\"{hash_key}-p{page}\"");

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

    let prefix = &hash_key[..2];
    let page_path = state
        .config
        .storage_root
        .join("thumbnails")
        .join(prefix)
        .join(&hash_key)
        .join(format!("page_{page}.webp"));

    let cache_key = format!("{hash_key}:p{page}");
    let bytes = if let Some(cached) = state.get_cached_thumb(&cache_key).await {
        cached
    } else if tokio::fs::try_exists(&page_path).await.unwrap_or(false) {
        let raw = tokio::fs::read(&page_path).await?;
        let shared = Bytes::from(raw);
        state.put_cached_thumb(cache_key, shared.clone()).await;
        shared
    } else {
        let pdf_full = safe_join_storage(&state.config.storage_root, &storage_key)?;
        let dest_clone = page_path.clone();
        // Usa o semáforo de mídia para impedir explosão de RAM se 20 páginas forem pedidas ao mesmo tempo
        let _permit = state
            .media_semaphore
            .clone()
            .acquire_owned()
            .await
            .map_err(|_| AppError::ServiceUnavailable("Worker ocupado".to_string()))?;

        tokio::task::spawn_blocking(move || {
            crate::worker::media::render_pdf_page_webp(&pdf_full, &dest_clone, page)
        })
        .await
        .map_err(|e| AppError::Internal(e.to_string()))?
        .map_err(AppError::NotFound)?;

        let raw = tokio::fs::read(&page_path).await?;
        let shared = Bytes::from(raw);
        state.put_cached_thumb(cache_key, shared.clone()).await;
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
