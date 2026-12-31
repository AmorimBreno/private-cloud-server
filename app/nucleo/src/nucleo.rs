//! Junta as partes e escolhe quem responde por cada fonte de arquivos.

use crate::api::tipos::*;
use crate::banco::{agora, meta, Banco};
use crate::cliente::Cliente;
use crate::cofre::Cofre;
use crate::erro::{erro, Erro, Res};
use crate::local::PastaLocal;
use crate::miniaturas::{Miniaturas, Origem, LIMITE_PADRAO};
use crate::nos::{self, FONTE};
use crate::transferencias::{self, Ativa};
use crate::{cache, documentos, nomes, sincronia};
use notify::Watcher;
use std::collections::{HashMap, HashSet};
use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex, RwLock, Weak};
use std::time::Duration;
use tokio::sync::{broadcast, Notify, Semaphore};
use tokio_util::sync::CancellationToken;
use tokio_util::task::TaskTracker;

#[derive(Debug, Clone)]
pub enum Aviso {
    Documentos { colecao: String, ids: Vec<String>, de_fora: bool },
    Pasta { fonte: String, pasta: String },
    Transferencia(Transferencia),
    Sincronia(EstadoSincronia),
    Conta(Option<Sessao>),
    Lixeira,
    Versao { id: String, parte: f64 },
}

const PASTAS_VIGIADAS: usize = 6;
type Ouvinte = Box<dyn Fn(Aviso) + Send + Sync>;

#[derive(Default)]
struct Vigia {
    olho: Option<notify::RecommendedWatcher>,
    pastas: Vec<(PathBuf, String, String)>,
    mudou: HashSet<(String, String)>,
}

pub struct Nucleo {
    pub banco: Arc<Banco>,
    pub minis: Miniaturas,
    locais: RwLock<HashMap<String, Arc<PastaLocal>>>,
    ouvinte: RwLock<Option<Ouvinte>>,
    vigia: Mutex<Vigia>,
    pub(crate) eu: Weak<Nucleo>,
    pub(crate) pasta: PathBuf,
    pub(crate) cliente: Cliente,
    pub(crate) estado: Mutex<EstadoSincronia>,
    /// Alguém pediu para tentar já.
    pub(crate) ja: Arc<Notify>,
    /// A fila ganhou trabalho.
    pub(crate) novidade: Arc<Notify>,
    pub(crate) fim: CancellationToken,
    pub(crate) tarefas: TaskTracker,
    pub(crate) ativas: Mutex<HashMap<String, Ativa>>,
    pub(crate) fins: broadcast::Sender<(String, Res<()>)>,
    pub(crate) previas: Semaphore,
    contada: Mutex<Option<Sessao>>,
    pub(crate) versao: crate::atualizacoes::Baixando,
}

impl Nucleo {
    pub async fn abre(pasta: &Path) -> Res<Arc<Nucleo>> {
        Self::abre_versao(pasta, crate::cliente::VERSAO_APP).await
    }

