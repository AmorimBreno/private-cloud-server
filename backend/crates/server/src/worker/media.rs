use std::fs::File;
use std::io::{BufReader, Cursor, Read, Write};
use std::path::{Path, PathBuf};
use std::process::Command;

use base64::engine::general_purpose::STANDARD as BASE64;
use base64::Engine;
use chrono::{DateTime, NaiveDate, NaiveDateTime, Utc};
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
    preview_size_bytes: Option<i64>,
    thumb_size_bytes: Option<i64>,
    taken_at: Option<DateTime<Utc>>,
    gps_lat: Option<f64>,
    gps_lng: Option<f64>,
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
    preview_size_bytes: Option<i64>,
    thumb_size_bytes: Option<i64>,
    taken_at: Option<DateTime<Utc>>,
    gps_lat: Option<f64>,
    gps_lng: Option<f64>,
    location_name: Option<String>,
    has_preview: bool,
    has_higher_quality: bool,
    extracted_metadata: Value,
}

struct ExifExtracted {
    taken_at: Option<DateTime<Utc>>,
    gps_lat: Option<f64>,
    gps_lng: Option<f64>,
    camera: Option<String>,
    extra: Value,
}

/// Processa arquivo enviado pelo `tusd` com:
/// - Leitura única em memória para arquivos <= 32 MiB (evita dupla leitura com MergerFS `dropcacheonclose`)
/// - Deduplicação imediata por `blake3_hash` (pula 100% decode/ffmpeg/pdftoppm em arquivos repetidos!)
/// - Temporários exclusivamente em `/tmp` (`tmpfs` RAM) via RAII `TempDirGuard`
/// - Cascata 48MP -> 1920 -> 320 -> 100 + PPM direto para `cwebp` + tamanho exato de `preview.webp`
/// - Extração pura em Rust de EXIF (`taken_at`, GPS, câmera) + `ffprobe` (`duration_ms`) + `pdfinfo` (`page_count`)
/// - Reverse geocoding desacoplado em job `reverse_geocode_node` no catalog_worker (zero rede neste pipeline!)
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
               preview_size_bytes, thumb_size_bytes, taken_at, gps_lat, gps_lng, location_name,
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

    let mut inherited_location: Option<String> = None;
    let meta = if let Some(dup) = existing_dedup.filter(|d| !d.has_preview || thumb_exists) {
        inherited_location = dup.location_name;
        MediaMetaResult {
            blake3_hash,
            thumbhash: dup.thumbhash,
            width: dup.width,
            height: dup.height,
            duration_ms: dup.duration_ms,
            page_count: dup.page_count,
            preview_size_bytes: dup.preview_size_bytes,
            thumb_size_bytes: dup.thumb_size_bytes,
            taken_at: dup.taken_at,
            gps_lat: dup.gps_lat,
            gps_lng: dup.gps_lng,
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
            preview_size_bytes = $8,
            thumb_size_bytes = $9,
            taken_at = COALESCE($10, taken_at),
            gps_lat = COALESCE($11, gps_lat),
            gps_lng = COALESCE($12, gps_lng),
            location_name = COALESCE($13, location_name),
            has_preview = $14,
            has_higher_quality = $15,
            extracted_metadata = extracted_metadata || $16,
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
    .bind(meta.preview_size_bytes)
    .bind(meta.thumb_size_bytes)
    .bind(meta.taken_at)
    .bind(meta.gps_lat)
    .bind(meta.gps_lng)
    .bind(&inherited_location)
    .bind(meta.has_preview)
    .bind(meta.has_higher_quality)
    .bind(&meta.extracted_metadata)
    .fetch_one(&mut *tx)
    .await
    .map_err(|e| e.to_string())?;

    // Se extraiu GPS e ainda não tem location_name, enfileira reverse geocoding no worker de rede
    let enqueue_geocode =
        meta.gps_lat.is_some() && meta.gps_lng.is_some() && inherited_location.is_none();
    if let (Some(lat), Some(lng)) = (meta.gps_lat, meta.gps_lng) {
        if enqueue_geocode {
            let _ = sqlx::query(
                "INSERT INTO media_jobs (id, job_type, payload, priority) VALUES ($1, 'reverse_geocode_node', $2, 110)",
            )
            .bind(Uuid::now_v7())
            .bind(json!({ "node_id": node_id, "lat": lat, "lng": lng }))
            .execute(&mut *tx)
            .await;
        }
    }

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
            "preview_size_bytes": meta.preview_size_bytes,
            "thumb_size_bytes": meta.thumb_size_bytes,
            "taken_at": meta.taken_at,
            "gps_lat": meta.gps_lat,
            "gps_lng": meta.gps_lng,
            "location_name": inherited_location,
            "has_preview": meta.has_preview,
            "has_higher_quality": meta.has_higher_quality,
            "version": new_version,
        }),
        None,
    )
    .await
    .map_err(|e| e.to_string())?;

    tx.commit().await.map_err(|e| e.to_string())?;
    if enqueue_geocode {
        state.notify_catalog_worker();
    }
    Ok(())
}

