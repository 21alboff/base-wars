"""Готовит лагерного голема (лесной страж) из модели Tripo: прорезает рот, ставит скелет и веса. Раскраска остаётся своя.

    python3 tools/hdcloud/golem_rig.py ИСХОДНИК.glb --out ПАПКА
    python3 tools/hdcloud/hdcloud.py upload tools/hdcloud/creeps.json --out ПАПКА --only Creep_ForestGolem

Нужны numpy, trimesh, pygltflib, Pillow. Босс Арены остаётся с прежней моделью Creep_Golem, её лепит creep_sculpt.py.

Исходник: перед +Z, верх +Y, левый бок +X, один сплошной кусок. Камни почти жёсткие: веса смешиваются только в тёмных стыках.
Кости стоят в точках AT, те же числа — BONES.forest в src/client/GiantPose.lua и AT в tests/preview/introbones.luau.
"""
import argparse, io, os, sys

import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import creep_sculpt as cs  # noqa: E402

NAME = "Creep_ForestGolem"
SCALE, GROUND = 10.4, -5.4  # стадов на единицу исходника; земля под серединой Body
MIDX, MIDZ = .010, .045  # середина исходника
TEXTURE, NORMAL = 2048, 1024
smooth = cs.step

# Линия губ: x от середины лица → высота. По бокам челюсть поднимается каменными клыками
LIP = np.array([(-.100, .737), (-.074, .735), (-.062, .716), (-.055, .708), (-.045, .717), (-.025, .720), (-.013, .706), (.010, .706),
                (.025, .720), (.040, .717), (.055, .708), (.064, .722), (.072, .735), (.100, .737)])
MOUTH_Z = .125  # глубже рот не режем: там мох и плечи
THROAT, FLOOR = (22, 74, 84), (16, 34, 44)


def at(x, y, z):
    """Точка исходника (x от середины, правый бок со знаком плюс) → оси существа (перед -Z), до сотых."""
    return tuple(round(float(v), 2) for v in (x * SCALE, y * SCALE + GROUND, (MIDZ - z) * SCALE))


AT = {  # у парных костей — правая сторона
    "Chest": at(0, .440, .045), "Head": at(0, .690, .110), "Jaw": at(0, .712, .128),
    "Arm": at(.280, .685, .010), "Fore": at(.315, .500, .030), "Hand": at(.390, .272, .045),
    "Leg": at(.120, .320, .045), "Shin": at(.150, .190, .045), "Foot": at(.160, .062, .035),
}
UP = {"Head": "Chest", "Jaw": "Head", "Arm": "Chest", "Fore": "Arm", "Hand": "Fore", "Shin": "Leg", "Foot": "Shin"}


class Rig:  # то, что нужно creep_sculpt.write_glb
    def __init__(self):
        self.bones, self.up, self.limbs = {"Body": (0, 0, 0)}, {}, []
        for n, p in AT.items():
            if n in ("Chest", "Head", "Jaw"):
                self.bones[n] = p
                self.up.update({n: UP[n]} if n in UP else {})
                continue
            for s, lr in ((-1, "L"), (1, "R")):
                self.bones[n + lr] = (s * p[0], p[1], p[2])
                if n in UP:
                    self.up[n + lr] = UP[n] + ("" if n == "Arm" else lr)
        self.names = list(self.bones)


def lip(x):
    return np.interp(x, LIP[:, 0], LIP[:, 1])


