use std::fs::File;
use std::io::{Cursor, Read, Write};
use std::path::{Path, PathBuf};
use std::process::Command;

use base64::engine::general_purpose::STANDARD as BASE64;
use base64::Engine;
use chrono::NaiveDate;
use cloud_core::SERVER_OP_SCHEMA_VERSION;
use image::imageops::FilterType;
use image::{DynamicImage, ImageDecoder, ImageReader, Limits};
use serde_json::{json, Value};
use sqlx::FromRow;
use uuid::Uuid;

use crate::state::AppState;
use crate::sync_log::append_sync_event;

const SINGLE_READ_THRESHOLD_BYTES: u64 = 32 * 1024 * 1024; // 32 MiB
const MAX_COVER_DOWNLOAD_BYTES: usize = 5 * 1024 * 1024; // 5 MiB

/// Diretório temporário exclusivo por job dentro de `/tmp` (`tmpfs` em RAM) com limpeza garantida no `Drop`.
struct TempDirGuard {
    path: PathBuf,
}

impl TempDirGuard {
    fn new(prefix: &str) -> Result<Self, String> {
        let path = std::env::temp_dir().join(format!("{prefix}-{}", Uuid::now_v7()));
        std::fs::create_dir_all(&path)
            .map_err(|e| format!("Falha ao criar temp dir em /tmp: {e}"))?;
        Ok(Self { path })
    }
}

impl Drop for TempDirGuard {
    fn drop(&mut self) {
        let _ = std::fs::remove_dir_all(&self.path);
    }
}

struct MediaMetaResult {
    blake3_hash: String,
    thumbhash: Option<String>,
    width: Option<i32>,
    height: Option<i32>,
    duration_ms: Option<i64>,
    page_count: Option<i32>,
    has_preview: bool,
    has_higher_quality: bool,
    extracted_metadata: Value,
}

#[derive(Debug, FromRow)]
struct DedupSourceRow {
    thumbhash: Option<String>,
    width: Option<i32>,
    height: Option<i32>,
    duration_ms: Option<i64>,
    page_count: Option<i32>,
    has_preview: bool,
    has_higher_quality: bool,
    extracted_metadata: Value,
}

/// Processa arquivo enviado pelo `tusd` com:
/// - Leitura única em memória para arquivos <= 32 MiB (evita dupla leitura com MergerFS `dropcacheonclose`)
/// - Deduplicação imediata por `blake3_hash` (pula 100% decode/ffmpeg/pdftoppm em arquivos repetidos!)
/// - Temporários exclusivamente em `/tmp` (`tmpfs` RAM) via RAII `TempDirGuard`
/// - Cascata 48MP -> 1920 -> 320 -> 100 + PPM direto para `cwebp` (zero encode PNG!)
/// - Extração real de `ffprobe` (`duration_ms`) e `pdfinfo` (`page_count`)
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

    // Passo 1: Hash BLAKE3 (mantém bytes em memória se <= 32 MiB e imagem para evitar 2a leitura no HD)
    let file_path_hash = file_path.clone();
    let preload_for_image = mime.starts_with("image/");
    let (blake3_hash, preloaded_bytes) = tokio::task::spawn_blocking(move || {
        hash_and_maybe_preload(&file_path_hash, preload_for_image)
    })
    .await
    .map_err(|e| format!("Falha no spawn_blocking hash: {e}"))??;

    // Passo 2: Deduplicação por `blake3_hash` (se já existir preview pronto, pula 100% do decode!)
    let existing_dedup = sqlx::query_as::<_, DedupSourceRow>(
        r#"
        SELECT thumbhash, width, height, duration_ms, page_count,
               has_preview, has_higher_quality, extracted_metadata
        FROM nodes
        WHERE blake3_hash = $1
          AND processing_state = 'ready'
          AND id <> $2
        LIMIT 1
        "#,
    )
    .bind(&blake3_hash)
    .bind(node_id)
    .fetch_optional(&state.pool)
    .await
    .map_err(|e| e.to_string())?;

    let prefix = &blake3_hash[..2];
    let thumb_out_dir = thumbs_root.join(prefix).join(&blake3_hash);
    let thumb_exists = thumb_out_dir.join("thumb.webp").is_file();

    let meta = if let Some(dup) = existing_dedup.filter(|d| !d.has_preview || thumb_exists) {
        MediaMetaResult {
            blake3_hash,
            thumbhash: dup.thumbhash,
            width: dup.width,
            height: dup.height,
            duration_ms: dup.duration_ms,
            page_count: dup.page_count,
            has_preview: dup.has_preview,
            has_higher_quality: dup.has_higher_quality,
            extracted_metadata: dup.extracted_metadata,
        }
    } else {
        let b3_clone = blake3_hash.clone();
        tokio::task::spawn_blocking(move || {
            process_media_blocking(&file_path, &thumb_out_dir, &mime, b3_clone, preloaded_bytes)
        })
        .await
        .map_err(|e| format!("Falha no spawn_blocking media: {e}"))??
    };

    let mut tx = state.pool.begin().await.map_err(|e| e.to_string())?;
    let new_version: i64 = sqlx::query_scalar(
        r#"
        UPDATE nodes
        SET blake3_hash = $2,
            processing_state = 'ready',
            thumbhash = $3,
            width = $4,
            height = $5,
            duration_ms = $6,
            page_count = $7,
            has_preview = $8,
            has_higher_quality = $9,
            extracted_metadata = extracted_metadata || $10,
            version = version + 1,
            updated_at = now()
        WHERE id = $1
        RETURNING version
        "#,
    )
    .bind(node_id)
    .bind(&meta.blake3_hash)
    .bind(&meta.thumbhash)
    .bind(meta.width)
    .bind(meta.height)
    .bind(meta.duration_ms)
    .bind(meta.page_count)
    .bind(meta.has_preview)
    .bind(meta.has_higher_quality)
    .bind(&meta.extracted_metadata)
    .fetch_one(&mut *tx)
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
            "page_count": meta.page_count,
            "has_preview": meta.has_preview,
            "has_higher_quality": meta.has_higher_quality,
            "version": new_version,
        }),
        None,
    )
    .await
    .map_err(|e| e.to_string())?;

    tx.commit().await.map_err(|e| e.to_string())?;
    Ok(())
}

