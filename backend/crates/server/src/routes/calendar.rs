use std::collections::{BTreeMap, HashMap};

use axum::extract::{Path, Query, State};
use axum::Json;
use chrono::{Datelike, Duration, NaiveDate, Timelike, Utc};
use cloud_core::models::PatchField;
use cloud_core::SERVER_OP_SCHEMA_VERSION;
use serde::{Deserialize, Serialize};
use serde_json::{json, Value};
use sqlx::{FromRow, Postgres, Transaction};
use uuid::Uuid;

use crate::auth::AuthUser;
use crate::calendar_engine::{
    brazil_holidays, days_in_month, default_event_color, default_event_duration_min,
    expand_recurrence_dates, extract_first_paragraph, extract_plain_text_from_doc,
    extract_tasks_from_doc, format_hhmm, format_note_date, is_pending_actionable_type,
    parse_hhmm, parse_note_date, parse_ptbr_event_text, toggle_task_in_doc, EventTaskItem,
    ParsedEventHint, ParsedNoteDate, RecurrenceOverride, RecurrenceRule,
};
use crate::error::{AppError, AppResult};
use crate::routes::notes::{find_database_calendar_cols, sync_note_auto_links};
use crate::state::AppState;
use crate::sync_log::append_sync_event;

// =============================================================================
// DTOs do Módulo Calendário (`CAL.loja`)
// =============================================================================

#[derive(Debug, Serialize, Clone)]
pub struct CalendarSourceDto {
    pub id: String,
    pub name: String,
    pub color: String,
    pub enabled: bool,
    /// `'base'` | `'ent'` | `'feriado'`
    pub origin: String,
    pub item_count: i64,
    pub database_id: Option<Uuid>,
}

#[derive(Debug, Deserialize)]
pub struct PatchCalendarSourceRequest {
    pub enabled: Option<bool>,
    pub color: Option<String>,
    /// Modo "Mostrar só este" (se já for o único ligado, volta a mostrar todos — paridade `C.so`).
    #[serde(default)]
    pub solo: bool,
}

#[derive(Debug, Deserialize)]
pub struct CalendarRangeQuery {
    pub start: NaiveDate,
    pub end: NaiveDate,
    #[serde(default)]
    pub include_disabled: bool,
}

#[derive(Debug, Deserialize)]
pub struct CalendarDateRefQuery {
    pub today: Option<NaiveDate>,
    pub now_min: Option<i16>,
}

#[derive(Debug, Deserialize)]
pub struct ParseEventTextRequest {
    pub text: String,
    pub today: Option<NaiveDate>,
}

#[derive(Debug, Serialize, Clone)]
pub struct CalendarExtraPropDto {
    pub name: String,
    pub prop_type: String,
    pub text: String,
    pub color: Option<String>,
}

#[derive(Debug, Serialize, Clone)]
pub struct CalendarOccurrenceDto {
    /// ID estável da ocorrência: `<uuid>`, `<uuid>:ida`, `<uuid>:volta`, `<uuid>:<YYYY-MM-DD>`,
    /// `<uuid>:<YYYY>`, `ent:<media_uuid>`, `fer:<YYYY-MM-DD>`.
    pub id: String,
    pub note_id: Option<Uuid>,
    pub database_id: Option<Uuid>,
    pub calendar_id: String,
    pub event_type: String,
    pub title: String,
    pub d: String,
    pub h: Option<String>,
    pub df: Option<String>,
    pub hf: Option<String>,
    pub all_day: bool,
    pub start_min: i16,
    pub duration_min: i32,
    pub color: String,
    pub event_fields: Value,
    pub is_completed: bool,
    pub fixed: bool,
    pub leg: Option<String>,
    pub age: Option<i32>,
    pub occurrence_key: Option<String>,
    pub recurrence_freq: Option<String>,
    pub linked_media_entry_id: Option<Uuid>,
    pub release_label: Option<String>,
    pub first_paragraph: Option<String>,
    pub tasks: Vec<EventTaskItem>,
    pub extra_props: Vec<CalendarExtraPropDto>,
    pub cover_node_id: Option<Uuid>,
}

#[derive(Debug, Serialize, Clone)]
pub struct TravelStayDto {
    pub note_id: Uuid,
    pub title: String,
    pub d: String,
    pub df: String,
    pub color: String,
}

#[derive(Debug, Serialize)]
pub struct CalendarDayDotsDto {
    pub count: usize,
    pub colors: Vec<String>,
}

#[derive(Debug, Serialize)]
pub struct CalendarRangeResponse {
    pub start: String,
    pub end: String,
    pub events: Vec<CalendarOccurrenceDto>,
    pub stays: Vec<TravelStayDto>,
    pub day_dots: BTreeMap<String, CalendarDayDotsDto>,
}

#[derive(Debug, Deserialize)]
pub struct CreateCalendarEventRequest {
    pub id: Option<Uuid>,
    pub database_id: Option<Uuid>,
    #[serde(default = "default_event_type")]
    pub event_type: String,
    #[serde(default)]
    pub title: String,
    /// `YYYY-MM-DD`
    pub d: NaiveDate,
    /// `HH:MM`
    pub h: Option<String>,
    pub df: Option<NaiveDate>,
    pub hf: Option<String>,
    pub color: Option<String>,
    #[serde(default = "default_empty_obj")]
    pub event_fields: Value,
    pub linked_media_entry_id: Option<Uuid>,
    pub doc_json: Option<Value>,
    /// `'dia'` | `'util'` | `'semana'` | `'mes'` | `'ano'`
    pub recurrence_freq: Option<String>,
}

#[derive(Debug, Deserialize)]
pub struct PatchCalendarEventRequest {
    /// `'single'` (padrão para ocorrências recorrentes) | `'all'`
    #[serde(default = "default_scope")]
    pub scope: String,
    pub title: Option<String>,
    pub event_type: Option<String>,
    pub database_id: Option<Uuid>,
    pub d: Option<NaiveDate>,
    #[serde(default)]
    pub h: PatchField<String>,
    #[serde(default)]
    pub df: PatchField<NaiveDate>,
    #[serde(default)]
    pub hf: PatchField<String>,
    #[serde(default)]
    pub color: PatchField<String>,
    pub event_fields: Option<Value>,
    #[serde(default)]
    pub linked_media_entry_id: PatchField<Uuid>,
    pub doc_json: Option<Value>,
    pub is_completed: Option<bool>,
    /// Altera/remove recorrência (`""` ou `null` para parar de repetir).
    #[serde(default)]
    pub recurrence_freq: PatchField<String>,
}

#[derive(Debug, Deserialize, Default)]
pub struct CompleteEventRequest {
    pub completed: Option<bool>,
}

#[derive(Debug, Deserialize)]
pub struct DeleteCalendarEventQuery {
    #[serde(default = "default_scope")]
    pub scope: String,
}

fn default_event_type() -> String {
    "evento".to_string()
}

fn default_scope() -> String {
    "single".to_string()
}

fn default_empty_obj() -> Value {
    json!({})
}

// =============================================================================
// Queries auxiliares internas
// =============================================================================

#[derive(Debug, FromRow)]
struct DbCalendarRow {
    id: Uuid,
    name: String,
    color: String,
    calendar_visible: bool,
    calendar_date_col: Option<String>,
    columns: Value,
    row_count: i64,
}

#[derive(Debug, FromRow)]
struct SettingRow {
    calendar_key: String,
    enabled: bool,
    color: String,
}

#[derive(Debug, FromRow)]
struct RawCalendarNoteRow {
    id: Uuid,
    database_id: Uuid,
    title: String,
    color: Option<String>,
    cover_node_id: Option<Uuid>,
    doc_json: Option<Value>,
    custom_props: Value,
    event_type: Option<String>,
    event_date_raw: Option<String>,
    event_start_date: Option<NaiveDate>,
    event_end_date: Option<NaiveDate>,
    event_start_min: Option<i16>,
    event_end_min: Option<i16>,
    event_fields: Value,
    linked_media_entry_id: Option<Uuid>,
    recurrence: Option<Value>,
    is_completed: bool,
}

#[derive(Debug, FromRow)]
struct EntReleaseRow {
    id: Uuid,
    title: String,
    next_release_at: chrono::DateTime<Utc>,
    next_release_label: Option<String>,
    user_status: String,
    notify_releases: bool,
}

fn parse_event_identifier(raw: &str) -> AppResult<(Uuid, Option<String>)> {
    if let Some((left, right)) = raw.split_once(':') {
        let uid = Uuid::parse_str(left)
            .map_err(|_| AppError::BadRequest("ID de evento inválido".to_string()))?;
        Ok((uid, Some(right.to_string())))
    } else {
        let uid = Uuid::parse_str(raw)
            .map_err(|_| AppError::BadRequest("ID de evento inválido".to_string()))?;
        Ok((uid, None))
    }
}

