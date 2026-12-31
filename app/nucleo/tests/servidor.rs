//! Ponta a ponta com o servidor de verdade (veja `sobe_servidor.sh`). Entre o
//! núcleo e ele fica um cabo que os testes cortam. Sem SERVIDOR_TESTE, nada roda.

use nucleo::api::tipos::*;
use nucleo::Nucleo;
use serde_json::{json, Value};
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicBool, AtomicI64, Ordering::SeqCst};
use std::sync::Arc;
use std::time::{Duration, Instant};
use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::{TcpListener, TcpStream};
use tokio::sync::Mutex;

const SRV: &str = "servidor";
/// Um teste por vez: todos usam a mesma conta.
static VEZ: Mutex<()> = Mutex::const_new(());

#[derive(Default)]
struct Cabo {
    cortado: AtomicBool,
    /// Bytes que ainda sobem antes do próximo corte; negativo, sem corte.
    corta_em: AtomicI64,
    cortes: AtomicI64,
    subiu: AtomicI64,
}
impl Cabo {
    async fn novo(alvo: &str) -> (Arc<Self>, String) {
        let c = Arc::new(Cabo::default());
        c.corta_em.store(-1, SeqCst);
        let porta = TcpListener::bind("127.0.0.1:0").await.unwrap();
        let url = format!("http://{}", porta.local_addr().unwrap());
        let (eu, alvo) = (c.clone(), alvo.trim_start_matches("http://").to_string());
        tokio::spawn(async move {
            while let Ok((a, _)) = porta.accept().await {
                if !eu.cortado.load(SeqCst) {
                    if let Ok(b) = TcpStream::connect(&alvo).await {
                        tokio::spawn(eu.clone().liga(a, b));
                    }
                }
            }
        });
        (c, url)
    }
    async fn liga(self: Arc<Self>, mut a: TcpStream, mut b: TcpStream) {
        let (mut x, mut y) = (vec![0; 65536], vec![0; 65536]);
        loop {
            tokio::select! {
                n = a.read(&mut x) => {
                    let Ok(n @ 1..) = n else { return };
                    self.subiu.fetch_add(n as i64, SeqCst);
                    if self.corta_em.load(SeqCst) >= 0 && self.corta_em.fetch_sub(n as i64, SeqCst) < n as i64 {
                        self.corta_em.store(5 << 20, SeqCst);
                        self.cortes.fetch_add(1, SeqCst);
                        return;
                    }
                    if b.write_all(&x[..n]).await.is_err() { return }
                }
                n = b.read(&mut y) => {
                    let Ok(n @ 1..) = n else { return };
                    if a.write_all(&y[..n]).await.is_err() { return }
                }
                _ = tokio::time::sleep(Duration::from_millis(50)) => if self.cortado.load(SeqCst) { return },
            }
        }
    }
}

fn alvo() -> Option<String> {
    let v = std::env::var("SERVIDOR_TESTE").ok();
    if v.is_none() {
        eprintln!("SERVIDOR_TESTE vazio: teste pulado");
    }
    v
}

async fn aparelho(url: &str, pasta: &Path, nome: &str) -> Arc<Nucleo> {
    let n = Nucleo::abre(pasta).await.unwrap();
    if n.sessao().is_none() {
        let e = |nova| n.entra(nova, url.into(), "dono".into(), "uma senha de teste 1".into(), nome.into());
        if e(false).await.is_err() {
            e(true).await.unwrap();
        }
    }
    n
}

