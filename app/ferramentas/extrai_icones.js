#!/usr/bin/env node
// Extrai os ícones de interface do design e gera app/lib/comum/icones_dados.dart.
//
// Uso: node app/ferramentas/extrai_icones.js <pasta-do-design> [--json saida.json] [--dart saida.dart]
//
// Fontes (todas lidas do design, nada copiado à mão):
//   base-pc.html   tabelas TR e CH (ENT.ico), svgs soltos em JS, svgs da casca (antes do <script>)
//   src/cal/**     CAL.TIPOS (campo d), tabela IC e Object.assign(IC, ...) de 7-campos.js, ka.D de 3-agenda.js,
//                  e as constantes avulsas listadas em AVULSOS
//
// Cada ícone sai com nome em português, viewBox e formas já resolvidas (caminho, preenchimento, traço,
// espessura própria quando há, cor fixa quando o design fixa, opacidade, pontas). Rect, circle, ellipse,
// line, polyline e polygon viram caminho. Ícones repetidos (mesma geometria e cores) entram uma vez só.
'use strict';

const fs = require('fs');
const path = require('path');

// ---------- leitura de literais JS ----------

// Devolve o trecho do literal ({ ... }) que começa em src[i], respeitando strings e comentários.
function literal(src, i) {
  const abre = src[i];
  const fecha = abre === '{' ? '}' : ']';
  let fundo = 0;
  for (let j = i; j < src.length; j++) {
    const c = src[j];
    if (c === '/' && src[j + 1] === '/') { j = src.indexOf('\n', j); if (j < 0) break; continue; }
    if (c === '/' && src[j + 1] === '*') { j = src.indexOf('*/', j) + 1; continue; }
    if (c === "'" || c === '"' || c === '`') {
      for (j++; j < src.length && src[j] !== c; j++) if (src[j] === '\\') j++;
      continue;
    }
    if (c === abre) fundo++;
    if (c === fecha && --fundo === 0) return src.slice(i, j + 1);
  }
  throw new Error('literal sem fim');
}

// Acha "marcador" no texto e devolve o literal que vem depois do '=' ou da chamada.
function objetoApos(src, marcador) {
  const k = src.indexOf(marcador);
  if (k < 0) throw new Error('não achei: ' + marcador);
  return literal(src, src.indexOf('{', k));
}

function avalia(lit, ctx) {
  const nomes = Object.keys(ctx);
  return new Function(...nomes, 'return (' + lit + ');')(...nomes.map((n) => ctx[n]));
}

// ---------- SVG mínimo ----------

const FORMAS = ['path', 'rect', 'circle', 'ellipse', 'line', 'polyline', 'polygon'];

function atributos(txt) {
  const r = {};
  const re = /([\w:-]+)\s*=\s*(?:"([^"]*)"|'([^']*)')/g;
  let m;
  while ((m = re.exec(txt))) r[m[1]] = m[2] !== undefined ? m[2] : m[3];
  return r;
}

function estilo(txt) {
  const r = {};
  for (const par of (txt || '').split(';')) {
    const k = par.indexOf(':');
    if (k > 0) r[par.slice(0, k).trim()] = par.slice(k + 1).trim();
  }
  return r;
}

const f3 = (x) => String(Math.round(x * 1000) / 1000);
const num = (v, d = 0) => (v == null || v === '' ? d : Number(v));

