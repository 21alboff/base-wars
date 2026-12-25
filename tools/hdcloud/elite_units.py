"""Элита и гиганты поздних волн: рецепты бойцов поверх обычных моделей (инструменты в elite_kit.py).

    python3 tools/hdcloud/elite_units.py --rigs ПАПКА_СО_СКЕЛЕТАМИ --units ПАПКА_ЮНИТОВ --out ПАПКА [--only Midnight_Cavalry_3]
    python3 tools/hdcloud/hdcloud.py upload tools/hdcloud/elite.json --out ПАПКА        # в Roblox и HDAssets.lua

Имя «Раса_Класс_2» — элита, «Раса_Класс_3» — гигант последних волн. Рост в игре (стады при ранге I) — SIZE:
скрипт пересчитывает его с учётом рогов и шипов и пишет height в elite.json. Когда какой вид выходит на поле,
решает Config.Army.looks.
"""
import argparse, json, os

import numpy as np

from elite_kit import Kit, hexc, unit, vec
from giant_sculpt import body as sculpt

HERE = os.path.dirname(os.path.abspath(__file__))


def lerp(a, b, k):
    return a + (b - a) * k


def tint(rgb, mask, col, k=1.0):
    """Красит под маской, сохраняя светотень исходного рисунка."""
    lum = rgb.mean(2, keepdims=True)
    m = (np.clip(mask, 0, 1) * k)[..., None]
    return rgb * (1 - m) + np.clip(hexc(col) * (0.25 + 1.9 * lum), 0, 1) * m


# ================================================================ Дети Полуночи

def midnight_spear_2(k):
    """Железный громила: клёпаные наплечники с шипами, железная челюсть, катушки молний на спине."""
    k.recolor(lambda h, s, v, c: tint(c * 0.88, ((s < 0.32) & (v > 0.35)).astype(float), "7f9a86", 0.55))
    k.grow({"RightArm": (1.12, 1.0, 1.12), "LeftArm": (1.12, 1.0, 1.12), "Spine": (1.08, 1.0, 1.05)})
    H = k.head
    k.cracks("6dff9a", lambda p: ((p[:, 1] > 1.0) & (np.abs(p[:, 0] + 0.1) > 0.16) & (np.abs(p[:, 0] + 0.1) < 0.62) & (p[:, 1] < 1.8)) * 0.9, 0.34, 0.03)
    for s, arm, fore in ((-1, "RightArm", "RightForeArm"), (1, "LeftArm", "LeftForeArm")):
        a = H[arm] + vec(s * 0.10, 0.05, 0.12)
        k.dome(a, (s * 0.75, 0.75, 0), (0.27, 0.23, 0.30), "iron", arm, rim="copper", n=9)
        for f in (-0.15, 0.0, 0.15):
            b = a + vec(s * 0.14, 0.17, f)
            k.spike(b, b + vec(s * 0.15, 0.24, f * 0.5), 0.055, "steel", arm, bend=(s * 0.02, 0, 0))
        k.ball(H[arm] + vec(s * 0.33, 0.0, 0.12), 0.035, "copper", arm, n=5, m=3)
    # железная челюсть с клыками
    hd = H["Head"]
    k.band(hd + vec(-0.0, 0.03, 0.12), (0, 1, -0.2), 0.135, 0.145, 0.10, "iron", "Head", thick=0.025, n=10)
    for x in (-0.07, 0.07):
        k.spike(hd + vec(x, 0.05, 0.27), hd + vec(x * 1.2, 0.17, 0.30), 0.024, "bone", "Head", n=4, seg=2)
    # две катушки молний на спине
    for s in (-1, 1):
        b = H["Spine"] + vec(s * 0.19, 0.02, -0.33)
        t = b + vec(s * 0.10, 0.62, -0.10)
        k.rod(b, t, 0.05, "copper", "Spine", n=7)
        for q in (0.25, 0.45, 0.65, 0.85):
            k.band(lerp(b, t, q), t - b, 0.075, 0.075, 0.045, "iron", "Spine", thick=0.02, n=7)
        k.ball(t + unit(t - b) * 0.09, 0.105, "glow", "Spine", n=8, m=5)
    k.box(H["Spine"] + vec(0, 0.0, -0.33), (0.26, 0.17, 0.08), "iron", "Spine")
    # железный корсет прикрывает спину и поясницу
    k.box(H["Spine"] + vec(0.02, -0.24, -0.22), (0.27, 0.11, 0.07), "iron", "Spine")
    k.box(H["Hips"] + vec(0.02, 0.06, -0.24), (0.25, 0.11, 0.07), "iron", "Hips")


def midnight_archer_2(k):
    """Королева баншей: терновый венец-ореол, ледяные шипы на плечах, подол уходит в фиолетовую тьму."""
    pos, hit = k.where()
    y = pos[..., 1]
    dark = np.clip((0.15 - y) / 0.9, 0, 1) * hit

    def paint(h, s, v, c):
        dress = ((h > 0.3) & (h < 0.55) & (s > 0.12)).astype(float)
        c = tint(c, dress * dark, "5a2f9e", 0.95)
        c = tint(c, dress * (1 - dark), "6fe8d0", 0.4)
        return c
    k.recolor(paint)
    c = vec(-0.0, 0.72, -0.02)  # затылок
    for i, a in enumerate(np.radians(np.linspace(-82, 82, 9))):
        L = 0.42 if i % 2 == 0 else 0.27
        d = vec(np.sin(a), np.cos(a), -0.35)
        b = c + vec(np.sin(a) * 0.15, np.cos(a) * 0.12, -0.08)
        k.spike(b, b + d * L, 0.034, "iron" if i % 2 else "ice", None, bend=(0, 0, -0.02), n=4)
    for s in (-1, 1):
        for q in range(3):
            b = vec(s * (0.15 + 0.05 * q), 0.45 - 0.03 * q, -0.04)
            k.spike(b, b + vec(s * (0.12 + 0.05 * q), 0.26 - 0.07 * q, -0.10), 0.036, "ice", None, n=4)
    # осколки кружат вокруг подола
    for i in range(7):
        a = i * 2 * np.pi / 7 + 0.4
        p = vec(np.cos(a) * 0.42, -0.22 + 0.16 * np.sin(i * 2.1), np.sin(a) * 0.40)
        k.spike(p, p + vec(0, 0.17, 0), 0.036, "glow", None, n=4, seg=2)
        k.spike(p, p - vec(0, 0.10, 0), 0.036, "glow", None, n=4, seg=1)
    k.ball((0.0, 0.33, 0.13), 0.045, "glow", None, n=6)


def wolf_plates(k, rim, big=1.0):
    H = k.head
    for s, arm in ((-1, "RightArm"), (1, "LeftArm")):
        a = H[arm] + vec(s * 0.03, 0.06, 0.02)
        k.dome(a, (s * 0.8, 0.62, 0.1), (0.24 * big, 0.17 * big, 0.25 * big), "iron", arm, rim=rim, n=9)
        k.dome(a + vec(s * 0.09, -0.08, 0.02) * big, (s * 0.95, 0.25, 0.1), (0.21 * big, 0.15 * big, 0.22 * big), "iron", arm, rim=rim, n=9, m=3)


def midnight_cavalry_2(k):
    """Вожак стаи: железные наплечники, шипастый ошейник и наручи, багровые глаза и шерсть темнее."""
    k.recolor(lambda h, s, v, c: tint(tint(c * 0.82, ((h > 0.68) & (h < 0.88) & (s > 0.25)).astype(float), "8a1f3c", 0.9),
                                      ((h > 0.3) & (h < 0.5) & (s > 0.35)).astype(float), "ff5a2a", 1.0))
    k.grow({"Spine": (1.08, 1.06, 1.05), "RightArm": (1.12, 1, 1.12), "LeftArm": (1.12, 1, 1.12)})
    H = k.head
    wolf_plates(k, "copper")
    for s, arm in ((-1, "RightArm"), (1, "LeftArm")):
        for f in (-0.1, 0.09):
            b = H[arm] + vec(s * 0.12, 0.17, f)
            k.spike(b, b + vec(s * 0.10, 0.20, -0.05), 0.045, "steel", arm)
    for i, z in enumerate((0.16, 0.02, -0.12, -0.26)):
        b = vec(0, H["Spine"][1] + 0.36 - 0.075 * i, z - 0.06)
        k.spike(b, b + vec(0, 0.22 - 0.02 * i, -0.17), 0.05, "bone", "Spine", bend=(0, 0.03, 0))
    for fore, hand in (("RightForeArm", "RightHand"), ("LeftForeArm", "LeftHand")):
        c = lerp(H[fore], H[hand], 0.62)
        k.band(c, H[hand] - H[fore], 0.115, 0.115, 0.13, "iron", fore, thick=0.025, n=9)


