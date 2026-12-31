//! Entre o documento do app (chaves em português, forma livre) e os campos que
//! o servidor aceita em `/sync/push`. O que não tem campo próprio viaja, quando
//! dá, dentro de `_app`, para outro aparelho com este app receber igual.

use crate::erro::Res;
use rusqlite::{Connection, OptionalExtension};
use serde_json::{json, Map, Value};
use uuid::Uuid;

pub type Campos = Map<String, Value>;
const EXTRAS: &str = "_app";
const ESPACO_IDS: Uuid = Uuid::from_u128(0x6f1d_2b0a_77c4_4e0b_9a55_1f0e_6d65_7564);

#[derive(Clone, Copy)]
enum Como {
    Igual,
    /// Objeto que o servidor junta chave a chave (nulo apaga a chave).
    Junta,
    /// Id de um documento de outra coleção.
    Id(&'static str),
    /// (no app, no servidor)
    Nomes(&'static [(&'static str, &'static str)]),
    /// Só o servidor escreve.
    SoLe,
    Autores,
}
use Como::*;

type Regra = (&'static str, &'static str, Como);

const NOTAS: &[Regra] = &[
    ("titulo", "title", Igual),
    ("tipo", "kind", Nomes(&[("nota", "notion"), ("rapida", "quick"), ("mao", "handwritten")])),
    ("icone", "icon", Igual),
    ("cor", "color", Igual),
    ("fixada", "is_pinned", Igual),
    ("pasta", "folder_id", Id("pastas")),
    ("base", "database_id", Id("tabelas")),
    ("doc", "doc_json", Igual),
    ("props", "custom_props", Junta),
    ("evento", "event_type", Igual),
    ("quando", "event_date_raw", Igual),
    ("ev", "event_fields", Junta),
    ("obra", "linked_media_entry_id", Id("obras")),
    ("rep", "recurrence", Igual),
    ("feito", "is_completed", Igual),
];
const PASTAS: &[Regra] = &[
    ("nome", "name", Igual),
    ("forma", "style", Igual),
    ("cor", "color", Igual),
    ("pai", "parent_id", Id("pastas")),
    ("etiqueta", "show_label", Igual),
    ("posicao", "sort_order", Igual),
];
const TABELAS: &[Regra] = &[
    ("nome", "name", Igual),
    ("cor", "color", Igual),
    ("vista", "default_view", Igual),
    ("noCalendario", "calendar_visible", Igual),
    ("nota", "owner_note_id", Id("notas")),
    ("cols", "columns", Igual),
    ("filtros", "filters", Igual),
    ("calc", "calculations", Junta),
];
const OBRAS: &[Regra] = &[
    ("titulo", "title", Igual),
    ("tipo", "kind", Nomes(&[("livro", "book"), ("manga", "manga"), ("filme", "movie"), ("serie", "series"), ("anime", "anime"), ("jogo", "game")])),
    ("status", "user_status", Nomes(&[("andamento", "watching"), ("fila", "plan_to_watch"), ("fim", "completed"), ("sugestao", "suggestion"), ("pausa", "on_hold"), ("fora", "dropped")])),
    ("nota", "rating", Igual),
    ("pag", "total_pages", Igual),
    ("fixada", "is_pinned", Igual),
    ("avisar", "notify_releases", Igual),
    ("posicao", "shelf_order", Igual),
    ("lombada", "spine_style", Igual),
    ("sinopse", "synopsis", SoLe),
    ("ano", "release_year", SoLe),
    ("genero", "genres", SoLe),
    ("autor", "authors", Autores),
    ("vols", "total_volumes", SoLe),
    ("fim", "finished_at", SoLe),
    ("capaServidor", "cover_thumbhash", SoLe),
];

pub fn entidade(colecao: &str) -> Option<&'static str> {
    Some(match colecao {
        "notas" | "eventos" => "note",
        "pastas" => "note_folder",
        "tabelas" => "note_database",
        "obras" => "media_entry",
        _ => return None,
    })
}

/// Coleção de um documento que chegou do servidor e ainda não existe aqui.
pub fn colecao(entidade: &str, campos: &Campos) -> Option<&'static str> {
    Some(match entidade {
        "note" if !vazio(campos.get("event_type")) && vazio(campos.get("database_id")) => "eventos",
        "note" => "notas",
        "note_folder" => "pastas",
        "note_database" => "tabelas",
        "media_entry" => "obras",
        _ => return None,
    })
}

