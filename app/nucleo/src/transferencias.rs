//! Envio (tus) e recebimento em blocos, com retomada. O arquivo passa em
//! pedaços de 128 KB: o tamanho dele não muda a memória usada.

use crate::api::tipos::*;
use crate::banco::{agora, grava_meta, meta};
use crate::cliente::confere;
use crate::erro::{erro, Erro, Res};
use crate::nos::{self, FONTE, NO};
use crate::nucleo::{Aviso, Nucleo};
use crate::sincronia::{anota_conflito, aplica_evento, de_data, Deles, Mexeu};
use crate::traducao::{self, Campos};
use crate::{cache, fila, nomes};
use base64::Engine;
use futures_util::StreamExt;
use reqwest::header::{CONTENT_LENGTH, CONTENT_TYPE, IF_RANGE, LOCATION, RANGE};
use reqwest::{Method, StatusCode};
use rusqlite::{params, Connection, OptionalExtension, Row};
use serde_json::{json, Value};
use std::io::{Read, Seek, SeekFrom, Write};
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicI64, Ordering};
use std::sync::Arc;
use std::time::{Duration, Instant};
use tokio::io::AsyncWriteExt;
use tokio_util::io::ReaderStream;
use tokio_util::sync::CancellationToken;
use uuid::Uuid;

const BLOCO: i64 = 16 << 20;
const PEDACO: usize = 128 << 10;
/// Ao trocar o conteúdo de um arquivo, o fim vai sozinho: conferir o servidor
/// logo antes dele deixa só um instante para outro aparelho se meter no meio.
const CAUDA: i64 = 64 << 10;
const JUNTAS: usize = 2;
/// Quantos arquivos fixados esperam na lista por vez: uma pasta pode ter milhares.
const FIXADOS_NA_FILA: i64 = 40;
const PARADO: Duration = Duration::from_secs(60);
/// Até aqui o arquivo é copiado na hora, e a pessoa pode apagar o original.
const COPIA_ATE: u64 = 256 << 20;

/// O que está no ar agora.
#[derive(Clone)]
pub struct Ativa {
    envio: bool,
    parar: CancellationToken,
    feito: Arc<AtomicI64>,
    por_segundo: Arc<AtomicI64>,
}

impl Ativa {
    pub fn para(&self) {
        self.parar.cancel();
    }
}

#[derive(Debug, Clone)]
pub struct Linha {
    id: String,
    envio: bool,
    no: String,
    nome: String,
    caminho: String,
    mudado: Option<i64>,
    tamanho: i64,
    feito: i64,
    hash: Option<String>,
    url: Option<String>,
    base_hash: Option<String>,
    destino: Option<String>,
    estado: String,
    erro: Option<String>,
    base_versao: Option<i64>,
}
const COLUNAS: &str = "t.id,t.sentido='envio',t.no,t.nome,t.caminho,t.original_mudado,t.tamanho,t.feito,t.hash,t.url,t.base_hash,t.destino,t.estado,t.erro,t.base_versao";

fn linha(l: &Row) -> rusqlite::Result<Linha> {
    Ok(Linha {
        id: l.get(0)?,
        envio: l.get(1)?,
        no: l.get(2)?,
        nome: l.get(3)?,
        caminho: l.get(4)?,
        mudado: l.get(5)?,
        tamanho: l.get(6)?,
        feito: l.get(7)?,
        hash: l.get(8)?,
        url: l.get(9)?,
        base_hash: l.get(10)?,
        destino: l.get(11)?,
        estado: l.get(12)?,
        erro: l.get(13)?,
        base_versao: l.get(14)?,
    })
}

/// O item no servidor, visto por quem está mandando um conteúdo novo para ele.
enum La {
    /// Já tem este conteúdo.
    Nosso(Value),
    /// Continua com o conteúdo de que a edição partiu, ou nem existe.
    Base,
    /// Outro aparelho mudou o conteúdo.
    Outro(Value),
}

fn compara(l: &Linha, hash: &str, versao: Option<i64>, v: Value) -> La {
    let mudou = match (v["blake3_hash"].as_str(), l.base_hash.as_deref()) {
        (Some(h), _) if h == hash => return La::Nosso(v),
        (Some(h), Some(b)) => h != b,
        // Sem hash, o servidor ainda está processando: vale a versão de quando a edição começou.
        (None, Some(_)) => v["version"].as_i64() != l.base_versao.or(versao),
        (_, None) => l.base_versao.is_some() && v["version"].as_i64() != l.base_versao,
    };
    if mudou {
        La::Outro(v)
    } else {
        La::Base
    }
}

fn le(c: &Connection, id: &str) -> Res<Linha> {
    Ok(c.prepare_cached(&format!("SELECT {COLUNAS} FROM transferencias t WHERE id=?1"))?.query_row([id], linha)?)
}

struct Avisa<'a>(&'a Nucleo, Linha);
impl Avisa<'_> {
    fn agora(&self, estado: EstadoTransferencia, e: Option<Erro>) {
        let l = &self.1;
        let a = self.0.ativas.lock().unwrap().get(&l.id).cloned();
        self.0.avisa(Aviso::Transferencia(dto(l, a.as_ref(), estado, e)));
    }
}

fn dto(l: &Linha, a: Option<&Ativa>, estado: EstadoTransferencia, erro: Option<Erro>) -> Transferencia {
    Transferencia {
        id: l.id.clone(),
        sentido: if l.envio { SentidoTransferencia::Envio } else { SentidoTransferencia::Recebimento },
        nome: l.nome.clone(),
        item: l.no.clone(),
        feito: if estado == EstadoTransferencia::Pronta { l.tamanho } else { a.map_or(l.feito, |a| a.feito.load(Ordering::Relaxed)) },
        total: l.tamanho,
        estado,
        por_segundo: a.map_or(0, |a| a.por_segundo.load(Ordering::Relaxed)),
        erro,
    }
}

/// Lê o arquivo inteiro para o BLAKE3; com `para`, copia no mesmo passo.
fn resume(de: &Path, para: Option<&Path>, parar: &CancellationToken) -> Res<String> {
    let mut f = std::fs::File::open(de)?;
    let mut s = para.map(std::fs::File::create).transpose()?;
    let (mut h, mut b) = (blake3::Hasher::new(), vec![0u8; 1 << 20]);
    loop {
        if parar.is_cancelled() {
            return Err(Erro::cancelado());
        }
        let n = f.read(&mut b)?;
        if n == 0 {
            break;
        }
        h.update(&b[..n]);
        if let Some(s) = &mut s {
            s.write_all(&b[..n])?;
        }
    }
    if let Some(s) = s {
        s.sync_all()?;
    }
    Ok(h.finalize().to_hex().to_string())
}

