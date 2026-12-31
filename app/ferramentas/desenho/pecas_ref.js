const {chromium}=require('playwright'),fs=require('fs');
const S=__dirname+'/../';
const h=fs.readFileSync(S+'zip/meu-drive-design/base-pc.html','utf8');
const pega=(re)=>(h.match(re)||[]).join('\n');
const regras=(c,n)=>pega(new RegExp('\\.'+c+'(?![a-z0-9])[^{};`]{0,60}\\{[^{}]*\\}','g')).split('\n').slice(0,n).join('\n');
const css=h.slice(h.indexOf('ENT.CSS = `')+11,h.indexOf('`;\n// ===== Busca'))+['bu','bu-l','bu-x','bu-i','bu-r','bu-o','nt-mn','fc-e','cf-sw','bs-cx','fi-est'].map(c=>regras(c,c==='fc-e'?6:c==='bs-cx'?3:40)).join('\n');
const font=fs.readFileSync(S+'zip/meu-drive-design/teste/figtree.woff2').toString('base64');
const x='<svg width="SZ" height="SZ" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="SW" stroke-linecap="round" stroke-linejoin="round">D</svg>';
const ic=(d,s,w)=>x.replace(/SZ/g,s).replace('SW',w||1.8).replace('D',d);
const star='<path stroke="none" fill="currentColor" d="M12 3.200l2.600 5.600 6.100.7-4.500 4.200 1.200 6L12 16.700l-5.400 3 1.200-6L3.300 9.500l6.100-.7z"/>';
const at=(a,b,t)=>'<div style="position:absolute;left:'+a+'px;top:'+b+'px">'+t+'</div>';
const corpo='<div class="ent" style="background:#e8e9ed;--pel2:rgba(22,24,29,.13)">'
+at(20,20,'<button class="ent-bt claro">Claro</button>')+at(100,20,'<button class="ent-bt escuro">Escuro</button>')+at(200,20,'<button class="ent-bt claro icone"></button>')
+at(20,80,'<button class="ent-bt">Ordem</button>')
+at(20,124,'<div class="ent-menu nt-mn" style="min-width:170px;width:182px;border-radius:20px;scrollbar-width:none"><button>Nome<em class="ok" style="margin-left:auto;font-style:normal">'+ic('<path d="M5 12.500l4.500 4.500L19 7.500"/>',17,2.3)+'</em></button><button>Data</button><i></i><button class="mal">Apagar</button></div>')
+at(340,20,'<div class="bu on"><button class="bu-l">'+ic('<circle cx="11" cy="11" r="6.5"/><path d="M16 16l4 4"/>',20)+'</button><input class="bu-i" value="d"><button class="bu-x">'+ic('<path d="M6 6l12 12M18 6 6 18"/>',16)+'</button><div class="bu-r ent-menu on" style="animation:none"><button class="bu-o on"><span class="ent-capa" style="height:46px;background:#4f86de"></span><span><b>Dom Casmurro</b><i>Livro · página 40</i></span></button><button class="bu-o"><span class="ent-capa" style="height:46px;background:#e0634f"></span><span><b>Dracula</b><i>Livro · na fila</i></span></button></div></div>')
+at(20,300,'<label class="fc-e" style="margin:0"><input type="checkbox"><span></span></label>')+at(75,300,'<label class="fc-e" style="margin:0"><input type="checkbox" checked><span></span></label>')+at(130,301,'<button class="cf-sw" role="switch" aria-checked="true" style="margin:0"><i></i></button>')
+at(190,303,'<div class="bs-cx"></div>')+at(225,303,'<div class="bs-cx on"></div>')
+at(20,350,'<div class="fi-est" style="margin:0">'+[1,2,3,4,5].map(n=>'<button class="'+(n<4?'s':'')+'">'+ic(star,26)+'</button>').join('')+'</div>')+'</div>';
(async()=>{const b=await chromium.launch();const p=await b.newPage({viewport:{width:700,height:420}});
await p.setContent('<!doctype html><meta charset="utf-8"><style>@font-face{font-family:Figtree;font-weight:300 900;src:url(data:font/woff2;base64,'+font+')}body{margin:0;width:700px;height:420px;position:relative}'+css+'</style><body>'+corpo);
await p.waitForTimeout(600);await p.screenshot({path:S+'f/pecas/ref-pecas.png'});await b.close()})();
