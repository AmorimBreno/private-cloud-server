//! Uma pasta do disco como fonte de arquivos. O id de um item é o caminho dele
//! dentro da raiz, com barras `/`; nada fora da raiz é alcançável.

use crate::api::tipos::*;
use crate::banco::agora;
use crate::erro::{erro, Res};
use crate::nomes;
use std::collections::HashMap;
use std::fs::{self, Metadata};
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};

const FOTOS_GUARDADAS: usize = 8;
const VALE_POR: Duration = Duration::from_secs(20);
/// Quanto uma página pode gastar contando o que há dentro das pastas dela.
const TEMPO_DE_CONTAR: Duration = Duration::from_millis(120);

struct Cru {
    nome: String,
    chave: Vec<u8>,
    tipo: TipoItem,
    tamanho: i64,
    mudado_em: i64,
    na_nuvem: bool,
}

struct Foto {
    itens: Vec<Cru>,
    ordens: Mutex<HashMap<Ordem, Arc<Vec<u32>>>>,
    em: Instant,
    mudado_em: Option<std::time::SystemTime>,
}

#[derive(Clone)]
struct Dentro {
    mudado_em: i64,
    itens: i32,
    previas: Vec<String>,
}

pub struct PastaLocal {
    pub fonte: Fonte,
    raiz: PathBuf,
    raiz_real: Option<PathBuf>,
    fotos: Mutex<Vec<(String, Arc<Foto>)>>,
    dentro: Mutex<HashMap<String, Dentro>>,
    busca: AtomicU64,
}

fn milis(m: &Metadata) -> i64 {
    m.modified().ok().and_then(|t| t.duration_since(std::time::UNIX_EPOCH).ok()).map_or(0, |d| d.as_millis() as i64)
}

/// O arquivo só existe na nuvem de outro programa (OneDrive, Google Drive):
/// ler qualquer byte dele o baixaria. Os atributos vêm da listagem, sem abrir.
pub fn so_na_nuvem(m: &Metadata) -> bool {
    #[cfg(windows)]
    {
        atributos_de_nuvem(std::os::windows::fs::MetadataExt::file_attributes(m))
    }
    #[cfg(not(windows))]
    {
        let _ = m;
        false
    }
}

#[cfg_attr(not(windows), allow(dead_code))]
fn atributos_de_nuvem(a: u32) -> bool {
    const OFFLINE: u32 = 0x1000;
    const BUSCA_AO_ABRIR: u32 = 0x40000;
    const BUSCA_AO_LER: u32 = 0x400000;
    a & (OFFLINE | BUSCA_AO_ABRIR | BUSCA_AO_LER) != 0
}

fn escondido(nome: &str, m: &Metadata) -> bool {
    #[cfg(windows)]
    if std::os::windows::fs::MetadataExt::file_attributes(m) & 0x2 != 0 {
        return true;
    }
    let _ = m;
    nome.starts_with('.') || nome.eq_ignore_ascii_case("desktop.ini") || nome.eq_ignore_ascii_case("thumbs.db")
}

fn fora<T>() -> Res<T> {
    erro(CodigoErro::ForaDaRaiz, "Este caminho sai da pasta escolhida.")
}

fn junta_id(pasta: &str, nome: &str) -> String {
    if pasta.is_empty() { nome.to_string() } else { format!("{pasta}/{nome}") }
}

fn separa_id(id: &str) -> (&str, &str) {
    id.rsplit_once('/').unwrap_or(("", id))
}

impl PastaLocal {
    pub fn nova(fonte: Fonte) -> Self {
        let raiz = PathBuf::from(fonte.caminho.clone().unwrap_or_default());
        PastaLocal { raiz_real: fs::canonicalize(&raiz).ok(), raiz, fonte, fotos: Mutex::default(), dentro: Mutex::default(), busca: AtomicU64::new(0) }
    }

    pub fn raiz(&self) -> &Path {
        &self.raiz
    }

