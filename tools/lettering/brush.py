"""Имена боссов малярной кистью: каждая буква нарисована широкими мазками с щетиной, подтёками и толщиной.

    python3 tools/lettering/brush.py ПАПКА [имя]     рисует атласы букв и подложку, пишет ПАПКА/lettering.json
    python3 tools/lettering/brush.py ПАПКА [имя] --upload   ещё загружает их в Roblox (ключи как у tools/hdcloud)
                                                     и пишет src/shared/BossSigns.lua

Буквы — мазки: ломаные в клетке высотой 1 (y вниз). Кисть плоская, шириной BRUSH, держится поперёк движения.
"""
import hashlib, json, os, sys

import numpy as np
from PIL import Image, ImageFilter
from scipy.ndimage import gaussian_filter, gaussian_filter1d, map_coordinates, maximum_filter, shift

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
BRUSH = 0.235
PX = 300  # пикселей на высоту буквы
PAD = 0.30
GAP = 0.055
ROW = {1: [1.7], 2: [1.0, 1.2]}  # размер строк, как в BossSign.lua


def arc(cx, cy, rx, ry, a, b, n=22):
    t = np.radians(np.linspace(a, b, n))
    return [(cx + rx * np.cos(x), cy + ry * np.sin(x)) for x in t]


O = lambda w: [arc(w / 2, 0.5, w / 2 - 0.12, 0.38, -110, 262, 40)]
# буква: (ширина, мазки)
G = {
    "М": (0.98, [[(0.12, 1.0), (0.17, 0.02)], [(0.17, 0.06), (0.49, 0.70)], [(0.49, 0.70), (0.80, 0.04)], [(0.80, 0.0), (0.87, 1.02)]]),
    "О": (0.80, O(0.80)),
    "С": (0.74, [arc(0.42, 0.5, 0.30, 0.38, -48, -312, 34)]),
    "Т": (0.80, [[(0.0, 0.10), (0.82, 0.07)], [(0.41, 0.08), (0.40, 1.04)]]),
    "В": (0.76, [[(0.14, 0.0), (0.13, 1.0)], [(0.12, 0.09)] + arc(0.36, 0.28, 0.24, 0.185, -90, 90, 14) + [(0.16, 0.47)], [(0.14, 0.50)] + arc(0.38, 0.695, 0.27, 0.205, -90, 90, 14) + [(0.10, 0.90)]]),
    "Й": (0.86, [[(0.13, 0.02), (0.13, 1.0)], [(0.14, 0.92), (0.72, 0.10)], [(0.73, 0.02), (0.74, 1.02)], [(0.24, -0.20), (0.43, -0.10), (0.62, -0.21)]]),
    "Р": (0.74, [[(0.14, 0.0), (0.12, 1.04)], [(0.12, 0.09)] + arc(0.37, 0.32, 0.26, 0.225, -90, 90, 16) + [(0.14, 0.55)]]),
    "Л": (0.84, [[(0.02, 0.93), (0.15, 0.86), (0.24, 0.60), (0.30, 0.10)], [(0.24, 0.09), (0.74, 0.08)], [(0.71, 0.04), (0.73, 1.03)]]),
    "Ь": (0.72, [[(0.14, 0.0), (0.13, 0.98)], [(0.14, 0.48)] + arc(0.36, 0.68, 0.25, 0.205, -90, 90, 16) + [(0.10, 0.89)]]),
    "B": None, "T": None, "O": None,
    "R": (0.80, [[(0.14, 0.0), (0.12, 1.02)], [(0.12, 0.09)] + arc(0.38, 0.30, 0.25, 0.205, -90, 90, 16) + [(0.18, 0.51)], [(0.32, 0.52), (0.72, 1.02)]]),
    "I": (0.34, [[(0.17, 0.0), (0.16, 1.02)]]),
    "D": (0.82, [[(0.14, 0.02), (0.13, 0.98)], [(0.08, 0.10)] + arc(0.33, 0.5, 0.35, 0.39, -90, 90, 22) + [(0.08, 0.90)]]),
    "G": (0.84, [arc(0.43, 0.5, 0.31, 0.38, -48, -340, 36), [(0.44, 0.56), (0.82, 0.55)]]),
    "E": (0.68, [[(0.14, 0.0), (0.13, 1.0)], [(0.10, 0.09), (0.68, 0.07)], [(0.14, 0.49), (0.58, 0.47)], [(0.10, 0.91), (0.70, 0.90)]]),
    "L": (0.66, [[(0.14, 0.0), (0.13, 1.0)], [(0.06, 0.90), (0.68, 0.89)]]),
}
G.update({
    "П": (0.80, [[(0.14, 0.02), (0.12, 1.02)], [(0.06, 0.09), (0.76, 0.08)], [(0.67, 0.04), (0.68, 1.03)]]),
    "А": (0.86, [[(0.42, 0.0), (0.09, 1.02)], [(0.42, 0.02), (0.77, 1.02)], [(0.20, 0.68), (0.68, 0.67)]]),
    "Б": (0.74, [[(0.14, 0.0), (0.13, 0.98)], [(0.08, 0.09), (0.66, 0.07)], [(0.14, 0.48)] + arc(0.37, 0.68, 0.26, 0.21, -90, 90, 16) + [(0.10, 0.90)]]),
    "Н": (0.82, [[(0.14, 0.0), (0.13, 1.02)], [(0.69, 0.0), (0.70, 1.02)], [(0.12, 0.51), (0.72, 0.49)]]),
    "К": (0.80, [[(0.14, 0.0), (0.13, 1.02)], [(0.70, 0.02), (0.22, 0.52)], [(0.30, 0.42), (0.74, 1.02)]]),
    "И": (0.86, [[(0.13, 0.02), (0.13, 1.0)], [(0.14, 0.92), (0.72, 0.10)], [(0.73, 0.02), (0.74, 1.02)]]),
    "Я": (0.80, [[(0.66, 0.0), (0.67, 1.02)], [(0.68, 0.09)] + arc(0.42, 0.30, 0.25, 0.205, -90, -270, 16) + [(0.64, 0.51)], [(0.46, 0.52), (0.09, 1.02)]]),
    "Г": (0.66, [[(0.14, 0.0), (0.13, 1.02)], [(0.08, 0.09), (0.70, 0.07)]]),
    "Ч": (0.76, [[(0.13, 0.0), (0.13, 0.30), (0.22, 0.52), (0.62, 0.53)], [(0.63, 0.0), (0.64, 1.02)]]),
    "Ы": (1.02, [[(0.14, 0.0), (0.13, 0.98)], [(0.14, 0.48)] + arc(0.33, 0.68, 0.22, 0.205, -90, 90, 16) + [(0.10, 0.89)], [(0.88, 0.0), (0.88, 1.02)]]),
    "Ж": (1.12, [[(0.56, 0.0), (0.55, 1.02)], [(0.08, 0.02), (0.50, 0.50)], [(0.48, 0.48), (0.06, 1.02)], [(1.03, 0.02), (0.62, 0.50)], [(0.62, 0.48), (1.06, 1.02)]]),
    "Д": (0.94, [[(0.16, 0.86), (0.30, 0.55), (0.34, 0.08)], [(0.28, 0.09), (0.76, 0.08)], [(0.74, 0.04), (0.75, 0.90)], [(0.02, 0.88), (0.92, 0.87)], [(0.09, 0.84), (0.09, 1.14)], [(0.85, 0.84), (0.86, 1.14)]]),
    "Y": (0.80, [[(0.08, 0.0), (0.40, 0.52)], [(0.74, 0.0), (0.40, 0.54)], [(0.40, 0.48), (0.39, 1.02)]]),
    "Щ": (1.10, [[(0.13, 0.0), (0.13, 0.92)], [(0.50, 0.0), (0.50, 0.90)], [(0.87, 0.0), (0.87, 0.92)], [(0.06, 0.90), (1.00, 0.89)], [(0.98, 0.86), (0.99, 1.14)]]),
    "W": (1.12, [[(0.08, 0.0), (0.28, 0.98)], [(0.30, 0.98), (0.55, 0.10)], [(0.55, 0.10), (0.80, 0.98)], [(0.82, 0.98), (1.04, 0.0)]]),
    "F": (0.66, [[(0.14, 0.0), (0.13, 1.02)], [(0.10, 0.09), (0.68, 0.07)], [(0.14, 0.50), (0.58, 0.48)]]),
    "V": (0.82, [[(0.08, 0.0), (0.40, 0.98)], [(0.41, 0.98), (0.76, 0.0)]]),
    "S": (0.70, [arc(0.37, 0.29, 0.23, 0.20, -35, -270, 20) + arc(0.34, 0.70, 0.24, 0.205, -90, 145, 20)]),
    "N": (0.86, [[(0.13, 1.0), (0.14, 0.02)], [(0.15, 0.06), (0.71, 0.96)], [(0.73, 0.0), (0.73, 1.0)]]),
    "U": (0.80, [[(0.13, 0.0), (0.13, 0.55)] + arc(0.40, 0.60, 0.27, 0.31, 180, 0, 18) + [(0.67, 0.55), (0.68, 0.0)]]),
    "Х": (0.82, [[(0.08, 0.0), (0.76, 1.02)], [(0.75, 0.0), (0.06, 1.02)]]),
    "Ш": (1.06, [[(0.13, 0.0), (0.13, 0.94)], [(0.51, 0.0), (0.51, 0.90)], [(0.89, 0.0), (0.90, 1.0)], [(0.06, 0.91), (0.96, 0.89)]]),
    "Ё": (0.68, [[(0.14, 0.0), (0.13, 1.0)], [(0.10, 0.09), (0.68, 0.07)], [(0.14, 0.49), (0.58, 0.47)], [(0.10, 0.91), (0.70, 0.90)], [(0.20, -0.23), (0.27, -0.21)], [(0.50, -0.24), (0.57, -0.22)]]),
    " ": (0.30, []),
})
for lat, cyr in zip("BTOEAPKMCHR", "ВТОEАРКМСНR"):
    G[lat] = G[cyr]
