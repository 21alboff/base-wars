// Рисует показы способностей из окна прокачки без Studio: расставляет всё настоящий tools/skillfilm/SkillDemo.lua, модели
// волка, скелетов и оружия настоящие, герой из деталей. Свет приблизительный, в игре его даёт ViewportFrame.
//   THREE=путь/node_modules/three MODELS=папка1:папка2 LUAU=путь node tests/preview/skilldemos.mjs ПАПКА [показы через запятую|all] [кадров в секунду] [ШxВ]
// MODELS — где искать Имя/model.glb. Кадры: ПАПКА/показ_кадр.jpg.
import { execFileSync } from "node:child_process";
import { createServer } from "node:http";
import { existsSync, mkdirSync, mkdtempSync, readFileSync, writeFileSync } from "node:fs";
import { createRequire } from "node:module";
import { tmpdir } from "node:os";
import { dirname, join, normalize } from "node:path";
import { fileURLToPath } from "node:url";

const here = dirname(fileURLToPath(import.meta.url)), root = join(here, "../..");
const [out, ids = "all", fps = "20", size = "480x300"] = process.argv.slice(2);
const [W, H] = size.split("x").map(Number);
mkdirSync(out, { recursive: true });
const { chromium } = createRequire(import.meta.url)(process.env.PLAYWRIGHT || "playwright");
const three = process.env.THREE, dirs = (process.env.MODELS || "").split(":");
const read = (p) => readFileSync(join(root, p), "utf8");
const mod = (name, src) => `local ${name} = (function()\n${src}\nend)()\n`;
const demo = read("tools/skillfilm/SkillDemo.lua").replace(/^local (Shared|Poses|Demos|Config) = .*$/gm, "");
const all = [...read("tools/skillfilm/SkillDemos.lua").matchAll(/^S\["([\w.]+)"\]/gm)].map((m) => m[1]).concat(["strike.mage", "strike.rogue", "strike.necro"]);
const want = ids === "all" ? all : ids.split(",");
const code = [read("tests/preview/shim.luau"), mod("Config", read("src/shared/Config.lua")), mod("Poses", read("src/shared/SkillPoses.lua")),
  mod("Demos", read("tools/skillfilm/SkillDemos.lua")), "Demos.use(Poses)", mod("SkillDemo", demo),
  `local SHAPES = { ${["WeaponShapes", "NecroShapes", "CreepShapes"].map((n) => `(function()\n${read(`src/shared/${n}.lua`)}\nend)()`).join(", ")} }`,
  `local IDS, FPS, SIZE = { ${want.map((x) => `"${x}"`).join(", ")} }, ${fps}, { ${W}, ${H} }`, "local BASE = 0", read("tests/preview/skilldemos.luau")].join("\n");
const file = join(mkdtempSync(join(tmpdir(), "demos-")), "demos.luau");
writeFileSync(file, code);
const frames = execFileSync(process.env.LUAU || "luau", [file], { encoding: "utf8", maxBuffer: 1 << 30 }).split("\n").filter((l) => l[0] === "{").map((l) => JSON.parse(l));
if (process.env.DUMP) { writeFileSync(process.env.DUMP, JSON.stringify(frames)); process.exit(0); } // только расстановка: её берёт skillfilm.py
const find = (n) => dirs.map((d) => join(d, n, "model.glb")).find(existsSync);