def cut(V, UV, N, F):
    """Разрезает голову по линии губ. Возвращает вершины, грани, пометку нижней губы и вершины разреза."""
    face = lambda p: abs(p[0]) < .098 and p[2] > MOUTH_Z and .69 < p[1] < .75
    V, UV, N = V.tolist(), UV.tolist(), N.tolist()
    side = lambda p: p[1] - float(lip(p[0]))
    h, line, made = [side(p) for p in V], [False] * len(V), {}

    def on(a, b):
        k = (min(a, b), max(a, b))
        if k not in made:
            p, q, lo, hi = np.array(V[a]), np.array(V[b]), 0.0, 1.0
            for _ in range(24):
                m = (lo + hi) / 2
                if (side(p + (q - p) * m) > 0) == (h[a] > 0):
                    lo = m
                else:
                    hi = m
            for store in (V, UV, N):
                s, e = np.array(store[a]), np.array(store[b])
                store.append((s + (e - s) * lo).tolist())
            h.append(0.0)
            line.append(True)
            made[k] = len(V) - 1
        return made[k]

    # крупные треугольники сначала дробим, иначе ломаная губа пройдёт мимо зубцов
    F = F.tolist()
    for _ in range(3):
        mids, out = {}, []

        def half(a, b):
            k = (min(a, b), max(a, b))
            if k not in mids:
                for store in (V, UV, N):
                    store.append(((np.array(store[a]) + np.array(store[b])) / 2).tolist())
                h.append(side(V[-1]))
                line.append(False)
                mids[k] = len(V) - 1
            return mids[k]
        near = lambda t: any(face(V[i]) for i in t) and abs(np.mean([h[i] for i in t])) < .03
        long = lambda a, b: np.linalg.norm(np.subtract(V[a], V[b])) > .012
        # делим ребро по его длине и месту, одинаково для обоих соседей: щелей не будет
        split = lambda a, b: long(a, b) and (face(V[a]) or face(V[b])) and min(abs(h[a]), abs(h[b])) < .025
        for t in F:
            e = [split(t[i], t[(i + 1) % 3]) for i in range(3)]
            if not any(e):
                out.append(t)
            elif all(e):
                a, b, c = t
                x, y, z = half(a, b), half(b, c), half(c, a)
                out += [[a, x, z], [x, b, y], [z, y, c], [x, y, z]]
            elif sum(e) == 1:
                i = e.index(True)
                a, b, c = t[i], t[(i + 1) % 3], t[(i + 2) % 3]
                x = half(a, b)
                out += [[a, x, c], [x, b, c]]
            else:
                i = e.index(False)
                a, b, c = t[i], t[(i + 1) % 3], t[(i + 2) % 3]  # ребро a–b целое
                y, z = half(b, c), half(c, a)
                out += [[a, b, y], [a, y, z], [z, y, c]]
        F = out

    out, low = [], []
    for t in F:
        inside = all(V[i][2] > MOUTH_Z and abs(V[i][0]) < .098 and .66 < V[i][1] < .79 for i in t)
        up = [h[i] > 0 for i in t]
        if not inside or all(up) or not any(up):
            out.append(t)
            low.append(inside and not up[0])
            continue
        i = next(i for i in range(3) if up[i] != up[i - 1] and up[i] != up[i - 2])
        a, b, c = t[i], t[(i + 1) % 3], t[(i + 2) % 3]
        p, q = on(a, b), on(a, c)
        out += [[a, p, q], [p, b, c], [p, c, q]]
        low += [not up[i], up[i], up[i]]
    V, UV, N, line = np.array(V), np.array(UV), np.array(N), np.array(line)
    F, low = np.array(out), np.array(low)
    edge = np.where(line)[0]
    twin = np.arange(len(V))
    twin[edge] = len(V) + np.arange(len(edge))
    F[low] = twin[F[low]]
    under = np.r_[np.zeros(len(V), bool), np.ones(len(edge), bool)]
    return np.r_[V, V[edge]], np.r_[UV, UV[edge]], np.r_[N, N[edge]], F, under, edge


def cavity(P, spot):
    """Нёбо и дно рта: от губ внутрь, у задней стенки сходятся, насквозь ничего не видно."""
    P = P[np.argsort(P[:, 0])]
    P = P[np.r_[True, np.linalg.norm(np.diff(P, axis=0), axis=1) > 1e-4]]
    n, rings = len(P), 6
    back = MOUTH_Z - .012
    Q, G, uv, jaw = [], [], [], []
    for k, sign in enumerate((1, -1)):
        base = sum(map(len, Q))
        for r in range(rings):
            t = r / (rings - 1)
            q = P.copy()
            q[:, 0] = P[:, 0] * (1 - .12 * t)
            q[:, 2] = P[:, 2] + (np.minimum(P[:, 2], back) - P[:, 2]) * t
            q[:, 1] = P[:, 1] * (1 - t) + .712 * t + sign * .010 * np.sin(np.pi * t)
            Q.append(q)
        for r in range(rings - 1):
            a = base + r * n + np.arange(n - 1)
            quad = np.r_[np.c_[a, a + 1, a + n], np.c_[a + 1, a + n + 1, a + n]]
            G.append((quad, sign))
        uv.append(np.tile(spot[k], (n * rings, 1)))
        jaw.append(np.full(n * rings, sign < 0))
    Q = np.concatenate(Q)
    faces = []
    for sign in (1, -1):  # дно смотрит вверх, нёбо вниз
        g = np.concatenate([q for q, s in G if s == sign])
        y = np.cross(Q[g[:, 1]] - Q[g[:, 0]], Q[g[:, 2]] - Q[g[:, 0]])[:, 1].sum()
        faces.append(g if y * sign < 0 else g[:, ::-1])
    return Q, np.concatenate(uv), np.concatenate(faces), np.concatenate(jaw)