G["Е"] = G["E"]

SIGNS = {  # level None — на Арене сейчас нет, запись хранится для возврата (кабан, потом пара волков стояли третьими)
    # face — краска сверху и снизу (face2 — у второй строки), edge — торец, rim — обводка, back — подложка.
    # Характер: width — ширина кисти, slant — наклон букв, drip — подтёки, dry — сухость кисти, trick — приём, mark — рисунок на подложке
    "paladin": {"level": 9, "ru": ["ПАЛАДИН", "ТЬМЫ"], "en": ["DARK", "PALADIN"], "face": [(255, 252, 240), (206, 186, 150)], "face2": [(226, 150, 255), (108, 30, 176)], "edge": (40, 16, 66), "rim": (12, 4, 24),
                "back": (52, 24, 84), "mark": "sun", "ink": (236, 196, 110), "slant": 0.04, "dry": 0.8, "drip": 0.45, "width": 1.0, "seed": 9},
    "wolf": {"level": 1, "ru": ["СЕРЫЙ", "ВОЛК"], "en": ["GREY", "WOLF"], "face": [(250, 252, 255), (122, 146, 176)], "edge": (26, 40, 70), "rim": (8, 14, 28),
             "back": (196, 78, 32), "mark": "sun", "ink": (255, 176, 66), "trick": "claws", "slant": 0.14, "dry": 1.0, "drip": 0.15, "width": 0.92, "seed": 1},
    "circus": {"level": 3, "ru": ["ГОРЕЛЫЙ", "ШАТЁР"], "en": ["BURNT", "BIG TOP"], "face": [(255, 244, 178), (255, 150, 34)], "face2": [(255, 214, 92), (232, 62, 14)], "edge": (92, 14, 10), "rim": (28, 4, 4),
               "back": (112, 16, 20), "mark": "rays", "ink": (255, 188, 60), "slant": 0.06, "dry": 0.6, "drip": 0.3, "width": 1.04, "seed": 14},
    "pair": {"level": None, "ru": ["ПАРА", "ВОЛКОВ"], "en": ["TWO", "WOLVES"], "face": [(255, 76, 62), (176, 8, 38)], "face2": [(255, 246, 224), (236, 176, 128)], "edge": (44, 6, 20), "rim": (18, 2, 10),
             "back": (34, 28, 38), "mark": "rose", "ink": (206, 24, 52), "slant": 0.20, "dry": 0.6, "drip": 0.35, "width": 0.80, "seed": 2},
    "boar": {"level": None, "ru": ["КАБАН"], "en": ["BOAR"], "face": [(255, 150, 40), (150, 44, 14)], "edge": (52, 22, 10), "rim": (24, 8, 4),
             "back": (246, 190, 30), "mark": "tusks", "ink": (255, 250, 228), "trick": "mud", "slant": -0.05, "dry": 0.9, "drip": 0.7, "width": 1.24, "seed": 3},
    "grave": {"level": 2, "ru": ["МОГИЛЬЩИК"], "en": ["GRAVEDIGGER"], "face": [(226, 244, 255), (92, 138, 182)], "edge": (20, 30, 48), "rim": (6, 8, 16),
              "back": (62, 50, 44), "mark": "moon", "ink": (150, 190, 214), "trick": "mud", "slant": 0.03, "dry": 0.85, "drip": 0.5, "width": 0.98, "seed": 13},
    "pack": {"level": None, "ru": ["ВОЖАК", "И СТАЯ"], "en": ["PACK", "LEADER"], "face": [(255, 92, 70), (128, 6, 22)], "face2": [(214, 232, 246), (104, 134, 168)], "edge": (14, 12, 26), "rim": (4, 4, 12),
             "back": (26, 42, 78), "mark": "moon", "ink": (236, 240, 226), "trick": "claws", "slant": 0.05, "dry": 0.95, "drip": 0.6, "width": 1.02, "seed": 4},
    "yeti": {"level": 4, "ru": ["ЙЕТИ", "РЫБАК"], "en": ["FISHING", "YETI"], "face": [(250, 254, 255), (112, 188, 226)], "face2": [(255, 226, 168), (214, 122, 56)], "edge": (22, 44, 78), "rim": (6, 16, 34),
             "back": (38, 104, 140), "mark": "rays", "ink": (188, 238, 252), "trick": "cracks", "moss": (244, 250, 255), "slant": 0.02, "dry": 0.45, "drip": 0.3, "width": 1.2, "deep": 1.4, "seed": 14},
    "golem": {"level": 5, "ru": ["КАМЕННЫЙ", "ГОЛЕМ"], "en": ["STONE", "GOLEM"], "face": [(206, 206, 196), (112, 108, 116)], "edge": (58, 54, 66), "rim": (20, 18, 26),
              "back": (62, 98, 44), "mark": "rune", "ink": (92, 240, 250), "trick": "cracks", "slant": 0, "dry": 0.2, "drip": 0, "width": 1.26, "deep": 1.7, "seed": 5},
    "troll": {"level": 6, "ru": ["СТИВ"], "en": ["STEVE"],  # огр-щёголь, имя дал ilias
              "face": [(255, 226, 92), (255, 108, 34)], "edge": (62, 18, 74), "rim": (22, 8, 34), "back": (20, 92, 104), "seed": 6},
    "robot": {"level": 7, "ru": ["ПАРОВОЙ", "ГРОМИЛА"], "en": ["STEAM", "BRUISER"], "face": [(255, 190, 120), (176, 78, 34)], "face2": [(255, 232, 120), (255, 120, 24)], "edge": (52, 26, 20), "rim": (18, 8, 8),
              "back": (30, 84, 82), "mark": "rays", "ink": (255, 176, 84), "slant": -0.03, "dry": 0.3, "drip": 0.15, "width": 1.22, "deep": 1.4, "seed": 12},
    "maze": {"level": 8, "ru": ["МИНОТАВР"], "en": ["MINOTAUR"], "face": [(255, 214, 138), (186, 96, 34)], "edge": (62, 26, 16), "rim": (22, 8, 6),
             "back": (128, 18, 26), "slant": 0.04, "dry": 0.55, "drip": 0.2, "width": 1.06, "seed": 11},
    "city": {"level": 10, "ru": ["ХОДЯЧИЙ", "ГОРОД"], "en": ["WALKING", "CITY"], "face": [(255, 244, 196), (240, 160, 62)], "face2": [(214, 248, 255), (64, 158, 226)], "edge": (30, 34, 62), "rim": (8, 10, 26),
             "back": (38, 52, 104), "mark": "rays", "ink": (110, 205, 255), "slant": 0, "dry": 0.35, "drip": 0.1, "width": 1.12, "deep": 1.3, "seed": 13},
    "boars": {"level": 11, "ru": ["ДВА", "СЕКАЧА"], "en": ["TWO", "TUSKERS"], "face": [(255, 240, 120), (250, 160, 24)], "face2": [(255, 112, 88), (206, 20, 34)], "edge": (24, 22, 72), "rim": (10, 8, 34),
              "back": (32, 96, 190), "mark": "tusks", "ink": (255, 250, 232), "trick": "mud", "slant": -0.06, "dry": 0.8, "drip": 0.4, "width": 1.12, "seed": 7},
    "council": {"level": 12, "ru": ["СОВЕТ", "ВОЖАКОВ"], "en": ["WOLF", "COUNCIL"], "face": [(255, 232, 158), (196, 126, 30)], "edge": (54, 26, 8), "rim": (14, 6, 4),
                "back": (92, 10, 26), "mark": "claws", "ink": (24, 6, 12), "slant": 0.12, "dry": 0.35, "drip": 0.2, "width": 0.74, "seed": 8},
    "funk": {"level": 13, "ru": ["ГОЛЕМ", "И ЕГО СТАЯ"], "en": ["GOLEM", "AND PACK"], "face": [(255, 214, 72), (255, 214, 72)], "stripes": [(255, 214, 72), (255, 128, 28), (232, 40, 92), (120, 30, 140)],
             "edge": (40, 14, 66), "rim": (20, 6, 40), "back": (18, 150, 146), "mark": "rays", "ink": (255, 226, 160), "slant": 0.08, "dry": 0.1, "drip": 0.1, "width": 1.16, "seed": 9},
    "king": {"level": 14, "ru": ["КОРОЛЬ", "ТРОЛЛЕЙ"], "en": ["TROLL", "KING"], "face": [(255, 246, 170), (238, 150, 16)], "edge": (110, 14, 40), "rim": (36, 4, 26),
             "back": (78, 30, 140), "mark": "crown", "ink": (255, 206, 62), "slant": 0, "dry": 0.25, "drip": 0.85, "width": 1.05, "seed": 10},
}


