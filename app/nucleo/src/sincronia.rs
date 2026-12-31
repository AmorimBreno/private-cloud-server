//! Leva a fila ao servidor e traz o que mudou lá. Uma volta: repete o que
//! ficou no ar, puxa, empurra, até não sobrar nada.

use crate::api::tipos::*;
use crate::banco::{agora, grava_meta, meta};
use crate::erro::{erro, Erro, Res};
use crate::nos::{self, FONTE, NO};
use crate::nucleo::{Aviso, Nucleo};
use crate::traducao::{self, Campos};
use crate::{cache, documentos, fila, transferencias};
use reqwest::Method;
use rusqlite::{params, Connection, OptionalExtension};
use serde_json::{json, Value};
use std::collections::{HashMap, HashSet};
use std::path::PathBuf;
use std::sync::{Arc, Weak};
use std::time::Duration;
use uuid::Uuid;

const ESQUEMA: i32 = 2;
const LOTE: usize = 100;
const LOTE_BYTES: usize = 4 << 20;
const TENTATIVAS: i64 = 4;
const PASSEIO: Duration = Duration::from_secs(20);
/// Junta as teclas de quem está escrevendo em um envio só.
const RAJADA: Duration = Duration::from_millis(700);

/// O que uma leva de eventos mexeu, para avisar as telas depois de gravar.
#[derive(Default)]
pub(crate) struct Mexeu {
    docs: HashMap<String, Vec<String>>,
    pub pastas: HashSet<String>,
    faltam: Vec<(String, String)>,
    pub lixo: Vec<PathBuf>,
    /// Algo entrou ou saiu da lixeira.
    pub lixeira: bool,
}
impl Mexeu {
    fn doc(&mut self, colecao: &str, id: &str) {
        self.docs.entry(colecao.into()).or_default().push(id.into());
    }
    fn junta(&mut self, mais: Mexeu) {
        for (c, ids) in mais.docs {
            self.docs.entry(c).or_default().extend(ids);
        }
        self.pastas.extend(mais.pastas);
        self.faltam.extend(mais.faltam);
        self.lixo.extend(mais.lixo);
        self.lixeira |= mais.lixeira;
    }
}

/// Quem mudou o lado do servidor, e quando.
#[derive(Default, Clone)]
pub(crate) struct Deles {
    pub em: Option<i64>,
    pub aparelho: Option<String>,
    /// Só o id: o nome é procurado depois, na lista de aparelhos.
    pub aparelho_id: Option<String>,
}

struct Pronta {
    seq: i64,
    op: Value,
}
enum Lote {
    Nada,
    Ops(Vec<Pronta>),
    Copiar { seq: i64, no: String, de: String, para: Option<String>, nome: String, repetida: bool },
}

pub fn data(ms: i64) -> String {
    chrono::DateTime::from_timestamp_millis(ms).unwrap_or_default().to_rfc3339()
}
pub(crate) fn de_data(v: Option<&Value>) -> Option<i64> {
    Some(chrono::DateTime::parse_from_rfc3339(v?.as_str()?).ok()?.timestamp_millis())
}
fn campos(s: Option<String>) -> Campos {
    s.and_then(|s| serde_json::from_str(&s).ok()).unwrap_or_default()
}
fn texto<'a>(m: &'a Campos, k: &str) -> Option<&'a str> {
    m.get(k)?.as_str()
}

pub async fn trabalha(eu: Weak<Nucleo>) {
    let mut falhas = 0u32;
    loop {
        let Some(n) = eu.upgrade() else { return };
        let fim = n.fim.clone();
        let _ = n.cata_editados().await;
        let r = tokio::select! {
            _ = fim.cancelled() => return,
            r = n.volta() => r,
        };
        let mut espera = PASSEIO;
        let (conexao, falha) = match r {
            Ok(false) => (Conexao::SemConta, None),
            Ok(true) => (Conexao::Conectado, None),
            Err(e) => match e.codigo {
                CodigoErro::SemConta => (Conexao::SemConta, Some(e)),
                CodigoErro::SemConexao => (Conexao::Desconectado, None),
                _ => (Conexao::Conectado, Some(e)),
            },
        };
        if conexao == Conexao::Desconectado || falha.is_some() {
            falhas = (falhas + 1).min(6);
            espera = Duration::from_millis((500u64 << falhas).min(30_000) + (agora() % 400) as u64);
        } else {
            falhas = 0;
        }
        n.conta_estado(|e| {
            e.conexao = conexao;
            e.trabalhando = false;
            e.erro = falha;
            if conexao == Conexao::Conectado {
                e.ultima_vez = Some(agora());
            }
        })
        .await;
        n.conta_mudou();
        let prazo = tokio::time::Instant::now() + espera;
        let (ja, novidade) = (n.ja.clone(), n.novidade.clone());
        drop(n);
        loop {
            tokio::select! {
                _ = fim.cancelled() => return,
                _ = ja.notified() => { falhas = 0; break }
                _ = tokio::time::sleep_until(prazo) => break,
                _ = novidade.notified() => {
                    let Some(n) = eu.upgrade() else { return };
                    n.conta_estado(|_| ()).await;
                    // Sem rede, mudança nova não antecipa a próxima tentativa.
                    if falhas == 0 && conexao == Conexao::Conectado {
                        drop(n);
                        tokio::time::sleep(RAJADA).await;
                        break;
                    }
                }
            }
        }
    }
}

impl Nucleo {
    /// Atualiza o estado que a tela vê e avisa se mudou.
    pub async fn conta_estado(&self, f: impl FnOnce(&mut EstadoSincronia)) {
        let c = self
            .banco
            .le(|c| {
                Ok(c.query_row(
                    "SELECT (SELECT count(*) FROM fila WHERE estado<>'recusada'),(SELECT count(*) FROM fila WHERE estado='recusada'),(SELECT count(*) FROM conflitos)",
                    [],
                    |l| Ok((l.get(0)?, l.get(1)?, l.get(2)?)),
                )?)
            })
            .await;
        let novo = {
            let mut e = self.estado.lock().unwrap();
            let antes = e.clone();
            f(&mut e);
            if let Ok((p, r, x)) = c {
                (e.pendentes, e.recusadas, e.conflitos) = (p, r, x);
            }
            (*e != antes).then(|| e.clone())
        };
        if let Some(e) = novo {
            self.avisa(Aviso::Sincronia(e));
        }
    }