async fn ate<T, F: std::future::Future<Output = Option<T>>>(que: &str, segundos: u64, mut f: impl FnMut() -> F) -> T {
    let fim = Instant::now() + Duration::from_secs(segundos);
    loop {
        if let Some(v) = f().await {
            return v;
        }
        assert!(Instant::now() < fim, "não aconteceu a tempo: {que}");
        tokio::time::sleep(Duration::from_millis(40)).await;
    }
}
async fn em_dia(n: &Nucleo) {
    n.tenta().await.unwrap();
    let antes = n.estado().ultima_vez;
    let r = tokio::time::timeout(Duration::from_secs(60), async {
        loop {
            let e = n.estado();
            if e.conexao == Conexao::Conectado && !e.trabalhando && e.ultima_vez > antes && e.pendentes == 0 {
                return;
            }
            tokio::time::sleep(Duration::from_millis(20)).await;
        }
    })
    .await;
    if r.is_err() {
        panic!("não ficou em dia: {:?} {:?}", n.estado(), n.pendentes().await);
    }
}
async fn lista(n: &Nucleo, pasta: &str) -> Vec<ItemArquivo> {
    n.lista(SRV.into(), pasta.into(), Ordem::default(), 0, 500, vec![]).await.map_or(vec![], |p| p.itens)
}
async fn nomes(n: &Nucleo, pasta: &str) -> Vec<String> {
    lista(n, pasta).await.into_iter().map(|i| i.nome).collect()
}
async fn corpo(n: &Nucleo, c: &str, id: &str) -> Option<Value> {
    n.documento(c.into(), id.into()).await.unwrap().map(|d| serde_json::from_str(&d.corpo).unwrap())
}
async fn grava(n: &Nucleo, c: &str, id: &str, v: Value) {
    n.grava_documento(c.into(), id.into(), v.to_string()).await.unwrap();
}
fn novo() -> String {
    uuid::Uuid::now_v7().to_string()
}
fn arquivo(p: &Path, mb: usize) -> String {
    use std::io::Write;
    let mut f = std::fs::File::create(p).unwrap();
    let mut h = blake3::Hasher::new();
    let mut r = blake3::Hasher::new().update(p.to_string_lossy().as_bytes()).finalize_xof();
    let mut b = vec![0u8; 1 << 20];
    for _ in 0..mb {
        r.fill(&mut b);
        h.update(&b);
        f.write_all(&b).unwrap();
    }
    h.finalize().to_hex().to_string()
}
fn hash(p: &str) -> String {
    let mut h = blake3::Hasher::new();
    std::io::copy(&mut std::fs::File::open(p).unwrap(), &mut h).unwrap();
    h.finalize().to_hex().to_string()
}
fn memoria_mb() -> f64 {
    let s = std::fs::read_to_string("/proc/self/statm").unwrap_or_default();
    s.split(' ').nth(1).and_then(|p| p.parse::<f64>().ok()).unwrap_or(0.) * 4096. / 1048576.
}

#[tokio::test(flavor = "multi_thread", worker_threads = 2)]
async fn ida_e_volta() {
    let Some(s) = alvo() else { return };
    let _v = VEZ.lock().await;
    let d = tempfile::tempdir().unwrap();
    let a = aparelho(&s, &d.path().join("a"), "A").await;
    let b = aparelho(&s, &d.path().join("b"), "B").await;
    let pasta = a.cria_pasta(SRV.into(), "".into(), format!("Viagem {}", novo()), None).await.unwrap();
    let nota = novo();
    grava(&a, "notas", &nota, json!({ "titulo": "Roteiro", "blocos": [{ "id": "1", "tipo": "texto", "texto": "Chegar cedo" }] })).await;
    let foto = d.path().join("Pôr do sol.jpg");
    image::RgbImage::from_fn(1600, 1200, |x, y| image::Rgb([(x / 8) as u8, (y / 8) as u8, 90])).save(&foto).unwrap();
    let t = Instant::now();
    let i = a.envia(foto.to_string_lossy().into(), pasta.id.clone(), None).await.unwrap();
    assert_eq!((i.estado, i.pendente), (EstadoLocal::EsperandoEnvio, true));
    em_dia(&a).await;
    println!("pasta, nota e foto no servidor em {:?}", t.elapsed());
    ate("foto em B", 20, || async {
        b.tenta().await.unwrap();
        tokio::time::sleep(Duration::from_millis(150)).await;
        lista(&b, &pasta.id).await.pop()
    })
    .await;
    assert_eq!(corpo(&b, "notas", &nota).await.unwrap()["blocos"][0]["texto"], "Chegar cedo");
    // Prévia feita pelo servidor, sem baixar o original.
    let m = ate("prévia em B", 20, || async {
        b.tenta().await.unwrap();
        tokio::time::sleep(Duration::from_millis(150)).await;
        b.miniatura(1, SRV.into(), i.id.clone(), 256, 0).await.unwrap()
    })
    .await;
    assert_eq!((m.largura, m.altura), (256, 192));
    assert_eq!(b.item(SRV.into(), i.id.clone()).await.unwrap().estado, EstadoLocal::SoNaNuvem);
    assert_eq!(b.abre_arquivo(SRV.into(), i.id.clone(), false).await.unwrap_err().codigo, CodigoErro::SoNaNuvem);
    let p = b.abre_arquivo(SRV.into(), i.id.clone(), true).await.unwrap();
    assert_eq!(std::fs::read(&p).unwrap(), std::fs::read(&foto).unwrap());
    assert_eq!(b.item(SRV.into(), i.id.clone()).await.unwrap().estado, EstadoLocal::NoCache);
    // Mudanças de B voltam para A.
    b.renomeia(SRV.into(), i.id.clone(), "Tarde.jpg".into()).await.unwrap();
    let c = b.copia_itens(SRV.into(), vec![i.id.clone()], pasta.id.clone()).await.unwrap();
    assert_eq!(c.itens[0].nome, "Tarde (2).jpg");
    em_dia(&b).await;
    em_dia(&a).await;
    assert_eq!(nomes(&a, &pasta.id).await, ["Tarde (2).jpg", "Tarde.jpg"]);
    assert!(a.espaco(SRV.into()).await.unwrap().total > 0);
    a.para_lixeira(SRV.into(), vec![pasta.id.clone()]).await.unwrap();
    a.apaga_documento("notas".into(), nota.clone()).await.unwrap();
    em_dia(&a).await;
    em_dia(&b).await;
    assert!(b.item(SRV.into(), pasta.id.clone()).await.is_err());
    assert!(corpo(&b, "notas", &nota).await.is_none());
    assert!(!Path::new(&p).exists(), "o cache do que foi apagado sai do disco");
    a.fecha().await;
    b.fecha().await;
}

