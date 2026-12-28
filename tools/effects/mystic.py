"""Картинки мага мистики (ilias 28.12.2026: «у нас маг мистики, эффекты фиолетовые, вместо молний что-то другое»).

    python3 tools/effects/mystic.py СЫРЬЁ ПАПКА ВИД [имена через запятую]

ВИД: stars — звёздная пыль и туманность, runes — печати и руны, silk — эфирные нити.
Имена картинок те же, что у arcane.py: луч, шар, щит, волну и ожог игра берёт отсюда без правок кода.
Шёлк пламени — свёртка шума вдоль линий вихревого поля. Знаки придуманы здесь.
"""
import os
import sys

import numba as nb
import numpy as np
import scipy.ndimage as nd
from PIL import Image, ImageDraw

import arcane
from arcane import ball, disk, grid, noise2, shrink
from paint import cells, hot, smooth, srgb

RAMP = (0x0E0220, 0x500C9E, 0xA834F5, 0xE6A6FF, 0xFFF6FF)
SMOKE = np.array((.026, .011, .050))
TAU = 2 * np.pi


@nb.njit(parallel=True, fastmath=True, cache=True)
def lic(vx, vy, a, steps):
    """Размазывает шум a вдоль линий поля, края замкнуты"""
    h, w = a.shape
    out = np.zeros((h, w))
    for i in nb.prange(h):
        for j in range(w):
            s, q = 0., 0.
            for way in (-1., 1.):
                x, y = j + .5, i + .5
                for k in range(steps):
                    u, v = int(x) % w, int(y) % h
                    g = 1 - k / steps
                    s += a[v, u] * g
                    q += g
                    x += way * vx[v, u]
                    y += way * vy[v, u]
            out[i, j] = s / q
    return out


def curl(rng, h, w, beta):
    n = noise2(rng, h, w, beta)
    y, x = np.roll(n, -1, 0) - np.roll(n, 1, 0), np.roll(n, -1, 1) - np.roll(n, 1, 1)
    k = np.hypot(x, y).mean() + 1e-9
    return y / k, -x / k