    /// Falso: não há conta para sincronizar.
    async fn volta(&self) -> Res<bool> {
        if self.cliente.sessao().is_none() {
            return Ok(false);
        }
        self.conta_estado(|e| {
            e.trabalhando = true;
            if e.conexao != Conexao::Conectado {
                e.conexao = Conexao::Conectando;
            }
        })
        .await;
        self.troca_dono().await?;
        self.cliente.chave(None).await?;
        self.repete().await?;
        loop {
            self.puxa().await?;
            let mais = self.empurra().await?;
            // Aqui dentro: quem não para de escrever não segura os arquivos.
            self.roda_transferencias().await?;
            if !mais {
                break;
            }
        }
        self.da_nome_aos_aparelhos().await?;
        self.anota_espaco().await?;
        Ok(true)
    }

    /// O evento só diz o id de quem mudou. Quem já saiu da conta fica sem nome.
    async fn da_nome_aos_aparelhos(&self) -> Res<()> {
        if !self.banco.le(|c| Ok(c.query_row("SELECT EXISTS(SELECT 1 FROM conflitos WHERE aparelho IS NULL AND aparelho_id IS NOT NULL)", [], |l| l.get(0))?)).await? {
            return Ok(());
        }
        let v = self.cliente.json(Method::GET, "/api/v1/devices", None).await?;
        self.banco
            .escreve(move |t| {
                for a in v.as_array().into_iter().flatten() {
                    t.execute("UPDATE conflitos SET aparelho=?2 WHERE aparelho_id=?1 AND aparelho IS NULL", params![a["id"].as_str(), a["name"].as_str()])?;
                }
                t.execute("UPDATE conflitos SET aparelho_id=NULL", [])?;
                Ok(())
            })
            .await
    }

    async fn anota_espaco(&self) -> Res<()> {
        let em = self.banco.le(|c| meta(c, "espaco_em")).await?.and_then(|v| v.parse::<i64>().ok()).unwrap_or(0);
        if agora() - em < 60_000 {
            return Ok(());
        }
        let v = self.cliente.json(Method::GET, "/api/v1/system/storage", None).await?;
        self.banco
            .escreve(move |t| {
                grava_meta(t, "espaco", Some(&v.to_string()))?;
                grava_meta(t, "espaco_em", Some(&agora().to_string()))
            })
            .await
    }

    // ---- puxar

    async fn puxa(&self) -> Res<()> {
        let mut desde: i64 = self.banco.le(|c| meta(c, "cursor")).await?.and_then(|v| v.parse().ok()).unwrap_or(0);
        loop {
            let r = self.cliente.json(Method::GET, &format!("/api/v1/sync/pull?since={desde}&limit=500"), None).await?;
            let eventos = r["events"].as_array().cloned().unwrap_or_default();
            let ate = r["next_seq"].as_i64().unwrap_or(desde);
            if ate > desde {
                let m = self
                    .banco
                    .escreve(move |t| {
                        let mut m = Mexeu::default();
                        let eu = meta(t, "aparelho_id")?.unwrap_or_default();
                        for e in &eventos {
                            aplica_evento(t, e, &eu, &mut m)?;
                        }
                        grava_meta(t, "cursor", Some(&ate.to_string()))?;
                        Ok(m)
                    })
                    .await?;
                self.busca_faltantes(m).await?;
                desde = ate;
            }
            if r["has_more"] != true {
                return Ok(());
            }
        }
    }

    /// Eventos que só citam um id (restaurar da lixeira) pedem o item inteiro.
    async fn busca_faltantes(&self, mut m: Mexeu) -> Res<()> {
        let mut vistos = HashSet::new();
        while let Some((entidade, id)) = m.faltam.pop() {
            if !vistos.insert(id.clone()) {
                continue;
            }
            let rota = match entidade.as_str() {
                NO => format!("/api/v1/nodes/{id}"),
                "note" => format!("/api/v1/notes/{id}"),
                "media_entry" => format!("/api/v1/entertainment/{id}"),
                "note_folder" => "/api/v1/note-folders".into(),
                "note_database" => format!("/api/v1/databases/{id}"),
                _ => continue,
            };
            let v = match self.cliente.json(Method::GET, &rota, None).await {
                Ok(v) => v,
                Err(e) if e.codigo == CodigoErro::NaoEncontrado => Value::Null,
                Err(e) => return Err(e),
            };
            let mut achados: Vec<Value> = match entidade.as_str() {
                "note" => vec![v["note"].clone()],
                "media_entry" => vec![v["entry"].clone()],
                // Restaurar um caderno traz junto as divisórias, sem avisar delas.
                "note_folder" => {
                    let mut v: Vec<_> = v.as_array().into_iter().flatten().filter(|f| f["id"] == id.as_str() || f["parent_id"] == id.as_str()).cloned().collect();
                    v.sort_by_key(|f| f["id"] != id.as_str());
                    v
                }
                // E restaurar uma tabela, as linhas. A lista delas vem sem o texto.
                "note_database" => {
                    m.faltam.extend(v["rows"].as_array().into_iter().flatten().filter_map(|l| Some(("note".into(), l["id"].as_str()?.into()))));
                    vec![v["database"].clone()]
                }
                _ => vec![v],
            };
            achados.retain(Value::is_object);
            if achados.first().is_none_or(|a| a["id"] != id.as_str()) {
                // Também não existe lá.
                if entidade != NO {
                    let mais = self
                        .banco
                        .escreve(move |t| {
                            let mut m = Mexeu::default();
                            doc_sumiu(t, &entidade, &id, &mut m)?;
                            Ok(m)
                        })
                        .await?;
                    m.junta(mais);
                }
                continue;
            }
            if entidade == NO && achados[0]["kind"] == "folder" {
                let mut cursor = String::new();
                loop {
                    let v = self.cliente.json(Method::GET, &format!("/api/v1/nodes?parent_id={id}&limit=500{cursor}"), None).await?;
                    for f in v["items"].as_array().into_iter().flatten() {
                        if f["kind"] == "folder" {
                            m.faltam.push((NO.into(), f["id"].as_str().unwrap_or("").into()));
                        } else {
                            achados.push(f.clone());
                        }
                    }
                    match v["next_cursor"].as_str() {
                        Some(c) if v["has_more"] == true => cursor = format!("&cursor={c}"),
                        _ => break,
                    }
                }
            }
            let mais = self
                .banco
                .escreve(move |t| {
                    let mut m = Mexeu::default();
                    for a in achados {
                        let e = json!({ "entity_type": entidade, "entity_id": a["id"], "action": "upsert", "payload": a, "created_at": a["updated_at"] });
                        aplica_evento(t, &e, "", &mut m)?;
                    }
                    Ok(m)
                })
                .await?;
            m.junta(mais);
        }
        cache::apaga_do_disco(m.lixo);
        for (colecao, ids) in m.docs {
            let ids = if ids.len() > 200 { vec![] } else { ids };
            self.avisa(Aviso::Documentos { colecao, ids, de_fora: true });
        }
        self.avisa_pastas(FONTE, m.pastas);
        if m.lixeira {
            self.avisa(Aviso::Lixeira);
        }
        Ok(())
    }