fn hash_and_maybe_preload(path: &Path, preload_small: bool) -> Result<(String, Option<Vec<u8>>), String> {
    let meta = std::fs::metadata(path).map_err(|e| format!("Falha ao ler metadata: {e}"))?;
    if preload_small && meta.len() <= SINGLE_READ_THRESHOLD_BYTES {
        let bytes = std::fs::read(path).map_err(|e| format!("Falha ao ler arquivo: {e}"))?;
        let hash = blake3::hash(&bytes).to_hex().to_string();
        return Ok((hash, Some(bytes)));
    }

    let mut file = File::open(path).map_err(|e| format!("Falha ao abrir arquivo para hash: {e}"))?;
    let mut hasher = blake3::Hasher::new();
    let mut buf = vec![0u8; 512 * 1024]; // 512 KiB streaming buffer
    loop {
        let n = file.read(&mut buf).map_err(|e| format!("Erro de leitura: {e}"))?;
        if n == 0 {
            break;
        }
        hasher.update(&buf[..n]);
    }
    Ok((hasher.finalize().to_hex().to_string(), None))
}

fn process_media_blocking(
    file_path: &Path,
    out_dir: &Path,
    mime: &str,
    blake3_hash: String,
    preloaded_bytes: Option<Vec<u8>>,
) -> Result<MediaMetaResult, String> {
    let tmp = TempDirGuard::new("media")?;

    if mime.starts_with("image/") {
        match generate_image_previews(file_path, out_dir, &tmp.path, preloaded_bytes.as_deref()) {
            Ok(mut img_res) => {
                img_res.blake3_hash = blake3_hash;
                return Ok(img_res);
            }
            Err(err) => {
                tracing::warn!(path = %file_path.display(), error = %err, "Falha ao gerar preview de imagem");
            }
        }
    } else if mime.starts_with("video/") {
        match generate_video_poster(file_path, out_dir, &tmp.path) {
            Ok(mut vid_res) => {
                vid_res.blake3_hash = blake3_hash;
                return Ok(vid_res);
            }
            Err(err) => {
                tracing::warn!(path = %file_path.display(), error = %err, "Falha ao gerar poster de vídeo");
            }
        }
    } else if mime == "application/pdf" {
        match generate_pdf_cover(file_path, out_dir, &tmp.path) {
            Ok(mut pdf_res) => {
                pdf_res.blake3_hash = blake3_hash;
                return Ok(pdf_res);
            }
            Err(err) => {
                tracing::warn!(path = %file_path.display(), error = %err, "Falha ao gerar capa de PDF");
            }
        }
    }

    Ok(MediaMetaResult {
        blake3_hash,
        thumbhash: None,
        width: None,
        height: None,
        duration_ms: None,
        page_count: None,
        has_preview: false,
        has_higher_quality: false,
        extracted_metadata: json!({}),
    })
}