fn regras(entidade: &str) -> &'static [Regra] {
    match entidade {
        "note" => NOTAS,
        "note_folder" => PASTAS,
        "note_database" => TABELAS,
        _ => OBRAS,
    }
}

/// Onde os extras viajam. Obras não têm lugar para eles no servidor.
fn casa_dos_extras(entidade: &str) -> Option<&'static str> {
    match entidade {
        "note" => Some("custom_props"),
        "note_database" => Some("calculations"),
        _ => None,
    }
}

/// O servidor troca a linha inteira em vez de juntar campo a campo.
fn troca_tudo(entidade: &str) -> bool {
    matches!(entidade, "note_folder" | "note_database")
}

pub fn id_remoto(colecao: &str, id: &str) -> String {
    match Uuid::parse_str(id) {
        Ok(u) => u.to_string(),
        Err(_) => {
            let base = if colecao == "eventos" { "notas" } else { colecao };
            Uuid::new_v5(&ESPACO_IDS, format!("{base}/{id}").as_bytes()).to_string()
        }
    }
}

fn id_daqui(c: &Connection, colecao: &str, remoto: &str) -> Res<String> {
    let achou = c
        .prepare_cached("SELECT id FROM docs WHERE entidade=?1 AND remoto_id=?2")?
        .query_row([entidade(colecao).unwrap_or(""), remoto], |l| l.get::<_, String>(0))
        .optional()?;
    Ok(achou.unwrap_or_else(|| remoto.to_string()))
}

fn vazio(v: Option<&Value>) -> bool {
    v.is_none_or(Value::is_null)
}

/// Igualdade que ignora nulo contra ausente e a perda de casas do `REAL` do Postgres.
pub fn igual(a: &Value, b: &Value) -> bool {
    match (a, b) {
        (Value::Number(x), Value::Number(y)) => (x.as_f64().unwrap_or(0.) - y.as_f64().unwrap_or(0.)).abs() < 1e-4,
        (Value::Array(x), Value::Array(y)) => x.len() == y.len() && x.iter().zip(y).all(|(p, q)| igual(p, q)),
        (Value::Object(x), Value::Object(y)) => {
            x.iter().all(|(k, v)| igual(v, y.get(k).unwrap_or(&Value::Null))) && y.iter().all(|(k, v)| x.contains_key(k) || v.is_null())
        }
        _ => a == b,
    }
}

fn objeto(v: Option<&Value>) -> Campos {
    v.and_then(Value::as_object).cloned().unwrap_or_default()
}