def dense(pts, step=0.004):
    p = np.array(pts, float)
    if len(p) > 2 and len(p) < 8:  # сглаживаем редкие ломаные
        t = np.r_[0, np.cumsum(np.hypot(*np.diff(p, axis=0).T))]
        u = np.linspace(0, t[-1], 60)
        p = np.c_[np.interp(u, t, p[:, 0]), np.interp(u, t, p[:, 1])]
        p[1:-1] = gaussian_filter1d(p, 6, axis=0, mode="nearest")[1:-1]
    seg = np.hypot(*np.diff(p, axis=0).T)
    t = np.r_[0, np.cumsum(seg)]
    u = np.arange(0, t[-1], step)
    return np.c_[np.interp(u, t, p[:, 0]), np.interp(u, t, p[:, 1])], t[-1]


def noise(rng, shape, sigma):
    a = gaussian_filter(rng.normal(size=shape), sigma, mode="wrap")
    return (a - a.mean()) / a.std()


def stroke(H, A, pts, rng, px, off, dry=0.5, width=BRUSH, U=None):
    """Мазок: поднимает высоту H и покрытие A. Края рваные, к концу кисть сохнет и расходится полосами."""
    step = 0.6 / px  # гуще пикселей, иначе по краске идёт рябь
    path, length = dense(pts, step)
    f = 0.004 / step
    wob = gaussian_filter1d(rng.normal(size=(len(path), 2)), 40 * f, axis=0, mode="nearest") * 0.05 * f ** 0.5
    path = path + wob
    d = np.gradient(gaussian_filter1d(path, 6 * f, axis=0, mode="nearest"), axis=0)
    d /= np.maximum(np.hypot(*d.T), 1e-6)[:, None]
    nrm = np.c_[-d[:, 1], d[:, 0]]
    n = len(path)
    cols = int(width * px * 2.6)
    u = np.linspace(-1, 1, cols)
    s = np.linspace(0, 1, n)
    long = max(3, int(0.20 / step))
    bristle = noise(rng, (n, cols), (long, 1.0)) * 0.6 + noise(rng, (1, cols), (0, 1.6)) * 0.5
    clump = noise(rng, (n, cols), (long * 1.5, cols / 16))
    press = np.clip(s * length / 0.05, 0, 1) ** 0.5 - dry * 1.9 * np.clip((s - 0.62) / 0.38, 0, 1) ** 1.7  # сколько краски осталось
    load = press[:, None] * 2.4 + bristle * 0.75 + clump * 0.45 + 0.75
    ragged = 0.93 + 0.05 * noise(rng, (n, 2), (14 * f, 0)) + 0.03 * noise(rng, (n, 2), (3 * f, 0))
    edge = np.where(u[None] < 0, ragged[:, :1], ragged[:, 1:])
    inside = np.clip((edge - np.abs(u)[None]) * cols / 2 / 1.5, 0, 1)
    # щетина на концах мазка неровная
    tip = 0.022 * noise(rng, (2, cols), (0, 2.5))
    along = s[:, None] * length
    inside *= np.clip((along - 0.012 - tip[0]) / 0.008, 0, 1) * np.clip((length - 0.015 - along - tip[1]) / 0.008, 0, 1)
    cover = inside * np.clip(load * 2.2, 0, 1)
    ridge = 0.35 + 0.75 * np.exp(-((np.abs(u) - 0.86) / 0.09) ** 2)[None]  # краска выдавлена к краям
    h = cover * (ridge + 0.17 * bristle + 0.10 * clump)
    half = width / 2
    P = path[:, None] + nrm[:, None] * (u[None, :, None] * half)
    ix = np.rint((P[..., 0] + off[0]) * px).astype(int).ravel()
    iy = np.rint((P[..., 1] + off[1]) * px).astype(int).ravel()
    ok = (ix >= 0) & (iy >= 0) & (ix < H.shape[1]) & (iy < H.shape[0])
    order = np.argsort(np.repeat(np.arange(n), cols)[ok], kind="stable")
    ix, iy, c, hh = ix[ok][order], iy[ok][order], cover.ravel()[ok][order], h.ravel()[ok][order]
    a, b = np.zeros_like(A), np.zeros_like(H)
    a[iy, ix], b[iy, ix] = c, hh
    # дырки между отсчётами на внешней стороне дуги
    hole = (a == 0) & (maximum_filter(a, 3) > 0)
    a[hole], b[hole] = gaussian_filter(a, 0.8)[hole] * 1.3, gaussian_filter(b, 0.8)[hole] * 1.3
    a = np.clip(a, 0, 1)
    if U is not None:  # где поперёк кисти лежит точка: для полос
        across = np.zeros_like(A)
        across[iy, ix] = np.broadcast_to(u[None], (n, cols)).ravel()[ok][order]
        across[hole] = gaussian_filter(across, 1.0)[hole]
        U[:] = np.where(a > 0.35, across, U)
    H[:] = H * (1 - a) + (b + H * 0.35) * a  # новый слой ложится поверх старого
    A[:] = np.maximum(A, a)
    return path, nrm


