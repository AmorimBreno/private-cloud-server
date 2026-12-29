use axum::extract::{Query, State};
use axum::Json;
use chrono::{DateTime, Utc};
use cloud_core::models::{SearchHitDto, SearchResponseDto};
use serde::Deserialize;
use sqlx::FromRow;
use uuid::Uuid;

use crate::auth::AuthUser;
use crate::error::{AppError, AppResult};
use crate::state::AppState;

#[derive(Debug, Deserialize)]
pub struct GlobalSearchQuery {
    pub q: String,
    /// Filtro opcional separado por vírgula: `node,note,media_entry,person`
    pub types: Option<String>,
    #[serde(default = "default_search_limit")]
    pub limit: i64,
}

fn default_search_limit() -> i64 {
    50
}

#[derive(Debug, FromRow)]
struct SearchRow {
    entity_type: String,
    entity_id: Uuid,
    subtype: String,
    parent_id: Option<Uuid>,
    is_pinned: bool,
    title_raw: String,
    thumbhash: Option<String>,
    preview_meta: serde_json::Value,
    score: f32,
    updated_at: DateTime<Utc>,
}

/// Busca Global PT-BR em 2 fases sobre `search_documents` (< 5 ms em 10k–50k itens):
/// - `len < 3`: prefixo passado diretamente como parâmetro para ativar B-Tree `text_pattern_ops`
/// - `len >= 3`: FTS (`pt_unaccent` + prefixo `simple`) + `pg_trgm` em títulos/tags + ranking combinado
pub async fn global_search(
    State(state): State<AppState>,
    _auth: AuthUser,
    Query(query): Query<GlobalSearchQuery>,
) -> AppResult<Json<SearchResponseDto>> {
    let raw_q = query.q.trim();
    if raw_q.is_empty() {
        return Err(AppError::BadRequest(
            "Parâmetro 'q' não pode ser vazio".to_string(),
        ));
    }

    let limit = query.limit.clamp(1, 100);
    let allowed_types: Option<Vec<String>> = query.types.as_deref().map(|s| {
        s.split(',')
            .map(|t| t.trim().to_string())
            .filter(|t| !t.is_empty())
            .collect()
    });

    // Normaliza no Postgres 1 vez (ou tokens alfanuméricos para prefixo seguro)
    let norm_q: String = sqlx::query_scalar("SELECT public.normalize_search_text($1)")
        .bind(raw_q)
        .fetch_one(&state.pool)
        .await?;

    if norm_q.is_empty() {
        return Ok(Json(SearchResponseDto {
            query: raw_q.to_string(),
            results: vec![],
        }));
    }

    let prefix_terms: Vec<String> = norm_q
        .split_whitespace()
        .filter(|s| !s.is_empty())
        .take(8)
        .map(|t| format!("{t}:*"))
        .collect();
    let prefix_tsquery = prefix_terms.join(" & ");
    let prefix_like = format!("{norm_q}%");
    let contains_like = format!("%{norm_q}%");

    let char_len = norm_q.chars().count();

    let rows = if char_len < 3 {
        // Prefixo direto ($1) + FTS prefixo ($2) -> Index Scan puro em < 2 ms!
        sqlx::query_as::<_, SearchRow>(
            r#"
            WITH pref_hits AS (
                SELECT entity_type, entity_id
                FROM search_documents
                WHERE title_norm LIKE $1
                  AND ($3::text[] IS NULL OR entity_type = ANY($3))
                LIMIT 100
            ),
            fts_hits AS (
                SELECT entity_type, entity_id
                FROM search_documents
                WHERE $2 <> ''
                  AND tsv @@ to_tsquery('simple', $2)
                  AND ($3::text[] IS NULL OR entity_type = ANY($3))
                LIMIT 100
            ),
            candidates AS (
                SELECT entity_type, entity_id FROM pref_hits
                UNION
                SELECT entity_type, entity_id FROM fts_hits
            )
            SELECT
                d.entity_type, d.entity_id, d.subtype, d.parent_id, d.is_pinned,
                d.title_raw, d.thumbhash, d.preview_meta,
                (
                    CASE WHEN d.title_norm LIKE $1 THEN 3.0 ELSE 1.0 END
                    + CASE WHEN d.is_pinned THEN 0.3 ELSE 0.0 END
                )::real AS score,
                d.updated_at
            FROM candidates c
            JOIN search_documents d
              ON d.entity_type = c.entity_type AND d.entity_id = c.entity_id
            ORDER BY score DESC, d.updated_at DESC
            LIMIT $4
            "#,
        )
        .bind(&prefix_like)
        .bind(&prefix_tsquery)
        .bind(&allowed_types)
        .bind(limit)
        .fetch_all(&state.pool)
        .await?
    } else {
        sqlx::query_as::<_, SearchRow>(
            r#"
            WITH q AS (
                SELECT
                    websearch_to_tsquery('public.pt_unaccent', $1) AS stem_tsq,
                    to_tsquery('simple', $2) AS pref_tsq
            ),
            fts_hits AS (
                SELECT d.entity_type, d.entity_id
                FROM search_documents d, q
                WHERE ($6::text[] IS NULL OR d.entity_type = ANY($6))
                  AND (d.tsv @@ q.stem_tsq OR d.tsv @@ q.pref_tsq)
                LIMIT 150
            ),
            trgm_hits AS (
                SELECT d.entity_type, d.entity_id
                FROM search_documents d
                WHERE ($6::text[] IS NULL OR d.entity_type = ANY($6))
                  AND (
                      d.title_norm LIKE $4
                      OR d.title_norm %> $3
                      OR d.tags_norm LIKE $4
                  )
                LIMIT 100
            ),
            candidates AS (
                SELECT entity_type, entity_id FROM fts_hits
                UNION
                SELECT entity_type, entity_id FROM trgm_hits
            )
            SELECT
                d.entity_type, d.entity_id, d.subtype, d.parent_id, d.is_pinned,
                d.title_raw, d.thumbhash, d.preview_meta,
                (
                    CASE WHEN d.title_norm LIKE $5 THEN 3.0 ELSE 0.0 END
                    + ts_rank_cd(d.tsv, q.stem_tsq || q.pref_tsq) * 2.0
                    + word_similarity($3, d.title_norm) * 1.5
                    + CASE WHEN d.is_pinned THEN 0.3 ELSE 0.0 END
                )::real AS score,
                d.updated_at
            FROM candidates c
            JOIN search_documents d
              ON d.entity_type = c.entity_type AND d.entity_id = c.entity_id
            CROSS JOIN q
            ORDER BY score DESC, d.updated_at DESC
            LIMIT $7
            "#,
        )
        .bind(raw_q)
        .bind(&prefix_tsquery)
        .bind(&norm_q)
        .bind(&contains_like)
        .bind(&prefix_like)
        .bind(&allowed_types)
        .bind(limit)
        .fetch_all(&state.pool)
        .await?
    };

    Ok(Json(SearchResponseDto {
        query: raw_q.to_string(),
        results: rows
            .into_iter()
            .map(|r| SearchHitDto {
                entity_type: r.entity_type,
                entity_id: r.entity_id,
                subtype: r.subtype,
                parent_id: r.parent_id,
                is_pinned: r.is_pinned,
                title: r.title_raw,
                thumbhash: r.thumbhash,
                preview_meta: r.preview_meta,
                score: r.score,
                updated_at: r.updated_at,
            })
            .collect(),
    }))
}
