use chrono::{DateTime, Utc};
use serde::{Deserialize, Serialize};
use serde_json::Value;
use uuid::Uuid;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum NodeKind {
    Folder,
    File,
}

impl NodeKind {
    pub fn as_str(&self) -> &'static str {
        match self {
            Self::Folder => "folder",
            Self::File => "file",
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ProcessingState {
    Pending,
    Processing,
    Ready,
    Failed,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct StickerPlacement {
    pub sticker_id: String,
    pub x: f32,
    pub y: f32,
    #[serde(default)]
    pub rotation: f32,
}

#[derive(Debug, Clone, Default, Serialize, Deserialize)]
pub struct FolderStyle {
    #[serde(default)]
    pub color: Option<String>,
    #[serde(default)]
    pub stickers: Vec<StickerPlacement>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct NodeDto {
    pub id: Uuid,
    pub parent_id: Option<Uuid>,
    pub kind: String,
    pub name: String,
    pub mime_type: Option<String>,
    pub size_bytes: i64,
    pub blake3_hash: Option<String>,
    pub processing_state: String,
    pub thumbhash: Option<String>,
    pub width: Option<i32>,
    pub height: Option<i32>,
    pub duration_ms: Option<i64>,
    pub page_count: Option<i32>,
    pub has_preview: bool,
    pub has_higher_quality: bool,
    pub is_attachment: bool,
    pub is_pinned: bool,
    pub pinned_order: Option<i32>,
    pub folder_style: Value,
    pub extracted_metadata: Value,
    pub custom_props: Value,
    pub version: i64,
    pub last_opened_at: Option<DateTime<Utc>>,
    pub created_at: DateTime<Utc>,
    pub updated_at: DateTime<Utc>,
    pub deleted_at: Option<DateTime<Utc>>,
    /// Calculado dinamicamente via LATERAL JOIN para pastas (0 em arquivos).
    pub item_count: i64,
    /// Até 3 hashes BLAKE3 dos arquivos internos com preview para o efeito "espiar pasta".
    pub preview_hashes: Vec<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ReleaseManifest {
    pub id: Uuid,
    pub platform: String,
    pub version: String,
    pub build_number: i32,
    pub op_schema_version: i32,
    pub min_compatible_version: String,
    pub changelog: String,
    pub download_url: String,
    pub sha256: String,
    pub created_at: DateTime<Utc>,
}
