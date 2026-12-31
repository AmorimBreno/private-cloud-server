//! Arquivos do servidor guardados neste aparelho. Ficam os mais vistos: o peso
//! junta frequência e recência, e cada visita vale metade depois de uma semana.

use crate::banco::agora;
use crate::erro::Res;
use rusqlite::{params, Connection, OptionalExtension};
use std::path::{Path, PathBuf};

pub const LIMITE_PADRAO: i64 = 5 << 30;
const MEIA_VIDA: f64 = 7.0 * 24.0 * 3600.0 * 1000.0;

/// Em vez de recalcular todos com o passar do tempo, guarda um número que só
/// muda na visita e já sai na ordem certa.
pub fn peso(antes: Option<f64>, em: i64) -> f64 {
    let t = em as f64 / MEIA_VIDA;
    t + (antes.map_or(0.0, |p| (p - t).exp2()) + 1.0).log2()
}

pub fn mudado(p: &Path) -> Option<(i64, i64)> {
    let m = std::fs::metadata(p).ok()?;
    let t = m.modified().ok()?.duration_since(std::time::UNIX_EPOCH).ok()?;
    Some((t.as_millis() as i64, m.len() as i64))
}

/// `fixados` guarda o que a pessoa escolheu; isto dá tudo o que fica por causa
/// disso, com o que está dentro das pastas.
pub const SOB_FIXADOS: &str = "WITH RECURSIVE sob(id) AS (
  SELECT f.no FROM fixados f JOIN nos n ON n.id=f.no WHERE n.apagado=0
  UNION SELECT n.id FROM nos n JOIN sob ON n.pai=sob.id WHERE n.apagado=0 AND n.anexo=0)";

/// A pasta fixada que faz este item ficar, se não for ele mesmo.
pub fn fixado_por(c: &Connection, no: &str) -> Res<Option<String>> {
    Ok(c.prepare_cached(
        "WITH RECURSIVE acima(id) AS (SELECT pai FROM nos WHERE id=?1 UNION SELECT n.pai FROM nos n JOIN acima ON n.id=acima.id)
         SELECT n.nome FROM acima JOIN fixados f ON f.no=acima.id JOIN nos n ON n.id=f.no WHERE n.apagado=0 LIMIT 1",
    )?
    .query_row([no], |l| l.get(0))
    .optional()?)
}

/// Itens entram e saem das pastas fixadas: põe a marca do cache em dia.
pub fn reve_fixados(c: &Connection) -> Res<()> {
    c.prepare_cached(&format!("{SOB_FIXADOS} UPDATE cache SET fixado=(no IN (SELECT id FROM sob)) WHERE fixado<>(no IN (SELECT id FROM sob))"))?.execute([])?;
    Ok(())
}

pub fn guarda(c: &Connection, no: &str, caminho: &str, hash: Option<&str>) -> Res<()> {
    let Some((quando, tamanho)) = mudado(Path::new(caminho)) else { return Ok(()) };
    let antes: Option<f64> = c.query_row("SELECT peso FROM cache WHERE no=?1", [no], |l| l.get(0)).optional()?;
    c.execute(
        "INSERT OR REPLACE INTO cache(no,caminho,tamanho,hash,peso,fixado,mudado)
         VALUES(?1,?2,?3,?4,?5,EXISTS(SELECT 1 FROM fixados WHERE no=?1) OR ?7,?6)",
        params![no, caminho, tamanho, hash, peso(antes, agora()), quando, fixado_por(c, no)?.is_some()],
    )?;
    Ok(())
}

pub fn visita(c: &Connection, no: &str) -> Res<()> {
    let antes: Option<f64> = c.query_row("SELECT peso FROM cache WHERE no=?1", [no], |l| l.get(0)).optional()?;
    if let Some(a) = antes {
        c.execute("UPDATE cache SET peso=?2 WHERE no=?1", params![no, peso(Some(a), agora())])?;
    }
    Ok(())
}

/// Tira do banco e devolve o que apagar do disco.
pub fn solta(c: &Connection, nos: &[String]) -> Res<Vec<PathBuf>> {
    let mut v = vec![];
    for no in nos {
        v.extend(c.prepare_cached("DELETE FROM cache WHERE no=?1 RETURNING caminho")?.query_row([no], |l| l.get::<_, String>(0)).optional()?.map(PathBuf::from));
    }
    Ok(v)
}

/// Solta os de menor peso até caber em `limite`. Fixado e o que espera envio
/// não saem; arquivo que outro programa mudou e ainda não subiu também
/// não.
pub fn apara(c: &Connection, limite: i64) -> Res<Vec<PathBuf>> {
    reve_fixados(c)?;
    let mut total: i64 = c.query_row("SELECT coalesce(sum(tamanho),0) FROM cache WHERE fixado=0", [], |l| l.get(0))?;
    if total <= limite {
        return Ok(vec![]);
    }
    let saem = {
        let mut q = c.prepare("SELECT no,caminho,tamanho,mudado FROM cache WHERE fixado=0 AND no NOT IN (SELECT id FROM nos WHERE conteudo_meu=1) ORDER BY peso")?;
        let mut l = q.query([])?;
        let mut v = vec![];
        while total > limite {
            let Some(x) = l.next()? else { break };
            let (no, caminho, tamanho, quando): (String, String, i64, Option<i64>) = (x.get(0)?, x.get(1)?, x.get(2)?, x.get(3)?);
            if mudado(Path::new(&caminho)).is_some_and(|m| (Some(m.0), m.1) != (quando, tamanho)) {
                continue;
            }
            total -= tamanho;
            v.push(no);
        }
        v
    };
    solta(c, &saem)
}

/// Apaga os arquivos e as pastas que ficarem vazias em volta deles.
pub fn apaga_do_disco(v: Vec<PathBuf>) {
    for p in v {
        let _ = std::fs::remove_file(&p);
        p.parent().map(std::fs::remove_dir);
    }
}

#[cfg(test)]
mod testes {
    use super::*;

    #[test]
    fn pesa_frequencia_e_recencia() {
        const DIA: i64 = 24 * 3600 * 1000;
        let visitas = |v: &[i64]| v.iter().fold(None, |p, d| Some(peso(p, d * DIA))).unwrap();
        assert!(visitas(&[10, 11, 12]) > visitas(&[12]));
        assert!(visitas(&[1, 1, 1, 1]) < visitas(&[30]), "muito visto há um mês perde para o de hoje");
        assert!(visitas(&[20, 21, 22, 23]) > visitas(&[25]), "muito visto há pouco ganha de uma visita só");
    }
}