    // ---- empurrar

    /// Operações que podem ou não ter chegado antes de uma queda: vão de novo
    /// com o mesmo `op_id`, e o servidor responde "já aplicada" se chegaram.
    async fn repete(&self) -> Res<()> {
        let ops = self
            .banco
            .le(|c| {
                let mut q = c.prepare("SELECT seq,op_id,tipo,entidade,entidade_id,corpo,base,criado_em FROM fila WHERE estado='indo' AND tipo<>'copiar' ORDER BY seq")?;
                let v = q.query_map([], |l| {
                    let (tipo, corpo): (String, Option<String>) = (l.get(2)?, l.get(5)?);
                    Ok(Pronta { seq: l.get(0)?, op: monta_op(&l.get::<_, String>(1)?, &l.get::<_, String>(3)?, &l.get::<_, String>(4)?, &tipo, l.get(6)?, l.get(7)?, &campos(corpo)) })
                })?;
                Ok(v.collect::<Result<Vec<_>, _>>()?)
            })
            .await?;
        if !ops.is_empty() {
            self.manda(ops).await?;
        }
        Ok(())
    }

    /// Verdadeiro se mandou algo e vale dar mais uma volta.
    async fn empurra(&self) -> Res<bool> {
        match self.banco.escreve(monta_lote).await? {
            Lote::Nada => Ok(false),
            Lote::Ops(ops) => self.manda(ops).await,
            Lote::Copiar { seq, no, de, para, nome, repetida } => self.copia_no_servidor(seq, no, de, para, nome, repetida).await,
        }
    }

    async fn manda(&self, ops: Vec<Pronta>) -> Res<bool> {
        let corpo = json!({ "ops": ops.iter().map(|o| &o.op).collect::<Vec<_>>() });
        let r = match self.cliente.json(Method::POST, "/api/v1/sync/push", Some(&corpo)).await {
            // Corpo que o servidor nem lê voltaria para sempre: sai da frente das outras.
            Err(e) if e.codigo == CodigoErro::Recusado => {
                let m = e.mensagem.clone();
                self.banco
                    .escreve(move |t| {
                        for o in &ops {
                            t.execute("UPDATE fila SET estado='recusada',corpo=NULL,erro=?2 WHERE seq=?1", params![o.seq, m])?;
                        }
                        Ok(())
                    })
                    .await?;
                return Err(e);
            }
            r => r?,
        };
        let resultados = r["results"].as_array().cloned().unwrap_or_default();
        let (andou, pastas, lixeira) = self
            .banco
            .escreve(move |t| {
                let (mut andou, mut pastas, mut lixeira) = (false, HashSet::new(), false);
                for (o, r) in ops.iter().zip(&resultados) {
                    if o.op["op_id"] != r["op_id"] {
                        return erro(CodigoErro::Interno, "O servidor respondeu fora de ordem.");
                    }
                    let (entidade, id) = (o.op["entity_type"].as_str().unwrap_or(""), o.op["entity_id"].as_str().unwrap_or(""));
                    match r["status"].as_str() {
                        Some("applied" | "duplicate") => {
                            andou = true;
                            lixeira |= o.op["action"] == "delete" && entidade != "media_entry";
                            fila::tira(t, o.seq)?;
                            if let Some(v) = r["server_version"].as_i64() {
                                let tabela = if entidade == NO { "UPDATE nos SET remoto_versao=?1 WHERE id=?2" } else { "UPDATE docs SET remoto_versao=?1 WHERE remoto_id=?2" };
                                t.prepare_cached(tabela)?.execute(params![v, id])?;
                            }
                            if entidade == NO {
                                pastas.extend(t.query_row("SELECT pai FROM nos WHERE id=?1", [id], |l| l.get::<_, String>(0)).optional()?);
                            }
                        }
                        s => {
                            // Conflito: o próximo puxar traz a versão nova e a operação é refeita em cima dela.
                            andou |= s == Some("conflict");
                            fila::descongela(t, o.seq, if s == Some("conflict") { 10 } else { TENTATIVAS }, r["message"].as_str())?;
                        }
                    }
                }
                Ok((andou, pastas, lixeira))
            })
            .await?;
        self.avisa_pastas(FONTE, pastas);
        if lixeira {
            self.avisa(Aviso::Lixeira);
        }
        Ok(andou)
    }

    /// A rota de copiar não aceita id nosso: a cópia ganha o id do servidor, e
    /// depois de uma queda procuramos por ela antes de pedir outra.
    async fn copia_no_servidor(&self, seq: i64, no: String, de: String, para: Option<String>, nome: String, repetida: bool) -> Res<bool> {
        let mut feita = None;
        if repetida {
            let pai = para.as_ref().map(|p| format!("&parent_id={p}")).unwrap_or_default();
            let v = self.cliente.json(Method::GET, &format!("/api/v1/nodes?limit=500&sort_by=created_at&sort_dir=desc{pai}"), None).await?;
            feita = v["items"].as_array().into_iter().flatten().find(|i| i["name"] == nome.as_str()).and_then(|i| i["id"].as_str().map(str::to_string));
        }
        if feita.is_none() {
            let corpo = json!({ "target_parent_id": para, "new_name": nome });
            match self.cliente.json(Method::POST, &format!("/api/v1/nodes/{de}/copy"), Some(&corpo)).await {
                Ok(v) => feita = v["id"].as_str().map(str::to_string),
                Err(e) if matches!(e.codigo, CodigoErro::Recusado | CodigoErro::NaoEncontrado | CodigoErro::Conflito) => {
                    let m = e.mensagem;
                    self.banco.escreve(move |t| Ok(t.execute("UPDATE fila SET estado='recusada',erro=?2 WHERE seq=?1", params![seq, m])?)).await?;
                    return Ok(false);
                }
                Err(e) => return Err(e),
            }
        }
        let novo = feita.ok_or_else(|| Erro::interno("cópia sem id"))?;
        let pai = para.unwrap_or_default();
        self.banco
            .escreve(move |t| {
                fila::tira(t, seq)?;
                nos::troca_id(t, &no, &novo)?;
                t.execute("UPDATE nos SET copia_de=NULL WHERE id=?1", [novo])?;
                Ok(())
            })
            .await?;
        self.avisa_pastas(FONTE, [pai]);
        Ok(true)
    }

    // ---- escolhas da pessoa

