use std::collections::HashMap;

use axum::body::Bytes;
use axum::extract::{Path, Query, State};
use axum::http::HeaderMap;
use axum::response::Response;
use axum::Json;
use base64::engine::general_purpose::URL_SAFE_NO_PAD;
use base64::Engine;
use chrono::{DateTime, Utc};
use cloud_core::SERVER_OP_SCHEMA_VERSION;
use image::imageops::FilterType;
use serde::{Deserialize, Serialize};
use serde_json::{json, Value};
use sqlx::FromRow;
use uuid::Uuid;

use crate::auth::AuthUser;
use crate::error::{AppError, AppResult};
use crate::routes::entertainment::{
    serve_catalog_webp, MediaEntryDto, ShelfDecorationDto, ENTRY_SELECT_COLS,
};
use crate::state::AppState;
use crate::sync_log::append_sync_event;
use crate::worker::catalog::{
    extract_spine_palette, is_safe_public_https_url, search_spine_reference_images,
    SpineReferenceCandidate,
};
use crate::worker::media::{
    compute_thumbhash_base64, save_lossy_webp_via_tmpfs, TempDirGuard,
};

const MAX_MANUAL_SPINE_BYTES: usize = 6 * 1024 * 1024; // 6 MiB

/// Ranking determinístico de status na Estante (corresponde ao índice `idx_media_entries_shelf_keyset`).
const STATUS_RANK_SQL: &str = "(CASE user_status WHEN 'watching' THEN 1 WHEN 'plan_to_watch' THEN 2 WHEN 'on_hold' THEN 3 WHEN 'completed' THEN 4 ELSE 5 END)";

#[derive(Debug, Serialize, FromRow, Clone)]
pub struct MediaVolumeDto {
    pub id: Uuid,
    pub entry_id: Uuid,
    pub volume_number: i32,
    pub title: Option<String>,
    pub isbn: Option<String>,
    pub total_pages: Option<i32>,
    pub cover_rel_path: Option<String>,
    pub cover_thumbhash: Option<String>,
    pub spine_rel_path: Option<String>,
    pub spine_thumbhash: Option<String>,
    pub spine_source: String,
    pub is_owned: bool,
    pub is_read: bool,
    pub version: i64,
    pub updated_at: DateTime<Utc>,
}

#[derive(Debug, Deserialize)]
pub struct UpsertVolumeRequest {
    pub volume_number: i32,
    pub title: Option<String>,
    pub isbn: Option<String>,
    pub total_pages: Option<i32>,
    pub is_owned: Option<bool>,
    pub is_read: Option<bool>,
}

#[derive(Debug, Deserialize)]
pub struct SearchSpineRefsQuery {
    pub volume_number: Option<i32>,
}

#[derive(Debug, Deserialize)]
pub struct GenerateSpineRequest {
    /// URL da foto real escolhida pelo usuário (modo assistido). Se omitida, busca na web automaticamente.
    pub reference_image_url: Option<String>,
    /// Opcional: gera lombada de um volume específico da coleção/mangá.
    pub volume_number: Option<i32>,
    /// `web_reconstructed` (padrão: busca foto real + reconstrói) | `cover_generated` (só a partir da capa)
    #[serde(default = "default_spine_mode")]
    pub mode: String,
}

#[derive(Debug, Deserialize)]
pub struct UploadSpineQuery {
    pub volume_number: Option<i32>,
}

fn default_spine_mode() -> String {
    "web_reconstructed".to_string()
}

/// Cursor opaco Base64URL para paginação bidirecional em O(1) sobre `idx_media_entries_shelf_keyset`.
#[derive(Debug, Serialize, Deserialize, Clone)]
pub struct ShelfCursor {
    pub status_rank: i32,
    pub shelf_order: i32,
    pub updated_at: DateTime<Utc>,
    pub id: Uuid,
}

#[derive(Debug, Deserialize)]
pub struct ShelfPointersQuery {
    /// `shelf` (`book`, `manga`) | `watch` (`movie`, `series`, `anime`) | omitido = todos
    pub group: Option<String>,
    pub kind: Option<String>,
    /// Quantidade de obras por prateleira física (usado para calcular `shelf_index`, default 6).
    #[serde(default = "default_per_shelf")]
    pub per_shelf: i32,
}

#[derive(Debug, Serialize)]
pub struct ShelfPointerItem {
    pub id: Uuid,
    pub kind: String,
    pub user_status: String,
    pub spine_color: Option<String>,
    pub total_pages: Option<i32>,
    pub has_spine_image: bool,
    pub position_index: usize,
    pub shelf_index: usize,
    pub cursor: String,
}

#[derive(Debug, Serialize)]
pub struct ShelfStatusCounts {
    pub watching: usize,
    pub plan_to_watch: usize,
    pub on_hold: usize,
    pub completed: usize,
    pub dropped: usize,
}

#[derive(Debug, Serialize)]
pub struct ShelfPointersResponse {
    pub total_items: usize,
    pub per_shelf: i32,
    pub total_shelves: usize,
    pub first_shelf: usize,
    pub last_shelf: usize,
    pub status_counts: ShelfStatusCounts,
    pub pointers: Vec<ShelfPointerItem>,
}

