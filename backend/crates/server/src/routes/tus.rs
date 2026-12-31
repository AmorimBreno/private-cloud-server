use std::collections::HashMap;
use std::path::Path;

use axum::extract::State;
use axum::Json;
use chrono::Utc;
use cloud_core::SERVER_OP_SCHEMA_VERSION;
use serde::{Deserialize, Serialize};
use serde_json::json;
use tokio::fs;
use tokio::io::AsyncWriteExt;
use uuid::Uuid;

use crate::auth::{is_device_active, verify_access_token};
use crate::error::{AppError, AppResult};
use crate::state::AppState;
use crate::sync_log::append_sync_event;

#[derive(Debug, Deserialize)]
pub struct TusHookRequest {
    #[serde(rename = "Type")]
    pub hook_type: String,
    #[serde(rename = "Event")]
    pub event: TusEvent,
}

#[derive(Debug, Deserialize)]
pub struct TusEvent {
    #[serde(rename = "Upload")]
    pub upload: TusUpload,
    #[serde(rename = "HTTPRequest")]
    pub http_request: TusHttpRequest,
}

#[derive(Debug, Deserialize)]
pub struct TusUpload {
    #[serde(rename = "ID")]
    pub id: String,
    #[serde(rename = "Size")]
    pub size: i64,
    #[serde(rename = "MetaData", default)]
    pub metadata: HashMap<String, String>,
}

#[derive(Debug, Deserialize)]
pub struct TusHttpRequest {
    #[serde(rename = "Header", default)]
    pub header: HashMap<String, Vec<String>>,
}

#[derive(Debug, Serialize, Default)]
pub struct TusHookResponse {
    #[serde(rename = "RejectUpload", skip_serializing_if = "Option::is_none")]
    pub reject_upload: Option<bool>,
    #[serde(rename = "HTTPResponse", skip_serializing_if = "Option::is_none")]
    pub http_response: Option<TusHttpResponse>,
    #[serde(rename = "ChangeFileInfo", skip_serializing_if = "Option::is_none")]
    pub change_file_info: Option<TusChangeFileInfo>,
}

#[derive(Debug, Serialize)]
pub struct TusChangeFileInfo {
    #[serde(rename = "MetaData")]
    pub metadata: HashMap<String, String>,
}

#[derive(Debug, Serialize)]
pub struct TusHttpResponse {
    #[serde(rename = "StatusCode")]
    pub status_code: u16,
    #[serde(rename = "Body")]
    pub body: String,
    #[serde(rename = "Headers")]
    pub headers: HashMap<String, String>,
}

fn reject(status_code: u16, msg: &str) -> Json<TusHookResponse> {
    let mut headers = HashMap::new();
    headers.insert(
        "Content-Type".to_string(),
        "application/json; charset=utf-8".to_string(),
    );
    Json(TusHookResponse {
        reject_upload: Some(true),
        http_response: Some(TusHttpResponse {
            status_code,
            body: json!({ "error": "upload_rejected", "message": msg }).to_string(),
            headers,
        }),
        change_file_info: None,
    })
}

fn extract_header<'a>(headers: &'a HashMap<String, Vec<String>>, name: &str) -> Option<&'a str> {
    headers
        .iter()
        .find(|(k, _)| k.eq_ignore_ascii_case(name))
        .and_then(|(_, vals)| vals.first())
        .map(String::as_str)
}

fn extract_bearer(headers: &HashMap<String, Vec<String>>) -> Option<&str> {
    extract_header(headers, "authorization").and_then(|v| v.strip_prefix("Bearer "))
}

