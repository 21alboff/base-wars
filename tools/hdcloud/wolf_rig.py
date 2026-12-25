"""Готовит волка и вожака из модели Tripo: ровняет стойку, ставит скелет зверя и веса. Раскраска остаётся как в Tripo.

    python3 tools/hdcloud/wolf_rig.py ИСХОДНИК.glb --out ПАПКА
    python3 tools/hdcloud/hdcloud.py upload tools/hdcloud/creeps.json --out ПАПКА      # в Roblox и HDAssets.lua

Нужны numpy, scipy, trimesh, pygltflib, Pillow.

Исходник (Tripo P2.0): перед +Z, верх +Y, длина 1. Зубы, язык, глаза, брови и когти в нём — отдельные куски, а пасть полая.
Кости стоят в точках WOLF: тех же, что в src/client/BeastPose.lua, поэтому волка двигает общий код зверей.
Вожак — та же форма с тёмной шерстью и красными глазами.
"""
import argparse, os, sys

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import creep_sculpt as cs  # noqa: E402

SCALE, MID, GROUND = 6.9, 0.023, -2.2  # стадов на единицу исходника; его x под серединой Body; земля
TONGUE = (196, 92, 98)
SIDE = -0.003  # плоскость симметрии исходника
TEXTURE = 2048


def at(x, y, z=0):
    """Точка в осях исходника (перед +X) → в осях существа, до сотых: те же числа — WOLF в BeastPose.lua."""
    return tuple(round(float(v), 2) for v in (z * SCALE, y * SCALE + GROUND, (MID - x) * SCALE))


WOLF = {  # у парных костей — правая сторона
    "Chest": at(.05, .305), "Hips": at(-.04, .275), "Neck": at(.20, .36), "Head": at(.262, .40), "Jaw": at(.335, .36),
    "Tail": at(-.195, .25), "TailTip": at(-.36, .175), "Ear": at(.30, .455, .075),
    "bend": {"Chest": (0, 1), "Hips": (0, 1), "Neck": (0, 1)},
    "LegF": at(.15, .26, .085), "ShinF": at(.115, .15, .077), "HockF": at(.143, .085, .0755), "PawF": at(.155, .04, .08),
    "LegB": at(-.09, .25, .058), "ShinB": at(-.08, .16, .072), "HockB": at(-.16, .10, .066), "PawB": at(-.15, .04, .08),
}
smooth = cs.step


def pieces(F, weld):
    """Номер связного куска для каждого треугольника."""
    from scipy.sparse import coo_matrix
    from scipy.sparse.csgraph import connected_components
    T, n = weld[F], weld.max() + 1
    _, lab = connected_components(coo_matrix((np.ones(len(T) * 2), (np.r_[T[:, 0], T[:, 1]], np.r_[T[:, 1], T[:, 2]])), (n, n)), False)
    return lab[T[:, 0]]


# Середины лап по высоте: y, затем x и z правой и левой (z без знака)
FRONT = np.array([(.010, .2105, .0815, .171, .097), (.035, .200, .083, .1655, .098), (.065, .165, .072, .132, .079), (.080, .1585, .0715, .128, .077),
                  (.100, .147, .0725, .1235, .0765), (.120, .1325, .074, .1145, .0765), (.140, .130, .0745, .115, .077), (.160, .119, .075, .1065, .0775), (.200, 0, 0, 0, 0)])
BACK = np.array([(.010, -.1335, .0965, -.131, .1015), (.035, -.142, .091, -.1375, .094), (.065, -.169, .081, -.159, .070), (.080, -.1725, .0775, -.160, .064),
                 (.100, -.166, .0735, -.148, .0575), (.120, -.131, .075, -.1145, .071), (.140, -.1085, .0735, -.0935, .076), (.160, -.0985, .0695, -.0885, .0705), (.200, 0, 0, 0, 0)])
TAIL = np.array([(-.20, 0), (-.25, .004), (-.30, .010), (-.35, .022), (-.40, .049), (-.45, .077), (-.50, .105)])  # середина хвоста: x, z