    pub async fn pendentes(&self) -> Res<Vec<MudancaPendente>> {
        self.banco.le(fila::lista).await
    }

    pub async fn conflitos(&self) -> Res<Vec<Conflito>> {
        self.banco
            .le(|c| {
                let mut q = c.prepare("SELECT id,colecao,alvo,nome,minha,deles,em,copia,minha_em,deles_em,aparelho FROM conflitos ORDER BY em DESC")?;
                let v = q.query_map([], |l| {
                    Ok(Conflito { id: l.get(0)?, colecao: l.get(1)?, alvo: l.get(2)?, nome: l.get(3)?, minha: l.get(4)?, do_servidor: l.get(5)?, em: l.get(6)?, copia: l.get(7)?, minha_em: l.get(8)?, do_servidor_em: l.get(9)?, aparelho: l.get(10)? })
                })?;
                Ok(v.collect::<Result<_, _>>()?)
            })
            .await
    }

    pub async fn resolve(&self, id: String, escolha: EscolhaConflito) -> Res<()> {
        let (docs, pastas) = self
            .banco
            .escreve(move |t| {
                let (colecao, alvo, minha, deles, ficou, copia): (String, String, String, String, String, Option<String>) = t.query_row(
                    "DELETE FROM conflitos WHERE id=?1 RETURNING colecao,alvo,minha,deles,ficou,copia",
                    [&id],
                    |l| Ok((l.get(0)?, l.get(1)?, l.get(2)?, l.get(3)?, l.get(4)?, l.get(5)?)),
                )?;
                let quer = match escolha {
                    EscolhaConflito::Minha => "minha",
                    EscolhaConflito::DoServidor => "deles",
                    EscolhaConflito::Ambas => return Ok((None, vec![])),
                };
                let versao = if quer == "minha" { &minha } else { &deles };
                if colecao != "arquivos" {
                    if let Some(c) = &copia {
                        documentos::apaga(t, &colecao, c)?;
                    }
                    if quer != ficou {
                        documentos::grava(t, &colecao, &alvo, versao, None)?;
                    }
                    return Ok((Some((colecao, vec![alvo].into_iter().chain(copia).collect())), vec![]));
                }
                let item = nos::item(t, &alvo)?;
                let mut pastas = vec![item.pai.clone()];
                if let Some(c) = copia {
                    // Conteúdo diferente: o que não foi escolhido vai para a lixeira, de onde ainda volta.
                    let sai = if quer == ficou { c.clone() } else { alvo.clone() };
                    nos::para_lixeira(t, &[sai])?;
                    if quer != ficou {
                        nos::renomeia(t, &c, &item.nome)?;
                    }
                } else if quer != ficou {
                    let v = campos(Some(versao.clone()));
                    if let Some(p) = texto(&v, "pasta") {
                        nos::move_(t, &[alvo.clone()], p)?;
                        pastas.push(p.to_string());
                    }
                    if let Some(n) = texto(&v, "nome").filter(|n| *n != item.nome) {
                        nos::renomeia(t, &alvo, n)?;
                    }
                }
                Ok((None, pastas))
            })
            .await?;
        if let Some((colecao, ids)) = docs {
            self.avisa(Aviso::Documentos { colecao, ids, de_fora: false });
        }
        self.avisa_pastas(FONTE, pastas);
        self.novidade.notify_one();
        Ok(())
    }

    /// Outra pessoa entrou: a árvore era da conta antiga; os documentos daqui
    /// e os envios que faltavam vão para a nova.
    pub(crate) async fn troca_dono(&self) -> Res<()> {
        if self.banco.le(|c| meta(c, "trocar_dono")).await?.is_none() {
            return Ok(());
        }
        let lixo = self
            .banco
            .escreve(|t| {
                grava_meta(t, "trocar_dono", None)?;
                let velhos = t.prepare("SELECT id FROM nos WHERE remoto IS NOT NULL")?.query_map([], |l| l.get(0))?.collect::<Result<Vec<String>, _>>()?;
                let lixo = cache::solta(t, &velhos)?;
                t.execute_batch(
                    "DELETE FROM nos WHERE remoto IS NOT NULL OR apagado=1;
                     UPDATE nos SET pai='' WHERE pai NOT IN (SELECT id FROM nos);
                     DELETE FROM fila WHERE entidade<>'node' OR entidade_id NOT IN (SELECT id FROM nos);
                     DELETE FROM transferencias WHERE no NOT IN (SELECT id FROM nos);
                     DELETE FROM conflitos; DELETE FROM lixeira; DELETE FROM estilos_apagados; DELETE FROM fixados; DELETE FROM docs WHERE apagado=1;
                     UPDATE docs SET remoto=NULL,remoto_versao=NULL,remoto_apagado=0;
                     DELETE FROM meta WHERE chave IN ('cursor','espaco','espaco_em','lixeira_dias','versao_nova');",
                )?;
                let docs = t
                    .prepare("SELECT colecao,id,corpo FROM docs WHERE entidade IS NOT NULL ORDER BY entidade='note', n")?
                    .query_map([], |l| Ok((l.get(0)?, l.get(1)?, l.get(2)?)))?
                    .collect::<Result<Vec<(String, String, String)>, _>>()?;
                for (colecao, id, corpo) in docs {
                    documentos::suja(t, &colecao, &id, &campos(Some(corpo)))?;
                }
                Ok(lixo)
            })
            .await?;
        cache::apaga_do_disco(lixo);
        self.avisa_pastas(FONTE, [String::new()]);
        self.avisa(Aviso::Lixeira);
        Ok(())
    }
}

fn monta_op(op_id: &str, entidade: &str, id: &str, tipo: &str, base: Option<i64>, em: i64, corpo: &Campos) -> Value {
    json!({
        "op_id": op_id, "entity_type": entidade, "entity_id": id,
        "action": if tipo == fila::APAGAR { "delete" } else { "upsert" },
        "schema_version": ESQUEMA, "base_version": base, "client_timestamp": data(em), "payload": corpo,
    })
}

struct Linha {
    seq: i64,
    op_id: String,
    tipo: String,
    entidade: String,
    id: String,
    em: i64,
    estado: String,
}

