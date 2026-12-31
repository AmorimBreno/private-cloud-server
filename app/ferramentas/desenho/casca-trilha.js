const {app}=require('./lib'),fs=require('fs');const src=fs.readFileSync('../zip/meu-drive-design/base-pc.html','utf8').split('\n').slice(3150,3316).join('\n');
app('Mistura',async p=>{await p.setContent('<style>@font-face{font-family:Figtree;font-weight:300 900;src:url(http://app.test/figtree.woff2)}body{margin:0;background:#f4f4f6}</style><div id=h style="position:absolute;left:40px;top:20px;width:400px;height:36px"></div>');
await p.evaluate(async s=>{await document.fonts.load('700 16px Figtree');await document.fonts.load('500 16px Figtree');window.T=new Function(s+';return Trilha')()(document.getElementById('h'),16,()=>{},{home:36,icon:21,right:33.2,h:36});T.set([],true)},src);
const vai=async(n,l,i)=>{await p.evaluate(l=>T.set(l),l);let a=0;for(const t of i){await p.evaluate(k=>{while(k-->0)T.frame(10)},(t-a)/10);a=t;await p.waitForTimeout(60);await p.screenshot({path:'../casca/tref-'+n+'-'+t+'.png',clip:{x:0,y:0,width:480,height:76}})}};
await vai('vai',['Faculdade'],[100,160,200,260,1500]);await vai('mais',['Faculdade','Ciência de Dados'],[180,1500]);await vai('volta',['Faculdade'],[80,170,230,1500]);
},{w:480,h:76,s:2}).then(()=>process.exit());
