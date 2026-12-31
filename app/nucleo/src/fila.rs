//! A fila durável do que falta contar ao servidor.
//!
//! Uma linha diz *o que* está sujo, não *o que mudou*: o conteúdo só é
//! calculado na hora do primeiro envio e fica congelado nela (`estado='indo'`)
//! com o mesmo `op_id`. Se o app cair no meio, a mesma operação é repetida
//! igual e o servidor a reconhece.

use crate::api::tipos::MudancaPendente;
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
    let mut q = c.prepare_cached("SELECT op_id,descricao,criado_em,tentativas,erro FROM fila ORDER BY seq LIMIT 1000")?;
    let v = q.query_map([], |l| {
        Ok(MudancaPendente { id: l.get(0)?, descricao: l.get(1)?, em: l.get(2)?, tentativas: l.get(3)?, erro: l.get(4)? })
    })?;
    Ok(v.collect::<Result<_, _>>()?)
}
