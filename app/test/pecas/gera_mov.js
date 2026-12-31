// Roda o bloco MOV original do design com um DOM de mentira e grava, quadro a
// quadro, o que ele escreve no estilo. Os testes das peças comparam com isso.
// Uso: node test/pecas/gera_mov.js <caminho do base-pc.html>
const fs = require('fs'), path = require('path');
const html = fs.readFileSync(process.argv[2], 'utf8');
const ini = html.indexOf('const MOV = (() => {'), fim = html.indexOf('// ===== Anotações: notas soltas');
if (ini < 0 || fim < 0) throw new Error('bloco MOV não encontrado');

const DT = [16, 16, 7, 33, 16, 8, 16, 60, 16, 16, 24, 16];
let fila = [], agora = 1000, ouvintes = {};
const stubs = {
  requestAnimationFrame: (f) => { fila.push(f); return fila.length; },
  matchMedia: () => ({ matches: false }),
  document: null,
  getComputedStyle: (e) => ({ transitionProperty: '', transitionDuration: '0s', transformOrigin: e.offsetWidth / 2 + 'px ' + e.offsetHeight / 2 + 'px', fontSize: '20px', position: 'relative' }),
  addEventListener: (t, f) => { ouvintes[t] = f; },
  removeEventListener: (t) => { delete ouvintes[t]; },
  innerHeight: 800,
};

function el(o = {}) {
  const e = {
    style: { removeProperty(p) { delete this[p]; if (p === 'clip-path') delete this.clipPath; if (p === 'will-change') delete this.willChange; } },
    dataset: {}, filhos: [], x: 0, y: 0, w: 0, h: 0, _texto: '',
    get offsetWidth() { return this.w || this.textContent.length * 20; }, get offsetHeight() { return this.h; },
    get offsetLeft() { return this.x; }, get offsetTop() { return this.y; },
    scrollWidth: 0, scrollHeight: 0, clientLeft: 0, clientTop: 0, scrollLeft: 0, scrollTop: 0,
    // como no navegador, o retângulo inclui translate e scale (em torno do centro)
    getBoundingClientRect() {
      const t = String(this.style.translate || '0 0').split(' ').map(parseFloat), k = String(this.style.scale || '1 1').split(' ').map(parseFloat);
      const w = this.w * k[0], h = this.h * (k[1] == null ? k[0] : k[1]), left = this.x + (t[0] || 0) + (this.w - w) / 2, top = this.y + (t[1] || 0) + (this.h - h) / 2;
      return { left, top, width: w, height: h, right: left + w, bottom: top + h };
    },
    getClientRects: () => [1],
    get textContent() { return this.filhos.length ? this.filhos.map((f) => f.textContent).join('') : this._texto; },
    set textContent(t) { this._texto = String(t); this.filhos = []; },
    appendChild(f) { if (this._texto) { const t = el(); t.textContent = this._texto; this._texto = ''; this.filhos.push(t); } this.filhos.push(f); return f; },
    prepend(f) { this.fundo = f; },
    setAttribute() {}, removeAttribute() {}, querySelector: () => null,
    addEventListener(t, f) { this['on' + t] = f; },
    contains: () => true,
  };
  return Object.assign(e, o);
}
stubs.document = { hidden: false, createElement: () => el() };

const MOV = new Function(...Object.keys(stubs), html.slice(ini, fim) + '\nreturn MOV;')(...Object.values(stubs));

const quadro = (i) => { agora += i ? DT[i % DT.length] : 0; const f = fila; fila = []; f.forEach((x) => x(agora)); };
// anda `n` quadros, chamando `no[i]()` depois do quadro i
function roda(n, foto, no = {}) {
  const out = [];
  for (let i = 0; i < n; i++) { quadro(i); out.push(foto()); if (no[i]) no[i](); }
  for (let i = 0; i < 400; i++) quadro(i + 1); // assenta tudo
  agora += 1000;
  return out;
}
const nums = (s) => (String(s || '').match(/-?\d+(\.\d+)?/g) || []).map(Number);

const casos = { dt: DT };

// pílula: três botões num grupo de 400 x 40; troca de destino no meio
{
  const g = el({ x: 0, y: 0, w: 400, h: 40, scrollWidth: 400, scrollHeight: 40 });
  const B = [[4, 4, 80, 32], [90, 4, 120, 32], [300, 4, 96, 32]].map(([x, y, w, h]) => el({ x, y, w, h, offsetParent: g }));
  const p = MOV.pilula(g, { ativo: B[0], raio: 999 });
  p.vai(B[2]);
  casos.pilula = roda(24, () => nums(g.fundo.style.clipPath).slice(0, 4), { 5: () => p.vai(B[1]) });
}