/// O conteúdo daqui passou à frente do servidor: marca o nó e põe o envio na fila.
fn conteudo_mudou(t: &Connection, no: &str, caminho: &str, quando: i64, tamanho: i64) -> Res<Option<String>> {
    // A base é o que estava neste aparelho, e não o último que se ouviu do servidor.
    let (nome, base, ja, base_versao): (String, Option<String>, bool, Option<i64>) = t.query_row(
        "SELECT nome,coalesce((SELECT hash FROM cache WHERE no=n.id),hash),conteudo_meu,remoto_versao FROM nos n WHERE id=?1",
        [no],
        |l| Ok((l.get(0)?, l.get(1)?, l.get(2)?, l.get(3)?)),
    )?;
    t.execute("UPDATE cache SET mudado=?2,tamanho=?3,hash=NULL WHERE no=?1", params![no, quando, tamanho])?;
    t.execute("UPDATE nos SET conteudo_meu=1,tamanho=?2,mudado_em=?3 WHERE id=?1", params![no, tamanho, agora()])?;
    let antiga: Option<String> = t
        .query_row(
            "UPDATE transferencias SET tamanho=?2,original_mudado=?3,hash=NULL,url=NULL,feito=0,estado=CASE estado WHEN 'pausada' THEN 'pausada' ELSE 'fila' END,erro=NULL
             WHERE no=?1 AND sentido='envio' AND estado<>'pronta' RETURNING id",
            params![no, tamanho, quando],
            |l| l.get(0),
        )
        .optional()?;
    if antiga.is_none() {
        t.execute("DELETE FROM transferencias WHERE no=?1 AND sentido='envio'", [no])?;
        t.execute(
            "INSERT INTO transferencias(id,sentido,no,nome,caminho,original_mudado,tamanho,base_hash,base_versao,criado_em) VALUES(?1,'envio',?2,?3,?4,?5,?6,?7,?8,?9)",
            params![Uuid::now_v7().to_string(), no, nome, caminho, quando, tamanho, if ja { None } else { base }, base_versao, agora()],
        )?;
    }
    fila::poe(t, fila::ENVIAR, NO, no, &format!("Enviar nova versão de {nome}"), false)?;
    Ok(antiga)
}

/// Se outro programa salvou este arquivo do cache e ninguém notou ainda, põe a
/// edição na fila. Chamado antes de qualquer coisa que solte a cópia daqui.
pub(crate) fn acode_editado(t: &Connection, no: &str) -> Res<()> {
    let r: Option<(String, i64, i64)> = t
        .prepare_cached("SELECT c.caminho,c.mudado,c.tamanho FROM cache c JOIN nos n ON n.id=c.no WHERE c.no=?1 AND c.mudado IS NOT NULL AND n.apagado=0")?
        .query_row([no], |l| Ok((l.get(0)?, l.get(1)?, l.get(2)?)))
        .optional()?;
    let Some((caminho, quando, tamanho)) = r else { return Ok(()) };
    match cache::mudado(Path::new(&caminho)) {
        Some(m) if m != (quando, tamanho) => conteudo_mudou(t, no, &caminho, m.0, m.1).map(|_| ()),
        _ => Ok(()),
    }
}

impl Nucleo {
    pub(crate) fn onde_guarda(&self, no: &str, nome: &str) -> PathBuf {
        self.pasta.join("arquivos").join(no).join(nomes::para_disco(nome))
    }

    // ---- pedidos da tela

    pub async fn envia(&self, caminho: String, pasta: String, nome: Option<String>) -> Res<ItemArquivo> {
        let de = PathBuf::from(&caminho);
        let nome = nome.or_else(|| de.file_name().map(|n| n.to_string_lossy().into_owned())).unwrap_or_default();
        let nome = nomes::valida(&nome)?;
        let id = Uuid::now_v7().to_string();
        let guardado = self.onde_guarda(&id, &nome);
        let g = guardado.clone();
        let (onde, hash) = tokio::task::spawn_blocking(move || {
            let m = std::fs::metadata(&de)?;
            if !m.is_file() {
                return erro(CodigoErro::NaoSuportado, "Uma pasta inteira não pode ser enviada de uma vez. Escolha os arquivos dela.");
            }
            if m.len() > COPIA_ATE {
                return Ok((de, None));
            }
            std::fs::create_dir_all(g.parent().unwrap())?;
            let h = resume(&de, Some(&g), &CancellationToken::new()).inspect_err(|_| cache::apaga_do_disco(vec![g.clone()]))?;
            Ok((g, Some(h)))
        })
        .await??;
        let (quando, tamanho) = cache::mudado(&onde).ok_or_else(Erro::nao_encontrado)?;
        let (copiado, onde) = (hash.is_some(), onde.to_string_lossy().into_owned());
        let r = self
            .banco
            .escreve(move |t| {
                if !pasta.is_empty() && nos::item(t, &pasta)?.tipo != TipoItem::Pasta {
                    return Err(Erro::nao_encontrado());
                }
                let nome = nos::nome_livre(t, &pasta, &nome, false)?;
                nos::insere(t, &id, &pasta, &nome, false, tamanho, None)?;
                t.execute("UPDATE nos SET conteudo_meu=1,hash=?2 WHERE id=?1", params![id, hash])?;
                t.execute(
                    "INSERT INTO transferencias(id,sentido,no,nome,caminho,original_mudado,tamanho,hash,criado_em) VALUES(?1,'envio',?2,?3,?4,?5,?6,?7,?8)",
                    params![Uuid::now_v7().to_string(), id, nome, onde, quando, tamanho, hash, agora()],
                )?;
                if copiado {
                    cache::guarda(t, &id, &onde, hash.as_deref())?;
                }
                fila::poe(t, fila::ENVIAR, NO, &id, &format!("Enviar {nome}"), false)?;
                nos::item(t, &id)
            })
            .await;
        let i = r.inspect_err(|_| cache::apaga_do_disco(vec![guardado]))?;
        self.mudou_itens(FONTE, [i.pai.clone()]);
        Ok(i)
    }

    /// Sem `destino`, o arquivo fica no cache deste aparelho.
    pub async fn baixa(&self, no: String, destino: Option<String>) -> Res<Transferencia> {
        let l = self.pede_baixa(no, destino).await?;
        self.novidade.notify_one();
        let l2 = l.clone();
        let estado = if l.estado == "pronta" { EstadoTransferencia::Pronta } else { self.parado() };
        Avisa(self, l).agora(estado, None);
        Ok(dto(&l2, None, estado, None))
    }

    fn parado(&self) -> EstadoTransferencia {
        if self.estado.lock().unwrap().conexao == Conexao::Conectado {
            EstadoTransferencia::NaFila
        } else {
            EstadoTransferencia::EsperandoRede
        }
    }

    async fn pede_baixa(&self, no: String, destino: Option<String>) -> Res<Linha> {
        let aqui = self.aqui(&no).await?;
        if let (Some(de), Some(para)) = (&aqui, &destino) {
            let (de, para) = (de.clone(), PathBuf::from(para));
            tokio::task::spawn_blocking(move || std::fs::copy(de, para)).await??;
        }
        self.banco
            .escreve(move |t| {
                let i = nos::item(t, &no)?;
                if i.tipo == TipoItem::Pasta {
                    return erro(CodigoErro::NaoSuportado, "Uma pasta inteira não pode ser baixada de uma vez. Escolha os arquivos dela.");
                }
                let q = format!("SELECT {COLUNAS} FROM transferencias t WHERE no=?1 AND sentido='baixa' AND destino IS ?2");
                let ja = t.query_row(&q, params![no, destino], linha).optional()?;
                if let Some(l) = ja {
                    // Agora foi a pessoa que pediu.
                    t.execute("UPDATE transferencias SET automatica=0 WHERE id=?1", [&l.id])?;
                    if aqui.is_none() && !matches!(l.estado.as_str(), "fila") {
                        t.execute("UPDATE transferencias SET estado='fila',erro=NULL,tentativas=0,feito=0,tamanho=?2,nome=?3 WHERE id=?1", params![l.id, i.tamanho, i.nome])?;
                    }
                    return le(t, &l.id);
                }
                let id = Uuid::now_v7().to_string();
                t.execute(
                    "INSERT INTO transferencias(id,sentido,no,nome,caminho,tamanho,destino,estado,criado_em) VALUES(?1,'baixa',?2,?3,'',?4,?5,?6,?7)",
                    params![id, no, i.nome, i.tamanho, destino, if aqui.is_some() { "pronta" } else { "fila" }, agora()],
                )?;
                le(t, &id)
            })
            .await
    }