fn image_decode_limits() -> Limits {
    let mut limits = Limits::default();
    limits.max_image_width = Some(24_000);
    limits.max_image_height = Some(24_000);
    limits.max_alloc = Some(256 * 1024 * 1024); // Proteção contra decompression bombs / OOM
    limits
}

/// Decodifica com `Limits`, aplica cascata 48MP -> 1920 -> 320 -> 100 (drop imediato da imagem full)
/// e grava WebP via PPM em `/tmp` (RAM) -> `cwebp` -> rename atômico em `out_dir`.
fn generate_image_previews(
    file_path: &Path,
    out_dir: &Path,
    tmp_dir: &Path,
    preloaded: Option<&[u8]>,
) -> Result<MediaMetaResult, String> {
    let (mut img, orientation) = if let Some(bytes) = preloaded {
        let mut reader = ImageReader::new(Cursor::new(bytes))
            .with_guessed_format()
            .map_err(|e| e.to_string())?;
        reader.limits(image_decode_limits());
        let mut decoder = reader.into_decoder().map_err(|e| e.to_string())?;
        let orient = decoder.orientation().ok();
        let decoded = DynamicImage::from_decoder(decoder).map_err(|e| e.to_string())?;
        (decoded, orient)
    } else {
        let mut reader = ImageReader::open(file_path)
            .map_err(|e| e.to_string())?
            .with_guessed_format()
            .map_err(|e| e.to_string())?;
        reader.limits(image_decode_limits());
        let mut decoder = reader.into_decoder().map_err(|e| e.to_string())?;
        let orient = decoder.orientation().ok();
        let decoded = DynamicImage::from_decoder(decoder).map_err(|e| e.to_string())?;
        (decoded, orient)
    };

    if let Some(orient) = orientation {
        img.apply_orientation(orient);
    }

    let width = img.width() as i32;
    let height = img.height() as i32;
    let has_higher_quality = width.max(height) > 1920;

    // Cascata rápida: 4K/48MP -> preview 1920px (Triangle) -> drop imediato da imagem gigante!
    let preview_img = if has_higher_quality {
        img.resize(1920, 1920, FilterType::Triangle)
    } else {
        img
    };

    // 1920px -> thumb 320px (muito mais rápido que redimensionar a imagem 4K de novo)
    let thumb_img = preview_img.resize(320, 320, FilterType::Triangle);

    // 320px -> ThumbHash 100px
    let th_base64 = compute_thumbhash_base64(&thumb_img);

    std::fs::create_dir_all(out_dir).map_err(|e| e.to_string())?;
    save_lossy_webp_via_tmpfs(&thumb_img, &out_dir.join("thumb.webp"), tmp_dir, 78)?;
    save_lossy_webp_via_tmpfs(&preview_img, &out_dir.join("preview.webp"), tmp_dir, 82)?;

    Ok(MediaMetaResult {
        blake3_hash: String::new(),
        thumbhash: Some(th_base64),
        width: Some(width),
        height: Some(height),
        duration_ms: None,
        page_count: None,
        has_preview: true,
        has_higher_quality,
        extracted_metadata: json!({ "width": width, "height": height }),
    })
}

fn probe_video_metadata(file_path: &Path) -> (Option<i64>, Option<i32>, Option<i32>, Value) {
    let output = Command::new("ffprobe")
        .args([
            "-v",
            "quiet",
            "-print_format",
            "json",
            "-show_format",
            "-show_streams",
        ])
        .arg(file_path)
        .output();

    let Ok(out) = output else {
        return (None, None, None, json!({}));
    };
    if !out.status.success() {
        return (None, None, None, json!({}));
    }
    let Ok(parsed) = serde_json::from_slice::<Value>(&out.stdout) else {
        return (None, None, None, json!({}));
    };

    let duration_ms = parsed
        .pointer("/format/duration")
        .and_then(Value::as_str)
        .and_then(|s| s.parse::<f64>().ok())
        .map(|sec| (sec * 1000.0).round() as i64);

    let video_stream = parsed
        .get("streams")
        .and_then(Value::as_array)
        .and_then(|arr| arr.iter().find(|s| s.get("codec_type").and_then(Value::as_str) == Some("video")));

    let width = video_stream
        .and_then(|s| s.get("width"))
        .and_then(Value::as_i64)
        .map(|v| v as i32);
    let height = video_stream
        .and_then(|s| s.get("height"))
        .and_then(Value::as_i64)
        .map(|v| v as i32);
    let codec = video_stream
        .and_then(|s| s.get("codec_name"))
        .and_then(Value::as_str)
        .unwrap_or("unknown");

    let extra = json!({
        "duration_ms": duration_ms,
        "width": width,
        "height": height,
        "video_codec": codec,
    });
    (duration_ms, width, height, extra)
}

