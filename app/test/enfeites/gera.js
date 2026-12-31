// Gera, a partir do código original dos enfeites (base-pc.html):
//   lib/cena/enfeites/desenhos.dart  os SVG montados, um por espécie
//   test/enfeites/numeros.json       molas e transformações de um roteiro
// uso (na pasta app): node test/enfeites/gera.js caminho/base-pc.html
const fs = require('fs'), vm = require('vm');
const L = fs.readFileSync(process.argv[2], 'utf8').split('\n');
const ini = L.findIndex((l) => l.startsWith('// ===== Enfeites da estante'));
const fim = L.findIndex((l, i) => i > ini && l.startsWith('// ===== Ficha'));
const mola = L.find((l) => l.startsWith('ENT.mola = '));
const bloco = L.slice(ini, fim).join('\n').replace('D._svg = separa(D.svg())', 'D._svg = D.svg()').replace('if (!D._assando) setTimeout(() => assa(D), 80);', '');

const semente = (s) => () => { s |= 0; s = s + 0x6D2B79F5 | 0; let t = Math.imul(s ^ s >>> 15, 1 | s); t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t; return ((t ^ t >>> 14) >>> 0) / 4294967296; };
let agora = 1000, quadroFn = null, html = '';
const falso = () => { const a = {}; return { a, setAttribute(k, v) { a[k] = String(v); }, classList: { toggle() {}, add() {}, remove() {} }, style: {}, remove() {} }; };
const elemento = () => { const e = falso(); let ps = {}, svg = null; Object.defineProperty(e, 'innerHTML', { set(v) { html = v; ps = {}; for (const m of v.matchAll(/data-p="([^"]+)"/g)) { const f = falso(); f.dataset = { p: m[1] }; ps[m[1]] = f; } svg = falso(); } }); e.querySelectorAll = () => Object.values(ps); Object.defineProperty(e, 'firstElementChild', { get: () => svg }); e.ps = () => ps; return e; };
const M = Object.create(Math); M.random = semente(1);
// o relógio marca sempre 10:08:30
function Data() { return { getHours: () => 10, getMinutes: () => 8, getSeconds: () => 30 }; }
const g = { console, Math: M, Date: Data, performance: { now: () => agora }, setTimeout: () => 0, clearTimeout: () => {}, document: { hidden: false, createElement: elemento }, window: {}, ENT: { calmo: () => false, quadros: (fn) => { quadroFn = fn; return { liga() {}, para() {} }; } } };
vm.createContext(g);
vm.runInContext(mola + '\n' + bloco, g);

const nomes = Object.keys(g.ENT.objetos);
const desenhos = {}, numeros = {};
// o mesmo roteiro do teste em Dart: (quadro, ação)
const ROTEIRO = { 0: 'ar', 1: 'ar', 2: 'ar', 3: 'ar', 4: 'ar', 5: 'ar', 6: 'ar', 7: 'ar', 40: 'pousa .9', 100: 'pousa .5', 130: 'conserta', 260: 'toque', 320: 'pousa .4', 340: 'toque' };
const FIM = 420;
for (const nome of nomes) {
  M.random = semente(1);
  const o = g.ENT.objeto(nome), passo = quadroFn, ps = o.el.ps();
  const dentro = html.slice(html.indexOf('>') + 1, html.lastIndexOf('</svg>')).replace(/ob\d+-/g, '@');
  desenhos[nome] = dentro;
  M.random = semente(99);
  const quadros = [];
  for (let n = 0; n < FIM; n++) {
    const a = ROTEIRO[n];
    if (a === 'ar') o.ar(n < 5 ? 2200 : -1500);
    else if (a === 'conserta') o.conserta();
    else if (a === 'toque') o.toque();
    else if (a) o.pousa(+a.split(' ')[1]);
    agora += 16; passo(16);
    if (n % 5 !== 4 && n !== 0) continue;
    const m = {}, p = {};
    for (const k in o.m) m[k] = +o.m[k].x.toFixed(4);
    for (const k in ps) { const v = {}; const at = ps[k].a; for (const c of ['transform', 'opacity', 'visibility', 'rx', 'ry', 'stroke-dashoffset']) if (at[c] != null) v[c] = at[c]; if (Object.keys(v).length) p[k] = v; }
    quadros.push({ n, mal: o.mal, m, p });
  }
  numeros[nome] = { w: o.w, h: o.h, peso: o.peso, limiar: o.limiar, rotulo: o.rotulo, quadros };
}
let dart = '// GERADO por test/enfeites/gera.js a partir do design. Não editar à mão.\n// São os SVG originais de cada enfeite, com "@" no lugar do prefixo dos ids.\n// ignore_for_file: lines_longer_than_80_chars\n\nconst desenhos = <String, String>{\n';
for (const n of nomes) { if (/'''/.test(desenhos[n])) throw new Error('aspas'); dart += "  '" + n + "':\n      r'''" + desenhos[n] + "''',\n"; }
dart += '};\n';
fs.writeFileSync('lib/cena/enfeites/desenhos.dart', dart);
fs.writeFileSync('test/enfeites/numeros.json', JSON.stringify(numeros));
console.log(nomes.join(' '));
for (const n of nomes) console.log(n, desenhos[n].length, numeros[n].w, numeros[n].h, numeros[n].peso, numeros[n].limiar, numeros[n].rotulo, Object.keys(numeros[n].quadros[0].m).join(','));
