import json,os,re,sys
S=os.environ['S'];sys.path.insert(0,S+'/t')
from cl import P
OUT=S+'/out/project/'

F=lambda n:f'../fotos/{n}.svg'
FONT='Figtree,sans-serif'
INK='#16181d';SEC='#575d69';VERDE='#4bb08a';VERM='#a5261e';LIN='rgba(22,24,29,.08)'
BPC=re.search(r'background: (.*?rgb\(232, 233, 237\))',P['root']).group(1).replace(' ','').replace('at0%','at 0%').replace('at12%','at 12%').replace('at100%','at 100%').replace('at56%','at 56%')
BPC=re.sub(r'gradient\((\d+px)(\d+px)at (\d+%)(\d+%),',r'gradient(\1 \2 at \3 \4,',BPC.replace('at 0%','at 0%'));BPC=re.sub(r'\),transparent70%',r'),transparent 70%',BPC)
BCEL='radial-gradient(320px 300px at 0% 100%,rgba(236,102,85,.3),transparent 70%),radial-gradient(280px 320px at 0% 40%,rgba(91,151,238,.28),transparent 70%),radial-gradient(360px 260px at 8% 0%,rgba(239,185,31,.28),transparent 70%),radial-gradient(380px 260px at 100% 0%,rgba(157,127,220,.3),transparent 70%),radial-gradient(360px 420px at 100% 100%,rgba(44,173,168,.26),transparent 70%),radial-gradient(300px 320px at 70% 52%,rgba(238,120,166,.14),transparent 70%),#e8e9ed'
VIDRO='background:rgba(255,255,255,.78);backdrop-filter:blur(24px) saturate(1.5);border:1px solid rgba(255,255,255,.9);box-shadow:0 8px 24px rgba(30,34,50,.12)'
# ícones de traço
TR={'mais':'<path d="M12 5v14M5 12h14"/>','volta':'<path d="M15 5l-7 7 7 7"/>','vai':'<path d="M9 5l7 7-7 7"/>','busca':'<circle cx="11" cy="11" r="6.5"/><path d="M16 16l4.500 4.500"/>','x':'<path d="M6.500 6.500l11 11M17.500 6.500l-11 11"/>','pausa':'<path d="M9 6v12M15 6v12"/>','toca':'<path d="M8.500 5.500l9.500 6.500-9.500 6.500z"/>','certo':'<path d="M5 12.500l4.500 4.500L19 7.500"/>','desfaz':'<path d="M8.500 5L4.500 9l4 4M4.500 9H14a5.500 5.500 0 0 1 0 11h-3"/>','lixo':'<path d="M4.500 7h15M9.500 7V4.500h5V7M6.500 7l.8 12.500h9.400L17.500 7M10.200 10.500v5.500M13.800 10.500v5.500"/>','ordem':'<path d="M8 5v14M8 19l-3.500-3.500M8 19l3.500-3.500M16.500 19V5M16.500 5L13 8.500M16.500 5L20 8.500"/>','gira':'<path d="M19.500 12a7.500 7.500 0 1 1-2.300-5.400M19.500 4v4.500H15"/>','sobe':'<path d="M12 19V5.500M6 11.500l6-6 6 6"/>','desce':'<path d="M12 5v13.500M6 12.500l6 6 6-6"/>','nuvem':'<path d="M7.500 18.500a4.300 4.300 0 0 1-.5-8.500 5.500 5.500 0 0 1 10.600 1.200 3.700 3.700 0 0 1-.6 7.300z"/>','relogio':'<circle cx="12" cy="12" r="8"/><path d="M12 7.500V12l3 2"/>','olho':'<path d="M2.500 12S6 5.500 12 5.500 21.500 12 21.500 12 18 18.500 12 18.500 2.500 12 2.500 12z"/><circle cx="12" cy="12" r="3"/>','lapis':'<path d="M5 19l1-4.200L15.800 5l3.200 3.200L9.200 18z"/>','casa':'<path d="M4 10.500L12 4l8 6.500V20h-5.500v-5.500h-5V20H4z"/>','troca':'<path d="M5 8.500h13M14.500 5L18 8.500 14.500 12M19 15.500H6M9.500 12L6 15.500 9.500 19"/>','pasta':'<path d="M3.500 7a2 2 0 0 1 2-2h3.800l2 2.500h7.200a2 2 0 0 1 2 2v7.500a2 2 0 0 1-2 2h-13a2 2 0 0 1-2-2z"/>','sai':'<path d="M10 4.500H6a1.500 1.500 0 0 0-1.500 1.500v12A1.500 1.500 0 0 0 6 19.500h4M15 8l4 4-4 4M19 12H9.500"/>','alfinete':'<path d="M9 4h6l-.8 6 3.300 3.500h-11L9.800 10zM12 13.500V20"/>','min':'<path d="M6 12h12"/>','max':'<rect x="6.500" y="6.500" width="11" height="11" rx="2"/>','lado':'<rect x="3.500" y="5" width="17" height="14" rx="3"/><path d="M9.500 5v14"/>'}
def ic(n,t=18,w=1.9,c='currentColor',st=''):return f'<svg aria-hidden="true" width="{t}" height="{t}" viewBox="0 0 24 24" fill="none" stroke="{c}" stroke-width="{w}" stroke-linecap="round" stroke-linejoin="round" style="flex:none;{st}">{TR[n]}</svg>'
# ícones de dois tons, na linha dos quatro da barra
E_,C_='#22252d','#a7abb5'
DU={'arquivos':('<path d="M3 6a2 2 0 0 1 2-2h4.500l2 2.500H19a2 2 0 0 1 2 2V12H3z" fill="{e}"/><rect x="3" y="9.500" width="18" height="10.500" rx="2.800" fill="{c}"/>'),
'anotacoes':'<rect x="3.500" y="3" width="14" height="18" rx="3.200" fill="{c}"/><path d="M18 6.400a1.800 1.800 0 0 1 2.600 2.600l-7.700 7.700-3.600 1 1-3.600z" fill="{e}"/>',
'entretenimento':'<rect x="2.500" y="4.500" width="19" height="15" rx="4.500" fill="{c}"/><path d="M10 8.800v6.400l5.600-3.200z" fill="{e}"/>',
'calendario':'<rect x="3.500" y="4.500" width="17" height="16" rx="4" fill="{c}"/><path d="M7.500 4.500h9a4 4 0 0 1 4 4V10h-17V8.500a4 4 0 0 1 4-4z" fill="{e}"/><rect x="7.200" y="2.600" width="2" height="4" rx="1" fill="{e}"/><rect x="14.800" y="2.600" width="2" height="4" rx="1" fill="{e}"/><rect x="12.600" y="13" width="4.400" height="4.200" rx="1.400" fill="{e}"/>',
'envios':'<path d="M3 13.500h4.500a1.500 1.500 0 0 1 1.400 1c.4 1 1.600 1.700 3.100 1.700s2.700-.7 3.100-1.700a1.500 1.500 0 0 1 1.400-1H21V17a4 4 0 0 1-4 4H7a4 4 0 0 1-4-4z" fill="{c}"/><path d="M12 2.800a1.300 1.300 0 0 1 .9.400l3.700 3.700a1.200 1.200 0 0 1-1.700 1.700l-1.700-1.700v5.500a1.200 1.200 0 0 1-2.400 0V6.900L9.100 8.600a1.200 1.200 0 0 1-1.700-1.700l3.700-3.700a1.300 1.300 0 0 1 .9-.4z" fill="{e}"/>',
'lixeira':'<path d="M5.300 8.500h13.400l-.9 9.700a3 3 0 0 1-3 2.800H9.200a3 3 0 0 1-3-2.800z" fill="{c}"/><path d="M9 3.800A1.800 1.800 0 0 1 10.800 2.500h2.400A1.800 1.800 0 0 1 15 3.800l.3.900h3.500a1.500 1.500 0 0 1 0 3.300H5.200a1.500 1.500 0 0 1 0-3.300h3.500z" fill="{e}"/>',
'ajustes':'<rect x="2.500" y="5.800" width="19" height="3.400" rx="1.700" fill="{c}"/><rect x="2.500" y="14.800" width="19" height="3.400" rx="1.700" fill="{c}"/><circle cx="15.800" cy="7.500" r="3.600" fill="{e}"/><circle cx="8.200" cy="16.500" r="3.600" fill="{e}"/>',
'geral':'<rect x="3" y="3" width="8" height="8" rx="2.800" fill="{e}"/><rect x="13" y="3" width="8" height="8" rx="2.800" fill="{c}"/><rect x="3" y="13" width="8" height="8" rx="2.800" fill="{c}"/><rect x="13" y="13" width="8" height="8" rx="2.800" fill="{c}"/>',
'pc':'<rect x="4" y="4.500" width="16" height="11.500" rx="2.600" fill="{c}"/><rect x="1.800" y="16.500" width="20.400" height="3" rx="1.500" fill="{e}"/>',
'celular':'<rect x="6" y="2.500" width="12" height="19" rx="3.400" fill="{c}"/><rect x="9.800" y="17.600" width="4.400" height="1.700" rx=".85" fill="{e}"/>',
'dispositivos':'<rect x="2" y="4.500" width="15" height="11" rx="2.500" fill="{c}"/><rect x="1" y="16" width="12" height="2.800" rx="1.400" fill="{c}"/><rect x="14" y="8.500" width="8.500" height="12.500" rx="2.400" fill="{e}"/>',
'avisos':'<path d="M12 3a6 6 0 0 1 6 6v3.500l1.600 2.600a1.400 1.400 0 0 1-1.200 2.100H5.600a1.400 1.400 0 0 1-1.200-2.100L6 12.500V9a6 6 0 0 1 6-6z" fill="{c}"/><path d="M9.200 18.500h5.600a2.800 2.800 0 0 1-5.600 0z" fill="{e}"/>',
'atualizacao':'<circle cx="12" cy="12" r="9.500" fill="{c}"/><path d="M12 6.300a1.200 1.200 0 0 1 1.200 1.200v5.300l1.800-1.800a1.200 1.200 0 0 1 1.700 1.700l-3.800 3.800a1.300 1.300 0 0 1-1.800 0l-3.800-3.800A1.200 1.200 0 0 1 9 11l1.800 1.800V7.500A1.200 1.200 0 0 1 12 6.300z" fill="{e}"/>',
'servidor':'<rect x="3" y="3.500" width="18" height="7.600" rx="2.800" fill="{c}"/><rect x="3" y="12.900" width="18" height="7.600" rx="2.800" fill="{c}"/><circle cx="7.300" cy="7.300" r="1.500" fill="{e}"/><circle cx="7.300" cy="16.700" r="1.500" fill="{e}"/>',
'camera':'<path d="M3 9.500a3 3 0 0 1 3-3h1.700l1-1.700a1.600 1.600 0 0 1 1.400-.8h3.800a1.600 1.600 0 0 1 1.400.8l1 1.700H18a3 3 0 0 1 3 3v7.500a3 3 0 0 1-3 3H6a3 3 0 0 1-3-3z" fill="{c}"/><circle cx="12" cy="13" r="3.700" fill="{e}"/>'}
COR={'arquivos':('#2f63c6','#8fb7f3'),'anotacoes':('#6446b8','#bba6ec'),'entretenimento':('#c2356d','#f5a3c1')}
def du(n,t=22,cor=None):
    e,c=COR[cor] if cor else (E_,C_);return f'<svg aria-hidden="true" width="{t}" height="{t}" viewBox="0 0 24 24" style="flex:none">{DU[n].replace("{e}",e).replace("{c}",c)}</svg>'
