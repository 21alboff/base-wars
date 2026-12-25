"""Готовит огра-щёголя из модели Tripo: чистит форму, прорезает рот, ставит скелет и веса; отдельно трость.

    python3 tools/hdcloud/ogre_rig.py ОГР.glb ТРОСТЬ.glb --out ПАПКА
    python3 tools/hdcloud/hdcloud.py upload tools/hdcloud/creeps.json --out ПАПКА --only Creep_Ogre,Creep_OgreCane

Нужны numpy, scipy, trimesh, pygltflib, Pillow.

Исходник: перед +Z, верх +Y, поза A. Рост приводится к 10 стадам, начало координат — середина детали Body, земля на -5.
Оси существа: перед -Z, правый бок +X. Суставы (BONES) — те же, что в src/client/OgrePose.lua и tools/hdcloud/ogre_motion.py.
"""
import argparse, os, sys

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import creep_sculpt as cs  # noqa: E402

HEIGHT, GROUND, TEXTURE = 10.0, -5.0, 2048
smooth = cs.step

# у парных костей — правая сторона
MID = {"Body": (0, 0, 0), "Chest": (0, -1.2, .8), "Belly": (0, -.8, -.4), "Head": (0, 2.3, -1.1), "Jaw": (0, 2.55, -1.95), "Chin": (0, 1.75, -2.7)}
SIDE = {"Arm": (2.8, 2.4, .6), "Fore": (4.35, .95, .65), "Hand": (5.75, -.55, .65), "Fing": (6.62, -1.5, .7), "Thumb": (5.8, -1.2, -.1),
        "Leg": (1.75, -2.9, .5), "Shin": (1.85, -3.65, .35), "Foot": (1.9, -4.35, .5)}
UP = {"Chest": "Body", "Belly": "Body", "Head": "Chest", "Jaw": "Head", "Chin": "Jaw", "Arm": "Chest", "Fore": "Arm", "Hand": "Fore",
      "Fing": "Hand", "Thumb": "Hand", "Leg": "Body", "Shin": "Leg", "Foot": "Shin"}
BONES, PARENT = dict(MID), {k: UP[k] for k in MID if k in UP}
for lr, s in (("L", -1), ("R", 1)):
    for k, (x, y, z) in SIDE.items():
        BONES[k + lr] = (s * x, y, z)
        PARENT[k + lr] = UP[k] + (lr if UP[k] in SIDE else "")
NAMES = list(BONES)

# линия рта: высота по |x|. Нижние клыки торчат поверх верхней губы, поэтому линия обходит их сверху
CORNER = 1.02
LIP = np.array([(0, 2.665), (.28, 2.645), (.37, 2.67), (.50, 2.84), (.60, 2.895), (.70, 2.80), (.80, 2.58), (.92, 2.47), (1.02, 2.42)])
CANE_LEN, CANE_STRETCH = 6.2, 2.5  # длина трости в стадах; во сколько раз вытянут её стержень


def lip(x):
    return np.interp(np.abs(x), LIP[:, 0], LIP[:, 1])


class M:  # то, что нужно cs.write_glb
    names, bones, limbs, up = NAMES, BONES, [], PARENT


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


def load(path):
    import trimesh
    g = trimesh.load(path).to_geometry()
    m = g.visual.material
    F = outer(g)
    used, F = np.unique(F, return_inverse=True)
    UV = np.array(g.visual.uv[used])
    UV[:, 1] = 1 - UV[:, 1]
    V = np.array(g.vertices[used])
    im = lambda t: np.asarray(t.convert("RGB").resize((TEXTURE, TEXTURE), Image.LANCZOS))
    return V, F.reshape(-1, 3), UV, im(m.baseColorTexture), im(m.normalTexture), im(m.metallicRoughnessTexture)


