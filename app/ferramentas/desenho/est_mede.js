const L=require('./lib');
L.app('Entretenimento',async p=>{await p.waitForTimeout(1500);
 const m=n=>p.evaluate(n=>{const V=e=>e.offsetWidth&&e.checkVisibility({opacityProperty:true,visibilityProperty:true});const o=[];document.querySelectorAll('*').forEach(e=>{if(!V(e)||e.closest('aside,nav'))return;const r=e.getBoundingClientRect();if(r.top<700||r.top>815||r.left<240||r.width>700)return;const t=[...e.childNodes].filter(c=>c.nodeType==3).map(c=>c.data.trim()).join('');if(!t&&e.tagName!='BUTTON'&&!e.getAttribute('role'))return;const c=getComputedStyle(e);o.push([e.tagName,String(e.className.baseVal??e.className).slice(0,20),t.slice(0,22),(r.x-233).toFixed(1),(r.y-57).toFixed(1),r.width.toFixed(1),r.height.toFixed(1),c.fontSize,c.fontWeight].join(' | '))});return n+'\n'+o.slice(0,16).join('\n')},n).then(console.log);
 await p.mouse.click(740,290);await p.waitForTimeout(3000);await p.mouse.move(640,875);
 await p.keyboard.press('End');await p.waitForTimeout(2500);await m('fim');
 await p.keyboard.press('Home');await p.waitForTimeout(2500);await m('lendo');
 for(let i=0;i<9;i++){await p.keyboard.press('ArrowRight');await p.waitForTimeout(150)};await p.waitForTimeout(1500);await m('fila');
},{pat:h=>h.replace("ENT.LER = ['livro'","ENT.arte = null; ENT.LER = ['livro'")});