def wifi(t,cor,corte):return f'<svg width="{t}" height="{t}" viewBox="0 0 24 24" fill="none" stroke-width="2.600" stroke-linecap="round" aria-hidden="true"><path d="M2.500 9.200a14 14 0 0 1 19 0" stroke="{cor}"/><path d="M5.600 12.600a9.400 9.400 0 0 1 12.800 0" stroke="{cor}"/><path d="M8.800 16a4.700 4.700 0 0 1 6.400 0" stroke="{cor}"/><circle cx="12" cy="19.600" r="1.600" fill="{cor}" stroke="none"/><path d="M4 4l16 16" stroke="#e0646a" stroke-width="2.600" opacity="{corte}"/></svg>'
def servidor(t=58,led=VERDE,cor=VERDE,corte='0',brilho='1',anim=''):
    k=t/58
    return f'<span aria-hidden="true" style="position:relative;display:block;flex:none;width:{t}px;height:{round(62*k)}px"><span style="position:absolute;left:0;top:0;width:58px;height:62px;transform:scale({k:.3f});transform-origin:0 0"><span style="position:absolute;left:-1px;bottom:-4px;width:60px;height:26px;border-radius:50%;background:radial-gradient(closest-side,rgba(75,176,138,.4),transparent);filter:blur(5px);opacity:{brilho};transition:opacity .5s"></span><span style="position:absolute;left:2px;top:10px;display:flex;filter:drop-shadow(0 3px 5px rgba(30,34,50,.12))"><svg width="48" height="48" viewBox="0 0 56 56"><rect x="4" y="5" width="48" height="21" rx="8" fill="rgba(255,255,255,.72)" stroke="#fff" stroke-width="1.500"/><rect x="4.750" y="5.750" width="46.500" height="19.500" rx="7.300" fill="none" stroke="rgba(22,24,29,.16)"/><rect x="4" y="30" width="48" height="21" rx="8" fill="rgba(255,255,255,.72)" stroke="#fff" stroke-width="1.500"/><rect x="4.750" y="30.750" width="46.500" height="19.500" rx="7.300" fill="none" stroke="rgba(22,24,29,.16)"/><circle class="{anim}" cx="16" cy="15.500" r="2.600" fill="{led}"/><circle class="{anim}" cx="16" cy="40.500" r="2.600" fill="{led}"/><rect x="26" y="13.500" width="19" height="4" rx="2" fill="rgba(22,24,29,.12)"/><rect x="26" y="38.500" width="19" height="4" rx="2" fill="rgba(22,24,29,.12)"/></svg></span><span style="position:absolute;right:-4px;top:0;width:24px;height:24px;border-radius:99px;display:flex;align-items:center;justify-content:center;background:rgba(255,255,255,.9);border:1px solid #fff;box-shadow:0 1px 4px rgba(30,34,50,.14)">{wifi(15,cor,corte)}</span></span></span>'