    /// O arquivo inteiro, se já estiver neste aparelho.
    async fn aqui(&self, no: &str) -> Res<Option<PathBuf>> {
        let no = no.to_string();
        let p: Option<String> = self
            .banco
            .le(move |c| {
                nos::item(c, &no)?;
                let p = c.query_row("SELECT caminho FROM cache WHERE no=?1", [&no], |l| l.get(0)).optional()?;
                Ok(match p {
                    None => c.query_row("SELECT t.caminho FROM transferencias t JOIN nos n ON n.id=t.no WHERE t.no=?1 AND sentido='envio' AND n.conteudo_meu=1", [&no], |l| l.get(0)).optional()?,
                    p => p,
                })
            })
            .await?;
        Ok(p.map(PathBuf::from).filter(|p| p.is_file()))
    }

    pub async fn abre_do_servidor(&self, no: String, baixa: bool) -> Res<String> {
        if let Some(p) = self.aqui(&no).await? {
            let n = no.clone();
            self.banco.escreve(move |t| cache::visita(t, &n)).await?;
            return Ok(p.to_string_lossy().into_owned());
        }
        if self.banco.le({ let no = no.clone(); move |c| nos::item(c, &no) }).await?.tipo == TipoItem::Pasta {
            return erro(CodigoErro::NaoSuportado, "Isto é uma pasta.");
        }
        if !baixa {
            return Err(Erro::so_na_nuvem());
        }
        self.cliente.chave(None).await?;
        let mut fins = self.fins.subscribe();
        let l = self.pede_baixa(no.clone(), None).await?;
        // Quem está esperando para abrir não entra na fila das outras.
        self.comeca(l);
        loop {
            match fins.recv().await {
                Ok((n, r)) if n == no => {
                    r?;
                    let p = self.aqui(&no).await?.ok_or_else(Erro::nao_encontrado)?;
                    return Ok(p.to_string_lossy().into_owned());
                }
                Err(tokio::sync::broadcast::error::RecvError::Closed) => return Err(Erro::cancelado()),
                _ => {}
            }
        }
    }

    pub async fn transferencias(&self) -> Res<Vec<Transferencia>> {
        let v = self
            .banco
            .le(|c| {
                let mut q = c.prepare(&format!("SELECT {COLUNAS} FROM transferencias t ORDER BY estado='pronta', criado_em DESC LIMIT 500"))?;
                let v = q.query_map([], linha)?;
                Ok(v.collect::<Result<Vec<_>, _>>()?)
            })
            .await?;
        let a = self.ativas.lock().unwrap().clone();
        Ok(v.iter().map(|l| {
            let ativa = a.get(&l.id);
            let estado = match l.estado.as_str() {
                "pronta" => EstadoTransferencia::Pronta,
                "pausada" => EstadoTransferencia::Pausada,
                "falhou" => EstadoTransferencia::Falhou,
                _ if ativa.is_some() => EstadoTransferencia::Andando,
                _ => self.parado(),
            };
            dto(l, ativa, estado, l.erro.as_ref().map(|e| Erro::novo(CodigoErro::Recusado, e)))
        }).collect())
    }

    fn para(&self, id: &str) {
        if let Some(a) = self.ativas.lock().unwrap().get(id) {
            a.parar.cancel();
        }
    }

    pub async fn pausa(&self, id: String) -> Res<()> {
        let i = id.clone();
        let mut l = self
            .banco
            .escreve(move |t| {
                t.execute("UPDATE transferencias SET estado='pausada' WHERE id=?1 AND estado='fila'", [&i])?;
                le(t, &i)
            })
            .await?;
        if let Some(a) = self.ativas.lock().unwrap().get(&id) {
            l.feito = a.feito.load(Ordering::Relaxed);
        }
        self.para(&id);
        if l.estado == "pausada" {
            Avisa(self, l).agora(EstadoTransferencia::Pausada, None);
        }
        Ok(())
    }

    pub async fn retoma(&self, id: String) -> Res<()> {
        let l = self
            .banco
            .escreve(move |t| {
                t.execute("UPDATE transferencias SET estado='fila',erro=NULL,tentativas=0 WHERE id=?1 AND estado IN ('pausada','falhou')", [&id])?;
                let l = le(t, &id)?;
                if l.envio && l.estado == "fila" {
                    fila::poe(t, fila::ENVIAR, NO, &l.no, &format!("Enviar {}", l.nome), false)?;
                }
                Ok(l)
            })
            .await?;
        if l.estado == "fila" {
            Avisa(self, l).agora(self.parado(), None);
        }
        self.novidade.notify_one();
        Ok(())
    }

    pub async fn cancela(&self, id: String) -> Res<()> {
        let l = self.banco.le({ let id = id.clone(); move |c| le(c, &id) }).await?;
        if l.estado == "pronta" {
            // Só sai da lista.
            return self.banco.escreve(move |t| Ok(t.execute("DELETE FROM transferencias WHERE id=?1", [id])?)).await.map(|_| ());
        }
        let no = l.no.clone();
        let nova = l.envio && self.banco.le({ let no = no.clone(); move |c| Ok(c.query_row("SELECT remoto IS NULL FROM nos WHERE id=?1", [no], |r| r.get(0))?) }).await?;
        if nova {
            // Cancelar o primeiro envio é desistir do arquivo aqui; o original da pessoa continua no lugar.
            return self.para_lixeira(FONTE.into(), vec![no]).await.map(|_| ());
        }
        let envio = l.envio;
        if !envio && l.destino.is_none() {
            let no = no.clone();
            if let Some(p) = self.banco.le(move |c| cache::fixado_por(c, &no)).await? {
                return erro(CodigoErro::Recusado, format!("Este arquivo fica sempre aqui por causa da pasta {p}."));
            }
        }
        let (lixo, pai) = self
            .banco
            .escreve(move |t| {
                t.execute("DELETE FROM transferencias WHERE id=?1", [&id])?;
                if !envio {
                    t.execute("DELETE FROM fixados WHERE no=?1", [&no])?;
                    return Ok((vec![], None));
                }
                fila::esquece_tipo(t, &no, fila::ENVIAR)?;
                volta_ao_servidor(t, &no)?;
                Ok((cache::solta(t, &[no.clone()])?, t.query_row("SELECT pai FROM nos WHERE id=?1", [&no], |l| l.get::<_, String>(0)).optional()?))
            })
            .await?;
        self.para(&l.id);
        if !envio {
            let _ = std::fs::remove_file(self.parte(&l.no));
        }
        cache::apaga_do_disco(lixo);
        self.larga_url(l.url.clone());
        self.avisa_pastas(FONTE, pai);
        Avisa(self, l).agora(EstadoTransferencia::Cancelada, None);
        Ok(())
    }

