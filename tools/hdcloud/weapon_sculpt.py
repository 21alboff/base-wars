"""Лепит оружие героев кодом, без Meshy и без кредитов: посох мага, кинжал Лиходея, длинный меч Повелителя мёртвых.

    python3 tools/hdcloud/weapon_sculpt.py --out ПАПКА [--sheet out.png]
    python3 tools/hdcloud/hdcloud.py upload tools/hdcloud/weapons.json --out ПАПКА     # в Roblox и HDAssets.lua

Ось оружия — +Y, кулак в нуле, размеры в стадах, как у простого оружия из Heroes.giveSword. Рукоять, гарда и посох —
вылепленные объёмы с текстурой (Sculpt из creep_sculpt.py). Клинок — гранёный меш без текстуры из двух частей
(светлая кромка и тёмная середина): цвет ему даёт игра, потому что он меняется с уровнем меча.
Габариты для расстановки пишутся в src/shared/WeaponShapes.lua, собирает оружие src/client/WeaponLook.client.lua.
"""
import argparse, io, multiprocessing, os

import numpy as np

from creep_sculpt import ROOT, Sculpt, bake, cone, ell, hexc, noise, rbox, rot, torus

GOLD, DGOLD, WOOD, DWOOD, LEATHER = "D9A53A", "A87424", "6E4528", "4A2C1C", "3A2430"
IRON, DIRON, BONE = "5B5F70", "3B3E4C", "E6DCC2"


def sculpt(tris):
    # ground задаёт размах теней: оружие мельче существ
    return Sculpt({"Body": (0, 0, 0)}, -0.55, 0.022, tris, top_light=0.12)


def polyline(m, pts, radii, col, k=0.04):
    for a, b, r1, r2 in zip(pts, pts[1:], radii, radii[1:]):
        m.add(cone(a, b, r1, r2), "Body", col, k)


def helix(m, y0, y1, r, turns, thick, col, phase=0.0, step=0.14, k=0.05):
    n = int((y1 - y0) / step)
    pts, rad = [], []
    for i in range(n + 1):
        t = i / n
        a = phase + t * turns * 2 * np.pi
        pts.append((np.cos(a) * r, y0 + (y1 - y0) * t, np.sin(a) * r))
        rad.append(thick)
    polyline(m, pts, rad, col, k)


def grain(P, col):
    """Волокна дерева вдоль древка."""
    n = noise(P, (16, 2.2, 16), 3)
    return col * (1 + 0.16 * n[:, None])


# ---------------------------------------------------------------- посох