fn monta_lote(t: &rusqlite::Transaction) -> Res<Lote> {
    let mut q = t.prepare_cached("SELECT seq,op_id,tipo,entidade,entidade_id,criado_em,estado FROM fila WHERE estado IN ('espera','indo') ORDER BY seq LIMIT 2000")?;
    let linhas = q
        .query_map([], |l| Ok(Linha { seq: l.get(0)?, op_id: l.get(1)?, tipo: l.get(2)?, entidade: l.get(3)?, id: l.get(4)?, em: l.get(5)?, estado: l.get(6)? }))?
        .collect::<Result<Vec<_>, _>>()?;
    // Na segunda passada, uma dependência em círculo deixa de segurar todo mundo.
    for solta in [false, true] {
        let (mut lote, mut tamanho) = (vec![], 0);
        let (mut vao, mut vistos, mut ficaram) = (HashSet::new(), HashSet::new(), vec![]);
        for l in &linhas {
            if lote.len() >= LOTE || tamanho > LOTE_BYTES {
                break;
            }
            // Uma operação por alvo em cada lote: a segunda depende da versão que a primeira gerar.
            if !vistos.insert((l.entidade.as_str(), l.id.as_str())) || l.tipo == fila::ENVIAR {
                ficaram.push(l);
                continue;
            }
            if l.tipo == fila::COPIAR {
                let (de, pai, nome): (Option<String>, String, String) =
                    t.query_row("SELECT copia_de,pai,nome FROM nos WHERE id=?1", [&l.id], |r| Ok((r.get(0)?, r.get(1)?, r.get(2)?)))?;
                let de = de.unwrap_or_default();
                if !lote.is_empty() || !subiu(t, NO, &de)? || !(pai.is_empty() || subiu(t, NO, &pai)?) {
                    ficaram.push(l);
                    continue;
                }
                t.execute("UPDATE fila SET estado='indo',tentativas=tentativas+1 WHERE seq=?1", [l.seq])?;
                return Ok(Lote::Copiar { seq: l.seq, no: l.id.clone(), de, para: (!pai.is_empty()).then_some(pai), nome, repetida: l.estado == "indo" });
            }
            if l.estado == "indo" {
                continue;
            }
            let (corpo, base) = if l.tipo == fila::APAGAR {
                // Quem ainda vai sair de dentro desta pasta precisa sair antes.
                let mut preso = false;
                for f in ficaram.iter().filter(|f: &&&Linha| f.entidade == NO) {
                    preso |= l.entidade == NO && sob_remoto(t, &f.id, &l.id)?;
                }
                if preso {
                    ficaram.push(l);
                    continue;
                }
                (Campos::new(), None)
            } else {
                match corpo_do_envio(t, l)? {
                    Envio::Nada => {
                        fila::tira(t, l.seq)?;
                        continue;
                    }
                    Envio::Depois => {
                        ficaram.push(l);
                        continue;
                    }
                    Envio::Vai(c, b) => {
                        let mut falta = false;
                        for d in traducao::depende(&c) {
                            falta |= !vao.contains(&d) && espera_subir(t, &l.entidade, &d)?;
                        }
                        if falta && !(solta && lote.is_empty()) {
                            ficaram.push(l);
                            continue;
                        }
                        (c, b)
                    }
                }
            };
            let texto = serde_json::to_string(&corpo)?;
            tamanho += texto.len();
            t.prepare_cached("UPDATE fila SET corpo=?2,base=?3,estado='indo',tentativas=tentativas+1 WHERE seq=?1")?.execute(params![l.seq, texto, base])?;
            vao.insert(l.id.clone());
            lote.push(Pronta { seq: l.seq, op: monta_op(&l.op_id, &l.entidade, &l.id, &l.tipo, base, l.em, &corpo) });
        }
        if !lote.is_empty() {
            return Ok(Lote::Ops(lote));
        }
    }
    Ok(Lote::Nada)
}

enum Envio {
    Nada,
    Depois,
    Vai(Campos, Option<i64>),
}

fn corpo_do_envio(t: &Connection, l: &Linha) -> Res<Envio> {
    if l.entidade == NO {
        let r = t
            .prepare_cached("SELECT remoto,remoto_versao,remoto_apagado,pasta FROM nos WHERE id=?1")?
            .query_row([&l.id], |r| Ok((r.get::<_, Option<String>>(0)?, r.get::<_, Option<i64>>(1)?, r.get::<_, bool>(2)?, r.get::<_, bool>(3)?)))
            .optional()?;
        let (Some((remoto, versao, morto, pasta)), Some(meu)) = (r, nos::para_remoto(t, &l.id)?) else { return Ok(Envio::Nada) };
        let novo = remoto.is_none();
        // Arquivo só nasce no servidor pelo envio dos bytes ou pela cópia.
        if novo && !pasta {
            let vem = fila::tem(t, NO, &l.id, fila::ENVIAR)? || fila::tem(t, NO, &l.id, fila::COPIAR)?;
            return Ok(if vem { Envio::Depois } else { Envio::Nada });
        }
        let corpo = traducao::envio(NO, &campos(remoto), novo || morto, &meu);
        return Ok(if corpo.is_empty() { Envio::Nada } else { Envio::Vai(corpo, versao.filter(|_| !novo && !morto)) });
    }
    let r = t
        .prepare_cached("SELECT corpo,remoto,remoto_versao,remoto_apagado FROM docs WHERE entidade=?1 AND remoto_id=?2 AND apagado=0")?
        .query_row([&l.entidade, &l.id], |r| Ok((r.get::<_, String>(0)?, r.get::<_, Option<String>>(1)?, r.get::<_, Option<i64>>(2)?, r.get::<_, bool>(3)?)))
        .optional()?;
    let Some((corpo, remoto, versao, morto)) = r else { return Ok(Envio::Nada) };
    let novo = remoto.is_none() || morto;
    let meu = traducao::para_remoto(t, &l.entidade, &campos(Some(corpo)))?;
    let corpo = traducao::envio(&l.entidade, &campos(remoto), novo, &meu);
    Ok(if corpo.is_empty() && !novo { Envio::Nada } else { Envio::Vai(corpo, versao.filter(|_| !novo)) })
}

fn subiu(t: &Connection, entidade: &str, id: &str) -> Res<bool> {
    let q = if entidade == NO {
        "SELECT EXISTS(SELECT 1 FROM nos WHERE id=?1 AND remoto IS NOT NULL)"
    } else {
        "SELECT EXISTS(SELECT 1 FROM docs WHERE remoto_id=?1 AND remoto IS NOT NULL)"
    };
    Ok(t.prepare_cached(q)?.query_row([id], |l| l.get(0))?)
}

/// Existe aqui, ainda não existe lá e está a caminho.
fn espera_subir(t: &Connection, entidade: &str, id: &str) -> Res<bool> {
    let a_caminho: bool = t
        .prepare_cached("SELECT EXISTS(SELECT 1 FROM fila WHERE entidade_id=?1 AND tipo IN ('gravar','copiar') AND estado<>'recusada')")?
        .query_row([id], |l| l.get(0))?;
    Ok(a_caminho && !subiu(t, if entidade == NO { NO } else { "" }, id)?)
}