# ================================================================ Королевство

def cape(k, bone, at, w0, w1, drop, back, mat="cloth", rows=5, cols=6):
    """Плащ за спиной: сверху ширина w0, снизу w1, внизу отходит назад на back, край рваный."""
    at = vec(*at)
    G = []
    for i in range(rows):
        q = i / (rows - 1)
        row = []
        for j in range(cols):
            x = (j / (cols - 1) - 0.5) * lerp(w0, w1, q)
            fold = 0.022 * np.cos(j * np.pi) * (0.4 + q)
            y = -drop * q - (0.05 * (j % 2) if i == rows - 1 else 0)
            row.append(at + vec(x, y, -back * q ** 1.4 + fold + 0.35 * x * x / max(w0, 0.1)))
        G.append(row)
    k.sheet(G, mat, bone)


def pauldrons(k, size, mat, rim, spikes=0, L=0.14, lift=0.03, out=0.03, spike="gold"):
    H = k.head
    for s, arm in ((-1, "RightArm"), (1, "LeftArm")):
        a = H[arm] + vec(s * out, lift, 0)
        k.dome(a, (s * 0.7, 0.75, 0), size, mat, arm, rim=rim, n=9)
        k.dome(a + vec(s * 0.35 * size[0], -0.45 * size[1], 0), (s * 0.95, 0.3, 0), vec(*size) * 0.85, mat, arm, rim=rim, n=9, m=3)
        for f in np.linspace(-0.5, 0.5, spikes) if spikes > 1 else ([0] if spikes else []):
            b = a + vec(s * 0.5 * size[0], 0.72 * size[1], f * size[2])
            k.spike(b, b + vec(s * L * 0.6, L, f * L), L * 0.22, spike, arm)


def feather_wing(k, at, s, bone, n, L, tilt=0.5, mat="feather"):
    """Крыло гусара: дуга перьев на золотой раме."""
    at = vec(*at)
    pts = []
    for i in range(n):
        q = i / (n - 1)
        b = at + vec(s * 0.10 * q, L * q, -L * tilt * q ** 1.5)
        a = np.radians(lerp(15, 100, q))
        d = vec(s * 0.35, np.cos(a) * 0.2 + 0.25, -1.0)
        ln = L * (0.34 + 0.26 * np.sin(np.pi * q))
        k.spike(b, b + unit(d) * ln, 0.055, mat, bone, bend=(0, 0.02, 0), n=4, seg=3, squash=0.35)
        pts.append(b)
    for a, b in zip(pts, pts[1:]):
        k.rod(a, b, 0.018, "gold", bone, n=5)


def kingdom_metal(dark, gold=0.0):
    def paint(h, s, v, c):
        c = c * dark
        cream = ((h > 0.03) & (h < 0.2) & (s > 0.04) & (s < 0.32) & (v > 0.45)).astype(float)
        return tint(c, cream, "e9d9a8" if gold else "e6e0d2", 0.5)
    return paint


def kingdom_spear_2(k):
    """Гвардеец: стальные латы с золотом, крылатый шлем, шипастый щит, плащ."""
    k.recolor(kingdom_metal(0.86, 1))
    k.grow({"Spine": (1.08, 1, 1.05), "RightArm": (1.12, 1, 1.12), "LeftArm": (1.05, 1, 1.05)})
    H = k.head
    pauldrons(k, (0.135, 0.12, 0.15), "steel", "gold", 3, 0.12)
    hd = H["Head"]
    for s in (-1, 1):
        for i in range(4):
            b = hd + vec(s * 0.105, 0.19 + 0.015 * i, 0.03 - 0.03 * i)
            k.spike(b, b + vec(s * (0.13 - 0.02 * i), 0.24 - 0.045 * i, -0.09 - 0.03 * i), 0.032, "feather", "Head", bend=(s * 0.03, 0, 0), n=4, squash=0.45)
    for z in np.linspace(0.10, -0.10, 5):
        b = hd + vec(0, 0.27 - 1.6 * z * z, z)
        k.spike(b, b + vec(0, 0.13, -0.09), 0.034, "crest", "Head", n=4, seg=2, squash=1.0)
    b = k.near((0.42, 0.84, 0.45), "LeftHand")
    d = vec(0.55, 0.05, 0.85)
    k.dome(b - d * 0.02, d, (0.085, 0.06, 0.085), "gold", "LeftHand", front=(0, 1, 0), rim="gold", n=8, m=3)
    k.spike(b + d * 0.02, b + d * 0.2, 0.035, "steel", "LeftHand", n=5)
    cape(k, "Spine", H["Spine"] + vec(0, 0.07, -0.17), 0.34, 0.58, 0.74, 0.17)


def kingdom_archer_2(k):
    """Королевский снайпер: латный воротник и наплечники, лук с золотыми лезвиями, плащ."""
    k.recolor(kingdom_metal(0.8, 1))
    H = k.head
    pauldrons(k, (0.12, 0.10, 0.13), "steel", "gold", 2, 0.10)
    hd = H["Head"]
    for s in (-1, 1):
        b = hd + vec(s * 0.09, 0.22, -0.02)
        k.spike(b, b + vec(s * 0.08, 0.26, -0.16), 0.036, "feather", "Head", bend=(s * 0.03, 0, 0), n=4, squash=0.4)
    k.spike(hd + vec(0, 0.27, 0.03), hd + vec(0, 0.45, 0.0), 0.035, "gold", "Head")
    # лезвия на плечах лука
    for y, d in ((1.42, 1), (1.18, 1), (0.62, -1), (0.38, -1)):
        b = k.near((0.41, y, 0.4), "LeftHand")
        k.spike(b, b + vec(0.02, d * 0.10, 0.17), 0.028, "gold", "LeftHand", n=4, squash=0.5)
    cape(k, "Spine", H["Spine"] + vec(0.03, 0.02, -0.20), 0.30, 0.52, 0.66, 0.12)


def barding(k, mat, rim, n, L):
    """Конский доспех: пластины и шипы вдоль шеи, налобник с рогом."""
    H = k.head
    c, m = H["Chest"], H["MountHead"]
    for i in range(n):
        q = i / (n - 1)
        b = lerp(c + vec(0, 0.13, 0.03), m + vec(0, 0.20, 0.02), q)
        k.spike(b, b + vec(0, L * 0.8, -L * 0.55), L * 0.24, rim, "MountHead" if q > 0.5 else "Chest", n=4, seg=2)
    b = m + vec(0, 0.13, 0.15)
    k.dome(b - vec(0, 0.03, 0.01), (0, 0.75, 0.6), (0.055, 0.04, 0.09), mat, "MountHead", front=(0, -1, 0.6), rim=rim, n=8, m=3)
    k.spike(b, b + vec(0, L * 1.3, L * 1.5), L * 0.2, rim, "MountHead", n=6, seg=4)


def on_cloth(k, p, s, bones):
    """Точка попоны, ближайшая к p, и наружу от неё (s — сторона): щиток лежит по ткани, а не на сапоге
    всадника (носки сапог шире 0.3 и привязаны к ногам коня)."""
    i = np.where((k.dom(*bones) > 0.5) & (abs(k.P[:, 0]) < 0.3), np.linalg.norm(k.P - vec(*p), axis=1), 9).argmin()
    near = np.linalg.norm(k.P - k.P[i], axis=1) < 0.09
    d = (k.N[near] * np.sign(k.N[near][:, :1] * s + 1e-6)).sum(0) + vec(s * 0.5, 0, 0)
    return k.P[i].copy(), unit(d)


def helm(k):
    """Где на самом деле шлем всадника (сустав головы ниже него): центр, полуоси."""
    Q = k.P[k.dom("Head") > 0.5]
    lo, hi = Q.min(0), Q.max(0)
    return (lo + hi) / 2, (hi - lo) / 2


