mod auth;
mod calendar_engine;
mod config;
mod error;
mod routes;
mod state;
mod sync_log;
mod worker;

use std::time::Duration;

use sqlx::postgres::{PgConnectOptions, PgPoolOptions};
use tokio::net::TcpListener;
use tokio::sync::watch;
use tracing_subscriber::EnvFilter;

use crate::config::Config;
use crate::state::AppState;

#[tokio::main]
async fn main() -> Result<(), Box<dyn std::error::Error>> {
    tracing_subscriber::fmt()
        .with_env_filter(
            EnvFilter::try_from_default_env()
                .unwrap_or_else(|_| EnvFilter::new("info,cloud_server=info")),
        )
        .json()
        .init();

    let cfg = Config::from_env().map_err(|e| {
        tracing::error!(error = %e, "Configuração inválida");
        e
    })?;

    // Usa PgConnectOptions separados (nunca quebra se a senha contiver @, #, ?, :, %)
    let pg_opts = PgConnectOptions::new()
        .host(&cfg.pg_host)
        .port(cfg.pg_port)
        .username(&cfg.pg_user)
        .password(&cfg.pg_password)
        .database(&cfg.pg_database);

    tracing::info!(
        host = %cfg.pg_host,
        port = cfg.pg_port,
        db = %cfg.pg_database,
        "Conectando ao PostgreSQL..."
    );

    let pool = PgPoolOptions::new()
        .max_connections(15)
        .acquire_timeout(Duration::from_secs(10))
        .connect_with(pg_opts)
        .await?;

    tracing::info!("Aplicando migrations SQLx...");
    sqlx::migrate!("./migrations").run(&pool).await?;

    let bind_addr = cfg.bind_addr.clone();
    let (shutdown_tx, shutdown_rx) = watch::channel(false);
    let state = AppState::new(pool, cfg, shutdown_rx);

    worker::spawn_workers(state.clone());

    let app = routes::build_router(state.clone());
    let listener = TcpListener::bind(&bind_addr).await?;
    tracing::info!(addr = %bind_addr, "Private Cloud Server API escutando");

    axum::serve(listener, app)
        .with_graceful_shutdown(shutdown_signal(shutdown_tx))
        .await?;

    // Aguarda até 15s pelos workers ativos antes de encerrar o processo
    let _ = tokio::time::timeout(Duration::from_secs(15), async {
        let _ = state
            .media_semaphore
            .acquire_many(state.config.media_worker_concurrency as u32)
            .await;
    })
    .await;

    Ok(())
}

async fn shutdown_signal(shutdown_tx: watch::Sender<bool>) {
    let ctrl_c = async {
        let _ = tokio::signal::ctrl_c().await;
    };

    #[cfg(unix)]
    let terminate = async {
        if let Ok(mut sig) =
            tokio::signal::unix::signal(tokio::signal::unix::SignalKind::terminate())
        {
            sig.recv().await;
        }
    };

    #[cfg(not(unix))]
    let terminate = std::future::pending::<()>();

    tokio::select! {
        _ = ctrl_c => {},
        _ = terminate => {},
    }
    tracing::info!("Sinal de encerramento recebido; drenando conexões e workers...");
    let _ = shutdown_tx.send(true);
}