async fn load_calendar_sources(pool: &sqlx::PgPool) -> AppResult<(Vec<CalendarSourceDto>, HashMap<Uuid, DbCalendarRow>)> {
    let dbs = sqlx::query_as::<_, DbCalendarRow>(
        r#"
        WITH db_counts AS (
            SELECT database_id, COUNT(*)::bigint AS cnt
            FROM notes
            WHERE deleted_at IS NULL AND database_id IS NOT NULL
            GROUP BY database_id
        )
        SELECT
            d.id, d.name, d.color, d.calendar_visible, d.calendar_date_col, d.columns,
            COALESCE(c.cnt, 0)::bigint AS row_count
        FROM note_databases d
        LEFT JOIN db_counts c ON c.database_id = d.id
        WHERE d.deleted_at IS NULL AND d.has_date_column = TRUE
        ORDER BY d.created_at ASC
        "#,
    )
    .fetch_all(pool)
    .await?;

    let settings = sqlx::query_as::<_, SettingRow>(
        "SELECT calendar_key, enabled, color FROM calendar_settings",
    )
    .fetch_all(pool)
    .await?;

    let mut set_map: HashMap<String, SettingRow> = settings
        .into_iter()
        .map(|s| (s.calendar_key.clone(), s))
        .collect();

    let mut sources = Vec::new();
    let mut db_map = HashMap::new();

    for db in dbs {
        sources.push(CalendarSourceDto {
            id: db.id.to_string(),
            name: if db.name.is_empty() {
                "Sem nome".to_string()
            } else {
                db.name.clone()
            },
            color: db.color.clone(),
            enabled: db.calendar_visible,
            origin: "base".to_string(),
            item_count: db.row_count,
            database_id: Some(db.id),
        });
        db_map.insert(db.id, db);
    }

    let ent_set = set_map.remove("ent");
    sources.push(CalendarSourceDto {
        id: "ent".to_string(),
        name: "Entretenimento".to_string(),
        color: ent_set
            .as_ref()
            .map(|s| s.color.clone())
            .unwrap_or_else(|| "coral".to_string()),
        enabled: ent_set.map(|s| s.enabled).unwrap_or(true),
        origin: "ent".to_string(),
        item_count: 0,
        database_id: None,
    });

    let fer_set = set_map.remove("fer");
    sources.push(CalendarSourceDto {
        id: "fer".to_string(),
        name: "Feriados".to_string(),
        color: fer_set
            .as_ref()
            .map(|s| s.color.clone())
            .unwrap_or_else(|| "grafite".to_string()),
        enabled: fer_set.map(|s| s.enabled).unwrap_or(true),
        origin: "feriado".to_string(),
        item_count: 13,
        database_id: None,
    });

    Ok((sources, db_map))
}

fn format_extra_props(note: &RawCalendarNoteRow, db: &DbCalendarRow) -> Vec<CalendarExtraPropDto> {
    let Some(cols) = db.columns.as_array() else {
        return Vec::new();
    };
    let (date_col_id, _) =
        find_database_calendar_cols(&db.columns, db.calendar_date_col.as_deref());
    let mut out = Vec::new();

    for col in cols {
        let Some(cid) = col.get("id").and_then(Value::as_str) else {
            continue;
        };
        let ctype = col.get("tipo").and_then(Value::as_str).unwrap_or("");
        if matches!(ctype, "nome" | "foto" | "evento" | "criada")
            || date_col_id.as_deref() == Some(cid)
        {
            continue;
        }
        let Some(val) = note.custom_props.get(cid) else {
            continue;
        };
        if val.is_null() {
            continue;
        }

        let cname = col
            .get("nome")
            .and_then(Value::as_str)
            .unwrap_or(cid)
            .to_string();

        let (text, color) = match ctype {
            "selecao" | "status" => {
                let opt = val.as_str().and_then(|vid| {
                    col.get("opc")
                        .and_then(Value::as_array)
                        .and_then(|arr| arr.iter().find(|o| o.get("id").and_then(Value::as_str) == Some(vid)))
                });
                match opt {
                    Some(o) => (
                        o.get("nome").and_then(Value::as_str).unwrap_or("").to_string(),
                        o.get("cor").and_then(Value::as_str).map(ToOwned::to_owned),
                    ),
                    None => (val.as_str().unwrap_or("").to_string(), None),
                }
            }
            "multi" => {
                let names: Vec<String> = val
                    .as_array()
                    .map(|arr| {
                        arr.iter()
                            .filter_map(|v| v.as_str())
                            .filter_map(|vid| {
                                col.get("opc")
                                    .and_then(Value::as_array)
                                    .and_then(|opts| {
                                        opts.iter().find(|o| {
                                            o.get("id").and_then(Value::as_str) == Some(vid)
                                        })
                                    })
                                    .and_then(|o| o.get("nome"))
                                    .and_then(Value::as_str)
                                    .map(ToOwned::to_owned)
                            })
                            .collect()
                    })
                    .unwrap_or_default();
                (names.join(", "), None)
            }
            "numero" => {
                let fmt = col.get("fmt").and_then(Value::as_str).unwrap_or("num");
                let txt = val
                    .as_f64()
                    .map(|n| match fmt {
                        "real" => format!("R$ {:.2}", n).replace('.', ","),
                        "pct" => format!("{}%", n),
                        "km" => format!("{} km", n as i64),
                        _ => format!("{}", n),
                    })
                    .unwrap_or_default();
                (txt, None)
            }
            "caixa" => (
                if val.as_bool() == Some(true) {
                    "Sim".to_string()
                } else {
                    String::new()
                },
                None,
            ),
            "nota" => (
                val.as_i64()
                    .map(|n| "★".repeat(n.clamp(0, 5) as usize))
                    .unwrap_or_default(),
                None,
            ),
            _ => (val.as_str().unwrap_or("").to_string(), None),
        };

        if !text.trim().is_empty() {
            out.push(CalendarExtraPropDto {
                name: cname,
                prop_type: ctype.to_string(),
                text,
                color,
            });
        }
    }
    out
}

#[allow(clippy::too_many_arguments)]
fn build_occurrence(
    note: &RawCalendarNoteRow,
    db: &DbCalendarRow,
    id: String,
    event_type: &str,
    d: NaiveDate,
    h: Option<i16>,
    df: Option<NaiveDate>,
    hf: Option<i16>,
    is_completed: bool,
    leg: Option<String>,
    age: Option<i32>,
    occurrence_key: Option<String>,
    recurrence_freq: Option<String>,
    checked_override: Option<&[usize]>,
) -> CalendarOccurrenceDto {
    let all_day = h.is_none();
    let start_min = h.unwrap_or(0);
    let duration_min = if all_day {
        0
    } else if let Some(end_m) = hf {
        let day_diff = df.map(|end_d| (end_d - d).num_days() as i32 * 1440).unwrap_or(0);
        (day_diff + i32::from(end_m) - i32::from(start_min)).max(0)
    } else {
        default_event_duration_min(event_type)
    };

    let color = note.color.clone().unwrap_or_else(|| {
        if event_type == "evento" {
            db.color.clone()
        } else {
            default_event_color(event_type).to_string()
        }
    });

    let title = if !note.title.trim().is_empty() {
        note.title.clone()
    } else {
        extract_first_paragraph(note.doc_json.as_ref())
            .map(|s| s.chars().take(48).collect())
            .unwrap_or_else(|| "Sem título".to_string())
    };

    CalendarOccurrenceDto {
        id,
        note_id: Some(note.id),
        database_id: Some(note.database_id),
        calendar_id: note.database_id.to_string(),
        event_type: event_type.to_string(),
        title,
        d: d.format("%Y-%m-%d").to_string(),
        h: h.map(format_hhmm),
        df: df.map(|x| x.format("%Y-%m-%d").to_string()),
        hf: hf.map(format_hhmm),
        all_day,
        start_min,
        duration_min,
        color,
        event_fields: note.event_fields.clone(),
        is_completed,
        fixed: false,
        leg,
        age,
        occurrence_key,
        recurrence_freq,
        linked_media_entry_id: note.linked_media_entry_id,
        release_label: None,
        first_paragraph: extract_first_paragraph(note.doc_json.as_ref()),
        tasks: extract_tasks_from_doc(note.doc_json.as_ref(), checked_override),
        extra_props: format_extra_props(note, db),
        cover_node_id: note.cover_node_id,
    }
}

