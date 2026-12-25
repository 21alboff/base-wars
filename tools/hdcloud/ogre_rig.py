"""Готовит Стива, огра-щёголя, из моделей Tripo: ставит голову на тело, учит её закрывать рот, кладёт краску, скелет и веса.

    python3 tools/hdcloud/ogre_rig.py ТЕЛО.glb ГОЛОВА.glb СИДЯЩИЙ.glb ТРОСТЬ.glb --out ПАПКА
    python3 tools/hdcloud/hdcloud.py upload tools/hdcloud/creeps.json --out ПАПКА --only Creep_Ogre,Creep_OgreSit,Creep_OgreCane

Нужны numpy, scipy, trimesh, pygltflib, Pillow, xatlas и bpy (Blender как модуль: упрощает сетку).

Голова одна и та же у стоящего и у сидящего. В Tripo она сделана с открытым ртом, поэтому внутри настоящие зубы, дёсны и язык;
здесь челюсть закрывается, и в покое рот закрыт. Исходники: перед +Z, верх +Y, поза A. Рост стоящего приводится к 10 стадам,
начало координат — середина детали Body, земля на -5. Оси существа: перед -Z, правый бок +X.
Суставы (BONES) — те же, что в src/client/OgrePose.lua и tools/hdcloud/ogre_motion.py.
"""
import argparse, os, sys

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import creep_sculpt as cs  # noqa: E402

HEIGHT, GROUND, SOURCE, TEXTURE = 10.0, -5.0, 4096, 2048
smooth = cs.step

# у парных костей — правая сторона
MID = {"Body": (0, 0, 0), "Chest": (0, -1.2, .8), "Belly": (0, -.8, -.4), "Head": (0, 2.3, -1.1), "Jaw": (0, 2.36, -2.2), "Chin": (0, 1.45, -3.1)}
SIDE = {"Arm": (2.8, 2.4, .6), "Fore": (4.35, .95, .65), "Hand": (5.75, -.55, .65), "Fing": (6.62, -1.5, .7), "Thumb": (5.8, -1.2, -.1),
        "Leg": (1.75, -2.9, .5), "Shin": (1.85, -3.65, .35), "Foot": (1.9, -4.35, .5)}
UP = {"Chest": "Body", "Belly": "Body", "Head": "Chest", "Jaw": "Head", "Chin": "Jaw", "Arm": "Chest", "Fore": "Arm", "Hand": "Fore",
      "Fing": "Hand", "Thumb": "Hand", "Leg": "Body", "Shin": "Leg", "Foot": "Shin"}


def skeleton(mid, side):
    at, up = dict(mid), {k: UP[k] for k in mid if k in UP}
    for lr, s in (("L", -1), ("R", 1)):
        for k, p in side.items():
            q = p if len(p) == 3 else p[lr == "R"]
            at[k + lr] = (s * q[0], q[1], q[2])
            up[k + lr] = UP[k] + (lr if UP[k] in side else "")
    return at, up


BONES, PARENT = skeleton(MID, SIDE)
NAMES = list(BONES)
FUR = np.array((158, 108, 58), np.uint8)  # тень леопардового воротника
SHIRT = (206, 188, 156)
CANE_LEN, CANE_STRETCH = 6.2, 2.5  # длина трости в стадах; во сколько раз вытянут её стержень

# Голова в своих размерах: высота 1, низ шеи на 0. HINGE — сустав челюсти, SHUT — на сколько градусов она закрывается,
# насколько при этом выезжает вперёд и вверх: нижние клыки ложатся поверх верхней губы, как на рисунке
HINGE, SHUT = np.array([0, .49, -.15]), (40, .05, .015)
HEAD_SIZE, HEAD_AT = 4.1, np.array([0, .35, -1.6])  # на стоящем
# Сидящий: во сколько раз увеличен, куда сдвинут (подушка трона на -1.2, то есть на 3.8 над землёй), куда встаёт голова
SIT_SIZE, SIT_AT, SIT_HEAD = 11.3, np.array([0, -3.06, -1.9]), np.array([0, 2.98, -1.48])
SEAT = lambda x, y, z: (x * SIT_SIZE, y * SIT_SIZE + SIT_AT[1], z * SIT_SIZE + SIT_AT[2])  # из размеров исходника в стады


class M:  # то, что нужно cs.write_glb
    names, bones, limbs, up = NAMES, BONES, [], PARENT


