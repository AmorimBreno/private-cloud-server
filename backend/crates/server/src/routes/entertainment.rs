use std::collections::HashSet;

use axum::body::Body;
use axum::extract::{Path, Query, State};
use axum::http::header::{CACHE_CONTROL, CONTENT_LENGTH, CONTENT_TYPE, ETAG, IF_NONE_MATCH};
use axum::http::{HeaderMap, HeaderValue, StatusCode};
use axum::response::{IntoResponse, Response};
use axum::Json;
use chrono::{DateTime, NaiveDate, Utc};
use cloud_core::models::PatchField;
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
    /// `anime` | `manga` | `movie` | `series` | `book`
    pub kind: String,
    pub q: String,
}

#[derive(Debug, Serialize, Deserialize, Clone)]
pub struct CatalogSearchItem {
    pub provider: String,
    pub external_id: String,
    pub kind: String,
    pub title: String,
    pub original_title: Option<String>,
    pub synopsis: String,
    pub release_year: Option<i32>,
    pub external_rating: Option<f32>,
    #[serde(default)]
    pub genres: Vec<String>,
    #[serde(default)]
    pub authors: Vec<String>,
    pub studio: Option<String>,
    pub isbn: Option<String>,
    pub total_episodes: Option<i32>,
    pub total_chapters: Option<i32>,
    pub total_volumes: Option<i32>,
    pub total_pages: Option<i32>,
    pub episode_runtime_min: Option<i32>,
    pub cover_url: Option<String>,
    pub backdrop_url: Option<String>,
    pub release_status: String,
}

#[derive(Debug, Deserialize)]
pub struct ListEntriesQuery {
    /// Filtro por tipo: `anime` | `manga` | `movie` | `series` | `book` | `game`
    pub kind: Option<String>,
    /// Agrupamento da sidebar: `shelf` (`book`, `manga`) | `watch` (`movie`, `series`, `anime`)
    pub group: Option<String>,
    /// `watching` | `completed` | `plan_to_watch` | `on_hold` | `dropped`
    pub user_status: Option<String>,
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
    pub release_year: Option<i32>,
    pub external_rating: Option<f32>,
    pub genres: Vec<String>,
    pub authors: Vec<String>,
    pub studio: Option<String>,
    pub publisher: Option<String>,
    pub isbn: Option<String>,
    pub user_status: String,
    pub rating: Option<f32>,
    pub total_seasons: Option<i32>,
    pub total_episodes: Option<i32>,
    pub total_chapters: Option<i32>,
    pub total_volumes: Option<i32>,
    pub total_pages: Option<i32>,
    pub current_season: i32,
    pub current_progress: i32,
    pub current_volume: i32,
    pub current_page: i32,
    pub progress_unit: String,
    pub episode_runtime_min: Option<i32>,
    pub cover_rel_path: Option<String>,
    pub cover_thumbhash: Option<String>,
    pub backdrop_rel_path: Option<String>,
    pub backdrop_thumbhash: Option<String>,
    pub spine_rel_path: Option<String>,
    pub spine_thumbhash: Option<String>,
    pub spine_source: String,
    pub spine_style: Value,
    pub spine_height_ratio: Option<f32>,
    pub spine_thickness: Option<Value>,
    pub volume_colors: Vec<String>,
    pub backdrop_layers: Value,
    pub finished_at: Option<NaiveDate>,
    pub volume_bookmarks: Value,
    pub anilist_id: Option<i64>,
    pub mangadex_id: Option<String>,
    pub physical_dimensions: Value,
    pub watch_providers: Value,
    pub cast_members: Value,
    pub similar_items: Value,
    pub notify_releases: bool,
    pub next_release_at: Option<DateTime<Utc>>,
    pub next_release_label: Option<String>,
    pub shelf_order: Option<i32>,
    pub is_pinned: bool,
    pub pinned_order: Option<i32>,
    pub last_opened_at: Option<DateTime<Utc>>,
    pub version: i64,
    pub updated_at: DateTime<Utc>,
}

#[derive(Debug, Serialize, FromRow)]
pub struct MediaSeasonDto {
    pub id: Uuid,
    pub entry_id: Uuid,
    pub season_number: i32,
    pub name: String,
    pub episode_count: Option<i32>,
}

#[derive(Debug, Serialize, FromRow, Clone)]
pub struct MediaEpisodeDto {
    pub id: Uuid,
    pub entry_id: Uuid,
    pub season_number: i32,
    pub episode_number: i32,
    pub title: String,
    pub synopsis: Option<String>,
    pub aired_at: Option<NaiveDate>,
    pub runtime_min: Option<i32>,
    pub is_filler: bool,
    pub is_recap: bool,
    pub watched: bool,
    pub watched_at: Option<DateTime<Utc>>,
}

#[derive(Debug, Serialize)]
pub struct MediaEntryDetailDto {
    pub entry: MediaEntryDto,
    pub seasons: Vec<MediaSeasonDto>,
    pub episodes: Vec<MediaEpisodeDto>,
    pub watched_episodes: i64,
    pub remaining_episodes: i64,
    pub remaining_minutes: i64,
    pub next_unwatched_episode: Option<MediaEpisodeDto>,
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
    #[serde(default = "default_release_status")]
    pub release_status: String,
    pub release_year: Option<i32>,
    pub external_rating: Option<f32>,
    #[serde(default)]
    pub genres: Vec<String>,
    #[serde(default)]
    pub authors: Vec<String>,
    pub studio: Option<String>,
    pub publisher: Option<String>,
    pub isbn: Option<String>,
    #[serde(default = "default_user_status")]
    pub user_status: String,
    pub total_seasons: Option<i32>,
    pub total_episodes: Option<i32>,
    pub total_chapters: Option<i32>,
    pub total_volumes: Option<i32>,
    pub total_pages: Option<i32>,
    pub current_volume: Option<i32>,
    pub current_page: Option<i32>,
    pub episode_runtime_min: Option<i32>,
    pub progress_unit: Option<String>,
    pub cover_url: Option<String>,
    pub backdrop_url: Option<String>,
    pub spine_style: Option<Value>,
    pub spine_height_ratio: Option<f32>,
    pub spine_thickness: Option<Value>,
    #[serde(default)]
    pub volume_colors: Vec<String>,
    pub notify_releases: Option<bool>,
    pub next_release_at: Option<DateTime<Utc>>,
    pub next_release_label: Option<String>,
}

#[derive(Debug, Deserialize)]
pub struct PatchMediaProgressRequest {
    pub title: Option<String>,
    pub user_status: Option<String>,
    pub current_season: Option<i32>,
    pub current_progress: Option<i32>,
    pub current_volume: Option<i32>,
    pub current_page: Option<i32>,
    pub total_pages: Option<i32>,
    pub total_volumes: Option<i32>,
    pub rating: Option<f32>,
    pub is_pinned: Option<bool>,
    #[serde(default)]
    pub pinned_order: PatchField<i32>,
    pub notify_releases: Option<bool>,
    pub spine_style: Option<Value>,
    pub spine_height_ratio: Option<f32>,
    pub spine_thickness: Option<Value>,
    pub volume_colors: Option<Vec<String>>,
    pub volume_bookmarks: Option<Value>,
    #[serde(default)]
    pub finished_at: PatchField<NaiveDate>,
    #[serde(default)]
    pub next_release_at: PatchField<DateTime<Utc>>,
    #[serde(default)]
    pub next_release_label: PatchField<String>,
    #[serde(default)]
    pub shelf_order: PatchField<i32>,
}

#[derive(Debug, Deserialize)]
pub struct PatchEpisodeRequest {
    pub watched: bool,
}

#[derive(Debug, Deserialize, Default)]
pub struct AdvanceProgressRequest {
    /// Para livros/mangás: incremento em páginas (default +1 se não enviado).
    pub delta_pages: Option<i32>,
    /// Para mangás: incremento em volume.
    pub delta_volumes: Option<i32>,
    /// Para filmes: incremento em minutos (`o.em.min`, default +10 se `kind == 'movie'`).
    pub delta_minutes: Option<i32>,
    /// Marca a obra como concluída (`completed`) imediatamente (botão `✓ Terminei`).
    #[serde(default)]
    pub mark_completed: bool,
}

#[derive(Debug, Deserialize)]
pub struct ReorderEntriesRequest {
    pub ids: Vec<Uuid>,
}

#[derive(Debug, Deserialize, Default)]
pub struct ToggleNotifyRequest {
    pub notify_releases: Option<bool>,
}

#[derive(Debug, Deserialize)]
pub struct EntertainmentCalendarQuery {
    /// Mês no formato `YYYY-MM` (opcional; padrão = mês atual UTC).
    pub month: Option<String>,
}

#[derive(Debug, Serialize)]
pub struct UpcomingItemDto {
    pub entry_id: Uuid,
    pub kind: String,
    pub title: String,
    pub release_date: NaiveDate,
    pub days_until: i64,
    pub label: String,
    pub episode_number: Option<i32>,
    pub season_number: Option<i32>,
    pub is_season_finale: bool,
    pub notify_releases: bool,
    pub watch_providers: Value,
    pub cover_rel_path: Option<String>,
    pub cover_thumbhash: Option<String>,
}