#[tokio::test(flavor = "multi_thread", worker_threads = 2)]
async fn sem_rede_e_depois_com_rede() {
    let Some(s) = alvo() else { return };
    let _v = VEZ.lock().await;
    let d = tempfile::tempdir().unwrap();
    let (cabo, url) = Cabo::novo(&s).await;
    let a = aparelho(&url, &d.path().join("a"), "A").await;
    let marca = novo();
    let velha = a.cria_pasta(SRV.into(), "".into(), format!("Velha {marca}"), None).await.unwrap().id;
    let some = a.cria_pasta(SRV.into(), velha.clone(), "Some".into(), None).await.unwrap().id;
    em_dia(&a).await;
    cabo.cortado.store(true, SeqCst);
    a.tenta().await.unwrap();
    ate("perceber a queda", 15, || async { (a.estado().conexao == Conexao::Desconectado).then_some(()) }).await;

    let t = Instant::now();
    let ids: Vec<_> = (0..300).map(|_| novo()).collect();
    for (k, id) in ids.iter().enumerate() {
        grava(&a, "notas", id, json!({ "titulo": format!("Nota {k}"), "blocos": [] })).await;
    }
    grava(&a, "notas", &ids[0], json!({ "titulo": "Nota zero", "blocos": [{ "id": "x", "tipo": "texto", "texto": "mudou" }] })).await;
    a.apaga_documento("notas".into(), ids[1].clone()).await.unwrap();
    let nova = a.cria_pasta(SRV.into(), velha.clone(), "Nova".into(), None).await.unwrap().id;
    let dentro = a.cria_pasta(SRV.into(), nova.clone(), "Dentro".into(), None).await.unwrap().id;
    let f = d.path().join("texto.txt");
    std::fs::write(&f, "escrito sem rede").unwrap();
    let env = a.envia(f.to_string_lossy().into(), dentro.clone(), None).await.unwrap();
    std::fs::remove_file(&f).unwrap();
    a.renomeia(SRV.into(), env.id.clone(), "renomeado.txt".into()).await.unwrap();
    a.move_itens(SRV.into(), vec![nova.clone()], some.clone()).await.unwrap();
    a.renomeia(SRV.into(), some.clone(), "Ficou".into()).await.unwrap();
    println!("312 mudanças sem rede em {:?}", t.elapsed());
    let aberto = a.abre_arquivo(SRV.into(), env.id.clone(), false).await.unwrap();
    assert_eq!(std::fs::read_to_string(aberto).unwrap(), "escrito sem rede");
    assert_eq!(a.transferencias().await.unwrap()[0].estado, EstadoTransferencia::EsperandoRede);
    // O app fecha e abre ainda sem rede: nada se perde.
    a.fecha().await;
    drop(a);
    let a = Nucleo::abre(&d.path().join("a")).await.unwrap();
    assert!(a.estado().pendentes >= 300, "{:?}", a.estado());
    assert_eq!(nomes(&a, &dentro).await, ["renomeado.txt"]);

    cabo.cortado.store(false, SeqCst);
    let t = Instant::now();
    em_dia(&a).await;
    println!("fila inteira aplicada em {:?}", t.elapsed());
    assert_eq!(a.estado().recusadas, 0, "{:?}", a.pendentes().await);
    let b = aparelho(&s, &d.path().join("b"), "B").await;
    em_dia(&b).await;
    assert_eq!(nomes(&b, &velha).await, ["Ficou"]);
    assert_eq!(nomes(&b, &some).await, ["Nova"]);
    assert_eq!(nomes(&b, &dentro).await, ["renomeado.txt"]);
    assert_eq!(corpo(&b, "notas", &ids[0]).await.unwrap()["titulo"], "Nota zero");
    assert!(corpo(&b, "notas", &ids[1]).await.is_none());
    assert_eq!(corpo(&b, "notas", &ids[299]).await.unwrap()["titulo"], "Nota 299");
    b.lote_documentos(ids.iter().map(|i| MudancaDocumento { colecao: "notas".into(), id: i.clone(), corpo: None }).collect()).await.unwrap();
    em_dia(&b).await;
    a.fecha().await;
    b.fecha().await;
}