const page0 = `<body style="margin:0"><script type="importmap">{"imports":{"three":"/three/build/three.module.js"}}</script><script type="module">
import * as T from "three"; import { GLTFLoader } from "/three/examples/jsm/loaders/GLTFLoader.js";
const W = ${W}, H = ${H};
const r = new T.WebGLRenderer({ antialias: true, preserveDrawingBuffer: true }); r.setSize(W, H);
const canvas = document.createElement("canvas"); canvas.width = W; canvas.height = H; const g2 = canvas.getContext("2d");
const sky = document.createElement("canvas"); sky.width = 4; sky.height = 256; const g = sky.getContext("2d"), gr = g.createLinearGradient(0, 0, 0, 256);
gr.addColorStop(0, "rgb(46,58,104)"); gr.addColorStop(1, "rgb(128,150,186)"); g.fillStyle = gr; g.fillRect(0, 0, 4, 256);
const bg = new T.CanvasTexture(sky); bg.colorSpace = T.SRGBColorSpace;
const spot = document.createElement("canvas"); spot.width = spot.height = 128; const s2 = spot.getContext("2d"), sg = s2.createRadialGradient(64, 64, 0, 64, 64, 64);
sg.addColorStop(0, "rgba(255,255,255,.9)"); sg.addColorStop(.4, "rgba(255,255,255,.35)"); sg.addColorStop(1, "rgba(255,255,255,0)"); s2.fillStyle = sg; s2.fillRect(0, 0, 128, 128);
const spotTex = new T.CanvasTexture(spot);
const m4 = (c) => new T.Matrix4().set(c[3], c[4], c[5], c[0], c[6], c[7], c[8], c[1], c[9], c[10], c[11], c[2], 0, 0, 0, 1);
const geo = { Block: new T.BoxGeometry(1, 1, 1), Ball: new T.SphereGeometry(.5, 24, 16), Cylinder: new T.CylinderGeometry(.5, .5, 1, 40).rotateZ(Math.PI / 2), glow: new T.PlaneGeometry(1, 1).rotateY(Math.PI) };
const cache = {};
async function load(name) {
  return cache[name] ??= new GLTFLoader().loadAsync("/model/" + name).then((x) => { const s = x.scene; s.updateMatrixWorld(true); const list = [];
    s.traverse((o) => { if (o.isMesh) { const q = o.geometry.clone(); q.applyMatrix4(o.matrixWorld); list.push([q, o.material]); } });
    const b = new T.Box3(); list.forEach(([q]) => { q.computeBoundingBox(); b.union(q.boundingBox); }); const c = b.getCenter(new T.Vector3()), z = b.getSize(new T.Vector3());
    // модели смотрят в +Z, в Roblox перед — -Z
    list.forEach(([q]) => { q.translate(-c.x, -c.y, -c.z); q.scale(1 / z.x, 1 / z.y, 1 / z.z); q.rotateY(Math.PI); }); return list; }).catch(() => null);
}
const col = (c) => new T.Color().setRGB(c[0], c[1], c[2], T.SRGBColorSpace);
window.draw = async (f) => {
  const scene = new T.Scene(); scene.background = bg;
  scene.add(new T.AmbientLight("rgb(165,165,178)", 2.2)); const sun = new T.DirectionalLight("rgb(255,244,224)", 2.2); sun.position.set(-.5, 1, .8); scene.add(sun);
  const floor = new T.Mesh(new T.BoxGeometry(400, 1, 400), new T.MeshLambertMaterial({ color: "rgb(96,132,82)" })); floor.position.y = -.5; scene.add(floor);
  for (const p of f.parts) {
    const o = { color: col(p.c), transparent: p.a < .99, opacity: p.a, depthWrite: p.a > .99 };
    const list = geo[p.s] ? [[geo[p.s], null]] : (await load(p.s)) || [[geo.Block, null]];
    for (const [q, mat] of list) {
      let m;
      if (p.s === "glow") m = new T.MeshBasicMaterial({ ...o, map: spotTex, transparent: true, depthWrite: false, side: T.DoubleSide });
      else if (p.n) m = new T.MeshBasicMaterial(o);
      else if (mat && mat.map && !/Edge|Core/.test(p.s)) { m = mat.clone(); m.transparent = p.a < .99; m.opacity = p.a; }
      else m = new T.MeshLambertMaterial(o);
      const mesh = new T.Mesh(q, m); mesh.matrixAutoUpdate = false; mesh.matrix.copy(m4(p.m).multiply(new T.Matrix4().makeScale(...p.z))); scene.add(mesh);
    }
  }
  const cam = new T.PerspectiveCamera(f.fov, W / H, .1, 900); cam.position.set(...f.eye); cam.lookAt(...f.look); r.render(scene, cam);
  g2.globalAlpha = 1; g2.fillStyle = "rgb(60,72,116)"; g2.fillRect(0, 0, W, H); g2.globalAlpha = f.show; g2.drawImage(r.domElement, 0, 0);
  g2.textAlign = "center"; g2.textBaseline = "middle"; g2.lineJoin = "round";
  for (const t of f.texts) { g2.globalAlpha = Math.max(0, t.a); g2.font = "900 " + t.h + "px Montserrat, sans-serif"; g2.lineWidth = 3; g2.strokeStyle = "rgba(0,0,0,.75)"; g2.strokeText(t.t, t.x * W, t.y * H);
    g2.fillStyle = "rgb(" + t.c.map((x) => Math.round(x * 255)) + ")"; g2.fillText(t.t, t.x * W, t.y * H); }
  return canvas.toDataURL("image/jpeg", .92);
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
const every = +(process.env.EVERY || 1);
let n = 0;
for (const f of frames) {
  if (f.f % every) continue;
  const url = await page.evaluate((x) => window.draw(x), f);
  writeFileSync(join(out, `${f.id}_${String(f.f).padStart(3, "0")}.jpg`), Buffer.from(url.split(",")[1], "base64"));
  n++;
}
console.log("кадров:", n);
await browser.close(); server.close();
