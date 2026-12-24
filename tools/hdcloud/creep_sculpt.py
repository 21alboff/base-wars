"""Лепит существ лесных лагерей кодом, без Meshy и без кредитов: волк, вожак, кабан, голем, тролль.

    python3 tools/hdcloud/creep_sculpt.py --out ПАПКА [--only Creep_Wolf,...]
    python3 tools/hdcloud/hdcloud.py upload tools/hdcloud/creeps.json --out ПАПКА      # в Roblox и HDAssets.lua

Нужны numpy, scikit-image, fast-simplification, xatlas, pygltflib, Pillow.

Как устроено: тело складывается из гладко слитых объёмов (эллипсоиды, конусы, скруглённые коробки), поверхность
превращается в меш, упрощается и получает текстуру 2K с запечёнными тенями и бликами. Кость каждой вершины известна
из объёма, которому она принадлежит. Мелкие детали (пряди шерсти, сколы камня, поры) нарисованы на текстуре резко,
с тёмным краем и светлым кончиком: плавные пятна с игровой дистанции выглядят мылом. Все размеры в стадах при scale = 1 и в осях существа из Heroes/Creeps.lua:
начало — центр детали Body, перед -Z, правый бок +X, верх +Y. Кости стоят ровно в тех же точках и названы так же,
как суставы у модели из деталей, поэтому их двигает CreepLife.client.lua без своих поз.
В .glb перед смотрит в +Z (как у остальных моделей, загрузчик Roblox разворачивает его в -Z).
Габариты для расстановки в игре пишутся в src/shared/CreepShapes.lua.
"""
import argparse, io, os

import numpy as np

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))


def v(*a):
    return np.array(a, np.float32)


def hexc(s):
    return np.array([int(s[i:i + 2], 16) for i in (0, 2, 4)], np.float32) / 255


def rot(rx=0, ry=0, rz=0):
    """Поворот в градусах, порядок как у CFrame.Angles."""
    a, b, c = np.radians([rx, ry, rz])
    X = np.array([[1, 0, 0], [0, np.cos(a), -np.sin(a)], [0, np.sin(a), np.cos(a)]])
    Y = np.array([[np.cos(b), 0, np.sin(b)], [0, 1, 0], [-np.sin(b), 0, np.cos(b)]])
    Z = np.array([[np.cos(c), -np.sin(c), 0], [np.sin(c), np.cos(c), 0], [0, 0, 1]])
    return (X @ Y @ Z).astype(np.float32)


# ---------------------------------------------------------------- объёмы

def ell(c, r, R=None):
    c, r = v(*c), v(*r)

    def f(P):
        q = P - c
        if R is not None:
            q = q @ R
        k0 = np.linalg.norm(q / r, axis=1)
        k1 = np.linalg.norm(q / (r * r), axis=1)
        return k0 * (k0 - 1) / np.maximum(k1, 1e-5)
    return f


def cone(a, b, r1, r2):
    a, b = v(*a), v(*b)
    ab = b - a
    L = float(ab @ ab)

    def f(P):
        q = P - a
        h = np.clip(q @ ab / L, 0, 1)
        return np.linalg.norm(q - h[:, None] * ab, axis=1) - (r1 + (r2 - r1) * h)
    return f


def rbox(c, half, r, R=None):
    c, half = v(*c), v(*half) - r

    def f(P):
        q = P - c
        if R is not None:
            q = q @ R
        q = np.abs(q) - half
        return np.linalg.norm(np.maximum(q, 0), axis=1) + np.minimum(q.max(1), 0) - r
    return f


def torus(c, rx, rz, r, flat=1.0, R=None):
    """Пояс или браслет: овальное кольцо вокруг оси Y, flat > 1 — выше по Y."""
    c = v(*c)

    def f(P):
        q = P - c
        if R is not None:
            q = q @ R
        k = np.sqrt((q[:, 0] / rx) ** 2 + (q[:, 2] / rz) ** 2)
        d = (k - 1) * min(rx, rz)
        return np.sqrt(d * d + (q[:, 1] / flat) ** 2) - r
    return f


HEADED = ("Head", "Ear", "Jaw")  # кости, которые стоят на голове

# Скелет зверей: точки сгиба в осях существа (перед -Z), у парных костей x — для правой стороны.
# Отсюда их берёт и src/shared/BeastRig.lua (пишет write_rig). Пропорции волка сняты с анимированного волка Quaternius.
BEASTS = {
    "wolf": {
        "ground": -2.2, "head": (0.95, (0, 0.37, -0.476)),
        "Chest": (0, 0.32, -0.25), "Hips": (0, 0.32, 0.45), "Neck": (0, 0.42, -1.25), "Head": (0, 0.80, -1.98),
        "bend": {"Chest": (0.05, -0.75), "Hips": (0.15, 0.85), "Neck": (-1.0, -1.55)},
        "LegF": (0.44, -0.16, -1.10), "ShinF": (0.47, -0.74, -0.94), "HockF": (0.48, -1.46, -1.13), "PawF": (0.48, -1.95, -1.15),
        "LegB": (0.40, 0.20, 1.05), "ShinB": (0.47, -0.42, 0.74), "HockB": (0.48, -1.16, 1.72), "PawB": (0.48, -1.95, 1.47),
        "Tail": (0, 0.40, 1.50), "TailTip": (0, 0.02, 2.20),
    },
    "boar": {
        "ground": -2.05,
        "Chest": (0, 0.30, -0.25), "Hips": (0, 0.30, 0.50), "Neck": (0, 0.35, -1.10), "Head": (0, 0.30, -1.55),
        "bend": {"Chest": (0.05, -0.80), "Hips": (0.15, 0.95), "Neck": (-0.95, -1.45)},
        "LegF": (0.58, -0.22, -1.02), "ShinF": (0.63, -0.84, -0.88), "HockF": (0.64, -1.38, -1.06), "PawF": (0.64, -1.76, -1.09),
        "LegB": (0.52, 0.05, 1.02), "ShinB": (0.62, -0.60, 0.76), "HockB": (0.64, -1.18, 1.50), "PawB": (0.64, -1.76, 1.32),
    },
}