#[derive(Debug, Deserialize)]
pub struct ShelfWindowQuery {
    pub group: Option<String>,
    pub kind: Option<String>,
    pub user_status: Option<String>,
    /// Scroll infinito para frente (próximos itens após este ponteiro opaco).
    pub after: Option<String>,
    /// Scroll infinito para trás (itens anteriores a este ponteiro opaco).
    pub before: Option<String>,
    /// Salto instantâneo (mini-mapa / menção `@`): retorna janela centrada nesta obra!
    pub around_id: Option<Uuid>,
    /// Janela explícita de ponteiro inicial até ponteiro final (`start_id`..=`end_id`).
    pub start_id: Option<Uuid>,
    pub end_id: Option<Uuid>,
    /// Janela por número de prateleira (`shelf_start` até `shelf_end`, **1-based**: Estante 1..Estante final) resolvida via ponteiros!
    pub shelf_start: Option<usize>,
    pub shelf_end: Option<usize>,
    #[serde(default = "default_per_shelf")]
    pub per_shelf: i32,
    #[serde(default = "default_window_limit")]
    pub limit: i64,
}

#[derive(Debug, Serialize)]
pub struct ShelfPagingMeta {
    pub start_cursor: Option<String>,
    pub end_cursor: Option<String>,
    pub has_prev: bool,
    pub has_next: bool,
    pub total_count: i64,
    pub first_shelf: usize,
    pub last_shelf: usize,
    pub shelf_start: Option<usize>,
    pub shelf_end: Option<usize>,
}

#[derive(Debug, Serialize)]
pub struct ShelfWindowResponse {
    pub items: Vec<MediaEntryDto>,
    pub volumes_by_entry: HashMap<Uuid, Vec<MediaVolumeDto>>,
    pub decorations: Vec<ShelfDecorationDto>,
    pub paging: ShelfPagingMeta,
}

fn default_per_shelf() -> i32 {
    6
}

fn default_window_limit() -> i64 {
    24
}

fn status_rank_for(status: &str) -> i32 {
    match status {
        "watching" => 1,
        "plan_to_watch" => 2,
        "on_hold" => 3,
        "completed" => 4,
        _ => 5,
    }
}

fn encode_shelf_cursor(c: &ShelfCursor) -> String {
    let raw = serde_json::to_vec(c).unwrap_or_default();
    URL_SAFE_NO_PAD.encode(raw)
}

fn decode_shelf_cursor(raw: &str) -> AppResult<ShelfCursor> {
    let bytes = URL_SAFE_NO_PAD
        .decode(raw)
        .map_err(|_| AppError::BadRequest("Cursor de estante inválido".to_string()))?;
    serde_json::from_slice(&bytes)
        .map_err(|_| AppError::BadRequest("Cursor de estante corrompido".to_string()))
}

fn cursor_from_entry(e: &MediaEntryDto) -> String {
    encode_shelf_cursor(&ShelfCursor {
        status_rank: status_rank_for(&e.user_status),
        shelf_order: e.shelf_order.unwrap_or(i32::MAX),
        updated_at: e.updated_at,
        id: e.id,
    })
}

fn resolve_kinds_filter<'a>(
    kind: Option<&'a str>,
    group: Option<&'a str>,
) -> Option<Vec<&'a str>> {
    match (kind, group) {
        (Some(k), _) if !k.trim().is_empty() => Some(vec![k.trim()]),
        (None, Some("shelf")) => Some(vec!["book", "manga"]),
        (None, Some("watch")) => Some(vec!["movie", "series", "anime"]),
        _ => None,
    }
}

/// Serve a lombada WebP cacheada em `/mnt/storage/thumbnails/catalog/{entry_id}_spine.webp`.
pub async fn get_catalog_spine(
    State(state): State<AppState>,
    _auth: AuthUser,
    headers: HeaderMap,
    Path(entry_id): Path<Uuid>,
) -> AppResult<Response> {
    serve_catalog_webp(
        &state,
        &headers,
        &format!("{entry_id}_spine.webp"),
        "Lombada ainda não gerada",
    )
    .await
}

/// Serve capa ou lombada WebP de um volume específico (`/catalog/volumes/{entry_id}/{vol}/{cover|spine}`).
pub async fn get_volume_asset(
    State(state): State<AppState>,
    _auth: AuthUser,
    headers: HeaderMap,
    Path((entry_id, volume_number, asset_kind)): Path<(Uuid, i32, String)>,
) -> AppResult<Response> {
    if volume_number <= 0 {
        return Err(AppError::BadRequest("volume_number inválido".to_string()));
    }
    let filename = match asset_kind.as_str() {
        "cover" => format!("{entry_id}_vol_{volume_number}.webp"),
        "spine" => format!("{entry_id}_vol_{volume_number}_spine.webp"),
        _ => {
            return Err(AppError::BadRequest(
                "asset_kind inválido (esperado: cover ou spine)".to_string(),
            ))
        }
    };
    serve_catalog_webp(&state, &headers, &filename, "Asset de volume não encontrado").await
}