def papel(ext,t=30,cor='#5b97ee'):
    return f'<span aria-hidden="true" style="flex:none;width:{t}px;height:{t}px;border-radius:8px;background:#fff;box-shadow:0 1px 4px rgba(30,34,50,.14);display:grid;place-items:center"><svg width="{round(t*.6)}" height="{round(t*.6)}" viewBox="0 0 18 18"><rect x="1" y="1.500" width="8" height="3" rx="1.500" fill="{cor}"/><rect x="1" y="7" width="16" height="2" rx="1" fill="rgba(22,24,29,.2)"/><rect x="1" y="10.800" width="16" height="2" rx="1" fill="rgba(22,24,29,.2)"/><rect x="1" y="14.600" width="10" height="2" rx="1" fill="rgba(22,24,29,.2)"/></svg></span>'
def foto(n,t=30,r=8,st=''):return f'<img alt="" draggable="false" src="{F(n)}" style="width:{t}px;height:{t}px;flex:none;object-fit:cover;border-radius:{r}px;box-shadow:0 1px 4px rgba(30,34,50,.14);{st}">'
def mini(cor,t=30):return f'<span aria-hidden="true" style="flex:none;width:{t}px;height:{t}px;display:grid;place-items:center"><svg width="{t}" height="{t}" viewBox="0 0 24 24"><path d="M3 6a2 2 0 0 1 2-2h4.500l2 2.500H19a2 2 0 0 1 2 2V12H3z" fill="{cor[0]}"/><rect x="3" y="9.500" width="18" height="10.500" rx="2.800" fill="{cor[1]}"/></svg></span>'
PA={'azul':('#5b97ee','170,204,255'),'rosa':('#ee78a6','255,178,206'),'amar':('#efb91f','255,217,106'),'roxo':('#9d7fdc','208,187,250'),'agua':('#2cada8','138,223,215'),'coral':('#ec6655','255,168,152'),'cinza':('#c3c8d2','226,231,240'),'verde':('#35b27a','140,226,184')}
def pasta(nome,sub,cor,fs,t=150,st='',selo=None):
    c,r=PA[cor];k=t/220
    pap=''.join(f'<img class="fp fp{i+1}" alt="" draggable="false" src="{F(f)}" style="position:absolute;left:{x}px;top:{y}px;width:80px;height:96px;object-fit:cover;border:4px solid #fff;border-radius:8px;box-sizing:border-box;transform:rotate({a}deg);filter:drop-shadow(0 2px 4px rgba(20,24,40,.16))">' for i,(f,(x,y,a)) in enumerate(zip(fs,[(36,12,-8),(104,18,8),(70,4,-1)])))
    tras=f'<svg aria-hidden="true" width="220" height="176" viewBox="0 0 220 176" style="position:absolute;left:0;top:0"><path d="M24 34Q24 20 38 20H92C104 20 106 34 120 34H182Q196 34 196 48V152Q196 166 182 166H38Q24 166 24 152Z" fill="{c}"/></svg>'
    selo=selo or f'<span style="font-size:12px;color:{SEC};background:rgba(22,24,29,.07);border-radius:99px;padding:1px 10px">{sub}</span>'
    return f'<button type="button" class="fold" style="min-width:0;border:0;border-radius:16px;padding:8px 0;background:none;display:flex;flex-direction:column;align-items:center;gap:4px;font-family:{FONT};color:{INK};{st}"><span style="position:relative;display:block;width:{t}px;height:{round(176*k)}px"><span style="position:absolute;left:0;top:0;width:220px;height:176px;transform:scale({k:.4f});transform-origin:0 0;filter:drop-shadow(0 6px 8px rgba(30,34,50,.12))">{tras}{pap}<span class="ff"><span style="position:absolute;left:18px;top:50px;width:184px;height:120px;overflow:hidden;clip-path:path(&quot;M 0 14 Q 0 0 14 0 H 72 C 88 0 90 20 108 20 H 170 Q 184 20 184 34 V 106 Q 184 120 170 120 H 14 Q 0 120 0 106 Z&quot;);background:rgb({r})"><span style="position:absolute;left:-18px;top:-50px;width:220px;height:176px;filter:blur(9px) saturate(1.200)">{tras}{pap.replace("class=","data-k=")}</span><span style="position:absolute;inset:0;background:linear-gradient(rgba({r},.52),rgba({r},.82))"></span></span></span></span></span><span style="font-size:13px;line-height:1.300;font-weight:500">{nome}</span>{selo}</button>'