fn expand_note_occurrences(
    note: &RawCalendarNoteRow,
    db: &DbCalendarRow,
    win_start: NaiveDate,
    win_end: NaiveDate,
) -> (Vec<CalendarOccurrenceDto>, Option<TravelStayDto>) {
    let parsed = note
        .event_date_raw
        .as_deref()
        .and_then(parse_note_date)
        .or_else(|| {
            note.event_start_date.map(|d| ParsedNoteDate {
                d,
                h: note.event_start_min,
                df: note.event_end_date,
                hf: note.event_end_min,
            })
        });

    let Some(v) = parsed else {
        return (Vec::new(), None);
    };

    let event_type = note.event_type.as_deref().unwrap_or("evento");
    let mut out = Vec::new();
    let mut stay = None;

    if event_type == "viagem" {
        let chega = note
            .event_fields
            .get("chega")
            .and_then(Value::as_str)
            .and_then(parse_hhmm);
        let volta_chega = note
            .event_fields
            .get("voltaChega")
            .and_then(Value::as_str)
            .and_then(parse_hhmm);

        if v.d >= win_start && v.d <= win_end {
            out.push(build_occurrence(
                note,
                db,
                format!("{}:ida", note.id),
                event_type,
                v.d,
                v.h,
                None,
                v.h.and(chega),
                note.is_completed,
                Some("ida".to_string()),
                None,
                None,
                None,
                None,
            ));
        }

        if v.df.is_some() || v.hf.is_some() {
            let ret_d = v.df.unwrap_or(v.d);
            if ret_d >= win_start && ret_d <= win_end {
                out.push(build_occurrence(
                    note,
                    db,
                    format!("{}:volta", note.id),
                    event_type,
                    ret_d,
                    v.hf,
                    None,
                    v.hf.and(volta_chega),
                    note.is_completed,
                    Some("volta".to_string()),
                    None,
                    None,
                    None,
                    None,
                ));
            }
        }

        if let Some(df) = v.df {
            if v.d <= win_end && df >= win_start {
                stay = Some(TravelStayDto {
                    note_id: note.id,
                    title: note.title.clone(),
                    d: v.d.format("%Y-%m-%d").to_string(),
                    df: df.format("%Y-%m-%d").to_string(),
                    color: note
                        .color
                        .clone()
                        .unwrap_or_else(|| "azul".to_string()),
                });
            }
        }
    } else if event_type == "aniversario" {
        let birth_year = note
            .event_fields
            .get("nasceu")
            .and_then(|v| v.as_i64().or_else(|| v.as_str().and_then(|s| s.parse().ok())))
            .map(|y| y as i32);

        for y in win_start.year()..=win_end.year() {
            let day = v.d.day().min(days_in_month(y, v.d.month()));
            if let Some(bday) = NaiveDate::from_ymd_opt(y, v.d.month(), day) {
                if bday >= win_start && bday <= win_end {
                    let age = birth_year.map(|by| y - by);
                    out.push(build_occurrence(
                        note,
                        db,
                        format!("{}:{y}", note.id),
                        event_type,
                        bday,
                        None,
                        None,
                        None,
                        false,
                        None,
                        age,
                        Some(y.to_string()),
                        Some("ano".to_string()),
                        None,
                    ));
                }
            }
        }
    } else if let Some(rule) = note
        .recurrence
        .as_ref()
        .and_then(|r| serde_json::from_value::<RecurrenceRule>(r.clone()).ok())
        .filter(|r| !r.q.is_empty())
    {
        let span_days = v.df.map(|df| (df - v.d).num_days()).unwrap_or(0);
        let search_start = win_start - Duration::days(span_days);
        let mut keys: Vec<String> = expand_recurrence_dates(&rule.q, v.d, search_start, win_end)
            .into_iter()
            .map(|dt| dt.format("%Y-%m-%d").to_string())
            .collect();
        for override_key in rule.muda.keys() {
            if !keys.contains(override_key) {
                keys.push(override_key.clone());
            }
        }

        for qkey in keys {
            if rule.fora.iter().any(|skipped| skipped == &qkey) {
                continue;
            }
            let (occ_d, occ_h, occ_df, occ_hf) = if let Some(ov) = rule.muda.get(&qkey) {
                let Ok(od) = NaiveDate::parse_from_str(&ov.d, "%Y-%m-%d") else {
                    continue;
                };
                let odf = ov
                    .df
                    .as_deref()
                    .and_then(|s| NaiveDate::parse_from_str(s, "%Y-%m-%d").ok());
                (
                    od,
                    ov.h.as_deref().and_then(parse_hhmm),
                    odf,
                    ov.hf.as_deref().and_then(parse_hhmm),
                )
            } else {
                let Ok(od) = NaiveDate::parse_from_str(&qkey, "%Y-%m-%d") else {
                    continue;
                };
                let odf = if span_days > 0 {
                    Some(od + Duration::days(span_days))
                } else {
                    None
                };
                (od, v.h, odf, v.hf)
            };

            let end_eff = occ_df.unwrap_or(occ_d);
            if occ_d <= win_end && end_eff >= win_start {
                let done = rule.feitos.iter().any(|f| f == &qkey);
                let checked_override = rule
                    .marcas
                    .get(&qkey)
                    .map(Vec::as_slice)
                    .unwrap_or(&[]);
                out.push(build_occurrence(
                    note,
                    db,
                    format!("{}:{qkey}", note.id),
                    event_type,
                    occ_d,
                    occ_h,
                    occ_df,
                    occ_hf,
                    done,
                    None,
                    None,
                    Some(qkey),
                    Some(rule.q.clone()),
                    Some(checked_override),
                ));
            }
        }
    } else {
        let end_eff = v.df.unwrap_or(v.d);
        if v.d <= win_end && end_eff >= win_start {
            out.push(build_occurrence(
                note,
                db,
                note.id.to_string(),
                event_type,
                v.d,
                v.h,
                v.df,
                v.hf,
                note.is_completed,
                None,
                None,
                None,
                None,
                None,
            ));
        }
    }

    (out, stay)
}

fn event_sort_weight(e: &CalendarOccurrenceDto) -> u8 {
    if e.event_type == "feriado" {
        0
    } else if e.df.is_some() {
        1
    } else if e.all_day {
        2
    } else {
        3
    }
}