def paint(img, nrm, mr):
    """В игре остаётся одна картинка: рельеф карты нормалей и блеск золота запекаются в цвет, тёмное осветляется."""
    from scipy.ndimage import gaussian_filter
    a = img.astype(np.float32) / 255
    n = nrm.astype(np.float32) / 127.5 - 1
    dent = np.gradient(gaussian_filter(n[..., 0], 1), axis=1) - np.gradient(gaussian_filter(n[..., 1], 1), axis=0)  # складка < 0 < выпуклость
    a *= np.clip(1 + 1.6 * dent, .72, 1.25)[..., None]
    metal = np.clip(mr[..., 2:3].astype(np.float32) / 255, 0, 1)
    lum = a.mean(2, keepdims=True)
    a = lum + (a - lum) * 1.12
    a = 1 - (1 - np.clip(a, 0, 1)) ** (1.18 + .15 * metal)
    return (np.clip(a, 0, 1) * 255).astype(np.uint8)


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


def stamp(img, V, F, UV, bad, shift):
    """Закрашивает грани bad тем, что нарисовано на модели в точке, сдвинутой на shift."""
    from scipy.spatial import cKDTree
    good = np.where(~bad)[0]
    T = V[F[good]]
    area = np.linalg.norm(np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0]), axis=1)
    rng = np.random.default_rng(1)
    pick = rng.choice(len(good), 900000, p=area / area.sum())
    b = rng.dirichlet((1, 1, 1), len(pick)).astype(np.float32)
    P = (T[pick] * b[..., None]).sum(1)
    uv = np.clip((UV[F[good[pick]]] * b[..., None]).sum(1) * TEXTURE, 0, TEXTURE - 1).astype(int)
    faces = F[bad]
    y, x, i, w = raster(UV, faces, TEXTURE)
    Q = (V[faces[i]] * w[..., None]).sum(1)
    _, k = cKDTree(P).query(Q + shift(Q), workers=-1)
    src = img.copy()
    img[y, x] = src[uv[k, 1], uv[k, 0]]


def clean(V, F, UV, img):
    """Убирает вторую «шляпу» на загривке и серые пятна под мышками."""
    c = V[F].mean(1)
    hump = (c[:, 1] > 4.2) & (c[:, 2] > -.35) & (c[:, 2] < 1.75) & (np.abs(c[:, 0]) < 1.05)
    stamp(img, V, F, UV, hump, lambda Q: np.c_[np.where(Q[:, 0] >= 0, 1.35, -1.35), np.full(len(Q), -.45), Q[:, 2] * 0 + .25])
    # бугор ложится на плавный загривок
    x, y, z = V.T
    r = np.sqrt((x / 1.35) ** 2 + ((z - .65) / 1.45) ** 2)
    k = (1 - smooth(.55, 1.0, r)) * (y > 3.6)
    top = 4.72 - .10 * x ** 2 - .11 * (z - .2) ** 2
    V[:, 1] = np.where(y > top, y + (top - y) * k, y)
    pit = np.zeros(len(F), bool)
    uv = (UV[F].mean(1) * TEXTURE).astype(int).clip(0, TEXTURE - 1)
    col = img[uv[:, 1], uv[:, 0]].astype(int)
    gray = (col.max(1) - col.min(1) < 34) & (col.mean(1) > 70)
    pit = gray & (np.abs(c[:, 0]) > 2.3) & (np.abs(c[:, 0]) < 4) & (c[:, 1] > -.6) & (c[:, 1] < 1.6)
    print("загривок", hump.sum(), "подмышки", pit.sum())
    if pit.any():
        stamp(img, V, F, UV, pit, lambda Q: np.c_[Q[:, 0] * 0, np.full(len(Q), -1.0), Q[:, 0] * 0 - .5])


