use std::net::IpAddr;
use std::time::Duration;

use base64::engine::general_purpose::STANDARD as BASE64;
use base64::Engine;
use chrono::{DateTime, NaiveDate, Utc};
use cloud_core::SERVER_OP_SCHEMA_VERSION;
use image::imageops::FilterType;
use image::DynamicImage;
use serde::{Deserialize, Serialize};
use serde_json::{json, Value};
use sqlx::FromRow;
use uuid::Uuid;

use crate::state::AppState;
use crate::sync_log::append_sync_event;
use crate::worker::media::{
    compute_thumbhash_base64, save_lossy_webp_via_tmpfs, TempDirGuard,
};

const MAX_CATALOG_IMAGE_BYTES: usize = 6 * 1024 * 1024; // 6 MiB

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SpineReferenceCandidate {
    pub title: String,
    pub image_url: String,
    pub thumbnail_url: Option<String>,
    pub source: Option<String>,
}

/// Extrai paleta inteligente da borda esquerda da capa (onde a capa física dobra para a lombada)
/// + cor de destaque e cor de texto com contraste WCAG para a Camada 1 procedural.
pub fn extract_spine_palette(img: &DynamicImage) -> Value {
    let rgb = img.resize_exact(32, 48, FilterType::Triangle).to_rgb8();
    // Faixa esquerda (x = 0..4, ~12% da largura) representa a cor contínua da dobra da lombada
    let (mut r_sum, mut g_sum, mut b_sum, mut count) = (0u64, 0u64, 0u64, 0u64);
    for y in 4..44 {
        for x in 0..4 {
            let px = rgb.get_pixel(x, y);
            r_sum += px[0] as u64;
            g_sum += px[1] as u64;
            b_sum += px[2] as u64;
            count += 1;
        }
    }
    let bg_r = r_sum.checked_div(count).unwrap_or(59) as u8;
    let bg_g = g_sum.checked_div(count).unwrap_or(66) as u8;
    let bg_b = b_sum.checked_div(count).unwrap_or(82) as u8;

    // Cor de destaque mais saturada do miolo da capa
    let mut best_sat: i32 = -1;
    let mut acc = (bg_r, bg_g, bg_b);
    for y in 6..42 {
        for x in 6..26 {
            let px = rgb.get_pixel(x, y);
            let max_c = px[0].max(px[1]).max(px[2]) as i32;
            let min_c = px[0].min(px[1]).min(px[2]) as i32;
            let sat = max_c - min_c;
            if sat > best_sat && max_c > 55 && min_c < 220 {
                best_sat = sat;
                acc = (px[0], px[1], px[2]);
            }
        }
    }

    // Luminância relativa para contraste de texto na lombada
    let lum = 0.2126 * (bg_r as f64) + 0.7152 * (bg_g as f64) + 0.0722 * (bg_b as f64);
    let text_color = if lum > 145.0 { "#1A1A1E" } else { "#F8F8FA" };

    json!({
        "color": format!("#{bg_r:02X}{bg_g:02X}{bg_b:02X}"),
        "accent_color": format!("#{:02X}{:02X}{:02X}", acc.0, acc.1, acc.2),
        "text_color": text_color,
    })
}

fn is_allowed_catalog_image_url(url: &str) -> bool {
    let lower = url.to_ascii_lowercase();
    lower.starts_with("https://cdn.myanimelist.net/")
        || lower.starts_with("https://image.tmdb.org/")
        || lower.starts_with("https://s4.anilist.co/")
        || lower.starts_with("https://covers.openlibrary.org/")
        || lower.starts_with("https://books.google.com/")
        || lower.starts_with("https://books.googleusercontent.com/")
        || lower.starts_with("https://uploads.mangadex.org/")
        || lower.starts_with("https://img.youtube.com/")
        || lower.starts_with("https://m.media-amazon.com/")
}

/// Validação anti-SSRF para baixar fotos de referência de lombada encontradas na web.
pub fn is_safe_public_https_url(raw: &str) -> bool {
    let Ok(parsed) = reqwest::Url::parse(raw) else {
        return false;
    };
    if parsed.scheme() != "https" || !parsed.username().is_empty() || parsed.password().is_some() {
        return false;
    }
    let Some(host) = parsed.host_str() else {
        return false;
    };
    let lower = host.to_ascii_lowercase();
    if lower == "localhost" || lower.ends_with(".local") || lower.ends_with(".internal") || lower.ends_with(".ts.net") {
        return false;
    }
    if let Ok(ip) = lower.parse::<IpAddr>() {
        return match ip {
            IpAddr::V4(v4) => {
                let o = v4.octets();
                let is_cgnat = o[0] == 100 && (64..=127).contains(&o[1]);
                !v4.is_private()
                    && !v4.is_loopback()
                    && !v4.is_link_local()
                    && !v4.is_unspecified()
                    && !v4.is_multicast()
                    && !is_cgnat
            }
            IpAddr::V6(v6) => !v6.is_loopback() && !v6.is_unspecified() && !v6.is_multicast(),
        };
    }
    lower.contains('.')
}

async fn download_and_save_catalog_image(
    state: &AppState,
    url: &str,
    rel_path: &str,
    max_w: u32,
    max_h: u32,
) -> Option<(String, Value)> {
    if !is_allowed_catalog_image_url(url) {
        return None;
    }
    let resp = state.http_client.get(url).send().await.ok()?;
    let within_limit = resp
        .content_length()
        .is_none_or(|len| len as usize <= MAX_CATALOG_IMAGE_BYTES);
    if !resp.status().is_success() || !within_limit {
        return None;
    }
    let bytes = resp.bytes().await.ok()?;
    if bytes.len() > MAX_CATALOG_IMAGE_BYTES {
        return None;
    }

    let dest = state.config.storage_root.join(rel_path);
    let raw = bytes.to_vec();
    tokio::task::spawn_blocking(move || -> Result<(String, Value), String> {
        let tmp = TempDirGuard::new("cover")?;
        if let Some(p) = dest.parent() {
            std::fs::create_dir_all(p).map_err(|e| e.to_string())?;
        }
        let img = image::load_from_memory(&raw).map_err(|e| e.to_string())?;
        let resized = img.resize(max_w, max_h, FilterType::Triangle);
        let th = compute_thumbhash_base64(&resized);
        let palette = extract_spine_palette(&resized);
        save_lossy_webp_via_tmpfs(&resized, &dest, &tmp.path, 80)?;
        Ok((th, palette))
    })
    .await
    .ok()
    .and_then(Result::ok)
}

fn name_initials(name: &str) -> String {
    name.split_whitespace()
        .filter_map(|part| part.chars().next())
        .take(2)
        .collect::<String>()
        .to_uppercase()
}

