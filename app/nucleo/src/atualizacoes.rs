//! Versões novas do app, guardadas no servidor. O instalador só ganha o nome
//! final depois de conferido, e é conferido de novo antes de ser entregue.

use crate::api::tipos::*;
use crate::banco::{grava_meta, meta};
use crate::erro::{erro, Erro, Res};
use crate::nucleo::{Aviso, Nucleo};
use futures_util::StreamExt;
use reqwest::header::{CONTENT_RANGE, RANGE};
use reqwest::StatusCode;
use ring::digest::{Context, SHA256};
use serde::{Deserialize, Serialize};
use serde_json::Value;
use std::io::Read;
use std::path::{Path, PathBuf};
use std::sync::Mutex;
use std::time::{Duration, Instant};
use tokio::io::AsyncWriteExt;
use tokio_util::sync::CancellationToken;

#[derive(Default)]
pub struct Baixando {
    vez: tokio::sync::Mutex<()>,
    parar: Mutex<CancellationToken>,
}

#[derive(Clone, Serialize, Deserialize)]
struct Achada {
    id: String,
    versao: String,
    sha256: String,
    bytes: i64,
}

impl Achada {
    fn parte(&self, pasta: &Path) -> PathBuf {
        // O servidor pode trocar o arquivo sem trocar o id: o começo do SHA separa os dois.
        pasta.join(format!("{}-{}.parte", self.id, &self.sha256[..12]))
    }
    fn pronto(&self, pasta: &Path) -> PathBuf {
        let v: String = self.versao.chars().map(|c| if c.is_ascii_alphanumeric() || ".-+".contains(c) { c } else { '_' }).collect();
        pasta.join(format!("MeuDrive-{v}.exe"))
    }
}

fn numeros(v: &str) -> [u64; 3] {
    let v = v.trim().trim_start_matches('v');
    let mut p = v.split(['-', '+']).next().unwrap_or("").split('.').map(|p| p.parse().unwrap_or(0));
    std::array::from_fn(|_| p.next().unwrap_or(0))
}

/// Uma frase por linha, sem os marcadores do texto original.
fn frases(t: &str) -> Vec<String> {
    t.lines().filter(|l| !l.trim_start().starts_with('#')).map(|l| l.trim().trim_start_matches(['-', '*', '•']).trim().to_string()).filter(|l| !l.is_empty()).collect()
}

fn sha256(p: &Path) -> Res<String> {
    let mut f = std::fs::File::open(p)?;
    let (mut h, mut b) = (Context::new(&SHA256), vec![0u8; 256 << 10]);
    loop {
        let n = f.read(&mut b)?;
        if n == 0 {
            return Ok(h.finish().as_ref().iter().map(|x| format!("{x:02x}")).collect());
        }
        h.update(&b[..n]);
    }
}

async fn confere(p: PathBuf, sha: String) -> Res<bool> {
    tokio::task::spawn_blocking(move || Ok(p.is_file() && sha256(&p)? == sha)).await?
}

impl Nucleo {
    fn pasta_das_versoes(&self) -> PathBuf {
        self.pasta.join("atualizacoes")
    }