#[tokio::test(flavor = "multi_thread", worker_threads = 2)]
async fn envio_com_cortes() {
    let Some(s) = alvo() else { return };
    let _v = VEZ.lock().await;
    let d = tempfile::tempdir().unwrap();
    let (cabo, url) = Cabo::novo(&s).await;
    let a = aparelho(&url, &d.path().join("a"), "A").await;
    let f = d.path().join("video.bin");
    let h = arquivo(&f, 40);
    em_dia(&a).await;
    cabo.subiu.store(0, SeqCst);
    cabo.corta_em.store(5 << 20, SeqCst);
    let i = a.envia(f.to_string_lossy().into(), "".into(), Some(format!("{}.bin", novo()))).await.unwrap();
    ate("terminar entre cortes", 90, || async { a.item(SRV.into(), i.id.clone()).await.ok().filter(|i| i.estado == EstadoLocal::NoCache) }).await;
    let subiu = cabo.subiu.load(SeqCst) >> 20;
    println!("40 MB com {} cortes: {subiu} MB subiram", cabo.cortes.load(SeqCst));
    assert!(cabo.cortes.load(SeqCst) >= 5 && subiu < 60);
    cabo.corta_em.store(-1, SeqCst);
    // Baixar com quedas também retoma.
    let b = aparelho(&url, &d.path().join("b"), "B").await;
    em_dia(&b).await;
    let destino = d.path().join("copia.bin").to_string_lossy().into_owned();
    b.baixa(i.id.clone(), Some(destino.clone())).await.unwrap();
    for _ in 0..3 {
        tokio::time::sleep(Duration::from_millis(60)).await;
        cabo.cortado.store(true, SeqCst);
        tokio::time::sleep(Duration::from_millis(120)).await;
        cabo.cortado.store(false, SeqCst);
    }
    ate("baixar", 60, || async { b.transferencias().await.unwrap().iter().any(|t| t.estado == EstadoTransferencia::Pronta).then_some(()) }).await;
    assert_eq!(hash(&destino), h);
    a.para_lixeira(SRV.into(), vec![i.id]).await.unwrap();
    em_dia(&a).await;
    a.fecha().await;
    b.fecha().await;
}

/// O processo filho de `queda_no_meio_do_envio`: envia e espera ser morto.
#[tokio::test(flavor = "multi_thread", worker_threads = 2)]
async fn filho_que_morre() {
    let Ok(pasta) = std::env::var("FILHO") else { return };
    let n = Nucleo::abre(&PathBuf::from(&pasta)).await.unwrap();
    let f = PathBuf::from(&pasta).join("../grande.bin");
    n.envia(f.to_string_lossy().into(), "".into(), Some(std::env::var("NOME").unwrap())).await.unwrap();
    for i in 0.. {
        grava(&n, "notas", &std::env::var("NOTA").unwrap(), json!({ "titulo": format!("{i}"), "blocos": [] })).await;
        tokio::time::sleep(Duration::from_millis(5)).await;
    }
}

