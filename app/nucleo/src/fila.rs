//! A fila durável do que falta contar ao servidor.
//!
//! Uma linha diz *o que* está sujo, não *o que mudou*: o conteúdo só é
//! calculado na hora do primeiro envio e fica congelado nela (`estado='indo'`)
//! com o mesmo `op_id`. Se o app cair no meio, a mesma operação é repetida
//! igual e o servidor a reconhece.

use crate::api::tipos::{AcaoPendente, MudancaPendente};
use crate::banco::agora;
use crate::erro::Res;
use rusqlite::{params, Connection, OptionalExtension};
use uuid::Uuid;

pub const GRAVAR: &str = "gravar";
pub const APAGAR: &str = "apagar";
pub const COPIAR: &str = "copiar";
pub const ENVIAR: &str = "enviar";

/// Põe na fila se ainda não houver uma linha igual esperando. `fim` leva a que
/// já existe para o fim: usado quando ela passou a depender de algo mais novo.
pub fn poe(c: &Connection, tipo: &str, entidade: &str, id: &str, descricao: &str, fim: bool) -> Res<()> {
    let ja: Option<i64> = c
        .prepare_cached("SELECT seq FROM fila WHERE entidade=?1 AND entidade_id=?2 AND tipo=?3 AND estado<>'indo'")?
        .query_row([entidade, id, tipo], |l| l.get(0))
        .optional()?;
    if let Some(seq) = ja {
        if !fim {
            c.prepare_cached("UPDATE fila SET estado='espera', erro=NULL, descricao=?2 WHERE seq=?1")?.execute(params![seq, descricao])?;
            return Ok(());
        }
        tira(c, seq)?;
    }
    c.prepare_cached("INSERT INTO fila(op_id,tipo,entidade,entidade_id,descricao,criado_em) VALUES(?1,?2,?3,?4,?5,?6)")?
        .execute(params![Uuid::now_v7().to_string(), tipo, entidade, id, descricao, agora()])?;
    Ok(())
}

/// Volta a esperar com um `op_id` novo: o conteúdo vai ser refeito, e o servidor
/// responderia ao antigo sem olhar o que mudou.
pub fn descongela(c: &Connection, seq: i64, tentativas: i64, erro: Option<&str>) -> Res<()> {
    c.prepare_cached(
        "UPDATE fila SET estado=CASE WHEN tentativas<?2 THEN 'espera' ELSE 'recusada' END, op_id=?4, corpo=NULL, base=NULL, erro=?3 WHERE seq=?1",
    )?
    .execute(params![seq, tentativas, erro, Uuid::now_v7().to_string()])?;
    Ok(())
}

/// Dá outra chance ao que foi recusado, com `op_id` novo pelo mesmo motivo.
pub fn tenta_de_novo(c: &Connection) -> Res<()> {
    let v = c.prepare_cached("SELECT seq FROM fila WHERE estado='recusada'")?.query_map([], |l| l.get(0))?.collect::<Result<Vec<i64>, _>>()?;
    for seq in v {
        c.prepare_cached("UPDATE fila SET estado='espera',tentativas=0,erro=NULL,corpo=NULL,base=NULL,op_id=?2 WHERE seq=?1")?.execute(params![seq, Uuid::now_v7().to_string()])?;
    }
    Ok(())
}

pub fn tira(c: &Connection, seq: i64) -> Res<()> {
    c.prepare_cached("DELETE FROM fila WHERE seq=?1")?.execute([seq])?;
    Ok(())
}

/// Tira tudo que ainda não saiu sobre este alvo. Diz se sobrou algo no ar.
pub fn esquece(c: &Connection, entidade: &str, id: &str) -> Res<bool> {
    c.prepare_cached("DELETE FROM fila WHERE entidade=?1 AND entidade_id=?2 AND estado<>'indo'")?.execute([entidade, id])?;
    pendente(c, entidade, id)
}

pub fn esquece_tipo(c: &Connection, no: &str, tipo: &str) -> Res<()> {
    c.prepare_cached("DELETE FROM fila WHERE entidade='node' AND entidade_id=?1 AND tipo=?2")?.execute([no, tipo])?;
    Ok(())
}

pub fn pendente(c: &Connection, entidade: &str, id: &str) -> Res<bool> {
    Ok(c.prepare_cached("SELECT EXISTS(SELECT 1 FROM fila WHERE entidade=?1 AND entidade_id=?2)")?.query_row([entidade, id], |l| l.get(0))?)
}

pub fn tem(c: &Connection, entidade: &str, id: &str, tipo: &str) -> Res<bool> {
    Ok(c.prepare_cached("SELECT EXISTS(SELECT 1 FROM fila WHERE entidade=?1 AND entidade_id=?2 AND tipo=?3)")?
        .query_row([entidade, id, tipo], |l| l.get(0))?)
}

pub fn lista(c: &Connection) -> Res<Vec<MudancaPendente>> {
    // A ação sai da comparação com o que o servidor tem: uma linha pode juntar
    // várias mudanças, e o que foi pedido por último pode já ter sido desfeito.
    let mut q = c.prepare_cached(
        "SELECT f.op_id,f.descricao,f.criado_em,f.tentativas,f.erro,f.tipo,
           coalesce(n.remoto,d.remoto) IS NULL,
           n.id IS NOT NULL AND n.pai<>coalesce(json_extract(n.remoto,'$.parent_id'),''),
           n.id IS NOT NULL AND n.nome<>coalesce(json_extract(n.remoto,'$.name'),''),
           CAST(coalesce(n.nome,json_extract(d.corpo,'$.titulo'),json_extract(d.corpo,'$.nome'),'') AS TEXT),
           CASE WHEN n.id IS NOT NULL THEN (SELECT nome FROM nos WHERE id=n.pai)
             ELSE (SELECT CAST(json_extract(corpo,'$.nome') AS TEXT) FROM docs WHERE apagado=0 AND
               (colecao='tabelas' AND id=json_extract(d.corpo,'$.base') OR colecao='pastas' AND id=coalesce(json_extract(d.corpo,'$.pasta'),json_extract(d.corpo,'$.pai')))
               ORDER BY colecao DESC LIMIT 1) END
         FROM fila f LEFT JOIN nos n ON f.entidade='node' AND n.id=f.entidade_id
           LEFT JOIN docs d ON f.entidade<>'node' AND d.entidade=f.entidade AND d.remoto_id=f.entidade_id
         ORDER BY f.seq LIMIT 1000",
    )?;
    let v = q.query_map([], |l| {
        let tipo: String = l.get(5)?;
        let acao = match tipo.as_str() {
            ENVIAR => AcaoPendente::Envia,
            COPIAR => AcaoPendente::Copia,
            APAGAR => AcaoPendente::Apaga,
            _ if l.get(6)? => AcaoPendente::Cria,
            _ if l.get(7)? => AcaoPendente::Move,
            _ if l.get(8)? => AcaoPendente::Renomeia,
            _ => AcaoPendente::Grava,
        };
        let onde: Option<String> = l.get(10)?;
        Ok(MudancaPendente {
            id: l.get(0)?,
            acao,
            nome: l.get::<_, String>(9)?.trim().to_string(),
            onde: if acao == AcaoPendente::Apaga { "Lixeira".into() } else { onde.unwrap_or_default() },
            descricao: l.get(1)?,
            em: l.get(2)?,
            tentativas: l.get(3)?,
            erro: l.get(4)?,
        })
    })?;
    Ok(v.collect::<Result<_, _>>()?)
}
