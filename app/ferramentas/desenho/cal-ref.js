const {app}=require('./lib');
// CENA=nome node cal-ref.js : fotos de cada tela do calendario do design
const raiz=`(()=>{const f=(r)=>{for(const e of r.querySelectorAll('*')){if(e.classList&&e.classList.contains('cl-raiz'))return e;if(e.shadowRoot){const x=f(e.shadowRoot);if(x)return x}}return null};return f(document)})()`;
(async()=>{await app('Calendario',async p=>{
 await p.foto('cal-semana');
 const vista=async v=>{await p.evaluate(`${raiz}.querySelector('[data-v=${v}]').click()`);await p.mouse.move(700,5);await p.waitForTimeout(1600)};
 for(const v of['mes','dia','agenda']){await vista(v);await p.foto('cal-'+v)}
 const b=await p.evaluate(`(()=>{const r=${raiz}.getBoundingClientRect();return [r.x,r.y,r.width,r.height]})()`);console.log('raiz',b);
},{s:2})})()
