"""Природа Греции для лобби: деревья и кусты мешами, все на одной картинке-атласе.

Приёмы из ролика ilias: ветки делятся на меньшие (Fractal trees), листва — много мелких веточек, вырезанных
из плоских карточек (Alpha masking), в глубине кроны веточки темнее (вместо Ambient occlusion). Нормали листвы
смотрят от середины кроны, поэтому свет ложится на неё мягко, как на объём, а не на отдельные карточки.

    python3 tools/textures/make_foliage.py ПАПКА        # Foliage_color.png и ПАПКА/<имя>/model.glb
    python3 tools/hdcloud/hdcloud.py upload tools/hdcloud/greenery.json --out ПАПКА

Меши без картинки внутри: атлас с прозрачностью и точность сетки задают шаблоны в файле места (green_templates.py).
"""
import json, math, os, struct, sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = sys.argv[1] if len(sys.argv) > 1 else "."
CELL, GRID, S = 256, 4, 4  # клетка атласа, клеток в ряду, во сколько раз крупнее рисуем
NAMES = ["olive", "olive_d", "pine", "pine_d", "cypress", "cypress_d", "maquis", "maquis_d",
         "oleander", "bougain", "ivy", "ivy_d", "lavender", "drygrass", "flowers", "bark"]


# ---------------------------------------------------------------- атлас

class Cell:
    """Клетка атласа: веточка растёт из середины нижнего края вверх. Координаты 0..1."""
    def __init__(self, seed):
        self.n = CELL * S
        self.im = Image.new("RGBA", (self.n, self.n), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.im)
        self.rng = np.random.default_rng(seed)

    def poly(self, pts, color):
        self.d.polygon([(x * self.n, y * self.n) for x, y in pts], fill=tuple(int(max(0, min(255, c))) for c in color) + (255,))

    def line(self, pts, w, color):
        self.d.line([(x * self.n, y * self.n) for x, y in pts], fill=tuple(int(c) for c in color) + (255,), width=max(1, int(w * self.n)), joint="curve")

    def leaf(self, x, y, a, l, w, color, bend=0.0):
        """Лист с изгибом: две половины разного тона, светлая жилка."""
        side = []
        for i in range(9):
            t = i / 8
            b = a + bend * t
            side.append((x + math.cos(b) * l * t, y + math.sin(b) * l * t, math.sin(math.pi * t ** 0.85) * w / 2, b))
        A = [(px - math.sin(b) * h, py + math.cos(b) * h) for px, py, h, b in side]
        B = [(px + math.sin(b) * h, py - math.cos(b) * h) for px, py, h, b in side]
        mid = [(px, py) for px, py, _, _ in side]
        c = np.array(color, float)
        up, dn = (c * 1.13 + 5, c * 0.9) if math.cos(a) > 0 else (c * 0.9, c * 1.13 + 5)
        self.poly(B + mid[::-1], up)
        self.poly(A + mid[::-1], dn)
        self.line(mid[:7], 0.0022, c * 1.25 + 12 if w > .02 else c)

    def tone(self, dark, light, t, j=0.14):
        t = min(1, max(0, t + self.rng.uniform(-j, j)))
        return np.array(dark, float) * (1 - t) + np.array(light, float) * t


def twigs(c, n, spread, reach, bark):
    """Главная веточка и боковые: список отрезков { x, y, угол, доля длины }."""
    out = []
    pts = [(0.5, 1.0)]
    a = -math.pi / 2
    x, y = 0.5, 1.0
    for i in range(18):
        a += c.rng.uniform(-.09, .09) + (-math.pi / 2 - a) * .2
        x, y = x + math.cos(a) * reach / 18, y + math.sin(a) * reach / 18
        pts.append((x, y))
        out.append((x, y, a, i / 18, 0))
    c.line(pts, .012, bark)
    for i in range(n):
        k = 2 + int(i * 13 / n)
        x, y, a0, t, _ = out[k]
        s = 1 if i % 2 else -1
        a = a0 + s * spread * c.rng.uniform(.75, 1.2)
        l = reach * (0.62 - 0.4 * t) * c.rng.uniform(.8, 1.1)
        seg = [(x, y)]
        for j in range(9):
            a -= s * spread * .06
            x, y = x + math.cos(a) * l / 9, y + math.sin(a) * l / 9
            seg.append((x, y))
            out.append((x, y, a, min(1, t + (j + 1) / 14), 1))
        c.line(seg, .007, bark)
    return out


