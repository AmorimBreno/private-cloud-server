import sys,numpy as np
from PIL import Image
d=sys.argv[1];pre=sys.argv[2] if len(sys.argv)>2 else 'app'
for t in ['0','60','120','220','470']:
    a=np.asarray(Image.open(f'{d}/ref-{t}.png').convert('RGB')).astype(int);b=np.asarray(Image.open(f'{d}/{pre}-{t}.png').convert('RGB')).astype(int)
    m=np.zeros(a.shape[:2],bool)
    for y in(8,208.89):m[int(y*2):int((y+140)*2)]=True
    e=np.abs(a-b).max(2);e=np.where(m,e,0);v=e[m];print(t,'medio %.2f'%v.mean(),'p99',np.percentile(v,99),'>24: %.2f%%'%((v>24).mean()*100))
    Image.fromarray(np.vstack([a,b,np.repeat(np.minimum(255,e*4)[...,None],3,2)]).astype('uint8')).save(f'{d}/dif-{pre}-{t}.png')