def staff():
    m = sculpt(5200)
    # два ствола, свитые вокруг середины, и сучки
    m.add(cone((0, -1.6, 0), (0, 3.5, 0), 0.10, 0.12), "Body", DWOOD, 0.05)
    helix(m, 0.75, 3.55, 0.105, 2.2, 0.085, WOOD, 0.0)
    helix(m, 0.75, 3.55, 0.105, 2.2, 0.085, WOOD, np.pi)
    helix(m, -1.5, -0.6, 0.075, 0.8, 0.085, WOOD, 0.4)
    helix(m, -1.5, -0.6, 0.075, 0.8, 0.085, WOOD, 0.4 + np.pi)
    m.add(cone((0.1, 2.5, 0.05), (0.33, 2.86, 0.12), 0.075, 0.03), "Body", WOOD, 0.08)
    m.add(cone((-0.1, 1.55, -0.05), (-0.29, 1.84, -0.12), 0.07, 0.028), "Body", WOOD, 0.08)
    # обмотка в кулаке
    m.add(cone((0, -0.52, 0), (0, 0.6, 0), 0.15, 0.15), "Body", LEATHER, 0.02)
    for y in np.linspace(-0.42, 0.5, 6):
        m.add(torus((0, y, 0), 0.15, 0.15, 0.042, 1.2, rot(0, 0, 14)), "Body", "6A4656", 0.02, 0.015)
    # золотые кольца
    for y, r in ((-0.58, 0.17), (0.68, 0.18), (3.5, 0.2)):
        m.add(torus((0, y, 0), r, r, 0.06, 1.3), "Body", GOLD, 0.01, 0.012)
    # наконечник
    m.add(cone((0, -1.45, 0), (0, -1.62, 0), 0.17, 0.15), "Body", GOLD, 0.02, 0.012)
    m.add(cone((0, -1.62, 0), (0, -2.05, 0), 0.13, 0.02), "Body", DGOLD, 0.03, 0.012)
    # чаша под шаром
    m.add(ell((0, 3.78, 0), (0.27, 0.2, 0.27)), "Body", GOLD, 0.05, 0.015)
    m.add(torus((0, 3.88, 0), 0.27, 0.27, 0.045), "Body", DGOLD, 0.01, 0.012)
    # четыре лапы, которые обнимают шар: широкие внизу, острые вверху
    for i in range(4):
        a = np.radians(45 + 90 * i)
        d = np.array([np.cos(a), 0, np.sin(a)])
        prof = [(0.2, 3.72), (0.5, 3.95), (0.67, 4.3), (0.66, 4.66), (0.5, 4.98), (0.3, 5.2)]
        if i % 2:  # две передние лапы выше: силуэт короны
            prof = [(r * (1.06 if j > 1 else 1), y + max(0, j - 2) * 0.09) for j, (r, y) in enumerate(prof)]
        pts = [tuple(d * r + np.array([0, y, 0])) for r, y in prof]
        polyline(m, pts, [0.1, 0.105, 0.09, 0.075, 0.055, 0.015], GOLD, 0.05)
        m.add(cone(tuple(d * 0.66 + [0, 4.28, 0]), tuple(d * 0.92 + [0, 4.52, 0]), 0.06, 0.012), "Body", DGOLD, 0.05)
    # камни на чаше
    for i in range(4):
        a = np.radians(90 * i)
        m.add(ell((np.cos(a) * 0.25, 3.72, np.sin(a) * 0.25), (0.075, 0.1, 0.075)), "Body", "6FA0FF", 0.0, 0.006)

    wood = [i for i, p in enumerate(m.prims) if np.allclose(p[2], hexc(WOOD)) or np.allclose(p[2], hexc(DWOOD))]

    def paint(P, N, col, near):
        w = np.isin(near, wood)
        col = col.copy()
        col[w] = grain(P[w], col[w])
        return col
    m.paint = paint
    return m


# ---------------------------------------------------------------- длинный меч

def skull(m, c, s, col=BONE):
    x, y, z = c
    m.add(ell((x, y + 0.06 * s, z), (0.2 * s, 0.2 * s, 0.2 * s)), "Body", col, 0.04, 0.01)
    m.add(rbox((x, y - 0.13 * s, z), (0.115 * s, 0.1 * s, 0.13 * s), 0.04 * s), "Body", col, 0.06 * s, 0.01)
    for side in (-1, 1):
        for f in (-1, 1):  # глазницы с обеих сторон клинка
            m.add(ell((x + 0.082 * s * side, y + 0.035 * s, z + 0.17 * s * f), (0.058 * s, 0.062 * s, 0.05 * s)), "Body", "1E1426", 0, 0.004)


def longsword_guard():
    m = sculpt(3400)
    # крестовина: рога, загнутые к клинку
    for s in (-1, 1):
        pts = [(0, 0.66, 0), (0.42 * s, 0.62, 0), (0.78 * s, 0.7, 0), (1.02 * s, 0.93, 0), (1.08 * s, 1.24, 0)]
        polyline(m, pts, [0.15, 0.125, 0.105, 0.075, 0.015], IRON, 0.06)
        for x, y in ((0.42, 0.62), (0.76, 0.69)):
            m.add(torus((x * s, y, 0), 0.115, 0.115, 0.04, 1.0, rot(0, 0, 90 + (14 if x > 0.5 else 0) * s)), "Body", GOLD, 0.01, 0.01)
    skull(m, (0, 0.72, 0), 1.45)
    # навершие: коготь держит камень
    m.add(torus((0, -0.86, 0), 0.12, 0.12, 0.05), "Body", GOLD, 0.01, 0.01)
    m.add(ell((0, -1.08, 0), (0.17, 0.19, 0.17)), "Body", "B46CD8", 0, 0.008)
    for i in range(4):
        a = np.radians(45 + 90 * i)
        d = np.array([np.cos(a), 0, np.sin(a)])
        polyline(m, [tuple(d * r + [0, y, 0]) for r, y in ((0.1, -0.88), (0.19, -1.02), (0.16, -1.2), (0.05, -1.33))], [0.05, 0.045, 0.035, 0.015], IRON, 0.02)
    return m