def sprig(seed, dark, light, l, w, n=7, spread=.85, per=2, bark=(96, 82, 62), reach=.9, bend=.25, flower=None):
    c = Cell(seed)
    segs = twigs(c, n, spread, reach, bark)
    leaves = []
    for x, y, a, t, k in segs:
        for q in range(per):
            s = 1 if (q + int(t * 40)) % 2 else -1
            leaves.append((x, y, a + s * c.rng.uniform(.45, 1.05), s, t))
    order = c.rng.permutation(len(leaves))
    for i, j in enumerate(order):
        x, y, a, s, t = leaves[j]
        size = l * c.rng.uniform(.72, 1.1)
        ex, ey = x + math.cos(a) * size, y + math.sin(a) * size
        if .03 < ex < .97 and ey > .03 and ey < .99:
            c.leaf(x, y, a, size, w * c.rng.uniform(.8, 1.1), c.tone(dark, light, .25 + .6 * i / len(order)), -s * bend)
    if flower:
        flower(c, segs)
    return c


def petals(c, x, y, r, color, n=5, heart=(250, 224, 140)):
    a0 = c.rng.uniform(0, 6.28)
    for i in range(n):
        a = a0 + i * 6.283 / n
        c.leaf(x, y, a, r, r * .78, np.array(color) * c.rng.uniform(.88, 1.06))
    q = r * .17
    c.poly([(x + math.cos(t) * q, y + math.sin(t) * q) for t in np.linspace(0, 6.28, 9)], heart)


def heads(color, count, r, top=.62):
    def f(c, segs):
        far = [s for s in segs if s[1] < top and s[4] == 1] or segs
        for i in range(count):
            x, y, *_ = far[c.rng.integers(len(far))]
            x, y = np.clip(x + c.rng.normal(0, .03), .08, .92), np.clip(y + c.rng.normal(0, .03), .08, .92)
            petals(c, x, y, r * c.rng.uniform(.8, 1.15), np.array(color) * c.rng.uniform(.85, 1.08))
    return f


def pine(seed, dark, light):
    """Пучки длинной хвои на веточке."""
    c = Cell(seed)
    segs = twigs(c, 6, .8, .8, (104, 78, 58))
    tips = [s for i, s in enumerate(segs) if s[4] == 1 and i % 3 == 0] + [s for s in segs[4:18:3]]
    for i, (x, y, a, t, _) in enumerate(tips):
        for j in range(46):
            b = a + c.rng.normal(0, .75)
            l = c.rng.uniform(.1, .19)
            ex, ey = x + math.cos(b) * l, y + math.sin(b) * l
            if .02 < ex < .98 and .02 < ey < .99:
                c.line([(x, y), (ex, ey)], .0062, c.tone(dark, light, .2 + .75 * j / 46))
    return c


def cypress(seed, dark, light):
    """Чешуйчатая веточка кипариса: плотные перья, все тянутся вверх."""
    c = Cell(seed)
    for i in range(26):
        x0 = .5 + c.rng.uniform(-.3, .3) * (1 if i > 4 else .3)
        x, y, a = .5 + (x0 - .5) * .55, .99, -math.pi / 2 + (x0 - .5) * 1.1
        top = .05 + abs(x0 - .5) * 1.3 + c.rng.uniform(0, .22)
        while y > top:
            a += c.rng.uniform(-.12, .12) + (-math.pi / 2 - a) * .1
            x, y = x + math.cos(a) * .017, y + math.sin(a) * .017
            for s in (-1, 1):
                l = .055 * (1 - .4 * (1 - y))
                c.leaf(x, y, a + s * c.rng.uniform(.4, .8), l, l * .36, c.tone(dark, light, .1 + .8 * i / 26))
    return c


def lavender(seed):
    c = Cell(seed)
    for i in range(70):
        x = c.rng.uniform(.3, .7)
        a = -math.pi / 2 + (x - .5) * 2.4 + c.rng.normal(0, .1)
        c.leaf(x, 1.0, a, c.rng.uniform(.25, .5), .016, c.tone((80, 96, 70), (128, 142, 100), i / 70), c.rng.uniform(-.3, .3))
    for i in range(44):
        x = c.rng.uniform(.34, .66)
        a = -math.pi / 2 + (x - .5) * 2.2 + c.rng.normal(0, .08)
        l = c.rng.uniform(.55, .92)
        ex, ey = x + math.cos(a) * l, 1 + math.sin(a) * l
        if not (.04 < ex < .96):
            continue
        c.line([(x, 1), (ex, ey)], .006, (122, 138, 100))
        for j in range(13):
            t = 1 - j * .021
            px, py = x + (ex - x) * t, 1 + (ey - 1) * t
            for s in (-1, 1):
                c.leaf(px, py, a + s * .8, .027 + .008 * math.sin(j / 12 * 3.14), .017, c.tone((84, 64, 140), (148, 124, 202), i / 44))
    return c


