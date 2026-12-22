"""Рисованные текстуры площади лобби: цвет, нормали, шероховатость. Всё считается кодом и стыкуется без швов.

Запуск: python3 tools/textures/make_textures.py ПАПКА   (нужны numpy и Pillow)
Цвет почти белый: в игре он умножается на Color детали, поэтому одна текстура красит и песочный, и серый камень.
Нормали в формате OpenGL (зелёный канал вверх), как требует Roblox. Загрузка в Roblox: upload_textures.py.
"""
import os, sys
import numpy as np
from PIL import Image

OUT = sys.argv[1] if len(sys.argv) > 1 else "."


def freq(n):
    f = np.fft.fftfreq(n) * n
    return np.sqrt(f[:, None] ** 2 + f[None, :] ** 2)


def noise(n, seed, lo=2, hi=64, p=1.6, stretch=(1, 1)):
    """Бесшовный шум: белый шум, у которого оставлены частоты lo..hi. stretch вытягивает рисунок по (x, y)."""
    w = np.random.default_rng(seed).standard_normal((n, n))
    f = np.fft.fftfreq(n) * n
    r = np.sqrt((f[:, None] * stretch[1]) ** 2 + (f[None, :] * stretch[0]) ** 2)
    a = np.where((r >= lo) & (r <= hi), 1 / np.maximum(r, 1) ** p, 0)
    z = np.fft.ifft2(np.fft.fft2(w) * a).real
    return (z / z.std()).astype(np.float32)


def blur(z, px):
    n = len(z)
    return np.fft.ifft2(np.fft.fft2(z) * np.exp(-2 * (np.pi * px * freq(n) / n) ** 2)).real.astype(np.float32)


def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def mix(a, b, t):
    t = t[..., None] if np.ndim(t) == 2 else t
    return a * (1 - t) + np.array(b, np.float32) * t


def grid(n):
    c = (np.arange(n, dtype=np.float32) + 0.5) / n
    return np.meshgrid(c, c)


def stones(n, cols, rows, jitter, seed, warp=0.0):
    """Камни вперевязку (Вороной по сдвинутой сетке). Возвращает расстояние до шва в пикселях и номер камня."""
    x, y = grid(n)
    if warp:
        x = x + noise(n, seed + 1, 2, 10) * warp
        y = y + noise(n, seed + 2, 2, 10) * warp
    u, v = x * cols, y * rows
    rng = np.random.default_rng(seed)
    jx, jy = rng.uniform(-jitter, jitter, (2, rows, cols)).astype(np.float32)
    asp = rows / cols
    cu, cv = np.floor(u).astype(int), np.floor(v).astype(int)
    best = np.full((n, n), 1e9, np.float32)
    cid = np.zeros((n, n), int)
    bx, by = np.zeros((n, n), np.float32), np.zeros((n, n), np.float32)
    cand = []
    for dy in range(-2, 3):
        for dx in range(-2, 3):
            r, c = cv + dy, cu + dx
            rr, cc = r % rows, c % cols
            px = (c + 0.5 + 0.5 * (rr % 2) - 0.25 + jx[rr, cc] - u) * asp
            py = r + 0.5 + jy[rr, cc] - v
            d = px * px + py * py
            m = d < best
            best = np.where(m, d, best)
            bx, by = np.where(m, px, bx), np.where(m, py, by)
            cid = np.where(m, rr * cols + cc, cid)
            cand.append((px, py))
    edge = np.full((n, n), 1e9, np.float32)
    for px, py in cand:
        ex, ey = px - bx, py - by
        l = np.sqrt(ex * ex + ey * ey)
        d = ((px + bx) * ex + (py + by) * ey) / (2 * np.maximum(l, 1e-6))
        edge = np.where(l > 1e-4, np.minimum(edge, d), edge)
    return edge * n / rows, cid


