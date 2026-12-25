"""Набор для элиты и гигантов поздних волн: готовый боец со скелетом (hdcloud/rigs) плюс доспехи, шипы, свечение.

Рецепты самих бойцов лежат в elite_units.py, здесь только инструменты. Meshy и кредиты не нужны.
Нужны numpy, Pillow, pygltflib.

Модель на выходе устроена как у обычного бойца: один меш, одна текстура, один скелет с теми же именами костей,
поэтому её двигает тот же src/shared/UnitSkeleton.lua. Каждая накладка целиком держится за одну кость и не гнётся.
Оси как у исходных .glb: перед +Z, верх +Y, правая рука бойца в -X.
"""
import io, os, sys

import numpy as np
from PIL import Image
from pygltflib import (GLTF2, Accessor, Asset, Attributes, Buffer, BufferView, Image as GImage, Material, Mesh, Node,
                       PbrMetallicRoughness, Primitive, Sampler, Scene, Skin, Texture, TextureInfo)

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tests", "preview"))
from rigpose import acc, local  # noqa: E402

TEX = 2048
BODY = 1792  # исходная текстура занимает квадрат BODY, справа столбец клеток с материалами накладок
CELL = TEX - BODY
rng = np.random.default_rng(7)


def vec(*a):
    return np.array(a, float)


def unit(a):
    a = np.asarray(a, float)
    return a / max(np.linalg.norm(a), 1e-9)


def hexc(s):
    return np.array([int(s[i:i + 2], 16) for i in (0, 2, 4)], float) / 255


def frame(axis, front=(0, 0, 1)):
    """Матрица, у которой Y смотрит вдоль axis, а Z как можно ближе к front."""
    y = unit(axis)
    z = np.asarray(front, float) - y * (np.asarray(front, float) @ y)
    if np.linalg.norm(z) < 1e-3:
        z = np.cross(y, [1, 0, 0])
    z = unit(z)
    return np.stack([np.cross(y, z), y, z], 1)


# ---------------------------------------------------------------- материалы накладок

def noise(n, cells, seed):
    r = np.random.default_rng(seed)
    g = Image.fromarray((r.random((cells, cells)) * 255).astype(np.uint8)).resize((n, n), Image.BICUBIC)
    return np.asarray(g, float) / 255


def tile(kind, col, seed):
    """Клетка 256×256. Верх клетки — кончик или край накладки (светлее), низ — основание (темнее)."""
    n = CELL
    c = hexc(col)
    y = np.linspace(0, 1, n)[:, None] * np.ones((1, n))
    big, small = noise(n, 6, seed), noise(n, 40, seed + 1)
    if kind == "glow":
        k = 0.8 + 0.35 * big
        out = c * k[..., None] + (1 - c) * np.clip(0.75 - 1.6 * np.abs(y - 0.35), 0, 1)[..., None] * 0.7
        return np.clip(out, 0, 1)
    shade = 1.25 - 0.75 * y + 0.22 * (big - 0.5)
    if kind == "metal":
        streak = noise(n, 90, seed + 2) * 0.5 + np.repeat(np.random.default_rng(seed).random((1, n)), n, 0) * 0.5
        shade += 0.18 * (streak - 0.5) + 0.3 * np.exp(-((y - 0.06) / 0.05) ** 2)
        r = np.random.default_rng(seed + 9)
        for _ in range(26):  # зазубрины и царапины
            x0, y0, L, a = r.integers(0, n), r.integers(0, n), r.integers(8, 34), r.uniform(-0.7, 0.7)
            t = np.arange(L)
            xs, ys = (x0 + t).astype(int) % n, np.clip(y0 + t * a, 0, n - 2).astype(int)
            shade[ys, xs] += 0.28
            shade[ys + 1, xs] -= 0.2
    elif kind == "bone":
        shade += 0.22 * (small - 0.5) - 0.25 * (np.sin(y * 60 + big * 5) > 0.86)
    elif kind == "cloth":
        x = np.linspace(0, 1, n)[None, :] * np.ones((n, 1))
        shade += 0.2 * np.sin(x * 38 + big * 6) + 0.08 * (small - 0.5)
    elif kind == "wood":
        x = np.linspace(0, 1, n)[None, :] * np.ones((n, 1))
        shade += 0.14 * np.sin(x * 70 + big * 9) + 0.1 * (small - 0.5)
    out = c * shade[..., None]
    cold = np.clip(0.8 - shade, 0, 1)[..., None]
    return np.clip(out + cold * np.array([-0.02, 0.0, 0.05]), 0, 1)


