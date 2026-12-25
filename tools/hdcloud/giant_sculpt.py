"""Тела гигантов последних волн, вылепленные кодом: дракон Лотоса, боевой попугай Братства, сшитый исполин Полуночи.

Без Meshy и кредитов: объёмы, меш и рисунок делает Sculpt из creep_sculpt.py, доспехи, шипы и всадника добавляет
elite_units.py. Отдельно этот файл не запускают: body(имя) отдаёт готовое тело, лепка кэшируется в папке --out.

Размеры в стадах, оси лепки: перед -Z, правый бок +X, верх +Y, начало — середина корпуса. На выходе оси .glb:
перед +Z, правый бок -X. Имена костей те, что ждёт src/shared/UnitSkeleton.lua.
"""
import hashlib, os

import numpy as np

from creep_sculpt import (Sculpt, bake, cells, cone, ell, flat_cone, lens, mix, noise, rbox, rnd, rot, spot, step, tufts, v, whole)

SIDES = ((1, "Right"), (-1, "Left"))


def both(m, make, bone, col, k=0.12, tau=0.03):
    """make(s) строит объём стороны s: +1 правая, -1 левая; «*» в имени кости — Right или Left."""
    for s, side in SIDES:
        m.add(make(s), bone.replace("*", side), col, k, tau)


def tube(m, pts, bone, col, k=0.3, tau=0.05):
    """Цепочка конусов по точкам (x, y, z, радиус)."""
    for a, b in zip(pts, pts[1:]):
        m.add(cone(a[:3], b[:3], a[3], b[3]), bone, col, k, tau)


def mirror(bones, up, table):
    """table: {кость со «*»: (точка правой стороны, старшая)}."""
    for n, (c, over) in table.items():
        for s, side in SIDES:
            b = n.replace("*", side)
            bones[b], up[b] = (s * c[0], c[1], c[2]), over.replace("*", side)


# ---------------------------------------------------------------- дракон

