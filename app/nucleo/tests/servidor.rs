//! Ponta a ponta com o servidor de verdade (veja `sobe_servidor.sh`). Entre o
//! núcleo e ele fica um cabo que os testes cortam. Sem SERVIDOR_TESTE, nada roda.
//! Com Docker, use `sobe_servidor_docker.sh`.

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
    /// Corta e espera cair o que estava aberto.
    async fn corta(&self) {
        self.cortado.store(true, SeqCst);
        tokio::time::sleep(Duration::from_millis(200)).await;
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
    let e = a.espaco(SRV.into()).await.unwrap();
    let r = e.resumo.unwrap();
    // Os testes dividem a conta: só dá para saber o mínimo.
    assert!(e.total > 0 && r.arquivos >= 2 && r.bytes_arquivos > 0 && r.bytes_arquivos <= e.usado && r.notas > 0, "{r:?}");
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

/// Morre junto com o teste, mesmo que ele falhe antes da hora.
struct Filho(std::process::Child);
impl Drop for Filho {
    fn drop(&mut self) {
        let _ = self.0.kill();
        let _ = self.0.wait();
    }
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
    let mut filho = Filho(std::process::Command::new(std::env::current_exe().unwrap())
        .args(["--exact", "filho_que_morre"])
        .envs([("FILHO", pasta.to_str().unwrap()), ("NOME", &nome), ("NOTA", &nota)])
        .stdout(std::process::Stdio::null())
        .spawn()
        .unwrap());
    ate("passar do meio", 30, || async { (cabo.subiu.load(SeqCst) > 100 << 20).then_some(()) }).await;
    filho.0.kill().unwrap();
    filho.0.wait().unwrap();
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
    for x in [cn, ca] {
        assert_eq!(x.aparelho.as_deref(), Some("A"), "{x:?}");
        assert!(x.minha_em.is_some() && x.do_servidor_em.is_some(), "{x:?}");
    }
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

async fn lixo(n: &Nucleo) -> ConteudoLixeira {
    n.lixeira().await.unwrap()
}
fn alvo_de(i: &ItemLixeira) -> AlvoLixeira {
    AlvoLixeira { id: i.id.clone(), tipo: i.tipo }
}
async fn tudo_em_dia(v: &[&Nucleo]) {
    for n in v {
        em_dia(n).await;
    }
}

#[tokio::test(flavor = "multi_thread", worker_threads = 2)]
async fn lixeira_do_servidor() {
    let Some(s) = alvo() else { return };
    let _v = VEZ.lock().await;
    let d = tempfile::tempdir().unwrap();
    let (cabo, url) = Cabo::novo(&s).await;
    let a = aparelho(&url, &d.path().join("a"), "A").await;
    let b = aparelho(&s, &d.path().join("b"), "B").await;
    a.esvazia_lixeira().await.unwrap();
    let marca = novo();
    let avisos = Arc::new(AtomicI64::new(0));
    let conta = avisos.clone();
    b.escuta(move |x| {
        if matches!(x, nucleo::nucleo::Aviso::Lixeira) {
            conta.fetch_add(1, SeqCst);
        }
    });

    let pasta = a.cria_pasta(SRV.into(), "".into(), format!("Pasta {marca}"), Some(r##"{"cor":"#ff0000"}"##.into())).await.unwrap().id;
    let sub = a.cria_pasta(SRV.into(), pasta.clone(), "Sub".into(), None).await.unwrap().id;
    let foto = d.path().join("foto.jpg");
    image::RgbImage::from_fn(800, 600, |x, y| image::Rgb([(x / 4) as u8, (y / 3) as u8, 90])).save(&foto).unwrap();
    let dentro = a.envia(foto.to_string_lossy().into(), sub.clone(), None).await.unwrap().id;
    let solta = a.envia(foto.to_string_lossy().into(), pasta.clone(), Some("solta.jpg".into())).await.unwrap().id;
    let (caderno, divisoria, nota, tabela, linha) = (novo(), novo(), novo(), novo(), novo());
    grava(&a, "pastas", &caderno, json!({ "nome": "Caderno", "forma": "caderno" })).await;
    grava(&a, "pastas", &divisoria, json!({ "nome": "Divisória", "pai": caderno })).await;
    grava(&a, "tabelas", &tabela, json!({ "nome": "Tarefas", "cols": [] })).await;
    grava(&a, "notas", &nota, json!({ "titulo": "Receita", "blocos": [{ "id": "1", "tipo": "texto", "texto": "Farinha" }] })).await;
    grava(&a, "notas", &linha, json!({ "titulo": "Primeira", "base": tabela, "blocos": [{ "id": "1", "tipo": "texto", "texto": "Texto da linha" }] })).await;
    em_dia(&a).await;
    ate("prévia pronta", 30, || async {
        em_dia(&a).await;
        a.miniatura(1, SRV.into(), solta.clone(), 256, 0).await.unwrap()
    })
    .await;
    tudo_em_dia(&[&b]).await;

    // Sem rede: o que saiu daqui já aparece, mesmo sem o servidor saber.
    cabo.corta().await;
    a.para_lixeira(SRV.into(), vec![solta.clone()]).await.unwrap();
    let l = lixo(&a).await;
    assert_eq!((l.da_rede, l.itens.len(), l.itens[0].nome.as_str(), l.itens[0].onde.clone()), (false, 1, "solta.jpg", format!("Pasta {marca}")));
    cabo.cortado.store(false, SeqCst);
    em_dia(&a).await;
    a.para_lixeira(SRV.into(), vec![pasta.clone()]).await.unwrap();
    for (c, id) in [("notas", &nota), ("notas", &linha), ("tabelas", &tabela), ("pastas", &divisoria), ("pastas", &caderno)] {
        a.apaga_documento(c.into(), id.clone()).await.unwrap();
    }
    tudo_em_dia(&[&a, &b]).await;
    assert!(avisos.load(SeqCst) > 0);
    let l = lixo(&b).await;
    let acha = |n: &str| l.itens.iter().find(|i| i.nome == n).unwrap_or_else(|| panic!("falta {n}: {l:?}"));
    assert!(l.da_rede && l.dias == 30);
    assert_eq!(l.itens.len(), 7);
    assert_eq!((acha("Receita").tipo, acha("Caderno").tipo, acha("Tarefas").tipo), (TipoLixo::Nota, TipoLixo::Caderno, TipoLixo::Tabela));
    let i = acha("solta.jpg");
    assert_eq!((i.tipo, i.item, i.onde.clone(), i.hash.is_some()), (TipoLixo::Arquivo, TipoItem::Imagem, format!("Pasta {marca}"), true));
    assert_eq!(i.soma_em - i.apagado_em, 30 * 24 * 3600 * 1000);
    assert_eq!(acha(&format!("Pasta {marca}")).item, TipoItem::Pasta);
    assert!(acha(&format!("Pasta {marca}")).estilo.as_ref().unwrap().contains("#ff0000"));
    assert_eq!(l.bytes, i.tamanho);
    assert!(b.miniatura(2, SRV.into(), solta.clone(), 256, 0).await.unwrap().is_some(), "miniatura do que está na lixeira");

    // Tudo de volta, pedido fora de ordem.
    let mut itens: Vec<_> = l.itens.iter().map(alvo_de).collect();
    itens.reverse();
    let r = b.restaura_lixo(itens).await.unwrap();
    assert_eq!((r.feitos.len(), r.falhas.len()), (7, 0), "{r:?}");
    // Desfazer: o que acabou de voltar já aceita ir de novo.
    let volta = b.item(SRV.into(), pasta.clone()).await.unwrap();
    b.para_lixeira(SRV.into(), vec![volta.id.clone()]).await.unwrap();
    assert_eq!(b.restaura_lixo(vec![AlvoLixeira { id: volta.id, tipo: TipoLixo::Arquivo }]).await.unwrap().feitos.len(), 1);
    tudo_em_dia(&[&b, &a]).await;
    for n in [&a, &b] {
        assert_eq!(n.item(SRV.into(), solta.clone()).await.unwrap().pai, pasta);
        assert_eq!(n.item(SRV.into(), dentro.clone()).await.unwrap().pai, sub);
        assert_eq!(corpo(n, "pastas", &caderno).await.unwrap()["nome"], "Caderno");
        assert_eq!(corpo(n, "pastas", &divisoria).await.unwrap()["pai"], caderno.as_str());
        assert_eq!(corpo(n, "tabelas", &tabela).await.unwrap()["nome"], "Tarefas");
        assert_eq!(corpo(n, "notas", &nota).await.unwrap()["blocos"][0]["texto"], "Farinha");
        let v = corpo(n, "notas", &linha).await.unwrap();
        assert_eq!((v["base"].as_str(), v["blocos"][0]["texto"].as_str()), (Some(tabela.as_str()), Some("Texto da linha")));
        assert!(lixo(n).await.itens.is_empty());
        assert_eq!(n.estado().recusadas + n.estado().conflitos, 0);
    }

    // Excluir de vez não espera a fila; o que já não está lá não volta.
    a.para_lixeira(SRV.into(), vec![solta.clone()]).await.unwrap();
    let i = lixo(&a).await.itens.iter().find(|i| i.id == solta).map(alvo_de).unwrap();
    assert_eq!(a.exclui_lixo(vec![i.clone()]).await.unwrap().feitos, [solta.clone()]);
    let r = a.restaura_lixo(vec![i]).await.unwrap();
    assert_eq!((r.feitos.len(), r.falhas[0].id.as_str(), r.falhas[0].erro.codigo), (0, solta.as_str(), CodigoErro::NaoEncontrado));
    a.para_lixeira(SRV.into(), vec![pasta.clone()]).await.unwrap();
    a.esvazia_lixeira().await.unwrap();
    assert!(lixo(&a).await.itens.is_empty());
    tudo_em_dia(&[&a, &b]).await;
    assert!(b.item(SRV.into(), dentro.clone()).await.is_err());
    // Sem rede, restaurar diz que é a rede.
    a.apaga_documento("notas".into(), nota.clone()).await.unwrap();
    em_dia(&a).await;
    lixo(&a).await;
    cabo.corta().await;
    let l = lixo(&a).await;
    assert_eq!((l.da_rede, l.itens.len()), (false, 1));
    assert_eq!(a.restaura_lixo(l.itens.iter().map(alvo_de).collect()).await.unwrap_err().codigo, CodigoErro::SemConexao);
    a.fecha().await;
    b.fecha().await;
}

#[tokio::test(flavor = "multi_thread", worker_threads = 2)]
async fn aparelhos_da_conta() {
    let Some(s) = alvo() else { return };
    let _v = VEZ.lock().await;
    let d = tempfile::tempdir().unwrap();
    assert_eq!(Nucleo::abre(&d.path().join("x")).await.unwrap().situacao(format!("{s}/")).await.unwrap().versao, "0.7.0");
    let a = aparelho(&s, &d.path().join("a"), "Este").await;
    let b = aparelho(&s, &d.path().join("b"), "Outro").await;
    let l = a.aparelhos().await.unwrap();
    assert_eq!((l[0].nome.as_str(), l[0].este, l[0].versao.as_str(), l[0].tipo), ("Este", true, nucleo::cliente::VERSAO_APP, TipoAparelho::Computador));
    assert!(l[1..].iter().all(|x| !x.este) && l[1..].windows(2).all(|p| p[0].visto_em >= p[1].visto_em));
    let outro = l.iter().find(|x| x.nome == "Outro").unwrap().id.clone();
    assert_eq!(a.renomeia_aparelho(outro.clone(), " Notebook ".into()).await.unwrap().nome, "Notebook");
    assert_eq!(a.renomeia_aparelho(l[0].id.clone(), "Sala".into()).await.unwrap().nome, "Sala");
    assert_eq!(a.sessao().unwrap().aparelho, "Sala");
    assert_eq!(a.renomeia_aparelho(outro.clone(), "  ".into()).await.unwrap_err().codigo, CodigoErro::NomeInvalido);
    b.aparelhos().await.unwrap();
    assert_eq!(b.sessao().unwrap().aparelho, "Notebook");
    a.desconecta_aparelho(outro.clone()).await.unwrap();
    a.desconecta_aparelho(outro.clone()).await.unwrap();
    assert!(a.aparelhos().await.unwrap().iter().all(|x| x.id != outro));
    b.tenta().await.unwrap();
    ate("B sair da conta", 15, || async { b.sessao().is_none().then_some(()) }).await;
    a.desconecta_aparelho(l[0].id.clone()).await.unwrap();
    assert!(a.sessao().is_none());
    a.fecha().await;
    b.fecha().await;
}

/// Precisa da versão de mentira que `sobe_servidor_docker.sh` põe em `releases/`.
#[tokio::test(flavor = "multi_thread", worker_threads = 2)]
async fn versao_nova_do_app() {
    let Some(s) = alvo() else { return };
    let _v = VEZ.lock().await;
    let d = tempfile::tempdir().unwrap();
    let (cabo, url) = Cabo::novo(&s).await;
    let a = aparelho(&url, &d.path().join("a"), "A").await;
    let http = reqwest::Client::new();
    let r: Value = http
        .post(format!("{s}/api/v1/auth/login"))
        .json(&json!({ "username": "dono", "password": "uma senha de teste 1", "device_name": "Publica", "platform": "windows" }))
        .send().await.unwrap().json().await.unwrap();
    let publica = |versao: &'static str, sha: String| {
        let p = http.post(format!("{s}/api/v1/app/releases")).bearer_auth(r["access_token"].as_str().unwrap()).json(&json!({
            "platform": "windows", "version": versao, "build_number": 99, "op_schema_version": 2, "min_compatible_version": "0.1.0",
            "changelog": "- Lixeira nova.\n- Abre mais rápido.", "file_rel_path": "teste.exe", "sha256": sha }));
        async move {
            let r = p.send().await.unwrap();
            assert!(r.status().is_success(), "{}", r.text().await.unwrap());
        }
    };
    let bytes = vec![b'x'; 60_000_000];
    let certo: String = ring::digest::digest(&ring::digest::SHA256, &bytes).as_ref().iter().map(|b| format!("{b:02x}")).collect();
    let andou = Arc::new(std::sync::Mutex::new(vec![]));
    let g = andou.clone();
    a.escuta(move |x| {
        if let nucleo::nucleo::Aviso::Versao { parte, .. } = x {
            g.lock().unwrap().push(parte);
        }
    });

    publica("9.9.9", "0".repeat(64)).await;
    let v = a.procura_versao().await.unwrap().unwrap();
    assert_eq!((v.versao.as_str(), v.bytes, v.obrigatoria, v.novidades.clone()), ("9.9.9", 60_000_000, false, vec!["Lixeira nova.".to_string(), "Abre mais rápido.".into()]));
    assert_eq!(a.baixa_versao(v.id.clone()).await.unwrap_err().codigo, CodigoErro::Recusado);
    assert_eq!(a.instalador(v.id.clone()).await.unwrap(), None);
    assert!(!andou.lock().unwrap().contains(&1.));
    assert_eq!(std::fs::read_dir(d.path().join("a/atualizacoes")).unwrap().count(), 0, "o que não confere não fica no disco");

    publica("9.9.9", certo).await;
    let v = a.procura_versao().await.unwrap().unwrap();
    andou.lock().unwrap().clear();
    let (n, id) = (a.clone(), v.id.clone());
    let baixa = tokio::spawn(async move { n.baixa_versao(id).await });
    ate("começar a descer", 20, || async { (!andou.lock().unwrap().is_empty()).then_some(()) }).await;
    a.para_versao();
    assert_eq!(baixa.await.unwrap().unwrap_err().codigo, CodigoErro::Cancelado);
    let parte = std::fs::read_dir(d.path().join("a/atualizacoes")).unwrap().next().unwrap().unwrap();
    let tinha = parte.metadata().unwrap().len();
    assert!(parte.file_name().to_string_lossy().ends_with(".parte") && tinha > 0 && tinha < 60_000_000);
    assert_eq!(a.instalador(v.id.clone()).await.unwrap(), None);
    // A rede cai no meio e volta: continua de onde estava.
    let (n, id) = (a.clone(), v.id.clone());
    andou.lock().unwrap().clear();
    let baixa = tokio::spawn(async move { n.baixa_versao(id).await });
    ate("voltar a descer", 20, || async { (!andou.lock().unwrap().is_empty()).then_some(()) }).await;
    cabo.cortado.store(true, SeqCst);
    tokio::time::sleep(Duration::from_millis(200)).await;
    cabo.cortado.store(false, SeqCst);
    baixa.await.unwrap().unwrap();
    let v_ = andou.lock().unwrap().clone();
    assert!(v_[0] >= tinha as f64 / 60e6 && v_.windows(2).all(|p| p[0] <= p[1]) && v_.last() == Some(&1.), "{v_:?}");
    let p = a.instalador(v.id.clone()).await.unwrap().unwrap();
    assert!(p.ends_with("MeuDrive-9.9.9.exe") && std::fs::read(&p).unwrap() == bytes);
    // Quem mexer no arquivo depois de conferido não é entregue.
    std::fs::write(&p, "outro").unwrap();
    assert_eq!(a.instalador(v.id.clone()).await.unwrap(), None);
    a.fecha().await;
    let n = Nucleo::abre_versao(&d.path().join("a"), "10.0.0").await.unwrap();
    assert_eq!(n.procura_versao().await.unwrap(), None);
    assert_eq!(std::fs::read_dir(d.path().join("a/atualizacoes")).unwrap().count(), 0);
    n.fecha().await;
}

#[tokio::test(flavor = "multi_thread", worker_threads = 2)]
async fn pendentes_dizem_o_que_sao() {
    let Some(s) = alvo() else { return };
    let _v = VEZ.lock().await;
    let d = tempfile::tempdir().unwrap();
    let a = aparelho(&s, &d.path().join("a"), "A").await;
    let casa = a.cria_pasta(SRV.into(), "".into(), format!("Casa {}", novo()), None).await.unwrap();
    let x = a.cria_pasta(SRV.into(), casa.id.clone(), "Contas".into(), None).await.unwrap().id;
    let y = a.cria_pasta(SRV.into(), casa.id.clone(), "Fotos".into(), None).await.unwrap().id;
    let z = a.cria_pasta(SRV.into(), casa.id.clone(), "Velha".into(), None).await.unwrap().id;
    let (caderno, velha) = (novo(), novo());
    grava(&a, "pastas", &caderno, json!({ "nome": "Receitas" })).await;
    grava(&a, "notas", &velha, json!({ "titulo": "Bolo", "pasta": caderno, "blocos": [] })).await;
    em_dia(&a).await;
    a.liga_rede(false);
    ate("sem rede", 10, || async { (a.estado().conexao == Conexao::Desconectado).then_some(()) }).await;
    a.renomeia(SRV.into(), x.clone(), "Contas 2026".into()).await.unwrap();
    a.move_itens(SRV.into(), vec![y.clone()], x.clone()).await.unwrap();
    a.para_lixeira(SRV.into(), vec![z.clone()]).await.unwrap();
    a.cria_pasta(SRV.into(), "".into(), format!("Nova {}", novo()), None).await.unwrap();
    a.copia_itens(SRV.into(), vec![y.clone()], casa.id.clone()).await.unwrap();
    let f = d.path().join("Contrato.pdf");
    std::fs::write(&f, "x").unwrap();
    a.envia(f.to_string_lossy().into(), casa.id.clone(), None).await.unwrap();
    grava(&a, "notas", &velha, json!({ "titulo": "Bolo de fubá", "pasta": caderno, "blocos": [] })).await;
    grava(&a, "notas", &novo(), json!({ "titulo": "Lembrete", "blocos": [] })).await;
    let v: Vec<_> = a.pendentes().await.unwrap().into_iter().map(|p| (p.acao, p.nome, p.onde)).collect();
    use AcaoPendente::*;
    let casa_ = casa.nome.as_str();
    for (acao, nome, onde) in [(Renomeia, "Contas 2026", casa_), (Move, "Fotos", "Contas 2026"), (Apaga, "Velha", "Lixeira"), (Copia, "Fotos", casa_), (Envia, "Contrato.pdf", casa_), (Grava, "Bolo de fubá", "Receitas"), (Cria, "Lembrete", "")] {
        assert!(v.iter().any(|p| (p.0, p.1.as_str(), p.2.as_str()) == (acao, nome, onde)), "falta {acao:?} {nome} em {onde}: {v:?}");
    }
    assert!(v.iter().any(|p| p.0 == Cria && p.1.starts_with("Nova ") && p.2.is_empty()));
    // O que foi recusado vai de novo, com outro id que o servidor entenda.
    a.banco.escreve(|t| Ok(t.execute("UPDATE fila SET estado='recusada',erro='não' WHERE tipo='gravar'", [])?)).await.unwrap();
    a.liga_rede(true);
    em_dia(&a).await;
    assert_eq!((a.estado().recusadas, a.pendentes().await.unwrap().len()), (0, 0));
    a.para_lixeira(SRV.into(), vec![casa.id]).await.unwrap();
    em_dia(&a).await;
    a.fecha().await;
}

/// A versão do servidor chega antes de o app notar que outro programa salvou o arquivo.
#[tokio::test(flavor = "multi_thread", worker_threads = 2)]
async fn edicao_de_ultima_hora_nao_se_perde() {
    let Some(s) = alvo() else { return };
    let _v = VEZ.lock().await;
    let d = tempfile::tempdir().unwrap();
    let a = aparelho(&s, &d.path().join("a"), "Sala").await;
    let b = aparelho(&s, &d.path().join("b"), "Quarto").await;
    let f = d.path().join("tese.txt");
    std::fs::write(&f, "base").unwrap();
    let mut ids = vec![];
    for _ in 0..2 {
        ids.push(a.envia(f.to_string_lossy().into(), "".into(), Some(format!("{}.txt", novo()))).await.unwrap().id);
    }
    tudo_em_dia(&[&a, &b]).await;
    let mut pb = vec![];
    for id in &ids {
        pb.push(b.abre_arquivo(SRV.into(), id.clone(), true).await.unwrap());
    }
    b.liga_rede(false);
    ate("B sem rede", 10, || async { (b.estado().conexao == Conexao::Desconectado).then_some(()) }).await;
    // Um muda lá, o outro é apagado lá.
    std::fs::write(a.abre_arquivo(SRV.into(), ids[0].clone(), true).await.unwrap(), "conteúdo da Sala").unwrap();
    tokio::time::sleep(Duration::from_millis(1700)).await;
    a.tenta().await.unwrap();
    ate("a Sala achar a edição", 10, || async { a.item(SRV.into(), ids[0].clone()).await.ok().filter(|i| i.tamanho == 17) }).await;
    a.para_lixeira(SRV.into(), vec![ids[1].clone()]).await.unwrap();
    em_dia(&a).await;
    // Espera o servidor dizer o hash novo: é ele que faz soltar a cópia velha.
    ate("o servidor processar", 30, || async {
        em_dia(&a).await;
        a.banco.le({ let id = ids[0].clone(); move |c| Ok(c.query_row("SELECT json_extract(remoto,'$.processing_state')='ready' AND json_extract(remoto,'$.blake3_hash')=hash FROM nos WHERE id=?1", [id], |l| l.get::<_, Option<bool>>(0))?) }).await.unwrap().filter(|x| *x)
    })
    .await;
    for p in &pb {
        std::fs::write(p, "de última hora").unwrap();
    }
    b.liga_rede(true);
    let c = ate("o conflito em B", 30, || async { b.conflitos().await.unwrap().pop() }).await;
    assert_eq!((c.alvo.as_str(), c.aparelho.as_deref(), c.minha_em.is_some() && c.do_servidor_em.is_some()), (ids[0].as_str(), Some("Sala"), true));
    em_dia(&b).await;
    em_dia(&a).await;
    for n in [&a, &b] {
        for (id, texto) in [(&ids[0], "conteúdo da Sala"), (c.copia.as_ref().unwrap(), "de última hora"), (&ids[1], "de última hora")] {
            let p = n.abre_arquivo(SRV.into(), id.clone(), true).await.unwrap();
            assert_eq!(std::fs::read_to_string(p).unwrap(), texto);
        }
    }
    a.para_lixeira(SRV.into(), vec![ids[0].clone(), ids[1].clone(), c.copia.unwrap()]).await.unwrap();
    em_dia(&a).await;
    a.fecha().await;
    b.fecha().await;
}

#[tokio::test(flavor = "multi_thread", worker_threads = 2)]
async fn pasta_sempre_aqui() {
    let Some(s) = alvo() else { return };
    let _v = VEZ.lock().await;
    let d = tempfile::tempdir().unwrap();
    let a = aparelho(&s, &d.path().join("a"), "A").await;
    let b = aparelho(&s, &d.path().join("b"), "B").await;
    let f = d.path().join("f.bin");
    let envia = async |nome: String, pai: &str, bytes: usize| {
        std::fs::write(&f, vec![7u8; bytes]).unwrap();
        a.envia(f.to_string_lossy().into(), pai.into(), Some(nome)).await.unwrap().id
    };
    let pasta = a.cria_pasta(SRV.into(), "".into(), format!("Viagem {}", novo()), None).await.unwrap().id;
    let sub = a.cria_pasta(SRV.into(), pasta.clone(), "Dia 1".into(), None).await.unwrap().id;
    let mut dentro = vec![];
    // Mais do que cabe de uma vez na lista de transferências.
    for i in 0..45 {
        dentro.push(envia(format!("{i}.bin"), &sub, 10).await);
    }
    let direto = envia("direto.bin".into(), &pasta, 1000).await;
    let fora = envia(format!("{}.bin", novo()), "", 500).await;
    let estado = async |id: &str| b.item(SRV.into(), id.into()).await.unwrap().estado;
    tudo_em_dia(&[&a, &b]).await;

    b.fixa(pasta.clone(), true).await.unwrap();
    ate("tudo dentro descer", 60, || async {
        for id in dentro.iter().chain([&direto]) {
            if estado(id).await != EstadoLocal::Fixado {
                return None;
            }
        }
        Some(())
    })
    .await;
    let v = b.fixados().await.unwrap();
    assert_eq!((v.len(), v[0].id.as_str(), v[0].tamanho, v[0].estado), (1, pasta.as_str(), 1450, EstadoLocal::Fixado));
    // O que chega depois também desce, e o que é de fora continua fora.
    let depois = envia(format!("{}.bin", novo()), &sub, 50).await;
    em_dia(&a).await;
    ate("o que chegou depois", 30, || async {
        b.tenta().await.unwrap();
        (b.item(SRV.into(), depois.clone()).await.ok()?.estado == EstadoLocal::Fixado).then_some(())
    })
    .await;
    b.abre_arquivo(SRV.into(), fora.clone(), true).await.unwrap();
    let u = b.uso_cache().await.unwrap();
    assert_eq!((u.fixados, u.arquivos - u.fixados), (1500, 500));

    // Limpar e aperto de espaço só soltam o que não está fixado.
    b.define_limite(Some(1), None).await.unwrap();
    b.limpa_cache().await.unwrap();
    assert_eq!((estado(&fora).await, estado(&direto).await, b.uso_cache().await.unwrap().arquivos), (EstadoLocal::SoNaNuvem, EstadoLocal::Fixado, 1500));
    // Quem sai da pasta deixa de estar fixado; soltar um só, dentro dela, não faz sentido.
    assert_eq!(b.fixa(direto.clone(), false).await.unwrap_err().codigo, CodigoErro::Recusado);
    assert!(b.move_itens(SRV.into(), vec![depois.clone()], "".into()).await.unwrap().falhas.is_empty());
    assert_eq!(b.uso_cache().await.unwrap().fixados, 1450);

    // Soltar a pasta libera, menos o que foi fixado à parte.
    b.fixa(direto.clone(), true).await.unwrap();
    assert_eq!(b.fixados().await.unwrap().len(), 2);
    b.fixa(pasta.clone(), false).await.unwrap();
    assert_eq!((estado(&direto).await, estado(&dentro[0]).await, estado(&pasta).await), (EstadoLocal::Fixado, EstadoLocal::SoNaNuvem, EstadoLocal::Local));
    assert_eq!(b.uso_cache().await.unwrap().arquivos, 1000);

    // Soltar no meio para o que ainda vinha.
    b.liga_rede(false);
    ate("B sem rede", 10, || async { (b.estado().conexao == Conexao::Desconectado).then_some(()) }).await;
    b.fixa(pasta.clone(), true).await.unwrap();
    b.fixa(pasta.clone(), false).await.unwrap();
    b.liga_rede(true);
    em_dia(&b).await;
    assert!(b.transferencias().await.unwrap().iter().all(|t| t.estado == EstadoTransferencia::Pronta));
    assert_eq!(estado(&dentro[0]).await, EstadoLocal::SoNaNuvem);
    em_dia(&a).await;
    a.para_lixeira(SRV.into(), vec![pasta, fora, depois]).await.unwrap();
    em_dia(&a).await;
    a.fecha().await;
    b.fecha().await;
}