    /// Nulo quando este app já é o mais novo, ou o servidor não guarda versões.
    pub async fn procura_versao(&self) -> Res<Option<VersaoNova>> {
        let url = self.cliente.endereco("/api/v1/app/releases/check")?;
        let minha = self.cliente.versao.clone();
        let r = self
            .cliente
            .aberto(|h| h.get(url).query(&[("platform", "windows"), ("current_version", &minha)]).timeout(Duration::from_secs(20)))
            .await?;
        let v: Value = match crate::cliente::confere(r).await {
            Ok(r) => self.cliente.com_rede(async { Ok(r.json().await?) }).await?,
            // Servidor antigo.
            Err(e) if e.codigo == CodigoErro::NaoEncontrado => Value::Null,
            Err(e) => return Err(e),
        };
        let l = &v["latest"];
        let achada = match (l["id"].as_str(), l["version"].as_str(), l["sha256"].as_str()) {
            // Uma versão obrigatória pode ser anunciada sem haver outra mais nova que esta.
            (Some(id), Some(versao), Some(sha)) if v["update_available"] == true && numeros(versao) > numeros(&minha) => {
                if sha.len() != 64 || !sha.bytes().all(|b| b.is_ascii_hexdigit()) || uuid::Uuid::parse_str(id).is_err() {
                    return erro(CodigoErro::Recusado, "O servidor anunciou uma versão que não dá para conferir.");
                }
                Some(Achada { id: id.into(), versao: versao.into(), sha256: sha.to_ascii_lowercase(), bytes: v["file_size_bytes"].as_i64().unwrap_or(0) })
            }
            _ => None,
        };
        let guarda = achada.as_ref().map(serde_json::to_string).transpose()?;
        self.banco.escreve(move |t| grava_meta(t, "versao_nova", guarda.as_deref())).await?;
        self.limpa_versoes(achada.clone()).await?;
        Ok(achada.map(|a| VersaoNova {
            id: a.id,
            versao: a.versao,
            bytes: a.bytes,
            novidades: frases(l["changelog"].as_str().unwrap_or("")),
            obrigatoria: v["force_update"] == true,
        }))
    }

    /// Só fica o que é da versão anunciada agora.
    async fn limpa_versoes(&self, fica: Option<Achada>) -> Res<()> {
        let pasta = self.pasta_das_versoes();
        tokio::task::spawn_blocking(move || {
            let ficam: Vec<PathBuf> = fica.iter().flat_map(|a| [a.parte(&pasta), a.pronto(&pasta)]).collect();
            for f in std::fs::read_dir(&pasta).into_iter().flatten().flatten() {
                if !ficam.contains(&f.path()) {
                    let _ = std::fs::remove_file(f.path());
                }
            }
        })
        .await?;
        Ok(())
    }

    async fn achada(&self, id: String) -> Res<Option<Achada>> {
        let v = self.banco.le(|c| meta(c, "versao_nova")).await?;
        Ok(v.and_then(|v| serde_json::from_str::<Achada>(&v).ok()).filter(|a| a.id == id))
    }

    pub async fn instalador(&self, id: String) -> Res<Option<String>> {
        let Some(a) = self.achada(id).await? else { return Ok(None) };
        let p = a.pronto(&self.pasta_das_versoes());
        Ok(confere(p.clone(), a.sha256).await?.then(|| p.to_string_lossy().into_owned()))
    }

    pub fn para_versao(&self) {
        self.versao.parar.lock().unwrap().cancel();
    }

    /// Termina com o instalador no lugar. O que desceu até uma interrupção
    /// continua valendo na próxima vez.
    pub async fn baixa_versao(&self, id: String) -> Res<()> {
        let parar = self.fim.child_token();
        std::mem::replace(&mut *self.versao.parar.lock().unwrap(), parar.clone()).cancel();
        let _vez = self.versao.vez.lock().await;
        let a = self.achada(id).await?.ok_or_else(|| Erro::novo(CodigoErro::NaoEncontrado, "O servidor não tem mais esta versão."))?;
        let pasta = self.pasta_das_versoes();
        std::fs::create_dir_all(&pasta)?;
        let (parte, pronto) = (a.parte(&pasta), a.pronto(&pasta));
        if !confere(pronto.clone(), a.sha256.clone()).await? {
            let (mut falhas, mut longe) = (0u32, 0);
            loop {
                let r = self.desce_versao(&a, &parte, &parar).await;
                match r {
                    Err(e) if e.codigo == CodigoErro::SemConexao && self.cliente.rede_ligada() => {
                        let feito = std::fs::metadata(&parte).map_or(0, |m| m.len());
                        if feito > longe {
                            (longe, falhas) = (feito, 0);
                        }
                        falhas += 1;
                        if falhas > 4 {
                            return Err(e);
                        }
                        tokio::select! {
                            _ = parar.cancelled() => return Err(Erro::cancelado()),
                            _ = tokio::time::sleep(Duration::from_millis(250 << falhas)) => {}
                        }
                    }
                    r => break r?,
                }
            }
            if !confere(parte.clone(), a.sha256.clone()).await? {
                let _ = std::fs::remove_file(&parte);
                return erro(CodigoErro::Recusado, "O arquivo da versão nova chegou diferente do que o servidor anunciou. Ele foi descartado.");
            }
            std::fs::rename(&parte, &pronto)?;
        }
        self.avisa(Aviso::Versao { id: a.id, parte: 1. });
        Ok(())
    }

