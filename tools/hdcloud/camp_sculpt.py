"""Лепит кодом обстановку лесных лагерей: стог с вилами, логово, рунные камни, котёл (без Meshy и без кредитов).

    python3 tools/hdcloud/camp_sculpt.py --out ПАПКА [--sheet out.png] [--only Camp_Menhir,...] [--size 512]
    python3 tools/hdcloud/hdcloud.py upload tools/hdcloud/camps.json --out ПАПКА      # в Roblox и HDAssets.lua

Размеры в стадах, земля в нуле (низ модели уходит под неё, чтобы на склоне не было щели), перед -Z.
Расставляет предметы src/server/Visuals/Camps.lua, круг древних камней — Landmarks.lua. Габариты пишутся
в src/shared/CampShapes.lua.
"""
import argparse, multiprocessing, os

import numpy as np

from bones_sculpt import bone, skull, view
from bones_sculpt import BONE, DBONE, HOLE
from creep_sculpt import ROOT, Sculpt, bake, cells, cone, ell, mix, noise, rbox, rot, step, stone, torus, tufts
from weapon_sculpt import write_glb

ST, ST2, ST3 = "8B8A9C", "B0A59C", "646278"  # те же камни и мох, что у голема
MOSS, MOSS2 = "5C9E32", "A2DC46"
HAY, HAY2, HAYD = "E8B93E", "F6D870", "A8742A"
WOOD, WOOD2, ROPE = "9A6236", "7A4A28", "C9A066"
IRON, STEW, APPLE, LEAF = "4A4A58", "8FD63A", "D8402E", "5F9A34"
CRYS, CRYS2, DARK = "56D8F0", "9CF2FF", "1C1826"
GLOW = "A8FBFF"

# руны: отрезки (x1, y1, x2, y2) в клетке примерно от -1 до 1
RUNES = {
    "eye": [(0, 1, .7, 0), (.7, 0, 0, -1), (0, -1, -.7, 0), (-.7, 0, 0, 1), (0, .4, 0, -.4)],
    "peak": [(0, 1, .75, -.35), (.75, -.35, -.75, -.35), (-.75, -.35, 0, 1), (-.5, -.95, .5, -.95)],
    "bolt": [(-.5, 1, -.5, -1), (-.5, 1, .55, .35), (.55, .35, -.5, -.2), (-.5, -.2, .6, -1)],
    "hand": [(0, 1, 0, -1), (-.6, .7, -.6, -.1), (.6, .7, .6, -.1), (-.6, -.1, 0, -.6), (.6, -.1, 0, -.6)],
}


