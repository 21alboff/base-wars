"""Картинки тайной магии (просьба ilias 28.12.2026: эффекты мага не мультяшные): молнии, шар плазмы, щит, чёрная дыра,
рваная волна, луч, ожог на земле и тёмный дым с раскалёнными прожилками.

    python3 tools/effects/arcane.py СЫРЬЁ ПАПКА [имена через запятую]

СЫРЬЁ — листы газа из tex.py (blast1.png, flame.png). Ветвление молний — дерево кратчайших путей по случайной сетке: так же
ветвится настоящий разряд. Чёрная дыра — расчёт хода лучей у невращающейся дыры, диск крутится быстрее к середине.
Листы кадров бесшовные по кругу. Загружает upload.py.
"""
import os
import sys

import numba as nb
import numpy as np
import scipy.ndimage as nd
from PIL import Image, ImageDraw
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import dijkstra

from paint import cells, hot, lin, smooth, srgb

RAMP = (0x02031C, 0x0E1C9C, 0x2A6CFF, 0x9AD8FF, 0xFAFDFF)  # глубже и темнее прежнего: пастель и давала мультяшность
VIOLET = (0x05021C, 0x2A0E96, 0x5A4CFF, 0xB0C4FF, 0xFCFAFF)
SMOKE = np.array((.012, .016, .045))


def noise2(rng, h, w, beta, sx=1, sy=1):
    f = np.fft.rfft2(rng.standard_normal((h, w)))
    k = np.maximum(np.hypot(np.fft.rfftfreq(w)[None] * w * sx, np.fft.fftfreq(h)[:, None] * h * sy), 1)
    a = np.fft.irfft2(f * k ** -beta, s=(h, w))
    return (a - a.mean()) / a.std()


