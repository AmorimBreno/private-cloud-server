pub mod auth;
pub mod entertainment;
pub mod health;
pub mod nodes;
pub mod notes;
pub mod releases;
pub mod sync;
pub mod tus;

use axum::extract::{Request, State};
use axum::http::header::HeaderName;
use axum::http::HeaderValue;
use axum::middleware::{self, Next};
use axum::response::Response;
use axum::routing::{delete, get, patch, post};
use axum::Router;
use tower_http::cors::CorsLayer;
use tower_http::trace::TraceLayer;

use crate::state::AppState;

static X_MIN_APP_VERSION: HeaderName = HeaderName::from_static("x-min-app-version");

async fn attach_compat_headers(
    State(state): State<AppState>,
    req: Request,
    next: Next,
) -> Response {
    let mut resp = next.run(req).await;
    if let Ok(val) = HeaderValue::from_str(&state.config.app_min_compatible_version) {
        resp.headers_mut().insert(X_MIN_APP_VERSION.clone(), val);
    }
    resp
}

pub fn build_router(state: AppState) -> Router {
    let api_v1 = Router::new()
        .route("/health", get(health::health_check))
        // Auth & Dispositivos
        .route("/auth/setup", post(auth::setup_owner))
        .route("/auth/login", post(auth::login))
        .route("/auth/refresh", post(auth::refresh))
        .route("/auth/logout", post(auth::logout))
        .route("/devices", get(auth::list_devices))
        .route("/devices/{id}", delete(auth::revoke_device))
        // Drive (Ponteiros, Pastas, Streaming Range, Thumbnails, Propriedades Customizadas)
        .route("/nodes", get(nodes::list_nodes))
        .route("/nodes/folders", post(nodes::create_folder))
        .route(
            "/nodes/{id}",
            get(nodes::get_node)
                .patch(nodes::patch_node)
                .delete(nodes::delete_node),
        )
        .route("/nodes/{id}/content", get(nodes::download_node_content))
        .route("/thumbnails/{hash}/{variant}", get(nodes::get_thumbnail))
        .route(
            "/properties",
            get(nodes::list_properties).post(nodes::create_property),
        )
        // Sync Offline-First (Push Outbox + Pull Delta)
        .route("/sync/push", post(sync::push_ops))
        .route("/sync/pull", get(sync::pull_events))
        // Anotações (Notion + Cadernos à Mão) e Grafo
        .route("/notes", get(notes::list_notes).post(notes::create_note))
        .route(
            "/notes/{id}/blocks",
            get(notes::list_blocks).post(notes::upsert_block),
        )
        .route("/links", get(notes::list_links).post(notes::create_link))
        // Entretenimento (Jikan/MAL + TMDB)
        .route("/catalog/search", get(entertainment::search_catalog))
        .route(
            "/entertainment",
            get(entertainment::list_entries).post(entertainment::create_entry),
        )
        .route("/entertainment/{id}", patch(entertainment::patch_entry))
        .route(
            "/entertainment/{id}/episodes",
            get(entertainment::list_episodes),
        )
        // Auto-Update Releases
        .route(
            "/app/releases",
            post(releases::publish_release),
        )
        .route("/app/releases/latest", get(releases::get_latest_release))
        .route(
            "/app/releases/{id}/download",
            get(releases::download_release),
        );

    Router::new()
        .nest("/api/v1", api_v1)
        // Endpoint interno exclusivo da rede Docker (Caddy roteia apenas /api/* e /uploads/*)
        .route("/internal/tus-hooks", post(tus::handle_tus_hook))
        .layer(middleware::from_fn_with_state(
            state.clone(),
            attach_compat_headers,
        ))
        .layer(TraceLayer::new_for_http())
        .layer(CorsLayer::permissive())
        .with_state(state)
}