/// No servidor, `id` está dentro de `pasta`?
fn sob_remoto(t: &Connection, id: &str, pasta: &str) -> Res<bool> {
    let mut x = id.to_string();
    for _ in 0..64 {
        let pai: Option<String> =
            t.prepare_cached("SELECT json_extract(remoto,'$.parent_id') FROM nos WHERE id=?1")?.query_row([&x], |l| l.get(0)).optional()?.flatten();
        match pai {
            Some(p) if p == pasta => return Ok(true),
            Some(p) => x = p,
            None => return Ok(false),
        }
    }
    Ok(false)
}

// ---- o que chega

pub(crate) fn aplica_evento(t: &Connection, e: &Value, eu: &str, m: &mut Mexeu) -> Res<()> {
    let (Some(entidade), Some(id), Some(acao)) = (e["entity_type"].as_str(), e["entity_id"].as_str(), e["action"].as_str()) else { return Ok(()) };
    let vazio = Campos::new();
    let carga = e["payload"].as_object().unwrap_or(&vazio);
    let nosso = !eu.is_empty() && e["device_id"] == eu;
    let quando = de_data(carga.get("updated_at")).or(de_data(e.get("created_at"))).unwrap_or_else(agora);
    let deles = Deles { em: Some(quando), aparelho: None, aparelho_id: e["device_id"].as_str().filter(|_| !nosso).map(str::to_string) };
    m.lixeira |= entidade == "user_preferences" || entidade != "media_entry" && (matches!(acao, "delete" | "delete_subtree" | "restore_subtree" | "purge" | "empty") || carga.get("restored") == Some(&json!(true)));
    match (entidade, acao) {
        // Excluído de vez também sumiu; quase sempre já tinha saído daqui antes.
        (NO, "delete" | "delete_subtree" | "purge") => no_sumiu(t, id, m),
        (NO, "restore_subtree") => {
            m.faltam.push((NO.into(), id.into()));
            Ok(())
        }
        (NO, _) => no_mudou(t, id, carga, nosso, (acao == "upsert").then_some(quando), &deles, m),
        ("media_entry", "reorder") => {
            for (i, x) in carga.get("ordered_ids").and_then(Value::as_array).into_iter().flatten().enumerate() {
                if let Some(x) = x.as_str() {
                    doc_mudou(t, entidade, x, json!({ "shelf_order": i }).as_object().unwrap(), nosso, &deles, m)?;
                }
            }
            Ok(())
        }
        ("note" | "note_folder" | "note_database" | "media_entry", "delete" | "purge") => doc_sumiu(t, entidade, id, m),
        // Voltou da lixeira: o evento não traz nada além do id.
        ("note" | "note_folder" | "note_database", _) if carga.get("restored") == Some(&json!(true)) => {
            m.faltam.push((entidade.into(), id.into()));
            Ok(())
        }
        ("note" | "note_folder" | "note_database" | "media_entry", _) => doc_mudou(t, entidade, id, carga, nosso, &deles, m),
        _ => Ok(()),
    }
}

struct Doc {
    colecao: String,
    id: String,
    corpo: Campos,
    apagado: bool,
    remoto: Option<Campos>,
}

fn doc_por_remoto(t: &Connection, entidade: &str, id: &str) -> Res<Option<Doc>> {
    Ok(t.prepare_cached("SELECT colecao,id,corpo,apagado,remoto FROM docs WHERE entidade=?1 AND remoto_id=?2")?
        .query_row([entidade, id], |l| {
            Ok(Doc { colecao: l.get(0)?, id: l.get(1)?, corpo: campos(l.get(2)?), apagado: l.get(3)?, remoto: l.get::<_, Option<String>>(4)?.map(|r| campos(Some(r))) })
        })
        .optional()?)
}

fn doc_sumiu(t: &Connection, entidade: &str, id: &str, m: &mut Mexeu) -> Res<()> {
    let Some(d) = doc_por_remoto(t, entidade, id)? else { return Ok(()) };
    // O servidor mexe nas notas que estavam dentro (sobem um nível, ou vão junto)
    // sem contar: pergunta uma a uma.
    if !d.apagado && matches!(entidade, "note_folder" | "note_database") {
        let q = if entidade == "note_folder" {
            "SELECT entidade,remoto_id FROM docs WHERE apagado=0 AND remoto IS NOT NULL AND (json_extract(remoto,'$.folder_id')=?1 OR entidade='note_folder' AND json_extract(remoto,'$.parent_id')=?1)"
        } else {
            "SELECT entidade,remoto_id FROM docs WHERE apagado=0 AND remoto IS NOT NULL AND json_extract(remoto,'$.database_id')=?1"
        };
        for x in t.prepare_cached(q)?.query_map([id], |l| Ok((l.get(0)?, l.get(1)?)))? {
            m.faltam.push(x?);
        }
    }
    let meu = traducao::para_remoto(t, entidade, &d.corpo)?;
    let mudei = d.remoto.as_ref().is_none_or(|r| !traducao::diferenca(entidade, r, &meu).is_empty());
    if d.apagado || !mudei {
        documentos::some(t, &d.colecao, &d.id)?;
        fila::esquece(t, entidade, id)?;
        t.prepare_cached("DELETE FROM docs WHERE colecao=?1 AND id=?2")?.execute([&d.colecao, &d.id])?;
        if !d.apagado {
            m.doc(&d.colecao, &d.id);
        }
        return Ok(());
    }
    // Apagado lá e mudado aqui: a mudança vale mais que o apagar.
    t.prepare_cached("UPDATE docs SET remoto_apagado=1 WHERE colecao=?1 AND id=?2")?.execute([&d.colecao, &d.id])?;
    documentos::suja(t, &d.colecao, &d.id, &d.corpo)
}

