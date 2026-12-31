const {app}=require('./lib');
const raiz=`(()=>{const f=(r)=>{for(const e of r.querySelectorAll('*')){if(e.classList&&e.classList.contains('cl-raiz'))return e;if(e.shadowRoot){const x=f(e.shadowRoot);if(x)return x}}return null};return f(document)})()`;
(async()=>{await app('Calendario',async p=>{
 const clica=v=>p.evaluate(`${raiz}.querySelector('[data-v=${v}]').click()`);
 await p.mouse.move(700,5);await clica('mes');await p.waitForTimeout(1600);
 await p.clock.install();await p.clock.pauseAt(Date.now()+5000);
 const anda=async ms=>{for(let x=0;x<ms;x+=16)await p.clock.runFor(16)};
 for(const [de,v] of [['mes','semana'],['semana','dia'],['dia','agenda'],['agenda','dia'],['dia','mes']]){
  await clica(v);let t=0;for(const x of [96,192,336]){await anda(x-t);t=x;await p.foto(`app/r-${de}-${v}-${x}`)}
  await anda(1600);await p.waitForTimeout(500);
 }
},{s:1})})()