    pub async fn abre_versao(pasta: &Path, versao: &str) -> Res<Arc<Nucleo>> {
        std::fs::create_dir_all(pasta)?;
        let banco = Arc::new(Banco::abre(&pasta.join("dados.db"))?);
        let (fontes, limite_minis) = banco
            .le(|c| {
                let mut q = c.prepare("SELECT id,nome,caminho,so_leitura FROM fontes ORDER BY criado_em")?;
                let v = q.query_map([], |l| {
                    Ok(Fonte { id: l.get(0)?, tipo: TipoFonte::PastaLocal, nome: l.get(1)?, caminho: l.get(2)?, so_leitura: l.get(3)? })
                })?;
                let limite = crate::banco::meta(c, "limite_miniaturas")?.and_then(|v| v.parse().ok());
                Ok((v.collect::<Result<Vec<_>, _>>()?, limite))
            })
            .await?;
        let minis = Miniaturas::novas(&pasta.join("miniaturas.db"), limite_minis.unwrap_or(LIMITE_PADRAO))?;
        let cliente = Cliente::novo(banco.clone(), Cofre::novo(pasta), versao).await?;
        let sessao = cliente.sessao();
        let n = Arc::new_cyclic(|eu| Nucleo {
            banco,
            minis,
            locais: RwLock::new(fontes.into_iter().map(|f| (f.id.clone(), Arc::new(PastaLocal::nova(f)))).collect()),
            ouvinte: RwLock::default(),
            vigia: Mutex::default(),
            eu: eu.clone(),
            pasta: pasta.to_path_buf(),
            cliente,
            estado: Mutex::new(EstadoSincronia {
                conexao: if sessao.is_some() { Conexao::Desconectado } else { Conexao::SemConta },
                pendentes: 0,
                conflitos: 0,
                recusadas: 0,
                trabalhando: false,
                ultima_vez: None,
                erro: None,
            }),
            ja: Arc::default(),
            novidade: Arc::default(),
            fim: CancellationToken::new(),
            tarefas: TaskTracker::new(),
            ativas: Mutex::default(),
            fins: broadcast::channel(64).0,
            previas: Semaphore::new(4),
            contada: Mutex::new(sessao),
            versao: Default::default(),
        });
        n.arruma().await?;
        n.conta_estado(|_| ()).await;
        sincronia::liga(&n);
        Ok(n)
    }

    /// Restos de uma queda: arquivos sem dono no cache e transferências antigas.
    async fn arruma(&self) -> Res<()> {
        let donos: HashSet<String> = self
            .banco
            .escreve(|t| {
                t.execute("DELETE FROM transferencias WHERE estado='pronta' AND criado_em<?1", [agora() - 7 * 24 * 3600 * 1000])?;
                let mut q = t.prepare("SELECT no FROM cache")?;
                let v = q.query_map([], |l| l.get(0))?;
                Ok(v.collect::<Result<_, _>>()?)
            })
            .await?;
        let pasta = self.pasta.join("arquivos");
        tokio::task::spawn_blocking(move || {
            for d in std::fs::read_dir(pasta).into_iter().flatten().flatten() {
                if !donos.contains(d.file_name().to_string_lossy().as_ref()) {
                    let _ = std::fs::remove_dir_all(d.path());
                }
            }
        })
        .await?;
        Ok(())
    }

    pub async fn fecha(&self) {
        *self.ouvinte.write().unwrap() = None;
        self.fim.cancel();
        self.tarefas.close();
        let _ = tokio::time::timeout(Duration::from_secs(5), self.tarefas.wait()).await;
        *self.vigia.lock().unwrap() = Vigia::default();
        self.banco.fecha();
        self.minis.fecha();
    }

    pub fn escuta(&self, f: impl Fn(Aviso) + Send + Sync + 'static) {
        *self.ouvinte.write().unwrap() = Some(Box::new(f));
    }
    pub fn avisa(&self, a: Aviso) {
        if let Some(f) = self.ouvinte.read().unwrap().as_ref() {
            f(a);
        }
    }
    pub fn avisa_pastas(&self, fonte: &str, pastas: impl IntoIterator<Item = String>) {
        for p in pastas.into_iter().collect::<HashSet<_>>() {
            self.avisa(Aviso::Pasta { fonte: fonte.into(), pasta: p });
        }
    }
    /// A fila ganhou trabalho.
    fn acorda(&self) {
        self.novidade.notify_one();
    }

    // ---- conta e conexão