def grip(y0, y1, r, col, wrap, turns):
    m = sculpt(1100)
    mid = (y0 + y1) / 2
    m.add(cone((0, y0, 0), (0, mid, 0), r * 0.88, r), "Body", col, 0.03)
    m.add(cone((0, mid, 0), (0, y1, 0), r, r * 0.9), "Body", col, 0.03)
    for y in np.linspace(y0 + 0.08, y1 - 0.08, turns):  # витки обмотки, чуть наискось
        m.add(torus((0, y, 0), r * 0.98, r * 0.98, 0.042, 1.2, rot(0, 0, 14)), "Body", wrap, 0.02, 0.015)
    return m


# ---------------------------------------------------------------- кинжал

def dagger_guard():
    m = sculpt(2400)
    # полумесяц: одно плечо к клинку, другое закрывает пальцы
    polyline(m, [(0, 0.56, 0), (0.26, 0.6, 0), (0.44, 0.76, 0), (0.5, 0.98, 0)], [0.12, 0.1, 0.075, 0.015], DIRON, 0.05)
    polyline(m, [(0, 0.56, 0), (-0.26, 0.5, 0), (-0.42, 0.3, 0), (-0.44, 0.06, 0)], [0.12, 0.1, 0.07, 0.015], DIRON, 0.05)
    m.add(rbox((0, 0.57, 0), (0.17, 0.12, 0.14), 0.05), "Body", GOLD, 0.03, 0.012)
    for f in (-1, 1):
        m.add(ell((0, 0.57, 0.14 * f), (0.075, 0.075, 0.04)), "Body", "6FE08A", 0, 0.006)
    # кольцо на конце рукояти
    m.add(ell((0, -0.56, 0), (0.12, 0.07, 0.12)), "Body", GOLD, 0.02, 0.012)
    m.add(torus((0, -0.8, 0), 0.17, 0.17, 0.05, 1.0, rot(90, 0, 0)), "Body", DIRON, 0.03, 0.012)
    return m


# ---------------------------------------------------------------- клинки: гранёный меш без текстуры

def blade(ys, half, shift, thick, tip):
    """Ромбическое сечение (4 точки) вдоль Y. half(t) — полуширина слева и справа, shift(t) — изгиб, tip — остриё (x, y)."""
    rings = []
    for y in ys:
        l, r = half(y)
        x, t = shift(y), thick(y)
        mid = x + (r - l) / 2 * 0.3
        rings.append([(x - l, y, 0), (mid, y, t), (x + r, y, 0), (mid, y, -t)])
    tri = []
    quad = lambda a, b, c, d: tri.extend([(a, b, c), (a, c, d)])
    for p, q in zip(rings, rings[1:]):
        for i in range(4):
            j = (i + 1) % 4
            quad(p[i], p[j], q[j], q[i])
    top = (tip[0], tip[1], 0)
    for i in range(4):
        tri.append((rings[-1][i], rings[-1][(i + 1) % 4], top))
    quad(*rings[0][::-1])
    T = np.array(tri, np.float32)
    n = np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0])
    keep = np.linalg.norm(n, axis=1) > 1e-7
    T, n = T[keep], n[keep]
    vol = np.einsum("ij,ij->", T[:, 0], np.cross(T[:, 1], T[:, 2]))
    if vol < 0:
        T, n = T[:, ::-1], -n
    n /= np.linalg.norm(n, axis=1, keepdims=True)
    return T.reshape(-1, 3), np.arange(len(T) * 3).reshape(-1, 3), np.repeat(n, 3, 0)