class Seated(M):  # те же кости, но на местах сидящего; левая рука лежит на подлокотнике вместе с телом
    bones, up = skeleton(
        {"Body": (0, 0, 0), "Chest": SEAT(0, .35, .12), "Belly": SEAT(0, .42, -.05), "Head": (0, 4.93, -.98), "Jaw": (0, 4.99, -2.1), "Chin": (0, 4.09, -3.0)},
        {"Arm": SEAT(.20, .60, .13), "Fore": SEAT(.37, .49, .12), "Hand": SEAT(.425, .62, .07), "Fing": SEAT(.42, .70, .02), "Thumb": SEAT(.39, .69, .04),
         "Leg": SEAT(.17, .28, .1), "Shin": SEAT(.28, .32, -.2), "Foot": SEAT(.29, .08, -.2)})


def outer(g):
    """Tripo кладёт внутрь тела вторую, вывернутую оболочку: оставляем только наружную."""
    import scipy.sparse as sp
    from scipy.sparse.csgraph import connected_components
    _, w = np.unique(np.round(g.vertices, 6), axis=0, return_inverse=True)
    f = w.ravel()[g.faces]
    e = np.r_[f[:, :2], f[:, 1:]]
    n = f.max() + 1
    _, lab = connected_components(sp.coo_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), (n, n)), directed=False)
    lab = lab[f[:, 0]]
    return g.faces[lab == np.bincount(lab).argmax()]


def paint(img, nrm, mr):
    """В игре остаётся одна картинка: рельеф карты нормалей и блеск золота запекаются в цвет, тёмное осветляется."""
    from scipy.ndimage import gaussian_filter
    a = img.astype(np.float32) / 255
    n = nrm.astype(np.float32) / 127.5 - 1
    dent = np.gradient(gaussian_filter(n[..., 0], SOURCE / 2048), axis=1) - np.gradient(gaussian_filter(n[..., 1], SOURCE / 2048), axis=0)  # складка < 0 < выпуклость
    a *= np.clip(1 + 1.6 * SOURCE / 2048 * dent, .72, 1.25)[..., None]
    metal = np.clip(mr[..., 2:3].astype(np.float32) / 255, 0, 1)
    lum = a.mean(2, keepdims=True)
    a = lum + (a - lum) * 1.12
    a = 1 - (1 - np.clip(a, 0, 1)) ** (1.18 + .15 * metal)
    return (np.clip(a, 0, 1) * 255).astype(np.uint8)


def load(path):
    import trimesh
    g = trimesh.load(path).to_geometry()
    m = g.visual.material
    F = outer(g)
    used, F = np.unique(F, return_inverse=True)
    UV = np.array(g.visual.uv[used])
    UV[:, 1] = 1 - UV[:, 1]
    im = lambda t: np.asarray(t.convert("RGB").resize((SOURCE, SOURCE), Image.LANCZOS))
    return np.array(g.vertices[used]) * [-1, 1, -1], F.reshape(-1, 3), UV, paint(*map(im, (m.baseColorTexture, m.normalTexture, m.metallicRoughnessTexture)))


def raster(UV, faces, size):
    """Точки текстуры внутри граней: (строки, столбцы, номер грани, барицентрические)."""
    out = []
    for i, t in enumerate(UV[faces] * size - .5):
        lo, hi = np.floor(t.min(0)).astype(int) - 1, np.ceil(t.max(0)).astype(int) + 2
        lo, hi = np.maximum(lo, 0), np.minimum(hi, size)
        X, Y = np.meshgrid(np.arange(lo[0], hi[0]), np.arange(lo[1], hi[1]))
        d = np.array([t[1] - t[0], t[2] - t[0]]).T
        det = np.linalg.det(d)
        if abs(det) < 1e-9 or not X.size:
            continue
        b = np.linalg.solve(d, np.stack([X.ravel() - t[0, 0], Y.ravel() - t[0, 1]]))
        w = np.stack([1 - b.sum(0), b[0], b[1]], 1)
        pad = 1.5 / max(np.sqrt(abs(det)), 1e-6)  # чуть за край, чтобы шов не светился
        ok = (w > -pad).all(1)
        out.append((Y.ravel()[ok], X.ravel()[ok], np.full(ok.sum(), i), w[ok]))
    return [np.concatenate(c) for c in zip(*out)]


