use chrono::{Datelike, Duration, NaiveDate, Weekday};
use serde::{Deserialize, Serialize};
use serde_json::{json, Value};
use uuid::Uuid;

/// Representação canônica da coluna `Data` (`NT.le` / `NT.escreve`):
/// `AAAA-MM-DD[THH:MM][/AAAA-MM-DD[THH:MM]]`
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ParsedNoteDate {
    pub d: NaiveDate,
    pub h: Option<i16>,
    pub df: Option<NaiveDate>,
    pub hf: Option<i16>,
}

/// Regra de recorrência gravada em `notes.recurrence` (`n.rep`).
#[derive(Debug, Clone, Default, Serialize, Deserialize)]
pub struct RecurrenceRule {
    /// `'dia'` | `'util'` | `'semana'` | `'mes'` | `'ano'`
    pub q: String,
    #[serde(default)]
    pub fora: Vec<String>,
    #[serde(default)]
    pub muda: std::collections::HashMap<String, RecurrenceOverride>,
    #[serde(default)]
    pub feitos: Vec<String>,
    #[serde(default)]
    pub marcas: std::collections::HashMap<String, Vec<usize>>,
}

#[derive(Debug, Clone, Default, Serialize, Deserialize)]
pub struct RecurrenceOverride {
    pub d: String,
    pub h: Option<String>,
    pub df: Option<String>,
    pub hf: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct EventTaskItem {
    pub index: usize,
    pub text: String,
    pub checked: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ParsedEventHint {
    pub titulo: String,
    pub d: Option<String>,
    pub df: Option<String>,
    pub h: Option<String>,
    pub hf: Option<String>,
    pub all_day: bool,
    pub tipo: Option<String>,
    pub rep: Option<String>,
}

pub fn parse_hhmm(raw: &str) -> Option<i16> {
    let trimmed = raw.trim();
    if trimmed.len() != 5 || trimmed.as_bytes()[2] != b':' {
        return None;
    }
    let h: i16 = trimmed[0..2].parse().ok()?;
    let m: i16 = trimmed[3..5].parse().ok()?;
    if (0..=23).contains(&h) && (0..=59).contains(&m) {
        Some(h * 60 + m)
    } else {
        None
    }
}

pub fn format_hhmm(mins: i16) -> String {
    let clamped = mins.clamp(0, 1439);
    format!("{:02}:{:02}", clamped / 60, clamped % 60)
}

fn parse_date_part(part: &str) -> Option<(NaiveDate, Option<i16>)> {
    let trimmed = part.trim();
    if trimmed.len() < 10 {
        return None;
    }
    let date = NaiveDate::parse_from_str(&trimmed[0..10], "%Y-%m-%d").ok()?;
    let rest = &trimmed[10..];
    if rest.is_empty() {
        return Some((date, None));
    }
    if let Some(time_str) = rest.strip_prefix('T') {
        let mins = parse_hhmm(time_str)?;
        return Some((date, Some(mins)));
    }
    None
}

/// Faz parse do formato canônico `AAAA-MM-DD[THH:MM][/AAAA-MM-DD[THH:MM]]`.
pub fn parse_note_date(raw: &str) -> Option<ParsedNoteDate> {
    let s = raw.trim();
    if s.is_empty() {
        return None;
    }
    let mut parts = s.splitn(2, '/');
    let first = parts.next()?;
    let (d, h) = parse_date_part(first)?;
    let (df, hf) = if let Some(second) = parts.next() {
        match parse_date_part(second) {
            Some((d2, h2)) => (if d2 != d { Some(d2) } else { None }, h2),
            None => (None, None),
        }
    } else {
        (None, None)
    };
    Some(ParsedNoteDate { d, h, df, hf })
}

pub fn format_note_date(p: &ParsedNoteDate) -> String {
    let mut out = p.d.format("%Y-%m-%d").to_string();
    if let Some(h) = p.h {
        out.push('T');
        out.push_str(&format_hhmm(h));
    }
    let end_date = p.df.or_else(|| if p.hf.is_some() { Some(p.d) } else { None });
    if let Some(f) = end_date {
        out.push('/');
        out.push_str(&f.format("%Y-%m-%d").to_string());
        if let Some(hf) = p.hf {
            out.push('T');
            out.push_str(&format_hhmm(hf));
        }
    }
    out
}

pub fn default_event_color(event_type: &str) -> &'static str {
    match event_type {
        "reuniao" | "consulta" => "turquesa",
        "filme" | "restaurante" => "coral",
        "show" => "lilas",
        "aniversario" => "rosa",
        "treino" | "conta" | "compras" => "verde",
        "prazo" | "lembrete" => "amarelo",
        "encomenda" => "creme",
        "lancamento" | "feriado" => "grafite",
        _ => "azul",
    }
}

pub fn default_event_duration_min(event_type: &str) -> i32 {
    match event_type {
        "reuniao" => 45,
        "viagem" | "show" => 180,
        "filme" => 130,
        "restaurante" => 100,
        "treino" | "consulta" => 50,
        "lembrete" => 0,
        _ => 60,
    }
}

pub fn is_pending_actionable_type(event_type: &str) -> bool {
    matches!(
        event_type,
        "conta" | "lembrete" | "prazo" | "compras" | "encomenda"
    )
}

/// Dias no mês (1..=12), tratando anos bissextos.
pub fn days_in_month(year: i32, month: u32) -> u32 {
    let (ny, nm) = if month == 12 {
        (year + 1, 1)
    } else {
        (year, month + 1)
    };
    let next_first = NaiveDate::from_ymd_opt(ny, nm, 1).unwrap_or(NaiveDate::MIN);
    next_first
        .pred_opt()
        .map(|d| d.day())
        .unwrap_or(28)
}

/// Algoritmo de Meeus/Jones/Butcher para Páscoa gregoriana + 13 feriados nacionais do Brasil.
pub fn brazil_holidays(year: i32) -> Vec<(NaiveDate, &'static str)> {
    let a = year;
    let b = a % 19;
    let c = a / 100;
    let d = a % 100;
    let e = c / 4;
    let f = c % 4;
    let g = (c + 8) / 25;
    let h = (c - g + 1) / 3;
    let i = (19 * b + c - e - h + 15) % 30;
    let k = d / 4;
    let l = d % 4;
    let m = (32 + 2 * f + 2 * k - i - l) % 7;
    let n = (b + 11 * i + 22 * m) / 451;
    let t = i + m - 7 * n + 114;
    let month = (t / 31) as u32;
    let day = (t % 31 + 1) as u32;

    let easter = NaiveDate::from_ymd_opt(year, month, day)
        .unwrap_or_else(|| NaiveDate::from_ymd_opt(year, 4, 1).expect("valid date"));

    let mk = |mo: u32, dy: u32| {
        NaiveDate::from_ymd_opt(year, mo, dy).expect("valid fixed holiday date")
    };

    vec![
        (mk(1, 1), "Ano-novo"),
        (easter - Duration::days(47), "Carnaval"),
        (easter - Duration::days(2), "Sexta-feira Santa"),
        (easter, "Páscoa"),
        (mk(4, 21), "Tiradentes"),
        (mk(5, 1), "Dia do Trabalho"),
        (easter + Duration::days(60), "Corpus Christi"),
        (mk(9, 7), "Independência"),
        (mk(10, 12), "Nossa Senhora Aparecida"),
        (mk(11, 2), "Finados"),
        (mk(11, 15), "Proclamação da República"),
        (mk(11, 20), "Consciência Negra"),
        (mk(12, 25), "Natal"),
    ]
}

fn recurrence_step(freq: &str, d0: NaiveDate, k: i64) -> Option<NaiveDate> {
    match freq {
        "semana" => Some(d0 + Duration::days(7 * k)),
        "mes" | "ano" => {
            let months_delta = if freq == "ano" { 12 * k } else { k };
            let total_months = (d0.year() as i64) * 12 + (d0.month0() as i64) + months_delta;
            let y = total_months.div_euclid(12) as i32;
            let m = (total_months.rem_euclid(12) + 1) as u32;
            let day = d0.day().min(days_in_month(y, m));
            NaiveDate::from_ymd_opt(y, m, day)
        }
        _ => Some(d0 + Duration::days(k)),
    }
}

/// Expande datas de ocorrência dentro de `[window_start, window_end]` (paridade exata com `vezes`).
pub fn expand_recurrence_dates(
    freq: &str,
    d0: NaiveDate,
    window_start: NaiveDate,
    window_end: NaiveDate,
) -> Vec<NaiveDate> {
    if d0 > window_end {
        return Vec::new();
    }
    let span = (window_start - d0).num_days();
    let start_k = match freq {
        "semana" => (span / 7 - 1).max(0),
        "mes" => (span / 31 - 1).max(0),
        "ano" => (span / 366 - 1).max(0),
        _ => (span - 1).max(0),
    };

    let mut out = Vec::new();
    for k in (start_k..).take(1500) {
        let Some(d) = recurrence_step(freq, d0, k) else {
            break;
        };
        if d > window_end {
            break;
        }
        if d >= window_start
            && !(freq == "util" && matches!(d.weekday(), Weekday::Sat | Weekday::Sun))
        {
            out.push(d);
        }
    }
    out
}

/// Extrai texto puro de um `doc_json` (array de nós TipTap/ProseMirror, incluindo
/// textos de `lousa` e nomes de `pdf`) para alimentar `notes.plain_text` e busca PT-BR.
pub fn extract_plain_text_from_doc(doc: &Value) -> String {
    let mut chunks = Vec::new();
    fn walk(node: &Value, out: &mut Vec<String>) {
        if let Some(arr) = node.as_array() {
            for item in arr {
                walk(item, out);
            }
            return;
        }
        let Some(obj) = node.as_object() else {
            return;
        };
        if let Some(text) = obj.get("text").and_then(Value::as_str) {
            if !text.is_empty() {
                out.push(text.to_string());
            }
        }
        let node_type = obj.get("type").and_then(Value::as_str).unwrap_or("");
        if node_type == "lousa" {
            if let Some(itens) = obj
                .get("attrs")
                .and_then(|a| a.get("itens"))
                .and_then(Value::as_array)
            {
                for it in itens {
                    if let Some(txt) = it.get("txt").and_then(Value::as_str) {
                        if !txt.trim().is_empty() {
                            out.push(txt.trim().to_string());
                        }
                    }
                }
            }
        } else if node_type == "pdf" {
            if let Some(nome) = obj
                .get("attrs")
                .and_then(|a| a.get("nome"))
                .and_then(Value::as_str)
            {
                if !nome.trim().is_empty() {
                    out.push(nome.trim().to_string());
                }
            }
        }

        if let Some(content) = obj.get("content") {
            let before = out.len();
            walk(content, out);
            if out.len() > before
                && matches!(
                    node_type,
                    "paragraph" | "heading" | "listItem" | "taskItem" | "blockquote" | "codeBlock"
                )
            {
                out.push("\n".to_string());
            }
        }
    }
    walk(doc, &mut chunks);
    chunks.join("").trim().to_string()
}

/// Retorna o primeiro parágrafo com texto (usado nos cartões `lembrete` do Calendário).
pub fn extract_first_paragraph(doc: Option<&Value>) -> Option<String> {
    let arr = doc?.as_array()?;
    for block in arr {
        if block.get("type").and_then(Value::as_str) == Some("paragraph") {
            let txt = extract_plain_text_from_doc(block);
            if !txt.is_empty() {
                return Some(txt);
            }
        }
    }
    None
}

/// Extrai todos os `taskItem` do `doc_json` (`C.tarefas`).
pub fn extract_tasks_from_doc(doc: Option<&Value>, checked_override: Option<&[usize]>) -> Vec<EventTaskItem> {
    let Some(doc_val) = doc else {
        return Vec::new();
    };
    let mut raw_items: Vec<(String, bool)> = Vec::new();
    fn walk(node: &Value, out: &mut Vec<(String, bool)>) {
        if let Some(arr) = node.as_array() {
            for item in arr {
                walk(item, out);
            }
            return;
        }
        let Some(obj) = node.as_object() else {
            return;
        };
        if obj.get("type").and_then(Value::as_str) == Some("taskItem") {
            let checked = obj
                .get("attrs")
                .and_then(|a| a.get("checked"))
                .and_then(Value::as_bool)
                .unwrap_or(false);
            let label = obj
                .get("content")
                .and_then(Value::as_array)
                .and_then(|c| c.first())
                .map(extract_plain_text_from_doc)
                .unwrap_or_default();
            out.push((label, checked));
        }
        if let Some(content) = obj.get("content") {
            walk(content, out);
        }
    }
    walk(doc_val, &mut raw_items);

    raw_items
        .into_iter()
        .enumerate()
        .map(|(idx, (text, base_checked))| EventTaskItem {
            index: idx,
            text,
            checked: match checked_override {
                Some(indices) => indices.contains(&idx),
                None => base_checked,
            },
        })
        .collect()
}

/// Alterna `attrs.checked` no `taskItem` de índice `target_idx` dentro de `doc_json`.
/// Retorna `Some(new_checked_state)` se encontrado.
pub fn toggle_task_in_doc(doc: &mut Value, target_idx: usize) -> Option<bool> {
    fn walk(node: &mut Value, current: &mut usize, target: usize) -> Option<bool> {
        if let Some(arr) = node.as_array_mut() {
            for item in arr {
                if let Some(res) = walk(item, current, target) {
                    return Some(res);
                }
            }
            return None;
        }
        let obj = node.as_object_mut()?;
        if obj.get("type").and_then(Value::as_str) == Some("taskItem") {
            if *current == target {
                let attrs = obj.entry("attrs").or_insert_with(|| json!({}));
                let prev = attrs
                    .get("checked")
                    .and_then(Value::as_bool)
                    .unwrap_or(false);
                let next = !prev;
                if let Some(m) = attrs.as_object_mut() {
                    m.insert("checked".to_string(), json!(next));
                }
                return Some(next);
            }
            *current += 1;
        }
        if let Some(content) = obj.get_mut("content") {
            return walk(content, current, target);
        }
        None
    }
    let mut counter = 0usize;
    walk(doc, &mut counter, target_idx)
}

/// Extrai referências/menções (`@`, blocos `base`, `pdf` com `node_id`, `image` com `node_id`)
/// para sincronizar automaticamente a tabela `entity_links`.
pub fn extract_doc_entity_refs(doc: &Value) -> Vec<(&'static str, Uuid, &'static str)> {
    let mut refs = Vec::new();
    fn walk(node: &Value, out: &mut Vec<(&'static str, Uuid, &'static str)>) {
        if let Some(arr) = node.as_array() {
            for item in arr {
                walk(item, out);
            }
            return;
        }
        let Some(obj) = node.as_object() else {
            return;
        };
        let ntype = obj.get("type").and_then(Value::as_str).unwrap_or("");
        if let Some(attrs) = obj.get("attrs").and_then(Value::as_object) {
            match ntype {
                "base" => {
                    if let Some(uid) = attrs
                        .get("id")
                        .and_then(Value::as_str)
                        .and_then(|s| Uuid::parse_str(s).ok())
                    {
                        out.push(("note_database", uid, "embeds"));
                    }
                }
                "pdf" | "image" | "file" => {
                    if let Some(uid) = attrs
                        .get("node_id")
                        .and_then(Value::as_str)
                        .and_then(|s| Uuid::parse_str(s).ok())
                    {
                        out.push(("node", uid, "embeds"));
                    }
                }
                "mention" => {
                    let etype = match attrs.get("entity_type").and_then(Value::as_str) {
                        Some("node") => Some("node"),
                        Some("note") => Some("note"),
                        Some("media_entry") => Some("media_entry"),
                        Some("note_database") => Some("note_database"),
                        _ => None,
                    };
                    if let (Some(et), Some(uid)) = (
                        etype,
                        attrs
                            .get("entity_id")
                            .or_else(|| attrs.get("id"))
                            .and_then(Value::as_str)
                            .and_then(|s| Uuid::parse_str(s).ok()),
                    ) {
                        out.push((et, uid, "mentions"));
                    }
                }
                _ => {}
            }
        }
        if let Some(content) = obj.get("content") {
            walk(content, out);
        }
    }
    walk(doc, &mut refs);
    refs
}

fn strip_pt_accents(s: &str) -> String {
    s.to_lowercase()
        .chars()
        .map(|c| match c {
            'á' | 'à' | 'â' | 'ã' => 'a',
            'é' | 'ê' => 'e',
            'í' => 'i',
            'ó' | 'ô' | 'õ' => 'o',
            'ú' => 'u',
            'ç' => 'c',
            other => other,
        })
        .collect()
}

fn weekday_to_sun0(wd: Weekday) -> i64 {
    match wd {
        Weekday::Sun => 0,
        Weekday::Mon => 1,
        Weekday::Tue => 2,
        Weekday::Wed => 3,
        Weekday::Thu => 4,
        Weekday::Fri => 5,
        Weekday::Sat => 6,
    }
}

fn parse_pt_weekday(tok: &str) -> Option<i64> {
    match tok {
        "domingo" | "dom" | "domingos" => Some(0),
        "segunda" | "seg" | "segundas" | "segunda-feira" | "segundas-feiras" => Some(1),
        "terca" | "ter" | "tercas" | "terca-feira" | "tercas-feiras" => Some(2),
        "quarta" | "qua" | "quartas" | "quarta-feira" | "quartas-feiras" => Some(3),
        "quinta" | "qui" | "quintas" | "quinta-feira" | "quintas-feiras" => Some(4),
        "sexta" | "sex" | "sextas" | "sexta-feira" | "sextas-feiras" => Some(5),
        "sabado" | "sab" | "sabados" => Some(6),
        _ => None,
    }
}

fn parse_pt_month(tok: &str) -> Option<u32> {
    match tok {
        "janeiro" | "jan" => Some(1),
        "fevereiro" | "fev" => Some(2),
        "marco" | "mar" => Some(3),
        "abril" | "abr" => Some(4),
        "maio" | "mai" => Some(5),
        "junho" | "jun" => Some(6),
        "julho" | "jul" => Some(7),
        "agosto" | "ago" => Some(8),
        "setembro" | "set" => Some(9),
        "outubro" | "out" => Some(10),
        "novembro" | "nov" => Some(11),
        "dezembro" | "dez" => Some(12),
        _ => None,
    }
}

fn parse_pt_hour_token(tok: &str) -> Option<i16> {
    if tok == "meio-dia" {
        return Some(12 * 60);
    }
    if tok == "meia-noite" {
        return Some(0);
    }
    if let Some((h_str, m_str)) = tok.split_once(':') {
        let h: i16 = h_str.parse().ok()?;
        let m: i16 = m_str.parse().ok()?;
        if (0..=23).contains(&h) && (0..=59).contains(&m) {
            return Some(h * 60 + m);
        }
        return None;
    }
    if let Some(pos) = tok.find('h') {
        let h_str = &tok[..pos];
        let rest = &tok[pos + 1..];
        let h: i16 = h_str.parse().ok()?;
        let m: i16 = if rest.is_empty() || rest == "oras" || rest == "ora" {
            0
        } else {
            rest.parse().ok()?
        };
        if (0..=23).contains(&h) && (0..=59).contains(&m) {
            return Some(h * 60 + m);
        }
        if h == 24 && m == 0 {
            return Some(0);
        }
    }
    None
}

fn infer_event_type_ptbr(norm: &str) -> Option<&'static str> {
    let words: Vec<&str> = norm
        .split(|c: char| !c.is_alphanumeric())
        .filter(|w| !w.is_empty())
        .collect();
    let has_any = |keys: &[&str]| words.iter().any(|w| keys.iter().any(|k| w.starts_with(k)));
    if has_any(&["dentista", "medic", "consulta", "exame", "terapia", "psicolog", "dermato", "oftalmo", "fisio"]) {
        Some("consulta")
    } else if has_any(&["jantar", "almoc", "restaurante", "churrasco", "pizza", "brunch"]) {
        Some("restaurante")
    } else if has_any(&["reuniao", "alinhamento", "daily", "call", "chamada", "entrevista"]) {
        Some("reuniao")
    } else if has_any(&["viagem", "voo", "viajar"]) {
        Some("viagem")
    } else if has_any(&["filme", "cinema"]) {
        Some("filme")
    } else if has_any(&["show", "festival", "concerto"]) {
        Some("show")
    } else if has_any(&["aniversario", "niver"]) {
        Some("aniversario")
    } else if has_any(&["treino", "corrida", "correr", "academia", "natacao", "musculacao", "futebol", "yoga", "pilates"]) {
        Some("treino")
    } else if has_any(&["mercado", "compras", "feira", "supermercado"]) {
        Some("compras")
    } else if has_any(&["boleto", "fatura", "aluguel", "pagar", "condominio", "ipva", "iptu"]) {
        Some("conta")
    } else if has_any(&["entreg", "prazo", "prova", "tcc"]) {
        Some("prazo")
    } else if has_any(&["encomenda", "pacote"]) {
        Some("encomenda")
    } else if has_any(&["lembrar", "ligar", "comprar", "buscar", "mandar", "responder", "renovar"]) {
        Some("lembrete")
    } else {
        None
    }
}