def drygrass(seed):
    c = Cell(seed)
    for i in range(170):
        x = c.rng.uniform(.3, .7)
        a = -math.pi / 2 + (x - .5) * 2.1 + c.rng.normal(0, .16)
        l = c.rng.uniform(.4, .93)
        col = c.tone((126, 118, 62), (222, 200, 128), i / 170) if i % 4 else c.tone((96, 112, 56), (150, 158, 84), i / 170)
        c.leaf(x, 1.0, a, l, .015, col, c.rng.uniform(-.5, .5))
        if i % 9 == 0:
            for j in range(8):
                t = l * (1 - j * .025)
                c.leaf(x + math.cos(a) * t, 1 + math.sin(a) * t, a + (.5 if j % 2 else -.5), .035, .012, (226, 204, 140))
    return c


def flowers(seed):
    """Весенний луг: маки, ромашки, злаки."""
    c = Cell(seed)
    for i in range(130):
        x = c.rng.uniform(.08, .92)
        c.leaf(x, 1.0, -math.pi / 2 + c.rng.normal(0, .3), c.rng.uniform(.2, .58), .02, c.tone((66, 88, 44), (146, 160, 80), i / 130), c.rng.uniform(-.5, .5))
    for i in range(30):
        x, y = c.rng.uniform(.1, .9), c.rng.uniform(.18, .66)
        c.line([(x, y), (x + c.rng.normal(0, .03), 1)], .006, (98, 116, 62))
        if i % 3 == 0:
            petals(c, x, y, .05, (246, 242, 228), 9, (244, 196, 60))
        elif i % 3 == 1:
            petals(c, x, y, .062, (214, 52, 38), 4, (52, 34, 38))
        else:
            petals(c, x, y, .045, (150, 116, 206), 5)
    return c


def bark():
    n = CELL * S
    rng = np.random.default_rng(90)
    f = np.fft.fftfreq(n) * n
    r = np.sqrt((f[:, None] * 6) ** 2 + f[None, :] ** 2)
    z = np.fft.ifft2(np.fft.fft2(rng.standard_normal((n, n))) * np.where((r > 3) & (r < 160), 1 / np.maximum(r, 1) ** .9, 0)).real
    z = z / z.std()
    ridge = np.clip(1 - np.abs(z) * 1.3, 0, 1)[..., None]
    col = np.array((150, 132, 110)) * (1 + .1 * z[..., None]) * (1 - .62 * ridge ** 2)
    return Image.fromarray(np.dstack([col.clip(0, 255), np.full((n, n), 255)]).astype(np.uint8))


def atlas():
    O, OD = ((70, 86, 54), (134, 152, 100)), ((44, 56, 38), (92, 106, 72))
    cells = {
        "olive": sprig(1, *O, .15, .03, per=2), "olive_d": sprig(2, *OD, .15, .032, per=2),
        "pine": pine(3, (54, 78, 40), (128, 150, 80)), "pine_d": pine(4, (30, 48, 26), (78, 100, 48)),
        "cypress": cypress(5, (40, 62, 36), (104, 130, 66)), "cypress_d": cypress(6, (20, 34, 22), (54, 76, 42)),
        "maquis": sprig(7, (60, 78, 44), (134, 148, 84), .1, .052, per=2, n=8), "maquis_d": sprig(8, (30, 46, 24), (78, 98, 48), .1, .054, per=2, n=8),
        "oleander": sprig(9, (52, 78, 42), (128, 150, 78), .19, .036, n=6, flower=heads((236, 116, 152), 17, .062)),
        "bougain": sprig(10, (56, 82, 38), (126, 148, 66), .1, .06, n=7, flower=heads((206, 36, 118), 46, .056, .9)),
        "ivy": sprig(11, (44, 70, 36), (104, 132, 66), .115, .098, n=6, bend=0), "ivy_d": sprig(12, (26, 44, 22), (68, 92, 40), .115, .1, n=6, bend=0),
        "lavender": lavender(13), "drygrass": drygrass(14), "flowers": flowers(15), "bark": None,
    }
    pack({k: bark() if k == "bark" else c.im for k, c in cells.items()}, os.path.join(OUT, "Foliage_color.png"))


