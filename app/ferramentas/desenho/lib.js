const {chromium}=require('playwright'),fs=require('fs'),crypto=require('crypto');
const R=__dirname+'/../zip/meu-drive-design/',F=R+'../../f/';
const prov=i=>{const h=parseInt(crypto.createHash('md5').update(i).digest('hex').slice(0,6),16)%360;return `<svg xmlns="http://www.w3.org/2000/svg" width="1200" height="800"><rect width="1200" height="800" fill="hsl(${h} 45% 50%)"/><circle cx="860" cy="260" r="110" fill="#fff" opacity=".7"/></svg>`};
exports.app=async(q,fn,o={})=>{const cel=q.startsWith('Cel');const b=await chromium.launch({args:['--use-gl=swiftshader','--enable-unsafe-swiftshader','--ignore-gpu-blocklist']});
const c=await b.newContext({viewport:{width:o.w||(cel?390:1280),height:o.h||(cel?844:880)},hasTouch:cel,locale:'pt-BR',deviceScaleFactor:o.s||1});const p=await c.newPage();
p.on('pageerror',e=>console.log('ERR',String(e).slice(0,200)));
await p.addInitScript('window.__AGORA=680');
await p.route('**/*',r=>{const u=r.request().url().split('?')[0];if(u.includes('fonts.googleapis'))return r.fulfill({contentType:'text/css',body:"@font-face{font-family:Figtree;font-weight:300 900;src:url(http://app.test/figtree.woff2)}"});
if(!u.startsWith('http://app.test/'))return r.abort();const f=u.slice(16);
if(['support.js','figtree.woff2'].includes(f))return r.fulfill({path:R+'teste/'+f});
if(f.startsWith('_blob/')){const x=R+'blob/'+f.slice(6);return fs.existsSync(x)?r.fulfill({path:x,contentType:f.startsWith('_blob/a635b8')?'text/javascript':'image/webp'}):r.fulfill({contentType:'image/svg+xml',body:prov(f)})}
for(const d of['dev/','orig/'])if(fs.existsSync(R+d+f)){let h=fs.readFileSync(R+d+f,'utf8');if(o.pat)h=o.pat(h);return r.fulfill({body:h,contentType:'text/html'})}return r.fulfill({status:404,body:''})});
await p.goto('http://app.test/'+q+'.dc.html');await p.waitForTimeout(2500);
p.foto=n=>p.screenshot({path:F+n+'.png'});
try{await fn(p)}catch(e){console.log('FALHA',e.message.slice(0,400))}await b.close()};