def camp(tris, voxel, runes=(), light=0.2, hay=None, foot=1.0):
    """runes — (имя, x, y, полуразмер, "z" или "back", z грани); foot — моховая кайма у земли (0 — без неё)."""
    m = Sculpt({"Body": (0, 0, 0)}, -2.2, voxel, tris, top_light=light)

    def paint(P, N, col, idx):
        x, y, z = P.T
        rock, moss, straw = m.of(idx, ST, ST2, ST3), m.of(idx, MOSS, MOSS2), m.of(idx, HAY, HAY2, HAYD)
        wood, crys, iron = m.of(idx, WOOD, WOOD2), m.of(idx, CRYS, CRYS2), m.of(idx, IRON)
        tone = np.ones(len(P), np.float32)
        if rock.any():
            _, leaf, h = cells(P, (3.4,) * 3, 2)
            top = (N[:, 1] + 0.30 * noise(P, (1.7,) * 3, 4) + 0.35 * (h[:, 0] - 0.5) > 1.0) & rock & (y > 0.5)
            low = rock & (y < 0.32 * foot + 0.35 * noise(P, (1.9,) * 3, 7) + 0.3 * (h[:, 0] - 0.5) - 9 * (foot == 0))
            green = top | low | moss
            col = mix(col, MOSS, top | low)
            col = mix(col, "8CCB3C", green * (h[:, 1] > 0.75) * 0.7)
            col = mix(col, "468A2A", green * (h[:, 1] < 0.28) * 0.6)
            tone = np.where(green, 1.10 - 0.42 * step(0.25, 0.75, leaf), stone(P, N, 0.85, 2))
            tone = np.where(green | rock, tone, 1)
        if straw.any():
            t, i = tufts(np.arctan2(x, z) / (2 * np.pi) + 0.5, -y + 0.25 * np.hypot(x, z), hay or 24, 0.62, 3, 1.1, 4.0)
            tone = np.where(straw, 1 + (t - 1) * 1.15, tone)
            col = mix(col, HAYD, straw * step(0.70, 0.86, i) * 0.55)
            col = mix(col, "FFE994", straw * step(0.30, 0.16, i) * 0.55)
        if wood.any():
            gr = noise(P, (7, 1.6, 7), 7) * (np.abs(N[:, 1]) < 0.9) + noise(P, (1.4, 7, 7), 3) * 0.4
            tone = np.where(wood, 1 - 0.34 * step(0.35, 0.45, gr) + 0.16 * step(-0.45, -0.55, gr), tone)
        if crys.any():
            _, _, hc = cells(P, (1.5, 0.7, 1.5), 8)
            tone = np.where(crys, 0.70 + 0.55 * hc[:, 0] + 0.25 * step(0.5, 3.5, y), tone)
        if iron.any():
            b, _, hi = cells(P, (2.2,) * 3, 5)
            tone = np.where(iron, 1 + 0.4 * (hi[:, 0] - 0.5) + 0.25 * (1 - step(0.02, 0.07, b)), tone)
        bones = m.of(idx, BONE, DBONE)
        tone = np.where(bones, 1 + 0.12 * noise(P, (6, 3, 6), 2) - 0.35 * (np.abs(noise(P, (2.2, 2.2, 2.2), 9)) < 0.03), tone)
        stew = m.of(idx, STEW)
        if stew.any():
            _, c1, hs = cells(P, (2.4,) * 3, 4)
            tone = np.where(stew, 1.0 + 0.35 * (1 - step(0.15, 0.3, c1)) - 0.25 * (np.abs(c1 - 0.36) < 0.05), tone)
        # руны: вырезаны в камне (тёмный край), внутри светятся, вокруг голубой отсвет
        for name, cx, cy, s, axis, face in runes:
            u = cx - x  # зритель смотрит в лицо, ему +X слева
            thin = min(1.0, 0.35 + 0.8 * s)
            w = y - cy
            on = (np.abs(z - face) < 0.55) & (N[:, 2] * (-1 if axis == "z" else 1) > 0.45)
            d = np.full(len(P), 9.0, np.float32)
            for x1, y1, x2, y2 in RUNES[name]:
                a = np.array((x1, y1)) * s
                e = np.array((x2, y2)) * s - a
                t = np.clip(((u - a[0]) * e[0] + (w - a[1]) * e[1]) / (e @ e), 0, 1)
                d = np.minimum(d, np.hypot(u - a[0] - t * e[0], w - a[1] - t * e[1]))
            d = d / thin
            col = mix(col, "35B8D8", on * np.exp(-np.maximum(d - 0.1, 0) / 0.30) * 0.60)
            edge, core = 1 - step(0.165, 0.19, d), 1 - step(0.095, 0.115, d)
            col = mix(col, "14384E", on * edge)
            col = mix(col, GLOW, on * core)
            tone = np.where(on & (d < 0.19), 1 + 0.12 * core, tone)
        m.crisp = tone
        return col
    m.paint = paint
    return m


def fork(m, tip, end, flat=(1, 0, 0)):
    """Вилы: tip — острие среднего зуба, end — конец черенка."""
    tip, end = np.array(tip, float), np.array(end, float)
    d = (end - tip) / np.linalg.norm(end - tip)
    side = np.array(flat, float)
    side = side - d * (side @ d)
    side /= np.linalg.norm(side)
    neck = tip + d * 1.35
    m.add(cone(neck - d * 0.1, end, 0.115, 0.13), "Body", WOOD, 0.0, 0.01)
    m.add(cone(neck - d * 0.12, neck + d * 0.35, 0.17, 0.15), "Body", IRON, 0.0, 0.01)
    m.add(cone(neck - side * 0.48, neck + side * 0.48, 0.10, 0.10), "Body", IRON, 0.02, 0.01)
    for k in (-1, 0, 1):
        a = neck + side * 0.46 * k
        m.add(cone(a, a - d * 1.3, 0.095, 0.05), "Body", IRON, 0.02, 0.01)