def blocks(n, rows, widths, seed, wobble, c=0.012):
    """Тёсаная кладка: ряды одной высоты, камни разной ширины. Расстояние до шва в пикселях и номер камня."""
    x, y = grid(n)
    x = (x + noise(n, seed + 1, 3, 24) * wobble) % 1
    y = (y + noise(n, seed + 2, 3, 24) * wobble) % 1
    rng = np.random.default_rng(seed)
    r = np.minimum((y * rows).astype(int), rows - 1)
    fy = y * rows - r
    dv = np.minimum(fy, 1 - fy) / rows
    dist, cid = np.zeros((n, n), np.float32), np.zeros((n, n), int)
    for i in range(rows):
        w = rng.uniform(0.7, 1.3, widths)
        cuts = np.concatenate([[0], np.cumsum(w / w.sum())])
        xx = (x + rng.random()) % 1
        k = np.clip(np.searchsorted(cuts, xx, "right") - 1, 0, widths - 1)
        dh = np.minimum(xx - cuts[k], cuts[k + 1] - xx)
        m = r == i
        # скруглённые углы камня
        a, b = np.maximum(c - dh, 0), np.maximum(c - dv, 0)
        d = np.where((a > 0) & (b > 0), c - np.sqrt(a * a + b * b), np.minimum(dh, dv))
        dist = np.where(m, d, dist)
        cid = np.where(m, i * widths + k, cid)
    return dist * n, cid


def tint(cid, seed, value, hue):
    """Свой оттенок у каждого камня, плитки, доски: главный приём живой поверхности."""
    k = cid.max() + 1
    rng = np.random.default_rng(seed)
    v = 1 + rng.uniform(-value, value * 0.6, k)
    h = rng.uniform(-hue, hue, k)
    return np.stack([v * (1 + h), v, v * (1 - h)], -1)[cid].astype(np.float32)


def save(name, size, color, height, rough, strength, ao=6, turn=False):
    """height в пикселях текстуры: наклон получается настоящий, strength его усиливает.
    turn — ещё набор <имя>Turn, повёрнутый против часовой: на стоячем цилиндре (башня) Roblox кладёт картинку
    повёрнутой по часовой, и без этого камни и черепица лежат на боку."""
    if turn:
        save(name + "Turn", min(size, 512), np.rot90(color), np.rot90(height), np.rot90(rough), strength, ao)
    n = len(height)
    # тень в углублениях и светлая кромка на выступах, как рисуют от руки
    cav = height - blur(height, ao)
    cav = cav / (np.abs(cav).max() + 1e-6)
    color = color * (1 + 0.55 * np.minimum(cav, 0) + 0.22 * np.maximum(cav, 0))[..., None]
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) / 2 * strength
    dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) / 2 * strength
    nz = 1 / np.sqrt(dx * dx + dy * dy + 1)
    normal = np.stack([-dx * nz, dy * nz, nz], -1) * 0.5 + 0.5
    for kind, a in (("color", color), ("normal", normal), ("rough", np.clip(rough, 0.05, 1))):
        im = Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8))
        s = size // 2 if kind == "rough" else size
        if s != n:
            im = im.resize((s, s), Image.LANCZOS)
        im.save(os.path.join(OUT, "%s_%s.png" % (name, kind)))
    print("%-8s средний цвет %s" % (name, np.round(np.clip(color, 0, 1).mean((0, 1)), 2)))


WHITE = np.array([1, 1, 1], np.float32)


def paving(n=1024):
    d, cid = blocks(n, 9, 6, 11, 0.0035, 0.034)
    grain, big = noise(n, 5, 8, 90, 1.5), noise(n, 6, 2, 9)
    dome = step(0, 24, d - 4 + grain * 0.8)
    lift = np.random.default_rng(9).uniform(-1.5, 1.5, cid.max() + 1).astype(np.float32)[cid]
    h = dome * (12 + lift) + grain * 0.5 * dome
    col = WHITE * 0.9 * tint(cid, 3, 0.17, 0.045) * (1 + 0.035 * grain + 0.03 * big)[..., None]
    joint = 1 - step(3, 9, d)
    moss = joint * step(0.2, 1.0, big + 0.3 * grain)
    col = mix(col, (0.58, 0.53, 0.46), joint * 0.85)
    col = mix(col, (0.42, 0.52, 0.24), moss * 0.8)
    save("Paving", n, col * 0.88, h, 0.86 - 0.38 * dome + 0.05 * grain + 0.1 * moss, 0.75, 10)
    # тот же рисунок для модели пола (LobbyHD, PavingSkin): модель не красится цветом детали, поэтому песочный тон в картинке
    save("PavingWarm", n, col * 0.88 * np.array([0.92, 0.82, 0.66]), h, 0.86 - 0.38 * dome + 0.05 * grain + 0.1 * moss, 0.75, 10)