/// Lista todos os volumes de uma coleção de livros ou mangá (ex.: Berserk 1..42).
pub async fn list_volumes(
    State(state): State<AppState>,
    _auth: AuthUser,
    Path(entry_id): Path<Uuid>,
) -> AppResult<Json<Vec<MediaVolumeDto>>> {
    let vols = sqlx::query_as::<_, MediaVolumeDto>(
        r#"
        SELECT id, entry_id, volume_number, title, isbn, total_pages,
               cover_rel_path, cover_thumbhash, spine_rel_path, spine_thumbhash,
               spine_source, is_owned, is_read, version, updated_at
        FROM media_volumes
        WHERE entry_id = $1
        ORDER BY volume_number ASC
        "#,
    )
    .bind(entry_id)
    .fetch_all(&state.pool)
    .await?;
    Ok(Json(vols))
}

/// Cria/atualiza um volume específico (`is_owned`, `is_read`, páginas, ISBN) e emite `sync_event`.
pub async fn upsert_volume(
    State(state): State<AppState>,
    auth: AuthUser,
    Path(entry_id): Path<Uuid>,
    Json(req): Json<UpsertVolumeRequest>,
) -> AppResult<Json<MediaVolumeDto>> {
    if req.volume_number <= 0 {
        return Err(AppError::BadRequest(
            "volume_number deve ser >= 1".to_string(),
        ));
    }

    let mut tx = state.pool.begin().await?;
    let vol = sqlx::query_as::<_, MediaVolumeDto>(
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
        RETURNING id, entry_id, volume_number, title, isbn, total_pages,
                  cover_rel_path, cover_thumbhash, spine_rel_path, spine_thumbhash,
                  spine_source, is_owned, is_read, version, updated_at
        "#,
    )
    .bind(Uuid::now_v7())
    .bind(entry_id)
    .bind(req.volume_number)
    .bind(req.title.as_deref().map(str::trim))
    .bind(req.isbn.as_deref().map(str::trim))
    .bind(req.total_pages)
    .bind(req.is_owned)
    .bind(req.is_read)
    .fetch_one(&mut *tx)
    .await?;

    append_sync_event(
        &mut tx,
        "media_volume",
        vol.id,
        "upsert",
        SERVER_OP_SCHEMA_VERSION,
        serde_json::to_value(&vol).unwrap_or_else(|_| json!({})),
        Some(auth.device_id),
    )
    .await?;

    tx.commit().await?;
    Ok(Json(vol))
}

/// Modo assistido: pesquisa 3–6 fotos reais da lombada na internet (Serper/Brave)
/// para o usuário escolher a sua edição física exata antes de reconstruir com IA.
pub async fn search_spine_references(
    State(state): State<AppState>,
    _auth: AuthUser,
    Path(entry_id): Path<Uuid>,
    Query(q): Query<SearchSpineRefsQuery>,
) -> AppResult<Json<Vec<SpineReferenceCandidate>>> {
    let row: Option<(String, Option<String>, String)> = sqlx::query_as(
        "SELECT title, publisher, kind FROM media_entries WHERE id = $1 AND deleted_at IS NULL",
    )
    .bind(entry_id)
    .fetch_optional(&state.pool)
    .await?;

    let (title, publisher, kind) =
        row.ok_or_else(|| AppError::NotFound("Obra não encontrada".to_string()))?;

    let items = search_spine_reference_images(
        &state,
        &title,
        publisher.as_deref(),
        &kind,
        q.volume_number,
    )
    .await
    .map_err(AppError::ServiceUnavailable)?;

    Ok(Json(items))
}

/// Enfileira o job assíncrono `generate_spine_art` (Web Search + reconstrução plana IA via Gemini)
/// e acorda o `catalog_worker` imediatamente.
pub async fn trigger_spine_generation(
    State(state): State<AppState>,
    _auth: AuthUser,
    Path(entry_id): Path<Uuid>,
    Json(req): Json<GenerateSpineRequest>,
) -> AppResult<Json<Value>> {
    if state.config.gemini_api_key.is_none() {
        return Err(AppError::ServiceUnavailable(
            "GEMINI_API_KEY não configurada no .env do servidor".to_string(),
        ));
    }
    if let Some(ref url) = req.reference_image_url {
        if !url.trim().is_empty() && !is_safe_public_https_url(url.trim()) {
            return Err(AppError::BadRequest(
                "reference_image_url deve ser uma URL HTTPS pública válida".to_string(),
            ));
        }
    }

    let exists: bool = sqlx::query_scalar(
        "SELECT EXISTS (SELECT 1 FROM media_entries WHERE id = $1 AND deleted_at IS NULL)",
    )
    .bind(entry_id)
    .fetch_one(&state.pool)
    .await?;
    if !exists {
        return Err(AppError::NotFound("Obra não encontrada".to_string()));
    }

    let job_id = Uuid::now_v7();
    sqlx::query(
        "INSERT INTO media_jobs (id, job_type, payload, priority) VALUES ($1, 'generate_spine_art', $2, 65)",
    )
    .bind(job_id)
    .bind(json!({
        "entry_id": entry_id,
        "volume_number": req.volume_number,
        "reference_image_url": req.reference_image_url,
        "mode": req.mode,
    }))
    .execute(&state.pool)
    .await?;

    state.notify_catalog_worker();
    Ok(Json(json!({
        "job_id": job_id,
        "entry_id": entry_id,
        "status": "queued",
    })))
}

