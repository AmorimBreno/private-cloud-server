//! Notas, obras, eventos e ajustes: documentos livres, gravados aqui primeiro.

use crate::api::tipos::{Documento, MudancaDocumento};
use crate::banco::agora;
use crate::erro::{erro, CodigoErro, Res};
use crate::nomes::plano;
use crate::traducao::{self, Campos};
use crate::fila;
use rusqlite::{params, params_from_iter, Connection, OptionalExtension, Row};
use serde_json::Value;

const COLUNAS: &str = "d.colecao,d.id,d.corpo,d.versao,d.mudado_em,d.conflito_de,
  d.entidade IS NOT NULL AND EXISTS(SELECT 1 FROM fila f WHERE f.entidade=d.entidade AND f.entidade_id=d.remoto_id)";

fn linha(l: &Row) -> rusqlite::Result<Documento> {
    Ok(Documento {
        colecao: l.get(0)?,
        id: l.get(1)?,
        corpo: l.get(2)?,
        versao: l.get(3)?,
        mudado_em: l.get(4)?,
        conflito_de: l.get(5)?,
        pendente: l.get(6)?,
    })
}

pub fn le(c: &Connection, colecao: &str, id: &str) -> Res<Option<Documento>> {
    let q = format!("SELECT {COLUNAS} FROM docs d WHERE colecao=?1 AND id=?2 AND apagado=0");
    Ok(c.prepare_cached(&q)?.query_row([colecao, id], linha).optional()?)
}

pub fn lista(c: &Connection, colecao: &str, limite: i32, depois_de: Option<&str>) -> Res<Vec<Documento>> {
    let marco: Option<(i64, i64)> = match depois_de {
        Some(id) => c.prepare_cached("SELECT mudado_em,n FROM docs WHERE colecao=?1 AND id=?2")?.query_row([colecao, id], |l| Ok((l.get(0)?, l.get(1)?))).optional()?,
        None => None,
    };
    let (em, n) = marco.unwrap_or((i64::MAX, i64::MAX));
    let q = format!("SELECT {COLUNAS} FROM docs d WHERE colecao=?1 AND apagado=0 AND (mudado_em,n)<(?2,?3) ORDER BY mudado_em DESC,n DESC LIMIT ?4");
    let mut q = c.prepare_cached(&q)?;
    let v = q.query_map(params![colecao, em, n, limite.max(0)], linha)?;
    Ok(v.collect::<Result<_, _>>()?)
}

pub fn busca(c: &Connection, texto: &str, colecoes: &[String], limite: i32) -> Res<Vec<Documento>> {
    let t = plano(texto);
    let palavras: Vec<_> = t.split(|x: char| !x.is_alphanumeric()).filter(|p| !p.is_empty()).map(|p| format!("\"{p}\"*")).collect();
    if palavras.is_empty() {
        return Ok(vec![]);
    }
    let filtro = if colecoes.is_empty() { String::new() } else { format!("AND d.colecao IN ({})", vec!["?"; colecoes.len()].join(",")) };
    let q = format!(
        "SELECT {COLUNAS} FROM docs_busca b JOIN docs d ON d.n=b.rowid WHERE docs_busca MATCH ? {filtro} AND d.apagado=0
         ORDER BY bm25(docs_busca,8.0,1.0), d.mudado_em DESC LIMIT {}",
        limite.max(0)
    );
    let busca = palavras.join(" ");
    let mut q = c.prepare_cached(&q)?;
    let v = q.query_map(params_from_iter(std::iter::once(&busca).chain(colecoes)), linha)?;
    Ok(v.collect::<Result<_, _>>()?)
}

/// Grava sem pôr na fila: para o que veio do servidor.
pub fn escreve(c: &Connection, colecao: &str, id: &str, corpo: &Campos, conflito_de: Option<&str>) -> Res<()> {
    let entidade = traducao::entidade(colecao);
    let remoto_id = entidade.map(|_| traducao::id_remoto(colecao, id));
    let n: i64 = c
        .prepare_cached(
            "INSERT INTO docs(colecao,id,corpo,mudado_em,entidade,remoto_id,conflito_de) VALUES(?1,?2,?3,?4,?5,?6,?7)
             ON CONFLICT(colecao,id) DO UPDATE SET corpo=excluded.corpo, versao=versao+1, apagado=0,
               mudado_em=max(excluded.mudado_em, mudado_em+1) RETURNING n",
        )?
        .query_row(params![colecao, id, serde_json::to_string(corpo)?, agora(), entidade, remoto_id, conflito_de], |l| l.get(0))?;
    let (titulo, texto) = traducao::texto(corpo);
    c.prepare_cached("DELETE FROM docs_busca WHERE rowid=?1")?.execute([n])?;
    c.prepare_cached("INSERT INTO docs_busca(rowid,titulo,texto) VALUES(?1,?2,?3)")?.execute(params![n, titulo, texto])?;
    Ok(())
}