fn parse_jikan_duration_min(duration: &str) -> Option<i32> {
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

/// Orquestra enriquecimento completo de catálogo (MAL + AniList + MangaDex + TMDB + BrasilAPI + Open Library).
pub async fn handle_sync_catalog_details(state: &AppState, payload: &Value) -> Result<(), String> {
    let entry_id = payload
        .get("entry_id")
        .and_then(Value::as_str)
        .and_then(|s| Uuid::parse_str(s).ok())
        .ok_or_else(|| "entry_id ausente".to_string())?;

    let provider = payload
        .get("provider")
        .and_then(Value::as_str)
        .unwrap_or("manual");
    let kind = payload.get("kind").and_then(Value::as_str).unwrap_or("");
    let external_id = payload.get("external_id").and_then(Value::as_str);

    // Carrega título e ISBN atuais para enriquecimentos cruzados (MangaDex / BrasilAPI)
    let entry_meta: Option<(String, Option<String>, Option<String>)> = sqlx::query_as(
        "SELECT title, isbn, cover_rel_path FROM media_entries WHERE id = $1 AND deleted_at IS NULL",
    )
    .bind(entry_id)
    .fetch_optional(&state.pool)
    .await
    .map_err(|e| e.to_string())?;

    let Some((entry_title, entry_isbn, existing_cover)) = entry_meta else {
        return Ok(());
    };
    let mut has_cover = existing_cover.is_some();

    // 1. Baixa capa + calcula paleta da borda esquerda para lombada procedural (Camada 1)
    if let Some(cover_url) = payload.get("cover_url").and_then(Value::as_str) {
        let rel_path = format!("thumbnails/catalog/{entry_id}.webp");
        if let Some((thumbhash, palette)) =
            download_and_save_catalog_image(state, cover_url, &rel_path, 480, 720).await
        {
            has_cover = true;
            let _ = sqlx::query(
                r#"
                UPDATE media_entries
                SET cover_rel_path = $2,
                    cover_thumbhash = $3,
                    spine_style = CASE
                        WHEN spine_style = '{}'::jsonb THEN $4
                        ELSE $4 || spine_style
                    END,
                    version = version + 1,
                    updated_at = now()
                WHERE id = $1
                "#,
            )
            .bind(entry_id)
            .bind(&rel_path)
            .bind(&thumbhash)
            .bind(&palette)
            .execute(&state.pool)
            .await;
        }
    }

    // 2. Baixa backdrop widescreen caso já tenha vindo no payload
    let mut backdrop_downloaded = false;
    if let Some(backdrop_url) = payload.get("backdrop_url").and_then(Value::as_str) {
        let rel_path = format!("thumbnails/catalog/{entry_id}_backdrop.webp");
        if let Some((thumbhash, _)) =
            download_and_save_catalog_image(state, backdrop_url, &rel_path, 1280, 720).await
        {
            backdrop_downloaded = true;
            let _ = sqlx::query(
                "UPDATE media_entries SET backdrop_rel_path = $2, backdrop_thumbhash = $3, version = version + 1, updated_at = now() WHERE id = $1",
            )
            .bind(entry_id)
            .bind(&rel_path)
            .bind(&thumbhash)
            .execute(&state.pool)
            .await;
        }
    }

    // 3. Animes & Mangás: AniList GraphQL (bannerImage + nextAiringEpisode + color + cast + recs em 1 call!)
    //    + MyAnimeList via Jikan v4 (episódios + fillers + streaming) + MangaDex (capas por volume!)
    if matches!(provider, "mal" | "anilist") && matches!(kind, "anime" | "manga") {
        if let Some(ext_id) = external_id {
            if let Ok(numeric_id) = ext_id.parse::<i64>() {
                sync_anilist_details(
                    state,
                    entry_id,
                    kind,
                    provider,
                    numeric_id,
                    &mut backdrop_downloaded,
                )
                .await;
            }
            if provider == "mal" {
                sync_jikan_rich_details(state, entry_id, kind, ext_id, &mut backdrop_downloaded)
                    .await?;
                if kind == "manga" {
                    sync_mangadex_volume_covers(state, entry_id, &entry_title, ext_id).await;
                }
            }
        }
    }

    // 4. Filmes & Séries (TMDB v3): 1 chamada com credits, watch/providers (BR), recommendations e release_dates (BR digital!)
    if provider == "tmdb" && matches!(kind, "series" | "movie") {
        if let (Some(tmdb_id), Some(api_key)) = (external_id, state.config.tmdb_api_key.as_deref()) {
            sync_tmdb_rich_details(
                state,
                entry_id,
                kind,
                tmdb_id,
                api_key,
                &mut backdrop_downloaded,
            )
            .await?;
        }
    }

    // 5. Livros: BrasilAPI ISBN v1 (CBL + Mercado Editorial p/ ISBN BR 85/65) + Open Library fallback
    if kind == "book" {
        if let Some(ref isbn) = entry_isbn {
            sync_brasilapi_isbn(state, entry_id, isbn, &mut has_cover).await;
            if !has_cover {
                let clean = clean_isbn(isbn);
                if !clean.is_empty() {
                    let ol_cover = format!("https://covers.openlibrary.org/b/isbn/{clean}-L.jpg?default=false");
                    let rel = format!("thumbnails/catalog/{entry_id}.webp");
                    if let Some((th, palette)) =
                        download_and_save_catalog_image(state, &ol_cover, &rel, 480, 720).await
                    {
                        let _ = sqlx::query(
                            "UPDATE media_entries SET cover_rel_path = $2, cover_thumbhash = $3, spine_style = CASE WHEN spine_style = '{}'::jsonb THEN $4 ELSE $4 || spine_style END WHERE id = $1",
                        )
                        .bind(entry_id)
                        .bind(&rel)
                        .bind(&th)
                        .bind(&palette)
                        .execute(&state.pool)
                        .await;
                    }
                }
            }
        }
        if provider == "openlibrary" {
            if let Some(work_id) = external_id {
                sync_openlibrary_details(state, entry_id, work_id).await;
            }
        }
    }

    // Publica sync_event notificando clientes offline que detalhes/capas/volumes foram atualizados
    let mut tx = state.pool.begin().await.map_err(|e| e.to_string())?;
    append_sync_event(
        &mut tx,
        "media_entry",
        entry_id,
        "catalog_synced",
        SERVER_OP_SCHEMA_VERSION,
        json!({ "id": entry_id, "synced": true }),
        None,
    )
    .await
    .map_err(|e| e.to_string())?;
    tx.commit().await.map_err(|e| e.to_string())?;

    Ok(())
}

/// AniList GraphQL v2 (grátis, sem chave, 90 req/min):
/// Preenche em 1 chamada: bannerImage widescreen, nextAiringEpisode, coverImage.color,
/// estúdio principal, streaming links, elenco/vozes e recomendações!
async fn sync_anilist_details(
    state: &AppState,
    entry_id: Uuid,
    kind: &str,
    provider: &str,
    numeric_id: i64,
    backdrop_downloaded: &mut bool,
) {
    let media_type = if kind == "manga" { "MANGA" } else { "ANIME" };
    let filter_field = if provider == "mal" { "idMal" } else { "id" };
    let query_str = format!(
        r#"
        query ($id: Int, $type: MediaType) {{
          Media({filter_field}: $id, type: $type) {{
            id
            bannerImage
            coverImage {{ extraLarge color }}
            averageScore
            seasonYear
            genres
            episodes
            chapters
            volumes
            duration
            status
            studios(isMain: true) {{ nodes {{ name }} }}
            nextAiringEpisode {{ airingAt episode }}
            externalLinks {{ site url color type }}
            characters(page: 1, perPage: 8, sort: [ROLE, FAVOURITES_DESC]) {{
              edges {{
                node {{ name {{ full }} }}
                voiceActors(language: JAPANESE, sort: [RELEVANCE]) {{ name {{ full }} }}
              }}
            }}
            recommendations(page: 1, perPage: 8, sort: RATING_DESC) {{
              nodes {{
                mediaRecommendation {{
                  id
                  idMal
                  title {{ romaji english }}
                  coverImage {{ large }}
                  bannerImage
                  genres
                  averageScore
                  seasonYear
                  episodes
                }}
              }}
            }}
          }}
        }}
        "#
    );

    let Ok(resp) = state
        .http_client
        .post("https://graphql.anilist.co")
        .json(&json!({
            "query": query_str,
            "variables": { "id": numeric_id, "type": media_type }
        }))
        .send()
        .await
    else {
        return;
    };

    if !resp.status().is_success() {
        return;
    }
    let Ok(body) = resp.json::<Value>().await else {
        return;
    };
    let Some(m) = body.pointer("/data/Media") else {
        return;
    };
    if m.is_null() {
        return;
    }

    let anilist_id = m.get("id").and_then(Value::as_i64);
    let ext_rating = m
        .get("averageScore")
        .and_then(Value::as_f64)
        .map(|s| (s / 10.0) as f32);
    let year = m.get("seasonYear").and_then(Value::as_i64).map(|v| v as i32);
    let genres: Vec<String> = m
        .get("genres")
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .filter_map(|v| v.as_str().map(ToOwned::to_owned))
                .collect()
        })
        .unwrap_or_default();
    let total_ep = m.get("episodes").and_then(Value::as_i64).map(|v| v as i32);
    let total_ch = m.get("chapters").and_then(Value::as_i64).map(|v| v as i32);
    let total_vol = m.get("volumes").and_then(Value::as_i64).map(|v| v as i32);
    let duration = m.get("duration").and_then(Value::as_i64).map(|v| v as i32);
    let studio = m
        .pointer("/studios/nodes/0/name")
        .and_then(Value::as_str)
        .map(ToOwned::to_owned);
    let cover_color = m
        .pointer("/coverImage/color")
        .and_then(Value::as_str)
        .map(ToOwned::to_owned);

    // Próximo episódio com timestamp exato (countdown "em 3 dias" + "final da temporada")
    let (next_release_at, next_release_label) = if let Some(nae) = m.get("nextAiringEpisode") {
        let dt = nae
            .get("airingAt")
            .and_then(Value::as_i64)
            .and_then(|ts| DateTime::<Utc>::from_timestamp(ts, 0));
        let ep = nae.get("episode").and_then(Value::as_i64).map(|v| v as i32);
        let label = ep.map(|e| {
            if total_ep.is_some_and(|tot| tot > 0 && e >= tot) {
                format!("Episódio {e}, final da temporada")
            } else {
                format!("Episódio {e}")
            }
        });
        (dt, label)
    } else {
        (None, None)
    };

    let watch_providers: Vec<Value> = m
        .get("externalLinks")
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .filter(|x| x.get("type").and_then(Value::as_str) == Some("STREAMING"))
                .take(6)
                .filter_map(|x| {
                    let name = x.get("site").and_then(Value::as_str)?;
                    Some(json!({
                        "name": name,
                        "type": "flatrate",
                        "url": x.get("url").and_then(Value::as_str),
                        "color": x.get("color").and_then(Value::as_str),
                    }))
                })
                .collect()
        })
        .unwrap_or_default();

    let cast_members: Vec<Value> = m
        .pointer("/characters/edges")
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .take(8)
                .filter_map(|edge| {
                    let char_name = edge.pointer("/node/name/full").and_then(Value::as_str)?;
                    let actor = edge
                        .pointer("/voiceActors/0/name/full")
                        .and_then(Value::as_str)
                        .unwrap_or(char_name);
                    Some(json!({
                        "name": actor,
                        "character": char_name,
                        "initials": name_initials(actor),
                    }))
                })
                .collect()
        })
        .unwrap_or_default();

    let similar_items: Vec<Value> = m
        .pointer("/recommendations/nodes")
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .take(8)
                .filter_map(|node| {
                    let rec = node.get("mediaRecommendation")?;
                    let ext_id = rec
                        .get("idMal")
                        .and_then(Value::as_i64)
                        .or_else(|| rec.get("id").and_then(Value::as_i64))?;
                    let rec_provider = if rec.get("idMal").and_then(Value::as_i64).is_some() {
                        "mal"
                    } else {
                        "anilist"
                    };
                    let title = rec
                        .pointer("/title/english")
                        .and_then(Value::as_str)
                        .or_else(|| rec.pointer("/title/romaji").and_then(Value::as_str))?;
                    Some(json!({
                        "provider": rec_provider,
                        "external_id": ext_id.to_string(),
                        "kind": kind,
                        "title": title,
                        "release_year": rec.get("seasonYear").and_then(Value::as_i64),
                        "external_rating": rec.get("averageScore").and_then(Value::as_f64).map(|s| (s / 10.0) as f32),
                        "genres": rec.get("genres").cloned().unwrap_or_else(|| json!([])),
                        "total_episodes": rec.get("episodes").and_then(Value::as_i64),
                        "cover_url": rec.pointer("/coverImage/large").and_then(Value::as_str),
                        "backdrop_url": rec.get("bannerImage").and_then(Value::as_str),
                    }))
                })
                .collect()
        })
        .unwrap_or_default();

    // Baixa o bannerImage widescreen oficial do AniList!
    if !*backdrop_downloaded {
        if let Some(banner_url) = m.get("bannerImage").and_then(Value::as_str) {
            let rel = format!("thumbnails/catalog/{entry_id}_backdrop.webp");
            if let Some((th, _)) =
                download_and_save_catalog_image(state, banner_url, &rel, 1280, 720).await
            {
                *backdrop_downloaded = true;
                let _ = sqlx::query(
                    "UPDATE media_entries SET backdrop_rel_path = $2, backdrop_thumbhash = $3 WHERE id = $1",
                )
                .bind(entry_id)
                .bind(&rel)
                .bind(&th)
                .execute(&state.pool)
                .await;
            }
        }
    }

    let spine_patch = cover_color.map(|c| json!({ "color": c }));
    let _ = sqlx::query(
        r#"
        UPDATE media_entries
        SET anilist_id = COALESCE($2, anilist_id),
            external_rating = COALESCE(external_rating, $3),
            release_year = COALESCE(release_year, $4),
            genres = CASE WHEN array_length(genres, 1) IS NULL AND array_length($5::text[], 1) > 0 THEN $5 ELSE genres END,
            studio = COALESCE(studio, $6),
            episode_runtime_min = COALESCE(episode_runtime_min, $7),
            total_episodes = COALESCE(total_episodes, $8),
            total_chapters = COALESCE(total_chapters, $9),
            total_volumes = COALESCE(total_volumes, $10),
            watch_providers = CASE WHEN jsonb_array_length($11) > 0 THEN $11 ELSE watch_providers END,
            cast_members = CASE WHEN jsonb_array_length($12) > 0 THEN $12 ELSE cast_members END,
            similar_items = CASE WHEN jsonb_array_length($13) > 0 THEN $13 ELSE similar_items END,
            next_release_at = COALESCE($14, next_release_at),
            next_release_label = COALESCE($15, next_release_label),
            spine_style = CASE WHEN $16::jsonb IS NOT NULL AND spine_style = '{}'::jsonb THEN $16 ELSE spine_style END,
            last_synced_external_at = now(),
            version = version + 1,
            updated_at = now()
        WHERE id = $1
        "#,
    )
    .bind(entry_id)
    .bind(anilist_id)
    .bind(ext_rating)
    .bind(year)
    .bind(&genres)
    .bind(studio.as_deref())
    .bind(duration)
    .bind(total_ep)
    .bind(total_ch)
    .bind(total_vol)
    .bind(Value::Array(watch_providers))
    .bind(Value::Array(cast_members))
    .bind(Value::Array(similar_items))
    .bind(next_release_at)
    .bind(next_release_label.as_deref())
    .bind(&spine_patch)
    .execute(&state.pool)
    .await;
}

