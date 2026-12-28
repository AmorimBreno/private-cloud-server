use std::collections::HashMap;
use std::path::Path;

use axum::extract::{Query, State};
use axum::Json;
use chrono::Utc;
use cloud_core::SERVER_OP_SCHEMA_VERSION;
use serde::{Deserialize, Serialize};
use serde_json::json;
use tokio::fs;
use tokio::io::AsyncWriteExt;
use uuid::Uuid;

use crate::auth::verify_access_token;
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
    })
}

fn extract_bearer(headers: &HashMap<String, Vec<String>>) -> Option<&str> {
    headers
        .iter()
        .find(|(k, _)| k.eq_ignore_ascii_case("authorization"))
        .and_then(|(_, vals)| vals.first())
        .and_then(|v| v.strip_prefix("Bearer "))
}

#[derive(Debug, Deserialize)]
pub struct TusHookQuery {
    pub secret: Option<String>,
}

/// Webhook interno chamado pelo container `tusd` (rede Docker isolada).
/// - `pre-create`: valida segredo interno (se configurado), JWT, dispositivo ativo, nome e pasta destino.
/// - `post-finish`: move rapidamente para `storage_key` imutável (com fallback EXDEV),
///   remove `<id>.info` residual, registra `nodes` como `pending` e enfileira `media_jobs`.
pub async fn handle_tus_hook(
    State(state): State<AppState>,
    Query(query): Query<TusHookQuery>,
    Json(req): Json<TusHookRequest>,
) -> AppResult<Json<TusHookResponse>> {
    if let Some(expected_secret) = state.config.tus_hook_secret.as_deref() {
        if query.secret.as_deref() != Some(expected_secret) {
            return Err(AppError::Unauthorized(
                "Segredo de webhook tus inválido".to_string(),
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

    let claims = match verify_access_token(token, &state.config.jwt_secret) {
        Ok(c) => c,
        Err(_) => return Ok(reject(401, "Token JWT inválido ou expirado")),
    };

    let device_active: Option<bool> = sqlx::query_scalar(
        "SELECT revoked_at IS NULL FROM devices WHERE id = $1 AND user_id = $2",
    )
    .bind(claims.device_id)
    .bind(claims.sub)
    .fetch_optional(&state.pool)
    .await?;

    if device_active != Some(true) {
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

    if let Some(pid_str) = event.upload.metadata.get("parent_id").filter(|s| !s.is_empty()) {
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

    Ok(Json(TusHookResponse::default()))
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

    let device_id = extract_bearer(&event.http_request.header)
        .and_then(|t| verify_access_token(t, &state.config.jwt_secret).ok())
        .map(|c| c.device_id);

    // Layout físico imutável e legível no HD: files/YYYY/MM/<node_uuid>_<slug>.<ext>
    let now = Utc::now();
    let slug = sanitize_slug(&filename);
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
    sqlx::query(
        r#"
        INSERT INTO nodes (
            id, parent_id, kind, name, mime_type, size_bytes,
            storage_key, processing_state, is_attachment
        )
        VALUES ($1, $2, 'file', $3, $4, $5, $6, 'pending', $7)
        ON CONFLICT (id) DO UPDATE SET
            name = EXCLUDED.name,
            mime_type = EXCLUDED.mime_type,
            size_bytes = EXCLUDED.size_bytes,
            storage_key = EXCLUDED.storage_key,
            processing_state = 'pending',
            blake3_hash = NULL,
            version = nodes.version + 1,
            updated_at = now(),
            deleted_at = NULL
        "#,
    )
    .bind(node_id)
    .bind(parent_id)
    .bind(&filename)
    .bind(&mime_type)
    .bind(actual_size)
    .bind(&storage_key)
    .bind(is_attachment)
    .execute(&mut *tx)
    .await?;

    // Registra atividade do dispositivo (ex.: "Adicionado pelo celular")
    let device_name: String = if let Some(did) = device_id {
        sqlx::query_scalar("SELECT name FROM devices WHERE id = $1")
            .bind(did)
            .fetch_optional(&mut *tx)
            .await?
            .unwrap_or_else(|| "Dispositivo".to_string())
    } else {
        "Upload direto".to_string()
    };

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

    // Enfileira cálculo de BLAKE3 + EXIF + ThumbHash + WebP 320p/1080p fora do hook HTTP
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
        }),
        device_id,
    )
    .await?;

    tx.commit().await?;
    tracing::info!(%node_id, %storage_key, size = actual_size, "Upload tus concluído e enfileirado para processamento");
    Ok(Json(TusHookResponse::default()))
}

/// Move arquivo com fallback seguro `copy + fsync + rename + unlink` caso o MergerFS retorne EXDEV.
async fn move_file_with_exdev_fallback(src: &Path, dest: &Path) -> std::io::Result<()> {
    match fs::rename(src, dest).await {
        Ok(()) => Ok(()),
        Err(err) if err.raw_os_error() == Some(18) => {
            // EXDEV (Cross-device link)
            let tmp_dest = dest.with_extension("part");
            fs::copy(src, &tmp_dest).await?;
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

fn sanitize_slug(filename: &str) -> String {
    let cleaned: String = filename
        .chars()
        .map(|c| {
            if c.is_ascii_alphanumeric() || c == '.' || c == '-' || c == '_' {
                c
            } else {
                '_'
            }
        })
        .collect();
    let trimmed = cleaned.trim_matches('.');
    let truncated: String = trimmed.chars().take(80).collect();
    if truncated.is_empty() {
        "file.bin".to_string()
    } else {
        truncated
    }
}