def dragon():
    """Восточный дракон: четыре лапы, поднятая шея, оленьи рога, грива, гребень. Крылья и седло — в elite_units.py."""
    bones = {"Hips": (0, 0.1, 1.2), "Chest": (0, 0.2, -0.9), "Neck": (0, 0.9, -2.3), "MountHead": (0, 2.75, -3.9), "Jaw": (0, 2.55, -4.25),
             "Tail": (0, 0.2, 2.6), "TailTip": (0, 0.75, 4.6)}
    up = {"Hips": None, "Chest": "Hips", "Neck": "Chest", "MountHead": "Neck", "Jaw": "MountHead", "Tail": "Hips", "TailTip": "Tail"}
    mirror(bones, up, {"Front*Up": ((1.15, -0.1, -1.7), "Chest"), "Front*Low": ((1.42, -2.1, -1.55), "Front*Up"),
                       "Back*Up": ((1.05, -0.05, 1.7), "Hips"), "Back*Low": ((1.35, -1.9, 1.75), "Back*Up"),
                       "Wing*": ((0.62, 1.05, 1.15), "Hips")})
    m = Sculpt(bones, -4.0, 0.07, 4300, 0.55, 0.3)
    m.soft = 4
    hide, dark, belly, gold, mane = "177565", "0a3438", "e8c878", "e2a52e", "d8412c"
    # корпус: мощная грудь, поджатый живот, круп
    m.add(ell((0, 0.15, -1.45), (1.32, 1.45, 1.55)), "Chest", hide, 0.6)
    m.add(ell((0, 0.15, 0.2), (1.12, 1.12, 1.5)), "Hips", hide, 0.6)
    m.add(ell((0, 0.10, 1.65), (1.22, 1.20, 1.25)), "Hips", hide, 0.6)
    m.add(ell((0, -0.45, -1.7), (0.92, 1.05, 1.25)), "Chest", belly, 0.3, 0.12)
    m.add(ell((0, -0.35, 0.2), (0.78, 0.82, 1.5)), "Hips", belly, 0.3, 0.12)
    # шея дугой
    tube(m, [(0, 0.5, -2.1, 1.12), (0, 1.35, -3.05, 0.92), (0, 2.25, -3.45, 0.78), (0, 2.75, -3.85, 0.72)], "Neck", hide, 0.45)
    tube(m, [(0, 0.1, -2.65, 0.75), (0, 1.0, -3.55, 0.62), (0, 1.95, -3.95, 0.50)], "Neck", belly, 0.25, 0.1)
    # голова: широкий лоб, длинная морда с уступом, ноздри, скулы
    m.add(ell((0, 2.95, -4.15), (0.86, 0.66, 0.85)), "MountHead", hide, 0.3)
    m.add(rbox((0, 2.82, -5.15), (0.50, 0.30, 0.85), 0.24, rot(5)), "MountHead", hide, 0.25)
    m.add(ell((0, 2.98, -5.72), (0.50, 0.30, 0.36)), "MountHead", hide, 0.2)
    both(m, lambda s: ell((s * 0.27, 3.17, -5.86), (0.19, 0.17, 0.22)), "MountHead", hide, 0.1)
    both(m, lambda s: ell((s * 0.62, 2.72, -4.25), (0.36, 0.38, 0.55)), "MountHead", hide, 0.25)
    both(m, lambda s: cone((s * 0.16, 3.22, -5.10), (s * 0.84, 3.62, -4.15), 0.17, 0.22), "MountHead", gold, 0.10, 0.03)  # надбровья
    both(m, lambda s: cone((s * 0.36, 2.62, -4.7), (s * 0.34, 2.60, -5.75), 0.17, 0.15), "MountHead", dark, 0.08, 0.04)  # губа
    m.cut(rbox((0, 2.30, -5.10), (0.30, 0.30, 0.85), 0.12), 0.05)
    # грива языками назад: от затылка по шее
    for y, z, w, L in ((3.35, -3.75, 0.62, 1.25), (2.75, -3.25, 0.66, 1.25), (2.05, -2.75, 0.66, 1.15), (1.45, -2.1, 0.60, 1.0)):
        for a in (-62, -31, 0, 31, 62):
            t = np.radians(a)
            c = np.array([np.sin(t) * w, y - (1 - np.cos(t)) * 0.6, z])
            e = c + np.array([np.sin(t) * 0.55, 0.42 * np.cos(t) - 0.12, L * (1.1 - 0.25 * abs(np.sin(t)))])
            m.add(cone(c, e, 0.27, 0.03), "MountHead" if y > 3 else "Neck", mane, 0.14, 0.05)
    both(m, lambda s: cone((s * 0.72, 2.62, -4.0), (s * 1.30, 2.25, -3.05), 0.25, 0.03), "MountHead", mane, 0.12, 0.05)
    both(m, lambda s: cone((s * 0.55, 2.35, -4.2), (s * 0.85, 1.55, -3.75), 0.22, 0.03), "MountHead", mane, 0.12, 0.05)
    # хвост: вниз, назад и кверху, на конце пламя
    tube(m, [(0, 0.15, 2.3, 0.85), (0, -0.25, 3.3, 0.62), (0, -0.05, 4.2, 0.47)], "Tail", hide, 0.4)
    tube(m, [(0, -0.05, 4.2, 0.47), (0, 0.75, 4.95, 0.34), (0, 1.75, 5.25, 0.24)], "TailTip", hide, 0.3)
    for dx, dy, dz, L in ((0, 1.35, 0.25, 0), (0.55, 0.95, 0.30, 0), (-0.55, 0.95, 0.30, 0), (0.3, 1.1, -0.45, 0), (-0.3, 1.1, -0.45, 0), (0, 0.6, 0.85, 0)):
        m.add(cone((dx * 0.25, 1.65, 5.2), (dx, 1.7 + dy, 5.25 + dz), 0.27, 0.03), "TailTip", mane, 0.12, 0.05)
    # лапы
    both(m, lambda s: ell((s * 1.08, -0.55, -1.65), (0.62, 1.15, 0.80), rot(-8, 0, s * 6)), "Front*Up", hide, 0.4)
    both(m, lambda s: cone((s * 1.22, -1.0, -1.7), (s * 1.42, -2.1, -1.50), 0.58, 0.46), "Front*Up", hide, 0.25)
    both(m, lambda s: cone((s * 1.42, -2.1, -1.52), (s * 1.44, -3.45, -1.85), 0.47, 0.37), "Front*Low", hide, 0.2)
    both(m, lambda s: ell((s * 1.02, -0.55, 1.65), (0.66, 1.15, 0.95), rot(12, 0, s * 6)), "Back*Up", hide, 0.4)
    both(m, lambda s: cone((s * 1.2, -1.0, 1.35), (s * 1.34, -1.9, 1.55), 0.60, 0.45), "Back*Up", hide, 0.25)
    both(m, lambda s: cone((s * 1.34, -1.9, 1.60), (s * 1.38, -2.75, 2.20), 0.45, 0.34), "Back*Low", hide, 0.2)
    both(m, lambda s: cone((s * 1.38, -2.75, 2.20), (s * 1.40, -3.5, 1.85), 0.34, 0.36), "Back*Low", hide, 0.2)
    for z, leg in ((-1.95, "Front*Low"), (1.70, "Back*Low")):
        both(m, lambda s, z=z: ell((s * 1.43, -3.62, z), (0.52, 0.36, 0.60)), leg, hide, 0.15)
        for dx in (-0.36, 0, 0.36):
            both(m, lambda s, dx=dx, z=z: ell((s * 1.43 + dx, -3.68, z - 0.58 + abs(dx) * 0.4), (0.20, 0.27, 0.36)), leg, hide, 0.06)
            both(m, lambda s, dx=dx, z=z: cone((s * 1.43 + dx, -3.68, z - 0.82 + abs(dx) * 0.4), (s * 1.43 + dx * 1.15, -3.93, z - 1.28 + abs(dx) * 0.4), 0.15, 0.03), leg, gold, 0.0, 0.01)
        # пламя шерсти за локтем и пяткой
        both(m, lambda s, z=z: cone((s * 1.5, -2.25, z + 0.35), (s * 1.72, -1.75, z + 1.25), 0.26, 0.03), leg, mane, 0.12, 0.05)

    def paint(P, N, col, idx):
        x, y, z = P.T
        ax = np.abs(x)
        skin, low, hair, au = m.of(idx, hide), m.of(idx, belly), m.of(idx, mane), m.of(idx, gold)
        leg, neck, tail, head = m.on(idx, "Front", "Back"), m.on(idx, "Neck"), m.on(idx, "Tail"), m.on(idx, "MountHead")
        # чешуя черепицей: на теле назад, на шее вниз, на лапах вниз
        t1, i1 = tufts(np.arctan2(x, y) / (2 * np.pi) + 0.5, z, 22, 0.42, 1, 0.75, 0)
        t2, i2 = tufts(np.arctan2(x, -(z + 3.1) * 0.7 + (y - 1.2) * 0.6) / (2 * np.pi) + 0.5, z * 0.75 - y * 0.75, 18, 0.36, 2, 0.75, 0)
        t3, i3 = tufts(np.arctan2(ax - 1.35, z - np.where(z < 0, -1.6, 1.7)) / (2 * np.pi) + 0.5, -y, 12, 0.34, 3, 0.75, 0)
        tone, id_ = np.where(neck | head, t2, t1), np.where(neck | head, i2, i1)
        tone, id_ = np.where(leg & (y < -0.9), t3, tone), np.where(leg & (y < -0.9), i3, id_)
        tone = 1 + (tone - 1) * np.where(head & (z < -4.4), 0.3, 1.0)
        plate = 0.5 + 0.5 * np.sin((z * 0.8 - y * np.where(neck, 1.0, 0.15)) * 7.5)  # брюшные щитки
        flame = np.sin(8 * (x * 0.9 + y * 0.5) + 3 * noise(P, (1.5, 1.5, 1.5), 3))
        m.crisp = np.where(skin, tone, np.where(low, 1.08 - 0.42 * step(0.75, 1.0, plate), np.where(hair, 1 + 0.16 * flame, 1)))
        back = step(0.1, 1.0, np.where(neck | head, (z + 3.4) * 0.9 + 0.2, y - 0.1 + 0.5 * tail)) * skin
        col = mix(col, dark, back * 0.75)
        col = mix(col, "49d6ac", skin * (id_ > 0.80) * 0.55)
        col = mix(col, "ffb14a", hair * step(0.35, 0.9, flame) * 0.55)
        # светящиеся полосы ци по бокам
        w = np.abs(noise(P, (0.9, 1.0, 1.2), 9)) + 0.10 * np.abs(noise(P, (4, 4, 4), 2))
        ci = (1 - step(0.035, 0.075, w)) * skin * (~head) * step(0.45, 0.75, ax)
        halo = (1 - step(0.05, 0.30, w)) * skin * (~head) * step(0.45, 0.75, ax)
        col = mix(mix(col, "2fd8b0", halo * 0.5), "c8fff0", ci)
        m.crisp = np.where(ci > 0.4, 1.15, m.crisp)
        q = np.c_[ax, y, z]
        col = mix(col, "08201f", spot(q, (0.60, 3.18, -4.72), 0.34, 0.3) * head * 0.9)  # глазница
        col = mix(col, "04100f", spot(q, (0.27, 3.20, -6.02), 0.12, 0.2) * head)
        mouth = step(-0.06, 0.0, -m.cuts[0][0](P)) * head
        col = mix(col, "5a1216", mouth)
        return col
    m.paint = paint

    eyes = m.part("MountHead", 160)
    eyes.pair(lambda s: lens((s * 0.56, 3.13, -4.74), 0.27, 0.20, s * 26), "MountHead", "9dffe6", 0.0, 0.005)
    eyes.top_light = 0.0
    eyes.paint = lambda P, N, col, idx: mix(col, "f4fffb", spot(np.c_[np.abs(P[:, 0]), P[:, 1:]], (0.66, 3.10, -4.93), 0.15, 0.6))
    jaw = m.part("Jaw", 420)
    jaw.add(rbox((0, 2.20, -4.95), (0.46, 0.17, 0.88), 0.14, rot(-13)), "Jaw", hide, 0.0)
    jaw.add(cone((0, 2.08, -5.5), (0, 1.45, -5.45), 0.22, 0.04), "Jaw", mane, 0.1, 0.05)  # борода
    both(jaw, lambda s: cone((s * 0.28, 2.05, -5.1), (s * 0.42, 1.55, -4.75), 0.17, 0.03), "Jaw", mane, 0.1, 0.05)

    def jaw_paint(P, N, col, idx):
        inside = (N[:, 1] > 0.4) & (np.abs(P[:, 0]) < 0.36) & jaw.of(idx, hide)
        return mix(col, "b8323a", inside * 1.0)
    jaw.paint = jaw_paint
    fangs = m.part("MountHead", 260)
    for z, L in ((-5.80, 0.42), (-5.45, 0.24), (-5.10, 0.24)):
        both(fangs, lambda s, z=z, L=L: cone((s * 0.37, 2.58, z), (s * 0.38, 2.58 - L, z + 0.03), 0.085, 0.015), "MountHead", "fff3d0", 0.0, 0.01)
    low = m.part("Jaw", 160)
    for z, L in ((-5.62, 0.36), (-5.25, 0.22)):
        both(low, lambda s, z=z, L=L: cone((s * 0.33, 2.16, z), (s * 0.35, 2.16 + L, z), 0.08, 0.015), "Jaw", "fff3d0", 0.0, 0.01)
    return m, up


