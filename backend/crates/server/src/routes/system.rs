use std::path::Path;

use axum::extract::State;
use axum::Json;
use chrono::{DateTime, Utc};
use cloud_core::models::{
    EntertainmentCountsByKind, EntertainmentStorageBreakdown, FilesStorageBreakdown,
    HomeOverviewDto, NodeDto, NotesStorageBreakdown, SidebarItemDto, StorageOverviewDto,
};
use cloud_core::SERVER_OP_SCHEMA_VERSION;
use serde::Deserialize;
use serde_json::{json, Value};
use sqlx::{FromRow, Postgres, Transaction};
use uuid::Uuid;

use crate::auth::AuthUser;
use crate::error::{AppError, AppResult};
use crate::state::AppState;
use crate::sync_log::append_sync_event;

#[derive(Debug, Deserialize)]
pub struct MarkOpenedRequest {
    /// `node` | `note` | `media_entry`
    pub entity_type: String,
    pub entity_id: Uuid,
}

#[derive(Debug, FromRow)]
struct PinnedRecentRow {
    entity_type: String,
    entity_id: Uuid,
    subtype: String,
    title: String,
    subtitle: Option<String>,
    icon: Option<String>,
    thumbhash: Option<String>,
    blake3_hash: Option<String>,
    cover_rel_path: Option<String>,
    folder_style: Option<Value>,
    is_pinned: bool,
    pinned_order: Option<i32>,
    updated_at: DateTime<Utc>,
}

impl From<PinnedRecentRow> for SidebarItemDto {
    fn from(r: PinnedRecentRow) -> Self {
        Self {
            entity_type: r.entity_type,
            entity_id: r.entity_id,
            subtype: r.subtype,
            title: r.title,
            subtitle: r.subtitle,
            icon: r.icon,
            thumbhash: r.thumbhash,
            blake3_hash: r.blake3_hash,
            cover_rel_path: r.cover_rel_path,
            folder_style: r.folder_style,
            is_pinned: r.is_pinned,
            pinned_order: r.pinned_order,
            updated_at: r.updated_at,
        }
    }
}

#[derive(Debug, FromRow)]
struct RecentFileRow {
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
}

impl From<RecentFileRow> for NodeDto {
    fn from(r: RecentFileRow) -> Self {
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
            item_count: 0,
            preview_hashes: Vec::new(),
        }
    }
}

/// Helper compartilhado para gravar trilha de atividade por dispositivo em `activity_events`.
pub async fn record_activity(
    tx: &mut Transaction<'_, Postgres>,
    entity_type: &str,
    entity_id: Uuid,
    device_id: Option<Uuid>,
    action: &str,
    details: Value,
) -> Result<String, sqlx::Error> {
    let device_name: String = if let Some(did) = device_id {
        sqlx::query_scalar("SELECT name FROM devices WHERE id = $1")
            .bind(did)
            .fetch_optional(&mut **tx)
            .await?
            .unwrap_or_else(|| "Dispositivo".to_string())
    } else {
        "Sistema".to_string()
    };

    sqlx::query(
        r#"
        INSERT INTO activity_events (id, entity_type, entity_id, device_id, device_name, action, details)
        VALUES ($1, $2, $3, $4, $5, $6, $7)
        "#,
    )
    .bind(Uuid::now_v7())
    .bind(entity_type)
    .bind(entity_id)
    .bind(device_id)
    .bind(&device_name)
    .bind(action)
    .bind(details)
    .execute(&mut **tx)
    .await?;

    Ok(device_name)
}

#[cfg(unix)]
fn read_disk_stats(path: &Path) -> (i64, i64, i64) {
    use std::ffi::CString;
    use std::os::unix::ffi::OsStrExt;

    let Ok(c_path) = CString::new(path.as_os_str().as_bytes()) else {
        return (0, 0, 0);
    };
    let mut stat: libc::statvfs = unsafe { std::mem::zeroed() };
    let rc = unsafe { libc::statvfs(c_path.as_ptr(), &mut stat) };
    if rc != 0 {
        return (0, 0, 0);
    }

    let frag = stat.f_frsize as u128;
    let total = (stat.f_blocks as u128).saturating_mul(frag);
    let avail = (stat.f_bavail as u128).saturating_mul(frag);
    let free_raw = (stat.f_bfree as u128).saturating_mul(frag);
    let used = total.saturating_sub(free_raw);

    (
        total.min(i64::MAX as u128) as i64,
        used.min(i64::MAX as u128) as i64,
        avail.min(i64::MAX as u128) as i64,
    )
}