/// Camada 3 (Upload manual): recebe bytes de foto recortada da lombada física do usuário,
/// converte para WebP (`320x1280`), calcula ThumbHash e salva com `spine_source = 'manual'`.
pub async fn upload_manual_spine(
    State(state): State<AppState>,
    auth: AuthUser,
    Path(entry_id): Path<Uuid>,
    Query(q): Query<UploadSpineQuery>,
    body: Bytes,
) -> AppResult<Json<Value>> {
    if body.is_empty() || body.len() > MAX_MANUAL_SPINE_BYTES {
        return Err(AppError::BadRequest(
            "Imagem da lombada deve ter entre 1 byte e 6 MiB".to_string(),
        ));
    }

    let exists: bool = sqlx::query_scalar(
        "SELECT EXISTS (SELECT 1 FROM media_entries WHERE id = $1 AND deleted_at IS NULL)",
    )
    .bind(entry_id)
    .fetch_one(&state.pool)
    .await?;
    if !exists {
        return Err(AppError::NotFound("Obra não encontrada".to_string()));
    }

    let rel_path = match q.volume_number {
        Some(vol) if vol > 0 => format!("thumbnails/catalog/{entry_id}_vol_{vol}_spine.webp"),
        _ => format!("thumbnails/catalog/{entry_id}_spine.webp"),
    };
    let dest = state.config.storage_root.join(&rel_path);
    let raw = body.to_vec();

    let (thumbhash, palette) = tokio::task::spawn_blocking(move || -> Result<(String, Value), String> {
        let tmp = TempDirGuard::new("man_spine")?;
        if let Some(p) = dest.parent() {
            std::fs::create_dir_all(p).map_err(|e| e.to_string())?;
        }
        let img = image::load_from_memory(&raw).map_err(|e| format!("Imagem inválida: {e}"))?;
        let resized = img.resize(320, 1280, FilterType::Triangle);
        let th = compute_thumbhash_base64(&resized);
        let palette = extract_spine_palette(&resized);
        save_lossy_webp_via_tmpfs(&resized, &dest, &tmp.path, 85)?;
        Ok((th, palette))
    })
    .await
    .map_err(|e| AppError::Internal(e.to_string()))?
    .map_err(AppError::BadRequest)?;

    let mut tx = state.pool.begin().await?;
    if let Some(vol) = q.volume_number.filter(|v| *v > 0) {
        sqlx::query(
            r#"
            INSERT INTO media_volumes (id, entry_id, volume_number, spine_rel_path, spine_thumbhash, spine_source)
            VALUES ($1, $2, $3, $4, $5, 'manual')
            ON CONFLICT (entry_id, volume_number) DO UPDATE SET
                spine_rel_path = EXCLUDED.spine_rel_path,
                spine_thumbhash = EXCLUDED.spine_thumbhash,
                spine_source = 'manual',
                version = media_volumes.version + 1,
                updated_at = now()
            "#,
        )
        .bind(Uuid::now_v7())
        .bind(entry_id)
        .bind(vol)
        .bind(&rel_path)
        .bind(&thumbhash)
        .execute(&mut *tx)
        .await?;
    } else {
        sqlx::query(
            r#"
            UPDATE media_entries
            SET spine_rel_path = $2,
                spine_thumbhash = $3,
                spine_source = 'manual',
                spine_style = spine_style || $4,
                version = version + 1,
                updated_at = now()
            WHERE id = $1
            "#,
        )
        .bind(entry_id)
        .bind(&rel_path)
        .bind(&thumbhash)
        .bind(&palette)
        .execute(&mut *tx)
        .await?;
    }

    append_sync_event(
        &mut tx,
        "media_entry",
        entry_id,
        "spine_ready",
        SERVER_OP_SCHEMA_VERSION,
        json!({
            "id": entry_id,
            "volume_number": q.volume_number,
            "spine_rel_path": rel_path,
            "spine_thumbhash": thumbhash,
            "spine_source": "manual",
        }),
        Some(auth.device_id),
    )
    .await?;

    tx.commit().await?;
    Ok(Json(json!({
        "entry_id": entry_id,
        "volume_number": q.volume_number,
        "spine_rel_path": rel_path,
        "spine_thumbhash": thumbhash,
        "spine_source": "manual",
    })))
}