pub fn some(c: &Connection, colecao: &str, id: &str) -> Res<()> {
    let n: Option<i64> =
        c.prepare_cached("UPDATE docs SET apagado=1 WHERE colecao=?1 AND id=?2 AND apagado=0 RETURNING n")?.query_row([colecao, id], |l| l.get(0)).optional()?;
    if let Some(n) = n {
        c.prepare_cached("DELETE FROM docs_busca WHERE rowid=?1")?.execute([n])?;
    }
    Ok(())
}

pub fn grava(c: &Connection, colecao: &str, id: &str, corpo: &str, conflito_de: Option<&str>) -> Res<Documento> {
    if colecao.is_empty() || id.is_empty() {
        return erro(CodigoErro::Recusado, "Documento sem coleção ou sem id.");
    }
    let Value::Object(campos) = serde_json::from_str::<Value>(corpo)? else {
        return erro(CodigoErro::Recusado, "Um documento precisa ser um objeto.");
    };
    escreve(c, colecao, id, &campos, conflito_de)?;
    suja(c, colecao, id, &campos)?;
    Ok(le(c, colecao, id)?.expect("acabou de ser gravado"))
}

/// Avisa a fila de que este documento tem novidade.
pub fn suja(c: &Connection, colecao: &str, id: &str, campos: &Campos) -> Res<()> {
    let Some(entidade) = traducao::entidade(colecao) else { return Ok(()) };
    let remoto = traducao::id_remoto(colecao, id);
    let nome = campos.get("titulo").or(campos.get("nome")).and_then(Value::as_str).unwrap_or("").trim();
    let que = match entidade {
        "note" if colecao == "eventos" => "evento",
        "note" => "nota",
        "note_folder" => "pasta de notas",
        "note_database" => "tabela",
        _ => "obra",
    };
    let descricao = if nome.is_empty() { format!("Gravar {que}") } else { format!("Gravar {que} {nome}") };
    // Gravar de novo desfaz um apagar que ainda não saiu.
    c.prepare_cached("DELETE FROM fila WHERE entidade=?1 AND entidade_id=?2 AND tipo='apagar' AND estado<>'indo'")?.execute([entidade, &remoto])?;
    fila::poe(c, fila::GRAVAR, entidade, &remoto, &descricao, false)
}

pub fn apaga(c: &Connection, colecao: &str, id: &str) -> Res<()> {
    some(c, colecao, id)?;
    if let Some(entidade) = traducao::entidade(colecao) {
        let remoto = traducao::id_remoto(colecao, id);
        let no_ar = fila::esquece(c, entidade, &remoto)?;
        let subiu: bool = c
            .prepare_cached("SELECT EXISTS(SELECT 1 FROM docs WHERE colecao=?1 AND id=?2 AND remoto IS NOT NULL AND remoto_apagado=0)")?
            .query_row([colecao, id], |l| l.get(0))?;
        if no_ar || subiu {
            let nome: Option<String> = c
                .prepare_cached("SELECT CAST(coalesce(json_extract(corpo,'$.titulo'),json_extract(corpo,'$.nome')) AS TEXT) FROM docs WHERE colecao=?1 AND id=?2")?
                .query_row([colecao, id], |l| l.get(0))?;
            return fila::poe(c, fila::APAGAR, entidade, &remoto, format!("Apagar {}", nome.unwrap_or_default()).trim(), false);
        }
    }
    c.prepare_cached("DELETE FROM docs WHERE colecao=?1 AND id=?2")?.execute([colecao, id])?;
    Ok(())
}

pub fn lote(c: &Connection, mudancas: &[MudancaDocumento]) -> Res<()> {
    for m in mudancas {
        match &m.corpo {
            Some(corpo) => drop(grava(c, &m.colecao, &m.id, corpo, None)?),
            None => apaga(c, &m.colecao, &m.id)?,
        }
    }
    Ok(())
}
