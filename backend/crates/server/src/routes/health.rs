use axum::extract::State;
use axum::http::StatusCode;
use axum::Json;
use cloud_core::SERVER_OP_SCHEMA_VERSION;
use serde_json::{json, Value};

use crate::state::AppState;

/// Healthcheck real: valida PostgreSQL (SELECT 1) e disponibilidade do STORAGE_ROOT (+ sentinela).
pub async fn health_check(State(state): State<AppState>) -> (StatusCode, Json<Value>) {
    let db_ok = sqlx::query_scalar::<_, i32>("SELECT 1")
        .fetch_one(&state.pool)
        .await
        .is_ok();

    let storage_root = &state.config.storage_root;
    let storage_ok = if state.config.require_storage_sentinel {
        storage_root.join(".storage-ready").is_file()
    } else {
        storage_root.is_dir()
    };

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