/// Manifesto ultraleve de ponteiros da Estante Infinita (~40 bytes/livro):
/// alimenta o mini-mapa inferior (`Terminados | Lendo | Na fila`) e permite ao app
/// pedir qualquer intervalo de prateleiras (`shelf_start..shelf_end`) via ponteiros!
pub async fn get_shelf_pointers(
    State(state): State<AppState>,
    _auth: AuthUser,
    Query(q): Query<ShelfPointersQuery>,
) -> AppResult<Json<ShelfPointersResponse>> {
    #[derive(FromRow)]
    struct PtrRow {
        id: Uuid,
        kind: String,
        user_status: String,
        spine_color: Option<String>,
        total_pages: Option<i32>,
        has_spine_image: bool,
        shelf_order_eff: i32,
        updated_at: DateTime<Utc>,
    }

    let per_shelf = q.per_shelf.clamp(1, 50);
    let kinds_filter = resolve_kinds_filter(q.kind.as_deref(), q.group.as_deref());

    let sql = format!(
        r#"
        SELECT
            id,
            kind,
            user_status,
            spine_style->>'color' AS spine_color,
            total_pages,
            (spine_rel_path IS NOT NULL) AS has_spine_image,
            COALESCE(shelf_order, 2147483647) AS shelf_order_eff,
            updated_at
        FROM media_entries
        WHERE deleted_at IS NULL
          AND ($1::text[] IS NULL OR kind = ANY($1))
        ORDER BY {STATUS_RANK_SQL} ASC, COALESCE(shelf_order, 2147483647) ASC, updated_at DESC, id ASC
        "#
    );

    let rows = sqlx::query_as::<_, PtrRow>(&sql)
        .bind(&kinds_filter)
        .fetch_all(&state.pool)
        .await?;

    let mut counts = ShelfStatusCounts {
        watching: 0,
        plan_to_watch: 0,
        on_hold: 0,
        completed: 0,
        dropped: 0,
    };

    let per_shelf_usize = per_shelf as usize;
    let pointers: Vec<ShelfPointerItem> = rows
        .into_iter()
        .enumerate()
        .map(|(idx, r)| {
            match r.user_status.as_str() {
                "watching" => counts.watching += 1,
                "plan_to_watch" => counts.plan_to_watch += 1,
                "on_hold" => counts.on_hold += 1,
                "completed" => counts.completed += 1,
                _ => counts.dropped += 1,
            }
            let cur = encode_shelf_cursor(&ShelfCursor {
                status_rank: status_rank_for(&r.user_status),
                shelf_order: r.shelf_order_eff,
                updated_at: r.updated_at,
                id: r.id,
            });
            ShelfPointerItem {
                id: r.id,
                kind: r.kind,
                user_status: r.user_status,
                spine_color: r.spine_color,
                total_pages: r.total_pages,
                has_spine_image: r.has_spine_image,
                position_index: idx,
                shelf_index: (idx / per_shelf_usize) + 1,
                cursor: cur,
            }
        })
        .collect();

    let total_items = pointers.len();
    let total_shelves = if total_items == 0 {
        0
    } else {
        total_items.div_ceil(per_shelf_usize)
    };
    let first_shelf = if total_shelves > 0 { 1 } else { 0 };

    Ok(Json(ShelfPointersResponse {
        total_items,
        per_shelf,
        total_shelves,
        first_shelf,
        last_shelf: total_shelves,
        status_counts: counts,
        pointers,
    }))
}

