pub mod catalog;
pub mod media;

use std::time::{Duration, SystemTime};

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
    // 1. Sweeper periódico (60s): recupera leases expirados, limpa jobs antigos, cache expirado e uploads órfãos tusd
    let sweeper_state = state.clone();
    tokio::spawn(async move {
        let mut shutdown = sweeper_state.shutdown_rx.clone();
        let mut interval = tokio::time::interval(Duration::from_secs(60));
        let mut tick_count: u64 = 0;
        loop {
            tokio::select! {
                _ = shutdown.changed() => break,
                _ = interval.tick() => {
                    tick_count += 1;
                    if let Err(err) = recover_expired_leases(&sweeper_state).await {
                        tracing::error!(error = %err, "Erro no sweeper de leases de media_jobs");
                    }
                    // Manutenção leve a cada 60 min (60 ticks)
                    if tick_count.is_multiple_of(60) {
                        cleanup_housekeeping(&sweeper_state).await;
                    }
                    // Atualização diária de obras em exibição/lançamento (agenda "Em breve")
                    if tick_count.is_multiple_of(1440) {
                        enqueue_airing_catalog_refreshes(&sweeper_state).await;
                    }
                }
            }
        }
    });

    // 2. Consumidor dedicado para jobs de mídia (CPU/I/O) — acorda em 0 ms via Notify!
    let media_state = state.clone();
    tokio::spawn(async move {
        let mut shutdown = media_state.shutdown_rx.clone();
        tracing::info!(
            concurrency = media_state.config.media_worker_concurrency,
            "Worker de mídia iniciado (event-driven via Notify)"
        );
        loop {
            if *shutdown.borrow() {
                break;
            }
            let permit = tokio::select! {
                _ = shutdown.changed() => break,
                res = media_state.media_semaphore.clone().acquire_owned() => match res {
                    Ok(p) => p,
                    Err(_) => break,
                }
            };

            match claim_next_job(&media_state, &["process_media"]).await {
                Ok(Some(job)) => {
                    let job_state = media_state.clone();
                    tokio::spawn(async move {
                        let _permit = permit;
                        run_claimed_job(job_state, job).await;
                    });
                }
                Ok(None) => {
                    drop(permit);
                    tokio::select! {
                        _ = shutdown.changed() => break,
                        _ = media_state.media_notify.notified() => {},
                        _ = tokio::time::sleep(Duration::from_secs(30)) => {},
                    }
                }
                Err(err) => {
                    drop(permit);
                    tracing::error!(error = %err, "Erro ao consultar fila de mídia");
                    tokio::time::sleep(Duration::from_secs(5)).await;
                }
            }
        }
    });

    // 3. Consumidor separado para catálogo externo (Jikan/TMDB — nunca trava fotos/vídeos!)
    let catalog_state = state.clone();
    tokio::spawn(async move {
        let mut shutdown = catalog_state.shutdown_rx.clone();
        loop {
            if *shutdown.borrow() {
                break;
            }
            let permit = tokio::select! {
                _ = shutdown.changed() => break,
                res = catalog_state.catalog_semaphore.clone().acquire_owned() => match res {
                    Ok(p) => p,
                    Err(_) => break,
                }
            };

            match claim_next_job(
                &catalog_state,
                &["sync_catalog_details", "reverse_geocode_node", "generate_spine_art"],
            )
            .await
            {
                Ok(Some(job)) => {
                    let job_state = catalog_state.clone();
                    tokio::spawn(async move {
                        let _permit = permit;
                        run_claimed_job(job_state, job).await;
                    });
                }
                Ok(None) => {
                    drop(permit);
                    tokio::select! {
                        _ = shutdown.changed() => break,
                        _ = catalog_state.catalog_notify.notified() => {},
                        _ = tokio::time::sleep(Duration::from_secs(30)) => {},
                    }
                }
                Err(err) => {
                    drop(permit);
                    tracing::error!(error = %err, "Erro ao consultar fila de catálogo");
                    tokio::time::sleep(Duration::from_secs(5)).await;
                }
            }
        }
    });
}

