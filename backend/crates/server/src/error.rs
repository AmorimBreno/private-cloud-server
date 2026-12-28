use axum::http::StatusCode;
use axum::response::{IntoResponse, Response};
use axum::Json;
use serde_json::json;
use thiserror::Error;

#[derive(Debug, Error)]
#[allow(dead_code)]
pub enum AppError {
    #[error("Requisição inválida: {0}")]
    BadRequest(String),

    #[error("Não autorizado: {0}")]
    Unauthorized(String),

    #[error("Acesso proibido: {0}")]
    Forbidden(String),

    #[error("Recurso não encontrado: {0}")]
    NotFound(String),

    #[error("Conflito: {0}")]
    Conflict(String),

    #[error("Serviço indisponível: {0}")]
    ServiceUnavailable(String),

    #[error("Erro de banco de dados: {0}")]
    Database(#[from] sqlx::Error),

    #[error("Erro de I/O: {0}")]
    Io(#[from] std::io::Error),

    #[error("Erro interno: {0}")]
    Internal(String),
}

impl IntoResponse for AppError {
    fn into_response(self) -> Response {
        let (status, code, message) = match &self {
            Self::BadRequest(msg) => (StatusCode::BAD_REQUEST, "bad_request", msg.clone()),
            Self::Unauthorized(msg) => (StatusCode::UNAUTHORIZED, "unauthorized", msg.clone()),
            Self::Forbidden(msg) => (StatusCode::FORBIDDEN, "forbidden", msg.clone()),
            Self::NotFound(msg) => (StatusCode::NOT_FOUND, "not_found", msg.clone()),
            Self::Conflict(msg) => (StatusCode::CONFLICT, "conflict", msg.clone()),
            Self::ServiceUnavailable(msg) => (
                StatusCode::SERVICE_UNAVAILABLE,
                "service_unavailable",
                msg.clone(),
            ),
            Self::Database(err) => {
                if let sqlx::Error::Database(db_err) = err {
                    match db_err.code().as_deref() {
                        Some("23505") => {
                            return (
                                StatusCode::CONFLICT,
                                Json(json!({
                                    "error": "unique_violation",
                                    "message": "Registro duplicado já existe"
                                })),
                            )
                                .into_response();
                        }
                        Some("23503" | "23514" | "22P02") => {
                            return (
                                StatusCode::BAD_REQUEST,
                                Json(json!({
                                    "error": "constraint_violation",
                                    "message": "Dados violam restrição de integridade ou formato"
                                })),
                            )
                                .into_response();
                        }
                        _ => {}
                    }
                }
                tracing::error!(error = %err, "Database error");
                (
                    StatusCode::INTERNAL_SERVER_ERROR,
                    "database_error",
                    "Erro interno de banco de dados".to_string(),
                )
            }
            Self::Io(err) => {
                tracing::error!(error = %err, "I/O error");
                (
                    StatusCode::INTERNAL_SERVER_ERROR,
                    "io_error",
                    "Erro de leitura/escrita em disco".to_string(),
                )
            }
            Self::Internal(msg) => {
                tracing::error!(error = %msg, "Internal error");
                (
                    StatusCode::INTERNAL_SERVER_ERROR,
                    "internal_error",
                    "Erro interno do servidor".to_string(),
                )
            }
        };

        (status, Json(json!({ "error": code, "message": message }))).into_response()
    }
}

pub type AppResult<T> = Result<T, AppError>;