#[tokio::test(flavor = "multi_thread", worker_threads = 2)]
async fn queda_no_meio_do_envio() {
    let Some(s) = alvo() else { return };
    let _v = VEZ.lock().await;
    let d = tempfile::tempdir().unwrap();
    let (cabo, url) = Cabo::novo(&s).await;
    let pasta = d.path().join("a");
    let a = aparelho(&url, &pasta, "A").await;
    em_dia(&a).await;
    a.fecha().await;
    drop(a);
    let h = arquivo(&d.path().join("grande.bin"), 300);
    let (nome, nota) = (format!("{}.bin", novo()), novo());
    cabo.subiu.store(0, SeqCst);
    let mut filho = std::process::Command::new(std::env::current_exe().unwrap())
        .args(["--exact", "filho_que_morre"])
        .envs([("FILHO", pasta.to_str().unwrap()), ("NOME", &nome), ("NOTA", &nota)])
        .stdout(std::process::Stdio::null())
        .spawn()
        .unwrap();
    ate("passar do meio", 30, || async { (cabo.subiu.load(SeqCst) > 100 << 20).then_some(()) }).await;
    filho.kill().unwrap();
    filho.wait().unwrap();
    let ate_a_queda = cabo.subiu.load(SeqCst) >> 20;
    let a = Nucleo::abre(&pasta).await.unwrap();
    let i = lista(&a, "").await.into_iter().find(|i| i.nome == nome).expect("o arquivo continua na lista");
    let t = Instant::now();
    ate("terminar depois da queda", 60, || async { a.item(SRV.into(), i.id.clone()).await.ok().filter(|i| i.estado == EstadoLocal::SoNaNuvem) }).await;
    let total = cabo.subiu.load(SeqCst) >> 20;
    println!("300 MB: morto com {ate_a_queda} MB no ar, retomou e terminou em {:?}; {total} MB subiram ao todo", t.elapsed());
    assert!(total < 335, "recomeçou do zero");
    em_dia(&a).await;
    let destino = d.path().join("volta.bin").to_string_lossy().into_owned();
    a.baixa(i.id.clone(), Some(destino.clone())).await.unwrap();
    ate("baixar", 60, || async { Path::new(&destino).exists().then_some(()) }).await;
    assert_eq!(hash(&destino), h);
    let b = aparelho(&s, &d.path().join("b"), "B").await;
    em_dia(&b).await;
    assert_eq!(corpo(&b, "notas", &nota).await.unwrap()["titulo"], corpo(&a, "notas", &nota).await.unwrap()["titulo"]);
    a.para_lixeira(SRV.into(), vec![i.id]).await.unwrap();
    em_dia(&a).await;
    a.fecha().await;
    b.fecha().await;
}