def drip(H, A, x, y, length, r, px):
    yy, xx = np.mgrid[0:H.shape[0], 0:H.shape[1]] / px
    t = np.clip((yy - y) / length, 0, 1)
    rad = r * (0.62 + 0.5 * t ** 3)
    dist = np.hypot(xx - x - 0.004 * np.sin(yy * 30), yy - (y + t * length))
    c = np.clip((rad - dist) * px / 1.2, 0, 1)
    h = np.sqrt(np.clip(1 - (dist / rad) ** 2, 0, 1)) * 0.9
    H[:] = np.maximum(H, h * c)
    A[:] = np.maximum(A, c)


def lit(H, face, px, y0, y1, base=None):
    """Краска с бликом: цвет сверху вниз, свет слева сверху."""
    h = gaussian_filter(H, 0.7)
    gy, gx = np.gradient(h)
    k = 5.5
    nz = 1 / np.sqrt(1 + (gx * k) ** 2 + (gy * k) ** 2)
    n = np.stack([-gx * k * nz, -gy * k * nz, nz], -1)
    L = np.array([-0.5, -0.62, 0.60]); L /= np.linalg.norm(L)
    dif = np.clip(n @ L, 0, 1)
    half = L + [0, 0, 1]; half /= np.linalg.norm(half)
    spec = np.clip(n @ half, 0, 1) ** 38
    yy = np.linspace(0, 1, H.shape[0])[:, None]
    t = np.clip((yy - y0) / (y1 - y0), 0, 1)[..., None]
    if base is None:
        base = np.array(face[0]) * (1 - t) + np.array(face[1]) * t
    return np.clip(base * (0.50 + 0.72 * dif)[..., None] + 255 * 0.42 * spec[..., None], 0, 255)