class Sculpt:
    def __init__(self, bones, ground, voxel, tris, bone_blend=0.1, top_light=0.22):
        self.bones, self.ground, self.voxel, self.tris = bones, ground, voxel, tris
        self.bone_blend, self.top_light = bone_blend, top_light
        self.names = list(bones)
        self.limbs = []  # (кость, новая кость под ней, точка сгиба, ось, откуда и докуда переходит вес)
        self.prims = []  # (f, кость, цвет, k слияния, tau цвета)
        self.cuts = []  # объёмы, которые вычитаются: пасть, ушная раковина
        self.parts = []  # [Sculpt] — отдельные оболочки: челюсть, зубы, глаза. Каждая целиком держится за одну кость
        self.rigid = None  # кость такой части
        self.up = {}  # {кость: старшая кость}, если это не туловище
        self.paint = None
        self.head = None  # (масштаб, сдвиг): голова лепится в своих осях и ставится на шею целиком
        self.soft = 0  # сколько раз вес расходится по соседним вершинам: складки у плеч и бёдер гнутся, а не рвутся

    def place(self, f, bone="Head"):
        if self.head and bone.startswith(HEADED):
            k, at = self.head
            return lambda P: f(((P - at) / k).astype(np.float32)) * k
        return f

    def unplace(self, P, on):
        """Точки головы в осях, в которых она лепилась: для рисунка."""
        k, at = self.head
        return np.where(on[:, None], (P - at) / k, P).astype(np.float32)

    def add(self, f, bone, col, k=0.12, tau=0.03):
        self.prims.append((self.place(f, bone), self.names.index(bone), hexc(col), k, tau))

    def cut(self, f, k=0.03):
        self.cuts.append((self.place(f), k))

    def part(self, bone, tris):
        """Отдельная оболочка на одной кости: не слипается с телом и не тянется за соседней костью."""
        q = Sculpt(self.bones, self.ground, self.voxel * 0.5, tris, self.bone_blend, self.top_light)
        q.rigid, q.head = bone, self.head
        self.parts.append(q)
        return q

    def pair(self, make, bone, col, k=0.12, tau=0.03):
        """make(s) строит объём для стороны s: +1 правая (кость ...R), -1 левая (...L)."""
        for s, lr in ((1, "R"), (-1, "L")):
            self.add(make(s), bone.replace("*", lr), col, k, tau)

    def of(self, idx, *cols):
        """Маска точек, чей ближайший объём одного из этих цветов."""
        return np.isin(idx, [i for i, p in enumerate(self.prims) if any(np.allclose(p[2], hexc(c)) for c in cols)])

    def on(self, idx, *starts):
        """Маска точек, чья ближайшая кость начинается с одного из этих слов."""
        return np.isin(idx, [i for i, p in enumerate(self.prims) if self.names[p[1]].startswith(starts)])

    def dist(self, P):
        return np.stack([p[0](P) for p in self.prims], 1)

    def merge(self, D):
        d = D[:, 0].copy()
        for i in range(1, D.shape[1]):
            k, e = self.prims[i][3], D[:, i]
            if k <= 0.001:
                d = np.minimum(d, e)
            else:
                h = np.maximum(k - np.abs(d - e), 0) / k
                d = np.minimum(d, e) - h * h * k * 0.25
        return d

    def sdf(self, P, chunk=200000):
        P = P.astype(np.float32)
        return np.concatenate([self.carve(P[i:i + chunk], self.merge(self.dist(P[i:i + chunk]))) for i in range(0, len(P), chunk)])

    def carve(self, P, d):
        for f, k in self.cuts:
            e = -f(P)
            h = np.maximum(k - np.abs(d - e), 0) / k
            d = np.maximum(d, e) + h * h * k * 0.25
        return d

    def grad(self, P, e=0.02):
        g = np.stack([self.sdf(P + d) - self.sdf(P - d) for d in np.eye(3, dtype=np.float32) * e], 1)
        return g / np.maximum(np.linalg.norm(g, axis=1, keepdims=True), 1e-6)

    # ------------------------------------------------ поверхность

    def mesh(self):
        from skimage.measure import marching_cubes
        import fast_simplification
        lo, hi = self.bound()
        h = self.voxel
        axes = [np.arange(l, u + h, h, dtype=np.float32) for l, u in zip(lo, hi)]
        shape = [len(a) for a in axes]
        vol = np.empty(shape, np.float32)
        yz = np.stack(np.meshgrid(axes[1], axes[2], indexing="ij"), -1).reshape(-1, 2)
        for i, x in enumerate(axes[0]):
            vol[i] = self.sdf(np.c_[np.full(len(yz), x, np.float32), yz]).reshape(shape[1:])
        V, F, _, _ = marching_cubes(vol, 0.0, spacing=(h, h, h), gradient_direction="ascent")
        V = V + np.array(lo)
        # одна связная оболочка: случайные крошки выбрасываем
        from scipy.sparse import coo_matrix
        from scipy.sparse.csgraph import connected_components
        n = len(V)
        _, lab = connected_components(coo_matrix((np.ones(len(F) * 2), (np.r_[F[:, 0], F[:, 1]], np.r_[F[:, 1], F[:, 2]])), (n, n)), False)
        keep = np.isin(lab, np.flatnonzero(np.bincount(lab) > 60))
        F = F[keep[F[:, 0]]]
        V, F = fast_simplification.simplify(V.astype(np.float32), F.astype(np.int32), target_count=self.tris, agg=5)
        for _ in range(3):  # упроститель останавливается раньше цели: повторяем
            if len(F) > self.tris * 1.08:
                V, F = fast_simplification.simplify(V, F, target_count=self.tris, agg=8)
        # наружу ли смотрят треугольники
        a, b, c = V[F[:, 0]], V[F[:, 1]], V[F[:, 2]]
        if np.einsum("ij,ij->", a, np.cross(b, c)) < 0:
            F = F[:, ::-1]
        return V.astype(np.float32), F

    def bound(self):
        # грубая сетка, чтобы найти габарит
        g = np.stack(np.meshgrid(*[np.arange(-9, 9, 0.3, dtype=np.float32)] * 3, indexing="ij"), -1).reshape(-1, 3)
        p = g[self.sdf(g) < 0.35]
        return p.min(0) - 0.35, p.max(0) + 0.35

    def weights(self, V):
        if self.rigid:
            J = np.zeros((len(V), 4), int)
            J[:, 0] = self.names.index(self.rigid)
            return J, np.tile(np.array([1, 0, 0, 0], np.float32), (len(V), 1))
        D = self.dist(V)
        B = np.full((len(V), len(self.names)), 1e3, np.float32)
        for i, p in enumerate(self.prims):
            B[:, p[1]] = np.minimum(B[:, p[1]], D[:, i])
        near = B.min(1, keepdims=True)
        W = np.clip(1 - (B - near) / self.bone_blend, 0, 1) ** 1.5
        W = W / W.sum(1, keepdims=True)
        # гнущиеся части: доля веса кости плавно уходит следующей кости вдоль оси (спина, колено, стопа, кончик хвоста)
        for old, new, _, axis, a, b in self.limbs:
            i, j = self.names.index(old), self.names.index(new)
            t = step(a, b, V[:, axis])
            W[:, j] = W[:, i] * t
            W[:, i] *= 1 - t
        J = np.argsort(-W, 1)[:, :4]
        W = np.take_along_axis(W, J, 1)
        return J, W / W.sum(1, keepdims=True)

    def limb(self, old, new, at, axis, a, b):
        """Новая кость new с точкой сгиба at: забирает вес old там, где координата axis идёт от a к b."""
        self.names.append(new)
        self.bones[new] = at
        self.limbs.append((old, new, at, axis, a, b))

    def beast_skeleton(self, sk):
        """Скелет зверя по анатомии (BEASTS): спина, шея и лапы из четырёх звеньев."""
        self.limb("Body", "Chest", sk["Chest"], 2, *sk["bend"]["Chest"])
        self.limb("Body", "Hips", sk["Hips"], 2, *sk["bend"]["Hips"])
        self.limb("Chest", "Neck", sk["Neck"], 2, *sk["bend"]["Neck"])
        for lr, s in (("L", -1), ("R", 1)):
            for fb in "FB":
                old = "Leg" + fb + lr
                for part, half in (("Shin", 0.22), ("Hock", 0.14), ("Paw", 0.08)):
                    x, y, z = sk[part + fb]
                    self.limb(old, part + fb + lr, (s * x, y, z), 1, y + half, y - half)
                    old = part + fb + lr

    def spread(self, F, J, W, weld, ok):
        """Вес расходится по соседям. weld — номера вершин, слитых по месту (швы развёртки не расходятся)."""
        from scipy.sparse import coo_matrix, diags
        n = weld.max() + 1
        full = np.zeros((n, len(self.names)), np.float32)
        for k in range(4):
            full[weld, J[:, k]] = 0
        for k in range(4):
            full[weld, J[:, k]] = np.maximum(full[weld, J[:, k]], W[:, k])
        T = weld[F[ok[F[:, 0]]]]
        a, b = np.r_[T[:, 0], T[:, 1], T[:, 2]], np.r_[T[:, 1], T[:, 2], T[:, 0]]
        A = coo_matrix((np.ones(len(a) * 2, np.float32), (np.r_[a, b], np.r_[b, a])), (n, n)).tocsr()
        A.data[:] = 1
        A = diags(1 / np.maximum(np.asarray(A.sum(1)).ravel(), 1)) @ A
        for _ in range(self.soft):
            full = 0.4 * full + 0.6 * (A @ full)
        w = full[weld]
        J2 = np.argsort(-w, 1)[:, :4]
        W2 = np.take_along_axis(w, J2, 1)
        W2 /= np.maximum(W2.sum(1, keepdims=True), 1e-6)
        return np.where(ok[:, None], J2, J), np.where(ok[:, None], W2, W).astype(np.float32)

    def beast_limbs(self, x, front, back):
        """Спина из трёх частей и лапы с коленом и стопой. front, back: (колено y, z), (стопа y, z)."""
        self.limb("Body", "Chest", (0, 0.2, -0.3), 2, -0.1, -0.95)
        self.limb("Body", "Hips", (0, 0.2, 0.5), 2, 0.25, 1.1)
        for lr, s in (("L", -1), ("R", 1)):
            for fb, (knee, paw) in (("F", front), ("B", back)):
                self.limb("Leg" + fb + lr, "Shin" + fb + lr, (s * x, *knee), 1, knee[0] + 0.16, knee[0] - 0.16)
                self.limb("Shin" + fb + lr, "Paw" + fb + lr, (s * x, *paw), 1, paw[0] + 0.08, paw[0] - 0.08)

    # ------------------------------------------------ краска

    def shade(self, P):
        """Цвет поверхности с запечённым мягким светом: тени в складках, блики на выпуклостях."""
        out = np.empty((len(P), 3), np.float32)
        for i in range(0, len(P), 100000):
            out[i:i + 100000] = self._shade(P[i:i + 100000].astype(np.float32))
        return out

    def _shade(self, P):
        P = P - self.grad(P) * self.sdf(P)[:, None]  # с упрощённого меша на настоящую поверхность
        N = self.grad(P)
        D = self.dist(P)
        tau = np.array([p[4] for p in self.prims], np.float32)
        W = np.exp(-np.clip((D - D.min(1, keepdims=True)) / tau, 0, 30))
        W /= W.sum(1, keepdims=True)
        col = W @ np.stack([p[2] for p in self.prims])
        self.crisp = 1.0  # paint может вернуть тень и свет мелкого рельефа
        if self.paint:
            col = self.paint(P, N, col, D.argmin(1))
        s = -self.ground / 2.2  # рост относительно волка: тени того же вида у больших
        occ = 0
        for h, w in ((0.12, 0.9), (0.3, 0.8), (0.7, 0.5)):
            occ = occ + w * np.clip(1 - self.sdf(P + N * h * s) / (h * s), 0, 1)
        ao = np.clip(1 - 0.42 * occ, 0.35, 1)
        e = 0.07 * s
        cur = sum(self.sdf(P + d) + self.sdf(P - d) for d in np.eye(3, dtype=np.float32) * e) / e
        edge = np.clip(cur * 0.35, -0.6, 1)
        up = N[:, 1] * 0.5 + 0.5
        # тонкая линия в стыках объёмов и светлая кромка на рёбрах: по ним форма читается издалека
        e = 0.028 * s
        fine = sum(self.sdf(P + d) + self.sdf(P - d) for d in np.eye(3, dtype=np.float32) * e) / e
        ink, lip = step(0.12, 0.7, -fine), step(0.25, 0.8, fine)
        light = (1 - self.top_light) + self.top_light * 1.5 * up
        col = col * light[:, None] * (1 + 0.2 * edge[:, None])
        # тень уходит в тёплый тёмный, а не в серый — как на примере
        warm = col * np.array([0.62, 0.42, 0.46], np.float32)
        col = warm + (col - warm) * ao[:, None]
        rim = np.clip(edge, 0, 1)[:, None] * np.clip(up, 0, 1)[:, None]
        col = col + rim * 0.10 * np.array([1.0, 0.85, 0.6], np.float32)
        col = col * (1 - 0.45 * ink + 0.20 * lip)[:, None]
        col = grade(col * np.reshape(self.crisp, (-1, 1)))
        return np.clip(col, 0, 1)


def noise(P, f, seed=0):
    """Плавный шум примерно от -1 до 1; f — частота по осям."""
    q = P * np.array(f, np.float32) + seed
    x, y, z = q[:, 0], q[:, 1], q[:, 2]
    return (np.sin(x + 1.7 * np.sin(y * 0.9 + z * 0.4)) + np.sin(y * 1.1 + 1.5 * np.sin(z * 1.2 + x * 0.5))
            + np.sin(z * 0.95 + 1.6 * np.sin(x * 1.1 - y * 0.3))) / 3


def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def mix(col, other, t):
    return col + (hexc(other) - col) * np.asarray(t, np.float32)[:, None]


def grade(col):
    """Насыщеннее и контрастнее: свет Roblox и туман съедают и то и другое."""
    g = col @ np.array([0.3, 0.59, 0.11], np.float32)
    col = g[:, None] + (col - g[:, None]) * 1.18
    return 0.42 + (col - 0.42) * 1.10


def rnd(*k):
    """Случайное число 0..1 для целых номеров k (массивы)."""
    x = np.zeros(np.broadcast(*k).shape, np.float64)
    for i, a in enumerate(k):
        x = x + np.asarray(a, np.float64) * (127.1, 311.7, 74.7, 269.5)[i]
    x = np.sin(x) * 43758.5453
    return (x - np.floor(x)).astype(np.float32)


def tufts(turn, along, n, L, seed=0, over=0.9, strands=3.0):
    """Пряди шерсти черепицей. turn — угол вокруг тела (0..1), along — вдоль роста шерсти, n — прядей по кругу,
    L — длина ряда. Возвращает множитель яркости (тёмная щель под кончиком, светлый кончик) и номер пряди 0..1."""
    along = along / L + 0.35 * np.sin(turn * 2 * np.pi * 3 + seed)
    k = np.floor(along)

    def row(k):
        q = turn * n + 0.5 * (k % 2) + 0.35 * (rnd(k, k * 0 + seed) - 0.5)
        j = np.floor(q)
        x = (q - j) * 2 - 1
        id_ = rnd(j % n, k, k * 0 + seed)
        x = np.clip(x + 0.35 * (id_ - 0.5) * (1 - np.abs(x)), -1, 1)  # кончик чуть в сторону
        return x, id_, along - k, 1 + over * (0.75 + 0.5 * id_) * (1 - np.abs(x) ** 1.25)
    x1, i1, a1, t1 = row(k - 1)
    x0, i0, a0, t0 = row(k)
    top = a1 < t1  # здесь лежит кончик переднего ряда, он закрывает следующий
    x, id_, a, t = np.where(top, x1, x0), np.where(top, i1, i0), np.where(top, a1, a0), np.where(top, t1, t0)
    gap = np.where(top, 0, np.exp(-np.maximum(a1 - t1, 0) / 0.16))
    tip = np.exp(-(t - a) / 0.22)
    hair = np.sin(x * np.pi * strands + 2.0 * a + id_ * 6)
    tone = 0.90 + 0.20 * (id_ - 0.5) + 0.26 * tip - 0.44 * gap + 0.07 * hair * (1 - tip)
    return tone.astype(np.float32), id_


def cells(P, f, seed=0):
    """Ячейки Вороного: расстояние до границы (0 на границе), до центра и три случайных числа ячейки."""
    Q = P * np.array(f, np.float32) + seed * 3.17
    B = np.floor(Q)
    d1 = np.full(len(P), 9.0, np.float32)
    d2, best = d1.copy(), np.zeros((len(P), 3), np.float32)
    for dx in (-1, 0, 1):
        for dy in (-1, 0, 1):
            for dz in (-1, 0, 1):
                C = B + np.array((dx, dy, dz), np.float32)
                h = np.stack([rnd(C[:, 0], C[:, 1], C[:, 2], np.full(len(P), i + seed)) for i in range(3)], 1)
                d = np.linalg.norm(C + 0.12 + 0.76 * h - Q, axis=1)
                new = d < d1
                d2 = np.where(new, d1, np.minimum(d2, d))
                d1 = np.where(new, d, d1)
                best = np.where(new[:, None], h, best)
    return d2 - d1, d1, best


KEY = v(0, 0.85, -0.5) / np.linalg.norm(v(0, 0.85, -0.5))  # откуда светит нарисованный свет


def stone(P, N, f, seed=0, tilt=0.55):
    """Колотый камень: плоские грани разной светлоты, светлые кромки, редкие глубокие трещины и крапины."""
    W = P + 0.10 / f * np.stack([noise(P, (3 * f,) * 3, seed + i) for i in range(3)], 1)
    b, _, h = cells(W, (f,) * 3, seed)
    M = N + tilt * (h - 0.5) * 2
    M /= np.linalg.norm(M, axis=1, keepdims=True)
    tone = 1 + 0.42 * ((M - N) @ KEY) + 0.08 * (h[:, 0] - 0.5)
    tone = tone + 0.16 * (1 - step(0.02, 0.07, b))
    b2, _, _ = cells(W + 0.12 * noise(P, (4, 4, 4), 5)[:, None], (f * 0.42,) * 3, seed + 3)
    where = step(-0.15, 0.1, noise(P, (0.8, 0.7, 0.8), seed + 1))
    crack = (1 - step(0.018, 0.04, b2)) * where
    lip = (1 - step(0.05, 0.09, b2)) * where - crack
    _, c, h3 = cells(P, (f * 4,) * 3, seed + 6)
    pit = (1 - step(0.13, 0.2, c)) * (h3[:, 0] > 0.55)
    return tone * (1 - 0.62 * crack) + 0.18 * np.clip(lip, 0, 1) - 0.20 * pit


def ring(P, x, z):
    """Угол 0..1 вокруг вертикальной оси (|x|, z): для лап, отдельно от каждой стороны."""
    return np.arctan2(np.abs(P[:, 0]) - x, P[:, 2] - z) / (2 * np.pi) + 0.5