def dust(V, F, UV, img, count=3000000):
    """Краска модели россыпью точек: место, нормаль, цвет. С неё красится новая развёртка."""
    T = V[F]
    n = np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0])
    area = np.linalg.norm(n, axis=1)
    rng = np.random.default_rng(1)
    pick = rng.choice(len(F), count, p=area / area.sum())
    b = rng.dirichlet((1, 1, 1), count).astype(np.float32)
    uv = np.clip((UV[F[pick]] * b[..., None]).sum(1) * SOURCE, 0, SOURCE - 1).astype(int)
    return (T[pick] * b[..., None]).sum(1), (n / (area[:, None] + 1e-12))[pick], img[uv[:, 1], uv[:, 0]].copy()


def lighter(V, F, faces, rough):
    """Упрощает сетку до faces граней. rough (0..1) — где можно грубее."""
    import bpy
    _, ix, w = np.unique(np.round(V, 6), axis=0, return_index=True, return_inverse=True)
    f = w.ravel()[F]
    f = f[(f[:, 0] != f[:, 1]) & (f[:, 1] != f[:, 2]) & (f[:, 2] != f[:, 0])]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    me = bpy.data.meshes.new("m")
    me.from_pydata(V[ix].tolist(), [], f.tolist())
    o = bpy.data.objects.new("m", me)
    bpy.context.scene.collection.objects.link(o)
    g = o.vertex_groups.new(name="rough")
    for i, r in enumerate(rough[ix]):
        g.add([i], float(r), "REPLACE")
    d = o.modifiers.new("d", "DECIMATE")
    d.ratio, d.vertex_group, d.vertex_group_factor, d.use_collapse_triangulate = faces / len(f), "rough", 1.0, True
    me = o.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    P = np.array([v.co[:] for v in me.vertices])
    me.calc_loop_triangles()
    return P, np.array([t.vertices[:] for t in me.loop_triangles])


def inside(P, V, F):
    """Какие точки P внутри замкнутой сетки: сумма телесных углов."""
    out = np.zeros(len(P))
    T = V[F]
    for i in range(0, len(P), 400):
        a, b, c = (T[None, :, k] - P[i:i + 400, None] for k in range(3))
        la, lb, lc = (np.linalg.norm(v, axis=2) for v in (a, b, c))
        det = np.einsum("ijk,ijk->ij", a, np.cross(b, c))
        out[i:i + 400] = np.arctan2(det, la * lb * lc + (a * b).sum(2) * lc + (b * c).sum(2) * la + (c * a).sum(2) * lb).sum(1)
    return np.abs(out) > np.pi


# ---------------------------------------------------------------- голова
def jaw_share(V, F):
    """Насколько вершина ходит за челюстью: губа, зубы и язык целиком, щёки и подбородок-мешок плавно, волосы и шея стоят."""
    import scipy.sparse as sp
    from scipy.sparse.linalg import spsolve
    _, ix, w = np.unique(np.round(V, 6), axis=0, return_index=True, return_inverse=True)
    w, P = w.ravel(), V[ix]
    f, n = w[F], len(ix)
    y, z, a = P[:, 1], P[:, 2], np.abs(P[:, 0])
    r = P - HINGE
    lift = np.degrees(np.arctan2(r[:, 1], -r[:, 2]))  # угол от сустава: верхние зубы выше 10.5, язык и клыки ниже 9
    hole = (a < .135) & (z < -.25)
    low = (hole & (lift < 9.2) & (y > .36)) | ((y > .36) & (y < .43) & (a < .16) & (z < -.33))
    top = (hole | (z < -.2) & (a < .135)) & (lift > 10.5) | (lift > 26) & (z < -.15) | (z > -.10) | (y < .07) | (a > .31)
    fix = low | top
    e = np.r_[f[:, :2], f[:, 1:], f[:, [2, 0]]]
    e = e[e[:, 0] != e[:, 1]]
    A = sp.coo_matrix((1 / (np.linalg.norm(P[e[:, 0]] - P[e[:, 1]], axis=1) + 1e-4), (e[:, 0], e[:, 1])), (n, n)).tocsr()
    A = A + A.T
    L = (sp.diags(np.asarray(A.sum(1)).ravel()) - A).tocsr()
    u = low.astype(float)
    u[~fix] = spsolve(L[~fix][:, ~fix].tocsc(), -L[~fix][:, fix] @ u[fix])
    return np.clip(u, 0, 1)[w]


def shut(V, W):
    t, ahead, up = SHUT
    c, s = np.cos(np.radians(t)), np.sin(np.radians(t))
    r = V - HINGE
    R = np.c_[r[:, 0], c * r[:, 1] - s * r[:, 2], s * r[:, 1] + c * r[:, 2]] + HINGE + [0, up, -ahead]
    return V + (R - V) * W[:, None]


