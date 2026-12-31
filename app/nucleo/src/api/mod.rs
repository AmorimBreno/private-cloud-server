//! A ponte com o Dart. Cada função entrega o trabalho à base do núcleo (poucas
//! threads) e espera; nenhuma ocupa a thread da interface.

pub mod tipos;

use crate::erro::{Erro, Res};
use crate::frb_generated::StreamSink;
use flutter_rust_bridge::frb;
use std::future::Future;
use std::sync::{Arc, OnceLock};
use tipos::*;

fn base() -> &'static tokio::runtime::Runtime {
    static BASE: OnceLock<tokio::runtime::Runtime> = OnceLock::new();
    BASE.get_or_init(|| {
        tokio::runtime::Builder::new_multi_thread()
            .worker_threads(2)
            .max_blocking_threads(8)
            .thread_name("nucleo")
            .enable_all()
            .build()
            .expect("o sistema não deixou criar threads")
    })
}

async fn faz<T: Send + 'static>(f: impl Future<Output = Res<T>> + Send + 'static) -> Res<T> {
    base().spawn(f).await.map_err(Erro::from)?
}

#[frb(init)]
pub fn prepara() {}

/// O núcleo aberto.
#[frb(opaque)]
pub struct Ponte(Arc<crate::Nucleo>);

impl Ponte {
    /// `versao`: a do app, que o servidor mostra em Aparelhos e usa para dizer se há outra.
    pub async fn abre(pasta: String, versao: String) -> Res<Ponte> {
        faz(async move { crate::Nucleo::abre_versao(std::path::Path::new(&pasta), &versao).await }).await.map(Ponte)
    }
    pub async fn fecha(&self) -> Res<()> {
        let n = self.0.clone();
        faz(async move {
            n.fecha().await;
            Ok(())
        })
        .await
    }
    pub fn escuta(&self, sink: StreamSink<AvisoPonte>) {
        use crate::nucleo::Aviso as A;
        self.0.escuta(move |a| {
            let vazio = AvisoPonte::default();
            let _ = sink.add(match a {
                A::Documentos { colecao, ids, de_fora } => AvisoPonte { documentos: Some(AvisoDocumentos { colecao, ids, de_fora }), ..vazio },
                A::Pasta { fonte, pasta } => AvisoPonte { pasta: Some(AvisoPasta { fonte, pasta }), ..vazio },
                A::Transferencia(t) => AvisoPonte { transferencia: Some(t), ..vazio },
                A::Sincronia(e) => AvisoPonte { sincronia: Some(e), ..vazio },
                A::Conta(sessao) => AvisoPonte { conta: Some(AvisoConta { sessao }), ..vazio },
                A::Lixeira => AvisoPonte { lixeira: true, ..vazio },
                A::Versao { id, parte } => AvisoPonte { versao: Some(AvisoVersao { id, parte }), ..vazio },
            });
        });
    }

    pub async fn documento(&self, colecao: String, id: String) -> Res<Option<Documento>> {
        let n = self.0.clone();
        faz(async move { n.documento(colecao, id).await }).await
    }
    pub async fn documentos(&self, colecao: String, limite: i32, depois_de: Option<String>) -> Res<Vec<Documento>> {
        let n = self.0.clone();
        faz(async move { n.documentos(colecao, limite, depois_de).await }).await
    }
    pub async fn busca_documentos(&self, texto: String, colecoes: Vec<String>, limite: i32) -> Res<Vec<Documento>> {
        let n = self.0.clone();
        faz(async move { n.busca_documentos(texto, colecoes, limite).await }).await
    }
    pub async fn grava_documento(&self, colecao: String, id: String, corpo: String) -> Res<Documento> {
        let n = self.0.clone();
        faz(async move { n.grava_documento(colecao, id, corpo).await }).await
    }
    pub async fn apaga_documento(&self, colecao: String, id: String) -> Res<()> {
        let n = self.0.clone();
        faz(async move { n.apaga_documento(colecao, id).await }).await
    }
    pub async fn lote_documentos(&self, mudancas: Vec<MudancaDocumento>) -> Res<()> {
        let n = self.0.clone();
        faz(async move { n.lote_documentos(mudancas).await }).await
    }

