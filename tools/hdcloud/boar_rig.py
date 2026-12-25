"""Готовит кабана из модели Tripo: прорезает пасть, ставит скелет зверя и веса. Раскраска остаётся своя.

    python3 tools/hdcloud/boar_rig.py ИСХОДНИК.glb --out ПАПКА
    python3 tools/hdcloud/hdcloud.py upload tools/hdcloud/creeps.json --out ПАПКА --only Creep_Boar      # в Roblox и HDAssets.lua

Нужны numpy, scipy, trimesh, pygltflib, Pillow.

Исходник: перед +X, верх +Y, правый бок +Z, один сплошной кусок, пасть закрыта и только нарисована.
Кости стоят в точках BOAR: тех же, что в src/client/BeastPose.lua, поэтому кабана двигает общий код зверей.
"""
import argparse, os, sys

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import creep_sculpt as cs  # noqa: E402

SCALE, MID, GROUND = 5.76, -0.05, -2.05  # стадов на единицу исходника; его x под серединой Body; земля
TEXTURE = 2048
CORNER = .337  # уголок рта
LIP = np.array([(.335, .280), (.350, .279), (.365, .275), (.378, .268), (.388, .250), (.400, .2405), (.420, .2395), (.440, .234), (.455, .228), (.480, .224)])
PALATE, FLOOR = (58, 20, 22), (118, 46, 48)
smooth = cs.step


def at(x, y, z=0):
    """Точка в осях исходника → в осях существа, до сотых: те же числа — BOAR в BeastPose.lua."""
    return tuple(round(float(v), 2) for v in (z * SCALE, y * SCALE + GROUND, (MID - x) * SCALE))


BOAR = {  # у парных костей — правая сторона
    "Chest": at(-.01, .38), "Hips": at(-.13, .34), "Neck": at(.185, .38), "Head": at(.262, .37), "Jaw": at(.322, .287),
    "Tail": at(-.305, .345, .006), "TailTip": at(-.355, .305, .012), "Ear": at(.29, .445, .082),
    "bend": {"Chest": (0, 1), "Hips": (0, 1), "Neck": (0, 1)},
    "LegF": at(.135, .32, .105), "ShinF": at(.105, .195, .112), "HockF": at(.142, .10, .112), "PawF": at(.160, .05, .113),
    "LegB": at(-.205, .30, .088), "ShinB": at(-.175, .195, .100), "HockB": at(-.285, .13, .100), "PawB": at(-.262, .05, .113),
}


def lip(x):
    return np.interp(x, LIP[:, 0], LIP[:, 1])


def cut(V, UV, F):
    """Разрезает шкуру по линии губ. Отдаёт вершины, развёртку, грани и пометку «нижняя губа» у вершин разреза."""
    V, UV, F = V.tolist(), UV.tolist(), F.tolist()
    h = [y - float(lip(x)) for x, y, _ in V]
    line = [False] * len(V)
    made = {}

    def on(a, b):  # вершина на ребре там, где его пересекает линия губ
        k = (min(a, b), max(a, b))
        if k not in made:
            p, q, lo, hi = np.array(V[a]), np.array(V[b]), 0.0, 1.0
            for _ in range(24):
                m = (lo + hi) / 2
                r = p + (q - p) * m
                if ((r[1] - lip(r[0])) > 0) == (h[a] > 0):
                    lo = m
                else:
                    hi = m
            V.append((p + (q - p) * lo).tolist())
            UV.append((np.array(UV[a]) + (np.array(UV[b]) - np.array(UV[a])) * lo).tolist())
            h.append(0.0)
            line.append(True)
            made[k] = len(V) - 1
        return made[k]

    out, low = [], []
    for t in F:
        x = max(V[i][0] for i in t)
        up = [h[i] > 0 for i in t]
        if x < CORNER or all(up) or not any(up):
            out.append(t)
            low.append(x >= CORNER and not up[0])
            continue
        i = next(i for i in range(3) if up[i] != up[i - 1] and up[i] != up[i - 2])  # вершина, которая по свою сторону одна
        a, b, c = t[i], t[(i + 1) % 3], t[(i + 2) % 3]
        p, q = on(a, b), on(a, c)
        out += [[a, p, q], [p, b, c], [p, c, q]]
        low += [not up[i], up[i], up[i]]
    # нижняя губа получает свои вершины
    V, UV, line = np.array(V), np.array(UV), np.array(line)
    F, low = np.array(out), np.array(low)
    edge = np.where(line & (V[:, 0] > CORNER))[0]
    twin = np.arange(len(V))
    twin[edge] = len(V) + np.arange(len(edge))
    F[low] = twin[F[low]]
    under = np.zeros(len(V) + len(edge), bool)
    under[len(V):] = True
    return np.r_[V, V[edge]], np.r_[UV, UV[edge]], F, under, edge