def pack(images, path):
    """Складывает клетки { имя: картинка } в атлас 4 × 4; чего нет, остаётся прозрачным."""
    out = np.zeros((CELL * GRID, CELL * GRID, 4), np.uint8)
    for i, name in enumerate(NAMES):
        if name not in images:
            continue
        im = images[name]
        # уменьшаем с предумножением, чтобы край не темнел; под прозрачным лежит размытый цвет самой веточки
        a = np.asarray(im).astype(np.float32)
        al = a[..., 3:] / 255
        pre = np.dstack([a[..., :3] * al, a[..., 3:]])
        small = np.dstack([np.asarray(Image.fromarray(pre[..., k]).resize((CELL, CELL), Image.BOX)) for k in range(4)])
        al = small[..., 3:] / 255
        blur = np.dstack([np.asarray(Image.fromarray(small[..., k].clip(0, 255).astype(np.uint8)).filter(ImageFilter.BoxBlur(9)), np.float32) for k in range(4)])
        mean = small[..., :3].sum((0, 1)) / max(al.sum(), 1)
        back = np.where(blur[..., 3:] > 6, blur[..., :3] / np.maximum(blur[..., 3:] / 255, .02), mean)
        rgb = np.where(al > .5, small[..., :3] / np.maximum(al, .01), back)
        al = np.clip((al - .22) / .4, 0, 1)
        if name != "bark":  # чистая рамка: соседняя клетка не просвечивает
            al[:3], al[:, :3], al[:, -3:] = 0, 0, 0
        y, x = i // GRID * CELL, i % GRID * CELL
        out[y:y + CELL, x:x + CELL] = np.dstack([rgb, al * 255]).clip(0, 255)
    Image.fromarray(out).save(path)


# ---------------------------------------------------------------- меши