fn doc_mudou(t: &Connection, entidade: &str, id: &str, carga: &Campos, nosso: bool, quem: &Deles, m: &mut Mexeu) -> Res<()> {
    let guarda_sombra = |colecao: &str, local: &str, sombra: &Campos| -> Res<()> {
        t.prepare_cached("UPDATE docs SET remoto=?3,remoto_versao=coalesce(?4,remoto_versao),remoto_apagado=0 WHERE colecao=?1 AND id=?2")?.execute(params![
            colecao,
            local,
            serde_json::to_string(sombra)?,
            carga.get("version").and_then(Value::as_i64)
        ])?;
        Ok(())
    };
    let vazio = Campos::new();
    let Some(d) = doc_por_remoto(t, entidade, id)? else {
        if !["title", "name"].iter().any(|k| carga.contains_key(*k)) {
            m.faltam.push((entidade.into(), id.into()));
            return Ok(());
        }
        let Some(colecao) = traducao::colecao(entidade, carga) else { return Ok(()) };
        let corpo = traducao::junta(t, entidade, &vazio, carga, &vazio, false)?.corpo;
        documentos::escreve(t, colecao, id, &corpo, None)?;
        guarda_sombra(colecao, id, carga)?;
        m.doc(colecao, id);
        return Ok(());
    };
    let antes = d.remoto.clone().unwrap_or_default();
    let mut sombra = antes.clone();
    traducao::sobrepoe(entidade, &mut sombra, carga);
    guarda_sombra(&d.colecao, &d.id, &sombra)?;
    if nosso {
        // Já temos isto. Se o servidor ficou diferente daqui sem nada na fila, conta de novo.
        let meu = traducao::para_remoto(t, entidade, &d.corpo)?;
        if !d.apagado && !fila::pendente(t, entidade, id)? && !traducao::diferenca(entidade, &sombra, &meu).is_empty() {
            documentos::suja(t, &d.colecao, &d.id, &d.corpo)?;
        }
        return Ok(());
    }
    // Ainda não mandamos a nossa: no conflito fica a do servidor, e a nossa vira
    // cópia. Se a nossa já passou por cima da deles, é a deles que vira cópia.
    let falta_mandar = fila::tem(t, entidade, id, fila::GRAVAR)?;
    let j = traducao::junta(t, entidade, &antes, &sombra, &d.corpo, !falta_mandar)?;
    if d.apagado {
        if j.corpo != d.corpo {
            // Mudaram o que estávamos apagando: volta com o que mudaram.
            fila::esquece(t, entidade, id)?;
            documentos::escreve(t, &d.colecao, &d.id, &j.corpo, None)?;
            m.doc(&d.colecao, &d.id);
        }
        return Ok(());
    }
    if !j.conflitos.is_empty() {
        let deles = traducao::junta(t, entidade, &vazio, &sombra, &vazio, false)?.corpo;
        let outra = if falta_mandar { &d.corpo } else { &deles };
        let mut copia = None;
        if matches!(d.colecao.as_str(), "notas" | "eventos") {
            let novo = Uuid::now_v7().to_string();
            let mut c = outra.clone();
            let titulo = texto(&c, "titulo").unwrap_or("").trim().to_string();
            c.insert("titulo".into(), json!(format!("{titulo} (outra versão)").trim()));
            c.contains_key("id").then(|| c.insert("id".into(), json!(novo)));
            documentos::grava(t, &d.colecao, &novo, &serde_json::to_string(&c)?, Some(&d.id))?;
            m.doc(&d.colecao, &novo);
            copia = Some(novo);
        }
        let nome = texto(&d.corpo, "titulo").or(texto(&d.corpo, "nome")).unwrap_or("").to_string();
        let em = t.prepare_cached("SELECT mudado_em FROM docs WHERE colecao=?1 AND id=?2")?.query_row([&d.colecao, &d.id], |l| l.get(0))?;
        anota_conflito(t, &d.colecao, &d.id, &nome, (&d.corpo, em), (&deles, quem), if falta_mandar { "deles" } else { "minha" }, copia.as_deref())?;
    }
    if j.corpo != d.corpo {
        documentos::escreve(t, &d.colecao, &d.id, &j.corpo, None)?;
        m.doc(&d.colecao, &d.id);
    }
    Ok(())
}

#[allow(clippy::too_many_arguments)]
pub(crate) fn anota_conflito(
    t: &Connection,
    colecao: &str,
    alvo: &str,
    nome: &str,
    (minha, minha_em): (&Campos, Option<i64>),
    (deles, quem): (&Campos, &Deles),
    ficou: &str,
    copia: Option<&str>,
) -> Res<()> {
    t.execute(
        "INSERT INTO conflitos(id,colecao,alvo,nome,minha,deles,ficou,copia,em,minha_em,deles_em,aparelho,aparelho_id) VALUES(?1,?2,?3,?4,?5,?6,?7,?8,?9,?10,?11,?12,?13)",
        params![
            Uuid::now_v7().to_string(), colecao, alvo, nome, serde_json::to_string(minha)?, serde_json::to_string(deles)?, ficou, copia, agora(),
            minha_em, quem.em, quem.aparelho, quem.aparelho_id
        ],
    )?;
    Ok(())
}

fn no_sumiu(t: &Connection, id: &str, m: &mut Mexeu) -> Res<()> {
    let mut todos = nos::dentro(t, id)?;
    // Uma edição que ainda não tinha sido notada entra na fila antes de decidir quem fica.
    for x in &todos {
        transferencias::acode_editado(t, x)?;
    }
    // Quem saiu daqui de dentro só neste aparelho também foi apagado lá.
    let mexidos = t.prepare("SELECT DISTINCT entidade_id FROM fila WHERE entidade='node'")?.query_map([], |l| l.get(0))?.collect::<Result<Vec<String>, _>>()?;
    for x in mexidos {
        if !todos.contains(&x) && sob_remoto(t, &x, id)? {
            t.execute("UPDATE nos SET remoto_apagado=1 WHERE id=?1", [x])?;
        }
    }
    let mut fica: HashSet<String> = HashSet::new();
    for x in &todos {
        let vivo: bool = t
            .prepare_cached("SELECT EXISTS(SELECT 1 FROM fila f JOIN nos n ON n.id=f.entidade_id WHERE f.entidade='node' AND f.entidade_id=?1 AND f.tipo<>'apagar' AND n.apagado=0)")?
            .query_row([x], |l| l.get(0))?;
        if vivo {
            fica.insert(x.clone());
        }
    }
    let pai: Option<String> = t.query_row("SELECT pai FROM nos WHERE id=?1", [id], |l| l.get(0)).optional()?;
    m.pastas.extend(pai);
    for x in &fica {
        let pai: String = t.query_row("SELECT pai FROM nos WHERE id=?1", [x], |l| l.get(0))?;
        if todos.contains(&pai) && !fica.contains(&pai) {
            t.execute("UPDATE nos SET pai='' WHERE id=?1", [x])?;
            m.pastas.insert(String::new());
        }
        let novo: bool = t.query_row("UPDATE nos SET remoto_apagado=1 WHERE id=?1 RETURNING remoto IS NULL", [x], |l| l.get(0))?;
        if !novo {
            fila::poe(t, fila::GRAVAR, NO, x, "Trazer de volta", false)?;
        }
    }
    todos.retain(|x| !fica.contains(x));
    for x in &todos {
        fila::esquece(t, NO, x)?;
        t.prepare_cached("INSERT OR REPLACE INTO estilos_apagados SELECT id,estilo FROM nos WHERE id=?1 AND estilo IS NOT NULL AND estilo<>'{}'")?.execute([x])?;
        t.prepare_cached("DELETE FROM nos WHERE id=?1")?.execute([x])?;
        m.pastas.insert(x.clone());
    }
    m.lixo.extend(cache::solta(t, &todos)?);
    Ok(())
}