/// Busca capas individuais de CADA volume do mangá no MangaDex (`links.mal == mal_id`)
/// e salva via proxy do servidor em `/thumbnails/catalog/{entry_id}_vol_{n}.webp` + `media_volumes`.
async fn sync_mangadex_volume_covers(
    state: &AppState,
    entry_id: Uuid,
    title: &str,
    mal_id: &str,
) {
    let Ok(search_resp) = state
        .http_client
        .get("https://api.mangadex.org/manga")
        .query(&[("title", title), ("limit", "5")])
        .send()
        .await
    else {
        return;
    };
    if !search_resp.status().is_success() {
        return;
    }
    let Ok(search_body) = search_resp.json::<Value>().await else {
        return;
    };

    let mangadex_id = search_body
        .get("data")
        .and_then(Value::as_array)
        .and_then(|arr| {
            arr.iter()
                .find(|m| m.pointer("/attributes/links/mal").and_then(Value::as_str) == Some(mal_id))
                .and_then(|m| m.get("id").and_then(Value::as_str))
        })
        .map(ToOwned::to_owned);

    let Some(mdx_id) = mangadex_id else {
        return;
    };

    let _ = sqlx::query("UPDATE media_entries SET mangadex_id = $2 WHERE id = $1")
        .bind(entry_id)
        .bind(&mdx_id)
        .execute(&state.pool)
        .await;

    let Ok(covers_resp) = state
        .http_client
        .get("https://api.mangadex.org/cover")
        .query(&[
            ("manga[]", mdx_id.as_str()),
            ("order[volume]", "asc"),
            ("limit", "100"),
        ])
        .send()
        .await
    else {
        return;
    };
    if !covers_resp.status().is_success() {
        return;
    }
    let Ok(covers_body) = covers_resp.json::<Value>().await else {
        return;
    };
    let Some(arr) = covers_body.get("data").and_then(Value::as_array) else {
        return;
    };

    let mut seen_vols = std::collections::HashSet::<i32>::new();
    let mut downloaded = 0usize;
    for cover in arr {
        if downloaded >= 30 {
            break;
        }
        let Some(vol_num) = cover
            .pointer("/attributes/volume")
            .and_then(Value::as_str)
            .and_then(|s| s.parse::<i32>().ok())
            .filter(|v| *v > 0)
        else {
            continue;
        };
        if !seen_vols.insert(vol_num) {
            continue;
        }
        let Some(file_name) = cover
            .pointer("/attributes/fileName")
            .and_then(Value::as_str)
        else {
            continue;
        };

        let rel_path = format!("thumbnails/catalog/{entry_id}_vol_{vol_num}.webp");
        let existing_path = state.config.storage_root.join(&rel_path);
        let thumbhash = if existing_path.is_file() {
            None
        } else {
            // Respeita limite do MangaDex (5 req/s) e faz proxy obrigatório pelo servidor
            tokio::time::sleep(Duration::from_millis(250)).await;
            let url = format!("https://uploads.mangadex.org/covers/{mdx_id}/{file_name}.512.jpg");
            download_and_save_catalog_image(state, &url, &rel_path, 400, 600)
                .await
                .map(|(th, _)| th)
        };

        if existing_path.is_file() {
            downloaded += 1;
            let _ = sqlx::query(
                r#"
                INSERT INTO media_volumes (id, entry_id, volume_number, cover_rel_path, cover_thumbhash)
                VALUES ($1, $2, $3, $4, $5)
                ON CONFLICT (entry_id, volume_number) DO UPDATE SET
                    cover_rel_path = COALESCE(EXCLUDED.cover_rel_path, media_volumes.cover_rel_path),
                    cover_thumbhash = COALESCE(EXCLUDED.cover_thumbhash, media_volumes.cover_thumbhash),
                    updated_at = now()
                "#,
            )
            .bind(Uuid::now_v7())
            .bind(entry_id)
            .bind(vol_num)
            .bind(&rel_path)
            .bind(&thumbhash)
            .execute(&state.pool)
            .await;
        }
    }
}

fn clean_isbn(raw: &str) -> String {
    raw.chars()
        .filter(|c| c.is_ascii_digit() || *c == 'X' || *c == 'x')
        .collect()
}

fn is_brazilian_isbn(clean: &str) -> bool {
    clean.starts_with("97885")
        || clean.starts_with("97865")
        || (clean.len() == 10 && (clean.starts_with("85") || clean.starts_with("65")))
}