#[tokio::test(flavor = "multi_thread", worker_threads = 2)]
async fn conflitos_guardam_as_duas_versoes() {
    let Some(s) = alvo() else { return };
    let _v = VEZ.lock().await;
    let d = tempfile::tempdir().unwrap();
    let a = aparelho(&s, &d.path().join("a"), "A").await;
    let b = aparelho(&s, &d.path().join("b"), "B").await;
    let (nota, livre) = (novo(), novo());
    let bloco = |t: &str| json!([{ "id": "1", "tipo": "texto", "texto": t }]);
    grava(&a, "notas", &nota, json!({ "titulo": "Lista", "doc": bloco("base"), "blocos": bloco("base") })).await;
    grava(&a, "notas", &livre, json!({ "titulo": "Outra", "blocos": bloco("base") })).await;
    let f = d.path().join("tese.txt");
    std::fs::write(&f, "base").unwrap();
    let arq = a.envia(f.to_string_lossy().into(), "".into(), Some(format!("{}.txt", novo()))).await.unwrap();
    em_dia(&a).await;
    em_dia(&b).await;
    let (pa, pb) = (a.abre_arquivo(SRV.into(), arq.id.clone(), true).await.unwrap(), b.abre_arquivo(SRV.into(), arq.id.clone(), true).await.unwrap());
    b.liga_rede(false);
    ate("B sem rede", 10, || async { (b.estado().conexao == Conexao::Desconectado).then_some(()) }).await;

    grava(&a, "notas", &nota, json!({ "titulo": "Lista", "doc": bloco("de A"), "blocos": bloco("de A") })).await;
    grava(&a, "notas", &livre, json!({ "titulo": "Título de A", "blocos": bloco("base") })).await;
    std::fs::write(&pa, "conteúdo de A").unwrap();
    grava(&b, "notas", &nota, json!({ "titulo": "Lista", "doc": bloco("de B"), "blocos": bloco("de B") })).await;
    grava(&b, "notas", &livre, json!({ "titulo": "Outra", "blocos": bloco("texto de B") })).await;
    std::fs::write(&pb, "conteúdo de B!").unwrap();
    tokio::time::sleep(Duration::from_millis(1700)).await;
    a.tenta().await.unwrap();
    ate("A achar a edição", 10, || async { a.item(SRV.into(), arq.id.clone()).await.ok().filter(|i| i.tamanho == 14) }).await;
    em_dia(&a).await;
    b.liga_rede(true);
    ate("conflitos em B", 30, || async { (b.conflitos().await.unwrap().len() == 2).then_some(()) }).await;
    em_dia(&b).await;
    em_dia(&a).await;

    // Campos diferentes se juntam sem conflito.
    for n in [&a, &b] {
        let v = corpo(n, "notas", &livre).await.unwrap();
        assert_eq!((v["titulo"].as_str(), v["blocos"][0]["texto"].as_str()), (Some("Título de A"), Some("texto de B")));
    }
    let c = b.conflitos().await.unwrap();
    let cn = c.iter().find(|c| c.colecao == "notas").unwrap();
    let copia = cn.copia.clone().unwrap();
    for n in [&a, &b] {
        let v = corpo(n, "notas", &nota).await.unwrap();
        assert_eq!((v["doc"][0]["texto"].as_str(), v["blocos"][0]["texto"].as_str()), (Some("de A"), Some("de A")));
        let v = corpo(n, "notas", &copia).await.unwrap();
        assert_eq!((v["titulo"].as_str(), v["doc"][0]["texto"].as_str(), v["blocos"][0]["texto"].as_str()), (Some("Lista (outra versão)"), Some("de B"), Some("de B")));
    }
    let ca = c.iter().find(|c| c.colecao == "arquivos").unwrap();
    let outro = ca.copia.clone().unwrap();
    for (id, texto) in [(&arq.id, "conteúdo de A"), (&outro, "conteúdo de B!")] {
        for n in [&a, &b] {
            let p = n.abre_arquivo(SRV.into(), id.clone(), true).await.unwrap();
            assert_eq!(std::fs::read_to_string(p).unwrap(), texto);
        }
    }
    // Escolher a minha: a cópia some e a nota passa a ser a de B em todo lugar.
    b.resolve(cn.id.clone(), EscolhaConflito::Minha).await.unwrap();
    b.resolve(ca.id.clone(), EscolhaConflito::Minha).await.unwrap();
    em_dia(&b).await;
    em_dia(&a).await;
    assert_eq!(corpo(&a, "notas", &nota).await.unwrap()["blocos"][0]["texto"], "de B");
    assert!(corpo(&a, "notas", &copia).await.is_none());
    assert!(a.item(SRV.into(), arq.id.clone()).await.is_err());
    assert_eq!(a.item(SRV.into(), outro.clone()).await.unwrap().nome, arq.nome);
    assert!(b.conflitos().await.unwrap().is_empty());
    a.para_lixeira(SRV.into(), vec![outro]).await.unwrap();
    em_dia(&a).await;
    a.fecha().await;
    b.fecha().await;
}

#[tokio::test(flavor = "multi_thread", worker_threads = 2)]
async fn cache_solta_os_menos_vistos() {
    let Some(s) = alvo() else { return };
    let _v = VEZ.lock().await;
    let d = tempfile::tempdir().unwrap();
    let a = aparelho(&s, &d.path().join("a"), "A").await;
    let mut ids = vec![];
    for k in 0..4 {
        let f = d.path().join(format!("f{k}.bin"));
        arquivo(&f, 2);
        ids.push(a.envia(f.to_string_lossy().into(), "".into(), Some(format!("{k}-{}.bin", novo()))).await.unwrap().id);
    }
    em_dia(&a).await;
    let estado = |i: usize| { let (a, id) = (a.clone(), ids[i].clone()); async move { a.item(SRV.into(), id).await.unwrap().estado } };
    a.fixa(ids[3].clone(), true).await.unwrap();
    for _ in 0..3 {
        a.abre_arquivo(SRV.into(), ids[0].clone(), false).await.unwrap();
    }
    a.define_limite(Some(5 << 20), None).await.unwrap();
    assert_eq!((estado(0).await, estado(3).await), (EstadoLocal::NoCache, EstadoLocal::Fixado));
    assert_eq!([estado(1).await, estado(2).await].iter().filter(|e| **e == EstadoLocal::SoNaNuvem).count(), 1);
    a.limpa_cache().await.unwrap();
    assert_eq!((estado(0).await, estado(3).await), (EstadoLocal::SoNaNuvem, EstadoLocal::Fixado));
    // Fixar o que não está aqui baixa sozinho.
    a.fixa(ids[1].clone(), true).await.unwrap();
    ate("baixar o fixado", 20, || async { (estado(1).await == EstadoLocal::Fixado).then_some(()) }).await;
    let u = a.uso_cache().await.unwrap();
    assert_eq!((u.arquivos, u.fixados), (4 << 20, 4 << 20));
    a.para_lixeira(SRV.into(), ids.clone()).await.unwrap();
    em_dia(&a).await;
    a.fecha().await;
}

