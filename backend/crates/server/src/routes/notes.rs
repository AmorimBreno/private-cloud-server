use std::collections::{HashMap, HashSet};

use axum::extract::{Path, Query, State};
use axum::Json;
use chrono::{DateTime, NaiveDate, Utc};
use cloud_core::models::PatchField;
use cloud_core::SERVER_OP_SCHEMA_VERSION;
use serde::{Deserialize, Serialize};
use serde_json::{json, Value};
use sqlx::{FromRow, Postgres, Transaction};
use uuid::Uuid;

use crate::auth::AuthUser;
use crate::calendar_engine::{
    extract_doc_entity_refs, extract_plain_text_from_doc, extract_tasks_from_doc, parse_note_date,
    toggle_task_in_doc, EventTaskItem,
};
use crate::error::{AppError, AppResult};
use crate::state::AppState;
use crate::sync_log::append_sync_event;

// =============================================================================
// DTOs: Pastas de Anotações (Cadernos, Fichários, Espirais, Divisórias)
// =============================================================================

#[derive(Debug, Serialize, FromRow)]
pub struct NoteFolderDto {
    pub id: Uuid,
    pub parent_id: Option<Uuid>,
    pub name: String,
    pub style: String,
    pub color: String,
    pub cover_node_id: Option<Uuid>,
    pub cover_url: Option<String>,
    pub show_label: bool,
    pub sort_order: i32,
    pub note_count: i64,
    pub divider_count: i64,
    pub version: i64,
    pub created_at: DateTime<Utc>,
    pub updated_at: DateTime<Utc>,
}

#[derive(Debug, Deserialize)]
pub struct CreateNoteFolderRequest {
    pub id: Option<Uuid>,
    pub parent_id: Option<Uuid>,
    pub name: String,
    #[serde(default = "default_folder_style")]
    pub style: String,
    #[serde(default = "default_folder_color")]
    pub color: String,
    pub cover_node_id: Option<Uuid>,
    pub cover_url: Option<String>,
    #[serde(default = "default_true")]
    pub show_label: bool,
    #[serde(default)]
    pub sort_order: i32,
}

#[derive(Debug, Deserialize)]
pub struct PatchNoteFolderRequest {
    pub name: Option<String>,
    pub style: Option<String>,
    pub color: Option<String>,
    #[serde(default)]
    pub parent_id: PatchField<Uuid>,
    #[serde(default)]
    pub cover_node_id: PatchField<Uuid>,
    #[serde(default)]
    pub cover_url: PatchField<String>,
    pub show_label: Option<bool>,
    pub sort_order: Option<i32>,
}

// =============================================================================
// DTOs: Bases de Dados / Tabelas estilo Notion
// =============================================================================

#[derive(Debug, Serialize, FromRow, Clone)]
pub struct NoteDatabaseDto {
    pub id: Uuid,
    pub owner_note_id: Option<Uuid>,
    pub name: String,
    pub color: String,
    pub default_view: String,
    pub group_by_col: Option<String>,
    pub calendar_date_col: Option<String>,
    pub calendar_visible: bool,
    pub has_date_column: bool,
    pub columns: Value,
    pub filters: Value,
    pub sort_config: Option<Value>,
    pub calculations: Value,
    pub row_order: Vec<Uuid>,
    pub row_count: i64,
    pub version: i64,
    pub created_at: DateTime<Utc>,
    pub updated_at: DateTime<Utc>,
}

#[derive(Debug, Deserialize)]
pub struct CreateDatabaseRequest {
    pub id: Option<Uuid>,
    pub owner_note_id: Option<Uuid>,
    #[serde(default)]
    pub name: String,
    #[serde(default = "default_folder_color")]
    pub color: String,
    #[serde(default = "default_db_view")]
    pub default_view: String,
    pub group_by_col: Option<String>,
    pub calendar_date_col: Option<String>,
    #[serde(default = "default_true")]
    pub calendar_visible: bool,
    pub columns: Option<Value>,
    #[serde(default = "default_empty_arr")]
    pub filters: Value,
    pub sort_config: Option<Value>,
    #[serde(default = "default_empty_obj")]
    pub calculations: Value,
}

#[derive(Debug, Deserialize)]
pub struct PatchDatabaseRequest {
    pub name: Option<String>,
    pub color: Option<String>,
    pub default_view: Option<String>,
    #[serde(default)]
    pub owner_note_id: PatchField<Uuid>,
    #[serde(default)]
    pub group_by_col: PatchField<String>,
    #[serde(default)]
    pub calendar_date_col: PatchField<String>,
    pub calendar_visible: Option<bool>,
    pub columns: Option<Value>,
    pub filters: Option<Value>,
    #[serde(default)]
    pub sort_config: PatchField<Value>,
    pub calculations: Option<Value>,
    pub row_order: Option<Vec<Uuid>>,
}

#[derive(Debug, Deserialize)]
pub struct CreateDatabaseRowRequest {
    pub id: Option<Uuid>,
    #[serde(default)]
    pub title: String,
    pub cover_node_id: Option<Uuid>,
    pub color: Option<String>,
    #[serde(default = "default_empty_obj")]
    pub custom_props: Value,
    pub doc_json: Option<Value>,
    pub event_type: Option<String>,
    pub event_date_raw: Option<String>,
    #[serde(default = "default_empty_obj")]
    pub event_fields: Value,
    pub linked_media_entry_id: Option<Uuid>,
    pub recurrence: Option<Value>,
    pub is_completed: Option<bool>,
    pub row_position: Option<i32>,
}

#[derive(Debug, Deserialize)]
pub struct ConvertColumnTypeRequest {
    pub col_id: String,
    pub target_type: String,
    pub target_fmt: Option<String>,
}

#[derive(Debug, Serialize)]
pub struct DatabaseDetailResponse {
    pub database: NoteDatabaseDto,
    pub rows: Vec<NoteDto>,
    pub aggregates: HashMap<String, Value>,
}

// =============================================================================
// DTOs: Notas, Blocos e Grafo Global
// =============================================================================

#[derive(Debug, Serialize, FromRow, Clone)]
pub struct NoteDto {
    pub id: Uuid,
    pub parent_note_id: Option<Uuid>,
    pub folder_id: Option<Uuid>,
    pub database_id: Option<Uuid>,
    pub row_position: i32,
    pub kind: String,
    pub title: String,
    pub icon: Option<String>,
    pub color: Option<String>,
    pub cover_node_id: Option<Uuid>,
    pub plain_text: String,
    pub doc_json: Option<Value>,
    pub custom_props: Value,
    pub event_type: Option<String>,
    pub event_date_raw: Option<String>,
    pub event_start_date: Option<NaiveDate>,
    pub event_end_date: Option<NaiveDate>,
    pub event_start_min: Option<i16>,
    pub event_end_min: Option<i16>,
    pub event_fields: Value,
    pub linked_media_entry_id: Option<Uuid>,
    pub recurrence: Option<Value>,
    pub is_completed: bool,
    pub completed_at: Option<DateTime<Utc>>,
    pub is_pinned: bool,
    pub pinned_order: Option<i32>,
    pub version: i64,
    pub last_opened_at: Option<DateTime<Utc>>,
    pub created_at: DateTime<Utc>,
    pub updated_at: DateTime<Utc>,
}