    /// Caminho no disco. Recusa `..`, caminho absoluto e link que aponte para
    /// fora. `segue` diz se o próprio item, sendo link, também é conferido.
    pub fn caminho(&self, id: &str, segue: bool) -> Res<PathBuf> {
        let mut p = self.raiz.clone();
        if id.is_empty() {
            return Ok(p);
        }
        let mut link = false;
        let partes: Vec<_> = id.split('/').collect();
        for (i, parte) in partes.iter().enumerate() {
            if parte.is_empty() || matches!(*parte, "." | "..") || parte.contains('\0') || (cfg!(windows) && parte.contains(['\\', ':'])) {
                return fora();
            }
            p.push(parte);
            if segue || i + 1 < partes.len() {
                link |= fs::symlink_metadata(&p).is_ok_and(|m| m.file_type().is_symlink());
            }
        }
        if link {
            let alvo = if segue { fs::canonicalize(&p)? } else { fs::canonicalize(p.parent().unwrap_or(&p))? };
            if !self.raiz_real.as_ref().is_some_and(|r| alvo.starts_with(r)) {
                return fora();
            }
        }
        Ok(p)
    }

    fn escrita(&self) -> Res<()> {
        if self.fonte.so_leitura {
            return erro(CodigoErro::SoLeitura, "Esta pasta está aberta só para leitura.");
        }
        Ok(())
    }

    fn foto(&self, pasta: &str, nova: bool) -> Res<Arc<Foto>> {
        let caminho = self.caminho(pasta, true)?;
        let mudado_em = fs::metadata(&caminho)?.modified().ok();
        if !nova {
            let mut g = self.fotos.lock().unwrap();
            if let Some(i) = g.iter().position(|(p, f)| p == pasta && f.mudado_em == mudado_em && f.em.elapsed() < VALE_POR) {
                let f = g.remove(i);
                let r = f.1.clone();
                g.push(f);
                return Ok(r);
            }
        }
        let mut itens = vec![];
        for e in fs::read_dir(&caminho)? {
            let Ok(e) = e else { continue };
            // Nome que não é texto não tem id estável: fica de fora.
            let Ok(nome) = e.file_name().into_string() else { continue };
            // No Windows isto já veio com a listagem; não abre o arquivo.
            let Ok(m) = e.metadata() else { continue };
            if escondido(&nome, &m) {
                continue;
            }
            let tipo = if m.is_dir() {
                TipoItem::Pasta
            } else if m.file_type().is_symlink() {
                // Link aparece pelo que aponta, desde que aponte para dentro.
                match self.caminho(&junta_id(pasta, &nome), true).ok().and_then(|p| fs::metadata(p).ok()) {
                    Some(a) if a.is_dir() => TipoItem::Pasta,
                    Some(_) => nomes::tipo(&nome),
                    None => TipoItem::Outro,
                }
            } else {
                nomes::tipo(&nome)
            };
            itens.push(Cru {
                chave: nomes::chave(&nome),
                tamanho: if tipo == TipoItem::Pasta { 0 } else { m.len() as i64 },
                mudado_em: milis(&m),
                na_nuvem: tipo != TipoItem::Pasta && so_na_nuvem(&m),
                tipo,
                nome,
            });
        }
        let f = Arc::new(Foto { itens, ordens: Mutex::default(), em: Instant::now(), mudado_em });
        let mut g = self.fotos.lock().unwrap();
        g.retain(|(p, _)| p != pasta);
        g.push((pasta.to_string(), f.clone()));
        if g.len() > FOTOS_GUARDADAS {
            g.remove(0);
        }
        Ok(f)
    }

    pub fn esquece(&self, pasta: &str) {
        self.fotos.lock().unwrap().retain(|(p, _)| p != pasta);
        self.dentro.lock().unwrap().remove(pasta);
    }

    fn item_de(&self, pasta: &str, c: &Cru) -> ItemArquivo {
        ItemArquivo {
            fonte: self.fonte.id.clone(),
            id: junta_id(pasta, &c.nome),
            pai: pasta.to_string(),
            nome: c.nome.clone(),
            tipo: c.tipo,
            tamanho: c.tamanho,
            mudado_em: c.mudado_em,
            estado: if c.na_nuvem { EstadoLocal::SoNaNuvem } else { EstadoLocal::Local },
            itens: None,
            mime: None,
            hash: None,
            largura: None,
            altura: None,
            pendente: false,
            previas: vec![],
            estilo: None,
        }
    }

