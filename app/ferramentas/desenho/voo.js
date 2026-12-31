const fs=require('fs'),O='../cena/';fs.mkdirSync(O,{recursive:true});
const L=require('./lib');
L.app('Entretenimento',async p=>{
 await p.evaluate(()=>{});
 await p.waitForTimeout(3500);
 console.log('tela', await p.evaluate(()=>!!window.__T));
 // a estante inteira: junta as posições rolando, com y medido a partir do alto da estante
 await p.evaluate(()=>{window.__it={};window.__ln={};window.__pega=()=>{const o=__A.pontos(),L=[...o.linhas];let S=null;for(const [i,l] of L)if(__ln[i])S=__ln[i].y-l.y;if(S==null)S=0;L.forEach(([i,l])=>{if(!__ln[i])__ln[i]={...l,y:l.y+S}});o.itens.forEach((d,k)=>{if(!__it[k])__it[k]={...d,y:d.y+S}});window.__o=o};__pega()});
 await p.mouse.move(640,500);for(let k=0;k<5;k++){await p.mouse.wheel(0,380);await p.waitForTimeout(900);await p.evaluate(()=>__pega())}
 await p.mouse.wheel(0,-9000);await p.waitForTimeout(2500);
 const ent=await p.evaluate(()=>({itens:__it,linhas:__ln,hy:__o.hy,borda:__o.borda}));
 fs.writeFileSync(O+'pontos.json',JSON.stringify(ent));
 await p.mouse.click(600,250);
 await p.waitForTimeout(6000);
 const r=await p.evaluate(()=>({n:window.__Q&&window.__Q.length,tx:Object.keys(window.__TX||{})}));console.log(JSON.stringify(r));
 const q=await p.evaluate(()=>window.__Q.map(f=>({n:f.q.length,cx:f.cx,cy:f.cy,W:f.W,H:f.H,cortes:f.cortes})));console.log(JSON.stringify(q).slice(0,600));
 const tot=r.n,pega=[...new Set([0,.12,.25,.4,.55,.7,.85,1].map(x=>Math.round(x*(tot-1))))];
 const out=[];for(const i of pega){const f=await p.evaluate(i=>window.__Q[i],i);fs.writeFileSync(O+`gl-${out.length}.png`,Buffer.from(f.png.split(',')[1],'base64'));delete f.png;out.push(f)}
 fs.writeFileSync(O+'quadros.json',JSON.stringify(out));
 const F=await p.evaluate(()=>JSON.parse(JSON.stringify(__F,(k,v)=>k==='obj'?1:v)));const V=await p.evaluate(()=>({k:__V.k,itens:[...__V.A.itens],linhas:[...__V.A.linhas],hy:__V.A.hy,borda:__V.A.borda}));const X=await p.evaluate(()=>{const vg={};for(const L of __F.linhas)for(const t of L.its)if(t.obj)vg[t.k]=__T.vaga(t.k)||null;(__F.soltos||[]).forEach(t=>vg[t.k]=__T.vaga(t.k)||null);return{vagas:vg,obras:__E.obras.filter(o=>__E.LER.includes(o.tipo)).map(({id,tipo,titulo,autor,ano,pag,vols,em,status,cor,cores,alt,esp})=>({id,tipo,titulo,autor,ano,pag,vols,em,status,cor,cores,alt,esp}))}});fs.writeFileSync(O+'entrada.json',JSON.stringify({w:q[0].W,h:q[0].H,fileiras:F,voo:V,...X}));console.log('us',out.map(f=>f.u));
 const tx=await p.evaluate(()=>window.__TX);for(const k in tx)fs.writeFileSync(O+'tx'+k+'.png',Buffer.from(tx[k].split(',')[1],'base64'));
},{pat:h=>h.replace('const voo = { A: pts, k, u: 0 }','const voo = window.__V = { A: pts, k, u: 0 };window.__F=A.fileiras()').replace('const api = {\n    entra() { A.entra','window.__A=A;window.__E=ENT;const api = {\n    entra() { A.entra').replace(/return tela;\n};/,`window.__T=tela;window.__Q=[];window.__TX={};
 {const q0=tela.q,c0=tela.comeca,t0=tela.trecho,p0=tela.pinta;let F=null;
 const ar=(x)=>x&&Array.from(x,(v)=>+(+v).toFixed(5));
 tela.comeca=function(){F={cx:tela.cx,cy:tela.cy,W:cv.clientWidth||cv.width,H:cv.clientHeight||cv.height,cortes:[],q:[],u:window.__V?window.__V.u:0};return c0.call(tela)};
 tela.trecho=function(a,b){F.cortes.push([F.q.length,a,b]);return t0.call(tela,a,b)};
 tela.q=function(m,a,b,L,K,A,C,R,v){F.q.push({o:Array.from(m.o),u:Array.from(m.u),v:Array.from(m.v),a,b,L:ar(L),K:ar(K),A:ar(A),C:ar(C),R:R?Array.from(R):null,z:v||0});return q0(m,a,b,L,K,A,C,R,v)};
 tela.pinta=function(){p0.call(tela);F.png=cv.toDataURL();window.__Q.push(F)};
 const ti=gl.texImage2D.bind(gl),ts=gl.texSubImage2D.bind(gl),at=gl.activeTexture.bind(gl);let u=0,ov=null;gl.activeTexture=(x)=>{u=x-gl.TEXTURE0;at(x)};
 const im=(s)=>{const c=document.createElement('canvas');c.width=s.width||s.naturalWidth;c.height=s.height||s.naturalHeight;c.getContext('2d').drawImage(s,0,0);return c};
 gl.texImage2D=function(...a){if(a.length===6)window.__TX[u]=im(a[5]).toDataURL();return ti(...a)};
 gl.texSubImage2D=function(...a){if(!ov){ov=document.createElement('canvas');ov.width=2048;ov.height=2720}ov.getContext('2d').clearRect(a[2],a[3],512,680);ov.getContext('2d').drawImage(a[6],a[2],a[3]);window.__TX[7]=ov.toDataURL();return ts(...a)};}
 return tela;\n};`)});
