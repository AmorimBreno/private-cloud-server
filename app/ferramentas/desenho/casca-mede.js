const {app}=require('./lib');
const M=(sel)=>{const o=[];const w=document.createTreeWalker(document.querySelector(sel),NodeFilter.SHOW_TEXT);let n;while(n=w.nextNode()){if(!n.textContent.trim())continue;const r=document.createRange();r.selectNodeContents(n);const b=r.getBoundingClientRect(),e=n.parentElement.getBoundingClientRect(),c=getComputedStyle(n.parentElement);if(!b.width)continue;o.push([n.textContent.trim().slice(0,20),+b.x.toFixed(2),+b.y.toFixed(2),+b.width.toFixed(2),+b.height.toFixed(2),'el',+e.y.toFixed(2),+e.height.toFixed(2),c.fontSize,c.fontWeight].join(' '))}return o.join('\n')};
(async()=>{
await app('Mistura',async p=>{
 console.log(await p.evaluate(M,'header'));console.log('---');console.log(await p.evaluate(M,'.lado'));
 await p.getByRole('button',{name:/^Notebook de casa/}).first().click();await p.waitForTimeout(800);
 console.log('---painel',JSON.stringify(await p.evaluate(()=>{const r=document.querySelector('.nbp').getBoundingClientRect();return [r.x,r.y,r.width,r.height]})));console.log(await p.evaluate(M,'.nbp'));
 console.log(JSON.stringify(await p.evaluate(()=>[...document.querySelectorAll('.nbp svg')].slice(0,60).map(e=>{const r=e.getBoundingClientRect();return [r.x,r.y,r.width].map(v=>+v.toFixed(2)).join(',')}))));
 await p.locator('.nbp').evaluate(e=>e.closest('[role=dialog]').previousElementSibling.click());await p.waitForTimeout(500);
 await p.getByRole('button',{name:/^Novo$/}).first().click();await p.waitForTimeout(900);
 console.log('---novo',JSON.stringify(await p.evaluate(()=>{const r=document.querySelector('.md').getBoundingClientRect();return [r.x,r.y,r.width,r.height]})));console.log(await p.evaluate(M,'.md'));
});
await app('Entretenimento',async p=>{console.log('---ent');console.log(await p.evaluate(M,'.lado'));});
})()
