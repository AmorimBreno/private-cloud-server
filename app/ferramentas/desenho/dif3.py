import sys,numpy as np
from PIL import Image
d=sys.argv[1]
f=lambda p:(lambda a:a[...,:3]*(a[...,3:]/255)+255*(1-a[...,3:]/255))(np.asarray(Image.open(p).convert('RGBA')).astype(float))
for t in range(8):
    a,b=f(f'{d}/gl-{t}.png'),f(f'{d}/app-{t}.png');e=np.abs(a-b).max(2);print(t,a.shape[:2],'medio %.2f'%e.mean(),'p99 %.0f'%np.percentile(e,99),'>24: %.2f%%'%((e>24).mean()*100))
    Image.fromarray(np.hstack([a,b,np.repeat(np.minimum(255,e*3)[...,None],3,2)]).astype('uint8')).save(f'{d}/dif-{t}.png')
