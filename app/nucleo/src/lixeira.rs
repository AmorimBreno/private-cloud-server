//! A lixeira do servidor. A última lista fica guardada para quando não há
//! conexão, junto com o que saiu daqui e o servidor ainda não sabe.

use crate::api::tipos::*;
use crate::banco::{agora, grava_meta, meta};
use crate::erro::{erro, Erro, Res};
use crate::nos::{numero_do_tipo, tipo_do_numero, NO};
use crate::nucleo::{Aviso, Nucleo};
use crate::sincronia::de_data;
use crate::{fila, nomes};
use reqwest::Method;
use rusqlite::{params, Connection, OptionalExtension};
use serde_json::Value;
use std::collections::HashSet;
use std::time::{Duration, Instant};

const DIA: i64 = 24 * 3600 * 1000;
const DIAS_PADRAO: i32 = 30;
const TETO: usize = 500;
const ENTIDADES: [(&str, TipoLixo); 4] =
    [(NO, TipoLixo::Arquivo), ("note", TipoLixo::Nota), ("note_folder", TipoLixo::Caderno), ("note_database", TipoLixo::Tabela)];

fn entidade(t: TipoLixo) -> &'static str {
    ENTIDADES[t as usize].0
}
fn tipo(entidade: &str) -> Option<TipoLixo> {
    ENTIDADES.iter().find(|e| e.0 == entidade).map(|e| e.1)
}

fn guarda(t: &Connection, dias: Option<i64>, itens: &[Value]) -> Res<()> {
    t.execute("DELETE FROM lixeira", [])?;
    grava_meta(t, "lixeira_dias", dias.map(|d| d.to_string()).as_deref())?;
    let mut q = t.prepare("INSERT OR REPLACE INTO lixeira VALUES(?1,?2,?3,?4,?5,?6,?7,?8,?9)")?;
    for i in itens {
        let (Some(id), Some(tipo), Some(em)) = (i["id"].as_str(), i["entity_type"].as_str().and_then(tipo), de_data(i.get("deleted_at"))) else { continue };
        let nome = i["name"].as_str().unwrap_or("");
        let item = match tipo {
            TipoLixo::Arquivo if i["subtype"] == "folder" => TipoItem::Pasta,
            TipoLixo::Arquivo => nomes::tipo(nome),
            _ => TipoItem::Texto,
        };
        q.execute(params![
            id,
            tipo as i64,
            nome,
            numero_do_tipo(item),
            i["size_bytes"].as_i64().unwrap_or(0),
            em,
            de_data(i.get("expires_at")).unwrap_or(em + DIAS_PADRAO as i64 * DIA),
            i["original_location"].as_str().unwrap_or(""),
            i["blake3_hash"].as_str().filter(|_| i["has_preview"] == true)
        ])?;
    }
    t.execute("DELETE FROM estilos_apagados WHERE id NOT IN (SELECT id FROM lixeira)", [])?;
    Ok(())
}

/// O que foi para a lixeira aqui e ainda está na fila.
fn a_caminho(c: &Connection, dias: i32) -> Res<Vec<ItemLixeira>> {
    let mut q = c.prepare_cached(
        "SELECT f.entidade,f.entidade_id,f.criado_em,
           CAST(coalesce(n.nome,json_extract(d.corpo,'$.titulo'),json_extract(d.corpo,'$.nome'),'') AS TEXT),
           n.tipo,coalesce(n.tamanho,0),CASE WHEN n.com_previa=1 THEN n.hash END,(SELECT nome FROM nos WHERE id=n.pai),n.estilo
         FROM fila f LEFT JOIN nos n ON f.entidade='node' AND n.id=f.entidade_id
           LEFT JOIN docs d ON f.entidade<>'node' AND d.entidade=f.entidade AND d.remoto_id=f.entidade_id
         WHERE f.tipo='apagar' AND f.entidade<>'media_entry' AND NOT EXISTS(SELECT 1 FROM nos p WHERE p.id=n.pai AND p.apagado=1)",
    )?;
    let v = q.query_map([], |l| {
        let (tipo, em) = (tipo(&l.get::<_, String>(0)?).unwrap_or(TipoLixo::Arquivo), l.get(2)?);
        Ok(ItemLixeira {
            id: l.get(1)?,
            tipo,
            nome: l.get(3)?,
            item: l.get::<_, Option<i64>>(4)?.map_or(TipoItem::Texto, tipo_do_numero),
            tamanho: l.get(5)?,
            apagado_em: em,
            soma_em: em + dias as i64 * DIA,
            onde: l.get::<_, Option<String>>(7)?.unwrap_or_default(),
            hash: l.get(6)?,
            estilo: l.get(8)?,
        })
    })?;
    Ok(v.collect::<Result<_, _>>()?)
}

