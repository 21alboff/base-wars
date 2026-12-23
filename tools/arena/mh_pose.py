"""Тело MakeHuman (MPFB) -> коренастая фигура в позе бойца. Свой LBS: масштаб кости не наследуется детьми."""
import bpy,importlib,addon_utils,math,numpy as np
from mathutils import Vector,Matrix
P='bl_ext.user_default.mpfb.'
V3=lambda *a:np.array(a,float)
nz=lambda v:v/np.linalg.norm(v)
def frame(d,k):
    d=nz(d);k=nz(k-d*(k@d));return np.stack([d,k,np.cross(d,k)],1)
NAMES={'Hips':'Hips','Spine':'Spine02','Spine1':'Spine01','Spine2':'Spine','Neck':'neck','Head':'Head'}
for s in('Left','Right'):
    for b in('Shoulder','Arm','ForeArm','Hand','UpLeg','Leg','Foot','ToeBase'):NAMES[s+b]=s+b
class Body:pass
def make(macro,targets,scales,dirs,curl=1.25,thumb_curl=.5):
    for o in list(bpy.data.objects):bpy.data.objects.remove(o)
    addon_utils.enable('bl_ext.user_default.mpfb',default_set=True,persistent=True)
    HS=importlib.import_module(P+'services.humanservice').HumanService
    TS=importlib.import_module(P+'services.targetservice').TargetService
    HP=importlib.import_module(P+'entities.objectproperties').HumanObjectProperties
    h=HS.create_human()
    for k,v in macro.items():HP.set_value(k,v,entity_reference=h)
    TS.reapply_macro_details(h)
    import glob,os
    for k,v in targets.items():
        f=glob.glob(os.path.join(bpy.utils.user_resource('EXTENSIONS'),'user_default/mpfb/data/targets/**/')+k+'.target*',recursive=True)
        TS.load_target(h,f[0],weight=v,name=k)
    rig=HS.add_builtin_rig(h,'mixamo')
    key=h.shape_key_add(name='mix',from_mix=True) if h.data.shape_keys else None
    n=len(h.data.vertices);C=np.zeros(n*3);(key.data if key else h.data.vertices).foreach_get('co',C);C=C.reshape(-1,3)
    bones=[b for b in rig.data.bones];nm=lambda b:b.name.split(':')[1]
    head={nm(b):np.array(b.head_local) for b in bones};tail={nm(b):np.array(b.tail_local) for b in bones};par={nm(b):nm(b.parent) if b.parent else None for b in bones}
    M={};R={};newhead={}
    # кисть: оси сгиба пальцев
    for b in [nm(b) for b in bones]:
        p=par[b];ax=nz(tail[b]-head[b]);r=np.eye(3) if p is None else R[p]
        if b in dirs:
            d=dirs[b]
            if len(d)==3:   # направление + куда смотрит ряд костяшек
                pass
            tgt,k=(d if isinstance(d,tuple) else (d,None))
            side=b[:4] if b.startswith('Left') else 'Right'
            if k is not None:
                kn=head[side+'HandIndex1']-head[side+'HandPinky1'];r=frame(tgt,k)@frame(ax,kn).T
            else:
                a0=r@ax;a1=nz(tgt);v=np.cross(a0,a1);c=a0@a1;K=np.array([[0,-v[2],v[1]],[v[2],0,-v[0]],[-v[1],v[0],0]]);r=(np.eye(3)+K+K@K/(1+c))@r
        elif 'Hand' in b and b[-1] in'123':
            side='Left' if b.startswith('Left') else 'Right'
            kn=nz(head[side+'HandIndex1']-head[side+'HandPinky1']);d=nz(head[side+'HandMiddle1']-head[side+'Hand'])
            pn=np.cross(d,kn);thumb=head[side+'HandThumb3']-head[side+'HandIndex1']
            if pn@(thumb)<0:pn=-pn
            axis=nz(np.cross(d,pn));ang=(curl if not isinstance(curl,dict) else curl[side])*(1 if 'Thumb' not in b else .35)
            if 'Thumb' in b:   # большой палец ложится поверх согнутых
                goal=(head[side+'HandMiddle1']+head[side+'HandMiddle2'])/2+pn*.045
                axis=nz(np.cross(nz(tail[b]-head[b]),nz(goal-head[b])));ang=thumb_curl
            r=r@np.array(Matrix.Rotation(ang,3,Vector(axis)))
        s=next((scales[q] for q in scales if b==q or b.replace('Left','').replace('Right','')==q or ('Hand' in b and q=='Hand')),(1,1))
        S=np.eye(3)*s[1]+np.outer(ax,ax)*(s[0]-s[1])
        nh=head[b] if p is None else M[p][0]@head[b]+M[p][1]
        A=r@S;M[b]=(A,nh-A@head[b]);R[b]=r;newhead[b]=nh
    W=np.zeros((n,len(bones)));gi={g.index:g.name for g in h.vertex_groups};idx={b.name:i for i,b in enumerate(bones)}
    grp={g.name:np.zeros(n,bool) for g in h.vertex_groups}
    for v in h.data.vertices:
        for g in v.groups:
            nm_=gi[g.group]
            if nm_ in idx:W[v.index,idx[nm_]]=g.weight
            if g.weight>0:grp[nm_][v.index]=True
    ws=W.sum(1);W[ws>0]/=ws[ws>0][:,None]
    out=np.zeros_like(C)
    for b,i in idx.items():
        A,t=M[b.split(':')[1]];out+=W[:,i:i+1]*(C@A.T+t)
    o=Body();o.faces=[tuple(p.vertices) for p in h.data.polygons];o.co=out;o.rest=C;o.grp=grp
    nt=lambda b:M[b][0]@tail[b]+M[b][1]
    floor=out[grp['body']][:,2].min();o.co[:,2]-=floor
    J={}
    for b in newhead:
        if b in NAMES:J[NAMES[b]]=newhead[b]-V3(0,0,floor)
    J['head_end']=nt('Head')-V3(0,0,floor);o.J=J
    o.knuckle={s:(newhead[s+'HandMiddle1']+newhead[s+'HandMiddle2']+newhead[s+'Hand'])/3-V3(0,0,floor) for s in('Left','Right')}
    o.grip={s:np.mean([newhead[s+'Hand'+f+q] for f in('Index','Middle','Ring','Pinky') for q in'123'],0)-V3(0,0,floor) for s in('Left','Right')}
    o.fj={s:{f:[newhead[s+'Hand'+f+q]-V3(0,0,floor) for q in'123']+[nt(s+'Hand'+f+'3')-V3(0,0,floor)] for f in('Thumb','Index','Middle','Ring','Pinky')} for s in('Left','Right')};o.wr={s:newhead[s+'Hand']-V3(0,0,floor) for s in('Left','Right')}
    o.across={s:nz(newhead[s+'HandIndex1']-newhead[s+'HandPinky1']) for s in('Left','Right')}   # ось рукояти в кулаке
    bn=list(dict.fromkeys(NAMES.values()));o.bones=bn;o.W=np.zeros((n,len(bn)))
    for b,i in idx.items():
        s=b.split(':')[1];t=NAMES.get(s) or NAMES[s[:4].replace('Righ','Right')+'Hand'] if s in NAMES or 'Hand' in s else 'Head'
        o.W[:,bn.index(t)]+=W[:,i]
    for q in list(bpy.data.objects):bpy.data.objects.remove(q)
    return o
def mesh(name,V,F):
    m=bpy.data.meshes.new(name);m.from_pydata([tuple(v) for v in V],[],F);m.update();ob=bpy.data.objects.new(name,m);bpy.context.scene.collection.objects.link(ob);return ob
def sub(b,mask):
    ids=np.where(mask)[0];mp=-np.ones(len(mask),int);mp[ids]=range(len(ids))
    return b.co[ids],[tuple(mp[list(f)]) for f in b.faces if mask[list(f)].all()],ids
SOLDIER=dict(macro=dict(gender=1.0,age=.62,muscle=.8,weight=.72,height=.4,proportions=.7,african=0,asian=0,caucasian=1),
 targets={},
 scales={'Head':(1.38,1.38),'Neck':(.55,1.15),'Spine':(.9,1.04),'Spine1':(.9,1.06),'Spine2':(.92,1.1),'UpLeg':(.76,1.1),'Leg':(.74,1.12),'Foot':(1.22,1.25),'ToeBase':(1.1,1.25),'Arm':(.88,1.12),'ForeArm':(.86,1.15),'Hand':(1.3,1.4)})