def cavity(V, F, edge, spot):
    """Нёбо и дно пасти: от губ внутрь. У уголков рта они сходятся, поэтому насквозь ничего не видно."""
    P = V[edge]
    front = P[:, 0].max()
    order = np.argsort(np.arctan2(P[:, 2], P[:, 0] - (CORNER - .02)))
    P = P[order]
    keep = np.r_[True, np.linalg.norm(np.diff(P, axis=0), axis=1) > 1e-4]
    P = P[keep]
    side = np.sign(P[:, 2])
    y0 = float(lip(CORNER))
    P = np.r_[[[CORNER - .004, y0, P[0, 2]]], P, [[CORNER - .004, y0, P[-1, 2]]]]
    side = np.r_[-1, side, 1]
    n, rings = len(P), 6
    out, faces, uv, jaw = [], [], [], []
    for sign, color in ((1, 0), (-1, 1)):
        base = sum(len(o) for o in out)
        for r in range(rings):
            t = r / (rings - 1)
            q = P.copy()
            q[:, 2] = P[:, 2] * (1 - t) - side * .003 * t
            q[:, 0] = P[:, 0] + (np.minimum(P[:, 0], front - .022) - P[:, 0]) * t
            deep = np.sin(min(1, t * 1.6) * np.pi / 2) * smooth(CORNER, CORNER + .035, q[:, 0])
            q[:, 1] = P[:, 1] + (lip(q[:, 0]) - lip(P[:, 0])) * t + sign * deep * (.016 if sign > 0 else .010)
            out.append(q)
        for r in range(rings - 1):
            a = base + r * n + np.arange(n - 1)
            quad = np.r_[np.c_[a, a + 1, a + n], np.c_[a + 1, a + n + 1, a + n]]
            faces.append(quad if sign < 0 else quad[:, ::-1])
        uv.append(np.tile(spot[color], (n * rings, 1)))
        jaw.append(np.full(n * rings, sign < 0))
    Q, G = np.concatenate(out), np.concatenate(faces)
    up = np.cross(Q[G[:, 1]] - Q[G[:, 0]], Q[G[:, 2]] - Q[G[:, 0]])[:, 1]
    half = len(G) // 2
    if up[half:].sum() < 0:  # дно смотрит вверх, нёбо вниз
        G = G[:, ::-1]
    return Q, np.concatenate(uv), G, np.concatenate(jaw)


def hinge(x):
    return smooth(CORNER - .004, CORNER + .04, x)