#[cfg(not(unix))]
fn read_disk_stats(_path: &Path) -> (i64, i64, i64) {
    (0, 0, 0)
}

fn dir_size_bytes(dir: &Path) -> i64 {
    let Ok(entries) = std::fs::read_dir(dir) else {
        return 0;
    };
    let mut total: i64 = 0;
    for entry in entries.flatten() {
        if let Ok(meta) = entry.metadata() {
            if meta.is_file() {
                total = total.saturating_add(meta.len().min(i64::MAX as u64) as i64);
            }
        }
    }
    total
}

/// Widget "Notebook de casa — Armazenamento": espaço real do disco (`statvfs`)
/// + breakdown por módulo (Arquivos, Anotações, Entretenimento + contadores por tipo).
pub async fn get_storage_overview(
    State(state): State<AppState>,
    _auth: AuthUser,
) -> AppResult<Json<StorageOverviewDto>> {
    let storage_root = state.config.storage_root.clone();
    let disk_fut = tokio::task::spawn_blocking(move || {
        let (total, used, free) = read_disk_stats(&storage_root);
        let catalog_bytes = dir_size_bytes(&storage_root.join("thumbnails").join("catalog"));
        (total, used, free, catalog_bytes)
    });

    // 1. Arquivos e Anexos de Anotações em 1 query única sobre `nodes`
    let nodes_stats_fut = sqlx::query_as::<_, (i64, i64, i64, i64, i64)>(
        r#"
        SELECT
            COALESCE(SUM(size_bytes) FILTER (WHERE kind = 'file' AND is_attachment = FALSE), 0)::bigint,
            COUNT(*) FILTER (WHERE kind = 'file' AND is_attachment = FALSE)::bigint,
            COUNT(*) FILTER (WHERE kind = 'folder' AND is_attachment = FALSE)::bigint,
            COALESCE(SUM(size_bytes) FILTER (WHERE kind = 'file' AND is_attachment = TRUE), 0)::bigint,
            COUNT(*) FILTER (WHERE kind = 'file' AND is_attachment = TRUE)::bigint
        FROM nodes
        WHERE deleted_at IS NULL
        "#,
    )
    .fetch_one(&state.pool);

    // 2. Contagem de Anotações (notas, rápidas, cadernos, tabelas, eventos de calendário) + bytes textuais
    let notes_stats_fut = sqlx::query_as::<_, (i64, i64, i64, i64, i64, i64)>(
        r#"
        SELECT
            (SELECT COUNT(*) FROM notes WHERE deleted_at IS NULL AND database_id IS NULL)::bigint,
            (SELECT COUNT(*) FROM notes WHERE deleted_at IS NULL AND kind = 'quick')::bigint,
            (SELECT COUNT(*) FROM note_folders WHERE deleted_at IS NULL)::bigint,
            (SELECT COUNT(*) FROM note_databases WHERE deleted_at IS NULL)::bigint,
            (SELECT COUNT(*) FROM notes WHERE deleted_at IS NULL AND database_id IS NOT NULL AND event_start_date IS NOT NULL)::bigint,
            COALESCE((
                SELECT SUM(octet_length(content::text))
                FROM note_blocks
                WHERE deleted_at IS NULL
            ), 0)::bigint + COALESCE((
                SELECT SUM(octet_length(doc_json::text))
                FROM notes
                WHERE deleted_at IS NULL AND doc_json IS NOT NULL
            ), 0)::bigint
        "#,
    )
    .fetch_one(&state.pool);

    // 3. Entretenimento por tipo + bytes de arquivos eventualmente vinculados a obras via entity_links
    let ent_counts_fut = sqlx::query_as::<_, (i64, i64, i64, i64, i64, i64, i64)>(
        r#"
        SELECT
            COUNT(*)::bigint,
            COUNT(*) FILTER (WHERE kind = 'manga')::bigint,
            COUNT(*) FILTER (WHERE kind = 'anime')::bigint,
            COUNT(*) FILTER (WHERE kind = 'movie')::bigint,
            COUNT(*) FILTER (WHERE kind = 'series')::bigint,
            COUNT(*) FILTER (WHERE kind = 'book')::bigint,
            COUNT(*) FILTER (WHERE kind = 'game')::bigint
        FROM media_entries
        WHERE deleted_at IS NULL
        "#,
    )
    .fetch_one(&state.pool);

    let ent_linked_bytes_fut = sqlx::query_scalar::<_, i64>(
        r#"
        SELECT COALESCE(SUM(n.size_bytes), 0)::bigint
        FROM nodes n
        WHERE n.deleted_at IS NULL
          AND n.kind = 'file'
          AND EXISTS (
              SELECT 1 FROM entity_links l
              WHERE l.deleted_at IS NULL
                AND (
                    (l.source_type = 'media_entry' AND l.target_type = 'node' AND l.target_id = n.id)
                    OR (l.target_type = 'media_entry' AND l.source_type = 'node' AND l.source_id = n.id)
                )
          )
        "#,
    )
    .fetch_one(&state.pool);

    let (disk_res, nodes_res, notes_res, ent_counts_res, ent_linked_res) = tokio::join!(
        disk_fut,
        nodes_stats_fut,
        notes_stats_fut,
        ent_counts_fut,
        ent_linked_bytes_fut
    );

    let (disk_total_bytes, disk_used_bytes, disk_free_bytes, catalog_bytes) =
        disk_res.unwrap_or((0, 0, 0, 0));
    let (file_bytes, file_count, folder_count, attach_bytes, attach_count) = nodes_res?;
    let (
        note_count,
        quick_note_count,
        note_folder_count,
        database_count,
        calendar_event_count,
        note_text_bytes,
    ) = notes_res?;
    let (total_titles, manga, anime, movie, series, book, game) = ent_counts_res?;
    let ent_linked_bytes = ent_linked_res?;

    Ok(Json(StorageOverviewDto {
        server_name: state.config.server_name.clone(),
        connected: true,
        disk_total_bytes,
        disk_used_bytes,
        disk_free_bytes,
        files: FilesStorageBreakdown {
            bytes: file_bytes,
            file_count,
            folder_count,
        },
        notes: NotesStorageBreakdown {
            bytes: attach_bytes.saturating_add(note_text_bytes),
            note_count,
            quick_note_count,
            folder_count: note_folder_count,
            database_count,
            calendar_event_count,
            attachment_count: attach_count,
        },
        entertainment: EntertainmentStorageBreakdown {
            bytes: catalog_bytes.saturating_add(ent_linked_bytes),
            total_titles,
            by_kind: EntertainmentCountsByKind {
                manga,
                anime,
                movie,
                series,
                book,
                game,
            },
        },
    }))
}