async fn compute_calendar_range_internal(
    pool: &sqlx::PgPool,
    start: NaiveDate,
    end: NaiveDate,
    include_disabled: bool,
) -> AppResult<CalendarRangeResponse> {
    if end < start {
        return Err(AppError::BadRequest(
            "end deve ser maior ou igual a start".to_string(),
        ));
    }
    if (end - start).num_days() > 400 {
        return Err(AppError::BadRequest(
            "Intervalo máximo por requisição é de 400 dias".to_string(),
        ));
    }

    let (sources, db_map) = load_calendar_sources(pool).await?;
    let enabled_db_ids: Vec<Uuid> = sources
        .iter()
        .filter(|s| s.origin == "base" && (include_disabled || s.enabled))
        .filter_map(|s| s.database_id)
        .collect();

    let ent_source = sources.iter().find(|s| s.origin == "ent");
    let fer_source = sources.iter().find(|s| s.origin == "feriado");

    let mut events = Vec::new();
    let mut stays = Vec::new();

    if !enabled_db_ids.is_empty() {
        // 1 consulta única otimizada pelos índices parciais `idx_notes_calendar_range` + `idx_notes_calendar_recurring`
        let raw_notes = sqlx::query_as::<_, RawCalendarNoteRow>(
            r#"
            SELECT
                id, database_id, title, color, cover_node_id, doc_json, custom_props,
                event_type, event_date_raw, event_start_date, event_end_date,
                event_start_min, event_end_min, event_fields,
                linked_media_entry_id, recurrence, is_completed
            FROM notes
            WHERE deleted_at IS NULL
              AND database_id = ANY($1)
              AND event_start_date IS NOT NULL
              AND (
                  (event_start_date <= $3 AND COALESCE(event_end_date, event_start_date) >= $2)
                  OR (recurrence IS NOT NULL AND event_start_date <= $3)
                  OR event_type = 'aniversario'
              )
            "#,
        )
        .bind(&enabled_db_ids)
        .bind(start)
        .bind(end)
        .fetch_all(pool)
        .await?;

        for note in &raw_notes {
            if let Some(db) = db_map.get(&note.database_id) {
                let (mut evs, stay_opt) = expand_note_occurrences(note, db, start, end);
                events.append(&mut evs);
                if let Some(st) = stay_opt {
                    stays.push(st);
                }
            }
        }
    }

    // Lançamentos do Entretenimento (`cal = 'ent'`)
    if let Some(ent) = ent_source.filter(|s| include_disabled || s.enabled) {
        let start_dt = start.and_hms_opt(0, 0, 0).expect("hms").and_utc();
        let end_dt = (end + Duration::days(1))
            .and_hms_opt(0, 0, 0)
            .expect("hms")
            .and_utc();

        let releases = sqlx::query_as::<_, EntReleaseRow>(
            r#"
            SELECT id, title, next_release_at, next_release_label, user_status, notify_releases
            FROM media_entries
            WHERE deleted_at IS NULL
              AND next_release_at >= $1
              AND next_release_at < $2
              AND user_status <> 'dropped'
              AND (user_status <> 'suggestion' OR notify_releases = TRUE)
            ORDER BY next_release_at ASC
            "#,
        )
        .bind(start_dt)
        .bind(end_dt)
        .fetch_all(pool)
        .await?;

        for r in releases {
            let rel_day = r.next_release_at.date_naive();
            events.push(CalendarOccurrenceDto {
                id: format!("ent:{}", r.id),
                note_id: None,
                database_id: None,
                calendar_id: "ent".to_string(),
                event_type: "lancamento".to_string(),
                title: r.title,
                d: rel_day.format("%Y-%m-%d").to_string(),
                h: None,
                df: None,
                hf: None,
                all_day: true,
                start_min: 0,
                duration_min: 0,
                color: ent.color.clone(),
                event_fields: json!({
                    "obra": r.id,
                    "notify_releases": r.notify_releases,
                    "user_status": r.user_status,
                }),
                is_completed: false,
                fixed: true,
                leg: None,
                age: None,
                occurrence_key: None,
                recurrence_freq: None,
                linked_media_entry_id: Some(r.id),
                release_label: r.next_release_label,
                first_paragraph: None,
                tasks: Vec::new(),
                extra_props: Vec::new(),
                cover_node_id: None,
            });
        }
    }

    // Feriados Nacionais (`cal = 'fer'`)
    if let Some(fer) = fer_source.filter(|s| include_disabled || s.enabled) {
        for y in start.year()..=end.year() {
            for (hd, hname) in brazil_holidays(y) {
                if hd >= start && hd <= end {
                    let d_str = hd.format("%Y-%m-%d").to_string();
                    events.push(CalendarOccurrenceDto {
                        id: format!("fer:{d_str}"),
                        note_id: None,
                        database_id: None,
                        calendar_id: "fer".to_string(),
                        event_type: "feriado".to_string(),
                        title: hname.to_string(),
                        d: d_str,
                        h: None,
                        df: None,
                        hf: None,
                        all_day: true,
                        start_min: 0,
                        duration_min: 0,
                        color: fer.color.clone(),
                        event_fields: json!({}),
                        is_completed: false,
                        fixed: true,
                        leg: None,
                        age: None,
                        occurrence_key: None,
                        recurrence_freq: None,
                        linked_media_entry_id: None,
                        release_label: None,
                        first_paragraph: None,
                        tasks: Vec::new(),
                        extra_props: Vec::new(),
                        cover_node_id: None,
                    });
                }
            }
        }
    }

    events.sort_by(|a, b| {
        a.d.cmp(&b.d)
            .then_with(|| event_sort_weight(a).cmp(&event_sort_weight(b)))
            .then_with(|| a.start_min.cmp(&b.start_min))
            .then_with(|| b.duration_min.cmp(&a.duration_min))
            .then_with(|| a.id.cmp(&b.id))
    });

    // Calcula até 3 pontinhos de cor por dia (mini-calendário da barra lateral e celular)
    let mut day_dots: BTreeMap<String, CalendarDayDotsDto> = BTreeMap::new();
    for ev in &events {
        let Ok(d_start) = NaiveDate::parse_from_str(&ev.d, "%Y-%m-%d") else {
            continue;
        };
        let mut d_end = ev
            .df
            .as_deref()
            .and_then(|s| NaiveDate::parse_from_str(s, "%Y-%m-%d").ok())
            .unwrap_or(d_start);
        if d_end > d_start && ev.hf.as_deref().is_some_and(|h| h <= "06:00") {
            d_end -= Duration::days(1);
        }
        let lo = d_start.max(start);
        let hi = d_end.min(end);
        let mut cur = lo;
        while cur <= hi {
            let key = cur.format("%Y-%m-%d").to_string();
            let entry = day_dots.entry(key).or_insert_with(|| CalendarDayDotsDto {
                count: 0,
                colors: Vec::new(),
            });
            entry.count += 1;
            if entry.colors.len() < 3 && !entry.colors.contains(&ev.color) {
                entry.colors.push(ev.color.clone());
            }
            cur += Duration::days(1);
        }
    }

    Ok(CalendarRangeResponse {
        start: start.format("%Y-%m-%d").to_string(),
        end: end.format("%Y-%m-%d").to_string(),
        events,
        stays,
        day_dots,
    })
}

/// Garante que existe uma tabela `Agenda` com colunas `Nome`, `Quando` (`data`) e `Tipo de evento` (`evento`).
async fn ensure_default_agenda_database(
    tx: &mut Transaction<'_, Postgres>,
    device_id: Uuid,
) -> Result<(Uuid, Value, Option<String>), sqlx::Error> {
    let existing: Option<(Uuid, Value, Option<String>)> = sqlx::query_as(
        r#"
        SELECT id, columns, calendar_date_col
        FROM note_databases
        WHERE deleted_at IS NULL
          AND has_date_column = TRUE
          AND (
              lower(name) = 'agenda'
              OR EXISTS (
                  SELECT 1
                  FROM jsonb_array_elements(columns) AS col
                  WHERE col->>'tipo' = 'evento'
              )
          )
        ORDER BY (CASE WHEN lower(name) = 'agenda' THEN 0 ELSE 1 END) ASC, created_at ASC
        LIMIT 1
        "#,
    )
    .fetch_optional(&mut **tx)
    .await?;

    if let Some(found) = existing {
        return Ok(found);
    }

    let db_id = Uuid::now_v7();
    let cols = json!([
        { "id": "nome", "nome": "Nome", "tipo": "nome", "w": 260 },
        { "id": "quando", "nome": "Quando", "tipo": "data", "w": 210 },
        { "id": "tipo", "nome": "Tipo de evento", "tipo": "evento", "w": 170 }
    ]);

    sqlx::query(
        r#"
        INSERT INTO note_databases (
            id, name, color, default_view, calendar_date_col, calendar_visible, has_date_column, columns
        )
        VALUES ($1, 'Agenda', 'azul', 'tabela', 'quando', TRUE, TRUE, $2)
        "#,
    )
    .bind(db_id)
    .bind(&cols)
    .execute(&mut **tx)
    .await?;

    let _ = append_sync_event(
        tx,
        "note_database",
        db_id,
        "upsert",
        SERVER_OP_SCHEMA_VERSION,
        json!({ "id": db_id, "name": "Agenda", "color": "azul", "has_date_column": true, "columns": cols }),
        Some(device_id),
    )
    .await;

    Ok((db_id, cols, Some("quando".to_string())))
}

// =============================================================================
// Handlers HTTP do Calendário
// =============================================================================

pub async fn list_calendars(
    State(state): State<AppState>,
    _auth: AuthUser,
) -> AppResult<Json<Vec<CalendarSourceDto>>> {
    let (sources, _) = load_calendar_sources(&state.pool).await?;
    Ok(Json(sources))
}

pub async fn patch_calendar_source(
    State(state): State<AppState>,
    auth: AuthUser,
    Path(cal_id): Path<String>,
    Json(req): Json<PatchCalendarSourceRequest>,
) -> AppResult<Json<Vec<CalendarSourceDto>>> {
    let mut tx = state.pool.begin().await?;

    if req.solo {
        let (all_sources, _) = load_calendar_sources(&state.pool).await?;
        let already_solo = all_sources
            .iter()
            .all(|s| s.enabled == (s.id == cal_id));

        for s in &all_sources {
            let next_on = already_solo || s.id == cal_id;
            if let Some(db_id) = s.database_id {
                sqlx::query(
                    "UPDATE note_databases SET calendar_visible = $2, version = version + 1, updated_at = now() WHERE id = $1",
                )
                .bind(db_id)
                .bind(next_on)
                .execute(&mut *tx)
                .await?;
            } else {
                sqlx::query(
                    r#"
                    INSERT INTO calendar_settings (calendar_key, enabled, color)
                    VALUES ($1, $2, $3)
                    ON CONFLICT (calendar_key) DO UPDATE SET enabled = $2, version = calendar_settings.version + 1, updated_at = now()
                    "#,
                )
                .bind(&s.id)
                .bind(next_on)
                .bind(&s.color)
                .execute(&mut *tx)
                .await?;
            }
        }
    } else if cal_id == "ent" || cal_id == "fer" {
        let default_color = if cal_id == "ent" { "coral" } else { "grafite" };
        sqlx::query(
            r#"
            INSERT INTO calendar_settings (calendar_key, enabled, color)
            VALUES ($1, COALESCE($2, TRUE), COALESCE($3, $4))
            ON CONFLICT (calendar_key) DO UPDATE SET
                enabled = COALESCE($2, calendar_settings.enabled),
                color = COALESCE($3, calendar_settings.color),
                version = calendar_settings.version + 1,
                updated_at = now()
            "#,
        )
        .bind(&cal_id)
        .bind(req.enabled)
        .bind(req.color.as_deref())
        .bind(default_color)
        .execute(&mut *tx)
        .await?;

        append_sync_event(
            &mut tx,
            "calendar_setting",
            Uuid::nil(),
            "upsert",
            SERVER_OP_SCHEMA_VERSION,
            json!({ "calendar_key": cal_id, "enabled": req.enabled, "color": req.color }),
            Some(auth.device_id),
        )
        .await?;
    } else {
        let db_id = Uuid::parse_str(&cal_id)
            .map_err(|_| AppError::BadRequest("cal_id inválido".to_string()))?;
        let affected = sqlx::query(
            r#"
            UPDATE note_databases
            SET calendar_visible = COALESCE($2, calendar_visible),
                color = COALESCE($3, color),
                version = version + 1,
                updated_at = now()
            WHERE id = $1 AND deleted_at IS NULL
            "#,
        )
        .bind(db_id)
        .bind(req.enabled)
        .bind(req.color.as_deref())
        .execute(&mut *tx)
        .await?
        .rows_affected();

        if affected == 0 {
            return Err(AppError::NotFound("Calendário não encontrado".to_string()));
        }

        append_sync_event(
            &mut tx,
            "note_database",
            db_id,
            "upsert",
            SERVER_OP_SCHEMA_VERSION,
            json!({ "id": db_id, "calendar_visible": req.enabled, "color": req.color }),
            Some(auth.device_id),
        )
        .await?;
    }

    tx.commit().await?;
    let (updated, _) = load_calendar_sources(&state.pool).await?;
    Ok(Json(updated))
}

