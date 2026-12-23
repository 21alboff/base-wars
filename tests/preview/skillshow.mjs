// Рисует способности и удары героев без Studio: настоящие StrikeFx, SkillShow и SkillPoses под заглушкой Roblox.
//   LUAU=путь/luau PLAYWRIGHT=путь/node_modules/playwright node tests/preview/skillshow.mjs папка [фильтр]
// Серпы (Fx.slash) здесь гладкими лентами, без рисунка, сетки камней не видны: их показывает attackfilm.py.
// FPS=60 — чаще кадры, SCALE=2 — крупнее картинка (для ролика), LITE=1 — лёгкая графика.
// На каждую способность — папка кадров (обычно 20 в секунду) и лист из шести кадров. Свечение приблизительное: в Roblox его даёт Bloom.
import { execFileSync } from "node:child_process";
import { mkdirSync, readFileSync, writeFileSync, mkdtempSync } from "node:fs";
import { createRequire } from "node:module";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { tmpdir } from "node:os";

const here = dirname(fileURLToPath(import.meta.url));
const root = join(here, "../..");
const read = (p) => readFileSync(join(root, p), "utf8");
const out = process.argv[2], filter = process.argv[3] || "";
const mod = (name, src) => `local ${name} = (function()\n${src}\nend)()\n`;
const poses = read("tests/preview/skillposes.luau");
// из skillposes.luau берём тело (BODY, put, frame) без списка кадров, со сдвигом тела
const body = poses.slice(poses.indexOf("local R = math.rad"), poses.indexOf('for _, class in ipairs({ "mage"'))
  .replace("local function frame(title, pose, blade, class)", "function bodyFrame(title, pose, blade, class, shift)\n\tshift = shift or Vector3.new(0, 0, 0)")
  .replace("CFrame.new(0, 3.05, 0)", "CFrame.new(0, 3.05, 0) + shift");
const lite = process.env.LITE ? "true" : "false";
const code = read("tests/preview/shim.luau") + `
SHOW_FPS = ${Number(process.env.FPS || 20)}
CLOCK = 0
os = { clock = function() return CLOCK end }
TweenInfo = { new = function() return {} end }
NumberSequence = { new = function(a) return a end }
NumberSequenceKeypoint = { new = function(t, v) return { t, v } end }
NumberRange = { new = function(a, b) return { a, b or a } end }
ColorSequence = { new = function(a) return a end }
script = { Parent = { WaitForChild = function(_, n) return n end } }
local LiteStub = { isOn = function() return ${lite} end, get = function(_, d) return d end, Changed = { Connect = function() end } }
local vm = getmetatable(Vector3.zero)
local C0 = getmetatable(CFrame.new())
local loaded = {}
do
	local real, shared = game, { WaitForChild = function(_, n) return n end }
	local rep = { FindFirstChild = function() end, WaitForChild = function() return shared end }
	game = { GetService = function(_, n) return n == "ReplicatedStorage" and rep or real:GetService(n) end }
end
local function require(n) return n == "LiteMode" and LiteStub or loaded[n] end
do local I = getmetatable(workspace); I.Emit = function() end end
` + mod("Shapes", read("src/shared/FxShapes.lua")) + "loaded.FxShapes = Shapes\n" + mod("Fx", read("src/client/StrikeFx.lua")) + "loaded.StrikeFx = Fx\n" + mod("Zone", read("src/client/ZoneShow.lua")) + mod("Show", read("src/client/SkillShow.lua")) +
  mod("LevelShow", read("src/client/LevelShow.lua")) + mod("Punch", read("src/client/HitPunch.lua")) + mod("P", read("src/shared/SkillPoses.lua")) + body + read("tests/preview/skillshow.luau");
const file = join(mkdtempSync(join(tmpdir(), "show-")), "show.luau");
writeFileSync(file, code);
const text = execFileSync(process.env.LUAU || "luau", [file], { maxBuffer: 1 << 30, encoding: "utf8" });

