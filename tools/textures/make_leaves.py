"""Резная листва лобби: картинки с прозрачным фоном (приём Alpha Mask). Лист рисуется по одному, снизу тёмные, сверху
светлые, поэтому у зелени есть глубина без лишних деталей. Загрузка: upload_textures.py, ставит Visuals/LobbyGreen.lua.

Запуск: python3 tools/textures/make_leaves.py ПАПКА
"""
import math, os, sys
import numpy as np
from PIL import Image, ImageDraw

OUT = sys.argv[1] if len(sys.argv) > 1 else "."
S = 2  # рисуем крупнее и сжимаем

# лист: половина контура, (вдоль, поперёк)
IVY = [(0, 0), (-.1, .3), (.12, .5), (.3, .3), (.48, .42), (.6, .2), (1, 0)]
OVAL = [(0, 0), (.15, .2), (.4, .3), (.7, .2), (1, 0)]
BLADE = [(0, .05), (.5, .045), (1, 0)]


def leaf(d, x, y, size, ang, color, shape, vein=True):
    ca, sa = math.cos(ang), math.sin(ang)
    P = lambda u, v: ((x + (u * ca - v * sa) * size) * S, (y + (u * sa + v * ca) * size) * S)
    lit = tuple(min(255, int(c * 1.16 + 6)) for c in color)
    # половина листа к свету светлее другой
    up, dn = (lit, color) if ca > 0 else (color, lit)
    d.polygon([P(u, -v) for u, v in shape] + [P(0, 0)], fill=up + (255,))
    d.polygon([P(u, v) for u, v in shape] + [P(0, 0)], fill=dn + (255,))
    if vein:
        d.line([P(0, 0), P(.85, 0)], fill=tuple(int(c * .72) for c in color) + (255,), width=max(1, int(size * S / 22)))


def shade(rng, dark, light, t):
    t = min(1, max(0, t + rng.uniform(-.16, .16)))
    return tuple(int(a + (b - a) * t) for a, b in zip(dark, light))


def flower(d, rng, x, y, r, color, petals=5):
    a0 = rng.uniform(0, 6.28)
    for i in range(petals):
        leaf(d, x, y, r, a0 + i * 2 * math.pi / petals, tuple(int(c * rng.uniform(.86, 1)) for c in color), OVAL, False)
    q = r * .22
    d.ellipse([(x - q) * S, (y - q) * S, (x + q) * S, (y + q) * S], fill=(255, 226, 120, 255))


def save(im, name, w, h, back):
    im = im.resize((w, h), Image.LANCZOS)
    a = np.asarray(im).astype(np.float32)
    # под прозрачным фоном лежит цвет листвы, иначе по краям видна тёмная кайма
    al = a[..., 3:4] / 255
    rgb = np.where(al > .02, a[..., :3] / 1, np.array(back, np.float32))
    blend = np.clip(al * 3, 0, 1)
    rgb = rgb * blend + np.array(back, np.float32) * (1 - blend)
    # край листа чёткий
    al = np.clip((al - .35) / .3, 0, 1)
    Image.fromarray(np.concatenate([rgb, al * 255], -1).clip(0, 255).astype(np.uint8)).save(os.path.join(OUT, name + "_color.png"))
    print(name, "закрыто %d%%" % (al.mean() * 100))


def canvas(w, h):
    im = Image.new("RGBA", (w * S, h * S), (60, 90, 40, 0))
    return im, ImageDraw.Draw(im)


DARK, LIGHT = (38, 66, 30), (112, 146, 58)


def ivy(w=512, h=512):
    """Плющ ползёт от земли: внизу сплошной, кверху расходится плетями."""
    rng = np.random.default_rng(1)
    im, d = canvas(w, h)
    pts = []
    for i in range(17):
        x, y, a = rng.uniform(.1, .9) * w, h, -math.pi / 2
        top = h * (1 - rng.uniform(.45, .96) * (1 - .9 * abs(x / w - .5)))
        line = [(x * S, y * S)]
        while y > top:
            a += rng.uniform(-.35, .35) + (-math.pi / 2 - a) * .2
            x, y = min(w * .95, max(w * .05, x + math.cos(a) * 9)), y + math.sin(a) * 9
            line.append((x * S, y * S))
            thick = (y - top) / max(h - top, 1)
            for _ in range(3 if thick > .25 else 2):
                pts.append((x + rng.normal(0, 7 + 17 * thick), y + rng.normal(0, 8), thick))
        d.line(line, fill=(84, 62, 44, 255), width=4 * S)
    pts = [p for p in pts if 18 < p[0] < w - 18 and p[1] > 16]
    rng.shuffle(pts)
    for i, (x, y, k) in enumerate(pts):
        t = i / len(pts)
        leaf(d, x, y, rng.uniform(20, 33), math.pi / 2 + rng.normal(0, .6), shade(rng, DARK, LIGHT, t ** 1.3), IVY)
    save(im, "Ivy", w, h, (70, 104, 44))


