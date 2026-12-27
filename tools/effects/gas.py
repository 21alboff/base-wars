"""Свой расчёт газа для покадровых текстур. python3 gas.py kind N out.npy|dir
Сетка N^3, давление через преобразование Фурье, перенос со сжатием ошибки (MacCormack). Кадр: луч вдоль Y, свет сверху-сбоку."""
import sys,os,numpy as np,numba as nb,scipy.fft as sf,time
from PIL import Image
from numba import njit,prange
kind,N,out=sys.argv[1],int(sys.argv[2]),sys.argv[3];os.makedirs(out,exist_ok=True);nb.set_num_threads(int(os.environ.get('TH',2)))
rng=np.random.default_rng(int(os.environ.get('SEED',4)));F=64
@njit(parallel=True,fastmath=True,cache=True)
def samp(a,X,Y,Z,o):
    n=a.shape[0]
    for i in prange(n):
        for j in range(n):
            for k in range(n):
                x=min(max(X[i,j,k],0.),n-1.001);y=min(max(Y[i,j,k],0.),n-1.001);z=min(max(Z[i,j,k],0.),n-1.001)
                a0=int(x);b0=int(y);c0=int(z);u=x-a0;v=y-b0;w=z-c0
                o[i,j,k]=((a[a0,b0,c0]*(1-w)+a[a0,b0,c0+1]*w)*(1-v)+(a[a0,b0+1,c0]*(1-w)+a[a0,b0+1,c0+1]*w)*v)*(1-u)+((a[a0+1,b0,c0]*(1-w)+a[a0+1,b0,c0+1]*w)*(1-v)+(a[a0+1,b0+1,c0]*(1-w)+a[a0+1,b0+1,c0+1]*w)*v)*u
@njit(parallel=True,fastmath=True,cache=True)
def clampfix(a,f,b,X,Y,Z):
    n=a.shape[0];o=np.empty_like(a)
    for i in prange(n):
        for j in range(n):
            for k in range(n):
                v=f[i,j,k]+.5*(a[i,j,k]-b[i,j,k]);x=int(min(max(X[i,j,k],0.),n-2.));y=int(min(max(Y[i,j,k],0.),n-2.));z=int(min(max(Z[i,j,k],0.),n-2.));lo=1e9;hi=-1e9
                for p in range(2):
                    for q in range(2):
                        for r in range(2):
                            g=a[x+p,y+q,z+r];lo=min(lo,g);hi=max(hi,g)
                o[i,j,k]=min(max(v,lo),hi)
    return o
g=np.arange(N,dtype=np.float32);I,J,K=np.meshgrid(g,g,g,indexing='ij')
def advect(fs,V,dt):
    X,Y,Z=(I-dt*V[0],J-dt*V[1],K-dt*V[2]);A,B,C=(I+dt*V[0],J+dt*V[1],K+dt*V[2]);r=[]
    for a in fs:
        f=np.empty_like(a);samp(a,X,Y,Z,f);b=np.empty_like(a);samp(f,A,B,C,b);r.append(clampfix(a,f,b,X,Y,Z))
    return r
k1=sf.fftfreq(N).astype(np.float32)*2*np.pi;kz=sf.rfftfreq(N).astype(np.float32)*2*np.pi;k1=np.where(abs(k1)>3.1,0,k1).astype(np.float32);kz=np.where(kz>3.1,0,kz).astype(np.float32);KX,KY,KZ=np.meshgrid(k1,k1,kz,indexing='ij');K2=KX**2+KY**2+KZ**2;K2[K2<1e-6]=1e9
LP=np.exp(-(np.sqrt(np.where(K2>1e8,0,K2))/1.9)**6).astype(np.float32)
def project(V,div=None):
    H=[sf.rfftn(v,workers=2) for v in V];d=1j*(KX*H[0]+KY*H[1]+KZ*H[2])
    if div is not None:d=d-sf.rfftn(div,workers=2)
    p=-d/K2;return [sf.irfftn(LP*(h-1j*k*p),s=(N,)*3,workers=2).astype(np.float32) for h,k in zip(H,(KX,KY,KZ))]