def longsword_blade(part):
    ys = [0.78, 1.0, 1.12, 1.3, 1.46, 1.6, 2.4, 3.4, 4.3, 4.75]
    # у гарды клинок уже, потом два шипа, дальше плавно сужается
    w = [0.17, 0.17, 0.2, 0.42, 0.25, 0.25, 0.245, 0.225, 0.2, 0.175]
    if part == "Edge":
        return blade(ys, lambda y: (np.interp(y, ys, w),) * 2, lambda y: 0, lambda y: 0.055, (0, 5.35))
    zs = [0.78, 1.5, 3.2, 4.2]
    return blade(zs, lambda y: (np.interp(y, zs, [0.1, 0.115, 0.1, 0.08]),) * 2, lambda y: 0, lambda y: 0.085, (0, 4.75))


def dagger_blade(part):
    bend = lambda y: 0.17 * ((y - 0.66) / 2) ** 2  # изгиб к острой стороне
    ys = [0.66, 0.85, 1.05, 1.12, 1.3, 1.36, 1.54, 1.6, 1.9, 2.2, 2.5]
    back = [0.13, 0.15, 0.25, 0.15, 0.24, 0.15, 0.22, 0.15, 0.14, 0.12, 0.08]  # зубцы на обухе
    front = [0.16, 0.24, 0.27, 0.275, 0.28, 0.28, 0.275, 0.27, 0.25, 0.2, 0.13]
    if part == "Edge":
        return blade(ys, lambda y: (np.interp(y, ys, back), np.interp(y, ys, front)), bend, lambda y: 0.05, (0.3, 2.95))
    zs = [0.66, 1.2, 1.8, 2.3]
    return blade(zs, lambda y: (np.interp(y, zs, [0.09, 0.1, 0.09, 0.05]),) * 2, bend, lambda y: 0.078, (0.2, 2.6))


SCULPTED = {
    "Weapon_Staff": staff,
    "Weapon_Longsword_Guard": longsword_guard,
    "Weapon_Longsword_Grip": lambda: grip(-0.86, 0.62, 0.15, "4A2E50", "2A1A30", 7),
    "Weapon_Dagger_Guard": dagger_guard,
    "Weapon_Dagger_Grip": lambda: grip(-0.55, 0.5, 0.145, "35503A", "20301F", 6),
}
BLADES = {
    "Weapon_Longsword_Edge": lambda: longsword_blade("Edge"),
    "Weapon_Longsword_Core": lambda: longsword_blade("Core"),
    "Weapon_Dagger_Edge": lambda: dagger_blade("Edge"),
    "Weapon_Dagger_Core": lambda: dagger_blade("Core"),
}


