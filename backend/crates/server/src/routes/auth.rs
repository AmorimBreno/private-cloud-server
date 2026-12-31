use axum::extract::{Path, State};
use axum::Json;
use chrono::{DateTime, Utc};
use serde::{Deserialize, Serialize};
use sqlx::FromRow;
use uuid::Uuid;

use crate::auth::{
    generate_refresh_token, hash_password_async, hash_refresh_token, issue_access_token,
    verify_password_async, AuthUser, ACCESS_TOKEN_TTL_MINUTES,
};
use crate::error::{AppError, AppResult};
use crate::state::AppState;

const OWNER_SETUP_ADVISORY_KEY: i64 = 7_391_827_361_928_379;

#[derive(Debug, Deserialize)]
pub struct SetupRequest {
    pub username: String,
    pub password: String,
    pub device_name: String,
    pub platform: String,
    #[serde(default = "default_app_version")]
    pub app_version: String,
}

#[derive(Debug, Deserialize)]
pub struct LoginRequest {
    pub username: String,
    pub password: String,
    pub device_id: Option<Uuid>,
    pub device_name: String,
    pub platform: String,
    #[serde(default = "default_app_version")]
    pub app_version: String,
}

#[derive(Debug, Deserialize)]
pub struct RefreshRequest {
    pub refresh_token: String,
    pub app_version: Option<String>,
}

fn default_app_version() -> String {
    "0.1.0".to_string()
}

#[derive(Debug, Serialize)]
pub struct AuthTokenResponse {
    pub access_token: String,
    pub refresh_token: String,
    pub token_type: &'static str,
    pub expires_in_seconds: i64,
    pub user_id: Uuid,
    pub device_id: Uuid,
}

#[derive(Debug, Serialize, FromRow)]
pub struct DeviceDto {
    pub id: Uuid,
    pub name: String,
    pub platform: String,
    pub app_version: String,
    pub revoked_at: Option<DateTime<Utc>>,
    pub last_seen_at: DateTime<Utc>,
    pub created_at: DateTime<Utc>,
}

fn validate_platform(platform: &str) -> AppResult<&str> {
    match platform {
        "windows" | "android" | "ios" | "linux" | "web" => Ok(platform),
        _ => Err(AppError::BadRequest(
            "Plataforma inválida (esperado: windows, android, ios, linux ou web)".to_string(),
        )),
    }
}

/// Cria o único usuário dono do servidor (protegido contra TOCTOU via advisory lock).
pub async fn setup_owner(
    State(state): State<AppState>,
    Json(req): Json<SetupRequest>,
) -> AppResult<Json<AuthTokenResponse>> {
    let username = req.username.trim().to_string();
    if username.len() < 3 {
        return Err(AppError::BadRequest(
            "Nome de usuário deve ter pelo menos 3 caracteres".to_string(),
        ));
    }
    validate_platform(&req.platform)?;

    // Calcula Argon2id em spawn_blocking ANTES de adquirir o lock da transação
    let password_hash = hash_password_async(req.password).await?;
    let user_id = Uuid::now_v7();
    let device_id = Uuid::now_v7();
    let (refresh_raw, refresh_hash) = generate_refresh_token();

    let mut tx = state.pool.begin().await?;
    sqlx::query("SELECT pg_advisory_xact_lock($1)")
        .bind(OWNER_SETUP_ADVISORY_KEY)
        .execute(&mut *tx)
        .await?;

    let existing_count: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM users")
        .fetch_one(&mut *tx)
        .await?;
    if existing_count > 0 {
        return Err(AppError::Conflict(
            "Servidor já inicializado; utilize /api/v1/auth/login".to_string(),
        ));
    }

    sqlx::query("INSERT INTO users (id, username, password_hash) VALUES ($1, $2, $3)")
        .bind(user_id)
        .bind(&username)
        .bind(&password_hash)
        .execute(&mut *tx)
        .await?;

    sqlx::query(
        r#"
        INSERT INTO devices (id, user_id, name, platform, app_version, refresh_token_hash)
        VALUES ($1, $2, $3, $4, $5, $6)
        "#,
    )
    .bind(device_id)
    .bind(user_id)
    .bind(req.device_name.trim())
    .bind(&req.platform)
    .bind(&req.app_version)
    .bind(&refresh_hash)
    .execute(&mut *tx)
    .await?;
    tx.commit().await?;

    state
        .set_cached_device(device_id, user_id, true, req.device_name.trim().to_string())
        .await;
    let access_token = issue_access_token(user_id, device_id, &state.jwt_encoding_key)?;

    Ok(Json(AuthTokenResponse {
        access_token,
        refresh_token: refresh_raw,
        token_type: "Bearer",
        expires_in_seconds: ACCESS_TOKEN_TTL_MINUTES * 60,
        user_id,
        device_id,
    }))
}