def spot(P, c, r, soft=0.15):
    """1 внутри шара c, r, плавный край."""
    return 1 - step(r * (1 - soft), r, np.linalg.norm(P - v(*c), axis=1))


# ---------------------------------------------------------------- волк и вожак

def flat_cone(a, b, r1, r2, n, k):
    """Конус, сплюснутый вдоль оси n в k раз: ухо, прядь."""
    a, n = v(*a), v(*n) / np.linalg.norm(n)
    f = cone(a, b, r1, r2)

    def g(P):
        d = (P - a) @ n
        return f(P + d[:, None] * (1 / k - 1) * n) * k
    return g


def lens(c, r1, r2, tilt):
    """Миндалевидный глаз: пересечение двух шаров; tilt — наклон внешнего угла вверх."""
    R = rot(0, 0, tilt)
    up, low = ell(np.array(c) + R @ v(0, -r2 * 0.55, 0), (r1, r2, r1), R), ell(np.array(c) + R @ v(0, r2 * 0.55, 0), (r1, r2, r1), R)
    return lambda P: np.maximum(up(P), low(P))


def wolf(leader=False):
    sk = BEASTS["wolf"]
    hk, hat = sk["head"]
    up = lambda *c: tuple(float(x) for x in np.array(c) * hk + np.array(hat))
    bones = {"Body": (0, 0, 0), "Head": sk["Head"], "Jaw": up(0, 0.3, -2.1), "Tail": sk["Tail"]}
    for s, lr in ((-1, "L"), (1, "R")):
        bones["Ear" + lr] = up(s * 0.35, 1.05, -1.9)
        for fb in "FB":
            x, y, z = sk["Leg" + fb]
            bones["Leg" + fb + lr] = (s * x, y, z)
    m = Sculpt(bones, sk["ground"], 0.03, 8200, 0.22)
    m.head, m.soft = (hk, v(*hat)), 7
    m.beast_skeleton(sk)
    m.limb("Tail", "TailTip", sk["TailTip"], 2, 1.95, 2.45)
    # fur — бока, dark — спина, light — брюхо, морда и щёки, tan — рыжина за ушами и на лапах
    fur, dark, light, tan = ("4a4654", "1f1c28", "9a919c", "5f4a48") if leader else ("7d8799", "363e54", "efe5d0", "a18c78")
    big = 1.14 if leader else 1.0
    # корпус: глубокая узкая грудь, подтянутый живот, покатый круп
    m.add(ell((0, 0.02, -0.82), (0.56, 0.78, 0.80)), "Body", fur, 0.4)
    m.add(ell((0, 0.22, 0.02), (0.47, 0.53, 0.95)), "Body", fur, 0.45)
    m.add(ell((0, 0.27, 0.62), (0.40, 0.40, 0.70)), "Body", fur, 0.45)
    m.add(ell((0, 0.24, 1.08), (0.47, 0.46, 0.58)), "Body", fur, 0.40)
    m.add(ell((0, -0.32, -0.88), (0.40, 0.50, 0.62)), "Body", light, 0.35, 0.16)
    m.add(ell((0, -0.10, 0.05), (0.32, 0.32, 0.80)), "Body", light, 0.4, 0.16)
    # шея и воротник: пышный, но пряди лежат, а не торчат иглами
    m.add(cone((0, 0.30, -1.02), (0, 0.86, -2.02), 0.60 * big, 0.44 * big), "Body", fur, 0.35, 0.06)
    m.add(cone((0, -0.05, -1.30), (0, 0.45, -1.92), 0.42 * big, 0.32 * big), "Body", light, 0.35, 0.10)
    for z, cy, r0, r1, L, turn, n in ((-1.72, 0.66, 0.38, 0.70, 0.56, 0, 11), (-1.30, 0.42, 0.48, 0.80, 0.66, 16, 11), (-0.78, 0.22, 0.46, 0.76, 0.66, 0, 11)):
        for j in range(n):
            t = 2 * np.pi * j / n + np.radians(turn)
            top = np.cos(t)
            if (z > -0.9 and top < 0.0) or (z == -1.30 and -0.75 < top < 0.1):
                continue  # на боку клок торчал бы из рёбер
            q, wig = 0.80 if top < -0.2 else 1.0, 0.88 + 0.24 * ((j * 7) % 5) / 4
            c = dark if top > 0.7 else (light if top < -0.35 else fur)
            m.add(cone((np.sin(t) * r0, cy + top * r0, z), (np.sin(t) * r1 * q * big, cy - 0.10 + top * r1 * q * big, z + L * big * wig), 0.26, 0.03), "Body", c, 0.12, 0.07)
    for i, z in enumerate((-0.5, -0.15, 0.2, 0.55)):  # загривок
        m.add(cone((0, 0.58, z), (0, (0.90 - 0.04 * i) * (1.08 if leader else 1), z + 0.50), 0.20, 0.03), "Body", dark, 0.14, 0.08)
    # голова клином: лоб, переносица с уступом, щёки
    m.add(ell((0, 0.66, -1.92), (0.50, 0.44, 0.56)), "Head", fur, 0.2, 0.05)
    m.add(rbox((0, 0.50, -2.52), (0.225, 0.185, 0.46), 0.15, rot(6)), "Head", fur, 0.16, 0.05)
    m.add(cone((0, 0.73, -2.16), (0, 0.60, -2.86), 0.22, 0.13), "Head", fur, 0.14, 0.05)
    m.pair(lambda s: cone((s * 0.15, 0.40, -2.26), (s * 0.105, 0.395, -2.86), 0.175, 0.150), "Head", light, 0.08, 0.05)  # губы
    m.pair(lambda s: ell((s * 0.33, 0.46, -2.02), (0.26, 0.30, 0.42)), "Head", light, 0.2, 0.08)
    m.pair(lambda s: cone((s * 0.36, 0.52, -1.95), (s * 0.72 * big, 0.36, -1.22), 0.28, 0.03), "Head", light, 0.12, 0.08)
    m.pair(lambda s: cone((s * 0.36, 0.30, -1.95), (s * 0.58 * big, 0.00, -1.25), 0.25, 0.03), "Head", light, 0.12, 0.08)
    m.pair(lambda s: cone((s * 0.36, 0.76, -1.88), (s * 0.80 * big, 0.72, -1.38), 0.26, 0.03), "Head", fur, 0.12, 0.08)
    m.pair(lambda s: cone((s * 0.10, 0.800, -2.43), (s * 0.40, 0.915, -2.19), 0.080, 0.085), "Head", dark, 0.13, 0.03)  # надбровье
    m.add(cone((0, 0.18, -1.70), (0, 0.20, -2.16), 0.30, 0.20), "Head", light, 0.12, 0.05)  # горло: сюда уходит челюсть
    m.add(ell((0, 0.605, -3.00), (0.135, 0.100, 0.095)), "Head", "17151b", 0.03, 0.008)
    # пасть: полость снизу морды, чтобы челюсть открывалась по-настоящему
    m.cut(rbox((0, 0.12, -2.52), (0.135, 0.235, 0.455), 0.09), 0.03)
    # уши: широкие у основания, с раковиной
    m.pair(lambda s: flat_cone((s * 0.33, 0.98, -1.88), (s * 0.47, 1.62, -1.80), 0.27, 0.035, (s * 0.35, 0, -1), 0.5), "Ear*", fur, 0.08, 0.05)
    for s in (1, -1):
        m.cut(flat_cone((s * 0.36, 1.05, -2.02), (s * 0.475, 1.50, -1.90), 0.155, 0.02, (s * 0.35, 0, -1), 0.45), 0.03)
    # хвост: опущен, пушистый к середине
    m.add(cone((0, 0.36, 1.46), (0, 0.06, 2.15), 0.15, 0.25), "Tail", fur, 0.2, 0.08)
    m.add(cone((0, 0.06, 2.15), (0, -0.22, 2.75), 0.27, 0.22), "Tail", fur, 0.2, 0.08)
    m.add(cone((0, -0.22, 2.75), (0, -0.40, 3.30), 0.21, 0.03), "Tail", dark, 0.2, 0.12)
    for a, z in ((40, 1.95), (-40, 1.95), (120, 2.05), (-120, 2.05), (180, 2.25), (0, 2.25)):
        t, y = np.radians(a), 0.12 - 0.45 * (z - 1.95)
        m.add(cone((np.sin(t) * 0.14, y + np.cos(t) * 0.14, z), (np.sin(t) * 0.28, y - 0.27 + np.cos(t) * 0.28, z + 0.56), 0.14, 0.02), "Tail", fur if a else dark, 0.14, 0.08)
    # лапы по звеньям скелета: лопатка и плечо, предплечье, запястье; бедро, голень с коленом вперёд, скакательный сустав назад
    J = {n: np.array(sk[n]) for n in sk if n[:-1] in ("Leg", "Shin", "Hock", "Paw")}
    at = lambda n, s, dx=0.0, dy=0.0, dz=0.0: (s * (J[n][0] + dx), J[n][1] + dy, J[n][2] + dz)
    m.pair(lambda s: ell(at("LegF", s, 0.0, 0.10, 0.02), (0.24, 0.56, 0.36), rot(-12)), "LegF*", fur, 0.30)
    m.pair(lambda s: cone(at("LegF", s, 0.01, -0.15, 0.02), at("ShinF", s), 0.27, 0.205), "LegF*", fur, 0.18, 0.08)
    m.pair(lambda s: cone(at("ShinF", s), at("HockF", s), 0.195, 0.125), "LegF*", fur, 0.12, 0.10)
    m.pair(lambda s: cone(at("HockF", s), at("PawF", s), 0.130, 0.125), "LegF*", light, 0.10, 0.10)
    m.pair(lambda s: ell(at("LegB", s, 0.02, -0.22, -0.10), (0.27, 0.58, 0.46), rot(-22)), "LegB*", fur, 0.30)
    m.pair(lambda s: cone(at("ShinB", s, -0.01, 0.12, 0.10), at("ShinB", s, 0.0, -0.06, 0.02), 0.29, 0.22), "LegB*", fur, 0.18, 0.08)
    m.pair(lambda s: cone(at("ShinB", s, 0.0, -0.05, 0.05), at("HockB", s), 0.235, 0.115), "LegB*", fur, 0.14, 0.08)
    m.pair(lambda s: cone(at("HockB", s, 0, 0.03, 0.02), at("PawB", s), 0.118, 0.115), "LegB*", light, 0.08, 0.10)
    m.pair(lambda s: cone(at("ShinF", s, 0.03, 0.12, 0.08), at("ShinF", s, 0.05, -0.20, 0.30), 0.13, 0.02), "LegF*", fur, 0.14, 0.06)
    m.pair(lambda s: cone(at("ShinB", s, 0.02, 0.10, 0.45), at("ShinB", s, 0.03, -0.22, 0.72), 0.17, 0.02), "LegB*", fur, 0.16, 0.06)
    for leg, n in (("LegF*", "PawF"), ("LegB*", "PawB")):
        m.pair(lambda s, n=n: ell(at(n, s, 0, -0.09, -0.12), (0.175, 0.13, 0.22)), leg, light, 0.08, 0.06)
        for dx in (-0.115, 0, 0.115):
            back = abs(dx) * 0.7
            m.pair(lambda s, dx=dx, n=n, b=back: ell(at(n, s, dx, -0.145, -0.31 + b), (0.070, 0.105, 0.165)), leg, light, 0.02, 0.05)
            m.pair(lambda s, dx=dx, n=n, b=back: cone(at(n, s, dx, -0.16, -0.43 + b), at(n, s, dx, -0.225, -0.53 + b), 0.036, 0.010), leg, "2a2630", 0.0, 0.008)

    def paint(P, N, col, idx):
        real, P = P, m.unplace(P, m.on(idx, "Head", "Ear"))
        x, y, z = P.T
        ax = np.abs(x)
        solid = m.of(idx, "2a2630", "17151b")
        head, tail, leg, body = m.on(idx, "Head", "Ear"), m.on(idx, "Tail"), m.on(idx, "Leg"), m.on(idx, "Body")
        # шерсть: узкие длинные пряди. На теле и голове растут назад, на лапах вниз
        around = np.arctan2(x, y - 0.1) / (2 * np.pi) + 0.5
        tone, id_ = tufts(around, z + 0.5 * np.abs(around - 0.5), 26, 0.42, 1, 1.25)
        t2, i2 = tufts(np.arctan2(x, y - 0.5) / (2 * np.pi) + 0.5, z * 0.9 + 0.35 * y, 26, 0.26, 2, 1.25)
        t3, i3 = tufts(np.arctan2(x, y - 0.4) / (2 * np.pi) + 0.5, z, 15, 0.40, 3, 1.25)
        t4, i4 = tufts(ring(P, 0.48, np.where(z < 0, -1.10, 1.45)), -y, 14, 0.34, 4, 1.25)
        for mask, t, i in ((head, t2, i2), (tail, t3, i3), (leg & (y < -0.70 + 0.3 * (id_ - 0.5)), t4, i4)):
            tone, id_ = np.where(mask, t, tone), np.where(mask, i, id_)
        smooth_ = np.maximum(step(-2.25, -2.6, z) * head, step(-1.5, -1.8, y))  # морда и стопы гладкие
        tone = np.where(solid, 1, 1 + (tone - 1) * 0.78 * (1 - 0.85 * smooth_))
        jag = 0.30 * (id_ - 0.5)
        hair = ~solid
        # тёмный чепрак по спине и хвосту, рыжина на плечах и за ушами, светлые низ и «очки»
        col = mix(col, tan, step(0.15, 0.7, noise(P, (1.3, 1.7, 1.1), 4)) * (body | leg) * hair * step(0.75, 0.2, y) * step(-1.3, -0.7, y) * 0.45)
        saddle = step(0.42, 0.72, y + jag - 0.22 * step(-1.1, -1.5, z) + 0.10 * np.sin(z * 2.3)) * (body | tail) * hair
        col = mix(col, dark, saddle * 0.80)
        crown = step(0.80, 1.0, y + 0.5 * jag) * step(-2.45, -2.1, z) * head * hair
        col = mix(col, dark, crown * 0.55)
        bridge = step(0.17, 0.05, ax) * step(0.60, 0.68, y) * step(-2.0, -2.4, z) * head * hair
        col = mix(col, dark, bridge * 0.45)
        cheek = spot(np.c_[ax, y, z], (0.36, 0.46, -2.28), 0.30, 0.5) * head * hair
        col = mix(col, light, cheek * 0.8)
        # тонкая тёмная кайма вокруг глаза 
        q = np.c_[ax, y, z] - v(0.275, 0.715, -2.36)
        rim = step(1.0, 0.72, np.sqrt((q[:, 0] / 0.185) ** 2 + ((q[:, 1] - 0.3 * q[:, 0]) / 0.120) ** 2 + (q[:, 2] / 0.26) ** 2)) * head
        col = mix(col, "15131a", rim * 0.95)
        # край губы и нёбо
        inside = np.stack([-f(real) for f, _ in m.cuts], 1)
        lip = step(-0.045, -0.02, inside[:, 0]) * head * step(-2.12, -2.25, z)
        col = mix(col, "221820", lip)
        col = mix(col, "8c3a44", step(-0.012, 0.0, inside[:, 0]) * (ax < 0.10) * (N[:, 1] < -0.3) * head * (z < -2.2))
        # ноздри и внутренность ушей
        col = mix(col, "050506", spot(np.c_[ax, y, z], (0.065, 0.60, -3.085), 0.036) * solid)
        shell = np.maximum(step(-0.03, 0.0, inside[:, 1]), step(-0.03, 0.0, inside[:, 2])) * (y > 0.95)
        col = mix(col, "6e4a50" if leader else "b98d84", shell * 0.75)
        if leader:
            cut = np.abs(z + 1.05 + 0.5 * (y - 0.2)) < 0.05
            scar = cut * (x > 0.45) * (np.abs(y - 0.1) < 0.5)
            col = mix(col, "d98a80", scar * 0.9)
        m.crisp = np.where((lip > 0.5) | (shell > 0.5), 1, tone)
        return col
    m.paint = paint

    # глаза: миндалевидные, под надбровьем
    eyes = m.part("Head", 260)
    amber = "ff5a30" if leader else "f2b431"
    eyes.pair(lambda s: lens((s * 0.264, 0.715, -2.375), 0.165, 0.150, s * 20), "Head", amber, 0.0, 0.005)

    def eye(P, N, col, idx):
        P = m.unplace(P, np.ones(len(P), bool))
        q = np.c_[np.abs(P[:, 0]), P[:, 1:]]
        at = v(0.30, 0.715, -2.53)
        col = mix(col, "8a4408" if not leader else "8a1808", step(0.085, 0.15, np.linalg.norm(q - at, axis=1)) * 0.8)
        col = mix(col, "0c0a0c", spot(q, at, 0.062))
        return mix(col, "ffffff", spot(q, (0.325, 0.760, -2.515), 0.026))
    eyes.paint = eye
    # верхние зубы: корни в губе, клык чуть виден и с закрытой пастью
    ivory = "f3ead6"
    top = m.part("Head", 620)
    top.pair(lambda s: cone((s * 0.155, 0.34, -2.84), (s * 0.160, 0.135, -2.815), 0.046, 0.010), "Head", ivory, 0.0, 0.01)
    for i, z in enumerate((-2.70, -2.58, -2.46, -2.34)):
        top.pair(lambda s, z=z, i=i: cone((s * 0.125, 0.35, z), (s * 0.125, 0.245 - 0.012 * (i % 2), z + 0.01), 0.040, 0.010), "Head", ivory, 0.0, 0.01)
    for x in (0.03, 0.082):
        top.pair(lambda s, x=x: cone((s * x, 0.34, -2.905), (s * x, 0.255, -2.90), 0.028, 0.014), "Head", ivory, 0.0, 0.01)
    # нижняя челюсть: своя оболочка с языком, зубы сидят в ней
    jaw = m.part("Jaw", 760)
    jaw.add(cone((0, 0.18, -1.92), (0, 0.245, -2.80), 0.225, 0.122), "Jaw", light, 0.05, 0.03)
    for x, z, L in ((0, -2.42, 0.20), (-0.09, -2.26, 0.22), (0.09, -2.26, 0.22), (0, -2.10, 0.22)):  # борода
        jaw.add(cone((x, 0.08, z), (x * 1.5, -0.10, z + L), 0.10, 0.015), "Jaw", light, 0.06, 0.04)
    jaw.cut(lambda P: 0.27 - P[:, 1], 0.02)
    jaw.cut(rbox((0, 0.29, -2.45), (0.075, 0.075, 0.40), 0.04), 0.02)

    def chin(P, N, col, idx):
        P = m.unplace(P, np.ones(len(P), bool))
        x, y, z = P.T
        gum = step(0.225, 0.25, y)
        hair = step(0.35, 0.75, np.sin(z * 30 + 14 * np.abs(x) + 5 * np.sin(y * 17))) * step(-2.72, -2.5, z)
        col = mix(col, fur, (0.30 * hair + 0.35 * step(-2.6, -2.1, z) * step(0.0, 0.2, y)) * (1 - gum))
        col = mix(col, "221820", gum)
        inner = (np.abs(x) < 0.078) * step(0.20, 0.215, y)
        return mix(col, "a8444e", inner * 0.9)
    jaw.paint = chin
    tongue = m.part("Jaw", 240)
    tongue.add(ell((0, 0.245, -2.48), (0.068, 0.035, 0.30)), "Jaw", "d0606a", 0.0, 0.01)
    low = m.part("Jaw", 520)
    low.pair(lambda s: cone((s * 0.085, 0.23, -2.855), (s * 0.098, 0.375, -2.87), 0.036, 0.009), "Jaw", ivory, 0.0, 0.01)
    for i, z in enumerate((-2.74, -2.62, -2.50, -2.38)):
        low.pair(lambda s, z=z: cone((s * 0.100, 0.235, z), (s * 0.100, 0.325, z), 0.032, 0.010), "Jaw", ivory, 0.0, 0.01)
    return m