/// Janela paginada bidirecional da Estante Infinita em O(1) via ponteiros/cursores:
/// - `after` / `before`: scroll infinito bidirecional sem `OFFSET`
/// - `around_id`: salto direto centrado no livro alvo (mini-mapa ou menção `@`)
/// - `start_id`..`end_id`: recorte exato entre dois ponteiros de livro
/// - `shelf_start`..`shelf_end` (+ `per_shelf`): intervalo exato de prateleiras resolvido via ponteiros!
pub async fn get_shelf_window(
    State(state): State<AppState>,
    _auth: AuthUser,
    Query(q): Query<ShelfWindowQuery>,
) -> AppResult<Json<ShelfWindowResponse>> {
    let limit = q.limit.clamp(1, 100);
    let per_shelf = q.per_shelf.clamp(1, 50) as usize;
    let kinds_filter = resolve_kinds_filter(q.kind.as_deref(), q.group.as_deref());

    let total_count: i64 = sqlx::query_scalar(
        r#"
        SELECT COUNT(*)::bigint
        FROM media_entries
        WHERE deleted_at IS NULL
          AND ($1::text[] IS NULL OR kind = ANY($1))
          AND ($2::text IS NULL OR user_status = $2)
        "#,
    )
    .bind(&kinds_filter)
    .bind(q.user_status.as_deref())
    .fetch_one(&state.pool)
    .await?;

    let total_shelves = if total_count <= 0 {
        0
    } else {
        (total_count as usize).div_ceil(per_shelf)
    };
    let first_shelf = if total_shelves > 0 { 1 } else { 0 };

    let (items, has_prev, has_next, resolved_shelf_start, resolved_shelf_end) =
        if let (Some(raw_start), Some(raw_end)) = (q.shelf_start, q.shelf_end) {
            // Estante 1 é o início absoluto (clamp defensivo se um cliente antigo enviar 0)
            let s_start = raw_start.max(1);
            let s_end = raw_end.max(1);
            if s_end < s_start {
                return Err(AppError::BadRequest(
                    "shelf_end deve ser maior ou igual a shelf_start".to_string(),
                ));
            }
            let max_shelves = 20usize; // trava de segurança anti-payload gigante
            let clamped_end = s_end.min(s_start + max_shelves);
            let start_pos = (s_start - 1) * per_shelf;
            let want_count = ((clamped_end - s_start + 1) * per_shelf) as i64;

            // Resolve ponteiro âncora da prateleira inicial usando Index-Only Scan no índice keyset
            let anchor: Option<(i32, i32, DateTime<Utc>, Uuid)> = sqlx::query_as(&format!(
                r#"
                SELECT {STATUS_RANK_SQL}, COALESCE(shelf_order, 2147483647), updated_at, id
                FROM media_entries
                WHERE deleted_at IS NULL
                  AND ($1::text[] IS NULL OR kind = ANY($1))
                  AND ($2::text IS NULL OR user_status = $2)
                ORDER BY {STATUS_RANK_SQL} ASC, COALESCE(shelf_order, 2147483647) ASC, updated_at DESC, id ASC
                LIMIT 1 OFFSET $3
                "#
            ))
            .bind(&kinds_filter)
            .bind(q.user_status.as_deref())
            .bind(start_pos as i64)
            .fetch_optional(&state.pool)
            .await?;

            if let Some((sr, so, ts, aid)) = anchor {
                let mut rows = fetch_from_cursor_inclusive(
                    &state,
                    &kinds_filter,
                    q.user_status.as_deref(),
                    &ShelfCursor {
                        status_rank: sr,
                        shelf_order: so,
                        updated_at: ts,
                        id: aid,
                    },
                    want_count + 1,
                )
                .await?;
                let hn = rows.len() as i64 > want_count;
                if hn {
                    rows.truncate(want_count as usize);
                }
                (rows, start_pos > 0, hn, Some(s_start), Some(clamped_end))
            } else {
                (Vec::new(), start_pos > 0, false, Some(s_start), Some(clamped_end))
            }
        } else if let (Some(start_id), Some(end_id)) = (q.start_id, q.end_id) {
            let start_c = load_cursor_for_id(&state, start_id).await?;
            let end_c = load_cursor_for_id(&state, end_id).await?;
            let (lo, hi) = if (start_c.status_rank, start_c.shelf_order, std::cmp::Reverse(start_c.updated_at), start_c.id)
                <= (end_c.status_rank, end_c.shelf_order, std::cmp::Reverse(end_c.updated_at), end_c.id)
            {
                (start_c, end_c)
            } else {
                (end_c, start_c)
            };

            let sql = format!(
                r#"
                SELECT {ENTRY_SELECT_COLS}
                FROM media_entries
                WHERE deleted_at IS NULL
                  AND ($1::text[] IS NULL OR kind = ANY($1))
                  AND ($2::text IS NULL OR user_status = $2)
                  AND (
                      {STATUS_RANK_SQL} > $3
                      OR ({STATUS_RANK_SQL} = $3 AND COALESCE(shelf_order, 2147483647) > $4)
                      OR ({STATUS_RANK_SQL} = $3 AND COALESCE(shelf_order, 2147483647) = $4 AND updated_at < $5)
                      OR ({STATUS_RANK_SQL} = $3 AND COALESCE(shelf_order, 2147483647) = $4 AND updated_at = $5 AND id >= $6)
                  )
                  AND (
                      {STATUS_RANK_SQL} < $7
                      OR ({STATUS_RANK_SQL} = $7 AND COALESCE(shelf_order, 2147483647) < $8)
                      OR ({STATUS_RANK_SQL} = $7 AND COALESCE(shelf_order, 2147483647) = $8 AND updated_at > $9)
                      OR ({STATUS_RANK_SQL} = $7 AND COALESCE(shelf_order, 2147483647) = $8 AND updated_at = $9 AND id <= $10)
                  )
                ORDER BY {STATUS_RANK_SQL} ASC, COALESCE(shelf_order, 2147483647) ASC, updated_at DESC, id ASC
                LIMIT $11
                "#
            );
            let rows = sqlx::query_as::<_, MediaEntryDto>(&sql)
                .bind(&kinds_filter)
                .bind(q.user_status.as_deref())
                .bind(lo.status_rank)
                .bind(lo.shelf_order)
                .bind(lo.updated_at)
                .bind(lo.id)
                .bind(hi.status_rank)
                .bind(hi.shelf_order)
                .bind(hi.updated_at)
                .bind(hi.id)
                .bind(limit.max(100))
                .fetch_all(&state.pool)
                .await?;
            let hp = has_items_before(&state, &kinds_filter, q.user_status.as_deref(), &lo).await?;
            let hn = has_items_after(&state, &kinds_filter, q.user_status.as_deref(), &hi).await?;
            (rows, hp, hn, None, None)
        } else if let Some(around_id) = q.around_id {
            let anchor = load_cursor_for_id(&state, around_id).await?;
            let half = (limit / 2).max(1);
            let mut prev_rows =
                fetch_before_cursor(&state, &kinds_filter, q.user_status.as_deref(), &anchor, half + 1)
                    .await?;
            let hp = prev_rows.len() as i64 > half;
            if hp {
                prev_rows.truncate(half as usize);
            }
            prev_rows.reverse();

            let right_want = limit - prev_rows.len() as i64;
            let mut next_rows = fetch_from_cursor_inclusive(
                &state,
                &kinds_filter,
                q.user_status.as_deref(),
                &anchor,
                right_want + 1,
            )
            .await?;
            let hn = next_rows.len() as i64 > right_want;
            if hn {
                next_rows.truncate(right_want as usize);
            }
            prev_rows.append(&mut next_rows);
            (prev_rows, hp, hn, None, None)
        } else if let Some(ref raw_before) = q.before {
            let cur = decode_shelf_cursor(raw_before)?;
            let mut rows =
                fetch_before_cursor(&state, &kinds_filter, q.user_status.as_deref(), &cur, limit + 1)
                    .await?;
            let hp = rows.len() as i64 > limit;
            if hp {
                rows.truncate(limit as usize);
            }
            rows.reverse();
            (rows, hp, true, None, None)
        } else if let Some(ref raw_after) = q.after {
            let cur = decode_shelf_cursor(raw_after)?;
            let mut rows =
                fetch_after_cursor(&state, &kinds_filter, q.user_status.as_deref(), &cur, limit + 1)
                    .await?;
            let hn = rows.len() as i64 > limit;
            if hn {
                rows.truncate(limit as usize);
            }
            (rows, true, hn, None, None)
        } else {
            let sql = format!(
                r#"
                SELECT {ENTRY_SELECT_COLS}
                FROM media_entries
                WHERE deleted_at IS NULL
                  AND ($1::text[] IS NULL OR kind = ANY($1))
                  AND ($2::text IS NULL OR user_status = $2)
                ORDER BY {STATUS_RANK_SQL} ASC, COALESCE(shelf_order, 2147483647) ASC, updated_at DESC, id ASC
                LIMIT $3
                "#
            );
            let mut rows = sqlx::query_as::<_, MediaEntryDto>(&sql)
                .bind(&kinds_filter)
                .bind(q.user_status.as_deref())
                .bind(limit + 1)
                .fetch_all(&state.pool)
                .await?;
            let hn = rows.len() as i64 > limit;
            if hn {
                rows.truncate(limit as usize);
            }
            let end_s = if rows.is_empty() {
                None
            } else {
                Some(rows.len().div_ceil(per_shelf))
            };
            (rows, false, hn, if total_shelves > 0 { Some(1) } else { None }, end_s)
        };

    // Hidrata em 1 query só os volumes (capas/lombadas individuais) dos itens desta janela!
    let entry_ids: Vec<Uuid> = items.iter().map(|i| i.id).collect();
    let mut volumes_by_entry: HashMap<Uuid, Vec<MediaVolumeDto>> = HashMap::new();
    if !entry_ids.is_empty() {
        let vols = sqlx::query_as::<_, MediaVolumeDto>(
            r#"
            SELECT id, entry_id, volume_number, title, isbn, total_pages,
                   cover_rel_path, cover_thumbhash, spine_rel_path, spine_thumbhash,
                   spine_source, is_owned, is_read, version, updated_at
            FROM media_volumes
            WHERE entry_id = ANY($1)
            ORDER BY entry_id ASC, volume_number ASC
            "#,
        )
        .bind(&entry_ids)
        .fetch_all(&state.pool)
        .await?;
        for v in vols {
            volumes_by_entry.entry(v.entry_id).or_default().push(v);
        }
    }

    let decorations = sqlx::query_as::<_, ShelfDecorationDto>(
        r#"
        SELECT id, shelf_group, decoration_key, position_index, metadata, version, updated_at
        FROM shelf_decorations
        WHERE deleted_at IS NULL
        ORDER BY shelf_group ASC, position_index ASC
        "#,
    )
    .fetch_all(&state.pool)
    .await?;

    let start_cursor = items.first().map(cursor_from_entry);
    let end_cursor = items.last().map(cursor_from_entry);

    Ok(Json(ShelfWindowResponse {
        items,
        volumes_by_entry,
        decorations,
        paging: ShelfPagingMeta {
            start_cursor,
            end_cursor,
            has_prev,
            has_next,
            total_count,
            first_shelf,
            last_shelf: total_shelves,
            shelf_start: resolved_shelf_start,
            shelf_end: resolved_shelf_end,
        },
    }))
}