/// Enriquece livros com ISBN brasileiro (`85`/`65`) via BrasilAPI ISBN v1 (CBL + Mercado Editorial):
/// puxa páginas reais, editora, sinopse PT-BR, capa e dimensões físicas para espessura da lombada 3D!
async fn sync_brasilapi_isbn(
    state: &AppState,
    entry_id: Uuid,
    raw_isbn: &str,
    has_cover: &mut bool,
) {
    let isbn = clean_isbn(raw_isbn);
    if !is_brazilian_isbn(&isbn) {
        return;
    }

    let cache_key = format!("brasilapi:isbn:{isbn}");
    let cached: Option<Value> = sqlx::query_scalar(
        "SELECT payload FROM catalog_cache WHERE cache_key = $1 AND expires_at > now()",
    )
    .bind(&cache_key)
    .fetch_optional(&state.pool)
    .await
    .ok()
    .flatten();

    let body = if let Some(val) = cached {
        val
    } else {
        let url = format!("https://brasilapi.com.br/api/isbn/v1/{isbn}");
        let Ok(resp) = state.http_client.get(&url).send().await else {
            return;
        };
        if !resp.status().is_success() {
            return;
        }
        let Ok(json_body) = resp.json::<Value>().await else {
            return;
        };
        let _ = sqlx::query(
            r#"
            INSERT INTO catalog_cache (cache_key, provider, payload, expires_at)
            VALUES ($1, 'brasilapi', $2, now() + interval '30 days')
            ON CONFLICT (cache_key) DO UPDATE SET payload = EXCLUDED.payload, expires_at = EXCLUDED.expires_at
            "#,
        )
        .bind(&cache_key)
        .bind(&json_body)
        .execute(&state.pool)
        .await;
        json_body
    };

    let page_count = body
        .get("page_count")
        .and_then(Value::as_i64)
        .filter(|p| *p > 0)
        .map(|p| p as i32);
    let year = body
        .get("year")
        .and_then(Value::as_i64)
        .map(|y| y as i32);
    let publisher = body
        .get("publisher")
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty());
    let synopsis = body
        .get("synopsis")
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty());
    let subjects: Vec<String> = body
        .get("subjects")
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .filter_map(|v| v.as_str().map(ToOwned::to_owned))
                .take(4)
                .collect()
        })
        .unwrap_or_default();
    let dimensions = body
        .get("dimensions")
        .filter(|d| d.is_object())
        .cloned()
        .unwrap_or_else(|| json!({}));

    if !*has_cover {
        if let Some(cover_url) = body.get("cover_url").and_then(Value::as_str) {
            if is_safe_public_https_url(cover_url) {
                let rel = format!("thumbnails/catalog/{entry_id}.webp");
                if let Some((th, palette)) =
                    download_and_save_public_image(state, cover_url, &rel, 480, 720).await
                {
                    *has_cover = true;
                    let _ = sqlx::query(
                        "UPDATE media_entries SET cover_rel_path = $2, cover_thumbhash = $3, spine_style = CASE WHEN spine_style = '{}'::jsonb THEN $4 ELSE $4 || spine_style END WHERE id = $1",
                    )
                    .bind(entry_id)
                    .bind(&rel)
                    .bind(&th)
                    .bind(&palette)
                    .execute(&state.pool)
                    .await;
                }
            }
        }
    }

    let _ = sqlx::query(
        r#"
        UPDATE media_entries
        SET total_pages = COALESCE($2, total_pages),
            release_year = COALESCE(release_year, $3),
            publisher = COALESCE($4, publisher),
            synopsis = CASE WHEN synopsis = '' AND $5::text IS NOT NULL THEN $5 ELSE synopsis END,
            genres = CASE WHEN array_length(genres, 1) IS NULL AND array_length($6::text[], 1) > 0 THEN $6 ELSE genres END,
            physical_dimensions = CASE WHEN $7 <> '{}'::jsonb THEN $7 ELSE physical_dimensions END,
            last_synced_external_at = now(),
            version = version + 1,
            updated_at = now()
        WHERE id = $1
        "#,
    )
    .bind(entry_id)
    .bind(page_count)
    .bind(year)
    .bind(publisher)
    .bind(synopsis)
    .bind(&subjects)
    .bind(&dimensions)
    .execute(&state.pool)
    .await;
}

async fn download_and_save_public_image(
    state: &AppState,
    url: &str,
    rel_path: &str,
    max_w: u32,
    max_h: u32,
) -> Option<(String, Value)> {
    if !is_safe_public_https_url(url) {
        return None;
    }
    let resp = state.http_client.get(url).send().await.ok()?;
    let within_limit = resp
        .content_length()
        .is_none_or(|len| len as usize <= MAX_CATALOG_IMAGE_BYTES);
    if !resp.status().is_success() || !within_limit {
        return None;
    }
    let bytes = resp.bytes().await.ok()?;
    if bytes.len() > MAX_CATALOG_IMAGE_BYTES {
        return None;
    }

    let dest = state.config.storage_root.join(rel_path);
    let raw = bytes.to_vec();
    tokio::task::spawn_blocking(move || -> Result<(String, Value), String> {
        let tmp = TempDirGuard::new("pubimg")?;
        if let Some(p) = dest.parent() {
            std::fs::create_dir_all(p).map_err(|e| e.to_string())?;
        }
        let img = image::load_from_memory(&raw).map_err(|e| e.to_string())?;
        let resized = img.resize(max_w, max_h, FilterType::Triangle);
        let th = compute_thumbhash_base64(&resized);
        let palette = extract_spine_palette(&resized);
        save_lossy_webp_via_tmpfs(&resized, &dest, &tmp.path, 80)?;
        Ok((th, palette))
    })
    .await
    .ok()
    .and_then(Result::ok)
}

