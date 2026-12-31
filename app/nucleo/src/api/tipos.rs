//! O que atravessa a ponte. Datas em milissegundos desde 1970.

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum CodigoErro {
    SemConexao,
    SemConta,
    SenhaErrada,
    NaoEncontrado,
    JaExiste,
    NomeInvalido,
    ForaDaRaiz,
    SoLeitura,
    SoNaNuvem,
    SemEspaco,
    SemPermissao,
    Cancelado,
    NaoSuportado,
    Conflito,
    Recusado,
    Interno,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Erro {
    pub codigo: CodigoErro,
    pub mensagem: String,
}

#[derive(Debug, Clone, PartialEq)]
pub struct Documento {
    pub colecao: String,
    pub id: String,
    pub corpo: String,
    pub versao: i64,
    pub mudado_em: i64,
    pub pendente: bool,
    pub conflito_de: Option<String>,
}

/// Sem corpo, apaga.
#[derive(Debug, Clone)]
pub struct MudancaDocumento {
    pub colecao: String,
    pub id: String,
    pub corpo: Option<String>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum TipoFonte {
    Servidor,
    PastaLocal,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Fonte {
    pub id: String,
    pub tipo: TipoFonte,
    pub nome: String,
    pub so_leitura: bool,
    pub caminho: Option<String>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash)]
pub enum TipoItem {
    Pasta,
    Imagem,
    Video,
    Audio,
    Pdf,
    Texto,
    Planilha,
    Apresentacao,
    Compactado,
    Outro,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum EstadoLocal {
    SoNaNuvem,
    NoCache,
    Fixado,
    Local,
    EsperandoEnvio,
}

#[derive(Debug, Clone, PartialEq)]
pub struct ItemArquivo {
    pub fonte: String,
    pub id: String,
    pub pai: String,
    pub nome: String,
    pub tipo: TipoItem,
    pub tamanho: i64,
    pub mudado_em: i64,
    pub estado: EstadoLocal,
    pub itens: Option<i32>,
    pub mime: Option<String>,
    pub hash: Option<String>,
    pub largura: Option<i32>,
    pub altura: Option<i32>,
    pub pendente: bool,
    pub previas: Vec<String>,
    pub estilo: Option<String>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub enum CampoOrdem {
    Nome,
    Data,
    Tamanho,
    Tipo,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub struct Ordem {
    pub por: CampoOrdem,
    pub crescente: bool,
    pub pastas_primeiro: bool,
}

impl Default for Ordem {
    fn default() -> Self {
        Ordem { por: CampoOrdem::Nome, crescente: true, pastas_primeiro: true }
    }
}

#[derive(Debug, Clone)]
pub struct PaginaArquivos {
    pub itens: Vec<ItemArquivo>,
    pub inicio: i32,
    pub total: i32,
}

#[derive(Debug, Clone, Copy)]
pub struct Espaco {
    pub usado: i64,
    pub livre: i64,
    pub total: i64,
}

#[derive(Debug, Clone)]
pub struct Falha {
    pub id: String,
    pub erro: Erro,
}

#[derive(Debug, Clone, Default)]
pub struct ResultadoItens {
    pub itens: Vec<ItemArquivo>,
    pub falhas: Vec<Falha>,
}

#[derive(Debug, Clone)]
pub struct Miniatura {
    pub bytes: Vec<u8>,
    pub largura: i32,
    pub altura: i32,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SentidoTransferencia {
    Envio,
    Recebimento,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum EstadoTransferencia {
    NaFila,
    Andando,
    Pausada,
    EsperandoRede,
    Pronta,
    Falhou,
    Cancelada,
}

#[derive(Debug, Clone)]
pub struct Transferencia {
    pub id: String,
    pub sentido: SentidoTransferencia,
    pub nome: String,
    pub item: String,
    pub feito: i64,
    pub total: i64,
    pub estado: EstadoTransferencia,
    pub por_segundo: i64,
    pub erro: Option<Erro>,
}

#[derive(Debug, Clone, Copy)]
pub struct UsoCache {
    pub arquivos: i64,
    pub fixados: i64,
    pub limite: i64,
    pub miniaturas: i64,
    pub limite_miniaturas: i64,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Sessao {
    pub servidor: String,
    pub usuario: String,
    pub aparelho: String,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Conexao {
    SemConta,
    Desconectado,
    Conectando,
    Conectado,
}

#[derive(Debug, Clone, PartialEq)]
pub struct EstadoSincronia {
    pub conexao: Conexao,
    pub pendentes: i32,
    pub conflitos: i32,
    pub recusadas: i32,
    pub trabalhando: bool,
    pub ultima_vez: Option<i64>,
    pub erro: Option<Erro>,
}

#[derive(Debug, Clone)]
pub struct MudancaPendente {
    pub id: String,
    pub descricao: String,
    pub em: i64,
    pub tentativas: i32,
    pub erro: Option<String>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum EscolhaConflito {
    Minha,
    DoServidor,
    Ambas,
}

#[derive(Debug, Clone)]
pub struct Conflito {
    pub id: String,
    pub colecao: String,
    pub alvo: String,
    pub nome: String,
    pub minha: String,
    pub do_servidor: String,
    pub em: i64,
    pub copia: Option<String>,
}

/// Um aviso por vez: só um dos campos vem preenchido.
#[derive(Debug, Clone, Default)]
pub struct AvisoPonte {
    pub documentos: Option<AvisoDocumentos>,
    pub pasta: Option<AvisoPasta>,
    pub transferencia: Option<Transferencia>,
    pub sincronia: Option<EstadoSincronia>,
    pub conta: Option<AvisoConta>,
}

#[derive(Debug, Clone)]
pub struct AvisoDocumentos {
    pub colecao: String,
    pub ids: Vec<String>,
    pub de_fora: bool,
}

#[derive(Debug, Clone)]
pub struct AvisoPasta {
    pub fonte: String,
    pub pasta: String,
}

#[derive(Debug, Clone)]
pub struct AvisoConta {
    pub sessao: Option<Sessao>,
}