pub async fn get_calendar_range(
    State(state): State<AppState>,
    _auth: AuthUser,
    Query(q): Query<CalendarRangeQuery>,
) -> AppResult<Json<CalendarRangeResponse>> {
    let resp =
        compute_calendar_range_internal(&state.pool, q.start, q.end, q.include_disabled).await?;
    Ok(Json(resp))
}

/// Próximo compromisso com hora marcada nos próximos 30 dias (`C.proximo()`).
pub async fn get_next_event(
    State(state): State<AppState>,
    _auth: AuthUser,
    Query(q): Query<CalendarDateRefQuery>,
) -> AppResult<Json<Option<CalendarOccurrenceDto>>> {
    let now = Utc::now();
    let today = q.today.unwrap_or_else(|| now.date_naive());
    let now_min = q
        .now_min
        .unwrap_or_else(|| (now.hour() * 60 + now.minute()) as i16);
    let today_str = today.format("%Y-%m-%d").to_string();

    let range =
        compute_calendar_range_internal(&state.pool, today, today + Duration::days(30), false)
            .await?;

    let next = range.events.into_iter().find(|e| {
        !e.all_day
            && !e.is_completed
            && (e.d > today_str || (i32::from(e.start_min) + e.duration_min) > i32::from(now_min))
    });

    Ok(Json(next))
}

/// "Ficou para trás" (`C.pendentes()`): contas, lembretes, prazos, compras e encomendas
/// vencidos nos últimos 45 dias e ainda não concluídos (dos recorrentes, apenas a última ocorrência).
pub async fn get_pending_events(
    State(state): State<AppState>,
    _auth: AuthUser,
    Query(q): Query<CalendarDateRefQuery>,
) -> AppResult<Json<Vec<CalendarOccurrenceDto>>> {
    let today = q.today.unwrap_or_else(|| Utc::now().date_naive());
    let start = today - Duration::days(45);
    let end = today - Duration::days(1);

    let range = compute_calendar_range_internal(&state.pool, start, end, false).await?;
    let mut latest_by_note: HashMap<Uuid, CalendarOccurrenceDto> = HashMap::new();
    let mut order: Vec<Uuid> = Vec::new();

    for ev in range.events {
        if ev.fixed || ev.is_completed || !is_pending_actionable_type(&ev.event_type) {
            continue;
        }
        if let Some(nid) = ev.note_id {
            if !latest_by_note.contains_key(&nid) {
                order.push(nid);
            }
            latest_by_note.insert(nid, ev);
        }
    }

    let result = order
        .into_iter()
        .filter_map(|nid| latest_by_note.remove(&nid))
        .collect();
    Ok(Json(result))
}

/// Parser NLP PT-BR (`CAL.entende`) para criação rápida inteligente.
pub async fn parse_event_text(
    _auth: AuthUser,
    Json(req): Json<ParseEventTextRequest>,
) -> AppResult<Json<ParsedEventHint>> {
    let today = req.today.unwrap_or_else(|| Utc::now().date_naive());
    Ok(Json(parse_ptbr_event_text(&req.text, today)))
}

/// Cria um evento no Calendário (inserindo linha na tabela escolhida ou na `Agenda` padrão).
pub async fn create_calendar_event(
    State(state): State<AppState>,
    auth: AuthUser,
    Json(req): Json<CreateCalendarEventRequest>,
) -> AppResult<Json<Value>> {
    let mut tx = state.pool.begin().await?;

    let (db_id, cols, cal_col) = if let Some(explicit_db) = req.database_id {
        let found: Option<(Value, Option<String>)> = sqlx::query_as(
            "SELECT columns, calendar_date_col FROM note_databases WHERE id = $1 AND deleted_at IS NULL FOR UPDATE",
        )
        .bind(explicit_db)
        .fetch_optional(&mut *tx)
        .await?;
        let Some((c, cc)) = found else {
            return Err(AppError::NotFound("Tabela/calendário não encontrado".to_string()));
        };
        (explicit_db, c, cc)
    } else {
        ensure_default_agenda_database(&mut tx, auth.device_id).await?
    };

    let (date_col_id, event_col_id) = find_database_calendar_cols(&cols, cal_col.as_deref());
    let h_min = req.h.as_deref().and_then(parse_hhmm);
    let mut hf_min = req.hf.as_deref().and_then(parse_hhmm);

    if let Some(hm) = h_min {
        if hf_min.is_none() && req.df.is_none() && req.event_type != "viagem" {
            let dur = default_event_duration_min(&req.event_type);
            if dur > 0 && i32::from(hm) + dur < 1440 {
                hf_min = Some((i32::from(hm) + dur) as i16);
            }
        }
    }

    let parsed = ParsedNoteDate {
        d: req.d,
        h: h_min,
        df: req.df.filter(|df| *df != req.d),
        hf: hf_min,
    };
    let date_raw = format_note_date(&parsed);

    let mut props = json!({});
    if let Some(ref cid) = date_col_id {
        props[cid] = json!(date_raw);
    }
    if let Some(ref cid) = event_col_id {
        props[cid] = json!(req.event_type);
    }

    let linked_media = req.linked_media_entry_id.or_else(|| {
        req.event_fields
            .get("obra_id")
            .or_else(|| req.event_fields.get("obra"))
            .and_then(Value::as_str)
            .and_then(|s| Uuid::parse_str(s).ok())
    });

    let recurrence = req
        .recurrence_freq
        .as_deref()
        .filter(|s| matches!(*s, "dia" | "util" | "semana" | "mes" | "ano"))
        .map(|q| json!({ "q": q }));

    let plain_text = req
        .doc_json
        .as_ref()
        .map(extract_plain_text_from_doc)
        .unwrap_or_default();

    let note_id = req.id.unwrap_or_else(Uuid::now_v7);
    let next_pos: i32 = sqlx::query_scalar(
        "SELECT COALESCE(MAX(row_position) + 1, 0) FROM notes WHERE database_id = $1 AND deleted_at IS NULL",
    )
    .bind(db_id)
    .fetch_one(&mut *tx)
    .await?;

    sqlx::query(
        r#"
        INSERT INTO notes (
            id, database_id, row_position, kind, title, color, plain_text, doc_json, custom_props,
            event_type, event_date_raw, event_start_date, event_end_date, event_start_min, event_end_min,
            event_fields, linked_media_entry_id, recurrence
        )
        VALUES ($1, $2, $3, 'notion', $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $14, $15, $16, $17)
        "#,
    )
    .bind(note_id)
    .bind(db_id)
    .bind(next_pos)
    .bind(req.title.trim())
    .bind(req.color.as_deref())
    .bind(&plain_text)
    .bind(&req.doc_json)
    .bind(&props)
    .bind(&req.event_type)
    .bind(&date_raw)
    .bind(parsed.d)
    .bind(parsed.df)
    .bind(parsed.h)
    .bind(parsed.hf)
    .bind(&req.event_fields)
    .bind(linked_media)
    .bind(&recurrence)
    .execute(&mut *tx)
    .await?;

    // Garante que o calendário fica ligado ao criar nele (paridade `off.delete(b.id)`)
    sqlx::query(
        "UPDATE note_databases SET calendar_visible = TRUE, row_order = array_append(row_order, $2), version = version + 1, updated_at = now() WHERE id = $1",
    )
    .bind(db_id)
    .bind(note_id)
    .execute(&mut *tx)
    .await?;

    sync_note_auto_links(&mut tx, note_id, req.doc_json.as_ref(), linked_media).await?;

    append_sync_event(
        &mut tx,
        "note",
        note_id,
        "upsert",
        SERVER_OP_SCHEMA_VERSION,
        json!({
            "id": note_id,
            "database_id": db_id,
            "title": req.title.trim(),
            "event_type": req.event_type,
            "event_date_raw": date_raw,
            "linked_media_entry_id": linked_media,
        }),
        Some(auth.device_id),
    )
    .await?;

    tx.commit().await?;

    let occurrence_id = if req.event_type == "viagem" {
        format!("{note_id}:ida")
    } else if req.event_type == "aniversario" {
        format!("{note_id}:{}", parsed.d.year())
    } else if recurrence.is_some() {
        format!("{note_id}:{}", parsed.d.format("%Y-%m-%d"))
    } else {
        note_id.to_string()
    };

    Ok(Json(json!({
        "id": occurrence_id,
        "note_id": note_id,
        "database_id": db_id,
        "event_type": req.event_type,
        "event_date_raw": date_raw,
    })))
}