# ---------------------------------------------------------------- кабан

def boar():
    sk = BEASTS["boar"]
    bones = {"Body": (0, 0, 0), "Head": sk["Head"], "Jaw": (0, -0.15, -2.0)}
    for s, lr in ((-1, "L"), (1, "R")):
        for fb in "FB":
            x, y, z = sk["Leg" + fb]
            bones["Leg" + fb + lr] = (s * x, y, z)
    m = Sculpt(bones, sk["ground"], 0.034, 8000, 0.22)
    m.soft = 7
    m.beast_skeleton(sk)
    fur, dark, light, pink = "95552f", "38201c", "cf9560", "ee9a8c"
    # горб над лопатками, грудь бочкой, зад у́же и ниже
    m.add(ell((0, 0.32, -0.72), (0.96, 1.14, 1.05)), "Body", fur, 0.3)
    m.add(ell((0, 0.12, 0.25), (0.86, 0.92, 1.10)), "Body", fur, 0.5)
    m.add(ell((0, 0.08, 1.02), (0.78, 0.80, 0.80)), "Body", fur, 0.45)
    m.add(ell((0, -0.32, -0.1), (0.66, 0.60, 1.20)), "Body", light, 0.3, 0.12)
    # гребень щетины от лба до крестца
    for i, z in enumerate(np.linspace(-1.55, 1.35, 9)):
        y = 1.36 - 0.15 * (z + 0.7) ** 2 * (0.85 if z > 0 else 1.0)
        L = 0.85 - 0.05 * abs(i - 2)
        for s in (-1, 0, 1):
            m.add(cone((s * 0.2, y - 0.25, z), (s * 0.42, y + 0.42 * L, z + 0.62 * L), 0.24, 0.03), "Body", dark, 0.08, 0.06)
    # голова клином, пятачок, челюсть
    m.add(ell((0, 0.18, -1.95), (0.88, 0.84, 0.85)), "Head", fur, 0.2)
    m.add(cone((0, 0.05, -2.3), (0, -0.12, -2.98), 0.62, 0.42), "Head", fur, 0.2, 0.08)
    m.add(cone((0, -0.32, -2.2), (0, -0.40, -2.75), 0.45, 0.30), "Jaw", light, 0.12, 0.08)
    m.add(ell((0, -0.08, -3.16), (0.46, 0.37, 0.19)), "Head", pink, 0.06, 0.03)
    # клыки: из нижней челюсти наружу и вверх
    m.pair(lambda s: cone((s * 0.36, -0.32, -2.78), (s * 0.72, -0.16, -3.02), 0.15, 0.13), "Head", "fff0cc", 0.02, 0.01)
    m.pair(lambda s: cone((s * 0.72, -0.16, -3.02), (s * 0.82, 0.36, -3.14), 0.13, 0.03), "Head", "fff0cc", 0.05, 0.01)
    m.pair(lambda s: cone((s * 0.14, 0.58, -2.54), (s * 0.62, 0.74, -2.34), 0.15, 0.12), "Head", dark, 0.08, 0.04)  # хмурые брови
    m.pair(lambda s: ell((s * 0.44, 0.42, -2.56), (0.17, 0.15, 0.14)), "Head", "fff4d8", 0.01, 0.008)
    m.pair(lambda s: cone((s * 0.62, 0.72, -1.80), (s * 1.12, 1.12, -1.62), 0.27, 0.05), "Head", fur, 0.08, 0.05)
    for x, y in ((0.0, 0.88), (0.24, 0.84), (-0.24, 0.84)):  # чуб
        m.add(cone((x, y - 0.12, -2.0), (x * 1.7, y + 0.42, -1.75), 0.2, 0.03), "Head", dark, 0.08, 0.05)
    # короткие мощные ноги с копытами, по звеньям скелета
    J = {n: np.array(sk[n]) for n in sk if n[:-1] in ("Leg", "Shin", "Hock", "Paw")}
    at = lambda n, s, dx=0.0, dy=0.0, dz=0.0: (s * (J[n][0] + dx), J[n][1] + dy, J[n][2] + dz)
    m.pair(lambda s: ell(at("LegF", s, 0.02, 0.0, 0.0), (0.40, 0.76, 0.52), rot(-10)), "LegF*", fur, 0.28)
    m.pair(lambda s: cone(at("LegF", s, 0.01, -0.25, 0.02), at("ShinF", s), 0.38, 0.29), "LegF*", fur, 0.18, 0.08)
    m.pair(lambda s: cone(at("ShinF", s), at("HockF", s), 0.28, 0.185), "LegF*", fur, 0.12, 0.08)
    m.pair(lambda s: cone(at("HockF", s), at("PawF", s), 0.185, 0.165), "LegF*", dark, 0.10, 0.10)
    m.pair(lambda s: ell(at("LegB", s, 0.02, -0.25, -0.08), (0.40, 0.72, 0.60), rot(-18)), "LegB*", fur, 0.28)
    m.pair(lambda s: cone(at("ShinB", s, -0.02, 0.10, 0.08), at("ShinB", s), 0.38, 0.29), "LegB*", fur, 0.18, 0.08)
    m.pair(lambda s: cone(at("ShinB", s, 0, 0, 0.03), at("HockB", s), 0.29, 0.165), "LegB*", fur, 0.12, 0.08)
    m.pair(lambda s: cone(at("HockB", s), at("PawB", s), 0.165, 0.155), "LegB*", dark, 0.08, 0.10)
    for leg, n in (("LegF*", "PawF"), ("LegB*", "PawB")):
        for dx in (-0.095, 0.095):
            m.pair(lambda s, dx=dx, n=n: cone(at(n, s, dx, 0.02, -0.02), at(n, s, dx, -0.145, -0.16), 0.115, 0.135), leg, "2e2226", 0.02, 0.02)
    # клочья шерсти: щёки, грудь, локти, бёдра
    m.pair(lambda s: cone((s * 0.72, 0.0, -1.95), (s * 1.12, -0.32, -1.45), 0.28, 0.03), "Head", dark, 0.08, 0.05)
    m.pair(lambda s: cone((s * 0.62, -0.32, -1.95), (s * 0.88, -0.70, -1.5), 0.26, 0.03), "Head", dark, 0.08, 0.05)
    for z in (-1.35, -0.95):
        m.add(cone((0, -0.55, z), (0, -1.15, z + 0.35), 0.3, 0.03), "Body", light, 0.1, 0.06)
    m.pair(lambda s: cone((s * 0.72, -0.78, -0.74), (s * 0.80, -1.10, -0.42), 0.18, 0.03), "LegF*", dark, 0.08, 0.05)
    m.pair(lambda s: cone((s * 0.68, -0.50, 1.35), (s * 0.76, -0.86, 1.68), 0.20, 0.03), "LegB*", dark, 0.08, 0.05)
    # хвостик
    m.add(cone((0, 0.42, 1.66), (0.1, 0.30, 2.1), 0.11, 0.07), "Body", fur, 0.08)
    m.add(cone((0.1, 0.30, 2.1), (0.05, 0.0, 2.35), 0.14, 0.03), "Body", dark, 0.05)

    def paint(P, N, col, idx):
        ax = np.c_[np.abs(P[:, 0]), P[:, 1:]]
        eye = np.isin(idx, [i for i, p in enumerate(m.prims) if np.allclose(p[2], hexc("fff4d8"))])
        bare = eye | m.of(idx, "fff0cc", pink, "2e2226")
        plain = ~bare
        x, y, z = P.T
        tone, id_ = tufts(np.arctan2(x, y - 0.1) / (2 * np.pi) + 0.5, z + 0.9 * np.abs(np.arctan2(x, y) / (2 * np.pi)), 26, 0.42, 1, 1.1, 4.0)
        head, leg = m.on(idx, "Head"), m.on(idx, "Leg")
        t2, i2 = tufts(np.arctan2(x, y - 0.1) / (2 * np.pi) + 0.5, z * 0.9 - 0.2 * np.abs(x), 20, 0.28, 2)
        t3, i3 = tufts(ring(P, 0.64, np.where(z < 0, -1.05, 1.35)), -y, 13, 0.32, 3)
        for mask, t, i in ((head, t2, i2), (leg, t3, i3)):
            tone, id_ = np.where(mask, t, tone), np.where(mask, i, id_)
        tone = np.where(bare, 1, 1 + (tone - 1) * (1 - 0.6 * step(-2.55, -2.85, z)))
        jag = 0.6 * (id_ - 0.5)
        col = mix(col, dark, step(-1.0, -1.08, y + jag * 0.6) * 0.8 * plain)  # чулки
        col = mix(col, dark, step(0.95, 1.03, y + jag * 0.8) * 0.65 * plain * m.on(idx, "Body"))  # спина
        col = mix(col, light, step(-0.30, -0.38, y - jag * 0.7) * step(-0.1, -0.3, N[:, 1]) * m.on(idx, "Body") * 0.85 * plain)
        # складки пятачка, кольца на клыках, обводка глаз, пасть, старый шрам
        tusk = m.of(idx, "fff0cc")
        col = mix(col, "c98d52", step(0.45, 0.75, np.sin(y * 34 + ax[:, 0] * 8)) * tusk * 0.55)
        col = mix(col, "a84f4c", (np.abs(np.hypot(ax[:, 0] / 0.44, (y + 0.08) / 0.35) - 1) < 0.05) * m.of(idx, pink) * 0.35)
        col = mix(col, "a84f4c", step(0.6, 0.8, np.sin(z * 22 + 6 * y)) * (z > -3.02) * (z < -2.6) * (y > 0.1) * head * plain * 0.45)
        col = mix(col, "1d1214", spot(ax, (0.44, 0.42, -2.56), 0.235, 0.08) * plain * head * 0.85)
        col = mix(col, "2a1214", (np.abs(y + 0.25 + 0.16 * (z + 2.7)) < 0.026) * (z < -2.25) * (z > -2.98) * head * plain * 0.95)
        for d0 in (0.0, 0.22, 0.44):
            scar = (np.abs((z - 0.35 - d0) - 0.55 * (y - 0.2)) < 0.035) * (np.abs(y - 0.2) < 0.42 - 0.3 * abs(d0 - 0.22)) * (x > 0.6)
            col = mix(col, "f0a48e", scar * m.on(idx, "Body") * 0.95)
        m.crisp = tone
        col = mix(col, "5a2a2c", spot(ax, (0.17, -0.06, -3.36), 0.115))  # ноздри
        inner = step(0.35, 0.7, -N[:, 2]) * spot(ax, (0.9, 0.93, -1.75), 0.34, 0.5) * (P[:, 1] > 0.72)
        col = mix(col, pink, inner * 0.8)
        col = mix(col, "c42a1e", spot(ax, (0.42, 0.41, -2.69), 0.105) * eye)
        col = mix(col, "140d10", spot(ax, (0.42, 0.41, -2.71), 0.055) * eye)
        return col
    m.paint = paint
    return m