async fn load_cursor_for_id(state: &AppState, id: Uuid) -> AppResult<ShelfCursor> {
    let row: Option<(i32, i32, DateTime<Utc>)> = sqlx::query_as(&format!(
        "SELECT {STATUS_RANK_SQL}, COALESCE(shelf_order, 2147483647), updated_at FROM media_entries WHERE id = $1 AND deleted_at IS NULL"
    ))
    .bind(id)
    .fetch_optional(&state.pool)
    .await?;

    let (status_rank, shelf_order, updated_at) =
        row.ok_or_else(|| AppError::NotFound("Ponteiro de obra não encontrado".to_string()))?;

    Ok(ShelfCursor {
        status_rank,
        shelf_order,
        updated_at,
        id,
    })
}

async fn fetch_after_cursor(
    state: &AppState,
    kinds: &Option<Vec<&str>>,
    user_status: Option<&str>,
    cur: &ShelfCursor,
    fetch_limit: i64,
) -> AppResult<Vec<MediaEntryDto>> {
    let sql = format!(
        r#"
        SELECT {ENTRY_SELECT_COLS}
        FROM media_entries
        WHERE deleted_at IS NULL
          AND ($1::text[] IS NULL OR kind = ANY($1))
          AND ($2::text IS NULL OR user_status = $2)
          AND (
              {STATUS_RANK_SQL} > $3
              OR ({STATUS_RANK_SQL} = $3 AND COALESCE(shelf_order, 2147483647) > $4)
              OR ({STATUS_RANK_SQL} = $3 AND COALESCE(shelf_order, 2147483647) = $4 AND updated_at < $5)
              OR ({STATUS_RANK_SQL} = $3 AND COALESCE(shelf_order, 2147483647) = $4 AND updated_at = $5 AND id > $6)
          )
        ORDER BY {STATUS_RANK_SQL} ASC, COALESCE(shelf_order, 2147483647) ASC, updated_at DESC, id ASC
        LIMIT $7
        "#
    );
    Ok(sqlx::query_as::<_, MediaEntryDto>(&sql)
        .bind(kinds)
        .bind(user_status)
        .bind(cur.status_rank)
        .bind(cur.shelf_order)
        .bind(cur.updated_at)
        .bind(cur.id)
        .bind(fetch_limit)
        .fetch_all(&state.pool)
        .await?)
}