// Geometria de cada forma básica vira caminho (d).
function caminho(tag, a) {
  if (tag === 'path') return a.d;
  if (tag === 'rect') {
    const x = num(a.x), y = num(a.y), w = num(a.width), h = num(a.height);
    let rx = a.rx != null ? num(a.rx) : a.ry != null ? num(a.ry) : 0;
    let ry = a.ry != null ? num(a.ry) : rx;
    rx = Math.min(rx, w / 2); ry = Math.min(ry, h / 2);
    if (rx <= 0 || ry <= 0) return `M${f3(x)} ${f3(y)}H${f3(x + w)}V${f3(y + h)}H${f3(x)}Z`;
    return `M${f3(x + rx)} ${f3(y)}H${f3(x + w - rx)}A${f3(rx)} ${f3(ry)} 0 0 1 ${f3(x + w)} ${f3(y + ry)}` +
      `V${f3(y + h - ry)}A${f3(rx)} ${f3(ry)} 0 0 1 ${f3(x + w - rx)} ${f3(y + h)}H${f3(x + rx)}` +
      `A${f3(rx)} ${f3(ry)} 0 0 1 ${f3(x)} ${f3(y + h - ry)}V${f3(y + ry)}A${f3(rx)} ${f3(ry)} 0 0 1 ${f3(x + rx)} ${f3(y)}Z`;
  }
  if (tag === 'circle' || tag === 'ellipse') {
    const cx = num(a.cx), cy = num(a.cy);
    const rx = tag === 'circle' ? num(a.r) : num(a.rx), ry = tag === 'circle' ? num(a.r) : num(a.ry);
    return `M${f3(cx - rx)} ${f3(cy)}A${f3(rx)} ${f3(ry)} 0 1 0 ${f3(cx + rx)} ${f3(cy)}A${f3(rx)} ${f3(ry)} 0 1 0 ${f3(cx - rx)} ${f3(cy)}Z`;
  }
  if (tag === 'line') return `M${f3(num(a.x1))} ${f3(num(a.y1))}L${f3(num(a.x2))} ${f3(num(a.y2))}`;
  if (tag === 'polyline' || tag === 'polygon') {
    const p = (a.points || '').trim().split(/[\s,]+/).map(Number);
    let d = '';
    for (let i = 0; i < p.length; i += 2) d += (i ? 'L' : 'M') + f3(p[i]) + ' ' + f3(p[i + 1]);
    return tag === 'polygon' ? d + 'Z' : d;
  }
  throw new Error('forma sem suporte: ' + tag);
}