CSS="""body{margin:0}a{color:#16181d}a:hover{color:#000}*{scrollbar-width:thin;scrollbar-color:rgba(22,24,29,.18) transparent}button,a{-webkit-tap-highlight-color:transparent;cursor:pointer}button:focus-visible,a:focus-visible,input:focus-visible{outline:2px solid #16181d;outline-offset:2px}
.wc{background:transparent;transition:background .15s,scale .12s cubic-bezier(.25,1,.5,1),opacity .2s}.wc:hover:not(:disabled){background:rgba(22,24,29,.07)}.wc:active:not(:disabled),.pr:active{scale:.96}.wc:disabled{cursor:default}
.pr{transition:filter .15s,scale .12s cubic-bezier(.25,1,.5,1),background .3s}.pr:hover{filter:brightness(1.04)}
.sl{transition:background .2s}.sl:hover{background:rgba(255,255,255,.34)}.rr{transition:background .15s,opacity .3s}.rr:hover{background:rgba(22,24,29,.05)}
.fp{transition:translate .4s cubic-bezier(.25,1,.5,1),rotate .4s cubic-bezier(.25,1,.5,1)}.ff{display:block;position:absolute;inset:0;transform-origin:50% 96%;transition:transform .4s cubic-bezier(.25,1,.5,1)}.fold{transition:scale .2s cubic-bezier(.25,1,.5,1),opacity .4s}.fold:active{scale:.97}
.fold:hover .fp1{translate:-2px -12px;rotate:-4deg}.fold:hover .fp2{translate:3px -13px;rotate:4deg}.fold:hover .ff{transform:perspective(520px) rotateX(-14deg)}
@keyframes nasce{from{opacity:0;transform:scale(.9)}}@keyframes sobe{from{opacity:0;transform:translateY(16px)}}@keyframes surge{from{opacity:0}}@keyframes nao{20%,60%{transform:translateX(-6px)}40%,80%{transform:translateX(6px)}}@keyframes roda{to{transform:rotate(360deg)}}@keyframes pisca{50%{opacity:.35}}
.nasce{animation:nasce .34s cubic-bezier(.34,1.3,.64,1) backwards}.sobe{animation:sobe .3s cubic-bezier(.25,1,.5,1) backwards}.surge{animation:surge .26s backwards}.nao{animation:nao .38s ease}.roda{animation:roda 1.1s linear infinite}.pisca{animation:pisca 1s ease infinite}
@media (prefers-reduced-motion:reduce){*{animation-duration:.01s!important;animation-iteration-count:1!important;transition:none!important}}"""
def salva(nome,tit,corpo,js='renderVals() { return {}; }',w=1280,h=880,props=None):
    p=dict(props or {});p['$preview']={'width':w,'height':h}
    corpo=re.sub(r'(\.\d*?[1-9])0+(?=[^\d])',r'\1',corpo)
    open(OUT+nome+'.dc.html','w').write(f'''<!doctype html>
<html lang="pt-BR">
<head>
<meta charset="utf-8">
<title>{tit}</title>
<script src="./support.js"></script>
</head>
<body>
<x-dc>
<helmet>
<link href="https://fonts.googleapis.com/css2?family=Figtree:wght@400;500;600;700;800&display=swap" rel="stylesheet">
<style>{CSS}</style>
</helmet>
{corpo}
</x-dc>
<script type="text/x-dc" data-dc-script data-props='{json.dumps(p,ensure_ascii=False)}'>
class Component extends DCLogic {{
{js}
}}
</script>
</body>
</html>
''')
def copia(nome,tit,dono,attrs,w=1280,h=880):
    alt='height:100vh;min-height:600px' if w>400 else f'height:{h}px'
    salva(nome,tit,f'<div style="position:relative;width:{"100%" if w>400 else str(w)+"px"};{alt};overflow:hidden;background:#e8e9ed;font-family:{FONT}"><dc-import name="{dono}" {attrs} hint-size="100%,100%"></dc-import></div>',w=w,h=h)