#[derive(Debug, Serialize)]
pub struct RecommendationDto {
    pub provider: String,
    pub external_id: String,
    pub kind: String,
    pub title: String,
    pub release_year: Option<i32>,
    pub external_rating: Option<f32>,
    pub genres: Vec<String>,
    pub total_episodes: Option<i32>,
    pub cover_url: Option<String>,
    pub backdrop_url: Option<String>,
    pub watch_provider: Option<String>,
    pub reason: String,
    pub source_entry_id: Uuid,
    pub source_entry_title: String,
}

#[derive(Debug, Deserialize)]
pub struct DismissRecommendationRequest {
    pub provider: String,
    pub kind: String,
    pub external_id: String,
}

#[derive(Debug, Serialize, FromRow)]
pub struct ShelfDecorationDto {
    pub id: Uuid,
    pub shelf_group: String,
    pub decoration_key: String,
    pub position_index: i32,
    pub metadata: Value,
    pub version: i64,
    pub updated_at: DateTime<Utc>,
}

#[derive(Debug, Deserialize)]
pub struct UpsertShelfDecorationRequest {
    pub id: Option<Uuid>,
    #[serde(default = "default_shelf_group")]
    pub shelf_group: String,
    pub decoration_key: String,
    #[serde(default)]
    pub position_index: i32,
    #[serde(default = "default_empty_obj")]
    pub metadata: Value,
}

fn default_provider() -> String {
    "manual".to_string()
}

fn default_release_status() -> String {
    "unknown".to_string()
}

fn default_user_status() -> String {
    "watching".to_string()
}

fn default_shelf_group() -> String {
    "reading".to_string()
}

fn default_empty_obj() -> Value {
    json!({})
}

fn default_unit_for_kind(kind: &str) -> &'static str {
    match kind {
        "book" => "pag",
        "manga" => "cap",
        "movie" => "min",
        _ => "ep",
    }
}

pub(crate) const ENTRY_SELECT_COLS: &str = r#"
    id, kind, provider, external_id, title, original_title, synopsis, release_status,
    release_year, external_rating, genres, authors, studio, publisher, isbn,
    user_status, rating, total_seasons, total_episodes, total_chapters, total_volumes, total_pages,
    current_season, current_progress, current_volume, current_page, progress_unit,
    episode_runtime_min, cover_rel_path, cover_thumbhash, backdrop_rel_path, backdrop_thumbhash,
    spine_rel_path, spine_thumbhash, spine_source, spine_style,
    spine_height_ratio, spine_thickness, volume_colors, backdrop_layers, finished_at, volume_bookmarks,
    anilist_id, mangadex_id, physical_dimensions,
    watch_providers, cast_members, similar_items,
    notify_releases, next_release_at, next_release_label, shelf_order,
    is_pinned, pinned_order, last_opened_at, version, updated_at
"#;

/// Busca ao vivo no MyAnimeList (Jikan v4), TMDB v3 (`pt-BR`) ou Livros
/// (BrasilAPI ISBN -> Google Books PT-BR -> Open Library), com cache local no PostgreSQL.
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
    let cache_key = format!("v3:{kind_norm}:{}", q.to_lowercase());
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
        "book" => search_books_cascade(&state, q).await?,
        _ => {
            return Err(AppError::BadRequest(
                "kind inválido (esperado: anime, manga, movie, series ou book)".to_string(),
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

fn parse_jikan_duration_minutes(duration: &str) -> Option<i32> {
    let lower = duration.to_ascii_lowercase();
    let mut total = 0i32;
    let tokens: Vec<&str> = lower.split_whitespace().collect();
    for pair in tokens.windows(2) {
        if let Ok(num) = pair[0].parse::<i32>() {
            if pair[1].starts_with("hr") {
                total += num * 60;
            } else if pair[1].starts_with("min") {
                total += num;
            }
        }
    }
    if total > 0 { Some(total) } else { None }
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
            let backdrop_url = item
                .pointer("/trailer/images/maximum_image_url")
                .or_else(|| item.pointer("/trailer/images/large_image_url"))
                .and_then(Value::as_str)
                .map(ToOwned::to_owned);
            let release_year = item
                .get("year")
                .and_then(Value::as_i64)
                .or_else(|| item.pointer("/aired/prop/from/year").and_then(Value::as_i64))
                .or_else(|| {
                    item.pointer("/published/prop/from/year")
                        .and_then(Value::as_i64)
                })
                .map(|y| y as i32);
            let external_rating = item.get("score").and_then(Value::as_f64).map(|s| s as f32);
            let genres = item
                .get("genres")
                .and_then(Value::as_array)
                .map(|g| {
                    g.iter()
                        .filter_map(|x| x.get("name").and_then(Value::as_str).map(ToOwned::to_owned))
                        .collect()
                })
                .unwrap_or_default();
            let authors = item
                .get("authors")
                .and_then(Value::as_array)
                .map(|a| {
                    a.iter()
                        .filter_map(|x| x.get("name").and_then(Value::as_str).map(ToOwned::to_owned))
                        .collect()
                })
                .unwrap_or_default();
            let studio = item
                .get("studios")
                .and_then(Value::as_array)
                .and_then(|s| s.first())
                .and_then(|x| x.get("name"))
                .and_then(Value::as_str)
                .map(ToOwned::to_owned);
            let episode_runtime_min = item
                .get("duration")
                .and_then(Value::as_str)
                .and_then(parse_jikan_duration_minutes);

            out.push(CatalogSearchItem {
                provider: "mal".to_string(),
                external_id: mal_id.to_string(),
                kind: endpoint.to_string(),
                title,
                original_title,
                synopsis,
                release_year,
                external_rating,
                genres,
                authors,
                studio,
                isbn: None,
                total_episodes: item.get("episodes").and_then(Value::as_i64).map(|v| v as i32),
                total_chapters: item.get("chapters").and_then(Value::as_i64).map(|v| v as i32),
                total_volumes: item.get("volumes").and_then(Value::as_i64).map(|v| v as i32),
                total_pages: None,
                episode_runtime_min,
                cover_url,
                backdrop_url,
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
            let backdrop_url = item
                .get("backdrop_path")
                .and_then(Value::as_str)
                .map(|p| format!("https://image.tmdb.org/t/p/w1280{p}"));
            let release_year = item
                .get("release_date")
                .or_else(|| item.get("first_air_date"))
                .and_then(Value::as_str)
                .and_then(|s| s.get(..4))
                .and_then(|y| y.parse::<i32>().ok());
            let external_rating = item
                .get("vote_average")
                .and_then(Value::as_f64)
                .filter(|v| *v > 0.0)
                .map(|v| (v * 10.0).round() as f32 / 10.0);

            out.push(CatalogSearchItem {
                provider: "tmdb".to_string(),
                external_id: tmdb_id.to_string(),
                kind: app_kind.to_string(),
                title,
                original_title,
                synopsis,
                release_year,
                external_rating,
                genres: Vec::new(),
                authors: Vec::new(),
                studio: None,
                isbn: None,
                total_episodes: None,
                total_chapters: None,
                total_volumes: None,
                total_pages: None,
                episode_runtime_min: None,
                cover_url,
                backdrop_url,
                release_status: "unknown".to_string(),
            });
        }
    }
    Ok(out)
}

/// Busca gratuita e sem chave de livros na Open Library (autor, ano, páginas, ISBN e capa).
async fn search_openlibrary(state: &AppState, q: &str) -> AppResult<Vec<CatalogSearchItem>> {
    let resp = state
        .http_client
        .get("https://openlibrary.org/search.json")
        .query(&[
            ("q", q),
            ("limit", "10"),
            (
                "fields",
                "key,title,author_name,first_publish_year,number_of_pages_median,isbn,cover_i,subject,ratings_average",
            ),
        ])
        .send()
        .await
        .map_err(|e| AppError::ServiceUnavailable(format!("Erro ao consultar Open Library: {e}")))?;

    if !resp.status().is_success() {
        return Err(AppError::ServiceUnavailable(format!(
            "Open Library retornou HTTP {}",
            resp.status()
        )));
    }

    let body: Value = resp
        .json()
        .await
        .map_err(|e| AppError::Internal(format!("JSON inválido da Open Library: {e}")))?;

    let mut out = Vec::new();
    if let Some(docs) = body.get("docs").and_then(Value::as_array) {
        for doc in docs.iter().take(10) {
            let Some(raw_key) = doc.get("key").and_then(Value::as_str) else {
                continue;
            };
            let work_id = raw_key.trim_start_matches("/works/").to_string();
            let title = doc
                .get("title")
                .and_then(Value::as_str)
                .unwrap_or("Sem título")
                .to_string();
            let authors: Vec<String> = doc
                .get("author_name")
                .and_then(Value::as_array)
                .map(|a| {
                    a.iter()
                        .filter_map(|v| v.as_str().map(ToOwned::to_owned))
                        .take(3)
                        .collect()
                })
                .unwrap_or_default();
            let release_year = doc
                .get("first_publish_year")
                .and_then(Value::as_i64)
                .map(|v| v as i32);
            let total_pages = doc
                .get("number_of_pages_median")
                .and_then(Value::as_i64)
                .map(|v| v as i32);
            let isbn = doc
                .get("isbn")
                .and_then(Value::as_array)
                .and_then(|arr| arr.iter().find_map(Value::as_str))
                .map(ToOwned::to_owned);
            let cover_url = doc
                .get("cover_i")
                .and_then(Value::as_i64)
                .map(|id| format!("https://covers.openlibrary.org/b/id/{id}-L.jpg"));
            let genres = doc
                .get("subject")
                .and_then(Value::as_array)
                .map(|arr| {
                    arr.iter()
                        .filter_map(|v| v.as_str().map(ToOwned::to_owned))
                        .take(3)
                        .collect()
                })
                .unwrap_or_default();
            let external_rating = doc
                .get("ratings_average")
                .and_then(Value::as_f64)
                .map(|r| (r * 20.0).round() as f32 / 10.0); // escala 0..5 -> 0..10

            out.push(CatalogSearchItem {
                provider: "openlibrary".to_string(),
                external_id: work_id,
                kind: "book".to_string(),
                title,
                original_title: None,
                synopsis: String::new(),
                release_year,
                external_rating,
                genres,
                authors,
                studio: None,
                isbn,
                total_episodes: None,
                total_chapters: None,
                total_volumes: None,
                total_pages,
                episode_runtime_min: None,
                cover_url,
                backdrop_url: None,
                release_status: "published".to_string(),
            });
        }
    }
    Ok(out)
}

/// Cascata inteligente para Livros no Brasil:
/// 1) ISBN brasileiro (85/65) -> BrasilAPI ISBN v1 (CBL + Mercado Editorial)
/// 2) Google Books API v1 (`langRestrict=pt`) quando `GOOGLE_BOOKS_API_KEY` configurada
/// 3) Fallback gratuito sem chave -> Open Library
async fn search_books_cascade(
    state: &AppState,
    q: &str,
) -> AppResult<(&'static str, Vec<CatalogSearchItem>)> {
    let digits: String = q
        .chars()
        .filter(|c| c.is_ascii_digit() || *c == 'X' || *c == 'x')
        .collect();
    let looks_like_br_isbn = (digits.len() == 13
        && (digits.starts_with("97885") || digits.starts_with("97865")))
        || (digits.len() == 10 && (digits.starts_with("85") || digits.starts_with("65")));

    if looks_like_br_isbn {
        if let Ok(items) = search_brasilapi_isbn(state, &digits).await {
            if !items.is_empty() {
                return Ok(("openlibrary", items));
            }
        }
    }

    if let Some(gb_key) = state.config.google_books_api_key.as_deref() {
        if let Ok(items) = search_google_books(state, gb_key, q).await {
            if !items.is_empty() {
                return Ok(("google_books", items));
            }
        }
    }

    let ol_items = search_openlibrary(state, q).await?;
    Ok(("openlibrary", ol_items))
}

async fn search_brasilapi_isbn(
    state: &AppState,
    isbn: &str,
) -> AppResult<Vec<CatalogSearchItem>> {
    let resp = state
        .http_client
        .get(format!("https://brasilapi.com.br/api/isbn/v1/{isbn}"))
        .send()
        .await
        .map_err(|e| AppError::ServiceUnavailable(format!("Erro BrasilAPI ISBN: {e}")))?;

    if !resp.status().is_success() {
        return Ok(Vec::new());
    }
    let body: Value = resp
        .json()
        .await
        .map_err(|e| AppError::Internal(format!("JSON inválido da BrasilAPI: {e}")))?;

    let title = body
        .get("title")
        .and_then(Value::as_str)
        .unwrap_or("Sem título")
        .to_string();
    let authors = body
        .get("authors")
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .filter_map(|v| v.as_str().map(ToOwned::to_owned))
                .collect()
        })
        .unwrap_or_default();
    let genres = body
        .get("subjects")
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .filter_map(|v| v.as_str().map(ToOwned::to_owned))
                .take(4)
                .collect()
        })
        .unwrap_or_default();

    Ok(vec![CatalogSearchItem {
        provider: "openlibrary".to_string(),
        external_id: isbn.to_string(),
        kind: "book".to_string(),
        title,
        original_title: None,
        synopsis: body
            .get("synopsis")
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_string(),
        release_year: body.get("year").and_then(Value::as_i64).map(|v| v as i32),
        external_rating: None,
        genres,
        authors,
        studio: body
            .get("publisher")
            .and_then(Value::as_str)
            .map(ToOwned::to_owned),
        isbn: Some(isbn.to_string()),
        total_episodes: None,
        total_chapters: None,
        total_volumes: None,
        total_pages: body
            .get("page_count")
            .and_then(Value::as_i64)
            .map(|v| v as i32),
        episode_runtime_min: None,
        cover_url: body
            .get("cover_url")
            .and_then(Value::as_str)
            .map(ToOwned::to_owned)
            .or_else(|| Some(format!("https://covers.openlibrary.org/b/isbn/{isbn}-L.jpg"))),
        backdrop_url: None,
        release_status: "published".to_string(),
    }])
}

