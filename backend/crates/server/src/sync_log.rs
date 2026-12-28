use serde_json::Value;
use sqlx::{Postgres, Transaction};
use uuid::Uuid;

use crate::error::AppResult;

/// Chave fixa de 64 bits para `pg_advisory_xact_lock` na sequência global de eventos.
pub const SYNC_SEQ_ADVISORY_KEY: i64 = 7_391_827_361_928_371;
/// Chave fixa para serializar moves na árvore (`nodes_tree_move -> SYNC_SEQ_ADVISORY_KEY`).
pub const TREE_MOVE_ADVISORY_KEY: i64 = 7_391_827_361_928_372;

/// Grava um evento em `sync_events` sob `pg_advisory_xact_lock` em UMA única query CTE,
/// garantindo `ordem de commit == ordem de seq` com metade dos roundtrips.
pub async fn append_sync_event(
    tx: &mut Transaction<'_, Postgres>,
    entity_type: &str,
    entity_id: Uuid,
    action: &str,
    schema_version: i32,
    payload: Value,
    device_id: Option<Uuid>,
) -> AppResult<i64> {
    let seq: i64 = sqlx::query_scalar(
        r#"
        WITH _lock AS MATERIALIZED (
            SELECT pg_advisory_xact_lock($1)
        )
        INSERT INTO sync_events (entity_type, entity_id, action, schema_version, payload, device_id)
        SELECT $2, $3, $4, $5, $6, $7 FROM _lock
        RETURNING seq
        "#,
    )
    .bind(SYNC_SEQ_ADVISORY_KEY)
    .bind(entity_type)
    .bind(entity_id)
    .bind(action)
    .bind(schema_version)
    .bind(payload)
    .bind(device_id)
    .fetch_one(&mut **tx)
    .await?;

    Ok(seq)
}
