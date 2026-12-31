//! A árvore de arquivos do servidor, guardada aqui para funcionar sem rede.
//! Cada mudança mexe na árvore e na fila na mesma transação.

use crate::api::tipos::*;
use crate::banco::agora;
use crate::erro::{erro, Erro, Res};
use crate::local::ja_existe;
use crate::traducao::Campos;
use crate::{fila, nomes};
use rusqlite::{params, Connection, OptionalExtension, Row};
use serde_json::Value;
use uuid::Uuid;

pub const FONTE: &str = "servidor";
pub const NO: &str = "node";

const COLUNAS: &str = "n.id,n.pai,n.nome,n.tipo,n.tamanho,n.mudado_em,n.mime,n.hash,n.largura,n.altura,n.estilo,n.conteudo_meu,
  CASE WHEN n.pasta=1 THEN EXISTS(SELECT 1 FROM fixados WHERE no=n.id) ELSE c.fixado END, EXISTS(SELECT 1 FROM fila f WHERE f.entidade='node' AND f.entidade_id=n.id)";
const DE: &str = "FROM nos n LEFT JOIN cache c ON c.no=n.id";
const TIPOS: [TipoItem; 10] = [
    TipoItem::Pasta,
    TipoItem::Imagem,
    TipoItem::Video,
    TipoItem::Audio,
    TipoItem::Pdf,
    TipoItem::Texto,
    TipoItem::Planilha,
    TipoItem::Apresentacao,
    TipoItem::Compactado,
    TipoItem::Outro,
];

pub fn numero_do_tipo(t: TipoItem) -> i64 {
    TIPOS.iter().position(|x| *x == t).unwrap() as i64
}

pub fn tipo_do_numero(n: i64) -> TipoItem {
    TIPOS[(n as usize).min(9)]
}

fn linha(l: &Row) -> rusqlite::Result<ItemArquivo> {
    let tipo = tipo_do_numero(l.get(3)?);
    Ok(ItemArquivo {
        fonte: FONTE.into(),
        id: l.get(0)?,
        pai: l.get(1)?,
        nome: l.get(2)?,
        tipo,
        tamanho: l.get(4)?,
        mudado_em: l.get(5)?,
        mime: l.get(6)?,
        hash: l.get(7)?,
        largura: l.get(8)?,
        altura: l.get(9)?,
        estilo: l.get(10)?,
        estado: match (tipo, l.get::<_, bool>(11)?, l.get::<_, Option<bool>>(12)?) {
            (TipoItem::Pasta, _, Some(true)) => EstadoLocal::Fixado,
            (TipoItem::Pasta, ..) => EstadoLocal::Local,
            (_, true, _) => EstadoLocal::EsperandoEnvio,
            (_, _, Some(true)) => EstadoLocal::Fixado,
            (_, _, Some(false)) => EstadoLocal::NoCache,
            _ => EstadoLocal::SoNaNuvem,
        },
        pendente: l.get(13)?,
        itens: None,
        previas: vec![],
    })
}

fn completa(c: &Connection, i: &mut ItemArquivo) -> Res<()> {
    if i.tipo == TipoItem::Pasta {
        i.itens = Some(c.prepare_cached("SELECT count(*) FROM nos WHERE pai=?1 AND apagado=0 AND anexo=0")?.query_row([&i.id], |l| l.get(0))?);
        let mut q = c.prepare_cached("SELECT id FROM nos WHERE pai=?1 AND apagado=0 AND anexo=0 AND pasta=0 AND com_previa=1 ORDER BY mudado_em DESC LIMIT 3")?;
        i.previas = q.query_map([&i.id], |l| l.get(0))?.collect::<Result<_, _>>()?;
    }
    Ok(())
}

pub fn item(c: &Connection, id: &str) -> Res<ItemArquivo> {
    let q = format!("SELECT {COLUNAS} {DE} WHERE n.id=?1 AND n.apagado=0");
    let mut i = c.prepare_cached(&q)?.query_row([id], linha)?;
    completa(c, &mut i)?;
    Ok(i)
}

