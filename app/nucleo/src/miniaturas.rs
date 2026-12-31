//! Miniaturas: decodifica já reduzido, guarda em disco com limite e atende
//! primeiro o que a tela pediu por último. Duas threads, não mais.

use crate::api::tipos::Miniatura;
use crate::banco::agora;
use crate::erro::{Erro, Res};
use image::metadata::Orientation;
use image::{DynamicImage, ImageDecoder, ImageEncoder, ImageReader};
use rusqlite::{params, Connection, OptionalExtension};
use std::collections::{BinaryHeap, HashMap, HashSet};
use std::io::{BufReader, Cursor, Read, Seek, SeekFrom};
use std::path::{Path, PathBuf};
use std::sync::{Arc, Condvar, Mutex};
use tokio::sync::oneshot;
use tokio_util::sync::CancellationToken;

const THREADS: usize = 2;
pub const LIMITE_PADRAO: i64 = 500 << 20;

pub enum Origem {
    Arquivo(PathBuf),
    Bytes(Vec<u8>),
}

type Chave = [u8; 32];

struct Tarefa {
    ordem: (i32, u64),
    chave: Chave,
    origem: Origem,
    lado: u32,
    cancelada: CancellationToken,
    saida: oneshot::Sender<Res<Option<Miniatura>>>,
}
impl PartialEq for Tarefa {
    fn eq(&self, o: &Self) -> bool {
        self.ordem == o.ordem
    }
}
impl Eq for Tarefa {}
impl PartialOrd for Tarefa {
    fn partial_cmp(&self, o: &Self) -> Option<std::cmp::Ordering> {
        Some(self.cmp(o))
    }
}
impl Ord for Tarefa {
    fn cmp(&self, o: &Self) -> std::cmp::Ordering {
        self.ordem.cmp(&o.ordem)
    }
}

#[derive(Default)]
struct Fila {
    tarefas: BinaryHeap<Tarefa>,
    conta: u64,
    fim: bool,
}

#[derive(Default)]
struct Pedidos {
    ativos: HashMap<u64, CancellationToken>,
    /// Cancelados que chegaram antes do próprio pedido.
    cedo: HashSet<u64>,
}

pub struct Miniaturas {
    fila: Arc<(Mutex<Fila>, Condvar)>,
    guarda: Arc<Mutex<Guarda>>,
    pedidos: Mutex<Pedidos>,
}

impl Miniaturas {
    pub fn novas(arquivo: &Path, limite: i64) -> Res<Self> {
        let guarda = Arc::new(Mutex::new(Guarda::abre(arquivo, limite)?));
        let fila: Arc<(Mutex<Fila>, Condvar)> = Arc::default();
        for i in 0..THREADS {
            let (f, g) = (fila.clone(), guarda.clone());
            std::thread::Builder::new().name(format!("miniatura {i}")).spawn(move || trabalha(&f, &g))?;
        }
        Ok(Miniaturas { fila, guarda, pedidos: Mutex::default() })
    }

    /// Registra o pedido `n`, para [`cancela`](Self::cancela) valer desde já.
    pub fn registra(&self, n: u64) -> CancellationToken {
        let mut p = self.pedidos.lock().unwrap();
        let t = CancellationToken::new();
        if p.cedo.remove(&n) {
            t.cancel();
        } else {
            p.ativos.insert(n, t.clone());
        }
        t
    }

    pub fn terminou(&self, n: u64) {
        self.pedidos.lock().unwrap().ativos.remove(&n);
    }

    pub fn cancela(&self, n: u64) {
        let mut p = self.pedidos.lock().unwrap();
        match p.ativos.remove(&n) {
            Some(t) => t.cancel(),
            None => {
                if p.cedo.len() > 4096 {
                    p.cedo.clear();
                }
                p.cedo.insert(n);
            }
        }
    }

    pub fn chave(versao: &str, lado: u32) -> Chave {
        *blake3::hash(format!("{versao}|{lado}").as_bytes()).as_bytes()
    }

    pub fn guardada(&self, chave: &Chave) -> Option<Miniatura> {
        self.guarda.lock().unwrap().le(chave)
    }

