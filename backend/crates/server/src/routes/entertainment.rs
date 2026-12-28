use axum::body::Body;
use axum::extract::{Path, Query, State};
use axum::http::header::{CACHE_CONTROL, CONTENT_LENGTH, CONTENT_TYPE};
use axum::http::{HeaderMap, HeaderValue, StatusCode};
use axum::response::{IntoResponse, Response};
use axum::Json;
use chrono::{DateTime, NaiveDate, Utc};
use cloud_core::SERVER_OP_SCHEMA_VERSION;
use serde::{Deserialize, Serialize};
use serde_json::{json, Value};
use sqlx::FromRow;
use uuid::Uuid;

use crate::auth::AuthUser;
use crate::error::{AppError, AppResult};
use crate::state::AppState;
use crate::sync_log::append_sync_event;

#[derive(Debug, Deserialize)]
pub struct CatalogSearchQuery {
    /// `anime` | `manga` | `movie` | `series`
    pub kind: String,
    pub q: String,
}

#[derive(Debug, Serialize, Deserialize)]
pub struct CatalogSearchItem {
    pub provider: String,
    pub external_id: String,
    pub kind: String,
    pub title: String,
    pub original_title: Option<String>,
    pub synopsis: String,
    pub total_episodes: Option<i32>,
    pub total_chapters: Option<i32>,
    pub total_volumes: Option<i32>,
    pub cover_url: Option<String>,
    pub release_status: String,
}

#[derive(Debug, Serialize, FromRow)]
pub struct MediaEntryDto {
    pub id: Uuid,
    pub kind: String,
    pub provider: String,
    pub external_id: Option<String>,
    pub title: String,
    pub original_title: Option<String>,
    pub synopsis: String,
    pub release_status: String,
    pub user_status: String,
    pub rating: Option<f32>,
    pub total_seasons: Option<i32>,
    pub total_episodes: Option<i32>,
    pub total_chapters: Option<i32>,
    pub total_volumes: Option<i32>,
    pub current_season: i32,
    pub current_progress: i32,
    pub progress_unit: String,
    pub cover_rel_path: Option<String>,
    pub cover_thumbhash: Option<String>,
    pub is_pinned: bool,
    pub version: i64,
    pub updated_at: DateTime<Utc>,
}

#[derive(Debug, Serialize, FromRow)]
pub struct MediaEpisodeDto {
    pub id: Uuid,
    pub entry_id: Uuid,
    pub season_number: i32,
    pub episode_number: i32,
    pub title: String,
    pub synopsis: Option<String>,
    pub aired_at: Option<NaiveDate>,
    pub is_filler: bool,
    pub is_recap: bool,
    pub watched: bool,
    pub watched_at: Option<DateTime<Utc>>,
}

#[derive(Debug, Deserialize)]
pub struct CreateMediaEntryRequest {
    pub id: Option<Uuid>,
    pub kind: String,
    #[serde(default = "default_provider")]
    pub provider: String,
    pub external_id: Option<String>,
    pub title: String,
    pub original_title: Option<String>,
    #[serde(default)]
    pub synopsis: String,
    #[serde(default = "default_user_status")]
    pub user_status: String,
    pub total_episodes: Option<i32>,
    pub total_chapters: Option<i32>,
    pub total_volumes: Option<i32>,
    #[serde(default = "default_unit")]
    pub progress_unit: String,
    pub cover_url: Option<String>,
}

#[derive(Debug, Deserialize)]
pub struct PatchMediaProgressRequest {
    pub user_status: Option<String>,
    pub current_season: Option<i32>,
    pub current_progress: Option<i32>,
    pub rating: Option<f32>,
    pub is_pinned: Option<bool>,
}

fn default_provider() -> String {
    "manual".to_string()
}

fn default_user_status() -> String {
    "watching".to_string()
}

fn default_unit() -> String {
    "ep".to_string()
}