    /// Depois de mandar itens para a lixeira: para o que estava no ar por eles.
    pub(crate) fn solta_itens(&self, linhas: Vec<Linha>, lixo: Vec<PathBuf>) {
        for l in linhas {
            self.para(&l.id);
            self.larga_url(l.url.clone());
            if l.estado != "pronta" {
                Avisa(self, l).agora(EstadoTransferencia::Cancelada, None);
            }
        }
        cache::apaga_do_disco(lixo);
    }

    /// Libera no servidor o que já tinha subido. Se não der, ele limpa sozinho depois.
    fn larga_url(&self, url: Option<String>) {
        let (Some(url), Some(n)) = (url, self.eu.upgrade()) else { return };
        self.tarefas.spawn(async move {
            let _ = n.cliente.manda(|h| Ok(h.delete(n.cliente.endereco(&url)?).header("Tus-Resumable", "1.0.0").timeout(Duration::from_secs(10)))).await;
        });
    }

    // ---- cache

    pub async fn uso_cache(&self) -> Res<UsoCache> {
        let (miniaturas, limite_miniaturas) = self.minis.uso();
        self.banco
            .escreve(move |c| {
                cache::reve_fixados(c)?;
                let (arquivos, fixados) = c.query_row("SELECT coalesce(sum(tamanho),0),coalesce(sum(tamanho*fixado),0) FROM cache", [], |l| Ok((l.get(0)?, l.get(1)?)))?;
                Ok(UsoCache { arquivos, fixados, limite: limite(c)?, miniaturas, limite_miniaturas })
            })
            .await
    }

    pub async fn define_limite(&self, arquivos: Option<i64>, miniaturas: Option<i64>) -> Res<()> {
        if arquivos.or(miniaturas).is_some_and(|v| v < 0) {
            return erro(CodigoErro::Recusado, "O limite não pode ser negativo.");
        }
        self.banco
            .escreve(move |t| {
                for (k, v) in [("limite_cache", arquivos), ("limite_miniaturas", miniaturas)] {
                    if let Some(v) = v {
                        grava_meta(t, k, Some(&v.to_string()))?;
                    }
                }
                Ok(())
            })
            .await?;
        if let Some(v) = miniaturas {
            self.minis.define_limite(v);
        }
        self.apara().await
    }

    /// O que descia só por estar fixado e não está mais.
    fn larga_soltas(&self, v: Vec<Linha>) {
        for l in v {
            self.para(&l.id);
            let _ = std::fs::remove_file(self.parte(&l.no));
            Avisa(self, l).agora(EstadoTransferencia::Cancelada, None);
        }
    }

    async fn apara(&self) -> Res<()> {
        let lixo = self.banco.escreve(|t| cache::apara(t, limite(t)?)).await?;
        self.apaga_e_avisa(lixo);
        Ok(())
    }

    fn apaga_e_avisa(&self, lixo: Vec<PathBuf>) {
        if !lixo.is_empty() {
            cache::apaga_do_disco(lixo);
            self.avisa_pastas(FONTE, [String::new()]);
        }
    }

    pub async fn limpa_cache(&self) -> Res<()> {
        let lixo = self.banco.escreve(|t| cache::apara(t, 0)).await?;
        self.apaga_e_avisa(lixo);
        Ok(())
    }

    pub async fn fixados(&self) -> Res<Vec<ItemArquivo>> {
        self.banco.le(nos::fixados).await
    }

    /// O que ainda não está aqui é baixado por `roda_transferencias`. Fixar uma
    /// pasta vale para tudo dentro dela, inclusive o que chegar depois.
    pub async fn fixa(&self, no: String, fixado: bool) -> Res<()> {
        let (pastas, soltas) = self
            .banco
            .escreve(move |t| {
                let i = nos::item(t, &no)?;
                let mudou = t.execute(if fixado { "INSERT OR IGNORE INTO fixados(no) VALUES(?1)" } else { "DELETE FROM fixados WHERE no=?1" }, [&no])?;
                if !fixado && mudou == 0 {
                    if let Some(p) = cache::fixado_por(t, &no)? {
                        return erro(CodigoErro::Recusado, format!("Este item fica sempre aqui por causa da pasta {p}."));
                    }
                }
                cache::reve_fixados(t)?;
                let mut pastas = vec![i.pai];
                if i.tipo == TipoItem::Pasta {
                    let mut q = t.prepare_cached("WITH RECURSIVE d(id) AS (SELECT ?1 UNION SELECT n.id FROM nos n JOIN d ON n.pai=d.id WHERE n.pasta=1 AND n.apagado=0) SELECT id FROM d")?;
                    for p in q.query_map([&no], |l| l.get(0))? {
                        pastas.push(p?);
                    }
                }
                Ok((pastas, soltas(t)?))
            })
            .await?;
        self.larga_soltas(soltas);
        self.avisa_pastas(FONTE, pastas);
        self.novidade.notify_one();
        if !fixado {
            self.apara().await?;
        }
        Ok(())
    }

    /// Acha os arquivos do cache que outro programa salvou e manda a versão nova.
    pub(crate) async fn cata_editados(&self) -> Res<()> {
        let v: Vec<(String, String, i64, i64)> = self
            .banco
            .le(|c| {
                let mut q = c.prepare("SELECT no,caminho,mudado,tamanho FROM cache WHERE mudado IS NOT NULL ORDER BY peso DESC LIMIT 1000")?;
                let v = q.query_map([], |l| Ok((l.get(0)?, l.get(1)?, l.get(2)?, l.get(3)?)))?;
                Ok(v.collect::<Result<_, _>>()?)
            })
            .await?;
        let mudaram = tokio::task::spawn_blocking(move || {
            // Quem acabou de mudar pode ainda estar sendo salvo: fica para a próxima.
            let agora = agora();
            v.into_iter().filter_map(|(no, p, q, tam)| cache::mudado(Path::new(&p)).filter(|m| *m != (q, tam) && agora - m.0 > 1500).map(|m| (no, p, m))).collect::<Vec<_>>()
        })
        .await?;
        for (no, caminho, (quando, tamanho)) in mudaram {
            let (pai, antiga) = self
                .banco
                .escreve(move |t| {
                    let antiga = conteudo_mudou(t, &no, &caminho, quando, tamanho)?;
                    Ok((nos::item(t, &no)?.pai, antiga))
                })
                .await?;
            antiga.inspect(|a| self.para(a));
            self.avisa_pastas(FONTE, [pai]);
        }
        Ok(())
    }

    // ---- quem vai agora