    pub async fn faz(&self, chave: Chave, origem: Origem, lado: u32, prioridade: i32, cancelada: CancellationToken) -> Res<Option<Miniatura>> {
        let (saida, espera) = oneshot::channel();
        {
            let mut f = self.fila.0.lock().unwrap();
            f.conta += 1;
            let ordem = (prioridade, f.conta);
            f.tarefas.push(Tarefa { ordem, chave, origem, lado, cancelada: cancelada.clone(), saida });
        }
        self.fila.1.notify_one();
        tokio::select! {
            _ = cancelada.cancelled() => Ok(None),
            r = espera => r.unwrap_or(Ok(None)),
        }
    }

    /// Solta o arquivo do banco. Quem pedir depois disto fica sem miniatura.
    pub fn fecha(&self) {
        let mut g = self.guarda.lock().unwrap();
        g.anota_usos();
        if let Ok(c) = Connection::open_in_memory() {
            g.c = c;
        }
    }

    pub fn uso(&self) -> (i64, i64) {
        let g = self.guarda.lock().unwrap();
        (g.total, g.limite)
    }
    pub fn define_limite(&self, limite: i64) {
        let mut g = self.guarda.lock().unwrap();
        g.limite = limite.max(0);
        g.apara();
    }
}

impl Drop for Miniaturas {
    fn drop(&mut self) {
        let mut f = self.fila.0.lock().unwrap();
        f.fim = true;
        f.tarefas.clear();
        drop(f);
        self.fila.1.notify_all();
        self.guarda.lock().unwrap().anota_usos();
    }
}

fn trabalha(fila: &(Mutex<Fila>, Condvar), guarda: &Mutex<Guarda>) {
    loop {
        let t = {
            let mut f = fila.0.lock().unwrap();
            loop {
                if f.fim {
                    return;
                }
                match f.tarefas.pop() {
                    Some(t) if t.cancelada.is_cancelled() => continue,
                    Some(t) => break t,
                    None => f = fila.1.wait(f).unwrap(),
                }
            }
        };
        // Outro pedido igual pode ter acabado de fazer esta.
        let pronta = guarda.lock().unwrap().le(&t.chave);
        let r = match pronta {
            Some(m) => Ok(Some(m)),
            // Arquivo estragado pode fazer um decodificador entrar em pânico.
            None => std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| reduz(&t.origem, t.lado))).unwrap_or(Ok(None)).inspect(|m| {
                if let Some(m) = m {
                    guarda.lock().unwrap().poe(&t.chave, m);
                }
            }),
        };
        let _ = t.saida.send(r);
    }
}

/// Um banco só para elas: centenas de arquivinhos são lentos no Windows.
struct Guarda {
    c: Connection,
    total: i64,
    limite: i64,
    usos: HashSet<Chave>,
}

impl Guarda {
    fn abre(arquivo: &Path, limite: i64) -> Res<Self> {
        let tenta = || -> rusqlite::Result<Connection> {
            let c = Connection::open(arquivo)?;
            c.pragma_update(None, "journal_mode", "WAL")?;
            c.pragma_update(None, "synchronous", "OFF")?;
            c.pragma_update(None, "cache_size", -1000)?;
            c.execute_batch(
                "CREATE TABLE IF NOT EXISTS minis(n INTEGER PRIMARY KEY, chave BLOB NOT NULL UNIQUE, l INTEGER, a INTEGER, tamanho INTEGER, usado INTEGER);
                 CREATE INDEX IF NOT EXISTS minis_usado ON minis(usado);
                 CREATE TABLE IF NOT EXISTS bytes(n INTEGER PRIMARY KEY, dados BLOB NOT NULL);",
            )?;
            Ok(c)
        };
        // É só cache: se estragou, começa outro.
        let c = tenta().or_else(|_| {
            for fim in ["", "-wal", "-shm"] {
                let _ = std::fs::remove_file(format!("{}{fim}", arquivo.display()));
            }
            tenta()
        })?;
        let total = c.query_row("SELECT coalesce(sum(tamanho),0) FROM minis", [], |l| l.get(0))?;
        Ok(Guarda { c, total, limite, usos: HashSet::new() })
    }

