//! Guarda a chave de renovação da conta. No Windows, cifrada para o usuário do
//! sistema (DPAPI); nos outros, em arquivo que só o app lê.

use crate::erro::Res;
use std::path::{Path, PathBuf};

pub struct Cofre(PathBuf);

impl Cofre {
    pub fn novo(pasta: &Path) -> Self {
        Cofre(pasta.join("conta.bin"))
    }

    pub fn le(&self) -> Option<String> {
        String::from_utf8(abre(&std::fs::read(&self.0).ok()?)?).ok()
    }

    /// Troca o arquivo de uma vez: uma queda no meio não deixa a conta pela metade.
    pub fn grava(&self, segredo: &str) -> Res<()> {
        let novo = self.0.with_extension("novo");
        let bytes = fecha(segredo.as_bytes()).ok_or_else(|| crate::erro::Erro::interno("cofre"))?;
        let mut o = std::fs::OpenOptions::new();
        o.write(true).create(true).truncate(true);
        #[cfg(unix)]
        std::os::unix::fs::OpenOptionsExt::mode(&mut o, 0o600);
        let mut f = o.open(&novo)?;
        std::io::Write::write_all(&mut f, &bytes)?;
        f.sync_all()?;
        drop(f);
        Ok(std::fs::rename(&novo, &self.0)?)
    }

    pub fn apaga(&self) {
        let _ = std::fs::remove_file(&self.0);
    }
}

#[cfg(not(windows))]
fn fecha(b: &[u8]) -> Option<Vec<u8>> {
    Some(b.to_vec())
}
#[cfg(not(windows))]
fn abre(b: &[u8]) -> Option<Vec<u8>> {
    Some(b.to_vec())
}

#[cfg(windows)]
fn dpapi(b: &[u8], fechar: bool) -> Option<Vec<u8>> {
    use windows_sys::Win32::Foundation::LocalFree;
    use windows_sys::Win32::Security::Cryptography::{CryptProtectData, CryptUnprotectData, CRYPTPROTECT_UI_FORBIDDEN, CRYPT_INTEGER_BLOB};
    let entra = CRYPT_INTEGER_BLOB { cbData: b.len() as u32, pbData: b.as_ptr() as *mut u8 };
    let mut sai = CRYPT_INTEGER_BLOB { cbData: 0, pbData: std::ptr::null_mut() };
    let nulo = std::ptr::null_mut;
    // SAFETY: `entra` aponta para `b`, vivo durante a chamada; `sai` é alocada
    // pelo sistema, copiada e devolvida com LocalFree.
    unsafe {
        let ok = if fechar {
            CryptProtectData(&entra, std::ptr::null(), std::ptr::null(), nulo() as _, std::ptr::null(), CRYPTPROTECT_UI_FORBIDDEN, &mut sai)
        } else {
            CryptUnprotectData(&entra, nulo() as _, std::ptr::null(), nulo() as _, std::ptr::null(), CRYPTPROTECT_UI_FORBIDDEN, &mut sai)
        };
        if ok == 0 {
            return None;
        }
        let v = std::slice::from_raw_parts(sai.pbData, sai.cbData as usize).to_vec();
        LocalFree(sai.pbData as _);
        Some(v)
    }
}
#[cfg(windows)]
fn fecha(b: &[u8]) -> Option<Vec<u8>> {
    dpapi(b, true)
}
#[cfg(windows)]
fn abre(b: &[u8]) -> Option<Vec<u8>> {
    dpapi(b, false)
}
