"""Картинки эффектов зон и способностей (ролик ilias 22.12): кленовый лист, лепесток, вихрь на земле, цветок, сияние.
Все серые: цвет даёт игра (Beam.Color, ParticleEmitter.Color), поэтому одной картинкой рисуются все классы и зоны.

Запуск: python3 tools/textures/make_fx.py ПАПКА
Загрузка: python3 tools/textures/make_fx.py ПАПКА upload (номера пишутся в assets.json и печатаются, ставит их StrikeFx.TEX)
"""
import hashlib, json, math, os, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

S = 4  # рисуем крупнее и сжимаем

# правая половина кленового листа: (поперёк, вверх), черешок внизу
MAPLE = [(0, 1), (.10, .74), (.20, .80), (.17, .45), (.34, .62), (.40, .53), (.62, .60), (.56, .45), (.80, .34), (.62, .22),
         (.68, .10), (.36, .02), (.40, -.14), (.05, -.10), (.03, -.62), (0, -.62)]
VEINS = [((0, -.1), (0, .9)), ((0, -.05), (.60, .50)), ((0, -.05), (-.60, .50)), ((0, -.08), (.58, .12)), ((0, -.08), (-.58, .12))]


def canvas(n):
    im = Image.new("LA", (n * S, n * S), (255, 0))
    return im, ImageDraw.Draw(im)


def save(im, out, name, n):
    im = im.resize((n, n), Image.LANCZOS)
    l, a = im.split()
    # под прозрачным лежит светлое, иначе по краю тёмная кайма
    l = Image.composite(l, Image.new("L", l.size, 235), a.point(lambda v: 255 if v > 20 else 0))
    Image.merge("RGBA", (l, l, l, a)).save(os.path.join(out, name + ".png"))
    print(name)


def maple(out, n=128):
    im, d = canvas(n)
    P = lambda x, y: (n * S * (.5 + x * .52), n * S * (.60 - y * .52))
    d.polygon([P(x, y) for x, y in MAPLE] + [P(0, 0)], fill=(255, 255))
    d.polygon([P(-x, y) for x, y in MAPLE] + [P(0, 0)], fill=(205, 255))
    for a, b in VEINS:
        d.line([P(*a), P(*b)], fill=(150, 255), width=n * S // 56)
    save(im, out, "FxLeaf_color", n)


def petal(d, cx, cy, ang, r0, r1, w, lo, hi, a=255):
    """Лепесток от r0 до r1: слоями от тёмного края к светлой середине."""
    ca, sa = math.cos(ang), math.sin(ang)
    for i in range(7):
        k = i / 6
        shrink = 1 - k * .75
        pts = []
        for side in (1, -1):
            row = []
            for j in range(15):
                u = j / 14
                v = math.sin(math.pi * u ** .8) ** .8 * w * shrink * side
                rr = r0 + (r1 - r0) * (u * (1 - k * .35))
                row.append((cx + ca * rr - sa * v, cy + sa * rr + ca * v))
            pts += row if side == 1 else row[::-1]
        # край светлый (горит), дальше темнее, к сердцу снова светлее
        c = hi if i == 0 else int(lo + (hi - lo) * k * .55)
        d.polygon(pts, fill=(c, a))


def petal_one(out, n=128):
    im, d = canvas(n)
    m = n * S
    petal(d, m * .5, m * .95, -math.pi / 2, 0, m * .9, m * .26, 170, 255)
    save(im, out, "FxPetal_color", n)


def flower(out, n=256):
    im, d = canvas(n)
    m = n * S
    c = m / 2
    for ring, (cnt, r0, r1, w, lo, hi) in enumerate([(9, .08, .49, .105, 70, 215), (8, .06, .37, .085, 95, 235), (7, .03, .25, .065, 130, 255)]):
        for i in range(cnt):
            petal(d, c, c, (i + ring * .5) / cnt * 2 * math.pi, m * r0, m * r1, m * w, lo, hi)
    save(im, out, "FxFlower_color", n)


def swirl(out, n=512):
    y, x = np.mgrid[0:n, 0:n].astype(np.float32)
    x, y = (x + .5) / n * 2 - 1, (y + .5) / n * 2 - 1
    r, a = np.hypot(x, y), np.arctan2(y, x)
    wave = np.zeros_like(r)
    # рукава закручены: чем ближе к краю, тем плотнее ложатся в кольцо
    for arms, twist, power, amp, ph in ((3, 5.2, 5, .9, 0), (5, 7, 7, .7, 1.1), (8, 9.5, 9, .5, 2.3)):
        wave += amp * (0.5 + 0.5 * np.cos(arms * a - twist * arms * .45 * r + ph)) ** power
    band = np.exp(-((r - .80) / .13) ** 2) + .55 * np.exp(-((r - .55) / .16) ** 2) + .18 * np.exp(-((r - .3) / .15) ** 2)
    edge = np.clip((.985 - r) / .06, 0, 1)
    al = np.clip(band * (.22 + wave) * 1.15, 0, 1) * edge
    lum = np.clip(185 + 90 * al, 0, 255)
    im = np.stack([lum, lum, lum, al * 255], -1).astype(np.uint8)
    Image.fromarray(im).save(os.path.join(out, "FxSwirl_color.png"))
    print("FxSwirl_color")


def glow(out, n=128):
    y, x = np.mgrid[0:n, 0:n].astype(np.float32)
    r = np.hypot((x + .5) / n * 2 - 1, (y + .5) / n * 2 - 1)
    al = np.clip(1 - r, 0, 1) ** 2.2
    im = np.full((n, n, 4), 255, np.uint8)
    im[..., 3] = (al * 255).astype(np.uint8)
    Image.fromarray(im).save(os.path.join(out, "FxGlow_color.png"))
    print("FxGlow_color")


def upload_all(out):
    from upload_textures import HERE, upload
    rec = os.path.join(HERE, "assets.json")
    ids = json.load(open(rec))
    for f in sorted(f for f in os.listdir(out) if f.startswith("Fx") and f.endswith(".png")):
        path, name = os.path.join(out, f), f[:-4]
        sha = hashlib.sha256(open(path, "rb").read()).hexdigest()[:16]
        if ids.get(name, {}).get("sha") != sha:
            asset, state = upload(path, name)
            ids[name] = {"id": asset, "sha": sha}
            json.dump(ids, open(rec, "w"), indent=1, sort_keys=True)
            print(name, state)
        print(name, ids[name]["id"])


if __name__ == "__main__":
    folder = sys.argv[1]
    if len(sys.argv) > 2:
        upload_all(folder)
    else:
        os.makedirs(folder, exist_ok=True)
        for f in (maple, petal_one, flower, swirl, glow):
            f(folder)