def stance(V):
    """Левые и правые лапы встают ровно друг напротив друга, хвост — по середине: в игре позу задают кости, а не форма."""
    x, y, z = V[:, 0], V[:, 1], V[:, 2] - SIDE
    x, z, a, right = x.copy(), z.copy(), np.abs(z), z > 0
    for row, on in ((FRONT, smooth(-.01, .03, x)), (BACK, (1 - smooth(-.01, .03, x)) * smooth(-.25, -.21, x))):
        dx = np.interp(y, row[:, 0], (row[:, 1] - row[:, 3]) / 2)
        dz = np.interp(y, row[:, 0], (row[:, 2] - row[:, 4]) / 2)
        w = on * smooth(.015, .04, a)
        x -= w * np.where(right, dx, -dx)
        z -= w * dz  # правая ближе к середине, левая дальше на столько же
    # хвост: длина вдоль его дуги становится длиной вдоль -X
    line = np.array([(np.interp(q, TAIL[::-1, 0], TAIL[::-1, 1])) for q in np.linspace(-.20, -.50, 60)])
    line = np.c_[np.linspace(-.20, -.50, 60), np.convolve(np.pad(line, 4, "edge"), np.ones(9) / 9, "valid")]
    d = np.diff(line, axis=0)
    run = np.r_[0, np.cumsum(np.linalg.norm(d, axis=1))]
    tail = np.where(V[:, 0] < -.215)[0]
    p = np.c_[V[tail, 0], V[tail, 2] - SIDE]
    best = np.full(len(tail), 1e9)
    for i, (o, v) in enumerate(zip(line, d)):
        L = np.linalg.norm(v)
        t = v / L
        s = (p - o) @ t
        s = np.clip(s, 0, None if i == len(d) - 1 else L)
        q = p - o - s[:, None] * t
        r = np.linalg.norm(q, axis=1)
        k = r < best
        best[k] = r[k]
        w = smooth(.215, .26, -V[tail[k], 0])
        x[tail[k]] += w * (-.20 - run[i] - s[k] - x[tail[k]])
        z[tail[k]] += w * (q[k] @ np.array([-t[1], t[0]]) * -1 - z[tail[k]])
    return np.c_[x, y, z]


def lips(x):
    """Середина просвета пасти."""
    return np.interp(x, [.34, .36, .39, .42, .45, .48], [.361, .357, .3555, .347, .336, .329])


def hinge(x):
    return smooth(.325, .362, x)


def teeth(V, F, weld):
    """Верхний и нижний ряды зубов сцеплены десной: каждая вершина идёт за той губой, до которой ближе по поверхности.
    Отдаёт долю челюсти."""
    from scipy.sparse import coo_matrix
    from scipy.sparse.csgraph import dijkstra
    ids, at_ = np.unique(weld[F], return_index=True)
    P = V[F.reshape(-1)[at_]]
    G = np.searchsorted(ids, weld[F])
    e = np.r_[G[:, :2], G[:, 1:], G[:, [2, 0]]]
    g = coo_matrix((np.linalg.norm(P[e[:, 0]] - P[e[:, 1]], axis=1) + 1e-6, (e[:, 0], e[:, 1])), (len(ids),) * 2).tocsr()
    x, y, a = P[:, 0], P[:, 1], np.abs(P[:, 2])
    top = np.interp(x, [.33, .35, .38, .42, .45, .48], [.366, .373, .374, .362, .350, .345])
    low = np.interp(x, [.33, .35, .36, .40, .42, .45], [.360, .349, .341, .337, .330, .325])
    floor = (a < .022) & (x < .41)  # дно пасти под языком
    up = np.where((y > top + .002) & ~floor)[0]
    lo = np.where((y < low - .001) & ~((x > .425) & (a > .0155)) | floor)[0]  # верхний клык свисает ниже нижней губы
    d = [dijkstra(g, False, s, min_only=True) for s in (up, lo)]
    jaw = np.zeros(weld.max() + 1)
    jaw[ids] = (d[1] < d[0]) * hinge(x)
    return jaw[weld]


