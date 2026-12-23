"""Рисует поле мини-карты по настоящим высотам, дорогам, реке и лагерям (tools/minimap/field.luau).

Запуск: LUAU=путь/luau python3 tools/minimap/make_field.py ПАПКА   → MinimapField.png (1024×537)
Поле 648×340 стадов целиком, синяя база слева. Деревья расставлены для вида, не по местам в игре.
Готовую картинку загрузить (upload из tools/textures/upload_textures.py), номер — в FIELD в BattleMap.client.lua,
затем python3 tools/textures/embed_ids.py.
"""
import math, os, random, subprocess, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
H=[];L={1:[],2:[],3:[]};R=[];C=[]
HERE = os.path.dirname(os.path.abspath(__file__))
DATA = subprocess.run([os.environ.get('LUAU', 'luau'), os.path.join(HERE, 'field.luau')], capture_output=True, text=True, check=True).stdout
for l in DATA.splitlines():
    p=l.split('\t')
    if p[0]=='H': H.append([float(v) for v in p[1].split(',')])
    if p[0]=='L': L[int(p[1])].append((float(p[2]),float(p[3])))
    if p[0]=='R': R.append((float(p[1]),float(p[2])))
    if p[0]=='C': C.append((p[1],int(p[2]),float(p[3]),float(p[4])))
H=np.array(H,'float32')
W0,H0=1296,680; S=2
for _ in range(2):
    q=np.pad(H,1,'edge'); H=(q[:-2,1:-1]+q[2:,1:-1]+q[1:-1,:-2]+q[1:-1,2:]+4*q[1:-1,1:-1])/8
hi=np.array(Image.fromarray(H.astype('float32')).resize((W0,H0),Image.BICUBIC))
gy,gx=np.gradient(hi); sh=np.clip(1-(gx+gy)*1.15,.62,1.32)
# ступени высоты: плоские «мультяшные» тона
stops=[(-9,(58,118,92)),(2,(120,178,84)),(10,(134,190,88)),(18,(104,166,80)),(30,(88,146,82)),(42,(132,140,120)),(60,(178,182,176)),(90,(226,230,232))]
q=np.round(hi/5)*5*.7+hi*.3
rgb=np.stack([np.interp(q,[s[0] for s in stops],[s[1][i] for s in stops]) for i in range(3)],-1)
rgb=np.clip(rgb*sh[...,None],0,255).astype('uint8')
im=Image.fromarray(rgb).convert('RGBA')
P=lambda x,z:((x+324)*S,(z+170)*S)
def line(d,pts,c,w):
    d.line([P(*p) for p in pts],fill=c,width=w,joint='curve')
    for p in pts:
        x,y=P(*p); d.ellipse([x-w/2,y-w/2,x+w/2,y+w/2],fill=c)
d=ImageDraw.Draw(im)
line(d,R,(214,196,142,255),64); line(d,R,(38,118,176,255),50); line(d,R,(62,160,214,255),38)
line(d,[(x+3,z) for x,z in R],(124,204,238,255),7)
for l in L.values(): line(d,l,(116,84,50,255),30)
for l in L.values(): line(d,l,(226,192,128,255),21)
# мосты
for z in (-130,0,130):
    rx=9*math.sin(z/34)+4*math.sin(z/13+1.3); x,y=P(rx,z)
    d.rounded_rectangle([x-40,y-19,x+40,y+19],5,fill=(84,70,62,255)); d.rounded_rectangle([x-40,y-14,x+40,y+14],3,fill=(196,186,170,255))
    for k in range(-32,40,12): d.line([x+k,y-14,x+k,y+14],fill=(150,140,126,255),width=2)
# лес
rnd=random.Random(5); al=[p for l in L.values() for p in l]; tr=[]
for _ in range(9000):
    x,z=rnd.uniform(-318,318),rnd.uniform(-166,166)
    if min((x-a)**2+(z-b)**2 for a,b in al)<17**2: continue
    if abs(x-(9*math.sin(z/34)+4*math.sin(z/13+1.3)))<24: continue
    if min((abs(x)-c[2])**2+(z-c[3])**2 for c in C)<19**2: continue
    if math.hypot(abs(x)-252,z)<92: continue
    if any((x-a)**2+(z-b)**2<10**2 for a,b in tr): continue
    h=hi[int((z+170)*2)-1,int((x+324)*2)-1]
    if h>44: continue
    tr.append((x,z))
shd=Image.new('RGBA',im.size); sd=ImageDraw.Draw(shd)
for x,z in tr:
    a,b=P(x,z); sd.ellipse([a-9,b-5,a+19,b+17],fill=(18,46,30,120))
im.alpha_composite(shd.filter(ImageFilter.GaussianBlur(3))); d=ImageDraw.Draw(im)
for x,z in sorted(tr,key=lambda t:t[1]):
    a,b=P(x,z); r=rnd.uniform(9,13); g=rnd.choice([(46,118,58),(56,132,60),(40,104,60)])
    d.ellipse([a-r-2,b-r-2,a+r+2,b+r+2],fill=(24,66,40,255)); d.ellipse([a-r,b-r,a+r,b+r],fill=g+(255,))
    d.ellipse([a-r*.65,b-r*.75,a+r*.2,b+r*.05],fill=tuple(min(255,v+34) for v in g)+(255,))
# поляны лагерей
for s in(-1,1):
    for _,_,x,z in C:
        a,b=P(s*x,z); d.ellipse([a-25,b-25,a+25,b+25],fill=(150,116,70,255)); d.ellipse([a-20,b-20,a+20,b+20],fill=(200,164,104,255))
# замки
for s in(-1,1):
    a,b=P(s*252,0)
    def hexa(r): return [(a+r*2/math.sqrt(3)*math.cos(math.radians(30+60*i)),b+r*2/math.sqrt(3)*math.sin(math.radians(30+60*i))) for i in range(6)]
    d.polygon(hexa(136),fill=(60,58,66,255)); d.polygon(hexa(130),fill=(206,202,196,255)); d.polygon(hexa(114),fill=(92,88,92,255)); d.polygon(hexa(110),fill=(176,160,134,255))
    for x,y in hexa(126): d.ellipse([x-15,y-15,x+15,y+15],fill=(60,58,66,255)); d.ellipse([x-11,y-11,x+11,y+11],fill=(222,218,212,255))
im.convert('RGB').resize((1024, 537), Image.LANCZOS).save(os.path.join(sys.argv[1], 'MinimapField.png'))