def hang(w=512, h=512, name="Bloom", petal=(226, 62, 140)):
    """Цветущая шапка: свисает с края стены или скалы, внизу редеет. petal=None — одна зелень."""
    rng = np.random.default_rng(2 if petal else 3)
    im, d = canvas(w, h)
    pts = []
    for i in range(34):
        x = (i + .5) / 34 * w * .92 + w * .04
        end = h * (.3 + .62 * abs(math.sin(i * 1.7) * math.cos(i * .63))) * rng.uniform(.75, 1.05)
        y, line = 8, [(x * S, 0)]
        while y < end:
            x, y = x + rng.normal(0, 2.4), y + 8
            line.append((x * S, y * S))
            for _ in range(2):
                pts.append((x + rng.normal(0, 11), y + rng.normal(0, 5), y / h))
        d.line(line, fill=(78, 70, 40, 255), width=2 * S)
    pts = [p for p in pts if 16 < p[0] < w - 16 and p[1] < h - 34]
    rng.shuffle(pts)
    for i, (x, y, k) in enumerate(pts):
        t = i / len(pts)
        leaf(d, x, y, rng.uniform(17, 27), math.pi / 2 + rng.normal(0, .7), shade(rng, DARK, LIGHT, t), OVAL)
        if petal and t > .35 and rng.random() < .62:
            c = shade(rng, tuple(int(q * .66) for q in petal), tuple(min(255, int(q * 1.1 + 22)) for q in petal), t)
            flower(d, rng, x, y, rng.uniform(10, 16), c, 4)
    save(im, name, w, h, (150, 60, 90) if petal else (70, 104, 44))


def bed(w=512, h=256):
    """Клумба: трава и разные цветы, стоит на земле."""
    rng = np.random.default_rng(4)
    im, d = canvas(w, h)
    for i in range(420):
        x = rng.uniform(.05, .95) * w
        size = h * rng.uniform(.3, .66) * (1 - .55 * abs(x / w - .5) ** 1.5)
        leaf(d, x, h + 2, size, -math.pi / 2 + rng.normal(0, .3), shade(rng, DARK, LIGHT, i / 420), [(u, v * 1.5) for u, v in BLADE], False)
    for i in range(150):
        x, y = rng.uniform(.07, .93) * w, h - rng.uniform(4, h * .4)
        leaf(d, x, y, rng.uniform(22, 34), -math.pi / 2 + rng.normal(0, .9), shade(rng, DARK, LIGHT, i / 150), OVAL)
    COL = [(236, 78, 110), (250, 196, 66), (246, 240, 226), (150, 104, 226), (240, 120, 60)]
    for i in range(64):
        x = rng.uniform(.08, .92) * w
        y = h * rng.uniform(.2, .74) + h * .16 * abs(x / w - .5) * 2
        d.line([(x * S, y * S), ((x + rng.normal(0, 6)) * S, h * S)], fill=(74, 108, 48, 255), width=2 * S)
        flower(d, rng, x, y, rng.uniform(13, 21), COL[rng.integers(len(COL))], 6)
    save(im, "Bed", w, h, (84, 116, 50))


def crown(w=512, h=512, name="Crown", dark=(34, 62, 28), light=(120, 152, 60)):
    """Купа листвы: крест из двух таких картинок даёт куст или крону с резным краем."""
    rng = np.random.default_rng(5)
    im, d = canvas(w, h)
    blobs = [(.5, .55, .33), (.3, .62, .22), (.7, .62, .22), (.38, .36, .21), (.63, .36, .21), (.5, .25, .17), (.24, .45, .14), (.77, .46, .14), (.5, .76, .2)]
    pts = []
    for bx, by, br in blobs:
        for _ in range(int(2600 * br)):
            a, r = rng.uniform(0, 6.28), br * math.sqrt(rng.random())
            x, y = bx + math.cos(a) * r, by + math.sin(a) * r
            # свет сверху на каждой купе отдельно
            pts.append((x * w, y * h, .5 - (y - by) / br * .5, math.atan2(y - by, x - bx)))
    rng.shuffle(pts)
    pts.sort(key=lambda p: p[2] + rng.uniform(-.5, .5))
    for x, y, k, a in pts:
        if 26 < x < w - 26 and 26 < y < h - 26:
            leaf(d, x, y, rng.uniform(18, 28), a + rng.normal(0, .7), shade(rng, dark, light, k), OVAL)
    save(im, name, w, h, tuple((a + b) // 2 for a, b in zip(dark, light)))


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    ivy()
    hang()
    hang(name="Vines", petal=None)
    bed()
    crown()
    crown(name="Blossom", dark=(150, 62, 96), light=(246, 172, 196))