TWIN = np.array(((.057, .735), (.112, .708), (.158, .617), (.175, .533), (.172, .45), (.112, .435), (.062, .458), (.056, .533)))  # второе ухо с серьгой, (z, y)


def twin(V, F, dust):
    """Tripo поставил за каждым ухом ещё одно: его вершины ложатся ровной заплаткой на волосы, краска берётся с прядей сзади."""
    import scipy.sparse as sp
    from scipy.sparse.linalg import spsolve
    from scipy.spatial import cKDTree

    def spot(P):  # контур выпуклый: точка внутри, когда она с одной стороны от всех его сторон
        q, d = P[:, [2, 1]], np.roll(TWIN, -1, 0) - TWIN
        return np.all([dx * (q[:, 1] - y) - dy * (q[:, 0] - x) < 0 for (x, y), (dx, dy) in zip(TWIN, d)], 0) & (np.abs(P[:, 0]) > .15)
    _, ix, w = np.unique(np.round(V, 6), axis=0, return_index=True, return_inverse=True)
    w, P = w.ravel(), V[ix].copy()
    f = w[F]
    e = np.r_[f[:, :2], f[:, 1:], f[:, [2, 0]]]
    e = e[e[:, 0] != e[:, 1]]
    A = sp.coo_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), (len(ix),) * 2).tocsr()
    A = A + A.T
    L = (sp.diags(np.asarray(A.sum(1)).ravel()) - A).tocsr()
    m = spot(P)
    P[m] = spsolve(L[m][:, m].tocsc(), -(L[m][:, ~m] @ P[~m]))
    box = dust(P[w])
    Q, _, C = box
    m, c = spot(Q), C.astype(int)
    hair = ~m & (c[:, 0] - c[:, 1] < 42) & (c[:, 1] - c[:, 2] > 15) & (Q[:, 1] < .7) & (np.abs(Q[:, 0]) > .15) & (Q[:, 2] > .1)
    C[m] = C[hair][cKDTree(Q[hair]).query(Q[m] + [0, -.02, .11])[1]]
    return P[w], box


def head(path, faces=11500):
    """Голова в своих размерах: открытая форма, грани, доля челюсти, россыпь краски (тоже по открытой форме)."""
    V, F, UV, img = load(path)
    a, y, z = np.abs(V[:, 0]), V[:, 1], V[:, 2]
    fine = smooth(.05, -.12, z) * smooth(.30, .20, a) * smooth(.86, .76, y) * smooth(.12, .30, y)  # лицо и рот
    ring = (np.abs(a - .295) < .05) & (np.abs(y - .505) < .07) & (np.abs(z + .06) < .07)  # серьга
    V, (P, n, C) = twin(V, F, lambda V: dust(V, F, UV, img))
    # поля шляпы снизу Tripo оставил светлыми
    pale = (P[:, 1] > .68) & (n[:, 1] < -.2) & (C.min(1) > 120) & (np.hypot(P[:, 0], P[:, 2] * .9) > .25) & (np.abs(P[:, 0]) > .17)
    C[pale] = (62, 8, 48)
    V, F = lighter(V, F, faces, np.where(y > .74, .5, 1 - .85 * np.maximum(fine, ring)))
    return V, F, jaw_share(V, F), (P, n, C)