    pub(crate) async fn roda_transferencias(&self) -> Res<()> {
        let (v, soltas) = self
            .banco
            .escreve(|t| {
                t.execute("DELETE FROM transferencias WHERE no NOT IN (SELECT id FROM nos)", [])?;
                cache::reve_fixados(t)?;
                let soltas = soltas(t)?;
                // Quem falhou também ocupa lugar: sem espaço no disco, não adianta tentar os outros mil.
                t.prepare_cached(&format!(
                    "{} INSERT INTO transferencias(id,sentido,no,nome,caminho,tamanho,criado_em,automatica)
                     SELECT lower(hex(randomblob(16))),'baixa',n.id,n.nome,'',n.tamanho,?1,1 FROM sob JOIN nos n ON n.id=sob.id
                     WHERE n.pasta=0 AND n.remoto IS NOT NULL AND n.conteudo_meu=0 AND n.apagado=0 AND n.id NOT IN (SELECT no FROM cache)
                       AND n.id NOT IN (SELECT no FROM transferencias WHERE sentido='baixa' AND destino IS NULL AND estado<>'pronta')
                     LIMIT max(0,?2-(SELECT count(*) FROM transferencias WHERE automatica=1 AND estado<>'pronta'))",
                    cache::SOB_FIXADOS
                ))?
                .execute([agora(), FIXADOS_NA_FILA])?;
                let mut q = t.prepare_cached(&format!(
                    "SELECT {COLUNAS} FROM transferencias t JOIN nos n ON n.id=t.no LEFT JOIN nos p ON p.id=n.pai
                     WHERE t.estado='fila' AND n.apagado=0 AND (sentido='baixa' OR n.pai='' OR n.remoto IS NOT NULL OR p.remoto IS NOT NULL)
                     ORDER BY t.criado_em,t.id LIMIT 50"
                ))?;
                let v = q.query_map([], linha)?;
                Ok((v.collect::<Result<Vec<_>, _>>()?, soltas))
            })
            .await?;
        self.larga_soltas(soltas);
        for l in v {
            let juntas = self.ativas.lock().unwrap().values().filter(|a| a.envio == l.envio).count();
            if juntas < JUNTAS {
                self.comeca(l);
            }
        }
        Ok(())
    }

    fn comeca(&self, l: Linha) {
        let Some(n) = self.eu.upgrade() else { return };
        let a = Ativa { envio: l.envio, parar: self.fim.child_token(), feito: Arc::new(AtomicI64::new(l.feito)), por_segundo: Arc::default() };
        {
            let mut m = self.ativas.lock().unwrap();
            if m.contains_key(&l.id) {
                return;
            }
            m.insert(l.id.clone(), a.clone());
        }
        self.tarefas.spawn(async move {
            Avisa(&n, l.clone()).agora(EstadoTransferencia::Andando, None);
            let r = tokio::select! {
                biased;
                _ = a.parar.cancelled() => Err(Erro::cancelado()),
                r = n.insiste(&l, &a) => r,
                _ = n.conta_progresso(&l, &a) => unreachable!(),
            };
            n.terminou(l, &a, r).await;
        });
    }

    async fn conta_progresso(&self, l: &Linha, a: &Ativa) {
        let (mut antes, mut em, mut media) = (a.feito.load(Ordering::Relaxed), Instant::now(), 0f64);
        loop {
            tokio::time::sleep(Duration::from_millis(120)).await;
            let feito = a.feito.load(Ordering::Relaxed);
            if feito == antes && media < 1. {
                continue;
            }
            let v = (feito - antes).max(0) as f64 / em.elapsed().as_secs_f64();
            media = if media == 0. { v } else { media * 0.85 + v * 0.15 };
            (antes, em) = (feito, Instant::now());
            a.por_segundo.store(media as i64, Ordering::Relaxed);
            Avisa(self, l.clone()).agora(EstadoTransferencia::Andando, None);
        }
    }

    /// Queda curta se resolve aqui; a longa volta para a fila.
    async fn insiste(&self, l: &Linha, a: &Ativa) -> Res<()> {
        let (mut falhas, mut longe) = (0u32, 0);
        loop {
            let r = if l.envio { self.sobe(&l.id, a).await } else { self.desce(&l.id, a).await };
            match r {
                Err(e) if e.codigo == CodigoErro::SemConexao && self.cliente.rede_ligada() => {
                    let feito = a.feito.load(Ordering::Relaxed);
                    if feito > longe {
                        (longe, falhas) = (feito, 0);
                    }
                    falhas += 1;
                    if falhas > 5 {
                        return Err(e);
                    }
                    tokio::time::sleep(Duration::from_millis(250 << falhas)).await;
                }
                r => return r,
            }
        }
    }

    async fn terminou(&self, l: Linha, a: &Ativa, r: Res<()>) {
        let feito = a.feito.load(Ordering::Relaxed);
        let falha = r.as_ref().err().filter(|e| !matches!(e.codigo, CodigoErro::SemConexao | CodigoErro::SemConta | CodigoErro::Cancelado)).cloned();
        let (id, no, mensagem) = (l.id.clone(), l.no.clone(), falha.as_ref().map(|e| e.mensagem.clone()));
        let depois = self
            .banco
            .escreve(move |t| {
                t.execute("UPDATE transferencias SET feito=CASE WHEN sentido='baixa' THEN ?2 ELSE feito END WHERE id=?1 AND estado<>'pronta'", params![id, feito])?;
                if let Some(m) = mensagem {
                    t.execute("UPDATE transferencias SET estado='falhou',erro=?2 WHERE id=?1", params![id, m])?;
                    t.execute("UPDATE fila SET estado='recusada',erro=?2 WHERE entidade='node' AND entidade_id=?1 AND tipo='enviar'", params![no, m])?;
                }
                le(t, &id)
            })
            .await;
        self.ativas.lock().unwrap().remove(&l.id);
        if let Ok(d) = depois {
            let (estado, erro) = match (&r, falha) {
                (_, Some(e)) => (EstadoTransferencia::Falhou, Some(e)),
                (Ok(()), _) if d.estado == "pronta" => (EstadoTransferencia::Pronta, None),
                (Err(e), _) if e.codigo == CodigoErro::SemConexao => (EstadoTransferencia::EsperandoRede, None),
                _ if d.estado == "pausada" => (EstadoTransferencia::Pausada, None),
                _ => (EstadoTransferencia::NaFila, None),
            };
            Avisa(self, d).agora(estado, erro);
        }
        if r.is_ok() {
            let _ = self.apara().await;
        }
        let _ = self.fins.send((l.no, r.clone()));
        // Sem rede não adianta chamar a próxima já.
        if !matches!(&r, Err(e) if e.codigo == CodigoErro::SemConexao) {
            self.novidade.notify_one();
        }
    }

    async fn anota(&self, id: &str, q: &'static str, v: impl rusqlite::ToSql + Send + 'static) -> Res<()> {
        let id = id.to_string();
        self.banco.escreve(move |t| Ok(t.execute(q, params![id, v])?)).await.map(|_| ())
    }

    // ---- enviar