def bt(txt,i=None,st='',forte=True,ev='',tag='button'):
    c='background:#16181d;color:#fff' if forte else 'background:rgba(22,24,29,.07);color:#16181d'
    a='type="button"' if tag=='button' else ''
    return f'<{tag} {a} class="pr" {ev} style="height:44px;box-sizing:border-box;padding:0 20px;border:0;border-radius:99px;{c};font:600 14px {FONT};display:inline-flex;align-items:center;justify-content:center;gap:8px;white-space:nowrap;text-decoration:none;{st}">{ic(i,18,2) if i else ""}<span>{txt}</span></{tag}>'
def bi(rot,i,st='',ev='',t=36,tag='button'):
    a='type="button"' if tag=='button' else ''
    return f'<{tag} {a} class="wc" aria-label="{rot}" title="{rot}" {ev} style="width:{t}px;height:{t}px;flex:none;padding:0;border:0;border-radius:99px;display:flex;align-items:center;justify-content:center;color:{INK};{st}">{ic(i,19)}</{tag}>'
def aviso(txt,ev,rot='Desfazer',b=26):return f'<div class="sobe" role="status" style="position:absolute;left:0;right:0;bottom:{b}px;z-index:70;display:flex;justify-content:center;pointer-events:none"><div style="pointer-events:auto;display:flex;align-items:center;gap:16px;height:48px;padding:0 8px 0 20px;border-radius:99px;background:#16181d;color:#fff;font:500 14px {FONT};white-space:nowrap;box-shadow:0 14px 36px rgba(20,24,50,.3)"><span>{txt}</span><button type="button" {ev} style="height:34px;padding:0 15px;border:0;border-radius:99px;background:rgba(255,255,255,.16);font:600 14px {FONT};color:#fff">{rot}</button></div></div>'
# ---------- casca do computador
def cartao(led=VERDE,cor=VERDE,corte='0',num='246',sub='/ 512 GB'):
    q=[('arquivos',)*2,('anotacoes',),('entretenimento',)];pts=''.join(f'<span style="width:14px;height:14px;display:flex">{du(n,14,n)}</span>' for g in q for n in g)+'<span style="width:14px;height:14px;display:grid;place-items:center"><span style="width:5px;height:5px;border-radius:50%;background:rgba(22,24,29,.13)"></span></span>'*5
    return f'<a href="SemConexao.dc.html" aria-label="Servidor" class="pr" style="position:relative;flex:none;height:60px;box-sizing:border-box;display:flex;align-items:center;gap:12px;padding:0 14px;border-radius:22px;background:rgba(255,255,255,.5);border:1px solid rgba(255,255,255,.9);box-shadow:0 2px 8px rgba(30,34,50,.08);text-decoration:none;color:{INK}">{servidor(38,led,cor,corte)}<span style="flex:1;min-width:0;display:flex;flex-direction:column;gap:4px"><span style="display:flex;justify-content:space-between">{pts}</span><span style="display:flex;align-items:baseline;gap:4px;line-height:18px;white-space:nowrap"><b style="font-size:16px;font-weight:800;letter-spacing:-.02em">{num}</b><span style="font-size:12px;font-weight:500;color:{SEC}">{sub}</span></span></span></a>'
