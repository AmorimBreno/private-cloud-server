const {app}=require('./lib');
// sem arte: capa e fundo provisórios do próprio design
const pat=h=>h.replace("ENT.LER = ['livro'","ENT.arte = null; ENT.LER = ['livro'");
const go=(p,n,ms=1300)=>p.getByRole('button',{name:n}).or(p.getByRole('tab',{name:n})).locator('visible=true').first().click({timeout:4000}).then(()=>p.waitForTimeout(ms)).catch(e=>console.log('x',n,e.message.slice(0,90)));
const O={s:2,pat};
const rola=(p,y)=>p.evaluate(y=>{document.querySelector('.te').scrollTop=y},y).then(()=>p.waitForTimeout(500));
const para=p=>p.evaluate(()=>{document.querySelector('.te-n').classList.add('para')});
const jobs={
 assistir:()=>app('Entretenimento',async p=>{await go(p,/^Assistir/,2500);await p.mouse.move(700,560);await p.foto('ent-as0');for(const y of [480,1100,1700]){await rola(p,y);await p.foto('ent-as'+y)}},O),
 filme:()=>app('Entretenimento',async p=>{await go(p,/^Filmes/,2500);await p.foto('ent-filmes')},O),
 fichas:()=>app('Entretenimento',async p=>{await go(p,/^Assistir/,1500);await go(p,/^Frieren, epis/,2500);await p.foto('ent-f-frieren');await p.keyboard.press('Escape');await p.waitForTimeout(1200);await go(p,/^Última Órbita/,2500);await p.foto('ent-f-orbita');},O),
 ler:()=>app('Entretenimento',async p=>{await go(p,/^Drácula/,3000);await p.foto('ent-f-dracula');await p.keyboard.press('Escape');await p.waitForTimeout(1200);await go(p,/^Berserk/,3000);await p.foto('ent-f-berserk');},O),
 cal:()=>app('Entretenimento',async p=>{await go(p,/^Assistir/,1500);await p.locator('.te-cal').click();await p.waitForTimeout(1500);await p.foto('ent-cal');await p.locator('[data-d="2027-01-15"]').click();await p.waitForTimeout(1500);await p.mouse.move(700,20);await p.waitForTimeout(400);await p.foto('ent-cal-dia')},O),
 add:()=>app('Entretenimento',async p=>{await p.getByRole('button',{name:/^Novo$/}).click();await p.waitForTimeout(700);await p.foto('ent-novo');await p.mouse.click(156,330);await p.waitForTimeout(1500);await p.foto('ent-add');await p.locator('.ad-b input').fill('casa');await p.waitForTimeout(900);await p.foto('ent-add-busca');await p.locator('.ad-i').first().click();await p.waitForTimeout(1500);await p.foto('ent-add-ficha')},O),
 busca:()=>app('Entretenimento',async p=>{await go(p,/^Assistir/,1500);await p.locator('.bu-l').click();await p.waitForTimeout(500);await p.keyboard.type('or');await p.waitForTimeout(600);await p.foto('ent-busca')},O),
};
(async()=>{const q=process.argv.slice(2);const L=(q.length?q:Object.keys(jobs)).map(k=>jobs[k]);for(let i=0;i<L.length;i+=3)await Promise.all(L.slice(i,i+3).map(j=>j()))})()
