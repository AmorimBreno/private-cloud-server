//! Documentos, pasta local e miniaturas pelo mesmo caminho que o app usa.

use nucleo::api::tipos::*;
use nucleo::nucleo::Aviso;
use nucleo::Nucleo;
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};

fn memoria_mb() -> f64 {
    let s = std::fs::read_to_string("/proc/self/statm").unwrap_or_default();
    s.split(' ').nth(1).and_then(|p| p.parse::<f64>().ok()).unwrap_or(0.) * 4096. / 1048576.
}

#[tokio::test(flavor = "multi_thread", worker_threads = 2)]
async fn dez_mil_arquivos() {
    let d = tempfile::tempdir().unwrap();
    let raiz = d.path().join("r");
    std::fs::create_dir(&raiz).unwrap();
    for i in 0..10_000 {
        std::fs::write(raiz.join(format!("Foto {i}.jpg")), "x").unwrap();
    }
    let n = Nucleo::abre(&d.path().join("dados")).await.unwrap();
    let f = n.abre_pasta(raiz.to_string_lossy().into(), None, true).await.unwrap().id;
    let antes = memoria_mb();
    let t = Instant::now();
    let p = n.lista(f.clone(), "".into(), Ordem::default(), 0, 200, vec![]).await.unwrap();
    let primeira = t.elapsed();
    assert_eq!((p.total, p.itens.len(), p.itens[199].nome.as_str()), (10_000, 200, "Foto 199.jpg"));
    let t = Instant::now();
    for i in 0..50 {
        let p = n.lista(f.clone(), "".into(), Ordem::default(), i * 200, 200, vec![]).await.unwrap();
        assert_eq!(p.itens[0].nome, format!("Foto {}.jpg", i * 200));
    }
    let resto = t.elapsed();
    let t = Instant::now();
    n.lista(f.clone(), "".into(), Ordem { por: CampoOrdem::Data, crescente: false, pastas_primeiro: true }, 0, 200, vec![]).await.unwrap();
    println!("10.000 itens: 1a pagina {primeira:?}, 50 paginas {resto:?}, outra ordem {:?}, memoria +{:.1} MB", t.elapsed(), memoria_mb() - antes);
    let t = Instant::now();
    assert_eq!(n.busca_arquivos(f, "foto 9999".into(), "".into(), 50).await.unwrap().len(), 1);
    println!("busca em 10.000: {:?}", t.elapsed());
    assert!(primeira < Duration::from_secs(2));
}