def atalhos(at='',selo=''):
    o=''
    for k,n,h in [('envios','Envios','Envios'),('lixeira','Lixeira','Lixeira'),('ajustes','Ajustes','Ajustes')]:
        on='background:rgba(255,255,255,.72);box-shadow:inset 0 0 0 1px #fff,0 2px 8px rgba(30,34,50,.1)' if at==k else ''
        o+=f'<a href="{h}.dc.html" class="sl" aria-label="{n}" title="{n}" style="position:relative;flex:1;height:40px;border-radius:12px;display:grid;place-items:center;{on}">{du(k,22)}{selo if k=="envios" else ""}</a>'
    return f'<div style="flex:none;display:flex;gap:4px">{o}</div>'
def item(n,i,on=False,h='#',ex='',sub='',cls='sl'):
    b='background:rgba(255,255,255,.72);box-shadow:inset 0 0 0 1px #fff,0 2px 8px rgba(30,34,50,.1)' if on is True else ('{{%s}}'%on if on else '')
    tag=f'a href="{h}"' if not ex else f'button type="button" {ex}'
    return f'<{tag} class="{cls}" style="display:flex;align-items:center;gap:10px;width:100%;box-sizing:border-box;min-height:36px;padding:0 12px;border:0;border-radius:12px;background:none;text-decoration:none;text-align:left;color:{INK};font:15px {FONT};{b}">{i}<span style="flex:1;min-width:0;white-space:nowrap;overflow:hidden;text-overflow:ellipsis">{n}</span>{f"""<span style="font-size:12px;color:{SEC}">{sub}</span>""" if sub else ""}</{tag.split()[0]}>'