def write_glb(path, V, F, N, UV=None, img=None):
    from PIL import Image
    from pygltflib import (GLTF2, Accessor, Asset, Buffer, BufferView, Image as GImage, Material, Mesh, Node, PbrMetallicRoughness,
                           Primitive, Attributes, Sampler, Scene, Texture, TextureInfo)
    flip = np.array([-1, 1, -1], np.float32)  # как у существ: перед игры -Z → перед glTF +Z
    g, blob = GLTF2(asset=Asset(version="2.0", generator="weapon_sculpt.py")), bytearray()

    def view(data, target=None):
        while len(blob) % 4:
            blob.append(0)
        g.bufferViews.append(BufferView(buffer=0, byteOffset=len(blob), byteLength=len(data), target=target))
        blob.extend(data)
        return len(g.bufferViews) - 1

    def acc(arr, ctype, typ, target, mm=False):
        a = Accessor(bufferView=view(arr.tobytes(), target), componentType=ctype, count=len(arr), type=typ)
        if mm:
            a.min, a.max = arr.min(0).tolist(), arr.max(0).tolist()
        g.accessors.append(a)
        return len(g.accessors) - 1

    if UV is None:
        UV = np.zeros((len(V), 2), np.float32)
    at = Attributes(POSITION=acc((V * flip).astype(np.float32), 5126, "VEC3", 34962, True),
                    NORMAL=acc((N * flip).astype(np.float32), 5126, "VEC3", 34962), TEXCOORD_0=acc(UV.astype(np.float32), 5126, "VEC2", 34962))
    ind = acc(F.astype(np.uint32).reshape(-1), 5125, "SCALAR", 34963)
    pbr = PbrMetallicRoughness(metallicFactor=0, roughnessFactor=0.6)
    if img is not None:
        png = io.BytesIO()
        Image.fromarray(img).save(png, "PNG")
        g.images = [GImage(bufferView=view(png.getvalue()), mimeType="image/png")]
        g.samplers, g.textures = [Sampler(magFilter=9729, minFilter=9987)], [Texture(source=0, sampler=0)]
        pbr.baseColorTexture = TextureInfo(index=0)
    g.materials = [Material(name="Weapon", pbrMetallicRoughness=pbr)]
    g.meshes = [Mesh(name="Weapon", primitives=[Primitive(attributes=at, indices=ind, material=0)])]
    g.nodes = [Node(name="Weapon", mesh=0)]
    g.scenes, g.scene = [Scene(nodes=[0])], 0
    g.buffers = [Buffer(byteLength=len(blob))]
    g.set_binary_blob(bytes(blob))
    g.save_binary(path)


def write_shapes(shapes):
    path = os.path.join(ROOT, "src", "shared", "WeaponShapes.lua")
    with open(path, "w", encoding="utf8") as f:
        f.write('-- ModuleScript "WeaponShapes" -> ReplicatedStorage.Shared\n'
                "-- Габарит частей оружия героев и его центр относительно кулака (ось оружия +Y), в стадах.\n"
                "-- По ним WeaponLook.client.lua собирает оружие. Файл пишет tools/hdcloud/weapon_sculpt.py.\n"
                "return {\n")
        for n in sorted(shapes):
            size, mid = shapes[n]
            f.write('\t["%s"] = { size = { %.3f, %.3f, %.3f }, center = { %.3f, %.3f, %.3f } },\n' % (n, *size, *mid))
        f.write("}\n")


