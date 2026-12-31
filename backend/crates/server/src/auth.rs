use argon2::password_hash::rand_core::OsRng;
use argon2::password_hash::{PasswordHash, PasswordHasher, PasswordVerifier, SaltString};
use argon2::Argon2;
use axum::extract::FromRequestParts;
use axum::http::header::AUTHORIZATION;
use axum::http::request::Parts;
use chrono::{Duration, Utc};
use jsonwebtoken::{decode, encode, DecodingKey, EncodingKey, Header, Validation};
use rand::RngCore;
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use uuid::Uuid;

use crate::error::{AppError, AppResult};
use crate::state::AppState;

pub const ACCESS_TOKEN_TTL_MINUTES: i64 = 15;
const MAX_PASSWORD_LEN: usize = 256;

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AccessClaims {
    pub sub: Uuid,
    pub device_id: Uuid,
    pub exp: usize,
    pub iat: usize,
}

#[derive(Debug, Clone)]
pub struct AuthUser {
    pub user_id: Uuid,
    pub device_id: Uuid,
}

/// Executa Argon2id em `spawn_blocking` para nunca travar o event loop async do Tokio.
pub async fn hash_password_async(password: String) -> AppResult<String> {
    if password.len() < 8 {
        return Err(AppError::BadRequest(
            "A senha deve ter pelo menos 8 caracteres".to_string(),
        ));
    }
    if password.len() > MAX_PASSWORD_LEN {
        return Err(AppError::BadRequest(
            "A senha excede o limite máximo de 256 caracteres".to_string(),
        ));
    }
    tokio::task::spawn_blocking(move || {
        let salt = SaltString::generate(&mut OsRng);
        Argon2::default()
            .hash_password(password.as_bytes(), &salt)
            .map(|h| h.to_string())
            .map_err(|e| AppError::Internal(format!("Falha ao gerar hash Argon2id: {e}")))
    })
    .await
    .map_err(|e| AppError::Internal(format!("Falha no spawn_blocking Argon2id: {e}")))?
}

pub async fn verify_password_async(password: String, password_hash: String) -> AppResult<bool> {
    if password.len() > MAX_PASSWORD_LEN {
        return Ok(false);
    }
    tokio::task::spawn_blocking(move || {
        let parsed = PasswordHash::new(&password_hash)
            .map_err(|e| AppError::Internal(format!("Hash armazenado inválido: {e}")))?;
        Ok(Argon2::default()
            .verify_password(password.as_bytes(), &parsed)
            .is_ok())
    })
    .await
    .map_err(|e| AppError::Internal(format!("Falha no spawn_blocking Argon2id: {e}")))?
}

pub fn generate_refresh_token() -> (String, String) {
    let mut bytes = [0u8; 32];
    rand::rngs::OsRng.fill_bytes(&mut bytes);
    let raw = hex::encode(bytes);
    let hash = hash_refresh_token(&raw);
    (raw, hash)
}

pub fn hash_refresh_token(raw_token: &str) -> String {
    let mut hasher = Sha256::new();
    hasher.update(raw_token.as_bytes());
    hex::encode(hasher.finalize())
}

pub fn issue_access_token(
    user_id: Uuid,
    device_id: Uuid,
    encoding_key: &EncodingKey,
) -> AppResult<String> {
    let now = Utc::now();
    let exp = (now + Duration::minutes(ACCESS_TOKEN_TTL_MINUTES)).timestamp() as usize;
    let claims = AccessClaims {
        sub: user_id,
        device_id,
        iat: now.timestamp() as usize,
        exp,
    };
    encode(&Header::default(), &claims, encoding_key)
        .map_err(|e| AppError::Internal(format!("Falha ao emitir JWT: {e}")))
}

pub fn verify_access_token(token: &str, decoding_key: &DecodingKey) -> AppResult<AccessClaims> {
    let data = decode::<AccessClaims>(token, decoding_key, &Validation::default())
        .map_err(|_| AppError::Unauthorized("Token JWT inválido ou expirado".to_string()))?;
    Ok(data.claims)
}

pub async fn is_device_active(state: &AppState, device_id: Uuid, user_id: Uuid) -> AppResult<bool> {
    if let Some(active) = state.get_cached_device(device_id, user_id).await {
        return Ok(active);
    }

    let row: Option<(bool, String)> = sqlx::query_as(
        "SELECT (revoked_at IS NULL), name FROM devices WHERE id = $1 AND user_id = $2",
    )
    .bind(device_id)
    .bind(user_id)
    .fetch_optional(&state.pool)
    .await?;

    let (is_active, name) = match row {
        Some((act, nm)) => (act, nm),
        None => (false, String::new()),
    };
    state
        .set_cached_device(device_id, user_id, is_active, name)
        .await;
    Ok(is_active)
}

impl FromRequestParts<AppState> for AuthUser {
    type Rejection = AppError;

    async fn from_request_parts(
        parts: &mut Parts,
        state: &AppState,
    ) -> Result<Self, Self::Rejection> {
        let header = parts
            .headers
            .get(AUTHORIZATION)
            .and_then(|v| v.to_str().ok())
            .ok_or_else(|| AppError::Unauthorized("Cabeçalho Authorization ausente".to_string()))?;

        let token = header
            .strip_prefix("Bearer ")
            .ok_or_else(|| AppError::Unauthorized("Formato esperado: Bearer <token>".to_string()))?;

        let claims = verify_access_token(token, &state.jwt_decoding_key)?;

        if !is_device_active(state, claims.device_id, claims.sub).await? {
            return Err(AppError::Unauthorized(
                "Sessão do dispositivo revogada ou inexistente".to_string(),
            ));
        }

        Ok(AuthUser {
            user_id: claims.sub,
            device_id: claims.device_id,
        })
    }
}
