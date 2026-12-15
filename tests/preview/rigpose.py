"""Рисует позы скелета HD-бойца на его модели со скелетом, без Studio.

Запуск:  python3 tests/preview/rigpose.py <rigged.glb> <модель> <сценарий> <картинка.png>
Сценарии (walk, attack, idle, death, cheer) задаёт tests/preview/skeleton.luau. Нужны luau, numpy, Pillow, pygltflib.
Позы считаются тем же модулем UnitSkeleton, что и в игре; кости поворачиваются так же, как в BattleFX:
поворот в осях юнита переводится в оси кости (сопряжение с её поворотом в покое).
"""
import io, math, os, subprocess, sys
import numpy as np
from PIL import Image, ImageDraw
from pygltflib import GLTF2

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
LUAU = os.environ.get("LUAU", "luau")


def q2m(q):
    x, y, z, w = q
    return np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                     [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                     [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])


def local(n):
    if n.matrix:
        return np.array(n.matrix).reshape(4, 4).T
    M = np.eye(4)
    R = q2m(n.rotation) if n.rotation else np.eye(3)
    M[:3, :3] = R @ (np.diag(n.scale) if n.scale else np.eye(3))
    if n.translation:
        M[:3, 3] = n.translation
    return M


def acc(g, i):
    a = g.accessors[i]
    bv = g.bufferViews[a.bufferView]
    comp = {5126: np.float32, 5123: np.uint16, 5121: np.uint8, 5125: np.uint32}[a.componentType]
    n = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}[a.type]
    off = (bv.byteOffset or 0) + (a.byteOffset or 0)
    arr = np.frombuffer(g.binary_blob(), comp, a.count * n, off).reshape(a.count, n)
    return arr.astype(np.float64) if comp == np.float32 else arr.astype(np.int64)


def euler(x, y, z):
    # CFrame.Angles(x, y, z) = Rx * Ry * Rz
    cx, sx, cy, sy, cz, sz = math.cos(x), math.sin(x), math.cos(y), math.sin(y), math.cos(z), math.sin(z)
    Rx = np.array([[1, 0, 0], [0, cx, -sx], [0, sx, cx]])
    Ry = np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]])
    Rz = np.array([[cz, -sz, 0], [sz, cz, 0], [0, 0, 1]])
    return Rx @ Ry @ Rz


class Rig:
    def __init__(self, path):
        g = self.g = GLTF2().load(path)
        self.parent = {c: i for i, n in enumerate(g.nodes) for c in (n.children or [])}
        prim = g.meshes[0].primitives[0]
        A = prim.attributes
        self.P, self.J, self.W = acc(g, A.POSITION), acc(g, A.JOINTS_0), acc(g, A.WEIGHTS_0)
        self.UV, self.I = acc(g, A.TEXCOORD_0), acc(g, prim.indices).reshape(-1, 3)
        self.skin = g.skins[0]
        self.IBM = acc(g, self.skin.inverseBindMatrices).reshape(-1, 4, 4).transpose(0, 2, 1)
        self.L0 = [local(n) for n in g.nodes]
        self.rest = [self.glob(i, self.L0) for i in range(len(g.nodes))]
        img = g.images[g.textures[g.materials[prim.material].pbrMetallicRoughness.baseColorTexture.index].source]
        bv = g.bufferViews[img.bufferView]
        self.tex = np.array(Image.open(io.BytesIO(g.binary_blob()[bv.byteOffset:bv.byteOffset + bv.byteLength])).convert("RGB"))

    def glob(self, i, L):
        M = L[i]
        while i in self.parent:
            i = self.parent[i]
            M = L[i] @ M
        return M

    def pose(self, rots):
        # модель смотрит в +Z, юнит в игре — в -Z: поворот юнита переводим разворотом на 180°
        F = np.diag([-1.0, 1.0, -1.0])
        L = [x.copy() for x in self.L0]
        for i, n in enumerate(self.g.nodes):
            if n.name in rots:
                Rg = self.rest[i][:3, :3]
                Rg = Rg / np.linalg.norm(Rg, axis=0)
                D = np.eye(4)
                D[:3, :3] = np.linalg.inv(Rg) @ (F @ rots[n.name] @ F) @ Rg
                L[i] = self.L0[i] @ D
        G = [self.glob(i, L) for i in range(len(self.g.nodes))]
        mats = np.array([G[j] @ self.IBM[k] for k, j in enumerate(self.skin.joints)])
        P = np.c_[self.P, np.ones(len(self.P))]
        out = np.zeros((len(P), 4))
        for k in range(4):
            out += self.W[:, k:k + 1] * np.einsum("nij,nj->ni", mats[self.J[:, k]], P)
        return out[:, :3]

    def render(self, V, yaw, size, box):
        c, s = math.cos(yaw), math.sin(yaw)
        X = V @ np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]]).T
        img = Image.new("RGB", (size, size), (110, 112, 118))
        d = ImageDraw.Draw(img)
        sc = size * 0.8 / box
        T = X[self.I]
        n = np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0])
        n /= np.linalg.norm(n, axis=1)[:, None] + 1e-9
        light = np.clip(n @ np.array([0.3, 0.6, 0.75]), 0, 1) * 0.6 + 0.45
        uv = self.UV[self.I].mean(1)
        h, w, _ = self.tex.shape
        col = self.tex[np.clip((uv[:, 1] * h).astype(int), 0, h - 1), np.clip((uv[:, 0] * w).astype(int), 0, w - 1)]
        for f in np.argsort(T[:, :, 2].mean(1)):
            pts = [(size / 2 + p[0] * sc, size * 0.9 - p[1] * sc) for p in T[f]]
            d.polygon(pts, fill=tuple(int(min(255, v * light[f])) for v in col[f]))
        return img


def main():
    glb, kind, scene, out = sys.argv[1:5]
    rig = Rig(glb)
    res = subprocess.run([LUAU, os.path.join(ROOT, "tests/preview/skeleton.luau"), "-a", kind, scene],
                         capture_output=True, text=True, check=True)
    frames = []
    for line in res.stdout.strip().splitlines():
        rots = {}
        for part in filter(None, line.split(";")):
            b, x, y, z = part.split()
            rots[b] = euler(float(x), float(y), float(z))
        frames.append(rots)
    box = rig.P.max(0)[1] * 1.25
    S = int(os.environ.get("SIZE", "220"))
    # вид три четверти спереди-справа и сбоку
    yaws = [math.radians(-35), math.radians(-90)]
    sheet = Image.new("RGB", (S * len(frames), S * len(yaws)))
    for i, rots in enumerate(frames):
        V = rig.pose(rots)
        for j, yw in enumerate(yaws):
            sheet.paste(rig.render(V, yw, S, box), (S * i, S * j))
    sheet.save(out)


if __name__ == "__main__":
    main()