/// Webhook interno chamado pelo `tusd` (rede Docker isolada).
/// Valida `X-Tus-Hook-Secret` injetado pelo Caddy (zero segredo na querystring ou `ps aux`).
pub async fn handle_tus_hook(
    State(state): State<AppState>,
    Json(req): Json<TusHookRequest>,
) -> AppResult<Json<TusHookResponse>> {
    if let Some(expected_secret) = state.config.tus_hook_secret.as_deref() {
        let provided = extract_header(&req.event.http_request.header, "x-tus-hook-secret");
        if provided != Some(expected_secret) {
            return Err(AppError::Unauthorized(
                "Cabeçalho X-Tus-Hook-Secret inválido ou ausente".to_string(),
            ));
        }
    }

    match req.hook_type.as_str() {
        "pre-create" => handle_pre_create(&state, &req.event).await,
        "post-finish" => handle_post_finish(&state, &req.event).await,
        _ => Ok(Json(TusHookResponse::default())),
    }
}

async fn handle_pre_create(state: &AppState, event: &TusEvent) -> AppResult<Json<TusHookResponse>> {
    let Some(token) = extract_bearer(&event.http_request.header) else {
        return Ok(reject(401, "Token Authorization ausente no upload tus"));
    };

    let claims = match verify_access_token(token, &state.jwt_decoding_key) {
        Ok(c) => c,
        Err(_) => return Ok(reject(401, "Token JWT inválido ou expirado")),
    };

    if !is_device_active(state, claims.device_id, claims.sub).await? {
        return Ok(reject(401, "Dispositivo revogado"));
    }

    let filename = event
        .upload
        .metadata
        .get("filename")
        .map(|s| s.trim())
        .unwrap_or("");
    if filename.is_empty() {
        return Ok(reject(400, "Metadado 'filename' obrigatório no upload tus"));
    }

    if let Some(pid_str) = event
        .upload
        .metadata
        .get("parent_id")
        .filter(|s| !s.is_empty())
    {
        let Ok(pid) = Uuid::parse_str(pid_str) else {
            return Ok(reject(400, "Metadado 'parent_id' não é um UUID válido"));
        };
        let parent_kind: Option<String> = sqlx::query_scalar(
            "SELECT kind FROM nodes WHERE id = $1 AND deleted_at IS NULL",
        )
        .bind(pid)
        .fetch_optional(&state.pool)
        .await?;
        if parent_kind.as_deref() != Some("folder") {
            return Ok(reject(404, "Pasta de destino inexistente"));
        }
    }

    // Carimba `_auth_device_id` validado pelo servidor nos metadados do upload:
    // mesmo se o upload durar > 15 min (expirando o JWT), o `post-finish` preserva o device_id!
    let mut updated_meta = event.upload.metadata.clone();
    updated_meta.insert("_auth_device_id".to_string(), claims.device_id.to_string());

    Ok(Json(TusHookResponse {
        reject_upload: None,
        http_response: None,
        change_file_info: Some(TusChangeFileInfo {
            metadata: updated_meta,
        }),
    }))
}

