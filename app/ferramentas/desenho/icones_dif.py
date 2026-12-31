import sys
import numpy as np
from PIL import Image
a = np.asarray(Image.open(sys.argv[1]).convert('RGB')).astype(int)
b = np.asarray(Image.open(sys.argv[2]).convert('RGB')).astype(int)
print('tamanhos', a.shape, b.shape)
h = min(a.shape[0], b.shape[0]); w = min(a.shape[1], b.shape[1])
a = a[:h, :w]; b = b[:h, :w]
e = np.abs(a - b).mean(2)
print('medio %.3f' % e.mean(), 'p99 %.1f' % np.percentile(e, 99), 'pixels>24: %.3f%%' % ((e > 24).mean() * 100))
# por célula 64x64 (em pixels físicos, DPR 2 => 128x128)
cell = 128
rows, cols = h // cell, w // cell
bad = []
for r in range(rows):
    for c in range(cols):
        m = e[r*cell:(r+1)*cell, c*cell:(c+1)*cell].mean()
        if m > 2: bad.append((r*cols+c, round(m, 2)))
print('celulas com media > 2:', bad[:40], len(bad))
if len(sys.argv) > 3:
    Image.fromarray(np.vstack([a, b, np.repeat(np.minimum(255, e * 6)[..., None], 3, 2)]).astype('uint8')).save(sys.argv[3])
