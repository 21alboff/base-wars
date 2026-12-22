# Закатное небо: шесть граней без швов. Цвет зависит только от высоты над горизонтом, поэтому стороны одинаковы.
import os, sys
import numpy as np
from PIL import Image
OUT = sys.argv[1] if len(sys.argv) > 1 else '.'
N=1024
SKIES={
    'sunset': [(-90,(120,98,104)),(-12,(168,128,120)),(-2,(246,182,132)),(3,(255,196,138)),(10,(252,178,136)),(22,(226,158,152)),(40,(170,140,176)),(62,(126,122,178)),(90,(100,108,172))],
    # холодная метель и ночь: тучи, у горизонта светлее. Для Лотоса и Детей Полуночи
    # лунная ночь в бурю над Орденом Лотоса: синева, у горизонта снежная мгла
    'moon': [(-90,(34,42,84)),(-12,(52,64,118)),(0,(92,108,170)),(12,(84,102,170)),(30,(58,76,146)),(60,(36,50,112)),(90,(26,38,92))],
    'storm': [(-90,(70,80,98)),(-12,(104,118,140)),(0,(158,174,196)),(12,(146,162,186)),(35,(112,128,156)),(62,(82,96,126)),(90,(64,76,106))],
}
K=SKIES[sys.argv[2] if len(sys.argv) > 2 else 'sunset']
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
# Запуск: python3 tools/sky/make_sky.py ПАПКА [sunset|storm|moon]. Картинки side, up и down загружены в Roblox, номера — Shared.LightProfiles.SKIES.