    fn le(&mut self, chave: &Chave) -> Option<Miniatura> {
        let m = self
            .c
            .prepare_cached("SELECT dados,l,a FROM minis JOIN bytes USING(n) WHERE chave=?1")
            .ok()?
            .query_row([chave], |l| Ok(Miniatura { bytes: l.get(0)?, largura: l.get(1)?, altura: l.get(2)? }))
            .optional()
            .ok()??;
        self.usos.insert(*chave);
        if self.usos.len() > 500 {
            self.anota_usos();
        }
        Some(m)
    }

    fn anota_usos(&mut self) {
        let usos = std::mem::take(&mut self.usos);
        let _ = (|| -> rusqlite::Result<()> {
            let t = self.c.unchecked_transaction()?;
            for u in usos {
                t.prepare_cached("UPDATE minis SET usado=?2 WHERE chave=?1")?.execute(params![u, agora()])?;
            }
            t.commit()
        })();
    }

    fn poe(&mut self, chave: &Chave, m: &Miniatura) {
        let r = (|| -> rusqlite::Result<bool> {
            let t = self.c.unchecked_transaction()?;
            let n = t.prepare_cached("INSERT OR IGNORE INTO minis(chave,l,a,tamanho,usado) VALUES(?1,?2,?3,?4,?5)")?.execute(params![
                chave,
                m.largura,
                m.altura,
                m.bytes.len() as i64,
                agora()
            ])?;
            if n > 0 {
                t.prepare_cached("INSERT INTO bytes VALUES(?1,?2)")?.execute(params![t.last_insert_rowid(), m.bytes])?;
            }
            t.commit()?;
            Ok(n > 0)
        })();
        if r == Ok(true) {
            self.total += m.bytes.len() as i64;
            self.apara();
        }
    }

    /// Passou do limite: saem as menos usadas até sobrar um décimo de folga.
    fn apara(&mut self) {
        if self.total <= self.limite {
            return;
        }
        self.anota_usos();
        let alvo = self.limite / 10 * 9;
        let r = (|| -> rusqlite::Result<i64> {
            let t = self.c.unchecked_transaction()?;
            let mut total = self.total;
            {
                let mut q = t.prepare("SELECT n,tamanho FROM minis ORDER BY usado,n")?;
                let mut l = q.query([])?;
                let mut saem = vec![];
                while total > alvo {
                    let Some(x) = l.next()? else { break };
                    saem.push(x.get::<_, i64>(0)?);
                    total -= x.get::<_, i64>(1)?;
                }
                for n in saem {
                    t.prepare_cached("DELETE FROM minis WHERE n=?1")?.execute([n])?;
                    t.prepare_cached("DELETE FROM bytes WHERE n=?1")?.execute([n])?;
                }
            }
            t.commit()?;
            Ok(total)
        })();
        if let Ok(t) = r {
            self.total = t;
        }
    }
}

trait Fonte: Read + Seek {}
impl<T: Read + Seek> Fonte for T {}

/// Reduz para caber em `lado`, em pé, sem aumentar. Nulo: não é imagem que
/// sabemos ler.
pub fn reduz(origem: &Origem, lado: u32) -> Res<Option<Miniatura>> {
    let mut f: Box<dyn Fonte + '_> = match origem {
        Origem::Arquivo(p) => Box::new(std::fs::File::open(p)?),
        Origem::Bytes(b) => Box::new(Cursor::new(b)),
    };
    let mut inicio = [0u8; 3];
    let lidos = f.read(&mut inicio)?;
    f.seek(SeekFrom::Start(0))?;
    let mut f = BufReader::with_capacity(64 << 10, f);
    let mut lida = None;
    if lidos == 3 && inicio == [0xff, 0xd8, 0xff] {
        lida = jpeg(&mut f, lado);
        f.seek(SeekFrom::Start(0))?;
    }
    let Some((img, em_pe, icc)) = lida.or_else(|| outra(&mut f)) else { return Ok(None) };
    let (l, a) = cabe(img.width(), img.height(), lado);
    let mut img = if (l, a) == (img.width(), img.height()) {
        img
    } else {
        let mut menor = DynamicImage::new(l, a, img.color());
        fast_image_resize::Resizer::new().resize(&img, &mut menor, None).map_err(Erro::interno)?;
        menor
    };
    img.apply_orientation(em_pe);
    let (largura, altura) = (img.width() as i32, img.height() as i32);
    let transparente = img.color().has_alpha() && {
        let c = img.to_rgba8();
        c.pixels().any(|p| p[3] != 255)
    };
    let mut bytes = Vec::with_capacity(32 << 10);
    let feito = if transparente {
        let img = img.into_rgba8();
        let mut e = image::codecs::png::PngEncoder::new(&mut bytes);
        icc.map(|i| e.set_icc_profile(i));
        e.write_image(&img, img.width(), img.height(), image::ExtendedColorType::Rgba8)
    } else {
        let img = img.into_rgb8();
        let mut e = image::codecs::jpeg::JpegEncoder::new_with_quality(&mut bytes, 85);
        icc.map(|i| e.set_icc_profile(i));
        e.write_image(&img, img.width(), img.height(), image::ExtendedColorType::Rgb8)
    };
    feito.map_err(Erro::interno)?;
    Ok(Some(Miniatura { bytes, largura, altura }))
}

