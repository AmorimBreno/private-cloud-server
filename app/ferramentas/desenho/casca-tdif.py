import numpy as np
from PIL import Image
o=[]
for x in 'vai-100 vai-160 vai-200 vai-260 vai-1500 mais-180 mais-1500 volta-80 volta-170 volta-230 volta-1500'.split():
    a=Image.open(f'../casca/tref-{x}.png').convert('RGB');b=Image.open(f'../casca/tapp-{x}.png').convert('RGB')
    e=np.abs(np.asarray(a).astype(int)-np.asarray(b)); print(x,'%.2f'%e.mean(),end='; ')
    r=Image.new('RGB',(1400,96)); r.paste(a.crop((60,28,760,124)),(0,0)); r.paste(b.crop((60,28,760,124)),(700,0)); o.append(r)
v=Image.new('RGB',(1400,96*len(o)))
for i,r in enumerate(o): v.paste(r,(0,96*i))
v.save('../casca/z.png')
