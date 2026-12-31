//! Conversa com o servidor: conta, renovação da entrada e erros em português.

use crate::api::tipos::Sessao;
use crate::banco::{grava_meta, meta, Banco};
use crate::cofre::Cofre;
use crate::erro::{erro, CodigoErro, Erro, Res};
use reqwest::{Method, RequestBuilder, Response, StatusCode};
use serde::Deserialize;
use serde_json::{json, Value};
use std::future::Future;
use std::sync::{Arc, RwLock};
use std::time::{Duration, Instant};
use tokio::sync::{watch, Mutex};

const PLATAFORMA: &str = if cfg!(windows) {
    "windows"
} else if cfg!(target_os = "android") {
    "android"
} else {
    "linux"
};
pub const VERSAO_APP: &str = env!("CARGO_PKG_VERSION");

#[derive(Deserialize)]
struct Entrada {
    access_token: String,
    refresh_token: String,
    expires_in_seconds: u64,
    user_id: String,
    device_id: String,
}

pub struct Cliente {
    http: reqwest::Client,
    /// Sem limite de espera pela resposta: ela só vem depois do bloco inteiro.
    envio: reqwest::Client,
    banco: Arc<Banco>,
    cofre: Cofre,
    /// Chave de acesso e quando vence. A trava também impede duas renovações ao mesmo tempo.
    acesso: Mutex<Option<(String, Instant)>>,
    sessao: RwLock<Option<Sessao>>,
    rede: watch::Sender<bool>,
}

impl Cliente {
    pub async fn novo(banco: Arc<Banco>, cofre: Cofre) -> Res<Self> {
        let base = || {
            reqwest::Client::builder()
                .connect_timeout(Duration::from_secs(8))
                .pool_max_idle_per_host(4)
                .user_agent(concat!("meu-drive/", env!("CARGO_PKG_VERSION")))
                .no_proxy()
        };
        let http = base().read_timeout(Duration::from_secs(60)).build().map_err(Erro::interno)?;
        let envio = base().build().map_err(Erro::interno)?;
        let guardada = banco
            .le(|c| {
                Ok(match (meta(c, "servidor")?, meta(c, "usuario")?, meta(c, "aparelho")?) {
                    (Some(servidor), Some(usuario), Some(aparelho)) => Some(Sessao { servidor, usuario, aparelho }),
                    _ => None,
                })
            })
            .await?;
        let sessao = guardada.filter(|_| cofre.le().is_some());
        Ok(Cliente { http, envio, banco, cofre, acesso: Mutex::new(None), sessao: RwLock::new(sessao), rede: watch::Sender::new(true) })
    }

    pub fn sessao(&self) -> Option<Sessao> {
        self.sessao.read().unwrap().clone()
    }
    pub fn liga_rede(&self, ligada: bool) {
        self.rede.send_replace(ligada);
    }
    pub fn rede_ligada(&self) -> bool {
        *self.rede.borrow()
    }

    /// Desligar a rede interrompe na hora o que estiver no ar.
    pub async fn com_rede<T>(&self, f: impl Future<Output = Res<T>>) -> Res<T> {
        let mut r = self.rede.subscribe();
        tokio::select! {
            biased;
            _ = r.wait_for(|l| !l) => Err(Erro::sem_conexao()),
            v = f => v,
        }
    }

    pub fn endereco(&self, caminho: &str) -> Res<String> {
        let s = self.sessao().ok_or_else(Erro::sem_conta)?;
        Ok(format!("{}{caminho}", s.servidor))
    }

    pub async fn chave(&self, recusada: Option<&str>) -> Res<String> {
        let mut a = self.acesso.lock().await;
        if let Some((t, vence)) = a.as_ref() {
            if *vence > Instant::now() && recusada != Some(t) {
                return Ok(t.clone());
            }
        }
        let renova = self.cofre.le().ok_or_else(Erro::sem_conta)?;
        let url = self.endereco("/api/v1/auth/refresh")?;
        let pedido = self.http.post(url).timeout(Duration::from_secs(20)).json(&json!({ "refresh_token": renova, "app_version": VERSAO_APP }));
        let r = self.com_rede(async { Ok(pedido.send().await?) }).await?;
        if r.status() == StatusCode::UNAUTHORIZED {
            *a = None;
            self.cofre.apaga();
            *self.sessao.write().unwrap() = None;
            return erro(CodigoErro::SemConta, "A entrada nesta conta venceu. Entre de novo; nada do que está aqui se perde.");
        }
        let e: Entrada = confere(r).await?.json().await?;
        self.cofre.grava(&e.refresh_token)?;
        let t = e.access_token.clone();
        *a = Some((e.access_token, Instant::now() + Duration::from_secs(e.expires_in_seconds.saturating_sub(60))));
        Ok(t)
    }

    pub fn de_envio(&self) -> &reqwest::Client {
        &self.envio
    }

    /// Manda com a chave da conta; se ela venceu, renova e tenta mais uma vez.
    pub async fn manda(&self, monta: impl Fn(&reqwest::Client) -> Res<RequestBuilder>) -> Res<Response> {
        let mut recusada = None;
        loop {
            let t = self.chave(recusada.as_deref()).await?;
            let r = self.com_rede(async { Ok(monta(&self.http)?.bearer_auth(&t).send().await?) }).await?;
            if r.status() == StatusCode::UNAUTHORIZED && recusada.is_none() {
                recusada = Some(t);
                continue;
            }
            return confere(r).await;
        }
    }

