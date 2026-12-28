import numpy as np,glob
from PIL import Image
import scipy.ndimage as nd
from scipy.spatial import cKDTree
rng=np.random.default_rng(7);O='/tmp/vfx/tex/'
def atlas(d,n):
    A=np.zeros((1024,1024,4),np.uint8)
    for i,f in enumerate(sorted(glob.glob(f'/tmp/vfx/{d}/f_*.png'))):
        q=np.asarray(Image.open(f)).astype(np.float32);q=(q[78:238,48:208] if d=='hflame' else q);q=(np.asarray(Image.fromarray(q.astype(np.uint8)).resize((256,256),3)).astype(np.float32) if d=='hflame' else q);al=q[...,3:]/255;p=np.concatenate([q[...,:3]*al,q[...,3:]],-1)
        if d=='hflame':p[-110:]*=np.linspace(1,0,110)[:,None,None]**1.7
        if d=='hdust':p[-60:]*=np.linspace(1,0,60)[:,None,None]**1.2
        p=p.reshape(128,2,128,2,4).mean((1,3));p[...,:3]/=np.maximum(p[...,3:]/255,1e-3)
        A[i//8*128:i//8*128+128,i%8*128:i%8*128+128]=p.clip(0,255)
    Image.fromarray(A).save(O+n+'.png')
for d,n in(('b80a','blast1'),('b80b','blast2'),('hflame','flame'),('hdust','dust')):atlas(d,n)
def fb(shape,beta,sx=1,sy=1):
    f=np.fft.rfft2(rng.standard_normal(shape));ky=np.fft.fftfreq(shape[0])[:,None]*shape[0]*sy;kx=np.fft.rfftfreq(shape[1])[None]*shape[1]*sx
    k=np.maximum(np.hypot(kx,ky),1);a=np.fft.irfft2(f*k**-beta,s=shape);a=(a-a.mean())/a.std();return a
save=lambda n,r,g,a:Image.fromarray((np.stack([r,g,0*r,a],-1).clip(0,1)*255).astype(np.uint8)).save(O+n+'.png')
# след клинка: u вдоль дуги (1 — остриё), v от середины к краю. R жар, G волокна (по ним след тает), A видимость
H,W=256,1024;u=np.linspace(0,1,W)[None];v=np.linspace(0,1,H)[:,None]
fi=fb((H,W),1.35,sx=9,sy=1);fi2=fb((H,W),1.0,sx=22,sy=1);n=fb((H,W),2.2,3,1)
edge=.93-.06*(1-u)-.02*n*(1-u);inn=edge-(.06+.74*np.sin(np.pi*np.clip(u*.86+.1,0,1))**1.2*(.35+.65*u))
k=np.clip((v-inn)/(edge-inn),0,1);on=1/(1+np.exp((v-edge)*140));body=k**1.7*on
st=np.clip(.55+.33*fi+.2*fi2,0,1.3);line=np.exp(-((v-edge+.035)/.028)**2)
heat=(body*(.35+.75*st)+.95*line+.5*k**7*on);tap=np.clip(u/.35,0,1)**1.3*np.clip((1-u)/.14,0,1)**.8
save('slash',(heat*tap)[::-1],np.clip(.5+.28*fi+.12*n,0,1)[::-1],(np.clip(body*(.25+1.0*st)+line,0,1)*tap)[::-1])
# трещины: ячейки, края тонкие и рваные
def cracks(name,cells,S=1024,line=False):
    y,x=np.mgrid[0:S,0:S]/S*2-1;wx,wy=fb((S,S),1.75)*.05,fb((S,S),1.75)*.05
    r=np.hypot(x,y);m=600;rr=rng.random(m)**.5*1.3;a=rng.random(m)*6.283;P=np.stack([rr*np.cos(a),rr*np.sin(a)],1)[:cells]
    T=cKDTree(P);q=np.stack([(x+wx).ravel(),(y+wy).ravel()],1);d,i=T.query(q,k=2,workers=4);p,p2=P[i[:,0]],P[i[:,1]]
    e=(((p2+p)/2-q)*(p2-p)).sum(1)/np.linalg.norm(p2-p,axis=1);e=e.reshape(S,S);cell=(np.sin(i[:,0]*12.9898)*43758.5%1).reshape(S,S)
    w=.004+.016*np.clip(1-r,0,1)*(1+.5*fb((S,S),1.6));w=np.maximum(w,.002);h=np.exp(-(e/w)**2)+.33*np.exp(-e/(.035*(1.1-r).clip(.1,1)+.004))
    P=np.random.default_rng(cells).uniform(-1.3,1.3,(330,2));d,i=cKDTree(P).query(q,k=2,workers=4);p,p2=P[i[:,0]],P[i[:,1]];e2=((((p2+p)/2-q)*(p2-p)).sum(1)/np.linalg.norm(p2-p,axis=1)).reshape(S,S);h=np.maximum(h,.62*np.exp(-(e2/.0045)**2)*np.clip(.5+.6*fb((S,S),2.2),0,1)*np.exp(-e/.09))
    lim=1/(1+np.exp((r-.80+.09*fb((S,S),2.2))*26));lone=1/(1+np.exp((r-.97+.06*fb((S,S),2.2))*30));h=h*lone*(.35+.65*lim)
    gr=fb((S,S),1.3);ch=lim*(.62+.13*gr+.25*(cell-.5))
    save(name,h,np.clip(.45+.18*gr+.35*(cell-.5),0,1),np.clip(ch+h,0,1))
cracks('crack1',46);cracks('crack2',30)
S=(128,1024);y=np.linspace(-1,1,128)[:,None];x=np.linspace(0,1,1024)[None];w=.5*fb((1,1024),1.25)*.16;e=np.abs(y-w);tp=np.clip(np.minimum(x/.12,(1-x)/.3),0,1);wd=(.05+.09*tp)*(1+.35*fb((1,1024),1.2))
g=np.exp(-(e/np.maximum(wd,.02))**2)+.25*np.exp(-e/.12);save('groove',g*tp,.35+.15*fb(S,1.3),np.clip(np.exp(-(e/.33)**2)*.85*(1+.3*fb(S,1.4))+g,0,1)*tp)
# вспышка: ядро, лучи, длинная горизонтальная полоса
y,x=np.mgrid[-1:1:512j,-1:1:512j];r=np.hypot(x,y);a=np.arctan2(y,x);rays=sum(np.exp(-np.abs(np.sin(a/1-q))*s)*np.exp(-r*l)*b for q,s,l,b in[(rng.random()*3.14,rng.uniform(25,70),rng.uniform(4,9),rng.uniform(.3,.8))for _ in range(13)])
star=np.exp(-(r/.09)**2)*1.2+.35*np.exp(-r*7)+rays+np.exp(-np.abs(y)*95)*np.exp(-np.abs(x)*2.6)*.95+np.exp(-np.abs(x)*80)*np.exp(-np.abs(y)*6)*.5;star*=np.clip((1-r)/.3,0,1);save('star',star,star*0,star)
gl=np.exp(-(r/.33)**2)*np.clip((1-r)/.4,0,1);save('glow',gl,gl*0,gl)
ring=np.exp(-((r-.86-.012*fb((512,512),2))/.02)**2)+.55*np.clip((r-.45)/.41,0,1)**3*(r<.87)*(.6+.35*np.clip(fb((512,512),1.2),-1,2));save('ring',ring,ring*0,ring)
# облака для тёмного неба
c=fb((512,1024),1.75,1,2);c=np.clip(.5+.24*c,0,1);save('cloud',c,c,np.ones_like(c))
# кость: пятна и трещины
b=np.clip(.72+.09*fb((256,256),1.6)+.03*fb((256,256),.7),0,1);z=np.clip(1-np.abs(fb((256,256),1.5))*5,0,1);Image.fromarray((np.stack([b-.25*z]*3,-1).clip(0,1)*255).astype(np.uint8)).save(O+'bone.png');Image.fromarray((np.stack([z]*3,-1)*255).astype(np.uint8)).save(O+'vein.png')
T=Image.new('RGB',(1536,768),(60,70,50))
for i,n in enumerate(['slash','crack1','crack2','groove','star','ring','cloud','flame']):q=Image.open(O+n+'.png').resize((384,384 if n not in('slash','groove') else 96));T.paste(q,(i%4*384,i//4*384),q)
T.save('/tmp/vfx/t.jpg')