def regions(V, sk):
    """Веса шкуры до сглаживания: доля каждой кости по месту вершины. V — в осях исходника."""
    x, y, z = V.T
    a = np.abs(z)
    W = {}
    g = x + .10 * (y - .3)  # спина наклонена, плоскости тоже
    chest = smooth(-.01, .08, g)
    hips = 1 - smooth(-.10, -.02, g)
    neck = smooth(.175, .235, x + .30 * (y - .40))
    head = smooth(-.028, .028, ((x - .262) * .24 + (y - .41) * .09) / .256)
    ruff = smooth(.09, .115, a) * smooth(.225, .245, x) * smooth(.31, .335, y)  # пучки щёк — голова, хоть и свисают назад
    head = np.maximum(head, ruff)
    tail = 1 - smooth(-.225, -.18, x - .25 * np.maximum(.2 - y, 0))
    # лапы: снаружи плечо и бедро начинаются выше, чем изнутри
    top = lambda lo, hi: lo + (hi - lo) * smooth(.035, .095, a)
    fr = smooth(.03, .06, x) * (1 - smooth(-.03, .03, y - top(.165, .265))) * smooth(.02, .045, a)
    fr *= 1 - smooth(.20, .235, x) * smooth(.12, .16, y)
    fr = np.maximum(fr, (1 - smooth(.14, .16, y)) * (x > .02) * smooth(.025, .04, a))
    bk = (1 - smooth(-.03, 0, x)) * smooth(-.215, -.195, x) * (1 - smooth(-.03, .03, y - top(.18, .245))) * smooth(.012, .035, a)
    onleg = (x < .02) & (x > -.215) & (y < .145) & (a > .03)
    bk = np.where(onleg, 1, bk)
    tail = np.where(onleg, 0, tail)
    leg = {"F": fr, "B": bk}
    for fb in "FB":
        for lr, s in (("L", z < 0), ("R", z >= 0)):
            w = leg[fb] * s
            for part, up, half in (("Shin", "Leg", .022), ("Hock", "Shin", .016), ("Paw", "Hock", .012)):
                jy = (sk[part + fb][1] - GROUND) / SCALE
                t = 1 - smooth(jy - half, jy + half, y)
                W[up + fb + lr] = w * (1 - t)
                w = w * t
            W["Paw" + fb + lr] = w
    rest = np.clip(1 - fr - bk, 0, 1)
    tip = 1 - smooth(-.41, -.31, x)
    W["TailTip"], W["Tail"] = rest * tail * tip, rest * tail * (1 - tip)
    rest = rest * (1 - tail)
    for lr, s in (("L", z < 0), ("R", z >= 0)):
        W["Ear" + lr] = s * smooth(.455, .485, y) * smooth(.045, .06, a) * smooth(.255, .28, x)
    jaw = np.where(x > .362, y < lips(x), 1 - smooth(-.010, .010, y - .355)) * hinge(x + .25 * (.335 - y).clip(0))
    jaw = jaw * (y < .40)
    ear = W["EarL"] + W["EarR"]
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
    """Имена костей в том же порядке и с теми же родителями, что у прежнего волка."""
    sk = WOLF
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


def dark(img):
    """Вожак: угольная шерсть вместо синей, красные глаза, светлое — пепельное."""
    c = img.astype(np.float32) / 255
    lum = c @ np.array([.3, .59, .11], np.float32)
    blue = np.clip((c[..., 2] - c[..., 0]) / .10, 0, 1)
    yellow = np.clip((np.minimum(c[..., 0], c[..., 1]) - c[..., 2] - .25) / .15, 0, 1)
    coat = lum[..., None] * np.array([.70, .62, .72], np.float32)
    pale = lum[..., None] * np.array([.80, .74, .78], np.float32)
    ear = np.clip((c[..., 0] - c[..., 1] - .12) / .08, 0, 1) * (1 - yellow)
    out = pale + (coat - pale) * blue[..., None]
    out = out + (c * .8 - out) * ear[..., None]
    red = np.stack([np.clip(lum * 1.45, 0, 1), lum * .22, lum * .12], -1)
    out = out + (red - out) * yellow[..., None]
    return (np.clip(out, 0, 1) * 255 + .5).astype(np.uint8)


