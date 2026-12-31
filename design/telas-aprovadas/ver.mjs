// Abre as telas no navegador: node ver.mjs <pasta do meu-drive-design descompactado>
// Só usa dessa pasta o teste/support.js, que faz os .dc.html funcionarem.
import { createServer } from 'node:http';
import { readFile, readdir } from 'node:fs/promises';
import { dirname, extname, join, normalize, resolve, sep } from 'node:path';
import { fileURLToPath } from 'node:url';

const aqui = dirname(fileURLToPath(import.meta.url));
const zip = process.argv[2];
if (!zip) { console.error('Uso: node ver.mjs <pasta do meu-drive-design>'); process.exit(1); }
const tipos = { '.html': 'text/html; charset=utf-8', '.svg': 'image/svg+xml', '.js': 'text/javascript', '.json': 'application/json', '.jpg': 'image/jpeg' };
const porta = Number(process.env.PORT || 4173);
createServer(async (q, r) => {
  try {
    const u = decodeURIComponent(new URL(q.url, 'http://x').pathname);
    if (u === '/') {
      const nomes = (await readdir(join(aqui, 'telas'))).filter((n) => n.endsWith('.dc.html')).sort();
      r.writeHead(200, { 'content-type': tipos['.html'] });
      return r.end('<meta charset="utf-8"><title>Telas aprovadas</title>' + nomes.map((n) => `<p><a href="/telas/${n}">${n.replace('.dc.html', '')}</a>`).join(''));
    }
    const f = u === '/telas/support.js' ? resolve(zip, 'teste/support.js') : normalize(join(aqui, u));
    if (u !== '/telas/support.js' && !f.startsWith(aqui + sep)) throw new Error('fora da pasta');
    const b = await readFile(f);
    r.writeHead(200, { 'content-type': tipos[extname(f)] || 'application/octet-stream' });
    r.end(b);
  } catch { r.writeHead(404).end(); }
}).listen(porta, '127.0.0.1', () => console.log(`http://localhost:${porta}`));