def straws(m, n, r0, y0, r1, y1, w, seed, col=HAY):
    """Пучки соломы, свисающие по кругу."""
    for i in range(n):
        a = 2 * np.pi * (i + 0.35 * np.sin(i * 7.3 + seed)) / n
        c, s = np.cos(a), np.sin(a)
        q = 1 + 0.10 * np.sin(i * 3.1 + seed)
        m.add(cone((c * r0, y0, s * r0), (c * r1 * q, y1 * q, s * r1 * q), w, 0.04), "Body", (HAY, HAY2, HAYD)[(i * 7 + seed) % 3] if col is None else col, 0.10, 0.04)


def haystack():
    m = camp(3200, 0.062, hay=30)
    m.add(ell((0, 1.5, 0), (2.75, 2.5, 2.65)), "Body", HAY, 0.3)
    m.add(cone((0, 2.4, 0), (0, 5.0, 0), 2.05, 0.35), "Body", HAY, 0.6)
    m.add(ell((0, 0.2, 0), (3.1, 0.9, 3.0)), "Body", HAYD, 0.5, 0.1)
    straws(m, 13, 2.35, 1.3, 3.15, 0.05, 0.42, 1, None)
    straws(m, 11, 1.95, 2.9, 2.75, 1.75, 0.40, 4, None)
    straws(m, 8, 1.05, 4.2, 1.75, 3.15, 0.36, 2, None)
    m.add(cone((0, 4.6, 0), (0.15, 6.3, 0.1), 0.17, 0.12), "Body", WOOD2, 0.0, 0.01)
    m.add(torus((0, 3.45, 0), 1.62, 1.60, 0.11, 1.0), "Body", ROPE, 0.0, 0.01)
    # вилы воткнуты в бок стога, вторые — сверху наискось
    fork(m, (-0.95, 1.65, -2.15), (-2.5, 4.9, -4.3), (1, 0, 0.3))
    fork(m, (1.55, 2.75, -0.9), (4.0, 5.6, -1.7), (0, 0.3, 1))
    return m


def haypile():
    m = camp(2000, 0.05, hay=20)
    m.add(ell((0, 0.05, 0), (2.1, 0.95, 1.9)), "Body", HAY, 0.3)
    straws(m, 12, 1.4, 0.65, 2.45, -0.02, 0.32, 3, None)
    straws(m, 7, 0.4, 1.0, 1.35, 0.55, 0.28, 5, None)
    fork(m, (0.25, 0.25, -0.15), (0.75, 5.2, 0.35), (1, 0, 0.2))
    for x, z, r in ((-1.75, -1.35, 0.42), (-1.05, -1.95, 0.36), (1.9, -1.1, 0.4)):  # яблоки
        m.add(ell((x, r * 0.75, z), (r, r * 0.92, r)), "Body", APPLE, 0.0, 0.01)
        m.add(cone((x, r * 1.55, z), (x + 0.08, r * 2.1, z), 0.05, 0.04), "Body", WOOD2, 0.0, 0.01)
    return m


def trough():
    m = camp(2800, 0.045)
    for s in (-1, 1):
        m.add(rbox((0, 0.95, s * 0.80), (2.35, 0.62, 0.13), 0.06, rot(s * 14, 0, 0)), "Body", WOOD, 0.0, 0.01)
        m.add(rbox((s * 2.2, 0.95, 0), (0.13, 0.60, 0.72), 0.06), "Body", WOOD2, 0.0, 0.01)
        for z in (-1, 1):
            m.add(rbox((s * 1.75, 0.62, z * 0.72), (0.16, 0.95, 0.16), 0.05, rot(z * -16, 0, 0)), "Body", WOOD2, 0.0, 0.01)
        m.add(rbox((s * 1.2, 0.98, -0.95), (0.12, 0.60, 0.05), 0.03, rot(-14, 0, 0)), "Body", IRON, 0.0, 0.01)
    m.add(rbox((0, 0.62, 0), (2.2, 0.28, 0.66), 0.08), "Body", WOOD2, 0.0, 0.01)
    m.add(ell((0, 1.05, 0), (2.05, 0.38, 0.60)), "Body", HAY, 0.05, 0.02)
    for i, (x, z) in enumerate(((-1.45, -0.1), (-0.8, 0.2), (-0.25, -0.2), (0.45, 0.15), (1.0, -0.15), (1.55, 0.15))):
        m.add(ell((x, 1.45, z), (0.35, 0.33, 0.35)), "Body", APPLE if i % 3 else LEAF, 0.0, 0.01)
    return m