def refine(V, UV, F, sel):
    """Делит выбранные грани на четыре."""
    V, UV, made = V.tolist(), UV.tolist(), {}

    def mid(a, b):
        k = (min(a, b), max(a, b))
        if k not in made:
            made[k] = len(V)
            V.append([(p + q) / 2 for p, q in zip(V[a], V[b])])
            UV.append([(p + q) / 2 for p, q in zip(UV[a], UV[b])])
        return made[k]
    out = []
    edges = set()
    P = np.round(np.array(V), 5)
    key = lambda a, b: tuple(sorted((tuple(P[a]), tuple(P[b]))))
    for t in F[sel]:
        for i in range(3):
            edges.add(key(t[i], t[(i + 1) % 3]))
    for t, s in zip(F.tolist(), sel):
        a, b, c = t
        if s:
            x, y, z = mid(a, b), mid(b, c), mid(c, a)
            out += [[a, x, z], [x, b, y], [z, y, c], [x, y, z]]
            continue
        cut = [key(t[i], t[(i + 1) % 3]) in edges for i in range(3)]  # сосед делится: без щели на границе
        poly = []
        for i in range(3):
            poly.append(t[i])
            if cut[i]:
                poly.append(mid(t[i], t[(i + 1) % 3]))
        if len(poly) == 4:
            i = next(j for j in range(4) if poly[j] not in t)
            poly = poly[i:] + poly[:i]
        elif len(poly) == 5:
            i = next(j for j in range(5) if poly[j] not in t)
            poly = poly[i:] + poly[:i]
        out += [[poly[0], poly[j], poly[j + 1]] for j in range(1, len(poly) - 1)]
    return np.array(V), np.array(UV), np.array(out)


def cut(V, UV, F):
    """Разрезает лицо по линии рта; нижняя губа получает свои вершины."""
    face = lambda i: V[i][2] < -2.7 and abs(V[i][0]) < CORNER
    V, UV = V.tolist(), UV.tolist()
    h = [y - float(lip(x)) for x, y, _ in V]
    line, made = [False] * len(V), {}

    def on(a, b):
        k = (min(a, b), max(a, b))
        if k not in made:
            p, q, lo, hi = np.array(V[a]), np.array(V[b]), 0.0, 1.0
            for _ in range(24):
                m = (lo + hi) / 2
                r = p + (q - p) * m
                lo, hi = (m, hi) if (r[1] - lip(r[0]) > 0) == (h[a] > 0) else (lo, m)
            V.append((p + (q - p) * lo).tolist())
            UV.append((np.array(UV[a]) + (np.array(UV[b]) - np.array(UV[a])) * lo).tolist())
            h.append(0.0)
            line.append(True)
            made[k] = len(V) - 1
        return made[k]
    out, low = [], []
    for t in F.tolist():
        up = [h[i] > 0 for i in t]
        if not all(face(i) for i in t):
            out.append(t)
            low.append(False)
        elif all(up) or not any(up):
            out.append(t)
            low.append(not up[0])
        else:
            i = next(i for i in range(3) if up[i] != up[i - 1] and up[i] != up[i - 2])
            a, b, c = t[i], t[(i + 1) % 3], t[(i + 2) % 3]
            p, q = on(a, b), on(a, c)
            out += [[a, p, q], [p, b, c], [p, c, q]]
            low += [not up[i], up[i], up[i]]
    V, UV, line, F, low = np.array(V), np.array(UV), np.array(line), np.array(out), np.array(low)
    edge = np.where(line)[0]
    twin = np.arange(len(V))
    twin[edge] = len(V) + np.arange(len(edge))
    F[low] = twin[F[low]]
    under = np.r_[np.zeros(len(V), bool), np.ones(len(edge), bool)]
    return np.r_[V, V[edge]], np.r_[UV, UV[edge]], F, under, edge