const clips = [];
for (const line of text.split("\n")) {
  const w = line.split(" ");
  if (w[0] === "CLIP") clips.push({ name: w[1], frames: [] });
  else if (w[0] === "FRAME") clips.at(-1).frames.push({ body: [], beams: [], parts: [], quads: [], bits: [] });
  else if (w[0] === "PEAK") { clips.at(-1).peak = [w[1], w[2]]; console.log(clips.at(-1).name, "лучей:", w[1], "деталей:", w[2]); }
  else if (!clips.length || !line) continue;
  else {
    const f = clips.at(-1).frames.at(-1);
    const num = (s) => s.split(",").map(Number);
    if (w[0] === "B") f.beams.push({ p: w.slice(1, 5).map(num), w: [+w[5], +w[6]], c: num(w[7]), t: +w[8], e: +w[9] });
    else if (w[0] === "P") f.parts.push({ shape: w[1], mat: w[2], pos: num(w[3]), r: num(w[4]), u: num(w[5]), s: num(w[6]), c: num(w[7]), t: +w[8] });
    else if (w[0] === "Q") f.quads.push({ tex: w[1], pos: num(w[2]), x: num(w[3]), y: num(w[4]), s: +w[5], c: num(w[6]), t: +w[7], e: +w[8] });
    else if (w[0] === "L") f.bits.push({ tex: w[1], pos: num(w[2]), s: +w[3], c: num(w[4]), rot: +w[5], q: +w[6] });
    else f.body.push([w[0], ...w.slice(1).map(Number)]);
  }
}

// картинки эффектов рисует tools/textures/make_fx.py (нужны pillow и numpy)
const texDir = mkdtempSync(join(tmpdir(), "fxtex-"));
for (const f of ["make_fx.py", "make_slash.py"]) execFileSync("python3", [join(root, "tools/textures", f), texDir]);
const TEX = Object.fromEntries(["leaf", "petal", "flower", "swirl", "glow", "puff"].map((n) => [n, "data:image/png;base64," +
  readFileSync(join(texDir, `Fx${n[0].toUpperCase()}${n.slice(1)}_color.png`)).toString("base64")]));