async fn sync_jikan_rich_details(
    state: &AppState,
    entry_id: Uuid,
    kind: &str,
    mal_id: &str,
    backdrop_downloaded: &mut bool,
) -> Result<(), String> {
    state.wait_jikan_rate_limit().await;
    let full_url = format!("https://api.jikan.moe/v4/{kind}/{mal_id}/full");
    if let Ok(resp) = state.http_client.get(&full_url).send().await {
        if resp.status().as_u16() == 429 {
            return Err("Jikan retornou HTTP 429 (rate limit)".to_string());
        }
        if resp.status().is_success() {
            if let Ok(body) = resp.json::<Value>().await {
                if let Some(d) = body.get("data") {
                    let ext_rating = d.get("score").and_then(Value::as_f64).map(|v| v as f32);
                    let year = d
                        .get("year")
                        .and_then(Value::as_i64)
                        .or_else(|| d.pointer("/aired/prop/from/year").and_then(Value::as_i64))
                        .or_else(|| {
                            d.pointer("/published/prop/from/year")
                                .and_then(Value::as_i64)
                        })
                        .map(|y| y as i32);
                    let genres: Vec<String> = d
                        .get("genres")
                        .and_then(Value::as_array)
                        .map(|arr| {
                            arr.iter()
                                .filter_map(|x| {
                                    x.get("name").and_then(Value::as_str).map(ToOwned::to_owned)
                                })
                                .collect()
                        })
                        .unwrap_or_default();
                    let authors: Vec<String> = d
                        .get("authors")
                        .and_then(Value::as_array)
                        .map(|arr| {
                            arr.iter()
                                .filter_map(|x| {
                                    x.get("name").and_then(Value::as_str).map(ToOwned::to_owned)
                                })
                                .collect()
                        })
                        .unwrap_or_default();
                    let studio = d
                        .get("studios")
                        .and_then(Value::as_array)
                        .and_then(|arr| arr.first())
                        .and_then(|x| x.get("name"))
                        .and_then(Value::as_str)
                        .map(ToOwned::to_owned);
                    let runtime_min = d
                        .get("duration")
                        .and_then(Value::as_str)
                        .and_then(parse_jikan_duration_min);
                    let release_status = d.get("status").and_then(Value::as_str);
                    let total_ep = d.get("episodes").and_then(Value::as_i64).map(|v| v as i32);
                    let total_ch = d.get("chapters").and_then(Value::as_i64).map(|v| v as i32);
                    let total_vol = d.get("volumes").and_then(Value::as_i64).map(|v| v as i32);

                    let providers: Vec<Value> = d
                        .get("streaming")
                        .and_then(Value::as_array)
                        .map(|arr| {
                            arr.iter()
                                .filter_map(|x| {
                                    let name = x.get("name").and_then(Value::as_str)?;
                                    Some(json!({
                                        "name": name,
                                        "type": "flatrate",
                                        "url": x.get("url").and_then(Value::as_str),
                                    }))
                                })
                                .take(6)
                                .collect()
                        })
                        .unwrap_or_default();

                    if !*backdrop_downloaded {
                        if let Some(bg_url) = d
                            .pointer("/trailer/images/maximum_image_url")
                            .or_else(|| d.pointer("/trailer/images/large_image_url"))
                            .and_then(Value::as_str)
                        {
                            let rel = format!("thumbnails/catalog/{entry_id}_backdrop.webp");
                            if let Some((th, _)) =
                                download_and_save_catalog_image(state, bg_url, &rel, 1280, 720)
                                    .await
                            {
                                *backdrop_downloaded = true;
                                let _ = sqlx::query(
                                    "UPDATE media_entries SET backdrop_rel_path = $2, backdrop_thumbhash = $3 WHERE id = $1",
                                )
                                .bind(entry_id)
                                .bind(&rel)
                                .bind(&th)
                                .execute(&state.pool)
                                .await;
                            }
                        }
                    }

                    let _ = sqlx::query(
                        r#"
                        UPDATE media_entries
                        SET external_rating = COALESCE($2, external_rating),
                            release_year = COALESCE($3, release_year),
                            genres = CASE WHEN array_length($4::text[], 1) > 0 THEN $4 ELSE genres END,
                            authors = CASE WHEN array_length($5::text[], 1) > 0 THEN $5 ELSE authors END,
                            studio = COALESCE($6, studio),
                            episode_runtime_min = COALESCE($7, episode_runtime_min),
                            release_status = COALESCE($8, release_status),
                            total_episodes = COALESCE($9, total_episodes),
                            total_chapters = COALESCE($10, total_chapters),
                            total_volumes = COALESCE($11, total_volumes),
                            watch_providers = CASE WHEN jsonb_array_length(watch_providers) = 0 AND jsonb_array_length($12) > 0 THEN $12 ELSE watch_providers END,
                            last_synced_external_at = now(),
                            version = version + 1,
                            updated_at = now()
                        WHERE id = $1
                        "#,
                    )
                    .bind(entry_id)
                    .bind(ext_rating)
                    .bind(year)
                    .bind(&genres)
                    .bind(&authors)
                    .bind(studio.as_deref())
                    .bind(runtime_min)
                    .bind(release_status)
                    .bind(total_ep)
                    .bind(total_ch)
                    .bind(total_vol)
                    .bind(Value::Array(providers))
                    .execute(&state.pool)
                    .await;
                }
            }
        }
    }

    // Episódios paginados com títulos + flags filler/recap do MyAnimeList
    if kind == "anime" {
        let mut page: u32 = 1;
        loop {
            state.wait_jikan_rate_limit().await;
            let url = format!("https://api.jikan.moe/v4/anime/{mal_id}/episodes?page={page}");
            let resp = state
                .http_client
                .get(&url)
                .send()
                .await
                .map_err(|e| format!("Jikan erro: {e}"))?;

            if resp.status().as_u16() == 429 {
                return Err("Jikan retornou HTTP 429 (rate limit)".to_string());
            }
            if !resp.status().is_success() {
                break;
            }

            let body: Value = resp.json().await.map_err(|e| e.to_string())?;
            if let Some(arr) = body.get("data").and_then(Value::as_array) {
                let mut tx = state.pool.begin().await.map_err(|e| e.to_string())?;
                for ep in arr {
                    let Some(ep_num) = ep.get("mal_id").and_then(Value::as_i64) else {
                        continue;
                    };
                    let title = ep
                        .get("title")
                        .and_then(Value::as_str)
                        .unwrap_or("")
                        .to_string();
                    let aired = ep
                        .get("aired")
                        .and_then(Value::as_str)
                        .and_then(|s| s.get(..10))
                        .and_then(|d| NaiveDate::parse_from_str(d, "%Y-%m-%d").ok());
                    let is_filler = ep.get("filler").and_then(Value::as_bool).unwrap_or(false);
                    let is_recap = ep.get("recap").and_then(Value::as_bool).unwrap_or(false);

                    let _ = sqlx::query(
                        r#"
                        INSERT INTO media_episodes (id, entry_id, season_number, episode_number, title, aired_at, is_filler, is_recap)
                        VALUES ($1, $2, 1, $3, $4, $5, $6, $7)
                        ON CONFLICT (entry_id, season_number, episode_number) DO UPDATE SET
                            title = EXCLUDED.title,
                            aired_at = EXCLUDED.aired_at,
                            is_filler = EXCLUDED.is_filler,
                            is_recap = EXCLUDED.is_recap
                        "#,
                    )
                    .bind(Uuid::now_v7())
                    .bind(entry_id)
                    .bind(ep_num as i32)
                    .bind(&title)
                    .bind(aired)
                    .bind(is_filler)
                    .bind(is_recap)
                    .execute(&mut *tx)
                    .await;
                }
                let _ = tx.commit().await;
            }

            let has_next = body
                .pointer("/pagination/has_next_page")
                .and_then(Value::as_bool)
                .unwrap_or(false);
            if !has_next || page >= 30 {
                break;
            }
            page += 1;
        }
    }

    Ok(())
}