def rider_plate(k, mat, rim, g=1.0, body=1.0, arms=(-1, 1)):
    """Кираса, набрюшник и наручи: у исходного всадника бок и левое предплечье рваные, латы закрывают дыры.
    body < 1 — кираса чуть утоплена и видна только в дырах; arms — какие руки одеть (1 — левая)."""
    H = k.head
    g = vec(1, 1, 1) * g
    b = g * body
    waist, neck = H["Spine"], H["Head"]
    mid = waist * 0.45 + neck * 0.55
    k.ball(mid + vec(0, -0.015, 0.005) * g, vec(0.112, 0.125, 0.112) * b, mat, "Spine", n=10, m=6, flat=True)
    k.ball(waist + vec(0, 0.03, -0.015) * g, vec(0.105, 0.09, 0.105) * b, mat, "Spine", n=10, m=5, flat=True)
    k.band(waist + vec(0, 0.075, -0.012) * g, (0, 1, 0), 0.098 * b[0], 0.10 * b[2], 0.028 * g[1], rim, "Spine", thick=0.012)
    k.band(neck + vec(0, 0.025, 0) * g, (0, 1, 0), 0.066 * g[0], 0.066 * g[2], 0.05 * g[1], mat, "Head", thick=0.014)  # горжет
    left = k.P[k.dom("LeftForeArm") > 0.5]
    hand = left[left[:, 2] > np.quantile(left[:, 2], 0.7)].mean(0)
    for s, arm, fore, end in ((-1, "RightArm", "RightForeArm", H["RightHand"]), (1, "LeftArm", "LeftForeArm", hand)):
        if s not in arms:
            continue
        elbow = H[fore]
        k.rod(H[arm] + vec(s * 0.02, -0.03, 0) * g, elbow, 0.04 * g[0], mat, arm, n=8, r2=0.036 * g[0])
        k.ball(elbow, 0.044 * g[0], mat, fore, n=8, m=4, flat=True)
        k.rod(elbow, end, 0.038 * g[0], mat, fore, n=8, r2=0.031 * g[0])
        k.band(elbow * 0.3 + end * 0.7, end - elbow, 0.034 * g[0], 0.034 * g[0], 0.022 * g[1], rim, fore, thick=0.01, n=8)
    k.ball(hand, 0.034 * g[0], mat, "LeftForeArm", n=7, m=4, flat=True)  # латная перчатка на поводьях
    # рваные обрывки предплечий и рукавов ниже локтя теперь лишние
    rags = np.zeros(len(k.T), bool)
    for s, arm, fore in ((1, "LeftArm", "LeftForeArm"), (-1, "RightArm", "RightForeArm")):
        if s in arms:
            rags |= k.dom(fore)[k.T].mean(1) > 0.35
            rags |= (k.dom(arm)[k.T].mean(1) > 0.5) & (k.P[k.T][:, :, 1].mean(1) < H[fore][1] - 0.008)
    # и клочья рукавов, что висят у кистей: они привязаны к ногам всадника, хотя висят над бёдрами
    mid = k.P[k.T].mean(1)
    rags |= (k.dom("RiderLegL", "RiderLegR")[k.T].mean(1) > 0.7) & (mid[:, 1] > waist[1] - 0.068 * g[1]) & (abs(mid[:, 0]) > 0.15 * g[0])
    k.T = k.T[~rags]


def kingdom_cavalry(k):
    """Обычный рыцарь: только закрытые дыры, без украшений. Рост и вид прежние."""
    rider_plate(k, "plate", "plate", body=0.93, arms=(1,))
    a = k.head["LeftArm"] + vec(0.022, 0.0, 0)
    k.dome(a, (0.7, 0.75, 0), (0.066, 0.058, 0.074), "plate", "LeftArm", rim="plate", n=10)  # наплечник вместо рваного
    k.dome(a + vec(0.03, -0.03, 0), (0.95, 0.3, 0), (0.058, 0.05, 0.066), "plate", "LeftArm", rim="plate", n=10, m=3)


def kingdom_cavalry_2(k):
    """Рыцарь-баннерет: конь в латах с рогом, гребень на шлеме, наплечники, малые крылья за спиной."""
    k.recolor(kingdom_metal(0.88, 1))
    H = k.head
    pauldrons(k, (0.085, 0.075, 0.09), "steel", "gold", 2, 0.09, lift=0.02, out=0.02)
    barding(k, "steel", "gold", 5, 0.13)
    rider_plate(k, "steel", "gold")
    hd, hr = helm(k)
    for z in np.linspace(0.07, -0.08, 5):
        b = hd + vec(0, hr[1] - 0.008 - 1.2 * z * z, z)
        k.spike(b, b + vec(0, 0.12, -0.08), 0.03, "crest", "Head", n=4, seg=2)
    for s in (-1, 1):
        feather_wing(k, H["Spine"] + vec(s * 0.07, 0.08, -0.12), s, "Spine", 6, 0.42, 0.35)


def kingdom_cavalry_3(k):
    """Исполин-гусар: чёрные латы с золотом, рогатый шлем, огромные крылья, пылающее копьё, конь-броненосец."""
    def paint(h, s, v, c):
        cream = ((h > 0.0) & (h < 0.2) & (s < 0.32) & (v > 0.40)).astype(float)
        c = c * np.array([0.50, 0.52, 0.62])
        return tint(c, cream, "7a1420", 0.85)
    k.recolor(paint)
    k.grow({"Spine": (1.32, 1.18, 1.30), "Chest": (1.25, 1.06, 1.05), "Hips": (1.18, 1.04, 1.0), "MountHead": (1.12, 1.1, 1.1),
            "FrontLeftUp": (1.3, 1, 1.3), "FrontRightUp": (1.3, 1, 1.3), "BackLeftUp": (1.3, 1, 1.3), "BackRightUp": (1.3, 1, 1.3),
            "FrontLeftLow": (1.25, 1, 1.25), "FrontRightLow": (1.25, 1, 1.25), "BackLeftLow": (1.25, 1, 1.25), "BackRightLow": (1.25, 1, 1.25)})
    H = k.head
    pauldrons(k, (0.125, 0.115, 0.13), "black", "gold", 3, 0.17, lift=0.03, out=0.03)
    barding(k, "black", "gold", 7, 0.22)
    m = H["MountHead"]
    for s in (-1, 1):
        k.ball(m + vec(s * 0.075, 0.12, 0.13), 0.022, "glow", "MountHead", n=6, m=3)
        for z, L in ((0.10, 0.20), (-0.02, 0.24), (-0.14, 0.18)):  # шипы на груди коня
            b, d = on_cloth(k, H["Chest"] + vec(s * 0.5, -0.14 + z * 0.3, z), s, ("Chest", "FrontLeftUp", "FrontRightUp"))
            k.dome(b, d, (0.075, 0.035, 0.075), "black", "Chest", rim="gold", n=8, m=2)
            k.rod(b - d * 0.05, b + d * 0.01, 0.068, "black", "Chest", n=8)  # подложка: за ободом не видно просвета
            k.spike(b, b + vec(s * L, 0.03, L * 0.5), 0.036, "gold", "Chest", n=5)
        for z in (-0.10, 0.06):
            b, d = on_cloth(k, H["Hips"] + vec(s * 0.5, 0.02, z), s, ("Hips", "BackLeftUp", "BackRightUp"))
            k.dome(b, d, (0.10, 0.045, 0.10), "black", "Hips", rim="gold", n=8, m=2)
            k.rod(b - d * 0.06, b + d * 0.01, 0.09, "black", "Hips", n=8)
        for leg in ("Front", "Back"):
            b = H[leg + ("Right" if s < 0 else "Left") + "Low"]
            k.band(b + vec(0, -0.06, 0.0), (0, 1, 0), 0.066, 0.075, 0.14, "black", leg + ("Right" if s < 0 else "Left") + "Low", thick=0.02, n=8)
            k.spike(b + vec(0, 0.0, 0.06), b + vec(0, 0.10, 0.17), 0.03, "gold", leg + ("Right" if s < 0 else "Left") + "Low", n=4)
        feather_wing(k, H["Spine"] + vec(s * 0.13, 0.10, -0.17), s, "Spine", 9, 0.86, 0.42)
    rider_plate(k, "black", "gold", (1.25, 1.12, 1.22))
    hd, hr = helm(k)
    for s in (-1, 1):
        b = hd + vec(s * hr[0] * 0.80, hr[1] * 0.45, 0.0)
        k.spike(b, b + vec(s * 0.20, 0.32, 0.03), 0.042, "bone", "Head", bend=(s * 0.10, -0.05, 0), n=6, seg=5)
        k.ball(hd + vec(s * hr[0] * 0.42, hr[1] * -0.12, hr[2] * 0.93), (0.028, 0.012, 0.02), "glow", "Head", n=6, m=3)
    # пылающий наконечник копья
    t = k.far((0, 1, 0), "RightHand") - vec(0, 0.10, 0)
    k.spike(t, t + vec(0, 0.36, 0), 0.06, "glow", "RightHand", n=4, seg=3, squash=0.5)
    for s in (-1, 1):
        k.spike(t + vec(s * 0.02, 0.0, 0), t + vec(s * 0.16, 0.15, 0), 0.03, "gold", "RightHand", bend=(s * 0.03, -0.03, 0), n=4)
    # знамя-плащ
    cape(k, "Spine", H["Spine"] + vec(0, 0.16, -0.20), 0.26, 0.50, 0.40, 0.30)


