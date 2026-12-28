use std::io::SeekFrom;

use axum::body::Body;
use axum::extract::{Path, Query, State};
use axum::http::header::{
    ACCEPT_RANGES, CONTENT_DISPOSITION, CONTENT_LENGTH, CONTENT_RANGE, CONTENT_TYPE, RANGE,
};
use axum::http::{HeaderMap, HeaderValue, StatusCode};
use axum::response::{IntoResponse, Response};
use axum::Json;
use chrono::{DateTime, Utc};
use cloud_core::models::ReleaseManifest;
use cloud_core::SERVER_OP_SCHEMA_VERSION;
use serde::Deserialize;
use sqlx::FromRow;
use tokio::fs::File;
use tokio::io::{AsyncReadExt, AsyncSeekExt};
use tokio_util::io::ReaderStream;
use uuid::Uuid;

use crate::auth::AuthUser;
use crate::error::{AppError, AppResult};
use crate::routes::nodes::{parse_byte_range, safe_join_storage, STREAM_CHUNK_BYTES};
use crate::state::AppState;

#[derive(Debug, Deserialize)]
pub struct LatestReleaseQuery {
    pub platform: String,
}

#[derive(Debug, Deserialize)]
pub struct PublishReleaseRequest {
    pub platform: String,
    pub version: String,
    pub build_number: i32,
    #[serde(default = "default_op_schema")]
    pub op_schema_version: i32,
    #[serde(default = "default_min_compat")]
    pub min_compatible_version: String,
    #[serde(default)]
    pub changelog: String,
    /// Caminho relativo dentro de `/mnt/storage/releases/` (ex.: `0.2.0/private-cloud-setup.exe`)
    pub file_rel_path: String,
    pub sha256: String,
}

fn default_op_schema() -> i32 {
    SERVER_OP_SCHEMA_VERSION
}

fn default_min_compat() -> String {
    "0.1.0".to_string()
}

#[derive(Debug, FromRow)]
struct ReleaseRow {
    id: Uuid,
    platform: String,
    version: String,
    build_number: i32,
    op_schema_version: i32,
    min_compatible_version: String,
    changelog: String,
    sha256: String,
    created_at: DateTime<Utc>,
}

/// Retorna o release mais recente compatível com a versão do backend em execução.
/// Trava obrigatória: nunca anuncia releases com `op_schema_version > SERVER_OP_SCHEMA_VERSION`.
pub async fn get_latest_release(
    State(state): State<AppState>,
    Query(q): Query<LatestReleaseQuery>,
) -> AppResult<Json<ReleaseManifest>> {
    if !matches!(q.platform.as_str(), "windows" | "android" | "ios") {
        return Err(AppError::BadRequest(
            "Plataforma inválida (esperado: windows, android ou ios)".to_string(),
        ));
    }

    let row = sqlx::query_as::<_, ReleaseRow>(
        r#"
        SELECT id, platform, version, build_number, op_schema_version,
               min_compatible_version, changelog, sha256, created_at
        FROM app_releases
        WHERE platform = $1
          AND is_active = TRUE
          AND op_schema_version <= $2
        ORDER BY build_number DESC, created_at DESC
        LIMIT 1
        "#,
    )
    .bind(&q.platform)
    .bind(SERVER_OP_SCHEMA_VERSION)
    .fetch_optional(&state.pool)
    .await?
    .ok_or_else(|| {
        AppError::NotFound(format!(
            "Nenhum release publicado compatível para '{}'",
            q.platform
        ))
    })?;

    Ok(Json(ReleaseManifest {
        id: row.id,
        platform: row.platform,
        version: row.version,
        build_number: row.build_number,
        op_schema_version: row.op_schema_version,
        min_compatible_version: row.min_compatible_version,
        changelog: row.changelog,
        download_url: format!("/api/v1/app/releases/{}/download", row.id),
        sha256: row.sha256,
        created_at: row.created_at,
    }))
}

