//! Conversa com o servidor: conta, renovação da entrada e erros em português.

use crate::api::tipos::{Sessao, SituacaoServidor};
use crate::banco::{grava_meta, meta, Banco};
use crate::cofre::Cofre;
use crate::erro::{erro, CodigoErro, Erro, Res};
use reqwest::{Method, RequestBuilder, Response, StatusCode};
use serde::Deserialize;
use serde_json::{json, Value};
use std::future::Future;
use std::net::IpAddr;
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

/// Esta máquina, a rede de casa ou a rede privada do Tailscale: onde a senha
/// pode andar sem HTTPS.
fn rede_local(host: &str) -> bool {
    let h = host.trim_start_matches('[').trim_end_matches(']');
    match h.parse::<IpAddr>().map(|i| i.to_canonical()) {
        Ok(IpAddr::V4(i)) => i.is_loopback() || i.is_private() || i.is_link_local() || (i.octets()[0] == 100 && i.octets()[1] & 0xc0 == 64),
        Ok(IpAddr::V6(i)) => i.is_loopback() || i.segments()[0] & 0xfe00 == 0xfc00 || i.segments()[0] & 0xffc0 == 0xfe80,
        Err(_) => !h.contains('.') || [".localhost", ".local", ".lan", ".home.arpa"].iter().any(|f| h.ends_with(f)),
    }
}

/// O endereço que a pessoa digitou, do jeito que fica guardado: com esquema,
/// sem barra no fim, sem a porta que o esquema já diz.
pub fn endereco_certo(digitado: &str) -> Res<String> {
    let s = digitado.trim();
    let sem_esquema = !s.contains("://");
    let u = reqwest::Url::parse(&if sem_esquema { format!("https://{}", s.trim_start_matches('/')) } else { s.to_string() });
    let u = u.ok().filter(|u| matches!(u.scheme(), "http" | "https") && u.username().is_empty() && u.password().is_none());
    let Some((mut u, host)) = u.and_then(|u| u.host_str().map(str::to_string).map(|h| (u.clone(), h))) else {
        return erro(CodigoErro::Recusado, "Este endereço de servidor não está certo.");
    };
    let pede_443 = s.split('/').next().is_some_and(|h| h.ends_with(":443"));
    if sem_esquema && !pede_443 && rede_local(&host) {
        u = reqwest::Url::parse(&format!("http://{}", s.trim_start_matches('/'))).map_err(Erro::interno)?;
    } else if u.scheme() == "http" && !rede_local(&host) {
        return erro(CodigoErro::Recusado, "Fora da rede de casa, o endereço precisa começar com https://.");
    }
    u.set_query(None);
    u.set_fragment(None);
    Ok(u.as_str().trim_end_matches('/').to_string())
}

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
    pub versao: String,
}