/// O que a pessoa escolheu deixar sempre aqui. Nas pastas, o tamanho é o de tudo dentro.
pub fn fixados(c: &Connection) -> Res<Vec<ItemArquivo>> {
    let q = format!("SELECT {COLUNAS} {DE} WHERE n.id IN (SELECT no FROM fixados) AND n.apagado=0 ORDER BY n.pasta DESC,n.chave");
    let mut v = c.prepare_cached(&q)?.query_map([], linha)?.collect::<Result<Vec<_>, _>>()?;
    for i in &mut v {
        // Vale a escolha, mesmo que o arquivo ainda esteja descendo.
        i.estado = EstadoLocal::Fixado;
        completa(c, i)?;
        if i.tipo == TipoItem::Pasta {
            i.tamanho = c
                .prepare_cached(
                    "WITH RECURSIVE d(id) AS (SELECT ?1 UNION SELECT n.id FROM nos n JOIN d ON n.pai=d.id WHERE n.apagado=0 AND n.anexo=0 AND n.pasta=1)
                     SELECT coalesce(sum(n.tamanho),0) FROM nos n JOIN d ON n.pai=d.id WHERE n.apagado=0 AND n.anexo=0 AND n.pasta=0",
                )?
                .query_row([&i.id], |l| l.get(0))?;
        }
    }
    Ok(v)
}

pub fn lista(c: &Connection, pasta: &str, o: Ordem, inicio: i32, limite: i32, tipos: &[TipoItem]) -> Res<PaginaArquivos> {
    if !pasta.is_empty() {
        item(c, pasta)?;
    }
    let sobe = if o.crescente { "" } else { " DESC" };
    let mut ordem = vec![];
    if o.pastas_primeiro {
        ordem.push("n.pasta DESC".to_string());
    }
    match o.por {
        CampoOrdem::Nome => {}
        CampoOrdem::Data => ordem.push(format!("n.mudado_em{sobe}")),
        CampoOrdem::Tamanho => ordem.push(format!("n.tamanho{sobe}")),
        CampoOrdem::Tipo => ordem.push(format!("n.tipo{sobe}")),
    }
    ordem.push(format!("n.chave{sobe}"));
    let filtro = if tipos.is_empty() {
        String::new()
    } else {
        format!("AND n.tipo IN ({})", tipos.iter().map(|t| numero_do_tipo(*t).to_string()).collect::<Vec<_>>().join(","))
    };
    let onde = format!("WHERE n.pai=?1 AND n.apagado=0 AND n.anexo=0 {filtro}");
    let total = c.prepare_cached(&format!("SELECT count(*) FROM nos n {onde}"))?.query_row([pasta], |l| l.get(0))?;
    let q = format!("SELECT {COLUNAS} {DE} {onde} ORDER BY {} LIMIT ?2 OFFSET ?3", ordem.join(","));
    let mut q = c.prepare_cached(&q)?;
    let mut itens = q.query_map(params![pasta, limite.max(0), inicio.max(0)], linha)?.collect::<Result<Vec<_>, _>>()?;
    for i in &mut itens {
        completa(c, i)?;
    }
    Ok(PaginaArquivos { itens, inicio, total })
}

pub fn trilha(c: &Connection, id: &str) -> Res<Vec<ItemArquivo>> {
    let mut r = vec![];
    let mut x = id.to_string();
    while !x.is_empty() && r.len() < 64 {
        let i = item(c, &x)?;
        x = i.pai.clone();
        r.insert(0, i);
    }
    Ok(r)
}

pub fn busca(c: &Connection, texto: &str, em: &str, limite: i32) -> Res<Vec<ItemArquivo>> {
    let p = nomes::plano(texto);
    let palavras: Vec<_> = p.split_whitespace().map(|x| format!("%{}%", x.replace('\\', "\\\\").replace('%', "\\%").replace('_', "\\_"))).collect();
    if palavras.is_empty() {
        return Ok(vec![]);
    }
    let filtro: String = (0..palavras.len()).map(|i| format!(" AND n.plano LIKE ?{} ESCAPE '\\'", i + 2)).collect();
    let dentro = if em.is_empty() {
        "AND ?1=''"
    } else {
        "AND n.id IN (WITH RECURSIVE s(id) AS (SELECT id FROM nos WHERE pai=?1 UNION SELECT x.id FROM nos x JOIN s ON x.pai=s.id) SELECT id FROM s)"
    };
    let q = format!("SELECT {COLUNAS} {DE} WHERE n.apagado=0 AND n.anexo=0 {filtro} {dentro} ORDER BY n.pasta DESC,n.chave LIMIT {}", limite.max(0));
    let mut q = c.prepare(&q)?;
    let v = q.query_map(rusqlite::params_from_iter(std::iter::once(em.to_string()).chain(palavras)), linha)?;
    Ok(v.collect::<Result<_, _>>()?)
}