def scratch(shape, px, off, at, rng_seed, count=3):
    """Следы когтей через всю строку: 1 там, где краска содрана. at — где буква в строке."""
    yy, xx = np.mgrid[0:shape[0], 0:shape[1]] / px
    x, y = xx - off[0] + at, yy - off[1]
    rng = np.random.default_rng(rng_seed)
    out = np.zeros(shape)
    for i in range(count):
        c = 1.55 + i * 0.34 + rng.uniform(-0.04, 0.04)
        d = (x + y * 0.62 - c) / 1.18 + 0.012 * np.sin(y * 17 + i) + 0.008 * np.sin(y * 43 + i * 2)
        wide = 0.040 * np.clip(1.25 - np.abs(y - 0.5) * 1.35, 0, 1)
        out = np.maximum(out, np.clip((wide - np.abs(d)) * px / 1.6, 0, 1))
    return out


def cracks(shape, px, rng):
    """Трещины камня: границы ячеек вокруг случайных точек."""
    from scipy.spatial import cKDTree
    h, w = shape
    pts = np.c_[rng.uniform(0, w, 60), rng.uniform(0, h, 60)]
    yy, xx = np.mgrid[0:h, 0:w]
    wob = noise(rng, shape, 9) * 7
    d, _ = cKDTree(pts).query(np.c_[(xx + wob).ravel(), (yy + wob.T[:h, :w].ravel().reshape(-1)[0]).ravel()], k=2)
    edge = (d[:, 1] - d[:, 0]).reshape(shape)
    keep = gaussian_filter(rng.normal(size=shape), 28)
    keep = np.clip((keep / keep.std() + 0.5) * 2, 0, 1)
    return np.clip(1 - edge / (px * 0.018), 0, 1) * keep


