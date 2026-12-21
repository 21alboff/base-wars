"""Лепит существ лесных лагерей кодом, без Meshy и без кредитов: волк, вожак, кабан, голем, тролль.

    python3 tools/hdcloud/creep_sculpt.py --out ПАПКА [--only Creep_Wolf,...]
    python3 tools/hdcloud/hdcloud.py upload tools/hdcloud/creeps.json --out ПАПКА      # в Roblox и HDAssets.lua

Нужны numpy, scikit-image, fast-simplification, xatlas, pygltflib, Pillow.

Как устроено: тело складывается из гладко слитых объёмов (эллипсоиды, конусы, скруглённые коробки), поверхность
превращается в меш, упрощается и получает текстуру 1K с запечёнными тенями и бликами. Кость каждой вершины известна
из объёма, которому она принадлежит. Все размеры в стадах при scale = 1 и в осях существа из Heroes/Creeps.lua:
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


class Sculpt:
    def __init__(self, bones, ground, voxel, tris, bone_blend=0.1, top_light=0.22):
        self.bones, self.ground, self.voxel, self.tris = bones, ground, voxel, tris
        self.bone_blend, self.top_light = bone_blend, top_light
        self.names = list(bones)
        self.prims = []  # (f, кость, цвет, k слияния, tau цвета)
        self.paint = None

    def add(self, f, bone, col, k=0.12, tau=0.03):
        self.prims.append((f, self.names.index(bone), hexc(col), k, tau))

    def pair(self, make, bone, col, k=0.12, tau=0.03):
        """make(s) строит объём для стороны s: +1 правая (кость ...R), -1 левая (...L)."""
        for s, lr in ((1, "R"), (-1, "L")):
            self.add(make(s), bone.replace("*", lr), col, k, tau)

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
        return np.concatenate([self.merge(self.dist(P[i:i + chunk])) for i in range(0, len(P), chunk)])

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
        D = self.dist(V)
        B = np.full((len(V), len(self.names)), 1e3, np.float32)
        for i, p in enumerate(self.prims):
            B[:, p[1]] = np.minimum(B[:, p[1]], D[:, i])
        near = B.min(1, keepdims=True)
        W = np.clip(1 - (B - near) / self.bone_blend, 0, 1) ** 1.5
        J = np.argsort(-W, 1)[:, :4]
        W = np.take_along_axis(W, J, 1)
        return J, W / W.sum(1, keepdims=True)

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
        light = (1 - self.top_light) + self.top_light * 1.5 * up
        col = col * light[:, None] * (1 + 0.2 * edge[:, None])
        # тень уходит в тёплый тёмный, а не в серый — как на примере
        warm = col * np.array([0.62, 0.42, 0.46], np.float32)
        col = warm + (col - warm) * ao[:, None]
        rim = np.clip(edge, 0, 1)[:, None] * np.clip(up, 0, 1)[:, None]
        col = col + rim * 0.10 * np.array([1.0, 0.85, 0.6], np.float32)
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


def spot(P, c, r, soft=0.15):
    """1 внутри шара c, r, плавный край."""
    return 1 - step(r * (1 - soft), r, np.linalg.norm(P - v(*c), axis=1))


# ---------------------------------------------------------------- волк и вожак

def wolf(leader=False):
    lx = 0.55
    bones = {"Body": (0, 0, 0), "Head": (0, 0.3, -1.5), "Tail": (0, 0.5, 1.6)}
    for s, lr in ((-1, "L"), (1, "R")):
        bones["Ear" + lr] = (s * 0.35, 1.05, -1.9)
        bones["LegF" + lr] = (s * lx, -0.45, -1.2)
        bones["LegB" + lr] = (s * lx, -0.45, 1.2)
    m = Sculpt(bones, -2.2, 0.035, 5000)
    fur, dark, light = ("4d4a56", "2c2933", "8d8796") if leader else ("8b93a3", "565e70", "e6dccb")
    # корпус: грудь колесом, поджарый живот, крутые бёдра
    m.add(ell((0, 0.05, -0.75), (0.86, 0.95, 1.0)), "Body", fur, 0.3)
    m.add(ell((0, 0.05, 0.35), (0.66, 0.70, 1.15)), "Body", fur, 0.45)
    m.add(ell((0, 0.08, 1.15), (0.74, 0.76, 0.75)), "Body", fur, 0.4)
    m.add(ell((0, -0.28, -1.05), (0.60, 0.72, 0.72)), "Body", light, 0.25, 0.1)
    m.add(ell((0, -0.38, 0.1), (0.42, 0.42, 1.0)), "Body", light, 0.3, 0.1)
    m.add(cone((0, 0.35, -1.1), (0, 0.45, -1.75), 0.72, 0.55), "Body", fur, 0.3)
    # грива: два воротника крупных клиньев вокруг шеи и груди, острия назад
    big = 1.2 if leader else 1.0
    for z, cy, r0, r1, L, turn in ((-1.62, 0.42, 0.52, 0.98, 0.62, 0), (-1.12, 0.22, 0.70, 1.22, 0.80, 18), (-0.55, 0.12, 0.68, 1.10, 0.75, 0)):
        for ang in range(-162, 181, 36):
            t = np.radians(ang + turn)
            up = np.cos(t)
            if z > -0.8 and up < 0.2:
                continue
            q = 0.74 if up < -0.2 else 1.0  # снизу короче, чтобы не мешать лапам
            c = dark if up > 0.75 else (light if up < -0.75 else fur)
            m.add(cone((np.sin(t) * r0, cy + up * r0, z), (np.sin(t) * r1 * q * big, cy + up * r1 * q * big, z + L * big), 0.36, 0.03), "Body", c, 0.10, 0.07)
    m.add(cone((0, 0.7, 0.0), (0, 1.02 * big, 0.65), 0.28, 0.03), "Body", dark, 0.12, 0.08)
    # голова: широкий лоб, щёки-клинья, длинная морда
    m.add(ell((0, 0.62, -1.98), (0.64, 0.58, 0.60)), "Head", fur, 0.15)
    m.add(cone((0, 0.42, -2.35), (0, 0.34, -2.98), 0.38, 0.25), "Head", light, 0.18, 0.06)
    m.add(cone((0, 0.62, -2.35), (0, 0.50, -3.0), 0.24, 0.17), "Head", fur, 0.12, 0.05)
    m.add(cone((0, 0.17, -2.3), (0, 0.12, -2.8), 0.24, 0.17), "Head", light, 0.05, 0.03)
    m.add(ell((0, 0.56, -3.16), (0.17, 0.13, 0.13)), "Head", "1d1a22", 0.03, 0.01)
    m.pair(lambda s: cone((s * 0.4, 0.45, -1.95), (s * 0.86, 0.22, -1.6), 0.32, 0.04), "Head", light, 0.12, 0.07)
    m.pair(lambda s: cone((s * 0.42, 0.7, -1.9), (s * 0.86, 0.62, -1.45), 0.28, 0.04), "Head", fur, 0.12, 0.07)
    m.pair(lambda s: cone((s * 0.10, 0.76, -2.52), (s * 0.48, 1.0, -2.26), 0.11, 0.09), "Head", dark, 0.05, 0.03)  # брови
    m.pair(lambda s: ell((s * 0.28, 0.69, -2.43), (0.16, 0.13, 0.12)), "Head", "ffc928", 0.01, 0.008)
    m.pair(lambda s: cone((s * 0.17, 0.24, -2.88), (s * 0.18, -0.02, -2.93), 0.055, 0.012), "Head", "fff6e0", 0.0, 0.008)
    m.pair(lambda s: cone((s * 0.24, 0.24, -2.6), (s * 0.25, 0.06, -2.62), 0.045, 0.01), "Head", "fff6e0", 0.0, 0.008)
    # уши
    m.pair(lambda s: cone((s * 0.36, 0.98, -1.92), (s * 0.54, 1.68, -1.76), 0.27, 0.03), "Ear*", fur, 0.08, 0.05)
    # хвост: пушистая метла
    m.add(cone((0, 0.40, 1.65), (0, 0.55, 2.35), 0.2, 0.42), "Tail", fur, 0.15, 0.08)
    m.add(cone((0, 0.55, 2.35), (0, 0.95, 3.25), 0.42, 0.05), "Tail", light if not leader else dark, 0.15, 0.12)
    # лапы: мощное плечо и бедро, крупная стопа
    m.pair(lambda s: ell((s * 0.60, -0.30, -1.10), (0.36, 0.68, 0.48)), "LegF*", fur, 0.2)
    m.pair(lambda s: cone((s * 0.60, -0.7, -1.15), (s * 0.60, -1.85, -1.2), 0.27, 0.21), "LegF*", fur, 0.12, 0.08)
    m.pair(lambda s: ell((s * 0.60, -0.25, 1.15), (0.38, 0.72, 0.62)), "LegB*", fur, 0.2)
    m.pair(lambda s: cone((s * 0.60, -0.65, 1.2), (s * 0.60, -1.3, 1.52), 0.30, 0.2), "LegB*", fur, 0.12, 0.08)
    m.pair(lambda s: cone((s * 0.60, -1.3, 1.52), (s * 0.60, -1.9, 1.3), 0.2, 0.19), "LegB*", fur, 0.1, 0.08)
    for leg, z in (("LegF*", -1.32), ("LegB*", 1.15)):
        for dx in (-0.16, 0, 0.16):
            m.pair(lambda s, dx=dx, z=z: ell((s * 0.60 + dx, -2.04, z - 0.14 + abs(dx) * 0.4), (0.13, 0.16, 0.26)), leg, light if not leader else dark, 0.05, 0.05)
            m.pair(lambda s, dx=dx, z=z: cone((s * 0.60 + dx, -2.08, z - 0.36 + abs(dx) * 0.4), (s * 0.60 + dx, -2.17, z - 0.50 + abs(dx) * 0.4), 0.055, 0.015), leg, "2a2630", 0.0, 0.008)
    def paint(P, N, col, idx):
        body = idx < 1e9
        eye = np.zeros(len(P), bool)
        for i, p in enumerate(m.prims):
            if np.allclose(p[2], hexc("ffc928")):
                eye |= idx == i
        ax = np.abs(P[:, 0])
        # тёмная спина и макушка, пряди вдоль тела
        back = step(0.45, 0.95, P[:, 1] + 0.12 * noise(P, (5, 5, 3))) * step(-3.0, -2.3, P[:, 2]) * (~eye)
        col = mix(col, dark, back * 0.75 * body)
        st = noise(P, (9, 7, 2.6), 3) * (~eye)
        col = col * (1 + 0.10 * np.sign(st) * step(0.1, 0.5, np.abs(st)))[:, None]
        # внутренняя сторона ушей
        inner = step(1.05, 1.2, P[:, 1]) * step(0.35, 0.7, -N[:, 2]) * (np.abs(P[:, 2] + 1.86) < 0.4)
        col = mix(col, "c98f86" if not leader else "7a4a50", inner * 0.8)
        # глаза
        if eye.any():
            col[eye] = hexc("ff4a2a") if leader else hexc("ffc928")
            pup = np.minimum(1, spot(np.c_[ax, P[:, 1:]], (0.255, 0.70, -2.55), 0.075)) * eye
            col = mix(col, "140d10", pup)
            col = mix(col, "ffffff", spot(np.c_[ax, P[:, 1:]], (0.30, 0.76, -2.53), 0.035) * eye)
        if leader:
            cut = np.abs(P[:, 2] + 1.05 + 0.5 * (P[:, 1] - 0.2)) < 0.05
            scar = cut * (P[:, 0] > 0.5) * (np.abs(P[:, 1] - 0.1) < 0.5)
            col = mix(col, "d98a80", scar * 0.9)
        return col
    m.paint = paint
    return m


# ---------------------------------------------------------------- кабан

def boar():
    bones = {"Body": (0, 0, 0), "Head": (0, 0.3, -1.5)}
    for s, lr in ((-1, "L"), (1, "R")):
        bones["LegF" + lr] = (s * 0.7, -0.45, -1.2)
        bones["LegB" + lr] = (s * 0.7, -0.45, 1.2)
    m = Sculpt(bones, -2.05, 0.04, 5000)
    fur, dark, light, pink = "8a5638", "3d2620", "b98558", "e0958a"
    m.add(ell((0, 0.35, -0.65), (1.20, 1.25, 1.25)), "Body", fur, 0.3)
    m.add(ell((0, 0.05, 0.55), (1.08, 1.08, 1.35)), "Body", fur, 0.5)
    m.add(ell((0, -0.35, 0.1), (0.85, 0.72, 1.35)), "Body", light, 0.3, 0.12)
    # гребень щетины от лба до крестца
    for i, z in enumerate(np.linspace(-1.55, 1.35, 9)):
        y = 1.42 - 0.13 * (z + 0.6) ** 2 * (0.55 if z > 0 else 1.0)
        L = 0.85 - 0.05 * abs(i - 2)
        for s in (-1, 0, 1):
            m.add(cone((s * 0.2, y - 0.25, z), (s * 0.42, y + 0.42 * L, z + 0.62 * L), 0.24, 0.03), "Body", dark, 0.08, 0.06)
    # голова клином, пятачок, челюсть
    m.add(ell((0, 0.18, -1.95), (0.88, 0.84, 0.85)), "Head", fur, 0.2)
    m.add(cone((0, 0.05, -2.3), (0, -0.12, -2.98), 0.62, 0.42), "Head", fur, 0.2, 0.08)
    m.add(cone((0, -0.32, -2.2), (0, -0.40, -2.75), 0.45, 0.30), "Head", light, 0.12, 0.08)
    m.add(ell((0, -0.08, -3.16), (0.46, 0.37, 0.19)), "Head", pink, 0.06, 0.03)
    # клыки: из нижней челюсти наружу и вверх
    m.pair(lambda s: cone((s * 0.36, -0.32, -2.78), (s * 0.72, -0.16, -3.02), 0.15, 0.13), "Head", "fff0cc", 0.02, 0.01)
    m.pair(lambda s: cone((s * 0.72, -0.16, -3.02), (s * 0.82, 0.36, -3.14), 0.13, 0.03), "Head", "fff0cc", 0.05, 0.01)
    m.pair(lambda s: cone((s * 0.14, 0.58, -2.54), (s * 0.62, 0.74, -2.34), 0.15, 0.12), "Head", dark, 0.08, 0.04)  # хмурые брови
    m.pair(lambda s: ell((s * 0.44, 0.42, -2.56), (0.17, 0.15, 0.14)), "Head", "fff4d8", 0.01, 0.008)
    m.pair(lambda s: cone((s * 0.62, 0.72, -1.80), (s * 1.12, 1.12, -1.62), 0.27, 0.05), "Head", fur, 0.08, 0.05)
    for x, y in ((0.0, 0.88), (0.24, 0.84), (-0.24, 0.84)):  # чуб
        m.add(cone((x, y - 0.12, -2.0), (x * 1.7, y + 0.42, -1.75), 0.2, 0.03), "Head", dark, 0.08, 0.05)
    # короткие мощные ноги с копытами
    m.pair(lambda s: ell((s * 0.74, -0.35, -1.08), (0.48, 0.80, 0.58)), "LegF*", fur, 0.22)
    m.pair(lambda s: cone((s * 0.74, -0.8, -1.15), (s * 0.74, -1.65, -1.2), 0.36, 0.25), "LegF*", fur, 0.12, 0.08)
    m.pair(lambda s: ell((s * 0.74, -0.35, 1.10), (0.50, 0.82, 0.66)), "LegB*", fur, 0.22)
    m.pair(lambda s: cone((s * 0.74, -0.8, 1.22), (s * 0.74, -1.65, 1.2), 0.36, 0.25), "LegB*", fur, 0.12, 0.08)
    for leg, z in (("LegF*", -1.24), ("LegB*", 1.16)):
        for dx in (-0.13, 0.13):
            m.pair(lambda s, dx=dx, z=z: cone((s * 0.74 + dx, -1.70, z), (s * 0.74 + dx, -1.92, z - 0.12), 0.16, 0.17), leg, "2e2226", 0.02, 0.02)
    # хвостик
    m.add(cone((0, 0.45, 1.75), (0.1, 0.35, 2.2), 0.11, 0.07), "Body", fur, 0.08)
    m.add(cone((0.1, 0.35, 2.2), (0.05, 0.05, 2.45), 0.14, 0.03), "Body", dark, 0.05)

    def paint(P, N, col, idx):
        ax = np.c_[np.abs(P[:, 0]), P[:, 1:]]
        eye = np.isin(idx, [i for i, p in enumerate(m.prims) if np.allclose(p[2], hexc("fff4d8"))])
        plain = ~eye
        st = noise(P, (8, 6, 2.4), 5) * plain
        col = col * (1 + 0.10 * np.sign(st) * step(0.1, 0.5, np.abs(st)))[:, None]
        col = mix(col, dark, step(-0.9, -1.5, P[:, 1]) * 0.6 * plain)  # чулки
        col = mix(col, "5a2a2c", spot(ax, (0.17, -0.06, -3.36), 0.115))  # ноздри
        inner = step(0.35, 0.7, -N[:, 2]) * spot(ax, (0.9, 0.93, -1.75), 0.34, 0.5) * (P[:, 1] > 0.72)
        col = mix(col, pink, inner * 0.8)
        col = mix(col, "c42a1e", spot(ax, (0.42, 0.41, -2.69), 0.105) * eye)
        col = mix(col, "140d10", spot(ax, (0.42, 0.41, -2.71), 0.055) * eye)
        return col
    m.paint = paint
    return m


# ---------------------------------------------------------------- голем

def golem():
    bones = {"Body": (0, 0, 0), "Head": (0, 2.2, -0.3)}
    for s, lr in ((-1, "L"), (1, "R")):
        bones["Arm" + lr] = (s * 3.3, 1.7, 0)
        bones["Leg" + lr] = (s * 1.25, -2.0, 0)
    m = Sculpt(bones, -5.4, 0.08, 6000, bone_blend=0.12)
    st, st2, st3 = "8d8a94", "a39c98", "6f6c7a"
    moss, moss2 = "6fae3a", "94cc4a"
    # торс из валунов: широкие плечи, узкий пояс
    m.add(rbox((0, 0.95, 0.1), (2.50, 1.55, 1.65), 0.8, rot(-8, 0, 3)), "Body", st, 0.1)
    m.add(rbox((0, -1.15, 0.05), (1.75, 1.0, 1.25), 0.45, rot(4, 6, 0)), "Body", st3, 0.08)
    m.add(rbox((0, -2.05, 0.05), (1.95, 0.55, 1.2), 0.35, rot(0, -4, 0)), "Body", st, 0.06)
    m.pair(lambda s: rbox((s * 1.25, 1.0, -1.25), (1.18, 1.0, 0.65), 0.5, rot(-10, s * -16, s * 10)), "Body", st2, 0.05)
    m.add(rbox((0, 0.92, -1.62), (0.92, 1.08, 0.42), 0.22, rot(-5, 0, 0)), "Body", st3, 0.04)  # плита с руной
    m.add(rbox((0.2, 1.55, 1.25), (1.9, 1.15, 0.9), 0.5, rot(14, 8, 4)), "Body", st3, 0.06)
    # голова: утоплена в плечи, тяжёлая бровь, челюсть
    m.add(rbox((0, 2.95, -0.75), (1.05, 0.85, 0.95), 0.32, rot(-4, 0, 0)), "Head", st2, 0.05)
    m.add(rbox((0, 3.32, -1.52), (1.12, 0.27, 0.42), 0.18, rot(-10, 0, 0)), "Head", st, 0.04)
    m.add(rbox((0, 2.35, -1.38), (0.88, 0.42, 0.55), 0.2, rot(6, 0, 0)), "Head", st, 0.04)
    m.pair(lambda s: ell((s * 0.45, 2.93, -1.68), (0.33, 0.23, 0.16)), "Head", "7df3ff", 0.0, 0.01)
    # руки: плечо-валун, предплечье, кулачище с пальцами
    m.pair(lambda s: rbox((s * 3.2, 1.75, 0), (1.22, 1.12, 1.30), 0.72, rot(12, s * 22, s * -20)), "Arm*", st2, 0.05)
    m.pair(lambda s: rbox((s * 3.55, 0.35, -0.05), (0.72, 0.95, 0.78), 0.35, rot(0, 0, s * 6)), "Arm*", st3, 0.06)
    m.pair(lambda s: rbox((s * 3.75, -1.35, -0.2), (1.02, 1.30, 1.10), 0.62, rot(-10, s * 24, s * 9)), "Arm*", st, 0.05)
    m.pair(lambda s: rbox((s * 3.72, -2.95, -0.35), (1.12, 0.85, 1.05), 0.5, rot(-4, s * -10, s * -4)), "Arm*", st2, 0.05)
    for i, z in enumerate((-1.05, -0.35, 0.35)):
        m.pair(lambda s, z=z, i=i: rbox((s * 3.55, -3.62, z), (0.62, 0.38, 0.32), 0.2, rot(0, 0, s * (4 - 4 * i))), "Arm*", st, 0.03)
    m.pair(lambda s: rbox((s * 2.92, -2.95, -0.95), (0.32, 0.52, 0.36), 0.2, rot(-18, 0, s * 10)), "Arm*", st, 0.03)
    # ноги-колонны
    m.pair(lambda s: rbox((s * 1.25, -2.85, 0), (0.95, 0.95, 1.0), 0.55, rot(0, s * 20, s * 8)), "Leg*", st2, 0.06)
    m.pair(lambda s: rbox((s * 1.32, -4.35, 0), (1.08, 1.0, 1.12), 0.5, rot(0, s * -12, 0)), "Leg*", st, 0.05)
    for dx in (-0.62, 0, 0.62):
        m.pair(lambda s, dx=dx: rbox((s * 1.34 + dx, -5.05, -1.05), (0.32, 0.33, 0.42), 0.18), "Leg*", st2, 0.03)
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

    def paint(P, N, col, idx):
        glow = np.isin(idx, [i for i, p in enumerate(m.prims) if p[2][2] > 0.9])
        stone = ~glow & (col[:, 1] < col[:, 2] + 0.05)
        n = noise(P, (1.6, 1.4, 1.5), 2)
        col = np.where(stone[:, None], col * (1 + 0.07 * n)[:, None], col)
        # сколы и трещины
        cr = np.abs(noise(P, (0.55, 0.7, 0.6), 9))
        col = mix(col, "4e4a58", (1 - step(0.006, 0.02, cr)) * 0.5 * stone)
        # мох стекает по верхним граням
        top = step(0.55, 0.85, N[:, 1] + 0.18 * noise(P, (2.5, 2.5, 2.5), 4)) * stone * (P[:, 1] > -2)
        col = mix(col, moss, top * 0.55)
        ms = ~glow & ~stone
        col = np.where(ms[:, None], col * (1 + 0.13 * np.sign(noise(P, (6, 6, 6), 1)))[:, None], col)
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
    return m


# ---------------------------------------------------------------- тролль

def troll():
    bones = {"Body": (0, 0, 0), "Head": (0, 2.0, -0.5)}
    for s, lr in ((-1, "L"), (1, "R")):
        bones["Arm" + lr] = (s * 2.6, 1.5, 0)
        bones["Leg" + lr] = (s * 1.0, -1.8, 0)
    m = Sculpt(bones, -5.0, 0.07, 7000, bone_blend=0.35)
    skin, belly, dark = "7fa650", "b9c474", "4f7440"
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
    m.add(ell((0, 2.32, -1.20), (1.02, 0.60, 0.85)), "Head", skin, 0.25)
    m.add(cone((0, 2.95, -1.68), (0, 2.42, -2.32), 0.26, 0.42), "Head", "a5b85e", 0.12, 0.08)
    m.add(cone((0, 2.42, -2.32), (0, 2.18, -2.40), 0.42, 0.30), "Head", "c08a5c", 0.1, 0.15)
    m.add(cone((-0.62, 2.02, -1.82), (0.62, 2.02, -1.82), 0.19, 0.19), "Head", "94a857", 0.08, 0.05)  # губа
    m.pair(lambda s: cone((s * 0.56, 2.05, -1.92), (s * 0.68, 2.72, -2.10), 0.17, 0.04), "Head", "fff0cc", 0.01, 0.01)
    m.pair(lambda s: cone((s * 0.18, 3.32, -1.70), (s * 0.80, 3.46, -1.45), 0.18, 0.16), "Head", dark, 0.1, 0.06)
    m.pair(lambda s: ell((s * 0.46, 3.05, -1.70), (0.24, 0.21, 0.17)), "Head", "fff4d8", 0.01, 0.01)
    m.pair(lambda s: cone((s * 0.9, 2.95, -0.75), (s * 2.0, 3.42, -0.45), 0.34, 0.05), "Head", skin, 0.12, 0.08)
    # чуб, подвязанный кверху
    m.add(cone((0, 3.8, -0.72), (0, 4.10, -0.62), 0.30, 0.22), "Head", lea2, 0.05, 0.02)
    for x, z in ((0, -0.95), (0.45, -0.45), (-0.45, -0.45), (0.2, 0.15), (-0.2, 0.15)):
        m.add(cone((x * 0.3, 4.05, -0.62), (x * 1.5, 4.85 - abs(x) * 0.5, z), 0.24, 0.04), "Head", "e07a2c", 0.06, 0.03)
    # руки: плечо, предплечье толще плеча, наруч, кулак (руки не касаются пояса, иначе меш срастётся и потянется)
    m.pair(lambda s: ell((s * 2.35, 1.25, 0.05), (0.92, 0.98, 0.92)), "Arm*", skin, 0.4)
    m.pair(lambda s: cone((s * 2.6, 0.9, 0.0), (s * 3.2, -0.55, -0.05), 0.72, 0.62), "Arm*", skin, 0.3)
    m.pair(lambda s: cone((s * 3.2, -0.55, -0.05), (s * 3.45, -1.85, -0.35), 0.76, 0.56), "Arm*", skin, 0.25)
    m.pair(lambda s: cone((s * 3.4, -1.25, -0.22), (s * 3.45, -1.85, -0.36), 0.80, 0.72), "Arm*", lea, 0.02, 0.02)
    m.pair(lambda s: ell((s * 3.45, -2.45, -0.5), (0.68, 0.66, 0.70)), "Arm*", skin, 0.12, 0.05)
    for i, z in enumerate((-1.02, -0.70, -0.38, -0.06)):
        m.pair(lambda s, z=z: ell((s * 3.22, -2.80 - 0.03 * i, z), (0.52, 0.27, 0.2)), "Arm*", skin, 0.06, 0.05)
    # дубина в правой руке: вперёд и чуть вверх, как у модели из деталей
    m.add(cone((3.4, -2.95, 0.55), (3.4, -1.45, -3.0), 0.26, 0.46), "ArmR", wood, 0.03, 0.02)
    m.add(cone((3.4, -1.5, -2.9), (3.4, -0.72, -4.55), 0.58, 0.78), "ArmR", wood, 0.15, 0.04)
    for a, z, y in ((20, -3.25, -1.33), (150, -3.7, -1.12), (260, -4.1, -0.93), (75, -4.35, -0.82), (330, -4.5, -0.75)):
        d = v(np.cos(np.radians(a)), np.sin(np.radians(a)) * 0.9, np.sin(np.radians(a)) * 0.42)
        c = v(3.4, y, z)
        m.add(cone(c + d * 0.5, c + d * 1.18, 0.21, 0.04), "ArmR", "d8d2c8", 0.02, 0.02)
    m.add(torus((3.4, -1.43, -3.05), 0.56, 0.56, 0.13, 1.4, rot(-65, 0, 0)), "ArmR", "77747e", 0.02, 0.01)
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
        n = noise(P, (1.3, 1.2, 1.3), 3)
        col = np.where(sk[:, None], col * (1 + 0.06 * n)[:, None], col)
        col = mix(col, dark, step(0.2, 0.9, N[:, 2]) * step(-1.5, 1.0, P[:, 1]) * sk * 0.55)  # спина темнее
        for c, r in (((1.0, 2.1, 1.35), 0.26), ((0.35, 2.45, 1.3), 0.2), ((0.75, 1.2, 1.7), 0.3), ((1.55, 1.75, 0.95), 0.2)):
            col = mix(col, dark, spot(ax, c, r) * sk * 0.8)  # пятна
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
        # дерево: волокна вдоль дубины
        wd = (P[:, 0] > 1.9) & np.isin(idx, [i for i, p in enumerate(m.prims) if np.allclose(p[2], hexc(wood))])
        gr = noise(np.c_[P[:, 0], P[:, 1] * 0.92 + P[:, 2] * 0.38, P[:, 2] * 0.92 - P[:, 1] * 0.38], (9, 9, 1.1), 7)
        col = mix(col, wood2, step(0.05, 0.5, gr) * wd * 0.7)
        # ткань: полосы по краю
        cl = np.isin(idx, [i for i, p in enumerate(m.prims) if np.allclose(p[2], hexc(cloth))])
        rim = np.maximum(step(0.70, 0.76, ax[:, 0]), step(-3.32, -3.40, P[:, 1]))
        col = mix(col, "f0c060", rim * cl * 0.9)
        # строчка на коже
        le = np.isin(idx, [i for i, p in enumerate(m.prims) if np.allclose(p[2], hexc(lea))])
        col = np.where(le[:, None], col * (1 + 0.10 * noise(P, (3, 9, 3), 2))[:, None], col)
        col = mix(col, "1c1408", spot(ax, (0.43, 3.03, -1.88), 0.10) * eye)
        col = mix(col, "e8a820", (spot(ax, (0.43, 3.03, -1.86), 0.17) - spot(ax, (0.43, 3.03, -1.88), 0.10)).clip(0, 1) * eye)
        return col
    m.paint = paint
    return m


CREEPS = {"Creep_Wolf": wolf, "Creep_WolfLeader": lambda: wolf(True), "Creep_Boar": boar, "Creep_Golem": golem, "Creep_Troll": troll}


# ---------------------------------------------------------------- развёртка, текстура, .glb

def bake(m, V, F, size=1024):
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
    img = np.zeros((size, size, 3), np.uint8)
    img[hit] = (m.shade(pos[hit]) * 255 + 0.5).astype(np.uint8)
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
    parent = {n: ("Head" if n.startswith("Ear") else "Body") for n in names if n != "Body"}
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
    ap.add_argument("--size", type=int, default=1024)
    a = ap.parse_args()
    shapes = {}
    for name, make in CREEPS.items():
        if a.only and name not in a.only.split(","):
            continue
        m = make()
        V, F = m.mesh()
        V, F, UV, _, img = bake(m, V, F, a.size)
        J, W = m.weights(V)
        d = os.path.join(a.out, name)
        os.makedirs(d, exist_ok=True)
        write_glb(os.path.join(d, "model.glb"), m, V, F, m.grad(V), UV, J, W, img)
        lo, hi = V.min(0), V.max(0)
        shapes[name] = (hi - lo, (hi + lo) / 2)
        print("%-18s %5d треуг., %.2f × %.2f × %.2f, низ %.2f (земля %.2f)" % (name, len(F), *(hi - lo), lo[1], m.ground), flush=True)
    write_shapes(shapes)


if __name__ == "__main__":
    main()