/// Busca ao vivo no MyAnimeList (via Jikan v4 com rate limit global) ou TMDB v3 (pt-BR),
/// com cache local no PostgreSQL (`catalog_cache`).
pub async fn search_catalog(
    State(state): State<AppState>,
    _auth: AuthUser,
    Query(query): Query<CatalogSearchQuery>,
) -> AppResult<Json<Vec<CatalogSearchItem>>> {
    let q = query.q.trim();
    if q.len() < 2 {
        return Err(AppError::BadRequest(
            "Termo de busca deve ter pelo menos 2 caracteres".to_string(),
        ));
    }

    let kind_norm = query.kind.trim().to_lowercase();
    let cache_key = format!("{kind_norm}:{}", q.to_lowercase());
    let cached: Option<Value> = sqlx::query_scalar(
        "SELECT payload FROM catalog_cache WHERE cache_key = $1 AND expires_at > now()",
    )
    .bind(&cache_key)
    .fetch_optional(&state.pool)
    .await?;

    if let Some(val) = cached {
        if let Ok(items) = serde_json::from_value::<Vec<CatalogSearchItem>>(val) {
            return Ok(Json(items));
        }
    }

    let (provider, items) = match kind_norm.as_str() {
        "anime" => ("mal", search_jikan(&state, "anime", q).await?),
        "manga" => ("mal", search_jikan(&state, "manga", q).await?),
        "movie" => ("tmdb", search_tmdb(&state, "movie", q).await?),
        "series" => ("tmdb", search_tmdb(&state, "tv", q).await?),
        _ => {
            return Err(AppError::BadRequest(
                "kind inválido (esperado: anime, manga, movie ou series)".to_string(),
            ))
        }
    };

    let payload = serde_json::to_value(&items).unwrap_or_else(|_| json!([]));
    let _ = sqlx::query(
        r#"
        INSERT INTO catalog_cache (cache_key, provider, payload, expires_at)
        VALUES ($1, $2, $3, now() + interval '6 hours')
        ON CONFLICT (cache_key) DO UPDATE SET
            payload = EXCLUDED.payload,
            expires_at = EXCLUDED.expires_at
        "#,
    )
    .bind(&cache_key)
    .bind(provider)
    .bind(payload)
    .execute(&state.pool)
    .await;

    Ok(Json(items))
}

async fn search_jikan(
    state: &AppState,
    endpoint: &str,
    q: &str,
) -> AppResult<Vec<CatalogSearchItem>> {
    state.wait_jikan_rate_limit().await;

    let resp = state
        .http_client
        .get(format!("https://api.jikan.moe/v4/{endpoint}"))
        .query(&[("q", q), ("limit", "10"), ("sfw", "true")])
        .send()
        .await
        .map_err(|e| AppError::ServiceUnavailable(format!("Erro ao consultar Jikan/MAL: {e}")))?;

    if !resp.status().is_success() {
        return Err(AppError::ServiceUnavailable(format!(
            "Jikan/MAL retornou HTTP {}",
            resp.status()
        )));
    }

    let body: Value = resp
        .json()
        .await
        .map_err(|e| AppError::Internal(format!("JSON inválido da Jikan: {e}")))?;

    let mut out = Vec::new();
    if let Some(arr) = body.get("data").and_then(Value::as_array) {
        for item in arr {
            let Some(mal_id) = item.get("mal_id").and_then(Value::as_i64) else {
                continue;
            };
            let title = item
                .get("title")
                .and_then(Value::as_str)
                .unwrap_or("Sem título")
                .to_string();
            let original_title = item
                .get("title_japanese")
                .and_then(Value::as_str)
                .map(ToOwned::to_owned);
            let synopsis = item
                .get("synopsis")
                .and_then(Value::as_str)
                .unwrap_or("")
                .to_string();
            let cover_url = item
                .pointer("/images/webp/large_image_url")
                .or_else(|| item.pointer("/images/jpg/large_image_url"))
                .and_then(Value::as_str)
                .map(ToOwned::to_owned);

            out.push(CatalogSearchItem {
                provider: "mal".to_string(),
                external_id: mal_id.to_string(),
                kind: endpoint.to_string(),
                title,
                original_title,
                synopsis,
                total_episodes: item.get("episodes").and_then(Value::as_i64).map(|v| v as i32),
                total_chapters: item.get("chapters").and_then(Value::as_i64).map(|v| v as i32),
                total_volumes: item.get("volumes").and_then(Value::as_i64).map(|v| v as i32),
                cover_url,
                release_status: item
                    .get("status")
                    .and_then(Value::as_str)
                    .unwrap_or("unknown")
                    .to_string(),
            });
        }
    }
    Ok(out)
}