fn generate_video_poster(
    file_path: &Path,
    out_dir: &Path,
    tmp_dir: &Path,
) -> Result<MediaMetaResult, String> {
    let (duration_ms, orig_w, orig_h, extra) = probe_video_metadata(file_path);

    // Seek inteligente: min(1.0s, 10% da duração) para não falhar em clipes < 1s
    let seek_secs = duration_ms
        .map(|ms| ((ms as f64 / 1000.0) * 0.1).clamp(0.0, 1.0))
        .unwrap_or(0.5);
    let seek_str = format!("{seek_secs:.2}");

    let tmp_poster = tmp_dir.join("poster.png");
    let run_ffmpeg = |ss: &str| -> bool {
        Command::new("ffmpeg")
            .args(["-y", "-threads", "1", "-ss", ss, "-i"])
            .arg(file_path)
            .args(["-frames:v", "1", "-q:v", "2"])
            .arg(&tmp_poster)
            .status()
            .map(|s| s.success() && tmp_poster.is_file())
            .unwrap_or(false)
    };

    if !run_ffmpeg(&seek_str) && !run_ffmpeg("0") {
        return Err("Falha ao extrair frame de vídeo com ffmpeg".to_string());
    }

    let mut meta = generate_image_previews(&tmp_poster, out_dir, tmp_dir, None)?;
    meta.duration_ms = duration_ms;
    if orig_w.is_some() {
        meta.width = orig_w;
    }
    if orig_h.is_some() {
        meta.height = orig_h;
    }
    meta.has_higher_quality = true;
    meta.extracted_metadata = extra;
    Ok(meta)
}

fn probe_pdf_page_count(file_path: &Path) -> Option<i32> {
    let out = Command::new("pdfinfo").arg(file_path).output().ok()?;
    if !out.status.success() {
        return None;
    }
    let text = String::from_utf8_lossy(&out.stdout);
    for line in text.lines() {
        if let Some(rest) = line.strip_prefix("Pages:") {
            if let Ok(n) = rest.trim().parse::<i32>() {
                return Some(n);
            }
        }
    }
    None
}

/// Extrai `page_count` via `pdfinfo` e renderiza APENAS a página 1 em `/tmp` (RAM).
fn generate_pdf_cover(
    file_path: &Path,
    out_dir: &Path,
    tmp_dir: &Path,
) -> Result<MediaMetaResult, String> {
    let page_count = probe_pdf_page_count(file_path);
    let prefix_out = tmp_dir.join("pdf_p1");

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

    let mut meta = generate_image_previews(&rendered_png, out_dir, tmp_dir, None)?;
    meta.page_count = page_count;
    meta.has_higher_quality = false;
    meta.extracted_metadata = json!({ "page_count": page_count });
    Ok(meta)
}

fn compute_thumbhash_base64(img: &DynamicImage) -> String {
    let small = img.resize(100, 100, FilterType::Triangle);
    let rgba = small.to_rgba8();
    let hash_bytes =
        thumbhash::rgba_to_thumb_hash(rgba.width() as usize, rgba.height() as usize, rgba.as_raw());
    BASE64.encode(hash_bytes)
}