/// Padrão Lease: abre transação curta (< 5 ms), marca `running` + `locked_until` e faz COMMIT imediato.
async fn claim_next_job(
    state: &AppState,
    job_types: &[&str],
) -> Result<Option<ClaimedJob>, sqlx::Error> {
    let mut tx = state.pool.begin().await?;
    let job = sqlx::query_as::<_, ClaimedJob>(
        r#"
        WITH next_job AS (
            SELECT id
            FROM media_jobs
            WHERE status = 'queued'
              AND run_after <= now()
              AND job_type = ANY($1)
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
    .bind(job_types)
    .fetch_optional(&mut *tx)
    .await?;

    tx.commit().await?;
    Ok(job)
}

async fn run_claimed_job(state: AppState, job: ClaimedJob) {
    tracing::debug!(job_id = %job.id, job_type = %job.job_type, attempt = job.attempts, "Executando media_job");

    let outcome = match job.job_type.as_str() {
        "process_media" => media::handle_process_media(&state, &job.payload).await,
        "sync_catalog_details" => catalog::handle_sync_catalog_details(&state, &job.payload).await,
        "reverse_geocode_node" => media::handle_reverse_geocode_node(&state, &job.payload).await,
        "generate_spine_art" => catalog::handle_generate_spine_art(&state, &job.payload).await,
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
            tracing::debug!(job_id = %job.id, job_type = %job.job_type, "media_job concluído");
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

            // Se esgotou tentativas de process_media, não deixa o nó preso em 'processing'
            if dead && job.job_type == "process_media" {
                if let Some(node_id) = job
                    .payload
                    .get("node_id")
                    .and_then(Value::as_str)
                    .and_then(|s| Uuid::parse_str(s).ok())
                {
                    let _ = sqlx::query(
                        "UPDATE nodes SET processing_state = 'failed', updated_at = now() WHERE id = $1",
                    )
                    .bind(node_id)
                    .execute(&state.pool)
                    .await;
                }
            }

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
        state.notify_media_worker();
        state.notify_catalog_worker();
    }
    Ok(())
}

/// Limpeza periódica: jobs `done` > 14d, `catalog_cache` expirado e uploads órfãos do `tusd` > 72h.
async fn cleanup_housekeeping(state: &AppState) {
    let _ = sqlx::query(
        "DELETE FROM media_jobs WHERE status = 'done' AND updated_at < now() - interval '14 days'",
    )
    .execute(&state.pool)
    .await;

    let _ = sqlx::query("DELETE FROM catalog_cache WHERE expires_at < now()")
        .execute(&state.pool)
        .await;

    // Limpa uploads abandonados do tusd (apenas olhando mtime do arquivo de dados principal > 72h)
    let uploads_dir = state.config.storage_root.join("uploads");
    let _ = tokio::task::spawn_blocking(move || {
        let Ok(entries) = std::fs::read_dir(&uploads_dir) else {
            return;
        };
        let cutoff = SystemTime::now()
            .checked_sub(Duration::from_secs(72 * 3600))
            .unwrap_or(SystemTime::UNIX_EPOCH);

        for entry in entries.flatten() {
            let path = entry.path();
            if !path.is_file() {
                continue;
            }
            let Some(name) = path.file_name().and_then(|s| s.to_str()) else {
                continue;
            };
            if name.ends_with(".info") || name.ends_with(".lock") {
                continue;
            }
            let is_old = entry
                .metadata()
                .ok()
                .and_then(|m| m.modified().ok())
                .is_some_and(|mtime| mtime < cutoff);
            if is_old {
                let _ = std::fs::remove_file(&path);
                let _ = std::fs::remove_file(uploads_dir.join(format!("{name}.info")));
                let _ = std::fs::remove_file(uploads_dir.join(format!("{name}.lock")));
            }
        }
    })
    .await;
}

/// Re-enfileira atualização diária de obras em exibição/futuras para manter "Em breve"
/// e "Episódio X saiu" sempre sincronizados com MAL e TMDB.
async fn enqueue_airing_catalog_refreshes(state: &AppState) {
    let rows: Vec<(Uuid, String, String, String)> = match sqlx::query_as(
        r#"
        SELECT id, provider, kind, external_id
        FROM media_entries
        WHERE deleted_at IS NULL
          AND external_id IS NOT NULL
          AND provider IN ('mal', 'tmdb')
          AND user_status IN ('watching', 'plan_to_watch', 'on_hold')
          AND (
              lower(release_status) LIKE '%airing%'
              OR lower(release_status) LIKE '%returning%'
              OR lower(release_status) LIKE '%upcoming%'
              OR lower(release_status) LIKE '%production%'
              OR lower(release_status) LIKE '%not yet%'
              OR next_release_at >= now() - interval '7 days'
          )
          AND (last_synced_external_at IS NULL OR last_synced_external_at < now() - interval '24 hours')
        LIMIT 25
        "#,
    )
    .fetch_all(&state.pool)
    .await
    {
        Ok(r) => r,
        Err(_) => return,
    };

    let mut enqueued = 0usize;
    for (entry_id, provider, kind, external_id) in rows {
        let inserted = sqlx::query(
            r#"
            INSERT INTO media_jobs (id, job_type, payload, priority)
            VALUES ($1, 'sync_catalog_details', $2, 120)
            "#,
        )
        .bind(Uuid::now_v7())
        .bind(serde_json::json!({
            "entry_id": entry_id,
            "provider": provider,
            "kind": kind,
            "external_id": external_id,
        }))
        .execute(&state.pool)
        .await
        .is_ok();
        if inserted {
            enqueued += 1;
        }
    }

    if enqueued > 0 {
        tracing::info!(count = enqueued, "Atualização diária de catálogo enfileirada");
        state.notify_catalog_worker();
    }
}
