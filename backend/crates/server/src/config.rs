use std::env;
use std::path::PathBuf;

#[derive(Debug, Clone)]
pub struct Config {
    pub bind_addr: String,
    pub pg_host: String,
    pub pg_port: u16,
    pub pg_user: String,
    pub pg_password: String,
    pub pg_database: String,
    pub storage_root: PathBuf,
    pub server_name: String,
    pub jwt_secret: String,
    pub tus_hook_secret: Option<String>,
    pub cors_allowed_origins: Vec<String>,
    pub media_worker_concurrency: usize,
    pub require_storage_sentinel: bool,
    pub app_min_compatible_version: String,
    pub tmdb_api_key: Option<String>,
    pub google_books_api_key: Option<String>,
    pub serper_api_key: Option<String>,
    pub brave_search_api_key: Option<String>,
    pub gemini_api_key: Option<String>,
    pub gemini_image_model: String,
    pub jikan_rate_limit_rps: u32,
}

impl Config {
    pub fn from_env() -> Result<Self, String> {
        let bind_addr = env::var("BIND_ADDR").unwrap_or_else(|_| "0.0.0.0:3000".to_string());
        let pg_host = env::var("PGHOST").unwrap_or_else(|_| "postgres".to_string());
        let pg_port = env::var("PGPORT")
            .unwrap_or_else(|_| "5432".to_string())
            .parse::<u16>()
            .map_err(|e| format!("PGPORT inválido: {e}"))?;
        let pg_user = env::var("PGUSER").unwrap_or_else(|_| "cloud_admin".to_string());
        let pg_password = env::var("PGPASSWORD")
            .map_err(|_| "Variável obrigatória PGPASSWORD não definida".to_string())?;
        let pg_database = env::var("PGDATABASE").unwrap_or_else(|_| "cloud_storage".to_string());

        let storage_root =
            PathBuf::from(env::var("STORAGE_ROOT").unwrap_or_else(|_| "/mnt/storage".to_string()));
        let server_name = env::var("SERVER_NAME")
            .ok()
            .filter(|v| !v.trim().is_empty())
            .unwrap_or_else(|| "Notebook de casa".to_string());

        let jwt_secret = env::var("JWT_SECRET")
            .map_err(|_| "Variável obrigatória JWT_SECRET não definida".to_string())?;
        if jwt_secret.len() < 32 {
            return Err("JWT_SECRET deve ter pelo menos 32 caracteres".to_string());
        }

        let tus_hook_secret = env::var("TUS_HOOK_SECRET")
            .ok()
            .filter(|v| !v.trim().is_empty());

        let cors_allowed_origins = env::var("CORS_ALLOWED_ORIGINS")
            .unwrap_or_default()
            .split(',')
            .map(|s| s.trim().to_string())
            .filter(|s| !s.is_empty())
            .collect();

        let media_worker_concurrency = env::var("MEDIA_WORKER_CONCURRENCY")
            .unwrap_or_else(|_| "2".to_string())
            .parse::<usize>()
            .unwrap_or(2)
            .clamp(1, 8);

        let require_storage_sentinel = env::var("REQUIRE_STORAGE_SENTINEL")
            .map(|v| matches!(v.to_lowercase().as_str(), "1" | "true" | "yes"))
            .unwrap_or(true);

        let app_min_compatible_version =
            env::var("APP_MIN_COMPATIBLE_VERSION").unwrap_or_else(|_| "0.1.0".to_string());

        let tmdb_api_key = env::var("TMDB_API_KEY")
            .ok()
            .filter(|v| !v.trim().is_empty());

        let google_books_api_key = env::var("GOOGLE_BOOKS_API_KEY")
            .ok()
            .filter(|v| !v.trim().is_empty());

        let serper_api_key = env::var("SERPER_API_KEY")
            .ok()
            .filter(|v| !v.trim().is_empty());

        let brave_search_api_key = env::var("BRAVE_SEARCH_API_KEY")
            .ok()
            .filter(|v| !v.trim().is_empty());

        let gemini_api_key = env::var("GEMINI_API_KEY")
            .ok()
            .filter(|v| !v.trim().is_empty());

        let gemini_image_model = env::var("GEMINI_IMAGE_MODEL")
            .ok()
            .filter(|v| !v.trim().is_empty())
            .unwrap_or_else(|| "gemini-2.5-flash-image".to_string());

        let jikan_rate_limit_rps = env::var("JIKAN_RATE_LIMIT_RPS")
            .unwrap_or_else(|_| "1".to_string())
            .parse::<u32>()
            .unwrap_or(1)
            .clamp(1, 3);

        Ok(Self {
            bind_addr,
            pg_host,
            pg_port,
            pg_user,
            pg_password,
            pg_database,
            storage_root,
            server_name,
            jwt_secret,
            tus_hook_secret,
            cors_allowed_origins,
            media_worker_concurrency,
            require_storage_sentinel,
            app_min_compatible_version,
            tmdb_api_key,
            google_books_api_key,
            serper_api_key,
            brave_search_api_key,
            gemini_api_key,
            gemini_image_model,
            jikan_rate_limit_rps,
        })
    }
}