# ---------------------------------------------------------------- попугай

def parrot():
    """Боевой ара: две когтистые лапы, грудь колесом, огромный крючковатый клюв. Перья крыльев, хвоста и седло — в elite_units.py."""
    bones = {"Hips": (0, -0.2, 0.7), "Chest": (0, 0.4, -0.5), "Neck": (0, 1.2, -1.5), "MountHead": (0, 2.2, -2.3), "Jaw": (0, 2.0, -2.75),
             "Tail": (0, 0.0, 2.0)}
    up = {"Hips": None, "Chest": "Hips", "Neck": "Chest", "MountHead": "Neck", "Jaw": "MountHead", "Tail": "Hips"}
    mirror(bones, up, {"Leg*Up": ((0.95, -1.0, 0.45), "Hips"), "Leg*Low": ((1.12, -2.3, 0.05), "Leg*Up"), "Foot*": ((1.12, -4.15, 0.45), "Leg*Low"),
                       "Wing*": ((1.35, 1.25, -0.55), "Chest"), "Wing*Tip": ((3.05, 2.75, 0.0), "Wing*")})
    m = Sculpt(bones, -4.7, 0.07, 3700, 0.5, 0.3)
    m.soft = 4
    red, deep, yellow, blue, skin, horn = "d3261f", "7d1220", "f2b224", "1f63c8", "f3e6d2", "23222b"
    m.add(ell((0, 0.25, -0.75), (1.55, 1.60, 1.45)), "Chest", red, 0.6)
    m.add(ell((0, 0.0, 0.65), (1.35, 1.35, 1.65)), "Hips", red, 0.6)
    m.add(ell((0, -0.10, 1.85), (0.85, 0.70, 0.95)), "Hips", red, 0.5)
    tube(m, [(0, 0.8, -1.2, 1.15), (0, 1.6, -1.95, 1.0), (0, 2.2, -2.3, 0.98)], "Neck", red, 0.45)
    m.add(ell((0, 2.50, -2.55), (1.02, 1.0, 1.08)), "MountHead", red, 0.35)
    both(m, lambda s: ell((s * 0.62, 2.45, -2.95), (0.42, 0.52, 0.52)), "MountHead", skin, 0.12, 0.03)  # голая щека ары
    both(m, lambda s: cone((s * 0.20, 2.98, -3.50), (s * 0.98, 3.34, -2.60), 0.17, 0.24), "MountHead", deep, 0.12, 0.04)  # хмурые брови
    # клюв крюком
    m.add(ell((0, 2.62, -3.42), (0.52, 0.60, 0.55)), "MountHead", horn, 0.05, 0.015)
    tube(m, [(0, 2.68, -3.55, 0.53), (0, 2.42, -4.10, 0.40), (0, 1.90, -4.32, 0.25), (0, 1.32, -4.22, 0.05)], "MountHead", horn, 0.12, 0.015)
    # пышные бёдра-шаровары и чешуйчатые лапы
    both(m, lambda s: ell((s * 0.98, -1.15, 0.35), (0.82, 1.15, 0.98), rot(14, 0, s * 5)), "Leg*Up", red, 0.4)
    both(m, lambda s: cone((s * 1.05, -1.6, 0.25), (s * 1.12, -2.45, 0.02), 0.66, 0.40), "Leg*Up", yellow, 0.25, 0.12)
    both(m, lambda s: cone((s * 1.12, -2.3, 0.03), (s * 1.12, -4.15, 0.42), 0.34, 0.31), "Leg*Low", "4a4650", 0.08, 0.03)
    both(m, lambda s: ell((s * 1.12, -4.28, 0.30), (0.42, 0.36, 0.46)), "Foot*", "4a4650", 0.12)
    for a, L in ((-26, 1.25), (4, 1.4), (34, 1.15), (180, 0.95)):
        t = np.radians(a)
        d = np.array([np.sin(t), 0, -np.cos(t)])

        def toe(s, d=d, L=L, r0=0.27, r1=0.21):
            e = np.array([s * (1.12 + d[0] * L), -4.42, 0.30 + d[2] * L])
            return cone((s * 1.12, -4.32, 0.30), e, r0, r1)

        def claw(s, d=d, L=L):
            e = np.array([s * (1.12 + d[0] * L), -4.40, 0.30 + d[2] * L])
            return cone(e, e + np.array([s * d[0] * 0.55, -0.27, d[2] * 0.55]), 0.18, 0.03)
        both(m, toe, "Foot*", "4a4650", 0.08)
        both(m, claw, "Foot*", "14131a", 0.0, 0.01)

    def paint(P, N, col, idx):
        x, y, z = P.T
        ax = np.abs(x)
        feather = m.of(idx, red, yellow, deep)
        leg, head, neck, scaly = m.on(idx, "Leg", "Foot"), m.on(idx, "MountHead"), m.on(idx, "Neck"), m.of(idx, "4a4650")
        t1, i1 = tufts(np.arctan2(x, y) / (2 * np.pi) + 0.5, z - 0.3 * y, 20, 0.50, 1, 1.0, 2)
        t2, i2 = tufts(np.arctan2(x, y - 2.3 + 0.6 * (z + 2.4)) / (2 * np.pi) + 0.5, z * 0.8 - y * 0.7, 20, 0.34, 2, 1.0, 2)
        t3, i3 = tufts(np.arctan2(ax - 1.05, z - 0.2) / (2 * np.pi) + 0.5, -y, 13, 0.42, 3, 1.0, 2)
        tone, id_ = np.where(head | neck, t2, t1), np.where(head | neck, i2, i1)
        tone, id_ = np.where(leg, t3, tone), np.where(leg, i3, id_)
        q = np.c_[ax, y, z]
        rings = 1 - 0.38 * step(0.7, 1.0, np.sin(y * 17 + np.sin(z * 5)))  # щитки на лапах
        lines = 1 - 0.30 * ((np.abs(np.sin(y * 9 + z * 3)) < 0.22) & (np.abs(y - 2.45) < 0.42))  # тёмные строчки перьев на щеке
        face = m.of(idx, skin)
        m.crisp = np.where(feather, tone, np.where(scaly, rings, np.where(face, lines, 1)))
        jag = 0.45 * (id_ - 0.5)
        # полосы ары: красный верх, жёлтый пояс, синяя гузка
        rear = step(1.0, 1.35, z + jag) * m.on(idx, "Hips")
        belt = step(0.45, 0.75, z + jag) * m.on(idx, "Hips")
        col = mix(col, yellow, belt * 0.95)
        col = mix(col, blue, rear)
        col = mix(col, deep, feather * step(-0.15, -1.0, y + jag) * m.on(idx, "Chest", "Hips") * 0.55)
        col = mix(col, "ff5a2e", feather * (id_ > 0.82) * (belt < 0.5) * (~leg) * 0.6)
        shine = np.exp(-((ax - 0.16) / 0.10) ** 2) * m.of(idx, horn) * step(-0.2, 0.5, N[:, 1] - 0.6 * N[:, 2])
        col = mix(col, "7d7c92", shine * 0.8)
        col = mix(col, "14080b", spot(q, (0.82, 2.84, -3.16), 0.42, 0.25) * head)
        return col
    m.paint = paint
    eyes = m.part("MountHead", 160)
    eyes.pair(lambda s: lens((s * 0.79, 2.74, -3.13), 0.26, 0.17, s * 30), "MountHead", "ff7a18", 0.0, 0.005)
    eyes.top_light = 0.0
    eyes.paint = lambda P, N, col, idx: mix(col, "ffe27a", spot(np.c_[np.abs(P[:, 0]), P[:, 1:]], (0.92, 2.70, -3.32), 0.12, 0.7))
    jaw = m.part("Jaw", 220)
    tube(jaw, [(0, 2.05, -3.05, 0.42), (0, 1.78, -3.55, 0.33), (0, 1.72, -3.88, 0.12)], "Jaw", "35333e", 0.05)
    tongue = m.part("Jaw", 80)
    tongue.add(ell((0, 2.12, -3.55), (0.17, 0.12, 0.35), rot(-15)), "Jaw", "c4505a", 0.0)
    return m, up