def letter(ch, look, rng, px=PX, row=0, at=0.0):
    w, strokes = G[ch]
    slant = look.get("slant", 0)
    wide = BRUSH * look.get("width", 1)
    deepness = look.get("deep", 1)
    W, Hh = int((w + PAD * 2 + abs(slant) * 1.2) * px), int((1 + PAD * 2 + 0.12) * px)
    off = (PAD + max(0, -slant) * 1.1, PAD + 0.06)
    H, A, U = np.zeros((Hh, W)), np.zeros((Hh, W)), np.zeros((Hh, W))
    ends = []
    for i, st in enumerate(strokes):
        st = [(x + (1 - y) * slant, y) for x, y in st]
        small = 0.8 if ch == "Й" and i == 3 or ch == "Д" and i > 3 else 0.88 if ch == "Ж" else rng.uniform(0.94, 1.08)
        path, _ = stroke(H, A, st, rng, px, off, dry=rng.uniform(0.25, 0.75) * look.get("dry", 1), width=wide * small, U=U)
        ends.append(path[-1] if path[-1][1] > path[0][1] else path[0])
    for e in ends:
        if e[1] > 0.6 and rng.random() < look.get("drip", 0.55):
            drip(H, A, e[0] + off[0] + rng.uniform(-0.05, 0.05), e[1] + off[1] - 0.10, rng.uniform(0.13, 0.27), rng.uniform(0.013, 0.021), px)
    face = look.get("face2", look["face"]) if row else look["face"]
    base, trick = None, look.get("trick")
    if look.get("stripes"):  # фанк: четыре цвета вдоль всего мазка
        cs = np.array(look["stripes"], float)
        k = np.clip((U + 1) / 2 * len(cs), 0, len(cs) - 0.001)
        soft = np.clip((k % 1 - 0.86) / 0.14, 0, 1)[..., None]
        base = cs[k.astype(int)] * (1 - soft) + cs[np.minimum(k.astype(int) + 1, len(cs) - 1)] * soft
    crack = None
    if trick == "cracks":
        H = gaussian_filter(H, 2.2) + noise(rng, H.shape, 2.0) * 0.035 + noise(rng, H.shape, 7) * 0.05
        crack = cracks(H.shape, px, rng)
        H -= crack * 0.25
    if trick == "claws":
        A = A * (1 - scratch(A.shape, px, (off[0] + (1 - 0.5) * slant, off[1]), at, look["seed"] * 10 + row))
    rgb = lit(H, face, px, off[1] / (Hh / px), (off[1] + 1) / (Hh / px), base)
    if crack is not None:  # в трещинах светится то же, что у голема в груди, сверху мох, у йети снег
        glow = np.clip(gaussian_filter(crack, 3.0) * 1.7, 0, 0.75)[..., None]
        rgb = rgb * (1 - glow) + np.array(look["ink"]) * glow
        rgb = rgb * (1 - crack[..., None]) + np.array([232, 255, 255]) * crack[..., None]
        yy = np.mgrid[0:Hh, 0:W][0] / px - off[1]
        grain = 0.07 if "moss" in look else 0.25
        moss = np.clip(noise(rng, H.shape, 5) * 1.4 + 1.6 - yy * 7.5, 0, 1)[..., None]
        rgb = rgb * (1 - moss) + np.array(look.get("moss", (98, 168, 44))) * (1 - grain + grain * noise(rng, H.shape, 1.6)[..., None].clip(-1, 1)) * moss
    if trick == "mud":  # брызги грязи снизу
        yy, xx = np.mgrid[0:Hh, 0:W] / px
        mud = np.zeros((Hh, W))
        for _ in range(26):
            cx, cy, r = rng.uniform(0, W / px), off[1] + 1.05 - rng.exponential(0.22), rng.uniform(0.008, 0.045)
            mud = np.maximum(mud, np.clip((r - np.hypot(xx - cx, (yy - cy) * rng.uniform(0.7, 1.2)) + 0.006 * np.sin(np.arctan2(yy - cy, xx - cx) * 5)) * px / 2, 0, 1))
        rgb = rgb * (1 - 0.86 * mud[..., None]) + np.array([70, 38, 20]) * 0.86 * mud[..., None]
    out, alpha = np.zeros((Hh, W, 3)), np.zeros((Hh, W))

    def over(c, a):
        nonlocal out, alpha
        na = a + alpha * (1 - a)
        out = (np.asarray(c) * a[..., None] + out * (alpha * (1 - a))[..., None]) / np.maximum(na, 1e-6)[..., None]
        alpha = na
    solid = np.clip(gaussian_filter(A, 1.2) * 1.8, 0, 1)
    rim = np.clip(gaussian_filter(maximum_filter(solid, int(px * 0.045)), 1.2) * 1.15, 0, 1)
    deep = int(px * 0.095 * deepness)  # толщина букв: торец уходит вправо вниз
    for i in range(deep + 1, 0, -1):
        over(look["rim"], shift(rim, (i * 0.95, i * 0.62), order=1))
    over(look["rim"], rim)
    for i in range(deep, 0, -1):
        k = 1.35 - 0.75 * i / deep
        over(np.clip(np.array(look["edge"]) * k, 0, 255), shift(solid, (i * 0.95, i * 0.62), order=1))
    over(rgb, A)
    rgba = np.dstack([out, alpha * 255]).clip(0, 255).astype(np.uint8)
    im = Image.fromarray(rgba, "RGBA")
    box = im.getchannel("A").point(lambda v: 255 if v > 6 else 0).getbbox()
    # место базовой точки буквы (левый верх клетки) внутри вырезанного куска
    return im.crop(box), (off[0] * px - box[0], off[1] * px - box[1]), w


