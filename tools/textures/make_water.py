"""Картинки воды в стиле ролика ilias: галька на дне, цвет по глубине, сетка бликов, бегущие струи, пена, водопад.

Запуск: python3 tools/textures/make_water.py ПАПКА, загрузка в Roblox: upload_textures.py ПАПКА.
Воду рисуют ленты Beam (src/client/Water.client.lua). У ленты вертикаль картинки идёт вдоль течения, горизонталь — поперёк.
По вертикали картинки стыкуются сами с собой. Берега одинаковые с обеих сторон: какой край ленты левый, неважно.
"""
import os, sys
import numpy as np
from PIL import Image
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_textures as mt
from make_textures import blur, grid, mix, noise, step, stones, tint

OUT = mt.OUT
WIDE = 36.0  # стадов поперёк картинки глубины: русло 30–34 и запас под берег


def rgba(name, color, alpha):
    """Цвет задан и там, где прозрачно: иначе вокруг пены в игре появляется тёмная кайма."""
    a = np.clip(alpha, 0, 1)
    c = np.broadcast_to(np.asarray(color, np.float32), a.shape + (3,))
    Image.fromarray((np.dstack([np.clip(c, 0, 1), a]) * 255 + 0.5).astype(np.uint8)).save(os.path.join(OUT, name + "_color.png"))


def pebbles(n=1024):
    """Окатанная галька: крупные светлые камни, между ними мелкие, в щелях тёмный песок. Камни не налезают друг на друга."""
    rng = np.random.default_rng(301)
    h, own = np.zeros((n, n), np.float32), np.zeros((n, n), int)
    taken, count = np.zeros((n, n), bool), 0
    wob = noise(n, 302, 3, 14) * 0.05
    for lo, hi, tries in ((44, 66, 260), (24, 40, 900), (12, 20, 2600), (6, 10, 5000)):
        for _ in range(tries):
            r, asp, ang = rng.uniform(lo, hi), rng.uniform(0.72, 1), rng.uniform(0, np.pi)
            cx, cy = rng.integers(0, n, 2)
            m = int(r * 1.25) + 2
            ys, xs = np.arange(cy - m, cy + m + 1), np.arange(cx - m, cx + m + 1)
            at = np.ix_(ys % n, xs % n)
            dx, dy = np.meshgrid(xs - cx, ys - cy)
            u, v = dx * np.cos(ang) + dy * np.sin(ang), (dy * np.cos(ang) - dx * np.sin(ang)) / asp
            d = np.maximum(np.hypot(u, v) / r + wob[at], 0)
            if (taken[at] & (d < 1.06)).any():
                continue
            count += 1
            on = d < 1
            dome = np.sqrt(np.clip(1 - d ** 2.6, 0, 1)) * (0.45 + 0.55 * r / 66)
            h[at] = np.where(on, dome, h[at])
            own[at] = np.where(on, count, own[at])
            taken[at] |= d < 1.03
    stone = step(0.0, 0.16, h)
    warm = np.array([0.82, 0.76, 0.58], np.float32)
    cool = np.random.default_rng(9).random(count + 1)[own] < 0.16
    col = tint(own, 7, 0.24, 0.05) * np.where(cool[..., None], np.array([0.52, 0.60, 0.58], np.float32), warm)
    grain = noise(n, 9, 6, 90)
    sand = np.array([0.40, 0.38, 0.29], np.float32) * (1 + 0.10 * grain)[..., None]
    col = sand * (1 - stone[..., None]) + col * (1 + 0.04 * grain)[..., None] * stone[..., None]
    mt.save("Pebbles", n, col, blur(h, 1.0) * 16, 0.72 - 0.16 * stone, 0.9, 7)


def across(n):
    x, y = grid(n)
    return np.abs(x - 0.5) * WIDE, y


def depth(n=512):
    """Глубина выбирает цвет: у берега вода почти прозрачная, дальше бирюза, посередине синие пятна."""
    d, _ = across(n)
    d = d + noise(n, 21, 1, 7, 1.8) * 1.5
    mid, deep = 1 - step(11.5, 15, d), 1 - step(6.8, 8.6, d)
    c = mix(np.broadcast_to(np.array([0.56, 0.80, 0.70], np.float32), (n, n, 3)), [0.10, 0.52, 0.56], mid)
    c = mix(c, [0.07, 0.33, 0.45], deep)
    rgba("WaterDepth", c, 0.10 + 0.32 * mid + 0.24 * deep)


def ridge(z, w):
    return np.exp(-(z / w) ** 2)