pub async fn publish_release(
    State(state): State<AppState>,
    _auth: AuthUser,
    Json(req): Json<PublishReleaseRequest>,
) -> AppResult<Json<ReleaseManifest>> {
    if !matches!(req.platform.as_str(), "windows" | "android" | "ios") {
        return Err(AppError::BadRequest("Plataforma inválida".to_string()));
    }
    if req.sha256.len() != 64 || !req.sha256.chars().all(|c| c.is_ascii_hexdigit()) {
        return Err(AppError::BadRequest(
            "sha256 deve conter exatamente 64 caracteres hexadecimais".to_string(),
        ));
    }
    let _ = safe_join_storage(&state.config.storage_root.join("releases"), &req.file_rel_path)?;

    let id = Uuid::now_v7();
    let row = sqlx::query_as::<_, ReleaseRow>(
        r#"
        INSERT INTO app_releases (
            id, platform, version, build_number, op_schema_version,
            min_compatible_version, changelog, file_rel_path, sha256
        )
        VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9)
        ON CONFLICT (platform, version) DO UPDATE SET
            build_number = EXCLUDED.build_number,
            op_schema_version = EXCLUDED.op_schema_version,
            min_compatible_version = EXCLUDED.min_compatible_version,
            changelog = EXCLUDED.changelog,
            file_rel_path = EXCLUDED.file_rel_path,
            sha256 = EXCLUDED.sha256,
            is_active = TRUE
        RETURNING id, platform, version, build_number, op_schema_version,
                  min_compatible_version, changelog, sha256, created_at
        "#,
    )
    .bind(id)
    .bind(&req.platform)
    .bind(&req.version)
    .bind(req.build_number)
    .bind(req.op_schema_version)
    .bind(&req.min_compatible_version)
    .bind(&req.changelog)
    .bind(&req.file_rel_path)
    .bind(&req.sha256)
    .fetch_one(&state.pool)
    .await?;

    Ok(Json(ReleaseManifest {
        id: row.id,
        platform: row.platform,
        version: row.version,
        build_number: row.build_number,
        op_schema_version: row.op_schema_version,
        min_compatible_version: row.min_compatible_version,
        changelog: row.changelog,
        download_url: format!("/api/v1/app/releases/{}/download", row.id),
        sha256: row.sha256,
        created_at: row.created_at,
    }))
}

/// Download de binário do release (acessível na tailnet mesmo antes do login para permitir
/// auto-update quando bloqueado por `X-Min-App-Version`, com suporte a `Range 206`).
pub async fn download_release(
    State(state): State<AppState>,
    Path(release_id): Path<Uuid>,
    headers: HeaderMap,
) -> AppResult<Response> {
    let rel_path: Option<String> = sqlx::query_scalar(
        "SELECT file_rel_path FROM app_releases WHERE id = $1 AND is_active = TRUE",
    )
    .bind(release_id)
    .fetch_optional(&state.pool)
    .await?;

    let rel_path =
        rel_path.ok_or_else(|| AppError::NotFound("Release não encontrado".to_string()))?;

    let full_path = safe_join_storage(&state.config.storage_root.join("releases"), &rel_path)?;
    let mut file = match File::open(&full_path).await {
        Ok(f) => f,
        Err(err) if err.kind() == std::io::ErrorKind::NotFound => {
            return Err(AppError::NotFound(
                "Binário do release ausente em /mnt/storage/releases".to_string(),
            ));
        }
        Err(err) => return Err(AppError::Io(err)),
    };
    let total_size = file.metadata().await?.len();
    let filename = full_path
        .file_name()
        .and_then(|n| n.to_str())
        .unwrap_or("update.bin");

    let mut resp_headers = HeaderMap::new();
    resp_headers.insert(ACCEPT_RANGES, HeaderValue::from_static("bytes"));
    resp_headers.insert(
        CONTENT_TYPE,
        HeaderValue::from_static("application/octet-stream"),
    );
    if let Ok(cd) = HeaderValue::from_str(&format!("attachment; filename=\"{filename}\"")) {
        resp_headers.insert(CONTENT_DISPOSITION, cd);
    }

    if let Some(range_hdr) = headers.get(RANGE).and_then(|v| v.to_str().ok()) {
        if let Some((start, end)) = parse_byte_range(range_hdr, total_size) {
            let chunk_len = end - start + 1;
            file.seek(SeekFrom::Start(start)).await?;
            resp_headers.insert(CONTENT_LENGTH, HeaderValue::from(chunk_len));
            resp_headers.insert(
                CONTENT_RANGE,
                HeaderValue::from_str(&format!("bytes {start}-{end}/{total_size}"))
                    .map_err(|e| AppError::Internal(e.to_string()))?,
            );
            let stream = ReaderStream::with_capacity(file.take(chunk_len), STREAM_CHUNK_BYTES);
            return Ok((StatusCode::PARTIAL_CONTENT, resp_headers, Body::from_stream(stream))
                .into_response());
        }
    }

    resp_headers.insert(CONTENT_LENGTH, HeaderValue::from(total_size));
    let stream = ReaderStream::with_capacity(file, STREAM_CHUNK_BYTES);
    Ok((StatusCode::OK, resp_headers, Body::from_stream(stream)).into_response())
}
