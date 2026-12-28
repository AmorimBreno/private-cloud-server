use std::fs::File;
use std::io::Read;
use std::path::{Path, PathBuf};
use std::process::Command;

use base64::engine::general_purpose::STANDARD as BASE64;
use base64::Engine;
use chrono::NaiveDate;
use cloud_core::SERVER_OP_SCHEMA_VERSION;
use image::{DynamicImage, ImageDecoder, ImageReader};
use serde_json::{json, Value};
use uuid::Uuid;

use crate::state::AppState;
use crate::sync_log::append_sync_event;

struct MediaMetaResult {
    blake3_hash: String,
    thumbhash: Option<String>,
    width: Option<i32>,
    height: Option<i32>,
    duration_ms: Option<i64>,
    has_preview: bool,
    has_higher_quality: bool,
    extracted_metadata: Value,
}

/// Processa um arquivo recém-enviado pelo `tusd`:
/// 1. Calcula `BLAKE3` em streaming (memória constante)
/// 2. Extrai orientação EXIF + gera `ThumbHash` + WebP Nível 2 (320p) e Nível 3 (1080p)
///    (ou poster via `ffmpeg` para vídeo / página 1 via `pdftoppm` para PDF)
/// 3. Atualiza `nodes` e publica `sync_event`
pub async fn handle_process_media(state: &AppState, payload: &Value) -> Result<(), String> {
    let node_id = payload
        .get("node_id")
        .and_then(Value::as_str)
        .and_then(|s| Uuid::parse_str(s).ok())
        .ok_or_else(|| "node_id ausente no payload de process_media".to_string())?;

    let row: Option<(Option<String>, Option<String>, String)> = sqlx::query_as(
        "SELECT storage_key, mime_type, name FROM nodes WHERE id = $1 AND deleted_at IS NULL",
    )
    .bind(node_id)
    .fetch_optional(&state.pool)
    .await
    .map_err(|e| e.to_string())?;

    let Some((Some(storage_key), mime_type, name)) = row else {
        return Ok(());
    };

    let _ = sqlx::query("UPDATE nodes SET processing_state = 'processing' WHERE id = $1")
        .bind(node_id)
        .execute(&state.pool)
        .await;

    let file_path = state.config.storage_root.join(&storage_key);
    let thumbs_root = state.config.storage_root.join("thumbnails");
    let mime = mime_type.unwrap_or_else(|| {
        mime_guess::from_path(&name)
            .first_or_octet_stream()
            .essence_str()
            .to_string()
    });

    // Todo processamento CPU/IO pesado roda em `spawn_blocking` fora das worker threads async
    let meta = tokio::task::spawn_blocking(move || {
        process_file_blocking(&file_path, &thumbs_root, &mime)
    })
    .await
    .map_err(|e| format!("Falha no spawn_blocking: {e}"))??;

    let mut tx = state.pool.begin().await.map_err(|e| e.to_string())?;
    sqlx::query(
        r#"
        UPDATE nodes
        SET blake3_hash = $2,
            processing_state = 'ready',
            thumbhash = $3,
            width = $4,
            height = $5,
            duration_ms = $6,
            has_preview = $7,
            has_higher_quality = $8,
            extracted_metadata = extracted_metadata || $9,
            version = version + 1,
            updated_at = now()
        WHERE id = $1
        "#,
    )
    .bind(node_id)
    .bind(&meta.blake3_hash)
    .bind(&meta.thumbhash)
    .bind(meta.width)
    .bind(meta.height)
    .bind(meta.duration_ms)
    .bind(meta.has_preview)
    .bind(meta.has_higher_quality)
    .bind(&meta.extracted_metadata)
    .execute(&mut *tx)
    .await
    .map_err(|e| e.to_string())?;

    append_sync_event(
        &mut tx,
        "node",
        node_id,
        "media_ready",
        SERVER_OP_SCHEMA_VERSION,
        json!({
            "id": node_id,
            "blake3_hash": meta.blake3_hash,
            "processing_state": "ready",
            "thumbhash": meta.thumbhash,
            "width": meta.width,
            "height": meta.height,
            "duration_ms": meta.duration_ms,
            "has_preview": meta.has_preview,
            "has_higher_quality": meta.has_higher_quality,
        }),
        None,
    )
    .await
    .map_err(|e| e.to_string())?;

    tx.commit().await.map_err(|e| e.to_string())?;
    Ok(())
}