def den():
    m = camp(4600, 0.07)
    # валуны дугой, сверху плита, внутри темнота
    for s in (-1, 1):
        m.add(rbox((s * 3.0, 1.4, -0.9), (1.05, 1.9, 1.2), 0.3, rot(4, s * 18, s * 9)), "Body", ST2 if s > 0 else ST, 0.05)
        m.add(rbox((s * 3.2, 1.3, 1.3), (1.3, 1.9, 1.4), 0.35, rot(-5, s * -14, s * 6)), "Body", ST, 0.05)
        m.add(rbox((s * 4.3, 0.45, -1.4), (0.7, 0.75, 0.75), 0.2, rot(10, s * 30, s * 14)), "Body", ST3, 0.03)
    m.add(rbox((0.2, 3.85, -0.5), (3.6, 0.72, 1.8), 0.25, rot(-6, 4, 3)), "Body", ST2, 0.05)
    m.add(rbox((-0.3, 4.55, 0.7), (2.3, 0.75, 1.5), 0.3, rot(8, -10, -4)), "Body", ST, 0.05)
    m.add(rbox((0, 1.6, 2.3), (2.8, 2.2, 0.8), 0.35, rot(-8, 0, 0)), "Body", ST3, 0.08)
    m.add(ell((0, 1.4, 1.2), (2.5, 2.4, 1.4)), "Body", DARK, 0.0, 0.01)
    m.add(ell((0.9, 5.2, 0.6), (1.5, 0.35, 1.0)), "Body", MOSS, 0.1, 0.04)
    # подстилка и кости у входа
    straws(m, 9, 0.8, 0.35, 1.9, 0.0, 0.30, 2, HAYD)
    bone(m, (-1.5, 0.2, -2.7), (0.1, 0.25, -3.1), 0.13)
    bone(m, (0.7, 0.2, -2.6), (1.9, 0.2, -3.3), 0.13)
    skull(m, (1.15, 0.62, -2.35), 0.62)
    return m


def bones():
    m = camp(2400, 0.05)
    # грудная клетка, наполовину в земле
    pts = [(-2.2, 0.75, 0.3), (-1.2, 1.15, 0.15), (0, 1.3, 0), (1.2, 1.1, 0.1), (2.1, 0.7, 0.25)]
    for a, b in zip(pts, pts[1:]):
        m.add(cone(a, b, 0.20, 0.20), "Body", DBONE, 0.05)
    for i, x in enumerate((-1.7, -1.0, -0.3, 0.4, 1.1, 1.75)):
        y = 1.25 - 0.13 * x * x
        L = 1.35 - 0.11 * x * x
        for s in (-1, 1):
            p = [(x, y, s * 0.05), (x + 0.1, y + 0.32, s * L * 0.62), (x + 0.15, y - 0.25, s * L), (x + 0.1, -0.3, s * L * 0.92)]
            if (i, s) in ((1, -1), (4, 1)):  # сломанные рёбра
                p = p[:3]
            for a, b in zip(p, p[1:]):
                m.add(cone(a, b, 0.13, 0.11), "Body", BONE, 0.04)
    skull(m, (-3.0, 0.62, -0.4), 0.78)
    bone(m, (1.6, 0.18, -2.0), (3.0, 0.2, -1.5), 0.15)
    bone(m, (-0.9, 0.18, -2.2), (0.4, 0.22, -1.9), 0.13)
    return m


def crystal(m, a, b, r, col=CRYS):
    """Шестигранный кристалл с острой вершиной."""
    a, b = np.array(a, float), np.array(b, float)
    L = np.linalg.norm(b - a)
    d = (b - a) / L
    u = np.cross(d, [0.3, 0.1, 1.0])
    u /= np.linalg.norm(u)
    v = np.cross(d, u)

    def f(P):
        Q = P - a
        t, x, y = Q @ d, Q @ u, Q @ v
        side = np.max([x * np.cos(q) + y * np.sin(q) for q in np.radians(np.arange(0, 360, 60))], 0)
        return np.maximum(np.maximum(side - r * (0.8 + 0.2 * t / L), side * 0.8 + (t - L) * 0.42), -t)
    m.add(f, "Body", col, 0.0, 0.005)