def ashlar(n=1024):
    d, cid = blocks(n, 6, 4, 21, 0.0016)
    grain, big, chip = noise(n, 22, 8, 100, 1.5), noise(n, 23, 2, 10), noise(n, 24, 8, 40, 1.2)
    face = step(0, 9, d - 3.5 - 4 * np.maximum(chip - 0.9, 0))
    pits = step(1.5, 2.6, chip) * face
    h = face * 8 + grain * 0.45 * face + big * 0.8 * face - pits * 2.5
    col = WHITE * 0.92 * tint(cid, 25, 0.13, 0.04) * (1 + 0.03 * grain + 0.035 * big)[..., None]
    edge = face * (1 - step(9, 20, d))
    col = col * (1 + 0.09 * edge)[..., None]
    col = mix(col, (0.64, 0.58, 0.5), (1 - face) * 0.75)
    save("Ashlar", n, col * 0.8, h, 0.86 + 0.05 * grain - 0.1 * edge, 0.7, 8, turn=True)


def rubble(n=512):
    d, cid = stones(n, 5, 7, 0.3, 31, 0.012)
    grain, big = noise(n, 32, 6, 60, 1.5), noise(n, 33, 2, 8)
    dome = step(0, 20, d - 2 + grain * 0.8)
    h = dome * 11 + grain * 0.6 * dome
    col = WHITE * 0.9 * tint(cid, 34, 0.2, 0.05) * (1 + 0.04 * grain)[..., None]
    joint = 1 - step(1, 6, d)
    col = mix(col, (0.45, 0.4, 0.34), joint * 0.85)
    col = mix(col, (0.44, 0.55, 0.26), step(0.5, 1.4, big + 0.5 * joint + 0.25 * grain) * 0.75)
    save("Rubble", n, col, h, 0.9 - 0.12 * dome + 0.04 * grain, 0.8, 7)


def plaster(n=1024):
    grain, big, strokes = noise(n, 41, 16, 200, 1.1), noise(n, 42, 2, 9), noise(n, 43, 8, 90, 1.2, (1, 2.4))
    peel_at = noise(n, 44, 3, 40, 2.0)
    bare = step(1.62, 1.7, peel_at)  # пятна, где штукатурка отвалилась
    rim = step(1.45, 1.62, peel_at) * (1 - bare)
    d, cid = blocks(n, 16, 6, 45, 0.001)
    brick = step(0, 5, d - 2)
    col = WHITE * 0.95 * (1 + 0.035 * strokes + 0.04 * big + 0.015 * grain)[..., None]
    col = mix(col, (1.0, 0.98, 0.93), rim * 0.6)
    bricks = mix(np.array([0.74, 0.47, 0.36], np.float32) * tint(cid, 46, 0.2, 0.05), (0.66, 0.6, 0.52), 1 - brick)
    col = col * (1 - bare[..., None]) + bricks * bare[..., None]
    h = (1 - bare) * (7 + strokes * 0.45 + grain * 0.15) + bare * brick * 3 + rim * 0.6
    save("Plaster", 512, col * 0.8, h, 0.9 + 0.03 * grain, 0.8, 8)


