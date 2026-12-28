// Рисует кадры, которые напечатал attackfilm.luau (запускает attackfilm.py). Нужен пакет three: THREE=папка/node_modules/three
// Ленты, картинки и частицы смешиваются как в Roblox: LightEmission 0 — обычная краска, 1 — чистое свечение.
import { createServer } from "node:http";
import { mkdirSync, readFileSync, writeFileSync, existsSync } from "node:fs";
import { createRequire } from "node:module";
import { join, basename } from "node:path";

const [dump, beast, fx, tex, out, filter = "", every = "1"] = process.argv.slice(2);
const THREE_DIR = process.env.THREE;
const W = +(process.env.W || 1280), H = +(process.env.H || 720);
const page = `<!doctype html><body style="margin:0;background:#000"><script type="importmap">{"imports":{"three":"/three/build/three.module.js","three/addons/":"/three/examples/jsm/"}}</script>
<script type="module">
import * as T from "three";
import { GLTFLoader } from "three/addons/loaders/GLTFLoader.js";
import { EffectComposer } from "three/addons/postprocessing/EffectComposer.js";
import { RenderPass } from "three/addons/postprocessing/RenderPass.js";
import { UnrealBloomPass } from "three/addons/postprocessing/UnrealBloomPass.js";
import { OutputPass } from "three/addons/postprocessing/OutputPass.js";
const W=${W},H=${H};
const r=new T.WebGLRenderer({antialias:true,preserveDrawingBuffer:true});r.setSize(W,H);document.body.append(r.domElement);
r.shadowMap.enabled=true;r.shadowMap.type=T.PCFSoftShadowMap;r.toneMapping=T.NoToneMapping;
const S=new T.Scene(),WOOD=[],MEADOW=[],SAND=[];S.fog=new T.Fog(0xd9a98c,45,120);
const cam=new T.PerspectiveCamera(50,W/H,.1,400);
// закатное небо
{const c=document.createElement('canvas');c.width=4;c.height=256;const g=c.getContext('2d'),l=g.createLinearGradient(0,0,0,256);l.addColorStop(0,'#4a5080');l.addColorStop(.55,'#c98d80');l.addColorStop(.8,'#eeb48c');l.addColorStop(1,'#eeb48c');g.fillStyle=l;g.fillRect(0,0,4,256);const t=new T.CanvasTexture(c);t.colorSpace=T.SRGBColorSpace;S.background=t}
S.add(new T.HemisphereLight(0xcfd4ff,0x6a7a48,1.5));
const sun=new T.DirectionalLight(0xffd9b0,2.6);sun.position.set(-14,24,12);sun.castShadow=true;sun.shadow.mapSize.set(2048,2048);Object.assign(sun.shadow.camera,{left:-26,right:26,top:26,bottom:-26,near:1,far:80});sun.shadow.bias=-.0006;sun.shadow.normalBias=.04;S.add(sun);
// луг: пятна травы и дорожка
let seed=5;const rnd=()=>(seed=(seed*16807)%2147483647)/2147483647;
{const n=1024,c=document.createElement('canvas');c.width=c.height=n;const g=c.getContext('2d');g.fillStyle='#64783f';g.fillRect(0,0,n,n);
 for(let i=0;i<900;i++){const x=rnd()*n,y=rnd()*n,q=8+rnd()*46;g.fillStyle=['rgba(88,110,54,.25)','rgba(124,136,72,.22)','rgba(150,132,84,.16)','rgba(70,92,48,.25)'][i%4];g.beginPath();g.ellipse(x,y,q,q*(.5+rnd()*.5),rnd()*6,0,7);g.fill()}
 for(let i=0;i<26000;i++){const x=rnd()*n,y=rnd()*n;g.strokeStyle=['rgba(120,148,74,.5)','rgba(66,88,44,.5)','rgba(160,162,96,.35)'][i%3];g.beginPath();g.moveTo(x,y);g.lineTo(x+rnd()*5-2.5,y-3-rnd()*5);g.stroke()}
 const t=new T.CanvasTexture(c);t.colorSpace=T.SRGBColorSpace;t.wrapS=t.wrapT=T.RepeatWrapping;t.repeat.set(10,10);t.anisotropy=8;
 const m=new T.Mesh(new T.PlaneGeometry(300,300),new T.MeshStandardMaterial({map:t,roughness:1}));m.rotation.x=-Math.PI/2;m.receiveShadow=true;S.add(m);
 // кустики травы и ели вдалеке
 const blade=new T.ConeGeometry(.05,.55,3),gm=new T.InstancedMesh(blade,new T.MeshStandardMaterial({color:0x8ea257,roughness:1}),2600),M=new T.Matrix4(),q=new T.Quaternion(),e=new T.Euler();
 for(let i=0;i<2600;i++){const R=6+rnd()*40,a=rnd()*6.28;e.set(rnd()*.6-.3,rnd()*6,rnd()*.6-.3);q.setFromEuler(e);const s=.6+rnd()*.9;M.compose(new T.Vector3(Math.cos(a)*R,.2*s,Math.sin(a)*R-5),q,new T.Vector3(s,s,s));gm.setMatrixAt(i,M);gm.setColorAt(i,new T.Color().setHSL(.2+rnd()*.05,.35,.36+rnd()*.12))}S.add(gm);
 for(let i=0;i<42;i++){const a=rnd()*6.28,R=38+rnd()*32,h=9+rnd()*8,x=Math.cos(a)*R,z=Math.sin(a)*R-6;for(let k=0;k<3;k++){const c=new T.Mesh(new T.ConeGeometry(h*(.27-.06*k),h*.45,8),new T.MeshStandardMaterial({color:new T.Color().setHSL(.29+rnd()*.05,.3,.22+k*.03),roughness:1,flatShading:true}));c.position.set(x,h*(.32+.24*k),z);S.add(c);WOOD.push(c)}}
 MEADOW.push(m,gm)}
// песок арены: круглая стена, ворота, трибуны ступенями
{const n=512,c=document.createElement('canvas');c.width=c.height=n;const g=c.getContext('2d');g.fillStyle='#c9a470';g.fillRect(0,0,n,n);for(let i=0;i<9000;i++){g.fillStyle=['rgba(236,206,150,.35)','rgba(150,112,70,.3)','rgba(120,88,56,.18)'][i%3];const q=1+rnd()*3;g.fillRect(rnd()*n,rnd()*n,q*2,q)}
 for(let i=0;i<60;i++){g.fillStyle='rgba(140,104,66,.10)';g.beginPath();g.ellipse(rnd()*n,rnd()*n,20+rnd()*50,10+rnd()*30,rnd()*6,0,7);g.fill()}
 const t=new T.CanvasTexture(c);t.colorSpace=T.SRGBColorSpace;t.wrapS=t.wrapT=T.RepeatWrapping;t.repeat.set(9,9);t.anisotropy=8;
 const f=new T.Mesh(new T.PlaneGeometry(200,200),new T.MeshStandardMaterial({map:t,roughness:1}));f.rotation.x=-Math.PI/2;f.receiveShadow=true;SAND.push(f);
 const stone=(k)=>new T.MeshStandardMaterial({color:new T.Color().setHSL(.08,.22,.36+.05*k),roughness:.95,side:T.DoubleSide});
 for(let k=0;k<5;k++){const R=48+k*4,h=8+k*4;const w=new T.Mesh(new T.CylinderGeometry(R,R,h,48,1,true),stone(k%2));w.position.y=h/2;w.position.z=-3;const top=new T.Mesh(new T.RingGeometry(R,R+4,48),stone(1-k%2));top.rotation.x=-Math.PI/2;top.position.set(0,h,-3);SAND.push(w,top)}
 const gate=new T.Mesh(new T.BoxGeometry(12,13,3),new T.MeshStandardMaterial({color:0x120d0a}));gate.position.set(0,6.5,44.6);const arch=new T.Mesh(new T.BoxGeometry(16,16,2),stone(2));arch.position.set(0,8,45.6);SAND.push(gate,arch);
 for(const o of SAND){o.visible=false;S.add(o)}}
window.stage=(name)=>{const sand=/intro|boss|duel/.test(name),run=/walk|turn/.test(name);for(const o of SAND)o.visible=sand;for(const o of MEADOW)o.visible=!sand;for(const o of WOOD)o.visible=!sand&&(!run||Math.hypot(o.position.x,o.position.z)>200);S.fog.near=sand?70:45;cam.fov=50;cam.updateProjectionMatrix()}
const comp=new EffectComposer(r,new T.WebGLRenderTarget(W,H,{samples:4,type:T.HalfFloatType}));comp.addPass(new RenderPass(S,cam));comp.addPass(new UnrealBloomPass(new T.Vector2(W/2,H/2),.16,.45,.95));comp.addPass(new OutputPass());
const load=u=>new Promise((ok,no)=>new GLTFLoader().load(u,ok,0,no));
const TEX={},GEO={};
for(const n of ['leaf','petal','flower','swirl','glow','puff']){TEX[n]='Fx'+n[0].toUpperCase()+n.slice(1)}
for(let i=0;i<4;i++){TEX['slash'+(i+1)]='FxSlash'+i;TEX['edge'+(i+1)]='FxEdge'+i}
TEX.spark='FxGlow';
for(const k in TEX){const t=await new T.TextureLoader().loadAsync('/tex/'+TEX[k]+'_color.png');t.colorSpace=T.SRGBColorSpace;t.anisotropy=4;TEX[k]=t}
// имя босса кистью (BossSign): N картинка место вправо вверх размер вырез видимость докуда-довели-кисть вдоль
const SIGN={};const NAMED=['','wolf','pair','boar','pack','golem','troll','boars','council','funk','king'];for(const i of [1,2,3,4,5,6,7,8,9,10])for(const n of ['ru','en','back'].map(x=>i+'_'+x))try{const t=await new T.TextureLoader().loadAsync('/sign/'+NAMED[i]+'_'+n.split('_')[1]+'.png');t.colorSpace=T.SRGBColorSpace;t.anisotropy=8;SIGN[n]=t}catch(e){}
let signs=0;function sign(w){const t=SIGN[w[1]];if(!t)return;const M=mat(v(w[2]),v(w[3]),v(w[4])),s=v(w[5]),q=v(w[6]),W0=t.image.width,H0=t.image.height;
 const g=new T.PlaneGeometry(s[0],s[1]),uv=g.attributes.uv;for(let i=0;i<4;i++)uv.setXY(i,(q[0]+uv.getX(i)*q[2])/W0,1-(q[1]+(1-uv.getY(i))*q[3])/H0);
 const m=new T.ShaderMaterial({transparent:true,depthWrite:false,side:T.DoubleSide,uniforms:{map:{value:t},a:{value:+w[7]},k:{value:+w[8]},x:{value:w[9]=='x'?1:0}},
  vertexShader:'varying vec2 u,p;attribute vec2 cell;void main(){u=uv;p=cell;gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.);}',
  fragmentShader:'uniform sampler2D map;uniform float a,k,x;varying vec2 u,p;void main(){vec4 t=texture2D(map,u);float s=x>.5?p.x:1.-p.y;float e=1.-smoothstep(k*1.1-.09,k*1.1-.01,s);gl_FragColor=vec4(t.rgb*1.05,t.a*a*e);}'});
 g.setAttribute('cell',new T.Float32BufferAttribute([0,1,1,1,0,0,1,0],2));const o=keep(new T.Mesh(g,m));o.matrixAutoUpdate=false;o.matrix.copy(M);o.frustumCulled=false;o.renderOrder=2000+signs++;o.userData.own=true;o.userData.mat=m}
for(const n of ['Fx_Rock1','Fx_Rock2','Fx_Rock3','Fx_Fang','Fx_Shard']){const g=await load('/fx/'+n+'/model.glb');let geo;g.scene.traverse(o=>{if(o.isMesh)geo=o.geometry.clone()});geo.rotateY(Math.PI);geo.computeBoundingBox();const b=geo.boundingBox,c=b.getCenter(new T.Vector3()),s=b.getSize(new T.Vector3());geo.translate(-c.x,-c.y,-c.z);geo.scale(1/s.x,1/s.y,1/s.z);GEO[n]=geo}
// существо: кости двигает настоящий CreepLife
const bg=await load('/beast.glb');let SK;bg.scene.traverse(o=>{if(o.isSkinnedMesh)SK=o});
const bones=SK.skeleton.bones,inv=SK.skeleton.boneInverses,rest=inv.map(m=>m.clone().invert()),BM=SK.material;
SK.frustumCulled=false;SK.castShadow=true;SK.removeFromParent();S.add(SK);SK.matrixAutoUpdate=false;SK.matrixWorldAutoUpdate=false;SK.matrix.identity();SK.matrixWorld.identity();SK.bindMode='detached';SK.bindMatrix.identity();SK.bindMatrixInverse.identity();
BM.roughness=.85;BM.metalness=0;
const F=new T.Matrix4().makeScale(-1,1,-1);
const v=s=>s.split(',').map(Number);
function mat(p,x,y,s=[1,1,1]){const X=new T.Vector3(...x),Y=new T.Vector3(...y),Z=X.clone().cross(Y);return new T.Matrix4().makeBasis(X.multiplyScalar(s[0]),Y.multiplyScalar(s[1]),Z.multiplyScalar(s[2])).setPosition(...p)}
function setBeast(w){const k=+w[1],white=w[2]=='1',root=mat(v(w[3]),v(w[4]),v(w[5]),[k,k,k]);
 for(const part of w[6].split(';')){const a=part.split(',');const b=bones.findIndex(x=>x.name==a[0]);if(b<0)continue;const n=a.slice(1).map(Number);const M=mat(n.slice(0,3),n.slice(3,6),n.slice(6,9));
  bones[b].matrixAutoUpdate=false;bones[b].matrixWorldAutoUpdate=false;bones[b].matrixWorld.copy(root).multiply(M).multiply(F).multiply(rest[b])}
 for(let i=0;i<bones.length;i++)SK.skeleton.boneMatrices&&0;SK.skeleton.update();
 BM.emissive.set(white?0xffffff:0);BM.emissiveIntensity=white?.45:0}
// ещё существа в кадре (bossacts.luau): A номер|модель|рост|место|кости
const HERD={},GL={};
window.herd=async(list)=>{for(const k in HERD){S.remove(HERD[k].m);delete HERD[k]}for(const[i,n]of list){GL[n]=1;const g=await load('/beasts/'+n+'/model.glb');let m;g.scene.traverse(o=>{if(o.isSkinnedMesh)m=o});
 m.removeFromParent();S.add(m);Object.assign(m,{frustumCulled:false,castShadow:true,matrixAutoUpdate:false,matrixWorldAutoUpdate:false,bindMode:'detached'});m.matrix.identity();m.matrixWorld.identity();m.bindMatrix.identity();m.bindMatrixInverse.identity();m.material.roughness=.85;m.material.metalness=0;
 HERD[i]={m,bones:m.skeleton.bones,rest:m.skeleton.boneInverses.map(x=>x.clone().invert())}}SK.visible=!list.length};
function setHerd(w){const h=HERD[w[1]];if(!h)return;const k=+w[3],root=mat(v(w[4]),v(w[5]),v(w[6]),[k,k,k]);
 for(const part of w[7].split(';')){const a=part.split(','),b=h.bones.findIndex(x=>x.name==a[0]);if(b<0)continue;const n=a.slice(1).map(Number);h.bones[b].matrixAutoUpdate=false;h.bones[b].matrixWorldAutoUpdate=false;h.bones[b].matrixWorld.copy(root).multiply(mat(n.slice(0,3),n.slice(3,6),n.slice(6,9))).multiply(F).multiply(h.rest[b])}
 h.m.skeleton.update()}
// цельные вещи (трон): T модель рост место
const THING={};window.things=async(list)=>{for(const n of list)if(!THING[n]){const g=await load('/beasts/'+n+'/model.glb');THING[n]=g.scene;S.add(g.scene);g.scene.matrixAutoUpdate=false;g.scene.traverse(o=>{if(o.isMesh){o.castShadow=o.receiveShadow=true;o.material.metalness=0;o.material.metalnessMap=null}})}};
const HALF=new T.Matrix4().makeScale(-1,1,-1);
function thing(w){const o=THING[w[1]],k=+w[2];o.visible=true;o.matrix.copy(mat(v(w[3]),v(w[4]),v(w[5]),[k,k,k])).multiply(HALF);o.matrixWorldNeedsUpdate=true}
// картинки «Могильного пламени» (BlazeFx): листы 8 × 8 и ленты; лежат в BLAZE, модели рук, призрака и черепа тоже
const BT={};window.blaze=async list=>{for(const n of list)if(!BT[n]&&!n.startsWith('Fx_Hand')&&!/^Fx_(Wraith|Skull)$/.test(n)){const t=await new T.TextureLoader().loadAsync('/blaze/'+n+'.png');t.colorSpace=T.SRGBColorSpace;t.anisotropy=4;BT[n]=t}else if(!BT[n]){const g=(await load('/blaze/'+n+'/model.glb')).scene;let q,m;g.updateMatrixWorld(true);g.traverse(o=>{if(o.isMesh){q=o.geometry.clone();q.applyMatrix4(o.matrixWorld);m=o.material}});q.rotateY(Math.PI);q.computeBoundingBox();const b=q.boundingBox,c=b.getCenter(new T.Vector3()),s=b.getSize(new T.Vector3());q.translate(-c.x,-c.y,-c.z);q.scale(1/s.x,1/s.y,1/s.z);m.metalness=0;GEO[n]=q;BT[n]=m}};
const fetchable=t=>t[0]=='@'?BT[t.slice(1)]:TEX[t];
const GLOW=[];let glows=0;function glowLight(w){let l=GLOW[glows++];if(!l){if(glows>6)return;l=new T.PointLight(0xffffff,0,20,1.4);GLOW.push(l);S.add(l)}l.position.set(...v(w[1]));l.color.copy(col(v(w[2])));l.distance=+w[3]*1.3;l.intensity=+w[4]*5}
function fleck(w){const gr=+w[14]||8;const P=new T.Vector3(...v(w[2])),s=+w[3]/2,q=1/(1+ +w[6]),fr=+w[10],mode=+w[11],R=new T.Vector3().setFromMatrixColumn(cam.matrixWorld,0);let U=new T.Vector3().setFromMatrixColumn(cam.matrixWorld,1),a=w[5]/57.3;const C=cam.position.clone().sub(P).normalize();
 if(mode==1){U.set(0,1,0);a=0}else if(mode==2){U.set(...v(w[12]));if(U.length()<.01)U.set(0,1,0);U.normalize();R.crossVectors(U,C).normalize();a=0}
 P.addScaledVector(C,+w[13]);const pts=[],uv=[];for(const[i,j]of[[-1,-1],[1,-1],[-1,1],[1,1]]){const x=(i*Math.cos(a)-j*Math.sin(a))*q,y=i*Math.sin(a)+j*Math.cos(a);const p=P.clone().addScaledVector(R,x*s).addScaledVector(U,y*s*(1+ +w[6]*.35));pts.push(p.x,p.y,p.z);const X=(i+1)/2,Y=(j+1)/2;if(fr>=0)uv.push((fr%gr+.01+X*.98)/gr,1-(Math.floor(fr/gr)+1-(.01+Y*.98))/gr);else uv.push(X,Y)}
 strip('@'+w[1],pts,uv,[0,1,2,1,3,2],v(w[4]),1-w[7],+w[8],1000-P.distanceTo(cam.position)*4,+w[9])}
// временные объекты кадра
let temp=[];const keep=o=>{S.add(o);temp.push(o);return o};
const col=(c,k=1)=>new T.Color().setRGB(c[0]/255*k,c[1]/255*k,c[2]/255*k,T.SRGBColorSpace);
const RB={};function roundBox(s){const k=s.join();if(RB[k])return RB[k];const b=Math.min(.16,Math.min(...s)*.3),sh=new T.Shape(),x=s[0]/2-b,y=s[1]/2-b;sh.moveTo(-x-b,-y);sh.lineTo(-x-b,y);sh.quadraticCurveTo(-x-b,y+b,-x,y+b);sh.lineTo(x,y+b);sh.quadraticCurveTo(x+b,y+b,x+b,y);sh.lineTo(x+b,-y);sh.quadraticCurveTo(x+b,-y-b,x,-y-b);sh.lineTo(-x,-y-b);sh.quadraticCurveTo(-x-b,-y-b,-x-b,-y);const g=new T.ExtrudeGeometry(sh,{depth:Math.max(.01,s[2]-b),bevelSize:0,bevelThickness:b/2,bevelSegments:2,curveSegments:4});g.translate(0,0,-(s[2]-b)/2);return RB[k]=g}
const mats={};const std=(c,o={})=>{const k=JSON.stringify([c,o]);return mats[k]||(mats[k]=new T.MeshStandardMaterial({color:col(c),roughness:.75,...o}))};
const LOOK={mage:{torso:[70,84,168],arm:[92,106,196],leg:[48,54,104]},rogue:{torso:[44,86,60],arm:[60,110,76],leg:[46,52,50]},necro:{torso:[72,52,92],arm:[94,70,118],leg:[44,38,56]}};
const SKIN=[236,196,160];
function hero(n,a,cls){const L=LOOK[cls];let c=n=='Head'||n=='RH'||n=='LH'?SKIN:/Torso/.test(n)?L.torso:/^[RL](UA|LA)$/.test(n)?L.arm:n=='RF'||n=='LF'?[40,32,30]:L.leg,o={};
 if(n=='W'){if(cls=='mage')c=[116,80,56];else{c=[222,230,242];o={metalness:.35,roughness:.3}}}if(n=='G')c=[206,164,78];if(n=='O'){c=[130,220,255];o={emissive:0x55bbff,emissiveIntensity:1.2}}
 const M=mat(a.slice(0,3),a.slice(3,6),a.slice(6,9));const add=(g,m,l)=>{const o3=keep(new T.Mesh(g,m));o3.matrixAutoUpdate=false;o3.matrix.copy(M);if(l)o3.matrix.multiply(l);o3.castShadow=true;o3.receiveShadow=true};
 add(n=='O'?(RB.orb||(RB.orb=new T.IcosahedronGeometry(.55,1))):roundBox(a.slice(12)),std(c,o));
 if(n=='Head'){const hair={mage:[214,220,238],rogue:[92,60,40],necro:[38,34,44]}[cls];add(roundBox([1.32,.5,1.32]),std(hair),new T.Matrix4().makeTranslation(0,.5,.02));add(roundBox([1.32,.8,.4]),std(hair),new T.Matrix4().makeTranslation(0,.2,.5));
  for(const s of[-1,1])add(roundBox([.16,.24,.06]),std([30,30,40]),new T.Matrix4().makeTranslation(.27*s,.02,-.61))}
 if(n=='UpperTorso'){add(roundBox([2.1,.28,1.1]),std([206,164,78]),new T.Matrix4().makeTranslation(0,-.66,0));if(cls!='rogue')add(roundBox([1.9,3.2,.14]),std(cls=='mage'?[52,60,130]:[40,28,54]),new T.Matrix4().makeRotationX(-.12).setPosition(0,-1,.68))}}
// ленты и картинки: премножённая альфа, в конце color*a и a*(1-LightEmission)
const vs='attribute vec4 tint;attribute float emit;varying vec2 u;varying vec4 c;varying float e;void main(){u=uv;c=tint;e=emit;gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.);}';
const fs='uniform sampler2D map;uniform float on;varying vec2 u;varying vec4 c;varying float e;void main(){vec4 t=on>.5?texture2D(map,u):vec4(1.);float a=t.a*c.a;gl_FragColor=vec4(t.rgb*c.rgb*a,a*(1.-e));}';
const SM={};const fxMat=t=>SM[t]||(SM[t]=new T.ShaderMaterial({vertexShader:vs,fragmentShader:fs,uniforms:{map:{value:fetchable(t)||null},on:{value:fetchable(t)?1:0}},transparent:true,depthWrite:false,side:T.DoubleSide,blending:T.CustomBlending,blendSrc:T.OneFactor,blendDst:T.OneMinusSrcAlphaFactor,blendEquation:T.AddEquation}));
function strip(t,pts,uv,idx,c,a,e,order,k=1){const g=new T.BufferGeometry(),n=pts.length/3,C=col(c,1),tint=new Float32Array(n*4),em=new Float32Array(n).fill(e);for(let i=0;i<n;i++)tint.set([C.r*k,C.g*k,C.b*k,a],i*4);
 g.setAttribute('position',new T.Float32BufferAttribute(pts,3));g.setAttribute('uv',new T.Float32BufferAttribute(uv,2));g.setAttribute('tint',new T.BufferAttribute(tint,4));g.setAttribute('emit',new T.BufferAttribute(em,1));g.setIndex(idx);
 const m=keep(new T.Mesh(g,fxMat(t)));m.frustumCulled=false;m.renderOrder=order;m.userData.own=true}
let LOOKAT;
function beam(w){const t=w[1],p=[v(w[2]),v(w[3]),v(w[4]),v(w[5])].map(a=>new T.Vector3(...a)),w0=+w[6],w1=+w[7],N=t=='-'?9:26,pts=[],uv=[],idx=[],z=+w[11];
 for(let i=0;i<=N;i++){const s=i/N,q=1-s,P=new T.Vector3().addScaledVector(p[0],q*q*q).addScaledVector(p[1],3*q*q*s).addScaledVector(p[2],3*q*s*s).addScaledVector(p[3],s*s*s);
  const D=new T.Vector3().addScaledVector(p[1].clone().sub(p[0]),3*q*q).addScaledVector(p[2].clone().sub(p[1]),6*q*s).addScaledVector(p[3].clone().sub(p[2]),3*s*s);const C=cam.position.clone().sub(P);const side=D.cross(C).normalize().multiplyScalar((w0+(w1-w0)*s)/2);P.addScaledVector(C.normalize(),z);
  pts.push(P.x-side.x,P.y-side.y,P.z-side.z,P.x+side.x,P.y+side.y,P.z+side.z);uv.push(0,s,1,s);if(i<N){const k=i*2;idx.push(k,k+1,k+2,k+1,k+3,k+2)}}
 const mid=p[1].clone().add(p[2]).multiplyScalar(.5);strip(t,pts,uv,idx,v(w[8]),1-w[9],+w[10],1000-mid.distanceTo(cam.position)*4+z*8,t[0]=='@'?+w[12]:t[0]=='e'?1.25:1)}
function quad(w){const P=v(w[2]),x=v(w[3]),y=v(w[4]),s=w[5]/2,l=(w[9]??w[5])/2,pts=[],B=w[1][0]=='@';for(const[a,b]of[[-1,-1],[1,-1],[-1,1],[1,1]])pts.push(...P.map((q,i)=>q+x[i]*a*l+y[i]*b*s-(B&&i==1?.36:0)));strip(w[1],pts,[0,0,0,1,1,0,1,1],[0,1,2,1,3,2],v(w[6]),1-w[7],+w[8],(w[1].includes('Soot')?300:500)-new T.Vector3(...P).distanceTo(cam.position),B?+w[10]:1)}
function bit(w){const P=new T.Vector3(...v(w[2])),s=+w[3]/2*(w[1]=='spark'?.35:1),R=new T.Vector3().setFromMatrixColumn(cam.matrixWorld,0),U=new T.Vector3().setFromMatrixColumn(cam.matrixWorld,1),a=w[5]/57.3,q=1/(1+ +w[6]),pts=[];if(P.y<.1)P.y=.1;
 for(const[i,j]of[[-1,-1],[1,-1],[-1,1],[1,1]]){const x=(i*Math.cos(a)-j*Math.sin(a))*q,y=i*Math.sin(a)+j*Math.cos(a);const p=P.clone().addScaledVector(R,x*s).addScaledVector(U,y*s);pts.push(p.x,p.y,p.z)}
 strip(w[1],pts,[0,0,1,0,0,1,1,1],[0,1,2,1,3,2],v(w[4]),1-w[7],+w[8],1000-P.distanceTo(cam.position)*4)}
const PRIM={Ball:new T.IcosahedronGeometry(.5,3),Block:new T.BoxGeometry(1,1,1),Wedge:(()=>{const g=new T.BufferGeometry();const a=[-.5,-.5,-.5],b=[.5,-.5,-.5],c=[-.5,-.5,.5],d=[.5,-.5,.5],e=[-.5,.5,.5],f=[.5,.5,.5];g.setAttribute('position',new T.Float32BufferAttribute([a,e,f,a,f,b,c,d,f,c,f,e,a,c,e,b,f,d,a,b,d,a,d,c].flat(),3));g.computeVertexNormals();return g})()};
function part(w){const s=v(w[6]),t=+w[8],c=v(w[7]);if(t>.98)return;const neon=w[2]=='Neon',ff=w[2]=='ForceField';const m=new T.MeshStandardMaterial({color:neon?0:col(c),emissive:neon||ff?col(c):0,emissiveIntensity:neon?1.15:ff?.6:0,transparent:t>.01||ff,opacity:ff?.22:1-t,depthWrite:t<.05&&!ff,roughness:.7});
 const o=keep(new T.Mesh(PRIM[w[1]]||PRIM.Block,m));o.matrixAutoUpdate=false;o.matrix.copy(mat(v(w[3]),v(w[4]),v(w[5]),s));o.castShadow=!neon&&!ff;o.userData.mat=m}
function mesh(w){if(BT[w[1]]){const t=+w[7],M=BT[w[1]].clone();M.transparent=t>.01;M.opacity=1-t;M.color.copy(col(v(w[6])));const o=keep(new T.Mesh(GEO[w[1]],M));o.userData.mat=M;o.matrixAutoUpdate=false;o.matrix.copy(mat(v(w[2]),v(w[3]),v(w[4]),v(w[5])));o.castShadow=t<.1;o.receiveShadow=true;return}const o=keep(new T.Mesh(GEO[w[1]],std(v(w[6]),{roughness:.82,flatShading:true})));o.matrixAutoUpdate=false;o.matrix.copy(mat(v(w[2]),v(w[3]),v(w[4]),v(w[5])));o.castShadow=o.receiveShadow=true}
window.view=(p,a)=>{cam.position.set(...p);cam.lookAt(...a);cam.updateMatrixWorld()};
window.draw=(lines,cls)=>{for(const o of temp){S.remove(o);if(o.userData.own)o.geometry.dispose();if(o.userData.mat)o.userData.mat.dispose()}temp=[];for(const k in THING)THING[k].visible=false;glows=0;for(const l of GLOW)l.intensity=0;
 for(const l of lines)if(l[0]=='V'){const w=l.split(' ');cam.fov=+w[3]||50;cam.updateProjectionMatrix();view(v(w[1]),v(w[2]));sun.position.set(v(w[2])[0]-14,24,v(w[2])[2]+12);sun.target.position.set(...v(w[2]));sun.target.updateMatrixWorld()}
 for(const l of lines){const w=l.split(' ');if(w[0]=='V')continue;if(w[0]=='N'){sign(w);continue}if(w[0]=='B')beam(w);else if(w[0]=='Q')quad(w);else if(w[0]=='L')bit(w);else if(w[0]=='F')fleck(w);else if(w[0]=='LT')glowLight(w);else if(w[0]=='P')part(w);else if(w[0]=='M')mesh(w);else if(w[0]=='C')setBeast(w);else if(w[0]=='A')setHerd(w);else if(w[0]=='T')thing(w);else hero(w[0],w.slice(1).map(Number),cls)}
 comp.render();return r.domElement.toDataURL('image/jpeg',.93)};
window.ready=true;
</script>`;
const files = { "/beast.glb": beast };
const server = createServer((q, s) => {
  const u = q.url.split("?")[0];
  if (u === "/") return s.setHeader("content-type", "text/html").end(page);
  const p = files[u] || (u.startsWith("/three/") ? join(THREE_DIR, u.slice(7)) : u.startsWith("/beasts/") ? join(beast, "../..", u.slice(8)) : u.startsWith("/sign/") ? join(process.env.SIGNS || tex, u.slice(6)) : u.startsWith("/fx/") ? join(fx, u.slice(4)) : join(tex, u.slice(5)));
  if (!existsSync(p)) return s.writeHead(404).end();
  s.setHeader("content-type", p.endsWith(".js") ? "text/javascript" : "application/octet-stream").end(readFileSync(p));
}).listen(0);
await new Promise((ok) => server.once("listening", ok));