    async fn sobe(&self, id: &str, a: &Ativa) -> Res<()> {
        let i = id.to_string();
        let (mut l, nome, pai, sombra, versao): (Linha, String, String, Option<Campos>, Option<i64>) = self
            .banco
            .le(move |c| {
                let l = le(c, &i)?;
                let (nome, pai, sombra, versao): (_, _, Option<String>, _) =
                    c.query_row("SELECT nome,pai,remoto,remoto_versao FROM nos WHERE id=?1", [&l.no], |r| Ok((r.get(0)?, r.get(1)?, r.get(2)?, r.get(3)?)))?;
                Ok((l, nome, pai, sombra.and_then(|s| serde_json::from_str(&s).ok()), versao))
            })
            .await?;
        let caminho = PathBuf::from(&l.caminho);
        let Some((quando, tamanho)) = cache::mudado(&caminho) else {
            return erro(CodigoErro::NaoEncontrado, format!("{} saiu do lugar antes de terminar o envio.", l.nome));
        };
        if (Some(quando), tamanho) != (l.mudado, l.tamanho) {
            // Mudou no meio: o que subiu não serve mais.
            let (id, no) = (l.id.clone(), l.no.clone());
            self.banco
                .escreve(move |t| {
                    t.execute("UPDATE transferencias SET original_mudado=?2,tamanho=?3,hash=NULL,url=NULL,feito=0 WHERE id=?1", params![id, quando, tamanho])?;
                    t.execute("UPDATE nos SET tamanho=?2 WHERE id=?1", params![no, tamanho])?;
                    t.execute("UPDATE cache SET mudado=?2,tamanho=?3 WHERE no=?1", params![no, quando, tamanho])?;
                    Ok(())
                })
                .await?;
            (l.tamanho, l.mudado, l.hash, l.url) = (tamanho, Some(quando), None, None);
        }
        let hash = match l.hash.clone() {
            Some(h) => h,
            None => {
                let (p, parar) = (caminho.clone(), a.parar.clone());
                let h = tokio::task::spawn_blocking(move || resume(&p, None, &parar)).await??;
                let (id, no, g) = (l.id.clone(), l.no.clone(), h.clone());
                self.banco
                    .escreve(move |t| {
                        t.execute("UPDATE transferencias SET hash=?2 WHERE id=?1", [&id, &g])?;
                        t.execute("UPDATE nos SET hash=?2 WHERE id=?1", [&no, &g])?;
                        t.execute("UPDATE cache SET hash=?2 WHERE no=?1", [&no, &g])?;
                        Ok(())
                    })
                    .await?;
                h
            }
        };
        let mut onde = 0;
        if let Some(url) = &l.url {
            let u = self.cliente.endereco(url)?;
            match self.cliente.manda(|h| Ok(h.head(&u).header("Tus-Resumable", "1.0.0").timeout(Duration::from_secs(20)))).await {
                Ok(r) => onde = cabecalho(&r, "upload-offset").unwrap_or(0),
                Err(e) if matches!(e.codigo, CodigoErro::NaoEncontrado | CodigoErro::Recusado) => {
                    // Ou já terminou e o arquivo foi para o lugar dele, ou o envio expirou.
                    if let Some(v) = self.chegou(&l, &hash, versao).await? {
                        return self.fecha_envio(l, hash, v).await;
                    }
                    l.url = None;
                }
                Err(e) => return Err(e),
            }
        }
        let url = match l.url.clone() {
            Some(u) => u,
            None => {
                l.hash = Some(hash.clone());
                let feito = if let Some(s) = &sombra {
                    match self.la(&l, &hash, versao).await? {
                        La::Nosso(v) => return self.fecha_envio(l, hash, v).await,
                        La::Outro(v) => return self.divide(l, v).await,
                        La::Base => {}
                    }
                    let base = l.base_versao.or(versao);
                    self.cria_envio(&l, s["name"].as_str().unwrap_or(&nome), s.get("parent_id").and_then(Value::as_str).unwrap_or(""), base).await
                } else {
                    self.cria_envio(&l, &nome, &pai, None).await
                };
                match feito {
                    // O servidor recusou a versão de base: outro aparelho chegou antes.
                    Err(e) if e.codigo == CodigoErro::Conflito && sombra.is_some() => {
                        let v = self.cliente.json(Method::GET, &format!("/api/v1/nodes/{}", l.no), None).await?;
                        return self.divide(l, v).await;
                    }
                    u => u?,
                }
            }
        };
        let u = self.cliente.endereco(&url)?;
        a.feito.store(onde, Ordering::Relaxed);
        while onde < l.tamanho {
            if cache::mudado(&caminho) != Some((quando, tamanho)) {
                self.anota(&l.id, "UPDATE transferencias SET url=?2 WHERE id=?1", None::<String>).await?;
                self.larga_url(Some(url));
                return Err(Erro::sem_conexao());
            }
            let mut n = BLOCO.min(l.tamanho - onde);
            if sombra.is_some() {
                if onde + n == l.tamanho && n > CAUDA {
                    n -= CAUDA;
                }
                if onde + n == l.tamanho {
                    if let La::Outro(v) = self.la(&l, &hash, versao).await? {
                        self.larga_url(Some(url));
                        l.hash = Some(hash);
                        return self.divide(l, v).await;
                    }
                }
            }
            let monta = |_: &reqwest::Client| {
                let mut f = std::fs::File::open(&caminho)?;
                f.seek(SeekFrom::Start(onde as u64))?;
                let feito = a.feito.clone();
                feito.store(onde, Ordering::Relaxed);
                let corpo = ReaderStream::with_capacity(tokio::io::AsyncReadExt::take(tokio::fs::File::from_std(f), n as u64), PEDACO)
                    .inspect(move |p| {
                        feito.fetch_add(p.as_ref().map_or(0, |p| p.len() as i64), Ordering::Relaxed);
                    });
                Ok(self
                    .cliente
                    .de_envio()
                    .patch(&u)
                    .header("Tus-Resumable", "1.0.0")
                    .header("Upload-Offset", onde)
                    .header(CONTENT_TYPE, "application/offset+octet-stream")
                    .header(CONTENT_LENGTH, n)
                    .body(reqwest::Body::wrap_stream(corpo)))
            };
            let r = tokio::select! {
                r = self.cliente.manda(monta) => r,
                _ = parou(&a.feito) => Err(Erro::sem_conexao()),
            };
            onde = match r {
                Ok(r) => cabecalho(&r, "upload-offset").filter(|o| *o > onde).ok_or_else(Erro::sem_conexao)?,
                // O servidor contou outro tanto: pergunta de novo onde parou.
                Err(e) if e.codigo == CodigoErro::Conflito => return Err(Erro::sem_conexao()),
                Err(e) => return Err(e),
            };
            a.feito.store(onde, Ordering::Relaxed);
            self.anota(&l.id, "UPDATE transferencias SET feito=?2 WHERE id=?1", onde).await?;
        }
        // O servidor guarda o arquivo no lugar depois de responder ao último bloco.
        let prazo = Instant::now() + Duration::from_secs(20 + l.tamanho as u64 / (20 << 20));
        let mut espera = 60;
        while Instant::now() < prazo {
            if let Some(v) = self.chegou(&l, &hash, versao).await? {
                return self.fecha_envio(l, hash, v).await;
            }
            if sombra.is_some() {
                // Recebeu tudo e ficou com o de outro aparelho: guarda o nosso ao lado.
                if let La::Outro(v) = self.la(&l, &hash, versao).await? {
                    l.hash = Some(hash);
                    return self.divide(l, v).await;
                }
            }
            tokio::time::sleep(Duration::from_millis(espera)).await;
            espera = (espera * 2).min(2000);
        }
        self.anota(&l.id, "UPDATE transferencias SET url=?2, feito=0 WHERE id=?1", None::<String>).await?;
        a.feito.store(0, Ordering::Relaxed);
        Err(Erro::sem_conexao())
    }

    async fn la(&self, l: &Linha, hash: &str, versao: Option<i64>) -> Res<La> {
        match self.cliente.json(Method::GET, &format!("/api/v1/nodes/{}", l.no), None).await {
            Ok(v) => Ok(compara(l, hash, versao, v)),
            Err(e) if e.codigo == CodigoErro::NaoEncontrado => Ok(La::Base),
            Err(e) => Err(e),
        }
    }