/// Converte GPS EXIF em nome legível (ex.: "Parque Ibirapuera · São Paulo, SP") com cache de 180 dias.
pub async fn handle_reverse_geocode_node(state: &AppState, payload: &Value) -> Result<(), String> {
    let node_id = payload
        .get("node_id")
        .and_then(Value::as_str)
        .and_then(|s| Uuid::parse_str(s).ok())
        .ok_or_else(|| "node_id ausente em reverse_geocode_node".to_string())?;
    let lat = payload
        .get("lat")
        .and_then(Value::as_f64)
        .ok_or_else(|| "lat ausente".to_string())?;
    let lng = payload
        .get("lng")
        .and_then(Value::as_f64)
        .ok_or_else(|| "lng ausente".to_string())?;

    // Arredonda para ~110 m (3 casas decimais) para maximizar cache hits em álbuns de viagem
    let cache_key = format!("geo:{lat:.3},{lng:.3}");
    let cached: Option<Value> = sqlx::query_scalar(
        "SELECT payload FROM catalog_cache WHERE cache_key = $1 AND expires_at > now()",
    )
    .bind(&cache_key)
    .fetch_optional(&state.pool)
    .await
    .map_err(|e| e.to_string())?;

    let location_name = if let Some(val) = cached {
        val.get("location_name")
            .and_then(Value::as_str)
            .map(ToOwned::to_owned)
    } else {
        state.wait_jikan_rate_limit().await;
        let resp = state
            .http_client
            .get("https://nominatim.openstreetmap.org/reverse")
            .query(&[
                ("format", "jsonv2"),
                ("lat", &format!("{lat:.6}")),
                ("lon", &format!("{lng:.6}")),
                ("zoom", "16"),
                ("accept-language", "pt-BR"),
            ])
            .send()
            .await
            .map_err(|e| format!("Nominatim indisponível: {e}"))?;

        if !resp.status().is_success() {
            return Err(format!("Nominatim retornou HTTP {}", resp.status()));
        }

        let body: Value = resp.json().await.map_err(|e| e.to_string())?;
        let formatted = format_nominatim_location(&body);

        let _ = sqlx::query(
            r#"
            INSERT INTO catalog_cache (cache_key, provider, payload, expires_at)
            VALUES ($1, 'nominatim', $2, now() + interval '180 days')
            ON CONFLICT (cache_key) DO UPDATE SET
                payload = EXCLUDED.payload,
                expires_at = EXCLUDED.expires_at
            "#,
        )
        .bind(&cache_key)
        .bind(json!({ "location_name": formatted }))
        .execute(&state.pool)
        .await;

        formatted
    };

    if let Some(loc) = location_name {
        let mut tx = state.pool.begin().await.map_err(|e| e.to_string())?;
        let ver: Option<i64> = sqlx::query_scalar(
            r#"
            UPDATE nodes
            SET location_name = $2,
                extracted_metadata = extracted_metadata || jsonb_build_object('location', $2),
                version = version + 1,
                updated_at = now()
            WHERE id = $1 AND deleted_at IS NULL
            RETURNING version
            "#,
        )
        .bind(node_id)
        .bind(&loc)
        .fetch_optional(&mut *tx)
        .await
        .map_err(|e| e.to_string())?;

        if let Some(v) = ver {
            append_sync_event(
                &mut tx,
                "node",
                node_id,
                "upsert",
                SERVER_OP_SCHEMA_VERSION,
                json!({ "id": node_id, "location_name": loc, "version": v }),
                None,
            )
            .await
            .map_err(|e| e.to_string())?;
        }
        tx.commit().await.map_err(|e| e.to_string())?;
    }

    Ok(())
}