const clips = [];
for (const line of readFileSync(dump, "utf8").split("\n")) {
  if (line.startsWith("VIEW ")) clips.at(-1).view = line.slice(5).split(" ").map((p) => p.split(",").map(Number));
  else if (line.startsWith("CLIP ")) clips.push({ name: line.slice(5).split("|")[0], title: line.split("|")[1], frames: [] });
  else if (line.startsWith("FRAME")) clips.at(-1).frames.push([]);
  else if (line.startsWith("PEAK") || line.startsWith("SLIP") || !line || !clips.length || !clips.at(-1).frames.length) continue;
  else clips.at(-1).frames.at(-1).push(line);
}
const { chromium } = createRequire(import.meta.url)(process.env.PLAYWRIGHT || "playwright");
const browser = await chromium.launch({ args: ["--no-sandbox", "--use-gl=angle", "--use-angle=swiftshader", "--enable-unsafe-swiftshader"] });
const tab = await browser.newPage({ viewport: { width: W, height: H } });
tab.on("console", (m) => m.type() === "error" && console.log(m.text().slice(0, 400)));
tab.on("pageerror", (e) => console.log("ошибка:", e.message));
await tab.goto("http://127.0.0.1:" + server.address().port + "/");
await tab.waitForFunction("window.ready", null, { timeout: 60000 });
for (const c of clips) {
  if (!c.name.includes(filter)) continue;
  const cls = c.name.startsWith("hero.") ? c.name.slice(5) : c.name.startsWith("duel.") ? "rogue" : /Boar/.test(c.name) ? "necro" : /Golem/.test(c.name) ? "mage" : "rogue";
  await tab.evaluate((n) => stage(n), c.name);
  await tab.evaluate(([p, a]) => view(p, a), c.view);
  const herd = c.frames[0].filter((l) => l.startsWith("A ")).map((l) => l.split(" ").slice(1, 3));
  await tab.evaluate((h) => window.herd(h), herd);
  await tab.evaluate((l) => window.things(l), [...new Set(c.frames.flat().filter((l) => l.startsWith("T ")).map((l) => l.split(" ")[1]))]);
  const dir = join(out, c.name);
  mkdirSync(dir, { recursive: true });
  writeFileSync(join(dir, "title.txt"), c.title);
  const t0 = Date.now();
  for (let i = +(process.env.FROM || 0); i < Math.min(c.frames.length, +(process.env.TO || 1e9)); i += +every) { // FROM, TO: часть кадров, чтобы рисовать в несколько окон
    const url = await tab.evaluate(([f, k]) => draw(f, k), [c.frames[i], cls]);
    writeFileSync(join(dir, String(i).padStart(3, "0") + ".jpg"), Buffer.from(url.split(",")[1], "base64"));
  }
  console.log(c.name, c.frames.length, "кадров,", ((Date.now() - t0) / 1000).toFixed(0), "с");
}
await browser.close();
server.close();
