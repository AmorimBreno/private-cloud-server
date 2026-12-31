//! SQLite: uma thread escreve, até três conexões leem ao mesmo tempo (WAL).

use crate::erro::{Erro, Res};
use rusqlite::{Connection, OpenFlags, Transaction, TransactionBehavior};
use std::path::{Path, PathBuf};
use std::sync::{mpsc, Arc, Mutex};
use std::time::Duration;
use tokio::sync::{oneshot, Semaphore};

type Trabalho = Box<dyn FnOnce(&mut Connection) + Send>;
const LEITORES: usize = 3;

pub struct Banco {
    fila: Mutex<Option<mpsc::Sender<Trabalho>>>,
    leitores: Arc<Mutex<Vec<Connection>>>,
    vagas: Arc<Semaphore>,
    caminho: PathBuf,
    thread: Mutex<Option<std::thread::JoinHandle<()>>>,
}

const TABELAS: &str = "
CREATE TABLE IF NOT EXISTS meta(chave TEXT PRIMARY KEY, valor TEXT NOT NULL) WITHOUT ROWID;

CREATE TABLE IF NOT EXISTS docs(
  n INTEGER PRIMARY KEY,
  colecao TEXT NOT NULL, id TEXT NOT NULL,
  corpo TEXT NOT NULL, versao INTEGER NOT NULL DEFAULT 1, mudado_em INTEGER NOT NULL,
  apagado INTEGER NOT NULL DEFAULT 0,
  entidade TEXT, remoto_id TEXT,
  remoto TEXT, remoto_versao INTEGER, remoto_apagado INTEGER NOT NULL DEFAULT 0,
  conflito_de TEXT,
  UNIQUE(colecao, id));
CREATE INDEX IF NOT EXISTS docs_ordem ON docs(colecao, apagado, mudado_em DESC, n DESC);
CREATE INDEX IF NOT EXISTS docs_remoto ON docs(entidade, remoto_id) WHERE remoto_id IS NOT NULL;
CREATE VIRTUAL TABLE IF NOT EXISTS docs_busca USING fts5(
  titulo, texto, content='', contentless_delete=1, tokenize='unicode61 remove_diacritics 2', prefix='2 3');

CREATE TABLE IF NOT EXISTS nos(
  id TEXT PRIMARY KEY, pai TEXT NOT NULL DEFAULT '', pasta INTEGER NOT NULL,
  nome TEXT NOT NULL, plano TEXT NOT NULL, chave BLOB NOT NULL, tipo INTEGER NOT NULL,
  mime TEXT, tamanho INTEGER NOT NULL DEFAULT 0, mudado_em INTEGER NOT NULL,
  hash TEXT, largura INTEGER, altura INTEGER, com_previa INTEGER NOT NULL DEFAULT 0,
  estilo TEXT, apagado INTEGER NOT NULL DEFAULT 0, anexo INTEGER NOT NULL DEFAULT 0,
  conteudo_meu INTEGER NOT NULL DEFAULT 0,
  copia_de TEXT,
  remoto TEXT, remoto_versao INTEGER, remoto_apagado INTEGER NOT NULL DEFAULT 0) WITHOUT ROWID;
CREATE INDEX IF NOT EXISTS nos_nome ON nos(pai, apagado, anexo, pasta DESC, chave);
CREATE INDEX IF NOT EXISTS nos_data ON nos(pai, apagado, anexo, pasta DESC, mudado_em, chave);

CREATE TABLE IF NOT EXISTS fila(
  seq INTEGER PRIMARY KEY AUTOINCREMENT, op_id TEXT NOT NULL UNIQUE,
  tipo TEXT NOT NULL, entidade TEXT NOT NULL, entidade_id TEXT NOT NULL,
  corpo TEXT, base INTEGER, estado TEXT NOT NULL DEFAULT 'espera',
  tentativas INTEGER NOT NULL DEFAULT 0, erro TEXT, descricao TEXT NOT NULL DEFAULT '',
  criado_em INTEGER NOT NULL);
CREATE INDEX IF NOT EXISTS fila_alvo ON fila(entidade, entidade_id);

CREATE TABLE IF NOT EXISTS transferencias(
  id TEXT PRIMARY KEY, sentido TEXT NOT NULL, no TEXT NOT NULL, nome TEXT NOT NULL,
  caminho TEXT NOT NULL, original_mudado INTEGER,
  tamanho INTEGER NOT NULL, feito INTEGER NOT NULL DEFAULT 0, hash TEXT, url TEXT,
  base_hash TEXT, destino TEXT, estado TEXT NOT NULL DEFAULT 'fila',
  tentativas INTEGER NOT NULL DEFAULT 0, erro TEXT, criado_em INTEGER NOT NULL) WITHOUT ROWID;
CREATE INDEX IF NOT EXISTS transferencias_no ON transferencias(no);

CREATE TABLE IF NOT EXISTS cache(
  no TEXT PRIMARY KEY, caminho TEXT NOT NULL, tamanho INTEGER NOT NULL, hash TEXT,
  peso REAL NOT NULL, fixado INTEGER NOT NULL DEFAULT 0, mudado INTEGER) WITHOUT ROWID;
CREATE INDEX IF NOT EXISTS cache_peso ON cache(fixado, peso);
CREATE TABLE IF NOT EXISTS fixados(no TEXT PRIMARY KEY) WITHOUT ROWID;

