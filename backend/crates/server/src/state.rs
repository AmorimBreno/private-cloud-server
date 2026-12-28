use std::sync::Arc;
use std::time::Duration;

use sqlx::PgPool;
use tokio::sync::{Mutex, Semaphore};
use tokio::time::Instant;

use crate::config::Config;

#[derive(Clone)]
pub struct AppState {
    pub pool: PgPool,
    pub config: Arc<Config>,
    pub http_client: reqwest::Client,
    pub media_semaphore: Arc<Semaphore>,
    pub jikan_last_call: Arc<Mutex<Instant>>,
}

impl AppState {
    pub fn new(pool: PgPool, config: Config) -> Self {
        let media_concurrency = config.media_worker_concurrency;
        let http_client = reqwest::Client::builder()
            .timeout(Duration::from_secs(20))
            .user_agent("private-cloud-server/0.1.0")
            .build()
            .expect("Falha ao inicializar cliente HTTP");

        Self {
            pool,
            config: Arc::new(config),
            http_client,
            media_semaphore: Arc::new(Semaphore::new(media_concurrency)),
            jikan_last_call: Arc::new(Mutex::new(
                Instant::now()
                    .checked_sub(Duration::from_secs(5))
                    .unwrap_or_else(Instant::now),
            )),
        }
    }

    /// Respeita o rate limit global da Jikan v4 (ex.: 1 req/s) entre requisições e workers.
    pub async fn wait_jikan_rate_limit(&self) {
        let min_interval = Duration::from_millis(1000 / u64::from(self.config.jikan_rate_limit_rps.max(1)));
        let mut last = self.jikan_last_call.lock().await;
        let elapsed = last.elapsed();
        if elapsed < min_interval {
            tokio::time::sleep(min_interval - elapsed).await;
        }
        *last = Instant::now();
    }
}