def regions(V, F, C, under):
    """Доля каждой кости по месту вершины и цвету: кристаллы на спине — тело, корни на предплечье — предплечье."""
    x, y, z = V.T
    a = np.abs(x)
    r, g, b = C.T.astype(float)
    cyan, brown = (b > r + 60) & (g > r + 60), (r > b + 28) & (r > g + 12)
    W = {}
    edge = np.interp(y, [.07, .10, .20, .35, .45, .52, .56, .60, .66, .75, .83, .90], [.25, .235, .212, .19, .195, .197, .196, .183, .168, .172, .192, .20])
    arm = smooth(-.012, .012, a - edge) * (y > .07)
    arm = np.where(cyan & (y > .80), 0, arm)
    # ниже подмышек рука и туловище — отдельные куски: кулак рядом с голенью по одному месту не различить
    from scipy.sparse import coo_matrix
    from scipy.sparse.csgraph import connected_components
    _, same = np.unique(np.round(V, 5), axis=0, return_inverse=True)
    same = same.ravel()
    deep = y < .50
    E = np.concatenate([F[:, [0, 1]], F[:, [1, 2]]])
    E = E[deep[E].all(1)]
    n = same.max() + 1
    piece = connected_components(coo_matrix((np.ones(len(E)), (same[E[:, 0]], same[E[:, 1]])), (n, n)), directed=False)[1][same]
    for k in np.unique(piece[deep]):
        m = deep & (piece == k)
        arm[m] = float(a[m].max() > .30 and y[m].min() < .30 or a[m].mean() > .215)
    fore = 1 - smooth(-.014, .014, y - (.455 + (a - .25) * .9))
    hand = 1 - smooth(-.010, .010, y - .272)
    hand = np.where(brown & (y > .15) & (y < .30) & (a > .40), 0, hand)
    top = np.interp(a, [.035, .150], [.268, .366])
    leg = np.maximum(1 - smooth(-.008, .008, y - top), y < .258) * (1 - arm)
    shin = 1 - smooth(-.012, .012, y - .188)
    foot = 1 - smooth(-.006, .006, y - .062)
    for lr, s in (("L", x > 0), ("R", x <= 0)):  # левый бок исходника +X
        W["Arm" + lr], W["Fore" + lr], W["Hand" + lr] = s * arm * (1 - fore), s * arm * fore * (1 - hand), s * arm * fore * hand
        W["Leg" + lr], W["Shin" + lr], W["Foot" + lr] = s * leg * (1 - shin), s * leg * shin * (1 - foot), s * leg * shin * foot
    rest = np.clip(1 - arm - leg, 0, 1)
    head = smooth(.105, .130, z) * (1 - smooth(.094, .102, a)) * smooth(.640, .650, y) * rest
    below = np.where(under, 1, y < lip(x) - 1e-6)
    jaw = below * smooth(MOUTH_Z - .004, MOUTH_Z + .022, z)
    chest = smooth(.405, .475, y)
    W["Jaw"], W["Head"], W["Chest"], W["Body"] = head * jaw, head * (1 - jaw), (rest - head) * chest, (rest - head) * (1 - chest)
    return W


def add_normal(path, img):
    from pygltflib import GLTF2, BufferView, Image as GImage, NormalMaterialTexture, Texture
    g = GLTF2().load(path)
    blob, f = bytearray(g.binary_blob()), io.BytesIO()
    img.save(f, "PNG")
    while len(blob) % 4:
        blob.append(0)
    g.bufferViews.append(BufferView(buffer=0, byteOffset=len(blob), byteLength=len(f.getvalue())))
    blob += f.getvalue()
    g.images.append(GImage(bufferView=len(g.bufferViews) - 1, mimeType="image/png"))
    g.textures.append(Texture(source=len(g.images) - 1, sampler=0))
    g.materials[0].normalTexture = NormalMaterialTexture(index=len(g.textures) - 1)
    g.materials[0].pbrMetallicRoughness.roughnessFactor = 0.85  # Tripo отдаёт мокрый блеск, камню он не нужен
    g.buffers[0].byteLength = len(blob)
    g.set_binary_blob(bytes(blob))
    g.save_binary(path)