def regions(V, under, sk):
    """Веса шкуры до сглаживания: доля каждой кости по месту вершины. V — в осях исходника."""
    x, y, z = V.T
    a = np.abs(z)
    W = {}
    chest = smooth(-.05, .04, x)
    hips = 1 - smooth(-.18, -.08, x)
    neck = smooth(.15, .215, x + .2 * (y - .35))
    edge = np.interp(y, [.14, .20, .25, .30, .36, .45, .55, .62], [.300, .272, .243, .232, .232, .262, .280, .285])  # край щёк и холки
    head = smooth(-.012, .012, x - edge)
    top = lambda lo, hi: lo + (hi - lo) * smooth(.04, .11, a)
    fr = smooth(.01, .05, x) * (1 - smooth(-.045, .045, y - top(.16, .29))) * smooth(.03, .06, a) * (1 - smooth(.19, .22, x))
    fr = np.maximum(fr, (1 - smooth(.14, .17, y)) * (x > .02) * (x < .25) * smooth(.045, .065, a))
    bk = (1 - smooth(-.14, -.09, x)) * (1 - smooth(-.045, .045, y - top(.17, .28))) * smooth(.02, .05, a)
    bk = np.maximum(bk, (1 - smooth(.15, .18, y)) * (x < -.12) * smooth(.04, .06, a))
    tail = (1 - smooth(-.322, -.300, x)) * smooth(.245, .265, y) * (1 - smooth(.045, .065, a))
    bk = bk * (1 - tail)
    for fb, w0 in (("F", fr), ("B", bk)):
        for lr, s in (("L", z < 0), ("R", z >= 0)):
            w = w0 * s
            for part, up, half in (("Shin", "Leg", .026), ("Hock", "Shin", .018), ("Paw", "Hock", .012)):
                jy = (sk[part + fb][1] - GROUND) / SCALE
                t = 1 - smooth(jy - half, jy + half, y)
                W[up + fb + lr] = w * (1 - t)
                w = w * t
            W["Paw" + fb + lr] = w
    rest = np.clip(1 - fr - bk, 0, 1)
    tip = 1 - smooth(-.368, -.342, x)
    W["TailTip"], W["Tail"] = rest * tail * tip, rest * tail * (1 - tip)
    rest = rest * (1 - tail)
    for lr, s in (("L", z < 0), ("R", z >= 0)):
        W["Ear" + lr] = s * smooth(.445, .470, y) * smooth(.076, .092, a) * smooth(.262, .275, x) * (x < .345)
    ear = W["EarL"] + W["EarR"]
    below = np.where(under, 1, np.where(x > CORNER, y < lip(x) - 1e-6, 0))
    jaw = below * hinge(x)
    W["Jaw"] = head * jaw * rest
    W["Head"] = np.clip(head * rest - W["Jaw"] - ear, 0, 1)
    rest = rest * (1 - head)
    W["Neck"] = rest * neck
    rest = rest * (1 - neck)
    W["Chest"] = rest * chest
    W["Hips"] = rest * (1 - chest) * hips
    W["Body"] = rest * (1 - chest) * (1 - hips)
    return W


def skeleton():
    sk = BOAR
    m = cs.Sculpt({"Body": (0, 0, 0), "Head": sk["Head"], "Jaw": sk["Jaw"], "Tail": sk["Tail"]}, GROUND, 1, 1)
    for s, lr in ((-1, "L"), (1, "R")):
        x, y, z = sk["Ear"]
        ext = {"Ear" + lr: (s * x, y, z)}
        for fb in "FB":
            x, y, z = sk["Leg" + fb]
            ext["Leg" + fb + lr] = (s * x, y, z)
        m.bones.update(ext)
        m.names += list(ext)
    m.beast_skeleton(sk)
    m.limb("Tail", "TailTip", sk["TailTip"], 2, 0, 1)
    return m, sk


def to_game(V):
    return np.c_[V[:, 2], V[:, 1] + GROUND / SCALE, MID - V[:, 0]] * SCALE


