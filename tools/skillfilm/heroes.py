"""Герои для съёмки показов способностей: из готовых бойцов со скелетом, без Meshy и кредитов.

    python3 tools/skillfilm/heroes.py МОДЕЛИ ПАПКА     # МОДЕЛИ — папка hdcloud, нужны rigs/*/rigged.glb

Маг — пиратский стрелок, Лиходей — пират с саблей, Повелитель мёртвых — копейщик Королевства. Оружие, щиты и кисти
срезаются, одежда перекрашивается в цвета класса. Перчатки, шляпу, плащ и оружие надевает tests/preview/skillfilm.mjs.
Нужны numpy, scipy, matplotlib, pillow, pygltflib.
"""
import json,io,os,sys
import numpy as np
from pygltflib import GLTF2
from PIL import Image
D={i['name']:i for i in json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'hdcloud', 'units-rig.json')))['items']}
CT={5121:np.uint8,5123:np.uint16,5125:np.uint32,5126:np.float32}; N={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4,'MAT4':16}
def acc(g,i):
    a=g.accessors[i];v=g.bufferViews[a.bufferView];b=g.binary_blob();o=(v.byteOffset or 0)+(a.byteOffset or 0);t=CT[a.componentType];n=N[a.type]
    if v.byteStride and v.byteStride!=n*np.dtype(t).itemsize:
        return np.stack([np.frombuffer(b,t,n,o+k*v.byteStride) for k in range(a.count)])
    return np.frombuffer(b,t,a.count*n,o).reshape(a.count,n)
def rgb2hsv(a):
    import matplotlib.colors as mc; return mc.rgb_to_hsv(a)
def main(src,name,recolor,pad,keep):
    g=GLTF2().load(os.path.join(sys.argv[1], 'rigs', src, 'rigged.glb'));p=g.meshes[0].primitives[0];P=acc(g,p.attributes.POSITION).astype(float);I=acc(g,p.indices).reshape(-1,3)
    J=acc(g,p.attributes.JOINTS_0);Wt=acc(g,p.attributes.WEIGHTS_0);names=[g.nodes[j].name for j in g.skins[0].joints]
    H=D[src]['height'];s=H/np.ptp(P[:,1]);Q=P*s;Q[:,1]-=Q[:,1].min()
    Q[:,0]-=0
    print(src,'bbox',Q.min(0).round(2),Q.max(0).round(2))
    ibm=acc(g,g.skins[0].inverseBindMatrices).reshape(-1,4,4).transpose(0,2,1)
    bind=np.linalg.inv(ibm)[:,:3,3]
    # суставы в тех же осях, что вершины
    B=bind*s;B[:,1]-=(P[:,1].min()*s)
    hands={n:B[names.index(n)] for n in('RightHand','LeftHand')};print({k:v.round(2) for k,v in hands.items()})
    kill=np.zeros(len(P),bool)
    for it in D[src]['items']:
        if it['type']=='capsule':
            a,b=np.array(it['a']),np.array(it['b']);d=b-a;t=np.clip(((Q-a)@d)/(d@d),0,1);inside=np.linalg.norm(Q-(a+t[:,None]*d),axis=1)<it['r']+pad
        else: inside=((Q>np.array(it['lo'])-pad)&(Q<np.array(it['hi'])+pad)).all(1)
        kill|=inside
    near=np.zeros(len(P),bool)
    for h in hands.values(): near|=np.linalg.norm(Q-h,axis=1)<keep
    W=np.zeros((len(P),len(names)))
    for k in range(4): np.add.at(W,(np.arange(len(P)),J[:,k]),Wt[:,k])
    bone=np.array(names)[W.argmax(1)]
    body=~np.isin(bone,['RightHand','LeftHand'])
    # кисти меняем на перчатки: режем всё вокруг кисти
    k2=kill|near
    if name=='necro': k2|=(Q[:,0]>.3)&~np.isin(bone,['LeftArm','LeftShoulder'])&(Q[:,1]<1.02)|((Q[:,0]>.2)&(Q[:,2]>.1)&(Q[:,1]<1.25)&(Q[:,1]>.2))
    if name=='mage': k2|=(Q[:,1]>1.555)
    tri=~k2[I].any(1)
    # только самый большой связный кусок
    from scipy.sparse import coo_matrix
    from scipy.sparse.csgraph import connected_components
    _,w=np.unique(Q.round(4),axis=0,return_inverse=True);w=w.ravel();F=w[I[tri]]
    c=connected_components(coo_matrix((np.ones(len(F)*2),(F[:,[0,1]].ravel(),F[:,[1,2]].ravel())),shape=(w.max()+1,)*2),directed=False)[1]
    lab=c[F[:,0]];cnt=np.bincount(lab);idx=np.where(tri)[0];tri[:]=False;tri[idx[cnt[lab]>60]]=True
    print('осталось',tri.sum(),'из',len(I))
    I2=I[tri]
    b=bytearray(g.binary_blob());a=g.accessors[p.indices];v=g.bufferViews[a.bufferView];o=(v.byteOffset or 0)+(a.byteOffset or 0)
    raw=I2.astype(CT[a.componentType]).tobytes();b[o:o+len(raw)]=raw;a.count=len(I2)*3
    # картинка
    im=g.images[0];iv=g.bufferViews[im.bufferView];o=iv.byteOffset or 0;t=Image.open(io.BytesIO(bytes(b[o:o+iv.byteLength]))).convert('RGB')
    A=np.asarray(t).astype(np.float32)/255
    A=recolor(A,rgb2hsv(A));q=io.BytesIO();Image.fromarray((np.clip(A,0,1)*255).astype(np.uint8)).save(q,'JPEG',quality=93)
    while len(b)%4:b.append(0)
    iv.byteOffset=len(b);iv.byteLength=len(q.getvalue());iv.byteStride=None;b+=q.getvalue();im.mimeType='image/jpeg'
    while len(b)%4:b.append(0)
    g.buffers[0].byteLength=len(b);g.set_binary_blob(bytes(b));g.save(os.path.join(sys.argv[2], name + '.glb'))