/// O documento nos campos do servidor.
pub fn para_remoto(c: &Connection, entidade: &str, corpo: &Campos) -> Res<Campos> {
    let mut r = Campos::new();
    let mut extras = Campos::new();
    for (k, v) in corpo {
        let Some((_, remoto, como)) = regras(entidade).iter().find(|(l, _, _)| l == k) else {
            if k != "id" && !(entidade == "media_entry" && k == "em") {
                extras.insert(k.clone(), v.clone());
            }
            continue;
        };
        let novo = match como {
            Igual => v.clone(),
            Junta => Value::Object(objeto(Some(v))),
            Id(col) => v.as_str().map_or(Value::Null, |s| json!(id_remoto(col, s))),
            Nomes(n) => match v.as_str().and_then(|s| n.iter().find(|(l, _)| *l == s)) {
                Some((_, x)) => json!(x),
                None => continue,
            },
            SoLe | Autores => continue,
        };
        r.insert(remoto.to_string(), novo);
    }
    if entidade == "media_entry" {
        if let Some(em) = corpo.get("em").and_then(Value::as_object) {
            for (l, q) in [("t", "current_season"), ("e", "current_progress"), ("min", "current_progress"), ("v", "current_volume"), ("p", "current_page")] {
                if let Some(n) = em.get(l).and_then(Value::as_f64) {
                    r.insert(q.into(), json!(n.round() as i64));
                }
            }
            let unidade = [("e", "ep"), ("min", "min"), ("p", "pag")].iter().find(|(l, _)| em.contains_key(*l));
            if let Some((_, u)) = unidade {
                r.insert("progress_unit".into(), json!(u));
            }
        }
    }
    if entidade == "note" {
        data_da_linha(c, corpo, &mut r)?;
    }
    if let Some(casa) = casa_dos_extras(entidade) {
        if !extras.is_empty() {
            let mut o = objeto(r.get(casa));
            // Texto, e não objeto: o servidor tira os nulos de dentro de objetos.
            o.insert(EXTRAS.into(), json!(serde_json::to_string(&extras)?));
            r.insert(casa.into(), Value::Object(o));
        }
    }
    Ok(r)
}

/// Uma linha de tabela guarda data e tipo do evento nas colunas dela; o
/// calendário do servidor lê de campos próprios.
fn data_da_linha(c: &Connection, corpo: &Campos, r: &mut Campos) -> Res<()> {
    let (Some(base), Some(props)) = (corpo.get("base").and_then(Value::as_str), corpo.get("props").and_then(Value::as_object)) else {
        return Ok(());
    };
    let tabela: Option<String> = c
        .prepare_cached("SELECT corpo FROM docs WHERE colecao='tabelas' AND id=?1 AND apagado=0")?
        .query_row([base], |l| l.get(0))
        .optional()?;
    let Some(tabela) = tabela.and_then(|t| serde_json::from_str::<Value>(&t).ok()) else { return Ok(()) };
    let vazia = vec![];
    let cols = tabela["cols"].as_array().unwrap_or(&vazia);
    let coluna = |tipo: &str| cols.iter().filter(|x| x["tipo"] == tipo).collect::<Vec<_>>();
    let datas = coluna("data");
    let data = datas.iter().find(|x| x["id"] == tabela["calData"]).or(datas.first());
    for (col, campo) in [(data.copied(), "event_date_raw"), (coluna("evento").first().copied(), "event_type")] {
        if let Some(id) = col.and_then(|x| x["id"].as_str()) {
            if !r.contains_key(campo) {
                r.insert(campo.into(), props.get(id).filter(|v| v.is_string()).cloned().unwrap_or(Value::Null));
            }
        }
    }
    Ok(())
}

/// Só o que mudou de `antes` para `depois`. Objetos que o servidor junta viram
/// remendos: chave nova ou mudada com o valor, chave que saiu com nulo.
pub fn diferenca(entidade: &str, antes: &Campos, depois: &Campos) -> Campos {
    let junta = |k: &str| regras(entidade).iter().any(|(_, r, c)| *r == k && matches!(c, Junta));
    let mut d = Campos::new();
    for (k, v) in depois {
        let a = antes.get(k).unwrap_or(&Value::Null);
        if igual(a, v) {
            continue;
        }
        if junta(k) {
            let (a, v) = (objeto(Some(a)), objeto(Some(v)));
            let mut p = Campos::new();
            for (x, y) in &v {
                if !igual(a.get(x).unwrap_or(&Value::Null), y) {
                    p.insert(x.clone(), y.clone());
                }
            }
            for x in a.keys().filter(|x| !v.contains_key(*x)) {
                p.insert(x.clone(), Value::Null);
            }
            d.insert(k.clone(), Value::Object(p));
        } else {
            d.insert(k.clone(), v.clone());
        }
    }
    d
}