    fn espia(&self, i: &mut ItemArquivo, conta: bool) -> bool {
        if i.tipo != TipoItem::Pasta {
            return true;
        }
        let guardado = self.dentro.lock().unwrap().get(&i.id).filter(|d| d.mudado_em == i.mudado_em).cloned();
        let d = match guardado {
            Some(d) => d,
            None if !conta => return false,
            None => {
                let (mut itens, mut previas) = (0, vec![]);
                if let Ok(d) = self.caminho(&i.id, true).and_then(|p| Ok(fs::read_dir(p)?)) {
                    for e in d.flatten() {
                        let nome = e.file_name().to_string_lossy().into_owned();
                        let Ok(m) = e.metadata() else { continue };
                        if escondido(&nome, &m) {
                            continue;
                        }
                        itens += 1;
                        if previas.len() < 3 && m.is_file() && !so_na_nuvem(&m) && nomes::tem_miniatura(&nome) {
                            previas.push(junta_id(&i.id, &nome));
                        }
                    }
                }
                let d = Dentro { mudado_em: i.mudado_em, itens, previas };
                let mut g = self.dentro.lock().unwrap();
                if g.len() > 5000 {
                    g.clear();
                }
                g.insert(i.id.clone(), d.clone());
                d
            }
        };
        i.itens = Some(d.itens);
        i.previas = d.previas;
        true
    }

    /// O segundo valor traz as pastas que faltou contar por falta de tempo.
    pub fn lista(&self, pasta: &str, ordem: Ordem, inicio: i32, limite: i32, tipos: &[TipoItem]) -> Res<(PaginaArquivos, Vec<ItemArquivo>)> {
        let f = self.foto(pasta, false)?;
        let guardada = f.ordens.lock().unwrap().get(&ordem).cloned();
        let indice = guardada.unwrap_or_else(|| {
            let mut v: Vec<u32> = (0..f.itens.len() as u32).collect();
            v.sort_unstable_by(|a, b| {
                let (a, b) = (&f.itens[*a as usize], &f.itens[*b as usize]);
                let grupo = if ordem.pastas_primeiro { (b.tipo == TipoItem::Pasta).cmp(&(a.tipo == TipoItem::Pasta)) } else { std::cmp::Ordering::Equal };
                grupo.then_with(|| {
                    let o = match ordem.por {
                        CampoOrdem::Nome => std::cmp::Ordering::Equal,
                        CampoOrdem::Data => a.mudado_em.cmp(&b.mudado_em),
                        CampoOrdem::Tamanho => a.tamanho.cmp(&b.tamanho),
                        CampoOrdem::Tipo => a.tipo.cmp(&b.tipo),
                    }
                    .then_with(|| a.chave.cmp(&b.chave));
                    if ordem.crescente { o } else { o.reverse() }
                })
            });
            let v = Arc::new(v);
            f.ordens.lock().unwrap().insert(ordem, v.clone());
            v
        });
        let pega = |i: &u32| &f.itens[*i as usize];
        let (ini, lim) = (inicio.max(0) as usize, limite.max(0) as usize);
        let (crus, total): (Vec<&Cru>, usize) = if tipos.is_empty() {
            (indice.iter().skip(ini).take(lim).map(pega).collect(), indice.len())
        } else {
            let v: Vec<_> = indice.iter().map(pega).filter(|c| tipos.contains(&c.tipo)).collect();
            (v.iter().skip(ini).take(lim).copied().collect(), v.len())
        };
        let comeco = Instant::now();
        let mut faltam = vec![];
        let itens = crus
            .into_iter()
            .map(|c| {
                let mut i = self.item_de(pasta, c);
                if !self.espia(&mut i, comeco.elapsed() < TEMPO_DE_CONTAR) {
                    faltam.push(i.clone());
                }
                i
            })
            .collect();
        Ok((PaginaArquivos { itens, inicio, total: total as i32 }, faltam))
    }

    pub fn conta(&self, faltam: &mut [ItemArquivo]) {
        for i in faltam {
            self.espia(i, true);
        }
    }