async fn search_google_books(
    state: &AppState,
    api_key: &str,
    q: &str,
) -> AppResult<Vec<CatalogSearchItem>> {
    let resp = state
        .http_client
        .get("https://www.googleapis.com/books/v1/volumes")
        .query(&[
            ("q", q),
            ("langRestrict", "pt"),
            ("printType", "books"),
            ("maxResults", "10"),
            ("key", api_key),
        ])
        .send()
        .await
        .map_err(|e| AppError::ServiceUnavailable(format!("Erro ao consultar Google Books: {e}")))?;

    if !resp.status().is_success() {
        return Err(AppError::ServiceUnavailable(format!(
            "Google Books retornou HTTP {}",
            resp.status()
        )));
    }

    let body: Value = resp
        .json()
        .await
        .map_err(|e| AppError::Internal(format!("JSON inválido do Google Books: {e}")))?;

    let mut out = Vec::new();
    if let Some(items) = body.get("items").and_then(Value::as_array) {
        for item in items.iter().take(10) {
            let Some(vol_id) = item.get("id").and_then(Value::as_str) else {
                continue;
            };
            let Some(vi) = item.get("volumeInfo") else {
                continue;
            };
            let title = vi
                .get("title")
                .and_then(Value::as_str)
                .unwrap_or("Sem título")
                .to_string();
            let authors = vi
                .get("authors")
                .and_then(Value::as_array)
                .map(|arr| {
                    arr.iter()
                        .filter_map(|v| v.as_str().map(ToOwned::to_owned))
                        .collect()
                })
                .unwrap_or_default();
            let genres = vi
                .get("categories")
                .and_then(Value::as_array)
                .map(|arr| {
                    arr.iter()
                        .filter_map(|v| v.as_str().map(ToOwned::to_owned))
                        .take(3)
                        .collect()
                })
                .unwrap_or_default();
            let release_year = vi
                .get("publishedDate")
                .and_then(Value::as_str)
                .and_then(|s| s.get(..4))
                .and_then(|y| y.parse::<i32>().ok());
            let isbn = vi
                .get("industryIdentifiers")
                .and_then(Value::as_array)
                .and_then(|arr| {
                    arr.iter()
                        .find(|x| x.get("type").and_then(Value::as_str) == Some("ISBN_13"))
                        .or_else(|| arr.first())
                        .and_then(|x| x.get("identifier").and_then(Value::as_str))
                })
                .map(ToOwned::to_owned);
            let cover_url = vi
                .pointer("/imageLinks/thumbnail")
                .or_else(|| vi.pointer("/imageLinks/smallThumbnail"))
                .and_then(Value::as_str)
                .map(|u| {
                    u.replacen("http://", "https://", 1)
                        .replace("&edge=curl", "")
                });
            let external_rating = vi
                .get("averageRating")
                .and_then(Value::as_f64)
                .map(|r| (r * 20.0).round() as f32 / 10.0);

            out.push(CatalogSearchItem {
                provider: "google_books".to_string(),
                external_id: vol_id.to_string(),
                kind: "book".to_string(),
                title,
                original_title: None,
                synopsis: vi
                    .get("description")
                    .and_then(Value::as_str)
                    .unwrap_or("")
                    .to_string(),
                release_year,
                external_rating,
                genres,
                authors,
                studio: vi
                    .get("publisher")
                    .and_then(Value::as_str)
                    .map(ToOwned::to_owned),
                isbn,
                total_episodes: None,
                total_chapters: None,
                total_volumes: None,
                total_pages: vi
                    .get("pageCount")
                    .and_then(Value::as_i64)
                    .filter(|p| *p > 0)
                    .map(|p| p as i32),
                episode_runtime_min: None,
                cover_url,
                backdrop_url: None,
                release_status: "published".to_string(),
            });
        }
    }
    Ok(out)
}