def ring(cx, cy, r, a=0, b=360):
    return arc(cx, cy, r, r, a, b, 40)


# рисунки тонкой кистью на подложке (клетка 2 × 1): мазки и ширина
MARKS = {
    "sun": [([ring(1.62, 0.36, 0.13)], 0.24)],
    "moon": [([ring(1.60, 0.34, 0.12)], 0.22)],
    "claws": [([[(0.30 + i * 0.13, 0.10), (0.14 + i * 0.13, 0.90)] for i in range(3)] + [[(1.88 - i * 0.13, 0.10), (1.72 - i * 0.13, 0.90)] for i in range(3)], 0.05)],
    "tusks": [([[(0.30, 0.86), (0.12, 0.62), (0.10, 0.30), (0.20, 0.08)], [(1.70, 0.86), (1.88, 0.62), (1.90, 0.30), (1.80, 0.08)]], 0.10)],
    "rose": [([ring(0.24, 0.26, 0.05), ring(0.24, 0.26, 0.12, 40, 330), ring(0.24, 0.26, 0.19, -120, 170), ring(1.80, 0.76, 0.05), ring(1.80, 0.76, 0.12, 40, 330), ring(1.80, 0.76, 0.19, 60, 350)], 0.045)],
    "rune": [([[(1.76, 0.10), (1.94, 0.50), (1.76, 0.90), (1.76, 0.90)], [(1.76, 0.10), (1.58, 0.50), (1.76, 0.90), (1.76, 0.90)], [(1.76, 0.28), (1.76, 0.74)]], 0.045)],
    "rays": [([[(1.0 + 0.25 * np.cos(t), 0.55 + 0.2 * np.sin(t)), (1.0 + 1.0 * np.cos(t), 0.55 + 0.62 * np.sin(t))] for t in np.radians(np.arange(0, 360, 24))], 0.075)],
    "crown": [([[(0.07, 0.17), (0.12, 0.40)], [(0.07, 0.17), (0.165, 0.27)], [(0.165, 0.27), (0.195, 0.07)], [(0.195, 0.07), (0.255, 0.23)], [(0.255, 0.23), (0.335, 0.08)], [(0.335, 0.08), (0.345, 0.34)], [(0.12, 0.40), (0.345, 0.34)]], 0.045)],
}


def swash(look, rng, w=1024, h=512):
    """Подложка: три широких мазка разбавленной краской и рисунок поверх."""
    H, A = np.zeros((h, w)), np.zeros((h, w))
    px = h
    for y0, y1, x0, x1 in ((0.27, 0.20, 0.10, 1.90), (0.80, 0.74, 1.86, 0.22), (0.52, 0.48, 0.05, 1.95)):
        stroke(H, A, [(x0, y0), (1.0, (y0 + y1) / 2 - 0.02), (x1, y1)], rng, px, (0, 0), dry=0.95, width=0.36)
    rgb = lit(H, [look["back"], [c * 0.62 for c in look["back"]]], px, 0, 1)
    for strokes, width in MARKS.get(look.get("mark"), []):
        h2, a2 = np.zeros((h, w)), np.zeros((h, w))
        for st in strokes:
            stroke(h2, a2, st, rng, px, (0, 0), dry=0.5, width=width)
        ink = lit(h2, [look["ink"], [c * 0.8 for c in look["ink"]]], px, 0, 1)
        rgb = rgb * (1 - a2[..., None]) + ink * a2[..., None]
        A = np.maximum(A, a2)
    return Image.fromarray(np.dstack([rgb, np.clip(A, 0, 1) * 235]).clip(0, 255).astype(np.uint8), "RGBA")


def pack(items, width):
    """Полками, от высоких к низким."""
    order = sorted(range(len(items)), key=lambda i: -items[i].height)
    x = y = row = 0
    at = [None] * len(items)
    for i in order:
        im = items[i]
        if x + im.width > width:
            x, y, row = 0, y + row + 3, 0
        at[i] = (x, y)
        x += im.width + 3
        row = max(row, im.height)
    return at, y + row


