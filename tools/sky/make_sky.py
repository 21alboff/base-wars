# Закатное небо: шесть граней без швов. Цвет зависит только от высоты над горизонтом, поэтому стороны одинаковы.
import os, sys
import numpy as np
from PIL import Image
OUT = sys.argv[1] if len(sys.argv) > 1 else '.'
N=1024
K=[(-90,(120,98,104)),(-12,(168,128,120)),(-2,(246,182,132)),(3,(255,196,138)),(10,(252,178,136)),(22,(226,158,152)),(40,(170,140,176)),(62,(126,122,178)),(90,(100,108,172))]
e=np.array([k[0] for k in K],float);c=np.array([k[1] for k in K],float)
t=(np.arange(N)+.5)/N*2-1;X,Y=np.meshgrid(t,-t)
rng=np.random.default_rng(3)
def col(el):
    # плавная кривая между точками
    a=np.stack([np.interp(el,e,c[:,i]) for i in range(3)],-1)
    return a
def save(n,el):
    a=col(el)+rng.random((N,N,1))-0.5
    Image.fromarray(np.clip(a+0.5,0,255).astype(np.uint8)).save(os.path.join(OUT,n+'.png'))
save('side',np.degrees(np.arctan2(Y,np.sqrt(1+X*X))))
r=np.sqrt(X*X+Y*Y)
save('up',90-np.degrees(np.arctan(r)));save('down',-(90-np.degrees(np.arctan(r))))
# Запуск: python3 tools/sky/make_sky.py ПАПКА. Картинки side, up и down загружены в Roblox, номера — Config.Graphics.Light.Sky.