// Cor do design -> papel. Cores fixas do design ficam fixas; as três tintas do projeto viram papéis.
function pintura(v) {
  if (v == null || v === 'none') return null;
  const s = String(v).trim().toLowerCase();
  if (s === 'currentcolor' || s === '#16181d') return { papel: 'atual' };
  if (s === '#22252d') return { papel: 'escura' };
  if (s === '#a7abb5') return { papel: 'clara' };
  if (s === 'white') return { papel: 'fixa', hex: '#ffffff' };
  if (s === 'black') return { papel: 'fixa', hex: '#000000' };
  const rg = s.match(/^rgba\((\d+),\s*(\d+),\s*(\d+),\s*([\d.]+)\)$/);
  if (rg) {
    const a = Math.round(Number(rg[4]) * 255);
    const hx = (x) => Number(x).toString(16).padStart(2, '0');
    return { papel: 'fixa', hex: '#' + hx(rg[1]) + hx(rg[2]) + hx(rg[3]), alfa: a };
  }
  if (/^#[0-9a-f]{6}$/.test(s)) return { papel: 'fixa', hex: s };
  if (/^#[0-9a-f]{3}$/.test(s)) return { papel: 'fixa', hex: '#' + s.slice(1).split('').map((c) => c + c).join('') };
  throw new Error('cor sem suporte: ' + v);
}

// Resolve uma forma com a herança do <svg> de fora (raiz) e devolve a forma pronta.
function forma(tag, attrs, raiz) {
  const est = estilo(attrs.style);
  const pega = (k) => (est[k] !== undefined ? est[k] : attrs[k]);
  for (const k of ['fill-opacity', 'stroke-opacity', 'transform', 'clip-path', 'mask']) {
    if (pega(k) !== undefined || raiz[k] !== undefined) throw new Error('atributo sem suporte: ' + k);
  }
  const herda = (k, def) => (pega(k) !== undefined ? pega(k) : raiz[k] !== undefined ? raiz[k] : def);
  const preench = pintura(herda('fill', 'black'));
  const trac = pintura(herda('stroke', 'none'));
  const swExpl = pega('stroke-width');
  const sw = num(herda('stroke-width', 1));
  const swRaiz = num(raiz['stroke-width'], 1);
  const op = num(herda('opacity', 1));
  const cap = herda('stroke-linecap', 'butt');
  const tra = pega('stroke-dasharray') !== undefined ? pega('stroke-dasharray') : raiz['stroke-dasharray'];
  const tracejado = tra && tra !== 'none' ? tra.split(/[\s,]+/).filter(Boolean).map(Number) : null;
  const join = herda('stroke-linejoin', 'miter');
  const d = caminho(tag, attrs);
  if (!preench && !trac) return null;
  return {
    d,
    preenchimento: preench,
    tracado: trac,
    // espessura só entra quando a forma muda a do ícone (senão vale a do ícone)
    espessuraPropria: trac && swExpl !== undefined && sw !== swRaiz ? sw : null,
    espessura: trac ? sw : null,
    opacidade: op,
    arredondado: cap === 'round',
    juncaoArredondada: join === 'round',
    tracejado: trac ? tracejado : null,
  };
}

// Um svg (ou só os filhos, com raiz dada) -> formas. Recusa o que o extrator não sabe desenhar.
function formas(filhos, raiz) {
  const r = [];
  const re = /<(\w+)\b([^>]*?)\/?>/g;
  let m;
  while ((m = re.exec(filhos))) {
    const tag = m[1];
    if (tag === 'svg' || tag === 'title' || tag === 'desc') continue;
    if (!FORMAS.includes(tag)) throw new Error('elemento sem suporte: ' + tag);
    const f = forma(tag, atributos(m[2]), raiz);
    if (f) r.push(f);
  }
  return r;
}

// Raiz para ícone sem <svg> próprio: o mesmo wrapper que o design usa nessa parte.
const RAIZ_ENT = { fill: 'none', stroke: 'currentColor', 'stroke-width': '1.8', 'stroke-linecap': 'round', 'stroke-linejoin': 'round' };
const RAIZ_I = { fill: 'none', stroke: 'currentColor', 'stroke-width': '1.9', 'stroke-linecap': 'round', 'stroke-linejoin': 'round' };

// ---------- nomes ----------

const NOME_PT = {
  busca: 'busca', mais: 'mais', menos: 'menos', certo: 'certo', x: 'fechar', esq: 'esquerda', dir: 'direita',
  baixo: 'baixo', cima: 'cima', relogio: 'relógio', calendario: 'calendário', sino: 'sino', marca: 'marca',
  olho: 'olho', volta: 'voltar', grade: 'grade', reticencias: 'reticências', filtro: 'filtro',
  estrela: 'estrela', tocar: 'tocar', livro: 'livro', manga: 'mangá', filme: 'filme', serie: 'série',
  anime: 'anime', ler: 'ler', ver: 'ver',
};

const RotulosUI = new Set(['Novo', 'Pasta', 'Arquivo', 'Nota', 'Nota rápida', 'Caderno', 'Evento', 'Viagem',
  'Lembrete', 'Livro', 'Mangá', 'Filme', 'Série', 'Anime', 'Decoração', 'Recortar', 'Copiar', 'Colar', 'Renomear',
  'Excluir', 'Visualizar', 'Classificar', 'Filtrar', 'Galeria', 'Propriedades', 'Calendário', 'Arquivos',
  'Anotações', 'Entretenimento']);

// Constantes avulsas: arquivo, nome no design, nome em português.
const AVULSOS = [
  ['base-pc.html', 'LIXO', 'lixo'], ['base-pc.html', 'CALM', 'calendárioMês'], ['base-pc.html', 'CASA', 'casa'],
  ['base-pc.html', 'MAIS3', 'trêsPontos'], ['base-pc.html', 'ESTR', 'estrelaPequena'], ['base-pc.html', 'TUDO', 'tudo'],
  ['src/cal/comum/7-campos.js', 'COPIA', 'copiar'], ['src/cal/pc/5-vista.js', 'LIXO', 'lixo'],
  ['src/cal/pc/5-vista.js', 'COPIA', 'copiar'],
  ['src/cal/comum/8c-atras.js', 'TRAZ', 'trazerParaHoje'], ['src/cal/comum/8c-atras.js', 'CERTO', 'concluir'],
  ['src/cal/comum/8a-bilhetes.js', 'AV', 'avião', { viewBox: '0 0 48 31', fill: 'currentColor', stroke: 'none' }], ['src/cal/comum/8a-bilhetes.js', 'SETA', 'seta'],
  ['src/cal/cel/2-dia.js', 'icoSol', 'sol'], ['src/cal/cel/9-entra.js', 'icoHoje', 'hoje'],
];

const SEM_ACENTO = (s) => s.normalize('NFD').replace(/[\u0300-\u036f]/g, '');
// Nome Dart: palavras sem acento, em camelCase, começando minúsculo.
function identificador(nome) {
  const pal = SEM_ACENTO(nome).split(/[^A-Za-z0-9]+/).filter(Boolean);
  return pal.map((p, i) => (i ? p[0].toUpperCase() + p.slice(1) : p[0].toLowerCase() + p.slice(1))).join('') || 'icone';
}

// ---------- extração ----------

function extrai(pasta) {
  const ler = (r) => fs.readFileSync(path.join(pasta, r), 'utf8');
  const html = ler('base-pc.html');
  const cal = (r) => ler(path.join('src/cal', r));
  const fontes = []; // { origem, nome?, svg(sem tamanho), formas, raiz }
  const ignorados = [];

  const adiciona = (origem, nome, markup, raiz, rotulo) => {
    if (/\{\{/.test(markup)) { ignorados.push(origem + ' ' + (nome || rotulo) + ': dinâmico ({{ }})'); return; }
    try {
      fontes.push({ origem, nome, rotulo, markup, formas: formas(markup, raiz), raiz });
    } catch (e) {
      ignorados.push(origem + ' ' + (nome || rotulo) + ': ' + e.message);
    }
  };

  // 1) TR e CH de base-pc.html (ENT.ico)
  const TR = avalia(objetoApos(html, 'const TR = {'), {});
  const CH = avalia(objetoApos(html, 'const CH = {'), {});
  for (const k of Object.keys(TR)) adiciona('base-pc TR', NOME_PT[k] || k, TR[k], RAIZ_ENT, k);
  for (const k of Object.keys(CH)) {
    // mesmo ajuste que ENT.ico faz com as tabelas de duas cores
    const m = CH[k].replace(/<(path|rect|circle)/g, '<$1 stroke="none"');
    adiciona('base-pc CH', NOME_PT[k] || k, m, RAIZ_ENT, k);
  }

  // 2) svgs soltos na casca (HTML antes do <script> de dados)
  const fimCasca = html.indexOf('<script type="text/x-dc"');
  const casca = html.slice(0, fimCasca);
  const reSvg = /<svg\b([^>]*)>([\s\S]*?)<\/svg>/g;
  let m;
  while ((m = reSvg.exec(casca))) {
    const ini = m.index, fim = reSvg.lastIndex;
    const depois = casca.slice(fim, fim + 120).match(/^<span[^>]*>([^<{]+)<\/span>/);
    const antes = casca.slice(Math.max(0, ini - 400), ini);
    const aria = [...antes.matchAll(/(?:aria-label|title)="([^"{]+)"/g)].pop();
    // só rótulos de interface: textos de conteúdo (nomes de arquivo, obras) não viram nome de ícone
    const pedaco = depois ? depois[1].trim() : null;
    const rotulo = pedaco && RotulosUI.has(pedaco) ? pedaco : aria ? aria[1].trim() : null;
    const raiz = atributos(m[1]);
    const raizEst = { ...raiz, ...estilo(raiz.style) };
    const filhos = m[2];
    const markup = `<svg${m[1]}>${filhos}</svg>`;
    adiciona('casca', rotulo, markup, sRaiz(raizEst), rotulo || 'sem rótulo#' + ini);
  }

  // 3) constantes avulsas (base-pc.html e src/cal)
  for (const [arq, nome, pt, raizProp] of AVULSOS) {
    const txt = arq === 'base-pc.html' ? html : ler(arq);
    const re = new RegExp('\\b' + nome + " = '((?:[^'\\\\]|\\\\.)*)'");
    const achou = txt.match(re);
    if (!achou) { ignorados.push(arq + ' ' + nome + ': não achei'); continue; }
    const s = achou[1];
    const base = arq.startsWith('src/cal') ? RAIZ_I : RAIZ_ENT;
    if (/^<svg/.test(s)) {
      const r = atributos(s.match(/^<svg([^>]*)>/)[1]);
      adiciona(arq, pt, s, sRaiz({ ...r, ...estilo(r.style) }), nome);
    } else {
      adiciona(arq, pt, s, { ...base, ...(raizProp || {}) }, nome);
    }
  }

  // 4) CAL: tipos de evento, campos e a agenda
  const dados = cal('comum/0-dados.js');
  const TIPOS = avalia(objetoApos(dados, 'CAL.TIPOS = {'), {
    I: (d) => d, F: (k, nome, tipo, dica) => ({ k, nome, tipo, dica }),
  });
  for (const k of Object.keys(TIPOS)) adiciona('cal tipo', 'tipo ' + k, TIPOS[k].d, RAIZ_I, 'tipo ' + k);
  const campos = cal('comum/7-campos.js');
  const IC = avalia(objetoApos(campos, 'const IC = {'), { CAL: { TIPOS } });
  const extra = avalia(objetoApos(campos, 'Object.assign(IC, {'), { CAL: { TIPOS }, IC });
  Object.assign(IC, extra);
  for (const k of Object.keys(IC)) adiciona('cal campo', 'campo ' + k, IC[k], RAIZ_I, 'campo ' + k);
  const agenda = avalia(objetoApos(cal('cel/3-agenda.js'), 'ka.D = {'), {});
  for (const k of Object.keys(agenda)) adiciona('cal agenda', 'agenda ' + k, agenda[k], RAIZ_I, 'agenda ' + k);

  return { fontes, ignorados };
}

// Raiz de um <svg>: só os atributos que as formas herdam.
function sRaiz(a) {
  const r = {};
  for (const k of ['fill', 'stroke', 'stroke-width', 'stroke-linecap', 'stroke-linejoin', 'opacity', 'transform', 'fill-opacity', 'stroke-opacity', 'stroke-dasharray', 'clip-path', 'mask']) {
    if (a[k] !== undefined) r[k] = a[k];
  }
  r.fill = r.fill !== undefined ? r.fill : 'black';
  r.stroke = r.stroke !== undefined ? r.stroke : 'none';
  if (a.viewBox) r.viewBox = a.viewBox;
  return r;
}

// ---------- montagem: ícones únicos com nome ----------

function monta(fontes) {
  const vistos = new Map(); // assinatura -> ícone
  const nomes = new Map(); // id -> quantas vezes
  const icones = [];
  for (const f of fontes) {
    const raiz = f.raiz;
    const vb = (f.markup.match(/viewBox="([^"]+)"/) || [])[1] || raiz.viewBox || '0 0 24 24';
    const [vx, vy, largura, altura] = vb.trim().split(/[\s,]+/).map(Number);
    if (vx !== 0 || vy !== 0) throw new Error('viewBox com origem fora de 0 0: ' + vb);
    const formasOut = f.formas.map((x) => ({
      d: x.d,
      preenchimento: x.preenchimento,
      tracado: x.tracado,
      espessura: x.espessuraPropria,
      opacidade: x.opacidade,
      arredondado: x.tracado ? x.arredondado : true,
      juncaoArredondada: x.tracado ? x.juncaoArredondada : true,
      tracejado: x.tracado ? x.tracejado : null,
    }));
    const usaTraco = formasOut.some((x) => x.tracado);
    const espessura = usaTraco ? num(raiz['stroke-width'], 1) : null;
    // mesma geometria e cores = mesmo ícone, mesmo que o design o desenhe com outra espessura
    const assinatura = JSON.stringify({ largura, altura, formasOut });
    if (vistos.has(assinatura)) continue;
    let nome = f.nome || f.rotulo || 'icone';
    if (f.origem === 'casca' && !f.nome) nome = 'casca ' + vistos.size;
    let id = identificador(nome);
    const n = (nomes.get(id) || 0) + 1;
    nomes.set(id, n);
    if (n > 1) { id = id + n; nome = nome + ' ' + n; }
    const ico = { id, nome, origem: f.origem, largura, altura, espessura, formas: formasOut, svg: svgReferencia(f) };
    vistos.set(assinatura, ico);
    icones.push(ico);
  }
  return icones;
}

// Markup do design para a folha de referência no navegador (mesmo wrapper que o design usa).
function svgReferencia(f) {
  if (/^<svg/.test(f.markup)) return f.markup;
  const r = f.raiz;
  const attrs = Object.entries(r).filter(([k]) => k !== 'viewBox').map(([k, v]) => `${k}="${v}"`).join(' ');
  return `<svg viewBox="${r.viewBox || '0 0 24 24'}" ${attrs}>${f.markup}</svg>`;
}

// ---------- Dart ----------

const COR_PAPEL = { atual: 'Papel.atual', escura: 'Papel.escura', clara: 'Papel.clara' };

function pinturaDart(p) {
  if (!p) return null;
  if (p.papel === 'fixa') {
    const alfa = (p.alfa == null ? 255 : p.alfa).toString(16).padStart(2, '0');
    return `Pintura.fixa(0x${alfa}${p.hex.slice(1).toUpperCase()})`;
  }
  return `Pintura(${COR_PAPEL[p.papel]})`;
}

function dart(icones) {
  const L = [];
  L.push('// Gerado por app/ferramentas/extrai_icones.js a partir da pasta do design. Não edite à mão.');
  L.push('');
  L.push('/// Papel de uma cor no ícone: a cor do design vira uma destas ou fica fixa.');
  L.push('enum Papel { atual, escura, clara }');
  L.push('');
  L.push('/// Pintura de uma forma: um papel (cor vinda do widget) ou uma cor fixa do design.');
  L.push('final class Pintura {');
  L.push('  const Pintura(this.papel) : argb = 0;');
  L.push('  const Pintura.fixa(this.argb) : papel = null;');
  L.push('');
  L.push('  final Papel? papel;');
  L.push('  final int argb;');
  L.push('}');
  L.push('');
  L.push('/// Uma forma do ícone, já em caminho. espessura nula = a do ícone.');
  L.push('final class Forma {');
  L.push('  const Forma(');
  L.push('    this.d, {');
  L.push('    this.preenchimento,');
  L.push('    this.tracado,');
  L.push('    this.espessura,');
  L.push('    this.opacidade = 1,');
  L.push('    this.arredondado = true,');
  L.push('    this.juncaoArredondada = true,');
  L.push('    this.tracejado,');
  L.push('  });');
  L.push('');
  L.push('  final String d;');
  L.push('  final Pintura? preenchimento;');
  L.push('  final Pintura? tracado;');
  L.push('  final double? espessura;');
  L.push('  final double opacidade;');
  L.push('  final bool arredondado;');
  L.push('  final bool juncaoArredondada;');
  L.push('  final List<double>? tracejado;');
  L.push('}');
  L.push('');
  L.push('/// Um ícone: nome em português, tamanho do viewBox (origem 0 0), espessura do design e as formas.');
  L.push('final class DadoIcone {');
  L.push('  const DadoIcone({');
  L.push('    required this.nome,');
  L.push('    required this.largura,');
  L.push('    required this.altura,');
  L.push('    required this.espessura,');
  L.push('    required this.formas,');
  L.push('  });');
  L.push('');
  L.push('  final String nome;');
  L.push('  final double largura;');
  L.push('  final double altura;');
  L.push('  final double? espessura;');
  L.push('  final List<Forma> formas;');
  L.push('}');
  L.push('');
  L.push('const _atual = Pintura(Papel.atual);');
  L.push('const _escura = Pintura(Papel.escura);');
  L.push('const _clara = Pintura(Papel.clara);');
  L.push('');
  L.push('/// Todos os ícones de interface do design, sem repetidos. Nomes em português.');
  L.push('abstract final class Icones {');
  for (const ic of icones) {
    L.push(`  /// ${ic.nome.replace(/\*\//g, '')} (${ic.origem})`);
    L.push(`  static const ${ic.id} = DadoIcone(`);
    L.push(`    nome: '${ic.nome.replace(/'/g, "\\'")}',`);
    L.push(`    largura: ${ic.largura},`);
    L.push(`    altura: ${ic.altura},`);
    L.push(`    espessura: ${ic.espessura == null ? 'null' : ic.espessura},`);
    L.push('    formas: [');
    for (const x of ic.formas) {
      const args = [`'${x.d}'`];
      const extras = [];
      const pr = pinturaDart(x.preenchimento);
      const tr = pinturaDart(x.tracado);
      if (pr) extras.push(`preenchimento: ${pr.replace(/^Pintura\(Papel\.(\w+)\)$/, (_, p) => '_' + p)}`);
      if (tr) extras.push(`tracado: ${tr.replace(/^Pintura\(Papel\.(\w+)\)$/, (_, p) => '_' + p)}`);
      if (x.espessura != null) extras.push(`espessura: ${x.espessura}`);
      if (x.tracejado) extras.push(`tracejado: [${x.tracejado.join(', ')}]`);
      if (x.opacidade !== 1) extras.push(`opacidade: ${x.opacidade}`);
      if (!x.arredondado) extras.push('arredondado: false');
      if (!x.juncaoArredondada) extras.push('juncaoArredondada: false');
      L.push(`      Forma(${[...args, ...extras].join(', ')}),`);
    }
    L.push('    ],');
    L.push('  );');
    L.push('');
  }
  L.push('  static const todos = <DadoIcone>[');
  for (const ic of icones) L.push(`    ${ic.id},`);
  L.push('  ];');
  L.push('}');
  L.push('');
  return L.join('\n');
}

// ---------- CLI ----------

function main() {
  const args = process.argv.slice(2);
  const pos = [];
  const opt = {};
  for (let i = 0; i < args.length; i++) {
    if (args[i].startsWith('--')) opt[args[i].slice(2)] = args[++i];
    else pos.push(args[i]);
  }
  if (!pos[0]) {
    console.error('uso: node extrai_icones.js <pasta-do-design> [--json saida.json] [--dart saida.dart]');
    process.exit(2);
  }
  const aqui = path.dirname(__filename);
  const dartSaida = opt.dart || path.join(aqui, '..', 'lib', 'comum', 'icones_dados.dart');
  const { fontes, ignorados } = extrai(pos[0]);
  const icones = monta(fontes);
  fs.writeFileSync(dartSaida, dart(icones));
  if (opt.json) fs.writeFileSync(opt.json, JSON.stringify(icones.map((i) => ({ id: i.id, nome: i.nome, svg: i.svg })), null, 1));
  const porOrigem = {};
  for (const f of fontes) porOrigem[f.origem] = (porOrigem[f.origem] || 0) + 1;
  console.log('fontes lidas:', fontes.length, JSON.stringify(porOrigem));
  console.log('ícones únicos:', icones.length);
  console.log('ignorados:', ignorados.length);
  for (const s of ignorados) console.log('  -', s);
  console.log('gravado:', dartSaida);
}

module.exports = { extrai, monta, dart, identificador };
if (require.main === module) main();