fn process_file_blocking(
    file_path: &Path,
    thumbs_root: &Path,
    mime: &str,
) -> Result<MediaMetaResult, String> {
    let blake3_hash = hash_file_blake3(file_path)?;
    let prefix = &blake3_hash[..2];
    let out_dir = thumbs_root.join(prefix).join(&blake3_hash);

    if mime.starts_with("image/") {
        if let Ok(mut img_res) = generate_image_previews(file_path, &out_dir) {
            img_res.blake3_hash = blake3_hash;
            return Ok(img_res);
        }
    } else if mime.starts_with("video/") {
        if let Ok(mut vid_res) = generate_video_poster(file_path, &out_dir) {
            vid_res.blake3_hash = blake3_hash;
            return Ok(vid_res);
        }
    } else if mime == "application/pdf" {
        if let Ok(mut pdf_res) = generate_pdf_cover(file_path, &out_dir) {
            pdf_res.blake3_hash = blake3_hash;
            return Ok(pdf_res);
        }
    }

    Ok(MediaMetaResult {
        blake3_hash,
        thumbhash: None,
        width: None,
        height: None,
        duration_ms: None,
        has_preview: false,
        has_higher_quality: false,
        extracted_metadata: json!({}),
    })
}

fn hash_file_blake3(path: &Path) -> Result<String, String> {
    let mut file = File::open(path).map_err(|e| format!("Falha ao abrir arquivo para hash: {e}"))?;
    let mut hasher = blake3::Hasher::new();
    let mut buf = vec![0u8; 256 * 1024];
    loop {
        let n = file.read(&mut buf).map_err(|e| format!("Erro de leitura: {e}"))?;
        if n == 0 {
            break;
        }
        hasher.update(&buf[..n]);
    }
    Ok(hasher.finalize().to_hex().to_string())
}

fn generate_image_previews(file_path: &Path, out_dir: &Path) -> Result<MediaMetaResult, String> {
    let reader = ImageReader::open(file_path)
        .map_err(|e| e.to_string())?
        .with_guessed_format()
        .map_err(|e| e.to_string())?;

    let mut decoder = reader.into_decoder().map_err(|e| e.to_string())?;
    let orientation = decoder.orientation().ok();
    let mut img = DynamicImage::from_decoder(decoder).map_err(|e| e.to_string())?;
    if let Some(orient) = orientation {
        img.apply_orientation(orient);
    }

    let width = img.width() as i32;
    let height = img.height() as i32;
    let has_higher_quality = width.max(height) > 1920;

    std::fs::create_dir_all(out_dir).map_err(|e| e.to_string())?;

    // Nível 1: ThumbHash (~25 bytes -> base64 no Postgres)
    let th_base64 = compute_thumbhash_base64(&img);

    // Nível 2: thumb 320px WebP
    let thumb_img = img.thumbnail(320, 320);
    save_lossy_webp(&thumb_img, &out_dir.join("thumb.webp"), 78)?;

    // Nível 3: preview 1920px (1080p) WebP
    let preview_img = if has_higher_quality {
        img.thumbnail(1920, 1920)
    } else {
        img
    };
    save_lossy_webp(&preview_img, &out_dir.join("preview.webp"), 82)?;

    Ok(MediaMetaResult {
        blake3_hash: String::new(),
        thumbhash: Some(th_base64),
        width: Some(width),
        height: Some(height),
        duration_ms: None,
        has_preview: true,
        has_higher_quality,
        extracted_metadata: json!({ "width": width, "height": height }),
    })
}

