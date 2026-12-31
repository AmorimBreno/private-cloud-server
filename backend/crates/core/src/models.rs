use chrono::{DateTime, Utc};
use serde::{Deserialize, Deserializer, Serialize};
use serde_json::Value;
use uuid::Uuid;

/// Campo de PATCH que diferencia explicitamente:
/// - campo ausente no JSON (`Absent`)
/// - campo enviado como `null` (`Null`) -> ex.: mover pasta para raiz `parent_id: null`
/// - campo enviado com valor (`Value(T)`)
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub enum PatchField<T> {
    #[default]
    Absent,
    Null,
    Value(T),
}

impl<'de, T: Deserialize<'de>> Deserialize<'de> for PatchField<T> {
    fn deserialize<D>(deserializer: D) -> Result<Self, D::Error>
    where
        D: Deserializer<'de>,
    {
        match Option::<T>::deserialize(deserializer)? {
            Some(v) => Ok(Self::Value(v)),
            None => Ok(Self::Null),
        }
    }
}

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
    pub preview_size_bytes: Option<i64>,
    pub thumb_size_bytes: Option<i64>,
    pub blake3_hash: Option<String>,
    pub processing_state: String,
    pub thumbhash: Option<String>,
    pub width: Option<i32>,
    pub height: Option<i32>,
    pub duration_ms: Option<i64>,
    pub page_count: Option<i32>,
    pub taken_at: Option<DateTime<Utc>>,
    pub gps_lat: Option<f64>,
    pub gps_lng: Option<f64>,
    pub location_name: Option<String>,
    pub created_by_device_name: Option<String>,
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
    /// Calculado dinamicamente via LATERAL Index-Only Scan para pastas (0 em arquivos).
    pub item_count: i64,
    /// Até 3 hashes BLAKE3 dos arquivos internos com preview para o efeito "espiar pasta".
    pub preview_hashes: Vec<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct NodesPageDto {
    pub items: Vec<NodeDto>,
    pub next_cursor: Option<String>,
    pub has_more: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct BreadcrumbDto {
    pub id: Uuid,
    pub name: String,
    pub depth: i32,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct FolderStatsDto {
    pub folder_id: Uuid,
    pub total_bytes: i64,
    pub file_count: i64,
    pub folder_count: i64,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SearchHitDto {
    pub entity_type: String,
    pub entity_id: Uuid,
    pub subtype: String,
    pub parent_id: Option<Uuid>,
    pub is_pinned: bool,
    pub title: String,
    pub thumbhash: Option<String>,
    pub preview_meta: Value,
    pub score: f32,
    pub updated_at: DateTime<Utc>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ActivityEventDto {
    pub id: Uuid,
    pub entity_type: String,
    pub entity_id: Uuid,
    pub device_id: Option<Uuid>,
    pub device_name: String,
    pub action: String,
    pub details: Value,
    pub created_at: DateTime<Utc>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct FilesStorageBreakdown {
    pub bytes: i64,
    pub file_count: i64,
    pub folder_count: i64,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct NotesStorageBreakdown {
    pub bytes: i64,
    pub note_count: i64,
    pub quick_note_count: i64,
    pub folder_count: i64,
    pub database_count: i64,
    pub calendar_event_count: i64,
    pub attachment_count: i64,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct EntertainmentCountsByKind {
    pub manga: i64,
    pub anime: i64,
    pub movie: i64,
    pub series: i64,
    pub book: i64,
    pub game: i64,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct EntertainmentStorageBreakdown {
    pub bytes: i64,
    pub total_titles: i64,
    pub by_kind: EntertainmentCountsByKind,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct StorageOverviewDto {
    pub server_name: String,
    pub connected: bool,
    pub disk_total_bytes: i64,
    pub disk_used_bytes: i64,
    pub disk_free_bytes: i64,
    pub files: FilesStorageBreakdown,
    pub notes: NotesStorageBreakdown,
    pub entertainment: EntertainmentStorageBreakdown,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SidebarItemDto {
    pub entity_type: String,
    pub entity_id: Uuid,
    pub subtype: String,
    pub title: String,
    pub subtitle: Option<String>,
    pub icon: Option<String>,
    pub thumbhash: Option<String>,
    pub blake3_hash: Option<String>,
    pub cover_rel_path: Option<String>,
    pub folder_style: Option<Value>,
    pub is_pinned: bool,
    pub pinned_order: Option<i32>,
    pub updated_at: DateTime<Utc>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct HomeOverviewDto {
    pub pinned: Vec<SidebarItemDto>,
    pub recent: Vec<SidebarItemDto>,
    pub recent_files: Vec<NodeDto>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SearchResponseDto {
    pub query: String,
    pub results: Vec<SearchHitDto>,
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

#[cfg(test)]
mod tests {
    use super::*;

    #[derive(Deserialize)]
    struct SamplePatch {
        #[serde(default)]
        parent_id: PatchField<Uuid>,
    }

    #[test]
    fn patch_field_distinguishes_absent_null_and_value() {
        let absent: SamplePatch = serde_json::from_str("{}").expect("absent");
        assert_eq!(absent.parent_id, PatchField::Absent);

        let null_val: SamplePatch = serde_json::from_str(r#"{"parent_id":null}"#).expect("null");
        assert_eq!(null_val.parent_id, PatchField::Null);

        let uid = Uuid::new_v4();
        let with_val: SamplePatch =
            serde_json::from_str(&format!(r#"{{"parent_id":"{uid}"}}"#)).expect("val");
        assert_eq!(with_val.parent_id, PatchField::Value(uid));
    }
}