def silk(rng, vx, vy, steps, fine=1.1):
    """Тонкие светящиеся волокна вдоль поля, 0…1,3"""
    k = np.hypot(vx, vy) + 1e-6
    n = noise2(rng, *vx.shape, .35)
    a = lic(vx / k, vy / k, n, steps)
    a = lic(vx / k, vy / k, a, steps // 3)
    a = (a - a.mean()) / a.std()
    return np.clip(.5 + .42 * a, 0, 1.4) ** (2.6 * fine)


def cloud(rng, h, w, sx=1, sy=1):
    """Туманность: мягкие клубы с яркими гребнями"""
    a, b, c = noise2(rng, h, w, 1.7, sx, sy), noise2(rng, h, w, 1.35, sx, sy), noise2(rng, h, w, 2.4, sx, sy)
    return np.clip(.34 + .22 * a + .16 * c, 0, 1.2) * (.55 + .9 * np.exp(-np.abs(b) / .25))


def star(h, w, y, x, r, turn=0., rays=True):
    """Звезда: ядро и четыре тонких луча, края замкнуты"""
    dy = (np.arange(h)[:, None] - y + h / 2) % h - h / 2
    dx = (np.arange(w)[None] - x + w / 2) % w - w / 2
    c, s = np.cos(turn), np.sin(turn)
    u, v = np.abs(dx * c + dy * s) / r, np.abs(dy * c - dx * s) / r
    a = 1.6 * np.exp(-(u * u + v * v) / .006) + .22 * np.exp(-np.hypot(u, v) / .16)
    if rays:
        a = a + .8 * np.exp(-u / .24 - (v / .03) ** 2) + .8 * np.exp(-v / .24 - (u / .03) ** 2)
    return a


def stars(rng, h, w, count, big, where):
    """Россыпь: много пыли и несколько крупных звёзд. where(y, x) — вероятность места"""
    a = np.zeros((h, w))
    dust = rng.random((h, w)) < count / (h * w) * np.clip(where, 0, 3)
    a[dust] = rng.random(dust.sum()) ** 2.5 * 14 + 2
    a = nd.gaussian_filter(a, 1.0, mode="wrap")
    p = np.clip(where, 0, None).ravel() ** 1.5
    for i in rng.choice(h * w, big, p=p / p.sum(), replace=False):
        a = a + star(h, w, i // w, i % w, rng.uniform(34, 80) * (h / 1024) ** .7 * (1 if h == w else .75), rng.uniform(-.2, .2)) * rng.uniform(.6, 1)
    return a


def glyph(rng, d, cx, cy, s, a, width):
    """Знак из дуг, точек и колец: выдуманный, на настоящие руны и буквы нарочно не похож. Повёрнут на a"""
    c, q = np.cos(a), np.sin(a)
    P = lambda x, y: (cx + (x * c - y * q) * s, cy + (x * q + y * c) * s)
    L = lambda p: d.line([P(*t) for t in p], fill=1.0, width=width, joint="curve")
    bow = lambda x, y, r, lo, hi, sy=1: L([(x + r * np.cos(t), y + r * sy * np.sin(t)) for t in np.linspace(np.radians(lo), np.radians(hi), 22)])

    def dot(x, y, r=.13):
        u, v = P(x, y)
        d.ellipse([u - r * s, v - r * s, u + r * s, v + r * s], fill=1.0)
    m = rng.choice((-1, 1))
    kind = rng.integers(0, 7)
    if kind == 0:  # глаз
        bow(0, .55, .95, 215, 325), bow(0, -.55, .95, 35, 145), dot(0, 0, .2)
    elif kind == 1:  # разомкнутое кольцо с искрой
        bow(0, 0, .75, 40, 320), dot(0, 0, .2)
    elif kind == 2:  # росток
        L([(0, .95), (0, -.1)]), bow(-.4, -.1, .4, 180, 360), bow(.4, -.1, .4, 180, 360), dot(0, -.8)
    elif kind == 3:  # капля в круге
        bow(0, .25, .6, 0, 360), L([(0, .25), (0, -.95)]), dot(.5 * m, -.7)
    elif kind == 4:  # волна и две точки
        bow(-.38, 0, .38, 180, 360), bow(.38, 0, .38, 0, 180), dot(-.38, .55), dot(.38, -.55)
    elif kind == 5:  # завиток
        L([((.12 + .13 * t) * np.cos(t * 1.9) * m, (.12 + .13 * t) * np.sin(t * 1.9)) for t in np.linspace(0, 6, 40)])
    else:  # чаша
        bow(0, -.35, .7, 0, 180), L([(0, .35), (0, .9)]), bow(0, 1.3, .55, 225, 315), dot(0, -.5)


def drawing(h, w, k=2):
    im = Image.new("F", (w * k, h * k), 0)
    return im, ImageDraw.Draw(im), lambda: np.asarray(im.resize((w, h), Image.BOX)).astype(float)


def seal(rng, n, kind=0, thin=1.0):
    """Печать: кольца, пояс знаков, звёздчатый узор на 7, 8, 9 или 12 лучей (не 5 и не 6: это чужие символы)"""
    im, d, done = drawing(n, n)
    m, W = n, max(2, int(n / 512 * 5 * thin))

    def ring(r, w=W, cx=m, cy=m):
        r *= m
        d.ellipse([cx - r, cy - r, cx + r, cy + r], outline=1.0, width=int(w))
    at = lambda r, a: (m + np.cos(a) * r * m, m + np.sin(a) * r * m)
    ring(.93, W * 1.5), ring(.89, W * .6), ring(.70, W)
    count = 20 + 2 * kind
    for i in range(count):
        a = i / count * TAU
        glyph(rng, d, *at(.795, a), .062 * m, a + np.pi / 2, W)
    points, step = ((7, 3), (12, 4), (9, 3), (8, 3))[kind % 4]
    v = [at(.70, i * step / points * TAU - np.pi / 2) for i in range(points + 1)]
    for i in range(points):
        a, b = i / points * TAU - np.pi / 2, (i + step) / points * TAU - np.pi / 2
        d.line([at(.70, a), at(.70, b)], fill=.85, width=W)
    inner = .70 * np.cos(np.pi * step / points)
    ring(inner, W * .8), ring(inner * .82, W * .5)
    for i in range(points):
        a = (i + .5) / points * TAU - np.pi / 2
        x, y = at((.70 + inner) / 2 + .03, a)
        ring(.055, W * .7, x, y)
    for i in range(72):
        a = i / 72 * TAU
        d.line([at(.93, a), at(.955 if i % 6 else .985, a)], fill=.8, width=max(1, W // 2))
    for i in range(6):
        glyph(rng, d, *at(inner * .55, i / 6 * TAU), inner * .17 * m, i / 6 * TAU + np.pi / 2, W)
    return done()


def shine(c, wide):
    return c * 1.1 + .9 * nd.gaussian_filter(c, wide * .4) + 1.0 * nd.gaussian_filter(c, wide) + .8 * nd.gaussian_filter(c, wide * 3)


def swirl(rng, n, turns, wild, steps=60):
    """Вихрь шёлка в круге"""
    x, y, r = disk(n)
    u, v = curl(rng, n, n, 2.6)
    a = np.arctan2(y, x)
    out = 1 / np.maximum(np.hypot(1, turns), 1e-6)
    vx = (np.cos(a) - np.sin(a) * turns) * out + wild * u
    vy = (np.sin(a) + np.cos(a) * turns) * out + wild * v
    return silk(rng, vx, vy, steps), x, y, r, a


def main(src, out, kind, only=None):
    os.makedirs(out, exist_ok=True)
    arcane.SMOKE = SMOKE
    R = lambda s: np.random.default_rng(s + {"stars": 0, "runes": 1000, "silk": 2000}[kind])
    S, U, K = kind == "stars", kind == "runes", kind == "silk"

    def save(name, rgb, a, bright=1.8):
        im = np.concatenate([srgb(rgb / bright), np.clip(a, 0, 1)[..., None]], -1)
        Image.fromarray((im * 255 + .5).astype(np.uint8), "RGBA").save(os.path.join(out, "Fx%s.png" % name))
        print(name, flush=True)

    def paint(heat, dark=None):
        c = hot(np.clip(heat, 0, 1.25), RAMP)
        a = np.clip(c.max(-1) * 1.5, 0, 1)
        if dark is not None:
            c, a = c + SMOKE * (dark * (1 - a))[..., None], np.maximum(a, dark)
        return c, a

    def strip(i, h=1024, w=256):  # вместо разряда: струя, вдоль — вверх
        g = R(20 + i)
        x, y = ((np.arange(w) + .5) / w * 2 - 1)[None], ((np.arange(h) + .5) / h)[:, None]
        bend = (.16 * np.sin(TAU * (y * 1.3 + i * .37)) + .09 * np.sin(TAU * (y * 2.9 + i * .2))) * np.sin(np.pi * y)
        u, v = curl(g, h, w, 2.4)
        f = silk(g, .55 * u + np.gradient(bend[:, 0])[:, None] * w / 2, 1 + .35 * v, 90)
        if S:
            f = cloud(g, h, w, 1, .4) * 1.25
        e = np.abs(x - bend)
        env = np.exp(-(e / (.30 if S else .26)) ** 2)
        heat = f * env * (.95 if K else .6)
        if K:
            for q in range(3):
                mid = bend + (.10 + .06 * q) * np.sin(TAU * (y * (1.4 + .6 * q) + q / 3)) * np.sin(np.pi * y) ** .5
                heat = heat + (.5 + .4 * np.cos(TAU * y * (1.4 + .6 * q))) * np.exp(-np.abs(x - mid) / .025) * .8
        if S:
            heat = heat * .8 + stars(g, h, w, 900, 9, np.exp(-(e / .33) ** 2) * (np.abs(x) < .8)) * .75
        if U:
            im, d, done = drawing(h, w)
            for k in range(9):
                yy = (k + .7) / 9.4
                j = int(yy * h)
                glyph(g, d, (w / 2 + bend[j, 0] * w / 2) * 2, yy * h * 2, 62, g.uniform(-.25, .25), 9)
            heat = heat * .55 + shine(done(), 7) * .62
        heat = heat * smooth(1, .7, np.abs(x)) * smooth(0, .10, y) * smooth(1, .90, y)
        return paint(heat)

    def burst(i, n=512):  # вместо веера молний
        g = R(30 + i)
        f, x, y, r, a = swirl(g, n, (1.6, 2.4, 1.2, 2.0)[i], .45)
        arm = .5 + .5 * np.cos(2 * a - 5.5 * np.log(r + .08) + i)
        if S:
            f = .45 * f + cloud(g, n, n)
        if S:
            heat = f * (.25 + .95 * arm ** 1.5) * np.exp(-(r / .52) ** 2) * 1.1 + stars(g, n, n, 700, 14, np.exp(-(r / .5) ** 2) * (r < .85)) * .8 + .8 * np.exp(-(r / .10) ** 2)
        elif U:
            heat = shine(seal(g, n, i), 5) * .62 + .25 * f * np.exp(-((r - .8) / .2) ** 2)
        else:
            heat = f * (.35 + 1.0 * arm ** 2) * np.exp(-(r / .58) ** 2) * 1.35 + .35 * np.exp(-(r / .14) ** 2)
        return heat * smooth(1, .86 if U else .75, r)

    def burn(n=1024):  # след на земле
        g = R(40)
        f, x, y, r, a = swirl(g, n, 2.2, .5, 110)
        soft = noise2(R(41), n, n, 1.6)
        arm = .5 + .5 * np.cos(3 * a - 6 * np.log(r + .1))
        if S:
            f = .4 * f + cloud(g, n, n)
        if S:
            heat = f * (.3 + arm) * np.exp(-(r / .6) ** 2) * .9 + stars(g, n, n, 1600, 26, np.exp(-(r / .65) ** 2) * (r < .9)) * .8
        elif U:
            heat = shine(seal(g, n, 0), 7) * .62 + .30 * f * np.exp(-((r - .55) / .4) ** 2)
        else:
            heat = f * (.35 + arm) * np.exp(-(r / .62) ** 2) * 1.25
        save("Mage_Burn", *paint(heat * smooth(1, .9, r)))
        save("_SootBurn", np.ones((n, n, 3)) * np.array((.020, .012, .030)), smooth(.98, .30, r + .10 * soft) * (.62 + .14 * f), 1)

    def polar(n, count, g, h=256, w=1024):  # лента вдоль круга: повторяется count раз
        x, y, r = disk(n)
        u = (np.arctan2(y, x) / TAU % 1) * w * count % w
        return r, lambda t, lo, hi: nd.map_coordinates(t, [np.clip((r - lo) / (hi - lo), 0, 1) * (t.shape[0] - 1), u], order=1, mode="grid-wrap") * (r > lo) * (r < hi)

    def runes(g, h, w, count, size, width, lines=True):  # пояс знаков между двумя линиями
        im, d, done = drawing(h, w)
        for k in range(count):
            glyph(g, d, (k + .5) / count * w * 2, h, size * h, 0, width)
        for q in (.10, .90) if lines else ():
            d.line([(0, h * 2 * q), (w * 2, h * 2 * q)], fill=1.0, width=width)
        return done()

    def wave():
        q = 1024
        g = R(50)
        u, v = curl(g, 256, 1024, 2.2)
        f = silk(g, 1 + .3 * u, .55 * v, 90)
        if S:
            f = .5 * f + cloud(g, 256, 1024, .5, 1)
        r, on = polar(q, 1, g)
        crest = .80 + .03 * noise2(g, q, q, 2.2)
        back = np.clip((crest - r) / .40, 0, 1)
        heat = on(f, .3, 1) * np.where(r < crest, np.exp(-back * 2.4), np.exp(-((r - crest) / .03) ** 2)) * 1.25
        heat += .55 * np.exp(-((r - crest) / .012) ** 2)
        if U:
            heat = heat * .6 + on(shine(runes(g, 96, 2048, 34, .62, 5), 4), .62, .80) * .8
        if S:
            heat = heat * .8 + stars(g, q, q, 2600, 30, np.exp(-((r - .74) / .11) ** 2)) * .9
        heat = shrink(heat * smooth(1, .93, r), 2)
        save("Mage_Wave", *paint(heat, shrink(np.where(r < crest, np.exp(-back * 2.4) * .55, 0), 2)))

    def edge():
        h, w = 1024, 256
        g = R(60)
        x = ((np.arange(w) + .5) / w * 2 - 1)[None]
        u, v = curl(g, h, w, 2.3)
        f = silk(g, .55 * u, 1 + .3 * v, 90)
        if S:
            f = .3 * f + cloud(g, h, w, 1, .5)
        heat = f * np.exp(-(x / .38) ** 2) * 1.0 + .7 * np.exp(-(x / .035) ** 2)
        if U:
            heat = f * np.exp(-(x / .5) ** 2) * .35 + shine(np.pad(runes(g, 150, h, 9, .58, 7), ((53, 53), (0, 0))).T, 5) * .62
        if S:
            heat = heat * .8 + stars(g, h, w, 1300, 12, np.exp(-(x / .35) ** 2) * (np.abs(x) < .8) * np.ones((h, 1))) * .8
        save("Mage_Edge", *paint(heat * smooth(1, .75, np.abs(x)), .6 * np.exp(-(x / .5) ** 2) * smooth(1, .75, np.abs(x)) * np.ones((h, 1))))

    def beams():
        h, w = 1024, 256
        g = R(70)
        x, y = ((np.arange(w) + .5) / w * 2 - 1)[None], ((np.arange(h) + .5) / h)[:, None]
        u, v = curl(g, h, w, 2.4)
        f = silk(g, .45 * u, 1 + .3 * v, 120)
        if S:
            f = .4 * f + cloud(g, h, w, 1, .3)
        n = noise2(g, h, w, 1.6, 1, 3)
        extra = 0
        if S:
            extra = stars(g, h, w, 1500, 12, np.exp(-(x / .4) ** 2) * (np.abs(x) < .8) * np.ones((h, 1))) * .8
        if U:
            im, d, done = drawing(h, w)
            for k in range(11):
                glyph(g, d, w, (k + .7) / 11.4 * h * 2, 60, 0, 9)
            extra = shine(done(), 6) * .7
        for i, (core, gone) in enumerate(((1, -1.6), (.35, -.2), (.05, .6))):
            tw = sum(np.exp(-np.abs(x - .22 * np.sin(TAU * (y * 1.8 + q / 3))) / .03) * (.6 + .4 * np.cos(TAU * (y * 1.8 + q / 3))) for q in range(3))
            heat = core * np.exp(-(x / .09) ** 2) * (.45 if U else .8) + f * np.exp(-(x / (.36 + .05 * i)) ** 2) * 1.0 + tw * (.5 if K else .22) + extra
            tear = smooth(gone - .3, gone + .5, n + .4 * core)
            q = heat * tear * smooth(1, .8, np.abs(x)) * smooth(0, .05, y) * smooth(1, .9, y)
            save("Mage_Beam%d" % (i + 1), *paint(q, np.exp(-(x / .5) ** 2) * (.55 - .15 * i) * tear * smooth(0, .05, y) * smooth(1, .9, y) * smooth(1, .8, np.abs(x))))

    def globe(g, signs=True):  # развёртка четверти шара: по вертикали от полюса к полюсу, вдоль повторяется четыре раза
        h, w = 512, 256
        u, v = curl(g, h, w, 2.3)
        f = silk(g, 1 + .5 * u, .7 * v, 60)
        if S:
            f = f * .15 + cloud(g, h, w) * .75 + stars(g, h, w, 520, 9, np.ones((h, w))) * .9
        if U:
            f = f * (.45 if signs else .8)
            for lo, k in ((201, 2), (81, 1), (331, 1)) if signs else ():
                f[lo:lo + 110] += shine(runes(g, 110, w, k, .74, 7, False), 4) * .85
        return f

    def around(F, x, y, z, turn):
        lon = np.arctan2(x, z) + turn
        return nd.map_coordinates(F, [(np.arcsin(np.clip(y, -1, 1)) / np.pi + .5) * 511, (lon / TAU * 4 % 1) * 256], order=1, mode="grid-wrap")

    def orb(size=256):
        g = R(80)
        F, C = globe(g, False), silk(g, 1 + 0 * (t := curl(g, 128, 256, 2.2))[0] + .3 * t[0], .6 * t[1], 60)
        q, frames = size * 2, []
        x, y, r0 = disk(q)
        r, a = r0 / .6, np.arctan2(y, x)
        for k in range(16):
            turn = k / 16 * TAU / 4
            heat = 1.25 * np.exp(-(r / .33) ** 2)
            for depth, gain in ((1., .8), (.68, .7)):
                z = np.sqrt(np.clip(depth ** 2 - r * r, 0, 1))
                on = smooth(depth, depth - .06, r)
                for s in (1, -1):
                    heat += on * gain * (.9 if s > 0 else .3) * around(F, x / .6 / depth, y / .6 / depth, s * z / depth, turn * (1 if depth == 1 else -1))
            # вокруг — вихрь волокон
            halo = nd.map_coordinates(C, [np.clip((r - .7) / .95, 0, 1) * 127, ((a + turn + 1.1 * r) / TAU * 4 % 1) * 256], order=1, mode="grid-wrap")
            heat += halo * smooth(.7, 1, r) * np.exp(-np.clip(r - .95, 0, 9) / .20) * 1.0
            heat *= smooth(1, .8, r0)
            body = smooth(1.05, .75, r) * .7
            c = hot(heat * .85, RAMP) + SMOKE * body[..., None]
            frames.append((shrink(c, 2), shrink(np.clip(np.maximum(body, c.max(-1) * 1.5), 0, 1), 2)))
        save("Mage_Orb", *grid(frames))

    def shell(size=256):
        F, frames, q = globe(R(90)), [], size * 2
        x, y, r0 = disk(q)
        r = r0 / .93
        z = np.sqrt(np.clip(1 - r * r, 0, 1))
        on, rim = smooth(1, .95, r), (1 - z) ** 2.6
        for k in range(16):
            turn = k / 16 * TAU / 4
            heat = on * sum(around(F, x / .93, y / .93, s * z, turn) * w for s, w in ((1, .62), (-1, .25))) * (.55 + .7 * rim) + on * rim * .75
            c = hot(heat, RAMP) + SMOKE * (on * .3)[..., None]
            frames.append((shrink(c, 2), shrink(np.clip(c.max(-1) * 1.25 + on * (.08 + .3 * rim), 0, 1), 2)))
        save("Mage_Shell", *grid(frames))

    def hole():
        arcane.VIOLET = (0x0A0218, 0x4A0FA0, 0x9A3CFF, 0xE0B0FF, 0xFFF8FF)
        save("Mage_Hole", *arcane.hole())

    def smoke():
        for n, gain, thick in (("blast1", 1.15, .8), ("flame", .62, .3)):
            t = np.asarray(Image.open(os.path.join(src, n + ".png")).convert("RGBA")).astype(float) / 255
            c = np.array((.075, .030, .135)) * (t[..., 1:2] ** 1.9) + hot(np.clip(t[..., 0] ** 2.0 * 1.4 * gain, 0, 1.25), RAMP)
            glow = np.clip(c.max(-1) * 1.6, 0, 1)
            save("Mage_%s" % {"blast1": "Blast", "flame": "Flame"}[n], c, t[..., 3] ** 1.1 * (thick + (1 - thick) * glow) * cells(len(t)), 1.6)

    def arcs():
        q = [burst(i) for i in range(4)]
        save("Mage_Arcs", *paint(np.block([[q[0], q[1]], [q[2], q[3]]])))

    jobs = dict(arc=lambda: [save("Mage_Arc%d" % i, *strip(i)) for i in (1, 2, 3)], arcs=arcs, burn=burn, wave=wave, edge=edge, beam=beams, orb=orb, shell=shell, smoke=smoke, hole=hole)
    for name in only.split(",") if only else jobs:
        jobs[name]()


if __name__ == "__main__":
    main(*sys.argv[1:5])
