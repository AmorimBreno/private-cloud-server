//! O que o servidor de verdade não faz quando se quer: um servidor de mentira,
//! só com as rotas de cada teste.

use nucleo::api::tipos::*;
use nucleo::Nucleo;
use serde_json::{json, Value};
use std::collections::HashMap;
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};
use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::TcpListener;

const SRV: &str = "servidor";
const HTML: &str = "<html>roteador</html>";

struct Pedido {
    metodo: String,
    rota: String,
    cabecalhos: HashMap<String, String>,
    corpo: Vec<u8>,
}
struct Resposta(u16, String, Vec<(&'static str, String)>);
fn ok(v: Value) -> Resposta {
    Resposta(200, v.to_string(), vec![])
}

async fn serve(f: impl Fn(&Pedido) -> Resposta + Send + Sync + 'static) -> String {
    let porta = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let url = format!("http://{}", porta.local_addr().unwrap());
    let f = Arc::new(f);
    tokio::spawn(async move {
        while let Ok((mut s, _)) = porta.accept().await {
            let f = f.clone();
            tokio::spawn(async move {
                let (mut b, mut x) = (vec![], [0u8; 8192]);
                loop {
                    let fim = loop {
                        if let Some(i) = b.windows(4).position(|w| w == b"\r\n\r\n") {
                            break i;
                        }
                        let Ok(n @ 1..) = s.read(&mut x).await else { return };
                        b.extend_from_slice(&x[..n]);
                    };
                    let cabeca = String::from_utf8_lossy(&b[..fim]).into_owned();
                    let mut l = cabeca.lines();
                    let mut p = l.next().unwrap().split(' ');
                    let (metodo, rota) = (p.next().unwrap().to_string(), p.next().unwrap().to_string());
                    let cabecalhos: HashMap<_, _> = l.filter_map(|l| l.split_once(": ")).map(|(k, v)| (k.to_lowercase(), v.to_string())).collect();
                    let tamanho: usize = cabecalhos.get("content-length").map_or(0, |v| v.parse().unwrap());
                    b.drain(..fim + 4);
                    while b.len() < tamanho {
                        let Ok(n @ 1..) = s.read(&mut x).await else { return };
                        b.extend_from_slice(&x[..n]);
                    }
                    let corpo = b.drain(..tamanho).collect();
                    let r = f(&Pedido { metodo, rota, cabecalhos, corpo });
                    let extras: String = r.2.iter().map(|(k, v)| format!("{k}: {v}\r\n")).collect();
                    let t = format!("HTTP/1.1 {} x\r\ncontent-length: {}\r\n{extras}\r\n{}", r.0, r.1.len(), r.1);
                    if s.write_all(t.as_bytes()).await.is_err() {
                        return;
                    }
                }
            });
        }
    });
    url
}

/// As rotas que toda sincronia usa, sem novidade nenhuma.
fn de_sempre(p: &Pedido) -> Resposta {
    match p.rota.split('?').next().unwrap() {
        "/api/v1/auth/login" | "/api/v1/auth/refresh" => {
            ok(json!({ "access_token": "a", "refresh_token": "r", "expires_in_seconds": 3600, "user_id": "u", "device_id": "eu" }))
        }
        "/api/v1/sync/pull" => ok(json!({ "events": [], "next_seq": 0, "has_more": false })),
        "/api/v1/system/storage" => ok(json!({})),
        "/api/v1/devices" => ok(json!([])),
        _ => Resposta(404, json!({ "error": "route_not_found" }).to_string(), vec![]),
    }
}

async fn ate<T, F: std::future::Future<Output = Option<T>>>(que: &str, mut f: impl FnMut() -> F) -> T {
    let fim = Instant::now() + Duration::from_secs(30);
    loop {
        if let Some(v) = f().await {
            return v;
        }
        assert!(Instant::now() < fim, "não aconteceu a tempo: {que}");
        tokio::time::sleep(Duration::from_millis(30)).await;
    }
}

async fn entra(d: &std::path::Path, url: &str) -> Arc<Nucleo> {
    let n = Nucleo::abre_versao(d, "0.3.1").await.unwrap();
    n.entra(false, url.into(), "dono".into(), "x".into(), "Notebook".into()).await.unwrap();
    n
}

#[tokio::test(flavor = "multi_thread", worker_threads = 2)]
async fn quem_atende_no_endereco() {
    let d = tempfile::tempdir().unwrap();
    let n = Nucleo::abre(d.path()).await.unwrap();
    let novo = serve(|p| match p.rota.as_str() {
        "/api/v1/auth/status" => ok(json!({ "initialized": false, "server_name": "Casa", "server_version": "0.7.0" })),
        _ => Resposta(500, String::new(), vec![]),
    })
    .await;
    let s = n.situacao(format!(" {}/ ", novo.trim_start_matches("http://"))).await.unwrap();
    assert_eq!(s, SituacaoServidor { endereco: novo, nome: "Casa".into(), versao: "0.7.0".into(), tem_dono: false });

    let antigo = serve(|p| match p.rota.as_str() {
        "/api/v1/health" => Resposta(503, json!({ "status": "degraded", "service": "private-cloud-server-api" }).to_string(), vec![]),
        _ => Resposta(404, String::new(), vec![]),
    })
    .await;
    let s = n.situacao(antigo.clone()).await.unwrap();
    assert_eq!(s, SituacaoServidor { endereco: antigo, nome: "127.0.0.1".into(), versao: "".into(), tem_dono: true });

    let outro = serve(|_| Resposta(200, HTML.into(), vec![])).await;
    assert_eq!(n.situacao(outro).await.unwrap_err().codigo, CodigoErro::NaoSuportado);
    let caido = serve(|_| Resposta(502, String::new(), vec![])).await;
    assert_eq!(n.situacao(caido).await.unwrap_err().codigo, CodigoErro::SemConexao);
    assert_eq!(n.situacao("http://127.0.0.1:9".into()).await.unwrap_err().codigo, CodigoErro::SemConexao);
    assert_eq!(n.situacao("http://exemplo.com".into()).await.unwrap_err().codigo, CodigoErro::Recusado);
}

/// Um servidor que confere `base_version` na criação do envio: o item continua
/// com o que é de lá, e o daqui vira outro arquivo ao lado.
#[tokio::test(flavor = "multi_thread", worker_threads = 2)]
async fn envio_recusado_por_versao_vira_conflito() {
    let d = tempfile::tempdir().unwrap();
    let h = |s: &str| blake3::hash(s.as_bytes()).to_hex().to_string();
    let id = uuid::Uuid::now_v7().to_string();
    // O que o servidor tem: nome, versão, conteúdo.
    type Nos = HashMap<String, (String, i64, String)>;
    let nos: Arc<Mutex<Nos>> = Arc::new(Mutex::new([(id.clone(), ("tese.txt".to_string(), 1, "base".to_string()))].into()));
    let metas = Arc::new(Mutex::new(Vec::<String>::new()));
    let (m, g, i) = (nos.clone(), metas.clone(), id.clone());
    let url = serve(move |p| {
        let mut m = m.lock().unwrap();
        let dto = |id: &str, (nome, v, c): &(String, i64, String)| {
            json!({ "id": id, "parent_id": null, "kind": "file", "name": nome, "version": v, "size_bytes": c.len(), "blake3_hash": blake3::hash(c.as_bytes()).to_hex().to_string(),
                "created_by_device_name": "Celular", "created_at": "2026-01-02T03:04:05Z", "updated_at": "2026-01-02T03:04:05Z" })
        };
        if p.rota.starts_with("/api/v1/sync/pull?since=0") {
            let e = json!({ "seq": 1, "entity_type": "node", "entity_id": i, "action": "upsert", "payload": dto(&i, &m[&i]) });
            return ok(json!({ "events": [e], "next_seq": 1, "has_more": false }));
        }
        if let Some(id) = p.rota.strip_prefix("/api/v1/nodes/") {
            let (id, conteudo) = id.strip_suffix("/content").map_or((id, false), |i| (i, true));
            return match m.get(id) {
                Some(n) if conteudo => Resposta(200, n.2.clone(), vec![]),
                Some(n) => ok(dto(id, n)),
                None => Resposta(404, String::new(), vec![]),
            };
        }
        match (p.metodo.as_str(), p.rota.as_str()) {
            ("POST", "/uploads/") => {
                let meta = p.cabecalhos["upload-metadata"].clone();
                let campo = |k: &str| {
                    let v = meta.split(',').find_map(|c| c.strip_prefix(&format!("{k} ")))?;
                    Some(String::from_utf8(base64::Engine::decode(&base64::engine::general_purpose::STANDARD, v).unwrap()).unwrap())
                };
                let id = campo("node_id").unwrap();
                g.lock().unwrap().push(format!("{:?}", campo("base_version")));
                if let Some(n) = m.get_mut(&id) {
                    // O outro aparelho chega entre a conferência do app e o envio.
                    (n.1, n.2) = (2, "de outro aparelho".into());
                    return Resposta(409, json!({ "error": "conflict", "message": "Conflito de versão" }).to_string(), vec![]);
                }
                m.insert(id.clone(), (campo("filename").unwrap(), 0, String::new()));
                Resposta(201, String::new(), vec![("Location", format!("/uploads/{id}"))])
            }
            ("PATCH", r) if r.starts_with("/uploads/") => {
                let n = m.get_mut(&r[9..]).unwrap();
                n.2 += &String::from_utf8_lossy(&p.corpo);
                n.1 = 1;
                Resposta(204, String::new(), vec![("Upload-Offset", n.2.len().to_string())])
            }
            _ => de_sempre(p),
        }
    })
    .await;
    let n = entra(d.path(), &url).await;
    let p = ate("o arquivo chegar", || async { n.abre_arquivo(SRV.into(), id.clone(), true).await.ok() }).await;
    assert_eq!(std::fs::read_to_string(&p).unwrap(), "base");
    std::fs::write(&p, "editado aqui").unwrap();
    let em = std::fs::metadata(&p).unwrap().modified().unwrap();
    tokio::time::sleep(Duration::from_millis(1700)).await;
    n.tenta().await.unwrap();
    let c = ate("o conflito", || async { n.conflitos().await.unwrap().pop() }).await;
    let copia = c.copia.clone().unwrap();
    assert_eq!((c.colecao.as_str(), c.alvo.as_str(), c.nome.as_str(), c.aparelho.as_deref()), ("arquivos", id.as_str(), "tese.txt", Some("Celular")));
    assert_eq!(c.minha_em, Some(em.duration_since(std::time::UNIX_EPOCH).unwrap().as_millis() as i64));
    assert_eq!(c.do_servidor_em, Some(1767323045000));
    assert_eq!(serde_json::from_str::<Value>(&c.do_servidor).unwrap()["hash"], h("de outro aparelho"));
    ate("a cópia subir", || async { nos.lock().unwrap().get(&copia).filter(|n| n.2 == "editado aqui").map(|_| ()) }).await;
    let nos = nos.lock().unwrap().clone();
    assert_eq!((nos[&id].2.as_str(), nos[&copia].0.as_str()), ("de outro aparelho", "tese (versão deste aparelho).txt"));
    assert_eq!(*metas.lock().unwrap(), [r#"Some("1")"#, "None"]);
    n.fecha().await;
}

#[tokio::test(flavor = "multi_thread", worker_threads = 2)]
async fn cota_cheia_e_servidor_antigo() {
    let d = tempfile::tempdir().unwrap();
    let corpos = Arc::new(Mutex::new(vec![]));
    let g = corpos.clone();
    let url = serve(move |p| match (p.metodo.as_str(), p.rota.as_str()) {
        ("POST", "/uploads/") => Resposta(413, json!({ "error": "upload_rejected", "message": "Cota de armazenamento excedida" }).to_string(), vec![]),
        (_, r) => {
            if r.starts_with("/api/v1/auth/") {
                g.lock().unwrap().push(serde_json::from_slice::<Value>(&p.corpo).unwrap_or_default());
            }
            de_sempre(p)
        }
    })
    .await;
    let n = entra(d.path(), &url).await;
    assert_eq!(corpos.lock().unwrap()[0]["app_version"], "0.3.1");
    let f = d.path().join("a.txt");
    std::fs::write(&f, "oi").unwrap();
    n.envia(f.to_string_lossy().into(), "".into(), None).await.unwrap();
    let t = ate("a recusa", || async { n.transferencias().await.unwrap().pop().filter(|t| t.estado == EstadoTransferencia::Falhou) }).await;
    assert_eq!(t.erro.unwrap().mensagem, "Sua conta não tem mais espaço no servidor.");
    // Rotas que só a v0.7 tem.
    assert_eq!(n.lixeira().await.unwrap_err().codigo, CodigoErro::NaoSuportado);
    assert_eq!(n.procura_versao().await.unwrap(), None);
    n.fecha().await;
}

/// O servidor dá 500 por pedido e não tem página seguinte.
#[tokio::test(flavor = "multi_thread", worker_threads = 2)]
async fn lixeira_cheia_vem_por_tipo() {
    let d = tempfile::tempdir().unwrap();
    let url = serve(|p| {
        let Some(tipo) = p.rota.strip_prefix("/api/v1/trash?type=").and_then(|r| r.strip_suffix("&limit=500")) else { return de_sempre(p) };
        let faz = |tipo: &str, n: usize| -> Vec<Value> {
            (0..n).map(|i| json!({ "entity_type": tipo, "id": format!("{tipo}-{i}"), "name": "x.jpg", "subtype": "file", "size_bytes": 1, "has_preview": false,
                "deleted_at": "2026-01-02T03:04:05Z", "expires_at": "2026-02-01T03:04:05Z" })).collect()
        };
        let itens = match tipo {
            "all" => faz("node", 500),
            "node" => faz("node", 450),
            "note" => faz("note", 300),
            _ => vec![],
        };
        ok(json!({ "retention_days": 30, "items": itens }))
    })
    .await;
    let n = entra(d.path(), &url).await;
    let l = n.lixeira().await.unwrap();
    assert_eq!((l.itens.len(), l.bytes, l.da_rede), (750, 750, true));
    n.fecha().await;
}
