// Картинка воды без Studio: настоящий клиентский скрипт Water под заглушкой Roblox, его ленты рисует three.js.
//   python3 tools/textures/make_water.py ПАПКА
//   THREE=путь/node_modules/three PLAYWRIGHT=путь/node_modules/playwright node tests/preview/water.mjs ПАПКА [секунда] [кадров ролика]
// Рельеф, ленты, изгибы и картинки — как в игре. Свет, трава и сама вода рельефа приблизительные: их даёт Roblox.
import { execFileSync } from "node:child_process";
import { createServer } from "node:http";
import { readFileSync, writeFileSync } from "node:fs";
import { createRequire } from "node:module";
import { dirname, join, normalize } from "node:path";
import { fileURLToPath } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
const out = process.argv[2], clock = Number(process.argv[3] || 0), frames = Number(process.argv[4] || 0);
const { chromium } = createRequire(import.meta.url)(process.env.PLAYWRIGHT || "playwright");
const three = process.env.THREE || "three";
const text = execFileSync("python3", [join(here, "render.py"), "water@dump"], { encoding: "utf8", maxBuffer: 1 << 28 });
const rows = (tag) => text.split("\n").filter((l) => l.startsWith(`-- ${tag}|`)).map((l) => l.split("|").slice(1));
const ids = JSON.parse(readFileSync(join(here, "../../tools/textures/assets.json"), "utf8"));
const name = Object.fromEntries(Object.entries(ids).map(([k, v]) => [String(v.id), k]));
const data = {
  clock,
  beams: rows("beam").map(([n, t, a, b, ...q]) => ({ n, t: name[t], a: a.split(",").map(Number), b: b.split(",").map(Number), q: q.map(Number) })),
  rocks: rows("rock").map(([r]) => r.split(",").map(Number)),
  land: rows("land").map(([x, r]) => [Number(x), r.split(",").map((q) => q.split(":"))]),
};