    pub fn item(&self, id: &str) -> Res<ItemArquivo> {
        let p = self.caminho(id, true)?;
        let m = fs::metadata(&p)?;
        let (pai, nome) = separa_id(id);
        let nome = if id.is_empty() { self.fonte.nome.clone() } else { nome.to_string() };
        let tipo = if m.is_dir() { TipoItem::Pasta } else { nomes::tipo(&nome) };
        let cru = Cru {
            chave: vec![],
            tamanho: if m.is_dir() { 0 } else { m.len() as i64 },
            mudado_em: milis(&m),
            na_nuvem: m.is_file() && so_na_nuvem(&m),
            tipo,
            nome,
        };
        let mut i = self.item_de(pai, &cru);
        i.id = id.to_string();
        self.espia(&mut i, true);
        Ok(i)
    }

    pub fn trilha(&self, id: &str) -> Res<Vec<ItemArquivo>> {
        id.match_indices('/').map(|(i, _)| &id[..i]).chain((!id.is_empty()).then_some(id)).map(|x| self.item(x)).collect()
    }

    /// Uma busca nova nesta pasta encerra a anterior.
    pub fn procura(&self, texto: &str, em: &str, limite: i32) -> Res<Vec<ItemArquivo>> {
        let vez = self.busca.fetch_add(1, Ordering::Relaxed) + 1;
        let palavras = nomes::plano(texto);
        let palavras: Vec<_> = palavras.split_whitespace().collect();
        let comeco = Instant::now();
        let mut achados: Vec<(Vec<u8>, ItemArquivo)> = vec![];
        let mut pastas = std::collections::VecDeque::from([em.to_string()]);
        if palavras.is_empty() {
            return Ok(vec![]);
        }
        while let Some(pasta) = pastas.pop_front() {
            if self.busca.load(Ordering::Relaxed) != vez {
                return Err(Erro::cancelado());
            }
            if achados.len() >= limite.max(0) as usize || comeco.elapsed() > Duration::from_secs(15) {
                break;
            }
            let Ok(d) = self.caminho(&pasta, true).and_then(|p| Ok(fs::read_dir(p)?)) else { continue };
            for e in d.flatten() {
                let Ok(nome) = e.file_name().into_string() else { continue };
                let Ok(m) = e.metadata() else { continue };
                if escondido(&nome, &m) {
                    continue;
                }
                let p = nomes::plano(&nome);
                if m.is_dir() {
                    pastas.push_back(junta_id(&pasta, &nome));
                }
                if palavras.iter().all(|x| p.contains(x)) {
                    let c = Cru {
                        chave: vec![],
                        tipo: if m.is_dir() { TipoItem::Pasta } else { nomes::tipo(&nome) },
                        tamanho: if m.is_dir() { 0 } else { m.len() as i64 },
                        mudado_em: milis(&m),
                        na_nuvem: m.is_file() && so_na_nuvem(&m),
                        nome,
                    };
                    achados.push((nomes::chave(&c.nome), self.item_de(&pasta, &c)));
                }
            }
        }
        achados.sort_by(|a, b| (b.1.tipo == TipoItem::Pasta).cmp(&(a.1.tipo == TipoItem::Pasta)).then_with(|| a.0.cmp(&b.0)));
        achados.truncate(limite.max(0) as usize);
        Ok(achados.into_iter().map(|a| a.1).collect())
    }

    pub fn espaco(&self) -> Res<Espaco> {
        let (total, livre) = (fs4::total_space(&self.raiz)? as i64, fs4::available_space(&self.raiz)? as i64);
        Ok(Espaco { usado: (total - livre).max(0), livre, total, resumo: None })
    }

    fn ocupado(p: &Path) -> bool {
        fs::symlink_metadata(p).is_ok()
    }

    pub fn cria_pasta(&self, pai: &str, nome: &str) -> Res<ItemArquivo> {
        self.escrita()?;
        let nome = nomes::valida(nome)?;
        let id = junta_id(pai, &nome);
        let p = self.caminho(pai, true)?.join(&nome);
        fs::create_dir(&p).map_err(|e| match e.kind() {
            std::io::ErrorKind::AlreadyExists => ja_existe(&nome),
            _ => e.into(),
        })?;
        self.esquece(pai);
        self.item(&id)
    }