/// O corpo do envio: a diferença, ou tudo quando o servidor não junta.
pub fn envio(entidade: &str, sombra: &Campos, novo: bool, depois: &Campos) -> Campos {
    if novo {
        return depois.clone();
    }
    let d = diferenca(entidade, sombra, depois);
    if d.is_empty() || !troca_tudo(entidade) {
        return d;
    }
    let mut tudo = Campos::new();
    for (_, r, _) in regras(entidade) {
        if let Some(v) = depois.get(*r).or_else(|| sombra.get(*r)) {
            tudo.insert(r.to_string(), v.clone());
        }
    }
    tudo
}

/// Aplica um evento do servidor sobre o que se sabia dele.
pub fn sobrepoe(entidade: &str, sombra: &mut Campos, evento: &Campos) {
    // O retrato inteiro (rotas REST) troca os objetos; a operação de sync junta.
    let retrato = evento.contains_key("created_at") || evento.contains_key("synopsis");
    let junta = |k: &str| entidade == "note" && regras(entidade).iter().any(|(_, r, c)| *r == k && matches!(c, Junta));
    for (k, v) in evento {
        if junta(k) && !retrato {
            let mut o = objeto(sombra.get(k));
            junta_chaves(&mut o, &objeto(Some(v)));
            sombra.insert(k.clone(), Value::Object(o));
        } else {
            sombra.insert(k.clone(), v.clone());
        }
    }
}

fn junta_chaves(o: &mut Campos, remendo: &Campos) {
    for (k, v) in remendo {
        if v.is_null() {
            o.remove(k);
        } else {
            o.insert(k.clone(), v.clone());
        }
    }
}

fn extras_de(campos: &Campos, casa: Option<&str>) -> Campos {
    casa.and_then(|c| campos.get(c)?.get(EXTRAS)?.as_str()).and_then(|t| serde_json::from_str(t).ok()).unwrap_or_default()
}

pub struct Junto {
    pub corpo: Campos,
    /// Campos mudados dos dois lados com valores diferentes.
    pub conflitos: Vec<String>,
}

/// Junta o que o servidor mudou (`antes` -> `deles`) no documento daqui. Nos
/// campos em conflito vale o do servidor, ou o daqui com `minha`; quem chama
/// guarda a outra versão.
pub fn junta(c: &Connection, entidade: &str, antes: &Campos, deles: &Campos, corpo: &Campos, minha: bool) -> Res<Junto> {
    let casa = casa_dos_extras(entidade);
    let limpo = |m: &Campos| {
        let mut m = m.clone();
        if let Some(Value::Object(o)) = casa.and_then(|x| m.get_mut(x)) {
            o.remove(EXTRAS);
        }
        m
    };
    let meus = para_remoto(c, entidade, corpo)?;
    let conhecidos = |m: &Campos| -> Campos {
        m.iter()
            .filter(|(k, _)| regras(entidade).iter().any(|(_, r, _)| r == k) || (entidade == "media_entry" && k.starts_with("current_")))
            .map(|(k, v)| (k.clone(), v.clone()))
            .collect()
    };
    let (a, d, m) = (limpo(&conhecidos(antes)), limpo(&conhecidos(deles)), limpo(&meus));
    let mudei = diferenca(entidade, &a, &m);
    let mudaram = diferenca(entidade, &a, &d);
    let mut conflitos = vec![];
    for (k, v) in &mudaram {
        match (mudei.get(k), v) {
            (Some(Value::Object(x)), Value::Object(y)) if regras(entidade).iter().any(|(_, r, c)| r == k && matches!(c, Junta)) => {
                conflitos.extend(y.iter().filter(|(q, z)| x.get(*q).is_some_and(|w| !igual(w, z))).map(|(q, _)| format!("{k}.{q}")));
            }
            (Some(x), y) if !igual(x, y) => conflitos.push(k.clone()),
            _ => {}
        }
    }
    let mut mudaram = mudaram;
    if minha {
        for k in &conflitos {
            match k.split_once('.') {
                Some((k, q)) => drop(mudaram.get_mut(k).and_then(Value::as_object_mut).and_then(|o| o.remove(q))),
                None => drop(mudaram.remove(k)),
            }
        }
    }
    let mut novo = corpo.clone();
    aplica(c, entidade, &mudaram, &mut novo)?;
    // Extras: o que só o outro lado mudou entra; mudado dos dois, vale a mesma escolha.
    let (ea, ed) = (extras_de(antes, casa), extras_de(deles, casa));
    for (k, v) in &ed {
        let base = ea.get(k).unwrap_or(&Value::Null);
        let meu = corpo.get(k).unwrap_or(&Value::Null);
        if igual(base, v) || igual(meu, v) {
            continue;
        }
        let os_dois = !igual(base, meu);
        if os_dois {
            conflitos.push(k.clone());
        }
        if !os_dois || !minha {
            novo.insert(k.clone(), v.clone());
        }
    }
    Ok(Junto { corpo: novo, conflitos })
}