async fn search_tmdb(
    state: &AppState,
    tmdb_kind: &str,
    q: &str,
) -> AppResult<Vec<CatalogSearchItem>> {
    let api_key = state.config.tmdb_api_key.as_deref().ok_or_else(|| {
        AppError::ServiceUnavailable(
            "TMDB_API_KEY não configurada no .env do servidor".to_string(),
        )
    })?;

    let resp = state
        .http_client
        .get(format!("https://api.themoviedb.org/3/search/{tmdb_kind}"))
        .query(&[
            ("api_key", api_key),
            ("language", "pt-BR"),
            ("query", q),
            ("include_adult", "false"),
        ])
        .send()
        .await
        .map_err(|e| AppError::ServiceUnavailable(format!("Erro ao consultar TMDB: {e}")))?;

    if !resp.status().is_success() {
        return Err(AppError::ServiceUnavailable(format!(
            "TMDB retornou HTTP {}",
            resp.status()
        )));
    }

    let body: Value = resp
        .json()
        .await
        .map_err(|e| AppError::Internal(format!("JSON inválido do TMDB: {e}")))?;

    let mut out = Vec::new();
    let app_kind = if tmdb_kind == "tv" { "series" } else { "movie" };
    if let Some(arr) = body.get("results").and_then(Value::as_array) {
        for item in arr.iter().take(10) {
            let Some(tmdb_id) = item.get("id").and_then(Value::as_i64) else {
                continue;
            };
            let title = item
                .get("title")
                .or_else(|| item.get("name"))
                .and_then(Value::as_str)
                .unwrap_or("Sem título")
                .to_string();
            let original_title = item
                .get("original_title")
                .or_else(|| item.get("original_name"))
                .and_then(Value::as_str)
                .map(ToOwned::to_owned);
            let synopsis = item
                .get("overview")
                .and_then(Value::as_str)
                .unwrap_or("")
                .to_string();
            let cover_url = item
                .get("poster_path")
                .and_then(Value::as_str)
                .map(|p| format!("https://image.tmdb.org/t/p/w500{p}"));

            out.push(CatalogSearchItem {
                provider: "tmdb".to_string(),
                external_id: tmdb_id.to_string(),
                kind: app_kind.to_string(),
                title,
                original_title,
                synopsis,
                total_episodes: None,
                total_chapters: None,
                total_volumes: None,
                cover_url,
                release_status: "unknown".to_string(),
            });
        }
    }
    Ok(out)
}

/// Serve a capa WebP cacheada localmente em `/mnt/storage/thumbnails/catalog/{entry_id}.webp`.
pub async fn get_catalog_cover(
    State(state): State<AppState>,
    _auth: AuthUser,
    Path(entry_id): Path<Uuid>,
) -> AppResult<Response> {
    let path = state
        .config
        .storage_root
        .join("thumbnails")
        .join("catalog")
        .join(format!("{entry_id}.webp"));

    let raw = match tokio::fs::read(&path).await {
        Ok(b) => b,
        Err(err) if err.kind() == std::io::ErrorKind::NotFound => {
            return Err(AppError::NotFound("Capa ainda não baixada".to_string()));
        }
        Err(err) => return Err(AppError::Io(err)),
    };

    let mut headers = HeaderMap::new();
    headers.insert(CONTENT_TYPE, HeaderValue::from_static("image/webp"));
    headers.insert(CONTENT_LENGTH, HeaderValue::from(raw.len()));
    headers.insert(
        CACHE_CONTROL,
        HeaderValue::from_static("private, max-age=86400"),
    );

    Ok((StatusCode::OK, headers, Body::from(raw)).into_response())
}

pub async fn list_entries(
    State(state): State<AppState>,
    _auth: AuthUser,
) -> AppResult<Json<Vec<MediaEntryDto>>> {
    let entries = sqlx::query_as::<_, MediaEntryDto>(
        r#"
        SELECT id, kind, provider, external_id, title, original_title, synopsis, release_status,
               user_status, rating, total_seasons, total_episodes, total_chapters, total_volumes,
               current_season, current_progress, progress_unit, cover_rel_path, cover_thumbhash,
               is_pinned, version, updated_at
        FROM media_entries
        WHERE deleted_at IS NULL
        ORDER BY is_pinned DESC, updated_at DESC
        "#,
    )
    .fetch_all(&state.pool)
    .await?;

    Ok(Json(entries))
}