    pub fn renomeia(&self, id: &str, nome: &str) -> Res<ItemArquivo> {
        self.escrita()?;
        let nome = nomes::valida(nome)?;
        let (pai, velho) = separa_id(id);
        if id.is_empty() {
            return fora();
        }
        let de = self.caminho(id, false)?;
        let para = de.with_file_name(&nome);
        fs::symlink_metadata(&de)?;
        // Trocar só maiúsculas encontra o próprio arquivo no Windows: não é conflito.
        if nome != velho && Self::ocupado(&para) && nome.to_lowercase() != velho.to_lowercase() {
            return Err(ja_existe(&nome));
        }
        if nome != velho && nome.to_lowercase() == velho.to_lowercase() && !mesmo_arquivo(&de, &para) && Self::ocupado(&para) {
            return Err(ja_existe(&nome));
        }
        fs::rename(&de, &para)?;
        self.esquece(pai);
        self.esquece(id);
        self.item(&junta_id(pai, &nome))
    }

    fn cada(&self, ids: &[String], mut f: impl FnMut(&str) -> Res<ItemArquivo>) -> Res<ResultadoItens> {
        self.escrita()?;
        let mut r = ResultadoItens::default();
        for id in ids {
            match if id.is_empty() { fora() } else { f(id) } {
                Ok(i) => r.itens.push(i),
                Err(e) => r.falhas.push(Falha { id: id.clone(), erro: e }),
            }
        }
        Ok(r)
    }

    pub fn copia_ou_move(&self, ids: &[String], para: &str, move_: bool) -> Res<ResultadoItens> {
        let destino = self.caminho(para, true)?;
        if !fs::metadata(&destino)?.is_dir() {
            return Err(Erro::nao_encontrado());
        }
        let r = self.cada(ids, |id| {
            let (pai, nome) = separa_id(id);
            if para == id || para.starts_with(&format!("{id}/")) {
                return erro(CodigoErro::Recusado, "Uma pasta não pode ir para dentro dela mesma.");
            }
            let de = self.caminho(id, !move_)?;
            let m = fs::symlink_metadata(&de)?;
            if move_ {
                if pai == para {
                    return self.item(id);
                }
                let alvo = destino.join(nome);
                if Self::ocupado(&alvo) {
                    return Err(ja_existe(nome));
                }
                match fs::rename(&de, &alvo) {
                    Err(e) if e.kind() == std::io::ErrorKind::CrossesDevices => {
                        copia_inteira(&de, &alvo)?;
                        if m.is_dir() { fs::remove_dir_all(&de)? } else { fs::remove_file(&de)? }
                    }
                    x => x?,
                }
                self.esquece(pai);
                self.item(&junta_id(para, nome))
            } else {
                let livre = nomes::livre(nome, m.is_dir(), |n| Self::ocupado(&destino.join(n)));
                copia_inteira(&de, &destino.join(&livre))?;
                self.item(&junta_id(para, &livre))
            }
        });
        self.esquece(para);
        r
    }

    pub fn para_lixeira(&self, ids: &[String]) -> Res<ResultadoItens> {
        self.cada(ids, |id| {
            let p = self.caminho(id, false)?;
            let item = self.item(id)?;
            lixeira(&p)?;
            self.esquece(separa_id(id).0);
            self.esquece(id);
            Ok(item)
        })
    }

    /// Caminho para outro programa abrir. `baixa` é o pedido expresso da pessoa.
    pub fn abre(&self, id: &str, baixa: bool) -> Res<PathBuf> {
        let p = self.caminho(id, true)?;
        if so_na_nuvem(&fs::metadata(&p)?) && !baixa {
            return Err(Erro::so_na_nuvem());
        }
        Ok(p)
    }

    /// Bytes para miniatura: nunca de quem está só na nuvem.
    pub fn para_miniatura(&self, id: &str) -> Res<(PathBuf, String)> {
        let p = self.abre(id, false)?;
        let m = fs::metadata(&p)?;
        Ok((p, format!("{}|{id}|{}|{}", self.fonte.id, milis(&m), m.len())))
    }
}

