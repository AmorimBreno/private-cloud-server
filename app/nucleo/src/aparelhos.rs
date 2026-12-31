//! Os aparelhos que entraram na conta. Só com conexão: nada fica guardado aqui.

use crate::api::tipos::*;
use crate::banco::meta;
use crate::erro::{erro, Res};
use crate::nucleo::Nucleo;
use crate::sincronia::de_data;
use reqwest::Method;
use serde_json::{json, Value};

fn aparelho(v: &Value) -> Aparelho {
    let t = |k: &str| v[k].as_str().unwrap_or("").to_string();
    Aparelho {
        id: t("id"),
        nome: t("name"),
        tipo: if matches!(v["platform"].as_str(), Some("android" | "ios")) { TipoAparelho::Celular } else { TipoAparelho::Computador },
        visto_em: de_data(v.get("last_seen_at")).or(de_data(v.get("created_at"))).unwrap_or(0),
        este: v["is_current"] == true,
        versao: t("app_version"),
    }
}

impl Nucleo {
    pub async fn aparelhos(&self) -> Res<Vec<Aparelho>> {
        let v = self.cliente.json(Method::GET, "/api/v1/devices", None).await?;
        let mut v: Vec<_> = v.as_array().into_iter().flatten().filter(|a| a["revoked_at"].is_null()).map(aparelho).collect();
        v.sort_by_key(|a| (!a.este, std::cmp::Reverse(a.visto_em)));
        if let Some(a) = v.first().filter(|a| a.este) {
            self.este_se_chama(&a.nome).await?;
        }
        Ok(v)
    }

    async fn este_se_chama(&self, nome: &str) -> Res<()> {
        if self.sessao().is_some_and(|s| s.aparelho != nome) {
            self.cliente.muda_nome_do_aparelho(nome).await?;
            self.conta_mudou();
        }
        Ok(())
    }

    pub async fn renomeia_aparelho(&self, id: String, nome: String) -> Res<Aparelho> {
        let nome = nome.trim();
        // O servidor conta bytes, e não letras.
        if nome.is_empty() || nome.len() > 80 {
            return erro(CodigoErro::NomeInvalido, if nome.is_empty() { "Dê um nome ao aparelho." } else { "Este nome é comprido demais." });
        }
        let v = self.cliente.json(Method::PATCH, &format!("/api/v1/devices/{id}"), Some(&json!({ "name": nome }))).await?;
        let a = aparelho(&v);
        if a.este {
            self.este_se_chama(&a.nome).await?;
        }
        Ok(a)
    }

    pub async fn desconecta_aparelho(&self, id: String) -> Res<()> {
        let eu = self.banco.le(|c| meta(c, "aparelho_id")).await?;
        if eu.as_deref() == Some(&id) {
            return self.sai().await;
        }
        match self.cliente.json(Method::DELETE, &format!("/api/v1/devices/{id}"), None).await {
            // Já tinha saído.
            Err(e) if e.codigo == CodigoErro::NaoEncontrado => Ok(()),
            r => r.map(|_| ()),
        }
    }
}