# ---------------------------------------------------------------- сшитый исполин

PATCH = ("6b8a62", "96685f", "5b6b85", "857d55", "6a577e", "7c9a68")


def seams(P, N, f, seed):
    """Лоскуты: номер цвета, тёмный шов и стежки поперёк него."""
    Q = P * f + seed * 3.17
    B = np.floor(Q)
    d1, d2 = np.full(len(P), 99.0), np.full(len(P), 99.0)
    c1, c2, h1 = np.zeros((len(P), 3)), np.zeros((len(P), 3)), np.zeros(len(P))
    for dx in (-1, 0, 1):
        for dy in (-1, 0, 1):
            for dz in (-1, 0, 1):
                C = B + np.array((dx, dy, dz))
                h = np.stack([rnd(C[:, 0], C[:, 1], C[:, 2], np.full(len(P), i + seed)) for i in range(4)], 1)
                S = C + 0.15 + 0.7 * h[:, :3]
                d = np.linalg.norm(S - Q, axis=1)
                new, second = d < d1, (d >= d1) & (d < d2)
                c2 = np.where(new[:, None], c1, np.where(second[:, None], S, c2))
                d2 = np.where(new, d1, np.where(second, d, d2))
                c1, d1, h1 = np.where(new[:, None], S, c1), np.where(new, d, d1), np.where(new, h[:, 3], h1)
    n = c2 - c1
    n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-6)
    mid = (c1 + c2) / 2
    off = np.abs(((Q - mid) * n).sum(1)) / f  # до шва, стады
    t = np.cross(n, N)
    t /= np.maximum(np.linalg.norm(t, axis=1, keepdims=True), 1e-6)
    along = ((Q - mid) * t).sum(1) / f
    return h1, off, along