pub(crate) async fn serve_catalog_webp(
    state: &AppState,
    headers: &HeaderMap,
    filename: &str,
    not_found_msg: &str,
) -> AppResult<Response> {
    let path = state
        .config
        .storage_root
        .join("thumbnails")
        .join("catalog")
        .join(filename);

    let meta = match tokio::fs::metadata(&path).await {
        Ok(m) => m,
        Err(err) if err.kind() == std::io::ErrorKind::NotFound => {
            return Err(AppError::NotFound(not_found_msg.to_string()));
        }
        Err(err) => return Err(AppError::Io(err)),
    };

    let mtime = meta
        .modified()
        .ok()
        .and_then(|t| t.duration_since(std::time::UNIX_EPOCH).ok())
        .map(|d| d.as_secs())
        .unwrap_or(0);
    let etag_val = format!("\"{filename}-{}-{mtime}\"", meta.len());

    if let Some(inm) = headers.get(IF_NONE_MATCH).and_then(|v| v.to_str().ok()) {
        if inm.trim() == etag_val {
            return Ok((
                StatusCode::NOT_MODIFIED,
                [
                    (ETAG, etag_val),
                    (CACHE_CONTROL, "private, max-age=86400".to_string()),
                ],
            )
                .into_response());
        }
    }

    let raw = tokio::fs::read(&path).await?;
    let mut resp_headers = HeaderMap::new();
    resp_headers.insert(CONTENT_TYPE, HeaderValue::from_static("image/webp"));
    resp_headers.insert(CONTENT_LENGTH, HeaderValue::from(raw.len()));
    resp_headers.insert(
        CACHE_CONTROL,
        HeaderValue::from_static("private, max-age=86400"),
    );
    if let Ok(etag) = HeaderValue::from_str(&etag_val) {
        resp_headers.insert(ETAG, etag);
    }

    Ok((StatusCode::OK, resp_headers, Body::from(raw)).into_response())
}

/// Serve a capa WebP cacheada localmente em `/mnt/storage/thumbnails/catalog/{entry_id}.webp`.
pub async fn get_catalog_cover(
    State(state): State<AppState>,
    _auth: AuthUser,
    headers: HeaderMap,
    Path(entry_id): Path<Uuid>,
) -> AppResult<Response> {
    serve_catalog_webp(
        &state,
        &headers,
        &format!("{entry_id}.webp"),
        "Capa ainda não baixada",
    )
    .await
}

/// Serve o backdrop widescreen WebP em `/mnt/storage/thumbnails/catalog/{entry_id}_backdrop.webp`.
pub async fn get_catalog_backdrop(
    State(state): State<AppState>,
    _auth: AuthUser,
    headers: HeaderMap,
    Path(entry_id): Path<Uuid>,
) -> AppResult<Response> {
    serve_catalog_webp(
        &state,
        &headers,
        &format!("{entry_id}_backdrop.webp"),
        "Backdrop ainda não baixado",
    )
    .await
}

pub async fn list_entries(
    State(state): State<AppState>,
    _auth: AuthUser,
    Query(q): Query<ListEntriesQuery>,
) -> AppResult<Json<Vec<MediaEntryDto>>> {
    let kinds_filter: Option<Vec<&str>> = match (q.kind.as_deref(), q.group.as_deref()) {
        (Some(k), _) if !k.trim().is_empty() => Some(vec![k.trim()]),
        (None, Some("shelf")) => Some(vec!["book", "manga"]),
        (None, Some("watch")) => Some(vec!["movie", "series", "anime"]),
        _ => None,
    };

    let sql = format!(
        r#"
        SELECT {ENTRY_SELECT_COLS}
        FROM media_entries
        WHERE deleted_at IS NULL
          AND ($1::text[] IS NULL OR kind = ANY($1))
          AND ($2::text IS NULL OR user_status = $2)
        ORDER BY is_pinned DESC, shelf_order ASC NULLS LAST, updated_at DESC
        "#
    );

    let entries = sqlx::query_as::<_, MediaEntryDto>(&sql)
        .bind(&kinds_filter)
        .bind(q.user_status.as_deref())
        .fetch_all(&state.pool)
        .await?;

    Ok(Json(entries))
}

/// Detalhes completos da obra: metadados + temporadas + episódios + cálculo exato de tempo restante.
pub async fn get_entry_detail(
    State(state): State<AppState>,
    _auth: AuthUser,
    Path(entry_id): Path<Uuid>,
) -> AppResult<Json<MediaEntryDetailDto>> {
    let sql = format!(
        "SELECT {ENTRY_SELECT_COLS} FROM media_entries WHERE id = $1 AND deleted_at IS NULL"
    );
    let entry = sqlx::query_as::<_, MediaEntryDto>(&sql)
        .bind(entry_id)
        .fetch_optional(&state.pool)
        .await?
        .ok_or_else(|| AppError::NotFound("Obra não encontrada".to_string()))?;

    let seasons_fut = sqlx::query_as::<_, MediaSeasonDto>(
        r#"
        SELECT id, entry_id, season_number, name, episode_count
        FROM media_seasons
        WHERE entry_id = $1
        ORDER BY season_number ASC
        "#,
    )
    .bind(entry_id)
    .fetch_all(&state.pool);

    let episodes_fut = sqlx::query_as::<_, MediaEpisodeDto>(
        r#"
        SELECT id, entry_id, season_number, episode_number, title, synopsis,
               aired_at, runtime_min, is_filler, is_recap, watched, watched_at
        FROM media_episodes
        WHERE entry_id = $1
        ORDER BY season_number ASC, episode_number ASC
        "#,
    )
    .bind(entry_id)
    .fetch_all(&state.pool);

    let (seasons_res, episodes_res) = tokio::join!(seasons_fut, episodes_fut);
    let seasons = seasons_res?;
    let episodes = episodes_res?;

    let fallback_runtime = entry.episode_runtime_min.unwrap_or(24) as i64;
    let (watched_episodes, remaining_episodes, remaining_minutes, next_unwatched_episode) =
        if !episodes.is_empty() {
            let watched = episodes.iter().filter(|e| e.watched).count() as i64;
            let remaining = (episodes.len() as i64).saturating_sub(watched);
            let rem_min: i64 = episodes
                .iter()
                .filter(|e| !e.watched)
                .map(|e| e.runtime_min.map(|m| m as i64).unwrap_or(fallback_runtime))
                .sum();
            let next_ep = episodes.iter().find(|e| !e.watched).cloned();
            (watched, remaining, rem_min, next_ep)
        } else {
            let total = entry.total_episodes.unwrap_or(0) as i64;
            let watched = entry.current_progress.max(0) as i64;
            let remaining = total.saturating_sub(watched);
            let rem_min = remaining.saturating_mul(fallback_runtime);
            (watched, remaining, rem_min, None)
        };

    Ok(Json(MediaEntryDetailDto {
        entry,
        seasons,
        episodes,
        watched_episodes,
        remaining_episodes,
        remaining_minutes,
        next_unwatched_episode,
    }))
}