CREATE TABLE IF NOT EXISTS conflitos(
  id TEXT PRIMARY KEY, colecao TEXT NOT NULL, alvo TEXT NOT NULL, nome TEXT NOT NULL,
  minha TEXT NOT NULL, deles TEXT NOT NULL, ficou TEXT NOT NULL, copia TEXT, em INTEGER NOT NULL) WITHOUT ROWID;

CREATE TABLE IF NOT EXISTS fontes(
  id TEXT PRIMARY KEY, nome TEXT NOT NULL, caminho TEXT NOT NULL, so_leitura INTEGER NOT NULL,
  criado_em INTEGER NOT NULL) WITHOUT ROWID;
PRAGMA user_version=1;
";

fn ajusta(c: &Connection) -> rusqlite::Result<()> {
    c.busy_timeout(Duration::from_secs(5))?;
    c.pragma_update(None, "journal_mode", "WAL")?;
    c.pragma_update(None, "synchronous", "FULL")?;
    c.pragma_update(None, "cache_size", -2000)?;
    c.pragma_update(None, "temp_store", "MEMORY")?;
    c.set_prepared_statement_cache_capacity(64);
    Ok(())
}

impl Banco {
    pub fn abre(caminho: &Path) -> Res<Self> {
        let mut c = Connection::open(caminho)?;
        ajusta(&c)?;
        c.execute_batch(TABELAS)?;
        let (tx, rx) = mpsc::channel::<Trabalho>();
        let thread = std::thread::Builder::new().name("banco".into()).spawn(move || {
            while let Ok(f) = rx.recv() {
                // Um pânico em uma escrita desfaz só ela; as próximas continuam.
                let _ = std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| f(&mut c)));
            }
            let _ = c.execute_batch("PRAGMA optimize; PRAGMA wal_checkpoint(TRUNCATE);");
        })?;
        Ok(Banco {
            fila: Mutex::new(Some(tx)),
            leitores: Arc::default(),
            vagas: Arc::new(Semaphore::new(LEITORES)),
            caminho: caminho.to_path_buf(),
            thread: Mutex::new(Some(thread)),
        })
    }

    /// Tudo dentro de uma transação: se `f` falhar, nada fica gravado.
    pub async fn escreve<T: Send + 'static>(&self, f: impl FnOnce(&Transaction) -> Res<T> + Send + 'static) -> Res<T> {
        let (pronto, espera) = oneshot::channel();
        let trabalho: Trabalho = Box::new(move |c| {
            let r = c
                .transaction_with_behavior(TransactionBehavior::Immediate)
                .map_err(Erro::from)
                .and_then(|t| {
                    let v = f(&t)?;
                    t.commit()?;
                    Ok(v)
                });
            let _ = pronto.send(r);
        });
        let foi = self.fila.lock().unwrap().as_ref().is_some_and(|t| t.send(trabalho).is_ok());
        if !foi {
            return Err(Erro::interno("banco fechado"));
        }
        espera.await.map_err(|_| Erro::interno("escrita interrompida"))?
    }

    pub async fn le<T: Send + 'static>(&self, f: impl FnOnce(&Connection) -> Res<T> + Send + 'static) -> Res<T> {
        let vaga = self.vagas.clone().acquire_owned().await.map_err(Erro::interno)?;
        let (leitores, caminho) = (self.leitores.clone(), self.caminho.clone());
        tokio::task::spawn_blocking(move || {
            let _vaga = vaga;
            let guardada = leitores.lock().unwrap().pop();
            let c = match guardada {
                Some(c) => c,
                None => {
                    let c = Connection::open_with_flags(&caminho, OpenFlags::SQLITE_OPEN_READ_ONLY | OpenFlags::SQLITE_OPEN_NO_MUTEX)?;
                    c.busy_timeout(Duration::from_secs(5))?;
                    c.pragma_update(None, "cache_size", -2000)?;
                    c.pragma_update(None, "mmap_size", 64 << 20)?;
                    c.set_prepared_statement_cache_capacity(64);
                    c
                }
            };
            let r = f(&c);
            leitores.lock().unwrap().push(c);
            r
        })
        .await?
    }

    /// Espera o que já foi pedido terminar e solta os arquivos.
    pub fn fecha(&self) {
        self.vagas.close();
        self.leitores.lock().unwrap().clear();
        drop(self.fila.lock().unwrap().take());
        if let Some(t) = self.thread.lock().unwrap().take() {
            let _ = t.join();
        }
    }
}

impl Drop for Banco {
    fn drop(&mut self) {
        self.fecha();
    }
}

pub fn agora() -> i64 {
    std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map_or(0, |d| d.as_millis() as i64)
}

pub fn meta(c: &Connection, chave: &str) -> Res<Option<String>> {
    use rusqlite::OptionalExtension;
    Ok(c.prepare_cached("SELECT valor FROM meta WHERE chave=?1")?.query_row([chave], |l| l.get(0)).optional()?)
}

pub fn grava_meta(c: &Connection, chave: &str, valor: Option<&str>) -> Res<()> {
    match valor {
        Some(v) => c.prepare_cached("INSERT OR REPLACE INTO meta VALUES(?1,?2)")?.execute([chave, v])?,
        None => c.prepare_cached("DELETE FROM meta WHERE chave=?1")?.execute([chave])?,
    };
    Ok(())
}