fn format_nominatim_location(body: &Value) -> Option<String> {
    let addr = body.get("address")?;
    let poi = body
        .get("name")
        .and_then(Value::as_str)
        .filter(|s| !s.trim().is_empty())
        .or_else(|| addr.get("leisure").and_then(Value::as_str))
        .or_else(|| addr.get("park").and_then(Value::as_str))
        .or_else(|| addr.get("tourism").and_then(Value::as_str))
        .or_else(|| addr.get("neighbourhood").and_then(Value::as_str))
        .or_else(|| addr.get("suburb").and_then(Value::as_str));

    let city = addr
        .get("city")
        .or_else(|| addr.get("town"))
        .or_else(|| addr.get("municipality"))
        .or_else(|| addr.get("village"))
        .and_then(Value::as_str);

    let state_raw = addr
        .get("ISO3166-2-lvl4")
        .and_then(Value::as_str)
        .and_then(|iso| iso.strip_prefix("BR-"))
        .or_else(|| addr.get("state").and_then(Value::as_str));

    let city_state = match (city, state_raw) {
        (Some(c), Some(s)) => Some(format!("{c}, {s}")),
        (Some(c), None) => Some(c.to_string()),
        (None, Some(s)) => Some(s.to_string()),
        (None, None) => None,
    };

    match (poi, city_state) {
        (Some(p), Some(cs)) if !cs.starts_with(p) => Some(format!("{p} · {cs}")),
        (_, Some(cs)) => Some(cs),
        (Some(p), None) => Some(p.to_string()),
        (None, None) => None,
    }
}

fn hash_and_maybe_preload(
    path: &Path,
    preload_small: bool,
) -> Result<(String, Option<Vec<u8>>), String> {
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
        preview_size_bytes: None,
        thumb_size_bytes: None,
        taken_at: None,
        gps_lat: None,
        gps_lng: None,
        has_preview: false,
        has_higher_quality: false,
        extracted_metadata: json!({}),
    })
}

fn parse_gps_dms(field: &exif::Field) -> Option<f64> {
    if let exif::Value::Rational(ref vals) = field.value {
        if vals.len() >= 3 {
            let deg = vals[0].to_f64();
            let min = vals[1].to_f64();
            let sec = vals[2].to_f64();
            if deg.is_finite() && min.is_finite() && sec.is_finite() {
                return Some(deg + min / 60.0 + sec / 3600.0);
            }
        }
    }
    None
}

