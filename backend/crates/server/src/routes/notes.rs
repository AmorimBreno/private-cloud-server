use axum::extract::{Path, Query, State};
use axum::Json;
use chrono::{DateTime, Utc};
use cloud_core::SERVER_OP_SCHEMA_VERSION;
use serde::{Deserialize, Serialize};
use serde_json::{json, Value};
use sqlx::FromRow;
use uuid::Uuid;

use crate::auth::AuthUser;
use crate::error::{AppError, AppResult};
use crate::state::AppState;
use crate::sync_log::append_sync_event;

#[derive(Debug, Serialize, FromRow)]
pub struct NoteDto {
    pub id: Uuid,
    pub parent_note_id: Option<Uuid>,
    pub kind: String,
    pub title: String,
    pub icon: Option<String>,
    pub cover_node_id: Option<Uuid>,
    pub is_pinned: bool,
    pub version: i64,
    pub last_opened_at: Option<DateTime<Utc>>,
    pub created_at: DateTime<Utc>,
    pub updated_at: DateTime<Utc>,
}

#[derive(Debug, Serialize, FromRow)]
pub struct NoteBlockDto {
    pub id: Uuid,
    pub note_id: Uuid,
    pub parent_block_id: Option<Uuid>,
    pub sort_key: String,
    pub block_type: String,
    pub content: Value,
    pub version: i64,
    pub updated_at: DateTime<Utc>,
}

#[derive(Debug, Serialize, FromRow)]
pub struct EntityLinkDto {
    pub id: Uuid,
    pub source_type: String,
    pub source_id: Uuid,
    pub target_type: String,
    pub target_id: Uuid,
    pub relation_type: String,
    pub metadata: Value,
    pub created_at: DateTime<Utc>,
}

#[derive(Debug, Deserialize)]
pub struct CreateNoteRequest {
    pub id: Option<Uuid>,
    pub parent_note_id: Option<Uuid>,
    #[serde(default = "default_note_kind")]
    pub kind: String,
    pub title: String,
    pub icon: Option<String>,
    pub cover_node_id: Option<Uuid>,
}

#[derive(Debug, Deserialize)]
pub struct UpsertBlockRequest {
    pub id: Option<Uuid>,
    pub parent_block_id: Option<Uuid>,
    pub sort_key: String,
    pub block_type: String,
    #[serde(default = "default_empty_obj")]
    pub content: Value,
    pub base_version: Option<i64>,
}

#[derive(Debug, Deserialize)]
pub struct CreateLinkRequest {
    pub source_type: String,
    pub source_id: Uuid,
    pub target_type: String,
    pub target_id: Uuid,
    #[serde(default = "default_relation")]
    pub relation_type: String,
    #[serde(default = "default_empty_obj")]
    pub metadata: Value,
}

#[derive(Debug, Deserialize)]
pub struct LinksQuery {
    pub entity_type: String,
    pub entity_id: Uuid,
}

fn default_note_kind() -> String {
    "notion".to_string()
}

fn default_relation() -> String {
    "references".to_string()
}

fn default_empty_obj() -> Value {
    json!({})
}

pub async fn list_notes(
    State(state): State<AppState>,
    _auth: AuthUser,
) -> AppResult<Json<Vec<NoteDto>>> {
    let notes = sqlx::query_as::<_, NoteDto>(
        r#"
        SELECT id, parent_note_id, kind, title, icon, cover_node_id, is_pinned, version, last_opened_at, created_at, updated_at
        FROM notes
        WHERE deleted_at IS NULL
        ORDER BY is_pinned DESC, updated_at DESC
        "#,
    )
    .fetch_all(&state.pool)
    .await?;

    Ok(Json(notes))
}

pub async fn create_note(
    State(state): State<AppState>,
    auth: AuthUser,
    Json(req): Json<CreateNoteRequest>,
) -> AppResult<Json<NoteDto>> {
    if !matches!(req.kind.as_str(), "notion" | "handwritten") {
        return Err(AppError::BadRequest(
            "kind deve ser 'notion' ou 'handwritten'".to_string(),
        ));
    }

    let id = req.id.unwrap_or_else(Uuid::now_v7);
    let mut tx = state.pool.begin().await?;

    let note = sqlx::query_as::<_, NoteDto>(
        r#"
        INSERT INTO notes (id, parent_note_id, kind, title, icon, cover_node_id)
        VALUES ($1, $2, $3, $4, $5, $6)
        RETURNING id, parent_note_id, kind, title, icon, cover_node_id, is_pinned, version, last_opened_at, created_at, updated_at
        "#,
    )
    .bind(id)
    .bind(req.parent_note_id)
    .bind(&req.kind)
    .bind(req.title.trim())
    .bind(req.icon.as_deref())
    .bind(req.cover_node_id)
    .fetch_one(&mut *tx)
    .await?;

    append_sync_event(
        &mut tx,
        "note",
        note.id,
        "upsert",
        SERVER_OP_SCHEMA_VERSION,
        serde_json::to_value(&note).unwrap_or_else(|_| json!({})),
        Some(auth.device_id),
    )
    .await?;

    tx.commit().await?;
    Ok(Json(note))
}