const S = Number(process.env.SCALE || 1);
const page = `<canvas id=c width=${640 * S} height=${400 * S}></canvas><script>
const W=${640 * S},H=${400 * S},cv=document.getElementById('c'),g=cv.getContext('2d');
const small=document.createElement('canvas');small.width=W/4;small.height=H/4;const sg=small.getContext('2d');
const glow=document.createElement('canvas');glow.width=W;glow.height=H;const gg=glow.getContext('2d');
let cam;
const sub=(a,b)=>[a[0]-b[0],a[1]-b[1],a[2]-b[2]],dot=(a,b)=>a[0]*b[0]+a[1]*b[1]+a[2]*b[2],cross=(a,b)=>[a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0]],add=(a,b,k=1)=>[a[0]+b[0]*k,a[1]+b[1]*k,a[2]+b[2]*k],unit=a=>{const l=Math.hypot(...a)||1;return a.map(x=>x/l)};
function setCam(pos,at){const f=unit(sub(at,pos)),r=unit(cross(f,[0,1,0])),u=cross(r,f);cam={pos,f,r,u}}
function pr(p){const d=sub(p,cam.pos),z=Math.max(0.3,dot(d,cam.f)),k=${430 * S}/z;return [W/2+dot(d,cam.r)*k,H/2-dot(d,cam.u)*k,z,k]}
function poly(c,pts,fill){c.fillStyle=fill;c.beginPath();pts.forEach((p,i)=>i?c.lineTo(p[0],p[1]):c.moveTo(p[0],p[1]));c.closePath();c.fill()}
const rgba=(c,a)=>'rgba('+c.map(Math.round).join(',')+','+a+')';
const F=[[0,1,3,2],[4,6,7,5],[0,4,5,1],[2,3,7,6],[0,2,6,4],[1,5,7,3]];
function box(list,pos,r,u,b,s,c,a,neon){const v=[];for(const x of[-.5,.5])for(const y of[-.5,.5])for(const z of[-.5,.5])v.push(add(add(add(pos,r,x*s[0]),u,y*s[1]),b,z*s[2]));
 for(const f of F){const q=f.map(i=>v[i]);let n=cross(sub(q[1],q[0]),sub(q[2],q[0]));const m=q.reduce((x,y)=>add(x,y,.25),[0,0,0]);if(dot(sub(m,pos),n)<0)n=n.map(x=>-x);if(dot(sub(cam.pos,m),n)<=0)continue;n=unit(n);
 const k=neon?1:.6+.4*Math.max(0,dot(n,unit([-.4,.8,.3])));list.push({z:pr(m)[2],draw(c2){poly(c2,q.map(pr),rgba(c.map(x=>x*k),a))},neon})}}
// треугольная призма: клин Roblox высокий у +Z и сходит на нет к -Z
function wedge(list,pos,r,u,b,s,c,a,neon){const v=(x,y,z)=>add(add(add(pos,r,x*s[0]),u,y*s[1]),b,z*s[2]);
 for(const sd of[-.5,.5])list.push({z:pr(pos)[2],draw(c2){poly(c2,[v(sd,-.5,-.5),v(sd,-.5,.5),v(sd,.5,.5)].map(pr),rgba(c.map(x=>x*(sd>0?1:.8)),a))},neon});
 list.push({z:pr(pos)[2]-.01,draw(c2){poly(c2,[v(-.5,-.5,-.5),v(.5,-.5,-.5),v(.5,.5,.5),v(-.5,.5,.5)].map(pr),rgba(c.map(x=>Math.min(255,x*1.12)),a))},neon})}
// картинка, окрашенная умножением, как Beam.Color
const IMG={},TINT={};
async function load(t){for(const k in t){const i=new Image();i.src=t[k];await i.decode();IMG[k]=i}}
function tint(k,c){const key=k+c.map(Math.round);if(TINT[key])return TINT[key];const n=Math.min(256,IMG[k].width),q=document.createElement('canvas');q.width=q.height=n;const x=q.getContext('2d');
 x.drawImage(IMG[k],0,0,n,n);x.globalCompositeOperation='multiply';x.fillStyle=rgba(c,1);x.fillRect(0,0,n,n);x.globalCompositeOperation='destination-in';x.drawImage(IMG[k],0,0,n,n);return TINT[key]=q}
// картинка в плоскости: сетка 10x10 аффинных клеток
function quad(c,q){const im=tint(q.tex,q.c),n=im.width,N=10,P=[];for(let i=0;i<=N;i++){P.push([]);for(let j=0;j<=N;j++)P[i].push(pr(add(add(q.pos,q.x,(i/N-.5)*q.s),q.y,(j/N-.5)*q.s)))}
 c.globalAlpha=1-q.t;for(let i=0;i<N;i++)for(let j=0;j<N;j++){const A=P[i][j],B=P[i+1][j],D=P[i][j+1],E=P[i+1][j+1];if(A[2]<1||B[2]<1||D[2]<1||E[2]<1)continue;const w=n/N;
  c.save();c.setTransform((B[0]-A[0])/w,(B[1]-A[1])/w,(D[0]-A[0])/w,(D[1]-A[1])/w,A[0],A[1]);c.drawImage(im,i*w,j*w,w,w,0,0,w*1.04,w*1.04);c.restore()}c.globalAlpha=1}
const COL={zone:[92,140,98],mage:[112,124,190],rogue:[92,140,98],necro:[130,92,150]};
function draw(fr,cls){
 g.globalCompositeOperation='source-over';
 const sky=g.createLinearGradient(0,0,0,H);sky.addColorStop(0,'#5a5478');sky.addColorStop(.42,'#d99a78');sky.addColorStop(.43,'#6b7a4c');sky.addColorStop(1,'#46583a');g.fillStyle=sky;g.fillRect(0,0,W,H);
 g.strokeStyle='rgba(255,240,200,.07)';for(let i=-40;i<=40;i+=5){for(const l of[[[i,0,-60],[i,0,14]],[[-60,0,i],[60,0,i]]]){const a=pr(l[0]),b=pr(l[1]);if(a[2]<.5||b[2]<.5)continue;g.beginPath();g.moveTo(a[0],a[1]);g.lineTo(b[0],b[1]);g.stroke()}}
 gg.globalCompositeOperation='source-over';gg.clearRect(0,0,W,H);gg.globalCompositeOperation='lighter';
 const list=[];
 for(const v of fr.body){const [n,...a]=v;const c=n=='Head'?[240,205,160]:n=='W'?(cls=='mage'?[120,84,60]:[225,230,240]):n=='G'?[200,160,70]:n=='O'?[170,240,255]:COL[cls];box(list,a.slice(0,3),a.slice(3,6),a.slice(6,9),a.slice(9,12),a.slice(12),n[0]=='L'&&n!='LowerTorso'?c.map(x=>x*.8):c,1,n=='O')}
 for(const p of fr.parts){if(p.t>=.99)continue;
  if(p.shape=='Ball'){const q=pr(p.pos),R=p.s[0]/2*q[3];if(R<.5)continue;const a=1-p.t,ff=p.mat=='ForceField';
   list.push({z:q[2],neon:p.mat!='SmoothPlastic',draw(c){const G=pr([p.pos[0],0,p.pos[2]]);c.save();
    if(p.pos[1]-p.s[0]/2<-.2){const e=Math.sqrt(Math.max(0,(p.s[0]/2)**2-p.pos[1]**2))*q[3];c.beginPath();c.rect(0,0,W,G[1]);c.ellipse(G[0],G[1],e,e*.42,0,0,7);c.clip()}
    const gr=c.createRadialGradient(q[0],q[1],R*(ff?.55:.1),q[0],q[1],R);if(ff){gr.addColorStop(0,rgba(p.c,.03));gr.addColorStop(.8,rgba(p.c,.25*a));gr.addColorStop(1,rgba(p.c,.9*a))}else{gr.addColorStop(0,rgba(p.c,a));gr.addColorStop(1,rgba(p.c,a*(p.mat=='Neon'?.85:1)))}
    c.fillStyle=gr;c.beginPath();c.arc(q[0],q[1],R,0,7);c.fill();c.restore()}})}
  else if(p.shape=='Wedge')wedge(list,p.pos,p.r,p.u,cross(p.r,p.u),p.s,p.c,1-p.t,true);
  else box(list,p.pos,p.r,p.u,cross(p.r,p.u),p.s,p.c,1-p.t,p.mat=='Neon')}
 for(const b of fr.beams){const pts=[];const N=9;for(let i=0;i<=N;i++){const s=i/N,u=1-s;let p=[0,0,0];[u*u*u,3*u*u*s,3*u*s*s,s*s*s].forEach((k,j)=>p=add(p,b.p[j],k));pts.push([pr(p),(b.w[0]+(b.w[1]-b.w[0])*s)/2,p])}
  for(let i=0;i<N;i++){const A=pts[i],B=pts[i+1];if(A[2][1]<-.3&&B[2][1]<-.3||A[0][2]<1||B[0][2]<1)continue;const dx=B[0][0]-A[0][0],dy=B[0][1]-A[0][1],l=Math.hypot(dx,dy)||1,nx=-dy/l,ny=dx/l,wa=A[1]*A[0][3],wb=B[1]*B[0][3];
   const e=.1;const q=[[A[0][0]+nx*wa-dx/l*e,A[0][1]+ny*wa-dy/l*e],[B[0][0]+nx*wb+dx/l*e,B[0][1]+ny*wb+dy/l*e],[B[0][0]-nx*wb+dx/l*e,B[0][1]-ny*wb+dy/l*e],[A[0][0]-nx*wa-dx/l*e,A[0][1]-ny*wa-dy/l*e]];
   list.push({z:(A[0][2]+B[0][2])/2-.2*b.e,neon:b.e>0,add:b.e,draw(c){poly(c,q,rgba(b.c,1-b.t))}})}}
 for(const q of fr.quads)list.push({z:pr(q.pos)[2]+(Math.abs(q.x[1])<.3&&Math.abs(q.y[1])<.3?60:0),neon:true,add:q.e,draw(c){quad(c,q)}});
 for(const b of fr.bits){const p=pr(b.pos);if(p[2]<1||b.pos[1]<-.2)continue;const R=b.s*p[3]*(b.tex=='spark'?.5:1);if(R<.5)continue;list.push({z:p[2],neon:b.tex=='spark',add:b.tex=='spark'?1:0,draw(c){const im=tint(b.tex=='spark'?'glow':b.tex,b.c);c.save();c.translate(p[0],p[1]);c.rotate(b.rot/57.3);c.scale(1/(1+b.q),1);c.drawImage(im,-R,-R,2*R,2*R);c.restore()}})}
 list.sort((a,b)=>b.z-a.z);
 for(const o of list){g.globalCompositeOperation=o.add>.9?'lighter':'source-over';o.draw(g);if(o.neon)o.draw(gg)}
 sg.clearRect(0,0,W/4,H/4);sg.filter='blur(3px)';sg.drawImage(glow,0,0,W/4,H/4);sg.filter='none';
 g.globalCompositeOperation='lighter';g.globalAlpha=.5;g.drawImage(small,0,0,W,H);g.globalAlpha=1;
 return cv.toDataURL('image/jpeg',.88)}
</script>`;
const { chromium } = createRequire(import.meta.url)(process.env.PLAYWRIGHT || "playwright");
const browser = await chromium.launch({ executablePath: process.env.CHROME || undefined, args: ["--no-sandbox"] });
const tab = await browser.newPage({ viewport: { width: 640, height: 400 } });
await tab.setContent(page);
await tab.evaluate((t) => load(t), TEX);
for (const c of clips) {
  if (!c.name.includes(filter)) continue;
  const punch = c.name.startsWith("punch"), cls = punch || c.name.startsWith("combo") ? c.name.slice(6) : c.name.split(".")[0];
  const wide = /mage\.W\.[AB]|necro\.W\.C/.test(c.name), combo = c.name.startsWith("combo"), big = /zone\.(roar|collapse)/.test(c.name);
  await tab.evaluate(([p, a]) => setCam(p, a), c.name.endsWith("levelup") ? [[0, 12, 19], [0, 4.5, 0]] : c.name.startsWith("zone") ? (big ? [[22, 17, 26], [0, 0, -4]] : [[14, 11, 17], [0, 1, -4]]) : punch ? (cls == "mage" ? [[13, 7.5, 4], [0, 2.6, -7]] : [[13, 6.5, 3], [0, 2.5, -4]]) : combo ? [[9, 7, 9], [0, 3, -3]] : wide ? [[17, 11, 12], [0, 2.5, -9]] : [[13, 9, 11], [0, 2.8, -3]]);
  const dir = join(out, c.name);
  mkdirSync(dir, { recursive: true });
  for (let i = 0; i < c.frames.length; i++) {
    const url = await tab.evaluate(([f, k]) => draw(f, k), [c.frames[i], cls]);
    writeFileSync(join(dir, String(i).padStart(3, "0") + ".jpg"), Buffer.from(url.split(",")[1], "base64"));
  }
}
await browser.close();