async fn sync_tmdb_rich_details(
    state: &AppState,
    entry_id: Uuid,
    kind: &str,
    tmdb_id: &str,
    api_key: &str,
    backdrop_downloaded: &mut bool,
) -> Result<(), String> {
    let tmdb_endpoint = if kind == "series" { "tv" } else { "movie" };
    let append_fields = if kind == "movie" {
        "credits,watch/providers,recommendations,release_dates"
    } else {
        "credits,watch/providers,recommendations"
    };

    let resp = state
        .http_client
        .get(format!(
            "https://api.themoviedb.org/3/{tmdb_endpoint}/{tmdb_id}"
        ))
        .query(&[
            ("api_key", api_key),
            ("language", "pt-BR"),
            ("append_to_response", append_fields),
        ])
        .send()
        .await
        .map_err(|e| format!("TMDB erro: {e}"))?;

    if !resp.status().is_success() {
        return Ok(());
    }
    let body: Value = resp.json().await.map_err(|e| e.to_string())?;

    let ext_rating = body
        .get("vote_average")
        .and_then(Value::as_f64)
        .filter(|v| *v > 0.0)
        .map(|v| (v * 10.0).round() as f32 / 10.0);
    let release_year = body
        .get("release_date")
        .or_else(|| body.get("first_air_date"))
        .and_then(Value::as_str)
        .and_then(|s| s.get(..4))
        .and_then(|y| y.parse::<i32>().ok());
    let genres: Vec<String> = body
        .get("genres")
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .filter_map(|g| g.get("name").and_then(Value::as_str).map(ToOwned::to_owned))
                .collect()
        })
        .unwrap_or_default();
    let studio = body
        .get("networks")
        .or_else(|| body.get("production_companies"))
        .and_then(Value::as_array)
        .and_then(|arr| arr.first())
        .and_then(|x| x.get("name"))
        .and_then(Value::as_str)
        .map(ToOwned::to_owned);
    let runtime_min = body
        .get("runtime")
        .and_then(Value::as_i64)
        .or_else(|| {
            body.get("episode_run_time")
                .and_then(Value::as_array)
                .and_then(|a| a.first())
                .and_then(Value::as_i64)
        })
        .map(|v| v as i32);
    let release_status = body.get("status").and_then(Value::as_str);
    let total_seasons = body
        .get("number_of_seasons")
        .and_then(Value::as_i64)
        .map(|v| v as i32);
    let total_episodes = body
        .get("number_of_episodes")
        .and_then(Value::as_i64)
        .map(|v| v as i32);

    let watch_providers: Vec<Value> = body
        .pointer("/watch/providers/results/BR/flatrate")
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .take(6)
                .filter_map(|p| {
                    let name = p.get("provider_name").and_then(Value::as_str)?;
                    Some(json!({
                        "name": name,
                        "type": "flatrate",
                        "logo_path": p.get("logo_path").and_then(Value::as_str).map(|l| format!("https://image.tmdb.org/t/p/w92{l}")),
                    }))
                })
                .collect()
        })
        .unwrap_or_default();

    let first_provider_name = watch_providers
        .first()
        .and_then(|p| p.get("name"))
        .and_then(Value::as_str)
        .map(ToOwned::to_owned);

    let cast_members: Vec<Value> = body
        .pointer("/credits/cast")
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .take(8)
                .filter_map(|c| {
                    let name = c.get("name").and_then(Value::as_str)?;
                    let character = c.get("character").and_then(Value::as_str).unwrap_or("");
                    Some(json!({
                        "name": name,
                        "character": character,
                        "initials": name_initials(name),
                    }))
                })
                .collect()
        })
        .unwrap_or_default();

    let similar_items: Vec<Value> = body
        .pointer("/recommendations/results")
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .take(8)
                .filter_map(|r| {
                    let id = r.get("id").and_then(Value::as_i64)?;
                    let title = r
                        .get("title")
                        .or_else(|| r.get("name"))
                        .and_then(Value::as_str)?;
                    let year = r
                        .get("release_date")
                        .or_else(|| r.get("first_air_date"))
                        .and_then(Value::as_str)
                        .and_then(|s| s.get(..4))
                        .and_then(|y| y.parse::<i32>().ok());
                    let score = r
                        .get("vote_average")
                        .and_then(Value::as_f64)
                        .map(|v| (v * 10.0).round() as f32 / 10.0);
                    let cover = r
                        .get("poster_path")
                        .and_then(Value::as_str)
                        .map(|p| format!("https://image.tmdb.org/t/p/w500{p}"));
                    let backdrop = r
                        .get("backdrop_path")
                        .and_then(Value::as_str)
                        .map(|p| format!("https://image.tmdb.org/t/p/w1280{p}"));
                    Some(json!({
                        "provider": "tmdb",
                        "external_id": id.to_string(),
                        "kind": kind,
                        "title": title,
                        "release_year": year,
                        "external_rating": score,
                        "cover_url": cover,
                        "backdrop_url": backdrop,
                    }))
                })
                .collect()
        })
        .unwrap_or_default();

    // Próximo lançamento: next_episode_to_air (Séries) OU release_dates BR type=4 Digital (Filmes!)
    let today = Utc::now().date_naive();
    let (next_release_at, next_release_label) = if let Some(ne) = body.get("next_episode_to_air") {
        let dt = ne
            .get("air_date")
            .and_then(Value::as_str)
            .and_then(|d| NaiveDate::parse_from_str(d, "%Y-%m-%d").ok())
            .and_then(|d| d.and_hms_opt(12, 0, 0))
            .map(|ndt| DateTime::<Utc>::from_naive_utc_and_offset(ndt, Utc));
        let ep_n = ne.get("episode_number").and_then(Value::as_i64);
        let s_n = ne.get("season_number").and_then(Value::as_i64);
        let label = match (s_n, ep_n) {
            (Some(s), Some(1)) if s > 1 => Some(format!("{s}ª temporada")),
            (_, Some(e)) => Some(format!("Episódio {e}")),
            _ => None,
        };
        (dt, label)
    } else {
        // Procura data Digital (type=4) no Brasil (`BR`) em `/release_dates`
        let br_digital_date = body
            .pointer("/release_dates/results")
            .and_then(Value::as_array)
            .and_then(|countries| {
                countries
                    .iter()
                    .find(|c| c.get("iso_3166_1").and_then(Value::as_str) == Some("BR"))
            })
            .and_then(|br| br.get("release_dates").and_then(Value::as_array))
            .and_then(|dates| {
                dates
                    .iter()
                    .filter(|d| d.get("type").and_then(Value::as_i64) == Some(4))
                    .filter_map(|d| {
                        d.get("release_date")
                            .and_then(Value::as_str)
                            .and_then(|s| s.get(..10))
                            .and_then(|s| NaiveDate::parse_from_str(s, "%Y-%m-%d").ok())
                    })
                    .filter(|d| *d >= today)
                    .min()
            });

        if let Some(d) = br_digital_date {
            let dt = d
                .and_hms_opt(12, 0, 0)
                .map(|ndt| DateTime::<Utc>::from_naive_utc_and_offset(ndt, Utc));
            let lbl = match first_provider_name {
                Some(ref prov) => format!("Chega ao {prov}"),
                None => "Estreia digital no Brasil".to_string(),
            };
            (dt, Some(lbl))
        } else {
            let rel_dt = body
                .get("release_date")
                .and_then(Value::as_str)
                .and_then(|d| NaiveDate::parse_from_str(d, "%Y-%m-%d").ok())
                .filter(|d| *d >= today)
                .and_then(|d| d.and_hms_opt(12, 0, 0))
                .map(|ndt| DateTime::<Utc>::from_naive_utc_and_offset(ndt, Utc));
            let label = rel_dt.map(|_| "Estreia".to_string());
            (rel_dt, label)
        }
    };

    if !*backdrop_downloaded {
        if let Some(bp) = body.get("backdrop_path").and_then(Value::as_str) {
            let bg_url = format!("https://image.tmdb.org/t/p/w1280{bp}");
            let rel = format!("thumbnails/catalog/{entry_id}_backdrop.webp");
            if let Some((th, _)) =
                download_and_save_catalog_image(state, &bg_url, &rel, 1280, 720).await
            {
                *backdrop_downloaded = true;
                let _ = sqlx::query(
                    "UPDATE media_entries SET backdrop_rel_path = $2, backdrop_thumbhash = $3 WHERE id = $1",
                )
                .bind(entry_id)
                .bind(&rel)
                .bind(&th)
                .execute(&state.pool)
                .await;
            }
        }
    }

    let _ = sqlx::query(
        r#"
        UPDATE media_entries
        SET external_rating = COALESCE($2, external_rating),
            release_year = COALESCE($3, release_year),
            genres = CASE WHEN array_length($4::text[], 1) > 0 THEN $4 ELSE genres END,
            studio = COALESCE($5, studio),
            episode_runtime_min = COALESCE($6, episode_runtime_min),
            release_status = COALESCE($7, release_status),
            total_seasons = COALESCE($8, total_seasons),
            total_episodes = COALESCE($9, total_episodes),
            watch_providers = CASE WHEN jsonb_array_length($10) > 0 THEN $10 ELSE watch_providers END,
            cast_members = CASE WHEN jsonb_array_length($11) > 0 THEN $11 ELSE cast_members END,
            similar_items = CASE WHEN jsonb_array_length($12) > 0 THEN $12 ELSE similar_items END,
            next_release_at = COALESCE($13, next_release_at),
            next_release_label = COALESCE($14, next_release_label),
            last_synced_external_at = now(),
            version = version + 1,
            updated_at = now()
        WHERE id = $1
        "#,
    )
    .bind(entry_id)
    .bind(ext_rating)
    .bind(release_year)
    .bind(&genres)
    .bind(studio.as_deref())
    .bind(runtime_min)
    .bind(release_status)
    .bind(total_seasons)
    .bind(total_episodes)
    .bind(Value::Array(watch_providers))
    .bind(Value::Array(cast_members))
    .bind(Value::Array(similar_items))
    .bind(next_release_at)
    .bind(next_release_label.as_deref())
    .execute(&state.pool)
    .await;

    if kind == "series" {
        if let Some(seasons) = body.get("seasons").and_then(Value::as_array) {
            for s in seasons {
                let season_num =
                    s.get("season_number").and_then(Value::as_i64).unwrap_or(0) as i32;
                if season_num <= 0 {
                    continue;
                }
                let season_name = s
                    .get("name")
                    .and_then(Value::as_str)
                    .unwrap_or("Temporada")
                    .to_string();
                let ep_count = s
                    .get("episode_count")
                    .and_then(Value::as_i64)
                    .map(|v| v as i32);

                let _ = sqlx::query(
                    r#"
                    INSERT INTO media_seasons (id, entry_id, season_number, name, episode_count)
                    VALUES ($1, $2, $3, $4, $5)
                    ON CONFLICT (entry_id, season_number) DO UPDATE SET
                        name = EXCLUDED.name,
                        episode_count = EXCLUDED.episode_count
                    "#,
                )
                .bind(Uuid::now_v7())
                .bind(entry_id)
                .bind(season_num)
                .bind(&season_name)
                .bind(ep_count)
                .execute(&state.pool)
                .await;

                if let Ok(s_resp) = state
                    .http_client
                    .get(format!(
                        "https://api.themoviedb.org/3/tv/{tmdb_id}/season/{season_num}"
                    ))
                    .query(&[("api_key", api_key), ("language", "pt-BR")])
                    .send()
                    .await
                {
                    if let Ok(s_body) = s_resp.json::<Value>().await {
                        if let Some(eps) = s_body.get("episodes").and_then(Value::as_array) {
                            let mut tx = state.pool.begin().await.map_err(|e| e.to_string())?;
                            for ep in eps {
                                let Some(ep_num) = ep.get("episode_number").and_then(Value::as_i64)
                                else {
                                    continue;
                                };
                                let ep_title = ep
                                    .get("name")
                                    .and_then(Value::as_str)
                                    .unwrap_or("")
                                    .to_string();
                                let ep_overview = ep
                                    .get("overview")
                                    .and_then(Value::as_str)
                                    .map(ToOwned::to_owned);
                                let aired = ep
                                    .get("air_date")
                                    .and_then(Value::as_str)
                                    .and_then(|d| NaiveDate::parse_from_str(d, "%Y-%m-%d").ok());
                                let ep_runtime = ep
                                    .get("runtime")
                                    .and_then(Value::as_i64)
                                    .map(|v| v as i32);

                                let _ = sqlx::query(
                                    r#"
                                    INSERT INTO media_episodes (id, entry_id, season_number, episode_number, title, synopsis, aired_at, runtime_min)
                                    VALUES ($1, $2, $3, $4, $5, $6, $7, $8)
                                    ON CONFLICT (entry_id, season_number, episode_number) DO UPDATE SET
                                        title = EXCLUDED.title,
                                        synopsis = EXCLUDED.synopsis,
                                        aired_at = EXCLUDED.aired_at,
                                        runtime_min = COALESCE(EXCLUDED.runtime_min, media_episodes.runtime_min)
                                    "#,
                                )
                                .bind(Uuid::now_v7())
                                .bind(entry_id)
                                .bind(season_num)
                                .bind(ep_num as i32)
                                .bind(&ep_title)
                                .bind(&ep_overview)
                                .bind(aired)
                                .bind(ep_runtime)
                                .execute(&mut *tx)
                                .await;
                            }
                            let _ = tx.commit().await;
                        }
                    }
                }
            }
        }
    }

    Ok(())
}

