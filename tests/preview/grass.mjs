// Картинка луговой травы без Studio: настоящий клиентский скрипт Grass под заглушкой Roblox, рисует three.js.
//   python3 tools/textures/make_meadow.py ПАПКА
//   THREE=путь/node_modules/three PLAYWRIGHT=путь/node_modules/playwright node tests/preview/grass.mjs ПАПКА
// Герой пробежал вдоль X: по следу трава примята. Цвета и свет приблизительные, в игре их даёт Roblox.
import { execFileSync } from "node:child_process";
import { createServer } from "node:http";
import { readFileSync } from "node:fs";
import { createRequire } from "node:module";
import { dirname, join, normalize } from "node:path";
import { fileURLToPath } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
const out = process.argv[2];
const { chromium } = createRequire(import.meta.url)(process.env.PLAYWRIGHT || "playwright");
const three = process.env.THREE || "three";
const text = execFileSync("python3", [join(here, "render.py"), "grass@dump"], { encoding: "utf8", maxBuffer: 1 << 28 });
const rows = (tag) => text.split("\n").filter((l) => l.startsWith(`-- ${tag}|`)).map((l) => l.split("|").slice(1));
const data = {
  tufts: rows("tuft").map(([k, s, c]) => ({ k, s: s.split(",").map(Number), c: c.split(",").map(Number) })),
  ground: rows("ground").map(([x, r]) => [Number(x), r.split(",").map((q) => q.split(":"))]),
  hero: rows("hero")[0].map(Number),
};