def uv(name, u, v):
    i = NAMES.index(name)
    e = 2 / CELL
    return ((i % GRID + e + u * (1 - 2 * e)) / GRID, (i // GRID + e + v * (1 - 2 * e)) / GRID)


def unit(v):
    return v / (np.linalg.norm(v) + 1e-9)


class Mesh:
    def __init__(self, seed, thin=0):
        self.thin = thin  # дальнее дерево: тонких веток нет, у толстых меньше граней
        self.v, self.n, self.t, self.i = [], [], [], []
        self.rng = np.random.default_rng(seed)

    def vert(self, p, n, t):
        self.v.append(p); self.n.append(n); self.t.append(t)
        return len(self.v) - 1

    def tube(self, pts, radii, sides=6):
        """Ветка: кольца вдоль ломаной, кора из клетки bark."""
        if self.thin:
            if radii[0] < self.thin:
                return
            pts, radii, sides = pts[::3] + pts[-1:] * (len(pts) % 3 != 1), radii[::3] + radii[-1:] * (len(pts) % 3 != 1), 4
        prev, ln = None, 0
        for k, (p, r) in enumerate(zip(pts, radii)):
            d = unit(pts[min(k + 1, len(pts) - 1)] - pts[max(k - 1, 0)])
            a = unit(np.cross(d, (0.31, 0.2, 0.93)))
            b = np.cross(d, a)
            ring = []
            for s in range(sides + 1):
                w = 2 * math.pi * s / sides
                o = a * math.cos(w) + b * math.sin(w)
                ring.append(self.vert(p + o * r, o, uv("bark", abs((s / sides * 2) % 2 - 1), abs((ln * .22) % 2 - 1))))
            if prev:
                for s in range(sides):
                    q = (prev[s], prev[s + 1], ring[s + 1], ring[s])
                    self.i += [q[0], q[1], q[2], q[0], q[2], q[3]]
            prev = ring
            ln += np.linalg.norm(pts[min(k + 1, len(pts) - 1)] - p)

    def card(self, base, up, face, size, cell, normal, width=1.0, bend=0.12):
        """Веточка: низ в base, растёт вдоль up, повёрнута лицом к face. Видна с двух сторон, чуть согнута."""
        up = unit(up)
        side = unit(np.cross(up, face) + 1e-6)
        out = np.cross(side, up)
        for back in (False, True):
            ids = []
            for h, push in ((0, 0), (1, bend)):
                for s in (-.5, .5):
                    p = base + up * size * h + side * size * width * s + out * size * push * (h - .5 if bend else 0)
                    ids.append(self.vert(p, unit(normal), uv(cell, s + .5, 1 - h)))
            a, b, c, d = ids
            self.i += [a, d, b, a, c, d] if back else [a, b, d, a, d, c]

    def save(self, name):
        v, n, t = (np.array(x, np.float32) for x in (self.v, self.n, self.t))
        v, n = v * np.array([-1, 1, -1], np.float32), n * np.array([-1, 1, -1], np.float32)  # перед игры -Z — это +Z в glTF
        lo, hi = v.min(0), v.max(0)
        v -= np.array([(lo[0] + hi[0]) / 2, lo[1], (lo[2] + hi[2]) / 2], np.float32)
        idx = np.array(self.i, np.uint16)
        blobs = [v.tobytes(), n.tobytes(), t.tobytes(), idx.tobytes()]
        views, off = [], 0
        for b, target in zip(blobs, (34962, 34962, 34962, 34963)):
            views.append({"buffer": 0, "byteOffset": off, "byteLength": len(b), "target": target})
            off += len(b) + (-len(b) % 4)
        data = b"".join(b + b"\0" * (-len(b) % 4) for b in blobs)
        doc = {"asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [{"mesh": 0, "name": name}],
               "meshes": [{"name": name, "primitives": [{"attributes": {"POSITION": 0, "NORMAL": 1, "TEXCOORD_0": 2}, "indices": 3, "material": 0}]}],
               "materials": [{"name": "Foliage", "pbrMetallicRoughness": {"metallicFactor": 0, "roughnessFactor": 0.9}}],
               "buffers": [{"byteLength": len(data)}], "bufferViews": views,
               "accessors": [{"bufferView": 0, "componentType": 5126, "count": len(v), "type": "VEC3", "min": v.min(0).tolist(), "max": v.max(0).tolist()},
                             {"bufferView": 1, "componentType": 5126, "count": len(v), "type": "VEC3"},
                             {"bufferView": 2, "componentType": 5126, "count": len(v), "type": "VEC2"},
                             {"bufferView": 3, "componentType": 5123, "count": len(idx), "type": "SCALAR"}]}
        js = json.dumps(doc).encode()
        js += b" " * (-len(js) % 4)
        d = os.path.join(OUT, name)
        os.makedirs(d, exist_ok=True)
        with open(os.path.join(d, "model.glb"), "wb") as f:
            f.write(struct.pack("<III", 0x46546C67, 2, 28 + len(js) + len(data)) + struct.pack("<II", len(js), 0x4E4F534A) + js + struct.pack("<II", len(data), 0x004E4942) + data)
        print("%-18s %5d треугольников, габарит %s" % (name, len(idx) // 3, np.round(v.max(0) - v.min(0), 1)))


def grow(m, p, d, length, r, depth, tips, split=3, spread=.75, lift=.25, wiggle=.18, sides=6):
    """Ветка делится на меньшие. В tips складываются концы веток: туда садится листва."""
    pts, radii = [p], [r]
    steps = (1, 3, 4)[min(depth, 2)]
    for k in range(steps):
        d = unit(d + m.rng.normal(0, wiggle, 3) + np.array([0, lift * .25, 0]))
        p = p + d * length / steps
        pts.append(p)
        radii.append(r * (1 - .42 * (k + 1) / steps))
    m.tube(pts, radii, max(3, sides))
    if depth == 0:
        tips.append((p, d))
        tips.append((pts[0] + d * length * .45, d))
        return
    a0 = m.rng.uniform(0, 6.28)
    side = unit(np.cross(d, (.3, .1, .9)))
    fwd = np.cross(d, side)
    for i in range(split):
        a = a0 + i * 6.283 / split + m.rng.normal(0, .25)
        nd = unit(d * math.cos(spread) + (side * math.cos(a) + fwd * math.sin(a)) * math.sin(spread) + np.array([0, lift, 0]))
        at = p if i else pts[-2]
        grow(m, at, nd, length * m.rng.uniform(.62, .8), radii[-1] * .74, depth - 1, tips, split, spread, lift, wiggle, sides - 1)


def crown(m, tips, per, size, light, dark, squash=1.0, droop=0.0, core=.62, far=False):
    """Листва на концах веток. Ближе к середине кроны — тёмные веточки, снаружи светлые."""
    pts = np.array([t[0] for t in tips])
    if far:  # дальнее дерево: меньше веточек, каждая крупнее
        per, size = 1, size * 1.4
    mid = pts.mean(0) - np.array([0, (pts[:, 1].max() - pts[:, 1].min()) * .25, 0])
    far = np.linalg.norm((pts - mid) * (1, squash, 1), axis=1).max()
    for p, d in tips:
        for _ in range(per):
            q = p + m.rng.normal(0, size * .24, 3)
            if q[1] < size * .8:  # листва не ниже подошвы ствола: по ней игра ставит дерево на землю
                continue
            o = unit((q - mid) * (1, squash, 1))
            up = unit(o * .8 + d * .5 + m.rng.normal(0, .55, 3) - np.array([0, droop, 0]))
            k = np.linalg.norm((q - mid) * (1, squash, 1)) / far + m.rng.normal(0, .08) + .12 * o[1]
            m.card(q - up * size * .25, up, o + m.rng.normal(0, .5, 3), size * m.rng.uniform(.8, 1.2), light if k > core else dark, o + np.array([0, .35, 0]))


V = lambda *a: np.array(a, float)


def olive(name, seed, far=False):
    """Олива: короткий перекрученный ствол из двух-трёх сросшихся, широкая серебристая крона."""
    m, tips = Mesh(seed, .2 if far else 0), []
    for i in range(3):
        a = i * 2.1 + m.rng.uniform(0, .6)
        base = V(math.cos(a) * .32, -.2, math.sin(a) * .32)
        grow(m, base, V(math.cos(a) * .42, 1, math.sin(a) * .42), 3.1, .5, 2, tips, 3, .72, .16, .22, 5)
    crown(m, tips, 3, 2.7, "olive", "olive_d", 1.15, .12, far=far)
    m.save(name)


def stonepine(name, seed, far=False):
    """Средиземноморская сосна: высокий голый ствол и плоская крона-зонт."""
    m, tips = Mesh(seed, .12 if far else 0), []
    pts, p, d = [V(0, -.3, 0)], V(0, -.3, 0), unit(V(.1, 1, .04))
    for k in range(6):
        d = unit(d + m.rng.normal(0, .07, 3) + V(0, .1, 0))
        p = p + d * 1.75
        pts.append(p)
    m.tube(pts, [.52, .44, .4, .37, .34, .31, .27], 7)
    for i in range(7):
        a = i * 6.283 / 7 + m.rng.normal(0, .2)
        grow(m, pts[-1 - i % 3], V(math.cos(a), .42 + .22 * (i % 3), math.sin(a)), 3.0, .2, 1, tips, 4, .62, .2, .14, 5)
    ys = np.array([t[0][1] for t in tips])
    flat = [(V(t[0][0] * 1.1, ys.max() - (ys.max() - t[0][1]) * .5, t[0][2] * 1.1), t[1]) for t in tips]
    crown(m, flat, 2, 2.9, "pine", "pine_d", 1.7, 0, .56, far)
    m.save(name)


def cypress_tree(name, seed, h=17, r=1.75, far=False):
    """Кипарис: свеча из плотных веточек, прижатых вверх."""
    m = Mesh(seed)
    m.tube([V(0, -.3, 0), V(0, 2.2, 0)], [.36, .28], 6)
    rings = 8 if far else 14
    big = 1.6 if far else 1
    for k in range(rings):
        t = k / (rings - 1)
        y = 1.0 + (h - 2.6) * t
        rad = r * math.sin(math.pi * min(1, .16 + t * .84) ** .72) ** .8 * (1 + .08 * math.sin(k * 2.3))
        n = max(4, int((6 if far else 11) * rad / r))
        for i in range(n):
            a = i * 6.283 / n + k * .7 + m.rng.normal(0, .1)
            o = V(math.cos(a), 0, math.sin(a))
            m.card(o * rad * .62 + V(0, y, 0), V(0, 1, 0) + o * m.rng.uniform(.12, .32), o, 3.1 * big * m.rng.uniform(.85, 1.15), "cypress", o + V(0, .3, 0), .8)
            if i % 2 == 0:
                m.card(o * rad * .3 + V(0, y - .3, 0), V(0, 1, 0) + o * .1, o, 2.8 * big, "cypress_d", o + V(0, .2, 0), .9)
    m.save(name)


def bush(name, seed, light, dark, n=46, rx=1.7, h=1.9, size=1.35):
    """Куст: купа из веточек по полусфере, внутри тёмные."""
    m = Mesh(seed)
    for i in range(6):
        a = i * 1.05
        m.tube([V(0, -.1, 0), V(math.cos(a) * rx * .5, h * .55, math.sin(a) * rx * .5)], [.09, .04], 3)
    g = math.pi * (3 - math.sqrt(5))
    lump = m.rng.uniform(.8, 1.18, 9)
    for i in range(n):
        y = 1 - (i + .5) / n
        a = i * g
        o = V(math.cos(a) * math.sqrt(1 - y * y), y, math.sin(a) * math.sqrt(1 - y * y))
        k = lump[int((a % 6.283) / 6.283 * 9) % 9]
        p = o * V(rx * k, h * k, rx * k)
        inner = i % 3 == 0
        m.card(p * (.34 if inner else .6), o + V(0, .45, 0) + m.rng.normal(0, .25, 3), o + m.rng.normal(0, .4, 3), size * m.rng.uniform(.85, 1.2), dark if inner else light, o + V(0, .4, 0))
    m.save(name)


def tuft(name, seed, cell, n, spread, size, width=1.0):
    """Низкие растения пучками: лаванда, сухая трава, луговые цветы."""
    m = Mesh(seed)
    for i in range(n):
        a = i * 2.4
        q = V(math.cos(a), 0, math.sin(a)) * spread * math.sqrt((i + .3) / n)
        t = m.rng.uniform(0, 3.14)
        m.card(q - V(0, .06, 0), V(m.rng.normal(0, .12), 1, m.rng.normal(0, .12)), V(math.cos(t), 0, math.sin(t)), size * m.rng.uniform(.8, 1.15), cell, q * .5 + V(0, 1, 0), width)
    m.save(name)


def climber(name, seed, light, dark, hang):
    """Плющ или бугенвиллея на стене 10 × 10: рельефный ковёр, лицом в -Z. hang — свисает сверху, иначе ползёт снизу."""
    m = Mesh(seed)
    top = [.62 + .36 * abs(math.sin(i * 1.9 + seed)) for i in range(11)]
    for layer, (cell, z, n) in enumerate(((dark, -.12, 42), (light, -.55, 72))):
        for i in range(n):
            x = m.rng.uniform(-4.6, 4.6)
            f = (x + 5) / 10 * 10
            reach = top[int(f)] * (1 - f % 1) + top[min(10, int(f) + 1)] * (f % 1)
            edge = 1 - .45 * abs(x / 5) ** 3
            y = m.rng.random() ** .85 * reach * edge * 8.8
            y = 9.7 - y if hang else y
            n0 = V(m.rng.normal(0, .3), .35, -1)
            up = V(m.rng.normal(0, .5), -1 if hang else 1, -.35 + m.rng.normal(0, .12))
            m.card(V(x, y, z - m.rng.uniform(0, .35)), up, V(m.rng.normal(0, .25), .1, -1), m.rng.uniform(1.8, 2.5), cell, n0)
    m.save(name)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    atlas()
    olive("Green_Olive", 29); olive("Green_Olive_2", 11)
    stonepine("Green_Pine", 43); stonepine("Green_Pine_2", 51)
    cypress_tree("Green_Cypress", 2)
    # упрощённые для города и обрыва замка: игрок видит их только издали
    olive("Green_OliveFar", 29, True); stonepine("Green_PineFar", 43, True); cypress_tree("Green_CypressFar", 2, far=True)
    bush("Green_MaquisFar", 4, "maquis", "maquis_d", 22, 1.8, 2, 2)
    bush("Green_Maquis", 4, "maquis", "maquis_d"); bush("Green_Maquis_2", 9, "olive", "olive_d", 40, 1.9, 1.5)
    bush("Green_Oleander", 6, "oleander", "maquis_d", 48, 1.7, 2.5, 1.5)
    tuft("Green_Lavender", 7, "lavender", 9, 1.1, 1.5)
    tuft("Green_Grass", 11, "drygrass", 8, 1.3, 1.7)
    tuft("Green_Flowers", 13, "flowers", 9, 1.5, 1.3, 1.3)
    climber("Green_Ivy", 1, "ivy", "ivy_d", False)
    climber("Green_Bougain", 2, "bougain", "ivy_d", True)