def lado(at,extra='',ser=None,selo='',novo=False):
    h2=lambda t:f'<h2 style="margin:14px 12px 4px;font-size:13px;font-weight:600;color:{SEC}">{t}</h2>'
    nav=''.join(item(n,du(k),at==k) for k,n in [('arquivos','Arquivos'),('anotacoes','Anotações'),('entretenimento','Entretenimento'),('calendario','Calendário')])
    dup=lambda p:f'<svg aria-hidden="true" width="22" height="22" viewBox="0 0 24 24" style="flex:none">{p}</svg>'
    doc=dup('<path d="M5 6a3 3 0 0 1 3-3h6l5 5v10a3 3 0 0 1-3 3H8a3 3 0 0 1-3-3z" fill="#a7abb5"/><path d="M14 3l5 5h-3.500A1.500 1.500 0 0 1 14 6.500zM8.500 11.500h7V13h-7zM8.500 15h4.500v1.500H8.500z" fill="#22252d"/>')
    if not extra:
        extra=h2('Fixados')+item('Faculdade',dup('<path d="M6 11v5.200c3 2.600 9 2.600 12 0V11l-6 3z" fill="#a7abb5"/><path d="M2 9.300 12 5l10 4.300-10 4.700z" fill="#22252d"/>'))+item('Horários.pdf',doc)+h2('Recentes')+item('Relatório TCC.docx',doc)+item('Ideias do app',du('anotacoes'))+item('Fuji no lago.jpg',dup('<rect x="3" y="4" width="18" height="16" rx="4" fill="#a7abb5"/><circle cx="8.500" cy="9.500" r="1.800" fill="#22252d"/><path d="M4 18l5.500-5.500 3 3 3-3.500L20.500 18a4 4 0 0 1-3.500 2H7a4 4 0 0 1-3-2z" fill="#22252d"/>'))
    nv=f'<a href="#" class="pr" style="flex:none;height:44px;box-sizing:border-box;display:flex;align-items:center;justify-content:center;gap:9px;border-radius:16px;background:rgba(255,255,255,.72);box-shadow:inset 0 0 0 1px #fff,0 2px 8px rgba(30,34,50,.1);font:700 15px {FONT};text-decoration:none">{ic("mais",19)}Novo</a>' if novo else ''
    return f'<div style="flex:0 0 232px;min-height:0;box-sizing:border-box;padding:0 12px 12px;display:flex;flex-direction:column;gap:10px">{nv}<nav aria-label="Principal" style="flex:1;min-height:0;overflow:hidden auto;scrollbar-width:none;display:flex;flex-direction:column;gap:2px">{nav}{extra}</nav>{atalhos(at,selo)}{ser or cartao()}</div>'