pub fn usado(c: &Connection) -> Res<i64> {
    Ok(c.query_row("SELECT coalesce(sum(tamanho),0) FROM nos WHERE apagado=0", [], |l| l.get(0))?)
}

pub fn resumo(c: &Connection) -> Res<Resumo> {
    let mut r = Resumo::default();
    (r.arquivos, r.bytes_arquivos) = c.query_row("SELECT count(*),coalesce(sum(tamanho),0) FROM nos WHERE apagado=0 AND pasta=0 AND anexo=0", [], |l| Ok((l.get(0)?, l.get(1)?)))?;
    r.notas = c.query_row("SELECT count(*) FROM docs WHERE colecao='notas' AND apagado=0", [], |l| l.get(0))?;
    let mut q = c.prepare_cached("SELECT json_extract(corpo,'$.tipo'),count(*) FROM docs WHERE colecao='obras' AND apagado=0 GROUP BY 1")?;
    let mut l = q.query([])?;
    while let Some(l) = l.next()? {
        let (tipo, n): (Option<String>, i64) = (l.get(0)?, l.get(1)?);
        match tipo.as_deref() {
            // O app não mostra jogos.
            Some("jogo") => continue,
            Some("manga") => r.mangas = n,
            Some("anime") => r.animes = n,
            Some("filme") => r.filmes = n,
            Some("serie") => r.series = n,
            _ => {}
        }
        r.obras += n;
    }
    Ok(r)
}

pub fn ocupado(c: &Connection, pai: &str, nome: &str, menos: &str) -> Res<bool> {
    let n = nome.to_lowercase();
    let mut q = c.prepare_cached("SELECT nome FROM nos WHERE pai=?1 AND apagado=0 AND anexo=0 AND plano=?2 AND id<>?3")?;
    let v = q.query_map(params![pai, nomes::plano(nome), menos], |l| l.get::<_, String>(0))?.collect::<Result<Vec<_>, _>>()?;
    Ok(v.iter().any(|x| x.to_lowercase() == n))
}

pub fn nome_livre(c: &Connection, pai: &str, nome: &str, pasta: bool) -> Res<String> {
    let mut falhou = None;
    let n = nomes::livre(nome, pasta, |x| {
        ocupado(c, pai, x, "").unwrap_or_else(|e| {
            falhou = Some(e);
            false
        })
    });
    falhou.map_or(Ok(n), Err)
}

fn pasta_existe(c: &Connection, id: &str) -> Res<()> {
    if !id.is_empty() && item(c, id)?.tipo != TipoItem::Pasta {
        return Err(Erro::nao_encontrado());
    }
    Ok(())
}

pub fn insere(c: &Connection, id: &str, pai: &str, nome: &str, pasta: bool, tamanho: i64, copia_de: Option<&str>) -> Res<()> {
    let tipo = if pasta { TipoItem::Pasta } else { nomes::tipo(nome) };
    c.prepare_cached("INSERT INTO nos(id,pai,pasta,nome,plano,chave,tipo,tamanho,mudado_em,copia_de) VALUES(?1,?2,?3,?4,?5,?6,?7,?8,?9,?10)")?.execute(
        params![id, pai, pasta, nome, nomes::plano(nome), nomes::chave(nome), numero_do_tipo(tipo), tamanho, agora(), copia_de],
    )?;
    Ok(())
}

pub fn cria_pasta(c: &Connection, pai: &str, nome: &str, estilo: Option<&str>) -> Res<ItemArquivo> {
    let nome = nomes::valida(nome)?;
    pasta_existe(c, pai)?;
    if ocupado(c, pai, &nome, "")? {
        return Err(ja_existe(&nome));
    }
    let id = Uuid::now_v7().to_string();
    insere(c, &id, pai, &nome, true, 0, None)?;
    c.execute("UPDATE nos SET estilo=?2 WHERE id=?1", params![id, estilo])?;
    fila::poe(c, fila::GRAVAR, NO, &id, &format!("Criar pasta {nome}"), false)?;
    item(c, &id)
}