    async fn cria_envio(&self, l: &Linha, nome: &str, pai: &str, base: Option<i64>) -> Res<String> {
        let b = |s: &str| base64::engine::general_purpose::STANDARD.encode(s);
        let mut m = format!("filename {},node_id {}", b(nome), b(&l.no));
        if !pai.is_empty() {
            m += &format!(",parent_id {}", b(pai));
        }
        if let Some(v) = base {
            m += &format!(",base_version {}", b(&v.to_string()));
        }
        let u = self.cliente.endereco("/uploads/")?;
        let r = self
            .cliente
            .manda(|h| {
                Ok(h.post(&u)
                    .timeout(Duration::from_secs(30))
                    .header("Tus-Resumable", "1.0.0")
                    .header("Upload-Length", l.tamanho)
                    .header("Upload-Metadata", &m)
                    .header(CONTENT_LENGTH, 0))
            })
            .await;
        let r = match r {
            // A pasta sumiu de lá: a próxima sincronia traz isso e o arquivo vai para a raiz.
            Err(e) if e.codigo == CodigoErro::NaoEncontrado => {
                self.ja.notify_one();
                return Err(Erro::sem_conexao());
            }
            r => r?,
        };
        let local = r.headers().get(LOCATION).and_then(|v| v.to_str().ok()).ok_or_else(|| Erro::interno("envio sem endereço"))?;
        // Só o caminho: atrás do proxy, o endereço que ele monta pode não ser o nosso.
        let base = reqwest::Url::parse(&u).map_err(Erro::interno)?;
        let url = base.join(local).map_err(Erro::interno)?.path().to_string();
        self.anota(&l.id, "UPDATE transferencias SET url=?2, feito=0 WHERE id=?1", url.clone()).await?;
        Ok(url)
    }

    /// O nó como o servidor o tem, se o conteúdo lá já for o nosso.
    async fn chegou(&self, l: &Linha, hash: &str, versao: Option<i64>) -> Res<Option<Value>> {
        match self.cliente.json(Method::GET, &format!("/api/v1/nodes/{}", l.no), None).await {
            Ok(v) => {
                let nosso = match v["blake3_hash"].as_str() {
                    Some(h) => h == hash,
                    None => v["size_bytes"].as_i64() == Some(l.tamanho) && versao.is_none_or(|a| v["version"].as_i64() > Some(a)),
                };
                Ok(nosso.then_some(v))
            }
            Err(e) if e.codigo == CodigoErro::NaoEncontrado => Ok(None),
            Err(e) => Err(e),
        }
    }

    async fn fecha_envio(&self, l: Linha, hash: String, v: Value) -> Res<()> {
        let m = self
            .banco
            .escreve(move |t| {
                let mut m = Mexeu::default();
                t.execute("UPDATE transferencias SET estado='pronta',feito=tamanho,url=NULL,erro=NULL WHERE id=?1", [&l.id])?;
                fila::esquece_tipo(t, &l.no, fila::ENVIAR)?;
                t.execute("UPDATE nos SET conteudo_meu=0,hash=?2 WHERE id=?1", [&l.no, &hash])?;
                // O evento com as prévias pode ter chegado antes desta resposta.
                let sombra: Option<String> = t.query_row("SELECT remoto FROM nos WHERE id=?1", [&l.no], |r| r.get(0))?;
                let sombra: Option<Value> = sombra.and_then(|s| serde_json::from_str(&s).ok());
                let carga = sombra.filter(|s| s["blake3_hash"] == hash.as_str() && s["version"].as_i64() >= v["version"].as_i64()).unwrap_or(v);
                let eu = meta(t, "aparelho_id")?.unwrap_or_default();
                let e = json!({ "entity_type": NO, "entity_id": l.no, "action": "upsert", "device_id": eu, "payload": carga, "created_at": carga["updated_at"] });
                aplica_evento(t, &e, &eu, &mut m)?;
                // Enquanto subia, o nome ou a pasta podem ter mudado aqui.
                let sombra: String = t.query_row("SELECT remoto FROM nos WHERE id=?1", [&l.no], |r| r.get(0))?;
                if let Some(meu) = nos::para_remoto(t, &l.no)? {
                    if !traducao::diferenca(NO, &serde_json::from_str(&sombra)?, &meu).is_empty() {
                        fila::poe(t, fila::GRAVAR, NO, &l.no, &format!("Atualizar {}", l.nome), false)?;
                    }
                }
                Ok(m)
            })
            .await?;
        cache::apaga_do_disco(m.lixo);
        self.avisa_pastas(FONTE, m.pastas);
        Ok(())
    }

    /// O conteúdo mudou aqui e lá: o de lá fica com o item, o daqui vira outro ao lado.
    async fn divide(&self, l: Linha, la: Value) -> Res<()> {
        let novo = Uuid::now_v7().to_string();
        let guardado = PathBuf::from(&l.caminho);
        let nosso = guardado.starts_with(&self.pasta);
        let n = novo.clone();
        let raiz = self.pasta.join("arquivos").join(&novo);
        let pai = self
            .banco
            .escreve(move |t| {
                let i = nos::item(t, &l.no)?;
                let (base, ext) = nomes::separa(&i.nome, false);
                let nome = nos::nome_livre(t, &i.pai, &format!("{base} (versão deste aparelho){ext}"), false)?;
                nos::insere(t, &n, &i.pai, &nome, false, l.tamanho, None)?;
                t.execute("UPDATE nos SET conteudo_meu=1,hash=?2 WHERE id=?1", params![n, l.hash])?;
                let mut caminho = l.caminho.clone();
                if nosso {
                    std::fs::create_dir_all(&raiz)?;
                    let para = raiz.join(nomes::para_disco(&nome));
                    std::fs::rename(&l.caminho, &para)?;
                    caminho = para.to_string_lossy().into_owned();
                    cache::solta(t, &[l.no.clone()])?;
                    cache::guarda(t, &n, &caminho, l.hash.as_deref())?;
                }
                t.execute("UPDATE transferencias SET no=?2,nome=?3,caminho=?4,base_hash=NULL,base_versao=NULL,url=NULL,feito=0 WHERE id=?1", params![l.id, n, nome, caminho])?;
                fila::esquece_tipo(t, &l.no, fila::ENVIAR)?;
                volta_ao_servidor(t, &l.no)?;
                fila::poe(t, fila::ENVIAR, NO, &n, &format!("Enviar {nome}"), false)?;
                let versao = |nome: &str, tamanho: i64, hash: Value| json!({ "nome": nome, "tamanho": tamanho, "hash": hash }).as_object().cloned().unwrap();
                let (minha, deles) = (versao(&nome, l.tamanho, json!(l.hash)), versao(&i.nome, la["size_bytes"].as_i64().unwrap_or(0), la["blake3_hash"].clone()));
                let quem = Deles { em: de_data(la.get("updated_at")), aparelho: la["created_by_device_name"].as_str().map(str::to_string), aparelho_id: None };
                anota_conflito(t, "arquivos", &l.no, &i.nome, (&minha, l.mudado), (&deles, &quem), "deles", Some(&n))?;
                Ok(i.pai)
            })
            .await?;
        if let Some(d) = guardado.parent().filter(|_| nosso) {
            let _ = std::fs::remove_dir(d);
        }
        self.avisa_pastas(FONTE, [pai]);
        Ok(())
    }

    // ---- receber

    fn parte(&self, no: &str) -> PathBuf {
        self.pasta.join("baixando").join(format!("{no}.parte"))
    }