def stitched():
    """Исполин из лоскутов: две головы, пришитая железная рука-молот, вторая рука с когтями. Крови и ран нет: швы, скобы, заплаты."""
    bones = {"Hips": (0, -0.9, 0.1), "Spine": (0, -0.1, 0.1), "Head": (0.35, 3.15, -1.2), "Jaw": (0.35, 2.95, -1.5), "Head2": (-1.75, 3.1, -0.75),
             "RightArm": (2.35, 2.3, 0), "RightForeArm": (3.35, 0.35, 0), "RightHand": (3.55, -1.6, -0.45),
             "LeftArm": (-2.45, 2.0, 0), "LeftForeArm": (-3.15, 0.1, -0.05), "LeftHand": (-3.35, -1.75, -0.5),
             "RightUpLeg": (1.0, -1.4, 0.1), "RightLeg": (1.25, -2.9, -0.05), "LeftUpLeg": (-1.0, -1.4, 0.1), "LeftLeg": (-1.25, -2.9, -0.05)}
    up = {"Hips": None, "Spine": "Hips", "Head": "Spine", "Jaw": "Head", "Head2": "Spine", "RightArm": "Spine", "RightForeArm": "RightArm",
          "RightHand": "RightForeArm", "LeftArm": "Spine", "LeftForeArm": "LeftArm", "LeftHand": "LeftForeArm",
          "RightUpLeg": "Hips", "RightLeg": "RightUpLeg", "LeftUpLeg": "Hips", "LeftLeg": "LeftUpLeg"}
    m = Sculpt(bones, -4.7, 0.075, 5000, 0.45, 0.3)
    m.soft = 4
    A, B, C, D = PATCH[0], PATCH[1], PATCH[2], PATCH[4]
    cloth, dark, iron, bone = "4a3560", "2c2436", "59606e", "e6dab4"
    # туловище: горб, бочка-живот, скошенные плечи
    m.add(ell((0, 1.65, 0.25), (2.45, 1.75, 1.65)), "Spine", A, 0.7)
    m.add(ell((0, 0.05, -0.20), (2.05, 1.70, 1.70)), "Spine", A, 0.7)
    m.add(ell((0.1, 2.55, 0.75), (1.85, 1.15, 1.20)), "Spine", A, 0.5)
    both(m, lambda s: ell((s * 0.95, 1.75, -1.0), (1.05, 0.80, 0.62)), "Spine", A, 0.35)
    m.add(ell((0, -1.35, 0.05), (1.75, 0.85, 1.35)), "Hips", A, 0.5)
    # рваная юбка из кусков ткани
    for i in range(11):
        t = 2 * np.pi * i / 11
        c = np.array([np.sin(t) * 1.55, -1.45, 0.05 - np.cos(t) * 1.30])
        L = 1.15 + 0.35 * ((i * 5) % 3) / 2
        m.add(rbox(c * [1.08, 1, 1.08] + np.array([0, -L * 0.5, 0]), (0.50, L * 0.62, 0.13), 0.10, rot(0, -np.degrees(t), 0)), "Hips", cloth, 0.10, 0.03)
    # большая голова: утоплена в плечи, тяжёлая бровь
    m.add(cone((0.25, 2.5, -0.5), (0.35, 3.2, -1.2), 1.0, 0.85), "Spine", B, 0.35, 0.05)
    m.add(ell((0.35, 3.65, -1.35), (0.95, 0.98, 0.98)), "Head", C, 0.2, 0.03)
    m.add(ell((0.35, 3.30, -1.75), (0.82, 0.55, 0.68)), "Head", C, 0.2, 0.03)
    m.add(cone((-0.30, 3.92, -2.12), (1.00, 3.98, -2.08), 0.22, 0.24), "Head", C, 0.14, 0.03)
    m.add(ell((0.35, 3.58, -2.35), (0.20, 0.26, 0.20)), "Head", C, 0.12, 0.03)
    m.cut(ell((0.35, 2.95, -2.05), (0.62, 0.30, 0.55)), 0.05)
    for s in (1, -1):
        m.add(ell((0.35 + s * 0.98, 3.60, -1.25), (0.17, 0.33, 0.24)), "Head", C, 0.08, 0.03)
    # малая голова на плече, набок
    R = rot(0, 14, 24)
    m.add(cone((-1.55, 2.6, -0.45), (-1.75, 3.2, -0.75), 0.66, 0.52), "Spine", D, 0.25, 0.04)
    m.add(ell((-1.85, 3.60, -0.92), (0.62, 0.70, 0.66), R), "Head2", PATCH[5], 0.12, 0.03)
    m.add(ell((-1.80, 3.30, -1.22), (0.50, 0.36, 0.42), R), "Head2", PATCH[5], 0.12, 0.03)
    # правая рука: плечо живое, ниже локтя — пришитый железный молот (сам молот в elite_units.py)
    m.add(ell((2.45, 2.05, 0.05), (1.10, 1.15, 1.10)), "RightArm", B, 0.35, 0.04)
    m.add(cone((2.6, 1.7, 0.0), (3.35, 0.35, 0.0), 0.88, 0.72), "RightArm", B, 0.3, 0.04)
    m.add(cone((3.35, 0.35, 0.0), (3.55, -1.35, -0.40), 0.84, 0.62), "RightForeArm", C, 0.15, 0.03)
    # левая рука: тоньше и длиннее, лапа с когтями
    m.add(ell((-2.45, 1.85, 0.05), (0.92, 1.0, 0.95)), "LeftArm", C, 0.35, 0.04)
    m.add(cone((-2.55, 1.5, 0.0), (-3.15, 0.1, -0.05), 0.70, 0.56), "LeftArm", C, 0.3, 0.04)
    m.add(cone((-3.15, 0.1, -0.05), (-3.35, -1.6, -0.45), 0.72, 0.50), "LeftForeArm", D, 0.15, 0.03)
    m.add(ell((-3.38, -2.05, -0.58), (0.52, 0.66, 0.68)), "LeftHand", PATCH[5], 0.12, 0.03)
    for dz, L in ((-0.52, 0.85), (-0.12, 1.0), (0.30, 0.85)):
        a = np.array([-3.42, -2.35, -0.60 + dz])
        b = a + np.array([0.02, -L * 0.72, -0.12])
        m.add(cone(a, b, 0.25, 0.21), "LeftHand", PATCH[5], 0.06, 0.03)
        m.add(cone(b, b + np.array([0.16, -0.55, -0.16]), 0.17, 0.03), "LeftHand", bone, 0.0, 0.01)
    a = np.array([-3.05, -1.95, -1.05])
    m.add(cone(a, a + np.array([0.25, -0.55, -0.35]), 0.25, 0.20), "LeftHand", PATCH[5], 0.06, 0.03)
    m.add(cone(a + np.array([0.25, -0.55, -0.35]), a + np.array([0.45, -1.0, -0.42]), 0.16, 0.03), "LeftHand", bone, 0.0, 0.01)
    # ноги-тумбы разного цвета
    for s, side, c1, c2 in ((1, "Right", D, A), (-1, "Left", B, C)):
        m.add(ell((s * 1.08, -2.05, 0.05), (0.92, 1.05, 0.95)), side + "UpLeg", c1, 0.3, 0.04)
        m.add(cone((s * 1.2, -2.7, 0.0), (s * 1.28, -4.0, 0.1), 0.78, 0.66), side + "Leg", c2, 0.18, 0.03)
        m.add(ell((s * 1.32, -4.32, -0.28), (0.78, 0.42, 1.0)), side + "Leg", c2, 0.18, 0.03)
        for dx, r in ((-0.48, 0.27), (0.0, 0.29), (0.46, 0.25)):
            m.add(ell((s * 1.32 + dx, -4.43, -1.20 + abs(dx) * 0.4), (r, r * 0.95, r * 1.2)), side + "Leg", c2, 0.06, 0.03)
            m.add(ell((s * 1.32 + dx, -4.36, -1.50 + abs(dx) * 0.4), (r * 0.62, r * 0.5, r * 0.4)), side + "Leg", bone, 0.02, 0.01)

    def flesh(q):
        def paint(P, N, col, idx):
            sk = q.of(idx, *PATCH)
            h, off, along = seams(P, N, 0.62, 5)
            wob = off + 0.03 * noise(P, (5, 5, 5), 3)
            other = np.stack([v(*[int(c[i:i + 2], 16) / 255 for i in (0, 2, 4)]) for c in PATCH])[np.minimum((h * len(PATCH)).astype(int), len(PATCH) - 1)]
            keep = step(0.30, 0.42, h)  # треть лоскутов цвета самой части тела
            col = np.where(sk[:, None], col + (other - col) * keep[:, None] * 0.85, col)
            _, c1, hh = cells(P, (3.2, 3.2, 3.2), 3)
            tone = 1 + 0.10 * noise(P, (2.4, 2.4, 2.4), 7) + 0.10 * (hh[:, 0] - 0.5) * (1 - step(0.1, 0.5, c1))
            line = (1 - step(0.035, 0.07, wob)) * sk
            puff = np.exp(-((off - 0.17) / 0.07) ** 2) * sk
            knot = (1 - step(0.20, 0.24, off)) * (np.abs(np.sin(along * np.pi / 0.42)) < 0.24) * sk
            col = mix(col, "e8d6b0", puff * 0.14)
            col = mix(col, "3a2230", line * 0.95)
            col = mix(col, "17131c", knot * 0.95)
            cl = q.of(idx, cloth)
            weave = 1 + 0.12 * np.sin((P[:, 0] + P[:, 2]) * 30) * np.sin(P[:, 1] * 30) + 0.12 * noise(P, (3, 1, 3), 4)
            q.crisp = np.where(sk, np.where((line > 0.4) | (knot > 0.4), 1, tone), np.where(cl, weave, 1))
            col = mix(col, "7a5a34", cl * (noise(P, (1.6, 1.6, 1.6), 5) > 0.45) * 0.8)
            if q is m:
                for c, r in (((-0.02, 3.66, -2.22), 0.29), ((0.74, 3.66, -2.20), 0.29)):
                    col = mix(col, "140d18", spot(P, c, r, 0.35) * 0.95)
                for c, r in (((-2.08, 3.66, -1.42), 0.18), ((-1.66, 3.72, -1.55), 0.18)):
                    col = mix(col, "140d18", spot(P, c, r, 0.35) * 0.95)
                col = mix(col, "2a1420", step(-0.05, 0.0, -m.cuts[0][0](P)) * m.on(idx, "Head", "Spine"))
                # зашитый рот малой головы
                e = P - v(-1.72, 3.22, -1.55)
                mouth = (np.abs(e[:, 1] + 0.25 * e[:, 0]) < 0.035) & (np.abs(e[:, 0]) < 0.34) & (P[:, 2] < -1.25)
                bar = (np.abs(e[:, 1] + 0.25 * e[:, 0]) < 0.12) & (np.abs(e[:, 0]) < 0.36) & (np.abs(np.sin(e[:, 0] * 24)) < 0.35) & (P[:, 2] < -1.25)
                col = mix(col, "17131c", (mouth | bar) * 1.0)
            return col
        return paint
    m.paint = flesh(m)
    eyes = m.part("Head", 150)
    eyes.add(ell((-0.02, 3.66, -2.17), (0.19, 0.15, 0.14)), "Head", "8dff5a", 0.0)
    eyes.add(ell((0.74, 3.68, -2.15), (0.13, 0.12, 0.14)), "Head", "8dff5a", 0.0)
    e2 = m.part("Head2", 110)
    e2.add(ell((-2.08, 3.66, -1.38), (0.11, 0.10, 0.10)), "Head2", "ffcf4a", 0.0)
    e2.add(ell((-1.66, 3.72, -1.50), (0.11, 0.10, 0.10)), "Head2", "ffcf4a", 0.0)
    for q in (eyes, e2):
        q.top_light = 0.0
    jaw = m.part("Jaw", 420)
    jaw.add(ell((0.35, 2.86, -1.85), (0.80, 0.36, 0.72)), "Jaw", PATCH[1], 0.0)
    jaw.cut(ell((0.35, 3.10, -1.98), (0.55, 0.22, 0.48)), 0.04)
    jaw.paint = flesh(jaw)
    tusks = m.part("Jaw", 160)
    for x, L in ((-0.22, 0.55), (0.12, 0.26), (0.58, 0.26), (0.92, 0.45)):
        tusks.add(cone((x, 2.98, -2.38 + 0.25 * abs(x - 0.35)), (x + 0.12 * (x - 0.35), 2.98 + L, -2.48 + 0.25 * abs(x - 0.35)), 0.11, 0.02), "Jaw", bone, 0.0, 0.01)
    return m, up