def crystals():
    m = camp(2200, 0.06)
    m.add(rbox((0, 0.25, 0), (1.75, 0.65, 1.45), 0.2, rot(4, 15, -5)), "Body", ST3, 0.05)
    m.add(rbox((-1.5, 0.15, -0.8), (0.8, 0.55, 0.7), 0.15, rot(-8, 30, 12)), "Body", ST, 0.04)
    m.add(rbox((1.6, 0.1, 0.6), (0.75, 0.5, 0.8), 0.15, rot(8, -20, -10)), "Body", ST2, 0.04)
    crystal(m, (0, 0.3, 0), (0.25, 4.7, 0.2), 0.58)
    crystal(m, (-0.6, 0.3, -0.2), (-1.65, 3.3, -0.75), 0.42, CRYS2)
    crystal(m, (0.7, 0.3, -0.2), (1.9, 2.9, -0.6), 0.40)
    crystal(m, (0.3, 0.3, 0.7), (0.9, 2.5, 1.7), 0.34, CRYS2)
    crystal(m, (-0.5, 0.3, 0.7), (-1.2, 2.0, 1.6), 0.30)
    crystal(m, (0.1, 0.3, -0.8), (0.2, 1.8, -1.75), 0.30, CRYS2)
    crystal(m, (-1.5, 0.2, -0.9), (-2.4, 1.4, -1.5), 0.22)
    return m


def stonehand():
    m = camp(3000, 0.07, runes=(("eye", 0, 2.75, 0.72, "z", -0.95),))
    # каменная рука древнего голема торчит из земли ладонью вперёд
    m.add(rbox((0, 0.5, 0.1), (1.15, 1.2, 0.95), 0.25, rot(0, 6, 0)), "Body", ST3, 0.05)
    m.add(rbox((0, 2.7, 0), (1.75, 1.35, 0.90), 0.30, rot(-3, 0, 2)), "Body", ST2, 0.05)
    for x, L, t in ((-1.32, 1.45, 9), (-0.44, 1.85, 3), (0.44, 1.75, -3), (1.32, 1.25, -9)):
        a = np.radians(t)
        m.add(rbox((x - np.sin(a) * 0.5, 4.35, -0.1), (0.40, 0.72, 0.48), 0.14, rot(-6, 0, t)), "Body", ST, 0.03)
        m.add(rbox((x - np.sin(a) * 1.3, 4.95 + L * 0.42, -0.45), (0.36, L * 0.42, 0.42), 0.13, rot(-26, 0, t)), "Body", ST2, 0.03)
    m.add(rbox((2.15, 2.55, -0.25), (0.45, 0.85, 0.5), 0.15, rot(-8, 0, -38)), "Body", ST, 0.04)
    m.add(rbox((2.75, 3.45, -0.55), (0.38, 0.62, 0.42), 0.13, rot(-20, 0, -12)), "Body", ST2, 0.03)
    for x, z, r in ((-1.7, -0.7, 0.62), (1.5, -1.0, 0.5), (1.4, 1.0, 0.7), (-1.2, 1.1, 0.55)):
        m.add(rbox((x, 0.15, z), (r, r * 0.8, r), 0.12, rot(12, x * 40, 9)), "Body", ST, 0.03)
    return m


def menhir(kind):
    a = kind == 1
    m = camp(1700, 0.06, runes=(("peak" if a else "bolt", 0, 4.6 if a else 4.1, 0.95, "z", -0.95), ("eye", 0, 2.35 if a else 2.0, 0.55, "z", -1.05),
                                ("hand" if a else "eye", 0, 4.2, 0.9, "back", 0.95)))
    m.add(rbox((0, 1.6, 0), (1.46, 2.6, 1.02), 0.22, rot(0, 2, 1)), "Body", ST, 0.05)
    m.add(rbox((0.03, 4.5, 0), (1.34, 2.2, 0.97), 0.22, rot(0, -1, -1.5 if a else 1.5)), "Body", ST, 0.45)
    if a:
        m.add(rbox((-0.15, 6.65, 0.02), (1.05, 0.85, 0.80), 0.2, rot(0, 4, 9)), "Body", ST2, 0.08)
    else:  # верх отколот наискось
        m.add(rbox((-0.42, 6.3, 0.05), (0.72, 0.85, 0.74), 0.12, rot(4, -6, 26)), "Body", ST3, 0.04)
    for x, z, r in ((-1.5, -0.8, 0.5), (1.45, 0.7, 0.6), (1.2, -1.0, 0.38)):
        m.add(rbox((x, 0.1, z), (r, r * 0.8, r), 0.1, rot(10, x * 50, 14)), "Body", ST3, 0.03)
    return m