/// Atualiza um evento ou uma ocorrência específica (`C.muda`, `C.move`, `C.estica`, `C.repete`).
pub async fn patch_calendar_event(
    State(state): State<AppState>,
    auth: AuthUser,
    Path(raw_event_id): Path<String>,
    Json(req): Json<PatchCalendarEventRequest>,
) -> AppResult<Json<Value>> {
    let (note_id, suffix) = parse_event_identifier(&raw_event_id)?;
    let mut tx = state.pool.begin().await?;

    let row = sqlx::query_as::<_, RawCalendarNoteRow>(
        r#"
        SELECT
            id, database_id, title, color, cover_node_id, doc_json, custom_props,
            event_type, event_date_raw, event_start_date, event_end_date,
            event_start_min, event_end_min, event_fields,
            linked_media_entry_id, recurrence, is_completed
        FROM notes
        WHERE id = $1 AND database_id IS NOT NULL AND deleted_at IS NULL
        FOR UPDATE
        "#,
    )
    .bind(note_id)
    .fetch_optional(&mut *tx)
    .await?
    .ok_or_else(|| AppError::NotFound("Evento não encontrado".to_string()))?;

    let mut cur_date = row
        .event_date_raw
        .as_deref()
        .and_then(parse_note_date)
        .unwrap_or(ParsedNoteDate {
            d: row.event_start_date.unwrap_or_else(|| Utc::now().date_naive()),
            h: row.event_start_min,
            df: row.event_end_date,
            hf: row.event_end_min,
        });

    let mut next_recurrence = row.recurrence.clone();
    let is_single_occurrence = req.scope == "single"
        && suffix
            .as_deref()
            .is_some_and(|s| s.len() == 10 && NaiveDate::parse_from_str(s, "%Y-%m-%d").is_ok())
        && next_recurrence.is_some();

    let has_date_change = req.d.is_some()
        || req.h != PatchField::Absent
        || req.df != PatchField::Absent
        || req.hf != PatchField::Absent;

    if is_single_occurrence {
        let occ_key = suffix.clone().expect("checked");
        let mut rule: RecurrenceRule = next_recurrence
            .clone()
            .and_then(|v| serde_json::from_value(v).ok())
            .unwrap_or_default();

        if let Some(done) = req.is_completed {
            rule.feitos.retain(|x| x != &occ_key);
            if done {
                rule.feitos.push(occ_key.clone());
            }
        }

        if has_date_change {
            let base_ov = rule.muda.get(&occ_key).cloned().unwrap_or_else(|| {
                let span = cur_date.df.map(|df| (df - cur_date.d).num_days()).unwrap_or(0);
                let occ_d = NaiveDate::parse_from_str(&occ_key, "%Y-%m-%d").unwrap_or(cur_date.d);
                RecurrenceOverride {
                    d: occ_key.clone(),
                    h: cur_date.h.map(format_hhmm),
                    df: if span > 0 {
                        Some((occ_d + Duration::days(span)).format("%Y-%m-%d").to_string())
                    } else {
                        None
                    },
                    hf: cur_date.hf.map(format_hhmm),
                }
            });

            let mut next_ov = base_ov;
            if let Some(nd) = req.d {
                next_ov.d = nd.format("%Y-%m-%d").to_string();
            }
            match &req.h {
                PatchField::Null => {
                    next_ov.h = None;
                    next_ov.hf = None;
                }
                PatchField::Value(hs) => next_ov.h = parse_hhmm(hs).map(format_hhmm),
                PatchField::Absent => {}
            }
            match &req.df {
                PatchField::Null => next_ov.df = None,
                PatchField::Value(ndf) => next_ov.df = Some(ndf.format("%Y-%m-%d").to_string()),
                PatchField::Absent => {}
            }
            match &req.hf {
                PatchField::Null => next_ov.hf = None,
                PatchField::Value(hfs) => next_ov.hf = parse_hhmm(hfs).map(format_hhmm),
                PatchField::Absent => {}
            }
            rule.muda.insert(occ_key, next_ov);
        }

        next_recurrence = Some(serde_json::to_value(rule).unwrap_or_else(|_| json!({})));
    } else if has_date_change {
        if let Some(nd) = req.d {
            cur_date.d = nd;
        }
        match &req.h {
            PatchField::Null => {
                cur_date.h = None;
                cur_date.hf = None;
            }
            PatchField::Value(hs) => cur_date.h = parse_hhmm(hs),
            PatchField::Absent => {}
        }
        match &req.df {
            PatchField::Null => cur_date.df = None,
            PatchField::Value(ndf) => {
                cur_date.df = if *ndf == cur_date.d { None } else { Some(*ndf) };
            }
            PatchField::Absent => {}
        }
        match &req.hf {
            PatchField::Null => cur_date.hf = None,
            PatchField::Value(hfs) => cur_date.hf = parse_hhmm(hfs),
            PatchField::Absent => {}
        }
    }

    match &req.recurrence_freq {
        PatchField::Null => next_recurrence = None,
        PatchField::Value(freq) if freq.trim().is_empty() => next_recurrence = None,
        PatchField::Value(freq) => {
            if !matches!(freq.as_str(), "dia" | "util" | "semana" | "mes" | "ano") {
                return Err(AppError::BadRequest("recurrence_freq inválido".to_string()));
            }
            next_recurrence = Some(json!({ "q": freq }));
        }
        PatchField::Absent => {}
    }

    let next_date_raw = format_note_date(&cur_date);
    let next_db_id = req.database_id.unwrap_or(row.database_id);
    let next_event_type = req
        .event_type
        .clone()
        .or(row.event_type.clone())
        .unwrap_or_else(|| "evento".to_string());

    let db_meta: Option<(Value, Option<String>)> = sqlx::query_as(
        "SELECT columns, calendar_date_col FROM note_databases WHERE id = $1 AND deleted_at IS NULL",
    )
    .bind(next_db_id)
    .fetch_optional(&mut *tx)
    .await?;

    let mut next_props = row.custom_props.clone();
    if let Some((cols, cal_col)) = db_meta {
        let (d_col, e_col) = find_database_calendar_cols(&cols, cal_col.as_deref());
        if let Some(m) = next_props.as_object_mut() {
            if let Some(cid) = d_col {
                m.insert(cid, json!(next_date_raw));
            }
            if let Some(cid) = e_col {
                m.insert(cid, json!(next_event_type));
            }
        }
    }

    let (upd_color, next_color) = match req.color {
        PatchField::Absent => (false, None),
        PatchField::Null => (true, None),
        PatchField::Value(v) => (true, Some(v)),
    };
    let (upd_media, next_media) = match req.linked_media_entry_id {
        PatchField::Absent => (false, None),
        PatchField::Null => (true, None),
        PatchField::Value(v) => (true, Some(v)),
    };
    let next_plain = req.doc_json.as_ref().map(extract_plain_text_from_doc);
    let next_completed = if is_single_occurrence {
        None
    } else {
        req.is_completed
    };

    let new_ver: i64 = sqlx::query_scalar(
        r#"
        UPDATE notes
        SET title = COALESCE($2, title),
            database_id = $3,
            color = CASE WHEN $4::bool THEN $5 ELSE color END,
            doc_json = COALESCE($6, doc_json),
            plain_text = COALESCE($7, plain_text),
            custom_props = $8,
            event_type = $9,
            event_date_raw = $10,
            event_start_date = $11,
            event_end_date = $12,
            event_start_min = $13,
            event_end_min = $14,
            event_fields = CASE
                WHEN $15::jsonb IS NOT NULL THEN jsonb_strip_nulls(event_fields || $15::jsonb)
                ELSE event_fields
            END,
            linked_media_entry_id = CASE WHEN $16::bool THEN $17 ELSE linked_media_entry_id END,
            recurrence = $18,
            is_completed = COALESCE($19, is_completed),
            completed_at = CASE
                WHEN $19::bool IS TRUE AND is_completed IS FALSE THEN now()
                WHEN $19::bool IS FALSE THEN NULL
                ELSE completed_at
            END,
            version = version + 1,
            updated_at = now()
        WHERE id = $1
        RETURNING version
        "#,
    )
    .bind(note_id)
    .bind(req.title.as_deref().map(str::trim))
    .bind(next_db_id)
    .bind(upd_color)
    .bind(next_color)
    .bind(&req.doc_json)
    .bind(next_plain.as_deref())
    .bind(&next_props)
    .bind(&next_event_type)
    .bind(&next_date_raw)
    .bind(cur_date.d)
    .bind(cur_date.df)
    .bind(cur_date.h)
    .bind(cur_date.hf)
    .bind(&req.event_fields)
    .bind(upd_media)
    .bind(next_media)
    .bind(&next_recurrence)
    .bind(next_completed)
    .fetch_one(&mut *tx)
    .await?;

    if req.doc_json.is_some() || upd_media {
        let eff_media = if upd_media {
            next_media
        } else {
            row.linked_media_entry_id
        };
        sync_note_auto_links(&mut tx, note_id, req.doc_json.as_ref().or(row.doc_json.as_ref()), eff_media).await?;
    }

    append_sync_event(
        &mut tx,
        "note",
        note_id,
        "upsert",
        SERVER_OP_SCHEMA_VERSION,
        json!({
            "id": note_id,
            "database_id": next_db_id,
            "event_type": next_event_type,
            "event_date_raw": next_date_raw,
            "version": new_ver,
        }),
        Some(auth.device_id),
    )
    .await?;

    tx.commit().await?;
    Ok(Json(json!({
        "id": raw_event_id,
        "note_id": note_id,
        "database_id": next_db_id,
        "event_type": next_event_type,
        "event_date_raw": next_date_raw,
        "version": new_ver,
    })))
}