def mouth(P, spot):
    """Рот изнутри: нёбо и дно сходятся у сустава челюсти, поэтому насквозь ничего не видно; в них ряды тупых зубов."""
    P = P[np.argsort(P[:, 0])]
    P = P[np.r_[True, np.diff(P[:, 0]) > .012]]
    n, rings = len(P), 6
    V, F, UV, jaw = [], [], [], []

    def add(v, f, color, low):
        F.append(np.array(f) + sum(map(len, V)))
        V.append(np.array(v, float))
        UV.append(np.tile(spot[color], (len(v), 1)))
        jaw.append(np.full(len(v), low))
    for low in (False, True):
        q = []
        for r in range(rings):
            t = r / (rings - 1)
            y = P[:, 1] * (1 - t) + 2.55 * t + (-.22 if low else .20) * np.sin(np.pi * min(1, t * 1.25)) * smooth(1.0, .6, np.abs(P[:, 0]))
            if r == 0:  # край заходит под губу, чтобы не было щели
                y = y + (-.05 if low else .05)
            q.append(np.c_[P[:, 0] * (1 - .35 * t), y, P[:, 2] * (1 - t) - 2.0 * t + (.05 if r == 0 else 0)])
        a = np.concatenate([r * n + np.arange(n - 1) for r in range(rings - 1)])
        f = np.r_[np.c_[a, a + 1, a + n], np.c_[a + 1, a + n + 1, a + n]]
        q = np.concatenate(q)
        ny = np.cross(q[f[:, 1]] - q[f[:, 0]], q[f[:, 2]] - q[f[:, 0]])[:, 1].sum()
        add(q, f if (ny > 0) == low else f[:, ::-1], "tongue" if low else "palate", low)
        for x in ((-.30, -.10, .10, .30) if low else (-.36, -.12, .12, .36)):
            y, z = np.interp(x, P[:, 0], P[:, 1]), np.interp(x, P[:, 0], P[:, 2]) + (.10 if low else .20)
            w, tall, s = .105, .20 if low else .24, 1 if low else -1
            y0 = (y - .09 if low else y + .09)
            box = [(x + a * w * k, y0 + s * tall * b, z + d * k) for b, k in ((0, 1), (1, .72)) for a, d in ((-1, 0), (1, 0), (1, .14), (-1, .14))]
            f = [(0, 1, 5), (0, 5, 4), (1, 2, 6), (1, 6, 5), (2, 3, 7), (2, 7, 6), (3, 0, 4), (3, 4, 7), (4, 5, 6), (4, 6, 7)]
            v = np.array(box)
            g = np.array(f)
            vol = np.einsum("ij,ij->i", v[g[:, 0]] - v.mean(0), np.cross(v[g[:, 1]] - v[g[:, 0]], v[g[:, 2]] - v[g[:, 0]])).sum()
            add(box, g if vol > 0 else g[:, ::-1], "tooth", low)
    return np.concatenate(V), np.concatenate(F), np.concatenate(UV), np.concatenate(jaw)


def open_by(V):  # насколько точка уходит за челюстью: уголки рта стоят
    return smooth(CORNER, .72, np.abs(V[:, 0]))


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


def weights(V, under):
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
    head = smooth(-.75, -1.45, z + .10 * (y - 3)) * smooth(.75, 1.35, y + .25 * (z + 2.5)) * smooth(2.35, 1.75, np.where(y < 2, a, a * .8))
    face = smooth(-2.0, -2.7, z)
    below = np.where(under, 1.0, (y < lip(x) - 1e-6) * 1.0)
    jaw = below * face * np.where(y > 2.3, open_by(V), 1) * smooth(1.55, 1.1, a) * smooth(.8, 1.5, y)
    chin = np.exp(-((a / 1.15) ** 2 + ((y - 1.55) / .62) ** 2)) * face
    W["Jaw"], W["Chin"] = rest * head * jaw * (1 - chin), rest * head * jaw * chin
    W["Head"] = rest * head * (1 - jaw)
    rest = rest * (1 - head)
    belly = .85 * np.exp(-((a / 2.3) ** 2 + ((y + 1.6) / 1.35) ** 2)) * smooth(-.4, -2.2, z)
    chest = smooth(-1.9, .7, y)
    W["Belly"] = rest * belly
    W["Chest"] = rest * (1 - belly) * chest
    W["Body"] = rest * (1 - belly) * (1 - chest)
    return np.stack([W[k] for k in NAMES], 1).astype(np.float32)


def normals(V, F, weld):
    fn = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
    N = np.zeros((weld.max() + 1, 3))
    for k in range(3):
        np.add.at(N, weld[F[:, k]], fn)
    N = N[weld]
    return N / (np.linalg.norm(N, axis=1, keepdims=True) + 1e-9)


