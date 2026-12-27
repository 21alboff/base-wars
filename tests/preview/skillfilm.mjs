// Рисует кадры, которые напечатал skillfilm.luau (запускает skillfilm.py). Сцену, ленты и частицы берёт из attackfilm.mjs,
// здесь — герои со скелетом, оружие, скелеты, лес и подписи.
import { createServer } from "node:http";
import { existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { createRequire } from "node:module";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const here = dirname(fileURLToPath(import.meta.url)), root = join(here, "../..");
const [dump, models, heroes, tex, out, size] = process.argv.slice(2);
const [W, H] = size.split("x").map(Number), THREE_DIR = process.env.THREE;
const film = readFileSync(join(here, "attackfilm.mjs"), "utf8");
let page = film.slice(film.indexOf("`<!doctype") + 1, film.indexOf("</script>`;")).replaceAll("${W}", W).replaceAll("${H}", H);
const swap = (a, b) => { if (!page.includes(a)) throw Error("в attackfilm.mjs нет: " + a); page = page.replace(a, () => b); };
swap("function hero(n,a,cls){", "function blockHero(n,a,cls){");
swap("window.stage=", "window.oldStage=");
swap("else hero(w[0],w.slice(1).map(Number),cls)}", "else if(w[0]=='TONE')tone(w);else if(w[0]=='CL')clones.push(w);else if(w[0]=='HIDE')hidden=true;else if(w[0]=='GIANT')giants.push(w);else if(w[0]=='S')labels.push(w);else body[w[0]]=w.slice(1).map(Number)}hero(cls);giant();stagePart(extra);");
swap("window.draw=(lines,cls)=>{", "window.draw=(lines,cls,extra)=>{const body={};labels=[];clones=[];giants=[];hidden=false;");
swap("return r.domElement.toDataURL('image/jpeg',.93)", "return caption()");
swap("window.ready=true;", `
S.remove(SK);
// ясный день: небо, солнце, лес вокруг поляны
{const c=document.createElement('canvas');c.width=4;c.height=256;const g=c.getContext('2d'),l=g.createLinearGradient(0,0,0,256);l.addColorStop(0,'#4f8fd8');l.addColorStop(.5,'#a9d2f2');l.addColorStop(1,'#e8f1ea');g.fillStyle=l;g.fillRect(0,0,4,256);const t=new T.CanvasTexture(c);t.colorSpace=T.SRGBColorSpace;S.background=t;S.fog=new T.Fog(0xb9d6e4,38,110)}
for(const o of WOOD)o.visible=false;
sun.color.set(0xfff0d2);sun.intensity=3;
const PROPS=[['Prop_Oak',-15,-15,13],['Prop_Pine',-8,-19,15],['Prop_Oak_2',1,-21,13],['Prop_Pine_2',9,-18,14],['Prop_Oak_3',17,-16,13],['Prop_Pine_3',-22,-20,16],['Prop_Pine',24,-22,17],['Prop_Oak',-5,-28,16],['Prop_Pine_2',5,-30,18],['Prop_Oak_2',14,-29,16],['Prop_Oak_3',-15,-30,16],['Prop_Rocks',-11,-9.5,2.4],['Prop_Rocks_2',10.5,-10,2.8],['Prop_Mushrooms',5,-8.5,1.2],['Prop_Flowers',-4,-8,1.3],['Prop_Flowers_2',13,-7.5,1.4],['Prop_Pine_3',34,-30,18],['Prop_Oak',-33,-28,17]];
for(const[n,x,z,h]of PROPS){const g=(await load('/map/'+n+'/model.glb')).scene;const b=new T.Box3().setFromObject(g),k=h/(b.max.y-b.min.y);g.scale.multiplyScalar(k);g.position.set(x,-b.min.y*k-.1,z);g.rotation.y=x*1.7;g.traverse(o=>{if(o.isMesh){o.castShadow=o.receiveShadow=true;o.material.metalness=0;o.material.roughness=1}});S.add(g)}
// герой: скелет модели повторяет части тела R15. Герой игры в покое смотрит в -Z, модель — в +Z
const PARTS={Hips:'LowerTorso',Spine:'LowerTorso',Spine01:'UpperTorso',Spine02:'UpperTorso',neck:'UpperTorso',Head:'Head',LeftShoulder:'UpperTorso',RightShoulder:'UpperTorso',LeftArm:'LUA',LeftForeArm:'LLA',LeftHand:'LLA',RightArm:'RUA',RightForeArm:'RLA',RightHand:'RLA',LeftUpLeg:'LUL',LeftLeg:'LLL',LeftFoot:'LF',LeftToeBase:'LF',RightUpLeg:'RUL',RightLeg:'RLL',RightFoot:'RF',RightToeBase:'RF'};
const NEXT={LeftArm:'LeftForeArm',LeftForeArm:'LeftHand',RightArm:'RightForeArm',RightForeArm:'RightHand',LeftUpLeg:'LeftLeg',LeftLeg:'LeftFoot',RightUpLeg:'RightLeg',RightLeg:'RightFoot'};
const turn=new T.Quaternion().setFromAxisAngle(new T.Vector3(0,1,0),Math.PI),V=(...a)=>new T.Vector3(...a),down=V(0,-1,0);
const canvasMat=(c,o={})=>new T.MeshStandardMaterial({color:c,roughness:.75,...o});
const HEROES={},SHADE=0x0f7a3c; // тени Лиходея темнее копий мага
function ghost(o,c=0x4a6cff){o.material=o.material.clone();const M=o.material;M.transparent=true;M.opacity=.55;M.emissive=new T.Color(c);M.emissiveIntensity=.55;if(c==SHADE)M.color.set(0x0c1a14);M.emissiveMap=null;o.castShadow=false}
// mage1..3 — полупрозрачные копии мага (строки CL), rogue1..4 — тени Лиходея: стоят, где он был CL[4] кадров назад
for(const key of ['mage','rogue','necro','mage1','mage2','mage3','rogue1','rogue2','rogue3','rogue4']){
 const c=key.replace(/[0-9]/,'');const g=(await load('/hero/'+c+'.glb')).scene;let m;g.updateMatrixWorld(true);g.traverse(o=>{if(o.isSkinnedMesh)m=o});
 m.removeFromParent();S.add(m);Object.assign(m,{frustumCulled:false,castShadow:true,receiveShadow:true,matrixAutoUpdate:false,matrixWorldAutoUpdate:false,bindMode:'detached'});
 m.matrix.identity();m.matrixWorld.identity();m.bindMatrix.identity();m.bindMatrixInverse.identity();m.material.metalness=0;m.material.roughness=.85;m.visible=false;
 const bones=m.skeleton.bones,rest={};bones.forEach((b,i)=>{const M=m.skeleton.boneInverses[i].clone().invert(),p=V(),q=new T.Quaternion(),s=V();M.decompose(p,q,s);rest[b.name]={p,q,s,b,up:b.parent&&b.parent.isBone?b.parent.name:null}});
 for(const n in rest){const r0=rest[n];r0.c=NEXT[n]?new T.Quaternion().setFromUnitVectors(rest[NEXT[n]].p.clone().sub(r0.p).normalize(),down):n=='LeftHand'||n=='RightHand'?null:new T.Quaternion()}
 for(const s of['Left','Right'])rest[s+'Hand'].c=rest[s+'ForeArm'].c;
 let lo=1e9,hi=-1e9;const P=m.geometry.attributes.position;for(let i=0;i<P.count;i++){lo=Math.min(lo,P.getY(i));hi=Math.max(hi,P.getY(i))}
 const k=(c=='mage'?5.3:5.7)/(hi-lo),sole=Math.min(rest.LeftFoot.p.y,rest.RightFoot.p.y)-lo;
 // порядок: сперва родители
 const order=[];const go=n=>{if(order.includes(n))return;if(rest[n].up)go(rest[n].up);order.push(n)};Object.keys(rest).forEach(go);
 const gear=new T.Group();gear.matrixAutoUpdate=false;S.add(gear);
 HEROES[key]={m,rest,k,sole:sole*k,order,gear:[]};
 const put=(geo,mat,bone,make)=>{const o=new T.Mesh(geo,mat);o.castShadow=o.receiveShadow=true;o.matrixAutoUpdate=false;S.add(o);HEROES[key].gear.push({o,bone,m:make})};
 const mv=(x,y,z,rx=0,ry=0,rz=0,sx=1,sy=1,sz=1)=>new T.Matrix4().compose(V(x,y,z),new T.Quaternion().setFromEuler(new T.Euler(rx,ry,rz)),V(sx,sy,sz));
 const glove=canvasMat({mage:0x3a2a5c,rogue:0x5a3d26,necro:0x2b2833}[c]),trim=canvasMat({mage:0xd9ab45,rogue:0x9c7a3a,necro:0x77718c}[c],{metalness:.4,roughness:.4});
 for(const s of['LeftHand','RightHand']){put(new T.SphereGeometry(.27,14,10),glove,s,mv(0,-.12,0,0,0,0,.95,1.05,1));put(new T.CylinderGeometry(.29,.22,.62,14),glove,s,mv(0,.28,0));put(new T.TorusGeometry(.29,.055,8,18),trim,s,mv(0,.58,0,Math.PI/2))}
 if(c=='mage'){const felt=canvasMat(0x3b45a8),pts=[[1.35,-.06],[1.32,.02],[.74,.12],[.66,.5],[.5,1.1],[.3,1.75],[.1,2.3],[0,2.42]].map(p=>new T.Vector2(...p));
  const cone=new T.LatheGeometry(pts,28),q=cone.attributes.position;for(let i=0;i<q.count;i++){const y=q.getY(i);if(y>.5){q.setZ(i,q.getZ(i)+(y-.5)**2*.17);q.setX(i,q.getX(i)+Math.sin(y*2)*.05)}else if(y<.1)q.setY(i,y-.1*Math.cos(Math.atan2(q.getZ(i),q.getX(i))*2))}cone.computeVertexNormals();felt.side=T.DoubleSide;
  put(cone,felt,'Head',mv(0,.66,.02,.1));put(new T.CylinderGeometry(.735,.76,.2,28),trim,'Head',mv(0,.86,.03,.1));
  put(new T.IcosahedronGeometry(.13,1),canvasMat(0x66e0ff,{emissive:0x33bbff,emissiveIntensity:1.2}),'Head',mv(0,.9,-.74))}
 if(c=='necro'){for(const s of['LeftArm','RightArm']){put(new T.SphereGeometry(.46,16,10,0,6.3,0,1.7),canvasMat(0x3a3548,{metalness:.5,roughness:.4}),s,mv(0,-.02,0));put(new T.ConeGeometry(.1,.42,8),canvasMat(0xe2dac4),s,mv(0,.6,0))}
  put(new T.PlaneGeometry(1.7,3.1,6,8).translate(0,-1.55,0),canvasMat(0x3a1f55,{side:T.DoubleSide}),'Spine02',mv(0,.45,.52,-.12))}
 if(key!=c)for(const o of [m,...HEROES[key].gear.map(q=>q.o)])ghost(o,c=='rogue'?SHADE:undefined);
}
const mat3=a=>{const M=new T.Matrix4().makeBasis(V(...a.slice(3,6)),V(...a.slice(6,9)),V(...a.slice(9,12)));return new T.Quaternion().setFromRotationMatrix(M)};
const WP={};
for(const n of ['Staff','Dagger_Core','Dagger_Edge','Dagger_Grip','Dagger_Guard','Longsword_Core','Longsword_Edge','Longsword_Grip','Longsword_Guard'])WP[n]=await loadPart('Weapon_'+n);
async function loadPart(n){const sh=SHAPE[n],g=(await load('/model/'+n)).scene,G=new T.Group();g.updateMatrixWorld(true);const b=new T.Box3().setFromObject(g),c=b.getCenter(V()),z=b.getSize(V());
 g.traverse(o=>{if(!o.isMesh)return;const q=o.geometry.clone();q.applyMatrix4(o.matrixWorld);q.translate(-c.x,-c.y,-c.z);q.scale(1/z.x,1/z.y,1/z.z);q.rotateY(Math.PI);const M=o.material.clone();M.metalness=/Edge|Guard/.test(n)?.55:0;M.roughness=/Edge|Guard/.test(n)?.32:.8;if(/Core/.test(n)){M.emissive=new T.Color(n.includes('Dagger')?0x3ddc6a:0xa050ff);M.emissiveIntensity=.9;M.color.set(0xffffff)}const x=new T.Mesh(q,M);x.castShadow=x.receiveShadow=true;G.add(x)});return{g:G,sh}}
const orbGlow=new T.Mesh(new T.IcosahedronGeometry(.46,2),canvasMat(0x9fe8ff,{emissive:0x4cc4ff,emissiveIntensity:1.6}));orbGlow.matrixAutoUpdate=false;S.add(orbGlow);
const sword=new T.Group();sword.matrixAutoUpdate=false;S.add(sword);
let clones=[],past=[],hidden=false;const TOOLS={};
for(let i=1;i<4;i++){const G=new T.Group(),orb=orbGlow.clone();for(const n in WP)if(n=='Staff'){const{g,sh}=WP[n],q=g.clone();q.position.set(...sh.center);q.scale.set(...sh.size);q.traverse(o=>o.isMesh&&ghost(o));G.add(q)}G.matrixAutoUpdate=false;S.add(G,orb);TOOLS['mage'+i]=[G,orb]}
for(let i=1;i<5;i++){const G=new T.Group(),orb=new T.Group();for(const n in WP)if(n.startsWith('Dagger')){const{g,sh}=WP[n],q=g.clone();q.position.set(...sh.center);q.scale.set(...sh.size);q.traverse(o=>o.isMesh&&ghost(o,SHADE));G.add(q)}G.matrixAutoUpdate=orb.matrixAutoUpdate=false;S.add(G,orb);TOOLS['rogue'+i]=[G,orb]}
let armed='';
function arm(cls){if(armed==cls)return;armed=cls;sword.clear();for(const n in WP)if(n.startsWith({mage:'Staff',rogue:'Dagger',necro:'Longsword'}[cls])){const{g,sh}=WP[n];g.position.set(...sh.center);g.scale.set(...sh.size);sword.add(g)}orbGlow.visible=cls=='mage'}
function hero(cls,b){arm(cls);past.push(b);if(past.length>60)past.shift();if(cls=='rogue'){clones=clones.slice(-4)}else if(!clones.length)past=[b];
 for(const c in HEROES){const i=+c.at(-1)||0,on=i?c.startsWith(cls)&&!!clones[i-1]&&+clones[i-1][3]>.03:c==cls&&!hidden;HEROES[c].m.visible=on;for(const g of HEROES[c].gear)g.o.visible=on;if(TOOLS[c])for(const o of TOOLS[c])o.visible=on}
 sword.visible=!hidden;orbGlow.visible=cls=='mage'&&!hidden;pose(cls,cls,b,sword,orbGlow);
 clones.forEach((w,i)=>{const key=cls+(i+1),d=[+w[1],0,+w[2]],old=past[Math.max(0,past.length-(w[4]?1+ +w[4]:2+i))],b2={};for(const n in old)b2[n]=old[n].map((x,j)=>j<3?x+d[j]:x);
  for(const o of [HEROES[key].m,...HEROES[key].gear.map(q=>q.o)])o.material.opacity=.55*w[3];TOOLS[key][0].traverse(o=>{if(o.isMesh)o.material.opacity=.55*w[3]});pose(key,cls,b2,...TOOLS[key])})}
function pose(key,cls,b,sword,orbGlow){const h=HEROES[key];
 const rot={},pos={},half=mat3(b.LowerTorso).slerp(mat3(b.UpperTorso),.5);
 for(const n in PARTS){const r0=h.rest[n];if(!r0)continue;const q=n=='Spine'?half:mat3(b[PARTS[n]]);rot[n]={part:q,q:q.clone().multiply(turn).multiply(r0.c).multiply(r0.q)}}
 const start=V(...b.LowerTorso);
 for(const n of h.order){const r0=h.rest[n];if(!rot[n]){const u=rot[r0.up];rot[n]={part:u.part,q:u.q.clone().multiply(h.rest[r0.up].q.clone().invert()).multiply(r0.q)}}
  if(!r0.up){pos[n]=start.clone();continue}
  const u=h.rest[r0.up];pos[n]=r0.p.clone().sub(u.p).applyQuaternion(u.q.clone().invert()).applyQuaternion(rot[r0.up].q).multiplyScalar(h.k).add(pos[r0.up])}
 // ступни там же, где у героя игры
 const want=Math.min(b.LF[1]-.15,b.RF[1]-.15),have=Math.min(pos.LeftFoot.y,pos.RightFoot.y)-h.sole,dy=want-have;
 h.m.skeleton.bones.forEach(x=>{const r0=h.rest[x.name];pos[x.name].y+=dy;x.matrixAutoUpdate=x.matrixWorldAutoUpdate=false;x.matrixWorld.compose(pos[x.name],rot[x.name].q,r0.s.clone().multiplyScalar(h.k))});h.m.skeleton.update();
 for(const g of h.gear){const n=g.bone;g.o.matrix.compose(pos[n],rot[n].part,V(1,1,1)).multiply(g.m)}
 // оружие: рамка из игры, сдвинутая из её кисти в кисть модели
 const q=mat3(b.W),grip=V(...b.W).addScaledVector(V(0,1,0).applyQuaternion(q),-{mage:1.7,rogue:1.2,necro:2.3}[cls]).sub(V(...b.RH)).add(pos.RightHand).add(V(0,-.12,0).applyQuaternion(rot.RightHand.part));
 sword.matrix.compose(grip,q,V(1,1,1));if(cls=='mage')orbGlow.matrix.compose(grip.clone().add(V(0,4.45,0).applyQuaternion(q)),q,V(1,1,1))}
// волк: белая вспышка, краска, растворение
function tone(w){const h=HERD[w[1]];if(!h)return;const M=h.m.material,hit=+w[2],c=w[3]=='-'?null:v(w[3]),a=+w[4];M.emissive.set(0xffffff);if(hit>.05){M.emissiveIntensity=.55*hit}else if(c){M.emissive.copy(col(c));M.emissiveIntensity=.32}else M.emissiveIntensity=0;M.transparent=a<.99;M.opacity=a;h.m.visible=a>.02;h.m.castShadow=a>.5}
// скелеты и стена из SkillDemo
const BN={};for(const n of BONES)BN[n]=(await load('/model/'+n)).scene;
for(const n in BN){const g=BN[n],G=[];g.updateMatrixWorld(true);const b=new T.Box3().setFromObject(g),c=b.getCenter(V()),z=b.getSize(V());g.traverse(o=>{if(!o.isMesh)return;const q=o.geometry.clone();q.applyMatrix4(o.matrixWorld);q.translate(-c.x,-c.y,-c.z);q.scale(1/z.x,1/z.y,1/z.z);q.rotateY(Math.PI);o.material.metalness=0;G.push([q,o.material])});BN[n]=G}
function stagePart(f){for(const p of f.parts){const L=BN[p.s];if(!L)continue;const c=p.m;const M=new T.Matrix4().set(c[3],c[4],c[5],c[0],c[6],c[7],c[8],c[1],c[9],c[10],c[11],c[2],0,0,0,1).scale(V(...p.z));for(const[g,m]of L){const o=keep(new T.Mesh(g,m));o.matrixAutoUpdate=false;o.matrix.copy(M);o.castShadow=o.receiveShadow=true}}}
// Костяной исполин (строки GIANT: движение, секунда, вес, x, z): модель со скелетом и движениями из Blender
let giants=[],GI=null;const LOOP=n=>/^(Walk|Idle|Run|Beam|Drain)$/.test(n);
if(GIANT){const g=await load('/giant.glb');GI={g:g.scene,mix:new T.AnimationMixer(g.scene),a:{}};const ARU=g.animations.some(a=>a.name=='Form');GI.aru=ARU;GI.s=ARU?11/12:13/12;GI.ring=g.scene.getObjectByName('Ring');g.scene.scale.setScalar(GI.s);g.scene.rotation.y=Math.PI/2;
 g.scene.traverse(o=>{if(!o.isMesh)return;o.castShadow=o.receiveShadow=true;o.frustumCulled=false;const M=o.material;if(ARU){if(M.name=='Gold'||M.name=='Bronze'){M.metalness=.35;M.emissive.copy(M.color);M.emissiveIntensity=.18;return}if(M.name=='Rune'||M.name=='Eyes'||M.name=='Core'){M.emissiveIntensity=M.name=='Core'?1.2:2.2;return}M.metalness=0;M.roughness=.42;M.onBeforeCompile=s=>{s.fragmentShader=s.fragmentShader.replace('#include <emissivemap_fragment>','#include <emissivemap_fragment>\\nfloat au=smoothstep(.0,.12,diffuseColor.r-diffuseColor.b);totalEmissiveRadiance+=(1.-au)*(diffuseColor.rgb*(.4+1.5*smoothstep(.12,.6,diffuseColor.r))+vec3(.015,.005,.03));')};return}M.metalness=0;M.roughness=.8;M.side=T.DoubleSide;M.color.set(0xeef3ff);
  M.onBeforeCompile=s=>{s.fragmentShader=s.fragmentShader.replace('#include <emissivemap_fragment>','#include <emissivemap_fragment>\\nfloat vi=clamp((min(diffuseColor.r,diffuseColor.b)-diffuseColor.g)*4.,0.,1.)*step(.35,diffuseColor.b);${process.env.EFFECTS ? 'vec3 vc=vec3(' + ({ a: '1.9,.62,.12', b: '.15,1.7,.72', c: '1.1,.35,1.9' })[process.env.STYLE] + ')*diffuseColor.b;diffuseColor.rgb=mix(diffuseColor.rgb,vc*.5,vi);totalEmissiveRadiance+=vc*vi*1.1;' : 'totalEmissiveRadiance+=diffuseColor.rgb*vi*.55;'}')}});
 for(const c of g.animations){const a=GI.mix.clipAction(c);a.setLoop(LOOP(c.name)?T.LoopRepeat:T.LoopOnce);a.clampWhenFinished=true;a.play();a.setEffectiveWeight(0);GI.a[c.name]=a}
 GI.l=new T.PointLight(0xb050ff,0,16,1.6);S.add(g.scene,GI.l)}
let ticks=0;function giant(){if(!GI)return;ticks++;GI.g.visible=giants.length>0;GI.l.intensity=0;if(!giants.length)return;for(const n in GI.a){GI.a[n].enabled=true;GI.a[n].paused=true;GI.a[n].setEffectiveWeight(0)}
 for(const w of giants){const a=GI.a[w[1]],D=a.getClip().duration;a.time=LOOP(w[1])?+w[2]%D:Math.min(+w[2],D-1e-3);a.setEffectiveWeight(a.getEffectiveWeight()+ +w[3])}
 GI.g.position.set(+giants[0][4],0,+giants[0][5]);GI.mix.update(0);if(GI.ring&&GI.aru){GI.ring.quaternion.multiply(new T.Quaternion().setFromAxisAngle(V(0,1,0),ticks*.045))}GI.g.updateMatrixWorld(true);if(GI.aru){const w0=giants[0],a=w0[1]=='Form'?+w0[2]:9;GI.g.scale.setScalar(GI.s*Math.min(1,.25+a/.3));const b0=GI.g.getObjectByName('Chest');b0.getWorldPosition(GI.l.position);GI.l.color.set(0x7a6cff);GI.l.position.x+=3;GI.l.position.y+=.5;GI.l.intensity=14;return}const b=GI.g.getObjectByName('Chest');b.getWorldPosition(GI.l.position);GI.l.position.x+=2.6;GI.l.position.y+=1;GI.l.intensity=GI.l.position.y>1?20:0}
// подписи поверх кадра
const flat=document.createElement('canvas');flat.width=W;flat.height=H;const g2=flat.getContext('2d');
let labels=[];function caption(){g2.drawImage(r.domElement,0,0);const k=W/341;for(const w of labels){const p=V(...v(w[1])).project(cam),t=w.slice(5).join(' ');g2.globalAlpha=+w[4];g2.font='900 '+Math.round(16*k*w[2])+'px Montserrat,"DejaVu Sans",sans-serif';g2.textAlign='center';g2.textBaseline='middle';g2.lineJoin='round';g2.lineWidth=4*k;g2.strokeStyle='#14121c';const m=g2.measureText(t).width/2+5*k,x=Math.min(W-m,Math.max(m,(p.x+1)/2*W)),y=Math.max(14*k,(1-p.y)/2*H);g2.strokeText(t,x,y);g2.fillStyle='rgb('+w[3]+')';g2.fillText(t,x,y)}g2.globalAlpha=1;return flat.toDataURL('image/jpeg',.93)}
window.shoot=(p,a,k,zoom,lift,side=0,up=0,dx=0)=>{p=[p[0]+dx,p[1],p[2]];a=[a[0]+dx,a[1],a[2]];a=[a[0],a[1]+lift,a[2]];const d=V(...p).sub(V(...a)).multiplyScalar(zoom),y=-.2+side+.07*Math.sin(k*6.2832);d.y+=up;d.applyAxisAngle(V(0,1,0),y);p=[a[0]+d.x,a[1]+d.y+.5+.35*Math.cos(k*6.2832),a[2]+d.z];cam.fov=34;cam.updateProjectionMatrix();sun.position.set(-9,22,13);sun.target.position.set(...a);sun.target.updateMatrixWorld();view(p,a)};
${process.env.EFFECTS ? "const STYLE='" + process.env.STYLE + "';" + readFileSync(process.env.EFFECTS, "utf8") : ""}
window.ready=true;`);
if (process.env.EFFECTS) swap("hero(cls);giant();stagePart(extra);", "hero(cls);giant();stagePart(extra);if(extra.t!==undefined)eff(extra.t);");
swap("hero(cls);", "hero(cls,body);");
const shapes = {};
for (const m of readFileSync(join(root, "src/shared/WeaponShapes.lua"), "utf8").matchAll(/\["(\w+)"\] = \{ size = \{([^}]+)\}, center = \{([^}]+)\}/g)) shapes[m[1]] = { size: m[2].split(",").map(Number), center: m[3].split(",").map(Number) };
const stage = {};
for (const f of JSON.parse(readFileSync(dump + ".json", "utf8"))) (stage[f.id] ??= [])[f.f] = f;
const bones = [...new Set(Object.values(stage).flat().flatMap((f) => f.parts.map((p) => p.s)).filter((n) => n.startsWith("Necro_")))];
page = page.replace('import * as T from "three";', `import * as T from "three";const SHAPE=${JSON.stringify(shapes)},BONES=${JSON.stringify(bones)},GIANT=${/^GIANT /m.test(readFileSync(dump, "utf8"))};`) + "</script>";