    pub async fn fontes(&self) -> Vec<Fonte> {
        self.0.fontes()
    }
    pub async fn abre_pasta(&self, caminho: String, nome: Option<String>, so_leitura: bool) -> Res<Fonte> {
        let n = self.0.clone();
        faz(async move { n.abre_pasta(caminho, nome, so_leitura).await }).await
    }
    pub async fn esquece_fonte(&self, fonte: String) -> Res<()> {
        let n = self.0.clone();
        faz(async move { n.esquece_fonte(fonte).await }).await
    }
    pub async fn lista(&self, fonte: String, pasta: String, ordem: Ordem, inicio: i32, limite: i32, tipos: Vec<TipoItem>) -> Res<PaginaArquivos> {
        let n = self.0.clone();
        faz(async move { n.lista(fonte, pasta, ordem, inicio, limite, tipos).await }).await
    }
    pub async fn renova(&self, fonte: String, pasta: String) -> Res<()> {
        let n = self.0.clone();
        faz(async move { n.renova(fonte, pasta).await }).await
    }
    pub async fn item(&self, fonte: String, id: String) -> Res<ItemArquivo> {
        let n = self.0.clone();
        faz(async move { n.item(fonte, id).await }).await
    }
    pub async fn trilha(&self, fonte: String, id: String) -> Res<Vec<ItemArquivo>> {
        let n = self.0.clone();
        faz(async move { n.trilha(fonte, id).await }).await
    }
    pub async fn busca_arquivos(&self, fonte: String, texto: String, em: String, limite: i32) -> Res<Vec<ItemArquivo>> {
        let n = self.0.clone();
        faz(async move { n.busca_arquivos(fonte, texto, em, limite).await }).await
    }
    pub async fn espaco(&self, fonte: String) -> Res<Espaco> {
        let n = self.0.clone();
        faz(async move { n.espaco(fonte).await }).await
    }
    pub async fn cria_pasta(&self, fonte: String, pai: String, nome: String, estilo: Option<String>) -> Res<ItemArquivo> {
        let n = self.0.clone();
        faz(async move { n.cria_pasta(fonte, pai, nome, estilo).await }).await
    }
    pub async fn muda_estilo(&self, fonte: String, id: String, estilo: String) -> Res<ItemArquivo> {
        let n = self.0.clone();
        faz(async move { n.muda_estilo(fonte, id, estilo).await }).await
    }
    pub async fn renomeia(&self, fonte: String, id: String, nome: String) -> Res<ItemArquivo> {
        let n = self.0.clone();
        faz(async move { n.renomeia(fonte, id, nome).await }).await
    }
    pub async fn move_itens(&self, fonte: String, ids: Vec<String>, para: String) -> Res<ResultadoItens> {
        let n = self.0.clone();
        faz(async move { n.move_itens(fonte, ids, para).await }).await
    }
    pub async fn copia_itens(&self, fonte: String, ids: Vec<String>, para: String) -> Res<ResultadoItens> {
        let n = self.0.clone();
        faz(async move { n.copia_itens(fonte, ids, para).await }).await
    }
    pub async fn para_lixeira(&self, fonte: String, ids: Vec<String>) -> Res<ResultadoItens> {
        let n = self.0.clone();
        faz(async move { n.para_lixeira(fonte, ids).await }).await
    }
    pub async fn abre_arquivo(&self, fonte: String, id: String, baixa: bool) -> Res<String> {
        let n = self.0.clone();
        faz(async move { n.abre_arquivo(fonte, id, baixa).await }).await
    }

    pub async fn miniatura(&self, n: u32, fonte: String, id: String, lado: i32, prioridade: i32) -> Res<Option<Miniatura>> {
        let nucleo = self.0.clone();
        faz(async move { nucleo.miniatura(n as u64, fonte, id, lado, prioridade).await }).await
    }
    #[frb(sync)]
    pub fn cancela_miniatura(&self, n: u32) {
        self.0.minis.cancela(n as u64);
    }

    pub async fn envia(&self, caminho: String, pasta: String, nome: Option<String>) -> Res<ItemArquivo> {
        let n = self.0.clone();
        faz(async move { n.envia(caminho, pasta, nome).await }).await
    }
    pub async fn baixa(&self, item: String, destino: Option<String>) -> Res<Transferencia> {
        let n = self.0.clone();
        faz(async move { n.baixa(item, destino).await }).await
    }
    pub async fn transferencias(&self) -> Res<Vec<Transferencia>> {
        let n = self.0.clone();
        faz(async move { n.transferencias().await }).await
    }
    pub async fn pausa(&self, id: String) -> Res<()> {
        let n = self.0.clone();
        faz(async move { n.pausa(id).await }).await
    }
    pub async fn retoma(&self, id: String) -> Res<()> {
        let n = self.0.clone();
        faz(async move { n.retoma(id).await }).await
    }
    pub async fn cancela(&self, id: String) -> Res<()> {
        let n = self.0.clone();
        faz(async move { n.cancela(id).await }).await
    }

