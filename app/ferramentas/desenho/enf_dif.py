import sys,glob,os,numpy as np
from PIL import Image
S=os.path.dirname(__file__)+'/../f/enf/'
nomes=sys.argv[1].split(',')
for n in nomes:
    for t in ['repouso','quebra20','quebra90','toque12']:
        a=np.asarray(Image.open(f'{S}ref/{n}-{t}.png').convert('RGB')).astype(int);b=np.asarray(Image.open(f'{S}app/{n}-{t}.png').convert('RGB')).astype(int)
        if a.shape!=b.shape: print(n,t,'tamanhos',a.shape,b.shape); h=min(a.shape[0],b.shape[0]); w=min(a.shape[1],b.shape[1]); a=a[:h,:w]; b=b[:h,:w]
        e=np.abs(a-b).max(2); m=np.abs(a-np.array([217,217,222])).max(2)>3
        m|=np.abs(b-np.array([217,217,222])).max(2)>3
        print(f'{n} {t}: quadro inteiro {np.abs(a-b).mean():.2f} | no desenho {np.abs(a-b).mean(2)[m].mean():.2f} | >24: {(e>24).mean()*100:.2f}%')
        Image.fromarray(np.hstack([a,b,np.repeat(np.minimum(255,e*4)[...,None],3,2)]).astype('uint8')).save(f'{S}dif-{n}-{t}.png')
