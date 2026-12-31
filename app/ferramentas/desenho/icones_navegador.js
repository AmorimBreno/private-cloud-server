// Folha de referência: os mesmos ícones, na mesma ordem e tamanho, desenhados pelo markup original do design.
// Uso: node icones_navegador.js <saida.png>   (lê icones_ref.json gerado pelo extrator)
const { chromium } = require('playwright');
const fs = require('fs');
const J = JSON.parse(fs.readFileSync(__dirname + '/icones_ref.json', 'utf8'));
const COL = 8, CEL = 64, TAM = 40;
const linhas = Math.ceil(J.length / COL);
const cels = J.map((ic, i) => {
  const x = (i % COL) * CEL + (CEL - TAM) / 2, y = Math.floor(i / COL) * CEL + (CEL - TAM) / 2;
  const svg = ic.svg.replace(/^<svg /, `<svg width="${TAM}" height="${TAM}" `);
  return `<div style="position:absolute;left:${x}px;top:${y}px;width:${TAM}px;height:${TAM}px;color:#16181d">${svg}</div>`;
}).join('');
(async () => {
  const b = await chromium.launch();
  const p = await b.newPage({ viewport: { width: COL * CEL, height: linhas * CEL }, deviceScaleFactor: 2 });
  await p.setContent(`<!doctype html><html><head><meta charset="utf-8"><style>html,body{margin:0;background:#fff}</style></head>
<body><div style="position:relative;width:${COL * CEL}px;height:${linhas * CEL}px">${cels}</div></body></html>`);
  await p.screenshot({ path: process.argv[2], fullPage: false });
  await b.close();
  console.log('ok', J.length, 'ícones');
})();