# ================================================================ Орден Нефритового Лотоса

def jade_glow(dark, col="7dffd2"):
    def paint(h, s, v, c):
        bright = ((h > 0.38) & (h < 0.52) & (s > 0.28) & (v > 0.72)).astype(float)
        return np.where(bright[..., None] > 0, np.clip(c * 1.15 + 0.05, 0, 1), c * dark)
    return paint


def halo(k, at, bone, r, n, L, mat="gold", tip="glow", tilt=-0.12):
    """Солнечный нимб за спиной: кольцо и лучи."""
    at = vec(*at)
    k.band(at, (0, tilt, 1), r, r, 0.05, mat, bone, front=(0, 1, 0), thick=r * 0.11, n=18)
    k.band(at, (0, tilt, 1), r * 0.62, r * 0.62, 0.035, tip, bone, front=(0, 1, 0), thick=r * 0.05, n=14)
    for i in range(n):
        a = i * 2 * np.pi / n
        d = vec(np.sin(a), np.cos(a), -tilt * np.cos(a))
        long = L if i % 2 == 0 else L * 0.55
        k.spike(at + d * r * 1.02, at + d * (r + long), r * 0.13, mat if i % 2 == 0 else tip, bone, n=4, seg=2, squash=0.5)


def temple_spear_2(k):
    """Храмовый страж: золотые многослойные наплечники, рога дракона, нимб, раскалённая нефритом глефа."""
    k.recolor(jade_glow(0.9))
    k.grow({"RightArm": (1.1, 1, 1.1), "LeftArm": (1.1, 1, 1.1)})
    H = k.head
    pauldrons(k, (0.125, 0.11, 0.135), "lacquer", "gold", 3, 0.12, lift=0.05, out=0.05)
    hd = H["Head"]
    for s in (-1, 1):
        b = hd + vec(s * 0.075, 0.19, 0.03)
        k.spike(b, b + vec(s * 0.12, 0.22, -0.07), 0.03, "gold", "Head", bend=(s * 0.05, -0.02, 0), n=5, seg=4)
    k.spike(hd + vec(0, 0.17, 0.12), hd + vec(0, 0.34, 0.12), 0.034, "glow", "Head", n=4, squash=0.6)
    halo(k, H["Spine"] + vec(0, 0.12, -0.20), "Spine", 0.17, 12, 0.13)
    k.box(H["Spine"] + vec(0, -0.10, -0.15), (0.12, 0.15, 0.04), "lacquer", "Spine")
    k.box(H["Hips"] + vec(0, 0.0, -0.13), (0.15, 0.09, 0.05), "gold", "Hips")
    k.box(H["Hips"] + vec(0, -0.17, -0.12), (0.14, 0.12, 0.035), "lacquer", "Hips", axis=(0, 1, -0.15))
    for i in range(3):
        y = 1.36 + 0.11 * i
        b = k.near((-0.5, y, 0.12), "RightHand")
        k.spike(b + vec(0.01, 0, 0), b + vec(-0.12 - 0.02 * i, 0.10, 0.02), 0.03, "glow", "RightHand", n=4, seg=2, squash=0.5)


def temple_archer_2(k):
    """Мастер ци: нимб с лучами, нефритовые шары вокруг, золотые наплечники, рога на маске."""
    k.recolor(jade_glow(0.9))
    H = k.head
    pauldrons(k, (0.13, 0.11, 0.14), "gold", "jade", 2, 0.12, lift=0.03, out=0.04, spike="glow")
    halo(k, H["Spine"] + vec(0, 0.22, -0.27), "Spine", 0.27, 16, 0.19)
    hd = H["Head"]
    for s in (-1, 1):
        b = hd + vec(s * 0.10, 0.27, 0.05)
        k.spike(b, b + vec(s * 0.14, 0.22, -0.05), 0.034, "gold", "Head", bend=(s * 0.05, -0.02, 0), n=5, seg=4)
    for i in range(5):
        a = np.radians(200 + i * 35)
        p = H["Hips"] + vec(np.cos(a) * 0.52, 0.10 + 0.07 * np.sin(i * 2.3), 0.05 + np.sin(a) * 0.48)
        k.ball(p, 0.055, "glow", "Hips", n=7, m=4)
        k.band(p, (np.cos(i), 1, 0.3), 0.075, 0.075, 0.018, "gold", "Hips", thick=0.012, n=8)


def temple_mount(k, n, L):
    """Доспех тигра: воротник-грива из золотых лепестков, рога, шипы по хребту."""
    H = k.head
    m, c = H["MountHead"], H["Chest"]
    for i in range(n):
        a = np.radians(lerp(-125, 125, i / (n - 1)))
        d = vec(np.sin(a), np.cos(a), 0)
        b = m + vec(0, -0.01, -0.05) + d * vec(0.20, 0.22, 0)
        k.spike(b, b + d * L + vec(0, 0, -L * 0.75), L * 0.33, "gold" if i % 2 == 0 else "jade", "Chest", n=4, seg=2, squash=0.4)
    for s in (-1, 1):
        b = m + vec(s * 0.10, 0.17, 0.12)
        k.spike(b, b + vec(s * L * 0.65, L * 0.95, -L * 0.6), L * 0.17, "gold", "MountHead", bend=(s * L * 0.2, -L * 0.08, 0), n=6, seg=5)


def temple_cavalry_2(k):
    """Всадник на драконьем тигре: грива из золотых пластин, рога, нимб за спиной монаха."""
    k.recolor(jade_glow(0.88))
    H = k.head
    temple_mount(k, 11, 0.17)
    pauldrons(k, (0.09, 0.08, 0.10), "lacquer", "gold", 2, 0.09, lift=0.02, out=0.02)
    halo(k, H["Spine"] + vec(0, 0.32, -0.19), "Spine", 0.16, 12, 0.12)


# ================================================================ Вольное Братство

def cannon(k, at, d, L, r, bone):
    """Пушка: ствол, обручи, жерло, лафет."""
    at, d = vec(*at), unit(d)
    e = at + d * L
    k.rod(at, e, r, "iron", bone, n=9, r2=r * 0.78)
    k.ball(at, r * 1.02, "iron", bone, n=8, m=4)
    k.ball(at - d * r * 1.25, r * 0.34, "brass", bone, n=6, m=3)
    for q in (0.12, 0.45, 0.94):
        k.band(at + d * L * q, d, r * (1 - 0.2 * q), r * (1 - 0.2 * q), r * 0.4, "brass", bone, front=(0, 1, 0), thick=r * 0.2, n=10)
    k.rod(e + d * 0.002, e + d * 0.004, r * 0.55, "ember", bone, n=8)
    k.box(at + d * L * 0.3 - vec(0, r * 1.2, 0), (r * 1.25, r * 0.7, L * 0.34), "wood", bone, front=d)


