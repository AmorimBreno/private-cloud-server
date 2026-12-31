const {chromium}=require('playwright'),fs=require('fs');
const S=__dirname+'/../',D=S+'zip/meu-drive-design/';
const L=fs.readFileSync(D+'base-pc.html','utf8').split('\n');
const ini=L.findIndex(l=>l.startsWith('// ===== Enfeites da estante')),fim=L.findIndex((l,i)=>i>ini&&l.startsWith('// ===== Ficha'));
const mola=L.find(l=>l.startsWith('ENT.mola = '));
const bloco=L.slice(ini,fim).join('\n').replace('if (!D._assando) setTimeout(() => assa(D), 80);','');
const fonte=fs.readFileSync(D+'teste/figtree.woff2').toString('base64');
(async()=>{const b=await chromium.launch();const c=await b.newContext({viewport:{width:600,height:500},deviceScaleFactor:2});let p;const abre=async()=>{if(p)await p.close();p=await c.newPage();
p.on('pageerror',e=>console.log('ERR',String(e).slice(0,300)));p.on('console',m=>console.log(m.text().slice(0,200)));
await p.setContent(`<style>@font-face{font-family:Figtree;font-weight:300 900;src:url(data:font/woff2;base64,${fonte})}body{margin:0;background:#d9d9de}</style><div id="h"></div><span style="font-family:Figtree;font-weight:700">a</span>`);
await p.evaluate(()=>document.fonts.ready);
await p.addScriptTag({content:`
window.semente=(s)=>()=>{s|=0;s=s+0x6D2B79F5|0;let t=Math.imul(s^s>>>15,1|s);t=t+Math.imul(t^t>>>7,61|t)^t;return((t^t>>>14)>>>0)/4294967296;};
Math.random=semente(1);window.agora=1000;performance.now=()=>agora;window.setTimeout=()=>0;window.IntersectionObserver=undefined;
window.Date=function(){return{getHours:()=>10,getMinutes:()=>8,getSeconds:()=>30}};
window.ENT={calmo:()=>false,quadros:(fn)=>{window.qfn=fn;return{liga(){},para(){}}}};
${mola}
${bloco}
`});
};await abre();
const nomes=process.argv[2]?process.argv[2].split(','):await p.evaluate(()=>Object.keys(ENT.objetos));
for(const n of nomes)for(const[rot,acao,q]of[['repouso','',0],['quebra20','pousa',20],['quebra90','pousa',90],['toque12','toque',12]]){
 await abre();const r=await p.evaluate(([n,acao,q])=>{Math.random=semente(1);const h=document.getElementById('h');h.innerHTML='';const o=ENT.objeto(n),f=window.qfn;Math.random=semente(99);
  const W=Math.round(o.w*1.56*2)/2,H=Math.round(o.h*1.42*2)/2;h.style.cssText='position:relative;width:'+W+'px;height:'+H+'px;overflow:hidden';o.el.style.position='absolute';o.el.style.left=Math.round(o.w*.28)+'px';o.el.style.top=Math.round(o.h*.38)+'px';h.appendChild(o.el);
  if(acao==='pousa')o.pousa(.9);if(acao==='toque')o.toque();for(let i=0;i<q;i++){agora+=16;f(16)}
  document.getAnimations().forEach(a=>{a.pause();a.currentTime=q*16});return{w:o.w,h:o.h}},[n,acao,q]);
 await p.waitForTimeout(60);
 await p.screenshot({path:S+'f/enf/ref/'+n+'-'+rot+'.png',clip:{x:0,y:0,width:Math.round(r.w*1.56*2)/2,height:Math.round(r.h*1.42*2)/2}});}
await b.close()})();