fn extract_exif_metadata(file_path: &Path, preloaded: Option<&[u8]>) -> ExifExtracted {
    let reader = exif::Reader::new();
    let parsed = if let Some(bytes) = preloaded {
        let mut cursor = Cursor::new(bytes);
        reader.read_from_container(&mut cursor).ok()
    } else {
        File::open(file_path)
            .ok()
            .and_then(|f| {
                let mut br = BufReader::new(f);
                reader.read_from_container(&mut br).ok()
            })
    };

    let Some(ex) = parsed else {
        return ExifExtracted {
            taken_at: None,
            gps_lat: None,
            gps_lng: None,
            camera: None,
            extra: json!({}),
        };
    };

    let taken_at = ex
        .get_field(exif::Tag::DateTimeOriginal, exif::In::PRIMARY)
        .or_else(|| ex.get_field(exif::Tag::DateTimeDigitized, exif::In::PRIMARY))
        .or_else(|| ex.get_field(exif::Tag::DateTime, exif::In::PRIMARY))
        .and_then(|f| {
            let raw = f.display_value().to_string();
            let clean = raw.trim().trim_matches('"');
            NaiveDateTime::parse_from_str(clean, "%Y-%m-%d %H:%M:%S")
                .or_else(|_| NaiveDateTime::parse_from_str(clean, "%Y:%m:%d %H:%M:%S"))
                .ok()
                .map(|dt| DateTime::<Utc>::from_naive_utc_and_offset(dt, Utc))
        });

    let gps_lat = ex
        .get_field(exif::Tag::GPSLatitude, exif::In::PRIMARY)
        .and_then(parse_gps_dms)
        .map(|val| {
            let is_south = ex
                .get_field(exif::Tag::GPSLatitudeRef, exif::In::PRIMARY)
                .is_some_and(|r| r.display_value().to_string().contains('S'));
            if is_south { -val.abs() } else { val.abs() }
        })
        .filter(|v| (-90.0..=90.0).contains(v));

    let gps_lng = ex
        .get_field(exif::Tag::GPSLongitude, exif::In::PRIMARY)
        .and_then(parse_gps_dms)
        .map(|val| {
            let is_west = ex
                .get_field(exif::Tag::GPSLongitudeRef, exif::In::PRIMARY)
                .is_some_and(|r| r.display_value().to_string().contains('W'));
            if is_west { -val.abs() } else { val.abs() }
        })
        .filter(|v| (-180.0..=180.0).contains(v));

    let make = ex
        .get_field(exif::Tag::Make, exif::In::PRIMARY)
        .map(|f| f.display_value().to_string().trim_matches('"').trim().to_string())
        .filter(|s| !s.is_empty());
    let model = ex
        .get_field(exif::Tag::Model, exif::In::PRIMARY)
        .map(|f| f.display_value().to_string().trim_matches('"').trim().to_string())
        .filter(|s| !s.is_empty());
    let camera = match (make, model) {
        (Some(mk), Some(md)) if !md.to_ascii_lowercase().starts_with(&mk.to_ascii_lowercase()) => {
            Some(format!("{mk} {md}"))
        }
        (_, Some(md)) => Some(md),
        (Some(mk), None) => Some(mk),
        (None, None) => None,
    };

    let iso = ex
        .get_field(exif::Tag::PhotographicSensitivity, exif::In::PRIMARY)
        .map(|f| f.display_value().to_string());
    let aperture = ex
        .get_field(exif::Tag::FNumber, exif::In::PRIMARY)
        .map(|f| f.display_value().with_unit(&ex).to_string());
    let shutter = ex
        .get_field(exif::Tag::ExposureTime, exif::In::PRIMARY)
        .map(|f| f.display_value().with_unit(&ex).to_string());
    let focal = ex
        .get_field(exif::Tag::FocalLength, exif::In::PRIMARY)
        .map(|f| f.display_value().with_unit(&ex).to_string());

    let mut obj = serde_json::Map::new();
    if let Some(ref c) = camera {
        obj.insert("camera".to_string(), json!(c));
    }
    if let Some(v) = iso {
        obj.insert("iso".to_string(), json!(v));
    }
    if let Some(v) = aperture {
        obj.insert("aperture".to_string(), json!(v));
    }
    if let Some(v) = shutter {
        obj.insert("shutter".to_string(), json!(v));
    }
    if let Some(v) = focal {
        obj.insert("focal_length".to_string(), json!(v));
    }

    ExifExtracted {
        taken_at,
        gps_lat,
        gps_lng,
        camera,
        extra: Value::Object(obj),
    }
}

fn image_decode_limits() -> Limits {
    let mut limits = Limits::default();
    limits.max_image_width = Some(24_000);
    limits.max_image_height = Some(24_000);
    limits.max_alloc = Some(256 * 1024 * 1024); // Proteção contra decompression bombs / OOM
    limits
}