def lantern(k, at, r, bone):
    at = vec(*at)
    k.ball(at, (r, r * 1.2, r), "ember", bone, n=6, m=4)
    for s in (-1, 1):
        k.band(at + vec(0, s * r * 1.05, 0), (0, 1, 0), r * 0.7, r * 0.7, r * 0.4, "iron", bone, thick=r * 0.3, n=6)
    k.spike(at + vec(0, r * 1.2, 0), at + vec(0, r * 2.2, 0), r * 0.5, "iron", bone, n=5, seg=1)


def pirates_spear_2(k):
    """Головорез: якорная броня, шипованный щит, черепа, раскалённая сабля."""
    k.recolor(lambda h, s, v, c: tint(c * 0.84, ((h < 0.03) & (s > 0.45) & (v > 0.2)).astype(float), "20262e", 0.8))
    k.grow({"Spine": (1.08, 1, 1.05), "RightArm": (1.14, 1, 1.14), "LeftArm": (1.14, 1, 1.14)})
    H = k.head
    pauldrons(k, (0.14, 0.12, 0.15), "iron", "brass", 3, 0.15, lift=0.03, out=0.04, spike="bone")
    # рогатый морской шлем поверх банданы
    hd = H["Head"]
    k.dome(hd + vec(0.0, 0.17, -0.01), (0, 1, -0.12), (0.155, 0.185, 0.175), "iron", "Head", rim="brass", cover=85, n=10)
    for s in (-1, 1):
        b = hd + vec(s * 0.12, 0.22, 0.02)
        k.spike(b, b + vec(s * 0.16, 0.24, 0.03), 0.04, "bone", "Head", bend=(s * 0.08, -0.05, 0), n=6, seg=4)
    c = vec(0.60, 0.84, 0.23)  # щит
    n = unit((0.62, 0, 0.78))
    F = np.cross((0, 1, 0), n)
    for i in range(8):
        a = i * np.pi / 4
        d = F * np.cos(a) + vec(0, np.sin(a), 0)
        k.spike(c + d * 0.16, c + d * 0.31 + n * 0.02, 0.034, "steel", "LeftHand", n=4, seg=2)
    k.spike(c + n * 0.05, c + n * 0.24, 0.05, "steel", "LeftHand", n=6, seg=2)
    k.chain([H["RightArm"] + vec(0.03, 0.10, 0.12), H["Spine"] + vec(0, -0.05, 0.22), H["Hips"] + vec(0.12, 0.10, 0.20)], 0.026, "brass", "Spine")


def pirates_archer_2(k):
    """Капитан-мушкетёр: костяной ворот, эполеты, ствол с жаровней и штыком, фонарь за спиной."""
    k.recolor(lambda h, s, v, c: tint(c * 0.85, ((v < 0.32) & (s < 0.45)).astype(float), "3a1520", 0.75))
    H = k.head
    pauldrons(k, (0.115, 0.09, 0.125), "brass", "iron", 2, 0.12, lift=0.03, out=0.02, spike="bone")
    hd = H["Head"]
    for s in (-1, 1):
        for i in range(3):
            b = hd + vec(s * (0.08 + 0.02 * i), 0.27, -0.02 - 0.04 * i)
            k.spike(b, b + vec(s * 0.10, 0.23 - 0.04 * i, -0.13 - 0.03 * i), 0.034, "crimson", "Head", bend=(s * 0.03, 0.02, 0), n=4, squash=0.4)
    k.ball(hd + vec(0, 0.25, 0.16), (0.035, 0.038, 0.03), "bone", "Head", n=7, m=4)
    a, b = vec(-0.68, 0.73, -0.03), vec(0.66, 1.53, 0.33)
    d = unit(b - a)
    for q in (0.62, 0.74, 0.86):
        k.band(lerp(a, b, q), d, 0.04, 0.04, 0.035, "brass", "RightHand", thick=0.016, n=7)
    m = k.far(d, "RightHand") - d * 0.03
    k.spike(m, m + d * 0.27, 0.034, "steel", "RightHand", n=4, squash=0.5)
    p = H["Spine"] + vec(0.0, 0.0, -0.21)
    k.rod(p, p + vec(0.02, 0.62, -0.08), 0.022, "wood", "Spine")
    lantern(k, p + vec(0.02, 0.55, -0.17), 0.075, "Spine")
    k.rod(p + vec(0.02, 0.62, -0.02), p + vec(0.02, 0.64, -0.19), 0.018, "wood", "Spine")


def crab_shell(k, n, L):
    H = k.head
    for i in range(n):
        q = i / (n - 1)
        for s in (-1, 1):
            b = H["Hips"] + vec(s * lerp(0.30, 0.40, np.sin(np.pi * q)), 0.13, lerp(-0.08, 0.60, q))
            k.spike(b, b + vec(s * L * 0.7, L * 0.8, 0), L * 0.25, "bone", "Hips", n=5, seg=3, bend=(s * 0.02, 0, 0))
    for s, side in ((-1, "Right"), (1, "Left")):
        up, low = "Claw" + side + "Up", "Claw" + side + "Low"
        b = lerp(H[up], H[low], 0.75) + vec(s * 0.07, 0.10, 0)
        k.dome(b, (s * 0.6, 0.8, 0), (0.15, 0.09, 0.16), "iron", up, rim="brass", n=9, m=3)
        k.spike(b + vec(s * 0.03, 0.05, 0), b + vec(s * 0.12, 0.10 + L, 0), 0.05, "bone", up)


def pirates_cavalry_2(k):
    """Боевой краб: стальной панцирь на клешнях, костяные шипы, лёгкая пушка на боку."""
    k.recolor(lambda h, s, v, c: tint(c, ((h < 0.12) & (s > 0.6) & (v > 0.35)).astype(float), "c2401c", 0.6))
    H = k.head
    crab_shell(k, 4, 0.18)
    cannon(k, H["Hips"] + vec(0.32, 0.27, 0.10), (0.05, 0.05, 1), 0.46, 0.075, "Hips")
    pauldrons(k, (0.085, 0.07, 0.09), "iron", "brass", 2, 0.09, lift=0.02, out=0.02, spike="bone")


# ================================================================ Гиганты последних волн: тела из giant_sculpt.py, размеры в стадах

RIDER = ("Spine", "Head", "RightArm", "RightForeArm", "RightHand", "LeftArm", "LeftForeArm", "LeftHand", "RiderLegR", "RiderLegL")


def seat(k, rider, scale, at, share):
    """Сажает всадника обычного бойца на вылепленного зверя: at — место его поясницы."""
    o = Kit(rider, {})
    k.adopt(rider, [b for b in RIDER if b in o.names], "Hips", scale, vec(*at) - o.head["Spine"] * scale, share)


def leaf(k, at, d, L, w, face, mat, bone, thick=0.08):
    """Перо: лист длиной L вдоль d с выпуклым стержнем, face — куда смотрит плоскость. Виден с двух сторон."""
    at, d, n = vec(*at), unit(d), unit(face)
    e = np.cross(d, n)
    P = [at + e * w * x + d * L * y + n * thick * z for x, y, z in
         ((-0.28, 0, 0), (-0.5, 0.5, 0), (-0.32, 0.88, 0), (0.05, 1, 0), (0.42, 0.8, 0), (0.5, 0.4, 0), (0.28, 0, 0), (0, 0, 1), (0, 0.55, 1))]
    UV = [(0, 1), (0, 0.5), (0.2, 0.12), (0.5, 0), (0.8, 0.2), (1, 0.6), (1, 1), (0.5, 1), (0.5, 0.45)]
    T = [(0, 7, 8), (0, 8, 1), (1, 8, 2), (2, 8, 3), (3, 8, 4), (4, 8, 5), (5, 8, 6), (6, 8, 7)]
    k.put(P, UV, T, mat, bone, both=True)


