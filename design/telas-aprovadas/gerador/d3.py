from base import *
from cel import topo,redondo,tela_cel
from d2 import grande,CAPS,at4
# ---- desenhos dos aparelhos, com o próprio app na tela
def tela_mini(x,y,w,h,cel=False):
    p=[('#5b97ee','#8fb7f3'),('#ee78a6','#f8b9d0'),('#efb91f','#ffd96a'),('#9d7fdc','#cdb9f6'),('#2cada8','#8adfd7'),('#ec6655','#ffa898')]
    c=2 if cel else 3;o='';lx=x+(0 if cel else w*.24);lw=w-(0 if cel else w*.24);tw=lw/(c+.8)
    for i in range(6 if not cel else 6):
        cx=lx+lw*(i%c+.5)/c-tw*.38;cy=y+h*(.3 if cel else .26)+(i//c)*(tw*(1.05 if cel else .95));o+=f'<rect x="{cx:.1f}" y="{cy:.1f}" width="{tw*.76:.1f}" height="{tw*.56:.1f}" rx="{tw*.12:.1f}" fill="{p[i][0]}"/><rect x="{cx:.1f}" y="{cy+tw*.14:.1f}" width="{tw*.76:.1f}" height="{tw*.44:.1f}" rx="{tw*.12:.1f}" fill="{p[i][1]}"/>'
    s='' if cel else ''.join(f'<rect x="{x+w*.04:.1f}" y="{y+h*(.24+.11*i):.1f}" width="{w*.15:.1f}" height="{h*.05:.1f}" rx="2" fill="rgba(22,24,29,{.28 if i==0 else .13})"/>' for i in range(4))
    return s+f'<rect x="{x+w*(.08 if cel else .04):.1f}" y="{y+h*(.13 if cel else .08):.1f}" width="{w*(.42 if cel else .2):.1f}" height="{h*(.04 if cel else .06):.1f}" rx="2" fill="rgba(22,24,29,.45)"/>'+o
def gr(i):return f'<defs><linearGradient id="{i}" x1="0" y1="0" x2="1" y2="1"><stop stop-color="#f6ecd2"/><stop offset=".45" stop-color="#eef0f6"/><stop offset="1" stop-color="#d9d3f1"/></linearGradient></defs>'
def note(w,i='gn',cor=None,vazio=False):
    m='' if vazio else tela_mini(38,22,164,100)
    return f'<svg aria-hidden="true" width="{w}" height="{round(w*.67)}" viewBox="0 0 240 160">{gr(i)}<ellipse cx="120" cy="150" rx="104" ry="7" fill="rgba(30,34,50,.13)"/><rect x="30" y="14" width="180" height="116" rx="11" fill="#23262e"/><rect x="37" y="21" width="166" height="102" rx="5" fill="{"#8b93a5" if vazio else f"url(#{i})"}"/>{m}<path d="M12 130h216v5a9 9 0 0 1-9 9H21a9 9 0 0 1-9-9z" fill="#c9cdd6"/><path d="M12 130h216v3H12z" fill="#eceef2"/><path d="M98 130h44a5 5 0 0 1-5 4h-34a5 5 0 0 1-5-4z" fill="#a7abb5"/></svg>'
def fone(h,i='gf'):
    return f'<svg aria-hidden="true" width="{round(h*.56)}" height="{h}" viewBox="0 0 90 160">{gr(i)}<ellipse cx="45" cy="153" rx="34" ry="5" fill="rgba(30,34,50,.13)"/><rect x="9" y="4" width="72" height="146" rx="14" fill="#23262e"/><rect x="13" y="8" width="64" height="138" rx="10.500" fill="url(#{i})"/>{tela_mini(15,12,60,130,True)}<circle cx="45" cy="14" r="2.300" fill="#23262e"/><rect x="20" y="130" width="50" height="10" rx="5" fill="rgba(255,255,255,.85)"/></svg>'
# ---- peças
def linha(i,n,dir_,sub='',cel=False,ult=False):
    return f'<div style="display:flex;align-items:center;gap:16px;min-height:{68 if cel else 66}px;{"" if ult else f"border-bottom:1px solid {LIN}"}">{i}<span style="flex:1;min-width:0;display:flex;flex-direction:column;gap:2px"><span style="font-size:15px;font-weight:600">{n}</span>{f"""<span style="font-size:13px;color:{SEC}">{sub}</span>""" if sub else ""}</span>{dir_}</div>'
def cx(c,st=''):return f'<section style="padding:4px 20px;border-radius:24px;background:rgba(255,255,255,.62);box-shadow:inset 0 0 0 1px #fff,0 2px 10px rgba(30,34,50,.06);{st}">{c}</section>'
def tt(t,d=''):return f'<div style="display:flex;align-items:center;justify-content:space-between;min-height:44px"><h1 style="margin:0;font-size:26px;font-weight:800;letter-spacing:-.02em">{t}</h1>{d}</div>'
def st(t):return f'<h2 style="margin:6px 0 -6px 4px;font-size:18px;font-weight:700">{t}</h2>'
def seg(chave,ops,cel=False):
    b=''.join(f'<button type="button" aria-label="{r}" title="{r}" aria-pressed="{{{{{chave}{i}.on}}}}" onClick="{{{{{chave}{i}.vai}}}}" class="pr" style="{"flex:1;" if cel else ""}min-width:{44 if not r2 else 0}px;height:{44 if cel else 36}px;padding:0 {10 if not r2 else 14}px;border:0;border-radius:99px;background:{{{{{chave}{i}.bg}}}};box-shadow:{{{{{chave}{i}.sb}}}};color:{INK};font:600 14px {FONT};display:grid;place-items:center">{ico or r2}</button>' for i,(r,r2,ico) in enumerate(ops))
    return f'<div style="display:flex;gap:2px;padding:4px;border-radius:99px;background:rgba(22,24,29,.07);{"width:100%;box-sizing:border-box;" if cel else ""}">{b}</div>'
def efeitos(cel=False):
    def j(k,leve,n):
        w,h=(140,92) if cel else (210,128)
        mancha='' if leve else '<circle cx="24" cy="20" r="40" fill="rgba(239,185,31,.35)"/><circle cx="190" cy="16" r="52" fill="rgba(157,127,220,.4)"/><circle cx="14" cy="116" r="46" fill="rgba(236,102,85,.38)"/><circle cx="196" cy="122" r="50" fill="rgba(44,173,168,.35)"/>'
        pas=''.join(f'<path d="M{x} 52a4 4 0 0 1 4-4h11l5 5h15a4 4 0 0 1 4 4v24h-39z" fill="{a}"/><rect x="{x-2}" y="60" width="43" height="29" rx="5" fill="{b}" {"" if leve else "fill-opacity=%s.75%s"%(chr(34),chr(34))}/>' for x,a,b in [(36,'#5b97ee','#aaccff'),(86,'#ee78a6','#ffb2ce'),(136,'#efb91f','#ffd96a')])
        bl=f'filter:blur({0 if leve else 14}px)'
        return f'<button type="button" class="pr" aria-pressed="{{{{{k}.on}}}}" onClick="{{{{{k}.vai}}}}" style="flex:1;min-width:0;padding:0;border:0;background:none;color:{INK};font:600 15px {FONT};display:flex;flex-direction:column;align-items:center;gap:10px"><span style="position:relative;display:block;width:100%;height:{h}px;border-radius:18px;overflow:hidden;background:#e8e9ed;box-shadow:{{{{{k}.anel}}}};transition:box-shadow .25s"><svg aria-hidden="true" viewBox="0 0 210 128" preserveAspectRatio="xMidYMid slice" style="position:absolute;inset:0;width:100%;height:100%"><g style="{bl}">{mancha}</g><rect x="16" y="26" width="200" height="110" rx="14" fill="{"#fbfbfc" if leve else "rgba(255,255,255,.62)"}"/>{pas}</svg></span>{n}</button>'
    return f'<div style="display:flex;gap:{14 if cel else 20}px;padding:16px 0">{j("ef0",False,"Completos")}{j("ef1",True,"Leves")}</div>'
SECS=du
ab=[('Arquivos','',du('arquivos',22)),('Anotações','',du('anotacoes',22)),('Entretenimento','',du('entretenimento',22)),('Calendário','',du('calendario',22))]
def geral(cel=False):
    if cel: return cx(linha(du('geral',26),'Tela inicial','',cel=True,ult=True)+seg('ab',ab,True)+'<div style="height:14px"></div>')+st('Efeitos')+cx(efeitos(True),'padding:0 16px')
    return cx(linha(du('geral',26),'Tela inicial',seg('ab',ab))+linha(du('pc',26),'Abrir com o Windows',liga('t1','Abrir com o Windows',''))+linha(du('envios',26),'Continuar enviando com a janela fechada',liga('t2','Continuar enviando',''),ult=True))+st('Efeitos')+cx(efeitos(),'padding:4px 20px')
def neste(cel=False):
    nome='celular' if cel else 'PC'
    p=[('{{vistos}}','Mais vistos','rgba(91,151,238,1)'),('4,6','Sempre aqui','#6446b8'),('2,6','Miniaturas','#f5a3c1')]
    leg=''.join(f'<span style="display:flex;align-items:center;gap:8px;font-size:13px;color:{SEC}"><span style="width:10px;height:10px;border-radius:4px;background:{c}"></span>{n} <b style="color:{INK};font-weight:700">{v} GB</b></span>' for v,n,c in p)
    barra=f'<div style="position:relative;height:44px;display:flex;align-items:center"><div style="position:relative;width:100%;height:22px;border-radius:99px;background:rgba(22,24,29,.08);overflow:hidden;display:flex;gap:2px"><span style="width:{{{{w1}}}};background:#5b97ee;transition:width .4s cubic-bezier(.25,1,.5,1)"></span><span style="width:{{{{w2}}}};background:#6446b8;transition:width .4s cubic-bezier(.25,1,.5,1)"></span><span style="width:{{{{w3}}}};background:#f5a3c1;transition:width .4s cubic-bezier(.25,1,.5,1)"></span></div></div>'
    lim=f'<input type="range" min="10" max="{64 if cel else 100}" step="1" value="{{{{lim}}}}" onInput="{{{{poeLim}}}}" onChange="{{{{poeLim}}}}" aria-label="Limite em GB" style="width:100%;height:44px;margin:0;accent-color:{INK}">'
    r=lambda k,i,n,s:linha(i,n,liga(k,n+' sempre aqui',''),s,cel)
    fx=r('p1',mini(('#c98d0a','#ffd96a'),32),'Faculdade','1,2 GB')+r('p2',mini(('#17807b','#8adfd7'),32),'Viagens','3,4 GB')+linha(mini(('#2f63c6','#8fb7f3'),32),'Documentos',liga('p3','Documentos sempre aqui',''),'820 MB',cel,True)
    return cx(f'<div style="padding:16px 0 18px;display:flex;flex-direction:column;gap:6px"><div style="display:flex;align-items:flex-end;justify-content:space-between"><div style="display:flex;align-items:baseline;gap:6px">{grande("{{usado}}","GB")}<span style="font-size:14px;font-weight:600;color:{SEC}">de {{{{lim}}}} GB</span></div>{bt("Limpar",None,"height:44px",False,"onClick=\"{{limpa}}\" disabled=\"{{limpo}}\"")}</div>{barra}<div style="display:flex;flex-wrap:wrap;gap:8px 20px">{leg}</div></div><div style="border-top:1px solid {LIN};padding:10px 0;display:flex;align-items:center;gap:16px"><span style="font-size:15px;font-weight:600">Limite</span>{lim}<b style="font-size:15px;font-weight:700;white-space:nowrap;min-width:52px;text-align:right;font-variant-numeric:tabular-nums">{{{{lim}}}} GB</b></div>')+st('Sempre neste '+nome)+cx(fx)
def avisos(cel=False):
    L=[('a1','calendario','Eventos e lembretes'),('a2','entretenimento','Lançamentos'),('a3','envios','Envios terminados'),('a4','atualizacao','Atualizações')]
    return cx(''.join(linha(du(i,26),n,liga(k,n,''),'',cel,k=='a4') for k,i,n in L))+cx(linha(ic('relogio',24,1.8,SEC),'Silêncio',liga('a5','Silêncio',''),'22h às 7h',cel,True))
def nuv(cel=False):
    f=lambda n,v,u=False:f'<div style="display:flex;align-items:baseline;justify-content:space-between;gap:16px;padding:15px 0;{"" if u else f"border-bottom:1px solid {LIN}"};font-size:15px"><span style="color:{SEC}">{n}</span><b style="font-weight:600;text-align:right">{v}</b></div>'
    d='Cel' if cel else ''
    sai=bt("Sair deste "+("celular" if cel else "PC"),"sai",f"color:{VERM};align-self:{'stretch' if cel else 'flex-start'};height:48px",False,f'href="{"CelEntrar" if cel else "Main"}.dc.html"',"a")
    return cx(f'<div style="display:flex;align-items:center;gap:22px;padding:22px 4px">{servidor(84 if not cel else 64)}<span style="display:flex;flex-direction:column;gap:4px"><b style="font-size:20px;font-weight:800;letter-spacing:-.01em">Notebook de casa</b><span style="font-size:14px;font-weight:700;color:#1f7a57">Conectado</span></span></div>')+cx(f('Endereço','casa.exemplo.ts.net')+f('Usuário','usuario')+f('Versão do servidor','0.6.0')+f('Espaço usado','246 de 512 GB',True))+sai
def disp(cel=False):
    def card(k,art,n,q,este=False):
        s=f'<span style="font-size:12px;font-weight:700;color:{INK};background:rgba(157,127,220,.24);border-radius:99px;padding:3px 11px">Este {"celular" if cel else "PC"}</span>' if este else bt('Desconectar',None,f'height:44px;color:{VERM};font-size:13px;padding:0 16px',False,f'onClick="{{{{{k}.pede}}}}"')
        q2=f'<span style="display:flex;align-items:center;gap:7px;font-size:13px;color:{SEC}">{q}</span>'
        if cel: return f'<sc-if value="{{{{{k}.tem}}}}" hint-placeholder-val="{{{{true}}}}">{cx(f"""<div style="display:flex;align-items:center;gap:16px;min-height:132px"><span style="flex:none;width:96px;display:grid;place-items:center">{art}</span><span style="flex:1;min-width:0;display:flex;flex-direction:column;align-items:flex-start;gap:6px"><b style="font-size:16px;font-weight:700">{n}</b>{q2}{s}</span></div>""","padding:6px 14px")}</sc-if>'
        return f'<sc-if value="{{{{{k}.tem}}}}" hint-placeholder-val="{{{{true}}}}"><section class="surge" style="box-sizing:border-box;padding:24px 18px 20px;border-radius:26px;background:rgba(255,255,255,.62);box-shadow:inset 0 0 0 1px #fff,0 2px 10px rgba(30,34,50,.06);display:flex;flex-direction:column;align-items:center;gap:8px;text-align:center"><span style="height:158px;display:flex;align-items:flex-end;margin-bottom:10px">{art}</span><b style="font-size:17px;font-weight:700">{n}</b>{q2}<span style="height:48px;margin-top:6px;display:flex;align-items:center">{s}</span></section></sc-if>'
    ag=f'<span style="width:8px;height:8px;border-radius:50%;background:{VERDE}"></span>'
    a=card('d1',note(96 if cel else 222),'Galaxy Book3 360',ag+'Agora',not cel);b=card('d2',fone(120 if cel else 156),'Galaxy S23',ag+('Agora' if cel else 'Há 3 minutos'),cel);c=card('d3',note(96 if cel else 222,'g3',vazio=True),'PC da faculdade','Há 12 dias')
    if cel: return b+a+c
    return f'<div style="display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:16px">{a}{b}{c}</div>'
def perg(cel=False):
    return f'<sc-if value="{{{{perg}}}}" hint-placeholder-val="{{{{false}}}}"><div class="surge" style="position:absolute;inset:0;z-index:60;display:flex;align-items:{"flex-end" if cel else "center"};justify-content:center;padding:{12 if cel else 0}px;background:rgba(226,228,236,.46);backdrop-filter:blur(14px)"><div role="alertdialog" aria-label="Desconectar" class="{"sobe" if cel else "nasce"}" style="width:{"100%" if cel else "400px"};box-sizing:border-box;padding:26px;border-radius:28px;background:rgba(255,255,255,.92);border:1px solid #fff;box-shadow:0 24px 60px rgba(20,24,50,.2);display:flex;flex-direction:column;align-items:center;gap:8px;text-align:center"><sc-if value="{{{{pFone}}}}" hint-placeholder-val="{{{{true}}}}">{fone(120,"g5")}</sc-if><sc-if value="{{{{pNote}}}}" hint-placeholder-val="{{{{false}}}}">{note(150,"g6",vazio=True)}</sc-if><h2 style="margin:10px 0 0;font-size:20px;font-weight:800;letter-spacing:-.01em">Desconectar {{{{pNome}}}}?</h2><p style="margin:0 0 14px;font-size:14px;line-height:1.450;color:{SEC}">Para entrar de novo, vai precisar da senha.</p><div style="display:grid;grid-template-columns:1fr 1fr;gap:10px;width:100%">{bt("Cancelar",None,"padding:0;height:48px",False,"onClick=\"{{naoTira}}\"")}{bt("Desconectar",None,f"padding:0;height:48px;background:{VERM}",True,"onClick=\"{{tira}}\"")}</div></div></div></sc-if>'
def atual(cel=False):
    nov=[('arquivos','Pastas abrem mais rápido'),('envios','Envio continua depois de reiniciar'),('calendario','Feriados no Calendário')]
    ln=''.join(linha(du(i,26),n,'',cel=cel,ult=i=='calendario') for i,n in nov)
    t=132 if cel else 148
    anel=f'<div style="position:relative;width:{t}px;height:{t}px;flex:none;display:grid;place-items:center"><svg aria-hidden="true" width="{t}" height="{t}" viewBox="0 0 148 148" style="position:absolute;inset:0;transform:rotate(-90deg)"><circle cx="74" cy="74" r="67" fill="rgba(255,255,255,.7)" stroke="rgba(22,24,29,.08)" stroke-width="9"/><circle cx="74" cy="74" r="67" fill="none" stroke="{{{{corAnel}}}}" stroke-width="9" stroke-linecap="round" stroke-dasharray="421" stroke-dashoffset="{{{{traco}}}}" style="transition:stroke-dashoffset .3s linear,stroke .3s"/></svg><span style="position:relative;display:flex;flex-direction:column;align-items:center"><span style="font-size:38px;font-weight:800;letter-spacing:-.03em;line-height:1">{{{{numero}}}}</span><span style="margin-top:4px;font-size:12px;font-weight:600;color:{SEC}">{{{{subAnel}}}}</span></span></div>'
    b=f'<button type="button" class="pr" onClick="{{{{atualiza}}}}" style="height:48px;{"width:100%;" if cel else ""}padding:0 26px;border:0;border-radius:99px;background:{{{{corBt}}}};color:{{{{tintaBt}}}};font:600 15px {FONT};display:flex;align-items:center;justify-content:center;gap:9px">{{{{rotBt}}}}</button>'
    al='flex-direction:column;text-align:center;align-items:center' if cel else 'align-items:center'
    return cx(f'<div style="display:flex;{al};gap:{20 if cel else 30}px;padding:22px 6px">{anel}<div style="flex:1;display:flex;flex-direction:column;align-items:{"center" if cel else "flex-start"};gap:4px;{"width:100%" if cel else ""}"><h2 style="margin:0;font-size:22px;font-weight:800;letter-spacing:-.02em">{{{{tit}}}}</h2><span style="font-size:14px;color:{SEC};margin-bottom:14px">{{{{sub}}}}</span>{b}</div></div>')+st('{{titNov}}')+cx(ln)+cx(linha(du('atualizacao',26),'Atualizar sozinho',liga('u1','Atualizar sozinho',''),cel=cel,ult=True))
JA='''state = { sec: this.props.secao ?? 'geral', ab: 0, ef: 0, lim: %d, limpo: false, l: { t1: true, t2: true, p1: true, p2: true, p3: false, a1: true, a2: true, a3: false, a4: true, a5: true, u1: false, wf: true, c0: true, c1: true, c2: false, c3: false }, sem: [], perg: this.props.pergunta ? 'd2' : null, at: this.props.versao === 'pronta' ? 2 : this.props.versao === 'dia' ? 3 : 0, pct: 0 };
componentWillUnmount() { clearInterval(this.t); }
renderVals() {
  const s = this.state, E = '%s', r = { ...s }, n1 = (x) => x.toFixed(1).replace('.', ',');
  for (const k in s.l) r[k] = { on: s.l[k], bg: s.l[k] ? '#16181d' : 'rgba(22,24,29,.24)', x: s.l[k] ? '20px' : '0px', vai: () => this.setState({ l: { ...s.l, [k]: !s.l[k] } }) };
  for (const [k, q] of [['ab', 4], ['ef', 2]]) for (let i = 0; i < q; i++) { const on = s[k] === i; r[k + i] = { on, bg: on ? '#fff' : 'transparent', sb: on ? '0 2px 8px rgba(30,34,50,.14)' : 'none', anel: on ? 'inset 0 0 0 0 transparent,0 0 0 3px #16181d' : '0 0 0 1px rgba(22,24,29,.1)', vai: () => this.setState({ [k]: i }) }; }
  for (const k of ['geral', 'neste', 'avisos', 'disp', 'atual', 'nuv']) { r['e_' + k] = s.sec === k; r['b_' + k] = s.sec === k ? 'background:rgba(255,255,255,.72);box-shadow:inset 0 0 0 1px #fff,0 2px 8px rgba(30,34,50,.1)' : ''; r['f_' + k] = s.sec === k ? 'rgba(255,255,255,.72)' : 'transparent'; r['s_' + k] = s.sec === k ? 'inset 0 0 0 1px #fff,0 2px 8px rgba(30,34,50,.1)' : 'none'; r['v_' + k] = () => this.setState({ sec: k }); }
  const v = s.limpo ? 0 : Math.min(11.2, s.lim - 7.2); Object.assign(r, { vistos: n1(v), usado: n1(v + 7.2), w1: v / s.lim * 100 + '%%', w2: 4.6 / s.lim * 100 + '%%', w3: 2.6 / s.lim * 100 + '%%', poeLim: (e) => this.setState({ lim: +e.target.value }), limpa: () => this.setState({ limpo: true }) });
  const nm = { d1: 'Galaxy Book3 360', d2: 'Galaxy S23', d3: 'PC da faculdade' }; for (const k in nm) r[k] = { tem: !s.sem.includes(k), pede: () => this.setState({ perg: k }) };
  Object.assign(r, { perg: !!s.perg, pNome: nm[s.perg] || '', pFone: s.perg === 'd2', pNote: !!s.perg && s.perg !== 'd2', naoTira: () => this.setState({ perg: null }), tira: () => this.setState({ sem: [...s.sem, s.perg], perg: null }) });
  const A = s.at, D = A === 3; Object.assign(r, { numero: A === 1 ? s.pct + '%%' : '1.2', subAnel: A === 1 ? '1.2' : D ? 'instalada' : 'nova', traco: String(421 - 421 * (A === 0 ? 0 : A === 1 ? s.pct / 100 : 1)), corAnel: A > 1 ? '#4bb08a' : '#16181d', tit: ['Versão 1.2', 'Baixando', 'Pronta para instalar', 'Tudo em dia'][A], sub: ['64 MB', Math.round(64 * s.pct / 100) + ' de 64 MB', E, 'Versão 1.2'][A], rotBt: ['Baixar', 'Cancelar', '%s', 'Procurar de novo'][A], corBt: A === 1 || D ? 'rgba(22,24,29,.07)' : '#16181d', tintaBt: A === 1 || D ? '#16181d' : '#fff', titNov: 'Novidades',
    atualiza: () => { clearInterval(this.t); if (A === 0) { this.setState({ at: 1, pct: 0 }); this.t = setInterval(() => this.setState((q) => { if (q.pct >= 100) { clearInterval(this.t); return { at: 2 }; } return { pct: Math.min(100, q.pct + 5) }; }), 180); } else this.setState({ at: [0, 0, 3, 0][A], pct: 0 }); } });
  return r;
}'''
EA={"secao":{"editor":"enum","options":["geral","neste","avisos","disp","atual","nuv"],"default":"geral"},"versao":{"editor":"enum","options":["nova","pronta","dia"],"default":"nova"},"pergunta":{"editor":"boolean","default":False}}
SX=[('geral','Geral','geral',geral),('neste','Neste PC','pc',neste),('avisos','Avisos','avisos',avisos),('disp','Aparelhos','dispositivos',disp),('atual','Atualização','atualizacao',atual),('nuv','Servidor','servidor',nuv)]
nav='<div style="height:1px;flex:none;margin:12px;background:rgba(22,24,29,.12)"></div>'+''.join(f'<button type="button" class="sl" aria-current="{{{{e_{k}}}}}" onClick="{{{{v_{k}}}}}" style="display:flex;align-items:center;gap:10px;flex:none;width:100%;box-sizing:border-box;height:36px;padding:0 12px;border:0;border-radius:12px;background:{{{{f_{k}}}}};box-shadow:{{{{s_{k}}}}};text-align:left;color:{INK};font:15px {FONT}">{du(i,22)}<span style="flex:1">{n}</span></button>' for k,n,i,_ in SX)
pn='<div style="flex:1;min-height:0;overflow:auto;padding:22px 40px 40px">'+''.join(f'<sc-if value="{{{{e_{k}}}}}" hint-placeholder-val="{{{{{"true" if k=="geral" else "false"}}}}}"><div class="surge" style="max-width:{920 if k=="disp" else 720}px;margin:0 auto;display:flex;flex-direction:column;gap:18px">{tt(n)}{fn()}</div></sc-if>' for k,n,i,fn in SX)+'</div>'
salva('Ajustes','Ajustes',tela('Ajustes',du('ajustes',20),None,'',lado('ajustes',nav,novo=True),pn,perg()),JA%(40,'O app fecha e volta sozinho','Reiniciar'),props=EA)
for n,t,a in [('AjustesNestePC','Ajustes: neste PC','secao="neste"'),('AjustesAvisos','Ajustes: avisos','secao="avisos"'),('AjustesServidor','Ajustes: servidor','secao="nuv"'),('Dispositivos','Aparelhos conectados','secao="disp"'),('DispositivosDesconectar','Desconectar um aparelho','secao="disp" pergunta="sim"'),('Atualizacao','Atualização nova','secao="atual"'),('AtualizacaoPronta','Atualização pronta','secao="atual" versao="pronta"')]: copia(n,t,'Ajustes',a)
# ---- celular: uma tela por assunto
JC2=JA%(20,'O Android vai pedir para instalar','Instalar')
def camera():
    al=[('c1','Câmera','1.204 fotos',3),('c2','Capturas de tela','312 fotos',8),('c3','WhatsApp','2.874 fotos',6)]
    return cx(linha(du('camera',28),'Enviar fotos sozinho',liga('c0','Enviar fotos sozinho',''),'',True)+linha(wifi(26,SEC,'0'),'Só no Wi-Fi',liga('wf','Só no Wi-Fi',''),'',True,True))+st('Álbuns')+cx(''.join(linha(foto(f,46,12),n,liga(k,n,''),q,True,k=='c3') for k,n,q,f in al))
vai=f'<span style="color:{SEC};display:flex">{ic("vai",20)}</span>'
def men():
    L=[('camera','Fotos da câmera','Câmera, só no Wi-Fi','CelCamera'),('celular','Neste celular','18,4 de 20 GB','CelNesteCelular'),('avisos','Avisos','','CelAvisos'),('geral','Tela inicial e efeitos','','CelGeral'),('dispositivos','Aparelhos','3 aparelhos','CelDispositivos'),('atualizacao','Atualização','Versão 1.2','CelAtualizacao'),('servidor','Servidor','Notebook de casa','CelContaServidor')]
    return cx(''.join(f'<a href="{h}.dc.html" style="display:block;text-decoration:none">{linha(du(i,28),n,(f"""<span aria-label="Nova" role="img" style="width:9px;height:9px;border-radius:50%;background:#2f63c6"></span>""" if i=="atualizacao" else "")+vai,s,True,i=="servidor")}</a>' for i,n,s,h in L),'padding:4px 18px')
def cel(n,t,tit,corpo,volta='CelAjustes',cima='',p=None):
    salva(n,t,tela_cel(topo(tit,volta=volta),corpo,cima),JC2,360,780,p)
cel('CelAjustes','Ajustes no celular','Ajustes',men(),'CelServidor')
cel('CelCamera','Fotos da câmera','Fotos',camera())
cel('CelNesteCelular','Neste celular','Neste celular',neste(True))
cel('CelAvisos','Avisos no celular','Avisos',avisos(True))
cel('CelGeral','Tela inicial e efeitos no celular','Geral',geral(True))
cel('CelDispositivos','Aparelhos no celular','Aparelhos',disp(True),cima=perg(True))
cel('CelAtualizacao','Atualização no celular','Atualização',atual(True),p={"versao":EA["versao"]})
cel('CelContaServidor','Servidor no celular','Servidor',nuv(True))