    pub fn sessao(&self) -> Option<Sessao> {
        self.cliente.sessao()
    }
    /// Avisa se a conta entrou, saiu ou venceu desde a última vez.
    pub(crate) fn conta_mudou(&self) {
        let s = self.cliente.sessao();
        let mut c = self.contada.lock().unwrap();
        if *c != s {
            *c = s.clone();
            drop(c);
            self.avisa(Aviso::Conta(s));
        }
    }
    pub async fn entra(&self, nova: bool, servidor: String, usuario: String, senha: String, aparelho: String) -> Res<Sessao> {
        let s = self.cliente.entra(if nova { "setup" } else { "login" }, &servidor, &usuario, &senha, &aparelho).await?;
        self.troca_dono().await?;
        self.conta_mudou();
        self.ja.notify_one();
        Ok(s)
    }
    pub async fn situacao(&self, servidor: String) -> Res<SituacaoServidor> {
        self.cliente.situacao(&servidor).await
    }
    pub async fn sai(&self) -> Res<()> {
        self.cliente.sai().await?;
        for a in self.ativas.lock().unwrap().values() {
            a.para();
        }
        self.conta_mudou();
        self.ja.notify_one();
        Ok(())
    }

    pub fn estado(&self) -> EstadoSincronia {
        self.estado.lock().unwrap().clone()
    }
    pub fn liga_rede(&self, ligada: bool) {
        self.cliente.liga_rede(ligada);
        self.ja.notify_one();
    }
    /// Tenta já, e dá outra chance ao que tinha sido recusado.
    pub async fn tenta(&self) -> Res<()> {
        self.banco
            .escreve(|t| {
                crate::fila::tenta_de_novo(t)?;
                t.execute("UPDATE transferencias SET estado='fila',tentativas=0,erro=NULL WHERE estado='falhou'", [])?;
                Ok(())
            })
            .await?;
        self.ja.notify_one();
        Ok(())
    }

    // ---- documentos

    pub async fn documento(&self, colecao: String, id: String) -> Res<Option<Documento>> {
        self.banco.le(move |c| documentos::le(c, &colecao, &id)).await
    }
    pub async fn documentos(&self, colecao: String, limite: i32, depois_de: Option<String>) -> Res<Vec<Documento>> {
        self.banco.le(move |c| documentos::lista(c, &colecao, limite, depois_de.as_deref())).await
    }
    pub async fn busca_documentos(&self, texto: String, colecoes: Vec<String>, limite: i32) -> Res<Vec<Documento>> {
        self.banco.le(move |c| documentos::busca(c, &texto, &colecoes, limite)).await
    }
    pub async fn grava_documento(&self, colecao: String, id: String, corpo: String) -> Res<Documento> {
        let d = self.banco.escreve(move |t| documentos::grava(t, &colecao, &id, &corpo, None)).await?;
        self.avisa(Aviso::Documentos { colecao: d.colecao.clone(), ids: vec![d.id.clone()], de_fora: false });
        self.acorda();
        Ok(d)
    }
    pub async fn apaga_documento(&self, colecao: String, id: String) -> Res<()> {
        self.lote_documentos(vec![MudancaDocumento { colecao, id, corpo: None }]).await
    }
    pub async fn lote_documentos(&self, mudancas: Vec<MudancaDocumento>) -> Res<()> {
        let mut por: HashMap<String, Vec<String>> = HashMap::new();
        for m in &mudancas {
            por.entry(m.colecao.clone()).or_default().push(m.id.clone());
        }
        let some = mudancas.iter().any(|m| m.corpo.is_none() && matches!(crate::traducao::entidade(&m.colecao), Some(e) if e != "media_entry"));
        self.banco.escreve(move |t| documentos::lote(t, &mudancas)).await?;
        if some {
            self.avisa(Aviso::Lixeira);
        }
        for (colecao, ids) in por {
            let ids = if ids.len() > 200 { vec![] } else { ids };
            self.avisa(Aviso::Documentos { colecao, ids, de_fora: false });
        }
        self.acorda();
        Ok(())
    }

    // ---- fontes

    pub fn fontes(&self) -> Vec<Fonte> {
        let mut v = vec![Fonte { id: FONTE.into(), tipo: TipoFonte::Servidor, nome: "Meu drive".into(), so_leitura: false, caminho: None }];
        let mut l: Vec<_> = self.locais.read().unwrap().values().map(|p| p.fonte.clone()).collect();
        l.sort_by_key(|f| nomes::chave(&f.nome));
        v.append(&mut l);
        v
    }