    async fn desce(&self, id: &str, a: &Ativa) -> Res<()> {
        let i = id.to_string();
        let (l, item) = self
            .banco
            .le(move |c| {
                let l = le(c, &i)?;
                let i = nos::item(c, &l.no)?;
                Ok((l, i))
            })
            .await?;
        if l.destino.is_none() && self.aqui(&l.no).await?.is_some() {
            return self.anota(&l.id, "UPDATE transferencias SET estado=?2 WHERE id=?1", "pronta").await;
        }
        let parte = self.parte(&l.no);
        std::fs::create_dir_all(parte.parent().unwrap())?;
        let mut feito = std::fs::metadata(&parte).map_or(0, |m| m.len() as i64);
        if feito > item.tamanho {
            feito = 0;
        }
        if fs4::available_space(parte.parent().unwrap())? as i64 <= item.tamanho - feito {
            return erro(CodigoErro::SemEspaco, "Não há espaço livre no disco para este arquivo.");
        }
        a.feito.store(feito, Ordering::Relaxed);
        if feito < item.tamanho || item.tamanho == 0 {
            let u = self.cliente.endereco(&format!("/api/v1/nodes/{}/content", l.no))?;
            let r = self
                .cliente
                .manda(|h| {
                    let p = h.get(&u);
                    Ok(match &item.hash {
                        Some(e) if feito > 0 => p.header(RANGE, format!("bytes={feito}-")).header(IF_RANGE, format!("\"{e}\"")),
                        _ => p,
                    })
                })
                .await?;
            let continua = r.status() == StatusCode::PARTIAL_CONTENT;
            if !continua {
                feito = 0;
                a.feito.store(0, Ordering::Relaxed);
            }
            let f = tokio::fs::OpenOptions::new().create(true).write(true).append(continua).truncate(!continua).open(&parte).await?;
            let mut f = tokio::io::BufWriter::with_capacity(PEDACO * 2, f);
            let mut s = r.bytes_stream();
            let ate_o_fim = async {
                while let Some(p) = s.next().await {
                    let p = p?;
                    f.write_all(&p).await?;
                    feito += p.len() as i64;
                    a.feito.store(feito, Ordering::Relaxed);
                }
                Ok(())
            };
            let r = self.cliente.com_rede(ate_o_fim).await;
            f.flush().await?;
            f.into_inner().sync_all().await?;
            r?;
        }
        let (p, parar) = (parte.clone(), a.parar.clone());
        let hash = tokio::task::spawn_blocking(move || resume(&p, None, &parar)).await??;
        if item.hash.as_ref().is_some_and(|h| *h != hash) {
            let _ = std::fs::remove_file(&parte);
            a.feito.store(0, Ordering::Relaxed);
            let vezes = {
                let id = l.id.clone();
                self.banco.escreve(move |t| Ok(t.query_row("UPDATE transferencias SET tentativas=tentativas+1 WHERE id=?1 RETURNING tentativas", [id], |r| r.get::<_, i64>(0))?)).await?
            };
            if vezes >= 3 {
                return erro(CodigoErro::Recusado, "O arquivo chegou diferente do que está no servidor.");
            }
            // Pode ter mudado lá enquanto descia: atualiza o item antes de tentar de novo.
            self.ja.notify_one();
            return Err(Erro::sem_conexao());
        }
        let final_ = l.destino.clone().map_or_else(|| self.onde_guarda(&l.no, &item.nome), PathBuf::from);
        let (p, g, dentro) = (parte, final_.clone(), l.destino.is_none());
        tokio::task::spawn_blocking(move || {
            if dentro {
                std::fs::create_dir_all(g.parent().unwrap())?;
            }
            if std::fs::rename(&p, &g).is_err() {
                std::fs::copy(&p, &g)?;
                std::fs::remove_file(&p)?;
            }
            Ok::<_, Erro>(())
        })
        .await??;
        let caminho = final_.to_string_lossy().into_owned();
        self.banco
            .escreve(move |t| {
                t.execute("UPDATE transferencias SET estado='pronta',feito=tamanho,erro=NULL WHERE id=?1", [&l.id])?;
                if dentro {
                    cache::guarda(t, &l.no, &caminho, Some(&hash))?;
                }
                Ok(())
            })
            .await?;
        self.avisa_pastas(FONTE, [item.pai]);
        Ok(())
    }

    /// Prévia pronta do servidor, em WebP.
    pub(crate) async fn previa(&self, hash: &str, lado: u32) -> Res<Option<Vec<u8>>> {
        let _vaga = self.previas.acquire().await.map_err(Erro::interno)?;
        let u = self.cliente.endereco(&format!("/api/v1/thumbnails/{hash}/{}", if lado <= 320 { "thumb" } else { "preview" }))?;
        match self.cliente.manda(|h| Ok(h.get(&u).timeout(Duration::from_secs(20)))).await {
            Ok(r) => Ok(Some(self.cliente.com_rede(async { Ok(confere(r).await?.bytes().await?) }).await?.to_vec())),
            Err(e) if e.codigo == CodigoErro::NaoEncontrado => Ok(None),
            Err(e) => Err(e),
        }
    }
}

pub fn limite(c: &Connection) -> Res<i64> {
    Ok(meta(c, "limite_cache")?.and_then(|v| v.parse().ok()).unwrap_or(cache::LIMITE_PADRAO))
}

/// Desiste do conteúdo daqui: o item volta a mostrar o que o servidor tem.
fn volta_ao_servidor(t: &Connection, no: &str) -> Res<()> {
    t.execute(
        "UPDATE nos SET conteudo_meu=0, hash=json_extract(remoto,'$.blake3_hash'), tamanho=coalesce(json_extract(remoto,'$.size_bytes'),tamanho) WHERE id=?1",
        [no],
    )?;
    Ok(())
}

/// Tira da lista o que só descia por estar fixado, e não está mais.
fn soltas(t: &Connection) -> Res<Vec<Linha>> {
    let onde = "t.automatica=1 AND t.estado<>'pronta' AND t.no NOT IN (SELECT id FROM sob)";
    let mut q = t.prepare_cached(&format!("{} SELECT {COLUNAS} FROM transferencias t WHERE {onde}", cache::SOB_FIXADOS))?;
    let v = q.query_map([], linha)?.collect::<Result<Vec<_>, _>>()?;
    for l in &v {
        t.prepare_cached("DELETE FROM transferencias WHERE id=?1")?.execute([&l.id])?;
    }
    Ok(v)
}

/// Tira do banco o que estava no ar pelos itens que saíram.
pub fn esquece_itens(t: &Connection, nos: &[String]) -> Res<Vec<Linha>> {
    let mut v = vec![];
    for no in nos {
        let mut q = t.prepare_cached(&format!("SELECT {COLUNAS} FROM transferencias t WHERE no=?1"))?;
        for l in q.query_map([no], linha)? {
            v.push(l?);
        }
        t.prepare_cached("DELETE FROM transferencias WHERE no=?1")?.execute([no])?;
        t.prepare_cached("DELETE FROM fixados WHERE no=?1")?.execute([no])?;
    }
    Ok(v)
}

fn cabecalho(r: &reqwest::Response, k: &str) -> Option<i64> {
    r.headers().get(k)?.to_str().ok()?.parse().ok()
}

/// Termina quando nenhum byte anda por um minuto.
async fn parou(feito: &AtomicI64) {
    let mut antes = -1;
    loop {
        let f = feito.load(Ordering::Relaxed);
        if f == antes {
            return;
        }
        antes = f;
        tokio::time::sleep(PARADO).await;
    }
}