fn generate_video_poster(file_path: &Path, out_dir: &Path) -> Result<MediaMetaResult, String> {
    std::fs::create_dir_all(out_dir).map_err(|e| e.to_string())?;
    let tmp_png = out_dir.join("poster_tmp.png");

    let status = Command::new("ffmpeg")
        .args(["-y", "-ss", "00:00:01", "-i"])
        .arg(file_path)
        .args(["-frames:v", "1", "-q:v", "2"])
        .arg(&tmp_png)
        .status()
        .map_err(|e| format!("ffmpeg indisponível: {e}"))?;

    if !status.success() || !tmp_png.is_file() {
        return Err("Falha ao extrair frame de vídeo com ffmpeg".to_string());
    }

    let res = generate_image_previews(&tmp_png, out_dir);
    let _ = std::fs::remove_file(&tmp_png);
    let mut meta = res?;
    meta.has_higher_quality = true;
    Ok(meta)
}

/// Gera miniatura APENAS da página 1 de PDFs (evita sobrecarregar a CPU do notebook em livros longos).
fn generate_pdf_cover(file_path: &Path, out_dir: &Path) -> Result<MediaMetaResult, String> {
    std::fs::create_dir_all(out_dir).map_err(|e| e.to_string())?;
    let prefix_out = out_dir.join("pdf_p1_tmp");

    let status = Command::new("pdftoppm")
        .args(["-png", "-f", "1", "-l", "1", "-r", "120", "-singlefile"])
        .arg(file_path)
        .arg(&prefix_out)
        .status()
        .map_err(|e| format!("pdftoppm indisponível: {e}"))?;

    let rendered_png = PathBuf::from(format!("{}.png", prefix_out.display()));
    if !status.success() || !rendered_png.is_file() {
        return Err("Falha ao renderizar capa de PDF com pdftoppm".to_string());
    }

    let res = generate_image_previews(&rendered_png, out_dir);
    let _ = std::fs::remove_file(&rendered_png);
    let mut meta = res?;
    meta.has_higher_quality = false;
    Ok(meta)
}

fn compute_thumbhash_base64(img: &DynamicImage) -> String {
    let small = img.thumbnail(100, 100);
    let rgba = small.to_rgba8();
    let hash_bytes =
        thumbhash::rgba_to_thumb_hash(rgba.width() as usize, rgba.height() as usize, rgba.as_raw());
    BASE64.encode(hash_bytes)
}

/// Salva WebP lossy compacto via `cwebp` (instalado no Dockerfile) com fallback nativo do crate `image`.
fn save_lossy_webp(img: &DynamicImage, dest: &Path, quality: u8) -> Result<(), String> {
    let tmp_png = dest.with_extension("tmp.png");
    img.save(&tmp_png).map_err(|e| e.to_string())?;

    let cwebp_ok = Command::new("cwebp")
        .args(["-quiet", "-q", &quality.to_string()])
        .arg(&tmp_png)
        .arg("-o")
        .arg(dest)
        .status()
        .map(|s| s.success())
        .unwrap_or(false);

    let _ = std::fs::remove_file(&tmp_png);

    if !cwebp_ok {
        img.save_with_format(dest, image::ImageFormat::WebP)
            .map_err(|e| format!("Falha ao salvar WebP fallback: {e}"))?;
    }
    Ok(())
}