    pub async fn abre_pasta(&self, caminho: String, nome: Option<String>, so_leitura: bool) -> Res<Fonte> {
        let p = PathBuf::from(&caminho);
        if !p.is_absolute() {
            return erro(CodigoErro::NaoEncontrado, "Escolha uma pasta pelo caminho completo.");
        }
        let q = p.clone();
        let m = tokio::task::spawn_blocking(move || std::fs::metadata(q)).await??;
        if !m.is_dir() {
            return erro(CodigoErro::NaoEncontrado, "Este caminho não é uma pasta.");
        }
        let nome = nome.or_else(|| p.file_name().map(|n| n.to_string_lossy().into_owned())).unwrap_or_else(|| caminho.clone());
        let f = Fonte { id: format!("local-{}", &blake3::hash(caminho.as_bytes()).to_hex()[..16]), tipo: TipoFonte::PastaLocal, nome, so_leitura, caminho: Some(caminho) };
        let g = f.clone();
        self.banco
            .escreve(move |t| {
                t.execute("INSERT OR REPLACE INTO fontes VALUES(?1,?2,?3,?4,?5)", rusqlite::params![g.id, g.nome, g.caminho, g.so_leitura, agora()])?;
                Ok(())
            })
            .await?;
        self.locais.write().unwrap().insert(f.id.clone(), Arc::new(PastaLocal::nova(f.clone())));
        Ok(f)
    }

    pub async fn esquece_fonte(&self, fonte: String) -> Res<()> {
        self.locais.write().unwrap().remove(&fonte);
        self.banco.escreve(move |t| Ok(t.execute("DELETE FROM fontes WHERE id=?1", [fonte])?)).await.map(|_| ())
    }

    fn local(&self, fonte: &str) -> Res<Arc<PastaLocal>> {
        self.locais.read().unwrap().get(fonte).cloned().ok_or_else(|| Erro::novo(CodigoErro::NaoEncontrado, "Esta pasta não está mais ligada ao app."))
    }

