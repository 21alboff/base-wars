"""Красит картинки эффектов под каждый класс (стиль «Могильное пламя», выбор ilias 28.12.2026).

    python3 tools/effects/paint.py СЫРЬЁ ПАПКА

СЫРЬЁ — листы из tex.py: в красном канале жар, в зелёном дым, в альфе видимость. В Roblox частица не умеет перекрашивать
жар по шкале, поэтому цвет запекается: у каждого класса свои взрыв, пламя, четыре стадии следа клинка, жар трещин и борозды.
Общие для всех (пыль, гарь, вспышка, сияние, волна) — белые или серые, цвет им даёт игра.
Загружает tools/effects/upload.py, номера лежат в src/client/BlazeTex.lua.
"""
import os
import sys

import numpy as np
from PIL import Image

RAMP = {  # чёрный → тёмный → цвет класса → светлый → почти белый; цвет дыма
    "Necro": ((0x001A10, 0x006A3C, 0x18E07A, 0x9DFFC0, 0xF2FFF4), (.07, .27, .17)),
    "Mage": ((0x0E0220, 0x500C9E, 0xA834F5, 0xE6A6FF, 0xFFF6FF), (.17, .08, .30)),  # маг мистики: фиолетовый (ilias 28.12.2026)
    "Rogue": ((0x14001F, 0x4A0A96, 0x9B34FF, 0xDCA0FF, 0xFFF4FF), (.13, .09, .17)),
}
STOPS = ((0., .1), (.08, .3), (.25, .55), (.5, .8), (.78, 1.05))


def lin(c):
    return np.where(c <= .04045, c / 12.92, ((c + .055) / 1.055) ** 2.4)


def srgb(c):
    c = np.clip(c, 0, 1)
    return np.where(c <= .0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - .055)


def smooth(a, b, x):
    k = np.clip((x - a) / (b - a), 0, 1)
    return k * k * (3 - 2 * k)


def hot(h, ramp):
    h = np.clip(h, 0, 1.25)
    c = np.zeros(h.shape + (3,))
    for (a, b), v in zip(STOPS, ramp):
        q = lin(np.array([v >> 16 & 255, v >> 8 & 255, v & 255]) / 255)
        k = smooth(a, b, h)[..., None]
        c = c * (1 - k) + q * k
    return c * (.5 + 1.35 * h)[..., None]


def cells(size, n=8, edge=.09):
    """Листы 8×8: у края кадра клуб тает, иначе в игре видна прямая линия обреза."""
    k = size // n
    x = (np.arange(size) % k + .5) / k
    e = smooth(0, edge, x) * smooth(0, edge, 1 - x)
    return e[:, None] * e[None]


def main(src, out):
    os.makedirs(out, exist_ok=True)
    raw = lambda n: np.asarray(Image.open(os.path.join(src, n + ".png")).convert("RGBA")).astype(np.float64) / 255

    def save(name, rgb, a, bright=1.0):  # bright — во сколько раз игра поднимет яркость обратно (Brightness)
        im = np.concatenate([srgb(rgb / bright), np.clip(a, 0, 1)[..., None]], -1)
        Image.fromarray((im * 255 + .5).astype(np.uint8), "RGBA").save(os.path.join(out, name + ".png"))

    slash = raw("slash")[::-1]  # от середины дуги к краю, вдоль — к острию
    for cls, (ramp, smoke) in RAMP.items():
        smoke = np.array(smoke)
        thick = 1.0 if cls == "Rogue" else .3 if cls == "Necro" else .4  # сколько тёмного дыма в клубах
        for n, gain in (("blast1", .84), ("flame", .62)):
            t = raw(n)
            veil = t[..., 1] ** 1.9 * 1.7
            c = smoke * veil[..., None] * 1.5 + hot(t[..., 0] ** 1.7 * 1.15 * gain, ramp) * 1.05
            glow = np.clip(c.max(-1) * 1.6, 0, 1)
            save("Fx%s_%s" % (cls, n.capitalize().rstrip("1")), c, t[..., 3] * (thick + (1 - thick) * glow) * cells(len(t)), 1.6)
        # след клинка: сплошной, остывает, рвётся на волокна, последние нити
        u = np.linspace(0, 1, slash.shape[1])[None]
        for i, (cool, gone) in enumerate(((.05, -.4), (.42, -.05), (.68, .25), (.88, .5))):
            tail = smooth(gone - .35, gone + .1, u)
            left = smooth(cool - .12, cool + .12, slash[..., 1] + .25 * slash[..., 0] + .02)
            a = slash[..., 3] * tail * left
            c = hot(slash[..., 0] * (1.15 - .85 * cool), ramp) * 1.35
            dark = {"Necro": .3, "Mage": .28, "Rogue": .95}[cls]
            lum = np.clip(c.max(-1) * 1.5, 0, 1)
            save("Fx%s_Slash%d" % (cls, i + 1), c.transpose(1, 0, 2)[::-1], (a * (dark + (1 - dark) * lum)).T[::-1], 1.8)
        for n in ("crack1", "groove"):
            t = raw(n)
            h = t[..., 0]
            c = hot(h * .86, ramp)
            a = np.clip(h * 1.6, 0, 1) * t[..., 3]
            if n == "groove":  # лента Roblox кладёт картинку вдоль себя снизу вверх
                c, a = c.transpose(1, 0, 2)[::-1], a.T[::-1]
            save("Fx%s_%s" % (cls, n.capitalize().rstrip("1")), c, a, 1.8)
    for n in ("crack1", "groove"):  # гарь и расколотая земля под жаром
        t = raw(n)
        c = np.array((.075, .062, .055)) * (.7 + 1.6 * t[..., 1:2])
        a = t[..., 3] * .92
        if n == "groove":
            c, a = c.transpose(1, 0, 2)[::-1], a.T[::-1]
        save("Fx_Soot%s" % n.capitalize().rstrip("1"), c, a)
    t = raw("dust")
    v = t[..., 1:2] ** 1.5 * 1.5
    save("Fx_Dust", np.repeat(v, 3, 2), t[..., 3] * cells(len(t)))
    for n in ("star", "glow", "ring"):
        t = raw(n)[..., 0]
        save("Fx_" + n.capitalize(), np.ones(t.shape + (3,)), t)


if __name__ == "__main__":
    main(*sys.argv[1:3])