fn cabe(l: u32, a: u32, lado: u32) -> (u32, u32) {
    let maior = l.max(a).max(1);
    if maior <= lado {
        return (l, a);
    }
    let r = lado as f64 / maior as f64;
    (((l as f64 * r).round() as u32).max(1), ((a as f64 * r).round() as u32).max(1))
}

type Lida = (DynamicImage, Orientation, Option<Vec<u8>>);

/// JPEG decodificado já em 1/2, 1/4 ou 1/8: uma foto de 12 MP gasta 0,5 MB em
/// vez de 36.
fn jpeg(f: impl Read, lado: u32) -> Option<Lida> {
    let mut d = jpeg_decoder::Decoder::new(f);
    d.set_max_decoding_buffer_size(256 << 20);
    d.read_info().ok()?;
    let i = d.info()?;
    let (l, a) = cabe(i.width as u32, i.height as u32, lado);
    let (l, a) = d.scale(l as u16, a as u16).ok()?;
    let p = d.decode().ok()?;
    let img = match i.pixel_format {
        jpeg_decoder::PixelFormat::RGB24 => DynamicImage::ImageRgb8(image::RgbImage::from_raw(l as u32, a as u32, p)?),
        jpeg_decoder::PixelFormat::L8 => DynamicImage::ImageLuma8(image::GrayImage::from_raw(l as u32, a as u32, p)?),
        _ => return None,
    };
    let em_pe = d.exif_data().and_then(Orientation::from_exif_chunk).unwrap_or(Orientation::NoTransforms);
    let icc = d.icc_profile().filter(|_| i.pixel_format == jpeg_decoder::PixelFormat::RGB24);
    Some((img, em_pe, icc))
}

fn outra(f: impl std::io::BufRead + Seek) -> Option<Lida> {
    let mut r = ImageReader::new(f).with_guessed_format().ok()?;
    let mut limites = image::Limits::default();
    limites.max_alloc = Some(256 << 20);
    r.limits(limites);
    let mut d = r.into_decoder().ok()?;
    let em_pe = d.orientation().unwrap_or(Orientation::NoTransforms);
    let icc = d.icc_profile().ok().flatten();
    let img = DynamicImage::from_decoder(d).ok()?;
    // O redutor e o JPEG querem 8 bits.
    let img = match img.color().has_alpha() {
        true => DynamicImage::ImageRgba8(img.into_rgba8()),
        false => DynamicImage::ImageRgb8(img.into_rgb8()),
    };
    Some((img, em_pe, icc))
}

#[cfg(test)]
mod testes {
    use super::*;