def main():
    import trimesh
    from scipy.ndimage import distance_transform_edt
    ap = argparse.ArgumentParser()
    ap.add_argument("src")
    ap.add_argument("--out", required=True)
    a = ap.parse_args()
    src = trimesh.load(a.src).to_geometry()
    mat = src.visual.material
    img = np.array(mat.baseColorTexture.convert("RGB").resize((TEXTURE, TEXTURE), Image.LANCZOS))
    V, F, N, UV = np.array(src.vertices), np.array(src.faces), np.array(src.vertex_normals), np.array(src.visual.uv)
    UV[:, 1] = 1 - UV[:, 1]
    V[:, 1] -= V[:, 1].min()
    V[:, 0] -= MIDX
    used = Image.new("L", (TEXTURE, TEXTURE))
    pen = ImageDraw.Draw(used)
    for t in UV[F] * TEXTURE:
        pen.polygon([tuple(p) for p in t], fill=255)
    free, spot = np.array(used) == 0, []
    for color in (THROAT, FLOOR):  # краски рта на свободном от развёртки месте
        far = distance_transform_edt(np.pad(free, 1))[1:-1, 1:-1]
        v, u = np.unravel_index(far.argmax(), far.shape)
        assert far[v, u] > 10, "на текстуре нет свободного места"
        img[v - 7:v + 8, u - 7:u + 8] = color
        free[v - 10:v + 11, u - 10:u + 11] = False
        spot.append(((u + .5) / TEXTURE, (v + .5) / TEXTURE))
    bump = mat.normalTexture.convert("RGB").resize((NORMAL, NORMAL), Image.LANCZOS)
    pen = ImageDraw.Draw(bump)
    for u, v in spot:
        pen.rectangle((u * NORMAL - 4, v * NORMAL - 4, u * NORMAL + 4, v * NORMAL + 4), fill=(128, 128, 255))

    V, UV, N, F, under, edge = cut(V, UV, N, F)
    rig = Rig()
    C = img[np.clip((UV[:, 1] * TEXTURE).astype(int), 0, TEXTURE - 1), np.clip((UV[:, 0] * TEXTURE).astype(int), 0, TEXTURE - 1)]
    raw = regions(V, F, C, under)
    W = np.stack([raw[k] for k in rig.names], 1)
    # у вершин в одной точке (шов развёртки) вес общий, иначе шов разойдётся
    _, weld = np.unique(np.c_[np.round(V, 5), under], axis=0, return_inverse=True)
    weld = weld.ravel()
    mean = np.zeros((weld.max() + 1, W.shape[1]))
    np.add.at(mean, weld, W)
    W = (mean / np.bincount(weld)[:, None])[weld]
    Q, quv, G, jq = cavity(V[edge], spot)
    hd, jw = rig.names.index("Head"), rig.names.index("Jaw")
    hinge = lambda z: smooth(MOUTH_Z - .004, MOUTH_Z + .022, z)
    rim = np.r_[edge, np.where(under)[0]]
    W[rim] = 0
    W[rim, jw] = np.where(under[rim], hinge(V[rim, 2]), 0)
    W[rim, hd] = 1 - W[rim, jw]
    Wq = np.zeros((len(Q), len(rig.names)))
    Wq[:, jw] = jq * hinge(Q[:, 2])
    Wq[:, hd] = 1 - Wq[:, jw]
    Nq = np.tile([0, 0, 1.0], (len(Q), 1))
    F, V, UV, N, W = np.r_[F, G + len(V)], np.r_[V, Q], np.r_[UV, quv], np.r_[N, Nq], np.r_[W, Wq]
    J = np.argsort(-W, 1)[:, :4]
    w4 = np.take_along_axis(W, J, 1)
    w4 = (w4 / w4.sum(1, keepdims=True)).astype(np.float32)
    P = np.c_[-V[:, 0], V[:, 1] + GROUND / SCALE, MIDZ - V[:, 2]] * SCALE  # поворот на 180°, обход граней прежний
    N = N / (np.linalg.norm(N, axis=1, keepdims=True) + 1e-9) * [-1, 1, -1]
    area = np.linalg.norm(np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]]), axis=1)
    F = F[area > 1e-9]
    used = np.unique(F)
    new = np.zeros(len(P), int)
    new[used] = np.arange(len(used))
    F, P, N, UV, J, w4 = new[F], P[used], N[used], UV[used], J[used], w4[used]
    lo, hi = P.min(0), P.max(0)
    os.makedirs(os.path.join(a.out, NAME), exist_ok=True)
    path = os.path.join(a.out, NAME, "model.glb")
    cs.write_glb(path, rig, P, F, N, UV, J, w4, img)
    add_normal(path, bump)
    cs.write_shapes({NAME: (hi - lo, (hi + lo) / 2)})
    print("%s %d треуг., костей %d, %.2f × %.2f × %.2f, низ %.2f" % (NAME, len(F), len(rig.names), *(hi - lo), lo[1]))
    for k, v in AT.items():
        print(k, v)


if __name__ == "__main__":
    main()