    /// Roda na pasta local fora das threads do tokio: disco pode demorar.
    async fn no_disco<T: Send + 'static>(&self, fonte: &str, f: impl FnOnce(&PastaLocal) -> Res<T> + Send + 'static) -> Res<T> {
        let p = self.local(fonte)?;
        tokio::task::spawn_blocking(move || f(&p)).await?
    }

    // ---- arquivos

    pub async fn lista(&self, fonte: String, pasta: String, ordem: Ordem, inicio: i32, limite: i32, tipos: Vec<TipoItem>) -> Res<PaginaArquivos> {
        if fonte == FONTE {
            return self.banco.le(move |c| nos::lista(c, &pasta, ordem, inicio, limite, &tipos)).await;
        }
        let p = pasta.clone();
        let (pagina, mut faltam) = self.no_disco(&fonte, move |l| l.lista(&p, ordem, inicio, limite, &tipos)).await?;
        self.vigia(&fonte, &pasta);
        if !faltam.is_empty() {
            let (eu, l) = (self.eu.clone(), self.local(&fonte)?);
            tokio::task::spawn_blocking(move || {
                l.conta(&mut faltam);
                if let Some(n) = eu.upgrade() {
                    n.avisa_pastas(&fonte, [pasta]);
                }
            });
        }
        Ok(pagina)
    }

    pub async fn renova(&self, fonte: String, pasta: String) -> Res<()> {
        if fonte == FONTE {
            self.acorda();
        } else {
            self.local(&fonte)?.esquece(&pasta);
            self.avisa_pastas(&fonte, [pasta]);
        }
        Ok(())
    }

    pub async fn item(&self, fonte: String, id: String) -> Res<ItemArquivo> {
        if fonte == FONTE {
            return self.banco.le(move |c| nos::item(c, &id)).await;
        }
        self.no_disco(&fonte, move |l| l.item(&id)).await
    }

    pub async fn trilha(&self, fonte: String, id: String) -> Res<Vec<ItemArquivo>> {
        if fonte == FONTE {
            return self.banco.le(move |c| nos::trilha(c, &id)).await;
        }
        self.no_disco(&fonte, move |l| l.trilha(&id)).await
    }

    pub async fn busca_arquivos(&self, fonte: String, texto: String, em: String, limite: i32) -> Res<Vec<ItemArquivo>> {
        if fonte == FONTE {
            return self.banco.le(move |c| nos::busca(c, &texto, &em, limite)).await;
        }
        self.no_disco(&fonte, move |l| l.procura(&texto, &em, limite)).await
    }

    pub async fn espaco(&self, fonte: String) -> Res<Espaco> {
        if fonte == FONTE {
            let (usado, v, mut r) = self.banco.le(|c| Ok((nos::usado(c)?, meta(c, "espaco")?, nos::resumo(c)?))).await?;
            // O último que o servidor contou; sem nunca ter conectado, zero.
            let v: serde_json::Value = v.and_then(|v| serde_json::from_str(&v).ok()).unwrap_or_default();
            let n = |k: &str| v[k].as_i64().unwrap_or(0);
            r.bytes_notas = v["notes"]["bytes"].as_i64().unwrap_or(0);
            r.bytes_obras = v["entertainment"]["bytes"].as_i64().unwrap_or(0);
            return Ok(Espaco { usado, livre: n("disk_free_bytes"), total: n("disk_total_bytes"), resumo: Some(r) });
        }
        self.no_disco(&fonte, |l| l.espaco()).await
    }

    pub async fn cria_pasta(&self, fonte: String, pai: String, nome: String, estilo: Option<String>) -> Res<ItemArquivo> {
        let i = if fonte == FONTE {
            self.banco.escreve(move |t| nos::cria_pasta(t, &pai, &nome, estilo.as_deref())).await?
        } else {
            self.no_disco(&fonte, move |l| l.cria_pasta(&pai, &nome)).await?
        };
        self.mudou_itens(&fonte, [i.pai.clone()]);
        Ok(i)
    }

    pub async fn muda_estilo(&self, fonte: String, id: String, estilo: String) -> Res<ItemArquivo> {
        if fonte != FONTE {
            return erro(CodigoErro::NaoSuportado, "A aparência só pode mudar nas pastas do servidor.");
        }
        let i = self.banco.escreve(move |t| nos::muda_estilo(t, &id, &estilo)).await?;
        self.mudou_itens(&fonte, [i.pai.clone()]);
        Ok(i)
    }

    pub async fn renomeia(&self, fonte: String, id: String, nome: String) -> Res<ItemArquivo> {
        let i = if fonte == FONTE {
            self.banco.escreve(move |t| nos::renomeia(t, &id, &nome)).await?
        } else {
            self.no_disco(&fonte, move |l| l.renomeia(&id, &nome)).await?
        };
        self.mudou_itens(&fonte, [i.pai.clone()]);
        Ok(i)
    }

    pub async fn move_itens(&self, fonte: String, ids: Vec<String>, para: String) -> Res<ResultadoItens> {
        let destino = para.clone();
        let (r, mut pastas) = if fonte == FONTE {
            self.banco
                .escreve(move |t| {
                    let r = nos::move_(t, &ids, &para)?;
                    // Pode ter entrado numa pasta fixada, ou saído.
                    crate::cache::reve_fixados(t)?;
                    Ok(r)
                })
                .await?
        } else {
            let pais = ids.iter().map(|i| i.rsplit_once('/').map_or("", |p| p.0).to_string()).collect();
            (self.no_disco(&fonte, move |l| l.copia_ou_move(&ids, &para, true)).await?, pais)
        };
        pastas.push(destino);
        self.mudou_itens(&fonte, pastas);
        Ok(r)
    }

    pub async fn copia_itens(&self, fonte: String, ids: Vec<String>, para: String) -> Res<ResultadoItens> {
        let destino = para.clone();
        let r = if fonte == FONTE {
            self.banco.escreve(move |t| nos::copia(t, &ids, &para)).await?
        } else {
            self.no_disco(&fonte, move |l| l.copia_ou_move(&ids, &para, false)).await?
        };
        self.mudou_itens(&fonte, [destino]);
        Ok(r)
    }

    pub async fn para_lixeira(&self, fonte: String, ids: Vec<String>) -> Res<ResultadoItens> {
        let r = if fonte == FONTE {
            let (r, linhas, lixo) = self
                .banco
                .escreve(move |t| {
                    let (r, todos) = nos::para_lixeira(t, &ids)?;
                    Ok((r, transferencias::esquece_itens(t, &todos)?, cache::solta(t, &todos)?))
                })
                .await?;
            self.solta_itens(linhas, lixo);
            self.avisa(Aviso::Lixeira);
            r
        } else {
            self.no_disco(&fonte, move |l| l.para_lixeira(&ids)).await?
        };
        self.mudou_itens(&fonte, r.itens.iter().map(|i| i.pai.clone()).collect::<Vec<_>>());
        Ok(r)
    }

    pub(crate) fn mudou_itens(&self, fonte: &str, pastas: impl IntoIterator<Item = String>) {
        self.avisa_pastas(fonte, pastas);
        if fonte == FONTE {
            self.acorda();
        }
    }

    pub async fn abre_arquivo(&self, fonte: String, id: String, baixa: bool) -> Res<String> {
        if fonte == FONTE {
            return self.abre_do_servidor(id, baixa).await;
        }
        let p = self.no_disco(&fonte, move |l| l.abre(&id, baixa)).await?;
        Ok(p.to_string_lossy().into_owned())
    }

    // ---- miniaturas

    /// Nulo quando não há miniatura ou o pedido `n` foi cancelado.
    pub async fn miniatura(&self, n: u64, fonte: String, id: String, lado: i32, prioridade: i32) -> Res<Option<Miniatura>> {
        let sinal = self.minis.registra(n);
        let r = tokio::select! {
            _ = sinal.cancelled() => Ok(None),
            r = self.miniatura_ate_o_fim(fonte, id, lado.clamp(16, 4096) as u32, prioridade, sinal.clone()) => r,
        };
        self.minis.terminou(n);
        r
    }

    async fn miniatura_ate_o_fim(&self, fonte: String, id: String, lado: u32, prioridade: i32, sinal: CancellationToken) -> Res<Option<Miniatura>> {
        // Passos de 32: a janela mudar de tamanho não refaz tudo.
        let lado = lado.div_ceil(32) * 32;
        if fonte == FONTE {
            return self.miniatura_do_servidor(id, lado, prioridade, sinal).await;
        }
        if !nomes::tem_miniatura(&id) {
            return Ok(None);
        }
        let (caminho, versao) = match self.no_disco(&fonte, move |l| l.para_miniatura(&id)).await {
            Err(e) if e.codigo == CodigoErro::SoNaNuvem => return Ok(None),
            r => r?,
        };
        self.reduz(Origem::Arquivo(caminho), &versao, lado, prioridade, sinal).await
    }

    async fn miniatura_do_servidor(&self, id: String, lado: u32, prioridade: i32, sinal: CancellationToken) -> Res<Option<Miniatura>> {
        let (nome, hash, com_previa, caminho): (String, Option<String>, bool, Option<String>) = self
            .banco
            .le(move |c| {
                if let Some(h) = crate::lixeira::previa(c, &id)? {
                    return Ok((String::new(), Some(h), true, None));
                }
                Ok(c.query_row(
                    "SELECT nome,hash,com_previa,coalesce((SELECT caminho FROM cache WHERE no=n.id),(SELECT caminho FROM transferencias WHERE no=n.id AND sentido='envio' AND n.conteudo_meu=1))
                     FROM nos n WHERE id=?1 AND apagado=0",
                    [id],
                    |l| Ok((l.get(0)?, l.get(1)?, l.get(2)?, l.get(3)?)),
                )?)
            })
            .await?;
        if let Some(p) = caminho.map(PathBuf::from).filter(|_| nomes::tem_miniatura(&nome)) {
            if let Some((quando, tamanho)) = cache::mudado(&p) {
                let versao = format!("{}|{quando}|{tamanho}", p.display());
                return self.reduz(Origem::Arquivo(p), &versao, lado, prioridade, sinal).await;
            }
        }
        let Some(hash) = hash.filter(|_| com_previa) else { return Ok(None) };
        let versao = format!("servidor|{hash}");
        if let Some(m) = self.minis.guardada(&Miniaturas::chave(&versao, lado)) {
            return Ok(Some(m));
        }
        let Some(bytes) = self.previa(&hash, lado).await? else { return Ok(None) };
        self.reduz(Origem::Bytes(bytes), &versao, lado, prioridade, sinal).await
    }

    async fn reduz(&self, origem: Origem, versao: &str, lado: u32, prioridade: i32, sinal: CancellationToken) -> Res<Option<Miniatura>> {
        let chave = Miniaturas::chave(versao, lado);
        if let Some(m) = self.minis.guardada(&chave) {
            return Ok(Some(m));
        }
        self.minis.faz(chave, origem, lado, prioridade, sinal).await
    }

    // ---- mudanças feitas por outros programas

    fn vigia(&self, fonte: &str, pasta: &str) {
        let Ok(l) = self.local(fonte) else { return };
        let Ok(caminho) = l.caminho(pasta, true) else { return };
        let mut v = self.vigia.lock().unwrap();
        if let Some(i) = v.pastas.iter().position(|p| p.0 == caminho) {
            let p = v.pastas.remove(i);
            v.pastas.push(p);
            return;
        }
        if v.olho.is_none() {
            let (eu, base) = (self.eu.clone(), tokio::runtime::Handle::current());
            v.olho = notify::recommended_watcher(move |e: notify::Result<notify::Event>| {
                let (Ok(e), Some(n)) = (e, eu.upgrade()) else { return };
                if !matches!(e.kind, notify::EventKind::Access(_)) {
                    n.viu(&e.paths, &base);
                }
            })
            .ok();
        }
        let velha = (v.pastas.len() >= PASTAS_VIGIADAS).then(|| v.pastas.remove(0).0);
        // Unidade virtual pode não saber avisar: aí vale o `renova`.
        let Some(olho) = v.olho.as_mut() else { return };
        velha.map(|x| olho.unwatch(&x));
        if olho.watch(&caminho, notify::RecursiveMode::NonRecursive).is_ok() {
            v.pastas.push((caminho, fonte.to_string(), pasta.to_string()));
        }
    }

    fn viu(&self, caminhos: &[PathBuf], base: &tokio::runtime::Handle) {
        let mut v = self.vigia.lock().unwrap();
        let primeira = v.mudou.is_empty();
        let achou: Vec<_> =
            v.pastas.iter().filter(|p| caminhos.iter().any(|c| c == &p.0 || c.parent() == Some(&p.0))).map(|p| (p.1.clone(), p.2.clone())).collect();
        if achou.is_empty() {
            return;
        }
        v.mudou.extend(achou);
        if primeira {
            // Espera a rajada passar para avisar uma vez só.
            let eu = self.eu.clone();
            base.spawn(async move {
                tokio::time::sleep(Duration::from_millis(200)).await;
                let Some(n) = eu.upgrade() else { return };
                let mudou = std::mem::take(&mut n.vigia.lock().unwrap().mudou);
                for (fonte, pasta) in mudou {
                    if let Ok(l) = n.local(&fonte) {
                        l.esquece(&pasta);
                        n.avisa_pastas(&fonte, [pasta]);
                    }
                }
            });
        }
    }
}