/// Parser NLP leve em PT-BR (`CAL.entende`): entende datas relativas, datas `DD/MM`,
/// intervalos `5 a 12 de janeiro`, horários `15h`, `das 9h às 11h`, recorrências e tipo.
pub fn parse_ptbr_event_text(raw: &str, today: NaiveDate) -> ParsedEventHint {
    let orig_tokens: Vec<&str> = raw.split_whitespace().collect();
    let norm_tokens: Vec<String> = orig_tokens
        .iter()
        .map(|t| {
            strip_pt_accents(t)
                .trim_matches(|c: char| matches!(c, ',' | ';' | '.' | '!' | '?' | '(' | ')'))
                .to_string()
        })
        .collect();
    let mut consumed = vec![false; orig_tokens.len()];

    let mut d: Option<NaiveDate> = None;
    let mut df: Option<NaiveDate> = None;
    let mut h: Option<i16> = None;
    let mut hf: Option<i16> = None;
    let mut all_day = false;
    let mut rep: Option<String> = None;

    let mut i = 0;
    while i < norm_tokens.len() {
        let tok = norm_tokens[i].as_str();
        let next1 = norm_tokens.get(i + 1).map(String::as_str);
        let next2 = norm_tokens.get(i + 2).map(String::as_str);
        let next3 = norm_tokens.get(i + 3).map(String::as_str);
        let next4 = norm_tokens.get(i + 4).map(String::as_str);

        // Recorrências: "todo dia", "dias uteis", "toda segunda", "todo mes", "todo ano"
        if matches!(tok, "todo" | "toda" | "todos" | "todas") {
            if let Some(n1) = next1 {
                if n1 == "dia" {
                    rep = Some("dia".to_string());
                    consumed[i] = true;
                    consumed[i + 1] = true;
                    i += 2;
                    continue;
                } else if n1 == "mes" {
                    rep = Some("mes".to_string());
                    consumed[i] = true;
                    consumed[i + 1] = true;
                    i += 2;
                    continue;
                } else if n1 == "ano" {
                    rep = Some("ano".to_string());
                    consumed[i] = true;
                    consumed[i + 1] = true;
                    i += 2;
                    continue;
                } else if n1 == "semana" {
                    rep = Some("semana".to_string());
                    consumed[i] = true;
                    consumed[i + 1] = true;
                    i += 2;
                    continue;
                } else if let Some(wd) = parse_pt_weekday(n1) {
                    rep = Some("semana".to_string());
                    let delta = (wd - weekday_to_sun0(today.weekday())).rem_euclid(7);
                    d = Some(today + Duration::days(delta));
                    consumed[i] = true;
                    consumed[i + 1] = true;
                    i += 2;
                    continue;
                }
            }
        }
        if tok == "dias" && next1 == Some("uteis") {
            rep = Some("util".to_string());
            consumed[i] = true;
            consumed[i + 1] = true;
            i += 2;
            continue;
        }
        if tok == "dia" && matches!(next1, Some("inteiro" | "todo")) {
            all_day = true;
            consumed[i] = true;
            consumed[i + 1] = true;
            i += 2;
            continue;
        }
        // Datas relativas
        if tok == "depois" && next1 == Some("de") && next2 == Some("amanha") && d.is_none() {
            d = Some(today + Duration::days(2));
            consumed[i] = true;
            consumed[i + 1] = true;
            consumed[i + 2] = true;
            i += 3;
            continue;
        }
        if tok == "hoje" && d.is_none() {
            d = Some(today);
            consumed[i] = true;
            i += 1;
            continue;
        }
        if tok == "amanha" && d.is_none() {
            d = Some(today + Duration::days(1));
            consumed[i] = true;
            i += 1;
            continue;
        }
        // Intervalo "5 a 12 de janeiro"
        if d.is_none() {
            if let (Ok(day1), Some("a" | "ate"), Ok(day2), Some("de"), Some(mon_tok)) = (
                tok.parse::<u32>(),
                next1,
                next2.unwrap_or("").parse::<u32>(),
                next3,
                next4,
            ) {
                if let Some(month) = parse_pt_month(mon_tok) {
                    if let (Some(d1), Some(d2)) = (
                        resolve_nearest_date(today, day1, month, None),
                        resolve_nearest_date(today, day2, month, None),
                    ) {
                        d = Some(d1);
                        if d2 > d1 {
                            df = Some(d2);
                        }
                        for c in &mut consumed[i..=i + 4] {
                            *c = true;
                        }
                        i += 5;
                        continue;
                    }
                }
            }
        }
        // DD/MM ou DD/MM/AAAA
        if d.is_none() && tok.contains('/') {
            let slash: Vec<&str> = tok.split('/').collect();
            if slash.len() == 2 || slash.len() == 3 {
                if let (Ok(day), Ok(month)) = (slash[0].parse::<u32>(), slash[1].parse::<u32>()) {
                    let year = slash.get(2).and_then(|y| y.parse::<i32>().ok());
                    if let Some(parsed) = resolve_nearest_date(today, day, month, year) {
                        d = Some(parsed);
                        consumed[i] = true;
                        i += 1;
                        continue;
                    }
                }
            }
        }
        // "10 de janeiro"
        if d.is_none() && next1 == Some("de") {
            if let (Ok(day), Some(mon_tok)) = (tok.parse::<u32>(), next2) {
                if let Some(month) = parse_pt_month(mon_tok) {
                    if let Some(parsed) = resolve_nearest_date(today, day, month, None) {
                        d = Some(parsed);
                        consumed[i] = true;
                        consumed[i + 1] = true;
                        consumed[i + 2] = true;
                        i += 3;
                        continue;
                    }
                }
            }
        }
        // Dia da semana solto ("sexta", "segunda")
        if d.is_none() {
            if let Some(wd) = parse_pt_weekday(tok) {
                let mut delta = (wd - weekday_to_sun0(today.weekday())).rem_euclid(7);
                if delta == 0 {
                    delta = 7;
                }
                d = Some(today + Duration::days(delta));
                consumed[i] = true;
                i += 1;
                continue;
            }
        }
        // Faixa horária "das 9h as 11h" / "9h as 11h"
        if !all_day && h.is_none() {
            if tok == "das" {
                if let (Some(h1_tok), Some("as" | "ate" | "a" | "-"), Some(h2_tok)) =
                    (next1, next2, next3)
                {
                    if let (Some(m1), Some(m2)) =
                        (parse_pt_hour_token(h1_tok), parse_pt_hour_token(h2_tok))
                    {
                        h = Some(m1);
                        hf = Some(m2);
                        for c in &mut consumed[i..=i + 3] {
                            *c = true;
                        }
                        i += 4;
                        continue;
                    }
                }
            }
            if let Some(m1) = parse_pt_hour_token(tok) {
                h = Some(m1);
                consumed[i] = true;
                if i > 0 && matches!(norm_tokens[i - 1].as_str(), "as" | "a" | "ao") {
                    consumed[i - 1] = true;
                }
                if let (Some("as" | "ate" | "a" | "-"), Some(h2_tok)) = (next1, next2) {
                    if let Some(m2) = parse_pt_hour_token(h2_tok) {
                        hf = Some(m2);
                        consumed[i + 1] = true;
                        consumed[i + 2] = true;
                        i += 3;
                        continue;
                    }
                }
                i += 1;
                continue;
            }
        }

        i += 1;
    }

    if let (Some(m1), Some(m2)) = (h, hf) {
        if m2 <= m1 && df.is_none() {
            let base = d.unwrap_or(today);
            df = Some(base + Duration::days(1));
        }
    }

    let kept: Vec<&str> = orig_tokens
        .iter()
        .enumerate()
        .filter(|(idx, _)| !consumed[*idx])
        .map(|(_, t)| *t)
        .collect();
    let raw_title = kept.join(" ");
    let trimmed = raw_title
        .trim_matches(|c: char| matches!(c, ' ' | ',' | ';' | '.' | '-'))
        .to_string();
    let titulo = capitalize_first(&trimmed);

    let tipo = infer_event_type_ptbr(&strip_pt_accents(raw)).map(ToOwned::to_owned);

    ParsedEventHint {
        titulo,
        d: d.map(|x| x.format("%Y-%m-%d").to_string()),
        df: df.map(|x| x.format("%Y-%m-%d").to_string()),
        h: if all_day { None } else { h.map(format_hhmm) },
        hf: if all_day { None } else { hf.map(format_hhmm) },
        all_day,
        tipo,
        rep,
    }
}