const page_ = `<!doctype html><body style="margin:0"><script type="importmap">{"imports":{"three":"/three/build/three.module.js","three/addons/":"/three/examples/jsm/"}}</script>
<script type="module">
import * as T from "three"; import { GLTFLoader } from "three/addons/loaders/GLTFLoader.js";
const D = await (await fetch("/data")).json();
const R = new T.WebGLRenderer({ antialias: true, preserveDrawingBuffer: true }); R.setSize(1400, 790); document.body.append(R.domElement);
R.shadowMap.enabled = true; R.shadowMap.type = T.PCFSoftShadowMap;
const S = new T.Scene(); S.background = new T.Color(0xd9b9a0); S.fog = new T.Fog(0xd9b9a0, 120, 600);
S.add(new T.HemisphereLight(0xe8e4f0, 0x6b7048, 2.1));
const sun = new T.DirectionalLight(0xffd9a8, 2.6); const [hx, hz, hy] = D.hero;
sun.position.set(hx - 60, hy + 45, hz + 30); sun.target.position.set(hx, hy, hz); sun.castShadow = true;
Object.assign(sun.shadow.camera, { left: -40, right: 40, top: 40, bottom: -40, far: 200 }); sun.shadow.mapSize.set(2048, 2048); S.add(sun, sun.target);
const COL = { Grass: [86, 118, 54], LeafyGrass: [74, 104, 50], Ground: [112, 92, 68], Mud: [84, 68, 52], Rock: [120, 118, 112], Cobblestone: [140, 134, 122], Sand: [190, 176, 134], Water: [58, 104, 112] };
const nx = D.ground.length, nz = D.ground[0][1].length, pos = [], col = [], idx = [];
D.ground.forEach(([x, r]) => r.forEach(([h, m], j) => { pos.push(x, +h, hz - 260 + j * 4); const c = new T.Color().setRGB(...(COL[m] || [120, 120, 110]).map((v) => v / 255 * (.93 + .14 * Math.random())), T.SRGBColorSpace); col.push(c.r, c.g, c.b); }));
for (let i = 0; i < nx - 1; i++) for (let j = 0; j < nz - 1; j++) { const a = i * nz + j; idx.push(a, a + 1, a + nz, a + 1, a + nz + 1, a + nz); }
const g = new T.BufferGeometry(); g.setAttribute("position", new T.Float32BufferAttribute(pos, 3)); g.setAttribute("color", new T.Float32BufferAttribute(col, 3)); g.setIndex(idx); g.computeVertexNormals();
const land = new T.Mesh(g, new T.MeshStandardMaterial({ vertexColors: true, roughness: 1 })); land.receiveShadow = true; S.add(land);
const tex = await new T.TextureLoader().loadAsync("/out/Meadow_color.png"); tex.flipY = false; tex.colorSpace = T.SRGBColorSpace; tex.anisotropy = 8;
const mat = new T.MeshStandardMaterial({ map: tex, alphaTest: .45, roughness: 1 });
for (const k of ["Meadow_Grass", "Meadow_Flowers", "Meadow_Tall"]) {
  const list = D.tufts.filter((t) => t.k === k); if (!list.length) continue;
  const m = (await new GLTFLoader().loadAsync("/out/" + k + "/model.glb")).scene; let geo; m.traverse((o) => { if (o.isMesh) geo = o.geometry; });
  geo.rotateY(Math.PI); geo.center(); geo.computeBoundingBox(); const s = geo.boundingBox.getSize(new T.Vector3()); geo.scale(1 / s.x, 1 / s.y, 1 / s.z);
  const im = new T.InstancedMesh(geo, mat, list.length); im.receiveShadow = true;
  list.forEach(({ s: q, c }, i) => im.setMatrixAt(i, new T.Matrix4().set(c[3], c[4], c[5], c[0], c[6], c[7], c[8], c[1], c[9], c[10], c[11], c[2], 0, 0, 0, 1).multiply(new T.Matrix4().makeScale(...q))));
  S.add(im);
}
const box = (w, h, d, x, y, z, c) => { const b = new T.Mesh(new T.BoxGeometry(w, h, d), new T.MeshStandardMaterial({ color: c })); b.position.set(hx + x, hy + y, hz + z); b.castShadow = true; S.add(b); };
box(1, 2, .95, 0, 1, .5, 0x3b2d26); box(1, 2, .95, 0, 1, -.5, 0x3b2d26); box(1, 2, 2, 0, 3, 0, 0x2c56b2); box(1, 2, .95, 0, 3, 1.5, 0xe0b48c); box(1, 2, .95, 0, 3, -1.5, 0xe0b48c); box(1.2, 1.2, 1.2, 0, 4.6, 0, 0xe0b48c);
const cam = new T.PerspectiveCamera(60, 1400 / 790, .1, 500);
window.shot = (e, t) => { cam.position.set(hx + e[0], hy + e[1], hz + e[2]); cam.lookAt(hx + t[0], hy + t[1], hz + t[2]); R.render(S, cam); return R.domElement.toDataURL("image/jpeg", .9); };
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
const { writeFileSync } = await import("node:fs");
const b = await chromium.launch({ executablePath: process.env.CHROME, args: ["--use-gl=angle", "--use-angle=swiftshader", "--enable-unsafe-swiftshader"] });
const p = await b.newPage();
p.on("console", (m) => console.log(m.text())); p.on("pageerror", (e) => console.log(e.message));
await p.goto(`http://127.0.0.1:${server.address().port}/`);
await p.waitForFunction("window.ready", null, { timeout: 60000 });
const VIEWS = { dal: [[14, 12, 10], [-60, -4, -20]], sverhu: [[40, 60, 40], [-60, -10, -30]], geroi: [[14, 8, 8], [-6, 1, 0]], sled: [[3, 13, 0.1], [-9, 0, 0]], lug: [[11, 7, -9], [-14, -1, 7]] };
for (const [name, [e, t]] of Object.entries(VIEWS)) {
  const url = await p.evaluate(([e, t]) => window.shot(e, t), [e, t]);
  writeFileSync(join(out, `trava-${name}.jpg`), Buffer.from(url.split(",")[1], "base64"));
}
await b.close(); server.close();
console.log("пучков:", data.tufts.length);