async fn sync_openlibrary_details(state: &AppState, entry_id: Uuid, work_id: &str) {
    let clean_id = work_id.trim_start_matches("/works/");
    let url = format!("https://openlibrary.org/works/{clean_id}.json");
    let Ok(resp) = state.http_client.get(&url).send().await else {
        return;
    };
    if !resp.status().is_success() {
        return;
    }
    let Ok(body) = resp.json::<Value>().await else {
        return;
    };

    let synopsis = body
        .get("description")
        .and_then(|d| {
            d.as_str()
                .or_else(|| d.get("value").and_then(Value::as_str))
        })
        .map(str::trim)
        .filter(|s| !s.is_empty());

    let subjects: Vec<String> = body
        .get("subjects")
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .filter_map(|v| v.as_str().map(ToOwned::to_owned))
                .take(4)
                .collect()
        })
        .unwrap_or_default();

    let _ = sqlx::query(
        r#"
        UPDATE media_entries
        SET synopsis = CASE WHEN synopsis = '' AND $2::text IS NOT NULL THEN $2 ELSE synopsis END,
            genres = CASE WHEN array_length(genres, 1) IS NULL AND array_length($3::text[], 1) > 0 THEN $3 ELSE genres END,
            last_synced_external_at = now(),
            version = version + 1,
            updated_at = now()
        WHERE id = $1
        "#,
    )
    .bind(entry_id)
    .bind(synopsis)
    .bind(&subjects)
    .execute(&state.pool)
    .await;
}

/// Busca fotos reais da lombada na internet via **Serper.dev** (Google Images) ou **Brave Search Images**.
/// Usado tanto no modo assistido (`GET /entertainment/{id}/spine/search-references`) quanto no job IA.
pub async fn search_spine_reference_images(
    state: &AppState,
    title: &str,
    publisher: Option<&str>,
    kind: &str,
    volume_number: Option<i32>,
) -> Result<Vec<SpineReferenceCandidate>, String> {
    let mut query_parts = vec![format!("\"{}\"", title.trim())];
    if let Some(pub_name) = publisher.filter(|s| !s.trim().is_empty()) {
        query_parts.push(pub_name.trim().to_string());
    }
    if let Some(vol) = volume_number {
        query_parts.push(format!("vol {vol}"));
    }
    if kind == "manga" {
        query_parts.push("manga lombada OR spine".to_string());
    } else {
        query_parts.push("livro lombada OR book spine".to_string());
    }
    let query = query_parts.join(" ");

    let cache_key = format!("spine_refs:{}", query.to_lowercase());
    if let Ok(Some(val)) = sqlx::query_scalar::<_, Value>(
        "SELECT payload FROM catalog_cache WHERE cache_key = $1 AND expires_at > now()",
    )
    .bind(&cache_key)
    .fetch_optional(&state.pool)
    .await
    {
        if let Ok(items) = serde_json::from_value::<Vec<SpineReferenceCandidate>>(val) {
            return Ok(items);
        }
    }

    let mut out = Vec::new();
    let provider_used;

    if let Some(serper_key) = state.config.serper_api_key.as_deref() {
        provider_used = "serper";
        let resp = state
            .http_client
            .post("https://google.serper.dev/images")
            .header("X-API-KEY", serper_key)
            .json(&json!({
                "q": query,
                "gl": "br",
                "hl": "pt-br",
                "num": 6
            }))
            .send()
            .await
            .map_err(|e| format!("Erro ao consultar Serper Images: {e}"))?;

        if !resp.status().is_success() {
            return Err(format!("Serper Images retornou HTTP {}", resp.status()));
        }
        let body: Value = resp.json().await.map_err(|e| e.to_string())?;
        if let Some(arr) = body.get("images").and_then(Value::as_array) {
            for item in arr.iter().take(6) {
                let Some(img_url) = item.get("imageUrl").and_then(Value::as_str) else {
                    continue;
                };
                if !is_safe_public_https_url(img_url) {
                    continue;
                }
                out.push(SpineReferenceCandidate {
                    title: item
                        .get("title")
                        .and_then(Value::as_str)
                        .unwrap_or("")
                        .to_string(),
                    image_url: img_url.to_string(),
                    thumbnail_url: item
                        .get("thumbnailUrl")
                        .and_then(Value::as_str)
                        .map(ToOwned::to_owned),
                    source: item
                        .get("source")
                        .and_then(Value::as_str)
                        .map(ToOwned::to_owned),
                });
            }
        }
    } else if let Some(brave_key) = state.config.brave_search_api_key.as_deref() {
        provider_used = "brave";
        let resp = state
            .http_client
            .get("https://api.search.brave.com/res/v1/images/search")
            .header("X-Subscription-Token", brave_key)
            .header("Accept", "application/json")
            .query(&[
                ("q", query.as_str()),
                ("country", "BR"),
                ("search_lang", "pt-br"),
                ("count", "6"),
            ])
            .send()
            .await
            .map_err(|e| format!("Erro ao consultar Brave Images: {e}"))?;

        if !resp.status().is_success() {
            return Err(format!("Brave Images retornou HTTP {}", resp.status()));
        }
        let body: Value = resp.json().await.map_err(|e| e.to_string())?;
        if let Some(arr) = body.get("results").and_then(Value::as_array) {
            for item in arr.iter().take(6) {
                let Some(img_url) = item
                    .pointer("/properties/url")
                    .or_else(|| item.pointer("/thumbnail/src"))
                    .and_then(Value::as_str)
                else {
                    continue;
                };
                if !is_safe_public_https_url(img_url) {
                    continue;
                }
                out.push(SpineReferenceCandidate {
                    title: item
                        .get("title")
                        .and_then(Value::as_str)
                        .unwrap_or("")
                        .to_string(),
                    image_url: img_url.to_string(),
                    thumbnail_url: item
                        .pointer("/thumbnail/src")
                        .and_then(Value::as_str)
                        .map(ToOwned::to_owned),
                    source: item
                        .get("source")
                        .and_then(Value::as_str)
                        .map(ToOwned::to_owned),
                });
            }
        }
    } else {
        return Err(
            "Configure SERPER_API_KEY ou BRAVE_SEARCH_API_KEY no .env para buscar fotos reais de lombadas"
                .to_string(),
        );
    }

    let _ = sqlx::query(
        r#"
        INSERT INTO catalog_cache (cache_key, provider, payload, expires_at)
        VALUES ($1, $2, $3, now() + interval '7 days')
        ON CONFLICT (cache_key) DO UPDATE SET payload = EXCLUDED.payload, expires_at = EXCLUDED.expires_at
        "#,
    )
    .bind(&cache_key)
    .bind(provider_used)
    .bind(serde_json::to_value(&out).unwrap_or_else(|_| json!([])))
    .execute(&state.pool)
    .await;

    Ok(out)
}

async fn fetch_reference_image_inline(state: &AppState, url: &str) -> Option<(String, String)> {
    if !is_safe_public_https_url(url) {
        return None;
    }
    let resp = state.http_client.get(url).send().await.ok()?;
    let within_limit = resp
        .content_length()
        .is_none_or(|len| len as usize <= MAX_CATALOG_IMAGE_BYTES);
    if !resp.status().is_success() || !within_limit {
        return None;
    }
    let content_type = resp
        .headers()
        .get(reqwest::header::CONTENT_TYPE)
        .and_then(|v| v.to_str().ok())
        .unwrap_or("image/jpeg")
        .split(';')
        .next()
        .unwrap_or("image/jpeg")
        .trim()
        .to_string();
    if !content_type.starts_with("image/") {
        return None;
    }
    let bytes = resp.bytes().await.ok()?;
    if bytes.len() > MAX_CATALOG_IMAGE_BYTES {
        return None;
    }
    Some((content_type, BASE64.encode(&bytes)))
}

