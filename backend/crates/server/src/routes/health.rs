use std::time::Duration;

use axum::extract::State;
use axum::http::StatusCode;
use axum::Json;
use cloud_core::SERVER_OP_SCHEMA_VERSION;
use serde_json::{json, Value};

use crate::state::AppState;

/// Healthcheck real não-bloqueante: valida PostgreSQL (`SELECT 1`) e storage com timeout de 3s.
pub async fn health_check(State(state): State<AppState>) -> (StatusCode, Json<Value>) {
    let db_ok = tokio::time::timeout(
        Duration::from_secs(3),
        sqlx::query_scalar::<_, i32>("SELECT 1").fetch_one(&state.pool),
    )
    .await
    .map(|r| r.is_ok())
    .unwrap_or(false);

    let check_path = if state.config.require_storage_sentinel {
        state.config.storage_root.join(".storage-ready")
    } else {
        state.config.storage_root.clone()
    };

    let storage_ok = tokio::time::timeout(
        Duration::from_secs(3),
        tokio::fs::try_exists(&check_path),
    )
    .await
    .map(|r| r.unwrap_or(false))
    .unwrap_or(false);

    let healthy = db_ok && storage_ok;
    let status = if healthy {
        StatusCode::OK
    } else {
        StatusCode::SERVICE_UNAVAILABLE
    };

    (
        status,
        Json(json!({
            "status": if healthy { "ok" } else { "degraded" },
            "service": "private-cloud-server-api",
            "database": if db_ok { "ok" } else { "error" },
            "storage": if storage_ok { "ok" } else { "unmounted_or_missing_sentinel" },
            "op_schema_version": SERVER_OP_SCHEMA_VERSION,
            "min_app_version": state.config.app_min_compatible_version,
        })),
    )
}