pub async fn login(
    State(state): State<AppState>,
    Json(req): Json<LoginRequest>,
) -> AppResult<Json<AuthTokenResponse>> {
    validate_platform(&req.platform)?;

    let user: Option<(Uuid, String)> =
        sqlx::query_as("SELECT id, password_hash FROM users WHERE username = $1")
            .bind(req.username.trim())
            .fetch_optional(&state.pool)
            .await?;

    let (user_id, password_hash) = user
        .ok_or_else(|| AppError::Unauthorized("Credenciais inválidas".to_string()))?;

    if !verify_password_async(req.password, password_hash).await? {
        return Err(AppError::Unauthorized("Credenciais inválidas".to_string()));
    }

    let (refresh_raw, refresh_hash) = generate_refresh_token();
    let device_id = req.device_id.unwrap_or_else(Uuid::now_v7);

    let affected = sqlx::query(
        r#"
        INSERT INTO devices (id, user_id, name, platform, app_version, refresh_token_hash, revoked_at, last_seen_at)
        VALUES ($1, $2, $3, $4, $5, $6, NULL, now())
        ON CONFLICT (id) DO UPDATE SET
            name = EXCLUDED.name,
            platform = EXCLUDED.platform,
            app_version = EXCLUDED.app_version,
            refresh_token_hash = EXCLUDED.refresh_token_hash,
            revoked_at = NULL,
            last_seen_at = now()
        WHERE devices.user_id = $2
        "#,
    )
    .bind(device_id)
    .bind(user_id)
    .bind(req.device_name.trim())
    .bind(&req.platform)
    .bind(&req.app_version)
    .bind(&refresh_hash)
    .execute(&state.pool)
    .await?
    .rows_affected();

    if affected == 0 {
        return Err(AppError::Conflict(
            "device_id pertence a outro usuário".to_string(),
        ));
    }

    state
        .set_cached_device(device_id, user_id, true, req.device_name.trim().to_string())
        .await;
    let access_token = issue_access_token(user_id, device_id, &state.jwt_encoding_key)?;

    Ok(Json(AuthTokenResponse {
        access_token,
        refresh_token: refresh_raw,
        token_type: "Bearer",
        expires_in_seconds: ACCESS_TOKEN_TTL_MINUTES * 60,
        user_id,
        device_id,
    }))
}

pub async fn refresh(
    State(state): State<AppState>,
    Json(req): Json<RefreshRequest>,
) -> AppResult<Json<AuthTokenResponse>> {
    let incoming_hash = hash_refresh_token(req.refresh_token.trim());
    let (new_raw, new_hash) = generate_refresh_token();

    let updated: Option<(Uuid, Uuid, String)> = sqlx::query_as(
        r#"
        UPDATE devices
        SET refresh_token_hash = $1,
            app_version = COALESCE($2, app_version),
            last_seen_at = now()
        WHERE refresh_token_hash = $3
          AND revoked_at IS NULL
        RETURNING id, user_id, name
        "#,
    )
    .bind(&new_hash)
    .bind(req.app_version.as_deref())
    .bind(&incoming_hash)
    .fetch_optional(&state.pool)
    .await?;

    let (device_id, user_id, device_name) = updated
        .ok_or_else(|| AppError::Unauthorized("Refresh token inválido ou revogado".to_string()))?;

    state
        .set_cached_device(device_id, user_id, true, device_name)
        .await;
    let access_token = issue_access_token(user_id, device_id, &state.jwt_encoding_key)?;

    Ok(Json(AuthTokenResponse {
        access_token,
        refresh_token: new_raw,
        token_type: "Bearer",
        expires_in_seconds: ACCESS_TOKEN_TTL_MINUTES * 60,
        user_id,
        device_id,
    }))
}

pub async fn logout(
    State(state): State<AppState>,
    auth: AuthUser,
) -> AppResult<Json<serde_json::Value>> {
    sqlx::query("UPDATE devices SET revoked_at = now() WHERE id = $1 AND user_id = $2")
        .bind(auth.device_id)
        .bind(auth.user_id)
        .execute(&state.pool)
        .await?;

    state.invalidate_cached_device(auth.device_id).await;
    Ok(Json(serde_json::json!({ "status": "revoked" })))
}

pub async fn list_devices(
    State(state): State<AppState>,
    auth: AuthUser,
) -> AppResult<Json<Vec<DeviceDto>>> {
    let devices = sqlx::query_as::<_, DeviceDto>(
        r#"
        SELECT id, name, platform, app_version, revoked_at, last_seen_at, created_at
        FROM devices
        WHERE user_id = $1
        ORDER BY last_seen_at DESC
        "#,
    )
    .bind(auth.user_id)
    .fetch_all(&state.pool)
    .await?;

    Ok(Json(devices))
}

pub async fn revoke_device(
    State(state): State<AppState>,
    auth: AuthUser,
    Path(target_device_id): Path<Uuid>,
) -> AppResult<Json<serde_json::Value>> {
    let result = sqlx::query(
        "UPDATE devices SET revoked_at = now() WHERE id = $1 AND user_id = $2 AND revoked_at IS NULL",
    )
    .bind(target_device_id)
    .bind(auth.user_id)
    .execute(&state.pool)
    .await?;

    if result.rows_affected() == 0 {
        return Err(AppError::NotFound(
            "Dispositivo não encontrado ou já revogado".to_string(),
        ));
    }

    state.invalidate_cached_device(target_device_id).await;
    Ok(Json(
        serde_json::json!({ "revoked_device_id": target_device_id }),
    ))
}