pub fn ja_existe(nome: &str) -> Erro {
    Erro::novo(CodigoErro::JaExiste, format!("Já existe um item chamado \"{nome}\" aqui."))
}

fn mesmo_arquivo(a: &Path, b: &Path) -> bool {
    matches!((fs::canonicalize(a), fs::canonicalize(b)), (Ok(x), Ok(y)) if x == y)
}

#[cfg(not(target_os = "android"))]
fn lixeira(p: &Path) -> Res<()> {
    trash::delete(p).map_err(|e| Erro::novo(CodigoErro::Interno, format!("Não deu para mandar para a lixeira ({e}).")))
}
#[cfg(target_os = "android")]
fn lixeira(_: &Path) -> Res<()> {
    erro(CodigoErro::NaoSuportado, "Este aparelho não tem lixeira para arquivos locais.")
}

/// Copia para um nome provisório e só então dá o nome certo: uma queda no meio
/// não deixa um arquivo pela metade com cara de inteiro.
fn copia_inteira(de: &Path, para: &Path) -> Res<()> {
    fn confere(p: &Path) -> Res<()> {
        let m = fs::symlink_metadata(p)?;
        if so_na_nuvem(&m) && m.is_file() {
            return Err(Erro::novo(CodigoErro::SoNaNuvem, "Há arquivos que só estão na nuvem. Baixe antes de copiar."));
        }
        if m.is_dir() {
            for e in fs::read_dir(p)? {
                confere(&e?.path())?;
            }
        }
        Ok(())
    }
    fn copia(de: &Path, para: &Path) -> Res<()> {
        let m = fs::symlink_metadata(de)?;
        if m.is_dir() {
            fs::create_dir(para)?;
            for e in fs::read_dir(de)? {
                let e = e?;
                copia(&e.path(), &para.join(e.file_name()))?;
            }
        } else if m.is_file() {
            fs::copy(de, para)?;
            if let Ok(t) = m.modified() {
                let _ = fs::File::options().write(true).open(para).and_then(|f| f.set_modified(t));
            }
        }
        Ok(())
    }
    confere(de)?;
    let provisorio = para.with_file_name(format!(".copiando-{}", agora()));
    let r = copia(de, &provisorio).and_then(|_| Ok(fs::rename(&provisorio, para)?));
    if r.is_err() {
        let _ = if provisorio.is_dir() { fs::remove_dir_all(&provisorio) } else { fs::remove_file(&provisorio) };
    }
    r
}

#[cfg(test)]
mod testes {
    use super::*;

    fn pasta(so_leitura: bool) -> (tempfile::TempDir, PastaLocal) {
        let d = tempfile::tempdir().unwrap();
        fs::create_dir(d.path().join("raiz")).unwrap();
        let f = Fonte { id: "l".into(), tipo: TipoFonte::PastaLocal, nome: "R".into(), so_leitura, caminho: Some(d.path().join("raiz").to_string_lossy().into()) };
        (d, PastaLocal::nova(f))
    }
    fn cod<T: std::fmt::Debug>(r: Res<T>) -> CodigoErro {
        r.unwrap_err().codigo
    }

    #[test]
    fn nao_escapa_da_raiz() {
        let (d, p) = pasta(false);
        fs::write(d.path().join("segredo.txt"), "x").unwrap();
        fs::create_dir(d.path().join("raiz/a")).unwrap();
        for ruim in ["..", "../segredo.txt", "a/../../segredo.txt", "/etc/passwd", "a//b", ".", "a/."] {
            assert_eq!(cod(p.abre(ruim, true)), CodigoErro::ForaDaRaiz, "{ruim}");
            assert_eq!(cod(p.lista(ruim, Ordem::default(), 0, 10, &[])), CodigoErro::ForaDaRaiz, "{ruim}");
        }
        assert_eq!(cod(p.cria_pasta("", "../b")), CodigoErro::NomeInvalido);
        assert_eq!(cod(p.renomeia("a", "../b")), CodigoErro::NomeInvalido);
        #[cfg(unix)]
        {
            std::os::unix::fs::symlink(d.path(), d.path().join("raiz/fuga")).unwrap();
            std::os::unix::fs::symlink(d.path().join("raiz/a"), d.path().join("raiz/dentro")).unwrap();
            fs::write(d.path().join("raiz/a/ok.txt"), "x").unwrap();
            assert_eq!(cod(p.abre("fuga/segredo.txt", true)), CodigoErro::ForaDaRaiz);
            assert_eq!(cod(p.lista("fuga", Ordem::default(), 0, 10, &[])), CodigoErro::ForaDaRaiz);
            assert!(p.abre("dentro/ok.txt", false).is_ok());
            let r = p.copia_ou_move(&["fuga".into()], "a", false).unwrap();
            assert_eq!(r.falhas[0].erro.codigo, CodigoErro::ForaDaRaiz);
        }
    }