# ---------------------------------------------------------------- накладки

class Kit:
    def __init__(self, src, mats, seed=1):
        if isinstance(src, dict):  # тело, вылепленное кодом (giant_sculpt.body)
            self.P, self.N, self.UV, self.T, self.W = (src[k].copy() for k in ("P", "N", "UV", "T", "W"))
            self.names, self.head, self.parent = list(src["names"]), dict(src["head"]), dict(src["parent"])
            self.tex = np.asarray(Image.fromarray(src["tex"]).resize((BODY, BODY), Image.LANCZOS), float) / 255
        else:
            self.load(src)
        self.old_h = np.ptp(self.P[:, 1])
        self.mats = list(mats)
        self.tall = min(CELL, TEX // max(len(mats), 1))  # высота клетки: материалов бывает больше восьми
        self.cells = [tile(kind, col, seed * 31 + i * 7) for i, (kind, col) in enumerate(mats.values())]
        self.extra = []  # (P, N, UV, T, кость)

    def load(self, src):
        g = GLTF2().load(src)
        pr = g.meshes[0].primitives[0]
        A = pr.attributes
        self.P = acc(g, A.POSITION).copy()
        self.N = acc(g, A.NORMAL).copy()
        self.UV = acc(g, A.TEXCOORD_0).copy()
        self.T = acc(g, pr.indices).reshape(-1, 3)
        bv = g.bufferViews[g.images[0].bufferView]
        o = bv.byteOffset or 0
        im = Image.open(io.BytesIO(g.binary_blob()[o:o + bv.byteLength])).convert("RGB")
        self.tex = np.asarray(im.resize((BODY, BODY), Image.LANCZOS), float) / 255
        self.names, self.head, self.parent = [], {}, {}
        if g.skins:
            up = {c: i for i, n in enumerate(g.nodes) for c in (n.children or [])}

            def world(i):
                M = local(g.nodes[i])
                while i in up:
                    i = up[i]
                    M = local(g.nodes[i]) @ M
                return M
            js = g.skins[0].joints
            self.names = [g.nodes[j].name for j in js]
            for j in js:
                self.head[g.nodes[j].name] = world(j)[:3, 3]
                self.parent[g.nodes[j].name] = g.nodes[up[j]].name if up.get(j) in js else None
            J, W = acc(g, A.JOINTS_0), acc(g, A.WEIGHTS_0)
            self.W = np.zeros((len(self.P), len(js)))
            for k in range(4):
                self.W[np.arange(len(self.P)), J[:, k]] += W[:, k]
            self.W /= self.W.sum(1, keepdims=True)

    def adopt(self, src, bones, under, scale, move, share=0.36):
        """Пересаживает с модели src часть бойца (всадника): вершины костей bones, их рисунок и сами кости. under — кость,
        на которой он сидит. scale и move переводят его в размер и место этого тела. share — доля текстуры под его рисунок."""
        o = Kit(src, {})
        k = [o.names.index(b) for b in bones]
        own = np.isin(o.W.argmax(1), k)
        T = o.T[own[o.T].all(1)]
        used, T = np.unique(T, return_inverse=True)
        n, m = len(self.P), len(self.names)
        W = o.W[used][:, k]
        self.T = np.r_[self.T, T.reshape(-1, 3) + n]
        self.P = np.r_[self.P, o.P[used] * scale + move]
        self.N = np.r_[self.N, o.N[used]]
        self.W = np.block([[self.W, np.zeros((n, len(k)))], [np.zeros((len(used), m)), W / W.sum(1, keepdims=True)]])
        cut = round(BODY * (1 - share))
        shrink = lambda t, h: np.asarray(Image.fromarray((t * 255).round().astype(np.uint8)).resize((BODY, h), Image.LANCZOS), float) / 255
        self.tex = np.r_[shrink(self.tex, cut), shrink(o.tex, BODY - cut)]
        self.UV = np.r_[self.UV * [1, cut / BODY], o.UV[used] * [1, 1 - cut / BODY] + [0, cut / BODY]]
        for b in bones:
            self.names.append(b)
            self.head[b] = o.head[b] * scale + move
            self.parent[b] = o.parent[b] if o.parent[b] in bones else under
        return o

    # ---- тело

    def dom(self, *bones):
        """Вес вершин у перечисленных костей."""
        return self.W[:, [self.names.index(b) for b in bones]].sum(1)

    def near(self, p, bone=None):
        """Ближайшая к p точка тела (bone — только среди вершин этой кости): к ней крепится накладка."""
        Q = self.P if bone is None else self.P[self.dom(bone) > 0.5]
        return Q[np.linalg.norm(Q - vec(*p), axis=1).argmin()].copy()

    def far(self, d, bone):
        """Крайняя точка кости вдоль d: остриё копья, дульный срез."""
        Q = self.P[self.dom(bone) > 0.5]
        t = Q @ unit(d)
        return Q[t > t.max() - 0.02].mean(0)

    def grow(self, scales):
        """Меняет пропорции: scales = {кость: (x, y, z)} — растягивает часть тела вокруг её сустава, дети едут следом."""
        new, order, done = {}, [], set()
        while len(order) < len(self.names):
            for n in self.names:
                if n not in done and (self.parent[n] is None or self.parent[n] in done):
                    order.append(n)
                    done.add(n)
        S = {n: np.array(scales.get(n, (1, 1, 1)), float) for n in self.names}
        out = np.zeros_like(self.P)
        for n in order:
            p = self.parent[n]
            new[n] = self.head[n].copy() if p is None else new[p] + S[p] * (self.head[n] - self.head[p])
            out += self.W[:, [self.names.index(n)]] * (new[n] + S[n] * (self.P - self.head[n]))
        self.P, self.head = out, new
        self.normals()

    def normals(self):
        """Нормали тела заново: вершины, разрезанные швом развёртки, делят одну нормаль."""
        a, b, c = (self.P[self.T[:, i]] for i in range(3))
        f = np.cross(b - a, c - a)
        _, w = np.unique(np.round(self.P, 5), axis=0, return_inverse=True)
        w = w.ravel()
        acc_ = np.zeros((w.max() + 1, 3))
        for i in range(3):
            np.add.at(acc_, w[self.T[:, i]], f)
        n = acc_[w]
        self.N = n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)

    def where(self):
        """Карты текстуры: место точки тела (H×W×3) и маска занятых точек. Для рисунка по форме."""
        pos = np.zeros((BODY, BODY, 3))
        hit = np.zeros((BODY, BODY), bool)
        uv = self.UV * BODY
        for t in self.T:
            q, p = uv[t], self.P[t]
            lo, hi = np.floor(q.min(0)).astype(int) - 1, np.ceil(q.max(0)).astype(int) + 1
            lo, hi = np.clip(lo, 0, BODY - 1), np.clip(hi, 1, BODY)
            xs, ys = np.meshgrid(np.arange(lo[0], hi[0]) + 0.5, np.arange(lo[1], hi[1]) + 0.5)
            d = (q[1, 1] - q[2, 1]) * (q[0, 0] - q[2, 0]) + (q[2, 0] - q[1, 0]) * (q[0, 1] - q[2, 1])
            if abs(d) < 1e-9 or xs.size == 0:
                continue
            u = ((q[1, 1] - q[2, 1]) * (xs - q[2, 0]) + (q[2, 0] - q[1, 0]) * (ys - q[2, 1])) / d
            v = ((q[2, 1] - q[0, 1]) * (xs - q[2, 0]) + (q[0, 0] - q[2, 0]) * (ys - q[2, 1])) / d
            m = (u > -0.05) & (v > -0.05) & (u + v < 1.05)
            iy, ix = ys[m].astype(int), xs[m].astype(int)
            pos[iy, ix] = u[m][:, None] * p[0] + v[m][:, None] * p[1] + (1 - u - v)[m][:, None] * p[2]
            hit[iy, ix] = True
        return pos, hit

    def recolor(self, fn):
        """fn(h, s, v, rgb) -> rgb: перекраска текстуры тела. Тон 0..1."""
        rgb = self.tex
        mx, mn = rgb.max(2), rgb.min(2)
        d = np.maximum(mx - mn, 1e-6)
        r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
        h = np.where(mx == r, (g - b) / d % 6, np.where(mx == g, (b - r) / d + 2, (r - g) / d + 4)) / 6
        self.tex = np.clip(fn(h, d / np.maximum(mx, 1e-6), mx, rgb.copy()), 0, 1)

    def cracks(self, col, where, scale, width=0.035, power=1.0, seed=3):
        """Светящиеся трещины по форме тела: границы ячеек вокруг случайных точек. where(pos) -> маска 0..1."""
        pos, hit = self.where()
        iy, ix = np.nonzero(hit)
        p = pos[iy, ix]
        k = where(p)
        sel = k > 0.01
        iy, ix, p, k = iy[sel], ix[sel], p[sel], k[sel]
        r = np.random.default_rng(seed)
        lo, hi = self.P.min(0), self.P.max(0)
        S = r.uniform(lo, hi, (int(np.prod((hi - lo) / scale)) + 8, 3))
        d1, d2 = np.full(len(p), 9.0), np.full(len(p), 9.0)
        q = p + 0.12 * scale * np.sin(p[:, [1, 2, 0]] * 9 / scale)
        for s in S:
            d = np.linalg.norm(q - s, axis=1)
            near = d < d1
            d2 = np.where(near, d1, np.minimum(d2, d))
            d1 = np.where(near, d, d1)
        e = (d2 - d1) / scale
        core = np.clip(1 - e / width, 0, 1) * k * power
        halo = np.clip(1 - e / (width * 4), 0, 1) ** 2 * k * 0.45 * power
        c = hexc(col)
        t = self.tex[iy, ix]
        t = t * (1 - halo[:, None]) + c * halo[:, None]
        t = t * (1 - core[:, None]) + (c * 0.5 + 0.5) * core[:, None]
        self.tex[iy, ix] = np.clip(t, 0, 1)

    # ---- накладки: каждая точка несёт клетку материала и место в ней

    def put(self, P, UV, T, mat, bone, flat=True, both=False):
        P, UV, T = np.asarray(P, float), np.asarray(UV, float), np.asarray(T, int)
        a, b, c = P[T[:, 0]], P[T[:, 1]], P[T[:, 2]]
        T = T[np.linalg.norm(np.cross(b - a, c - a), axis=1) > 1e-10]
        if both:
            n0 = len(P)
            P, UV, T = np.r_[P, P], np.r_[UV, UV], np.r_[T, T[:, ::-1] + n0]
        if flat:
            P, UV, T = P[T.ravel()], UV[T.ravel()], np.arange(T.size).reshape(-1, 3)
        f = np.cross(P[T[:, 1]] - P[T[:, 0]], P[T[:, 2]] - P[T[:, 0]])
        N = np.zeros_like(P)
        for i in range(3):
            np.add.at(N, T[:, i], f)
        N /= np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-9)
        i = self.mats.index(mat)
        pad = 8
        U = np.stack([BODY + pad + np.clip(UV[:, 0], 0, 1) * (CELL - 2 * pad), i * self.tall + pad + np.clip(UV[:, 1], 0, 1) * (self.tall - 2 * pad)], 1) / TEX
        self.extra.append((P, N, U, T, bone))

    @staticmethod
    def rings(R, close=True):
        """Поверхность по кольцам точек R[i][j]; v идёт вдоль колец от первого (1) к последнему (0)."""
        R = np.asarray(R, float)
        m, n = R.shape[:2]
        P = R.reshape(-1, 3)
        u = np.abs(np.linspace(-1, 1, n))  # туда и обратно: без шва
        UV = np.stack([np.tile(u, m), np.repeat(np.linspace(1, 0, m), n)], 1)
        T = []
        for i in range(m - 1):
            for j in range(n if close else n - 1):
                a, b = i * n + j, i * n + (j + 1) % n
                T += [(a, a + n, b), (b, a + n, b + n)]
        return P, UV, np.array(T)

    def spike(self, at, to, r, mat, bone, bend=(0, 0, 0), n=5, seg=3, flat=True, squash=1.0):
        """Шип, рог, коготь: от at к to, bend выгибает середину."""
        at, to, bend = vec(*at), vec(*to), vec(*bend)
        F = frame(to - at)
        R = []
        for k in np.linspace(0, 1, seg + 1):
            c = at + (to - at) * k + bend * 4 * k * (1 - k)
            rad = r * (1 - k) ** 0.75
            R.append([c + F @ vec(rad * np.cos(a), 0, rad * squash * np.sin(a)) for a in np.arange(n) * 2 * np.pi / n])
        P, UV, T = self.rings(R)
        self.put(P, UV, T, mat, bone, flat)

    def dome(self, at, axis, size, mat, bone, front=(0, 0, 1), rim=None, cover=95, n=9, m=4, flat=True, thick=0.12):
        """Наплечник, шлем, умбон: купол полуосей size = (вбок, вдоль axis, вперёд), край rim другим материалом."""
        F, s, at = frame(axis, front), vec(*size), vec(*at)
        an = np.arange(n) * 2 * np.pi / n
        R = []
        for t in np.radians(np.linspace(cover, 0, m + 1)):
            r = max(np.sin(t), 0.02)
            R.append([at + F @ (s * vec(r * np.cos(a), np.cos(t), r * np.sin(a))) for a in an])
        P, UV, T = self.rings(R)
        self.put(P, UV, T, mat, bone, flat, both=False)
        if rim:
            t = np.radians(cover)
            r0, y0 = np.sin(t), np.cos(t)
            prof = [(r0 * 0.9, y0 - thick * 0.4), (r0 + thick * 0.8, y0 - thick * 0.6), (r0 + thick * 0.8, y0 + thick * 0.8), (r0 * 0.97, y0 + thick)]
            P, UV, T = self.rings([[at + F @ (s * vec(q * np.cos(a), h, q * np.sin(a))) for a in an] for q, h in prof])
            self.put(P, UV, T, rim, bone, flat)

    def band(self, at, axis, rx, rz, h, mat, bone, front=(0, 0, 1), thick=0.03, n=10, flat=True):
        """Обруч: наручь, ошейник, пояс, обод. rx и rz — полуоси, h — ширина ленты."""
        F, at = frame(axis, front), vec(*at)
        an = np.arange(n) * 2 * np.pi / n
        prof = [(-thick, -h / 2), (thick * 0.6, -h / 2), (thick, 0), (thick * 0.6, h / 2), (-thick, h / 2)]
        R = [[at + F @ vec((rx + d) * np.cos(a), y, (rz + d) * np.sin(a)) for a in an] for d, y in prof]
        P, UV, T = self.rings(R)
        self.put(P, UV, T, mat, bone, flat)

    def box(self, at, half, mat, bone, axis=(0, 1, 0), front=(0, 0, 1), taper=0.86):
        """Брус или пластина со скошенной верхней гранью."""
        F, h, at = frame(axis, front), vec(*half), vec(*at)
        q = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
        R = [[at + F @ (h * vec(x * k, y, z * k)) for x, z in q[::-1]] for y, k in ((-1, 1e-3), (-1, 1), (0.6, 1), (1, taper), (1, 1e-3))]
        P, UV, T = self.rings(R)
        self.put(P, UV, T, mat, bone)

    def rod(self, a, b, r, mat, bone, n=6, r2=None):
        a, b = vec(*a), vec(*b)
        F = frame(b - a)
        an = np.arange(n) * 2 * np.pi / n
        R = [[c + F @ vec(q * np.cos(t), 0, q * np.sin(t)) for t in an] for c, q in ((a, 1e-4), (a, r), (b, r2 or r), (b, 1e-4))]
        P, UV, T = self.rings(R)
        self.put(P, UV, T, mat, bone)

    def ball(self, at, r, mat, bone, n=7, m=4, flat=False):
        r = vec(*r) if np.ndim(r) else vec(r, r, r)
        at = vec(*at)
        R = [[at + r * vec(np.sin(t) * np.cos(a), -np.cos(t), np.sin(t) * np.sin(a)) for a in np.arange(n)[::-1] * 2 * np.pi / n]
             for t in np.linspace(0.02, np.pi - 0.02, m + 1)]
        P, UV, T = self.rings(R)
        self.put(P, UV, T[:, ::-1] if self.inside(P, T, at) else T, mat, bone, flat)

    @staticmethod
    def inside(P, T, c):
        a, b, d = P[T[:, 0]], P[T[:, 1]], P[T[:, 2]]
        return (np.cross(b - a, d - a) * ((a + b + d) / 3 - c)).sum() < 0

    def blade(self, at, pts, mat, bone, normal=(1, 0, 0), up=(0, 1, 0), thick=0.02, edge=None):
        """Плоский клинок, крыло, плавник: контур pts = [(вдоль, вверх)…] вокруг первой точки-хребта, толщина к краю сходит на нет."""
        n_, up_, at = unit(normal), unit(up), vec(*at)
        side = np.cross(up_, n_)
        q = np.array(pts, float)
        c = q.mean(0)
        inner = c + (q - c) * 0.72
        def w(p, z):
            return [at + side * x + up_ * y + n_ * z for x, y in p]
        k = len(q)
        for s in (1, -1):
            P = np.array(w(q, 0) + w(inner, s * thick) + w([c], s * thick))
            T = []
            for i in range(k):
                j = (i + 1) % k
                T += [(i, j, k + j), (i, k + j, k + i), (k + i, k + j, 2 * k)]
            T = np.array(T)
            n = np.cross(P[T[:, 1]] - P[T[:, 0]], P[T[:, 2]] - P[T[:, 0]]).sum(0)
            if n @ n_ * s < 0:
                T = T[:, ::-1]
            UV = np.r_[np.c_[np.linspace(0, 1, k), np.zeros(k)], np.c_[np.linspace(0, 1, k), np.full(k, 0.45)], [[0.5, 0.75]]]
            self.put(P, UV, T, mat, bone)

    def sheet(self, grid, mat, bone):
        """Ткань: сетка точек grid[ряд][столбец], видна с двух сторон. Первый ряд — верх."""
        P, UV, T = self.rings(np.asarray(grid)[::-1], close=False)
        UV[:, 0] = np.tile(np.linspace(0, 1, len(grid[0])), len(grid))
        self.put(P, UV, T, mat, bone, flat=False, both=True)

    def chain(self, pts, r, mat, bone, link=None):
        """Цепь по ломаной pts: звенья через одно повёрнуты."""
        pts = np.array(pts, float)
        L = np.r_[0, np.cumsum(np.linalg.norm(np.diff(pts, axis=0), axis=1))]
        step = link or r * 2.6
        for k, s in enumerate(np.arange(0, L[-1], step)):
            i = min(np.searchsorted(L, s, "right") - 1, len(pts) - 2)
            d = unit(pts[i + 1] - pts[i])
            c = pts[i] + d * (s - L[i])
            side = np.cross(d, (0, 0, 1) if k % 2 else (1, 0, 0))
            self.band(c, side if np.linalg.norm(side) > 0.1 else (0, 1, 0), r, r * 1.5, r * 0.55, mat, bone, front=d, thick=r * 0.28, n=6)

    # ---- запись

    def tris(self):
        return len(self.T) + sum(len(e[3]) for e in self.extra)

    def height(self):
        P = np.concatenate([self.P] + [e[0] for e in self.extra])
        return np.ptp(P[:, 1])

    def save(self, path):
        P, N, UV, T = [self.P], [self.N], [self.UV * BODY / TEX], [self.T]
        W = [self.W] if self.names else None
        n = len(self.P)
        for p, nn, u, t, bone in self.extra:
            P.append(p), N.append(nn), UV.append(u), T.append(t + n)
            if self.names:
                w = np.zeros((len(p), len(self.names)))
                w[:, self.names.index(bone)] = 1
                W.append(w)
            n += len(p)
        P, N, UV, T = np.concatenate(P), np.concatenate(N), np.concatenate(UV), np.concatenate(T)
        img = np.zeros((TEX, TEX, 3))
        img[:BODY, :BODY] = self.tex
        img[BODY:, :BODY] = self.tex[-1:]
        for i, c in enumerate(self.cells):
            img[i * self.tall:(i + 1) * self.tall, BODY:] = c[np.arange(self.tall) * CELL // self.tall]
        buf = io.BytesIO()
        Image.fromarray((np.clip(img, 0, 1) * 255).round().astype(np.uint8)).save(buf, "JPEG", quality=92, subsampling=0)

        blob = bytearray()
        g = GLTF2(asset=Asset(version="2.0"))

        def view(data, target=None):
            while len(blob) % 4:
                blob.append(0)
            g.bufferViews.append(BufferView(buffer=0, byteOffset=len(blob), byteLength=len(data), target=target))
            blob.extend(data)
            return len(g.bufferViews) - 1

        def add(arr, ctype, typ, target=None, box=False):
            a = Accessor(bufferView=view(arr.tobytes(), target), componentType=ctype, count=len(arr), type=typ)
            if box:
                a.min, a.max = arr.min(0).tolist(), arr.max(0).tolist()
            g.accessors.append(a)
            return len(g.accessors) - 1

        f32 = np.float32
        at = Attributes(POSITION=add(P.astype(f32), 5126, "VEC3", 34962, True), NORMAL=add(N.astype(f32), 5126, "VEC3", 34962),
                        TEXCOORD_0=add(UV.astype(f32), 5126, "VEC2", 34962))
        if self.names:
            W = np.concatenate(W)
            J = np.argsort(-W, 1)[:, :4]
            Wt = np.take_along_axis(W, J, 1)
            Wt /= Wt.sum(1, keepdims=True)
            at.JOINTS_0 = add(J.astype(np.uint8), 5121, "VEC4", 34962)
            at.WEIGHTS_0 = add(Wt.astype(f32), 5126, "VEC4", 34962)
        g.meshes = [Mesh(primitives=[Primitive(attributes=at, indices=add(T.astype(np.uint32).ravel(), 5125, "SCALAR", 34963), material=0)])]
        g.images = [GImage(bufferView=view(buf.getvalue()), mimeType="image/jpeg")]
        g.samplers = [Sampler()]
        g.textures = [Texture(source=0, sampler=0)]
        g.materials = [Material(doubleSided=True, pbrMetallicRoughness=PbrMetallicRoughness(
            metallicFactor=0.0, roughnessFactor=0.8, baseColorTexture=TextureInfo(index=0)))]
        g.nodes = [Node(mesh=0)]
        roots = [0]
        if self.names:
            idx = {m: i + 1 for i, m in enumerate(self.names)}
            for m in self.names:
                p = self.parent[m]
                kids = [idx[c] for c in self.names if self.parent[c] == m]
                g.nodes.append(Node(name=m, translation=(self.head[m] - (self.head[p] if p else 0)).tolist(), children=kids))
            ibm = np.tile(np.eye(4), (len(self.names), 1, 1))
            ibm[:, 3, :3] = [-self.head[m] for m in self.names]
            top = [idx[m] for m in self.names if self.parent[m] is None]
            g.skins = [Skin(joints=list(idx.values()), inverseBindMatrices=add(ibm.astype(f32).reshape(-1, 16), 5126, "MAT4"), skeleton=top[0])]
            g.nodes[0].skin = 0
            g.nodes.append(Node(name="Armature", children=top + [0]))
            roots = [len(g.nodes) - 1]
        g.scenes, g.scene = [Scene(nodes=roots)], 0
        g.buffers = [Buffer(byteLength=len(blob))]
        g.set_binary_blob(bytes(blob))
        os.makedirs(os.path.dirname(path), exist_ok=True)
        g.save_binary(path)