/// Sidebar unificada ("Fixados" + "Recentes" cross-module) e feed "Hoje / Ontem" da tela Início.
pub async fn get_home_overview(
    State(state): State<AppState>,
    _auth: AuthUser,
) -> AppResult<Json<HomeOverviewDto>> {
    let pinned_fut = sqlx::query_as::<_, PinnedRecentRow>(
        r#"
        SELECT * FROM (
            SELECT
                'node'::text AS entity_type,
                n.id AS entity_id,
                n.kind AS subtype,
                n.name AS title,
                NULL::text AS subtitle,
                NULL::text AS icon,
                n.thumbhash,
                n.blake3_hash,
                NULL::text AS cover_rel_path,
                CASE WHEN n.kind = 'folder' THEN n.folder_style ELSE NULL END AS folder_style,
                n.is_pinned,
                n.pinned_order,
                n.updated_at
            FROM nodes n
            WHERE n.is_pinned = TRUE AND n.deleted_at IS NULL AND n.is_attachment = FALSE

            UNION ALL

            SELECT
                'note'::text,
                nt.id,
                nt.kind,
                nt.title,
                NULL::text,
                nt.icon,
                NULL::text,
                NULL::text,
                NULL::text,
                NULL::jsonb,
                nt.is_pinned,
                nt.pinned_order,
                nt.updated_at
            FROM notes nt
            WHERE nt.is_pinned = TRUE AND nt.deleted_at IS NULL

            UNION ALL

            SELECT
                'media_entry'::text,
                m.id,
                m.kind,
                m.title,
                CASE
                    WHEN m.kind = 'manga' AND m.current_page > 0 THEN format('vol. %s · pág. %s', m.current_volume, m.current_page)
                    WHEN m.kind = 'book' THEN format('pág. %s', m.current_page)
                    WHEN m.kind = 'series' THEN format('T%s · ep. %s', m.current_season, m.current_progress)
                    ELSE format('%s. %s', m.progress_unit, m.current_progress)
                END AS subtitle,
                NULL::text,
                m.cover_thumbhash,
                NULL::text,
                m.cover_rel_path,
                NULL::jsonb,
                m.is_pinned,
                m.pinned_order,
                m.updated_at
            FROM media_entries m
            WHERE m.is_pinned = TRUE AND m.deleted_at IS NULL
        ) pinned_all
        ORDER BY pinned_order ASC NULLS LAST, updated_at DESC
        LIMIT 30
        "#,
    )
    .fetch_all(&state.pool);

    let recent_fut = sqlx::query_as::<_, PinnedRecentRow>(
        r#"
        SELECT * FROM (
            SELECT
                'node'::text AS entity_type,
                n.id AS entity_id,
                n.kind AS subtype,
                n.name AS title,
                NULL::text AS subtitle,
                NULL::text AS icon,
                n.thumbhash,
                n.blake3_hash,
                NULL::text AS cover_rel_path,
                CASE WHEN n.kind = 'folder' THEN n.folder_style ELSE NULL END AS folder_style,
                n.is_pinned,
                n.pinned_order,
                n.last_opened_at AS updated_at
            FROM nodes n
            WHERE n.last_opened_at IS NOT NULL AND n.deleted_at IS NULL AND n.is_attachment = FALSE

            UNION ALL

            SELECT
                'note'::text,
                nt.id,
                nt.kind,
                nt.title,
                NULL::text,
                nt.icon,
                NULL::text,
                NULL::text,
                NULL::text,
                NULL::jsonb,
                nt.is_pinned,
                nt.pinned_order,
                nt.last_opened_at
            FROM notes nt
            WHERE nt.last_opened_at IS NOT NULL AND nt.deleted_at IS NULL

            UNION ALL

            SELECT
                'media_entry'::text,
                m.id,
                m.kind,
                m.title,
                CASE
                    WHEN m.kind = 'manga' AND m.current_page > 0 THEN format('pág. %s', m.current_page)
                    WHEN m.kind = 'book' THEN format('pág. %s', m.current_page)
                    WHEN m.kind = 'series' THEN format('T%s · ep. %s', m.current_season, m.current_progress)
                    ELSE format('%s. %s', m.progress_unit, m.current_progress)
                END,
                NULL::text,
                m.cover_thumbhash,
                NULL::text,
                m.cover_rel_path,
                NULL::jsonb,
                m.is_pinned,
                m.pinned_order,
                m.last_opened_at
            FROM media_entries m
            WHERE m.last_opened_at IS NOT NULL AND m.deleted_at IS NULL
        ) recent_all
        ORDER BY updated_at DESC
        LIMIT 12
        "#,
    )
    .fetch_all(&state.pool);

    let recent_files_fut = sqlx::query_as::<_, RecentFileRow>(
        r#"
        SELECT
            id, parent_id, kind, name, mime_type, size_bytes, preview_size_bytes, thumb_size_bytes,
            blake3_hash, processing_state, thumbhash, width, height, duration_ms, page_count,
            taken_at, gps_lat, gps_lng, location_name, created_by_device_name,
            has_preview, has_higher_quality, is_attachment, is_pinned, pinned_order,
            folder_style, extracted_metadata, custom_props, version, last_opened_at,
            created_at, updated_at, deleted_at
        FROM nodes
        WHERE deleted_at IS NULL AND is_attachment = FALSE AND kind = 'file'
        ORDER BY updated_at DESC
        LIMIT 20
        "#,
    )
    .fetch_all(&state.pool);

    let (pinned_res, recent_res, files_res) = tokio::join!(pinned_fut, recent_fut, recent_files_fut);

    Ok(Json(HomeOverviewDto {
        pinned: pinned_res?.into_iter().map(SidebarItemDto::from).collect(),
        recent: recent_res?.into_iter().map(SidebarItemDto::from).collect(),
        recent_files: files_res?.into_iter().map(NodeDto::from).collect(),
    }))
}