pub fn renomeia(c: &Connection, id: &str, nome: &str) -> Res<ItemArquivo> {
    let nome = nomes::valida(nome)?;
    let i = item(c, id)?;
    if ocupado(c, &i.pai, &nome, id)? {
        return Err(ja_existe(&nome));
    }
    poe_nome(c, id, &nome, i.tipo == TipoItem::Pasta)?;
    fila::poe(c, fila::GRAVAR, NO, id, &format!("Renomear para {nome}"), false)?;
    item(c, id)
}

pub fn poe_nome(c: &Connection, id: &str, nome: &str, pasta: bool) -> Res<()> {
    let tipo = if pasta { TipoItem::Pasta } else { nomes::tipo(nome) };
    c.prepare_cached("UPDATE nos SET nome=?2,plano=?3,chave=?4,tipo=?5 WHERE id=?1")?
        .execute(params![id, nome, nomes::plano(nome), nomes::chave(nome), numero_do_tipo(tipo)])?;
    Ok(())
}

pub fn muda_estilo(c: &Connection, id: &str, estilo: &str) -> Res<ItemArquivo> {
    if !serde_json::from_str::<Value>(estilo)?.is_object() {
        return erro(CodigoErro::Recusado, "O estilo precisa ser um objeto.");
    }
    let i = item(c, id)?;
    c.execute("UPDATE nos SET estilo=?2 WHERE id=?1", [id, estilo])?;
    fila::poe(c, fila::GRAVAR, NO, id, &format!("Mudar aparência de {}", i.nome), false)?;
    item(c, id)
}

/// `f` roda para cada id; o que falhar volta na lista de falhas sem parar os outros.
fn cada(c: &Connection, ids: &[String], mut f: impl FnMut(&str) -> Res<ItemArquivo>) -> Res<ResultadoItens> {
    let mut r = ResultadoItens::default();
    for id in ids {
        c.execute_batch("SAVEPOINT cada")?;
        match f(id) {
            Ok(i) => {
                c.execute_batch("RELEASE cada")?;
                r.itens.push(i);
            }
            Err(e) => {
                c.execute_batch("ROLLBACK TO cada; RELEASE cada")?;
                r.falhas.push(Falha { id: id.clone(), erro: e });
            }
        }
    }
    Ok(r)
}

/// O segundo valor são as pastas de onde os itens saíram.
pub fn move_(c: &Connection, ids: &[String], para: &str) -> Res<(ResultadoItens, Vec<String>)> {
    pasta_existe(c, para)?;
    let caminho: Vec<_> = trilha(c, para)?.into_iter().map(|i| i.id).collect();
    let mut origens = vec![];
    let r = cada(c, ids, |id| {
        let i = item(c, id)?;
        if i.pai == para {
            return Ok(i);
        }
        if caminho.iter().any(|x| x == id) {
            return erro(CodigoErro::Recusado, "Uma pasta não pode ir para dentro dela mesma.");
        }
        if ocupado(c, para, &i.nome, id)? {
            return Err(ja_existe(&i.nome));
        }
        c.prepare_cached("UPDATE nos SET pai=?2 WHERE id=?1")?.execute([id, para])?;
        // Vai para o fim da fila: o destino pode ter sido criado depois.
        fila::poe(c, fila::GRAVAR, NO, id, &format!("Mover {}", i.nome), true)?;
        origens.push(i.pai);
        item(c, id)
    })?;
    Ok((r, origens))
}

pub fn copia(c: &Connection, ids: &[String], para: &str) -> Res<ResultadoItens> {
    pasta_existe(c, para)?;
    cada(c, ids, |id| {
        let i = item(c, id)?;
        if trilha(c, para)?.iter().any(|x| x.id == id) {
            return erro(CodigoErro::Recusado, "Uma pasta não pode ser copiada para dentro dela mesma.");
        }
        let nome = nome_livre(c, para, &i.nome, i.tipo == TipoItem::Pasta)?;
        let novo = Uuid::now_v7().to_string();
        insere(c, &novo, para, &nome, i.tipo == TipoItem::Pasta, i.tamanho, Some(id))?;
        c.execute(
            "UPDATE nos SET (estilo,mime,hash,largura,altura)=(SELECT estilo,mime,hash,largura,altura FROM nos WHERE id=?2) WHERE id=?1",
            [&novo, id],
        )?;
        fila::poe(c, fila::COPIAR, NO, &novo, &format!("Copiar {}", i.nome), false)?;
        item(c, &novo)
    })
}