/// Job assíncrono `generate_spine_art`:
/// 1. Carrega a capa oficial local + busca/baixa foto(s) reais da lombada na internet (Serper/Brave ou URL escolhida pelo usuário)
/// 2. Envia para Gemini Image API pedindo reconstrução plana ortogonal de estúdio fiel à edição física
/// 3. Converte para WebP vertical (`220x1080`), salva no HD e emite `sync_event`.
pub async fn handle_generate_spine_art(state: &AppState, payload: &Value) -> Result<(), String> {
    let api_key = state.config.gemini_api_key.as_deref().ok_or_else(|| {
        "GEMINI_API_KEY não configurada no .env do servidor".to_string()
    })?;

    let entry_id = payload
        .get("entry_id")
        .and_then(Value::as_str)
        .and_then(|s| Uuid::parse_str(s).ok())
        .ok_or_else(|| "entry_id ausente em generate_spine_art".to_string())?;
    let volume_number = payload
        .get("volume_number")
        .and_then(Value::as_i64)
        .map(|v| v as i32);
    let requested_ref_url = payload
        .get("reference_image_url")
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty());
    let mode = payload
        .get("mode")
        .and_then(Value::as_str)
        .unwrap_or("web_reconstructed");

    #[derive(FromRow)]
    struct EntrySpineInfo {
        title: String,
        kind: String,
        authors: Vec<String>,
        publisher: Option<String>,
        cover_rel_path: Option<String>,
    }

    let info = sqlx::query_as::<_, EntrySpineInfo>(
        "SELECT title, kind, authors, publisher, cover_rel_path FROM media_entries WHERE id = $1 AND deleted_at IS NULL",
    )
    .bind(entry_id)
    .fetch_optional(&state.pool)
    .await
    .map_err(|e| e.to_string())?
    .ok_or_else(|| "Obra não encontrada".to_string())?;

    let mut parts: Vec<Value> = Vec::new();
    let mut used_web_reference = false;

    // 1. Anexa foto(s) reais da lombada (escolhida pelo usuário OU pesquisada na web)
    if let Some(ref_url) = requested_ref_url {
        if let Some((mime, b64)) = fetch_reference_image_inline(state, ref_url).await {
            used_web_reference = true;
            parts.push(json!({ "inline_data": { "mime_type": mime, "data": b64 } }));
        }
    } else if mode != "cover_generated"
        && (state.config.serper_api_key.is_some() || state.config.brave_search_api_key.is_some())
    {
        if let Ok(candidates) = search_spine_reference_images(
            state,
            &info.title,
            info.publisher.as_deref(),
            &info.kind,
            volume_number,
        )
        .await
        {
            for cand in candidates.iter().take(2) {
                if let Some((mime, b64)) = fetch_reference_image_inline(state, &cand.image_url).await {
                    used_web_reference = true;
                    parts.push(json!({ "inline_data": { "mime_type": mime, "data": b64 } }));
                }
            }
        }
    }

    // 2. Anexa a capa frontal oficial cacheada localmente (como referência visual da paleta/fonte)
    if let Some(ref cover_rel) = info.cover_rel_path {
        let cover_path = state.config.storage_root.join(cover_rel);
        if let Ok(cover_bytes) = tokio::fs::read(&cover_path).await {
            parts.push(json!({
                "inline_data": {
                    "mime_type": "image/webp",
                    "data": BASE64.encode(&cover_bytes)
                }
            }));
        }
    }

    let author_str = info.authors.join(", ");
    let vol_str = volume_number
        .map(|v| format!(" Volume {v}."))
        .unwrap_or_default();
    let prompt = if used_web_reference {
        format!(
            "Reconstruct a clean, completely flat, orthographic front-facing vertical book spine texture for \"{}\" ({}, publisher: {}).{} \
             Use the real book spine photo(s) provided as the primary reference for exact colors, typography, layout, publisher emblem, and artwork, \
             and use the front cover image to match paper texture and color accuracy. \
             Remove all perspective distortion, glare, shadows from fingers/shelves, and surrounding books. \
             Fill the ENTIRE vertical frame edge-to-edge with ONLY the flat spine artwork (no white borders, no 3D angle, no background).",
            info.title,
            if author_str.is_empty() { "unknown author" } else { &author_str },
            info.publisher.as_deref().unwrap_or("standard edition"),
            vol_str,
        )
    } else {
        format!(
            "Design a clean, completely flat, orthographic front-facing vertical book spine texture for \"{}\" ({}).{} \
             Match the exact color palette, paper/cloth texture, typography style, and illustration motifs of the attached front cover image. \
             Include vertical title text, author name, and volume number if applicable. \
             Fill the ENTIRE vertical frame edge-to-edge with ONLY the flat spine artwork (no borders, no 3D angle, no background).",
            info.title,
            if author_str.is_empty() { "unknown author" } else { &author_str },
            vol_str,
        )
    };
    parts.push(json!({ "text": prompt }));

    let model = &state.config.gemini_image_model;
    let url = format!(
        "https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent"
    );

    let resp = state
        .http_client
        .post(&url)
        .timeout(Duration::from_secs(60))
        .header("x-goog-api-key", api_key)
        .json(&json!({
            "contents": [{ "parts": parts }],
            "generationConfig": {
                "responseModalities": ["IMAGE"]
            }
        }))
        .send()
        .await
        .map_err(|e| format!("Erro ao chamar Gemini Image API: {e}"))?;

    if !resp.status().is_success() {
        let status = resp.status();
        let err_txt = resp.text().await.unwrap_or_default();
        return Err(format!("Gemini Image API retornou HTTP {status}: {}", &err_txt[..err_txt.len().min(300)]));
    }

    let body: Value = resp.json().await.map_err(|e| e.to_string())?;
    let generated_b64 = body
        .pointer("/candidates/0/content/parts")
        .and_then(Value::as_array)
        .and_then(|arr| {
            arr.iter().find_map(|p| {
                p.pointer("/inlineData/data")
                    .or_else(|| p.pointer("/inline_data/data"))
                    .and_then(Value::as_str)
            })
        })
        .ok_or_else(|| "Gemini não retornou imagem inline na resposta".to_string())?;

    let raw_img = BASE64
        .decode(generated_b64)
        .map_err(|e| format!("Base64 inválido retornado pelo Gemini: {e}"))?;

    let rel_path = match volume_number {
        Some(vol) => format!("thumbnails/catalog/{entry_id}_vol_{vol}_spine.webp"),
        None => format!("thumbnails/catalog/{entry_id}_spine.webp"),
    };
    let dest = state.config.storage_root.join(&rel_path);

    let (thumbhash, palette) = tokio::task::spawn_blocking(move || -> Result<(String, Value), String> {
        let tmp = TempDirGuard::new("spine")?;
        if let Some(p) = dest.parent() {
            std::fs::create_dir_all(p).map_err(|e| e.to_string())?;
        }
        let img = image::load_from_memory(&raw_img).map_err(|e| e.to_string())?;
        // Mantém resolução nítida vertical para lombada 3D
        let resized = img.resize(320, 1280, FilterType::Triangle);
        let th = compute_thumbhash_base64(&resized);
        let palette = extract_spine_palette(&resized);
        save_lossy_webp_via_tmpfs(&resized, &dest, &tmp.path, 85)?;
        Ok((th, palette))
    })
    .await
    .map_err(|e| format!("Falha ao processar lombada: {e}"))??;

    let spine_source = if used_web_reference {
        "web_reconstructed"
    } else {
        "cover_generated"
    };

    let mut tx = state.pool.begin().await.map_err(|e| e.to_string())?;
    if let Some(vol) = volume_number {
        sqlx::query(
            r#"
            INSERT INTO media_volumes (id, entry_id, volume_number, spine_rel_path, spine_thumbhash, spine_source)
            VALUES ($1, $2, $3, $4, $5, $6)
            ON CONFLICT (entry_id, volume_number) DO UPDATE SET
                spine_rel_path = EXCLUDED.spine_rel_path,
                spine_thumbhash = EXCLUDED.spine_thumbhash,
                spine_source = EXCLUDED.spine_source,
                version = media_volumes.version + 1,
                updated_at = now()
            "#,
        )
        .bind(Uuid::now_v7())
        .bind(entry_id)
        .bind(vol)
        .bind(&rel_path)
        .bind(&thumbhash)
        .bind(spine_source)
        .execute(&mut *tx)
        .await
        .map_err(|e| e.to_string())?;
    } else {
        sqlx::query(
            r#"
            UPDATE media_entries
            SET spine_rel_path = $2,
                spine_thumbhash = $3,
                spine_source = $4,
                spine_style = spine_style || $5,
                version = version + 1,
                updated_at = now()
            WHERE id = $1
            "#,
        )
        .bind(entry_id)
        .bind(&rel_path)
        .bind(&thumbhash)
        .bind(spine_source)
        .bind(&palette)
        .execute(&mut *tx)
        .await
        .map_err(|e| e.to_string())?;
    }

    append_sync_event(
        &mut tx,
        "media_entry",
        entry_id,
        "spine_ready",
        SERVER_OP_SCHEMA_VERSION,
        json!({
            "id": entry_id,
            "volume_number": volume_number,
            "spine_rel_path": rel_path,
            "spine_thumbhash": thumbhash,
            "spine_source": spine_source,
        }),
        None,
    )
    .await
    .map_err(|e| e.to_string())?;

    tx.commit().await.map_err(|e| e.to_string())?;
    Ok(())
}