def collar(V, F, gone, deep, box, shirt):
    """Место прежней головы: её вершины уходят в точку deep, и вместо дыры остаётся подкладка воротника. Красит её леопардом
    с того же воротника, а ниже shirt — рубашкой. Отдаёт новые вершины, грани и россыпь."""
    from scipy.spatial import cKDTree
    P, n, C = box
    c, size = C.astype(int), np.ptp(V[:, 1]) / 10
    skin = (c[:, 0] - c[:, 1] > 25) & (np.abs(c[:, 1] - c[:, 2] - 17) < 18) & (c[:, 0] - c[:, 2] < 90)
    # остатки прежних щёк и ушей уходят вместе с лицом, последние пятна кожи становятся рубашкой
    at = V[F].mean(1)
    near = (np.abs(at[:, 0]) < 1.95 * size) & (at[:, 1] > shirt - .1 * size) & (at[:, 2] < deep[2] + .8 * size)
    gone = gone | near & (skin[cKDTree(P).query(at, k=9)[1]].mean(1) > .5)
    left = skin & (np.abs(P[:, 0]) < 1.6 * size) & (P[:, 1] < shirt + .5 * size) & (P[:, 1] > shirt - 1.5 * size)
    C[left] = np.where((P[left, 1] < shirt)[:, None], SHIRT, FUR)
    _, w = np.unique(np.round(V, 6), axis=0, return_inverse=True)
    w = w.ravel()
    stay = np.bincount(w[F[~gone]].ravel(), minlength=w.max() + 1) > 0  # уходят те, у кого все грани лишние
    hit = ~stay[w]
    F = F[~hit[F].all(1)]
    lining = hit[F].any(1)
    V = V.copy()
    V[hit] = deep + (V[hit] - deep) * .12
    fur = (c[:, 0] - c[:, 2] > 60) & (c[:, 0] > c[:, 1] + 18) & (c[:, 1] > c[:, 2] + 12) & (np.abs(P - deep).max(1) < 3.4 * size)
    T = V[F[lining]]
    rng = np.random.default_rng(2)
    m = np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0])
    area = np.linalg.norm(m, axis=1)
    pick = rng.choice(len(T), 250000, p=area / area.sum())
    b = rng.dirichlet((1, 1, 1), len(pick))
    Q = (T[pick] * b[..., None]).sum(1)
    k = cKDTree(P[fur]).query(deep + (Q - deep) * 1.6)[1]
    col = C[fur][k] * .72
    col[Q[:, 1] < shirt] = SHIRT
    return V, F, (np.r_[P, Q], np.r_[n, (m / (area[:, None] + 1e-12))[pick]], np.r_[C, col.astype(np.uint8)])


# ---------------------------------------------------------------- веса
def chain(P, pts, half):
    """Доли звеньев цепочки pts: сгиб в каждой точке, плавно на half стадов в обе стороны. Плоскость сгиба — биссектриса."""
    pts = [np.array(p, float) for p in pts]
    out, rest = [], np.ones(len(P))
    for i in range(1, len(pts) - 1):
        n = pts[i + 1] - pts[i]
        n = n / np.linalg.norm(n) + (pts[i] - pts[i - 1]) / np.linalg.norm(pts[i] - pts[i - 1])
        t = smooth(-half[i - 1], half[i - 1], (P - pts[i]) @ (n / np.linalg.norm(n)))
        out.append(rest * (1 - t))
        rest = rest * t
    return out + [rest]


def weights(V):
    x, y, z = V.T
    a = np.abs(x)
    A = np.c_[a, y, z]
    W = {}
    left = np.stack([x < 0, x >= 0])
    edge = np.interp(y, [-6, .3, .8, 2.2, 3.4, 4.2], [4.0, 3.45, 3.15, 2.85, 2.45, 2.3])
    arm = smooth(-.55, .55, a - edge) * (y > -3.4)
    arm = np.where(y < .75, (a - edge > -.15) * (y > -3.4), arm)
    parts = chain(A, [SIDE["Arm"], SIDE["Fore"], SIDE["Hand"], (6.45, -1.6, .65)], (.5, .3))
    hand = parts[2]
    thumb = smooth(.12, -.12, z + .02 + .25 * (a - 5.8)) * smooth(-1.0, -1.3, y)
    fing = smooth(-1.35, -1.75, y) * smooth(6.0, 6.2, a + .2 * (y + 1.5)) * (1 - thumb)
    hem = np.interp(z, [-1, .8, 1.7, 3.5], [-2.93, -2.66, -3.35, -3.7])  # сзади штаны сидят на тазу: нога поднимается, а полы пиджака нет
    leg = smooth(.18, -.18, y - np.where(z > -1.0, hem, -3.75)) * (1 - arm)
    lp = chain(A, [SIDE["Leg"], SIDE["Shin"], SIDE["Foot"], (1.9, -5, .5)], (.22, .14))
    for i, lr in enumerate("LR"):
        s = left[i]
        W["Arm" + lr], W["Fore" + lr] = s * arm * parts[0], s * arm * parts[1]
        W["Hand" + lr] = s * arm * hand * (1 - thumb) * (1 - fing)
        W["Thumb" + lr], W["Fing" + lr] = s * arm * hand * thumb, s * arm * hand * fing
        W["Leg" + lr], W["Shin" + lr], W["Foot" + lr] = (s * leg * p for p in lp)
    rest = (1 - arm) * (1 - leg)
    belly = .85 * np.exp(-((a / 2.3) ** 2 + ((y + 1.6) / 1.35) ** 2)) * smooth(-.4, -2.2, z)
    chest = smooth(-1.9, .7, y)
    W["Belly"] = rest * belly
    W["Chest"] = rest * (1 - belly) * chest
    W["Body"] = rest * (1 - belly) * (1 - chest)
    zero = np.zeros(len(V))
    return np.stack([W.get(k, zero) for k in NAMES], 1).astype(np.float32)