    pub async fn uso_cache(&self) -> Res<UsoCache> {
        let n = self.0.clone();
        faz(async move { n.uso_cache().await }).await
    }
    pub async fn define_limite(&self, arquivos: Option<i64>, miniaturas: Option<i64>) -> Res<()> {
        let n = self.0.clone();
        faz(async move { n.define_limite(arquivos, miniaturas).await }).await
    }
    pub async fn fixados(&self) -> Res<Vec<ItemArquivo>> {
        let n = self.0.clone();
        faz(async move { n.fixados().await }).await
    }
    pub async fn fixa(&self, item: String, fixado: bool) -> Res<()> {
        let n = self.0.clone();
        faz(async move { n.fixa(item, fixado).await }).await
    }
    pub async fn limpa_cache(&self) -> Res<()> {
        let n = self.0.clone();
        faz(async move { n.limpa_cache().await }).await
    }

    #[frb(sync)]
    pub fn estado(&self) -> EstadoSincronia {
        self.0.estado()
    }
    pub async fn tenta(&self) -> Res<()> {
        let n = self.0.clone();
        faz(async move { n.tenta().await }).await
    }
    pub async fn liga_rede(&self, ligada: bool) {
        self.0.liga_rede(ligada);
    }
    pub async fn pendentes(&self) -> Res<Vec<MudancaPendente>> {
        let n = self.0.clone();
        faz(async move { n.pendentes().await }).await
    }
    pub async fn conflitos(&self) -> Res<Vec<Conflito>> {
        let n = self.0.clone();
        faz(async move { n.conflitos().await }).await
    }
    pub async fn resolve(&self, conflito: String, escolha: EscolhaConflito) -> Res<()> {
        let n = self.0.clone();
        faz(async move { n.resolve(conflito, escolha).await }).await
    }

    #[frb(sync)]
    pub fn sessao(&self) -> Option<Sessao> {
        self.0.sessao()
    }
    pub async fn entra(&self, nova: bool, servidor: String, usuario: String, senha: String, aparelho: String) -> Res<Sessao> {
        let n = self.0.clone();
        faz(async move { n.entra(nova, servidor, usuario, senha, aparelho).await }).await
    }
    pub async fn sai(&self) -> Res<()> {
        let n = self.0.clone();
        faz(async move { n.sai().await }).await
    }
    pub async fn situacao(&self, servidor: String) -> Res<SituacaoServidor> {
        let n = self.0.clone();
        faz(async move { n.situacao(servidor).await }).await
    }

    pub async fn lixeira(&self) -> Res<ConteudoLixeira> {
        let n = self.0.clone();
        faz(async move { n.lixeira().await }).await
    }
    pub async fn restaura_lixo(&self, itens: Vec<AlvoLixeira>) -> Res<ResultadoLixeira> {
        let n = self.0.clone();
        faz(async move { n.restaura_lixo(itens).await }).await
    }
    pub async fn exclui_lixo(&self, itens: Vec<AlvoLixeira>) -> Res<ResultadoLixeira> {
        let n = self.0.clone();
        faz(async move { n.exclui_lixo(itens).await }).await
    }
    pub async fn esvazia_lixeira(&self) -> Res<()> {
        let n = self.0.clone();
        faz(async move { n.esvazia_lixeira().await }).await
    }

    pub async fn aparelhos(&self) -> Res<Vec<Aparelho>> {
        let n = self.0.clone();
        faz(async move { n.aparelhos().await }).await
    }
    pub async fn renomeia_aparelho(&self, id: String, nome: String) -> Res<Aparelho> {
        let n = self.0.clone();
        faz(async move { n.renomeia_aparelho(id, nome).await }).await
    }
    pub async fn desconecta_aparelho(&self, id: String) -> Res<()> {
        let n = self.0.clone();
        faz(async move { n.desconecta_aparelho(id).await }).await
    }

    pub async fn procura_versao(&self) -> Res<Option<VersaoNova>> {
        let n = self.0.clone();
        faz(async move { n.procura_versao().await }).await
    }
    /// O andamento vem nos avisos; termina quando o instalador está no lugar.
    pub async fn baixa_versao(&self, id: String) -> Res<()> {
        let n = self.0.clone();
        faz(async move { n.baixa_versao(id).await }).await
    }
    #[frb(sync)]
    pub fn para_versao(&self) {
        self.0.para_versao();
    }
    pub async fn instalador(&self, id: String) -> Res<Option<String>> {
        let n = self.0.clone();
        faz(async move { n.instalador(id).await }).await
    }
}