async fn fetch_from_cursor_inclusive(
    state: &AppState,
    kinds: &Option<Vec<&str>>,
    user_status: Option<&str>,
    cur: &ShelfCursor,
    fetch_limit: i64,
) -> AppResult<Vec<MediaEntryDto>> {
    let sql = format!(
        r#"
        SELECT {ENTRY_SELECT_COLS}
        FROM media_entries
        WHERE deleted_at IS NULL
          AND ($1::text[] IS NULL OR kind = ANY($1))
          AND ($2::text IS NULL OR user_status = $2)
          AND (
              {STATUS_RANK_SQL} > $3
              OR ({STATUS_RANK_SQL} = $3 AND COALESCE(shelf_order, 2147483647) > $4)
              OR ({STATUS_RANK_SQL} = $3 AND COALESCE(shelf_order, 2147483647) = $4 AND updated_at < $5)
              OR ({STATUS_RANK_SQL} = $3 AND COALESCE(shelf_order, 2147483647) = $4 AND updated_at = $5 AND id >= $6)
          )
        ORDER BY {STATUS_RANK_SQL} ASC, COALESCE(shelf_order, 2147483647) ASC, updated_at DESC, id ASC
        LIMIT $7
        "#
    );
    Ok(sqlx::query_as::<_, MediaEntryDto>(&sql)
        .bind(kinds)
        .bind(user_status)
        .bind(cur.status_rank)
        .bind(cur.shelf_order)
        .bind(cur.updated_at)
        .bind(cur.id)
        .bind(fetch_limit)
        .fetch_all(&state.pool)
        .await?)
}

/// Busca para trás invertendo a ordem do índice composto (retorna em ordem reversa para o caller inverter).
async fn fetch_before_cursor(
    state: &AppState,
    kinds: &Option<Vec<&str>>,
    user_status: Option<&str>,
    cur: &ShelfCursor,
    fetch_limit: i64,
) -> AppResult<Vec<MediaEntryDto>> {
    let sql = format!(
        r#"
        SELECT {ENTRY_SELECT_COLS}
        FROM media_entries
        WHERE deleted_at IS NULL
          AND ($1::text[] IS NULL OR kind = ANY($1))
          AND ($2::text IS NULL OR user_status = $2)
          AND (
              {STATUS_RANK_SQL} < $3
              OR ({STATUS_RANK_SQL} = $3 AND COALESCE(shelf_order, 2147483647) < $4)
              OR ({STATUS_RANK_SQL} = $3 AND COALESCE(shelf_order, 2147483647) = $4 AND updated_at > $5)
              OR ({STATUS_RANK_SQL} = $3 AND COALESCE(shelf_order, 2147483647) = $4 AND updated_at = $5 AND id < $6)
          )
        ORDER BY {STATUS_RANK_SQL} DESC, COALESCE(shelf_order, 2147483647) DESC, updated_at ASC, id DESC
        LIMIT $7
        "#
    );
    Ok(sqlx::query_as::<_, MediaEntryDto>(&sql)
        .bind(kinds)
        .bind(user_status)
        .bind(cur.status_rank)
        .bind(cur.shelf_order)
        .bind(cur.updated_at)
        .bind(cur.id)
        .bind(fetch_limit)
        .fetch_all(&state.pool)
        .await?)
}

async fn has_items_before(
    state: &AppState,
    kinds: &Option<Vec<&str>>,
    user_status: Option<&str>,
    cur: &ShelfCursor,
) -> AppResult<bool> {
    let rows = fetch_before_cursor(state, kinds, user_status, cur, 1).await?;
    Ok(!rows.is_empty())
}

async fn has_items_after(
    state: &AppState,
    kinds: &Option<Vec<&str>>,
    user_status: Option<&str>,
    cur: &ShelfCursor,
) -> AppResult<bool> {
    let rows = fetch_after_cursor(state, kinds, user_status, cur, 1).await?;
    Ok(!rows.is_empty())
}