fn lista(c: &Connection, da_rede: bool) -> Res<ConteudoLixeira> {
    let dias = meta(c, "lixeira_dias")?.and_then(|d| d.parse().ok()).unwrap_or(DIAS_PADRAO);
    let mut q = c.prepare_cached("SELECT id,tipo,nome,item,tamanho,apagado_em,soma_em,onde,hash,coalesce((SELECT estilo FROM nos WHERE id=l.id),(SELECT estilo FROM estilos_apagados WHERE id=l.id)) FROM lixeira l")?;
    let mut itens = q
        .query_map([], |l| {
            Ok(ItemLixeira {
                id: l.get(0)?,
                tipo: ENTIDADES[(l.get::<_, i64>(1)? as usize).min(3)].1,
                nome: l.get(2)?,
                item: tipo_do_numero(l.get(3)?),
                tamanho: l.get(4)?,
                apagado_em: l.get(5)?,
                soma_em: l.get(6)?,
                onde: l.get(7)?,
                hash: l.get(8)?,
                estilo: l.get(9)?,
            })
        })?
        .collect::<Result<Vec<_>, _>>()?;
    let ja: HashSet<String> = itens.iter().map(|i| i.id.clone()).collect();
    itens.extend(a_caminho(c, dias)?.into_iter().filter(|i| !ja.contains(&i.id)));
    itens.sort_by_key(|i| std::cmp::Reverse(i.apagado_em));
    Ok(ConteudoLixeira { bytes: itens.iter().map(|i| i.tamanho).sum(), itens, dias, da_rede })
}

/// O hash da prévia de um item que está na lixeira.
pub fn previa(c: &Connection, id: &str) -> Res<Option<String>> {
    Ok(c.prepare_cached(
        "SELECT hash FROM lixeira WHERE id=?1 AND hash IS NOT NULL AND NOT EXISTS(SELECT 1 FROM nos WHERE id=?1 AND apagado=0)
         UNION ALL SELECT hash FROM nos WHERE id=?1 AND apagado=1 AND com_previa=1 AND hash IS NOT NULL LIMIT 1",
    )?
    .query_row([id], |l| l.get(0))
    .optional()?)
}

impl Nucleo {
    /// O servidor dá no máximo `TETO` por pedido e não tem página seguinte. Quando
    /// enche, pede cada tipo sozinho: vão até `TETO` de cada um.
    async fn lixeira_do_servidor(&self) -> Res<(Option<i64>, Vec<Value>)> {
        let pede = async |tipo: &str| -> Res<(Option<i64>, Vec<Value>)> {
            let mut v = self.cliente.json(Method::GET, &format!("/api/v1/trash?type={tipo}&limit={TETO}"), None).await?;
            let itens = v["items"].as_array_mut().map(std::mem::take).unwrap_or_default();
            Ok((v["retention_days"].as_i64(), itens))
        };
        let (dias, mut itens) = pede("all").await?;
        if itens.len() >= TETO {
            itens.clear();
            for (e, _) in ENTIDADES {
                itens.extend(pede(e).await?.1);
            }
        }
        Ok((dias, itens))
    }

    pub async fn lixeira(&self) -> Res<ConteudoLixeira> {
        let da_rede = match self.lixeira_do_servidor().await {
            Ok((dias, itens)) => {
                self.banco.escreve(move |t| guarda(t, dias, &itens)).await?;
                true
            }
            Err(e) if matches!(e.codigo, CodigoErro::SemConexao | CodigoErro::SemConta) => false,
            Err(e) if e.codigo == CodigoErro::NaoEncontrado => return erro(CodigoErro::NaoSuportado, "Este servidor é antigo e ainda não tem lixeira."),
            Err(e) => return Err(e),
        };
        self.banco.le(move |c| lista(c, da_rede)).await
    }

    /// O servidor só devolve o que ele já sabe que foi apagado: espera a fila contar.
    async fn conta_apagados(&self, ids: Vec<String>) -> Res<()> {
        let conectado = self.estado().conexao == Conexao::Conectado;
        let prazo = Instant::now() + Duration::from_secs(if conectado { 15 } else { 4 });
        let mut volta = 0;
        loop {
            let v = ids.clone();
            let falta = self
                .banco
                .le(move |c| {
                    for id in &v {
                        for (e, _) in ENTIDADES {
                            if fila::tem(c, e, id, fila::APAGAR)? {
                                return Ok(true);
                            }
                        }
                    }
                    Ok(false)
                })
                .await?;
            if !falta {
                return Ok(());
            }
            if Instant::now() > prazo {
                return Err(Erro::sem_conexao());
            }
            if volta % 20 == 0 {
                self.ja.notify_one();
            }
            volta += 1;
            tokio::time::sleep(Duration::from_millis(50)).await;
        }
    }