    fn foto(l: u32, a: u32) -> Vec<u8> {
        let img = image::RgbImage::from_fn(l, a, |x, y| image::Rgb([(x * 255 / l) as u8, (y * 255 / a) as u8, 90]));
        let mut b = vec![];
        image::codecs::jpeg::JpegEncoder::new_with_quality(&mut b, 90).encode_image(&img).unwrap();
        b
    }
    /// Põe um EXIF só com a orientação logo depois do começo do JPEG.
    fn com_orientacao(j: &[u8], o: u8) -> Vec<u8> {
        let mut exif = b"Exif\0\0II*\0\x08\0\0\0\x01\0\x12\x01\x03\0\x01\0\0\0".to_vec();
        exif.extend([o, 0, 0, 0, 0, 0, 0, 0]);
        let mut r = j[..2].to_vec();
        r.extend([0xff, 0xe1]);
        r.extend(((exif.len() + 2) as u16).to_be_bytes());
        r.extend(exif);
        r.extend(&j[2..]);
        r
    }

    #[test]
    fn reduz_e_poe_em_pe() {
        let j = foto(800, 600);
        let m = reduz(&Origem::Bytes(j.clone()), 200).unwrap().unwrap();
        assert_eq!((m.largura, m.altura), (200, 150));
        let m = reduz(&Origem::Bytes(com_orientacao(&j, 6)), 200).unwrap().unwrap();
        assert_eq!((m.largura, m.altura), (150, 200));
        // Girada 90° no sentido do relógio: o canto de cima à esquerda era o de baixo à esquerda.
        let v = image::load_from_memory(&m.bytes).unwrap().into_rgb8();
        let p = v.get_pixel(4, 4);
        assert!(p[0] < 40 && p[1] > 210, "{p:?}");
        let m = reduz(&Origem::Bytes(foto(50, 40)), 200).unwrap().unwrap();
        assert_eq!((m.largura, m.altura), (50, 40));
        assert!(reduz(&Origem::Bytes(b"nao sou imagem".to_vec()), 99).unwrap().is_none());
        assert!(reduz(&Origem::Bytes(j[..300].to_vec()), 99).unwrap().is_none());
    }

    #[test]
    fn transparencia_continua() {
        let mut b = vec![];
        image::RgbaImage::from_pixel(100, 100, image::Rgba([9, 9, 9, 100])).write_to(&mut Cursor::new(&mut b), image::ImageFormat::Png).unwrap();
        let m = reduz(&Origem::Bytes(b), 50).unwrap().unwrap();
        assert_eq!(&m.bytes[1..4], b"PNG");
    }

    #[test]
    fn guarda_descarta_as_menos_usadas() {
        let d = tempfile::tempdir().unwrap();
        let arq = d.path().join("m.db");
        let mut g = Guarda::abre(&arq, 1000).unwrap();
        let m = Miniatura { bytes: vec![1; 100], largura: 1, altura: 1 };
        for i in 0..10u8 {
            g.poe(&[i; 32], &m);
        }
        std::thread::sleep(std::time::Duration::from_millis(3));
        assert!(g.le(&[0; 32]).is_some());
        g.poe(&[10; 32], &m);
        assert_eq!(g.total, 900);
        assert!(g.le(&[0; 32]).is_some() && g.le(&[1; 32]).is_none() && g.le(&[2; 32]).is_none() && g.le(&[3; 32]).is_some());
        drop(g);
        assert_eq!(Guarda::abre(&arq, 1000).unwrap().total, 900);
    }

    #[tokio::test]
    async fn cancelar_tira_da_fila() {
        let d = tempfile::tempdir().unwrap();
        let m = Arc::new(Miniaturas::novas(&d.path().join("m.db"), LIMITE_PADRAO).unwrap());
        let j = foto(3000, 2000);
        let comeco = std::time::Instant::now();
        let todas: Vec<_> = (0..200u64)
            .map(|n| {
                let (m, j) = (m.clone(), j.clone());
                let t = m.registra(n);
                tokio::spawn(async move { m.faz([n as u8; 32], Origem::Bytes(j), 256, 0, t).await.unwrap().is_some() })
            })
            .collect();
        for n in 0..196 {
            m.cancela(n);
        }
        m.cancela(999);
        assert!(m.registra(999).is_cancelled());
        let mut feitas = 0;
        for t in todas {
            feitas += t.await.unwrap() as i32;
        }
        println!("200 pedidos, 196 cancelados: {feitas} feitas em {:?}", comeco.elapsed());
        assert!((4..=8).contains(&feitas));
    }
}
