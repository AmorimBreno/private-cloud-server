pub mod auth;
pub mod entertainment;
pub mod health;
pub mod nodes;
pub mod notes;
pub mod releases;
pub mod search;
pub mod shelf;
pub mod sync;
pub mod system;
pub mod tus;

use axum::extract::{DefaultBodyLimit, Request, State};
use axum::http::header::{HeaderName, AUTHORIZATION, CONTENT_TYPE};
use axum::http::{HeaderValue, Method};
use axum::middleware::{self, Next};
use axum::response::Response;
use axum::routing::{delete, get, patch, post, put};
use axum::Router;
use tower_http::cors::{AllowOrigin, CorsLayer};
use tower_http::trace::TraceLayer;

use crate::state::AppState;

static X_MIN_APP_VERSION: HeaderName = HeaderName::from_static("x-min-app-version");

async fn attach_compat_headers(
    State(state): State<AppState>,
    req: Request,
    next: Next,
) -> Response {
    let mut resp = next.run(req).await;
    resp.headers_mut().insert(
        X_MIN_APP_VERSION.clone(),
        state.min_app_version_header.clone(),
    );
    resp
}

pub fn build_router(state: AppState) -> Router {
    let sync_push_router = Router::new()
        .route("/sync/push", post(sync::push_ops))
        .layer(DefaultBodyLimit::max(16 * 1024 * 1024));

    let api_v1 = Router::new()
        .route("/health", get(health::health_check))
        // Sistema, Armazenamento & Home Unificada (Fixados / Recentes)
        .route("/system/storage", get(system::get_storage_overview))
        .route("/home/overview", get(system::get_home_overview))
        .route("/home/opened", post(system::mark_entity_opened))
        // Auth & Dispositivos
        .route("/auth/setup", post(auth::setup_owner))
        .route("/auth/login", post(auth::login))
        .route("/auth/refresh", post(auth::refresh))
        .route("/auth/logout", post(auth::logout))
        .route("/devices", get(auth::list_devices))
        .route("/devices/{id}", delete(auth::revoke_device))
        // Busca Global PT-BR (Arquivos, Notas, Entretenimento, Pessoas)
        .route("/search", get(search::global_search))
        // Drive (Ponteiros, Pastas, Lixeira, Breadcrumbs, Stats, Streaming Range, Thumbnails, Propriedades)
        .route("/nodes", get(nodes::list_nodes))
        .route("/nodes/trash", get(nodes::list_trash))
        .route("/nodes/folders", post(nodes::create_folder))
        .route(
            "/nodes/{id}",
            get(nodes::get_node)
                .patch(nodes::patch_node)
                .delete(nodes::delete_node),
        )
        .route("/nodes/{id}/restore", post(nodes::restore_node))
        .route("/nodes/{id}/copy", post(nodes::copy_node))
        .route("/nodes/{id}/activity", get(nodes::list_node_activity))
        .route("/nodes/{id}/breadcrumbs", get(nodes::get_breadcrumbs))
        .route("/nodes/{id}/stats", get(nodes::get_folder_stats))
        .route(
            "/nodes/{id}/content",
            get(nodes::download_node_content).head(nodes::download_node_content),
        )
        .route("/thumbnails/{hash}/{variant}", get(nodes::get_thumbnail))
        .route(
            "/properties",
            get(nodes::list_properties).post(nodes::create_property),
        )
        // Sync Offline-First (Push em lote + Pull paginado)
        .merge(sync_push_router)
        .route("/sync/pull", get(sync::pull_events))
        // Anotações (Notion + Cadernos à Mão) e Grafo (@ menções e backlinks)
        .route("/notes", get(notes::list_notes).post(notes::create_note))
        .route(
            "/notes/{id}",
            patch(notes::patch_note).delete(notes::delete_note),
        )
        .route(
            "/notes/{id}/blocks",
            get(notes::list_blocks).post(notes::upsert_block),
        )
        .route("/links", get(notes::list_links).post(notes::create_link))
        .route("/links/{id}", delete(notes::delete_link))
        // Entretenimento (Estante Livros/Mangás + Assistir Filmes/Séries/Animes + Lombadas/Volumes/Paginação)
        .route("/catalog/search", get(entertainment::search_catalog))
        .route("/catalog/covers/{id}", get(entertainment::get_catalog_cover))
        .route(
            "/catalog/backdrops/{id}",
            get(entertainment::get_catalog_backdrop),
        )
        .route("/catalog/spines/{id}", get(shelf::get_catalog_spine))
        .route(
            "/catalog/volumes/{entry_id}/{vol}/{kind}",
            get(shelf::get_volume_asset),
        )
        .route(
            "/entertainment",
            get(entertainment::list_entries).post(entertainment::create_entry),
        )
        .route(
            "/entertainment/shelf/pointers",
            get(shelf::get_shelf_pointers),
        )
        .route(
            "/entertainment/shelf/window",
            get(shelf::get_shelf_window),
        )
        .route(
            "/entertainment/upcoming",
            get(entertainment::list_upcoming),
        )
        .route(
            "/entertainment/recommendations",
            get(entertainment::list_recommendations),
        )
        .route(
            "/entertainment/recommendations/dismiss",
            post(entertainment::dismiss_recommendation),
        )
        .route(
            "/entertainment/shelf/decorations",
            get(entertainment::list_shelf_decorations).post(entertainment::upsert_shelf_decoration),
        )
        .route(
            "/entertainment/shelf/decorations/{id}",
            delete(entertainment::delete_shelf_decoration),
        )
        .route(
            "/entertainment/{id}",
            get(entertainment::get_entry_detail)
                .patch(entertainment::patch_entry)
                .delete(entertainment::delete_entry),
        )
        .route(
            "/entertainment/{id}/volumes",
            get(shelf::list_volumes).post(shelf::upsert_volume),
        )
        .route(
            "/entertainment/{id}/spine/search-references",
            get(shelf::search_spine_references),
        )
        .route(
            "/entertainment/{id}/spine/generate",
            post(shelf::trigger_spine_generation),
        )
        .route(
            "/entertainment/{id}/spine",
            put(shelf::upload_manual_spine).layer(DefaultBodyLimit::max(6 * 1024 * 1024)),
        )
        .route(
            "/entertainment/{id}/advance",
            post(entertainment::advance_progress),
        )
        .route(
            "/entertainment/{id}/episodes",
            get(entertainment::list_episodes),
        )
        .route(
            "/entertainment/{id}/episodes/{ep_id}",
            patch(entertainment::patch_episode),
        )
        // Auto-Update Releases
        .route("/app/releases", post(releases::publish_release))
        .route("/app/releases/latest", get(releases::get_latest_release))
        .route(
            "/app/releases/{id}/download",
            get(releases::download_release),
        );

    // Restringe CORS por allowlist explícita (apps nativos Flutter não precisam de CORS;
    // bloqueia páginas arbitrárias no navegador do PC de acessarem a API via Tailscale)
    let allowed_origins: Vec<HeaderValue> = state
        .config
        .cors_allowed_origins
        .iter()
        .filter_map(|o| HeaderValue::from_str(o).ok())
        .collect();
    let cors = CorsLayer::new()
        .allow_origin(AllowOrigin::list(allowed_origins))
        .allow_methods([
            Method::GET,
            Method::POST,
            Method::PUT,
            Method::PATCH,
            Method::DELETE,
            Method::HEAD,
        ])
        .allow_headers([AUTHORIZATION, CONTENT_TYPE]);

    // TraceLayer redatado: loga apenas método e path (nunca query string!)
    let trace_layer = TraceLayer::new_for_http().make_span_with(|req: &Request| {
        tracing::info_span!(
            "http_request",
            method = %req.method(),
            path = %req.uri().path(),
        )
    });

    Router::new()
        .nest("/api/v1", api_v1)
        .route("/internal/tus-hooks", post(tus::handle_tus_hook))
        .layer(middleware::from_fn_with_state(
            state.clone(),
            attach_compat_headers,
        ))
        .layer(trace_layer)
        .layer(cors)
        .with_state(state)
}
