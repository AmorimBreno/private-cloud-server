// grava números do código original: arrumação em 3 tamanhos, física da rolagem, arrasto e a fileira aberta
const fs=require('fs'),L=require('./lib'),O='../estante/';fs.mkdirSync(O,{recursive:true});
const troca=(h,a,b)=>{if(!h.includes(a))throw new Error('nao achei '+a.slice(0,60));return h.replace(a,b)};
const pat=h=>{if(!h.includes('la-raiz'))return h;
 h=troca(h,'  const api = {\n    entra(atraso) {',`  window.__Ai={quadro,laco,compor,rola,vai,corpos,pins,enfs,prs,frs,idas,comecaArrasto,soltaArrasto,poeHover,acerta,clica,estanteEm,maisPerto,get arr(){return arr},get P(){return P},get S(){return S},get V(){return V},get Af(){return Af},get Vf(){return Vf},get sobe(){return sobe},get freio(){return freio},get larga(){return larga},aperto,
   get alvoS(){return alvoS},get med(){return {LG,AL,U,D,HY,ZF,ZB,K,EM,ESC,TOPO,nUsadas,fim:fim()}},loja};
  const api = {\n    entra(atraso) {`);
 h=troca(h,'const q = ENT.quadros((ms) => {\n    if (voo) return false;','const q = window.__Bq = ENT.quadros(window.__Bf = (ms) => {\n    if (voo) return false;');
 h=troca(h,"  const api = {\n    filtro(k) { if (k === filtro) return; refaz(","  window.__Bi={pos,folga,ang,sobe,rp,ra,gira,itens,objs,arruma,resolve,roda,refaz,get V(){return V},get seq(){return seq},get foco(){return foco},get linhas(){return linhas},G,vai,set mouse(m){mouse=m},get quente(){return quente},aponta,sobre,get R(){return R}, get tl(){return tl},regua,get miniW(){return miniW},get janW(){return janW}};\n  const api = {\n    filtro(k) { if (k === filtro) return; refaz(");
 h=troca(h,'const A = ENT.vistas.livrosA(ha, ca)','const A = window.__A = ENT.vistas.livrosA(ha, ca)');
 h=h.replace("raiz.addEventListener('wheel', roda","window.__Br=raiz;raiz.addEventListener('wheel', roda");
 return h;
};
const n=(v)=>typeof v==='number'?+v.toFixed(6):v;
const PAGINA=()=>{
 const A=__Ai;const r=(v)=>typeof v==='number'?+v.toFixed(6):v;
 window.__P=()=>A.P.map(p=>({i:p.i,sec:p.sec,k:p.k,Y:r(p.Y),abre:p.abre,lendo:p.lendo,x0:p.x0,x1:p.x1,its:[].concat(...p.gs.map(g=>g.its.map(t=>({k:t.c.k,x:r(t.c.x.alvo),cx:r(t.c.cx),p:t.pose,W:r(t.c.W),H:r(t.c.H),w:r(t.c.w)}))))}));
 window.__c=(ks)=>ks.map(k=>{const c=A.corpos.get(k);return c&&c.el?[c.al,c.v,c.th,c.vt,c.dir,c.x.x,c.fy.x,c.ap.x,c.hv.x,c.ex.x].map(r):null});
 window.__f=(ks)=>({g:[A.S,A.V,A.Af,A.Vf,A.sobe,A.freio,A.larga,A.aperto.x,A.alvoS].map(r),c:__c(ks)});
};
(async()=>{
 const lay={};
 await Promise.all([[1280,880],[1000,720],[1920,1080]].map(([w,h])=>L.app('Entretenimento',async p=>{
  await p.evaluate(PAGINA);await p.waitForTimeout(2500);
  lay[w+'x'+h]=await p.evaluate(()=>({med:__Ai.med,P:__P(),fil:(()=>{const F=__A.fileiras();return {esc:F.esc,linhas:F.linhas.map(l=>({i:l.i,fim:l.fim,its:l.its.map(t=>[t.k,t.vao])})),soltos:F.soltos.map(s=>s.k)}})()}));
 },{w,h,pat})));
 fs.writeFileSync(O+'arrumacao.json',JSON.stringify(lay));console.log(Object.entries(lay).map(([k,v])=>k+' '+JSON.stringify(v.med)+' '+v.P.length));
 // rolagem, com o relógio na mão
 await L.app('Entretenimento',async p=>{
  await p.evaluate(PAGINA);await p.waitForTimeout(3500);
  const rol=await p.evaluate(()=>{const A=__Ai;A.laco.para();A.laco.liga=()=>{};let g=0;while(A.quadro(16)&&g++<400);
   const ks=['dracula','noites:1','noites:2','berserk:3','moby','ilha','casmurro','cristo:3','@gato5','@planta6'];
   const passos=[],q=[];const ms=[16.6667,16.6667,8.3333,16.6667,33.3333,16.6667,6.9444];
   const acoes={0:300,1:300,2:300,3:300,8:300,9:300,10:300,30:-900,31:-900,32:-900,60:900,61:900,62:900,63:900,64:900,65:900,100:-300,130:-900,131:-900,132:-900,133:-900,134:-900,170:120};
   for(let i=0;i<330;i++){const d=acoes[i]||0;if(d)A.rola(d);const m=ms[i%7];const mexe=A.quadro(m);passos.push([d,m]);const f=__f(ks);f.m=mexe?1:0;q.push(f)}
   return {med:A.med,ks,passos,q}});
  fs.writeFileSync(O+'rolagem.json',JSON.stringify(rol));console.log('rolagem',rol.q.length,JSON.stringify(rol.q[40]).slice(0,300));
  // hover, arrasto e situação
  const arr=await p.evaluate(()=>{const A=__Ai,out={quadros:[],P:{}};A.vai(0,60);let g=0;while(A.quadro(16)&&g++<600);const ks=['dracula','leguas','noites:2','noites:3','relojoeiro','berserk:3','@gato5','cozinha:3'];
   const roda=(n,nome)=>{for(let i=0;i<n;i++){const m=A.quadro(16.6667);const f=__f(ks);f.m=m?1:0;f.e=nome;out.quadros.push(f)}};
   A.poeHover(A.corpos.get('noites:3'));roda(20,'hover noites:3');A.poeHover(A.corpos.get('dracula'));roda(20,'hover dracula');A.poeHover(null);roda(20,'sem hover');
   const c=A.corpos.get('dracula'),x=c.x.x,y=c.Y-A.S-60;A.comecaArrasto(c,x,y);out.pega=[x,y];
   const mov=[];for(let i=0;i<40;i++){A.arr.x=x+i*9;A.arr.y=y+i*7;mov.push([A.arr.x,A.arr.y]);roda(1,'leva '+i)}out.mov=mov;out.pin1={...A.pins};out.P.leva=__P();A.soltaArrasto(false);roda(60,'solta');out.P.solta=__P();out.pin2=JSON.parse(JSON.stringify(A.pins));
   out.status=A.loja.get('dracula').status;
   return out});
  fs.writeFileSync(O+'arrasto.json',JSON.stringify(arr));console.log('arrasto',JSON.stringify(arr.pin1),JSON.stringify(arr.pin2),arr.status);
 },{pat});
})();