    /// Termina com o que voltou já neste aparelho: dá para mexer nele em seguida.
    pub async fn restaura_lixo(&self, itens: Vec<AlvoLixeira>) -> Res<ResultadoLixeira> {
        let r = self.mexe_no_lixo(itens, true).await?;
        let prazo = Instant::now() + Duration::from_secs(10);
        while Instant::now() < prazo {
            let v = r.feitos.clone();
            let falta = self
                .banco
                .le(move |c| {
                    let mut q = c.prepare_cached("SELECT EXISTS(SELECT 1 FROM nos WHERE id=?1 AND apagado=0) OR EXISTS(SELECT 1 FROM docs WHERE entidade IN ('note','note_folder','note_database') AND remoto_id=?1 AND apagado=0)")?;
                    for id in &v {
                        if !q.query_row([id], |l| l.get::<_, bool>(0))? {
                            return Ok(true);
                        }
                    }
                    Ok(false)
                })
                .await?;
            if !falta {
                break;
            }
            tokio::time::sleep(Duration::from_millis(40)).await;
        }
        Ok(r)
    }
    pub async fn exclui_lixo(&self, itens: Vec<AlvoLixeira>) -> Res<ResultadoLixeira> {
        self.mexe_no_lixo(itens, false).await
    }

    async fn mexe_no_lixo(&self, mut itens: Vec<AlvoLixeira>, restaura: bool) -> Res<ResultadoLixeira> {
        self.conta_apagados(itens.iter().map(|i| i.id.clone()).collect()).await?;
        // Quem guarda outros volta primeiro: o que estava dentro acha o seu lugar.
        let em: std::collections::HashMap<String, i64> = self
            .banco
            .le(|c| Ok(c.prepare("SELECT id,apagado_em FROM lixeira")?.query_map([], |l| Ok((l.get(0)?, l.get(1)?)))?.collect::<Result<_, _>>()?))
            .await?;
        itens.sort_by_key(|i| (i.tipo == TipoLixo::Nota, std::cmp::Reverse(em.get(&i.id).copied().unwrap_or_else(agora))));
        let (mut r, mut caiu, mut trouxe) = (ResultadoLixeira::default(), None::<Erro>, HashSet::new());
        for i in itens {
            if let Some(e) = &caiu {
                r.falhas.push(Falha { id: i.id, erro: e.clone() });
                continue;
            }
            let rota = format!("/api/v1/trash/{}/{}", entidade(i.tipo), i.id);
            let v = if restaura {
                self.cliente.json(Method::POST, &format!("{rota}/restore"), None).await
            } else {
                self.cliente.json(Method::DELETE, &rota, None).await
            };
            match v {
                Ok(_) => {
                    trouxe.insert(i.tipo as u8);
                    r.feitos.push(i.id);
                }
                Err(e) if matches!(e.codigo, CodigoErro::SemConexao | CodigoErro::SemConta) => {
                    if r.feitos.is_empty() && r.falhas.is_empty() {
                        return Err(e);
                    }
                    r.falhas.push(Falha { id: i.id, erro: e.clone() });
                    caiu = Some(e);
                }
                // Já não estava lá: excluído é excluído, e o que voltou pode ter vindo com a tabela ou o caderno dele.
                Err(e) if e.codigo == CodigoErro::NaoEncontrado => {
                    let veio_junto = match i.tipo {
                        TipoLixo::Nota => trouxe.contains(&(TipoLixo::Tabela as u8)),
                        t => t == TipoLixo::Caderno && trouxe.contains(&(t as u8)),
                    };
                    if !restaura || veio_junto {
                        r.feitos.push(i.id);
                    } else {
                        r.falhas.push(Falha { id: i.id, erro: Erro::novo(CodigoErro::NaoEncontrado, "Este item não está mais na lixeira.") });
                    }
                }
                Err(e) => r.falhas.push(Falha { id: i.id, erro: e }),
            }
        }
        let feitos = r.feitos.clone();
        self.banco
            .escreve(move |t| {
                for id in feitos {
                    t.prepare_cached("DELETE FROM lixeira WHERE id=?1")?.execute([id])?;
                }
                Ok(())
            })
            .await?;
        self.avisa(Aviso::Lixeira);
        self.ja.notify_one();
        Ok(r)
    }

    pub async fn esvazia_lixeira(&self) -> Res<()> {
        let ids = self.banco.le(|c| a_caminho(c, 0)).await?.into_iter().map(|i| i.id).collect();
        self.conta_apagados(ids).await?;
        self.cliente.json(Method::DELETE, "/api/v1/trash", None).await?;
        self.banco.escreve(|t| Ok(t.execute("DELETE FROM lixeira", [])?)).await?;
        self.avisa(Aviso::Lixeira);
        self.ja.notify_one();
        Ok(())
    }
}
