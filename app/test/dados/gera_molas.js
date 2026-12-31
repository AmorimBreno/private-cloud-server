// Gera molas.json rodando o código original do design (bloco MOV e ENT.mola).
// uso: node gera_molas.js caminho/base-pc.html > molas.json
const fs = require('fs'), vm = require('vm');
const L = fs.readFileSync(process.argv[2], 'utf8').split('\n');
const i = L.findIndex((l) => l.startsWith('const MOV = (() => {')), f = L.findIndex((l, k) => k > i && /^\}\)\(\);/.test(l));
const em = L.find((l) => l.startsWith('ENT.mola = '));
let fila = null;
const g = { matchMedia: () => ({ matches: false }), document: { hidden: false }, console, requestAnimationFrame: (x) => { fila = x; return 1; }, ENT: {} };
vm.createContext(g); vm.runInContext(L.slice(i, f + 1).join('\n') + '\n' + em + '\nglobalThis.M = MOV;', g);
const ritmos = { hz60: [1000 / 60], hz120: [1000 / 120], torto: [16, 9, 31, 60, 5, 17] };
const casos = [];
for (const tipo of Object.keys(g.M.MOLAS)) for (const [r, ds] of Object.entries(ritmos)) {
  const visto = []; const m = g.M.mola({ de: [0, 40], tipo, poe: (x) => visto.push(x.slice()) }); visto.length = 0;
  m.vai([200, -10], { espera: 20 }); let t = 1000, n = 0, ant = 0; const tempos = [];
  while (fila && n < 400) { const q = fila; fila = null; tempos.push(ant ? Math.min(48, t - ant) : 8); ant = t; q(t); t += ds[n % ds.length]; n++; if (n === 12) m.vai([-80, 90]); }
  casos.push({ tipo, k: g.M.MOLAS[tipo], nome: r, tempos, visto });
}
const s = g.ENT.mola(210, 24, 3), solta = []; s.alvo = 90; for (let n = 0; n < 200; n++) { const a = s.passo([16, 7, 50, 9.5][n % 4]); solta.push(s.x); if (!a) break; }
console.log(JSON.stringify({ casos, solta }));