    #[test]
    fn mexe_nos_arquivos() {
        let (d, p) = pasta(false);
        let r = d.path().join("raiz");
        fs::write(r.join("Foto 10.jpg"), "10").unwrap();
        fs::write(r.join("foto 2.jpg"), "2").unwrap();
        fs::write(r.join(".oculto"), "").unwrap();
        p.cria_pasta("", "Álbum").unwrap();
        assert_eq!(cod(p.cria_pasta("", "Álbum")), CodigoErro::JaExiste);
        let nomes = |o: Ordem| p.lista("", o, 0, 99, &[]).unwrap().0.itens.iter().map(|i| i.nome.clone()).collect::<Vec<_>>();
        assert_eq!(nomes(Ordem::default()), ["Álbum", "foto 2.jpg", "Foto 10.jpg"]);
        assert_eq!(nomes(Ordem { crescente: false, ..Default::default() }), ["Álbum", "Foto 10.jpg", "foto 2.jpg"]);
        assert_eq!(cod(p.renomeia("foto 2.jpg", "Foto 10.jpg")), CodigoErro::JaExiste);
        assert_eq!(fs::read(r.join("Foto 10.jpg")).unwrap(), b"10");
        assert_eq!(p.renomeia("foto 2.jpg", "Foto 2.jpg").unwrap().nome, "Foto 2.jpg");
        let c = p.copia_ou_move(&["Foto 2.jpg".into()], "", false).unwrap();
        assert_eq!(c.itens[0].nome, "Foto 2 (2).jpg");
        let m = p.copia_ou_move(&["Foto 2.jpg".into(), "Álbum".into(), "nada".into()], "Álbum", true).unwrap();
        assert_eq!((m.itens.len(), m.falhas.len()), (1, 2));
        let i = p.item("Álbum").unwrap();
        assert_eq!((i.itens, i.previas), (Some(1), vec!["Álbum/Foto 2.jpg".to_string()]));
        assert_eq!(p.trilha("Álbum/Foto 2.jpg").unwrap().len(), 2);
        assert_eq!(p.procura("ALBUM", "", 9).unwrap().len(), 1);
        assert_eq!(p.procura("foto 2", "", 9).unwrap().len(), 2);
        let c = p.copia_ou_move(&["Álbum".into()], "", false).unwrap();
        assert!(r.join("Álbum (2)/Foto 2.jpg").exists() && c.falhas.is_empty());
    }

    #[test]
    fn so_leitura_nao_muda_nada() {
        let (d, p) = pasta(true);
        fs::write(d.path().join("raiz/a"), "x").unwrap();
        assert_eq!(cod(p.cria_pasta("", "b")), CodigoErro::SoLeitura);
        assert_eq!(cod(p.renomeia("a", "b")), CodigoErro::SoLeitura);
        assert_eq!(cod(p.para_lixeira(&["a".into()])), CodigoErro::SoLeitura);
        assert_eq!(cod(p.copia_ou_move(&["a".into()], "", false)), CodigoErro::SoLeitura);
    }

    #[test]
    fn atributos_do_windows() {
        assert!(atributos_de_nuvem(0x400020) && atributos_de_nuvem(0x1000) && atributos_de_nuvem(0x40000));
        assert!(!atributos_de_nuvem(0x20) && !atributos_de_nuvem(0x80000));
    }
}