/// Importa capa local + temporadas/episódios do MyAnimeList (Jikan v4) ou TMDB v3 de forma assíncrona.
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

    // 1. Baixa e converte capa para WebP local em /mnt/storage/thumbnails/catalog/
    if let Some(cover_url) = payload.get("cover_url").and_then(Value::as_str) {
        if let Ok(resp) = state.http_client.get(cover_url).send().await {
            if resp.status().is_success() {
                if let Ok(bytes) = resp.bytes().await {
                    let rel_path = format!("thumbnails/catalog/{entry_id}.webp");
                    let dest = state.config.storage_root.join(&rel_path);
                    let raw = bytes.to_vec();
                    let th = tokio::task::spawn_blocking(move || -> Result<String, String> {
                        if let Some(p) = dest.parent() {
                            std::fs::create_dir_all(p).map_err(|e| e.to_string())?;
                        }
                        let img = image::load_from_memory(&raw).map_err(|e| e.to_string())?;
                        let th = compute_thumbhash_base64(&img);
                        let resized = img.thumbnail(480, 720);
                        save_lossy_webp(&resized, &dest, 80)?;
                        Ok(th)
                    })
                    .await
                    .ok()
                    .and_then(Result::ok);

                    if let Some(thumbhash) = th {
                        let _ = sqlx::query(
                            "UPDATE media_entries SET cover_rel_path = $2, cover_thumbhash = $3, updated_at = now() WHERE id = $1",
                        )
                        .bind(entry_id)
                        .bind(&rel_path)
                        .bind(&thumbhash)
                        .execute(&state.pool)
                        .await;
                    }
                }
            }
        }
    }

    // 2. Importa lista de episódios paginada do Jikan/MAL respeitando rate limit global
    if provider == "mal" && kind == "anime" {
        if let Some(mal_id) = external_id {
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
                        .execute(&state.pool)
                        .await;
                    }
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
    }

    // 3. Importa temporadas e episódios em pt-BR do TMDB para séries
    if provider == "tmdb" && kind == "series" {
        if let (Some(tmdb_id), Some(api_key)) = (external_id, state.config.tmdb_api_key.as_deref()) {
            let tv_resp = state
                .http_client
                .get(format!("https://api.themoviedb.org/3/tv/{tmdb_id}"))
                .query(&[("api_key", api_key), ("language", "pt-BR")])
                .send()
                .await
                .map_err(|e| format!("TMDB erro: {e}"))?;

            if tv_resp.status().is_success() {
                let tv_body: Value = tv_resp.json().await.map_err(|e| e.to_string())?;
                let total_seasons = tv_body
                    .get("number_of_seasons")
                    .and_then(Value::as_i64)
                    .map(|v| v as i32);
                let total_episodes = tv_body
                    .get("number_of_episodes")
                    .and_then(Value::as_i64)
                    .map(|v| v as i32);

                let _ = sqlx::query(
                    "UPDATE media_entries SET total_seasons = COALESCE($2, total_seasons), total_episodes = COALESCE($3, total_episodes), last_synced_external_at = now() WHERE id = $1",
                )
                .bind(entry_id)
                .bind(total_seasons)
                .bind(total_episodes)
                .execute(&state.pool)
                .await;

                if let Some(seasons) = tv_body.get("seasons").and_then(Value::as_array) {
                    for s in seasons {
                        let season_num = s.get("season_number").and_then(Value::as_i64).unwrap_or(0) as i32;
                        if season_num <= 0 {
                            continue;
                        }
                        let season_name = s
                            .get("name")
                            .and_then(Value::as_str)
                            .unwrap_or("Temporada")
                            .to_string();
                        let ep_count = s.get("episode_count").and_then(Value::as_i64).map(|v| v as i32);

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
                                    for ep in eps {
                                        let Some(ep_num) = ep.get("episode_number").and_then(Value::as_i64) else {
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

                                        let _ = sqlx::query(
                                            r#"
                                            INSERT INTO media_episodes (id, entry_id, season_number, episode_number, title, synopsis, aired_at)
                                            VALUES ($1, $2, $3, $4, $5, $6, $7)
                                            ON CONFLICT (entry_id, season_number, episode_number) DO UPDATE SET
                                                title = EXCLUDED.title,
                                                synopsis = EXCLUDED.synopsis,
                                                aired_at = EXCLUDED.aired_at
                                            "#,
                                        )
                                        .bind(Uuid::now_v7())
                                        .bind(entry_id)
                                        .bind(season_num)
                                        .bind(ep_num as i32)
                                        .bind(&ep_title)
                                        .bind(&ep_overview)
                                        .bind(aired)
                                        .execute(&state.pool)
                                        .await;
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    Ok(())
}
