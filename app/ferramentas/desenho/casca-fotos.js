const {app}=require('./lib');
const css=`[data-casca="corpo"]{position:relative}[data-casca="corpo"]>*,.nt-lh,[data-casca="painel"]>aside{visibility:hidden!important}[data-casca="corpo"]>* *{visibility:hidden!important}[data-casca="corpo"]::after{content:'';position:absolute;inset:40px;background:#2cada8}[data-casca="corpo"]:has([data-casca="lista"])::after{background:#9d7fdc}[data-casca="corpo"].cal::after{background:#5b97ee}.fls .so>div{visibility:hidden}`;
const R={repouso:[[],[0]],recolher:[['Recolher barra lateral'],[180,700]],novo:[['Novo'],[90,900]],servidor:[['Notebook de casa'],[900]],sobe:[['Anotações'],[100,190,300,420,900]],desce:[['Anotações','Arquivos'],[150,300]],simples:[['Anotações','Calendário'],[60,120]],filtros:[['Entretenimento'],[900]],trilha:[['Faculdade'],[100,160,220,900]]};
const so=process.argv.slice(2);
(async()=>{for(const n in R){if(so.length&&!so.includes(n))continue;const[T,I]=R[n];await app('Mistura',async p=>{
 await p.addStyleTag({content:css});await p.waitForTimeout(200);
 const clica=x=>p.evaluate(x=>{const v=e=>e.getClientRects().length&&getComputedStyle(e).visibility!='hidden';const e=[...document.querySelectorAll('.lado a,.lado button,header button')].filter(v).find(e=>(e.getAttribute('aria-label')||e.title||e.textContent).trim().startsWith(x)||e.textContent.trim()==x);e.click()},x);
 for(let i=0;i<T.length;i++){const ult=i==T.length-1;
  if(ult)await p.evaluate(()=>{const o=performance.now.bind(performance);window.__T=o();performance.now=()=>window.__T});
  if(n=='simples'&&ult)await p.evaluate(()=>{new MutationObserver(()=>{const c=document.querySelector('[data-casca="painel"]>[data-casca="corpo"]');if(c&&!c.classList.contains('cal')&&document.querySelector('.lado a[title="Calendário"][aria-current]'))c.classList.add('cal')}).observe(document.body,{subtree:true,attributes:true,childList:true})});
  await clica(T[i]);if(!ult)await p.waitForTimeout(1600)}
 if(!T.length){await p.screenshot({path:'../casca/ref-'+n+'-0.png'});return}
 for(const t of I){
  if(t>=600){await p.evaluate(()=>{document.getAnimations().forEach(a=>{try{a.play()}catch(e){}});const b=performance.__proto__.now;const z=window.__T,r=b.call(performance);performance.now=()=>z+b.call(performance)-r});await p.waitForTimeout(1500)}
  else{const ant=I[I.indexOf(t)-1]||0;
   if(n=='trilha'){for(let k=ant+10;k<=t;k+=10){await p.evaluate(()=>{window.__T+=10;return new Promise(r=>{const f0=window.__raf||requestAnimationFrame;f0(()=>r())})})}}
   else{await p.evaluate(d=>{window.__T+=d;},t-ant);}
   await p.evaluate(t=>new Promise(r=>requestAnimationFrame(()=>{document.getAnimations().forEach(a=>{a.pause();a.currentTime=t});requestAnimationFrame(()=>requestAnimationFrame(r))})),t)}
  await p.screenshot({path:'../casca/ref-'+n+'-'+t+'.png',animations:'allow'})}
},{s:2}).catch(e=>console.log(n,e.message))}})()