/// Registra abertura de um arquivo, nota ou título (`last_opened_at = now()`)
/// para alimentar "Recentes" na sidebar entre todos os dispositivos.
pub async fn mark_entity_opened(
    State(state): State<AppState>,
    auth: AuthUser,
    Json(req): Json<MarkOpenedRequest>,
) -> AppResult<Json<Value>> {
    let now = Utc::now();
    let mut tx = state.pool.begin().await?;

    let prev_opened: Option<Option<DateTime<Utc>>> = match req.entity_type.as_str() {
        "node" => {
            let prev = sqlx::query_scalar::<_, Option<DateTime<Utc>>>(
                "SELECT last_opened_at FROM nodes WHERE id = $1 AND deleted_at IS NULL",
            )
            .bind(req.entity_id)
            .fetch_optional(&mut *tx)
            .await?;
            if prev.is_some() {
                sqlx::query("UPDATE nodes SET last_opened_at = $2 WHERE id = $1")
                    .bind(req.entity_id)
                    .bind(now)
                    .execute(&mut *tx)
                    .await?;
            }
            prev
        }
        "note" => {
            let prev = sqlx::query_scalar::<_, Option<DateTime<Utc>>>(
                "SELECT last_opened_at FROM notes WHERE id = $1 AND deleted_at IS NULL",
            )
            .bind(req.entity_id)
            .fetch_optional(&mut *tx)
            .await?;
            if prev.is_some() {
                sqlx::query("UPDATE notes SET last_opened_at = $2 WHERE id = $1")
                    .bind(req.entity_id)
                    .bind(now)
                    .execute(&mut *tx)
                    .await?;
            }
            prev
        }
        "media_entry" => {
            let prev = sqlx::query_scalar::<_, Option<DateTime<Utc>>>(
                "SELECT last_opened_at FROM media_entries WHERE id = $1 AND deleted_at IS NULL",
            )
            .bind(req.entity_id)
            .fetch_optional(&mut *tx)
            .await?;
            if prev.is_some() {
                sqlx::query("UPDATE media_entries SET last_opened_at = $2 WHERE id = $1")
                    .bind(req.entity_id)
                    .bind(now)
                    .execute(&mut *tx)
                    .await?;
            }
            prev
        }
        _ => {
            return Err(AppError::BadRequest(
                "entity_type deve ser 'node', 'note' ou 'media_entry'".to_string(),
            ));
        }
    };

    let Some(last_ts) = prev_opened else {
        return Err(AppError::NotFound("Item não encontrado".to_string()));
    };

    // Debounce de 5 min no sync_events para cliques repetidos não poluírem o log global
    let should_emit = last_ts.is_none_or(|prev| (now - prev).num_seconds() >= 300);
    if should_emit {
        append_sync_event(
            &mut tx,
            &req.entity_type,
            req.entity_id,
            "opened",
            SERVER_OP_SCHEMA_VERSION,
            json!({ "id": req.entity_id, "last_opened_at": now }),
            Some(auth.device_id),
        )
        .await?;
    }

    tx.commit().await?;
    Ok(Json(json!({
        "entity_type": req.entity_type,
        "entity_id": req.entity_id,
        "last_opened_at": now,
    })))
}
