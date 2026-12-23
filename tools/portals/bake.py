"""Готовит рендеры tools/portals/scenes.py к игре и рисует общие картинки живого края портала.

Запуск: python3 tools/portals/bake.py ПАПКА_РЕНДЕРОВ ПАПКА_PNG
Portal_<сцена>_<слой>.png — слои для полной графики, Portal_<сцена>_lite.png — те же три слоя по 512 точек в одной
картинке (far, mid / near) для лёгкой графики. PortalRim — 16 кадров бегущего света по краю арки, PortalRing — круг
ряби, PortalMote — искра, PortalShade — тень арки по краю. Все белые: цвет портала задаёт игра.
Дальше: python3 tools/portals/upload.py ПАПКА_PNG
"""
import math, os, sys

import numpy as np
from PIL import Image, ImageFilter

SCENES = ("duel", "team", "bot", "teambot", "trials", "home", "tutorial")
W, H = 10.2, 17.2  # окно портала в стадах


def grade(a):
    """Сочнее и контрастнее, одинаково для всех слоёв сцены."""
    x = a[..., :3].astype(np.float32) / 255
    x = np.clip(x * 1.06, 0, 1)
    x = x + (x * x * (3 - 2 * x) - x) * 0.45
    g = (x @ np.array([0.3, 0.59, 0.11], np.float32))[..., None]
    a[..., :3] = (np.clip(g + (x - g) * 1.32, 0, 1) * 255 + 0.5).astype(np.uint8)
    return a


def bleed(im):
    """Цвет краёв уходит под прозрачное: иначе у предметов в игре тёмная кайма."""
    a = np.array(im)
    alpha = a[..., 3:4].astype(np.float32) / 255
    out, know = a[..., :3].astype(np.float32) * alpha, alpha.copy()
    for r in (2, 6, 20, 60):
        blur = lambda ch: np.array(Image.fromarray(np.clip(ch, 0, 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(r)), np.float32)
        k = blur(alpha[..., 0] * 255)[..., None] / 255
        c = np.stack([blur(a[..., i] * alpha[..., 0]) for i in range(3)], -1) / np.maximum(k, 1 / 255)
        use = (know < 0.02) & (k > 0.02)
        out, know = np.where(use, c, out), np.where(use, 1, know)
    rgb = np.where(alpha > 0.02, a[..., :3], np.clip(out, 0, 255)).astype(np.uint8)
    return Image.fromarray(np.dstack([rgb, a[..., 3]]))


def arch_distance(nx, ny):
    """Расстояние в стадах от точки внутрь до края арки (меньше нуля — снаружи)."""
    x = (np.arange(nx) + 0.5) / nx * W - W / 2
    y = H - (np.arange(ny) + 0.5) / ny * H
    x, y = np.meshgrid(x, y)
    r = W / 2
    top = r - np.hypot(x, y - (H - r))
    side = r - np.abs(x)
    return np.where(y > H - r, top, side), x, y


def white(alpha):
    a = (np.clip(alpha, 0, 1) * 255 + 0.5).astype(np.uint8)
    return Image.fromarray(np.dstack([np.full(a.shape + (3,), 255, np.uint8), a]))


def rim(out):
    n, sheet = 256, Image.new("RGBA", (1024, 1024), (255, 255, 255, 0))
    d, x, y = arch_distance(n, n)
    s = np.arctan2(x, y - 7.5)  # место вдоль края
    for f in range(16):
        t = f / 16 * 2 * math.pi
        # языки света: волны с целым числом оборотов, поэтому 16 кадров замыкаются
        wave = (0.5 * np.sin(9 * s - 2 * t) + 0.32 * np.sin(17 * s + 3 * t + 1.3) + 0.25 * np.sin(29 * s - 4 * t + 0.6 + 2 * np.sin(5 * s + t))
                + 0.18 * np.sin(47 * s + 5 * t + 2.2))
        reach = 0.62 + 0.42 * wave
        hot = np.exp(-np.maximum(d, 0) / 0.16)
        tongue = np.clip(1 - np.maximum(d, 0) / np.maximum(reach, 0.12), 0, 1) ** 1.6
        haze = np.exp(-np.maximum(d, 0) / 0.95) * 0.30
        thread = np.exp(-((d - 0.55 - 0.34 * np.sin(6 * s + 2 * t) - 0.12 * np.sin(13 * s - 3 * t)) / 0.07) ** 2) * (0.45 + 0.35 * np.sin(4 * s - t))
        a = np.clip(hot * 0.9 + tongue * 0.62 + haze + np.maximum(thread, 0) * 0.7, 0, 1)
        sheet.paste(white(a), (f % 4 * n, f // 4 * n))
    sheet.save(os.path.join(out, "PortalRim_color.png"))


def shared(out):
    rim(out)
    d, x, y = arch_distance(256, 432)
    white(np.exp(-np.maximum(d, 0) / 1.5) * 0.85).save(os.path.join(out, "PortalShade_color.png"))
    n = 512
    g = (np.arange(n) + 0.5) / n * 2 - 1
    r = np.hypot(*np.meshgrid(g, g))
    ring = np.exp(-((r - 0.86) / 0.035) ** 2) * 0.9 + np.exp(-((r - 0.72) / 0.05) ** 2) * 0.45 + np.exp(-((r - 0.56) / 0.06) ** 2) * 0.2
    white(ring * (r < 0.99)).save(os.path.join(out, "PortalRing_color.png"))
    g = (np.arange(64) + 0.5) / 64 * 2 - 1
    r = np.hypot(*np.meshgrid(g, g))
    white(np.exp(-(r / 0.16) ** 2) + np.clip(1 - r, 0, 1) ** 2 * 0.55).save(os.path.join(out, "PortalMote_color.png"))


def main(src, out):
    os.makedirs(out, exist_ok=True)
    for s in SCENES:
        if not os.path.exists("%s/%s_far.png" % (src, s)):
            continue
        atlas = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
        for i, layer in enumerate(("far", "mid", "near")):
            im = Image.fromarray(grade(np.array(Image.open("%s/%s_%s.png" % (src, s, layer)).convert("RGBA"))))
            im = im.convert("RGB") if layer == "far" else bleed(im)
            im.save("%s/Portal_%s_%s.png" % (out, s, layer))
            atlas.paste(im.convert("RGBA").resize((512, 512), Image.LANCZOS), (i % 2 * 512, i // 2 * 512))
        atlas.save("%s/Portal_%s_lite.png" % (out, s))
    shared(out)


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
