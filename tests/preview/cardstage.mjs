// Рисует живые сценки карточек прокачки без Studio: места, позы и снаряды считают настоящие CardScenes, UnitAnimator
// и UnitSkeleton, модели — настоящие. Свет приблизительный, в игре его даёт ViewportFrame.
//   THREE=путь/node_modules/three MODELS=папка1:папка2 node tests/preview/cardstage.mjs ПАПКА [уровни 2,5] [кадров в секунду] [раса,раса] [шаг]
// MODELS — где искать Раса_Класс/model.glb. Кадры: ПАПКА/уровень_карточка_кадр.jpg; шаг 5 — рисовать каждый пятый.
// Их ставит в окно tests/preview/armychoice.py --stage.
import { execFileSync } from "node:child_process";
import { createServer } from "node:http";
import { existsSync, mkdirSync, mkdtempSync, readFileSync, writeFileSync } from "node:fs";
import { createRequire } from "node:module";
import { tmpdir } from "node:os";
import { dirname, join, normalize } from "node:path";
import { fileURLToPath } from "node:url";

const here = dirname(fileURLToPath(import.meta.url)), root = join(here, "../..");
const [out, levels = "2,3,4,5,6,7,8,9", fps = "20", races = "Kingdom,Midnight", every = "1"] = process.argv.slice(2);
mkdirSync(out, { recursive: true });
const { chromium } = createRequire(import.meta.url)(process.env.PLAYWRIGHT || "playwright");
const three = process.env.THREE;
const dirs = process.env.MODELS.split(":");
const read = (p) => readFileSync(join(root, p), "utf8");
const mod = (name, src) => `local ${name} = (function()\n${src}\nend)()\n`;
const stage = read("src/client/CardStage.lua").replace(/^local (\w+) = (game:GetService|ReplicatedStorage:Wait|require).*$/gm, "");
const code = [read("tests/preview/shim.luau"), mod("Config", read("src/shared/Config.lua")), mod("Animator", read("src/shared/UnitAnimator.lua")),
  mod("Skeleton", read("src/shared/UnitSkeleton.lua")), mod("Scenes", read("src/shared/CardScenes.lua")), mod("Stage", stage),
  `local HEIGHTS = { ${[...read("src/shared/HDAssets.lua").matchAll(/\["(\w+)"\] = \{[^}]*height = ([\d.]+)/g)].map((m) => `["${m[1]}"] = ${m[2]}`)} }`,
  `local LEVELS, FPS, RACES = { ${levels} }, ${fps}, { ${races.split(",").map((r) => `"${r}"`)} }`, read("tests/preview/cardstage.luau")].join("\n");
const file = join(mkdtempSync(join(tmpdir(), "stage-")), "stage.luau");
writeFileSync(file, code);
const frames = execFileSync(process.env.LUAU || "luau", [file], { encoding: "utf8", maxBuffer: 1 << 29 }).split("\n").filter((l) => l[0] === "{").map((l) => JSON.parse(l)).filter((f) => f.f % +every === 0);
const assets = JSON.parse(JSON.stringify({ Kingdom_Siege: -90 })); // yaw из HDAssets
const find = (n) => dirs.map((d) => join(d, n, "model.glb")).find(existsSync);