/// Decodifica com `Limits`, extrai EXIF em memória, aplica cascata 48MP -> 1920 -> 320 -> 100
/// e grava WebP via PPM em `/tmp` (RAM) -> `cwebp` -> rename atômico, retornando tamanho exato.
fn generate_image_previews(
    file_path: &Path,
    out_dir: &Path,
    tmp_dir: &Path,
    preloaded: Option<&[u8]>,
) -> Result<MediaMetaResult, String> {
    let exif_data = extract_exif_metadata(file_path, preloaded);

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

    // 1920px -> thumb 320px
    let thumb_img = preview_img.resize(320, 320, FilterType::Triangle);

    // 320px -> ThumbHash 100px
    let th_base64 = compute_thumbhash_base64(&thumb_img);

    std::fs::create_dir_all(out_dir).map_err(|e| e.to_string())?;
    let thumb_size_bytes =
        save_lossy_webp_via_tmpfs(&thumb_img, &out_dir.join("thumb.webp"), tmp_dir, 78)?;
    let preview_size_bytes =
        save_lossy_webp_via_tmpfs(&preview_img, &out_dir.join("preview.webp"), tmp_dir, 82)?;

    let mut extracted = exif_data.extra;
    if let Some(obj) = extracted.as_object_mut() {
        obj.insert("width".to_string(), json!(width));
        obj.insert("height".to_string(), json!(height));
        obj.insert(
            "megapixels".to_string(),
            json!(((width as f64 * height as f64) / 1_000_000.0 * 10.0).round() / 10.0),
        );
        if let Some(c) = exif_data.camera {
            obj.insert("camera".to_string(), json!(c));
        }
    }

    Ok(MediaMetaResult {
        blake3_hash: String::new(),
        thumbhash: Some(th_base64),
        width: Some(width),
        height: Some(height),
        duration_ms: None,
        page_count: None,
        preview_size_bytes: Some(preview_size_bytes),
        thumb_size_bytes: Some(thumb_size_bytes),
        taken_at: exif_data.taken_at,
        gps_lat: exif_data.gps_lat,
        gps_lng: exif_data.gps_lng,
        has_preview: true,
        has_higher_quality,
        extracted_metadata: extracted,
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
        .and_then(|arr| {
            arr.iter()
                .find(|s| s.get("codec_type").and_then(Value::as_str) == Some("video"))
        });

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

/// Extrai cor dominante vibrante (#RRGGBB) para colorir automaticamente lombadas 3D na Estante.
fn extract_dominant_hex(img: &DynamicImage) -> String {
    let tiny = img.resize_exact(16, 16, FilterType::Triangle).to_rgb8();
    let (mut r_sum, mut g_sum, mut b_sum, mut count) = (0u64, 0u64, 0u64, 0u64);
    for px in tiny.pixels() {
        let (r, g, b) = (px[0], px[1], px[2]);
        let max_c = r.max(g).max(b);
        let min_c = r.min(g).min(b);
        // Prefere pixels nem totalmente brancos nem totalmente pretos
        if max_c > 35 && min_c < 225 {
            r_sum += r as u64;
            g_sum += g as u64;
            b_sum += b as u64;
            count += 1;
        }
    }
    if count == 0 {
        return "#3B4252".to_string();
    }
    format!("#{:02X}{:02X}{:02X}", r_sum / count, g_sum / count, b_sum / count)
}

/// Grava imagem como PPM bruto (`P6`) em `/tmp` (RAM — zero compressão zlib PNG!),
/// converte com `cwebp -m 4` em `/tmp`, move atomicamente para `dest` e retorna tamanho em bytes.
fn save_lossy_webp_via_tmpfs(
    img: &DynamicImage,
    dest: &Path,
    tmp_dir: &Path,
    quality: u8,
) -> Result<i64, String> {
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
        let fallback_path = tmp_dir.join(format!("{unique}_fb.webp"));
        img.save_with_format(&fallback_path, image::ImageFormat::WebP)
            .map_err(|e| format!("Falha ao salvar WebP fallback: {e}"))?;
        std::fs::read(&fallback_path).map_err(|e| e.to_string())?
    };

    let size_bytes = final_bytes.len() as i64;
    let dest_tmp = dest.with_extension(format!("{unique}.tmp"));
    std::fs::write(&dest_tmp, &final_bytes).map_err(|e| e.to_string())?;
    std::fs::rename(&dest_tmp, dest).map_err(|e| {
        let _ = std::fs::remove_file(&dest_tmp);
        e.to_string()
    })?;
    Ok(size_bytes)
}

fn is_allowed_cover_url(url: &str) -> bool {
    let lower = url.to_ascii_lowercase();
    lower.starts_with("https://cdn.myanimelist.net/")
        || lower.starts_with("https://image.tmdb.org/")
        || lower.starts_with("https://s4.anilist.co/")
        || lower.starts_with("https://covers.openlibrary.org/")
        || lower.starts_with("https://books.google.com/")
        || lower.starts_with("https://img.youtube.com/")
}

async fn download_and_save_catalog_image(
    state: &AppState,
    url: &str,
    rel_path: &str,
    max_w: u32,
    max_h: u32,
) -> Option<(String, String)> {
    if !is_allowed_cover_url(url) {
        return None;
    }
    let resp = state.http_client.get(url).send().await.ok()?;
    let within_limit = resp
        .content_length()
        .is_none_or(|len| len as usize <= MAX_COVER_DOWNLOAD_BYTES);
    if !resp.status().is_success() || !within_limit {
        return None;
    }
    let bytes = resp.bytes().await.ok()?;
    if bytes.len() > MAX_COVER_DOWNLOAD_BYTES {
        return None;
    }

    let dest = state.config.storage_root.join(rel_path);
    let raw = bytes.to_vec();
    tokio::task::spawn_blocking(move || -> Result<(String, String), String> {
        let tmp = TempDirGuard::new("cover")?;
        if let Some(p) = dest.parent() {
            std::fs::create_dir_all(p).map_err(|e| e.to_string())?;
        }
        let img = image::load_from_memory(&raw).map_err(|e| e.to_string())?;
        let resized = img.resize(max_w, max_h, FilterType::Triangle);
        let th = compute_thumbhash_base64(&resized);
        let dom_hex = extract_dominant_hex(&resized);
        save_lossy_webp_via_tmpfs(&resized, &dest, &tmp.path, 80)?;
        Ok((th, dom_hex))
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

/// Importa capa local, backdrop widescreen, lombada 3D, elenco, onde assistir,
/// parecidos, temporadas/episódios e próxima data de lançamento (MAL/TMDB/Open Library).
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

    // 1. Baixa capa + gera cor dominante para lombada 3D se spine_style estiver vazio
    if let Some(cover_url) = payload.get("cover_url").and_then(Value::as_str) {
        let rel_path = format!("thumbnails/catalog/{entry_id}.webp");
        if let Some((thumbhash, dominant_hex)) =
            download_and_save_catalog_image(state, cover_url, &rel_path, 480, 720).await
        {
            let _ = sqlx::query(
                r#"
                UPDATE media_entries
                SET cover_rel_path = $2,
                    cover_thumbhash = $3,
                    spine_style = CASE
                        WHEN spine_style = '{}'::jsonb THEN jsonb_build_object('color', $4)
                        ELSE spine_style
                    END,
                    version = version + 1,
                    updated_at = now()
                WHERE id = $1
                "#,
            )
            .bind(entry_id)
            .bind(&rel_path)
            .bind(&thumbhash)
            .bind(&dominant_hex)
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

    // 3. MyAnimeList / Jikan v4 (anime & manga): full metadata + streaming + elenco + parecidos + episódios
    if provider == "mal" && matches!(kind, "anime" | "manga") {
        if let Some(mal_id) = external_id {
            sync_jikan_rich_details(state, entry_id, kind, mal_id, &mut backdrop_downloaded)
                .await?;
        }
    }

    // 4. TMDB v3 (series & movie): 1 chamada com credits, watch/providers, recommendations + seasons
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

    // 5. Open Library (book): sinopse e gêneros/assuntos
    if provider == "openlibrary" && kind == "book" {
        if let Some(work_id) = external_id {
            sync_openlibrary_details(state, entry_id, work_id).await;
        }
    }

    // Publica sync_event notificando clientes offline que detalhes/capas/episódios foram atualizados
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

async fn sync_jikan_rich_details(
    state: &AppState,
    entry_id: Uuid,
    kind: &str,
    mal_id: &str,
    backdrop_downloaded: &mut bool,
) -> Result<(), String> {
    // 3a. Detalhes completos (/full) -> nota, gêneros, estúdio/autores, streaming, status, duração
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
                            watch_providers = CASE WHEN jsonb_array_length($12) > 0 THEN $12 ELSE watch_providers END,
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

    // 3b. Elenco / Vozes (anime)
    if kind == "anime" {
        state.wait_jikan_rate_limit().await;
        let char_url = format!("https://api.jikan.moe/v4/anime/{mal_id}/characters");
        if let Ok(resp) = state.http_client.get(&char_url).send().await {
            if resp.status().is_success() {
                if let Ok(body) = resp.json::<Value>().await {
                    if let Some(arr) = body.get("data").and_then(Value::as_array) {
                        let cast: Vec<Value> = arr
                            .iter()
                            .filter(|c| c.get("role").and_then(Value::as_str) == Some("Main"))
                            .chain(
                                arr.iter()
                                    .filter(|c| c.get("role").and_then(Value::as_str) != Some("Main")),
                            )
                            .take(8)
                            .filter_map(|c| {
                                let char_name = c.pointer("/character/name").and_then(Value::as_str)?;
                                let actor = c
                                    .get("voice_actors")
                                    .and_then(Value::as_array)
                                    .and_then(|vas| {
                                        vas.iter()
                                            .find(|v| {
                                                v.get("language").and_then(Value::as_str)
                                                    == Some("Japanese")
                                            })
                                            .or_else(|| vas.first())
                                    })
                                    .and_then(|v| v.pointer("/person/name").and_then(Value::as_str))
                                    .unwrap_or(char_name);
                                Some(json!({
                                    "name": actor,
                                    "character": char_name,
                                    "initials": name_initials(actor),
                                }))
                            })
                            .collect();

                        if !cast.is_empty() {
                            let _ = sqlx::query(
                                "UPDATE media_entries SET cast_members = $2 WHERE id = $1",
                            )
                            .bind(entry_id)
                            .bind(Value::Array(cast))
                            .execute(&state.pool)
                            .await;
                        }
                    }
                }
            }
        }
    }

    // 3c. Parecidos / Recomendações
    state.wait_jikan_rate_limit().await;
    let rec_url = format!("https://api.jikan.moe/v4/{kind}/{mal_id}/recommendations");
    if let Ok(resp) = state.http_client.get(&rec_url).send().await {
        if resp.status().is_success() {
            if let Ok(body) = resp.json::<Value>().await {
                if let Some(arr) = body.get("data").and_then(Value::as_array) {
                    let similar: Vec<Value> = arr
                        .iter()
                        .take(8)
                        .filter_map(|r| {
                            let ent = r.get("entry")?;
                            let id = ent.get("mal_id").and_then(Value::as_i64)?;
                            let title = ent.get("title").and_then(Value::as_str)?;
                            let cover = ent
                                .pointer("/images/webp/large_image_url")
                                .or_else(|| ent.pointer("/images/jpg/large_image_url"))
                                .and_then(Value::as_str);
                            Some(json!({
                                "provider": "mal",
                                "external_id": id.to_string(),
                                "kind": kind,
                                "title": title,
                                "cover_url": cover,
                            }))
                        })
                        .collect();

                    if !similar.is_empty() {
                        let _ = sqlx::query(
                            "UPDATE media_entries SET similar_items = $2 WHERE id = $1",
                        )
                        .bind(entry_id)
                        .bind(Value::Array(similar))
                        .execute(&state.pool)
                        .await;
                    }
                }
            }
        }
    }

    // 3d. Episódios paginados (anime)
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
    let resp = state
        .http_client
        .get(format!(
            "https://api.themoviedb.org/3/{tmdb_endpoint}/{tmdb_id}"
        ))
        .query(&[
            ("api_key", api_key),
            ("language", "pt-BR"),
            (
                "append_to_response",
                "credits,watch/providers,recommendations",
            ),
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

    // Watch providers BR (flatrate: Netflix, Prime Video, Disney+, Crunchyroll, etc.)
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

    // Elenco principal (top 8)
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

    // Parecidos / Recomendações (top 8)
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

    // Próximo lançamento (next_episode_to_air ou release_date futura)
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
        let rel_dt = body
            .get("release_date")
            .and_then(Value::as_str)
            .and_then(|d| NaiveDate::parse_from_str(d, "%Y-%m-%d").ok())
            .filter(|d| *d >= Utc::now().date_naive())
            .and_then(|d| d.and_hms_opt(12, 0, 0))
            .map(|ndt| DateTime::<Utc>::from_naive_utc_and_offset(ndt, Utc));
        let label = rel_dt.map(|_| "Estreia".to_string());
        (rel_dt, label)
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