def tint(A,m,c,gain=1.0):
    L=(A@np.array([.3,.59,.11]))[...,None];T=L*np.array(c)/max(1e-3,np.dot(c,[.3,.59,.11]))*gain
    return A*(1-m[...,None])+T*m[...,None]
def soft(x,a,b): return np.clip((x-a)/(b-a),0,1)
def mage(A,h):
    H,S,V=h[...,0],h[...,1],h[...,2]
    skin=soft(S,.3,.42)*soft(V,.5,.62)*(H<.11)
    trim=soft(V,.42,.55)*(1-skin)*soft(S,.2,.3)
    cloth=(1-skin)*(1-trim)*(1-soft(V,.55,.7))
    A=tint(A,cloth,(.30,.33,.72),1.75);return tint(A,trim,(.95,.75,.35),1.25)
def rogue(A,h):
    H,S,V=h[...,0],h[...,1],h[...,2]
    red=((H<.045)|(H>.95))*soft(S,.5,.6); skin=soft(S,.25,.4)*soft(V,.5,.6)*(H<.12)*(1-red)
    A=tint(A,red,(.13,.50,.28),1.2)
    vest=(1-red)*(1-skin)*(1-soft(V,.22,.32))*(1-soft(S,.5,.6));A=tint(A,vest,(.24,.38,.27),1.5)
    light=(1-red)*(1-skin)*soft(V,.45,.55)*(1-soft(S,.2,.3));return tint(A,light*.35,(.6,.75,.5),.9)
def necro(A,h):
    H,S,V=h[...,0],h[...,1],h[...,2]
    skin=soft(S,.38,.5)*soft(V,.45,.6)*(H<.1)
    light=(1-skin)*soft(V,.42,.55)*(H>.05)*(H<.2);A=tint(A,light,(.36,.20,.48),.5)
    rest=(1-skin)*(1-light);return tint(A,rest*.7,(.42,.38,.52),.85)
if __name__=='__main__':
    os.makedirs(sys.argv[2], exist_ok=True)
    main('Pirates_Archer','mage',mage,.045,.09);main('Pirates_Spear','rogue',rogue,.05,.12);main('Kingdom_Spear','necro',necro,.05,.09)