def aba(t,i='',vazio=False):
    jan=''.join(f'<button type="button" class="wc" aria-label="{r}" style="width:46px;height:36px;border:0;border-radius:12px;display:grid;place-items:center">{ic(n,18,1.7)}</button>' for r,n in [('Minimizar','min'),('Maximizar','max'),('Fechar','x')])
    e=lambda r,n:f'<button type="button" class="wc" aria-label="{r}" style="width:40px;height:40px;flex:none;border:0;border-radius:12px;display:grid;place-items:center">{ic(n,21,1.8)}</button>'
    m='<div style="flex:1"></div>' if vazio else e('Recolher barra','lado')+e('Nova aba','mais')+f'<div style="flex:1;min-width:0;height:40px;border-radius:12px;background:rgba(255,255,255,.45);display:flex;align-items:center;justify-content:center;gap:9px;font:600 15px {FONT}">{i}{t}</div>'
    return f'<div style="flex:none;display:flex;align-items:center;gap:6px;height:40px">{m}<div style="flex:none;display:flex;gap:2px;margin-left:2px">{jan}</div></div>'
def ferr(rot,i,st='',ev=''):return f'<button type="button" class="wc" {ev} style="height:28px;flex:none;display:flex;align-items:center;gap:6px;padding:0 10px;border:0;border-radius:99px;color:{INK};font:600 13px {FONT};white-space:nowrap;{st}">{ic(i,18,1.8)}<span>{rot}</span></button>'
SEP='<span style="width:1px;height:16px;flex:none;margin:0 5px;background:rgba(22,24,29,.14)"></span>'
def tela(titulo,icone,trilha,barra,lateral,painel,cima='',raiz=''):
    cab=''
    if trilha is not None:
        cab=f'<div style="display:flex;align-items:center;gap:4px;height:36px">{bi("Voltar","volta","width:32px")}{bi("Avançar","vai","width:32px;opacity:.3")}<div style="flex:1;min-width:0;display:flex;align-items:center;gap:8px;margin-left:12px;font:700 16px {FONT}">{trilha}</div>{bi("Buscar","busca")}</div><div style="display:flex;align-items:center;gap:2px;height:36px;overflow:hidden">{barra}</div>'
    return f'<div style="position:relative;width:100%;height:100vh;min-height:600px;overflow:hidden;display:flex;flex-direction:column;background:{BPC};color:{INK};font-family:{FONT}" {raiz}><header style="flex:none;display:flex;flex-direction:column;gap:8px;padding:8px 12px">{aba(titulo,icone)}{cab}</header><div style="position:relative;flex:1;min-height:0;display:flex">{lateral}<main style="position:relative;flex:1;min-width:0;overflow:hidden;display:flex;flex-direction:column;background:rgba(255,255,255,.62);border-radius:28px 0 0 0;border:1px solid rgba(255,255,255,.9);border-right:0;border-bottom:0;box-shadow:0 0 24px rgba(30,34,50,.09)">{painel}</main></div>{cima}</div>'
def rodape(t,ex=''):return f'<div style="flex:none;min-height:44px;display:flex;align-items:center;gap:12px;padding:4px 28px;border-top:1px solid {LIN};font-size:12px;color:{SEC}"><span role="status" style="flex:1">{t}</span>{ex}</div>'
def h2(t):return f'<h2 style="margin:0 0 4px;padding:0 10px 8px;border-bottom:1px solid {LIN};font-size:14px;font-weight:700;color:{SEC}">{t}</h2>'
def liga(on,rot,ev):return f'<button type="button" role="switch" aria-checked="{{{{{on}.on}}}}" aria-label="{rot}" onClick="{{{{{on}.vai}}}}" style="flex:none;width:52px;height:32px;padding:0;border:0;border-radius:99px;position:relative;background:{{{{{on}.bg}}}};transition:background .25s"><span style="position:absolute;left:3px;top:3px;width:26px;height:26px;border-radius:50%;background:#fff;box-shadow:0 2px 5px rgba(30,34,50,.25);transform:translateX({{{{{on}.x}}}});transition:transform .34s cubic-bezier(.34,1.3,.64,1)"></span></button>'