def saddle(k, at, half, mat, rim, y0):
    """Седло: попона, лука, задник и подпруга вокруг брюха."""
    at = vec(*at)
    w, h, d = half
    G = []
    for z in np.linspace(d, -d, 5):
        G.append([at + vec(np.sin(a) * w, np.cos(a) * h - h, z) for a in np.radians(np.linspace(-100, 100, 11))])
    k.sheet(G, mat, "Hips")
    for z in (d, -d):
        for a, b in zip(np.radians(np.linspace(-100, 80, 10)), np.radians(np.linspace(-80, 100, 10))):
            p, q = (at + vec(np.sin(t) * w, np.cos(t) * h - h, z) for t in (a, b))
            k.rod(p, q, 0.09, rim, "Hips", n=5)
    k.box(at + vec(0, 0.22, d * 0.86), (0.42, 0.34, 0.16), rim, "Hips")
    k.box(at + vec(0, 0.32, -d * 0.92), (0.72, 0.52, 0.16), rim, "Hips")


def midnight_cavalry_3(k):
    """Сшитый исполин: железный молот вместо кисти, баки с зелёным огнём на горбу, скобы, болты, ремни и цепи."""
    k.recolor(lambda h, s, v, c: np.where((v > 0.9)[..., None], c, lerp(c.mean(2, keepdims=True), c, 0.80) * 0.88))  # мертвеннее; глаза и клыки не гасим
    H = k.head
    # молот пришит к культе: обойма, заклёпки, било с шипами
    fore, hand = H["RightForeArm"], H["RightHand"]
    d = unit(hand - fore)
    for q, r in ((0.55, 0.74), (0.88, 0.64)):
        c = lerp(fore, hand, q)
        k.band(c, d, r, r, 0.34, "iron", "RightForeArm", thick=0.13, n=10)
        for a in np.arange(6) * np.pi / 3:
            k.ball(c + vec(np.cos(a) * (r + 0.12), 0, np.sin(a) * (r + 0.12)), 0.10, "copper", "RightForeArm", n=5, m=3)
    m = hand + vec(0, -1.35, 0.15)
    k.rod(hand + vec(0, 0.35, -0.05), m, 0.42, "iron", "RightHand", n=8)
    k.box(m, (0.92, 0.72, 1.35), "iron", "RightHand", taper=0.9)
    for z in (-1.05, 1.05):
        k.box(m + vec(0, -0.05, z), (0.99, 0.80, 0.16), "copper", "RightHand", taper=0.93)
    for x in (-0.45, 0.45):
        for y in (-0.32, 0.30):
            for z in (-1, 1):
                b = m + vec(x, y, z * 1.25)
                k.spike(b, b + vec(x * 0.3, y * 0.3, z * 0.62), 0.20, "steel", "RightHand", n=5, seg=2)
    k.spike(m + vec(-0.8, 0, 0), m + vec(-1.3, 0.0, 0), 0.30, "steel", "RightHand", n=5, seg=2)
    # наплечник с рогами на живом плече, скобы на шве второго
    a = H["RightArm"] + vec(-0.35, 0.45, 0)
    k.dome(a, (-0.75, 0.75, 0), (1.18, 0.78, 1.22), "iron", "RightArm", rim="copper", n=11)
    for f, L in ((-0.72, 1.0), (0.0, 1.5), (0.72, 1.1)):
        b = a + vec(-0.42, 0.55, f)
        k.spike(b, b + vec(-L * 0.62, L * 0.85, f * 0.5), 0.27, "bone", "RightArm", bend=(-0.14, -0.05, 0), n=6, seg=4)
    for i in range(4):
        t = np.radians(-60 + 40 * i)
        c = k.near(H["LeftArm"] + vec(0.25, np.cos(t) * 1.6, np.sin(t) * 1.6), "LeftArm")
        k.rod(c + vec(-0.32, 0.06, 0), c + vec(0.32, -0.10, 0), 0.085, "steel", "LeftArm", n=5)
    # браслет с обрывком цепи на когтистой лапе
    c = lerp(H["LeftForeArm"], H["LeftHand"], 0.72)
    k.band(c, H["LeftHand"] - H["LeftForeArm"], 0.66, 0.66, 0.42, "iron", "LeftForeArm", thick=0.13, n=10)
    k.chain([c + vec(0.70, -0.05, -0.1), c + vec(0.95, -0.75, -0.2), c + vec(0.85, -1.45, -0.1)], 0.13, "iron", "LeftForeArm")
    # баки на горбу
    for s, L in ((-1, 2.35), (1, 1.95)):
        b = H["Spine"] + vec(s * 0.85, 2.85, -1.45)
        t = b + vec(s * 0.35, L, -0.45)
        k.rod(b, t, 0.42, "glow", "Spine", n=9)
        for q in (0.0, 0.5, 1.0):
            k.band(lerp(b, t, q), t - b, 0.44, 0.44, 0.22, "copper", "Spine", thick=0.09, n=9)
        k.dome(t, t - b, (0.44, 0.34, 0.44), "iron", "Spine", n=9, m=3)
        k.spike(t + unit(t - b) * 0.25, t + unit(t - b) * 0.85, 0.12, "copper", "Spine", n=5, seg=1)
        k.chain([b + vec(0, 0.1, 0.35), b + vec(s * 0.2, 0.1, 0.9), H["Spine"] + vec(s * 1.35, 2.35, 0.35)], 0.11, "copper", "Spine")
    k.box(H["Spine"] + vec(0, 2.25, -1.75), (1.25, 0.55, 0.42), "iron", "Spine")
    # перевязь через грудь, пояс с пряжкой-черепом
    for q in np.linspace(0, 1, 9):
        p = lerp(vec(1.75, 2.75, 0.55), vec(-1.55, -0.65, 1.05), q)
        n = k.near((p[0], p[1], 4.0), "Spine")
        n = k.P[(np.abs(k.P[:, 0] - p[0]) < 0.35) & (np.abs(k.P[:, 1] - p[1]) < 0.35) & (k.dom("Spine") > 0.5)]
        z = n[:, 2].max() if len(n) else 1.5
        k.box(vec(p[0], p[1], z + 0.02), (0.30, 0.27, 0.10), "leather", "Spine", axis=unit(vec(3.3, 3.4, 0)))
        if round(q * 8) % 2:
            k.ball((p[0], p[1], z + 0.12), 0.11, "steel", "Spine", n=6, m=3)
    k.band(vec(0, -1.40, -0.05), (0, 1, 0), 1.86, 1.52, 0.46, "leather", "Hips", thick=0.14, n=14)
    b = vec(0, -1.40, 1.62)
    k.ball(b, (0.36, 0.38, 0.26), "bone", "Hips", n=9, m=5)
    k.box(b + vec(0, -0.36, 0.05), (0.21, 0.15, 0.14), "bone", "Hips")
    for x in (-0.14, 0.14):
        k.ball(b + vec(x, 0.0, 0.21), (0.095, 0.11, 0.06), "glow", "Hips", n=6, m=3)
    # болты в висках и железная заплата на темени
    hd = vec(-0.35, 3.65, 1.35)
    for s in (-1, 1):
        k.rod(hd + vec(s * 0.80, 0.35, -0.05), hd + vec(s * 1.30, 0.45, -0.05), 0.13, "steel", "Head", n=6)
        k.rod(hd + vec(s * 1.25, 0.44, -0.05), hd + vec(s * 1.40, 0.47, -0.05), 0.24, "copper", "Head", n=6)
    k.dome(hd + vec(0.28, 0.62, 0.1), (0.35, 0.9, 0.2), (0.62, 0.42, 0.62), "iron", "Head", rim="copper", cover=85, n=9, m=3)
    for s, side in ((-1, "Right"), (1, "Left")):
        k.band(vec(s * 1.27, -3.55, 0.0), (0, 1, 0), 0.80, 0.80, 0.42, "iron", side + "Leg", thick=0.12, n=10)