BODIES = {"dragon": dragon, "parrot": parrot, "stitched": stitched}


def body(name, cache, size=1792, rough=1.0):
    """Готовое тело в осях .glb: словарь P, N, UV, T, tex, names, head, parent, W. Лепка долгая, поэтому лежит в cache."""
    src = b"".join(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), f), "rb").read() for f in ("giant_sculpt.py", "creep_sculpt.py"))
    path = os.path.join(cache, "sculpt_%s_%s.npz" % (name, hashlib.md5(src + b"%d %.2f" % (size, rough)).hexdigest()[:10]))
    if not os.path.exists(path):
        m, up = BODIES[name]()
        m.voxel *= rough
        for q in m.parts:
            q.voxel = 0.025  # зубы и глаза мелкие
        V, F, ids = whole(m)
        V, F, UV, vm, img = bake(m, V, F, ids, size)
        ids = ids[vm]
        J, W, N = np.zeros((len(V), 4), int), np.zeros((len(V), 4), np.float32), np.zeros((len(V), 3), np.float32)
        for i, q in enumerate([m] + m.parts):
            on = ids == i
            J[on], W[on] = q.weights(V[on])
            N[on] = q.grad(V[on])
        _, weld = np.unique(np.round(V, 4), axis=0, return_inverse=True)
        J, W = m.spread(F, J, W, weld.ravel(), ids == 0)
        full = np.zeros((len(V), len(m.names)))
        for k in range(4):
            full[np.arange(len(V)), J[:, k]] += W[:, k]
        os.makedirs(cache, exist_ok=True)
        np.savez(path, P=V, N=N, UV=UV, T=F, tex=img, W=full, names=m.names, head=np.array([m.bones[n] for n in m.names], float),
                 parent=[up[n] or "" for n in m.names])
    z = np.load(path)
    flip = np.array([-1.0, 1.0, -1.0])
    names = [str(n) for n in z["names"]]
    return {"P": z["P"] * flip, "N": z["N"] * flip, "UV": z["UV"].astype(float), "T": z["T"].astype(int), "tex": z["tex"], "W": z["W"], "names": names,
            "head": {n: h * flip for n, h in zip(names, z["head"])}, "parent": {n: str(p) or None for n, p in zip(names, z["parent"])}}