def make(name, out):
    look = SIGNS[name]
    rec = {}
    for lang in ("ru", "en"):
        rng = np.random.default_rng(look["seed"] + (100 if lang == "en" else 0))
        cut = []
        for row, word in enumerate(look[lang]):
            pen = 0.0
            for ch in word:
                cut.append((row, letter(ch, look, rng, row=row, at=pen) if ch != " " else None))
                pen += G[ch][0] + GAP
        imgs = [c[1][0] for c in cut if c[1]]
        k = 1.0
        while True:  # в картинку 1024×1024 (больше Roblox не хранит)
            sized = [im.resize((max(1, round(im.width * k)), max(1, round(im.height * k))), Image.LANCZOS) for im in imgs]
            at, high = pack(sized, 1024)
            if high <= 1024:
                break
            k *= 0.97
        sheet = Image.new("RGBA", (1024, 1024), (*look["rim"], 0))
        letters, pen, prev = [], 0.0, None
        placed = iter(zip(sized, at))
        for row, cell in cut:
            if row != prev:
                pen, prev = 0.0, row
            if not cell:
                pen += G[" "][0] + GAP
                continue
            (im, base, w), (s, (x, y)) = cell, next(placed)
            sheet.paste(s, (x, y))
            letters.append({"row": row + 1, "rect": [x, y, s.width, s.height], "at": [round(pen - base[0] / PX, 4), round(-base[1] / PX, 4)],
                            "size": [round(im.width / PX, 4), round(im.height / PX, 4)]})
            pen += w + GAP
        widths = [round(sum(G[c][0] + GAP for c in word) - GAP, 4) for word in look[lang]]
        path = os.path.join(out, "%s_%s.png" % (name, lang))
        sheet.save(path)
        rec[lang] = {"file": path, "letters": letters, "widths": widths}
        print(path, "масштаб %.2f" % k)
    path = os.path.join(out, name + "_back.png")
    swash(look, np.random.default_rng(look["seed"] + 7)).save(path)
    rec["back"] = {"file": path}
    return rec


def preview(rec, lang, out):
    """Как надпись соберёт BossSign.lua."""
    s, widths = 130, rec[lang]["widths"]
    size = [min(ROW[1][0], 10 / widths[0])] if len(widths) == 1 else ROW[len(widths)]
    total = sum(size) + 0.3 * (len(size) - 1)
    bw, bh = max(w * k for w, k in zip(widths, size)) + 2.3, total + 1.2
    im = Image.new("RGBA", (int(s * 11.5), int(s * 4)), (128, 112, 100, 255))
    cx, cy = 5.75, 2.0
    back = Image.open(rec["back"]["file"]).resize((int(s * bw), int(s * bh)))
    im.alpha_composite(back, (max(0, int((cx - bw / 2) * s)), max(0, int((cy - bh / 2) * s))))
    sheet = Image.open(rec[lang]["file"])
    top = [cy - total / 2 - 0.06 + sum(size[:i]) + 0.3 * i for i in range(len(size))]
    for l in rec[lang]["letters"]:
        k = size[l["row"] - 1]
        x, y = cx - widths[l["row"] - 1] * k / 2 + l["at"][0] * k, top[l["row"] - 1] + l["at"][1] * k
        x0, y0, w, h = l["rect"]
        g = sheet.crop((x0, y0, x0 + w, y0 + h)).resize((int(l["size"][0] * k * s), int(l["size"][1] * k * s)), Image.LANCZOS)
        im.alpha_composite(g, (max(0, int(x * s)), max(0, int(y * s))))
    im.convert("RGB").save(out)


def upload_all(rec):
    """Загружает картинки (одинаковые второй раз не грузит, номера в assets.json) и пишет src/shared/BossSigns.lua."""
    sys.path.insert(0, os.path.join(ROOT, "tools", "textures"))
    from upload_textures import upload
    book = os.path.join(HERE, "assets.json")
    ids = json.load(open(book)) if os.path.exists(book) else {}

    def put(path):
        name = os.path.basename(path)[:-4]
        sha = hashlib.sha256(open(path, "rb").read()).hexdigest()[:16]
        if ids.get(name, {}).get("sha") != sha:
            asset, state = upload(path, "sign_" + name)
            ids[name] = {"id": asset, "sha": sha}
            json.dump(ids, open(book, "w"), indent=1, sort_keys=True)
            print(name, asset, state, flush=True)
        return ids[name]["id"]

    num = lambda v: "{ " + ", ".join("%g" % x for x in v) + " }"
    lines = ['-- ModuleScript "BossSigns" -> ReplicatedStorage.Shared',
             "-- Имена боссов малярной кистью. Файл пишет tools/lettering/brush.py --upload, руками не править.",
             "-- Буква: строка, вырез в картинке { x, y, ширина, высота }, место и размер в высотах буквы. widths — ширина строк.",
             "return {"]
    for name, r in sorted(rec.items(), key=lambda kv: SIGNS[kv[0]]["level"]):
        lines.append("\t[%d] = { -- %s" % (SIGNS[name]["level"], " ".join(SIGNS[name]["ru"])))
        lines.append('\t\tback = "rbxassetid://%d",' % put(r["back"]["file"]))
        for lang in ("ru", "en"):
            lines.append('\t\t%s = {\n\t\t\timage = "rbxassetid://%d", widths = %s, letters = {' % (lang, put(r[lang]["file"]), num(r[lang]["widths"])))
            for l in r[lang]["letters"]:
                lines.append("\t\t\t\t{ row = %d, rect = %s, at = %s, size = %s }," % (l["row"], num(l["rect"]), num(l["at"]), num(l["size"])))
            lines.append("\t\t\t},\n\t\t},")
        lines.append("\t},")
    open(os.path.join(ROOT, "src", "shared", "BossSigns.lua"), "w", encoding="utf-8").write("\n".join(lines + ["}", ""]))


if __name__ == "__main__":
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    names = [a for a in sys.argv[2:] if not a.startswith("--")] or [n for n in SIGNS if SIGNS[n]["level"]]
    rec = {n: make(n, out) for n in names}
    for n in names:
        for lang in ("ru", "en"):
            preview(rec[n], lang, os.path.join(out, "%s_%s_preview.png" % (n, lang)))
    if "--upload" in sys.argv:
        upload_all(rec)