#[derive(Debug, Serialize)]
pub struct NoteDetailResponse {
    pub note: NoteDto,
    pub blocks: Vec<NoteBlockDto>,
    pub tasks: Vec<EventTaskItem>,
    pub backlinks_count: i64,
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
pub struct ListNotesQuery {
    pub kind: Option<String>,
    pub folder_id: Option<Uuid>,
    pub database_id: Option<Uuid>,
    #[serde(default)]
    pub standalone_only: bool,
    #[serde(default)]
    pub include_doc: bool,
    #[serde(default = "default_notes_limit")]
    pub limit: i64,
}

#[derive(Debug, Deserialize)]
pub struct CreateNoteRequest {
    pub id: Option<Uuid>,
    pub parent_note_id: Option<Uuid>,
    pub folder_id: Option<Uuid>,
    pub database_id: Option<Uuid>,
    #[serde(default = "default_note_kind")]
    pub kind: String,
    #[serde(default)]
    pub title: String,
    pub icon: Option<String>,
    pub color: Option<String>,
    pub cover_node_id: Option<Uuid>,
    pub doc_json: Option<Value>,
    #[serde(default = "default_empty_obj")]
    pub custom_props: Value,
    pub event_type: Option<String>,
    pub event_date_raw: Option<String>,
    #[serde(default = "default_empty_obj")]
    pub event_fields: Value,
    pub linked_media_entry_id: Option<Uuid>,
    pub recurrence: Option<Value>,
}

#[derive(Debug, Deserialize)]
pub struct PatchNoteRequest {
    pub title: Option<String>,
    pub kind: Option<String>,
    #[serde(default)]
    pub parent_note_id: PatchField<Uuid>,
    #[serde(default)]
    pub folder_id: PatchField<Uuid>,
    #[serde(default)]
    pub database_id: PatchField<Uuid>,
    pub row_position: Option<i32>,
    #[serde(default)]
    pub icon: PatchField<String>,
    #[serde(default)]
    pub color: PatchField<String>,
    #[serde(default)]
    pub cover_node_id: PatchField<Uuid>,
    pub doc_json: Option<Value>,
    pub is_pinned: Option<bool>,
    #[serde(default)]
    pub pinned_order: PatchField<i32>,
    pub custom_props: Option<Value>,
    #[serde(default)]
    pub event_type: PatchField<String>,
    #[serde(default)]
    pub event_date_raw: PatchField<String>,
    pub event_fields: Option<Value>,
    #[serde(default)]
    pub linked_media_entry_id: PatchField<Uuid>,
    #[serde(default)]
    pub recurrence: PatchField<Value>,
    pub is_completed: Option<bool>,
}

#[derive(Debug, Deserialize, Default)]
pub struct PromoteNoteRequest {
    pub folder_id: Option<Uuid>,
    pub title: Option<String>,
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

fn default_folder_style() -> String {
    "caderno".to_string()
}

fn default_folder_color() -> String {
    "azul".to_string()
}

fn default_db_view() -> String {
    "tabela".to_string()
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

fn default_empty_arr() -> Value {
    json!([])
}

fn default_true() -> bool {
    true
}

fn default_notes_limit() -> i64 {
    200
}

pub(crate) const NOTE_SELECT_COLS: &str = r#"
    id, parent_note_id, folder_id, database_id, row_position, kind, title, icon, color,
    cover_node_id, plain_text, doc_json, custom_props,
    event_type, event_date_raw, event_start_date, event_end_date, event_start_min, event_end_min,
    event_fields, linked_media_entry_id, recurrence, is_completed, completed_at,
    is_pinned, pinned_order, version, last_opened_at, created_at, updated_at
"#;

pub(crate) const NOTE_SELECT_COLS_NO_DOC: &str = r#"
    id, parent_note_id, folder_id, database_id, row_position, kind, title, icon, color,
    cover_node_id, plain_text, NULL::jsonb AS doc_json, custom_props,
    event_type, event_date_raw, event_start_date, event_end_date, event_start_min, event_end_min,
    event_fields, linked_media_entry_id, recurrence, is_completed, completed_at,
    is_pinned, pinned_order, version, last_opened_at, created_at, updated_at
"#;

/// Descobre o `id` da coluna de data ativa e da coluna de tipo de evento em `note_databases.columns`.
pub(crate) fn find_database_calendar_cols(
    columns: &Value,
    preferred_date_col: Option<&str>,
) -> (Option<String>, Option<String>) {
    let Some(arr) = columns.as_array() else {
        return (None, None);
    };
    let mut date_col: Option<String> = None;
    let mut event_col: Option<String> = None;

    if let Some(pref) = preferred_date_col {
        if arr.iter().any(|c| {
            c.get("id").and_then(Value::as_str) == Some(pref)
                && c.get("tipo").and_then(Value::as_str) == Some("data")
        }) {
            date_col = Some(pref.to_string());
        }
    }

    for col in arr {
        let Some(cid) = col.get("id").and_then(Value::as_str) else {
            continue;
        };
        let ctype = col.get("tipo").and_then(Value::as_str).unwrap_or("");
        if date_col.is_none() && ctype == "data" {
            date_col = Some(cid.to_string());
        }
        if event_col.is_none() && ctype == "evento" {
            event_col = Some(cid.to_string());
        }
    }
    (date_col, event_col)
}

pub(crate) fn compute_has_date_column(columns: &Value) -> bool {
    columns
        .as_array()
        .map(|arr| {
            arr.iter()
                .any(|c| c.get("tipo").and_then(Value::as_str) == Some("data"))
        })
        .unwrap_or(false)
}

/// Sincroniza referências (`@`, `base`, `pdf`, `image`, `obra`) de uma nota em `entity_links`.
pub(crate) async fn sync_note_auto_links(
    tx: &mut Transaction<'_, Postgres>,
    note_id: Uuid,
    doc_json: Option<&Value>,
    linked_media_entry_id: Option<Uuid>,
) -> Result<(), sqlx::Error> {
    let mut desired: Vec<(&'static str, Uuid, &'static str)> = Vec::new();
    if let Some(doc) = doc_json {
        desired.extend(extract_doc_entity_refs(doc));
    }
    if let Some(media_id) = linked_media_entry_id {
        desired.push(("media_entry", media_id, "linked_media"));
    }

    let mut seen = HashSet::new();
    desired.retain(|k| seen.insert(*k));

    // Remove auto-links antigos que não existem mais no documento
    let existing: Vec<(Uuid, String, Uuid, String)> = sqlx::query_as(
        r#"
        SELECT id, target_type, target_id, relation_type
        FROM entity_links
        WHERE source_type = 'note'
          AND source_id = $1
          AND deleted_at IS NULL
          AND (metadata->>'auto')::boolean IS TRUE
        "#,
    )
    .bind(note_id)
    .fetch_all(&mut **tx)
    .await?;

    let mut existing_keys = HashSet::new();
    for (lid, tt, tid, rel) in existing {
        let keep = desired
            .iter()
            .any(|(dt, did, drel)| *dt == tt && *did == tid && *drel == rel);
        if !keep {
            sqlx::query("UPDATE entity_links SET deleted_at = now() WHERE id = $1")
                .bind(lid)
                .execute(&mut **tx)
                .await?;
        } else {
            existing_keys.insert((tt, tid, rel));
        }
    }

    for (tt, tid, rel) in desired {
        if existing_keys.contains(&(tt.to_string(), tid, rel.to_string())) {
            continue;
        }
        sqlx::query(
            r#"
            INSERT INTO entity_links (id, source_type, source_id, target_type, target_id, relation_type, metadata)
            VALUES ($1, 'note', $2, $3, $4, $5, '{"auto": true}'::jsonb)
            "#,
        )
        .bind(Uuid::now_v7())
        .bind(note_id)
        .bind(tt)
        .bind(tid)
        .bind(rel)
        .execute(&mut **tx)
        .await?;
    }
    Ok(())
}

// =============================================================================
// Handlers: Pastas de Anotações (Cadernos, Fichários, Espirais, Divisórias)
// =============================================================================

pub async fn list_note_folders(
    State(state): State<AppState>,
    _auth: AuthUser,
) -> AppResult<Json<Vec<NoteFolderDto>>> {
    let folders = sqlx::query_as::<_, NoteFolderDto>(
        r#"
        WITH direct_counts AS (
            SELECT folder_id, COUNT(*)::bigint AS cnt
            FROM notes
            WHERE deleted_at IS NULL AND database_id IS NULL AND folder_id IS NOT NULL
            GROUP BY folder_id
        ),
        child_stats AS (
            SELECT
                d.parent_id,
                COUNT(*)::bigint AS divider_count,
                COALESCE(SUM(dc.cnt), 0)::bigint AS child_note_count
            FROM note_folders d
            LEFT JOIN direct_counts dc ON dc.folder_id = d.id
            WHERE d.deleted_at IS NULL AND d.parent_id IS NOT NULL
            GROUP BY d.parent_id
        )
        SELECT
            f.id, f.parent_id, f.name, f.style, f.color, f.cover_node_id, f.cover_url,
            f.show_label, f.sort_order, f.version, f.created_at, f.updated_at,
            (COALESCE(dc.cnt, 0) + COALESCE(cs.child_note_count, 0))::bigint AS note_count,
            COALESCE(cs.divider_count, 0)::bigint AS divider_count
        FROM note_folders f
        LEFT JOIN direct_counts dc ON dc.folder_id = f.id
        LEFT JOIN child_stats cs ON cs.parent_id = f.id
        WHERE f.deleted_at IS NULL
        ORDER BY f.parent_id NULLS FIRST, f.sort_order ASC, f.name ASC
        "#,
    )
    .fetch_all(&state.pool)
    .await?;

    Ok(Json(folders))
}

pub async fn create_note_folder(
    State(state): State<AppState>,
    auth: AuthUser,
    Json(req): Json<CreateNoteFolderRequest>,
) -> AppResult<Json<NoteFolderDto>> {
    if !matches!(
        req.style.as_str(),
        "caderno" | "fichario" | "espiral" | "divisoria"
    ) {
        return Err(AppError::BadRequest(
            "style deve ser 'caderno', 'fichario', 'espiral' ou 'divisoria'".to_string(),
        ));
    }
    let name = req.name.trim();
    if name.is_empty() {
        return Err(AppError::BadRequest(
            "Nome da pasta não pode ser vazio".to_string(),
        ));
    }

    let id = req.id.unwrap_or_else(Uuid::now_v7);
    let mut tx = state.pool.begin().await?;

    let folder = sqlx::query_as::<_, NoteFolderDto>(
        r#"
        INSERT INTO note_folders (id, parent_id, name, style, color, cover_node_id, cover_url, show_label, sort_order)
        VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9)
        RETURNING
            id, parent_id, name, style, color, cover_node_id, cover_url, show_label, sort_order,
            0::bigint AS note_count, 0::bigint AS divider_count, version, created_at, updated_at
        "#,
    )
    .bind(id)
    .bind(req.parent_id)
    .bind(name)
    .bind(&req.style)
    .bind(req.color.trim())
    .bind(req.cover_node_id)
    .bind(req.cover_url.as_deref())
    .bind(req.show_label)
    .bind(req.sort_order)
    .fetch_one(&mut *tx)
    .await?;

    append_sync_event(
        &mut tx,
        "note_folder",
        folder.id,
        "upsert",
        SERVER_OP_SCHEMA_VERSION,
        serde_json::to_value(&folder).unwrap_or_else(|_| json!({})),
        Some(auth.device_id),
    )
    .await?;

    tx.commit().await?;
    Ok(Json(folder))
}

pub async fn patch_note_folder(
    State(state): State<AppState>,
    auth: AuthUser,
    Path(folder_id): Path<Uuid>,
    Json(req): Json<PatchNoteFolderRequest>,
) -> AppResult<Json<NoteFolderDto>> {
    if let Some(ref st) = req.style {
        if !matches!(
            st.as_str(),
            "caderno" | "fichario" | "espiral" | "divisoria"
        ) {
            return Err(AppError::BadRequest("style inválido".to_string()));
        }
    }

    let (upd_parent, next_parent) = match req.parent_id {
        PatchField::Absent => (false, None),
        PatchField::Null => (true, None),
        PatchField::Value(pid) => {
            if pid == folder_id {
                return Err(AppError::BadRequest(
                    "Pasta não pode ser pai de si mesma".to_string(),
                ));
            }
            (true, Some(pid))
        }
    };
    let (upd_cover_node, next_cover_node) = match req.cover_node_id {
        PatchField::Absent => (false, None),
        PatchField::Null => (true, None),
        PatchField::Value(v) => (true, Some(v)),
    };
    let (upd_cover_url, next_cover_url) = match req.cover_url {
        PatchField::Absent => (false, None),
        PatchField::Null => (true, None),
        PatchField::Value(v) => (true, Some(v)),
    };

    let mut tx = state.pool.begin().await?;
    let folder = sqlx::query_as::<_, NoteFolderDto>(
        r#"
        UPDATE note_folders f
        SET name = COALESCE($2, f.name),
            style = COALESCE($3, f.style),
            color = COALESCE($4, f.color),
            parent_id = CASE WHEN $5::bool THEN $6 ELSE f.parent_id END,
            cover_node_id = CASE WHEN $7::bool THEN $8 ELSE f.cover_node_id END,
            cover_url = CASE WHEN $9::bool THEN $10 ELSE f.cover_url END,
            show_label = COALESCE($11, f.show_label),
            sort_order = COALESCE($12, f.sort_order),
            version = f.version + 1,
            updated_at = now()
        WHERE f.id = $1 AND f.deleted_at IS NULL
        RETURNING
            f.id, f.parent_id, f.name, f.style, f.color, f.cover_node_id, f.cover_url,
            f.show_label, f.sort_order, f.version, f.created_at, f.updated_at,
            0::bigint AS note_count, 0::bigint AS divider_count
        "#,
    )
    .bind(folder_id)
    .bind(req.name.as_deref().map(str::trim))
    .bind(req.style.as_deref())
    .bind(req.color.as_deref())
    .bind(upd_parent)
    .bind(next_parent)
    .bind(upd_cover_node)
    .bind(next_cover_node)
    .bind(upd_cover_url)
    .bind(next_cover_url)
    .bind(req.show_label)
    .bind(req.sort_order)
    .fetch_optional(&mut *tx)
    .await?
    .ok_or_else(|| AppError::NotFound("Pasta de anotações não encontrada".to_string()))?;

    // Paridade com `L.mudaPasta`: se deixou de ser `fichario`, sobe notas das divisórias e apaga divisórias
    if folder.style != "fichario" && folder.style != "divisoria" {
        sqlx::query(
            r#"
            UPDATE notes
            SET folder_id = $1, version = version + 1, updated_at = now()
            WHERE deleted_at IS NULL
              AND folder_id IN (SELECT id FROM note_folders WHERE parent_id = $1 AND deleted_at IS NULL)
            "#,
        )
        .bind(folder_id)
        .execute(&mut *tx)
        .await?;

        sqlx::query(
            "UPDATE note_folders SET deleted_at = now(), version = version + 1, updated_at = now() WHERE parent_id = $1 AND deleted_at IS NULL",
        )
        .bind(folder_id)
        .execute(&mut *tx)
        .await?;
    }

    append_sync_event(
        &mut tx,
        "note_folder",
        folder.id,
        "upsert",
        SERVER_OP_SCHEMA_VERSION,
        serde_json::to_value(&folder).unwrap_or_else(|_| json!({})),
        Some(auth.device_id),
    )
    .await?;

    tx.commit().await?;
    Ok(Json(folder))
}

pub async fn delete_note_folder(
    State(state): State<AppState>,
    auth: AuthUser,
    Path(folder_id): Path<Uuid>,
) -> AppResult<Json<Value>> {
    let mut tx = state.pool.begin().await?;
    let parent_opt: Option<Option<Uuid>> = sqlx::query_scalar(
        "SELECT parent_id FROM note_folders WHERE id = $1 AND deleted_at IS NULL FOR UPDATE",
    )
    .bind(folder_id)
    .fetch_optional(&mut *tx)
    .await?;

    let Some(fallback_parent) = parent_opt else {
        return Err(AppError::NotFound(
            "Pasta de anotações não encontrada".to_string(),
        ));
    };

    // Paridade com `L.apagaPasta`: preserva todas as notas subindo para `parent_id`
    sqlx::query(
        r#"
        UPDATE notes
        SET folder_id = $2, version = version + 1, updated_at = now()
        WHERE deleted_at IS NULL
          AND (
              folder_id = $1
              OR folder_id IN (SELECT id FROM note_folders WHERE parent_id = $1 AND deleted_at IS NULL)
          )
        "#,
    )
    .bind(folder_id)
    .bind(fallback_parent)
    .execute(&mut *tx)
    .await?;

    sqlx::query(
        "UPDATE note_folders SET deleted_at = now(), version = version + 1, updated_at = now() WHERE (id = $1 OR parent_id = $1) AND deleted_at IS NULL",
    )
    .bind(folder_id)
    .execute(&mut *tx)
    .await?;

    let seq = append_sync_event(
        &mut tx,
        "note_folder",
        folder_id,
        "delete",
        SERVER_OP_SCHEMA_VERSION,
        json!({ "id": folder_id, "deleted": true }),
        Some(auth.device_id),
    )
    .await?;

    tx.commit().await?;
    Ok(Json(json!({ "deleted_id": folder_id, "sync_seq": seq })))
}

// =============================================================================
// Handlers: Bases de Dados / Tabelas estilo Notion (`note_databases`)
// =============================================================================

pub async fn list_databases(
    State(state): State<AppState>,
    _auth: AuthUser,
) -> AppResult<Json<Vec<NoteDatabaseDto>>> {
    let dbs = sqlx::query_as::<_, NoteDatabaseDto>(
        r#"
        WITH db_counts AS (
            SELECT database_id, COUNT(*)::bigint AS cnt
            FROM notes
            WHERE deleted_at IS NULL AND database_id IS NOT NULL
            GROUP BY database_id
        )
        SELECT
            d.id, d.owner_note_id, d.name, d.color, d.default_view, d.group_by_col,
            d.calendar_date_col, d.calendar_visible, d.has_date_column,
            d.columns, d.filters, d.sort_config, d.calculations, d.row_order,
            d.version, d.created_at, d.updated_at,
            COALESCE(c.cnt, 0)::bigint AS row_count
        FROM note_databases d
        LEFT JOIN db_counts c ON c.database_id = d.id
        WHERE d.deleted_at IS NULL
        ORDER BY d.updated_at DESC
        "#,
    )
    .fetch_all(&state.pool)
    .await?;

    Ok(Json(dbs))
}

pub async fn create_database(
    State(state): State<AppState>,
    auth: AuthUser,
    Json(req): Json<CreateDatabaseRequest>,
) -> AppResult<Json<NoteDatabaseDto>> {
    if !matches!(req.default_view.as_str(), "tabela" | "galeria" | "quadro") {
        return Err(AppError::BadRequest(
            "default_view deve ser 'tabela', 'galeria' ou 'quadro'".to_string(),
        ));
    }
    let columns = req.columns.unwrap_or_else(|| {
        json!([
            { "id": "nome", "nome": "Nome", "tipo": "nome", "w": 260 }
        ])
    });
    if !columns.is_array() {
        return Err(AppError::BadRequest(
            "columns deve ser um array JSON".to_string(),
        ));
    }

    let has_date_col = compute_has_date_column(&columns);
    let (resolved_date_col, _) =
        find_database_calendar_cols(&columns, req.calendar_date_col.as_deref());
    let id = req.id.unwrap_or_else(Uuid::now_v7);

    let mut tx = state.pool.begin().await?;
    let db = sqlx::query_as::<_, NoteDatabaseDto>(
        r#"
        INSERT INTO note_databases (
            id, owner_note_id, name, color, default_view, group_by_col,
            calendar_date_col, calendar_visible, has_date_column,
            columns, filters, sort_config, calculations
        )
        VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13)
        RETURNING
            id, owner_note_id, name, color, default_view, group_by_col,
            calendar_date_col, calendar_visible, has_date_column,
            columns, filters, sort_config, calculations, row_order,
            0::bigint AS row_count, version, created_at, updated_at
        "#,
    )
    .bind(id)
    .bind(req.owner_note_id)
    .bind(req.name.trim())
    .bind(req.color.trim())
    .bind(&req.default_view)
    .bind(req.group_by_col.as_deref())
    .bind(resolved_date_col.as_deref())
    .bind(req.calendar_visible)
    .bind(has_date_col)
    .bind(&columns)
    .bind(&req.filters)
    .bind(&req.sort_config)
    .bind(&req.calculations)
    .fetch_one(&mut *tx)
    .await?;