def noise(beta,cut=3):
    f=sf.rfftn(rng.standard_normal((N,)*3).astype(np.float32));k=np.sqrt(sum(q**2 for q in np.meshgrid(sf.fftfreq(N)*N,sf.fftfreq(N)*N,sf.rfftfreq(N)*N,indexing='ij')));f*=np.where(k>=cut,np.maximum(k,1)**-beta,0);a=sf.irfftn(f,s=(N,)*3).astype(np.float32);return a/a.std()
gr=lambda a,ax:(np.roll(a,-1,ax)-np.roll(a,1,ax))*.5
def confine(V,e):
    w=[gr(V[2],1)-gr(V[1],2),gr(V[0],2)-gr(V[2],0),gr(V[1],0)-gr(V[0],1)];m=np.sqrt(sum(q*q for q in w));n=[gr(m,i) for i in range(3)];l=np.sqrt(sum(q*q for q in n))+1e-5;n=[q/l for q in n]
    return [e*(n[1]*w[2]-n[2]*w[1]),e*(n[2]*w[0]-n[0]*w[2]),e*(n[0]*w[1]-n[1]*w[0])]
c=N/2;s=N/112
P=dict(blast=dict(cz=c-4*s,buoy=.035,conf=.13,cool=.050,cfade=.0,sub=2,drag=.975,dens=.24),dust=dict(cz=N*.16,buoy=.012,conf=.10,cool=.2,sub=2,drag=.965,dens=.13),flame=dict(cz=N*.13,buoy=.13,conf=.10,cool=.045,sub=2,drag=.985,dens=.03))[kind]
R=np.sqrt((I-c)**2+(J-c)**2+(K-P['cz'])**2)+1e-3;n1,n2,n3=noise(2.6,2),noise(2.4,3),noise(3.0,2);t1,t2,t3,hot=noise(2.3,5),noise(2.3,5),noise(2.3,5),noise(1.8,5);O=[(I-c)/R,(J-c)/R,(K-P['cz'])/R]
z=np.zeros((N,)*3,np.float32);rho,T=z.copy(),z.copy();V=[z.copy() for _ in range(3)];div0=None
if kind=='blast':
    b=np.clip((13*s+3.2*s*n1-R)/(3*s),0,1);rho=b*(1.1+.7*hot).clip(.15,2.6);T=b*(.95+.42*hot).clip(.25,1.45)
    sp=(6.2+2.6*n3+1.2*n1)*s;en=np.exp(-(R/(24*s))**2);V=[(o*sp+2.6*s*t)*en for o,t in zip(O,(t1,t2,t3))]
    div0=b*.55
elif kind=='dust':
    r2=np.sqrt((I-c)**2+(J-c)**2);b=np.clip((15*s+3*s*n1-r2)/(3*s),0,1)*np.clip((14*s+3*s*n2-K)/(3*s),0,1);rho=b*(1+.3*n2).clip(.2,2)
    sp=(5.6+2.4*n3)*s;V=[(I-c)/(r2+1)*sp*b*1.2,(J-c)/(r2+1)*sp*b*1.2,b*(3.4+2.0*n2)*s];div0=b*.30