const page_ = `<!doctype html><body style="margin:0"><script type="importmap">{"imports":{"three":"/three/build/three.module.js"}}</script>
<script type="module">
import * as T from "three";
const D = await (await fetch("/data")).json();
const R = new T.WebGLRenderer({ antialias: true, preserveDrawingBuffer: true }); R.setSize(1400, 790); document.body.append(R.domElement);
R.shadowMap.enabled = true;
const S = new T.Scene(); S.background = new T.Color(0xd9c3b0); S.fog = new T.Fog(0xd9c3b0, 120, 420);
S.add(new T.HemisphereLight(0xf0ecf4, 0x7a7a58, 2.3));
const sun = new T.DirectionalLight(0xffe0b4, 2.4); sun.position.set(-60, 70, 0); S.add(sun);
const tex = {}; const load = async (f, srgb) => { const t = await new T.TextureLoader().loadAsync("/out/" + f + ".png"); if (srgb) t.colorSpace = T.SRGBColorSpace; t.wrapS = t.wrapT = T.RepeatWrapping; t.anisotropy = 8; return t; };
// земля: галька своей картинкой, остальное цветом
const COL = { Grass: [86, 118, 54], LeafyGrass: [74, 104, 50], Ground: [112, 92, 68], Mud: [84, 68, 52], Rock: [120, 118, 112], Cobblestone: [140, 134, 122], Sand: [190, 176, 134], Salt: [255, 255, 255], Snow: [230, 232, 236] };
const nz = D.land[0][1].length, pos = [], uv = [], col = [], wet = [], idx = [];
D.land.forEach(([x, r]) => r.forEach(([h, m], j) => { const z = -216 + j * 2; pos.push(x, +h, z); uv.push(x / 15, z / 15); const c = new T.Color().setRGB(...(COL[m] || [120, 120, 110]).map((v) => v / 255), T.SRGBColorSpace); col.push(c.r, c.g, c.b); wet.push(m === "Salt" ? 1 : 0); }));
for (let i = 0; i < D.land.length - 1; i++) for (let j = 0; j < nz - 1; j++) { const a = i * nz + j; idx.push(a, a + 1, a + nz, a + 1, a + nz + 1, a + nz); }
const g = new T.BufferGeometry(); for (const [k, v, n] of [["position", pos, 3], ["uv", uv, 2], ["color", col, 3], ["wet", wet, 1]]) g.setAttribute(k, new T.Float32BufferAttribute(v, n));
g.setIndex(idx); g.computeVertexNormals();
const lm = new T.MeshStandardMaterial({ vertexColors: true, roughness: 1, map: await load("Pebbles_color", true) });
lm.onBeforeCompile = (s) => { s.vertexShader = "attribute float wet; varying float vWet;\\n" + s.vertexShader.replace("#include <begin_vertex>", "#include <begin_vertex>\\nvWet = wet;");
  s.fragmentShader = "varying float vWet;\\n" + s.fragmentShader.replace("#include <map_fragment>", "vec4 peb = texture2D(map, vMapUv); diffuseColor.rgb *= mix(vec3(1.0), peb.rgb, vWet);"); };
S.add(new T.Mesh(g, lm));
for (const r of D.rocks) { const m = new T.Mesh(new T.BoxGeometry(r[0], r[1], r[2]), new T.MeshStandardMaterial({ color: 0x706c64 })); m.matrixAutoUpdate = false; m.matrix.set(r[6], r[7], r[8], r[3], r[9], r[10], r[11], r[4], r[12], r[13], r[14], r[5], 0, 0, 0, 1); S.add(m); }
// вода рельефа: прозрачная, слегка бирюзовая
const w = new T.Mesh(new T.PlaneGeometry(200, 260), new T.MeshBasicMaterial({ color: 0x2c8c96, transparent: true, opacity: .16, depthWrite: false })); w.rotation.x = -Math.PI / 2; w.position.set(0, -1.9, -76); w.renderOrder = 1; S.add(w);
const SPEED = { Net: .035, Streaks: .17, Shore: .05, Cascade: .55, Foam: .22 };
const V = (a, i) => new T.Vector3(a[i], a[i + 1], a[i + 2]);
const flow = [];
const LAYER = ["Depth", "Net", "Streaks", "Shore", "Cascade", "Foam"];
for (const n of LAYER) for (const b of D.beams.filter((q) => q.n === n && Math.abs(q.a[0]) < 200)) {
  const [w0, w1, c0, c1, seg, tiles, t0, t1] = b.q, p0 = V(b.a, 0), p3 = V(b.b, 0), y0 = V(b.a, 6), y1 = V(b.b, 6);
  const curve = new T.CubicBezierCurve3(p0, p0.clone().addScaledVector(V(b.a, 3), c0), p3.clone().addScaledVector(V(b.b, 3), -c1), p3);
  const P = [], U = [], A = [], I = [];
  for (let i = 0; i <= seg; i++) { const t = i / seg, p = curve.getPoint(t), tan = curve.getTangent(t), y = y0.clone().lerp(y1, t); y.addScaledVector(tan, -y.dot(tan)).normalize(); const hw = (w0 + (w1 - w0) * t) / 2;
    for (const e of [-1, 1]) { const q = p.clone().addScaledVector(y, e * hw); P.push(q.x, q.y, q.z); U.push((e + 1) / 2, -(t * tiles - D.clock * (SPEED[n] || 0))); A.push(1, 1, 1, 1 - (t0 + (t1 - t0) * t)); }
    if (i) { const k = i * 2; I.push(k - 2, k - 1, k, k - 1, k + 1, k); } }
  const bg = new T.BufferGeometry(); bg.setAttribute("position", new T.Float32BufferAttribute(P, 3)); bg.setAttribute("uv", new T.Float32BufferAttribute(U, 2)); bg.setAttribute("color", new T.Float32BufferAttribute(A, 4)); bg.setIndex(I);
  tex[b.t] ||= await load(b.t, true);
  const m = new T.Mesh(bg, new T.MeshBasicMaterial({ map: tex[b.t], transparent: true, vertexColors: true, depthWrite: false, side: T.DoubleSide })); S.add(m);
  flow.push([m, SPEED[n] || 0, U.slice()]);
  m.renderOrder = 2 + LAYER.indexOf(n);
}
const cam = new T.PerspectiveCamera(60, 1400 / 790, .1, 900);
window.shot = (e, t) => { cam.position.set(...e); cam.lookAt(...t); R.render(S, cam); return R.domElement.toDataURL("image/jpeg", .9); };
window.tick = (dt) => { for (const [m, v, U] of flow) { const a = m.geometry.attributes.uv; for (let i = 1; i < U.length; i += 2) a.array[i] = U[i] + dt * v; a.needsUpdate = true; } };
window.ready = true;
</script>`;
const server = createServer((q, a) => {
  const url = decodeURIComponent(q.url);
  try {
    if (url === "/") a.setHeader("content-type", "text/html"), a.end(page_);
    else if (url === "/data") a.end(JSON.stringify(data));
    else {
      const [, base, ...rest] = normalize(url).split("/");
      if (url.endsWith(".js")) a.setHeader("content-type", "text/javascript");
      a.end(readFileSync(join(base === "three" ? three : out, ...rest)));
    }
  } catch { a.statusCode = 404; a.end(); }
}).listen(0);
const b = await chromium.launch({ executablePath: process.env.CHROME, args: ["--use-gl=angle", "--use-angle=swiftshader", "--enable-unsafe-swiftshader"] });
const p = await b.newPage();
p.on("console", (m) => console.log(m.text())); p.on("pageerror", (e) => console.log(e.message));
await p.goto(`http://127.0.0.1:${server.address().port}/`);
await p.waitForFunction("window.ready", null, { timeout: 40000 });
const VIEWS = { reka: [[-6, 13, -40], [2, -3, -82]], kaskad: [[14, 12, -138], [7, 3, -186]], sverhu: [[24, 40, -62], [0, -2, -122]] };
for (const [n, [e, t]] of Object.entries(VIEWS)) {
  const url = await p.evaluate(([e, t]) => window.shot(e, t), [e, t]);
  writeFileSync(join(out, `voda-${n}.jpg`), Buffer.from(url.split(",")[1], "base64"));
}
for (let i = 0; i < frames; i++) { // кадры ролика по 24 в секунду, вид с берега
  const url = await p.evaluate(([e, t, s]) => (window.tick(s), window.shot(e, t)), [...VIEWS.reka, i / 24]);
  writeFileSync(join(out, `rolik-${String(i).padStart(3, "0")}.jpg`), Buffer.from(url.split(",")[1], "base64"));
}
await b.close(); server.close();
console.log("лент:", data.beams.length);