#[tokio::test(flavor = "multi_thread", worker_threads = 2)]
async fn documentos_gravam_buscam_e_avisam() {
    let d = tempfile::tempdir().unwrap();
    let n = Nucleo::abre(d.path()).await.unwrap();
    let avisos = Arc::new(Mutex::new(vec![]));
    let a = avisos.clone();
    n.escuta(move |x| {
        if let Aviso::Documentos { ids, .. } = x {
            a.lock().unwrap().extend(ids)
        }
    });
    let lote = (0..5000).map(|i| MudancaDocumento { colecao: "notas".into(), id: format!("n{i}"), corpo: Some(format!(r#"{{"titulo":"Nota {i}","doc":[{{"type":"paragraph","content":[{{"text":"Lição número {i}"}}]}}]}}"#)) }).collect();
    let t = Instant::now();
    n.lote_documentos(lote).await.unwrap();
    println!("lote de 5.000: {:?}", t.elapsed());
    let t = Instant::now();
    let r = n.busca_documentos("LICAO 4321".into(), vec!["notas".into()], 10).await.unwrap();
    println!("busca em 5.000: {:?}", t.elapsed());
    assert_eq!(r.len(), 1);
    let t = Instant::now();
    for i in 0..50 {
        n.grava_documento("ajustes".into(), "tela".into(), format!(r#"{{"zoom":{i}}}"#)).await.unwrap();
    }
    println!("50 gravacoes seguidas: {:?}", t.elapsed());
    let a = n.documento("ajustes".into(), "tela".into()).await.unwrap().unwrap();
    assert_eq!((a.versao, a.pendente, a.corpo.as_str()), (50, false, r#"{"zoom":49}"#));
    assert!(r[0].pendente);
    let p1 = n.documentos("notas".into(), 3000, None).await.unwrap();
    let p2 = n.documentos("notas".into(), 3000, Some(p1.last().unwrap().id.clone())).await.unwrap();
    assert_eq!((p1.len(), p2.len()), (3000, 2000));
    n.apaga_documento("notas".into(), "n4321".into()).await.unwrap();
    assert!(n.busca_documentos("licao 4321".into(), vec![], 10).await.unwrap().is_empty());
    // Um lote com um corpo ruim não grava nada.
    let ruim = vec![MudancaDocumento { colecao: "ajustes".into(), id: "x".into(), corpo: Some("{}".into()) }, MudancaDocumento { colecao: "ajustes".into(), id: "y".into(), corpo: Some("[]".into()) }];
    assert!(n.lote_documentos(ruim).await.is_err());
    assert!(n.documento("ajustes".into(), "x".into()).await.unwrap().is_none());
    assert_eq!(avisos.lock().unwrap().len(), 51);
    // Reabrir encontra tudo.
    n.fecha().await;
    drop(n);
    let n = Nucleo::abre(d.path()).await.unwrap();
    assert_eq!(n.documentos("notas".into(), 9999, None).await.unwrap().len(), 4999);
}

#[tokio::test(flavor = "multi_thread", worker_threads = 2)]
async fn mudanca_de_fora_avisa() {
    let d = tempfile::tempdir().unwrap();
    let raiz = d.path().join("r");
    std::fs::create_dir(&raiz).unwrap();
    let n = Nucleo::abre(&d.path().join("dados")).await.unwrap();
    let (tx, mut rx) = tokio::sync::mpsc::unbounded_channel();
    n.escuta(move |a| drop(tx.send(a)));
    let f = n.abre_pasta(raiz.to_string_lossy().into(), None, false).await.unwrap().id;
    assert_eq!(n.lista(f.clone(), "".into(), Ordem::default(), 0, 9, vec![]).await.unwrap().total, 0);
    std::fs::write(raiz.join("novo.txt"), "x").unwrap();
    let a = tokio::time::timeout(Duration::from_secs(5), rx.recv()).await.unwrap().unwrap();
    assert!(matches!(a, Aviso::Pasta { ref pasta, .. } if pasta.is_empty()), "{a:?}");
    assert_eq!(n.lista(f, "".into(), Ordem::default(), 0, 9, vec![]).await.unwrap().total, 1);
}

/// Fotos de verdade: aponte FOTOS para uma pasta.
#[tokio::test(flavor = "multi_thread", worker_threads = 2)]
async fn miniaturas_de_fotos_reais() {
    let Ok(pasta) = std::env::var("FOTOS") else { return };
    let d = tempfile::tempdir().unwrap();
    let n = Nucleo::abre(d.path()).await.unwrap();
    let f = n.abre_pasta(pasta, None, true).await.unwrap().id;
    let l = n.lista(f.clone(), "".into(), Ordem::default(), 0, 100, vec![TipoItem::Imagem]).await.unwrap();
    for volta in ["1a vez", "guardadas"] {
        let antes = memoria_mb();
        let t = Instant::now();
        let mut pedidos = tokio::task::JoinSet::new();
        for (i, x) in l.itens.iter().enumerate() {
            let (n, f, id) = (n.clone(), f.clone(), x.id.clone());
            pedidos.spawn(async move { n.miniatura(i as u64, f, id, 256, 0).await.unwrap().map(|m| m.bytes.len()) });
        }
        let feitas: Vec<_> = pedidos.join_all().await.into_iter().flatten().collect();
        println!("{} de {} fotos, {volta}: {:?}, {} KB, memoria +{:.1} MB", feitas.len(), l.itens.len(), t.elapsed(), feitas.iter().sum::<usize>() / 1024, memoria_mb() - antes);
    }
}