def temple_cavalry_3(k):
    """Всадник на драконе: нефритовые крылья с золотыми костями, оленьи рога, гребень, золотые наплечники и копьё ци."""
    seat(k, k.rider, 5.0, (0, 1.42, -0.05), 0.30)
    H = k.head
    saddle(k, (0, 1.42, -0.15), (1.42, 1.15, 0.95), "cloth", "gold", 0)
    # рога и усы
    for s in (-1, 1):
        b = vec(s * 0.42, 3.38, 3.95)
        t = b + vec(s * 0.95, 1.75, -1.55)
        k.spike(b, t, 0.20, "gold", "MountHead", bend=(s * 0.30, 0.10, -0.15), n=6, seg=6)
        for q, L in ((0.35, 0.75), (0.62, 0.60)):
            c = lerp(b, t, q) + vec(s * 0.30, 0.10, -0.15) * 4 * q * (1 - q)
            k.spike(c, c + vec(s * L * 0.55, L * 0.75, L * 0.45), 0.12, "gold", "MountHead", n=5, seg=3)
        w = [vec(s * 0.45, 2.95, 5.85), vec(s * 1.15, 3.05, 5.75), vec(s * 1.75, 2.55, 5.25), vec(s * 2.05, 1.85, 4.75), vec(s * 2.35, 1.75, 4.15)]
        for i in range(4):
            r = 0.10 - 0.02 * i
            k.rod(w[i], w[i + 1], r, "gold", "MountHead", n=5, r2=r - 0.02)
    # золотой налобник с нефритом
    k.box((0, 3.42, 4.72), (0.30, 0.08, 0.42), "gold", "MountHead", axis=(0, 1, 0.25))
    k.ball((0, 3.52, 4.70), (0.17, 0.12, 0.25), "glow", "MountHead", n=7, m=4)
    # гребень по крупу и хвосту
    for i, (y, z, L, bone) in enumerate(((1.10, -1.45, 0.95, "Hips"), (1.12, -2.05, 0.85, "Hips"), (0.78, -2.75, 0.75, "Tail"), (0.42, -3.35, 0.62, "Tail"), (0.42, -4.0, 0.5, "Tail"))):
        k.spike((0, y - 0.1, z), (0, y + L, z - L * 0.75), 0.27, "gold" if i % 2 else "glow", bone, n=4, seg=2, squash=1.3)
    # крылья: плечо, локоть, три пальца, перепонка между ними
    for s, side in ((-1, "Right"), (1, "Left")):
        w = "Wing" + side
        root, elbow = H[w], vec(s * 2.25, 3.85, -1.45)
        tips = [vec(s * 3.45, 6.55, -1.75), vec(s * 4.30, 4.95, -2.65), vec(s * 4.10, 2.85, -3.45), vec(s * 2.65, 1.25, -3.75)]
        k.rod(root - vec(s * 0.3, 0.3, 0), elbow, 0.30, "gold", w, n=7, r2=0.20)
        k.ball(elbow, 0.27, "gold", w, n=7, m=4)
        k.spike(elbow, elbow + vec(s * 0.10, 0.85, 0.55), 0.20, "bone", w, n=5, seg=3)
        for i, t in enumerate(tips):
            k.spike(elbow, t + unit(t - elbow) * 0.35, 0.17 - 0.02 * i, "gold", w, bend=vec(s * 0.10, 0.22, 0), n=5, seg=4)
        edge = tips + [root + vec(s * 0.15, -0.1, -1.35)]
        for a, b in zip(edge, edge[1:]):
            G = []
            for r in np.linspace(0.06, 1, 5):
                row = []
                for q in np.linspace(0, 1, 5):
                    p = lerp(elbow, lerp(a, b, q), r * (1 - 0.20 * np.sin(np.pi * q) * r))
                    row.append(p + vec(s * 0.10, 0.22, 0) * 4 * r * (1 - r) + vec(0, 0, -0.28 * np.sin(np.pi * q) * r))
                G.append(row)
            k.sheet(G, "membrane", w)
        # пластины на плечах и обручи на лапах
        b = H["Front" + side + "Up"] + vec(s * 0.42, 0.15, 0.05)
        k.dome(b, (s, 0.45, 0.2), (0.78, 0.42, 0.82), "gold", "Front" + side + "Up", rim="jade", n=10, m=3)
        k.spike(b + vec(s * 0.28, 0.15, 0), b + vec(s * 1.05, 0.85, 0), 0.24, "gold", "Front" + side + "Up", n=5)
        k.band((s * 1.43, -2.85, 1.70), (0, 1, -0.2), 0.50, 0.50, 0.42, "gold", "Front" + side + "Low", thick=0.12, n=10)
        k.band((s * 1.39, -3.05, -2.03), (0, 1, -0.4), 0.44, 0.44, 0.36, "gold", "Back" + side + "Low", thick=0.12, n=10)
    # монах: наплечники, нимб, копьё ци
    pauldrons(k, (0.55, 0.5, 0.6), "lacquer", "gold", 3, 0.75, lift=0.15, out=0.15, spike="glow")
    halo(k, H["Spine"] + vec(0, 1.95, -1.10), "Spine", 1.05, 16, 0.85)
    t = k.far((0, 1, 0), "RightHand") - vec(0, 1.0, 0)
    k.spike(t, t + vec(-0.08, 2.0, 0.0), 0.36, "glow", "RightHand", n=4, squash=0.5)


def pirates_cavalry_3(k):
    """Капитан на боевом попугае: крылья вразлёт, хохолок, стальной клюв и шпоры, седло с пушками и чёрным флагом."""
    seat(k, k.rider, 5.3, (0, 1.62, -0.75), 0.30)
    H = k.head
    saddle(k, (0, 1.58, -0.70), (1.60, 1.30, 0.95), "cloth", "brass", 0)
    for s, side in ((-1, "Right"), (1, "Left")):
        w, tip = "Wing" + side, "Wing" + side + "Tip"
        a, b = H[w], H[tip]
        c = b + vec(s * 0.75, 1.15, -0.1)
        back, out = vec(s * 0.58, -0.02, -0.80), vec(s * 0.56, 1.0, -0.25)
        face = np.cross(unit(b - a), unit(back)) * s
        k.rod(a - (b - a) * 0.15, b, 0.42, "red", w, n=7, r2=0.30)
        k.rod(b, c, 0.30, "red", tip, n=7, r2=0.14)
        # маховые синие, над ними жёлтые и красные кроющие
        for i in range(6):
            q = i / 5
            leaf(k, lerp(a, b, 0.12 + 0.88 * q), lerp(back, back * 0.8 + out * 0.35, q), 2.75 + 0.35 * q, 0.80, face, "blue", w)
        for i in range(6):
            q = i / 5
            leaf(k, lerp(b, c, q), lerp(back * 0.75 + out * 0.45, out, q ** 0.8), 2.75 - 0.45 * q, 0.72, face, "blue" if i % 2 else "navy", tip)
        for i in range(5):
            q = i / 4
            for sgn in (1, -1):
                leaf(k, lerp(a, b, 0.08 + 0.92 * q) + unit(face) * 0.13 * sgn, lerp(back, back * 0.8 + out * 0.35, q), 1.75, 0.85, face, "yellow", w)
                leaf(k, lerp(a, b, 0.05 + 0.92 * q) + unit(face) * 0.24 * sgn, lerp(back, back * 0.8 + out * 0.35, q), 0.98, 0.85, face, "red", w)
        for i in range(4):
            q = i / 3
            for sgn in (1, -1):
                leaf(k, lerp(b, c, q) + unit(face) * 0.12 * sgn, lerp(back * 0.75 + out * 0.45, out, q), 1.35 - 0.25 * q, 0.70, face, "yellow", tip)
        # стальные поножи со шпорами
        L = "Leg" + side + "Low"
        k.band((s * 1.12, -3.15, -0.22), (0, 1, 0.2), 0.42, 0.42, 1.0, "iron", L, thick=0.10, n=9)
        for y in (-2.85, -3.4):
            k.spike((s * 1.12, y, 0.15), (s * 1.12, y + 0.25, 1.0), 0.17, "steel", L, n=5, seg=2)
        k.spike((s * 1.12, -3.0, -0.6), (s * 1.12, -2.75, -1.45), 0.18, "steel", L, n=5, seg=3)
        cannon(k, (s * 1.55, 0.55, -1.75), (s * 0.12, 0.10, 1), 1.9, 0.33, "Hips")
        lantern(k, (s * 1.0, 1.35, -2.25), 0.24, "Hips")
    # хвост веером
    for i, x in enumerate((-0.62, 0.62, -0.42, 0.42, -0.2, 0.2, 0)):
        L = 2.6 + 0.42 * i
        leaf(k, (x * 0.55, 0.15 + 0.03 * i, -2.3), (x * 0.55, 0.12 - 0.03 * i, -1), L, 0.72, (0, 1, 0.1), ("blue", "blue", "yellow", "yellow", "red", "red", "red")[i], "Tail", thick=0.07)
    # хохолок
    for i in range(5):
        for s in ((-1, 1) if i else (0,)):
            b = vec(s * 0.16 * i, 3.32 - 0.05 * i, 2.55 - 0.18 * i)
            leaf(k, b, (s * 0.16 * i, 1.0, -0.75 - 0.12 * i), 1.75 - 0.18 * i, 0.42, (1, 0, 0.25 * s), "yellow" if i % 2 else "red", "MountHead", thick=0.06)
    # стальная накладка на клюв и ошейник с шипами
    k.dome((0, 3.02, 3.52), (0, 0.75, 0.65), (0.50, 0.24, 0.66), "iron", "MountHead", rim="brass", cover=80, n=9, m=3)
    k.spike((0, 3.12, 3.62), (0, 3.85, 4.15), 0.19, "steel", "MountHead", n=5, seg=3)
    c, d = vec(0, 1.35, 1.62), unit((0, 0.75, 0.62))
    k.band(c, d, 1.16, 1.16, 0.42, "leather", "Neck", thick=0.14, n=14)
    F = np.cross(d, (1, 0, 0))
    for i in range(9):
        a = np.radians(-100 + 25 * i)
        r = vec(1, 0, 0) * np.sin(a) - F * np.cos(a) * np.sign(F[2]) * -1
        k.spike(c + r * 1.2, c + r * 1.85, 0.17, "steel", "Neck", n=5, seg=2)
    # чёрный флаг с черепом за спиной
    b = vec(0.0, 1.7, -1.95)
    t = b + vec(0, 4.6, -0.55)
    k.rod(b, t, 0.11, "wood", "Hips", n=6, r2=0.07)
    k.spike(t, t + vec(0, 0.55, -0.05), 0.15, "brass", "Hips", n=5, seg=1)
    G = []
    for i in range(5):
        q = i / 4
        G.append([lerp(t, b, 0.03 + 0.40 * q) + vec(0.10 * np.sin(j * 1.3 + q), -0.10 * j * q - 0.18 * (j % 2) * (i == 4), -0.42 * j) for j in range(6)])
    k.sheet(G, "sail", "Hips")
    c = lerp(t, b, 0.21) + vec(0.05, -0.08, -1.0)
    k.ball(c, (0.16, 0.40, 0.40), "bone", "Hips", n=8, m=5)
    k.box(c + vec(0, -0.42, 0), (0.12, 0.17, 0.24), "bone", "Hips")
    pauldrons(k, (0.5, 0.42, 0.53), "brass", "iron", 2, 0.6, lift=0.1, out=0.1, spike="bone")