def tree(rng, h, w, root, ends, rough=1.0):
    """Ветви от root к ends: список отрезков (точки, толщина). Дороги выбирает случайная сетка."""
    n = h * w
    cost = np.exp(rough * (.9 * noise2(rng, h, w, .9) + .5 * rng.standard_normal((h, w)))).ravel()
    I = np.arange(n).reshape(h, w)
    r, c, v = [], [], []
    for dy, dx in ((0, 1), (1, 0), (1, 1), (1, -1)):
        a = I[:h - dy, max(0, -dx):w - max(0, dx)].ravel()
        b = I[dy:, max(0, dx):w + min(0, dx)].ravel()
        d = np.hypot(dx, dy) * (cost[a] + cost[b])
        r += [a, b]
        c += [b, a]
        v += [d, d]
    g = coo_matrix((np.concatenate(v), (np.concatenate(r), np.concatenate(c))), shape=(n, n)).tocsr()
    dist, prev = dijkstra(g, indices=root[0] * w + root[1], return_predecessors=True)
    flow, paths = {}, []
    used = set()
    for y, x in sorted(ends, key=lambda e: -dist[int(e[0]) * w + int(e[1])]):
        q, path = int(y) * w + int(x), []
        while q >= 0:
            path.append(q)
            flow[q] = flow.get(q, 0) + 1
            if q in used:
                break
            used.add(q)
            q = prev[q]
        paths.append(path)
        while q >= 0:  # толщина ствола растёт до самого корня
            q = prev[q]
            if q >= 0:
                flow[q] = flow.get(q, 0) + 1
    out = []
    for path in paths:
        p = np.array([(q % w, q // w) for q in path], float)
        if len(p) > 4:
            p[1:-1] = (p[:-2] + 2 * p[1:-1] + p[2:]) / 4
        out.append((p, np.array([flow[q] for q in path], float)))
    return out


def strokes(paths, h, w, scale, power=.5, top=None, thin=1.0):
    """Рисует ветви: чем больше сток, тем толще и ярче"""
    S = 2
    im = Image.new("F", (w * scale * S, h * scale * S), 0)
    d = ImageDraw.Draw(im)
    top = top or max(f.max() for _, f in paths)
    segs = []
    for p, f in paths:
        for i in range(len(p) - 1):
            segs.append(((f[i] / top) ** power, tuple((p[i] + .5) * scale * S), tuple((p[i + 1] + .5) * scale * S)))
    for q, a, b in sorted(segs):
        d.line([a, b], fill=float(.25 + .75 * q), width=max(1, int(round(thin * S * scale * (.35 + 1.5 * q)))))
    return np.asarray(im.resize((w * scale, h * scale), Image.BOX))


def glowing(core, wide):
    """Жар разряда: белая нить, узкое сияние и широкий ореол"""
    return core * 1.15 + .55 * nd.gaussian_filter(core, wide * .35) * 2.2 + .5 * nd.gaussian_filter(core, wide) * 2.4 + .3 * nd.gaussian_filter(core, wide * 3) * 3


def bolt(rng):  # лента 256 × 1024: вдоль неё главный ствол и короткие ветки
    h, w = 512, 128
    ends = [(h - 2, w // 2)] * 26
    for _ in range(16):
        y = rng.integers(30, h - 20)
        ends.append((y, np.clip(w // 2 + rng.choice((-1, 1)) * rng.integers(14, 50), 4, w - 5)))
    c = strokes(tree(rng, h, w, (1, w // 2), ends, .75), h, w, 2, .55)
    x = np.abs(np.arange(256) + .5 - 128) / 128
    heat = glowing(c, 7) * smooth(1, .72, x)[None]
    y = (np.arange(1024) + .5) / 1024
    return heat * (smooth(0, .015, y) * smooth(1, .985, y))[:, None]


def figure(rng, size, count, rough, rmin=.35, rmax=.95, power=.5, thin=1.0):  # ветви из середины во все стороны
    n = size // 2
    a, r = rng.random(count) * 6.283, rng.uniform(rmin, rmax, count) * (n / 2 - 3)
    return strokes(tree(rng, n, n, (n // 2, n // 2), np.stack([n / 2 + np.sin(a) * r, n / 2 + np.cos(a) * r], 1), rough), n, n, 2, power, thin=thin)


def disk(size):
    y, x = (np.mgrid[0:size, 0:size] + .5) / size * 2 - 1
    return x, y, np.hypot(x, y)


class Field:
    """Объёмный шум с поворотной симметрией в четверть оборота вокруг оси Y: 16 кадров крутятся без шва"""
    def __init__(self, seed, beta, n=96):
        rng = np.random.default_rng(seed)
        k = [np.fft.fftfreq(n) * n, np.fft.fftfreq(n) * n, np.fft.rfftfreq(n) * n]
        q = np.sqrt(sum(a ** 2 for a in np.meshgrid(*k, indexing="ij")))
        a = np.fft.irfftn(np.fft.rfftn(rng.standard_normal((n,) * 3)) * np.where(q >= 1.5, np.maximum(q, 1) ** -beta, 0), s=(n,) * 3)
        self.a, self.n = (a / a.std()).astype(np.float32), n

    def at(self, X, Y, Z, scale):
        s = 0
        for i in range(4):
            c = np.stack([X, Y, Z]) * (scale * self.n / 2) + self.n / 2
            s = s + nd.map_coordinates(self.a, c.reshape(3, -1), order=1, mode="grid-wrap").reshape(X.shape)
            X, Z = Z, -X
        return s / 2


def ball(size, F, G, f, wide, warp, scale):
    """Прожилки на сфере: передняя и задняя стенка. Возвращает (перед, зад, косинус к взгляду, радиус)"""
    x, y, r = disk(size)
    z = np.sqrt(np.clip(1 - r * r, 0, 1))
    out = []
    for s in (1, -1):
        a = f / 16 * np.pi / 2 * (1 if s > 0 else 1)
        X, Z = x * np.cos(a) + s * z * np.sin(a), -x * np.sin(a) + s * z * np.cos(a)
        w = G.at(X, y, Z, .35) * warp
        v = F.at(X + w, y + w * .6, Z - w, scale)
        out.append(np.exp(-np.abs(v) / wide))
    return out[0], out[1], z, r


def grid(frames):
    n = int(len(frames) ** .5)
    s = frames[0][0].shape[0]
    rgb, a = np.zeros((s * n, s * n, 3)), np.zeros((s * n, s * n))
    for i, (c, q) in enumerate(frames):
        y, x = i // n * s, i % n * s
        rgb[y:y + s, x:x + s], a[y:y + s, x:x + s] = c, q
    return rgb, a


def shrink(im, k):
    h, w = im.shape[:2]
    return im.reshape(h // k, k, w // k, k, *im.shape[2:]).mean((1, 3))


def orb(size=256):
    F, G = Field(1, 1.7), Field(2, 2.6)
    frames = []
    for f in range(16):
        q = size * 2
        x, y, R = disk(q)
        x, y = x / .62, y / .62
        r = R / .62
        z = np.sqrt(np.clip(1 - r * r, 0, 1))
        a = f / 16 * np.pi / 2
        heat = np.zeros((q, q))
        for depth, gain in ((1., 1.), (.72, .8), (.45, .7)):  # три слоя прожилок: виден объём
            zz = np.sqrt(np.clip(depth ** 2 - r * r, 0, 1))
            on = smooth(depth, depth - .05, r)
            for s in (1, -1):
                X, Z = x * np.cos(a) + s * zz * np.sin(a), -x * np.sin(a) + s * zz * np.cos(a)
                w = G.at(X, y, Z, .3) * .10
                heat += gain * on * (.8 if s > 0 else .3) * np.exp(-np.abs(F.at(X + w, y - w, Z + w, .42)) / .13)
        heat = heat * .62 + 1.25 * np.exp(-(r / .3) ** 2)
        # вокруг — рваная корона
        ang = np.arctan2(y, x)
        X, Z = np.cos(ang), np.sin(ang)
        turn = f / 16 * 2 * np.pi
        wisp = F.at(X * .9 + .25 * np.cos(turn), r * .55 + .25 * np.sin(turn), Z * .9, .45)
        lump = G.at(X * .8 + .2 * np.cos(turn), .3 * r + .2 * np.sin(turn), Z * .8, .4)
        lip = .84 + .09 * np.clip(lump, -1.6, 1.6)  # край рваный: языки плазмы, а не стекло
        heat *= smooth(lip + .12, lip - .16, r)
        heat += np.where(r > lip - .2, np.exp(-np.clip(r - lip, 0, 9) / .11), 0) * smooth(lip - .3, lip, r) * (.12 + .75 * np.exp(-np.abs(wisp) / .22)) * .75
        heat *= smooth(1, .8, R)
        c = hot(heat * .8, RAMP)
        body = smooth(lip + .1, lip - .25, r) * .75  # тёмное тело под прожилками: шар не прозрачный
        c, al = c + SMOKE * body[..., None], np.clip(np.maximum(body, c.max(-1) * 1.5), 0, 1)
        frames.append((shrink(c, 2), shrink(al, 2)))
    return grid(frames)


def shell(size=256):
    F, G, H = Field(3, 1.9), Field(4, 2.6), Field(5, 2.2)
    frames = []
    for f in range(16):
        q = size * 2
        x, y, R = disk(q)
        r = R / .93
        x, y = x / .93, y / .93
        z = np.sqrt(np.clip(1 - r * r, 0, 1))
        a = f / 16 * np.pi / 2
        heat, veil = np.zeros((q, q)), np.zeros((q, q))
        on = smooth(1.0, .95, r)
        rim = (1 - z) ** 3.2
        for s in (1, -1):
            X, Z = x * np.cos(a) + s * z * np.sin(a), -x * np.sin(a) + s * z * np.cos(a)
            w = G.at(X, y, Z, .3) * .16
            v = np.abs(F.at(X + w, y + w, Z - w, .3))
            m = H.at(X, y, Z, .7)
            fil = np.exp(-(v / .06)) + .28 * np.exp(-v / .28)
            heat += (1.0 if s > 0 else .4) * fil * np.clip(.45 + .55 * m, 0, 1.4) * (.42 + .8 * rim)
            veil += np.clip(.5 + .35 * m, 0, 1) * (.5 if s > 0 else .3)
        heat = on * (heat * 1.1 + 1.0 * rim * veil ** 1.5 * 1.6 + .07 * veil)
        heat *= smooth(1, .985, R)
        c = hot(heat, RAMP) + SMOKE * (on * .3)[..., None]
        frames.append((shrink(c, 2), shrink(np.clip(c.max(-1) * 1.25 + on * (.10 + .45 * rim * np.clip(veil, 0, 1)), 0, 1), 2)))
    return grid(frames)


@nb.njit(parallel=True, fastmath=True, cache=True)
def rays(X, Y, ny, nz):
    """Ход света у дыры массы 1: где луч пересёк плоскость диска (до трёх раз) и упал ли за горизонт"""
    h, w = X.shape
    R, U, fell = np.zeros((3, h, w)), np.zeros((3, h, w)), np.zeros((h, w))
    for i in nb.prange(h):
        for j in range(w):
            x, y, z, a, b, c = X[i, j], Y[i, j], 40., 0., 0., -1.
            hh = x * x + y * y
            side, k = y * ny + z * nz, 0
            for _ in range(1500):
                r = np.sqrt(x * x + y * y + z * z)
                if r < 2.02:
                    fell[i, j] = 1
                    break
                if r > 60:
                    break
                dt = min(max(r * .03, .015), 1.)
                q = -3 * hh / r ** 5 * dt
                a, b, c = a + q * x, b + q * y, c + q * z
                x2, y2, z2 = x + a * dt, y + b * dt, z + c * dt
                now = y2 * ny + z2 * nz
                if side * now < 0 and k < 3:
                    t = side / (side - now)
                    px, py, pz = x + (x2 - x) * t, y + (y2 - y) * t, z + (z2 - z) * t
                    v = -py * nz + pz * ny
                    R[k, i, j], U[k, i, j] = np.sqrt(px * px + v * v), np.arctan2(v, px)
                    k += 1
                x, y, z, side = x2, y2, z2, now
    return R, U, fell


def hole(size=256):
    q = size * 2
    x, y, R = disk(q)
    tilt, roll = np.radians(12), np.radians(-14)
    x, y = x * np.cos(roll) - y * np.sin(roll), -(x * np.sin(roll) + y * np.cos(roll))
    reach = 17.0  # половина кадра в единицах массы дыры
    X, Y = x * reach, y * reach
    Rs, Us, fell = rays(X, Y, np.cos(tilt), np.sin(tilt))
    hits = [(r > 0, r, u, np.cos(u)) for r, u in zip(Rs, Us)]
    rng = np.random.default_rng(9)
    P, W = noise2(rng, 256, 1024, 1.25, sx=.55, sy=2.2), noise2(rng, 256, 1024, 1.9, 1, 1)
    inner, outer = 5.0, 13.6

    def pattern(r, phi):
        u, w = (phi / (2 * np.pi) % 1) * 1024, np.clip((r - inner) / (outer - inner), 0, 1) * 255
        return .62 + .34 * nd.map_coordinates(P, [w, u], order=1, mode="wrap") + .2 * nd.map_coordinates(W, [w, u], order=1, mode="wrap")
    frames = []
    for f in range(16):
        k = f / 16
        heat, cover = np.zeros(X.shape), np.zeros(X.shape)
        for mask, r, phi, way in hits:
            om = 2.3 * (inner / np.maximum(r, inner)) ** 1.5
            s = (1 - k) * pattern(r, phi - om * k) + k * pattern(r, phi - om * (k - 1))
            env = smooth(inner, inner + .7, r) * smooth(outer, outer - 6, r)
            glow = np.clip(s, 0, 2) ** 1.7 * env * (inner / np.maximum(r, inner)) ** 1.1 * (1 + .38 * way) ** 1.5
            a = np.where(mask, np.clip(env * (.35 + .7 * s), 0, 1), 0)
            heat += (1 - cover) * np.where(mask, glow, 0) * 1.05
            cover = cover + (1 - cover) * a
        heat = heat + .5 * nd.gaussian_filter(heat, 7) + .35 * nd.gaussian_filter(heat, 26)
        heat = nd.gaussian_filter(heat, .9)
        edge = smooth(1, .72, R)
        c = hot(heat, VIOLET) * edge[..., None]
        al = np.clip(np.maximum(np.maximum(fell * 1.0, cover * edge), c.max(-1) * 1.4), 0, 1)
        # вокруг дыры темнее: она съедает свет
        shade = .62 * np.exp(-(R / .55) ** 4)
        frames.append((shrink(c, 2), shrink(np.maximum(al, shade), 2)))
    return grid(frames)


def main(src, out, only=None):
    os.makedirs(out, exist_ok=True)

    def save(name, rgb, a, bright=1.8):
        im = np.concatenate([srgb(rgb / bright), np.clip(a, 0, 1)[..., None]], -1)
        Image.fromarray((im * 255 + .5).astype(np.uint8), "RGBA").save(os.path.join(out, "Fx%s.png" % name))
        print(name, flush=True)

    def lit(name, heat, ramp=RAMP, bright=1.8, dark=None):
        c = hot(np.clip(heat, 0, 1.25), ramp)
        a = np.clip(c.max(-1) * 1.5, 0, 1)
        if dark is not None:
            c, a = c + SMOKE * (dark * (1 - a))[..., None], np.maximum(a, dark)
        save(name, c, a, bright)
    rng = lambda s: np.random.default_rng(s)

    def bolts(i):
        lit("Mage_Arc%d" % i, bolt(rng(20 + i)) * .82)

    def arcs():
        q = [glowing(figure(rng(30 + i), 512, 60, .8, .3, .95, .42, 1.7), 7) * 1.25 * smooth(1, .7, disk(512)[2]) for i in range(4)]
        lit("Mage_Arcs", np.block([[q[0], q[1]], [q[2], q[3]]]) * .8)

    def burn():  # ожог на земле: ветвистый узор разряда и жар в нём; гарь рисует Fx_SootBurn
        r = disk(1024)[2]
        n = noise2(rng(41), 1024, 1024, 1.6)
        c = figure(rng(40), 1024, 420, .7, .1, .98, .36, 1.5)
        fade = smooth(1, .82, r)
        heat = (c * 1.1 + nd.gaussian_filter(c, 2.2) * 1.3 + nd.gaussian_filter(c, 9) * 1.1) * fade * (.5 + .6 * smooth(1, .1, r))
        lit("Mage_Burn", heat * .8)
        soot = smooth(.98, .35, r + .10 * n) * (.55 + .16 * noise2(rng(42), 1024, 1024, 1.1)) + nd.gaussian_filter(c, 3) * 2.2 * fade
        save("_SootBurn", np.ones((1024, 1024, 3)) * np.array((.030, .027, .030)), np.clip(soot, 0, .93), 1)

    def wave():  # волна: рваный гребень плазмы, за ним разряды и гарь
        q = 1024
        x, y, r = disk(q)
        ang = np.arctan2(y, x)
        u = (ang / (2 * np.pi) % 1) * q
        g = rng(50)
        a, b, c = noise2(g, q, q, 1.5, 3, .6), noise2(g, q, q, 1.15, 5, .35), noise2(g, q, q, 1.9, 1, 1)
        s = lambda n: nd.map_coordinates(n, [np.clip(r, 0, .999) * q, u], order=1, mode="wrap")
        crest = .80 + .042 * s(c) + .022 * s(a)
        streak = np.clip(.5 + .42 * s(b), 0, 1.5)
        behind = np.clip((crest - r) / .36, 0, 1)
        heat = np.where(r < crest, np.exp(-behind * 2.6) * streak ** 2 * .95, 0) + np.exp(-((r - crest) / .011) ** 2) * np.clip(.05 + .7 * s(c + .8 * b), 0, 1.2)
        heat += .8 * np.exp(-np.abs(s(a)) / .07) * np.exp(-behind * 2) * (r < crest)
        heat = (heat + .4 * nd.gaussian_filter(heat, 6)) * smooth(1, .93, r)
        lit("Mage_Wave", shrink(heat, 2) * .9, dark=shrink(np.where(r < crest, np.exp(-behind * 2) * .72 * np.clip(.8 + .3 * s(c), 0, 1), 0), 2))

    def edge():  # граница зоны: полоса тлеющих разрядов, вдоль повторяется
        h, w = 1024, 256
        g = rng(60)
        x = ((np.arange(w) + .5) / w * 2 - 1)[None]
        path = noise2(g, h, 1, 1.4)[:, :1] * .10
        n, m = noise2(g, h, w, 1.35, 1, .45), noise2(g, h, w, 1.7)
        e = x - path
        heat = np.exp(-(e / (.028 + .012 * m)) ** 2) * np.clip(.45 + .5 * m, 0, 1.3) + 1.0 * np.exp(-np.abs(n) / .06) * np.exp(-(e / .42) ** 2) + .22 * np.exp(-(e / .3) ** 2)
        lit("Mage_Edge", heat * smooth(1, .75, np.abs(x)) * .9, dark=.85 * np.exp(-(e / .5) ** 2) * smooth(1, .75, np.abs(x)) * np.clip(.7 + .3 * m, 0, 1))

    def beams():  # луч: сплошной, рваный, нити. Вдоль — вверх
        h, w = 1024, 256
        g = rng(70)
        x = ((np.arange(w) + .5) / w * 2 - 1)[None]
        y = ((np.arange(h) + .5) / h)[:, None]
        n, m, k = noise2(g, h, w, 1.3, 1, 7), noise2(g, h, w, 1.05, 1, 16), noise2(g, h, w, 1.8, 1, 2)
        t = y * 2 * np.pi
        ropes = 0
        for a, f, q, wd in ((.20, 2.2, 0, .055), (.17, 3.1, 2.1, .045), (.24, 1.6, 4.2, .035), (.10, 4.7, 1.0, .03)):  # жгуты вьются вокруг оси
            mid = a * np.sin(f * t + q) * np.sin(np.pi * y) ** .3 + .05 * nd.gaussian_filter1d(noise2(g, h, 4, 1.5)[:, :1], 2, 0)
            ropes = ropes + np.exp(-((x - mid) / wd) ** 2) * (.75 + .35 * np.cos(f * t + q)) + .25 * np.exp(-((x - mid) / (wd * 3)) ** 2)
        e = np.abs(x)
        warp = nd.map_coordinates(n, [np.arange(h)[:, None] + 26 * k, np.arange(w)[None] + 9 * k], order=1, mode="wrap")
        fil = np.exp(-np.abs(warp + .35 * m) / .15)
        for i, (core, gone) in enumerate(((1, -1.4), (.4, -.1), (.08, .7))):
            heat = core * np.exp(-(e / .035) ** 2) * .55 + ropes * (.40 - .06 * i) * np.clip(.75 + .45 * warp, .15, 1.5) + (.62 * fil + .10 * np.clip(.5 + .5 * warp, 0, 1.5)) * np.exp(-(e / .42) ** 2)
            tear = smooth(gone - .25, gone + .5, n + .3 * k + .5 * core)
            ends = smooth(0, .05, y) * smooth(1, .9, y)
            q = heat * tear * smooth(1, .8, np.abs(x)) * ends
            lit("Mage_Beam%d" % (i + 1), (q + .3 * nd.gaussian_filter(q, 8)) * .92, dark=np.exp(-(e / .5) ** 2) * (.85 - .2 * i) * tear * ends * smooth(1, .8, np.abs(x)))

    def smoke():  # клубы: почти чёрный дым, жар только в прожилках
        for n, gain, thick in (("blast1", 1.25, 1.0), ("flame", .5, .35)):
            t = np.asarray(Image.open(os.path.join(src, n + ".png")).convert("RGBA")).astype(float) / 255
            h = np.clip(t[..., 0] ** 2.5 * 1.45 * gain, 0, 1.25)
            c = np.array((.026, .032, .068)) * (t[..., 1:2] ** 2.0) + hot(h, RAMP)
            glow = np.clip(hot(h, RAMP).max(-1) * 1.6, 0, 1)
            save("Mage_%s" % {"blast1": "Blast", "flame": "Flame"}[n], c, t[..., 3] ** 1.15 * (thick * .92 + (1 - thick * .92) * glow) * cells(len(t)), 1.6)
    jobs = dict(arc1=lambda: bolts(1), arc2=lambda: bolts(2), arc3=lambda: bolts(3), arcs=arcs, burn=burn, wave=wave, edge=edge, beam=beams, smoke=smoke,
                orb=lambda: save("Mage_Orb", *orb()), shell=lambda: save("Mage_Shell", *shell()), hole=lambda: save("Mage_Hole", *hole()))
    for name in only.split(",") if only else jobs:
        jobs[name]()


if __name__ == "__main__":
    main(*sys.argv[1:4])
