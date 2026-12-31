import sys,glob,os,numpy as np
from PIL import Image
d='../casca'
for f in sorted(glob.glob(d+'/ref-*.png')):
    n=os.path.basename(f)[4:-4]; g=f'{d}/app-{n}.png'
    if not os.path.exists(g) or (len(sys.argv)>1 and not any(n.startswith(x) for x in sys.argv[1:])): continue
    a=np.asarray(Image.open(f).convert('RGB')).astype(int);b=np.asarray(Image.open(g).convert('RGB')).astype(int)
    e=np.abs(a-b); m=e.max(2)
    print(f"{n:14} media {e.mean():.2f}  p99 {np.percentile(m,99):.0f}  >24: {(m>24).mean()*100:.2f}%  topo {e[:288].mean():.2f} lado {e[288:,:464].mean():.2f} painel {e[288:,464:].mean():.2f}")
    v=np.hstack([a,b,np.repeat(np.minimum(255,m*4)[...,None],3,2)]).astype('uint8')
    Image.fromarray(v).resize((v.shape[1]//3,v.shape[0]//3),Image.LANCZOS).save(f'{d}/dif-{n}.png')