# HEAT=1 — вместо цвета пишем жар (R), дым (G) и видимость: цвет задаёт игра, одна картинка годится всем классам
HEAT=os.environ.get('HEAT');RAMP=None
frames=[];t0=time.time();floor=kind!='blast';WARM=40 if kind=='flame' else 0
def render(rho,T):
    d=rho*P['dens']*(112/N)*1.0
    # свет сверху-слева
    Tr=np.ones((N,N),np.float32);Lt=np.empty_like(d)
    for k in range(N-1,-1,-1):
        Lt[:,:,k]=Tr;Tr=Tr*np.exp(-d[:,:,k]*.55);Tr=.55*Tr+.45*np.roll(Tr,1,0);Tr=.92*Tr+.04*(np.roll(Tr,1,1)+np.roll(Tr,-1,1))
    h=np.clip(T,0,1.4)
    ramp=RAMP if RAMP is not None else np.array([[0,.0,.0,.0],[.10,.05,.015,.16],[.28,.20,.05,.85],[.50,.50,.20,1.25],[.75,.95,.70,1.5],[1.1,1.5,1.35,1.7]],np.float32);em=np.stack([np.interp(h,ramp[:,0],ramp[:,i]) for i in(1,2,3)],-1).astype(np.float32)
    if HEAT:em=np.stack([np.clip(h/1.0,0,1.3)**1.3,0*h,0*h],-1).astype(np.float32)
    col=dict(blast=(.40,.34,.62),dust=(.93,.91,.88),flame=(.3,.2,.6))[kind];am=dict(blast=(.09,.08,.17),dust=(.34,.35,.38),flame=(.1,.1,.2))[kind]
    # рассеянный свет самого пламени подсвечивает дым рядом
    import scipy.ndimage as nd
    q=nd.zoom(nd.gaussian_filter(nd.zoom(em,(.25,.25,.25,1),order=1),(2,2,2,0)),(N/(N//4 if N%4==0 else round(N*.25)),)*3+(1,),order=1)[:N,:N,:N]
    S=np.zeros((N,N,3),np.float32);A=np.ones((N,N),np.float32)
    if HEAT:col=(0,1,0);am=(0,.32,0)
    sh=np.asarray(col,np.float32)*Lt[...,None]*.95+np.asarray(am,np.float32)+(q*.9*np.asarray(col,np.float32) if not HEAT else 0)
    ek=dict(blast=.30,dust=0,flame=.30)[kind]*112/N;hd=np.clip(h-.08,0,1)
    for j in range(N): # камера смотрит по +Y
        a=1-np.exp(-d[:,j]-hd[:,j]*ek*.7);S+=(A*(1-np.exp(-d[:,j])))[...,None]*sh[:,j]+(A*ek*hd[:,j]**.6)[...,None]*em[:,j];A*=1-a
    al=1-A;al=np.maximum(al,np.clip(S.max(-1),0,1)*.9);rgb=S/np.maximum(al,1e-3)[...,None];rgb=rgb/(1+.18*rgb);return np.concatenate([np.clip(rgb,0,1)**(1/1.7),np.clip(al,0,1)[...,None]],-1)[:,::-1].transpose(1,0,2)
for f in range(F+WARM):
    if f>=WARM:
        q=(render(rho,T)*255).astype(np.uint8);Image.fromarray(q).resize((256,256),Image.LANCZOS).save(f'{out}/f_{f-WARM+1:03d}.png')
    # взрыв быстр в начале и вязнет потом
    for u in range(P['sub']):
        dt=1/P['sub']*(1.0)
        if kind=='flame':
            r2=np.sqrt((I-c)**2+(J-c)**2);b=np.clip((11*s+2.5*s*np.sin(f*.7+n1)-r2)/(4*s),0,1)*np.clip((5*s-abs(K-P['cz']))/(2*s),0,1);T=np.maximum(T,b*(1.15+.25*n2).clip(.6,1.5));rho=np.maximum(rho,b*.5);V[2]=V[2]+b*.10*s
            V[0]+=b*.12*s*np.roll(n3,f*2,2);V[1]+=b*.12*s*np.roll(n1,f*3,2)
        fc=confine(V,P['conf']*s);V=[v*P['drag']**dt+dt*q for v,q in zip(V,fc)];tq=dt*(.16 if kind=='blast' else .10 if kind=='dust' else .16)*s*np.exp(-max(0,f-WARM)/26);sh=(f*2)%N;V=[v+tq*np.roll(t,sh,2)*np.clip(rho*2,0,1) for v,t in zip(V,(t1,t2,t3))];V[2]=V[2]+dt*P['buoy']*s*(T*1.6+.12*rho)
        if floor:V[2][:,:,:3]=np.maximum(V[2][:,:,:3],0)
        dv=None
        if div0 is not None and f<5:dv=np.clip(rho,0,1)*(1.5 if kind=='blast' else .8)*(1-f/5)*.35
        V=project(V,dv)
        *V,rho,T=advect([*V,rho,T],V,dt)
        ed=np.minimum.reduce([I,J,N-1-I,N-1-J,N-1-K]+([] if floor else [K]));ed=np.clip(ed/(7*s),0,1);rho*=ed;T*=ed
        T=np.maximum(0,T-dt*P['cool']*(.25+T*.9));rho*=1-dt*(dict(blast=.010,dust=.012,flame=.05)[kind]+.055*max(0,(f-WARM-34)/30 if kind!='flame' else 0))
        if kind!='flame' and f>40:rho=np.maximum(0,rho-dt*.0045*(f-40)/10)
print(kind,time.time()-t0)