    append_sync_event(
        &mut tx,
        "note_database",
        db.id,
        "upsert",
        SERVER_OP_SCHEMA_VERSION,
        serde_json::to_value(&db).unwrap_or_else(|_| json!({})),
        Some(auth.device_id),
    )
    .await?;

    tx.commit().await?;
    Ok(Json(db))
}

fn compute_database_aggregates(db: &NoteDatabaseDto, rows: &[NoteDto]) -> HashMap<String, Value> {
    let mut out = HashMap::new();
    let Some(calc_map) = db.calculations.as_object() else {
        return out;
    };
    let cols_arr = db.columns.as_array();

    for (col_id, op_val) in calc_map {
        let Some(op) = op_val.as_str() else {
            continue;
        };
        let col_type = cols_arr
            .and_then(|arr| {
                arr.iter()
                    .find(|c| c.get("id").and_then(Value::as_str) == Some(col_id.as_str()))
            })
            .and_then(|c| c.get("tipo"))
            .and_then(Value::as_str)
            .unwrap_or("texto");

        if op == "cont" {
            out.insert(col_id.clone(), json!(rows.len()));
            continue;
        }

        let mut filled = 0usize;
        let mut nums: Vec<f64> = Vec::new();
        for r in rows {
            let val_opt = if col_type == "nome" {
                if r.title.trim().is_empty() {
                    None
                } else {
                    Some(json!(r.title))
                }
            } else {
                r.custom_props.get(col_id).cloned()
            };
            let is_empty = match &val_opt {
                None | Some(Value::Null) => true,
                Some(Value::String(s)) => s.trim().is_empty(),
                Some(Value::Bool(b)) => !*b,
                Some(Value::Array(a)) => a.is_empty(),
                _ => false,
            };
            if !is_empty {
                filled += 1;
                if let Some(n) = val_opt.as_ref().and_then(Value::as_f64) {
                    nums.push(n);
                }
            }
        }

        match op {
            "cheio" => {
                out.insert(
                    col_id.clone(),
                    json!({ "filled": filled, "total": rows.len() }),
                );
            }
            "soma" => {
                let sum: f64 = nums.iter().sum();
                out.insert(col_id.clone(), json!((sum * 100.0).round() / 100.0));
            }
            "media" => {
                let avg = if nums.is_empty() {
                    0.0
                } else {
                    nums.iter().sum::<f64>() / nums.len() as f64
                };
                out.insert(col_id.clone(), json!((avg * 100.0).round() / 100.0));
            }
            "min" => {
                let mn = nums.iter().copied().reduce(f64::min).unwrap_or(0.0);
                out.insert(col_id.clone(), json!((mn * 100.0).round() / 100.0));
            }
            "max" => {
                let mx = nums.iter().copied().reduce(f64::max).unwrap_or(0.0);
                out.insert(col_id.clone(), json!((mx * 100.0).round() / 100.0));
            }
            _ => {}
        }
    }
    out
}

pub async fn get_database_detail(
    State(state): State<AppState>,
    _auth: AuthUser,
    Path(db_id): Path<Uuid>,
) -> AppResult<Json<DatabaseDetailResponse>> {
    let db = sqlx::query_as::<_, NoteDatabaseDto>(
        r#"
        SELECT
            d.id, d.owner_note_id, d.name, d.color, d.default_view, d.group_by_col,
            d.calendar_date_col, d.calendar_visible, d.has_date_column,
            d.columns, d.filters, d.sort_config, d.calculations, d.row_order,
            d.version, d.created_at, d.updated_at,
            0::bigint AS row_count
        FROM note_databases d
        WHERE d.id = $1 AND d.deleted_at IS NULL
        "#,
    )
    .bind(db_id)
    .fetch_optional(&state.pool)
    .await?
    .ok_or_else(|| AppError::NotFound("Tabela não encontrada".to_string()))?;

    let mut rows = sqlx::query_as::<_, NoteDto>(&format!(
        r#"
        SELECT {NOTE_SELECT_COLS_NO_DOC}
        FROM notes
        WHERE database_id = $1 AND deleted_at IS NULL
        ORDER BY row_position ASC, created_at ASC
        "#
    ))
    .bind(db_id)
    .fetch_all(&state.pool)
    .await?;

    // Respeita `row_order` explícito se preenchido
    if !db.row_order.is_empty() {
        let pos_map: HashMap<Uuid, usize> = db
            .row_order
            .iter()
            .enumerate()
            .map(|(i, id)| (*id, i))
            .collect();
        rows.sort_by_key(|r| pos_map.get(&r.id).copied().unwrap_or(usize::MAX));
    }

    let aggregates = compute_database_aggregates(&db, &rows);
    let mut db_out = db;
    db_out.row_count = rows.len() as i64;

    Ok(Json(DatabaseDetailResponse {
        database: db_out,
        rows,
        aggregates,
    }))
}

pub async fn patch_database(
    State(state): State<AppState>,
    auth: AuthUser,
    Path(db_id): Path<Uuid>,
    Json(req): Json<PatchDatabaseRequest>,
) -> AppResult<Json<NoteDatabaseDto>> {
    if let Some(ref v) = req.default_view {
        if !matches!(v.as_str(), "tabela" | "galeria" | "quadro") {
            return Err(AppError::BadRequest("default_view inválido".to_string()));
        }
    }

    let mut tx = state.pool.begin().await?;
    let current: Option<(Value, Option<String>)> = sqlx::query_as(
        "SELECT columns, calendar_date_col FROM note_databases WHERE id = $1 AND deleted_at IS NULL FOR UPDATE",
    )
    .bind(db_id)
    .fetch_optional(&mut *tx)
    .await?;

    let Some((cur_cols, cur_cal_col)) = current else {
        return Err(AppError::NotFound("Tabela não encontrada".to_string()));
    };

    let next_cols = req.columns.clone().unwrap_or(cur_cols);
    let has_date_col = compute_has_date_column(&next_cols);

    let (upd_owner, next_owner) = match req.owner_note_id {
        PatchField::Absent => (false, None),
        PatchField::Null => (true, None),
        PatchField::Value(v) => (true, Some(v)),
    };
    let (upd_group, next_group) = match req.group_by_col {
        PatchField::Absent => (false, None),
        PatchField::Null => (true, None),
        PatchField::Value(v) => (true, Some(v)),
    };
    let (upd_cal_col, next_cal_col) = match req.calendar_date_col {
        PatchField::Absent => {
            let (auto_date, _) = find_database_calendar_cols(&next_cols, cur_cal_col.as_deref());
            (auto_date != cur_cal_col, auto_date)
        }
        PatchField::Null => (true, None),
        PatchField::Value(v) => (true, Some(v)),
    };
    let (upd_sort, next_sort) = match req.sort_config {
        PatchField::Absent => (false, None),
        PatchField::Null => (true, None),
        PatchField::Value(v) => (true, Some(v)),
    };

    let db = sqlx::query_as::<_, NoteDatabaseDto>(
        r#"
        UPDATE note_databases d
        SET name = COALESCE($2, d.name),
            color = COALESCE($3, d.color),
            default_view = COALESCE($4, d.default_view),
            owner_note_id = CASE WHEN $5::bool THEN $6 ELSE d.owner_note_id END,
            group_by_col = CASE WHEN $7::bool THEN $8 ELSE d.group_by_col END,
            calendar_date_col = CASE WHEN $9::bool THEN $10 ELSE d.calendar_date_col END,
            calendar_visible = COALESCE($11, d.calendar_visible),
            has_date_column = $12,
            columns = $13,
            filters = COALESCE($14, d.filters),
            sort_config = CASE WHEN $15::bool THEN $16 ELSE d.sort_config END,
            calculations = COALESCE($17, d.calculations),
            row_order = COALESCE($18, d.row_order),
            version = d.version + 1,
            updated_at = now()
        WHERE d.id = $1 AND d.deleted_at IS NULL
        RETURNING
            d.id, d.owner_note_id, d.name, d.color, d.default_view, d.group_by_col,
            d.calendar_date_col, d.calendar_visible, d.has_date_column,
            d.columns, d.filters, d.sort_config, d.calculations, d.row_order,
            0::bigint AS row_count, d.version, d.created_at, d.updated_at
        "#,
    )
    .bind(db_id)
    .bind(req.name.as_deref().map(str::trim))
    .bind(req.color.as_deref())
    .bind(req.default_view.as_deref())
    .bind(upd_owner)
    .bind(next_owner)
    .bind(upd_group)
    .bind(next_group)
    .bind(upd_cal_col)
    .bind(next_cal_col)
    .bind(req.calendar_visible)
    .bind(has_date_col)
    .bind(&next_cols)
    .bind(&req.filters)
    .bind(upd_sort)
    .bind(&next_sort)
    .bind(&req.calculations)
    .bind(&req.row_order)
    .fetch_one(&mut *tx)
    .await?;

    append_sync_event(
        &mut tx,
        "note_database",
        db.id,
        "upsert",
        SERVER_OP_SCHEMA_VERSION,
        serde_json::to_value(&db).unwrap_or_else(|_| json!({})),
        Some(auth.device_id),
    )
    .await?;

    tx.commit().await?;
    Ok(Json(db))
}

pub async fn delete_database(
    State(state): State<AppState>,
    auth: AuthUser,
    Path(db_id): Path<Uuid>,
) -> AppResult<Json<Value>> {
    let mut tx = state.pool.begin().await?;
    let affected = sqlx::query(
        "UPDATE note_databases SET deleted_at = now(), version = version + 1, updated_at = now() WHERE id = $1 AND deleted_at IS NULL",
    )
    .bind(db_id)
    .execute(&mut *tx)
    .await?
    .rows_affected();

    if affected == 0 {
        return Err(AppError::NotFound("Tabela não encontrada".to_string()));
    }

    sqlx::query(
        "UPDATE notes SET deleted_at = now(), version = version + 1, updated_at = now() WHERE database_id = $1 AND deleted_at IS NULL",
    )
    .bind(db_id)
    .execute(&mut *tx)
    .await?;

    let seq = append_sync_event(
        &mut tx,
        "note_database",
        db_id,
        "delete",
        SERVER_OP_SCHEMA_VERSION,
        json!({ "id": db_id, "deleted": true }),
        Some(auth.device_id),
    )
    .await?;

    tx.commit().await?;
    Ok(Json(json!({ "deleted_id": db_id, "sync_seq": seq })))
}

/// Cria uma linha (página) dentro de uma tabela `note_databases`, sincronizando
/// automaticamente colunas de `Data` e `Tipo de evento` com os índices de Calendário!
pub async fn create_database_row(
    State(state): State<AppState>,
    auth: AuthUser,
    Path(db_id): Path<Uuid>,
    Json(req): Json<CreateDatabaseRowRequest>,
) -> AppResult<Json<NoteDto>> {
    let mut tx = state.pool.begin().await?;
    let db_meta: Option<(Value, Option<String>)> = sqlx::query_as(
        "SELECT columns, calendar_date_col FROM note_databases WHERE id = $1 AND deleted_at IS NULL FOR UPDATE",
    )
    .bind(db_id)
    .fetch_optional(&mut *tx)
    .await?;

    let Some((columns, cal_date_col)) = db_meta else {
        return Err(AppError::NotFound("Tabela não encontrada".to_string()));
    };

    let (date_col_id, event_col_id) =
        find_database_calendar_cols(&columns, cal_date_col.as_deref());

    let mut props = if req.custom_props.is_object() {
        req.custom_props.clone()
    } else {
        json!({})
    };

    // Espelha `event_date_raw` <-> `custom_props[date_col]` e `event_type` <-> `custom_props[event_col]`
    let eff_date_raw: Option<String> = req.event_date_raw.clone().or_else(|| {
        date_col_id
            .as_deref()
            .and_then(|cid| props.get(cid))
            .and_then(Value::as_str)
            .map(ToOwned::to_owned)
    });
    if let (Some(ref cid), Some(ref raw)) = (&date_col_id, &eff_date_raw) {
        if let Some(m) = props.as_object_mut() {
            m.insert(cid.clone(), json!(raw));
        }
    }

    let eff_event_type: Option<String> = req
        .event_type
        .clone()
        .or_else(|| {
            event_col_id
                .as_deref()
                .and_then(|cid| props.get(cid))
                .and_then(Value::as_str)
                .map(ToOwned::to_owned)
        })
        .or_else(|| {
            if eff_date_raw.is_some() {
                Some("evento".to_string())
            } else {
                None
            }
        });
    if let (Some(ref cid), Some(ref et)) = (&event_col_id, &eff_event_type) {
        if let Some(m) = props.as_object_mut() {
            m.insert(cid.clone(), json!(et));
        }
    }

    let parsed = eff_date_raw.as_deref().and_then(parse_note_date);
    let linked_media = req.linked_media_entry_id.or_else(|| {
        req.event_fields
            .get("obra_id")
            .or_else(|| req.event_fields.get("obra"))
            .and_then(Value::as_str)
            .and_then(|s| Uuid::parse_str(s).ok())
    });

    let plain_text = req
        .doc_json
        .as_ref()
        .map(extract_plain_text_from_doc)
        .unwrap_or_default();

    let next_pos = match req.row_position {
        Some(p) => p,
        None => sqlx::query_scalar::<_, i32>(
            "SELECT COALESCE(MAX(row_position) + 1, 0) FROM notes WHERE database_id = $1 AND deleted_at IS NULL",
        )
        .bind(db_id)
        .fetch_one(&mut *tx)
        .await?,
    };

    let note_id = req.id.unwrap_or_else(Uuid::now_v7);
    let is_completed = req.is_completed.unwrap_or(false);
    let completed_at = if is_completed { Some(Utc::now()) } else { None };

    let note = sqlx::query_as::<_, NoteDto>(&format!(
        r#"
        INSERT INTO notes (
            id, database_id, row_position, kind, title, color, cover_node_id,
            plain_text, doc_json, custom_props,
            event_type, event_date_raw, event_start_date, event_end_date, event_start_min, event_end_min,
            event_fields, linked_media_entry_id, recurrence, is_completed, completed_at
        )
        VALUES ($1, $2, $3, 'notion', $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $14, $15, $16, $17, $18, $19, $20)
        RETURNING {NOTE_SELECT_COLS}
        "#
    ))
    .bind(note_id)
    .bind(db_id)
    .bind(next_pos)
    .bind(req.title.trim())
    .bind(req.color.as_deref())
    .bind(req.cover_node_id)
    .bind(&plain_text)
    .bind(&req.doc_json)
    .bind(&props)
    .bind(eff_event_type.as_deref())
    .bind(eff_date_raw.as_deref())
    .bind(parsed.as_ref().map(|p| p.d))
    .bind(parsed.as_ref().and_then(|p| p.df))
    .bind(parsed.as_ref().and_then(|p| p.h))
    .bind(parsed.as_ref().and_then(|p| p.hf))
    .bind(&req.event_fields)
    .bind(linked_media)
    .bind(&req.recurrence)
    .bind(is_completed)
    .bind(completed_at)
    .fetch_one(&mut *tx)
    .await?;

    sqlx::query(
        "UPDATE note_databases SET row_order = array_append(row_order, $2), version = version + 1, updated_at = now() WHERE id = $1",
    )
    .bind(db_id)
    .bind(note.id)
    .execute(&mut *tx)
    .await?;

    sync_note_auto_links(&mut tx, note.id, note.doc_json.as_ref(), linked_media).await?;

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

/// Converte o tipo de uma coluna de tabela preservando/convertendo valores nas linhas (`L.trocaTipo`).
pub async fn convert_database_column(
    State(state): State<AppState>,
    auth: AuthUser,
    Path(db_id): Path<Uuid>,
    Json(req): Json<ConvertColumnTypeRequest>,
) -> AppResult<Json<NoteDatabaseDto>> {
    const VALID_TYPES: &[&str] = &[
        "texto", "numero", "selecao", "multi", "status", "data", "evento", "caixa", "link",
        "email", "fone", "foto", "nota", "criada",
    ];
    if !VALID_TYPES.contains(&req.target_type.as_str()) {
        return Err(AppError::BadRequest(format!(
            "Tipo de coluna inválido: {}",
            req.target_type
        )));
    }

    let mut tx = state.pool.begin().await?;
    let cur_cols_opt: Option<Value> = sqlx::query_scalar(
        "SELECT columns FROM note_databases WHERE id = $1 AND deleted_at IS NULL FOR UPDATE",
    )
    .bind(db_id)
    .fetch_optional(&mut *tx)
    .await?;

    let Some(mut columns) = cur_cols_opt else {
        return Err(AppError::NotFound("Tabela não encontrada".to_string()));
    };

    let arr = columns
        .as_array_mut()
        .ok_or_else(|| AppError::Internal("columns inválido".to_string()))?;

    let col_obj = arr
        .iter_mut()
        .find(|c| c.get("id").and_then(Value::as_str) == Some(req.col_id.as_str()))
        .and_then(Value::as_object_mut)
        .ok_or_else(|| AppError::NotFound("Coluna não encontrada".to_string()))?;

    if col_obj.get("tipo").and_then(Value::as_str) == Some("nome") {
        return Err(AppError::BadRequest(
            "Coluna principal 'nome' não pode mudar de tipo".to_string(),
        ));
    }

    col_obj.insert("tipo".to_string(), json!(req.target_type));
    if req.target_type == "numero" {
        col_obj.insert(
            "fmt".to_string(),
            json!(req.target_fmt.as_deref().unwrap_or("num")),
        );
    } else {
        col_obj.remove("fmt");
    }
    if matches!(req.target_type.as_str(), "selecao" | "multi" | "status")
        && !col_obj.contains_key("opc")
    {
        col_obj.insert("opc".to_string(), json!([]));
    }

    let has_date_col = compute_has_date_column(&columns);
    let (cal_date_col, _) = find_database_calendar_cols(&columns, None);

    // Converte valores nas linhas para o novo tipo
    let rows: Vec<(Uuid, Value)> = sqlx::query_as(
        "SELECT id, custom_props FROM notes WHERE database_id = $1 AND deleted_at IS NULL FOR UPDATE",
    )
    .bind(db_id)
    .fetch_all(&mut *tx)
    .await?;

    for (nid, mut props) in rows {
        let Some(old_val) = props.get(&req.col_id).cloned() else {
            continue;
        };
        let as_str = match &old_val {
            Value::String(s) => s.trim().to_string(),
            Value::Number(n) => n.to_string(),
            Value::Bool(b) => if *b { "true".to_string() } else { String::new() },
            _ => String::new(),
        };
        let converted = match req.target_type.as_str() {
            "numero" => as_str
                .replace('.', "")
                .replace(',', ".")
                .parse::<f64>()
                .ok()
                .map(|n| json!(n))
                .unwrap_or(Value::Null),
            "nota" => as_str
                .parse::<i64>()
                .ok()
                .map(|n| json!(n.clamp(1, 5)))
                .unwrap_or(Value::Null),
            "caixa" => json!(matches!(
                as_str.to_lowercase().as_str(),
                "sim" | "true" | "1" | "x"
            )),
            "data" => {
                if parse_note_date(&as_str).is_some() {
                    json!(as_str)
                } else {
                    Value::Null
                }
            }
            "texto" | "link" | "email" | "fone" => {
                if as_str.is_empty() {
                    Value::Null
                } else {
                    json!(as_str)
                }
            }
            _ => old_val,
        };

        if let Some(m) = props.as_object_mut() {
            if converted.is_null() {
                m.remove(&req.col_id);
            } else {
                m.insert(req.col_id.clone(), converted.clone());
            }
        }

        let parsed_date = if req.target_type == "data" {
            converted.as_str().and_then(parse_note_date)
        } else {
            None
        };

        sqlx::query(
            r#"
            UPDATE notes
            SET custom_props = $2,
                event_date_raw = CASE WHEN $3 = 'data' THEN $4 ELSE event_date_raw END,
                event_start_date = CASE WHEN $3 = 'data' THEN $5 ELSE event_start_date END,
                event_end_date = CASE WHEN $3 = 'data' THEN $6 ELSE event_end_date END,
                event_start_min = CASE WHEN $3 = 'data' THEN $7 ELSE event_start_min END,
                event_end_min = CASE WHEN $3 = 'data' THEN $8 ELSE event_end_min END,
                version = version + 1,
                updated_at = now()
            WHERE id = $1
            "#,
        )
        .bind(nid)
        .bind(&props)
        .bind(&req.target_type)
        .bind(converted.as_str())
        .bind(parsed_date.as_ref().map(|p| p.d))
        .bind(parsed_date.as_ref().and_then(|p| p.df))
        .bind(parsed_date.as_ref().and_then(|p| p.h))
        .bind(parsed_date.as_ref().and_then(|p| p.hf))
        .execute(&mut *tx)
        .await?;
    }

    let db = sqlx::query_as::<_, NoteDatabaseDto>(
        r#"
        UPDATE note_databases
        SET columns = $2,
            has_date_column = $3,
            calendar_date_col = $4,
            version = version + 1,
            updated_at = now()
        WHERE id = $1
        RETURNING
            id, owner_note_id, name, color, default_view, group_by_col,
            calendar_date_col, calendar_visible, has_date_column,
            columns, filters, sort_config, calculations, row_order,
            0::bigint AS row_count, version, created_at, updated_at
        "#,
    )
    .bind(db_id)
    .bind(&columns)
    .bind(has_date_col)
    .bind(cal_date_col.as_deref())
    .fetch_one(&mut *tx)
    .await?;

    append_sync_event(
        &mut tx,
        "note_database",
        db.id,
        "upsert",
        SERVER_OP_SCHEMA_VERSION,
        serde_json::to_value(&db).unwrap_or_else(|_| json!({})),
        Some(auth.device_id),
    )
    .await?;

    tx.commit().await?;
    Ok(Json(db))
}

// =============================================================================
// Handlers: Notas, Notas Rápidas, Blocos, Tarefas e Grafo Global
// =============================================================================

pub async fn list_notes(
    State(state): State<AppState>,
    _auth: AuthUser,
    Query(q): Query<ListNotesQuery>,
) -> AppResult<Json<Vec<NoteDto>>> {
    let cols = if q.include_doc {
        NOTE_SELECT_COLS
    } else {
        NOTE_SELECT_COLS_NO_DOC
    };
    let limit = q.limit.clamp(1, 500);

    let notes = sqlx::query_as::<_, NoteDto>(&format!(
        r#"
        SELECT {cols}
        FROM notes
        WHERE deleted_at IS NULL
          AND ($1::text IS NULL OR kind = $1)
          AND ($2::uuid IS NULL OR folder_id = $2)
          AND ($3::uuid IS NULL OR database_id = $3)
          AND ($4 = FALSE OR database_id IS NULL)
        ORDER BY is_pinned DESC, updated_at DESC
        LIMIT $5
        "#
    ))
    .bind(q.kind.as_deref())
    .bind(q.folder_id)
    .bind(q.database_id)
    .bind(q.standalone_only)
    .bind(limit)
    .fetch_all(&state.pool)
    .await?;

    Ok(Json(notes))
}

pub async fn get_note_detail(
    State(state): State<AppState>,
    _auth: AuthUser,
    Path(note_id): Path<Uuid>,
) -> AppResult<Json<NoteDetailResponse>> {
    let note = sqlx::query_as::<_, NoteDto>(&format!(
        "SELECT {NOTE_SELECT_COLS} FROM notes WHERE id = $1 AND deleted_at IS NULL"
    ))
    .bind(note_id)
    .fetch_optional(&state.pool)
    .await?
    .ok_or_else(|| AppError::NotFound("Nota não encontrada".to_string()))?;

    let blocks_fut = sqlx::query_as::<_, NoteBlockDto>(
        r#"
        SELECT id, note_id, parent_block_id, sort_key, block_type, content, version, updated_at
        FROM note_blocks
        WHERE note_id = $1 AND deleted_at IS NULL
        ORDER BY sort_key ASC, id ASC
        "#,
    )
    .bind(note_id)
    .fetch_all(&state.pool);

    let backlinks_fut = sqlx::query_scalar::<_, i64>(
        r#"
        SELECT COUNT(*)::bigint
        FROM entity_links
        WHERE target_type = 'note' AND target_id = $1 AND deleted_at IS NULL
        "#,
    )
    .bind(note_id)
    .fetch_one(&state.pool);

    let (blocks, backlinks_count) = tokio::try_join!(blocks_fut, backlinks_fut)?;
    let tasks = extract_tasks_from_doc(note.doc_json.as_ref(), None);

    Ok(Json(NoteDetailResponse {
        note,
        blocks,
        tasks,
        backlinks_count,
    }))
}

pub async fn create_note(
    State(state): State<AppState>,
    auth: AuthUser,
    Json(req): Json<CreateNoteRequest>,
) -> AppResult<Json<NoteDto>> {
    if !matches!(req.kind.as_str(), "notion" | "quick" | "handwritten") {
        return Err(AppError::BadRequest(
            "kind deve ser 'notion', 'quick' ou 'handwritten'".to_string(),
        ));
    }

    let id = req.id.unwrap_or_else(Uuid::now_v7);
    let plain_text = req
        .doc_json
        .as_ref()
        .map(extract_plain_text_from_doc)
        .unwrap_or_default();
    let parsed_date = req.event_date_raw.as_deref().and_then(parse_note_date);

    let mut tx = state.pool.begin().await?;
    let note = sqlx::query_as::<_, NoteDto>(&format!(
        r#"
        INSERT INTO notes (
            id, parent_note_id, folder_id, database_id, kind, title, icon, color, cover_node_id,
            plain_text, doc_json, custom_props,
            event_type, event_date_raw, event_start_date, event_end_date, event_start_min, event_end_min,
            event_fields, linked_media_entry_id, recurrence
        )
        VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $14, $15, $16, $17, $18, $19, $20, $21)
        RETURNING {NOTE_SELECT_COLS}
        "#
    ))
    .bind(id)
    .bind(req.parent_note_id)
    .bind(req.folder_id)
    .bind(req.database_id)
    .bind(&req.kind)
    .bind(req.title.trim())
    .bind(req.icon.as_deref())
    .bind(req.color.as_deref())
    .bind(req.cover_node_id)
    .bind(&plain_text)
    .bind(&req.doc_json)
    .bind(&req.custom_props)
    .bind(req.event_type.as_deref())
    .bind(req.event_date_raw.as_deref())
    .bind(parsed_date.as_ref().map(|p| p.d))
    .bind(parsed_date.as_ref().and_then(|p| p.df))
    .bind(parsed_date.as_ref().and_then(|p| p.h))
    .bind(parsed_date.as_ref().and_then(|p| p.hf))
    .bind(&req.event_fields)
    .bind(req.linked_media_entry_id)
    .bind(&req.recurrence)
    .fetch_one(&mut *tx)
    .await?;

    sync_note_auto_links(
        &mut tx,
        note.id,
        note.doc_json.as_ref(),
        note.linked_media_entry_id,
    )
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

pub async fn patch_note(
    State(state): State<AppState>,
    auth: AuthUser,
    Path(note_id): Path<Uuid>,
    Json(req): Json<PatchNoteRequest>,
) -> AppResult<Json<NoteDto>> {
    if let Some(ref k) = req.kind {
        if !matches!(k.as_str(), "notion" | "quick" | "handwritten") {
            return Err(AppError::BadRequest("kind inválido".to_string()));
        }
    }

    let mut tx = state.pool.begin().await?;

    let (upd_parent, next_parent) = match req.parent_note_id {
        PatchField::Absent => (false, None),
        PatchField::Null => (true, None),
        PatchField::Value(pid) => {
            if pid == note_id {
                return Err(AppError::BadRequest(
                    "Nota não pode ser pai de si mesma".to_string(),
                ));
            }
            (true, Some(pid))
        }
    };
    let (upd_folder, next_folder) = match req.folder_id {
        PatchField::Absent => (false, None),
        PatchField::Null => (true, None),
        PatchField::Value(v) => (true, Some(v)),
    };
    let (upd_db, next_db) = match req.database_id {
        PatchField::Absent => (false, None),
        PatchField::Null => (true, None),
        PatchField::Value(v) => (true, Some(v)),
    };
    let (upd_icon, next_icon) = match req.icon {
        PatchField::Absent => (false, None),
        PatchField::Null => (true, None),
        PatchField::Value(v) => (true, Some(v)),
    };
    let (upd_color, next_color) = match req.color {
        PatchField::Absent => (false, None),
        PatchField::Null => (true, None),
        PatchField::Value(v) => (true, Some(v)),
    };
    let (upd_cover, next_cover) = match req.cover_node_id {
        PatchField::Absent => (false, None),
        PatchField::Null => (true, None),
        PatchField::Value(v) => (true, Some(v)),
    };
    let (upd_porder, next_porder) = match req.pinned_order {
        PatchField::Absent => (false, None),
        PatchField::Null => (true, None),
        PatchField::Value(v) => (true, Some(v)),
    };
    let (upd_ev_type, next_ev_type) = match req.event_type {
        PatchField::Absent => (false, None),
        PatchField::Null => (true, None),
        PatchField::Value(v) => (true, Some(v)),
    };
    let (upd_ev_date, next_ev_date_raw, parsed_ev_date) = match req.event_date_raw {
        PatchField::Absent => (false, None, None),
        PatchField::Null => (true, None, None),
        PatchField::Value(raw) => {
            let p = parse_note_date(&raw);
            (true, Some(raw), p)
        }
    };
    let (upd_linked_media, next_linked_media) = match req.linked_media_entry_id {
        PatchField::Absent => (false, None),
        PatchField::Null => (true, None),
        PatchField::Value(v) => (true, Some(v)),
    };
    let (upd_rec, next_rec) = match req.recurrence {
        PatchField::Absent => (false, None),
        PatchField::Null => (true, None),
        PatchField::Value(v) => (true, Some(v)),
    };

    let next_plain = req.doc_json.as_ref().map(extract_plain_text_from_doc);

    let note = sqlx::query_as::<_, NoteDto>(&format!(
        r#"
        UPDATE notes
        SET title = COALESCE($2, title),
            kind = COALESCE($3, kind),
            parent_note_id = CASE WHEN $4::bool THEN $5 ELSE parent_note_id END,
            folder_id = CASE WHEN $6::bool THEN $7 ELSE folder_id END,
            database_id = CASE WHEN $8::bool THEN $9 ELSE database_id END,
            row_position = COALESCE($10, row_position),
            icon = CASE WHEN $11::bool THEN $12 ELSE icon END,
            color = CASE WHEN $13::bool THEN $14 ELSE color END,
            cover_node_id = CASE WHEN $15::bool THEN $16 ELSE cover_node_id END,
            doc_json = COALESCE($17, doc_json),
            plain_text = COALESCE($18, plain_text),
            is_pinned = COALESCE($19, is_pinned),
            pinned_order = CASE WHEN $20::bool THEN $21 ELSE pinned_order END,
            custom_props = CASE
                WHEN $22::jsonb IS NOT NULL THEN jsonb_strip_nulls(custom_props || $22::jsonb)
                ELSE custom_props
            END,
            event_type = CASE WHEN $23::bool THEN $24 ELSE event_type END,
            event_date_raw = CASE WHEN $25::bool THEN $26 ELSE event_date_raw END,
            event_start_date = CASE WHEN $25::bool THEN $27 ELSE event_start_date END,
            event_end_date = CASE WHEN $25::bool THEN $28 ELSE event_end_date END,
            event_start_min = CASE WHEN $25::bool THEN $29 ELSE event_start_min END,
            event_end_min = CASE WHEN $25::bool THEN $30 ELSE event_end_min END,
            event_fields = CASE
                WHEN $31::jsonb IS NOT NULL THEN jsonb_strip_nulls(event_fields || $31::jsonb)
                ELSE event_fields
            END,
            linked_media_entry_id = CASE WHEN $32::bool THEN $33 ELSE linked_media_entry_id END,
            recurrence = CASE WHEN $34::bool THEN $35 ELSE recurrence END,
            is_completed = COALESCE($36, is_completed),
            completed_at = CASE
                WHEN $36::bool IS TRUE AND is_completed IS FALSE THEN now()
                WHEN $36::bool IS FALSE THEN NULL
                ELSE completed_at
            END,
            version = version + 1,
            updated_at = now()
        WHERE id = $1 AND deleted_at IS NULL
        RETURNING {NOTE_SELECT_COLS}
        "#
    ))
    .bind(note_id)
    .bind(req.title.as_deref().map(str::trim))
    .bind(req.kind.as_deref())
    .bind(upd_parent)
    .bind(next_parent)
    .bind(upd_folder)
    .bind(next_folder)
    .bind(upd_db)
    .bind(next_db)
    .bind(req.row_position)
    .bind(upd_icon)
    .bind(next_icon)
    .bind(upd_color)
    .bind(next_color)
    .bind(upd_cover)
    .bind(next_cover)
    .bind(&req.doc_json)
    .bind(next_plain.as_deref())
    .bind(req.is_pinned)
    .bind(upd_porder)
    .bind(next_porder)
    .bind(&req.custom_props)
    .bind(upd_ev_type)
    .bind(next_ev_type)
    .bind(upd_ev_date)
    .bind(next_ev_date_raw)
    .bind(parsed_ev_date.as_ref().map(|p| p.d))
    .bind(parsed_ev_date.as_ref().and_then(|p| p.df))
    .bind(parsed_ev_date.as_ref().and_then(|p| p.h))
    .bind(parsed_ev_date.as_ref().and_then(|p| p.hf))
    .bind(&req.event_fields)
    .bind(upd_linked_media)
    .bind(next_linked_media)
    .bind(upd_rec)
    .bind(&next_rec)
    .bind(req.is_completed)
    .fetch_optional(&mut *tx)
    .await?
    .ok_or_else(|| AppError::NotFound("Nota não encontrada".to_string()))?;

    // Se a nota pertence a uma tabela e `custom_props` alterou a coluna de data/evento, ressincroniza
    let final_note = if let Some(db_id) = note.database_id {
        if req.custom_props.is_some() && !upd_ev_date && !upd_ev_type {
            let db_meta: Option<(Value, Option<String>)> = sqlx::query_as(
                "SELECT columns, calendar_date_col FROM note_databases WHERE id = $1",
            )
            .bind(db_id)
            .fetch_optional(&mut *tx)
            .await?;

            if let Some((cols, cal_col)) = db_meta {
                let (d_col, e_col) = find_database_calendar_cols(&cols, cal_col.as_deref());
                let prop_date = d_col
                    .as_deref()
                    .and_then(|cid| note.custom_props.get(cid))
                    .and_then(Value::as_str);
                let prop_ev = e_col
                    .as_deref()
                    .and_then(|cid| note.custom_props.get(cid))
                    .and_then(Value::as_str);
                let p_date = prop_date.and_then(parse_note_date);

                sqlx::query_as::<_, NoteDto>(&format!(
                    r#"
                    UPDATE notes
                    SET event_date_raw = $2,
                        event_start_date = $3,
                        event_end_date = $4,
                        event_start_min = $5,
                        event_end_min = $6,
                        event_type = COALESCE($7, event_type)
                    WHERE id = $1
                    RETURNING {NOTE_SELECT_COLS}
                    "#
                ))
                .bind(note.id)
                .bind(prop_date)
                .bind(p_date.as_ref().map(|p| p.d))
                .bind(p_date.as_ref().and_then(|p| p.df))
                .bind(p_date.as_ref().and_then(|p| p.h))
                .bind(p_date.as_ref().and_then(|p| p.hf))
                .bind(prop_ev)
                .fetch_one(&mut *tx)
                .await?
            } else {
                note
            }
        } else {
            note
        }
    } else {
        note
    };

    if req.doc_json.is_some() || upd_linked_media {
        sync_note_auto_links(
            &mut tx,
            final_note.id,
            final_note.doc_json.as_ref(),
            final_note.linked_media_entry_id,
        )
        .await?;
    }

    append_sync_event(
        &mut tx,
        "note",
        final_note.id,
        "upsert",
        SERVER_OP_SCHEMA_VERSION,
        serde_json::to_value(&final_note).unwrap_or_else(|_| json!({})),
        Some(auth.device_id),
    )
    .await?;

    tx.commit().await?;
    Ok(Json(final_note))
}

/// Promove uma Nota Rápida (`kind = 'quick'`) para Nota completa (`kind = 'notion'`),
/// extraindo a 1ª linha como título e opcionalmente movendo para um caderno/pasta (`NT.promove`).
pub async fn promote_quick_note(
    State(state): State<AppState>,
    auth: AuthUser,
    Path(note_id): Path<Uuid>,
    Json(req): Json<PromoteNoteRequest>,
) -> AppResult<Json<NoteDto>> {
    let mut tx = state.pool.begin().await?;
    let existing = sqlx::query_as::<_, NoteDto>(&format!(
        "SELECT {NOTE_SELECT_COLS} FROM notes WHERE id = $1 AND deleted_at IS NULL FOR UPDATE"
    ))
    .bind(note_id)
    .fetch_optional(&mut *tx)
    .await?
    .ok_or_else(|| AppError::NotFound("Nota não encontrada".to_string()))?;

    let mut next_doc = existing.doc_json.clone();
    let derived_title = if let Some(explicit) = req.title.as_deref().map(str::trim).filter(|s| !s.is_empty()) {
        explicit.to_string()
    } else if !existing.title.trim().is_empty() {
        existing.title.clone()
    } else if let Some(arr) = next_doc.as_ref().and_then(Value::as_array) {
        if let Some(first) = arr.first() {
            let line = extract_plain_text_from_doc(first);
            let title_cut: String = line.chars().take(80).collect();
            if arr.len() > 1 {
                next_doc = Some(Value::Array(arr[1..].to_vec()));
            }
            title_cut
        } else {
            String::new()
        }
    } else {
        existing.plain_text.lines().next().unwrap_or("").chars().take(80).collect()
    };

    let next_plain = next_doc
        .as_ref()
        .map(extract_plain_text_from_doc)
        .unwrap_or_else(|| existing.plain_text.clone());

    let promoted = sqlx::query_as::<_, NoteDto>(&format!(
        r#"
        UPDATE notes
        SET kind = 'notion',
            title = $2,
            folder_id = COALESCE($3, folder_id),
            doc_json = $4,
            plain_text = $5,
            version = version + 1,
            updated_at = now()
        WHERE id = $1
        RETURNING {NOTE_SELECT_COLS}
        "#
    ))
    .bind(note_id)
    .bind(derived_title.trim())
    .bind(req.folder_id)
    .bind(&next_doc)
    .bind(&next_plain)
    .fetch_one(&mut *tx)
    .await?;

    append_sync_event(
        &mut tx,
        "note",
        promoted.id,
        "upsert",
        SERVER_OP_SCHEMA_VERSION,
        serde_json::to_value(&promoted).unwrap_or_else(|_| json!({})),
        Some(auth.device_id),
    )
    .await?;

    tx.commit().await?;
    Ok(Json(promoted))
}

/// Alterna o checkbox de um item de tarefa (`taskItem`) direto no `doc_json` de uma nota rápida ou página.
pub async fn toggle_note_task(
    State(state): State<AppState>,
    auth: AuthUser,
    Path((note_id, task_index)): Path<(Uuid, usize)>,
) -> AppResult<Json<Value>> {
    let mut tx = state.pool.begin().await?;
    let doc_opt: Option<Option<Value>> = sqlx::query_scalar(
        "SELECT doc_json FROM notes WHERE id = $1 AND deleted_at IS NULL FOR UPDATE",
    )
    .bind(note_id)
    .fetch_optional(&mut *tx)
    .await?;

    let Some(Some(mut doc)) = doc_opt else {
        return Err(AppError::NotFound(
            "Nota sem documento estruturado (doc_json)".to_string(),
        ));
    };

    let Some(new_checked) = toggle_task_in_doc(&mut doc, task_index) else {
        return Err(AppError::BadRequest(format!(
            "Índice de tarefa {task_index} não encontrado na nota"
        )));
    };

    let tasks = extract_tasks_from_doc(Some(&doc), None);
    let ver: i64 = sqlx::query_scalar(
        "UPDATE notes SET doc_json = $2, version = version + 1, updated_at = now() WHERE id = $1 RETURNING version",
    )
    .bind(note_id)
    .bind(&doc)
    .fetch_one(&mut *tx)
    .await?;

    append_sync_event(
        &mut tx,
        "note",
        note_id,
        "upsert",
        SERVER_OP_SCHEMA_VERSION,
        json!({ "id": note_id, "doc_json": doc, "version": ver }),
        Some(auth.device_id),
    )
    .await?;

    tx.commit().await?;
    Ok(Json(json!({
        "note_id": note_id,
        "task_index": task_index,
        "checked": new_checked,
        "tasks": tasks,
        "version": ver,
    })))
}

pub async fn delete_note(
    State(state): State<AppState>,
    auth: AuthUser,
    Path(note_id): Path<Uuid>,
) -> AppResult<Json<Value>> {
    let mut tx = state.pool.begin().await?;
    let affected = sqlx::query(
        "UPDATE notes SET deleted_at = now(), version = version + 1, updated_at = now() WHERE id = $1 AND deleted_at IS NULL",
    )
    .bind(note_id)
    .execute(&mut *tx)
    .await?
    .rows_affected();

    if affected == 0 {
        return Err(AppError::NotFound("Nota não encontrada".to_string()));
    }

    let seq = append_sync_event(
        &mut tx,
        "note",
        note_id,
        "delete",
        SERVER_OP_SCHEMA_VERSION,
        json!({ "id": note_id, "deleted": true }),
        Some(auth.device_id),
    )
    .await?;

    tx.commit().await?;
    Ok(Json(json!({ "deleted_id": note_id, "sync_seq": seq })))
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

pub async fn delete_link(
    State(state): State<AppState>,
    auth: AuthUser,
    Path(link_id): Path<Uuid>,
) -> AppResult<Json<Value>> {
    let mut tx = state.pool.begin().await?;
    let affected = sqlx::query(
        "UPDATE entity_links SET deleted_at = now() WHERE id = $1 AND deleted_at IS NULL",
    )
    .bind(link_id)
    .execute(&mut *tx)
    .await?
    .rows_affected();

    if affected == 0 {
        return Err(AppError::NotFound("Link não encontrado".to_string()));
    }

    let seq = append_sync_event(
        &mut tx,
        "entity_link",
        link_id,
        "delete",
        SERVER_OP_SCHEMA_VERSION,
        json!({ "id": link_id, "deleted": true }),
        Some(auth.device_id),
    )
    .await?;

    tx.commit().await?;
    Ok(Json(json!({ "deleted_id": link_id, "sync_seq": seq })))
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