/// Escreve campos do servidor no documento do app.
fn aplica(c: &Connection, entidade: &str, campos: &Campos, corpo: &mut Campos) -> Res<()> {
    for (local, remoto, como) in regras(entidade) {
        let Some(v) = campos.get(*remoto) else { continue };
        let novo = match como {
            Junta => {
                let mut o = objeto(corpo.get(*local));
                junta_chaves(&mut o, &objeto(Some(v)));
                Value::Object(o)
            }
            Id(col) => match v.as_str() {
                Some(s) => json!(id_daqui(c, col, s)?),
                None => Value::Null,
            },
            Nomes(n) => match v.as_str().and_then(|s| n.iter().find(|(_, r)| *r == s)) {
                Some((l, _)) => json!(l),
                None => continue,
            },
            Autores => match v.as_array() {
                Some(a) if !a.is_empty() => json!(a.iter().filter_map(Value::as_str).collect::<Vec<_>>().join(", ")),
                _ => continue,
            },
            SoLe if vazio(Some(v)) => continue,
            Igual | SoLe => v.clone(),
        };
        if novo.is_null() && !corpo.contains_key(*local) {
            continue;
        }
        corpo.insert(local.to_string(), novo);
    }
    if entidade == "media_entry" {
        let tipo = corpo.get("tipo").and_then(Value::as_str).unwrap_or("").to_string();
        let mapa: &[(&str, &str)] = match tipo.as_str() {
            "serie" | "anime" => &[("t", "current_season"), ("e", "current_progress")],
            "filme" => &[("min", "current_progress")],
            "manga" => &[("v", "current_volume"), ("p", "current_page")],
            _ => &[("p", "current_page")],
        };
        let mut em = objeto(corpo.get("em"));
        let antes = em.clone();
        for (l, r) in mapa {
            if let Some(v) = campos.get(*r) {
                em.insert(l.to_string(), v.clone());
            }
        }
        // Livro em volumes: o volume só aparece quando passa do primeiro.
        if let Some(v) = campos.get("current_volume").and_then(Value::as_i64) {
            if tipo == "livro" && (v > 1 || em.contains_key("v")) {
                em.insert("v".into(), json!(v));
            }
        }
        if em != antes {
            corpo.insert("em".into(), Value::Object(em));
        }
    }
    Ok(())
}

/// Ids (do servidor) de que este envio depende.
pub fn depende(campos: &Campos) -> Vec<String> {
    ["parent_id", "folder_id", "database_id", "owner_note_id", "linked_media_entry_id"]
        .iter()
        .filter_map(|k| campos.get(*k)?.as_str().map(str::to_string))
        .collect()
}