def main():
    import trimesh
    from scipy.ndimage import distance_transform_edt
    ap = argparse.ArgumentParser()
    ap.add_argument("src")
    ap.add_argument("--out", required=True)
    a = ap.parse_args()
    g = trimesh.load(a.src).to_geometry()
    img = np.array(g.visual.material.baseColorTexture.convert("RGB").resize((TEXTURE, TEXTURE), Image.LANCZOS))
    V, F, UV = np.array(g.vertices), np.array(g.faces), np.array(g.visual.uv)
    UV[:, 1] = 1 - UV[:, 1]
    V[:, 1] -= V[:, 1].min()
    # две краски для пасти на свободном от развёртки месте текстуры
    used = Image.new("L", (TEXTURE, TEXTURE))
    from PIL import ImageDraw
    pen = ImageDraw.Draw(used)
    for t in UV[F] * TEXTURE:
        pen.polygon([tuple(p) for p in t], fill=255)
    free = np.array(used) == 0
    spot = []
    for color in (PALATE, FLOOR):
        far = distance_transform_edt(np.pad(free, 1))[1:-1, 1:-1]
        y, x = np.unravel_index(far.argmax(), far.shape)
        assert far[y, x] > 14, "на текстуре нет свободного места"
        img[y - 10:y + 11, x - 10:x + 11] = color
        free[y - 14:y + 15, x - 14:x + 15] = False
        spot.append(((x + .5) / TEXTURE, (y + .5) / TEXTURE))

    V, UV, F, under, edge = cut(V, UV, F)
    n = len(V)
    _, weld = np.unique(np.c_[np.round(V, 5), under], axis=0, return_inverse=True)
    weld = weld.ravel()
    m, sk = skeleton()
    names = m.names
    raw = regions(V, under, sk)
    full = np.stack([raw[k] for k in names], 1).astype(np.float32)
    full /= np.maximum(full.sum(1, keepdims=True), 1e-6)
    J = np.argsort(-full, 1)[:, :4]
    m.soft = 5
    J, w4 = m.spread(F, J, np.take_along_axis(full, J, 1), weld, np.ones(n, bool))
    W = np.zeros((n, len(names)))
    for k in range(4):
        np.add.at(W, (np.arange(n), J[:, k]), w4[:, k])
    # губы и пасть: у нёба и верхней губы только голова, у дна и нижней губы — челюсть
    Q, quv, G, jq = cavity(V, F, edge, spot)
    hd, jw = names.index("Head"), names.index("Jaw")
    rim = np.r_[edge, np.where(under)[0]]
    W[rim] = 0
    W[rim, jw] = np.where(under[rim], hinge(V[rim, 0]), 0)
    W[rim, hd] = 1 - W[rim, jw]
    Wq = np.zeros((len(Q), len(names)))
    Wq[:, jw] = jq * hinge(Q[:, 0])
    Wq[:, hd] = 1 - Wq[:, jw]
    weld = np.r_[weld, weld.max() + 1 + np.arange(len(Q))]
    V, UV, F, W = np.r_[V, Q], np.r_[UV, quv], np.r_[F, G + n], np.r_[W, Wq]
    J = np.argsort(-W, 1)[:, :4]
    w4 = np.take_along_axis(W, J, 1)
    w4 = (w4 / w4.sum(1, keepdims=True)).astype(np.float32)

    P = to_game(V)
    fn = np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]])
    F = F[np.linalg.norm(fn, axis=1) > 1e-9]
    fn = np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]])
    N = np.zeros((weld.max() + 1, 3))
    for k in range(3):
        np.add.at(N, weld[F[:, k]], fn)
    N = N[weld]
    N /= np.linalg.norm(N, axis=1, keepdims=True) + 1e-9
    lo, hi = P.min(0), P.max(0)
    os.makedirs(os.path.join(a.out, "Creep_Boar"), exist_ok=True)
    cs.write_glb(os.path.join(a.out, "Creep_Boar", "model.glb"), m, P, F, N, UV, J, w4, img)
    print("Creep_Boar %5d треуг., %.2f × %.2f × %.2f, низ %.2f" % (len(F), *(hi - lo), lo[1]))
    cs.write_shapes({"Creep_Boar": (hi - lo, (hi + lo) / 2)})
    for k, v in BOAR.items():
        if k != "bend":
            print(k, v)


if __name__ == "__main__":
    main()