fn no_mudou(t: &Connection, id: &str, carga: &Campos, nosso: bool, quando: Option<i64>, quem: &Deles, m: &mut Mexeu) -> Res<()> {
    // Se o conteúdo mudou lá, a cópia daqui vai ser solta: antes, salva o que a
    // pessoa editou nela e ainda não tinha sido notado.
    if let Some(h) = texto(carga, "blake3_hash") {
        let velha: bool = t.prepare_cached("SELECT EXISTS(SELECT 1 FROM cache WHERE no=?1 AND hash IS NOT NULL AND hash<>?2)")?.query_row([id, h], |l| l.get(0))?;
        if velha {
            transferencias::acode_editado(t, id)?;
        }
    }
    let r = t
        .prepare_cached("SELECT nome,pai,estilo,remoto,apagado,conteudo_meu FROM nos WHERE id=?1")?
        .query_row([id], |l| {
            Ok((l.get::<_, String>(0)?, l.get::<_, String>(1)?, l.get::<_, Option<String>>(2)?, l.get::<_, Option<String>>(3)?, l.get::<_, bool>(4)?, l.get::<_, bool>(5)?))
        })
        .optional()?;
    let pai_dele = texto(carga, "parent_id").unwrap_or("").to_string();
    let conteudo_meu = r.as_ref().is_some_and(|r| r.5);
    if let Some((nome, pai, estilo, remoto, apagado, _)) = r {
        let antes = campos(remoto.clone());
        let mut sombra = antes.clone();
        traducao::sobrepoe(NO, &mut sombra, carga);
        t.prepare_cached("UPDATE nos SET remoto=?2,remoto_versao=coalesce(?3,remoto_versao),remoto_apagado=0 WHERE id=?1")?.execute(params![
            id,
            serde_json::to_string(&sombra)?,
            carga.get("version").and_then(Value::as_i64)
        ])?;
        if apagado {
            return Ok(());
        }
        if !nosso && remoto.is_some() {
            let (mut minha, mut deles) = (Campos::new(), Campos::new());
            if let Some(n) = texto(carga, "name").filter(|n| Some(*n) != texto(&antes, "name") && *n != nome) {
                if texto(&antes, "name") == Some(&nome) {
                    nos::poe_nome(t, id, n, sombra.get("kind") == Some(&json!("folder")))?;
                } else {
                    minha.insert("nome".into(), json!(nome));
                    deles.insert("nome".into(), json!(n));
                }
            }
            let la = texto(&antes, "parent_id").unwrap_or("");
            if carga.contains_key("parent_id") && pai_dele != la && pai_dele != pai {
                if la == pai {
                    t.execute("UPDATE nos SET pai=?2 WHERE id=?1", [id, &pai_dele])?;
                    m.pastas.insert(pai_dele.clone());
                } else {
                    minha.insert("pasta".into(), json!(pai));
                    deles.insert("pasta".into(), json!(pai_dele));
                }
            }
            if !minha.is_empty() {
                let em = t.prepare_cached("SELECT max(criado_em) FROM fila WHERE entidade='node' AND entidade_id=?1")?.query_row([id], |l| l.get(0))?;
                anota_conflito(t, "arquivos", id, &nome, (&minha, em), (&deles, quem), "minha", None)?;
            }
            // Aparência não rende conflito: a mudança daqui, se houver, vai por cima.
            if let Some(e) = carga.get("folder_style") {
                let meu: Value = estilo.and_then(|e| serde_json::from_str(&e).ok()).unwrap_or(Value::Null);
                if traducao::igual(&meu, antes.get("folder_style").unwrap_or(&Value::Null)) || meu.is_null() {
                    t.execute("UPDATE nos SET estilo=?2 WHERE id=?1", [id, &e.to_string()])?;
                }
            }
        }
        m.pastas.insert(pai);
    } else {
        if fila::tem(t, NO, id, fila::APAGAR)? {
            return Ok(());
        }
        let Some(nome) = texto(carga, "name") else {
            m.faltam.push((NO.into(), id.into()));
            return Ok(());
        };
        nos::insere(t, id, &pai_dele, nome, carga.get("kind") == Some(&json!("folder")), 0, None)?;
        t.prepare_cached("UPDATE nos SET remoto=?2,remoto_versao=?3,estilo=?4 WHERE id=?1")?.execute(params![
            id,
            serde_json::to_string(carga)?,
            carga.get("version").and_then(Value::as_i64),
            carga.get("folder_style").filter(|v| v.is_object()).map(Value::to_string)
        ])?;
        m.pastas.insert(pai_dele);
    }
    if !conteudo_meu {
        t.prepare_cached(
            "UPDATE nos SET tamanho=coalesce(?2,tamanho), mime=coalesce(?3,mime), hash=CASE WHEN ?4 THEN ?5 ELSE hash END,
             largura=coalesce(?6,largura), altura=coalesce(?7,altura), com_previa=coalesce(?8,com_previa),
             anexo=coalesce(?9,anexo), mudado_em=coalesce(?10,mudado_em) WHERE id=?1",
        )?
        .execute(params![
            id,
            carga.get("size_bytes").and_then(Value::as_i64),
            texto(carga, "mime_type"),
            carga.get("blake3_hash").is_some_and(Value::is_string),
            texto(carga, "blake3_hash"),
            carga.get("width").and_then(Value::as_i64),
            carga.get("height").and_then(Value::as_i64),
            carga.get("has_preview").and_then(Value::as_bool),
            carga.get("is_attachment").and_then(Value::as_bool),
            quando
        ])?;
        if let Some(h) = texto(carga, "blake3_hash") {
            // O conteúdo mudou lá: a cópia daqui ficou velha.
            let velha: bool = t.query_row("SELECT EXISTS(SELECT 1 FROM cache WHERE no=?1 AND hash IS NOT NULL AND hash<>?2)", [id, h], |l| l.get(0))?;
            if velha {
                m.lixo.extend(cache::solta(t, &[id.to_string()])?);
            }
        }
    }
    Ok(())
}

/// Quem chama de fora não espera a volta inteira.
pub fn liga(n: &Arc<Nucleo>) {
    n.tarefas.spawn(trabalha(Arc::downgrade(n)));
}