const files = (u) => u.startsWith("/vfx/") ? join(process.env.VFX_TEX, u.slice(5)) : u === "/giant.glb" ? process.env.GIANT : u === "/beast.glb" ? join(models, "creeps/Creep_Wolf/model.glb") : u.startsWith("/three/") ? join(THREE_DIR, u.slice(7)) : u.startsWith("/beasts/") ? join(models, "creeps", u.slice(8))
  : u.startsWith("/fx/") ? join(models, u) : u.startsWith("/map/") ? join(models, u) : u.startsWith("/hero/") ? join(heroes, u.slice(6))
  : u.startsWith("/model/") ? ["bones", "weapons", "creeps"].map((d) => join(models, d, u.slice(7), "model.glb")).find(existsSync) || "" : join(tex, u.slice(5));
const server = createServer((q, s) => {
  const u = q.url.split("?")[0];
  if (u === "/") return s.setHeader("content-type", "text/html; charset=utf-8").end(page);
  const p = files(u);
  if (!existsSync(p)) return s.writeHead(404).end();
  s.setHeader("content-type", p.endsWith(".js") ? "text/javascript" : "application/octet-stream").end(readFileSync(p));
}).listen(0);
await new Promise((ok) => server.once("listening", ok));
const clips = [];
for (const line of readFileSync(dump, "utf8").split("\n")) {
  if (line.startsWith("CLIP ")) clips.push({ name: line.slice(5).split("|")[0], frames: [] });
  else if (line.startsWith("VIEW ")) clips.at(-1).view = line.slice(5).split(" ").map((p) => p.split(",").map(Number));
  else if (line.startsWith("FRAME")) clips.at(-1).frames.push([]);
  else if (line && clips.length && clips.at(-1).frames.length) clips.at(-1).frames.at(-1).push(line);
}
const { chromium } = createRequire(import.meta.url)(process.env.PLAYWRIGHT || "playwright");
const browser = await chromium.launch({ args: ["--no-sandbox", "--use-gl=angle", "--use-angle=swiftshader", "--enable-unsafe-swiftshader"] });
const tab = await browser.newPage({ viewport: { width: W, height: H } });
tab.on("console", (m) => m.type() === "error" && console.log(m.text().slice(0, 400)));
tab.on("pageerror", (e) => console.log("ошибка:", e.message));
await tab.goto("http://127.0.0.1:" + server.address().port + "/");
await tab.waitForFunction("window.ready", null, { timeout: 60000 });
// у мага высокий посох и шляпа, у затмения солнце над головой: отходим и смотрим выше. Копии видны только сзади и сверху
const frame = (n) => n.startsWith("mage.W.C") ? [1.22, 1.6] : n === "mage.R.A" ? [1.36, 0.2, -0.62, 6.5] : n === "mage.R.B" ? [1.06, 2.4, 0.7, 2, 2.3] : n === "rogue.R.A" ? [1.1, 0, -0.2, 6] : n === "necro.R.A" ? [1.2, 2.7, 0.8, 2.5, 2.4] : n.includes("mage") ? [1.02, 0.6] : n === "rogue.Q.A" ? [1.02, 0] : [0.94, 0];
const every = +(process.env.EVERY || 1);
for (const c of clips) {
  const cls = c.name.startsWith("strike.") ? c.name.slice(7) : c.name.split(".")[0];
  await tab.evaluate((h) => window.herd(h), c.frames[0].filter((l) => l.startsWith("A ")).map((l) => l.split(" ").slice(1, 3)));
  mkdirSync(join(out, c.name), { recursive: true });
  const t0 = Date.now();
  for (let i = +(process.env.FROM || 0); i < Math.min(c.frames.length, +(process.env.TO || 1e9)); i += every) {
    const st = stage[c.name] ?? [{ parts: [] }], f = st[Math.min(i, st.length - 1)];
    const url = await tab.evaluate(([f, k, e, p, a, at, ...lens]) => { if (e.t !== undefined) eye(e.t); else shoot(p, a, at, ...lens); return draw(f, k, e); }, [c.frames[i], cls, { parts: f.parts.filter((p) => p.s.startsWith("Necro_")), t: process.env.EFFECTS ? i / +process.env.FPS : undefined }, ...c.view, i / c.frames.length, ...frame(c.name)]);
    writeFileSync(join(out, c.name, String(i).padStart(3, "0") + ".jpg"), Buffer.from(url.split(",")[1], "base64"));
  }
  console.log(c.name, c.frames.length, "кадров,", ((Date.now() - t0) / 1000).toFixed(0), "с");
}
await browser.close();
server.close();