pub async fn create_entry(
    State(state): State<AppState>,
    auth: AuthUser,
    Json(req): Json<CreateMediaEntryRequest>,
) -> AppResult<Json<MediaEntryDto>> {
    let id = req.id.unwrap_or_else(Uuid::now_v7);
    let progress_unit = req
        .progress_unit
        .unwrap_or_else(|| default_unit_for_kind(&req.kind).to_string());
    let spine_style = req.spine_style.unwrap_or_else(|| json!({}));

    let mut tx = state.pool.begin().await?;
    let sql = format!(
        r#"
        INSERT INTO media_entries (
            id, kind, provider, external_id, title, original_title, synopsis, release_status,
            release_year, external_rating, genres, authors, studio, publisher, isbn,
            user_status, total_seasons, total_episodes, total_chapters, total_volumes, total_pages,
            current_volume, current_page, progress_unit, episode_runtime_min,
            spine_style, spine_height_ratio, spine_thickness, volume_colors,
            notify_releases, next_release_at, next_release_label
        )
        VALUES (
            $1, $2, $3, $4, $5, $6, $7, $8,
            $9, $10, $11, $12, $13, $14, $15,
            $16, $17, $18, $19, $20, $21,
            $22, $23, $24, $25,
            $26, $27, $28, $29,
            $30, $31, $32
        )
        RETURNING {ENTRY_SELECT_COLS}
        "#
    );

    let entry = sqlx::query_as::<_, MediaEntryDto>(&sql)
        .bind(id)
        .bind(&req.kind)
        .bind(&req.provider)
        .bind(req.external_id.as_deref())
        .bind(req.title.trim())
        .bind(req.original_title.as_deref())
        .bind(&req.synopsis)
        .bind(&req.release_status)
        .bind(req.release_year)
        .bind(req.external_rating)
        .bind(&req.genres)
        .bind(&req.authors)
        .bind(req.studio.as_deref())
        .bind(req.publisher.as_deref())
        .bind(req.isbn.as_deref())
        .bind(&req.user_status)
        .bind(req.total_seasons)
        .bind(req.total_episodes)
        .bind(req.total_chapters)
        .bind(req.total_volumes)
        .bind(req.total_pages)
        .bind(req.current_volume.unwrap_or(1).max(1))
        .bind(req.current_page.unwrap_or(0).max(0))
        .bind(&progress_unit)
        .bind(req.episode_runtime_min)
        .bind(&spine_style)
        .bind(req.spine_height_ratio)
        .bind(&req.spine_thickness)
        .bind(&req.volume_colors)
        .bind(req.notify_releases.unwrap_or(false))
        .bind(req.next_release_at)
        .bind(req.next_release_label.as_deref())
        .fetch_one(&mut *tx)
        .await?;

    let enqueue_catalog =
        req.external_id.is_some() || req.cover_url.is_some() || req.backdrop_url.is_some();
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
            "backdrop_url": req.backdrop_url,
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
    let (upd_porder, next_porder) = match req.pinned_order {
        PatchField::Absent => (false, None),
        PatchField::Null => (true, None),
        PatchField::Value(v) => (true, Some(v)),
    };
    let (upd_sorder, next_sorder) = match req.shelf_order {
        PatchField::Absent => (false, None),
        PatchField::Null => (true, None),
        PatchField::Value(v) => (true, Some(v)),
    };
    let (upd_finished, next_finished) = match req.finished_at {
        PatchField::Absent => (false, None),
        PatchField::Null => (true, None),
        PatchField::Value(v) => (true, Some(v)),
    };
    let (upd_next_rel, next_rel_at) = match req.next_release_at {
        PatchField::Absent => (false, None),
        PatchField::Null => (true, None),
        PatchField::Value(v) => (true, Some(v)),
    };
    let (upd_next_lbl, next_rel_lbl) = match req.next_release_label {
        PatchField::Absent => (false, None),
        PatchField::Null => (true, None),
        PatchField::Value(v) => (true, Some(v)),
    };

    let mut tx = state.pool.begin().await?;
    let sql = format!(
        r#"
        UPDATE media_entries
        SET title = COALESCE($2, title),
            user_status = COALESCE($3, user_status),
            current_season = COALESCE($4, current_season),
            current_progress = COALESCE($5, current_progress),
            current_volume = COALESCE($6, current_volume),
            current_page = COALESCE($7, current_page),
            total_pages = COALESCE($8, total_pages),
            total_volumes = COALESCE($9, total_volumes),
            rating = COALESCE($10, rating),
            is_pinned = COALESCE($11, is_pinned),
            pinned_order = CASE WHEN $12::bool THEN $13 ELSE pinned_order END,
            notify_releases = COALESCE($14, notify_releases),
            spine_style = COALESCE($15, spine_style),
            shelf_order = CASE WHEN $16::bool THEN $17 ELSE shelf_order END,
            spine_height_ratio = COALESCE($18, spine_height_ratio),
            spine_thickness = COALESCE($19, spine_thickness),
            volume_colors = COALESCE($20, volume_colors),
            volume_bookmarks = CASE
                WHEN $21::jsonb IS NOT NULL THEN volume_bookmarks || $21::jsonb
                ELSE volume_bookmarks
            END,
            finished_at = CASE
                WHEN $22::bool THEN $23
                WHEN $3 = 'completed' AND finished_at IS NULL THEN CURRENT_DATE
                WHEN $3 IS NOT NULL AND $3 <> 'completed' THEN NULL
                ELSE finished_at
            END,
            next_release_at = CASE WHEN $24::bool THEN $25 ELSE next_release_at END,
            next_release_label = CASE WHEN $26::bool THEN $27 ELSE next_release_label END,
            last_opened_at = now(),
            version = version + 1,
            updated_at = now()
        WHERE id = $1 AND deleted_at IS NULL
        RETURNING {ENTRY_SELECT_COLS}
        "#
    );

    let entry = sqlx::query_as::<_, MediaEntryDto>(&sql)
        .bind(entry_id)
        .bind(req.title.as_deref().map(str::trim))
        .bind(req.user_status.as_deref())
        .bind(req.current_season)
        .bind(req.current_progress)
        .bind(req.current_volume)
        .bind(req.current_page)
        .bind(req.total_pages)
        .bind(req.total_volumes)
        .bind(req.rating)
        .bind(req.is_pinned)
        .bind(upd_porder)
        .bind(next_porder)
        .bind(req.notify_releases)
        .bind(&req.spine_style)
        .bind(upd_sorder)
        .bind(next_sorder)
        .bind(req.spine_height_ratio)
        .bind(&req.spine_thickness)
        .bind(&req.volume_colors)
        .bind(&req.volume_bookmarks)
        .bind(upd_finished)
        .bind(next_finished)
        .bind(upd_next_rel)
        .bind(next_rel_at)
        .bind(upd_next_lbl)
        .bind(next_rel_lbl)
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

pub async fn delete_entry(
    State(state): State<AppState>,
    auth: AuthUser,
    Path(entry_id): Path<Uuid>,
) -> AppResult<Json<Value>> {
    let mut tx = state.pool.begin().await?;
    let affected = sqlx::query(
        "UPDATE media_entries SET deleted_at = now(), version = version + 1, updated_at = now() WHERE id = $1 AND deleted_at IS NULL",
    )
    .bind(entry_id)
    .execute(&mut *tx)
    .await?
    .rows_affected();

    if affected == 0 {
        return Err(AppError::NotFound("Obra não encontrada".to_string()));
    }

    let seq = append_sync_event(
        &mut tx,
        "media_entry",
        entry_id,
        "delete",
        SERVER_OP_SCHEMA_VERSION,
        json!({ "id": entry_id, "deleted": true }),
        Some(auth.device_id),
    )
    .await?;

    tx.commit().await?;
    Ok(Json(json!({ "deleted_id": entry_id, "sync_seq": seq })))
}

pub async fn list_episodes(
    State(state): State<AppState>,
    _auth: AuthUser,
    Path(entry_id): Path<Uuid>,
) -> AppResult<Json<Vec<MediaEpisodeDto>>> {
    let eps = sqlx::query_as::<_, MediaEpisodeDto>(
        r#"
        SELECT id, entry_id, season_number, episode_number, title, synopsis,
               aired_at, runtime_min, is_filler, is_recap, watched, watched_at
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

/// Marca/desmarca um episódio específico e sincroniza `current_season`/`current_progress` da obra.
pub async fn patch_episode(
    State(state): State<AppState>,
    auth: AuthUser,
    Path((entry_id, episode_id)): Path<(Uuid, Uuid)>,
    Json(req): Json<PatchEpisodeRequest>,
) -> AppResult<Json<MediaEpisodeDto>> {
    let mut tx = state.pool.begin().await?;

    let ep = sqlx::query_as::<_, MediaEpisodeDto>(
        r#"
        UPDATE media_episodes
        SET watched = $3,
            watched_at = CASE WHEN $3 THEN now() ELSE NULL END,
            version = version + 1
        WHERE id = $1 AND entry_id = $2
        RETURNING id, entry_id, season_number, episode_number, title, synopsis,
                  aired_at, runtime_min, is_filler, is_recap, watched, watched_at
        "#,
    )
    .bind(episode_id)
    .bind(entry_id)
    .bind(req.watched)
    .fetch_optional(&mut *tx)
    .await?
    .ok_or_else(|| AppError::NotFound("Episódio não encontrado".to_string()))?;

    // Recalcula progresso da obra a partir dos episódios assistidos
    let progress_row: (i64, Option<i32>, Option<i32>) = sqlx::query_as(
        r#"
        SELECT
            COUNT(*) FILTER (WHERE watched = TRUE)::bigint,
            MAX(season_number) FILTER (WHERE watched = TRUE),
            MAX(episode_number) FILTER (WHERE watched = TRUE AND season_number = (
                SELECT MAX(season_number) FROM media_episodes WHERE entry_id = $1 AND watched = TRUE
            ))
        FROM media_episodes
        WHERE entry_id = $1
        "#,
    )
    .bind(entry_id)
    .fetch_one(&mut *tx)
    .await?;

    let new_season = progress_row.1.unwrap_or(1);
    let new_progress = progress_row.2.unwrap_or(progress_row.0 as i32);

    sqlx::query(
        r#"
        UPDATE media_entries
        SET current_season = $2,
            current_progress = $3,
            user_status = CASE
                WHEN user_status = 'plan_to_watch' AND $3 > 0 THEN 'watching'
                ELSE user_status
            END,
            last_opened_at = now(),
            version = version + 1,
            updated_at = now()
        WHERE id = $1
        "#,
    )
    .bind(entry_id)
    .bind(new_season)
    .bind(new_progress)
    .execute(&mut *tx)
    .await?;

    append_sync_event(
        &mut tx,
        "media_episode",
        ep.id,
        "upsert",
        SERVER_OP_SCHEMA_VERSION,
        serde_json::to_value(&ep).unwrap_or_else(|_| json!({})),
        Some(auth.device_id),
    )
    .await?;

    tx.commit().await?;
    Ok(Json(ep))
}

/// Ação de 1 clique: `✓ Vi o ep. 11` (Assistir), `+ página / + volume` ou `✓ Terminei` (Estante).
pub async fn advance_progress(
    State(state): State<AppState>,
    auth: AuthUser,
    Path(entry_id): Path<Uuid>,
    body: Option<Json<AdvanceProgressRequest>>,
) -> AppResult<Json<Value>> {
    let req = body.map(|b| b.0).unwrap_or_default();
    let mut tx = state.pool.begin().await?;

    let entry_sql = format!(
        "SELECT {ENTRY_SELECT_COLS} FROM media_entries WHERE id = $1 AND deleted_at IS NULL FOR UPDATE"
    );
    let entry = sqlx::query_as::<_, MediaEntryDto>(&entry_sql)
        .bind(entry_id)
        .fetch_optional(&mut *tx)
        .await?
        .ok_or_else(|| AppError::NotFound("Obra não encontrada".to_string()))?;

    let mut marked_episode: Option<MediaEpisodeDto> = None;

    let updated = if req.mark_completed {
        sqlx::query(
            "UPDATE media_episodes SET watched = TRUE, watched_at = COALESCE(watched_at, now()), version = version + 1 WHERE entry_id = $1 AND watched = FALSE",
        )
        .bind(entry_id)
        .execute(&mut *tx)
        .await?;

        let sql = format!(
            r#"
            UPDATE media_entries
            SET user_status = 'completed',
                finished_at = COALESCE(finished_at, CURRENT_DATE),
                current_progress = COALESCE(total_episodes, total_chapters, episode_runtime_min, current_progress),
                current_page = COALESCE(total_pages, current_page),
                current_volume = COALESCE(total_volumes, current_volume),
                last_opened_at = now(),
                version = version + 1,
                updated_at = now()
            WHERE id = $1
            RETURNING {ENTRY_SELECT_COLS}
            "#
        );
        sqlx::query_as::<_, MediaEntryDto>(&sql)
            .bind(entry_id)
            .fetch_one(&mut *tx)
            .await?
    } else if entry.kind == "movie" {
        let next_min = (entry.current_progress + req.delta_minutes.unwrap_or(10)).max(0);
        let done = entry
            .episode_runtime_min
            .is_some_and(|dur| dur > 0 && next_min >= dur);
        let next_status = if done {
            "completed"
        } else if entry.user_status == "plan_to_watch" {
            "watching"
        } else {
            entry.user_status.as_str()
        };
        let sql = format!(
            r#"
            UPDATE media_entries
            SET current_progress = $2,
                user_status = $3,
                finished_at = CASE WHEN $3 = 'completed' THEN COALESCE(finished_at, CURRENT_DATE) ELSE NULL END,
                last_opened_at = now(),
                version = version + 1,
                updated_at = now()
            WHERE id = $1
            RETURNING {ENTRY_SELECT_COLS}
            "#
        );
        sqlx::query_as::<_, MediaEntryDto>(&sql)
            .bind(entry_id)
            .bind(next_min)
            .bind(next_status)
            .fetch_one(&mut *tx)
            .await?
    } else if matches!(entry.kind.as_str(), "book" | "manga") {
        let mut bookmarks = entry.volume_bookmarks.clone();
        let vol_delta = req.delta_volumes.unwrap_or(0);
        let (next_vol, next_page) = if vol_delta != 0 {
            // Salva página atual do volume antes de trocar (paridade `o.lembra`)
            if let Some(m) = bookmarks.as_object_mut() {
                m.insert(entry.current_volume.to_string(), json!(entry.current_page));
            }
            let nv = (entry.current_volume + vol_delta).max(1);
            let saved_p = bookmarks
                .get(nv.to_string())
                .and_then(Value::as_i64)
                .unwrap_or(0) as i32;
            (nv, saved_p)
        } else {
            let np = (entry.current_page + req.delta_pages.unwrap_or(1)).max(0);
            if entry.total_pages.is_some_and(|tp| tp > 0 && np >= tp)
                && entry.total_volumes.is_some_and(|tv| entry.current_volume < tv)
            {
                (entry.current_volume + 1, 0)
            } else {
                (entry.current_volume, np)
            }
        };
        let completed_by_page = entry.total_pages.is_some_and(|tp| tp > 0 && next_page >= tp)
            && entry.total_volumes.is_none_or(|tv| next_vol >= tv);
        let next_status = if completed_by_page {
            "completed"
        } else if entry.user_status == "plan_to_watch" {
            "watching"
        } else {
            entry.user_status.as_str()
        };

        let sql = format!(
            r#"
            UPDATE media_entries
            SET current_page = $2,
                current_volume = $3,
                current_progress = CASE WHEN progress_unit = 'pag' THEN $2 ELSE current_progress END,
                user_status = $4,
                volume_bookmarks = $5,
                finished_at = CASE WHEN $4 = 'completed' THEN COALESCE(finished_at, CURRENT_DATE) ELSE NULL END,
                last_opened_at = now(),
                version = version + 1,
                updated_at = now()
            WHERE id = $1
            RETURNING {ENTRY_SELECT_COLS}
            "#
        );
        sqlx::query_as::<_, MediaEntryDto>(&sql)
            .bind(entry_id)
            .bind(next_page)
            .bind(next_vol)
            .bind(next_status)
            .bind(&bookmarks)
            .fetch_one(&mut *tx)
            .await?
    } else {
        // Anime / Série / Filme: marca o próximo episódio ainda não assistido (se houver tabela)
        let next_ep = sqlx::query_as::<_, MediaEpisodeDto>(
            r#"
            SELECT id, entry_id, season_number, episode_number, title, synopsis,
                   aired_at, runtime_min, is_filler, is_recap, watched, watched_at
            FROM media_episodes
            WHERE entry_id = $1 AND watched = FALSE
            ORDER BY season_number ASC, episode_number ASC
            LIMIT 1
            "#,
        )
        .bind(entry_id)
        .fetch_optional(&mut *tx)
        .await?;

        let (next_season, next_progress, all_done) = if let Some(ep) = next_ep {
            let marked = sqlx::query_as::<_, MediaEpisodeDto>(
                r#"
                UPDATE media_episodes
                SET watched = TRUE, watched_at = now(), version = version + 1
                WHERE id = $1
                RETURNING id, entry_id, season_number, episode_number, title, synopsis,
                          aired_at, runtime_min, is_filler, is_recap, watched, watched_at
                "#,
            )
            .bind(ep.id)
            .fetch_one(&mut *tx)
            .await?;

            append_sync_event(
                &mut tx,
                "media_episode",
                marked.id,
                "upsert",
                SERVER_OP_SCHEMA_VERSION,
                serde_json::to_value(&marked).unwrap_or_else(|_| json!({})),
                Some(auth.device_id),
            )
            .await?;

            let remaining: i64 = sqlx::query_scalar(
                "SELECT COUNT(*) FROM media_episodes WHERE entry_id = $1 AND watched = FALSE",
            )
            .bind(entry_id)
            .fetch_one(&mut *tx)
            .await?;

            let s = marked.season_number;
            let p = marked.episode_number;
            marked_episode = Some(marked);
            (s, p, remaining == 0 && !is_airing_status(&entry.release_status))
        } else {
            let next_p = entry.current_progress + 1;
            let done = entry
                .total_episodes
                .is_some_and(|te| te > 0 && next_p >= te && !is_airing_status(&entry.release_status));
            (entry.current_season, next_p, done)
        };

        let next_status = if all_done {
            "completed"
        } else if entry.user_status == "plan_to_watch" {
            "watching"
        } else {
            entry.user_status.as_str()
        };

        let sql = format!(
            r#"
            UPDATE media_entries
            SET current_season = $2,
                current_progress = $3,
                user_status = $4,
                last_opened_at = now(),
                version = version + 1,
                updated_at = now()
            WHERE id = $1
            RETURNING {ENTRY_SELECT_COLS}
            "#
        );
        sqlx::query_as::<_, MediaEntryDto>(&sql)
            .bind(entry_id)
            .bind(next_season)
            .bind(next_progress)
            .bind(next_status)
            .fetch_one(&mut *tx)
            .await?
    };

    append_sync_event(
        &mut tx,
        "media_entry",
        updated.id,
        "upsert",
        SERVER_OP_SCHEMA_VERSION,
        serde_json::to_value(&updated).unwrap_or_else(|_| json!({})),
        Some(auth.device_id),
    )
    .await?;

    tx.commit().await?;
    Ok(Json(json!({
        "entry": updated,
        "marked_episode": marked_episode,
    })))
}

fn is_airing_status(status: &str) -> bool {
    let lower = status.to_ascii_lowercase();
    lower.contains("airing")
        || lower.contains("returning")
        || lower.contains("production")
        || lower.contains("upcoming")
        || lower.contains("not yet")
}

/// Timeline "Em breve" da aba Assistir: próximos episódios agendados + estreias futuras.
pub async fn list_upcoming(
    State(state): State<AppState>,
    _auth: AuthUser,
) -> AppResult<Json<Vec<UpcomingItemDto>>> {
    #[derive(Debug, FromRow)]
    struct UpcomingEpRow {
        entry_id: Uuid,
        kind: String,
        title: String,
        aired_at: NaiveDate,
        season_number: i32,
        episode_number: i32,
        total_episodes: Option<i32>,
        season_ep_count: Option<i32>,
        notify_releases: bool,
        watch_providers: Value,
        cover_rel_path: Option<String>,
        cover_thumbhash: Option<String>,
    }

    #[derive(Debug, FromRow)]
    struct UpcomingEntryRow {
        entry_id: Uuid,
        kind: String,
        title: String,
        next_release_at: DateTime<Utc>,
        next_release_label: Option<String>,
        notify_releases: bool,
        watch_providers: Value,
        cover_rel_path: Option<String>,
        cover_thumbhash: Option<String>,
    }

    let today = Utc::now().date_naive();

    let ep_rows = sqlx::query_as::<_, UpcomingEpRow>(
        r#"
        SELECT DISTINCT ON (m.id)
            m.id AS entry_id,
            m.kind,
            m.title,
            e.aired_at,
            e.season_number,
            e.episode_number,
            m.total_episodes,
            s.episode_count AS season_ep_count,
            m.notify_releases,
            m.watch_providers,
            m.cover_rel_path,
            m.cover_thumbhash
        FROM media_entries m
        JOIN media_episodes e ON e.entry_id = m.id
        LEFT JOIN media_seasons s
          ON s.entry_id = m.id AND s.season_number = e.season_number
        WHERE m.deleted_at IS NULL
          AND m.user_status IN ('watching', 'plan_to_watch', 'on_hold')
          AND e.aired_at >= CURRENT_DATE
          AND e.watched = FALSE
        ORDER BY m.id, e.aired_at ASC, e.season_number ASC, e.episode_number ASC
        "#,
    )
    .fetch_all(&state.pool)
    .await?;

    let entry_rows = sqlx::query_as::<_, UpcomingEntryRow>(
        r#"
        SELECT
            id AS entry_id, kind, title, next_release_at, next_release_label,
            notify_releases, watch_providers, cover_rel_path, cover_thumbhash
        FROM media_entries
        WHERE deleted_at IS NULL
          AND user_status IN ('watching', 'plan_to_watch', 'on_hold')
          AND next_release_at IS NOT NULL
          AND next_release_at::date >= CURRENT_DATE
        ORDER BY next_release_at ASC
        LIMIT 30
        "#,
    )
    .fetch_all(&state.pool)
    .await?;

    let mut seen_entries = HashSet::<Uuid>::new();
    let mut items = Vec::with_capacity(ep_rows.len() + entry_rows.len());

    for r in ep_rows {
        seen_entries.insert(r.entry_id);
        let is_finale = r
            .season_ep_count
            .or(r.total_episodes)
            .is_some_and(|tot| tot > 0 && r.episode_number >= tot);
        let label = if is_finale {
            format!("Episódio {}, final da temporada", r.episode_number)
        } else {
            format!("Episódio {}", r.episode_number)
        };
        let days_until = (r.aired_at - today).num_days().max(0);

        items.push(UpcomingItemDto {
            entry_id: r.entry_id,
            kind: r.kind,
            title: r.title,
            release_date: r.aired_at,
            days_until,
            label,
            episode_number: Some(r.episode_number),
            season_number: Some(r.season_number),
            is_season_finale: is_finale,
            notify_releases: r.notify_releases,
            watch_providers: r.watch_providers,
            cover_rel_path: r.cover_rel_path,
            cover_thumbhash: r.cover_thumbhash,
        });
    }

    for r in entry_rows {
        if !seen_entries.insert(r.entry_id) {
            continue;
        }
        let release_date = r.next_release_at.date_naive();
        let days_until = (release_date - today).num_days().max(0);
        items.push(UpcomingItemDto {
            entry_id: r.entry_id,
            kind: r.kind,
            title: r.title,
            release_date,
            days_until,
            label: r
                .next_release_label
                .unwrap_or_else(|| "Estreia em breve".to_string()),
            episode_number: None,
            season_number: None,
            is_season_finale: false,
            notify_releases: r.notify_releases,
            watch_providers: r.watch_providers,
            cover_rel_path: r.cover_rel_path,
            cover_thumbhash: r.cover_thumbhash,
        });
    }

    items.sort_by_key(|i| i.release_date);
    items.truncate(30);
    Ok(Json(items))
}

/// Seção "Para você": agrega recomendações cacheadas das obras ativas/bem avaliadas,
/// removendo itens que já estão na biblioteca ou foram dispensados com `X`.
pub async fn list_recommendations(
    State(state): State<AppState>,
    _auth: AuthUser,
) -> AppResult<Json<Vec<RecommendationDto>>> {
    #[derive(Debug, FromRow)]
    struct SourceRow {
        id: Uuid,
        title: String,
        user_status: String,
        studio: Option<String>,
        similar_items: Value,
    }

    let sources = sqlx::query_as::<_, SourceRow>(
        r#"
        SELECT id, title, user_status, studio, similar_items
        FROM media_entries
        WHERE deleted_at IS NULL
          AND jsonb_array_length(similar_items) > 0
          AND (user_status = 'watching' OR COALESCE(rating, 0) >= 4.0)
        ORDER BY (user_status = 'watching') DESC, updated_at DESC
        LIMIT 20
        "#,
    )
    .fetch_all(&state.pool)
    .await?;

    let owned_keys: Vec<(String, String, String)> = sqlx::query_as(
        "SELECT provider, kind, external_id FROM media_entries WHERE deleted_at IS NULL AND external_id IS NOT NULL",
    )
    .fetch_all(&state.pool)
    .await?;

    let dismissed_keys: Vec<(String, String, String)> =
        sqlx::query_as("SELECT provider, kind, external_id FROM dismissed_recommendations")
            .fetch_all(&state.pool)
            .await?;

    let mut excluded: HashSet<(String, String, String)> =
        owned_keys.into_iter().chain(dismissed_keys).collect();

    let mut out = Vec::new();
    for src in sources {
        let Some(arr) = src.similar_items.as_array() else {
            continue;
        };
        for item in arr {
            let Some(provider) = item.get("provider").and_then(Value::as_str) else {
                continue;
            };
            let Some(kind) = item.get("kind").and_then(Value::as_str) else {
                continue;
            };
            let Some(ext_id) = item.get("external_id").and_then(Value::as_str) else {
                continue;
            };
            let key = (provider.to_string(), kind.to_string(), ext_id.to_string());
            if !excluded.insert(key) {
                continue;
            }
            let title = item
                .get("title")
                .and_then(Value::as_str)
                .unwrap_or("Sem título")
                .to_string();
            let reason = if let Some(custom_reason) = item.get("reason").and_then(Value::as_str) {
                custom_reason.to_string()
            } else if src.user_status == "watching" {
                format!("Porque você está vendo {}", src.title)
            } else if src.studio.is_some() {
                format!("Do mesmo universo de {}", src.title)
            } else {
                format!("Parecido com {}", src.title)
            };

            let genres = item
                .get("genres")
                .and_then(Value::as_array)
                .map(|g| {
                    g.iter()
                        .filter_map(|v| v.as_str().map(ToOwned::to_owned))
                        .collect()
                })
                .unwrap_or_default();

            out.push(RecommendationDto {
                provider: provider.to_string(),
                external_id: ext_id.to_string(),
                kind: kind.to_string(),
                title,
                release_year: item
                    .get("release_year")
                    .and_then(Value::as_i64)
                    .map(|v| v as i32),
                external_rating: item
                    .get("external_rating")
                    .and_then(Value::as_f64)
                    .map(|v| v as f32),
                genres,
                total_episodes: item
                    .get("total_episodes")
                    .and_then(Value::as_i64)
                    .map(|v| v as i32),
                cover_url: item
                    .get("cover_url")
                    .and_then(Value::as_str)
                    .map(ToOwned::to_owned),
                backdrop_url: item
                    .get("backdrop_url")
                    .and_then(Value::as_str)
                    .map(ToOwned::to_owned),
                watch_provider: item
                    .get("watch_provider")
                    .and_then(Value::as_str)
                    .map(ToOwned::to_owned),
                reason,
                source_entry_id: src.id,
                source_entry_title: src.title.clone(),
            });

            if out.len() >= 20 {
                break;
            }
        }
        if out.len() >= 20 {
            break;
        }
    }

    Ok(Json(out))
}

/// Botão `X` na recomendação "Para você": dispensa e sincroniza entre dispositivos.
pub async fn dismiss_recommendation(
    State(state): State<AppState>,
    auth: AuthUser,
    Json(req): Json<DismissRecommendationRequest>,
) -> AppResult<Json<Value>> {
    let id = Uuid::now_v7();
    let mut tx = state.pool.begin().await?;

    let saved_id: Uuid = sqlx::query_scalar(
        r#"
        INSERT INTO dismissed_recommendations (id, provider, kind, external_id)
        VALUES ($1, $2, $3, $4)
        ON CONFLICT (provider, kind, external_id) DO UPDATE SET
            dismissed_at = now()
        RETURNING id
        "#,
    )
    .bind(id)
    .bind(req.provider.trim())
    .bind(req.kind.trim())
    .bind(req.external_id.trim())
    .fetch_one(&mut *tx)
    .await?;

    append_sync_event(
        &mut tx,
        "dismissed_recommendation",
        saved_id,
        "upsert",
        SERVER_OP_SCHEMA_VERSION,
        json!({
            "id": saved_id,
            "provider": req.provider.trim(),
            "kind": req.kind.trim(),
            "external_id": req.external_id.trim(),
        }),
        Some(auth.device_id),
    )
    .await?;

    tx.commit().await?;
    Ok(Json(json!({ "id": saved_id, "dismissed": true })))
}

/// Enfeites da Estante (relógio, gatinho, plantinha — sincronizados via `sync_events`).
pub async fn list_shelf_decorations(
    State(state): State<AppState>,
    _auth: AuthUser,
) -> AppResult<Json<Vec<ShelfDecorationDto>>> {
    let rows = sqlx::query_as::<_, ShelfDecorationDto>(
        r#"
        SELECT id, shelf_group, decoration_key, position_index, metadata, version, updated_at
        FROM shelf_decorations
        WHERE deleted_at IS NULL
        ORDER BY shelf_group ASC, position_index ASC
        "#,
    )
    .fetch_all(&state.pool)
    .await?;
    Ok(Json(rows))
}

pub async fn upsert_shelf_decoration(
    State(state): State<AppState>,
    auth: AuthUser,
    Json(req): Json<UpsertShelfDecorationRequest>,
) -> AppResult<Json<ShelfDecorationDto>> {
    let id = req.id.unwrap_or_else(Uuid::now_v7);
    let mut tx = state.pool.begin().await?;

    let deco = sqlx::query_as::<_, ShelfDecorationDto>(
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
        RETURNING id, shelf_group, decoration_key, position_index, metadata, version, updated_at
        "#,
    )
    .bind(id)
    .bind(req.shelf_group.trim())
    .bind(req.decoration_key.trim())
    .bind(req.position_index)
    .bind(&req.metadata)
    .fetch_one(&mut *tx)
    .await?;

    append_sync_event(
        &mut tx,
        "shelf_decoration",
        deco.id,
        "upsert",
        SERVER_OP_SCHEMA_VERSION,
        serde_json::to_value(&deco).unwrap_or_else(|_| json!({})),
        Some(auth.device_id),
    )
    .await?;

    tx.commit().await?;
    Ok(Json(deco))
}

pub async fn delete_shelf_decoration(
    State(state): State<AppState>,
    auth: AuthUser,
    Path(deco_id): Path<Uuid>,
) -> AppResult<Json<Value>> {
    let mut tx = state.pool.begin().await?;
    let affected = sqlx::query(
        "UPDATE shelf_decorations SET deleted_at = now(), version = version + 1, updated_at = now() WHERE id = $1 AND deleted_at IS NULL",
    )
    .bind(deco_id)
    .execute(&mut *tx)
    .await?
    .rows_affected();

    if affected == 0 {
        return Err(AppError::NotFound("Enfeite não encontrado".to_string()));
    }

    let seq = append_sync_event(
        &mut tx,
        "shelf_decoration",
        deco_id,
        "delete",
        SERVER_OP_SCHEMA_VERSION,
        json!({ "id": deco_id, "deleted": true }),
        Some(auth.device_id),
    )
    .await?;

    tx.commit().await?;
    Ok(Json(json!({ "deleted_id": deco_id, "sync_seq": seq })))
}

/// Reordenação manual de obras na estante (`L.ordena(ids)`) em 1 única transação.
pub async fn reorder_entries(
    State(state): State<AppState>,
    auth: AuthUser,
    Json(req): Json<ReorderEntriesRequest>,
) -> AppResult<Json<Value>> {
    if req.ids.is_empty() || req.ids.len() > 500 {
        return Err(AppError::BadRequest(
            "Envie entre 1 e 500 IDs para reordenação".to_string(),
        ));
    }

    let mut tx = state.pool.begin().await?;
    for (idx, eid) in req.ids.iter().enumerate() {
        sqlx::query(
            "UPDATE media_entries SET shelf_order = $2, version = version + 1, updated_at = now() WHERE id = $1 AND deleted_at IS NULL",
        )
        .bind(*eid)
        .bind(idx as i32)
        .execute(&mut *tx)
        .await?;
    }

    let seq = append_sync_event(
        &mut tx,
        "media_entry",
        req.ids[0],
        "reorder",
        SERVER_OP_SCHEMA_VERSION,
        json!({ "ordered_ids": req.ids }),
        Some(auth.device_id),
    )
    .await?;

    tx.commit().await?;
    Ok(Json(json!({ "reordered": req.ids.len(), "sync_seq": seq })))
}

/// Toggle do sino de aviso de lançamento (`L.avisos.add/delete`):
/// ao ligar, a obra (mesmo com status `suggestion`) passa a aparecer no Calendário -> Entretenimento!
pub async fn toggle_notify_releases(
    State(state): State<AppState>,
    auth: AuthUser,
    Path(entry_id): Path<Uuid>,
    body: Option<Json<ToggleNotifyRequest>>,
) -> AppResult<Json<Value>> {
    let explicit = body.and_then(|b| b.0.notify_releases);
    let mut tx = state.pool.begin().await?;

    let row: Option<(bool, i64)> = sqlx::query_as(
        r#"
        UPDATE media_entries
        SET notify_releases = COALESCE($2, NOT notify_releases),
            version = version + 1,
            updated_at = now()
        WHERE id = $1 AND deleted_at IS NULL
        RETURNING notify_releases, version
        "#,
    )
    .bind(entry_id)
    .bind(explicit)
    .fetch_optional(&mut *tx)
    .await?;

    let Some((notify, ver)) = row else {
        return Err(AppError::NotFound("Obra não encontrada".to_string()));
    };

    append_sync_event(
        &mut tx,
        "media_entry",
        entry_id,
        "upsert",
        SERVER_OP_SCHEMA_VERSION,
        json!({ "id": entry_id, "notify_releases": notify, "version": ver }),
        Some(auth.device_id),
    )
    .await?;

    tx.commit().await?;
    Ok(Json(json!({
        "entry_id": entry_id,
        "notify_releases": notify,
        "version": ver,
    })))
}

/// Modal "Calendário de Lançamentos" dentro do Entretenimento:
/// separa `my_releases` (obras seguidas/com sino ligado) e `also_releasing` (sugestões futuras sem sino).
pub async fn get_entertainment_calendar(
    State(state): State<AppState>,
    _auth: AuthUser,
    Query(q): Query<EntertainmentCalendarQuery>,
) -> AppResult<Json<Value>> {
    let today = Utc::now().date_naive();
    let (year, month) = if let Some(ref m) = q.month {
        let parts: Vec<&str> = m.split('-').collect();
        if parts.len() == 2 {
            (
                parts[0].parse::<i32>().unwrap_or(2026),
                parts[1].parse::<u32>().unwrap_or(1).clamp(1, 12),
            )
        } else {
            (chrono::Datelike::year(&today), chrono::Datelike::month(&today))
        }
    } else {
        (chrono::Datelike::year(&today), chrono::Datelike::month(&today))
    };

    let start = NaiveDate::from_ymd_opt(year, month, 1)
        .ok_or_else(|| AppError::BadRequest("Mês inválido".to_string()))?;
    let next_m = if month == 12 {
        NaiveDate::from_ymd_opt(year + 1, 1, 1).expect("valid date")
    } else {
        NaiveDate::from_ymd_opt(year, month + 1, 1).expect("valid date")
    };

    let start_dt = start.and_hms_opt(0, 0, 0).expect("hms").and_utc();
    let end_dt = next_m.and_hms_opt(0, 0, 0).expect("hms").and_utc();

    #[derive(Debug, FromRow, Serialize)]
    struct CalEntry {
        id: Uuid,
        kind: String,
        title: String,
        user_status: String,
        notify_releases: bool,
        next_release_at: DateTime<Utc>,
        next_release_label: Option<String>,
        watch_providers: Value,
        cover_rel_path: Option<String>,
        cover_thumbhash: Option<String>,
    }

    let rows = sqlx::query_as::<_, CalEntry>(
        r#"
        SELECT id, kind, title, user_status, notify_releases,
               next_release_at, next_release_label, watch_providers,
               cover_rel_path, cover_thumbhash
        FROM media_entries
        WHERE deleted_at IS NULL
          AND user_status <> 'dropped'
          AND next_release_at >= $1
          AND next_release_at < $2
        ORDER BY next_release_at ASC, title ASC
        "#,
    )
    .bind(start_dt)
    .bind(end_dt)
    .fetch_all(&state.pool)
    .await?;

    let mut my_releases = Vec::new();
    let mut also_releasing = Vec::new();
    for r in rows {
        if r.user_status != "suggestion" || r.notify_releases {
            my_releases.push(r);
        } else {
            also_releasing.push(r);
        }
    }

    Ok(Json(json!({
        "month": format!("{year:04}-{month:02}"),
        "my_releases": my_releases,
        "also_releasing": also_releasing,
    })))
}
