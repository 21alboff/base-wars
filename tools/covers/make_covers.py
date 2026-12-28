"""Фоны живых обложек платных наборов в лавке гоблина (src/client/SetCover.lua): арена, свой замок на закате, пещера Полуночи.

    python3 tools/covers/make_covers.py ФАЙЛЫ_ПРОЕКТА     # картинки в assets/covers
    python3 tools/covers/upload_covers.py                 # загрузка и номера в SetCover.lua, потом tools/textures/embed_ids.py

Виды сняты с наших моделей: арена и замок из Blender, пещера из игры. У замка небо вырезано: в игре за ним плывут облака.
"""
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageEnhance, ImageFilter

OUT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "assets", "covers"))
SIZE = (768, 540)


def grade(img, mul, sat=1.0, contrast=1.0):
    img = ImageEnhance.Contrast(ImageEnhance.Color(img).enhance(sat)).enhance(contrast)
    a = np.asarray(img).astype("float32") * np.array(mul, "float32")
    return Image.fromarray(np.clip(a, 0, 255).astype("uint8"))


def shade(img, bottom, side=0.25):
    """Низ темнее: на нём стоят предметы, края слегка гаснут."""
    a = np.asarray(img).astype("float32")
    h, w = a.shape[:2]
    y, x = np.linspace(0, 1, h)[:, None], np.abs(np.linspace(-1, 1, w))[None]
    k = (1 - bottom * np.clip((y - 0.55) / 0.45, 0, 1) ** 1.3) * (1 - side * x ** 3)
    a[..., :3] *= k[..., None]
    return Image.fromarray(np.clip(a, 0, 255).astype("uint8"), img.mode)


def arena(src):
    img = Image.open(os.path.join(src, "arena/2312-hd/vorota.jpg")).convert("RGB").crop((265, 125, 1335, 877)).resize(SIZE, Image.LANCZOS)
    return shade(grade(img, (1.04, 0.95, 0.84), 1.25, 1.06), 0.42)


def base(src):
    img = Image.open(os.path.join(src, "home-castle/ostrov-zamok.jpg")).convert("RGB").crop((300, 890, 1300, 1593)).resize(SIZE, Image.LANCZOS)
    mark = img.copy()
    for at in ((2, 2), (SIZE[0] - 3, 2), (SIZE[0] // 2, 2)):
        ImageDraw.floodfill(mark, at, (255, 0, 255), thresh=70)
    m = np.asarray(mark)
    sky = (m[..., 0] == 255) & (m[..., 1] == 0) & (m[..., 2] == 255)
    alpha = Image.fromarray(((~sky) * 255).astype("uint8")).filter(ImageFilter.MinFilter(3)).filter(ImageFilter.GaussianBlur(0.8))
    out = shade(grade(img, (1.12, 0.90, 0.70), 1.15, 1.08), 0.5).convert("RGBA")  # закатный свет
    out.putalpha(alpha)
    return out


def night(src):
    img = Image.open(os.path.join(src, "blender-proba/polnoch/snimki/s-ustupa.jpg")).convert("RGB").crop((160, 18, 1120, 693)).resize(SIZE, Image.LANCZOS)
    return shade(grade(img, (1.12, 1.05, 1.30), 1.2, 1.18), 0.35, 0.35)


def clouds():
    """Гряда облаков, по ширине сходится сама с собой."""
    w, h = 768, 256
    rng = np.random.default_rng(7)
    lay = np.zeros((h, w), "float32")
    yy, xx = np.mgrid[0:h, 0:w]
    for _ in range(9):
        cx, cy, n = rng.uniform(0, w), rng.uniform(95, 190), rng.integers(6, 10)
        span = rng.uniform(60, 130)
        for i in range(n):
            t = i / (n - 1) * 2 - 1
            r = (1 - 0.65 * t * t) * rng.uniform(22, 38)
            dx = np.abs((xx - (cx + t * span) + w / 2) % w - w / 2)
            dy = yy - (cy - r * 0.45)
            d = np.sqrt((dx / 1.35) ** 2 + np.where(dy > 0, dy * 1.9, dy) ** 2) / r
            lay = np.maximum(lay, np.clip(1.25 - d, 0, 1) ** 0.8 * rng.uniform(0.6, 0.95))
    wide = np.concatenate([lay, lay, lay], 1)
    a = np.asarray(Image.fromarray((np.clip(wide, 0, 1) * 255).astype("uint8")).filter(ImageFilter.GaussianBlur(5)))[:, w:2 * w]
    out = np.full((h, w, 4), 255, "uint8")
    out[..., 3] = a
    return Image.fromarray(out)


def rays():
    n = 512
    yy, xx = np.mgrid[0:n, 0:n] - (n - 1) / 2
    r, a = np.hypot(xx, yy) / (n / 2), np.arctan2(yy, xx)
    beam = np.clip(np.cos(a * 9) * 0.6 + np.cos(a * 5 + 1) * 0.4, 0, 1) ** 1.6
    k = beam * np.clip(1 - r, 0, 1) ** 1.2 * np.clip(r * 5, 0, 1)
    out = np.full((n, n, 4), 255, "uint8")
    out[..., 3] = np.clip(k * 255, 0, 255)
    return Image.fromarray(out)


def bat():
    k = 4
    img = Image.new("L", (128 * k, 64 * k), 0)
    half = [(64, 20), (59, 14), (58, 22), (48, 20), (30, 8), (4, 14), (14, 24), (18, 38), (28, 32), (38, 42), (46, 34), (56, 44), (64, 54)]
    pts = half + [(128 - x, y) for x, y in reversed(half[:-1])]
    ImageDraw.Draw(img).polygon([(x * k, y * k) for x, y in pts], fill=255)
    a = img.resize((128, 64), Image.LANCZOS)
    out = Image.new("RGBA", (128, 64), (255, 255, 255, 0))
    out.putalpha(a)
    return out


def main():
    src = sys.argv[1]
    os.makedirs(OUT, exist_ok=True)
    for name, img in (("arena", arena(src)), ("base", base(src)), ("night", night(src)), ("clouds", clouds()), ("rays", rays()), ("bat", bat())):
        img.save(os.path.join(OUT, name + ".png"))
        print(name, img.size, img.mode)


if __name__ == "__main__":
    main()