fn resolve_nearest_date(
    today: NaiveDate,
    day: u32,
    month: u32,
    year_opt: Option<i32>,
) -> Option<NaiveDate> {
    if !(1..=12).contains(&month) || !(1..=31).contains(&day) {
        return None;
    }
    let y = match year_opt {
        Some(yr) if yr < 100 => 2000 + yr,
        Some(yr) => yr,
        None => today.year(),
    };
    let mut candidate = NaiveDate::from_ymd_opt(y, month, day)?;
    if year_opt.is_none() && (today - candidate).num_days() > 45 {
        candidate = NaiveDate::from_ymd_opt(y + 1, month, day)?;
    }
    Some(candidate)
}

fn capitalize_first(s: &str) -> String {
    let mut chars = s.chars();
    match chars.next() {
        Some(first) => first.to_uppercase().collect::<String>() + chars.as_str(),
        None => String::new(),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn note_date_parse_and_roundtrip() {
        let p = parse_note_date("2026-12-29T20:10/2026-12-29T22:20").expect("parsed");
        assert_eq!(p.d, NaiveDate::from_ymd_opt(2026, 12, 29).unwrap());
        assert_eq!(p.h, Some(20 * 60 + 10));
        assert_eq!(p.df, None);
        assert_eq!(p.hf, Some(22 * 60 + 20));
        assert_eq!(format_note_date(&p), "2026-12-29T20:10/2026-12-29T22:20");

        let trip = parse_note_date("2027-01-08T08:35/2027-01-15T18:20").expect("trip");
        assert_eq!(trip.df, Some(NaiveDate::from_ymd_opt(2027, 1, 15).unwrap()));
        assert_eq!(format_note_date(&trip), "2027-01-08T08:35/2027-01-15T18:20");
    }

    #[test]
    fn brazil_holidays_2027_are_accurate() {
        let hols = brazil_holidays(2027);
        assert_eq!(hols.len(), 13);
        let easter = hols.iter().find(|(_, name)| *name == "Páscoa").unwrap().0;
        // Páscoa 2027 é 28 de março
        assert_eq!(easter, NaiveDate::from_ymd_opt(2027, 3, 28).unwrap());
        let carnival = hols.iter().find(|(_, name)| *name == "Carnaval").unwrap().0;
        assert_eq!(carnival, NaiveDate::from_ymd_opt(2027, 2, 9).unwrap());
    }

    #[test]
    fn recurrence_month_end_clamps_february() {
        let d0 = NaiveDate::from_ymd_opt(2027, 1, 31).unwrap();
        let a = NaiveDate::from_ymd_opt(2027, 1, 1).unwrap();
        let z = NaiveDate::from_ymd_opt(2027, 4, 30).unwrap();
        let dates = expand_recurrence_dates("mes", d0, a, z);
        assert_eq!(
            dates,
            vec![
                NaiveDate::from_ymd_opt(2027, 1, 31).unwrap(),
                NaiveDate::from_ymd_opt(2027, 2, 28).unwrap(),
                NaiveDate::from_ymd_opt(2027, 3, 31).unwrap(),
                NaiveDate::from_ymd_opt(2027, 4, 30).unwrap(),
            ]
        );
    }

    #[test]
    fn doc_tasks_and_plain_text_work() {
        let mut doc = json!([
            { "type": "paragraph", "content": [{ "type": "text", "text": "Mercado" }] },
            {
                "type": "taskList",
                "content": [
                    { "type": "taskItem", "attrs": { "checked": true }, "content": [{ "type": "paragraph", "content": [{ "type": "text", "text": "Café" }] }] },
                    { "type": "taskItem", "attrs": { "checked": false }, "content": [{ "type": "paragraph", "content": [{ "type": "text", "text": "Ovos" }] }] }
                ]
            }
        ]);
        assert!(extract_plain_text_from_doc(&doc).contains("Ovos"));
        let tasks = extract_tasks_from_doc(Some(&doc), None);
        assert_eq!(tasks.len(), 2);
        assert!(tasks[0].checked);
        assert!(!tasks[1].checked);
        assert_eq!(toggle_task_in_doc(&mut doc, 1), Some(true));
        let tasks2 = extract_tasks_from_doc(Some(&doc), None);
        assert!(tasks2[1].checked);
    }

    #[test]
    fn nlp_parser_ptbr_understands_common_phrases() {
        let today = NaiveDate::from_ymd_opt(2026, 12, 29).unwrap();
        let h1 = parse_ptbr_event_text("amanhã 15h dentista", today);
        assert_eq!(h1.d.as_deref(), Some("2026-12-30"));
        assert_eq!(h1.h.as_deref(), Some("15:00"));
        assert_eq!(h1.tipo.as_deref(), Some("consulta"));
        assert_eq!(h1.titulo, "Dentista");

        let h2 = parse_ptbr_event_text("toda segunda das 9h às 10h30 alinhamento", today);
        assert_eq!(h2.rep.as_deref(), Some("semana"));
        assert_eq!(h2.h.as_deref(), Some("09:00"));
        assert_eq!(h2.hf.as_deref(), Some("10:30"));
        assert_eq!(h2.tipo.as_deref(), Some("reuniao"));
    }
}