pub async fn create_entry(
    State(state): State<AppState>,
    auth: AuthUser,
    Json(req): Json<CreateMediaEntryRequest>,
) -> AppResult<Json<MediaEntryDto>> {
    let id = req.id.unwrap_or_else(Uuid::now_v7);
    let mut tx = state.pool.begin().await?;

    let entry = sqlx::query_as::<_, MediaEntryDto>(
        r#"
        INSERT INTO media_entries (
            id, kind, provider, external_id, title, original_title, synopsis,
            user_status, total_episodes, total_chapters, total_volumes, progress_unit
        )
        VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12)
        RETURNING id, kind, provider, external_id, title, original_title, synopsis, release_status,
                  user_status, rating, total_seasons, total_episodes, total_chapters, total_volumes,
                  current_season, current_progress, progress_unit, cover_rel_path, cover_thumbhash,
                  is_pinned, version, updated_at
        "#,
    )
    .bind(id)
    .bind(&req.kind)
    .bind(&req.provider)
    .bind(req.external_id.as_deref())
    .bind(req.title.trim())
    .bind(req.original_title.as_deref())
    .bind(&req.synopsis)
    .bind(&req.user_status)
    .bind(req.total_episodes)
    .bind(req.total_chapters)
    .bind(req.total_volumes)
    .bind(&req.progress_unit)
    .fetch_one(&mut *tx)
    .await?;

    let enqueue_catalog = req.external_id.is_some() || req.cover_url.is_some();
    if enqueue_catalog {
        sqlx::query(
            "INSERT INTO media_jobs (id, job_type, payload, priority) VALUES ($1, 'sync_catalog_details', $2, 70)",
        )
        .bind(Uuid::now_v7())
        .bind(json!({
            "entry_id": entry.id,
            "provider": entry.provider,
            "kind": entry.kind,
            "external_id": entry.external_id,
            "cover_url": req.cover_url,
        }))
        .execute(&mut *tx)
        .await?;
    }

    append_sync_event(
        &mut tx,
        "media_entry",
        entry.id,
        "upsert",
        SERVER_OP_SCHEMA_VERSION,
        serde_json::to_value(&entry).unwrap_or_else(|_| json!({})),
        Some(auth.device_id),
    )
    .await?;

    tx.commit().await?;
    if enqueue_catalog {
        state.notify_catalog_worker();
    }
    Ok(Json(entry))
}

pub async fn patch_entry(
    State(state): State<AppState>,
    auth: AuthUser,
    Path(entry_id): Path<Uuid>,
    Json(req): Json<PatchMediaProgressRequest>,
) -> AppResult<Json<MediaEntryDto>> {
    let mut tx = state.pool.begin().await?;
    let entry = sqlx::query_as::<_, MediaEntryDto>(
        r#"
        UPDATE media_entries
        SET user_status = COALESCE($2, user_status),
            current_season = COALESCE($3, current_season),
            current_progress = COALESCE($4, current_progress),
            rating = COALESCE($5, rating),
            is_pinned = COALESCE($6, is_pinned),
            version = version + 1,
            updated_at = now()
        WHERE id = $1 AND deleted_at IS NULL
        RETURNING id, kind, provider, external_id, title, original_title, synopsis, release_status,
                  user_status, rating, total_seasons, total_episodes, total_chapters, total_volumes,
                  current_season, current_progress, progress_unit, cover_rel_path, cover_thumbhash,
                  is_pinned, version, updated_at
        "#,
    )
    .bind(entry_id)
    .bind(req.user_status.as_deref())
    .bind(req.current_season)
    .bind(req.current_progress)
    .bind(req.rating)
    .bind(req.is_pinned)
    .fetch_optional(&mut *tx)
    .await?
    .ok_or_else(|| AppError::NotFound("Obra não encontrada".to_string()))?;

    append_sync_event(
        &mut tx,
        "media_entry",
        entry.id,
        "upsert",
        SERVER_OP_SCHEMA_VERSION,
        serde_json::to_value(&entry).unwrap_or_else(|_| json!({})),
        Some(auth.device_id),
    )
    .await?;

    tx.commit().await?;
    Ok(Json(entry))
}

pub async fn list_episodes(
    State(state): State<AppState>,
    _auth: AuthUser,
    Path(entry_id): Path<Uuid>,
) -> AppResult<Json<Vec<MediaEpisodeDto>>> {
    let eps = sqlx::query_as::<_, MediaEpisodeDto>(
        r#"
        SELECT id, entry_id, season_number, episode_number, title, synopsis,
               aired_at, is_filler, is_recap, watched, watched_at
        FROM media_episodes
        WHERE entry_id = $1
        ORDER BY season_number ASC, episode_number ASC
        "#,
    )
    .bind(entry_id)
    .fetch_all(&state.pool)
    .await?;

    Ok(Json(eps))
}