def ogre(src, out):
    from scipy.ndimage import distance_transform_edt
    V, F, UV, img, nrm, mr = load(src)
    V = V * [-1, 1, -1]
    V[:, 1] -= V[:, 1].min()
    V *= HEIGHT / V[:, 1].max()
    V[:, 1] += GROUND
    img = paint(img, nrm, mr)
    clean(V, F, UV, img)
    # три краски рта на свободном от развёртки месте
    y, x, _, _ = raster(UV, F, TEXTURE)
    free = np.ones((TEXTURE, TEXTURE), bool)
    free[y, x] = False
    spot = {}
    for name, color in {"palate": (74, 26, 32), "tongue": (150, 62, 70), "tooth": (232, 214, 172)}.items():
        far = distance_transform_edt(np.pad(free, 1))[1:-1, 1:-1]
        r, c = np.unravel_index(far.argmax(), far.shape)
        assert far[r, c] > 9, "на текстуре нет свободного места"
        img[r - 7:r + 8, c - 7:c + 8] = color
        free[r - 9:r + 10, c - 9:c + 10] = False
        spot[name] = ((c + .5) / TEXTURE, (r + .5) / TEXTURE)
    for _ in range(2):
        c = V[F].mean(1)
        V, UV, F = refine(V, UV, F, (np.abs(c[:, 0]) < 1.15) & (np.abs(c[:, 1] - 2.62) < .42) & (c[:, 2] < -2.8))
    V, UV, F, under, edge = cut(V, UV, F)
    n = len(V)
    _, weld = np.unique(np.c_[np.round(V, 4), under], axis=0, return_inverse=True)
    weld = weld.ravel()
    full = weights(V, under)
    full /= np.maximum(full.sum(1, keepdims=True), 1e-6)
    m = cs.Sculpt({"Body": (0, 0, 0)}, GROUND, 1, 1)
    m.names, m.soft = NAMES, 6
    J = np.argsort(-full, 1)[:, :4]
    J, w4 = m.spread(F, J, np.take_along_axis(full, J, 1), weld, np.ones(n, bool))
    W = np.zeros((n, len(NAMES)))
    for k in range(4):
        np.add.at(W, (np.arange(n), J[:, k]), w4[:, k])
    hd, jw = NAMES.index("Head"), NAMES.index("Jaw")
    rim = np.r_[edge, np.where(under)[0]]
    W[rim] = 0
    W[rim, jw] = under[rim] * open_by(V[rim])
    W[rim, hd] = 1 - W[rim, jw]
    Q, G, quv, low = mouth(V[edge], spot)
    Wq = np.zeros((len(Q), len(NAMES)))
    Wq[:, jw] = low * open_by(Q)
    Wq[:, hd] = 1 - Wq[:, jw]
    weld = np.r_[weld, weld.max() + 1 + np.arange(len(Q))]
    V, UV, F, W = np.r_[V, Q], np.r_[UV, quv], np.r_[F, G + n], np.r_[W, Wq]
    J = np.argsort(-W, 1)[:, :4]
    w4 = np.take_along_axis(W, J, 1)
    w4 = (w4 / w4.sum(1, keepdims=True)).astype(np.float32)
    F = F[np.linalg.norm(np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]]), axis=1) > 1e-9]
    save(out, "Creep_Ogre", M, V, F, UV, J, w4, normals(V, F, weld), img)


def cane(src, out):
    """Трость: стержень вдоль Y, череп сверху, начало координат — рукоять под черепом."""
    V, F, UV, img, nrm, mr = load(src)
    V = V * [-1, 1, -1]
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
    save(out, "Creep_OgreCane", One, V, F, UV, J, W, normals(V, F, weld.ravel()), paint(img, nrm, mr))
    print("радиус стержня %.2f" % r)


def save(out, name, m, V, F, UV, J, W, N, img):
    lo, hi = V.min(0), V.max(0)
    os.makedirs(os.path.join(out, name), exist_ok=True)
    cs.write_glb(os.path.join(out, name, "model.glb"), m, V, F, N, UV, J, W, img)
    print("%-15s %5d треуг., %.2f × %.2f × %.2f" % (name, len(F), *(hi - lo)))
    cs.write_shapes({name: (hi - lo, (hi + lo) / 2)})


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("ogre")
    ap.add_argument("cane")
    ap.add_argument("--out", required=True)
    a = ap.parse_args()
    ogre(a.ogre, a.out)
    cane(a.cane, a.out)