async fn handle_post_finish(
    state: &AppState,
    event: &TusEvent,
) -> AppResult<Json<TusHookResponse>> {
    let tus_id = &event.upload.id;
    if tus_id.contains('/') || tus_id.contains('\\') || tus_id.contains("..") {
        return Err(AppError::BadRequest("ID tus inválido".to_string()));
    }

    let src_data = state.config.storage_root.join("uploads").join(tus_id);
    let src_info = state
        .config
        .storage_root
        .join("uploads")
        .join(format!("{tus_id}.info"));

    let filename = event
        .upload
        .metadata
        .get("filename")
        .map(|s| s.trim())
        .filter(|s| !s.is_empty())
        .unwrap_or("arquivo")
        .to_string();

    let mime_type = event
        .upload
        .metadata
        .get("filetype")
        .cloned()
        .filter(|s| !s.is_empty())
        .or_else(|| {
            Some(
                mime_guess::from_path(&filename)
                    .first_or_octet_stream()
                    .essence_str()
                    .to_string(),
            )
        });

    let parent_id = event
        .upload
        .metadata
        .get("parent_id")
        .and_then(|s| Uuid::parse_str(s).ok());

    let node_id = event
        .upload
        .metadata
        .get("node_id")
        .and_then(|s| Uuid::parse_str(s).ok())
        .unwrap_or_else(Uuid::now_v7);

    let is_attachment = event
        .upload
        .metadata
        .get("is_attachment")
        .map(|v| matches!(v.as_str(), "1" | "true" | "yes"))
        .unwrap_or(false);

    // Lê primeiro o device_id carimbado no pre-create (sobrevive a uploads > 15 min)
    let device_id = event
        .upload
        .metadata
        .get("_auth_device_id")
        .and_then(|s| Uuid::parse_str(s).ok())
        .or_else(|| {
            extract_bearer(&event.http_request.header)
                .and_then(|t| verify_access_token(t, &state.jwt_decoding_key).ok())
                .map(|c| c.device_id)
        });

    let now = Utc::now();
    let slug = sanitize_slug_preserving_ext(&filename);
    let storage_key = format!("files/{}/{}_{}", now.format("%Y/%m"), node_id, slug);
    let dest_path = state.config.storage_root.join(&storage_key);

    if let Some(parent_dir) = dest_path.parent() {
        fs::create_dir_all(parent_dir).await?;
    }

    move_file_with_exdev_fallback(&src_data, &dest_path).await?;
    let _ = fs::remove_file(&src_info).await;

    let actual_size = fs::metadata(&dest_path)
        .await
        .map(|m| m.len() as i64)
        .unwrap_or(event.upload.size);

    let mut tx = state.pool.begin().await?;

    // Captura storage_key antigo em caso de reupload para o mesmo node_id (evita vazamento em disco)
    let existing_node: Option<(String, Option<String>)> =
        sqlx::query_as("SELECT kind, storage_key FROM nodes WHERE id = $1 FOR UPDATE")
            .bind(node_id)
            .fetch_optional(&mut *tx)
            .await?;

    let mut old_storage_key: Option<String> = None;
    if let Some((existing_kind, prev_key)) = existing_node {
        if existing_kind != "file" {
            let _ = fs::remove_file(&dest_path).await;
            return Err(AppError::Conflict(
                "Não é permitido sobrescrever uma pasta com um arquivo".to_string(),
            ));
        }
        old_storage_key = prev_key;
    }

    let device_name: String = if let Some(did) = device_id {
        if let Some(cached) = state.get_cached_device_name(did).await {
            cached
        } else {
            sqlx::query_scalar("SELECT name FROM devices WHERE id = $1")
                .bind(did)
                .fetch_optional(&mut *tx)
                .await?
                .unwrap_or_else(|| "Dispositivo".to_string())
        }
    } else {
        "Upload direto".to_string()
    };

    let version: i64 = sqlx::query_scalar(
        r#"
        INSERT INTO nodes (
            id, parent_id, kind, name, mime_type, size_bytes,
            storage_key, processing_state, is_attachment,
            created_by_device_id, created_by_device_name
        )
        VALUES ($1, $2, 'file', $3, $4, $5, $6, 'pending', $7, $8, $9)
        ON CONFLICT (id) DO UPDATE SET
            name = EXCLUDED.name,
            mime_type = EXCLUDED.mime_type,
            size_bytes = EXCLUDED.size_bytes,
            storage_key = EXCLUDED.storage_key,
            processing_state = 'pending',
            blake3_hash = NULL,
            thumbhash = NULL,
            width = NULL,
            height = NULL,
            duration_ms = NULL,
            page_count = NULL,
            preview_size_bytes = NULL,
            thumb_size_bytes = NULL,
            taken_at = NULL,
            gps_lat = NULL,
            gps_lng = NULL,
            location_name = NULL,
            has_preview = FALSE,
            has_higher_quality = FALSE,
            created_by_device_id = COALESCE(EXCLUDED.created_by_device_id, nodes.created_by_device_id),
            created_by_device_name = COALESCE(EXCLUDED.created_by_device_name, nodes.created_by_device_name),
            version = nodes.version + 1,
            updated_at = now(),
            deleted_at = NULL,
            deleted_by_ancestor_id = NULL
        WHERE nodes.kind = 'file'
        RETURNING version
        "#,
    )
    .bind(node_id)
    .bind(parent_id)
    .bind(&filename)
    .bind(&mime_type)
    .bind(actual_size)
    .bind(&storage_key)
    .bind(is_attachment)
    .bind(device_id)
    .bind(&device_name)
    .fetch_one(&mut *tx)
    .await?;

    sqlx::query(
        r#"
        INSERT INTO activity_events (id, entity_type, entity_id, device_id, device_name, action, details)
        VALUES ($1, 'node', $2, $3, $4, 'uploaded', $5)
        "#,
    )
    .bind(Uuid::now_v7())
    .bind(node_id)
    .bind(device_id)
    .bind(&device_name)
    .bind(json!({ "size_bytes": actual_size, "filename": filename }))
    .execute(&mut *tx)
    .await?;

    sqlx::query(
        r#"
        INSERT INTO media_jobs (id, job_type, payload, priority)
        VALUES ($1, 'process_media', $2, 50)
        "#,
    )
    .bind(Uuid::now_v7())
    .bind(json!({ "node_id": node_id }))
    .execute(&mut *tx)
    .await?;

    append_sync_event(
        &mut tx,
        "node",
        node_id,
        "upsert",
        SERVER_OP_SCHEMA_VERSION,
        json!({
            "id": node_id,
            "parent_id": parent_id,
            "kind": "file",
            "name": filename,
            "mime_type": mime_type,
            "size_bytes": actual_size,
            "processing_state": "pending",
            "is_attachment": is_attachment,
            "created_by_device_name": device_name,
            "version": version,
        }),
        device_id,
    )
    .await?;

    tx.commit().await?;

    // Acorda imediatamente o worker de mídia (0 ms de atraso em vez de polling de 2s!)
    state.notify_media_worker();

    // Remove arquivo anterior em caso de substituição (somente após COMMIT bem-sucedido)
    if let Some(prev_key) = old_storage_key {
        if prev_key != storage_key {
            let _ = fs::remove_file(state.config.storage_root.join(prev_key)).await;
        }
    }

    tracing::info!(%node_id, %storage_key, size = actual_size, "Upload tus concluído e enfileirado");
    Ok(Json(TusHookResponse::default()))
}