    async fn desce_versao(&self, a: &Achada, parte: &Path, parar: &CancellationToken) -> Res<()> {
        let mut feito = std::fs::metadata(parte).map_or(0, |m| m.len() as i64);
        if a.bytes > 0 && feito == a.bytes {
            return Ok(());
        }
        if a.bytes > 0 && fs4::available_space(parte.parent().unwrap())? as i64 <= a.bytes - feito.min(a.bytes) {
            return erro(CodigoErro::SemEspaco, "Não há espaço livre no disco para a versão nova.");
        }
        let url = self.cliente.endereco(&format!("/api/v1/app/releases/{}/download", a.id))?;
        let pede = self.cliente.aberto(|h| {
            let p = h.get(url);
            if feito > 0 {
                p.header(RANGE, format!("bytes={feito}-"))
            } else {
                p
            }
        });
        let r = tokio::select! {
            _ = parar.cancelled() => return Err(Erro::cancelado()),
            r = pede => crate::cliente::confere(r?).await?,
        };
        let comeca = format!("bytes {feito}-");
        let continua = feito > 0 && r.status() == StatusCode::PARTIAL_CONTENT && r.headers().get(CONTENT_RANGE).and_then(|v| v.to_str().ok()).is_some_and(|v| v.starts_with(&comeca));
        if feito > 0 && !continua && r.status() == StatusCode::PARTIAL_CONTENT {
            let _ = std::fs::remove_file(parte);
            return Err(Erro::sem_conexao());
        }
        if !continua {
            feito = 0;
        }
        let total = if a.bytes > 0 { a.bytes } else { r.content_length().map_or(0, |n| n as i64 + feito) };
        let f = tokio::fs::OpenOptions::new().create(true).write(true).append(continua).truncate(!continua).open(parte).await?;
        let mut f = tokio::io::BufWriter::with_capacity(256 << 10, f);
        let mut s = r.bytes_stream();
        let mut avisou = None::<Instant>;
        let desce = async {
            loop {
                // Parar aqui, e não largando a tarefa: o que está no bolso ainda vai para o disco.
                let p = tokio::select! {
                    biased;
                    _ = parar.cancelled() => return Err(Erro::cancelado()),
                    p = s.next() => p,
                };
                let Some(p) = p else { return Ok(()) };
                let p = p?;
                f.write_all(&p).await?;
                feito += p.len() as i64;
                if total > 0 && avisou.is_none_or(|t| t.elapsed() > Duration::from_millis(100)) {
                    avisou = Some(Instant::now());
                    // O 1 é de quem já foi conferido.
                    self.avisa(Aviso::Versao { id: a.id.clone(), parte: (feito as f64 / total as f64).min(0.999) });
                }
            }
        };
        let r = self.cliente.com_rede(desce).await;
        f.flush().await?;
        f.into_inner().sync_all().await?;
        r
    }
}

#[cfg(test)]
mod testes {
    use super::*;

    #[test]
    fn compara_versoes_e_limpa_as_novidades() {
        assert!(numeros("0.10.0") > numeros("v0.9.9") && numeros("1.0") == numeros("1.0.0+7") && numeros("1.2.3-rc1") == numeros("1.2.3"));
        assert_eq!(frases("## 0.2\n- Abre mais rápido.\r\n\n* Lixeira nova.\nOutra"), ["Abre mais rápido.", "Lixeira nova.", "Outra"]);
    }
}
