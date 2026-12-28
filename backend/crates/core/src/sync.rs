use chrono::{DateTime, Utc};
use serde::{Deserialize, Serialize};
use serde_json::Value;
use uuid::Uuid;

/// Envelope semântico versionado gravado na fila local `outbox_ops` do app cliente.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct OutboxOp {
    /// UUID único da operação para idempotência (`applied_ops`).
    pub op_id: Uuid,
    /// Tipo da entidade afetada: `node`, `property_definition`, `note`, `note_block`,
    /// `handwritten_page`, `media_entry`, `media_episode`, `entity_link`.
    pub entity_type: String,
    pub entity_id: Uuid,
    /// Ação semântica: `upsert`, `delete`, `patch_props`, `mark_watched`, etc.
    pub action: String,
    /// Versão do schema do payload gerado pelo cliente offline.
    pub schema_version: i32,
    /// Versão conhecida pelo cliente antes da edição (detecção otimista de conflito).
    pub base_version: Option<i64>,
    pub client_timestamp: DateTime<Utc>,
    pub payload: Value,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SyncPushRequest {
    pub ops: Vec<OutboxOp>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum OpApplyStatus {
    Applied,
    Duplicate,
    Conflict,
    Quarantined,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SyncOpResult {
    pub op_id: Uuid,
    pub status: OpApplyStatus,
    pub server_seq: Option<i64>,
    pub server_version: Option<i64>,
    pub message: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SyncPushResponse {
    pub results: Vec<SyncOpResult>,
    pub server_op_schema_version: i32,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SyncEventDto {
    pub seq: i64,
    pub entity_type: String,
    pub entity_id: Uuid,
    pub action: String,
    pub schema_version: i32,
    pub payload: Value,
    pub device_id: Option<Uuid>,
    pub created_at: DateTime<Utc>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SyncPullResponse {
    pub events: Vec<SyncEventDto>,
    pub next_seq: i64,
    pub has_more: bool,
    pub server_op_schema_version: i32,
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn outbox_op_roundtrip_serialization() {
        let op = OutboxOp {
            op_id: Uuid::now_v7(),
            entity_type: "media_entry".to_string(),
            entity_id: Uuid::new_v4(),
            action: "upsert".to_string(),
            schema_version: 1,
            base_version: Some(3),
            client_timestamp: Utc::now(),
            payload: serde_json::json!({ "current_progress": 14 }),
        };

        let raw = serde_json::to_string(&op).expect("serialize");
        let parsed: OutboxOp = serde_json::from_str(&raw).expect("deserialize");
        assert_eq!(parsed.op_id, op.op_id);
        assert_eq!(parsed.schema_version, 1);
        assert_eq!(parsed.base_version, Some(3));
    }
}