# ---------------------------------------------------------------- великаны

def arm_bones(m_bones, up, elbow, wrist, fingers, thumb):
    """Локоть, кисть и пальцы обеих рук. fingers: {имя: (точка сгиба, старшая)}; точки — правой руки."""
    for s, lr in ((-1, "L"), (1, "R")):
        side = lambda c: (s * c[0], c[1], c[2])
        m_bones["Fore" + lr], up["Fore" + lr] = side(elbow), "Arm" + lr
        m_bones["Hand" + lr], up["Hand" + lr] = side(wrist), "Fore" + lr
        for n, (at, over) in fingers.items():
            m_bones[n + lr], up[n + lr] = side(at), over + lr
        m_bones["Thumb" + lr], up["Thumb" + lr] = side(thumb), "Hand" + lr


# ---------------------------------------------------------------- голем

def golem():
    bones = {"Body": (0, 0, 0), "Head": (0, 2.2, -0.3)}
    for s, lr in ((-1, "L"), (1, "R")):
        bones["Arm" + lr] = (s * 3.3, 1.7, 0)
        bones["Leg" + lr] = (s * 1.25, -2.0, 0)
    up = {"Jaw": "Head", "Brow": "Head"}
    bones["Jaw"], bones["Brow"] = (0, 2.55, -0.85), (0, 3.32, -1.35)
    arm_bones(bones, up, (3.80, -0.35, -0.05), (4.0, -2.35, -0.3), {"Fing": ((4.0, -3.30, -0.35), "Hand")}, (3.35, -2.65, -1.05))
    m = Sculpt(bones, -5.4, 0.066, 8200, bone_blend=0.12)
    m.up = up
    st, st2, st3 = "8b8a9c", "b0a59c", "646278"
    moss, moss2 = "5fa82e", "a2dc46"
    # торс из валунов: широкие плечи, узкий пояс
    m.add(rbox((0, 0.95, 0.1), (2.50, 1.55, 1.65), 0.42, rot(-8, 0, 3)), "Body", st, 0.1)
    m.add(rbox((0, -1.15, 0.05), (1.75, 1.0, 1.25), 0.26, rot(4, 6, 0)), "Body", st3, 0.08)
    m.add(rbox((0, -2.05, 0.05), (1.95, 0.55, 1.2), 0.2, rot(0, -4, 0)), "Body", st, 0.06)
    m.pair(lambda s: rbox((s * 1.55, 1.0, -1.15), (0.78, 1.0, 0.65), 0.24, rot(-10, s * -16, s * 10)), "Body", st2, 0.05)
    m.add(rbox((0, 0.92, -1.78), (0.98, 1.12, 0.42), 0.18, rot(-5, 0, 0)), "Body", st3, 0.04)  # плита с руной
    m.add(rbox((0.2, 1.55, 1.25), (1.9, 1.15, 0.9), 0.28, rot(14, 8, 4)), "Body", st3, 0.06)
    # голова: утоплена в плечи, тяжёлая бровь, челюсть
    m.add(rbox((0, 2.95, -0.75), (1.05, 0.85, 0.95), 0.2, rot(-4, 0, 0)), "Head", st2, 0.05)
    m.add(ell((0, 2.42, -1.30), (0.72, 0.16, 0.42)), "Head", "2a2734", 0.0, 0.01)  # тень рта за челюстью
    m.pair(lambda s: ell((s * 0.47, 2.90, -1.74), (0.38, 0.22, 0.20)), "Head", "7df3ff", 0.0, 0.01)
    # руки: плечо-валун, предплечье, кулачище с пальцами
    m.pair(lambda s: rbox((s * 3.45, 1.75, 0), (1.05, 1.12, 1.20), 0.40, rot(12, s * 22, s * -20)), "Arm*", st2, 0.05)
    m.pair(lambda s: rbox((s * 3.72, 0.35, -0.05), (0.66, 0.95, 0.72), 0.2, rot(0, 0, s * 6)), "Arm*", st3, 0.06)
    m.pair(lambda s: rbox((s * 3.98, -1.35, -0.2), (0.88, 1.12, 0.98), 0.34, rot(-10, s * 24, s * 9)), "Fore*", st, 0.05)
    m.pair(lambda s: rbox((s * 4.02, -2.95, -0.35), (0.92, 0.68, 0.98), 0.28, rot(-4, s * -10, s * -4)), "Hand*", st2, 0.05)
    for sd, lr in ((-1, "L"), (1, "R")):  # пальцы — отдельные камни: сжимаются в кулак и разжимаются
        fing = m.part("Fing" + lr, 420)
        for i, z in enumerate((-1.02, -0.35, 0.32)):
            fing.add(rbox((sd * 3.98, -3.66, z), (0.42, 0.52, 0.29), 0.16, rot(0, 0, sd * (6 - 3 * i))), "Fing" + lr, st, 0.0)
        big = m.part("Thumb" + lr, 170)
        big.add(rbox((sd * 3.22, -3.05, -1.18), (0.27, 0.56, 0.33), 0.16, rot(-18, 0, sd * 10)), "Thumb" + lr, st, 0.0)
    brow = m.part("Brow", 260)
    brow.add(rbox((0, 3.32, -1.52), (1.14, 0.27, 0.44), 0.16, rot(-10, 0, 0)), "Brow", st, 0.0)
    jaw = m.part("Jaw", 300)
    jaw.add(rbox((0, 2.33, -1.40), (0.90, 0.40, 0.56), 0.18, rot(6, 0, 0)), "Jaw", st, 0.0)
    # ноги-колонны
    m.pair(lambda s: rbox((s * 1.22, -2.85, 0), (0.88, 0.95, 0.95), 0.3, rot(0, s * 20, s * 8)), "Leg*", st2, 0.06)
    m.pair(lambda s: rbox((s * 1.30, -4.35, 0), (1.0, 1.0, 1.08), 0.28, rot(0, s * -12, 0)), "Leg*", st, 0.05)
    for dx in (-0.62, 0, 0.62):
        m.pair(lambda s, dx=dx: rbox((s * 1.34 + dx, -5.05, -1.05), (0.32, 0.33, 0.42), 0.18), "Leg*", st2, 0.03)
    # осколки камня, торчащие из плеч, локтей, пояса и коленей
    m.pair(lambda s: rbox((s * 4.05, 2.1, -0.55), (0.42, 0.62, 0.5), 0.1, rot(20, s * 30, s * -38)), "Arm*", st, 0.02)
    m.pair(lambda s: rbox((s * 4.1, 1.55, 0.6), (0.36, 0.5, 0.42), 0.1, rot(-15, s * -20, s * -30)), "Arm*", st3, 0.02)
    m.pair(lambda s: rbox((s * 4.62, -0.75, 0.2), (0.34, 0.55, 0.45), 0.1, rot(12, s * 12, s * -14)), "Fore*", st3, 0.02)
    m.pair(lambda s: rbox((s * 3.95, -1.2, -1.1), (0.52, 0.62, 0.25), 0.1, rot(-8, s * 14, s * 12)), "Fore*", st2, 0.02)
    m.pair(lambda s: rbox((s * 1.35, -3.65, -1.05), (0.62, 0.42, 0.28), 0.1, rot(-10, 0, s * -8)), "Leg*", st3, 0.02)
    m.pair(lambda s: rbox((s * 1.45, -1.55, -1.05), (0.42, 0.42, 0.3), 0.1, rot(8, s * -12, s * 14)), "Body", st2, 0.02)
    m.pair(lambda s: rbox((s * 0.95, -0.55, -1.2), (0.62, 0.4, 0.25), 0.1, rot(-6, s * -10, s * -8)), "Body", st, 0.02)
    m.pair(lambda s: rbox((s * 1.02, 2.70, -0.60), (0.2, 0.5, 0.45), 0.08, rot(0, 0, s * -10)), "Head", st3, 0.02)
    # мох шапками и камешки
    for c, r, b in (((-1.5, 2.45, 0.35), (1.15, 0.34, 0.95), "Body"), ((1.25, 2.5, 0.75), (1.2, 0.36, 0.9), "Body"),
                    ((0.1, 3.78, -0.65), (0.82, 0.26, 0.72), "Head"),
                    ((3.3, 2.82, 0.05), (0.95, 0.3, 0.95), "ArmR"), ((-3.25, 2.82, -0.05), (1.0, 0.32, 0.95), "ArmL")):
        m.add(ell(c, r), b, moss, 0.1, 0.05)
    for c, b in (((-1.9, 2.72, 0.0), "Body"), ((1.7, 2.8, 0.9), "Body"), ((0.35, 3.98, -0.5), "Head"),
                 ((3.6, 3.05, 0.2), "ArmR"), ((-3.0, 3.06, -0.25), "ArmL"), ((-3.6, 2.98, 0.3), "ArmL")):
        m.add(ell(c, (0.36, 0.3, 0.36)), b, moss2, 0.08, 0.05)
    # два кристалла на спине
    m.add(cone((-0.75, 2.2, 1.5), (-1.15, 3.6, 2.35), 0.36, 0.05), "Body", "56d8f0", 0.0, 0.01)
    m.add(cone((0.1, 2.2, 1.7), (0.15, 3.15, 2.55), 0.30, 0.05), "Body", "56d8f0", 0.0, 0.01)
    m.add(cone((-0.2, 2.1, 1.6), (-0.5, 2.9, 2.75), 0.22, 0.04), "Body", "56d8f0", 0.0, 0.01)
    m.add(cone((0.75, 2.1, 1.6), (1.05, 2.85, 2.35), 0.20, 0.04), "Body", "56d8f0", 0.0, 0.01)

    def paint(P, N, col, idx):
        glow = np.isin(idx, [i for i, p in enumerate(m.prims) if p[2][2] > 0.9])
        rock = m.of(idx, st, st2, st3)
        _, leaf, h = cells(P, (3.4, 3.4, 3.4), 2)
        # мох стекает по верхним граням, край рваный по листьям
        top = (N[:, 1] + 0.30 * noise(P, (1.7, 1.7, 1.7), 4) + 0.35 * (h[:, 0] - 0.5) > 0.80) & rock & (P[:, 1] > -2.2) & ~((P[:, 1] < 3.42) & (P[:, 2] < -0.9) & (np.abs(P[:, 0]) < 1.6) & (P[:, 1] > 1.9)) & (idx != 5)
        col = mix(col, moss, top * 1.0)
        ms = (~glow & ~rock) | top
        col = mix(col, "c4ee62", ms * (h[:, 1] > 0.80) * 0.7)
        col = mix(col, "3c7a26", ms * (h[:, 1] < 0.28) * 0.6)
        leafy = 1.18 - 0.85 * step(0.25, 0.75, leaf)
        slab = idx == 5  # плита с руной ровнее остального камня
        rough = stone(P, N, 0.95, 2)
        rough = np.where(slab, 1 + (rough - 1) * 0.35, rough)
        # кристаллы и глаза: грани вместо гладкого конуса
        _, _, hc = cells(P, (2.2, 1.0, 2.2), 8)
        m.crisp = np.where(ms, leafy, np.where(rock, rough, np.where(P[:, 2] > 0, 0.72 + 0.5 * hc[:, 0], 1)))
        # светящаяся руна на груди: ромб со стрелой
        front = (P[:, 2] < -1.0) & (np.abs(P[:, 1] - 0.95) < 1.3) & (np.abs(P[:, 0]) < 1.2) & (idx == 5)
        x, y = P[:, 0], P[:, 1] - 0.95
        r = np.abs(x) / 0.60 + np.abs(y) / 0.80  # ромб
        ring = np.exp(-((r - 1) / 0.13) ** 4)
        bar = (np.abs(x) < 0.07) * (np.abs(y) < 0.38) + np.exp(-((np.abs(x) - (0.25 - y * 0.55)) / 0.07) ** 4) * (np.abs(y - 0.05) < 0.22)
        rune = np.clip(ring + bar, 0, 1) * front
        halo = np.exp(-np.clip(r - 1, 0, 9) / 0.35) * front
        col = mix(col, "35b8d8", halo * 0.35)
        col = mix(col, "a8fbff", rune)
        col = np.where(glow[:, None], np.clip(col * 1.25, 0, 1), col)
        return col
    m.paint = paint

    def bare(q):
        def f(P, N, col, idx):
            q.crisp = stone(P, N, 0.95, 2)
            return col
        return f
    for q in m.parts:
        q.paint = bare(q)
    return m