/// Conclui ou reabre um evento (`C.conclui`):
/// - Para `filme` com `linked_media_entry_id`: atualiza atomicamente o status no Entretenimento
///   (`completed` salvando `prev_media_status`, e ao desmarcar restaura o status anterior)!
pub async fn complete_calendar_event(
    State(state): State<AppState>,
    auth: AuthUser,
    Path(raw_event_id): Path<String>,
    Json(req): Json<CompleteEventRequest>,
) -> AppResult<Json<Value>> {
    let (note_id, suffix) = parse_event_identifier(&raw_event_id)?;
    let mut tx = state.pool.begin().await?;

    #[derive(FromRow)]
    struct CompRow {
        event_type: Option<String>,
        recurrence: Option<Value>,
        is_completed: bool,
        linked_media_entry_id: Option<Uuid>,
        prev_media_status: Option<String>,
    }

    let row = sqlx::query_as::<_, CompRow>(
        r#"
        SELECT event_type, recurrence, is_completed, linked_media_entry_id, prev_media_status
        FROM notes
        WHERE id = $1 AND database_id IS NOT NULL AND deleted_at IS NULL
        FOR UPDATE
        "#,
    )
    .bind(note_id)
    .fetch_optional(&mut *tx)
    .await?
    .ok_or_else(|| AppError::NotFound("Evento não encontrado".to_string()))?;

    let occ_key = suffix.filter(|s| s.len() == 10 && NaiveDate::parse_from_str(s, "%Y-%m-%d").is_ok());

    let (next_done, next_rec) = if let (Some(qkey), Some(rec_val)) = (&occ_key, &row.recurrence) {
        let mut rule: RecurrenceRule =
            serde_json::from_value(rec_val.clone()).unwrap_or_default();
        let was_done = rule.feitos.iter().any(|x| x == qkey);
        let target = req.completed.unwrap_or(!was_done);
        rule.feitos.retain(|x| x != qkey);
        if target {
            rule.feitos.push(qkey.clone());
        }
        (target, Some(serde_json::to_value(rule).unwrap_or_else(|_| json!({}))))
    } else {
        (req.completed.unwrap_or(!row.is_completed), row.recurrence.clone())
    };

    // Relação bidirecional Calendário (filme) <-> Entretenimento (obra)!
    let mut media_sync_info: Option<Value> = None;
    let mut next_prev_status = row.prev_media_status.clone();

    if row.event_type.as_deref() == Some("filme") {
        if let Some(media_id) = row.linked_media_entry_id {
            let cur_media: Option<(String, Option<i32>)> = sqlx::query_as(
                "SELECT user_status, episode_runtime_min FROM media_entries WHERE id = $1 AND deleted_at IS NULL FOR UPDATE",
            )
            .bind(media_id)
            .fetch_optional(&mut *tx)
            .await?;

            if let Some((cur_status, runtime_min)) = cur_media {
                if next_done && cur_status != "completed" {
                    next_prev_status = Some(cur_status);
                    let m_ver: i64 = sqlx::query_scalar(
                        r#"
                        UPDATE media_entries
                        SET user_status = 'completed',
                            finished_at = CURRENT_DATE,
                            current_progress = COALESCE(episode_runtime_min, current_progress),
                            version = version + 1,
                            updated_at = now()
                        WHERE id = $1
                        RETURNING version
                        "#,
                    )
                    .bind(media_id)
                    .fetch_one(&mut *tx)
                    .await?;

                    append_sync_event(
                        &mut tx,
                        "media_entry",
                        media_id,
                        "upsert",
                        SERVER_OP_SCHEMA_VERSION,
                        json!({
                            "id": media_id,
                            "user_status": "completed",
                            "current_progress": runtime_min,
                            "version": m_ver,
                        }),
                        Some(auth.device_id),
                    )
                    .await?;
                    media_sync_info = Some(json!({ "media_entry_id": media_id, "user_status": "completed" }));
                } else if !next_done {
                    if let Some(restore_status) = row.prev_media_status.as_deref() {
                        next_prev_status = None;
                        let m_ver: i64 = sqlx::query_scalar(
                            r#"
                            UPDATE media_entries
                            SET user_status = $2,
                                finished_at = NULL,
                                version = version + 1,
                                updated_at = now()
                            WHERE id = $1
                            RETURNING version
                            "#,
                        )
                        .bind(media_id)
                        .bind(restore_status)
                        .fetch_one(&mut *tx)
                        .await?;

                        append_sync_event(
                            &mut tx,
                            "media_entry",
                            media_id,
                            "upsert",
                            SERVER_OP_SCHEMA_VERSION,
                            json!({ "id": media_id, "user_status": restore_status, "version": m_ver }),
                            Some(auth.device_id),
                        )
                        .await?;
                        media_sync_info =
                            Some(json!({ "media_entry_id": media_id, "user_status": restore_status }));
                    }
                }
            }
        }
    }

    let note_ver: i64 = if occ_key.is_some() && row.recurrence.is_some() {
        sqlx::query_scalar(
            "UPDATE notes SET recurrence = $2, prev_media_status = $3, version = version + 1, updated_at = now() WHERE id = $1 RETURNING version",
        )
        .bind(note_id)
        .bind(&next_rec)
        .bind(next_prev_status.as_deref())
        .fetch_one(&mut *tx)
        .await?
    } else {
        sqlx::query_scalar(
            r#"
            UPDATE notes
            SET is_completed = $2,
                completed_at = CASE WHEN $2 THEN now() ELSE NULL END,
                prev_media_status = $3,
                version = version + 1,
                updated_at = now()
            WHERE id = $1
            RETURNING version
            "#,
        )
        .bind(note_id)
        .bind(next_done)
        .bind(next_prev_status.as_deref())
        .fetch_one(&mut *tx)
        .await?
    };

    append_sync_event(
        &mut tx,
        "note",
        note_id,
        "upsert",
        SERVER_OP_SCHEMA_VERSION,
        json!({
            "id": note_id,
            "is_completed": next_done,
            "recurrence": next_rec,
            "version": note_ver,
        }),
        Some(auth.device_id),
    )
    .await?;

    tx.commit().await?;
    Ok(Json(json!({
        "id": raw_event_id,
        "note_id": note_id,
        "is_completed": next_done,
        "version": note_ver,
        "linked_media_update": media_sync_info,
    })))
}

