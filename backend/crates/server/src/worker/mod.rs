pub mod media;

use std::time::Duration;

use serde_json::Value;
use sqlx::FromRow;
use uuid::Uuid;

use crate::state::AppState;

#[derive(Debug, FromRow)]
struct ClaimedJob {
    id: Uuid,
    job_type: String,
    payload: Value,
    attempts: i32,
    max_attempts: i32,
}

pub fn spawn_workers(state: AppState) {
    // 1. Sweeper de leases expirados (recupera jobs travados após crash/OOM)
    let sweeper_state = state.clone();
    tokio::spawn(async move {
        let mut interval = tokio::time::interval(Duration::from_secs(60));
        loop {
            interval.tick().await;
            if let Err(err) = recover_expired_leases(&sweeper_state).await {
                tracing::error!(error = %err, "Erro no sweeper de leases de media_jobs");
            }
        }
    });

    // 2. Loop consumidor controlado por Semaphore (1..2 workers pesados no notebook)
    tokio::spawn(async move {
        tracing::info!(
            concurrency = state.config.media_worker_concurrency,
            "Worker de media_jobs iniciado"
        );
        loop {
            let permit = match state.media_semaphore.clone().acquire_owned().await {
                Ok(p) => p,
                Err(_) => break,
            };

            match claim_next_job(&state).await {
                Ok(Some(job)) => {
                    let job_state = state.clone();
                    tokio::spawn(async move {
                        let _permit = permit;
                        run_claimed_job(job_state, job).await;
                    });
                }
                Ok(None) => {
                    drop(permit);
                    tokio::time::sleep(Duration::from_secs(2)).await;
                }
                Err(err) => {
                    drop(permit);
                    tracing::error!(error = %err, "Erro ao consultar fila media_jobs");
                    tokio::time::sleep(Duration::from_secs(5)).await;
                }
            }
        }
    });
}

/// Padrão Lease: abre transação curta (< 5 ms), marca `running` + `locked_until` e faz COMMIT imediato.
/// Nunca mantém transação aberta durante hashing BLAKE3, ffmpeg ou chamadas HTTP.
async fn claim_next_job(state: &AppState) -> Result<Option<ClaimedJob>, sqlx::Error> {
    let mut tx = state.pool.begin().await?;
    let job = sqlx::query_as::<_, ClaimedJob>(
        r#"
        WITH next_job AS (
            SELECT id
            FROM media_jobs
            WHERE status = 'queued'
              AND run_after <= now()
            ORDER BY priority ASC, run_after ASC, created_at ASC
            FOR UPDATE SKIP LOCKED
            LIMIT 1
        )
        UPDATE media_jobs j
        SET status = 'running',
            attempts = j.attempts + 1,
            locked_until = now() + interval '5 minutes',
            updated_at = now()
        FROM next_job
        WHERE j.id = next_job.id
        RETURNING j.id, j.job_type, j.payload, j.attempts, j.max_attempts
        "#,
    )
    .fetch_optional(&mut *tx)
    .await?;

    tx.commit().await?;
    Ok(job)
}

async fn run_claimed_job(state: AppState, job: ClaimedJob) {
    tracing::info!(job_id = %job.id, job_type = %job.job_type, attempt = job.attempts, "Executando media_job");

    let outcome = match job.job_type.as_str() {
        "process_media" => media::handle_process_media(&state, &job.payload).await,
        "sync_catalog_details" => media::handle_sync_catalog_details(&state, &job.payload).await,
        other => Err(format!("Tipo de job desconhecido: {other}")),
    };

    match outcome {
        Ok(()) => {
            let _ = sqlx::query(
                "UPDATE media_jobs SET status = 'done', locked_until = NULL, last_error = NULL, updated_at = now() WHERE id = $1",
            )
            .bind(job.id)
            .execute(&state.pool)
            .await;
            tracing::info!(job_id = %job.id, job_type = %job.job_type, "media_job concluído");
        }
        Err(err_msg) => {
            let dead = job.attempts >= job.max_attempts;
            let next_status = if dead { "dead_letter" } else { "queued" };
            let backoff_secs = (15_i64 * (1_i64 << (job.attempts.clamp(1, 8) - 1))).min(3600);

            let _ = sqlx::query(
                r#"
                UPDATE media_jobs
                SET status = $2,
                    locked_until = NULL,
                    last_error = $3,
                    run_after = now() + make_interval(secs => $4::double precision),
                    updated_at = now()
                WHERE id = $1
                "#,
            )
            .bind(job.id)
            .bind(next_status)
            .bind(&err_msg)
            .bind(backoff_secs as f64)
            .execute(&state.pool)
            .await;

            tracing::warn!(
                job_id = %job.id,
                job_type = %job.job_type,
                next_status,
                error = %err_msg,
                "media_job falhou"
            );
        }
    }
}

async fn recover_expired_leases(state: &AppState) -> Result<(), sqlx::Error> {
    let recovered = sqlx::query(
        r#"
        UPDATE media_jobs
        SET status = CASE WHEN attempts >= max_attempts THEN 'dead_letter' ELSE 'queued' END,
            locked_until = NULL,
            last_error = COALESCE(last_error, 'Lease expirado (crash/timeout)'),
            run_after = now() + interval '30 seconds',
            updated_at = now()
        WHERE status = 'running'
          AND locked_until < now()
        "#,
    )
    .execute(&state.pool)
    .await?
    .rows_affected();

    if recovered > 0 {
        tracing::warn!(count = recovered, "Leases expirados recuperados na fila media_jobs");
    }
    Ok(())
}