# ---------------------------------------------------------------- тролль

def troll():
    bones = {"Body": (0, 0, 0), "Head": (0, 2.0, -0.5)}
    for s, lr in ((-1, "L"), (1, "R")):
        bones["Arm" + lr] = (s * 2.6, 1.5, 0)
        bones["Leg" + lr] = (s * 1.0, -1.8, 0)
    up = {"Jaw": "Head", "Club": "HandR"}
    bones["Jaw"] = (0, 2.42, -0.55)
    EYE = (0.46, 3.05, -1.66)
    for s, lr in ((-1, "L"), (1, "R")):
        for n, c in (("Eye", EYE), ("LidU", EYE), ("LidD", EYE), ("Brow", (0.46, 3.36, -1.60))):
            bones[n + lr], up[n + lr] = (s * c[0], c[1], c[2]), "Head"
    FZ = (-1.02, -0.47, 0.08)  # пальцы от указательного к мизинцу
    fingers = {}
    for i, z in enumerate(FZ):
        fingers["F%d" % (i + 1)] = ((3.44, -2.96, z), "Hand")
        fingers["T%d" % (i + 1)] = ((3.33, -3.46, z), "F%d" % (i + 1))
    arm_bones(bones, up, (3.2, -0.55, -0.05), (3.45, -1.95, -0.38), fingers, (3.32, -2.36, -1.08))
    GRIP = v(2.80, -3.06, -0.47)
    bones["Club"] = tuple(float(x) for x in GRIP)
    m = Sculpt(bones, -5.0, 0.06, 8200, bone_blend=0.35)
    m.up = up
    skin, belly, dark = "78ac42", "c6cf72", "3f6a38"
    lea, lea2, cloth, metal = "8a4f2c", "5d3320", "b5542c", "e0b050"
    wood, wood2 = "9a6236", "6d4128"
    # туловище: пузо вперёд, покатые плечи
    m.add(ell((0, 0.95, 0.15), (2.15, 1.45, 1.45)), "Body", skin, 0.5)
    m.add(ell((0, -0.45, -0.25), (2.10, 1.75, 1.80)), "Body", skin, 0.7)
    m.add(ell((0, -0.55, -0.62), (1.62, 1.42, 1.55)), "Body", belly, 0.3, 0.12)
    m.pair(lambda s: ell((s * 0.85, 1.02, -0.92), (0.95, 0.66, 0.55)), "Body", skin, 0.3)
    m.add(ell((0, 1.65, 0.55), (1.35, 1.05, 1.05)), "Body", skin, 0.5)  # горб
    m.add(ell((0, -1.55, 0.0), (1.80, 0.85, 1.35)), "Body", skin, 0.4)
    # пояс, пряжка, повязка
    m.add(torus((0, -1.45, -0.1), 1.92, 1.58, 0.24, 1.35, rot(-7, 0, 0)), "Body", lea, 0.03, 0.02)
    m.add(rbox((0, -1.62, -1.80), (0.48, 0.42, 0.18), 0.12, rot(-8, 0, 0)), "Body", metal, 0.02, 0.01)
    m.add(rbox((0, -2.65, -1.32), (0.88, 1.0, 0.13), 0.1, rot(-10, 0, 0)), "Body", cloth, 0.05, 0.02)
    m.add(rbox((0, -2.60, 1.22), (0.95, 0.95, 0.13), 0.1, rot(8, 0, 0)), "Body", cloth, 0.05, 0.02)
    # голова: вперёд и вниз, нос картошкой, челюсть с клыками
    m.add(cone((0, 1.75, -0.35), (0, 2.45, -0.75), 1.0, 0.85), "Head", skin, 0.4)
    m.add(ell((0, 2.95, -0.85), (1.02, 1.0, 1.0)), "Head", skin, 0.3)
    m.add(ell((0, 2.56, -1.20), (1.02, 0.50, 0.86)), "Head", skin, 0.25)
    m.add(cone((0, 2.95, -1.68), (0, 2.42, -2.32), 0.26, 0.42), "Head", "a5b85e", 0.12, 0.08)
    m.add(cone((0, 2.42, -2.32), (0, 2.18, -2.40), 0.42, 0.30), "Head", "c08a5c", 0.1, 0.15)
    m.cut(ell((0, 2.02, -1.28), (0.80, 0.34, 0.66)), 0.05)  # пасть: нёбо
    m.pair(lambda s: cone((s * 0.9, 2.95, -0.75), (s * 2.0, 3.42, -0.45), 0.34, 0.05), "Head", skin, 0.12, 0.08)
    # кольцо в ухе и бородавки
    m.add(torus((1.72, 3.0, -0.52), 0.2, 0.2, 0.05, 1.0, rot(90, 0, 0)), "Head", metal, 0.0, 0.01)
    for c, q in (((0.75, 2.62, -1.72), 0.12), ((-0.86, 2.75, -1.55), 0.10), ((-0.3, 3.62, -1.52), 0.11)):
        m.add(ell(c, (q, q, q)), "Head", "a5b85e", 0.05, 0.02)
    # чуб, подвязанный кверху
    m.add(cone((0, 3.8, -0.72), (0, 4.10, -0.62), 0.30, 0.22), "Head", lea2, 0.05, 0.02)
    for x, z in ((0, -0.95), (0.45, -0.45), (-0.45, -0.45), (0.2, 0.15), (-0.2, 0.15)):
        m.add(cone((x * 0.3, 4.05, -0.62), (x * 1.5, 4.85 - abs(x) * 0.5, z), 0.24, 0.04), "Head", "e07a2c", 0.06, 0.03)
    # руки: плечо, предплечье толще плеча, наруч, кулак (руки не касаются пояса, иначе меш срастётся и потянется)
    m.pair(lambda s: ell((s * 2.35, 1.25, 0.05), (0.92, 0.98, 0.92)), "Arm*", skin, 0.4)
    m.pair(lambda s: cone((s * 2.6, 0.9, 0.0), (s * 3.2, -0.55, -0.05), 0.72, 0.62), "Arm*", skin, 0.3)
    m.pair(lambda s: cone((s * 3.2, -0.55, -0.05), (s * 3.45, -1.85, -0.35), 0.76, 0.56), "Fore*", skin, 0.25)
    m.pair(lambda s: cone((s * 3.4, -1.25, -0.22), (s * 3.45, -1.85, -0.36), 0.80, 0.72), "Fore*", lea, 0.02, 0.02)
    m.pair(lambda s: rbox((s * 3.46, -2.45, -0.46), (0.40, 0.62, 0.78), 0.32), "Hand*", skin, 0.12, 0.05)
    # ремешки на наручах и заклёпки на поясе
    m.pair(lambda s: torus((s * 3.44, -1.72, -0.33), 0.74, 0.74, 0.09, 1.0, rot(-14, 0, s * 9)), "Fore*", lea2, 0.0, 0.01)
    m.pair(lambda s: torus((s * 3.38, -1.18, -0.2), 0.80, 0.80, 0.09, 1.0, rot(-14, 0, s * 9)), "Fore*", lea2, 0.0, 0.01)
    for a in (-60, -25, 25, 60, 120, 180, 240):
        t = np.radians(a)
        m.add(ell((np.sin(t) * 2.12, -1.45 + 0.21 * np.cos(t), -0.1 - np.cos(t) * 1.78), (0.13, 0.13, 0.13)), "Body", metal, 0.0, 0.01)
    # дальше — отдельные части, каждая на своей кости. Пальцы: два сустава и ноготь
    nail = "e8dcb0"
    for sd, lr in ((-1, "L"), (1, "R")):
        for i, z in enumerate(FZ):
            q = 0.265 - 0.014 * i
            f = m.part("F%d%s" % (i + 1, lr), 120)
            f.add(cone((sd * 3.46, -2.78, z), (sd * 3.33, -3.46, z), q * 1.02, q), f.rigid, skin, 0.0)
            f = m.part("T%d%s" % (i + 1, lr), 150)
            f.add(cone((sd * 3.33, -3.46, z), (sd * 3.14, -3.92, z), q * 0.98, q * 0.80), f.rigid, skin, 0.0)
            f.add(ell((sd * 3.27, -4.03, z), (0.08, 0.15, 0.15), rot(0, 0, sd * -22)), f.rigid, nail, 0.02, 0.01)
        f = m.part("Thumb" + lr, 200)
        f.add(cone((sd * 3.34, -2.32, -1.05), (sd * 3.12, -2.82, -1.40), 0.29, 0.26), f.rigid, skin, 0.06)
        f.add(cone((sd * 3.12, -2.82, -1.40), (sd * 2.92, -3.20, -1.42), 0.26, 0.20), f.rigid, skin, 0.03)
        f.add(ell((sd * 2.95, -3.25, -1.57), (0.14, 0.16, 0.08)), f.rigid, nail, 0.02, 0.01)
        # лицо: глазное яблоко, веки, бровь
        c = v(sd * EYE[0], EYE[1], EYE[2])
        f = m.part("Eye" + lr, 220)
        f.add(ell(c, (0.25, 0.25, 0.25)), f.rigid, "fff4d8", 0.0)
        for n, keep in (("LidU", 1), ("LidD", -1)):
            f = m.part(n + lr, 220)
            f.add(ell(c, (0.30, 0.30, 0.30)), f.rigid, "6d9c3c", 0.0)
            f.cut(ell(c, (0.262, 0.262, 0.262)), 0.01)
            edge = c[1] + (0.02 if keep > 0 else -0.12)
            f.cut(lambda P, keep=keep, edge=edge: (P[:, 1] - edge) * keep, 0.03)
        f = m.part("Brow" + lr, 260)
        f.add(cone((sd * 0.15, 3.35, -1.80), (sd * 0.84, 3.45, -1.46), 0.18, 0.13), f.rigid, dark, 0.05, 0.05)
        f.add(cone((sd * 0.30, 3.44, -1.84), (sd * 0.62, 3.54, -1.70), 0.13, 0.09), f.rigid, dark, 0.08, 0.05)
    # нижняя челюсть с губой, клыками и языком
    jaw = m.part("Jaw", 900)
    jaw.add(ell((0, 2.06, -1.14), (0.94, 0.44, 0.92)), "Jaw", skin, 0.0)
    jaw.add(cone((-0.60, 2.10, -1.84), (0.60, 2.10, -1.84), 0.17, 0.17), "Jaw", "94a857", 0.10, 0.05)
    jaw.cut(lambda P: 2.24 - P[:, 1], 0.05)
    jaw.cut(ell((0, 2.26, -1.22), (0.66, 0.16, 0.56)), 0.04)
    tusk = m.part("Jaw", 220)
    tusk.pair(lambda s: cone((s * 0.58, 2.08, -1.90), (s * 0.70, 2.74, -2.08), 0.16, 0.04), "Jaw", "fff0cc", 0.0, 0.01)
    tongue = m.part("Jaw", 160)
    tongue.add(ell((0, 2.12, -1.28), (0.36, 0.13, 0.44)), "Jaw", "c05a5e", 0.0)
    # дубина: вперёд и чуть вверх, как у модели из деталей; держится за ладонь
    club = m.part("Club", 1100)
    o = GRIP - v(3.4, -2.53, -0.45)
    club.add(cone(v(3.4, -2.95, 0.55) + o, v(3.4, -1.45, -3.0) + o, 0.26, 0.46), "Club", wood, 0.03, 0.02)
    club.add(cone(v(3.4, -1.5, -2.9) + o, v(3.4, -0.72, -4.55) + o, 0.58, 0.78), "Club", wood, 0.15, 0.04)
    for a, z, y in ((20, -3.25, -1.33), (150, -3.7, -1.12), (260, -4.1, -0.93), (75, -4.35, -0.82), (330, -4.5, -0.75)):
        d = v(np.cos(np.radians(a)), np.sin(np.radians(a)) * 0.9, np.sin(np.radians(a)) * 0.42)
        c = v(3.4, y, z) + o
        club.add(cone(c + d * 0.5, c + d * 1.18, 0.21, 0.04), "Club", "d8d2c8", 0.02, 0.02)
    club.add(torus(v(3.4, -1.43, -3.05) + o, 0.56, 0.56, 0.13, 1.4, rot(-65, 0, 0)), "Club", "77747e", 0.02, 0.01)
    # ноги короткие, стопы с пальцами
    m.pair(lambda s: ell((s * 1.02, -2.45, 0.02), (0.92, 1.25, 1.0)), "Leg*", skin, 0.35)
    m.pair(lambda s: cone((s * 1.08, -3.1, 0.05), (s * 1.12, -4.35, 0.1), 0.74, 0.60), "Leg*", skin, 0.25)
    m.pair(lambda s: ell((s * 1.15, -4.62, -0.32), (0.74, 0.40, 1.0)), "Leg*", skin, 0.2)
    for dx, r in ((-0.48, 0.30), (0.0, 0.27), (0.44, 0.24)):
        m.pair(lambda s, dx=dx, r=r: ell((s * (1.15 + dx), -4.72, -1.25 + abs(dx) * 0.35), (r, r, r * 1.2)), "Leg*", skin, 0.08, 0.05)
        m.pair(lambda s, dx=dx, r=r: ell((s * (1.15 + dx), -4.62, -1.52 + abs(dx) * 0.35), (r * 0.6, r * 0.5, r * 0.45)), "Leg*", "e8dcb0", 0.02, 0.01)

    def paint(P, N, col, idx):
        ax = np.c_[np.abs(P[:, 0]), P[:, 1:]]
        eye = np.isin(idx, [i for i, p in enumerate(m.prims) if np.allclose(p[2], hexc("fff4d8"))])
        sk = np.isin(idx, [i for i, p in enumerate(m.prims) if np.allclose(p[2], hexc(skin)) or np.allclose(p[2], hexc(belly))])
        # кожа: крупные чешуйки-бугорки, на спине тёмные и резкие, спереди мельче и слабее
        b, c1, h = cells(P, (2.1, 2.1, 2.1), 3)
        backy = step(0.1, 0.5, N[:, 2] + 0.5 * (h[:, 0] - 0.5)) * step(-1.6, -1.2, P[:, 1])
        col = mix(col, dark, backy * sk * 0.60)
        gap = 1 - step(0.03, 0.10, b)
        amp = 0.22 + 0.33 * backy
        skin_ = 1 + amp * (0.14 * (h[:, 1] - 0.5) + 0.12 * (1 - step(0.1, 0.45, c1)) - 0.34 * gap)
        x, y, z = P.T
        # складки: брюхо, шея, запястья, колени
        for y0, w, lim in ((-1.02, 0.045, 1.35), (-0.18, 0.035, 1.0), (0.42, 0.045, 1.5)):
            d = y - y0 - 0.10 * ax[:, 0] ** 2
            on = (z < -1.0) * (ax[:, 0] < lim) * m.on(idx, "Body") * sk
            skin_ = skin_ - 0.40 * (np.abs(d) < w * (1 - ax[:, 0] / lim * 0.7)) * on + 0.12 * ((d > -3 * w) & (d < -w)) * on
        for y0 in (-3.35, -3.52):
            skin_ = skin_ - 0.32 * (np.abs(y - y0 - 0.04 * np.sin(9 * x)) < 0.035) * (z < -0.35) * m.on(idx, "Leg") * sk
        # остальное: потёртая кожа, ткань с нитью, кованый металл
        le_, me_, cl_ = m.of(idx, lea, lea2), m.of(idx, metal, "77747e"), m.of(idx, cloth)
        bl, _, hl = cells(P, (1.7, 1.7, 1.7), 11)
        tone = np.where(sk, skin_, 1.0)
        tone = np.where(le_, 1 + 0.20 * (hl[:, 0] - 0.5) + 0.22 * (1 - step(0.02, 0.06, bl)), tone)
        tone = np.where(me_, 1 + 0.45 * (hl[:, 1] - 0.5), tone)
        tone = np.where(cl_, 1 + 0.10 * np.sign(np.sin(x * 26)) * np.sign(np.sin(y * 26)) - 0.25 * (np.abs(np.sin(x * 4.2 + 0.5 * y)) < 0.10), tone)
        m.crisp = tone
        for c, r in (((1.0, 2.1, 1.35), 0.26), ((0.35, 2.45, 1.3), 0.2), ((0.75, 1.2, 1.7), 0.3), ((1.55, 1.75, 0.95), 0.2)):
            col = mix(col, "2f5630", spot(ax, c, r * 1.1, 0.08) * sk * 0.85)  # пятна
        # боевые полосы охрой: плечи и щёки (синий и красный заняты командами)
        wob = 0.10 * noise(P, (2.2, 2.2, 2.2), 6)
        for k, y0 in enumerate((1.55, 1.0, 0.42)):
            yy = P[:, 1] - y0 + 0.35 * (ax[:, 0] - 2.6) + wob
            w = 0.17 - 0.015 * k
            taper = step(1.3, -0.5, P[:, 2])
            band = (1 - step(w * 0.8, w, np.abs(yy) / np.maximum(taper, 0.05))) * (ax[:, 0] > 2.0) * sk * (P[:, 1] < 2.3)
            col = mix(col, "f2a02c", band * 0.95)
        ck = (1 - step(0.05, 0.075, np.abs(P[:, 1] - 2.62 + 0.3 * (ax[:, 0] - 0.8)))) * (ax[:, 0] > 0.62) * (P[:, 2] < -0.9) * (ax[:, 0] < 1.05)
        col = mix(col, "f2a02c", ck * sk * 0.95)
        # пупок, соски не рисуем
        col = mix(col, "6f7d3c", spot(P, (0, -0.75, -2.17), 0.16))
        mouth = spot(P, (0, 2.10, -1.28), 0.62, 0.2) * (N[:, 1] < -0.2) * (P[:, 1] > 1.9)
        col = mix(col, "4a1a20", mouth)
        # ткань: полосы по краю
        cl = np.isin(idx, [i for i, p in enumerate(m.prims) if np.allclose(p[2], hexc(cloth))])
        rim = np.maximum(step(0.70, 0.76, ax[:, 0]), step(-3.32, -3.40, P[:, 1]))
        col = mix(col, "f0c060", rim * cl * 0.9)
        # строчка на коже
        le = np.isin(idx, [i for i, p in enumerate(m.prims) if np.allclose(p[2], hexc(lea))])
        col = np.where(le[:, None], col * (1 + 0.10 * noise(P, (3, 9, 3), 2))[:, None], col)
        col = mix(col, "24301a", spot(ax, (0.46, 3.05, -1.70), 0.36, 0.08) * sk * 0.85)  # обводка глаз
        return col
    m.paint = paint

    def eye(P, N, col, idx):
        q = np.c_[np.abs(P[:, 0]), P[:, 1:]]
        at = (0.45, 3.04, -1.91)
        col = mix(col, "e8a820", spot(q, at, 0.145, 0.02))
        col = mix(col, "7a4408", spot(q, at, 0.145, 0.02) * (1 - spot(q, at, 0.115, 0.02)))
        col = mix(col, "1c1408", spot(q, at, 0.075, 0.02))
        return mix(col, "ffffff", spot(q, (0.49, 3.10, -1.90), 0.028, 0.01))

    def hide(q):
        def f(P, N, col, idx):
            b, c1, h = cells(P, (2.1, 2.1, 2.1), 3)
            on = q.of(idx, skin)
            q.crisp = np.where(on, 1 + 0.10 * (h[:, 1] - 0.5) + 0.05 * (1 - step(0.1, 0.45, c1)), 1.0)
            if q.rigid == "Jaw":
                col = mix(col, "4a1a20", spot(P, (0, 2.24, -1.20), 0.70, 0.12) * (N[:, 1] > 0.25) * (P[:, 1] > 2.02))
            return col
        return f

    def oak(P, N, col, idx):
        wd = club.of(idx, wood)
        gr = noise(np.c_[P[:, 0], P[:, 1] * 0.92 + P[:, 2] * 0.38, P[:, 2] * 0.92 - P[:, 1] * 0.38], (9, 9, 1.1), 7)
        col = mix(col, wood2, step(0.18, 0.28, gr) * wd * 0.75)
        col = mix(col, "3d2216", (np.abs(gr - 0.2) < 0.05) * wd * 0.8)
        return mix(col, "d09258", step(-0.5, -0.58, gr) * wd * 0.6)
    for q in m.parts:
        if q.rigid.startswith("Eye"):
            q.paint = eye
        elif q is club:
            q.paint = oak
        elif q is not tusk and q is not tongue and not q.rigid.startswith("Brow"):
            q.paint = hide(q)
    return m