impl Cliente {
    pub async fn novo(banco: Arc<Banco>, cofre: Cofre, versao: &str) -> Res<Self> {
        let base = || {
            reqwest::Client::builder()
                .connect_timeout(Duration::from_secs(8))
                .pool_max_idle_per_host(4)
                .user_agent(format!("meu-drive/{versao}"))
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
        Ok(Cliente { http, envio, banco, cofre, acesso: Mutex::new(None), sessao: RwLock::new(sessao), rede: watch::Sender::new(true), versao: versao.into() })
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
        let pedido = self.http.post(url).timeout(Duration::from_secs(20)).json(&json!({ "refresh_token": renova, "app_version": self.versao }));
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

    /// Sem a chave da conta, para as rotas que qualquer um lê.
    pub async fn aberto(&self, monta: impl FnOnce(&reqwest::Client) -> RequestBuilder) -> Res<Response> {
        let p = monta(&self.http);
        self.com_rede(async { Ok(p.send().await?) }).await
    }

    /// Quem atende neste endereço. Um servidor antigo só tem a rota de saúde.
    pub async fn situacao(&self, digitado: &str) -> Res<SituacaoServidor> {
        let base = endereco_certo(digitado)?;
        for rota in ["/api/v1/auth/status", "/api/v1/health"] {
            let r = self.aberto(|h| h.get(format!("{base}{rota}")).timeout(Duration::from_secs(12))).await?;
            let s = r.status();
            // Quem atende pode ter mandado para o https: o endereço que vale é o de chegada.
            let endereco = r.url().as_str().strip_suffix(rota).map_or(Ok(base.clone()), endereco_certo)?;
            let v: Value = serde_json::from_slice(&self.com_rede(async { Ok(r.bytes().await?) }).await?).unwrap_or_default();
            if let (Some(tem_dono), Some(versao)) = (v["initialized"].as_bool(), v["server_version"].as_str()) {
                let nome = v["server_name"].as_str().unwrap_or("").trim().to_string();
                return Ok(SituacaoServidor { nome: if nome.is_empty() { so_o_nome(&endereco) } else { nome }, endereco, versao: versao.into(), tem_dono });
            }
            if v["service"] == "private-cloud-server-api" {
                return Ok(SituacaoServidor { nome: so_o_nome(&endereco), endereco, versao: String::new(), tem_dono: true });
            }
            if s.is_server_error() {
                return erro(CodigoErro::SemConexao, "O servidor não está respondendo direito.");
            }
        }
        erro(CodigoErro::NaoSuportado, "Este endereço respondeu, mas não é um servidor do Meu drive.")
    }

    pub async fn muda_nome_do_aparelho(&self, nome: &str) -> Res<()> {
        let n = nome.to_string();
        self.banco.escreve(move |t| grava_meta(t, "aparelho", Some(&n))).await?;
        if let Some(s) = self.sessao.write().unwrap().as_mut() {
            s.aparelho = nome.into();
        }
        Ok(())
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
        let servidor = endereco_certo(servidor)?;
        let (antigo, dono) = self.banco.le(|c| Ok((meta(c, "aparelho_id")?, meta(c, "dono_id")?))).await?;
        let mut corpo = json!({
            "username": usuario, "password": senha, "device_name": aparelho,
            "platform": PLATAFORMA, "app_version": self.versao,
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

fn so_o_nome(endereco: &str) -> String {
    reqwest::Url::parse(endereco).ok().and_then(|u| u.host_str().map(str::to_string)).unwrap_or_default()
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
        // Também é a resposta para um corpo grande demais: só a cota fala em armazenamento.
        StatusCode::PAYLOAD_TOO_LARGE if texto.contains("armazenamento") => Erro::novo(CodigoErro::SemEspaco, "Sua conta não tem mais espaço no servidor."),
        StatusCode::INSUFFICIENT_STORAGE => Erro::novo(CodigoErro::SemEspaco, "Não há espaço livre no servidor."),
        StatusCode::REQUEST_TIMEOUT | StatusCode::TOO_MANY_REQUESTS | StatusCode::LOCKED => Erro::novo(CodigoErro::SemConexao, "O servidor está ocupado."),
        s if s.is_server_error() => Erro::novo(CodigoErro::SemConexao, "O servidor não está respondendo direito."),
        _ => Erro::novo(CodigoErro::Recusado, texto),
    })
}

#[cfg(test)]
mod testes {
    use super::*;

    #[test]
    fn arruma_o_endereco() {
        for (digitado, certo) in [
            ("casa.exemplo.ts.net", "https://casa.exemplo.ts.net"),
            ("  Casa.Exemplo.ts.net/ ", "https://casa.exemplo.ts.net"),
            ("https://casa.exemplo.ts.net:443//", "https://casa.exemplo.ts.net"),
            ("https://casa.exemplo.ts.net:8443/?a=1#b", "https://casa.exemplo.ts.net:8443"),
            ("192.168.0.10:8080", "http://192.168.0.10:8080"),
            ("192.168.0.10:80", "http://192.168.0.10"),
            ("192.168.0.10:443", "https://192.168.0.10"),
            ("100.100.1.2:8080", "http://100.100.1.2:8080"),
            ("localhost:8080/", "http://localhost:8080"),
            ("notebook:8080", "http://notebook:8080"),
            ("[::1]:8080", "http://[::1]:8080"),
            ("https://192.168.0.10", "https://192.168.0.10"),
            ("http://127.0.0.1:9", "http://127.0.0.1:9"),
            ("exemplo.com/nuvem/", "https://exemplo.com/nuvem"),
        ] {
            assert_eq!(endereco_certo(digitado).unwrap(), certo, "{digitado}");
        }
        for ruim in ["", "   ", "https://", "dois nomes", "ftp://casa", "http://exemplo.com", "http://8.8.8.8", "http://100.200.1.1", "https://a:b@casa.exemplo.com", "casa:porta"] {
            assert_eq!(endereco_certo(ruim).unwrap_err().codigo, CodigoErro::Recusado, "{ruim}");
        }
    }
}