const page0 = `<script type="importmap">{"imports":{"three":"/three/build/three.module.js"}}</script><script type="module">
import * as T from "three"; import { GLTFLoader } from "/three/examples/jsm/loaders/GLTFLoader.js"; import { clone } from "/three/examples/jsm/utils/SkeletonUtils.js";
const W = 716, H = 416;
const r = new T.WebGLRenderer({ antialias: true, preserveDrawingBuffer: true }); r.setSize(W, H); document.body.append(r.domElement);
const sky = document.createElement("canvas"); sky.width = 4; sky.height = 256; const g = sky.getContext("2d"), gr = g.createLinearGradient(0, 0, 0, 256);
gr.addColorStop(0, "rgb(92,132,176)"); gr.addColorStop(1, "rgb(196,206,200)"); g.fillStyle = gr; g.fillRect(0, 0, 4, 256);
const bg = new T.CanvasTexture(sky); bg.colorSpace = T.SRGBColorSpace;
const cache = {}, yaw = ${JSON.stringify(assets)};
async function load(kind) { return cache[kind] ??= new GLTFLoader().loadAsync("/model/" + kind).then((x) => x.scene); }
const m4 = (c) => new T.Matrix4().set(c[3], c[4], c[5], c[0], c[6], c[7], c[8], c[1], c[9], c[10], c[11], c[2], 0, 0, 0, 1);
const flip = new T.Quaternion().setFromAxisAngle(new T.Vector3(0, 1, 0), Math.PI);
async function actor(kind, h) {
  const inner = clone(await load(kind)); inner.updateMatrixWorld(true);
  const rest = {}; inner.traverse((o) => { if (o.isBone) rest[o.name] = { o, q: o.quaternion.clone(), w: o.getWorldQuaternion(new T.Quaternion()) }; if (o.isMesh) o.frustumCulled = false; });
  const turn = new T.Group(); turn.add(inner); turn.rotation.y = Math.PI + (yaw[kind] || 0) * Math.PI / 180; turn.updateMatrixWorld(true);
  let b = new T.Box3().setFromObject(turn, true); const s = h / (b.max.y - b.min.y);
  const fit = new T.Group(); fit.add(turn); fit.scale.setScalar(s); fit.position.set(-(b.min.x + b.max.x) / 2 * s, -b.min.y * s, -(b.min.z + b.max.z) / 2 * s);
  const top = new T.Group(); top.add(fit); top.matrixAutoUpdate = false; return { top, rest };
}
const lit = (c, o = {}) => new T.MeshLambertMaterial({ color: c, ...o });
const shapes = {
  arrow: (e) => new T.Mesh(e.shot[2] ? new T.SphereGeometry(e.shot[0][0] / 2, 16, 12) : new T.BoxGeometry(...e.shot[0]), new T[e.shot[2] ? "MeshBasicMaterial" : "MeshLambertMaterial"]({ color: "rgb(" + e.shot[1] + ")" })),
  ball: () => new T.Mesh(new T.SphereGeometry(.65, 20, 14), lit("rgb(96,92,90)")),
  chunk: (e) => new T.Mesh(new T.BoxGeometry(e.size, e.size, e.size), lit("rgb(150,146,138)")),
  flash: (e) => new T.Mesh(new T.SphereGeometry(e.size / 2, 20, 14), new T.MeshBasicMaterial({ color: e.tone === "fire" ? "rgb(255,176,70)" : "rgb(190,225,255)", transparent: true, opacity: e.alpha })),
  shield: (e) => { const m = new T.Mesh(new T.CylinderGeometry(e.size / 2, e.size / 2, .12, 32), lit("rgb(110,180,255)", { transparent: true, opacity: e.alpha })); m.geometry.rotateZ(Math.PI / 2); return m; } };
let key, scene, cast;
window.draw = async (f) => {
  if (key !== f.level + "_" + f.card) {
    key = f.level + "_" + f.card; scene = new T.Scene(); scene.background = bg;
    scene.add(new T.AmbientLight("rgb(150,150,160)", 2.4)); const sun = new T.DirectionalLight("rgb(255,244,224)", 2.4); sun.position.set(-.6, 1, .9); scene.add(sun);
    const floor = new T.Mesh(new T.BoxGeometry(600, 1, 600), lit("rgb(104,128,84)")); floor.position.y = -.5; scene.add(floor);
    cast = []; for (const a of f.actors) { const x = await actor(a.kind, a.h); scene.add(x.top); cast.push(x); }
  }
  f.actors.forEach((a, i) => {
    const c = cast[i]; c.top.traverse((o) => { if (o.isMesh && a.fade > 0) { if (!o.own) { o.material = o.material.clone(); o.own = true; } o.material.transparent = true; o.material.opacity = 1 - a.fade; } });
    c.top.matrix.copy(m4(a.at).multiply(m4(a.body)));
    for (const [n, b] of Object.entries(c.rest)) { b.o.quaternion.copy(b.q); const v = a.bones[n]; if (!v) continue;
      const q = new T.Quaternion().setFromRotationMatrix(new T.Matrix4().makeRotationX(v[0]).multiply(new T.Matrix4().makeRotationY(v[1])).multiply(new T.Matrix4().makeRotationZ(v[2])));
      q.premultiply(flip).multiply(flip.clone().invert()); b.o.quaternion.multiply(b.w.clone().invert().multiply(q).multiply(b.w)); }
  });
  const fx = new T.Group(); for (const e of f.fx) { const m = shapes[e.kind](e); m.position.set(...e.p); m.rotation.z = e.tilt; fx.add(m); } scene.add(fx);
  const cam = new T.PerspectiveCamera(f.fov, W / H, .1, 900); cam.position.set(...f.eye); cam.lookAt(...f.look);
  r.render(scene, cam); scene.remove(fx);
  return r.domElement.toDataURL("image/jpeg", .93);
};
window.ready = true;</script>`;
const server = createServer((q, s) => {
  const u = decodeURIComponent(q.url);
  if (u === "/") return s.writeHead(200, { "content-type": "text/html" }).end(page0);
  if (u.startsWith("/model/")) { const p = find(u.slice(7)); if (!p) console.error("нет модели", u); return p ? s.end(readFileSync(p)) : s.writeHead(404).end(); }
  if (u.startsWith("/three/")) return s.writeHead(200, { "content-type": "text/javascript" }).end(readFileSync(join(three, normalize(u.slice(7)))));
  s.writeHead(404).end();
}).listen(0);
const browser = await chromium.launch({ args: ["--use-gl=angle", "--use-angle=swiftshader", "--enable-unsafe-swiftshader"] });
const page = await browser.newPage();
page.on("pageerror", (e) => console.error(String(e)));
await page.goto(`http://localhost:${server.address().port}/`);
await page.waitForFunction("window.ready");
for (const f of frames) {
  const url = await page.evaluate((x) => window.draw(x), f);
  writeFileSync(join(out, `${f.level}_${f.card}_${String(f.f).padStart(3, "0")}.jpg`), Buffer.from(url.split(",")[1], "base64"));
}
console.log("кадров:", frames.length);
await browser.close(); server.close();