CREEPS = {"Creep_Wolf": wolf, "Creep_WolfLeader": lambda: wolf(True), "Creep_Boar": boar, "Creep_Golem": golem, "Creep_Troll": troll}


# ---------------------------------------------------------------- развёртка, текстура, .glb

def whole(m):
    """Тело и отдельные части одним мешем; id — чья вершина (0 — тело)."""
    V, F, ids, at = [], [], [], 0
    for i, q in enumerate([m] + m.parts):
        v, f = q.mesh()
        V.append(v)
        F.append(f + at)
        ids.append(np.full(len(v), i))
        at += len(v)
    return np.concatenate(V), np.concatenate(F), np.concatenate(ids)


def bake(m, V, F, ids, size=1024):
    """Развёртка и текстура: цвет считается в каждой точке текстуры по самой форме, а не по вершинам."""
    import xatlas
    from scipy.ndimage import distance_transform_edt
    atlas = xatlas.Atlas()
    atlas.add_mesh(V, F.astype(np.uint32))
    po = xatlas.PackOptions()
    po.resolution, po.padding, po.bilinear = size, 4, True
    atlas.generate(pack_options=po)
    vm, FI, UV = atlas[0]
    V2 = V[vm]
    pos = np.zeros((size, size, 3), np.float32)
    whose = np.zeros((size, size), np.int32)
    hit = np.zeros((size, size), bool)
    px = UV * size - 0.5
    for t in FI:
        a, b, c = px[t]
        x0, y0 = np.maximum(np.floor(np.minimum(np.minimum(a, b), c)).astype(int), 0)
        x1, y1 = np.minimum(np.ceil(np.maximum(np.maximum(a, b), c)).astype(int), size - 1)
        det = (b[0] - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (b[1] - a[1])
        if abs(det) < 1e-9:
            continue
        X, Y = np.meshgrid(np.arange(x0, x1 + 1), np.arange(y0, y1 + 1))
        w1 = ((X - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (Y - a[1])) / det
        w2 = ((b[0] - a[0]) * (Y - a[1]) - (X - a[0]) * (b[1] - a[1])) / det
        ok = (w1 >= -0.01) & (w2 >= -0.01) & (w1 + w2 <= 1.01)
        if ok.any():
            p = V2[t]
            w1, w2 = w1[ok][:, None], w2[ok][:, None]
            pos[Y[ok], X[ok]] = p[0] + w1 * (p[1] - p[0]) + w2 * (p[2] - p[0])
            hit[Y[ok], X[ok]] = True
            whose[Y[ok], X[ok]] = ids[vm[t[0]]]
    img = np.zeros((size, size, 3), np.uint8)
    for i, q in enumerate([m] + m.parts):
        on = hit & (whose == i)
        img[on] = (q.shade(pos[on]) * 255 + 0.5).astype(np.uint8)
    # заливаем поля вокруг кусков ближайшим цветом, чтобы на швах не было тёмных линий
    iy, ix = distance_transform_edt(~hit, return_distances=False, return_indices=True)
    return V2, FI.astype(np.uint32), UV, vm, img[iy, ix]


def write_glb(path, m, V, F, N, UV, J, W, img):
    from PIL import Image
    from pygltflib import (GLTF2, Accessor, Asset, Buffer, BufferView, Image as GImage, Material, Mesh, Node, PbrMetallicRoughness,
                           Primitive, Attributes, Sampler, Scene, Skin, Texture, TextureInfo)
    flip = np.array([-1, 1, -1], np.float32)  # перед игры -Z → перед glTF +Z
    g, blob = GLTF2(asset=Asset(version="2.0", generator="creep_sculpt.py")), bytearray()

    def view(data, target=None):
        while len(blob) % 4:
            blob.append(0)
        g.bufferViews.append(BufferView(buffer=0, byteOffset=len(blob), byteLength=len(data), target=target))
        blob.extend(data)
        return len(g.bufferViews) - 1

    def acc(arr, ctype, typ, target=None, mm=False):
        a = Accessor(bufferView=view(arr.tobytes(), target), componentType=ctype, count=len(arr), type=typ)
        if mm:
            a.min, a.max = arr.min(0).tolist(), arr.max(0).tolist()
        g.accessors.append(a)
        return len(g.accessors) - 1
    P = (V * flip).astype(np.float32)
    at = Attributes(POSITION=acc(P, 5126, "VEC3", 34962, True), NORMAL=acc((N * flip).astype(np.float32), 5126, "VEC3", 34962),
                    TEXCOORD_0=acc(UV.astype(np.float32), 5126, "VEC2", 34962),
                    JOINTS_0=acc(J.astype(np.uint8), 5121, "VEC4", 34962), WEIGHTS_0=acc(W.astype(np.float32), 5126, "VEC4", 34962))
    ind = acc(F.astype(np.uint32).reshape(-1), 5125, "SCALAR", 34963)
    png = io.BytesIO()
    Image.fromarray(img).save(png, "PNG")
    g.images = [GImage(bufferView=view(png.getvalue()), mimeType="image/png")]
    g.samplers, g.textures = [Sampler(magFilter=9729, minFilter=9987)], [Texture(source=0, sampler=0)]
    g.materials = [Material(name="Creep", pbrMetallicRoughness=PbrMetallicRoughness(baseColorTexture=TextureInfo(index=0), metallicFactor=0, roughnessFactor=0.75))]
    g.meshes = [Mesh(name="Creep", primitives=[Primitive(attributes=at, indices=ind, material=0)])]
    # узел 0 — меш, 1.. — кости (Body — корень, остальные под родителем), последний — арматура
    names = m.names
    parent = {n: ("Head" if n.startswith("Ear") or n == "Jaw" else "Body") for n in names if n != "Body"}
    parent.update({new: old for old, new, *_ in m.limbs})
    parent.update(m.up)
    if "Neck" in names:
        parent["Neck"], parent["Head"] = "Chest", "Neck"
        for n in names:
            if n.startswith("LegF"):
                parent[n] = "Chest"
            elif n == "Tail" or n.startswith("LegB"):
                parent[n] = "Hips"
    elif "Chest" in names:  # голова и передние лапы держатся за грудь, хвост и задние — за таз
        for n in names:
            if n == "Head" or n.startswith("LegF"):
                parent[n] = "Chest"
            elif n == "Tail" or n.startswith("LegB"):
                parent[n] = "Hips"
    g.nodes = [Node(name="Creep", mesh=0, skin=0)]
    for n in names:
        h = np.array(m.bones[n], np.float32) * flip
        ph = np.array(m.bones[parent[n]], np.float32) * flip if n in parent else 0
        g.nodes.append(Node(name=n, translation=[float(x) for x in h - ph],
                            children=[1 + names.index(c) for c in names if parent.get(c) == n] or None))
    ibm = np.tile(np.eye(4, dtype=np.float32), (len(names), 1, 1))
    for i, n in enumerate(names):
        ibm[i, 3, :3] = -np.array(m.bones[n], np.float32) * flip
    g.skins = [Skin(joints=list(range(1, len(names) + 1)), skeleton=1, inverseBindMatrices=acc(ibm.reshape(-1, 16), 5126, "MAT4"))]
    g.nodes.append(Node(name="Armature", children=[1, 0]))
    g.scenes, g.scene = [Scene(nodes=[len(g.nodes) - 1])], 0
    g.buffers = [Buffer(byteLength=len(blob))]
    g.set_binary_blob(bytes(blob))
    g.save_binary(path)


def read_glb(path):
    """Форма, нормали, развёртка и текстура модели, которую написал write_glb, в осях существа (перед -Z)."""
    from PIL import Image
    from pygltflib import GLTF2
    g = GLTF2().load(path)
    blob = g.binary_blob()

    def view(i):
        v = g.bufferViews[i]
        return blob[v.byteOffset:v.byteOffset + v.byteLength]

    def acc(i, kind, width):
        return np.frombuffer(view(g.accessors[i].bufferView), kind).reshape(-1, width)
    p, flip = g.meshes[0].primitives[0], np.array([-1, 1, -1], np.float32)
    img = np.array(Image.open(io.BytesIO(view(g.images[0].bufferView))).convert("RGB"))
    return (acc(p.attributes.POSITION, np.float32, 3) * flip, acc(p.indices, np.uint32, 3),
            acc(p.attributes.NORMAL, np.float32, 3) * flip, acc(p.attributes.TEXCOORD_0, np.float32, 2), img)


def write_shapes(shapes):
    """Габарит и центр меша относительно Body: по ним Creeps.lua ставит модель точно на суставы."""
    path = os.path.join(ROOT, "src", "shared", "CreepShapes.lua")
    old = {}
    if os.path.exists(path):
        for line in open(path, encoding="utf8"):
            if line.startswith("\t["):
                old[line.split('"')[1]] = line
    for n, (size, mid) in shapes.items():
        old[n] = '\t["%s"] = { size = { %.3f, %.3f, %.3f }, center = { %.3f, %.3f, %.3f } },\n' % (n, *size, *mid)
    with open(path, "w", encoding="utf8") as f:
        f.write('-- ModuleScript "CreepShapes" -> ReplicatedStorage.Shared\n'
                "-- Габарит моделей существ лагерей и центр габарита относительно детали Body, в стадах при scale = 1.\n"
                "-- По ним Heroes/Creeps.lua ставит модель ровно на суставы. Файл пишет tools/hdcloud/creep_sculpt.py.\n"
                "return {\n" + "".join(old[k] for k in sorted(old)) + "}\n")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True)
    ap.add_argument("--only", default="")
    ap.add_argument("--size", type=int, default=2048)
    ap.add_argument("--rig", default="", help="папка готовых моделей: форма и текстура берутся оттуда, заново ставятся только кости")
    a = ap.parse_args()
    shapes = {}
    rough = float(os.environ.get("ROUGH", 1))  # крупнее воксель: быстрый черновик, форму в игру так не печём
    for name, make in CREEPS.items():
        if a.only and name not in a.only.split(","):
            continue
        m = make()
        if a.rig:
            V, F, N, UV, img = read_glb(os.path.join(a.rig, name, "model.glb"))
            if m.parts:
                raise SystemExit(name + ": у модели отдельные части, её нужно лепить заново без --rig")
            J, W = m.weights(V)
            os.makedirs(os.path.join(a.out, name), exist_ok=True)
            write_glb(os.path.join(a.out, name, "model.glb"), m, V, F, N, UV, J, W, img)
            print("%-18s костей %d" % (name, len(m.names)), flush=True)
            continue
        m.voxel *= rough
        V, F, ids = whole(m)
        V, F, UV, vm, img = bake(m, V, F, ids, a.size)
        ids = ids[vm]
        J, W, N = np.zeros((len(V), 4), int), np.zeros((len(V), 4), np.float32), np.zeros((len(V), 3), np.float32)
        for i, q in enumerate([m] + m.parts):
            on = ids == i
            J[on], W[on] = q.weights(V[on])
            N[on] = q.grad(V[on])
        if m.soft:
            _, weld = np.unique(np.round(V, 4), axis=0, return_inverse=True)
            J, W = m.spread(F, J, W, weld.ravel(), ids == 0)
        d = os.path.join(a.out, name)
        os.makedirs(d, exist_ok=True)
        write_glb(os.path.join(d, "model.glb"), m, V, F, N, UV, J, W, img)
        lo, hi = V.min(0), V.max(0)
        shapes[name] = (hi - lo, (hi + lo) / 2)
        print("%-18s %5d треуг., %.2f × %.2f × %.2f, низ %.2f (земля %.2f)" % (name, len(F), *(hi - lo), lo[1], m.ground), flush=True)
    if shapes:
        write_shapes(shapes)


if __name__ == "__main__":
    main()