def sheet(meshes, out):
    """Лист для просмотра: три оружия спереди, сбоку и навершие крупно, с шаром и цветом клинка, как в игре."""
    from PIL import Image
    kits = [("Staff", ["Weapon_Staff"], None), ("Longsword", ["Weapon_Longsword_" + p for p in ("Guard", "Grip", "Edge", "Core")], (205, 210, 218)),
            ("Dagger", ["Weapon_Dagger_" + p for p in ("Guard", "Grip", "Edge", "Core")], (205, 210, 218))]
    W, H = 420, 900
    page = Image.new("RGB", (W * 6, H), (96, 112, 128))
    for k, (kit, names, steel) in enumerate(kits):
        tris = []
        for n in names:
            V, F, N, UV, img = meshes[n]
            if img is not None:
                px = (UV * (np.array(img.shape[1::-1]) - 1)).astype(int)
                col = img[px[:, 1], px[:, 0]] / 255.0
            else:
                c = np.array(steel) / 255.0
                col = np.tile(c + (1 - c) * 0.45 if n.endswith("Edge") else c * 0.62, (len(V), 1))
            tris.append((V[F], N[F], col[F]))
        if kit == "Staff":
            u, w = np.meshgrid(np.linspace(0, 2 * np.pi, 25), np.linspace(0, np.pi, 13))
            S = np.stack([np.sin(w) * np.cos(u), np.cos(w), np.sin(w) * np.sin(u)], -1)
            q = np.stack([S[:-1, :-1], S[:-1, 1:], S[1:, 1:], S[1:, :-1]], 2).reshape(-1, 4, 3)
            T = np.concatenate([q[:, [0, 1, 2]], q[:, [0, 2, 3]]])
            tris.append((T * 0.42 + [0, 4.4, 0], T, np.tile(np.array([150, 170, 255]) / 255 * 1.3, (len(T), 3, 1))))
        T, N, C = (np.concatenate([t[i] for t in tris]) for i in range(3))
        for v, (yaw, zoom) in enumerate(((20, False), (55, True))):
            a = np.radians(yaw)
            R = np.array([[np.cos(a), 0, np.sin(a)], [0, 1, 0], [-np.sin(a), 0, np.cos(a)]])
            X, M = T @ R.T, N @ R.T
            lo, hi = T[..., 1].min(), T[..., 1].max()
            if zoom:
                lo, hi = (3.2, 5.6) if kit == "Staff" else (-1.4, 1.6)
            s = H * 0.94 / (hi - lo)
            x, y = W / 2 + X[..., 0] * s, H * 0.97 - (X[..., 1] - lo) * s
            L = np.array([-0.4, 0.55, 0.73])
            img, zb = np.full((H, W, 3), (96, 112, 128), np.float32) / 255, np.full((H, W), -1e9)
            for i in range(len(X)):
                x0, x1 = max(int(x[i].min()), 0), min(int(x[i].max()) + 1, W - 1)
                y0, y1 = max(int(y[i].min()), 0), min(int(y[i].max()) + 1, H - 1)
                det = (x[i, 1] - x[i, 0]) * (y[i, 2] - y[i, 0]) - (x[i, 2] - x[i, 0]) * (y[i, 1] - y[i, 0])
                if x1 < x0 or y1 < y0 or abs(det) < 1e-9:
                    continue
                XX, YY = np.meshgrid(np.arange(x0, x1 + 1), np.arange(y0, y1 + 1))
                w1 = ((XX - x[i, 0]) * (y[i, 2] - y[i, 0]) - (x[i, 2] - x[i, 0]) * (YY - y[i, 0])) / det
                w2 = ((x[i, 1] - x[i, 0]) * (YY - y[i, 0]) - (XX - x[i, 0]) * (y[i, 1] - y[i, 0])) / det
                B = np.stack([1 - w1 - w2, w1, w2], -1)
                z = B @ X[i, :, 2]
                ok = (B.min(-1) >= -1e-3) & (z > zb[y0:y1 + 1, x0:x1 + 1])
                if ok.any():
                    n = B[ok] @ M[i]
                    n /= np.linalg.norm(n, axis=1, keepdims=True) + 1e-9
                    d = np.clip(n @ L, 0, 1)[:, None]
                    img[y0:y1 + 1, x0:x1 + 1][ok] = (B[ok] @ C[i]) * (0.6 + 0.5 * d) + 0.35 * d ** 24
                    zb[y0:y1 + 1, x0:x1 + 1][ok] = z[ok]
            page.paste(Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8)), ((k * 2 + v) * W, 0))
    page.save(out)


def bake_one(name):
    m = SCULPTED[name]()
    V, F = m.mesh()
    V, F, UV, _, img = bake(m, V, F, 1024 if name == "Weapon_Staff" else 512)
    return V, F, m.grad(V), UV, img


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True)
    ap.add_argument("--sheet")
    a = ap.parse_args()
    meshes, shapes = {}, {}
    with multiprocessing.Pool() as pool:
        meshes.update(zip(SCULPTED, pool.map(bake_one, SCULPTED, 1)))
    for name, make in BLADES.items():
        meshes[name] = (*make(), None, None)
    for name, (V, F, N, UV, img) in meshes.items():
        d = os.path.join(a.out, name)
        os.makedirs(d, exist_ok=True)
        write_glb(os.path.join(d, "model.glb"), V, F, N, UV, img)
        lo, hi = V.min(0), V.max(0)
        shapes[name] = (hi - lo, (hi + lo) / 2)
        print("%-24s %5d треуг., %.2f × %.2f × %.2f, y от %.2f до %.2f" % (name, len(F), *(hi - lo), lo[1], hi[1]), flush=True)
    write_shapes(shapes)
    if a.sheet:
        sheet(meshes, a.sheet)


if __name__ == "__main__":
    main()