// elemento compartilhado, nos dois modos, redirecionado no meio
for (const modo of ['estica', 'janela', 'topo']) {
  const raiz = el({ x: 0, y: 0, w: 1000, h: 700 });
  const e = el({ x: 400, y: 200, w: 200, h: 300 });
  MOV.viaja(e, { x: 40, y: 500, w: 90, h: 130 }, e, { raiz, modo: modo === 'estica' ? 'estica' : 'janela', topo: modo === 'topo', raio: [12, 28], inclina: 6 });
  casos['viaja_' + modo] = roda(24, () => [...nums(e.style.translate), ...nums(e.style.scale), ...(e.style.rotate ? nums(e.style.rotate) : [0]), ...nums(e.style.clipPath)], { 7: () => MOV.viaja(e, null, { x: 100, y: 80, w: 500, h: 250 }) });
}

// toque num botão largo (afunda no máximo 14 px) e num pequeno
for (const [nome, w] of [['toque_largo', 560], ['toque_pequeno', 80]]) {
  const raiz = el(), b = el({ w, h: 40 });
  MOV.toque(raiz, 'button', .96);
  raiz.onpointerdown({ target: { closest: () => b }, button: 0 });
  casos[nome] = roda(22, () => [b.style.scale ? +b.style.scale : 1], { 6: () => ouvintes.pointerup(), 9: () => raiz.onpointerdown({ target: { closest: () => b }, button: 0 }), 11: () => ouvintes.pointerup() });
}

// número que rola: 120 -> 134 -> 98 no meio
{
  const e = el({ h: 24 }); e.textContent = '120';
  MOV.rola(e, '134');
  const foto = () => { const i = e.filhos.findIndex((f) => f.filhos.length); if (i < 0) return null; const fim = e.filhos[i + 1]; return { faixas: e.filhos[i].filhos.map((f) => [f.textContent, nums(f.style.translate)[1], +f.style.opacity]), sobra: fim ? nums(fim.style.translate)[0] : 0 }; };
  casos.rola = roda(20, foto, { 4: () => MOV.rola(e, '98') });
}

// altura: abre um bloco de 200 px, fecha no meio e reabre
{
  const pai = el({ x: 0, y: 0, w: 300, h: 600 });
  const b = el({ x: 0, y: 0, w: 300, h: 0 });
  const mostra = (e, v) => { e.h = v ? 200 : 0; };
  const irmao = el({ x: 0, y: 200, w: 300, h: 50 });
  b.parentElement = pai; b.nextElementSibling = irmao;
  MOV.altura(b, true, { mostra });
  casos.altura = roda(30, () => { const c = nums(b.style.clipPath); return c.length ? [200 - c[2], +b.style.opacity, nums(irmao.style.translate)[1]] : null; }, { 5: () => MOV.altura(b, false, { mostra }), 9: () => MOV.altura(b, true, { mostra }) });
}

// lista: troca de ordem, um que entra e um que sai
{
  const item = (id, i) => el({ x: 10, y: 10 + i * 60, w: 200, h: 50, dataset: { id } });
  let filhos = ['a', 'b', 'c'].map(item), fantasma;
  filhos.forEach((f) => { f.cloneNode = () => { fantasma = el(); fantasma.style.cssText = ''; fantasma.remove = () => {}; return fantasma; }; });
  const caixa = el({ x: 0, y: 0, w: 300, h: 600 });
  Object.defineProperty(caixa, 'children', { get: () => filhos });
  const [a, b, c] = filhos, d = item('d', 2);
  const poe = (l) => { filhos = l; l.forEach((f, i) => { f.y = 10 + i * 60; }); };
  MOV.flip(caixa, () => poe([c, a, d]), { sai: true });
  const foto = () => ({
    itens: Object.fromEntries(filhos.map((f) => [f.dataset.id, f.style.translate ? [...nums(f.style.translate), ...nums(f.style.scale), f.style.opacity ? +f.style.opacity : 1] : [0, 0, 1, 1, 1]])),
    sai: fantasma && fantasma.style.opacity !== undefined ? [+fantasma.style.opacity, +fantasma.style.scale] : null,
  });
  casos.flip = roda(24, foto, { 4: () => MOV.flip(caixa, () => poe([a, d, c]), { sai: true }) });
}

fs.writeFileSync(path.join(__dirname, 'mov.json'), JSON.stringify(casos));
console.log(Object.keys(casos).join(' '), fs.statSync(path.join(__dirname, 'mov.json')).size, 'bytes');
