use serde_json::Value;
use sqlx::{Postgres, Transaction};
use uuid::Uuid;

use crate::error::AppResult;

/// Grava um evento em `sync_events` sob `pg_advisory_xact_lock`, garantindo que
/// `ordem de commit == ordem de seq` e eliminando a perda silenciosa de eventos
/// típica de `BIGSERIAL` em transações concorrentes no PostgreSQL.
///
/// IMPORTANTE: chame esta função no FINAL da transação (após todo I/O ou validação)
/// para manter o lock por < 1 ms.
pub async fn append_sync_event(
    tx: &mut Transaction<'_, Postgres>,
    entity_type: &str,
    entity_id: Uuid,
    action: &str,
    schema_version: i32,
    payload: Value,
    device_id: Option<Uuid>,
) -> AppResult<i64> {
    sqlx::query("SELECT pg_advisory_xact_lock(hashtext('global_sync_seq'))")
        .execute(&mut **tx)
        .await?;

    let seq: i64 = sqlx::query_scalar(
        r#"
        INSERT INTO sync_events (entity_type, entity_id, action, schema_version, payload, device_id)
        VALUES ($1, $2, $3, $4, $5, $6)
        RETURNING seq
        "#,
    )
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