/// Move arquivo com fallback seguro `copy + fsync + rename + unlink` caso o MergerFS retorne EXDEV.
async fn move_file_with_exdev_fallback(src: &Path, dest: &Path) -> std::io::Result<()> {
    match fs::rename(src, dest).await {
        Ok(()) => Ok(()),
        Err(err) if err.raw_os_error() == Some(18) => {
            let mut tmp_os = dest.as_os_str().to_os_string();
            tmp_os.push(".part");
            let tmp_dest = std::path::PathBuf::from(tmp_os);
            if let Err(e) = fs::copy(src, &tmp_dest).await {
                let _ = fs::remove_file(&tmp_dest).await;
                return Err(e);
            }
            let mut f = fs::OpenOptions::new().write(true).open(&tmp_dest).await?;
            f.flush().await?;
            f.sync_all().await?;
            drop(f);
            fs::rename(&tmp_dest, dest).await?;
            fs::remove_file(src).await?;
            Ok(())
        }
        Err(err) => Err(err),
    }
}

/// Sanitiza nome preservando SEMPRE a extensão (mesmo em nomes > 80 chars).
fn sanitize_slug_preserving_ext(filename: &str) -> String {
    let p = Path::new(filename);
    let raw_stem = p.file_stem().and_then(|s| s.to_str()).unwrap_or("file");
    let raw_ext = p.extension().and_then(|s| s.to_str());

    let clean_part = |s: &str, max_len: usize| -> String {
        s.chars()
            .map(|c| {
                if c.is_ascii_alphanumeric() || c == '-' || c == '_' {
                    c
                } else {
                    '_'
                }
            })
            .take(max_len)
            .collect()
    };

    let stem = clean_part(raw_stem, 64);
    let stem = if stem.trim_matches('_').is_empty() {
        "file".to_string()
    } else {
        stem
    };

    match raw_ext.map(|e| clean_part(e, 16)).filter(|e| !e.is_empty()) {
        Some(ext) => format!("{stem}.{ext}"),
        None => stem,
    }
}
