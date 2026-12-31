use std::collections::HashMap;
use std::sync::Arc;
use std::time::Duration;

use axum::body::Bytes;
use axum::http::HeaderValue;
use jsonwebtoken::{DecodingKey, EncodingKey};
use sqlx::PgPool;
use tokio::sync::{watch, Mutex, Notify, RwLock, Semaphore};
use tokio::time::Instant;
use uuid::Uuid;

use crate::config::Config;

const DEVICE_CACHE_TTL: Duration = Duration::from_secs(120);
const THUMB_CACHE_MAX_BYTES: usize = 32 * 1024 * 1024; // 32 MiB (~1.500-2.500 thumbs quentes em RAM)

#[derive(Debug, Clone)]
pub struct CachedDevice {
    pub user_id: Uuid,
    pub active: bool,
    pub name: String,
    pub cached_at: Instant,
}

#[derive(Default)]
struct ThumbMemCache {
    entries: HashMap<String, (Bytes, Instant)>,
    total_bytes: usize,
}

#[derive(Clone)]
pub struct AppState {
    pub pool: PgPool,
    pub config: Arc<Config>,
    pub http_client: reqwest::Client,
    pub jwt_encoding_key: Arc<EncodingKey>,
    pub jwt_decoding_key: Arc<DecodingKey>,
    pub min_app_version_header: HeaderValue,
    pub media_semaphore: Arc<Semaphore>,
    pub catalog_semaphore: Arc<Semaphore>,
    pub media_notify: Arc<Notify>,
    pub catalog_notify: Arc<Notify>,
    pub shutdown_rx: watch::Receiver<bool>,
    pub jikan_last_call: Arc<Mutex<Instant>>,
    device_cache: Arc<RwLock<HashMap<Uuid, CachedDevice>>>,
    thumb_cache: Arc<RwLock<ThumbMemCache>>,
}

impl AppState {
    pub fn new(pool: PgPool, config: Config, shutdown_rx: watch::Receiver<bool>) -> Self {
        let media_concurrency = config.media_worker_concurrency;
        let http_client = reqwest::Client::builder()
            .timeout(Duration::from_secs(25))
            .user_agent("private-cloud-server/0.6.0 (personal-self-hosted)")
            .build()
            .expect("Falha ao inicializar cliente HTTP");

        let jwt_encoding_key = Arc::new(EncodingKey::from_secret(config.jwt_secret.as_bytes()));
        let jwt_decoding_key = Arc::new(DecodingKey::from_secret(config.jwt_secret.as_bytes()));
        let min_app_version_header = HeaderValue::from_str(&config.app_min_compatible_version)
            .unwrap_or_else(|_| HeaderValue::from_static("0.1.0"));

        Self {
            pool,
            config: Arc::new(config),
            http_client,
            jwt_encoding_key,
            jwt_decoding_key,
            min_app_version_header,
            media_semaphore: Arc::new(Semaphore::new(media_concurrency)),
            catalog_semaphore: Arc::new(Semaphore::new(2)),
            media_notify: Arc::new(Notify::new()),
            catalog_notify: Arc::new(Notify::new()),
            shutdown_rx,
            jikan_last_call: Arc::new(Mutex::new(
                Instant::now()
                    .checked_sub(Duration::from_secs(5))
                    .unwrap_or_else(Instant::now),
            )),
            device_cache: Arc::new(RwLock::new(HashMap::new())),
            thumb_cache: Arc::new(RwLock::new(ThumbMemCache::default())),
        }
    }

    pub fn notify_media_worker(&self) {
        self.media_notify.notify_one();
    }

    pub fn notify_catalog_worker(&self) {
        self.catalog_notify.notify_one();
    }

    pub async fn get_cached_device(&self, device_id: Uuid, user_id: Uuid) -> Option<bool> {
        let guard = self.device_cache.read().await;
        guard.get(&device_id).and_then(|entry| {
            if entry.cached_at.elapsed() < DEVICE_CACHE_TTL && entry.user_id == user_id {
                Some(entry.active)
            } else {
                None
            }
        })
    }

    pub async fn get_cached_device_name(&self, device_id: Uuid) -> Option<String> {
        let guard = self.device_cache.read().await;
        guard.get(&device_id).and_then(|entry| {
            if entry.cached_at.elapsed() < DEVICE_CACHE_TTL && !entry.name.is_empty() {
                Some(entry.name.clone())
            } else {
                None
            }
        })
    }

    pub async fn set_cached_device(
        &self,
        device_id: Uuid,
        user_id: Uuid,
        active: bool,
        name: String,
    ) {
        let mut guard = self.device_cache.write().await;
        guard.insert(
            device_id,
            CachedDevice {
                user_id,
                active,
                name,
                cached_at: Instant::now(),
            },
        );
    }

    pub async fn invalidate_cached_device(&self, device_id: Uuid) {
        let mut guard = self.device_cache.write().await;
        guard.remove(&device_id);
    }

    pub async fn get_cached_thumb(&self, key: &str) -> Option<Bytes> {
        let guard = self.thumb_cache.read().await;
        guard.entries.get(key).map(|(bytes, _)| bytes.clone())
    }

    pub async fn put_cached_thumb(&self, key: String, bytes: Bytes) {
        // Cacheia apenas thumbs leves (<= 128 KiB) para não desperdiçar RAM com previews grandes
        if bytes.len() > 128 * 1024 {
            return;
        }
        let mut guard = self.thumb_cache.write().await;
        if let Some((old, _)) = guard.entries.remove(&key) {
            guard.total_bytes = guard.total_bytes.saturating_sub(old.len());
        }
        while guard.total_bytes + bytes.len() > THUMB_CACHE_MAX_BYTES && !guard.entries.is_empty() {
            if let Some(oldest_key) = guard
                .entries
                .iter()
                .min_by_key(|(_, (_, ts))| *ts)
                .map(|(k, _)| k.clone())
            {
                if let Some((evicted, _)) = guard.entries.remove(&oldest_key) {
                    guard.total_bytes = guard.total_bytes.saturating_sub(evicted.len());
                }
            } else {
                break;
            }
        }
        guard.total_bytes += bytes.len();
        guard.entries.insert(key, (bytes, Instant::now()));
    }

    /// Respeita o rate limit global da Jikan v4 (ex.: 1 req/s) entre requisições e workers.
    pub async fn wait_jikan_rate_limit(&self) {
        let min_interval =
            Duration::from_millis(1000 / u64::from(self.config.jikan_rate_limit_rps.max(1)));
        let mut last = self.jikan_last_call.lock().await;
        let elapsed = last.elapsed();
        if elapsed < min_interval {
            tokio::time::sleep(min_interval - elapsed).await;
        }
        *last = Instant::now();
    }
}
