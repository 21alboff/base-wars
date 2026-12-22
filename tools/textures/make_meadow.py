"""Луговая трава боевой карты: картинка Meadow_color.png и три кочки Meadow_Grass, Meadow_Flowers, Meadow_Tall.

Кочка — два с лишним десятка вырезанных карточек с травинками, наклонённых от середины: и сбоку, и сверху видна трава,
а не крест из плоскостей. В клетках атласа drygrass, flowers и lavender лежат сочная трава, трава с полевыми цветами
и высокая трава с метёлками. Цвет корней совпадает с землёй поля (TerrainGen, материал Grass).

    python3 tools/textures/make_meadow.py ПАПКА
    python3 tools/textures/upload_textures.py ПАПКА      # номер картинки попадёт в assets.json
    python3 tools/hdcloud/hdcloud.py upload tools/hdcloud/meadow.json --out ПАПКА   # номера кочек — в HDAssets.lua
    python3 tools/textures/green_templates.py            # шаблоны assets/green/Meadow_*.model.json с этой картинкой

Шаблоны держат картинку и сетку-замену из лобби; на загруженную кочку картинку с шаблона надевает WeaponModels.server.lua.
"""
import math, os, sys

import numpy as np
from PIL import Image

import make_foliage
from make_foliage import Cell, Mesh, V, pack, petals

DARK, LIGHT, YELLOW = (62, 92, 36), (134, 164, 70), (170, 166, 84)


def blades(c, n, lo, hi, x0=.06, w=.021, lean=.34):
    """n травинок от нижнего края: задние тёмные и длинные, передние светлые и короче."""
    for i in range(n):
        t = i / n
        x = c.rng.uniform(x0, 1 - x0)
        a = -math.pi / 2 + (x - .5) * .7 + c.rng.normal(0, lean * .5)
        l = c.rng.uniform(lo, hi) * (1 - .3 * t) * (1 - .45 * abs(x - .5))
        col = c.tone(DARK, LIGHT, .1 + .8 * t) if i % 11 else c.tone(DARK, YELLOW, .7)
        c.leaf(x, 1.0, a, l, w * c.rng.uniform(.7, 1.15), col, c.rng.uniform(-.55, .55))


def shaded(c):
    """К корням темнее: между травинками мало света."""
    a = np.asarray(c.im).astype(np.float32)
    h = np.linspace(1, 0, a.shape[0])[:, None, None]
    a[..., :3] *= .62 + .5 * np.clip(h * 1.5, 0, 1)
    return Image.fromarray(a.clip(0, 255).astype(np.uint8))


def grass():
    c = Cell(21)
    blades(c, 150, .5, .97)
    return shaded(c)


def flowers():
    c = Cell(22)
    blades(c, 120, .35, .75)
    for i in range(17):
        x, y = c.rng.uniform(.12, .88), c.rng.uniform(.14, .5)
        c.line([(x, y), (x + c.rng.normal(0, .03), 1)], .007, (92, 122, 54))
        kind = i % 4
        if kind == 0:
            petals(c, x, y, .055, (250, 246, 234), 9, (246, 196, 56))
        elif kind == 1:
            petals(c, x, y, .064, (222, 58, 42), 4, (52, 34, 38))
        elif kind == 2:
            petals(c, x, y, .048, (122, 122, 220), 6)
        else:
            petals(c, x, y, .042, (248, 208, 66), 6, (214, 150, 40))
    return shaded(c)


def tall():
    c = Cell(23)
    blades(c, 90, .45, .85, .2, .019, .3)
    for i in range(9):
        x = c.rng.uniform(.28, .72)
        a = -math.pi / 2 + (x - .5) * 1.2 + c.rng.normal(0, .08)
        l = c.rng.uniform(.7, .95)
        ex, ey = x + math.cos(a) * l, 1 + math.sin(a) * l
        c.line([(x, 1), (ex, ey)], .006, (142, 150, 78))
        for j in range(12):
            t = 1 - j * .02
            px, py = x + (ex - x) * t, 1 + (ey - 1) * t
            c.leaf(px, py, a + (.45 if j % 2 else -.45), .045, .015, c.tone((134, 126, 74), (196, 178, 116), i / 9))
    return shaded(c)


def patch(name, seed, cards, radius=1.75):
    """Кочка: карточки { клетка, ширина, высота } по спирали от середины, каждая наклонена наружу."""
    m = Mesh(seed)
    for i, (cell, w, h) in enumerate(cards):
        a = i * 2.4 + m.rng.normal(0, .25)
        r = math.sqrt((i + .1) / len(cards))
        out = V(math.cos(a), 0, math.sin(a))
        turn = a + math.pi / 2 * (i % 2) + m.rng.normal(0, .45)
        size = h * m.rng.uniform(.85, 1.12)
        m.card(out * r * radius - V(0, .05, 0), V(0, 1, 0) + out * (.1 + .55 * r), V(math.cos(turn), .25, math.sin(turn)),
               size, cell, V(0, 1, 0) + out * .35, w / size, .3)
    m.save(name)


if __name__ == "__main__":
    out = sys.argv[1] if len(sys.argv) > 1 else "."
    os.makedirs(out, exist_ok=True)
    pack({"drygrass": grass(), "flowers": flowers(), "lavender": tall()}, os.path.join(out, "Meadow_color.png"))
    make_foliage.OUT = out
    G, F, L = ("drygrass", 1.55, 1.4), ("flowers", 1.7, 1.6), ("lavender", 1.6, 2.1)
    patch("Meadow_Grass", 31, [G] * 26)
    patch("Meadow_Flowers", 32, [F, G, G] * 8)
    patch("Meadow_Tall", 33, [L, G, G] * 7)