/// TAMANHO_GB=5 para o teste cheio. Mede a memória deste processo, que só tem o núcleo.
#[tokio::test(flavor = "multi_thread", worker_threads = 2)]
async fn arquivo_enorme_com_pouca_memoria() {
    let (Some(s), Ok(gb)) = (alvo(), std::env::var("TAMANHO_GB")) else { return };
    let _v = VEZ.lock().await;
    let d = tempfile::tempdir_in(std::env::var("PASTA_GRANDE").unwrap_or(std::env::temp_dir().to_string_lossy().into())).unwrap();
    let a = aparelho(&s, &d.path().join("a"), "A").await;
    em_dia(&a).await;
    let f = d.path().join("enorme.bin");
    let h = arquivo(&f, gb.parse::<usize>().unwrap() * 1024);
    let antes = memoria_mb();
    let pico = Arc::new(AtomicI64::new(0));
    let (p, fim) = (pico.clone(), Arc::new(AtomicBool::new(false)));
    let ate_o_fim = fim.clone();
    let medidor = tokio::spawn(async move {
        while !ate_o_fim.load(SeqCst) {
            p.fetch_max((memoria_mb() * 10.) as i64, SeqCst);
            tokio::time::sleep(Duration::from_millis(50)).await;
        }
    });
    let t = Instant::now();
    let i = a.envia(f.to_string_lossy().into(), "".into(), Some(format!("{}.bin", novo()))).await.unwrap();
    println!("na lista em {:?}", t.elapsed());
    // Pausa e retoma no meio.
    ate("andar", 120, || async { a.transferencias().await.unwrap().into_iter().find(|t| t.feito > 200 << 20) }).await;
    let id = a.transferencias().await.unwrap()[0].id.clone();
    a.pausa(id.clone()).await.unwrap();
    tokio::time::sleep(Duration::from_millis(300)).await;
    let parada = a.transferencias().await.unwrap()[0].clone();
    assert_eq!(parada.estado, EstadoTransferencia::Pausada);
    tokio::time::sleep(Duration::from_millis(500)).await;
    assert_eq!(a.transferencias().await.unwrap()[0].feito, parada.feito);
    a.retoma(id).await.unwrap();
    ate("subir", 500, || async { a.item(SRV.into(), i.id.clone()).await.ok().filter(|i| i.estado == EstadoLocal::SoNaNuvem) }).await;
    println!("{gb} GB enviados em {:?}; memória {antes:.1} MB antes, pico {:.1} MB", t.elapsed(), pico.load(SeqCst) as f64 / 10.);
    std::fs::remove_file(&f).unwrap();
    let t = Instant::now();
    pico.store(0, SeqCst);
    let destino = d.path().join("volta.bin").to_string_lossy().into_owned();
    a.baixa(i.id.clone(), Some(destino.clone())).await.unwrap();
    ate("descer", 500, || async { Path::new(&destino).exists().then_some(()) }).await;
    println!("{gb} GB baixados em {:?}; pico {:.1} MB", t.elapsed(), pico.load(SeqCst) as f64 / 10.);
    assert!(pico.load(SeqCst) as f64 / 10. < antes + 40.);
    fim.store(true, SeqCst);
    medidor.await.unwrap();
    assert_eq!(hash(&destino), h);
    a.para_lixeira(SRV.into(), vec![i.id]).await.unwrap();
    em_dia(&a).await;
    a.fecha().await;
}