pub async fn list_blocks(
    State(state): State<AppState>,
    _auth: AuthUser,
    Path(note_id): Path<Uuid>,
) -> AppResult<Json<Vec<NoteBlockDto>>> {
    let blocks = sqlx::query_as::<_, NoteBlockDto>(
        r#"
        SELECT id, note_id, parent_block_id, sort_key, block_type, content, version, updated_at
        FROM note_blocks
        WHERE note_id = $1 AND deleted_at IS NULL
        ORDER BY sort_key ASC, id ASC
        "#,
    )
    .bind(note_id)
    .fetch_all(&state.pool)
    .await?;

    Ok(Json(blocks))
}

pub async fn upsert_block(
    State(state): State<AppState>,
    auth: AuthUser,
    Path(note_id): Path<Uuid>,
    Json(req): Json<UpsertBlockRequest>,
) -> AppResult<Json<NoteBlockDto>> {
    let block_id = req.id.unwrap_or_else(Uuid::now_v7);
    let mut tx = state.pool.begin().await?;

    if let Some(expected) = req.base_version {
        let current: Option<i64> =
            sqlx::query_scalar("SELECT version FROM note_blocks WHERE id = $1 FOR UPDATE")
                .bind(block_id)
                .fetch_optional(&mut *tx)
                .await?;
        if let Some(curr) = current {
            if curr != expected {
                return Err(AppError::Conflict(format!(
                    "Conflito de versão no bloco: esperado {expected}, atual {curr}"
                )));
            }
        }
    }

    let block = sqlx::query_as::<_, NoteBlockDto>(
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
        RETURNING id, note_id, parent_block_id, sort_key, block_type, content, version, updated_at
        "#,
    )
    .bind(block_id)
    .bind(note_id)
    .bind(req.parent_block_id)
    .bind(&req.sort_key)
    .bind(&req.block_type)
    .bind(&req.content)
    .fetch_optional(&mut *tx)
    .await?
    .ok_or_else(|| AppError::Conflict("Bloco pertence a outra nota".to_string()))?;

    // Atualiza plain_text da nota pai (disparando trigger para search_documents!)
    sqlx::query(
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
    .execute(&mut *tx)
    .await?;

    append_sync_event(
        &mut tx,
        "note_block",
        block.id,
        "upsert",
        SERVER_OP_SCHEMA_VERSION,
        serde_json::to_value(&block).unwrap_or_else(|_| json!({})),
        Some(auth.device_id),
    )
    .await?;

    tx.commit().await?;
    Ok(Json(block))
}

pub async fn create_link(
    State(state): State<AppState>,
    auth: AuthUser,
    Json(req): Json<CreateLinkRequest>,
) -> AppResult<Json<EntityLinkDto>> {
    let id = Uuid::now_v7();
    let mut tx = state.pool.begin().await?;

    let link = sqlx::query_as::<_, EntityLinkDto>(
        r#"
        INSERT INTO entity_links (id, source_type, source_id, target_type, target_id, relation_type, metadata)
        VALUES ($1, $2, $3, $4, $5, $6, $7)
        RETURNING id, source_type, source_id, target_type, target_id, relation_type, metadata, created_at
        "#,
    )
    .bind(id)
    .bind(&req.source_type)
    .bind(req.source_id)
    .bind(&req.target_type)
    .bind(req.target_id)
    .bind(&req.relation_type)
    .bind(&req.metadata)
    .fetch_one(&mut *tx)
    .await?;

    append_sync_event(
        &mut tx,
        "entity_link",
        link.id,
        "upsert",
        SERVER_OP_SCHEMA_VERSION,
        serde_json::to_value(&link).unwrap_or_else(|_| json!({})),
        Some(auth.device_id),
    )
    .await?;

    tx.commit().await?;
    Ok(Json(link))
}

/// Retorna tanto links saindo quanto backlinks chegando à entidade.
pub async fn list_links(
    State(state): State<AppState>,
    _auth: AuthUser,
    Query(q): Query<LinksQuery>,
) -> AppResult<Json<Vec<EntityLinkDto>>> {
    let links = sqlx::query_as::<_, EntityLinkDto>(
        r#"
        SELECT id, source_type, source_id, target_type, target_id, relation_type, metadata, created_at
        FROM entity_links
        WHERE deleted_at IS NULL
          AND (
              (source_type = $1 AND source_id = $2)
              OR (target_type = $1 AND target_id = $2)
          )
        ORDER BY created_at DESC
        "#,
    )
    .bind(&q.entity_type)
    .bind(q.entity_id)
    .fetch_all(&state.pool)
    .await?;

    Ok(Json(links))
}