MIDNIGHT = {"iron": ("metal", "4b5160"), "steel": ("metal", "9aa3b2"), "copper": ("metal", "b8723a"), "bone": ("bone", "d9cdaa"),
            "glow": ("glow", "5dff8e"), "ice": ("glow", "8ff5ea"), "leather": ("wood", "4a3326")}
KINGDOM = {"steel": ("metal", "8d97a8"), "black": ("metal", "363c4a"), "gold": ("metal", "d9a032"), "feather": ("cloth", "efe9da"),
           "crest": ("cloth", "a81f2b"), "cloth": ("cloth", "8a1c26"), "bone": ("bone", "d9cdaa"), "glow": ("glow", "ffb53a")}
TEMPLE = {"gold": ("metal", "d8a23c"), "lacquer": ("metal", "a32a26"), "jade": ("metal", "3f9c80"), "glow": ("glow", "5dffcb"),
          "bone": ("bone", "efe6cc"), "cloth": ("cloth", "8f2a24"), "membrane": ("cloth", "2fa88c")}
PIRATES = {"iron": ("metal", "474d58"), "steel": ("metal", "9aa3b2"), "brass": ("metal", "c9923a"), "bone": ("bone", "e0d3ae"),
           "wood": ("wood", "6e4a2c"), "sail": ("cloth", "23232b"), "crimson": ("cloth", "a3202c"), "ember": ("glow", "ff9a2e")}
PARROT = {n: PIRATES[n] for n in ("iron", "steel", "brass", "bone", "wood", "sail", "ember")}
PARROT.update(leather=("wood", "4a3326"), cloth=("cloth", "2b2f45"), red=("cloth", "cf2a22"), yellow=("cloth", "f0b429"), blue=("cloth", "2468cc"),
              navy=("cloth", "18407f"))

# имя: (материалы, рецепт, рост тела в игре при ранге I или имя тела из giant_sculpt.py: оно уже в стадах)
UNITS = {
    "Midnight_Spear_2": (MIDNIGHT, midnight_spear_2, 6.4),
    "Midnight_Archer_2": (MIDNIGHT, midnight_archer_2, 6.4),
    "Midnight_Cavalry_2": (MIDNIGHT, midnight_cavalry_2, 8.0),
    "Midnight_Cavalry_3": (MIDNIGHT, midnight_cavalry_3, "stitched"),
    "Kingdom_Spear_2": (KINGDOM, kingdom_spear_2, 6.7),
    "Kingdom_Archer_2": (KINGDOM, kingdom_archer_2, 6.5),
    "Kingdom_Cavalry": ({"plate": ("metal", "8c8b86")}, kingdom_cavalry, None),  # рост как у всех обычных бойцов, в список не пишется
    "Kingdom_Cavalry_2": (KINGDOM, kingdom_cavalry_2, 8.4),
    "Kingdom_Cavalry_3": (KINGDOM, kingdom_cavalry_3, 9.8),
    "Temple_Spear_2": (TEMPLE, temple_spear_2, 7.0),
    "Temple_Archer_2": (TEMPLE, temple_archer_2, 6.4),
    "Temple_Cavalry_2": (TEMPLE, temple_cavalry_2, 8.4),
    "Temple_Cavalry_3": (TEMPLE, temple_cavalry_3, "dragon"),
    "Pirates_Spear_2": (PIRATES, pirates_spear_2, 6.5),
    "Pirates_Archer_2": (PIRATES, pirates_archer_2, 6.5),
    "Pirates_Cavalry_2": (PIRATES, pirates_cavalry_2, 7.8),
    "Pirates_Cavalry_3": (PARROT, pirates_cavalry_3, "parrot"),
}


# вылепленные тела чуть крупнее, чем лепились
GROW = {"Midnight_Cavalry_3": 1.05, "Temple_Cavalry_3": 1.04}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--rigs", required=True)
    ap.add_argument("--units", required=True, help="для бойцов без скелета (банши)")
    ap.add_argument("--out", required=True)
    ap.add_argument("--only", default="")
    ap.add_argument("--cache", default="/tmp/giant_sculpt", help="вылепленные тела гигантов: лепка идёт минуту-две, поэтому хранится")
    ap.add_argument("--rough", type=float, default=1.0, help="крупнее воксель: быстрый черновик")
    a = ap.parse_args()
    path = os.path.join(HERE, "elite.json")
    items = {i["name"]: i for i in json.load(open(path, encoding="utf8"))["items"]} if os.path.exists(path) else {}
    for name, (mats, fn, size) in UNITS.items():
        if a.only and not any(name.startswith(o) for o in a.only.split(",")):
            continue
        base = "_".join(name.split("_")[:2])
        src = os.path.join(a.rigs, base, "model.glb")
        if not os.path.exists(src):
            src = os.path.join(a.units, base, "model.glb")
        own = isinstance(size, str)
        k = Kit(sculpt(size, a.cache, rough=a.rough) if own else src, mats, seed=len(name))
        k.rider = src
        fn(k)
        k.save(os.path.join(a.out, name, "model.glb"))
        body = np.ptp(k.P[:, 1])
        items[name] = {"name": name}
        if size:
            items[name]["height"] = round(k.height() * GROW.get(name, 1) if own else size * k.height() / body, 2)
        print("%-20s %5d треугольников, рост %s" % (name, k.tris(), items[name].get("height", "обычный")))
    with open(path, "w", encoding="utf8") as f:
        json.dump({"comment": "Элита и гиганты поздних волн: делает elite_units.py из обычных бойцов. height — рост с рогами и шипами, стады",
                   "items": [items[n] for n in UNITS if n in items]}, f, ensure_ascii=False, indent=1)


if __name__ == "__main__":
    main()