def net(n=512):
    """Сетка солнечных бликов: тонкие изогнутые нити, местами ярче."""
    a, _ = stones(n, 7, 7, 0.45, 401, 0.055)
    b, _ = stones(n, 11, 11, 0.45, 411, 0.05)
    lit = 0.45 + 0.55 * step(-0.7, 1.1, noise(n, 31, 1, 5))
    k = np.exp(-a / 2.3) + 0.45 * np.exp(-b / 1.7) + 0.16 * np.exp(-a / 10)
    rgba("WaterNet", [0.86, 1.0, 0.90], k * lit * 0.85)


def streaks(n=1024):
    """Белые штрихи вдоль течения: редкие, тонкие, сходят на нет к концам. Собраны пучками, как след струи."""
    rng = np.random.default_rng(51)
    k = np.zeros((n, n), np.float32)
    for _ in range(26):
        gx, gy = rng.uniform(0.12, 0.88) * n, rng.uniform(0, n)
        for _ in range(rng.integers(3, 9)):
            x0, y0 = gx + rng.normal(0, 20), gy + rng.normal(0, 110)
            half, w = int(rng.uniform(50, 170)), rng.uniform(0.9, 2.6)
            bend, power = rng.uniform(-9, 9), rng.uniform(0.35, 1)
            t = np.arange(-half, half + 1) / half
            cx = x0 + bend * t * t
            xs = np.arange(int(x0) - 18, int(x0) + 19)
            thin = w * (1 - np.abs(t) ** 1.5) + 0.25
            line = np.exp(-((xs[None, :] - cx[:, None]) / thin[:, None]) ** 2) * (1 - t ** 4)[:, None] * power
            at = np.ix_((int(y0) + np.arange(-half, half + 1)) % n, xs % n)
            k[at] = np.maximum(k[at], line)
    k *= 0.75 + 0.35 * np.clip(noise(n, 53, 10, 120, 0.8), -1, 1)
    d, _ = across(n)
    rgba("WaterStreaks", [0.95, 1.0, 1.0], k * (1 - step(14, 17, d)))


def shore(n=512):
    """Кромка: неровная белая линия посередине, по бокам кружево и бледный след."""
    x, _ = grid(n)
    u = (x - 0.5) + noise(n, 61, 1, 6, 1.6, (6, 1)) * 0.035
    lace, _ = stones(n, 10, 20, 0.45, 421, 0.03)
    a = 0.95 * ridge(u, 0.055) + 0.55 * np.exp(-lace / 3.0) * ridge(u, 0.17) + 0.18 * ridge(u, 0.2)
    rgba("WaterShore", [0.96, 1.0, 0.99], a * (1 - step(0.36, 0.48, np.abs(x - 0.5))))


def fall(n=512):
    """Водопад: бирюзовое полотно, по нему белые и мятные струи, края рваные."""
    s = noise(n, 71, 3, 120, 0.7, (1, 26))
    t = noise(n, 77, 3, 60, 1.0, (1, 18))
    white, mint = step(0.65, 1.7, s), step(0.1, 1.4, t)
    c = mix(np.broadcast_to(np.array([0.13, 0.62, 0.64], np.float32), (n, n, 3)), [0.55, 0.90, 0.86], mint)
    c = mix(c, [0.97, 1.0, 1.0], white)
    x, _ = grid(n)
    edge = 1 - step(0.43, 0.5, np.abs(x - 0.5) + 0.02 * t)
    rgba("WaterFall", c, (0.72 + 0.28 * np.maximum(white, mint * 0.6)) * edge)


def foam(n=512):
    """Бурная пена у подножия водопада: белые рваные осколки, вытянутые по течению."""
    k = np.zeros((n, n), np.float32)
    for cols, rows, seed, part in ((9, 9, 431, 0.7), (16, 14, 441, 0.55)):
        a, i = stones(n, cols, rows, 0.45, seed, 0.008)
        on = np.random.default_rng(seed).random(i.max() + 1)[i]
        k = np.maximum(k, step(1.5, 4, a) * np.where(on < part, 0.55 + 0.45 * on / part, 0))
    x, _ = grid(n)
    rgba("WaterFoam", [0.97, 1.0, 1.0], (0.22 + 0.78 * k) * (1 - step(0.36, 0.5, np.abs(x - 0.5) + 0.03 * noise(n, 81, 2, 12))))


def ring(n=256):
    """Пена вокруг камней и опор: рваное кольцо."""
    x, y = grid(n)
    r = np.hypot(x - 0.5, y - 0.5) * 2 + noise(n, 91, 2, 9) * 0.045
    lace, _ = stones(n, 12, 12, 0.45, 441, 0.03)
    a = 0.95 * ridge(r - 0.66, 0.07) + (0.6 * np.exp(-lace / 2.2) + 0.15) * ridge(r - 0.74, 0.16)
    rgba("WaterRing", [0.96, 1.0, 0.99], a * (1 - step(0.9, 1.0, np.hypot(x - 0.5, y - 0.5) * 2)))


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for fn in (pebbles, depth, net, streaks, shore, fall, foam, ring):
        fn()