/// Marca/desmarca um item de checklist (`Mercado` / `Lembrete` / `Prazo`) em um evento do Calendário
/// (`C.marca`), com suporte a ocorrências recorrentes independentes e auto-conclusão em `compras`!
pub async fn toggle_calendar_event_task(
    State(state): State<AppState>,
    auth: AuthUser,
    Path((raw_event_id, task_index)): Path<(String, usize)>,
) -> AppResult<Json<Value>> {
    let (note_id, suffix) = parse_event_identifier(&raw_event_id)?;
    let mut tx = state.pool.begin().await?;

    #[derive(FromRow)]
    struct TaskNoteRow {
        event_type: Option<String>,
        doc_json: Option<Value>,
        recurrence: Option<Value>,
        is_completed: bool,
    }

    let row = sqlx::query_as::<_, TaskNoteRow>(
        "SELECT event_type, doc_json, recurrence, is_completed FROM notes WHERE id = $1 AND deleted_at IS NULL FOR UPDATE",
    )
    .bind(note_id)
    .fetch_optional(&mut *tx)
    .await?
    .ok_or_else(|| AppError::NotFound("Evento não encontrado".to_string()))?;

    let mut doc = row
        .doc_json
        .ok_or_else(|| AppError::BadRequest("Evento não possui lista de tarefas".to_string()))?;

    let occ_key = suffix.filter(|s| s.len() == 10 && NaiveDate::parse_from_str(s, "%Y-%m-%d").is_ok());
    let is_compras = row.event_type.as_deref() == Some("compras");

    let (tasks, next_completed, next_rec, new_checked) =
        if let (Some(qkey), Some(rec_val)) = (&occ_key, &row.recurrence) {
            let base_tasks = extract_tasks_from_doc(Some(&doc), None);
            if task_index >= base_tasks.len() {
                return Err(AppError::BadRequest(format!(
                    "Índice de tarefa {task_index} inválido"
                )));
            }
            let mut rule: RecurrenceRule =
                serde_json::from_value(rec_val.clone()).unwrap_or_default();
            let list = rule.marcas.entry(qkey.clone()).or_default();
            let now_checked = if let Some(pos) = list.iter().position(|&x| x == task_index) {
                list.remove(pos);
                false
            } else {
                list.push(task_index);
                true
            };
            let checked_slice = list.clone();
            let resolved = extract_tasks_from_doc(Some(&doc), Some(&checked_slice));
            let all_done = !resolved.is_empty() && resolved.iter().all(|t| t.checked);
            if is_compras {
                rule.feitos.retain(|x| x != qkey);
                if all_done {
                    rule.feitos.push(qkey.clone());
                }
            }
            let rec_done = rule.feitos.iter().any(|x| x == qkey);
            (
                resolved,
                rec_done,
                Some(serde_json::to_value(rule).unwrap_or_else(|_| json!({}))),
                now_checked,
            )
        } else {
            let Some(now_checked) = toggle_task_in_doc(&mut doc, task_index) else {
                return Err(AppError::BadRequest(format!(
                    "Índice de tarefa {task_index} não encontrado"
                )));
            };
            let resolved = extract_tasks_from_doc(Some(&doc), None);
            let auto_done = if is_compras {
                !resolved.is_empty() && resolved.iter().all(|t| t.checked)
            } else {
                row.is_completed
            };
            (resolved, auto_done, row.recurrence.clone(), now_checked)
        };

    let ver: i64 = sqlx::query_scalar(
        r#"
        UPDATE notes
        SET doc_json = $2,
            recurrence = $3,
            is_completed = CASE WHEN $4::bool THEN $5 ELSE is_completed END,
            completed_at = CASE
                WHEN $4::bool AND $5 THEN now()
                WHEN $4::bool AND NOT $5 THEN NULL
                ELSE completed_at
            END,
            version = version + 1,
            updated_at = now()
        WHERE id = $1
        RETURNING version
        "#,
    )
    .bind(note_id)
    .bind(&doc)
    .bind(&next_rec)
    .bind(occ_key.is_none())
    .bind(next_completed)
    .fetch_one(&mut *tx)
    .await?;

    append_sync_event(
        &mut tx,
        "note",
        note_id,
        "upsert",
        SERVER_OP_SCHEMA_VERSION,
        json!({
            "id": note_id,
            "doc_json": doc,
            "recurrence": next_rec,
            "is_completed": next_completed,
            "version": ver,
        }),
        Some(auth.device_id),
    )
    .await?;

    tx.commit().await?;
    Ok(Json(json!({
        "id": raw_event_id,
        "task_index": task_index,
        "checked": new_checked,
        "is_completed": next_completed,
        "tasks": tasks,
        "version": ver,
    })))
}

pub async fn delete_calendar_event(
    State(state): State<AppState>,
    auth: AuthUser,
    Path(raw_event_id): Path<String>,
    Query(q): Query<DeleteCalendarEventQuery>,
) -> AppResult<Json<Value>> {
    let (note_id, suffix) = parse_event_identifier(&raw_event_id)?;
    let mut tx = state.pool.begin().await?;

    let rec_opt: Option<Option<Value>> = sqlx::query_scalar(
        "SELECT recurrence FROM notes WHERE id = $1 AND deleted_at IS NULL FOR UPDATE",
    )
    .bind(note_id)
    .fetch_optional(&mut *tx)
    .await?;

    let Some(cur_rec) = rec_opt else {
        return Err(AppError::NotFound("Evento não encontrado".to_string()));
    };

    let occ_key = suffix.filter(|s| s.len() == 10 && NaiveDate::parse_from_str(s, "%Y-%m-%d").is_ok());

    if q.scope == "single" {
        if let (Some(qkey), Some(rec_val)) = (&occ_key, cur_rec) {
            let mut rule: RecurrenceRule =
                serde_json::from_value(rec_val).unwrap_or_default();
            if !rule.fora.iter().any(|x| x == qkey) {
                rule.fora.push(qkey.clone());
            }
            let updated_rec = serde_json::to_value(rule).unwrap_or_else(|_| json!({}));
            let ver: i64 = sqlx::query_scalar(
                "UPDATE notes SET recurrence = $2, version = version + 1, updated_at = now() WHERE id = $1 RETURNING version",
            )
            .bind(note_id)
            .bind(&updated_rec)
            .fetch_one(&mut *tx)
            .await?;

            append_sync_event(
                &mut tx,
                "note",
                note_id,
                "upsert",
                SERVER_OP_SCHEMA_VERSION,
                json!({ "id": note_id, "recurrence": updated_rec, "version": ver }),
                Some(auth.device_id),
            )
            .await?;
            tx.commit().await?;
            return Ok(Json(json!({
                "deleted_occurrence": raw_event_id,
                "scope": "single",
                "version": ver,
            })));
        }
    }

    sqlx::query(
        "UPDATE notes SET deleted_at = now(), version = version + 1, updated_at = now() WHERE id = $1",
    )
    .bind(note_id)
    .execute(&mut *tx)
    .await?;

    let seq = append_sync_event(
        &mut tx,
        "note",
        note_id,
        "delete",
        SERVER_OP_SCHEMA_VERSION,
        json!({ "id": note_id, "deleted": true }),
        Some(auth.device_id),
    )
    .await?;

    tx.commit().await?;
    Ok(Json(json!({
        "deleted_id": note_id,
        "scope": "all",
        "sync_seq": seq,
    })))
}

/// Restaura evento apagado ou ocorrência pulada (Undo de exclusão no Calendário).
pub async fn restore_calendar_event(
    State(state): State<AppState>,
    auth: AuthUser,
    Path(raw_event_id): Path<String>,
) -> AppResult<Json<Value>> {
    let (note_id, suffix) = parse_event_identifier(&raw_event_id)?;
    let mut tx = state.pool.begin().await?;

    let row: Option<(Option<Value>, Option<chrono::DateTime<Utc>>)> = sqlx::query_as(
        "SELECT recurrence, deleted_at FROM notes WHERE id = $1 FOR UPDATE",
    )
    .bind(note_id)
    .fetch_optional(&mut *tx)
    .await?;

    let Some((cur_rec, deleted_at)) = row else {
        return Err(AppError::NotFound("Evento não encontrado".to_string()));
    };

    let occ_key = suffix.filter(|s| s.len() == 10 && NaiveDate::parse_from_str(s, "%Y-%m-%d").is_ok());

    if let (Some(qkey), Some(rec_val)) = (&occ_key, cur_rec) {
        let mut rule: RecurrenceRule = serde_json::from_value(rec_val).unwrap_or_default();
        rule.fora.retain(|x| x != qkey);
        let updated_rec = serde_json::to_value(rule).unwrap_or_else(|_| json!({}));
        let ver: i64 = sqlx::query_scalar(
            "UPDATE notes SET recurrence = $2, deleted_at = NULL, version = version + 1, updated_at = now() WHERE id = $1 RETURNING version",
        )
        .bind(note_id)
        .bind(&updated_rec)
        .fetch_one(&mut *tx)
        .await?;

        append_sync_event(
            &mut tx,
            "note",
            note_id,
            "upsert",
            SERVER_OP_SCHEMA_VERSION,
            json!({ "id": note_id, "recurrence": updated_rec, "restored": true, "version": ver }),
            Some(auth.device_id),
        )
        .await?;
        tx.commit().await?;
        return Ok(Json(json!({ "restored": raw_event_id, "version": ver })));
    }

    if deleted_at.is_none() {
        return Ok(Json(json!({ "restored": note_id, "already_active": true })));
    }

    let ver: i64 = sqlx::query_scalar(
        "UPDATE notes SET deleted_at = NULL, version = version + 1, updated_at = now() WHERE id = $1 RETURNING version",
    )
    .bind(note_id)
    .fetch_one(&mut *tx)
    .await?;

    append_sync_event(
        &mut tx,
        "note",
        note_id,
        "upsert",
        SERVER_OP_SCHEMA_VERSION,
        json!({ "id": note_id, "restored": true, "version": ver }),
        Some(auth.device_id),
    )
    .await?;

    tx.commit().await?;
    Ok(Json(json!({ "restored": note_id, "version": ver })))
}