pub fn dentro(c: &Connection, id: &str) -> Res<Vec<String>> {
    let mut q = c.prepare_cached("WITH RECURSIVE s(id) AS (SELECT ?1 UNION SELECT x.id FROM nos x JOIN s ON x.pai=s.id) SELECT id FROM s")?;
    let v = q.query_map([id], |l| l.get(0))?;
    Ok(v.collect::<Result<_, _>>()?)
}

/// O segundo valor são os itens tirados junto, para parar envios e soltar o cache.
pub fn para_lixeira(c: &Connection, ids: &[String]) -> Res<(ResultadoItens, Vec<String>)> {
    let mut todos = vec![];
    let r = cada(c, ids, |id| {
        let i = item(c, id)?;
        for d in dentro(c, id)? {
            let no_ar = fila::esquece(c, NO, &d)?
                || c.prepare_cached("SELECT EXISTS(SELECT 1 FROM transferencias WHERE no=?1 AND sentido='envio' AND url IS NOT NULL)")?.query_row([&d], |l| l.get(0))?;
            let (pai, remoto): (String, Option<String>) =
                c.prepare_cached("SELECT pai,remoto FROM nos WHERE id=?1")?.query_row([&d], |l| Ok((l.get(0)?, l.get(1)?)))?;
            // O servidor apaga em cascata só quem ele também vê aqui dentro.
            let la: Option<String> = remoto.as_ref().and_then(|r| serde_json::from_str::<Value>(r).ok()?["parent_id"].as_str().map(str::to_string));
            let pai_subiu: bool = c.prepare_cached("SELECT EXISTS(SELECT 1 FROM nos WHERE id=?1 AND remoto IS NOT NULL)")?.query_row([&pai], |l| l.get(0))?;
            let em_cascata = d != id && la.as_deref() == Some(&pai) && pai_subiu;
            if remoto.is_none() && !no_ar {
                c.prepare_cached("DELETE FROM nos WHERE id=?1")?.execute([&d])?;
            } else {
                c.prepare_cached("UPDATE nos SET apagado=1 WHERE id=?1")?.execute([&d])?;
                if !em_cascata {
                    fila::poe(c, fila::APAGAR, NO, &d, &format!("Mandar {} para a lixeira", i.nome), true)?;
                }
            }
            todos.push(d);
        }
        Ok(i)
    })?;
    Ok((r, todos))
}

/// Os campos deste nó como o servidor os escreve.
pub fn para_remoto(c: &Connection, id: &str) -> Res<Option<Campos>> {
    let r = c
        .prepare_cached("SELECT nome,pai,pasta,estilo FROM nos WHERE id=?1 AND apagado=0")?
        .query_row([id], |l| Ok((l.get::<_, String>(0)?, l.get::<_, String>(1)?, l.get::<_, bool>(2)?, l.get::<_, Option<String>>(3)?)))
        .optional()?;
    Ok(r.map(|(nome, pai, pasta, estilo)| {
        let mut m = Campos::new();
        m.insert("name".into(), nome.into());
        m.insert("parent_id".into(), if pai.is_empty() { Value::Null } else { pai.into() });
        m.insert("kind".into(), if pasta { "folder" } else { "file" }.into());
        if let Some(e) = estilo.and_then(|e| serde_json::from_str(&e).ok()) {
            m.insert("folder_style".into(), e);
        }
        m
    }))
}

/// O servidor deu outro id a este nó (cópia feita por ele).
pub fn troca_id(c: &Connection, velho: &str, novo: &str) -> Res<()> {
    if velho == novo {
        return Ok(());
    }
    c.execute("DELETE FROM nos WHERE id=?1", [novo])?;
    for q in [
        "UPDATE nos SET id=?2 WHERE id=?1",
        "UPDATE nos SET pai=?2 WHERE pai=?1",
        "UPDATE nos SET copia_de=?2 WHERE copia_de=?1",
        "UPDATE fila SET entidade_id=?2 WHERE entidade='node' AND entidade_id=?1",
        "UPDATE OR REPLACE cache SET no=?2 WHERE no=?1",
        "UPDATE OR REPLACE fixados SET no=?2 WHERE no=?1",
        "UPDATE transferencias SET no=?2 WHERE no=?1",
    ] {
        c.execute(q, [velho, novo])?;
    }
    Ok(())
}
