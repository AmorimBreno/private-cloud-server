pub use crate::api::tipos::{CodigoErro, Erro};

pub type Res<T> = Result<T, Erro>;

pub fn erro<T>(codigo: CodigoErro, mensagem: impl Into<String>) -> Res<T> {
    Err(Erro::novo(codigo, mensagem))
}

impl Erro {
    pub fn novo(codigo: CodigoErro, mensagem: impl Into<String>) -> Self {
        Erro { codigo, mensagem: mensagem.into() }
    }
    pub fn interno(detalhe: impl std::fmt::Display) -> Self {
        Erro::novo(CodigoErro::Interno, format!("Algo deu errado no aplicativo ({detalhe})."))
    }
    pub fn nao_encontrado() -> Self {
        Erro::novo(CodigoErro::NaoEncontrado, "Este item não está mais aqui.")
    }
    pub fn sem_conexao() -> Self {
        Erro::novo(CodigoErro::SemConexao, "Sem conexão com o servidor.")
    }
    pub fn sem_conta() -> Self {
        Erro::novo(CodigoErro::SemConta, "Entre na conta para continuar.")
    }
    pub fn cancelado() -> Self {
        Erro::novo(CodigoErro::Cancelado, "Cancelado.")
    }
    pub fn so_na_nuvem() -> Self {
        Erro::novo(CodigoErro::SoNaNuvem, "Este arquivo ainda não está neste aparelho.")
    }
}

impl std::fmt::Display for Erro {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.write_str(&self.mensagem)
    }
}
impl std::error::Error for Erro {}

impl From<std::io::Error> for Erro {
    fn from(e: std::io::Error) -> Self {
        use std::io::ErrorKind as K;
        let (c, m) = match e.kind() {
            K::NotFound => return Erro::nao_encontrado(),
            K::PermissionDenied => (CodigoErro::SemPermissao, "Sem permissão para mexer neste item. Ele pode estar aberto em outro programa."),
            K::AlreadyExists => (CodigoErro::JaExiste, "Já existe um item com este nome aqui."),
            K::StorageFull | K::QuotaExceeded => (CodigoErro::SemEspaco, "Não há espaço livre no disco."),
            K::ReadOnlyFilesystem => (CodigoErro::SoLeitura, "Este disco só permite leitura."),
            K::InvalidFilename => (CodigoErro::NomeInvalido, "Este nome não pode ser usado."),
            _ => return Erro::novo(CodigoErro::Interno, format!("O disco respondeu com um erro ({e}).")),
        };
        Erro::novo(c, m)
    }
}

impl From<rusqlite::Error> for Erro {
    fn from(e: rusqlite::Error) -> Self {
        match &e {
            rusqlite::Error::QueryReturnedNoRows => Erro::nao_encontrado(),
            rusqlite::Error::SqliteFailure(f, _) if f.code == rusqlite::ErrorCode::DiskFull => {
                Erro::novo(CodigoErro::SemEspaco, "Não há espaço livre no disco.")
            }
            _ => Erro::interno(format!("banco: {e}")),
        }
    }
}

impl From<serde_json::Error> for Erro {
    fn from(e: serde_json::Error) -> Self {
        Erro::interno(format!("dados: {e}"))
    }
}

impl From<tokio::task::JoinError> for Erro {
    fn from(e: tokio::task::JoinError) -> Self {
        Erro::interno(format!("tarefa: {e}"))
    }
}

impl From<reqwest::Error> for Erro {
    fn from(e: reqwest::Error) -> Self {
        if e.is_decode() && !e.is_timeout() && !e.is_body() {
            Erro::interno("resposta do servidor fora do esperado")
        } else {
            Erro::sem_conexao()
        }
    }
}