def normals(V, F, weld):
    fn = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
    N = np.zeros((weld.max() + 1, 3))
    for k in range(3):
        np.add.at(N, weld[F[:, k]], fn)
    N = N[weld]
    return N / (np.linalg.norm(N, axis=1, keepdims=True) + 1e-9)


def hump(V):
    """Вторая «шляпа» на загривке ложится на плавный бугор."""
    x, y, z = V.T
    r = np.sqrt((x / 1.35) ** 2 + ((z - .65) / 1.45) ** 2)
    k = (1 - smooth(.55, 1.0, r)) * (y > 3.6)
    top = 4.72 - .10 * x ** 2 - .11 * (z - .2) ** 2
    return np.c_[x, np.where(y > top, y + (top - y) * k, y), z]


def head_weights(V, share):
    """V — закрытая голова в своих размерах."""
    W = np.zeros((len(V), len(NAMES)), np.float32)
    ball = np.exp(-((V[:, 0] / .15) ** 2 + ((V[:, 1] - .27) / .11) ** 2)) * smooth(-.25, -.38, V[:, 2])
    W[:, NAMES.index("Head")] = 1 - share
    W[:, NAMES.index("Jaw")] = share * (1 - ball)
    W[:, NAMES.index("Chin")] = share * ball
    return W


def soften(m, V, F, W, times):
    """Веса расходятся по соседям; вершины, слитые по месту, получают одно и то же."""
    _, weld = np.unique(np.round(V, 4), axis=0, return_inverse=True)
    s = cs.Sculpt({"Body": (0, 0, 0)}, GROUND, 1, 1)
    s.names, s.soft = m.names, times
    W = W / np.maximum(W.sum(1, keepdims=True), 1e-6)
    J = np.argsort(-W, 1)[:, :4]
    J, w4 = s.spread(F, J, np.take_along_axis(W, J, 1), weld.ravel(), np.ones(len(V), bool))
    out = np.zeros_like(W)
    for k in range(4):
        np.add.at(out, (np.arange(len(V)), J[:, k]), w4[:, k])
    return out


def assemble(out, name, m, parts):
    """parts: (вершины, грани, веса, россыпь краски, вершины в осях россыпи, крупность на текстуре). Общая развёртка и одна картинка."""
    import xatlas
    from scipy.ndimage import distance_transform_edt
    from scipy.spatial import cKDTree
    atlas = xatlas.Atlas()
    for V, F, _, _, _, big in parts:
        atlas.add_mesh((V * big).astype(np.float32), F.astype(np.uint32))
    pack, chart = xatlas.PackOptions(), xatlas.ChartOptions()
    pack.resolution, pack.padding, pack.bilinear, pack.max_chart_size = TEXTURE, 4, True, 0
    chart.max_iterations = 2
    atlas.generate(chart, pack)
    img, done = np.zeros((TEXTURE, TEXTURE, 3), np.uint8), np.zeros((TEXTURE, TEXTURE), bool)
    size = max(atlas.width, atlas.height)
    print("развёртка %d×%d, занято %.0f%%" % (atlas.width, atlas.height, atlas.utilization * 100))
    A = []
    for i, (V, F, W, (P, n, C), U, _) in enumerate(parts):
        vm, f, uv = atlas[i]
        uv = uv * [atlas.width, atlas.height] / size
        V, U, W = V[vm], U[vm], W[vm]
        fn = np.cross(U[f[:, 1]] - U[f[:, 0]], U[f[:, 2]] - U[f[:, 0]])
        fn /= np.linalg.norm(fn, axis=1, keepdims=True) + 1e-12
        y, x, t, w = raster(uv, f, TEXTURE)
        Q = (U[f[t]] * w[..., None]).sum(1)
        d, k = cKDTree(P).query(Q, k=6, workers=-1)
        same = np.einsum("ijk,ik->ij", n[k], fn[t])
        near = np.argsort(d + np.where(same > .1, 0, d.mean() * 40), 1)[:, :3]  # изнанка соседней складки не годится
        img[y, x] = C[np.take_along_axis(k, near, 1)].mean(1)
        done[y, x] = True
        A.append((V, f, uv, W))
    ii = distance_transform_edt(~done, return_distances=False, return_indices=True)
    img = img[ii[0], ii[1]]
    base = np.cumsum([0] + [len(a[0]) for a in A])
    V, F = np.concatenate([a[0] for a in A]), np.concatenate([a[1].astype(int) + b for a, b in zip(A, base)])
    UV, W = np.concatenate([a[2] for a in A]), np.concatenate([a[3] for a in A])
    J = np.argsort(-W, 1)[:, :4]
    w4 = np.take_along_axis(W, J, 1)
    group = np.concatenate([np.full(len(a[0]), i) for i, a in enumerate(A)])
    _, weld = np.unique(np.c_[np.round(V, 4), group], axis=0, return_inverse=True)
    save(out, name, m, V, F, UV, J, (w4 / w4.sum(1, keepdims=True)).astype(np.float32), normals(V, F, weld.ravel()), img)