def lintel():
    m = camp(1000, 0.06, foot=0, runes=tuple((n, x, 0.8, 0.48, "z", -1.0) for n, x in (("bolt", -2.2), ("eye", 0), ("peak", 2.2))))
    m.add(rbox((0, 0.8, 0), (3.75, 0.80, 1.0), 0.2, rot(0, 0, 1.5)), "Body", ST2, 0.05)
    m.add(rbox((-3.1, 0.75, 0.1), (0.8, 0.72, 1.02), 0.2, rot(6, 8, -5)), "Body", ST, 0.04)
    return m


def altar():
    m = camp(2000, 0.06, runes=(("eye", 0, 1.38, 0.55, "z", -1.62), ("peak", -1.6, 1.38, 0.46, "z", -1.62), ("bolt", 1.6, 1.38, 0.46, "z", -1.62)))
    m.add(rbox((0, 0.9, 0), (2.5, 1.25, 1.55), 0.18), "Body", ST, 0.04)
    m.add(rbox((0, 0.15, 0), (2.95, 0.5, 2.0), 0.15, rot(0, 2, 0)), "Body", ST3, 0.04)
    m.add(rbox((0, 2.35, 0), (2.95, 0.36, 1.95), 0.14, rot(0, -1, 1)), "Body", ST2, 0.03)
    m.add(torus((0, 2.75, 0), 0.95, 0.95, 0.17, 1.0), "Body", ST3, 0.02, 0.01)
    for x in (-2.35, 2.35):  # свечи и чаша для шара
        m.add(cone((x, 2.6, -1.0), (x, 3.25, -1.0), 0.20, 0.17), "Body", "F4E6C2", 0.0, 0.01)
        m.add(cone((x, 3.3, -1.0), (x, 3.65, -1.0), 0.11, 0.02), "Body", "FFC94A", 0.0, 0.01)
    return m


def cauldron():
    m = camp(2600, 0.055)
    m.add(ell((0, 1.95, 0), (1.55, 1.35, 1.55)), "Body", IRON, 0.05, 0.01)
    m.add(torus((0, 2.85, 0), 1.38, 1.38, 0.20, 1.0), "Body", IRON, 0.02, 0.01)
    m.add(ell((0, 2.95, 0), (1.25, 0.22, 1.25)), "Body", STEW, 0.0, 0.01)
    for x, z, r in ((-0.45, -0.3, 0.32), (0.5, 0.2, 0.26), (0.05, -0.7, 0.2)):
        m.add(ell((x, 3.12, z), (r, r, r)), "Body", STEW, 0.02, 0.01)
    m.add(cone((0.2, 2.9, 0.5), (1.5, 5.0, 1.3), 0.12, 0.15), "Body", WOOD, 0.0, 0.01)  # половник
    bone(m, (-0.7, 2.8, 0.4), (-1.35, 4.0, 0.7), 0.14)
    for i in range(3):  # ножки и поленья
        a = np.radians(30 + 120 * i)
        m.add(cone((np.cos(a) * 1.0, 1.1, np.sin(a) * 1.0), (np.cos(a) * 1.45, -0.1, np.sin(a) * 1.45), 0.17, 0.14), "Body", IRON, 0.03, 0.01)
    for i in range(5):
        a = np.radians(72 * i)
        m.add(cone((np.cos(a) * 0.2, 0.55, np.sin(a) * 0.2), (np.cos(a) * 2.0, 0.12, np.sin(a) * 2.0), 0.25, 0.27), "Body", WOOD2, 0.0, 0.01)
        m.add(cone((np.cos(a + .6) * 0.95, 0.2, np.sin(a + .6) * 0.95), (np.cos(a + .6) * 0.85, 1.35, np.sin(a + .6) * 0.85), 0.36, 0.03), "Body", ("FF8A2A", "FFC94A")[i % 2], 0.03, 0.02)
    for i in range(9):
        a = np.radians(40 * i + 9)
        m.add(rbox((np.cos(a) * 2.25, 0.12, np.sin(a) * 2.25), (0.40, 0.34, 0.36), 0.1, rot(8, 40 * i, 6)), "Body", (ST, ST2, ST3)[i % 3], 0.0, 0.01)
    return m


