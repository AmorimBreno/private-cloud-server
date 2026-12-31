//! Nomes de arquivo: ordem natural, comparação sem acento, validade e tipo.

use crate::api::tipos::TipoItem;
use crate::erro::{erro, CodigoErro, Res};
use unicode_normalization::{char::is_combining_mark, UnicodeNormalization};

/// Minúsculas e sem acento.
pub fn plano(s: &str) -> String {
    if s.is_ascii() {
        return s.to_ascii_lowercase();
    }
    s.nfd().filter(|c| !is_combining_mark(*c)).flat_map(char::to_lowercase).collect()
}

/// Bytes que, comparados em ordem, dão "Foto 2" < "Foto 10" e "Água" entre os A.
/// O nome original no fim desempata sempre do mesmo jeito.
pub fn chave(nome: &str) -> Vec<u8> {
    let p = plano(nome);
    let b = p.as_bytes();
    let mut k = Vec::with_capacity(b.len() + nome.len() + 4);
    let mut i = 0;
    while i < b.len() {
        if b[i].is_ascii_digit() {
            let ini = i;
            while i < b.len() && b[i].is_ascii_digit() {
                i += 1;
            }
            let num = &b[ini..i];
            let num = &num[num.iter().take_while(|c| **c == b'0').count()..];
            k.push(b'0');
            k.push(num.len().min(255) as u8 + 1);
            k.extend_from_slice(num);
        } else {
            k.push(b[i]);
            i += 1;
        }
    }
    k.push(0);
    k.extend_from_slice(nome.as_bytes());
    k
}

/// As regras do Windows valem em todo lugar, porque o arquivo pode acabar nele.
pub fn valida(nome: &str) -> Res<String> {
    let n = nome.trim();
    let proibido = |c: char| matches!(c, '<' | '>' | ':' | '"' | '/' | '\\' | '|' | '?' | '*') || c.is_control();
    let base = n.split('.').next().unwrap_or("").trim_end().to_ascii_uppercase();
    let reservado = matches!(base.as_str(), "CON" | "PRN" | "AUX" | "NUL")
        || (base.len() == 4 && (base.starts_with("COM") || base.starts_with("LPT")) && base.as_bytes()[3].is_ascii_digit());
    if n.is_empty() || n.contains(proibido) || n.ends_with('.') || reservado || n.len() > 240 {
        return erro(CodigoErro::NomeInvalido, "Este nome não pode ser usado.");
    }
    Ok(n.nfc().collect())
}

/// Um nome que dá para gravar no disco, venha de onde vier.
pub fn para_disco(nome: &str) -> String {
    let limpo: String = nome.chars().map(|c| if valida(&format!("a{c}a")).is_ok() { c } else { '_' }).collect();
    let mut limpo = limpo.trim().trim_end_matches('.').to_string();
    while limpo.len() > 200 {
        limpo.remove(limpo.char_indices().nth(limpo.chars().count() / 2).map_or(0, |c| c.0));
    }
    valida(&limpo).unwrap_or_else(|_| format!("_{limpo}"))
}

/// "Nome (2).ext", "Nome (3).ext"... até um que esteja livre.
pub fn livre(nome: &str, pasta: bool, mut ocupado: impl FnMut(&str) -> bool) -> String {
    if !ocupado(nome) {
        return nome.to_string();
    }
    let (base, ext) = separa(nome, pasta);
    (2..).map(|k| format!("{base} ({k}){ext}")).find(|n| !ocupado(n)).unwrap()
}

/// Nome e extensão com o ponto.
pub fn separa(nome: &str, pasta: bool) -> (&str, &str) {
    match nome.rfind('.') {
        Some(i) if i > 0 && !pasta => nome.split_at(i),
        _ => (nome, ""),
    }
}

pub fn tipo(nome: &str) -> TipoItem {
    use TipoItem::*;
    let ext = separa(nome, false).1.trim_start_matches('.').to_ascii_lowercase();
    match ext.as_str() {
        "jpg" | "jpeg" | "png" | "webp" | "gif" | "bmp" | "tif" | "tiff" | "heic" | "heif" | "avif" | "svg" | "ico" | "dng" => Imagem,
        "mp4" | "mov" | "mkv" | "avi" | "webm" | "m4v" | "3gp" | "wmv" | "mpg" | "mpeg" => Video,
        "mp3" | "wav" | "flac" | "ogg" | "m4a" | "aac" | "opus" | "wma" => Audio,
        "pdf" => Pdf,
        "txt" | "md" | "doc" | "docx" | "odt" | "rtf" | "gdoc" | "epub" | "json" | "xml" | "html" | "css" | "js" | "ts" | "rs" | "py" | "dart" | "log" => Texto,
        "xls" | "xlsx" | "ods" | "csv" | "gsheet" => Planilha,
        "ppt" | "pptx" | "odp" | "gslides" => Apresentacao,
        "zip" | "rar" | "7z" | "tar" | "gz" | "xz" | "bz2" => Compactado,
        _ => Outro,
    }
}

/// O núcleo sabe fazer miniatura deste nome.
pub fn tem_miniatura(nome: &str) -> bool {
    let ext = separa(nome, false).1.trim_start_matches('.').to_ascii_lowercase();
    matches!(ext.as_str(), "jpg" | "jpeg" | "png" | "webp" | "gif" | "bmp" | "tif" | "tiff")
}

#[cfg(test)]
mod testes {
    use super::*;

    #[test]
    fn ordem_natural() {
        let mut v = vec!["foto 10.jpg", "Foto 2.jpg", "zebra", "Água", "abelha", "foto 2.jpg", "Árvore 03", "arvore 1", "10", "9", "Foto 002b"];
        v.sort_by_key(|n| chave(n));
        assert_eq!(v, ["9", "10", "abelha", "Água", "arvore 1", "Árvore 03", "Foto 2.jpg", "foto 2.jpg", "Foto 002b", "foto 10.jpg", "zebra"]);
    }

    #[test]
    fn nomes_validos() {
        assert_eq!(valida("  Relatório final.pdf ").unwrap(), "Relatório final.pdf");
        for ruim in ["", " ", "..", ".", "a/b", "a\\b", "c:", "nul", "NUL.txt", "com1", "fim.", "a\nb", "oi?"] {
            assert!(valida(ruim).is_err(), "{ruim:?}");
        }
        assert_eq!(para_disco("a/b:c?.txt"), "a_b_c_.txt");
        assert_eq!(para_disco("aux"), "_aux");
        assert!(valida(&para_disco(&"ã".repeat(300))).is_ok());
    }

    #[test]
    fn nome_livre() {
        let usados = ["a.txt", "a (2).txt", "p"];
        assert_eq!(livre("a.txt", false, |n| usados.contains(&n)), "a (3).txt");
        assert_eq!(livre("p", true, |n| usados.contains(&n)), "p (2)");
        assert_eq!(livre("b", false, |n| usados.contains(&n)), "b");
    }
}