def ogre(src, H, out):
    V, F, UV, img = load(src)
    V[:, 1] -= V[:, 1].min()
    V *= HEIGHT / V[:, 1].max()
    V[:, 1] += GROUND
    P, n, C = dust(V, F, UV, img)
    # белые клочки под мышками
    a, c = np.abs(P[:, 0]), C.astype(int)
    pit = (a > 2.2) & (a < 3.9) & (P[:, 1] > -.8) & (P[:, 1] < 1.7) & (c[:, 1] > c[:, 2] - 25) & (P[:, 2] > -1.2) & (P[:, 2] < 2.6)
    C[pit] = np.median(C[(a > 2.2) & (P[:, 1] < 0) & (P[:, 1] > -1.5) & (c[:, 1] < c[:, 2] - 40)], 0)
    # вторая «шляпа» на загривке: леопард с плеча рядом
    top = (P[:, 1] > 4.2) & (P[:, 2] > -.35) & (P[:, 2] < 1.75) & (a < 1.05)
    from scipy.spatial import cKDTree
    k = cKDTree(P[~top]).query(P[top] + np.c_[np.where(P[top, 0] >= 0, 1.35, -1.35), np.full(top.sum(), -.45), np.full(top.sum(), .25)])[1]
    C[top] = C[~top][k]
    flat, P = hump(V), hump(P)
    h, hf, share, paintbox = H
    closed = shut(h, share)
    top = closed * HEAD_SIZE + HEAD_AT
    # прежнее лицо, шляпа и всё, что оказалось внутри новой головы
    c = V[F].mean(1)
    a = np.abs(c[:, 0])
    face = (c[:, 2] < -.95 - .10 * (c[:, 1] - 3)) & (c[:, 1] + .25 * (c[:, 2] + 2.5) > 1.0) & (a < np.interp(c[:, 1], [1, 2, 3.4, 4], [1.3, 1.75, 1.85, 1.6]))
    flat, F, box = collar(flat, F, face | inside(c, top, hf), np.array([0, 2.2, -.6]), (P, n, C), .9)
    W = soften(M, flat, F, weights(flat), 6)
    assemble(out, "Creep_Ogre", M, [(flat, F, W, box, flat, 1.0), (top, hf, soften(M, top, hf, head_weights(closed, share), 1), paintbox, h, HEAD_SIZE * 1.5)])


def seat_weights(V):
    """V — сидящий в размерах исходника."""
    x, y, z = V.T
    W = {}
    arm = smooth(.17, .24, x) * smooth(.40, .43, y + .35 * (x - .3))
    pts = [((np.array(Seated.bones[k]) - SIT_AT) / SIT_SIZE) for k in ("ArmR", "ForeR", "HandR")] + [np.array((.42, .76, .04))]
    W["ArmR"], W["ForeR"], W["HandR"] = (arm * p for p in chain(V, pts, (.045, .025)))
    shin = smooth(.36, .27, y) * smooth(-.04, -.12, z) * (1 - arm)
    still = smooth(-.20, -.33, x)  # левая рука
    for lr, s in (("L", x < 0), ("R", x >= 0)):
        W["Shin" + lr] = s * shin * (1 - still * (y > .27))
    rest = 1 - sum(W.values())
    chest = smooth(.33, .58, y) * (1 - still)
    belly = .8 * np.exp(-((x / .17) ** 2 + ((y - .44) / .11) ** 2)) * smooth(.02, -.10, z)
    W["Belly"], W["Chest"], W["Body"] = rest * belly, rest * (1 - belly) * chest, rest * (1 - belly) * (1 - chest)
    zero = np.zeros(len(V))
    return np.stack([W.get(k, zero) for k in NAMES], 1).astype(np.float32)