/// Título e texto para a busca.
pub fn texto(corpo: &Campos) -> (String, String) {
    let titulo = ["titulo", "nome"].iter().find_map(|k| corpo.get(*k)?.as_str()).unwrap_or("").to_string();
    let mut t = String::new();
    fn anda(chave: &str, v: &Value, t: &mut String) {
        match v {
            Value::String(s) => {
                let codigo = matches!(
                    chave,
                    "id" | "type" | "tipo" | "cor" | "c" | "base" | "pasta" | "pai" | "capa" | "src" | "href" | "status" | "mod" | "url" | "forma" | "titulo" | "nome_id"
                );
                if !codigo && !s.starts_with("data:") && t.len() < 200_000 {
                    t.push_str(s);
                    // Pedaços da mesma linha ("text") se emendam: negrito no meio não parte a palavra.
                    t.push(if chave == "text" { '\u{200b}' } else { '\n' });
                }
            }
            Value::Array(a) => a.iter().for_each(|x| anda(chave, x, t)),
            Value::Object(o) => {
                o.iter().for_each(|(k, x)| anda(k, x, t));
                if o.contains_key("content") {
                    t.push('\n');
                }
            }
            _ => {}
        }
    }
    corpo.iter().for_each(|(k, v)| anda(k, v, &mut t));
    (titulo, t.replace('\u{200b}', ""))
}

#[cfg(test)]
mod testes {
    use super::*;

    fn m(v: Value) -> Campos {
        v.as_object().unwrap().clone()
    }
    fn banco() -> Connection {
        let c = Connection::open_in_memory().unwrap();
        c.execute_batch("CREATE TABLE docs(colecao,id,corpo,apagado,entidade,remoto_id)").unwrap();
        c
    }

    #[test]
    fn ida_e_volta() {
        let c = banco();
        let nota = m(json!({"titulo":"Oi","tipo":"rapida","doc":[{"type":"paragraph"}],"props":{"a":1},"mod":"Hoje","nulo":null}));
        let r = para_remoto(&c, "note", &nota).unwrap();
        assert_eq!(r["kind"], "quick");
        let j = junta(&c, "note", &Campos::new(), &r, &Campos::new(), false).unwrap();
        assert!(j.conflitos.is_empty());
        assert!(igual(&Value::Object(j.corpo.clone()), &Value::Object(nota)), "{:?}", j.corpo);

        let obra = m(json!({"tipo":"manga","titulo":"X","status":"andamento","em":{"v":3,"p":88},"nota":4.7}));
        let r = para_remoto(&c, "media_entry", &obra).unwrap();
        assert_eq!((r["current_volume"].as_i64(), r["current_page"].as_i64()), (Some(3), Some(88)));
        let j = junta(&c, "media_entry", &Campos::new(), &r, &Campos::new(), false).unwrap();
        assert_eq!(Value::Object(j.corpo), Value::Object(obra));
    }

    #[test]
    fn junta_lados_diferentes_e_acusa_o_mesmo_campo() {
        let c = banco();
        let base = m(json!({"title":"A","color":"azul","custom_props":{"x":1,"y":1}}));
        let deles = m(json!({"title":"A","color":"rosa","custom_props":{"x":2}}));
        let meu = m(json!({"titulo":"B","cor":"azul","props":{"x":1,"y":1,"z":3}}));
        let j = junta(&c, "note", &base, &deles, &meu, false).unwrap();
        assert!(j.conflitos.is_empty(), "{:?}", j.conflitos);
        assert_eq!(Value::Object(j.corpo), json!({"titulo":"B","cor":"rosa","props":{"x":2,"z":3}}));

        let j = junta(&c, "note", &base, &m(json!({"title":"C","color":"azul","custom_props":{"x":1,"y":1}})), &meu, false).unwrap();
        assert_eq!(j.conflitos, ["title"]);
        assert_eq!(j.corpo["titulo"], "C");
    }

    #[test]
    fn remendo_apaga_chave() {
        let d = diferenca("note", &m(json!({"custom_props":{"a":1,"b":2}})), &m(json!({"custom_props":{"b":2,"c":3}})));
        assert_eq!(Value::Object(d), json!({"custom_props":{"a":null,"c":3}}));
    }

    #[test]
    fn texto_da_busca() {
        let (t, x) = texto(&m(json!({"titulo":"T","cor":"azul","doc":[{"type":"paragraph","content":[{"type":"text","text":"meio"},{"type":"text","text":"dia"}]}]})));
        assert_eq!((t.as_str(), x.trim()), ("T", "meiodia"));
    }
}