def shingles(n=512, rows=8, cols=8):
    """Черепица чешуёй: каждый ряд лежит на нижнем, низ плитки скруглён, у каждой свой тон."""
    x, y = grid(n)
    x = x + noise(n, 51, 3, 12) * 0.0015
    h = np.zeros((n, n), np.float32)
    cid = np.zeros((n, n), int)
    lip = np.zeros((n, n), np.float32)
    rng = np.random.default_rng(52)
    drop = rng.uniform(-0.05, 0.05, (rows, cols))
    # снизу вверх: верхний ряд перекрывает нижний, поэтому рисуется последним
    for back in range(1, -1, -1):
        v = y * rows
        r = np.floor(v).astype(int) - back
        fv = v - r  # 0 у верха плитки, до 1.3 у нижнего края
        rr = r % rows
        u = x * cols + 0.5 * (rr % 2)
        c = np.floor(u).astype(int)
        fu = u - c - 0.5
        cc = c % cols
        end = 1.3 - 0.75 * fu * fu * (0.6 + np.abs(fu)) + drop[rr, cc]
        side = 0.5 - np.abs(fu)
        inside = (end - fv) * n / rows
        m = np.minimum(inside, side * n / cols * 1.4 - 1)
        body = step(0, 5, m)
        hh = body * (3 + 9 * fv + 3.5 * (1 - 4 * fu * fu))
        on = (m > 0) & (fv >= 0)
        # back=1 — ряд выше: он накрывает верх текущего ряда
        if back == 1:
            h1, id1, on1, lip1 = hh, rr * cols + cc, on, step(9, 2, m) * body
        else:
            h = np.where(on1, h1 + 4, hh)
            cid = np.where(on1, id1, rr * cols + cc)
            lip = np.where(on1, lip1, 0)
            shade = np.where(on1, 0, step(1.55, 1.25, fv + 0.25))
            gap = np.where(on1, 1, body)
    grain, big = noise(n, 53, 12, 130, 1.0, (1, 0.5)), noise(n, 54, 2, 8)
    col = WHITE * 0.86 * tint(cid, 55, 0.25, 0.06) * (1 + 0.045 * grain + 0.04 * big)[..., None]
    col = col * (1 + 0.16 * lip)[..., None]
    col = mix(col, (0.3, 0.28, 0.27), (1 - gap) * 0.7)
    save("Shingles", n, col, h + grain * 0.25, 0.72 + 0.06 * grain - 0.1 * lip, 0.7, 7, turn=True)


def planks(n=512, rows=6):
    x, y = grid(n)
    r = np.minimum((y * rows).astype(int), rows - 1)
    fy = (y * rows - r)
    rng = np.random.default_rng(61)
    cut = rng.random(rows).astype(np.float32)[r]
    dx = np.abs((x - cut + 0.5) % 1 - 0.5) * n  # торец доски, один на ряд
    d = np.minimum(np.minimum(fy, 1 - fy) * n / rows, dx)
    shift = noise(n, 62, 2, 10) * 0.35
    # волокно вдоль доски, кольца вокруг сучков
    ring = noise(n, 63, 4, 120, 0.7, (7, 1))
    knot = np.zeros((n, n), np.float32)
    phase = fy * 5 + shift
    for i in range(rows):
        kx, ky = rng.random(), rng.uniform(0.35, 0.65)
        ddx = ((x - kx + 0.5) % 1 - 0.5) * n / (n / rows) / 1.9
        rad = np.sqrt(ddx ** 2 + (fy - ky) ** 2)
        near = np.where(r == i, np.exp(-(rad / 0.2) ** 2), 0)
        phase = phase + near * 2.2
        knot = np.maximum(knot, np.where(r == i, step(0.11, 0.06, rad), 0))
    lines = np.sin(phase * 2 * np.pi) * 0.5 + 0.5
    body = step(0, 5, d - 1.5)
    h = body * 7 - lines * 0.9 + ring * 0.35 - knot * 1.2
    col = WHITE * 0.95 * tint(r, 64, 0.17, 0.05) * (0.86 + 0.16 * lines + 0.05 * ring)[..., None]
    col = col * (1 + 0.14 * body * step(13, 5, d))[..., None]
    col = mix(col, (0.42, 0.33, 0.27), np.maximum(knot * 0.75, (1 - body) * 0.85))
    save("Planks", n, col, h, 0.76 + 0.05 * ring - 0.08 * lines, 0.8, 6)


def caustics(n=512):
    """Блики на воде фонтана: белая сеть на прозрачном фоне, клиент двигает два слоя навстречу."""
    d, _ = stones(n, 6, 6, 0.42, 71, 0.03)
    e, _ = stones(n, 9, 9, 0.42, 75, 0.03)
    a = np.exp(-d / 3.2) + 0.5 * np.exp(-e / 2.4) + 0.16 * np.exp(-d / 13)
    rgba = np.dstack([np.full((n, n, 3), 255, np.uint8), (np.clip(a, 0, 1) * 255).astype(np.uint8)])
    Image.fromarray(rgba).save(os.path.join(OUT, "Caustics_color.png"))


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for fn in (paving, ashlar, rubble, plaster, shingles, planks, caustics):
        fn()
