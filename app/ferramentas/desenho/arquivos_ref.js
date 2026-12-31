const T=async(n,f,o)=>{await require('./lib').app('Mistura',f,Object.assign({w:1280,h:880,s:2},o||{}))};
(async()=>{
await T('a',async p=>{
 const f=n=>p.foto('arq-'+n), w=t=>p.waitForTimeout(t);
 await p.mouse.move(700,860);await f('inicio');
 console.log(JSON.stringify(await p.evaluate(()=>{const R=e=>{const r=e.getBoundingClientRect();return[r.x,r.y,r.width,r.height].map(x=>+x.toFixed(2))};return{painel:R(document.querySelector('[data-casca=painel]')),lista:R(document.querySelector('[data-casca=lista]')),folds:[...document.querySelectorAll('.fold')].map(R),h2:[...document.querySelectorAll('main h2')].map(R),rr:[...document.querySelectorAll('.rr')].map(R),status:R(document.querySelector('main [role=status]').parentNode)}})));
 await p.click('.fold >> nth=4');await w(300);await p.mouse.move(700,860);await w(300);await f('sel-pasta');
 await p.click('[aria-label="Alternar grade e lista"]');await w(400);await p.mouse.move(700,860);await f('inicio-lista');
 await p.click('[aria-label="Alternar grade e lista"]');await w(200);
 await p.click('.fold >> nth=6');await p.click('.fold >> nth=6');await w(900);await p.mouse.move(700,860);await w(300);await f('downloads');
 console.log(JSON.stringify(await p.evaluate(()=>[...document.querySelectorAll('.fold')].map(e=>{const r=e.getBoundingClientRect();return[r.x,r.y,r.width,r.height].map(x=>+x.toFixed(2))}))));
 await p.click('.fold >> nth=2');await w(300);await p.mouse.move(700,860);await w(300);await f('sel-arquivo');
 await p.click('[aria-label="Propriedades"]');await w(400);await p.mouse.move(700,860);await f('props');
 await p.click('[aria-label="Alternar grade e lista"]');await w(400);await p.mouse.move(700,860);await f('lista');
 await p.click('[aria-label="Propriedades"]');await w(100);
 await p.click('[aria-label="Visualizar (Espaço)"]');await w(900);await p.mouse.move(700,870);await f('ql-foto');
 for(const [i,n] of [[1,'pdf'],[2,'video'],[3,'zip']]){await p.keyboard.press('ArrowRight');await w(900);await f('ql-'+n);}
 await p.keyboard.press('ArrowLeft');await w(700);await p.click('[aria-label="Abrir em tela cheia"]');await w(700);await f('cheia');
 await p.keyboard.press('Escape');await w(400);await p.keyboard.press('Escape');await w(400);
});
await T('b',async p=>{
 const f=n=>p.foto('arq-'+n), w=t=>p.waitForTimeout(t);
 await p.click('[aria-label="Novo"] >> nth=0');await w(700);await p.click('text=Pasta >> nth=0');await w(900);await f('nova');
 const o=await p.evaluate(()=>[...document.querySelectorAll('[role=dialog] button,[role=dialog] input,[role=dialog]')].map(e=>{const r=e.getBoundingClientRect();return[e.getAttribute('aria-label')||e.innerText,r.x,r.y,r.width,r.height].map(x=>typeof x=='number'?+x.toFixed(2):x)}));console.log(JSON.stringify(o));
 await p.click('[aria-label="Azul"]');await p.click('[aria-label="Colar Torii"]');await w(1300);await f('nova-azul');
});
})();
