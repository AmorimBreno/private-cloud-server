// referência: as 8 pastas numa página limpa, em 5 instantes do hover
const fs=require('fs');require('./lib').app('Mistura',async p=>{
 const L=await p.evaluate(async()=>{const f=[...document.querySelectorAll('.fold')].slice(0,8).map(e=>{const c=e.cloneNode(true);c.style.animation='none';c.style.width='165px';c.style.background='transparent';return c.outerHTML});
  return f});
 await p.evaluate(h=>{document.body.innerHTML='<style>body{margin:0;background:#f4f4f6}#z{width:704px;display:grid;grid-template-columns:repeat(4,165px);gap:12px 8px;padding:8px;box-sizing:border-box}</style><div id=z>'+h.join('')+'</div>'},L);
 await p.waitForTimeout(400);
 const foto=async n=>{await p.screenshot({path:'../cmp/ref-'+n+'.png',clip:{x:0,y:0,width:704,height:410}})};
 console.log(JSON.stringify(await p.evaluate(()=>[...document.querySelectorAll('.fold')].map(e=>{const r=e.getBoundingClientRect();return[r.x,r.y,r.width,r.height]}))));
 await foto('0');
 await p.addStyleTag({content:'.ab .fp1{translate:-2px -12px;rotate:-4deg}.ab .fp2{translate:0 -10px}.ab .fp3{translate:3px -13px;rotate:4deg}.ab .ff{transform:perspective(520px) rotateX(-14deg)}'});
 await p.evaluate(()=>{document.querySelectorAll('.fold').forEach(e=>{e.classList.add('ab')});document.body.offsetWidth;document.getAnimations().forEach(a=>a.pause())});
 for(const t of [60,120,220,470]){await p.evaluate(t=>{document.getAnimations().forEach(a=>{a.currentTime=t})},t);await p.waitForTimeout(80);await foto(String(t))}
},{w:900,h:700,s:2});