def sit(src, H, out, faces=10000):
    V, F, UV, img = load(src)
    V[:, 1] -= V[:, 1].min()
    paintbox = dust(V, F, UV, img)
    x, y, z = V.T
    hands = (x < -.35) & (y > .18) & (y < .47) & (z > -.18) | (x > .35) & (y > .6)
    V, F = lighter(V, F, faces, np.where((np.abs(x) < .045) & (z < -.05) & (y > .3), .15, np.where(hands, .1, .5 + .5 * (y < .5))))
    h, hf, share, colors = H
    closed = shut(h, share)
    top = closed * HEAD_SIZE + SIT_HEAD
    c = V[F].mean(1)
    a, y, z = np.abs(c[:, 0]), c[:, 1], c[:, 2]
    face = (y > .795) & (a < .16) & (z < .13) | (y > .60) & (a < .145) & (z < .03) | (y > .66) & (a < .19) & (z < np.where((a < .165) & (y < .77), .11, .05))  # лицо, подбородок, уши с серьгами
    V, F, paintbox = collar(V, F, face | inside(c * SIT_SIZE + SIT_AT, top, hf), np.array([0, .72, .05]), paintbox, .62)
    W = soften(Seated, V, F, seat_weights(V), 3)
    assemble(out, "Creep_OgreSit", Seated, [(V * SIT_SIZE + SIT_AT, F, W, paintbox, V, 1.0),
                                            (top, hf, soften(Seated, top, hf, head_weights(closed, share), 1), colors, h, HEAD_SIZE * 1.5)])


def cane(src, out):
    """Трость: стержень вдоль Y, череп сверху, начало координат — рукоять под черепом."""
    V, F, UV, img = load(src)
    V[:, 1] -= V[:, 1].min()
    low, high = .10, .47  # между ними гладкий стержень: тянем только его
    V[:, 1] = np.where(V[:, 1] < low, V[:, 1], np.where(V[:, 1] > high, V[:, 1] + (high - low) * (CANE_STRETCH - 1), low + (V[:, 1] - low) * CANE_STRETCH))
    V *= CANE_LEN / V[:, 1].max()
    shaft = V[V[:, 1] < CANE_LEN * .3]
    V[:, 0] -= (shaft[:, 0].min() + shaft[:, 0].max()) / 2
    V[:, 2] -= (shaft[:, 2].min() + shaft[:, 2].max()) / 2
    r = (shaft[:, 0].max() - shaft[:, 0].min()) / 2
    V[:, 1] -= CANE_LEN / 2
    _, weld = np.unique(np.round(V, 4), axis=0, return_inverse=True)

    class One:
        names, bones, limbs, up = ["Body"], {"Body": (0, 0, 0)}, [], {}
    J, W = np.zeros((len(V), 4), int), np.tile(np.array([1, 0, 0, 0], np.float32), (len(V), 1))
    save(out, "Creep_OgreCane", One, V, F, UV, J, W, normals(V, F, weld.ravel()), np.asarray(Image.fromarray(img).resize((TEXTURE, TEXTURE), Image.LANCZOS)))
    print("радиус стержня %.2f" % r)


def save(out, name, m, V, F, UV, J, W, N, img):
    lo, hi = V.min(0), V.max(0)
    os.makedirs(os.path.join(out, name), exist_ok=True)
    cs.write_glb(os.path.join(out, name, "model.glb"), m, V, F, N, UV, J, W, img)
    print("%-15s %5d треуг., %.2f × %.2f × %.2f" % (name, len(F), *(hi - lo)))
    cs.write_shapes({name: (hi - lo, (hi + lo) / 2)})


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    for a in ("ogre", "head", "sit", "cane"):
        ap.add_argument(a)
    ap.add_argument("--out", required=True)
    ap.add_argument("--only", default="ogre,sit,cane")
    a = ap.parse_args()
    H = head(a.head)
    for name, make in (("ogre", lambda: ogre(a.ogre, H, a.out)), ("sit", lambda: sit(a.sit, H, a.out)), ("cane", lambda: cane(a.cane, a.out))):
        if name in a.only:
            make()