def main():
    import trimesh
    from scipy.spatial import cKDTree
    ap = argparse.ArgumentParser()
    ap.add_argument("src")
    ap.add_argument("--out", required=True)
    a = ap.parse_args()
    g = trimesh.load(a.src).to_geometry()
    img = np.array(g.visual.material.baseColorTexture.convert("RGB").resize((TEXTURE, TEXTURE), Image.LANCZOS))
    V, F, UV = np.array(g.vertices), np.array(g.faces), np.array(g.visual.uv)
    UV[:, 1] = 1 - UV[:, 1]
    V = V[:, [2, 1, 0]] * [1, 1, -1]
    V[:, 1] -= V[:, 1].min()
    _, weld = np.unique(np.round(V, 5), axis=0, return_inverse=True)
    weld = weld.ravel()
    part = pieces(F, weld)
    size = np.bincount(part)
    skin = size.argmax()
    V = stance(V)

    m, sk = skeleton()
    names = m.names
    hd, jw = names.index("Head"), names.index("Jaw")
    W = np.zeros((len(V), len(names)))
    # шкура
    body = np.unique(F[part == skin])
    raw = regions(V[body], sk)
    full = np.stack([raw[n] for n in names], 1).astype(np.float32)
    full /= np.maximum(full.sum(1, keepdims=True), 1e-6)
    J = np.argsort(-full, 1)[:, :4]
    m.soft = 5
    _, w = np.unique(weld[body], return_inverse=True)
    J, w4 = m.spread(np.searchsorted(body, F[part == skin]), J, np.take_along_axis(full, J, 1), w.ravel(), np.ones(len(body), bool))
    for k in range(4):
        W[body, J[:, k]] += w4[:, k]
    tree = cKDTree(V[body])
    torn = np.zeros(len(F), bool)
    # остальные куски
    for p in np.unique(part):
        if p == skin:
            continue
        ids = np.unique(F[part == p])
        c = V[ids].mean(0)
        if c[0] > .33 and c[1] > .40:  # глаза и брови
            W[ids, hd] = 1
        elif c[0] > .33:  # рот
            if size[p] > 500:
                j = teeth(V, F[part == p], weld)
                t = F[part == p]
                torn[np.where(part == p)[0]] = (np.ptp(j[t], axis=1) > .5) & (V[t, 0].mean(1) > .35)  # десна между рядами рвётся в укусе
                j = j[ids]
            elif V[ids, 0].min() < .35:  # язык
                j = hinge(V[ids, 0])
                tongue = ids
            else:  # верхние резцы
                j = np.zeros(len(ids))
            W[ids, jw], W[ids, hd] = j, 1 - j
        elif c[1] > .43:  # пух в ушах гнётся вместе с ухом
            W[ids] = W[body[tree.query(V[ids])[1]]]
        else:  # когти твёрдые
            W[ids] = W[body[tree.query(V[ids], 3)[1]]].mean((0, 1))
    F = F[~torn]
    # язык на сайте не виден и раскрашен как попало: одна краска на свободном месте текстуры
    from scipy.ndimage import distance_transform_edt
    free = np.pad(img.max(-1) < 6, 1)
    free = distance_transform_edt(free)[1:-1, 1:-1]
    y, x = np.unravel_index(free.argmax(), free.shape)
    assert free[y, x] > 14, "на текстуре нет свободного места"
    img[y - 10:y + 11, x - 10:x + 11] = TONGUE
    UV[tongue] = (x + .5) / TEXTURE, (y + .5) / TEXTURE
    J = np.argsort(-W, 1)[:, :4]
    w4 = np.take_along_axis(W, J, 1)
    w4 = (w4 / w4.sum(1, keepdims=True)).astype(np.float32)

    P = to_game(V)
    N = np.zeros((weld.max() + 1, 3))
    fn = np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]])
    for k in range(3):
        np.add.at(N, weld[F[:, k]], fn)
    N = N[weld]
    N /= np.linalg.norm(N, axis=1, keepdims=True) + 1e-9
    lo, hi = P.min(0), P.max(0)
    shapes = {}
    for name in ("Creep_Wolf", "Creep_WolfLeader"):
        os.makedirs(os.path.join(a.out, name), exist_ok=True)
        cs.write_glb(os.path.join(a.out, name, "model.glb"), m, P, F, N, UV, J, w4, dark(img) if name.endswith("Leader") else img)
        shapes[name] = (hi - lo, (hi + lo) / 2)
        print("%-18s %5d треуг., %.2f × %.2f × %.2f, низ %.2f" % (name, len(F), *(hi - lo), lo[1]))
    cs.write_shapes(shapes)
    for k, v in WOLF.items():
        if k != "bend":
            print(k, v)


if __name__ == "__main__":
    main()