/// Grava imagem como PPM bruto (`P6`) em `/tmp` (RAM — zero compressão zlib PNG!),
/// converte com `cwebp -m 4` em `/tmp` e move/copia atomicamente para o destino no storage.
fn save_lossy_webp_via_tmpfs(
    img: &DynamicImage,
    dest: &Path,
    tmp_dir: &Path,
    quality: u8,
) -> Result<(), String> {
    let unique = Uuid::now_v7();
    let tmp_ppm = tmp_dir.join(format!("{unique}.ppm"));
    let tmp_webp = tmp_dir.join(format!("{unique}.webp"));

    let rgb = img.to_rgb8();
    {
        let mut f = File::create(&tmp_ppm).map_err(|e| e.to_string())?;
        write!(f, "P6\n{} {}\n255\n", rgb.width(), rgb.height()).map_err(|e| e.to_string())?;
        f.write_all(rgb.as_raw()).map_err(|e| e.to_string())?;
    }

    let cwebp_ok = Command::new("cwebp")
        .args(["-quiet", "-m", "4", "-q", &quality.to_string()])
        .arg(&tmp_ppm)
        .arg("-o")
        .arg(&tmp_webp)
        .status()
        .map(|s| s.success() && tmp_webp.is_file())
        .unwrap_or(false);

    let _ = std::fs::remove_file(&tmp_ppm);

    let final_bytes = if cwebp_ok {
        std::fs::read(&tmp_webp).map_err(|e| e.to_string())?
    } else {
        // Fallback raro caso cwebp não esteja presente
        let fallback_path = tmp_dir.join(format!("{unique}_fb.webp"));
        img.save_with_format(&fallback_path, image::ImageFormat::WebP)
            .map_err(|e| format!("Falha ao salvar WebP fallback: {e}"))?;
        std::fs::read(&fallback_path).map_err(|e| e.to_string())?
    };

    // Escrita atômica no storage final (evita leitores enxergarem WebP pela metade)
    let dest_tmp = dest.with_extension(format!("{unique}.tmp"));
    std::fs::write(&dest_tmp, &final_bytes).map_err(|e| e.to_string())?;
    std::fs::rename(&dest_tmp, dest).map_err(|e| {
        let _ = std::fs::remove_file(&dest_tmp);
        e.to_string()
    })?;
    Ok(())
}

fn is_allowed_cover_url(url: &str) -> bool {
    let lower = url.to_ascii_lowercase();
    lower.starts_with("https://cdn.myanimelist.net/")
        || lower.starts_with("https://image.tmdb.org/")
        || lower.starts_with("https://s4.anilist.co/")
}

/// Importa capa local + temporadas/episódios do MyAnimeList (Jikan v4) ou TMDB v3
/// e publica `sync_event` ao finalizar para sincronizar os clientes offline.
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

    // 1. Baixa capa validando domínio permitido e limite de 5 MiB (anti-SSRF / anti-OOM)
    if let Some(cover_url) = payload.get("cover_url").and_then(Value::as_str) {
        if is_allowed_cover_url(cover_url) {
            if let Ok(resp) = state.http_client.get(cover_url).send().await {
                let within_limit = resp
                    .content_length()
                    .is_none_or(|len| len as usize <= MAX_COVER_DOWNLOAD_BYTES);
                if resp.status().is_success() && within_limit {
                    if let Ok(bytes) = resp.bytes().await {
                        if bytes.len() <= MAX_COVER_DOWNLOAD_BYTES {
                            let rel_path = format!("thumbnails/catalog/{entry_id}.webp");
                            let dest = state.config.storage_root.join(&rel_path);
                            let raw = bytes.to_vec();
                            let th = tokio::task::spawn_blocking(move || -> Result<String, String> {
                                let tmp = TempDirGuard::new("cover")?;
                                if let Some(p) = dest.parent() {
                                    std::fs::create_dir_all(p).map_err(|e| e.to_string())?;
                                }
                                let img = image::load_from_memory(&raw).map_err(|e| e.to_string())?;
                                let resized = img.resize(480, 720, FilterType::Triangle);
                                let th = compute_thumbhash_base64(&resized);
                                save_lossy_webp_via_tmpfs(&resized, &dest, &tmp.path, 80)?;
                                Ok(th)
                            })
                            .await
                            .ok()
                            .and_then(Result::ok);

                            if let Some(thumbhash) = th {
                                let _ = sqlx::query(
                                    "UPDATE media_entries SET cover_rel_path = $2, cover_thumbhash = $3, version = version + 1, updated_at = now() WHERE id = $1",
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
        }
    }

    // 2. Importa episódios paginados da Jikan/MAL respeitando rate limit global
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
                    "UPDATE media_entries SET total_seasons = COALESCE($2, total_seasons), total_episodes = COALESCE($3, total_episodes), last_synced_external_at = now(), version = version + 1 WHERE id = $1",
                )
                .bind(entry_id)
                .bind(total_seasons)
                .bind(total_episodes)
                .execute(&state.pool)
                .await;

                if let Some(seasons) = tv_body.get("seasons").and_then(Value::as_array) {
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
                                        let Some(ep_num) =
                                            ep.get("episode_number").and_then(Value::as_i64)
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
                                            .and_then(|d| {
                                                NaiveDate::parse_from_str(d, "%Y-%m-%d").ok()
                                            });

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
        }
    }

    // Publica sync_event notificando clientes offline que capa/episódios foram atualizados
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