CAMPS = {"Camp_Haystack": haystack, "Camp_HayPile": haypile, "Camp_Trough": trough, "Camp_Den": den, "Camp_Bones": bones,
         "Camp_Crystals": crystals, "Camp_StoneHand": stonehand, "Camp_Menhir": lambda: menhir(1), "Camp_Menhir_2": lambda: menhir(2),
         "Camp_Lintel": lintel, "Camp_Altar": altar, "Camp_Cauldron": cauldron}


def make(job):
    name, size = job
    m = CAMPS[name]()
    V, F = m.mesh()
    V, F, UV, _, img = bake(m, V, F, size)
    return V, F, m.grad(V), UV, img


def write_shapes(shapes):
    path = os.path.join(ROOT, "src", "shared", "CampShapes.lua")
    old = {}
    if os.path.exists(path):
        old = {line.split('"')[1]: line for line in open(path, encoding="utf8") if line.startswith("\t[")}
    for n, (size, mid) in shapes.items():
        old[n] = '\t["%s"] = { size = { %.3f, %.3f, %.3f }, center = { %.3f, %.3f, %.3f } },\n' % (n, *size, *mid)
    with open(path, "w", encoding="utf8") as f:
        f.write('-- ModuleScript "CampShapes" -> ReplicatedStorage.Shared\n'
                "-- Габариты предметов лесных лагерей и их центры относительно точки на земле, в стадах. Пишет tools/hdcloud/camp_sculpt.py,\n"
                "-- по ним Visuals/Camps.lua и Visuals/Landmarks.lua ставят модели в точный размер.\n"
                "return {\n" + "".join(old[k] for k in sorted(old)) + "}\n")


def sheet(meshes, out):
    """Лист: каждый предмет спереди-сбоку, земля в нуле."""
    from PIL import Image, ImageDraw
    W, H, cols = 560, 520, 4
    page = Image.new("RGB", (W * cols, H * -(-len(meshes) // cols)))
    for k, (name, mesh) in enumerate(meshes.items()):
        size = np.ptp(mesh[0], 0)
        V = mesh[0].copy()
        keep = (V[mesh[1]][:, :, 1] > -0.02).any(1)  # подземная часть не видна
        s = min(W * 0.9 / np.hypot(size[0], size[2]), H * 0.78 / (V[:, 1].max() + 0.6))
        img = view({name: (V, mesh[1][keep], *mesh[2:])}, [(name, np.eye(3), np.zeros(3))], 205, s, -0.35 - size[2] * 0.1, W, H, pitch=16)
        ImageDraw.Draw(img).text((8, 6), "%s  %.1f x %.1f x %.1f" % (name, *size))
        page.paste(img, (k % cols * W, k // cols * H))
    page.save(out)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True)
    ap.add_argument("--sheet")
    ap.add_argument("--only", default="")
    ap.add_argument("--size", type=int, default=1024)
    a = ap.parse_args()
    names = [n for n in CAMPS if not a.only or n in a.only.split(",")]
    with multiprocessing.Pool() as pool:
        meshes = dict(zip(names, pool.map(make, [(n, a.size) for n in names], 1)))
    shapes = {}
    for name, (V, F, N, UV, img) in meshes.items():
        d = os.path.join(a.out, name)
        os.makedirs(d, exist_ok=True)
        write_glb(os.path.join(d, "model.glb"), V, F, N, UV, img)
        lo, hi = V.min(0), V.max(0)
        shapes[name] = (hi - lo, (hi + lo) / 2)
        print("%-16s %5d треуг., %.2f × %.2f × %.2f, y от %.2f до %.2f" % (name, len(F), *(hi - lo), lo[1], hi[1]), flush=True)
    write_shapes(shapes)
    if a.sheet:
        sheet(meshes, a.sheet)


if __name__ == "__main__":
    main()