    pub async fn json(&self, metodo: Method, caminho: &str, corpo: Option<&Value>) -> Res<Value> {
        let url = self.endereco(caminho)?;
        let r = self
            .manda(|h| {
                let p = h.request(metodo.clone(), &url).timeout(Duration::from_secs(60));
                Ok(match corpo {
                    Some(c) => p.json(c),
                    None => p,
                })
            })
            .await?;
        self.com_rede(async { Ok(r.json().await?) }).await
    }

    /// Se o dono do servidor é outro que não o de antes, deixa `trocar_dono` anotado.
    pub async fn entra(&self, rota: &str, servidor: &str, usuario: &str, senha: &str, aparelho: &str) -> Res<Sessao> {
        let servidor = servidor.trim().trim_end_matches('/');
        let servidor = if servidor.contains("://") { servidor.to_string() } else { format!("https://{servidor}") };
        if reqwest::Url::parse(&servidor).map_or(true, |u| !u.has_host() || !matches!(u.scheme(), "http" | "https")) {
            return erro(CodigoErro::Recusado, "Este endereço de servidor não está certo.");
        }
        let (antigo, dono) = self.banco.le(|c| Ok((meta(c, "aparelho_id")?, meta(c, "dono_id")?))).await?;
        let mut corpo = json!({
            "username": usuario, "password": senha, "device_name": aparelho,
            "platform": PLATAFORMA, "app_version": VERSAO_APP,
        });
        if let (Some(a), "login") = (&antigo, rota) {
            corpo["device_id"] = json!(a);
        }
        let mut a = self.acesso.lock().await;
        let url = format!("{servidor}/api/v1/auth/{rota}");
        let mut r = None;
        for tenta in 0..2 {
            let p = self.http.post(&url).timeout(Duration::from_secs(20)).json(&corpo);
            let x = self.com_rede(async { Ok(p.send().await?) }).await?;
            // Este aparelho tinha outro dono no servidor: entra como aparelho novo.
            if tenta == 0 && x.status() == StatusCode::CONFLICT && corpo.get("device_id").is_some() {
                corpo.as_object_mut().unwrap().remove("device_id");
                continue;
            }
            r = Some(x);
            break;
        }
        let r = r.ok_or_else(Erro::sem_conexao)?;
        if r.status() == StatusCode::UNAUTHORIZED {
            return erro(CodigoErro::SenhaErrada, "Usuário ou senha não conferem.");
        }
        let e: Entrada = confere(r).await?.json().await?;
        let sessao = Sessao { servidor, usuario: usuario.trim().to_string(), aparelho: aparelho.trim().to_string() };
        self.cofre.grava(&e.refresh_token)?;
        let s = sessao.clone();
        self.banco
            .escreve(move |t| {
                for (k, v) in [("servidor", &s.servidor), ("usuario", &s.usuario), ("aparelho", &s.aparelho), ("aparelho_id", &e.device_id), ("dono_id", &e.user_id)] {
                    grava_meta(t, k, Some(v))?;
                }
                if dono.is_some_and(|d| d != e.user_id) {
                    grava_meta(t, "trocar_dono", Some("1"))?;
                }
                Ok(())
            })
            .await?;
        *a = Some((e.access_token, Instant::now() + Duration::from_secs(e.expires_in_seconds.saturating_sub(60))));
        *self.sessao.write().unwrap() = Some(sessao.clone());
        Ok(sessao)
    }

    pub async fn sai(&self) -> Res<()> {
        // Avisar o servidor é cortesia: sem rede, sair daqui basta.
        if self.sessao().is_some() {
            let _ = tokio::time::timeout(Duration::from_secs(4), self.json(Method::POST, "/api/v1/auth/logout", None)).await;
        }
        let mut a = self.acesso.lock().await;
        *a = None;
        self.cofre.apaga();
        *self.sessao.write().unwrap() = None;
        self.banco.escreve(|t| grava_meta(t, "servidor", None)).await
    }
}

/// Resposta boa passa; o resto vira um erro que diz se vale tentar de novo.
pub async fn confere(r: Response) -> Res<Response> {
    let s = r.status();
    if s.is_success() {
        return Ok(r);
    }
    let corpo = r.text().await.unwrap_or_default();
    let texto = serde_json::from_str::<Value>(&corpo).ok().and_then(|v| v["message"].as_str().map(str::to_string));
    let texto = texto.unwrap_or_else(|| format!("O servidor recusou o pedido ({}).", s.as_u16()));
    Err(match s {
        StatusCode::UNAUTHORIZED => Erro::novo(CodigoErro::SemConta, "O servidor não reconheceu esta conta."),
        StatusCode::NOT_FOUND | StatusCode::GONE => Erro::novo(CodigoErro::NaoEncontrado, texto),
        StatusCode::CONFLICT => Erro::novo(CodigoErro::Conflito, texto),
        StatusCode::INSUFFICIENT_STORAGE => Erro::novo(CodigoErro::SemEspaco, "Não há espaço livre no servidor."),
        StatusCode::REQUEST_TIMEOUT | StatusCode::TOO_MANY_REQUESTS | StatusCode::LOCKED => Erro::novo(CodigoErro::SemConexao, "O servidor está ocupado."),
        s if s.is_server_error() => Erro::novo(CodigoErro::SemConexao, "O servidor não está respondendo direito."),
        _ => Erro::novo(CodigoErro::Recusado, texto),
    })
}
