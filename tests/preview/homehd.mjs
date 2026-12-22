// Картинка своей базы с настоящими моделями без Studio: локацию собирает Visuals.Homes под заглушкой Roblox
// (render.py home@Раса), рисует three.js. Свет, вода и рельеф приблизительные, в игре их даёт Roblox.
//   python3 tools/textures/make_foliage.py ЗЕЛЕНЬ
//   THREE=путь/node_modules/three GREEN=ЗЕЛЕНЬ MODELS=папка1:папка2 SKINS=папка node tests/preview/homehd.mjs Раса ПАПКА [вид]
// MODELS — где искать Имя.glb или Имя/model.glb, SKINS — папка с <Картинка>_color.png.
// Виды: x,y,z глаза и цели в рамке базы, список VIEWS; свой вид — "имя:x,y,z:x,y,z".
import { execFileSync } from "node:child_process";
import { createServer } from "node:http";
import { existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { createRequire } from "node:module";
import { dirname, join, normalize } from "node:path";
import { fileURLToPath } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
const [race, out, only] = process.argv.slice(2);
mkdirSync(out, { recursive: true });
const { chromium } = createRequire(import.meta.url)(process.env.PLAYWRIGHT || "playwright");
const three = process.env.THREE || "three";
const green = process.env.GREEN, skins = process.env.SKINS;
const dirs = (process.env.MODELS || "").split(":");
const text = execFileSync("python3", [join(here, "render.py"), `home@${race}`, out, "dump"], { encoding: "utf8", maxBuffer: 1 << 29 });
const nums = (s) => s.split(",").map(Number);
const lines = text.split("\n").map((l) => l.split("|"));
const sites = lines.filter((l) => l[0] === "-- site").map((l) => ({ n: l[1], p: nums(l[2]), r: nums(l[3]), b: nums(l[4]), exact: l[5] === "true", ghost: l[6] === "true" }));
const boards = lines.filter((l) => l[0] === "-- board").map((l) => ({ p: nums(l[1]), r: nums(l[2]), t: l[3].split(";") }));
for (const l of lines) if (l[0] === "-- goblin") sites.push({ n: "Goblin_Steward", p: nums(l[1]), r: nums(l[2]), b: [9.5, 9.5, 9.5], exact: false });
const parts = JSON.parse(readFileSync(join(out, "parts.json"), "utf8"));
const land = JSON.parse(readFileSync(join(out, "land.json"), "utf8"));
const file = (n) => {
  for (const d of [green, ...dirs]) for (const f of [join(d, n + ".glb"), join(d, n, "model.glb")]) if (existsSync(f)) return f;
  return null;
};
// варианты Имя_2, Имя_3 выбираются как в LobbyHD.dress
for (const s of sites) {
  let n = 0;
  while (file(n ? `${s.n}_${n + 1}` : s.n)) n++;
  const pick = n ? (Math.floor(Math.abs(s.p[0] * 7.31 + s.p[2] * 3.17)) % n) + 1 : 1;
  s.m = pick > 1 ? `${s.n}_${pick}` : s.n;
  s.ok = n > 0;
}
const lost = [...new Set(sites.filter((s) => !s.ok).map((s) => s.n))];
if (lost.length) console.log("нет моделей:", lost.join(", "));
const SKIN = [["Worker_", "Worker"], ["Goblin_Steward", "Steward"], ["Isle_", "Village"], ["Work_", "Village"], ["Kingdom_Citadel", "Citadel"], ["Home_", "Island"], ["Lobby_House", "Houses"], ["Lobby_Castle", "Castle"], ["Lobby_Gate", "Castle"], ["Lobby_Banner", "Castle"], ["Lobby_Crest", "Castle"], ["Lobby_Keep", "Castle"], ["Lobby_", "Plaza"], ["Green_", "Foliage"]];
const data = { boards, parts, land, sites: sites.filter((s) => s.ok).map((s) => ({ ...s, skin: (SKIN.find(([k]) => s.m.startsWith(k)) || [])[1] })) };

const page_ = `<!doctype html><body style="margin:0"><script type="importmap">{"imports":{"three":"/three/build/three.module.js","three/addons/":"/three/examples/jsm/"}}</script>
<script type="module">
import * as T from "three"; import { GLTFLoader } from "three/addons/loaders/GLTFLoader.js"; import { mergeGeometries } from "three/addons/utils/BufferGeometryUtils.js"; import { Sky } from "three/addons/objects/Sky.js";
const D = await (await fetch("/data")).json(), O = D.land.origin;
const R = new T.WebGLRenderer({ antialias: true, preserveDrawingBuffer: true }); R.setSize(1500, 844); document.body.append(R.domElement);
R.shadowMap.enabled = true; R.shadowMap.type = T.PCFSoftShadowMap; R.toneMapping = T.ACESFilmicToneMapping; R.toneMappingExposure = .95;
const S = new T.Scene(); S.fog = new T.Fog(0xf0d9b8, 260, 1300);
const sunDir = new T.Vector3(-.72, .5, -.38).normalize();
const sky = new Sky(); sky.scale.setScalar(4000); Object.assign(sky.material.uniforms.turbidity, { value: 4 }); sky.material.uniforms.rayleigh.value = 1.2; sky.material.uniforms.mieCoefficient.value = .004; sky.material.uniforms.sunPosition.value.copy(sunDir); S.add(sky);
S.add(new T.HemisphereLight(0xcfe0ff, 0x9a8a60, 1.5));
const sun = new T.DirectionalLight(0xffd6a0, 3.4); sun.position.set(O[0], O[1], O[2]).addScaledVector(sunDir, 500); sun.target.position.set(...O); sun.castShadow = true;
Object.assign(sun.shadow.camera, { left: -300, right: 300, top: 300, bottom: -300, far: 1100 }); sun.shadow.mapSize.set(4096, 4096); sun.shadow.normalBias = .6; S.add(sun, sun.target);
// рельеф
const L = D.land, n = L.n, pos = [], col = [], idx = [];
const COL = { Grass: [104, 138, 62], LeafyGrass: [88, 122, 54], Ground: [164, 132, 92], Sand: [226, 206, 156], Limestone: [196, 184, 158], Rock: [140, 136, 128], Snow: [240, 243, 248], Basalt: [62, 60, 68], Slate: [96, 100, 108], Mud: [92, 74, 56] };
for (let j = 0; j < n; j++) for (let i = 0; i < n; i++) { const [h, m] = L.cells[j * n + i]; pos.push(O[0] - L.reach + i * L.step, O[1] + h, O[2] - L.reach + j * L.step); const q = .93 + .12 * Math.random(); const c = new T.Color().setRGB(...(COL[m] || [130, 130, 120]).map((v) => Math.min(1, v / 255 * q)), T.SRGBColorSpace); col.push(c.r, c.g, c.b); }
for (let j = 0; j < n - 1; j++) for (let i = 0; i < n - 1; i++) { const a = j * n + i; idx.push(a, a + n, a + 1, a + 1, a + n, a + n + 1); }
const g = new T.BufferGeometry(); g.setAttribute("position", new T.Float32BufferAttribute(pos, 3)); g.setAttribute("color", new T.Float32BufferAttribute(col, 3)); g.setIndex(idx); g.computeVertexNormals();
const ground = new T.Mesh(g, new T.MeshStandardMaterial({ vertexColors: true, roughness: 1 })); ground.receiveShadow = true; S.add(ground);
if (L.water !== null) { const w = new T.Mesh(new T.PlaneGeometry(2400, 2400).rotateX(-Math.PI / 2), new T.MeshStandardMaterial({ color: 0x2f98a4, transparent: true, opacity: .8, roughness: .12, metalness: .1 })); w.position.set(O[0], O[1] + L.water, O[2]); w.receiveShadow = true; S.add(w); }
// детали
const uni = { Block: new T.BoxGeometry(1, 1, 1), Ball: new T.SphereGeometry(.5, 20, 12), Cylinder: new T.CylinderGeometry(.5, .5, 1, 40).rotateZ(Math.PI / 2) };
const wedge = new T.BufferGeometry(); wedge.setAttribute("position", new T.Float32BufferAttribute([-.5,-.5,-.5, .5,-.5,-.5, .5,-.5,.5, -.5,-.5,-.5, .5,-.5,.5, -.5,-.5,.5, -.5,-.5,.5, .5,-.5,.5, .5,.5,.5, -.5,-.5,.5, .5,.5,.5, -.5,.5,.5, -.5,-.5,-.5, -.5,.5,.5, .5,.5,.5, -.5,-.5,-.5, .5,.5,.5, .5,-.5,-.5, -.5,-.5,-.5, -.5,-.5,.5, -.5,.5,.5, .5,-.5,-.5, .5,.5,.5, .5,-.5,.5], 3)); wedge.computeVertexNormals();
const M4 = (r, p) => new T.Matrix4().set(r[0], r[1], r[2], p[0], r[3], r[4], r[5], p[1], r[6], r[7], r[8], p[2], 0, 0, 0, 1);
for (const p of D.parts) { const mat = new T.MeshStandardMaterial({ color: new T.Color().setRGB(...p.c, T.SRGBColorSpace), roughness: .9 }); if (p.m === "Neon") { mat.emissive = mat.color; mat.emissiveIntensity = 1.4; } const o = new T.Mesh(p.k === "WedgePart" ? wedge : uni[p.s] || uni.Block, mat); o.matrixAutoUpdate = false; o.matrix.copy(M4(p.r, p.p)).scale(new T.Vector3(...p.z)); o.castShadow = o.receiveShadow = true; S.add(o); }
// модели
const TL = new T.TextureLoader(), mats = {};
async function skin(k) { if (!mats[k]) mats[k] = (async () => { const t = await TL.loadAsync("/skin/" + k + "_color.png"); t.flipY = false; t.colorSpace = T.SRGBColorSpace; t.anisotropy = 8; const o = { map: t, roughness: .88 }; if (k === "Foliage") Object.assign(o, { alphaTest: .42, side: T.DoubleSide }); else { const nm = await TL.loadAsync("/skin/" + k + "_normal.png"); nm.flipY = false; o.normalMap = nm; } return new T.MeshStandardMaterial(o); })(); return mats[k]; }
const by = {}; for (const s of D.sites) (by[s.m + (s.ghost ? "#" : "")] ||= []).push(s);
let tris = 0;
for (const [key, list] of Object.entries(by)) {
  const name = list[0].m;
  const m = (await new GLTFLoader().loadAsync("/model/" + name)).scene; m.updateMatrixWorld(true); const meshes = []; m.traverse((o) => { if (o.isMesh) meshes.push(o); });
  const box = new T.Box3().setFromObject(m), size = box.getSize(new T.Vector3()), mid = box.getCenter(new T.Vector3());
  for (const o of meshes) {
    const geo = o.geometry.clone().applyMatrix4(o.matrixWorld).translate(-mid.x, -box.min.y, -mid.z), mat = list[0].ghost ? new T.MeshBasicMaterial({ color: 0xffffff, transparent: true, opacity: .2, depthWrite: false }) : list[0].skin ? await skin(list[0].skin) : o.material;
    const im = new T.InstancedMesh(geo, mat, list.length); im.castShadow = im.receiveShadow = true; im.frustumCulled = false; tris += (geo.index ? geo.index.count : geo.attributes.position.count) / 3 * list.length;
    list.forEach((s, i) => { const k = Math.min(...[0, 1, 2].map((a) => s.b[a] / size.getComponent(a))); const sc = s.exact ? new T.Vector3(s.b[0] / size.x, s.b[1] / size.y, s.b[2] / size.z) : new T.Vector3(k, k, k); im.setMatrixAt(i, M4(s.r, s.p).scale(sc)); });
    S.add(im);
    if (list[0].ghost) { const m = new T.Matrix4(); im.getMatrixAt(0, m); im.castShadow = false; const e = new T.LineSegments(new T.EdgesGeometry(geo, 35), new T.LineBasicMaterial({ color: 0xffffff })); e.matrixAutoUpdate = false; e.matrix.copy(m); S.add(e); }
  }
}
console.log("моделей " + D.sites.length + ", разных " + Object.keys(by).length + ", треугольников " + Math.round(tris));
for (const q of D.boards) {
  const c = document.createElement("canvas"); c.width = 680; c.height = 400; const x = c.getContext("2d"); x.textAlign = "center"; x.lineJoin = "round"; x.strokeStyle = "#321c0c"; x.lineWidth = 12;
  q.t.forEach((t, i) => { let s = [88, 100, 64][i]; do x.font = "900 " + (s -= 2) + "px sans-serif"; while (x.measureText(t).width > 630); x.fillStyle = ["#fff4de", "#ffd45c", "#b2ec96"][i]; const y = [115, 255, 365][i]; x.strokeText(t, 340, y); x.fillText(t, 340, y); });
  const m = new T.Mesh(new T.PlaneGeometry(6.8, 4).rotateY(Math.PI).translate(0, 0, -.2), new T.MeshBasicMaterial({ map: new T.CanvasTexture(c), transparent: true })); m.material.map.colorSpace = T.SRGBColorSpace; m.matrixAutoUpdate = false; m.matrix.copy(M4(q.r, q.p)); S.add(m);
}
const cam = new T.PerspectiveCamera(60, 1500 / 844, .5, 5000);
window.shot = (e, t) => { cam.position.set(O[0] + e[0], O[1] + e[1], O[2] + e[2]); cam.lookAt(O[0] + t[0], O[1] + t[1], O[2] + t[2]); R.render(S, cam); return R.domElement.toDataURL("image/jpeg", .9); };
R.shadowMap.autoUpdate = false; R.shadowMap.needsUpdate = true;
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
      if (base === "model") a.end(readFileSync(file(rest[0])));
      else if (base === "skin") a.end(readFileSync(join(rest[0].startsWith("Foliage") ? green : skins, rest[0])));
      else a.end(readFileSync(join(three, ...rest)));
    }
  } catch { a.statusCode = 404; a.end(); }
}).listen(0);
const b = await chromium.launch({ args: ["--use-gl=angle", "--use-angle=swiftshader", "--enable-unsafe-swiftshader"] });
const p = await b.newPage();
p.on("console", (m) => console.log(m.text())); p.on("pageerror", (e) => console.log(e.message));
await p.goto(`http://127.0.0.1:${server.address().port}/`);
await p.waitForFunction("window.ready", null, { timeout: 300000 });
const VIEWS = { vhod: [[0, 11, -112], [0, 14, 0]], sverhu: [[-190, 190, -330], [0, 0, 20]], selo: [[34, 13, -66], [-20, 8, 20]], buhta: [[-20, 26, -210], [-105, 2, -110]], ogorod: [[-80, 14, -62], [-125, 3, 10]], melnica: [[96, 18, -40], [166, 14, 10]], zamok: [[-30, 10, 40], [10, 40, 150]] };
const list = only && only.includes(":") ? only.split(";").map((v) => { const [n, e, t] = v.split(":"); return [n, [nums(e), nums(t)]]; }) : Object.entries(VIEWS).filter(([n]) => !only || only.split(",").includes(n));
for (const [name, [e, t]] of list) {
  const url = await p.evaluate(([e, t]) => window.shot(e, t), [e, t]);
  writeFileSync(join(out, `${name}.jpg`), Buffer.from(url.split(",")[1], "base64"));
}
await b.close(); server.close();
