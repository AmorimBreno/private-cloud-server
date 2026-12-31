const {app}=require('./lib');const fs=require('fs');
const w=(p,ms)=>p.waitForTimeout(ms);
const bt=(p,n,i=0)=>p.getByRole('button',{name:n}).locator('visible=true').nth(i);
const o={s:2};
const jobs={
 casa:async p=>{await p.mouse.move(600,20);await w(p,300);await p.foto('anot/casa');const d=await p.evaluate(()=>null);
   await p.mouse.move(700,600);await p.mouse.wheel(0,500);await w(p,600);await p.mouse.move(600,20);await w(p,400);await p.foto('anot/casa-baixo')},
 hover:async p=>{await p.mouse.move(350,540);await w(p,700);await p.foto('anot/casa-hover');},
 caderno:async p=>{await bt(p,/^Abrir Trabalho/).click();await w(p,1600);await p.mouse.move(600,20);await w(p,400);await p.foto('anot/caderno');},
 fichario:async p=>{await bt(p,/^Abrir Faculdade/).click();await w(p,1600);await p.mouse.move(600,20);await w(p,400);await p.foto('anot/fichario');await p.getByRole('tab',{name:/Programa/}).click();await w(p,900);await p.mouse.move(600,20);await w(p,300);await p.foto('anot/fichario-div')},
 nota:async p=>{await bt(p,/^Por que uma SPA/).first().click({timeout:3000}).catch(()=>0);await w(p,2500);},
 docker:async p=>{await bt(p,/^Comandos do Docker/).click();await w(p,2500);await p.mouse.move(600,20);await w(p,400);await p.foto('anot/docker');},
 carros:async p=>{await bt(p,/^Qual carro comprar/).click();await w(p,2500);await p.mouse.move(600,20);await w(p,500);await p.foto('anot/carros');
   await bt(p,/^Galeria/).click();await w(p,1200);await p.mouse.move(600,20);await w(p,400);await p.foto('anot/carros-galeria');
   await bt(p,/^Quadro/).click();await w(p,1200);await p.mouse.move(600,20);await w(p,400);await p.foto('anot/carros-quadro');
   await bt(p,/^Tabela/).click();await w(p,1200);await bt(p,/^Situa/).click();await w(p,500);await p.foto('anot/carros-coluna');await p.keyboard.press('Escape');await w(p,300);
   await bt(p,/^Filtrar/).click();await w(p,500);await p.foto('anot/carros-filtrar');await p.keyboard.press('Escape');await w(p,300);
   await bt(p,/^Colunas/).click();await w(p,500);await p.foto('anot/carros-colunas');await p.keyboard.press('Escape');await w(p,300);
   await p.mouse.click(1070,600);await w(p,500);await p.foto('anot/carros-opcao');await p.keyboard.press('Escape');await w(p,300);
   await p.mouse.move(400,600);await w(p,200);await bt(p,/^Abrir HB20/).click();await w(p,1800);await p.mouse.move(600,20);await w(p,300);await p.foto('anot/linha')},
 rapida:async p=>{await bt(p,/^Nota rápida: Mercado/).click();await w(p,1800);await p.mouse.move(600,20);await w(p,300);await p.foto('anot/rapida')},
 lousa:async p=>{await bt(p,/^Ideias do app/).click();await w(p,2500);await p.mouse.move(600,20);await w(p,300);await p.foto('anot/ideias');await p.mouse.move(700,600);await w(p,300);await bt(p,/^Abrir quadro/).click();await w(p,1500);await p.foto('anot/lousa');await p.mouse.click(420,450);await w(p,400);await p.foto('anot/lousa-sel')},
 menus:async p=>{await p.mouse.click(350,800,{button:'right'});await w(p,500);await p.foto('anot/menu-nota');await p.keyboard.press('Escape');await w(p,300);await p.mouse.click(350,540,{button:'right'});await w(p,500);await p.foto('anot/menu-caderno');await p.keyboard.press('Escape');await w(p,300);
   await p.getByPlaceholder('Buscar nas anotações').fill('dado');await w(p,800);await p.foto('anot/busca')},
 criar:async p=>{await bt(p,/^Novo$/).click();await w(p,500);await p.foto('anot/novo');await p.getByRole('button',{name:/caderno/i}).or(p.getByRole('menuitem',{name:/caderno/i})).locator('visible=true').last().click().catch(e=>console.log(e.message.slice(0,200)));await w(p,900);await p.foto('anot/criar')},
 barra:async p=>{await bt(p,/^Livros para 2027/).click();await w(p,2500);await p.mouse.move(600,20);await p.foto('anot/livros');await p.mouse.wheel(0,0);await p.mouse.move(700,600);await p.mouse.wheel(0,400);await w(p,500);await p.foto('anot/livros2');const e=p.getByText('Um por mês, sem pressa.').last();await e.dblclick();await w(p,500);await p.foto('anot/formata');await p.keyboard.press('End');await p.keyboard.press('Enter');await p.keyboard.type('/');await w(p,600);await p.foto('anot/barra');},
};
const q=process.argv.slice(2);(async()=>{const L=Object.keys(jobs).filter(k=>!q.length||q.includes(k));for(let i=0;i<L.length;i+=4)await Promise.all(L.slice(i,i+4).map(k=>app('Anotacoes',jobs[k],o).catch(e=>console.log(k,e.message.slice(0,200)))))})();
