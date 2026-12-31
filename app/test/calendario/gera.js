// Valores de referência: roda o JavaScript original do design.
// node gera.js <pasta src/cal/comum> > contas.json
const fs = require('fs'), dir = process.argv[2];
let S = 7; const R = () => (S = (S * 48271) % 2147483647) / 2147483647, um = (a) => a[Math.floor(R() * a.length)], ate = (n) => Math.floor(R() * n);
global.window = { __AGORA: 680 };
const CAL = {}, ENT = { HOJE: '2026-12-29', dia: (s) => { const [a, m, d] = s.split('-').map(Number); return new Date(Date.UTC(a, m - 1, d)); } };
const textoDe = (n) => n.text || (n.content || []).map(textoDe).join('');
const NT = {
  CORES: { grafite: '#343842', azul: '#4f86de', turquesa: '#2f9f9b', verde: '#3f9d6c', amarelo: '#eab42c', coral: '#e0634f', rosa: '#de6f9a', lilas: '#8d72cf', creme: '#e6dcc8' }, textoDe,
  le: (v) => { if (!v || typeof v !== 'string') return null; const [a, b] = v.split('/'), q = (x) => { const m = /^(\d{4}-\d\d-\d\d)(?:T(\d\d:\d\d))?$/.exec(x || ''); return m ? [m[1], m[2] || null] : [null, null]; }, [d, h_] = q(a), [df, hf] = q(b); return d ? { d, h: h_, df: df && df !== d ? df : null, hf } : null; },
  escreve: (o) => { if (!o || !o.d) return null; const f = o.df || (o.hf ? o.d : null); return o.d + (o.h ? 'T' + o.h : '') + (f ? '/' + f + (o.hf ? 'T' + o.hf : '') : ''); },
  nome: (n) => n.titulo || textoDe({ content: n.doc }).slice(0, 48) || 'Sem título',
};
const src = ['0-dados.js', '7-entende.js'].map((f) => fs.readFileSync(dir + '/' + f, 'utf8')).join('\n');
new Function('CAL', 'ENT', 'NT', 'window', src + '\nCAL._vezes=vezes;CAL._pascoa=pascoa;CAL._fer=feriados;')(CAL, ENT, NT, global.window);
// loja mínima das Anotações
const loja = () => {
  let k = 0; const f = [], col = (t) => [{ id: 'nome', tipo: 'nome', nome: 'Nome' }, { id: 'quando', tipo: 'data', nome: 'Quando' }, ...(t ? [{ id: 'tipo', tipo: 'evento', nome: 'Tipo' }] : [])];
  const L = { notas: [], bases: [{ id: 'agenda', nome: 'Agenda', cor: 'azul', cols: col(1), linhas: [] }, { id: 'pessoas', nome: 'Pessoas', cor: 'rosa', cols: col(1), linhas: [] }, { id: 'zero', nome: 'Zero', cols: col(0), linhas: [] }] };
  L.ouve = (x) => { f.push(x); return () => {}; }; L.base = (i) => L.bases.find((b) => b.id === i); L.nota = (i) => L.notas.find((n) => n.id === i); L.linhas = (b) => b.linhas.map(L.nota).filter(Boolean); L.marca = () => {}; L.mudouBase = () => f.forEach((x) => x('base'));
  L.novaLinha = (b, props, o, extra) => { const n = { id: 'n' + ++k, titulo: '', base: b.id, props: { ...props }, doc: [], ...extra }; L.notas.push(n); b.linhas.push(n.id); return n; };
  L.apagaLinha = (b, id) => { b.linhas = b.linhas.filter((x) => x !== id); L.notas = L.notas.filter((n) => n.id !== id); L.mudouBase(); };
  L.novaCol = (b, tipo, i, nome) => { const c = { id: 'c' + ++k, nome, tipo }; b.cols.push(c); L.mudouBase(); return c; };
  return L;
};
const Z = (n) => String(n).padStart(2, '0'), D = () => { const a = 2024 + ate(6), m = 1 + ate(12); return a + '-' + Z(m) + '-' + Z(1 + ate(R() < .3 ? CAL.diasMes(a + '-' + Z(m)) : 28)); }, H = () => Z(ate(24)) + ':' + Z(ate(4) * 15);
// N=1 confere tudo; o arquivo guardado no repositório é um quarto disso
const parte = (n) => Math.ceil(n * (+process.env.N || .25));
const sai = {}; const tab = (nome, faz, n) => { sai[nome] = Array.from({ length: parte(n) }, faz); };
tab('dias', () => { const d = 1970 + ate(130) + '-' + Z(1 + ate(12)) + '-' + Z(1 + ate(28)), n = ate(4000) - 2000, b = D(); return [d, n, CAL.mais(d, n), CAL.dsem(d), b, CAL.entre(d, b), CAL.semana(d)[0], CAL.nomeDia(b), CAL.dataLonga(b)]; }, 1500);
sai.meses = []; for (let i = 0; i < 400; i++) { const m = CAL.mesMais('2010-03', i); sai.meses.push([m, CAL.diasMes(m), CAL.grade(m)[0], CAL.grade(m).length, CAL.mesMais(m, -i * 3 % 50)]); }
tab('rep', () => { const q = um(['dia', 'util', 'semana', 'mes', 'ano']), d0 = R() < .4 ? um(['2024-01-31', '2024-02-29', '2025-12-31', '2025-03-30', '2026-08-29']) : D(), a = D(), z = CAL.mais(a, um([0, 6, 41, 370])); return [q, d0, a, z, CAL._vezes(q, d0, a, z), CAL.repTxt(q, d0)]; }, 1500);
sai.fer = []; for (let a = 1990; a < 2060; a++) sai.fer.push([a, CAL._fer(a).map((x) => x[0])]);
sai.cor = [...Object.keys(NT.CORES), '#123456', 'nada'].map((k) => [k, CAL.cor(k)]);
sai.txt = [0, 5, 59, 60, 61, 600, 754, 1439].map((m) => [m, CAL.duraTxt(m), CAL.hm(m), CAL.hTxt(m)]); sai.real = [0, 1, 119.9, 1450, 1234567.891, -3.5].map((v) => [v, CAL.real(v)]);
// textos: combinações de pedaços, em dias de hoje diferentes
const Q = ['', 'amanhã', 'hoje', 'depois de amanhã', 'sexta', 'na segunda', 'terça que vem', 'próxima quarta', 'dom', 'dia 5', 'no dia 31', '10/01', '3/2/2027', '10/01/28', '5 de janeiro', '7 mar 2028', '1o de maio', '5 a 12 de janeiro', '28 de dezembro a 3 de janeiro', '20/12 a 04/01', 'de 5 a 9/2', 'daqui a duas semanas', 'em 3 dias', 'toda segunda', 'todos os sábados', 'todo dia', 'dias úteis', 'todo mês dia 10', 'mensal', 'todo ano', 'semanal', '31/02', '45 de março', 'todas as sextas-feiras'], HR = ['', '15h', '9h30', 'às 9', 'as 21:15', 'das 9h às 11h', 'das 9 às 11', '14h-16h', '10-11h', 'meio-dia', 'à meia-noite', '22h às 2h', '9h por 2h', '15h por 45 min', '23h por 3 horas', 'dia inteiro', 'o dia todo', 'a partir das 19', '25h', '24h', '8 horas'], T = ['dentista', 'Jantar com a Júlia', 'reunião', 'Viagem', 'cinema', 'show', 'niver da mãe', 'corrida', 'mercado', 'pagar aluguel', 'entregar o relatório', 'pacote', 'ligar para a oficina', 'Conversa sobre o app 2', '', 'aula em casa', 'ÁGUA e pão', 'curso, na faculdade'];
const hojes = ['2026-12-29', '2027-02-28', '2028-02-29', '2026-05-03', '2026-08-31']; sai.entende = [];
for (let i = 0; i < parte(4000); i++) { ENT.HOJE = um(hojes); const p = [um(T), um(Q), um(HR)]; for (let j = 2; j > 0; j--) { const k = ate(j + 1); [p[j], p[k]] = [p[k], p[j]]; } const t = p.filter(Boolean).join(um([' ', ' ', ', '])), r = CAL.entende(t, um([null, '2027-01-04'])), b = null; const r2 = CAL.entende(t, b); void r; sai.entende.push([ENT.HOJE, t, [r2.titulo, r2.d || null, r2.df || null, r2.h || null, r2.hf || null, !!r2.dia, r2.tipo || null, r2.rep || null, r2.marcas]]); }
ENT.HOJE = '2026-12-29'; sai.leHora = ['9', '930', '9h30', '9:5', '25', '2430', '24h', 'meio-dia', 'Meia noite', '', 'x', '1545', '07:05', '9 h', '12h7'].map((t) => [t, CAL.leHora(t)]);
// a loja: criar, mover, esticar, mudar, repetir, concluir, apagar e desfazer, sorteados
const resumo = (e) => e && [e.id, e.tipo, e.titulo, e.d, e.h || null, e.df || null, e.hf || null, e.ini, e.dur, e.cor, !!e.feito, e.ocor || null, e.perna || null, e.idade == null ? null : e.idade];
sai.loja = [];
for (let volta = 0; volta < parte(40); volta++) {
  const L = loja(), C = CAL.loja(L, null), passos = []; let desfaz = null; C.so('x'); C.so('x');
  for (const b of L.bases) C.liga(b.id, true); C.liga('fer', true);
  for (let i = 0; i < 40; i++) {
    const a = CAL.mais('2026-12-01', ate(60)), z = CAL.mais(a, um([0, 6, 41])), evs = C.entre(a, z).filter((e) => !e.fixo), e = um(evs), op = !e ? 'cria' : um(['cria', 'cria', 'move', 'move', 'move', 'estica', 'muda', 'repete', 'conclui', 'apaga', 'todos', 'desfaz', 'base', 'tipo']); let p;
    if (op === 'cria') { const tipo = um(CAL.ORDEM), h = R() < .6 ? H() : null, d = CAL.mais('2026-12-01', ate(60)); p = { tipo, titulo: 'E' + i, d, h, df: R() < .2 ? CAL.mais(d, 1 + ate(4)) : null, hf: h && R() < .4 ? H() : null, ev: tipo === 'viagem' ? { chega: '11:45', voltaChega: '21:40' } : tipo === 'aniversario' ? { nasceu: 1990 } : {}, base: um(['agenda', 'pessoas', 'zero']), cor: R() < .2 ? 'lilas' : null, rep: tipo !== 'viagem' && tipo !== 'aniversario' && R() < .35 ? um(['dia', 'util', 'semana', 'mes', 'ano']) : null }; if (p.hf && !p.df && p.hf <= p.h) p.hf = null; if (!h) p.hf = null; C.cria({ ...p, cor: p.cor || undefined, rep: p.rep || undefined }); C.ult = null; }
    else if (op === 'move') { const modo = ate(3); p = { d: CAL.mais('2026-12-01', ate(60)), modo, h: modo === 1 ? H() : null }; C.ult = null; C.move(e, p.d, modo === 0 ? undefined : p.h); }
    else if (op === 'estica') { if (e.dia) { passos.push(null); continue; } p = { fim: Math.min(1439, e.ini + 15 * (1 + ate(12))) }; C.ult = null; C.estica(e, p.fim); }
    else if (op === 'muda') { p = { titulo: 'M' + i, cor: um([null, 'coral', 'verde']), h: um([null, H()]) }; C.ult = null; C.muda(e, p); }
    else if (op === 'tipo') { p = { tipo: um(CAL.ORDEM) }; C.ult = null; C.muda(e, p); }
    else if (op === 'base') { p = { base: um(['agenda', 'pessoas', 'zero']) }; C.ult = null; C.muda(e, p); }
    else if (op === 'repete') { p = { q: e.perna || e.tipo === 'aniversario' ? '' : um(['', 'dia', 'util', 'semana', 'mes', 'ano']) }; C.repete(e, p.q); C.ult = null; }
    else if (op === 'conclui') { C.ult = null; C.conclui(e); }
    else if (op === 'apaga') { C.ult = null; desfaz = C.apaga(e); }
    else if (op === 'todos') { if (C.ult) { const u = C.ult; C.ult = null; u.faz(); C.ult = null; } desfaz = null; }
    else if (op === 'desfaz') { if (desfaz) desfaz(); desfaz = null; C.ult = null; }
    if (op !== 'apaga' && op !== 'desfaz') desfaz = op === 'cria' ? null : null;
    const id = e ? e.id : null, x = id && C.ev(id); passos.push([op, id, p || null, a, z, C.entre(a, z).map(resumo), resumo(x) || null, C.pendentes().map((y) => y.id), (C.proximo() || {}).id || null]);
  }
  sai.loja.push(passos);
}
sai.colunas = Array.from({ length: 200 }, () => { const evs = Array.from({ length: 1 + ate(9) }, (_, i) => ({ id: 'e' + i, ini: ate(40) * 15, dur: ate(12) * 15 })); return [evs.map((e) => [e.id, e.ini, e.dur]), [...CAL.colunas(evs)].map(([k, v]) => [k, v.col, v.de])]; });
process.stdout.write(JSON.stringify(sai));
