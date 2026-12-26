"""Движения лагерного голема в Blender: файл .blend со скелетом и ручками стоп → клипы в src/client/ForestClips.lua.

    python3 tools/hdcloud/golem_motion.py build  МОДЕЛЬ.glb golem.blend   собрать файл заново из ключей ниже (стирает правки в нём)
    python3 tools/hdcloud/golem_motion.py export golem.blend              перенести движения из файла в игру

Нужен Python с модулем bpy. Приёмы и оси те же, что у волка (wolf_motion.py): углы и сдвиги в осях игры (перёд -Z, правый
бок +X, верх +Y), радианы и стады. Стопу держит ручка Foot*, колено подстраивается. В игре клипы играет ForestPose.lua:
шаг держит стопы на настоящей земле, время замаха и удара считает сервер.
"""
import math, os, sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy  # noqa: E402
from mathutils import Matrix  # noqa: E402
import golem_rig  # noqa: E402
import wolf_motion as wm  # noqa: E402

CLIPS = os.path.join(wm.ROOT, "src", "client", "ForestClips.lua")
FPS, GROUND = 60, golem_rig.GROUND
RIG = golem_rig.Rig()
AT, UP = RIG.bones, {n: RIG.up.get(n, "Body") for n in RIG.bones if n != "Body"}
TOE, HEEL, SOLE = 1.15, -1.0, AT["FootL"][1] - GROUND  # носок и пятка от щиколотки, высота щиколотки
BONES = ("Chest", "Head", "Jaw", "ArmL", "ForeL", "HandL", "ArmR", "ForeR", "HandR")

# ---------------------------------------------------------------- помощники
rot = lambda a: np.array([[math.cos(a), -math.sin(a)], [math.sin(a), math.cos(a)]])  # поворот вокруг X в плоскости (y, z)


def roll(p):
    """Стопа перекатывается через носок (p < 0) или пятку (p > 0): на сколько при этом сдвигается щиколотка (y, z)."""
    pivot = np.array([-SOLE, -TOE if p < 0 else -HEEL])
    return pivot - rot(p) @ pivot


def fists(body, chest, y, z):
    """Углы плеча и локтя, при которых низ кулака стоит в точке (y, z) от центра тела в покое. body: (y, z, наклон)."""
    a = np.array(AT["ForeR"][1:]) - AT["ArmR"][1:]
    b = np.array([AT["HandR"][1] - 1.95, AT["HandR"][2] - .1]) - AT["ForeR"][1:]
    up, waist = np.array(AT["ArmR"][1:]), np.array(AT["Chest"][1:])
    lean = body[2] + chest
    s = np.array(body[:2]) + rot(body[2]) @ (waist + rot(chest) @ (up - waist))
    d = np.array([y, z]) - s
    A, B = np.linalg.norm(a), np.linalg.norm(b)
    D = min(np.linalg.norm(d), A + B - .02)
    ang = lambda v: math.atan2(v[1], v[0])
    bend = math.acos((A * A + B * B - D * D) / (2 * A * B))  # угол в локте
    off = math.acos((A * A + D * D - B * B) / (2 * A * D))
    arm = ang(d) + off - ang(a)  # локоть сзади, кулак впереди
    fore = -(math.pi - bend) + ang(a) - ang(b)
    wrap = lambda v: (v + math.pi) % (2 * math.pi) - math.pi
    return wrap(arm - lean), wrap(fore)


R = lambda *keys: [(t, (x, y, z)) for t, x, y, z in keys]


def feet(K, L, Rt):  # (когда, x, y, z, наклон): место подошвы от покоя
    for n, rows in (("L", L), ("R", Rt)):
        K["Foot" + n] = [(t, (x, y + roll(p)[0], z + roll(p)[1]), (p, 0, 0)) for t, x, y, z, p in rows]


STAND = [(0, 0, 0, 0, 0)]


# ---------------------------------------------------------------- стоит
def idle():
    """Дышит всем телом, переносит вес с ноги на ногу, разминает кулаки."""
    K = {
        "Body": [(0, (.12, -.30, 0), (-.01, .02, .015)), (.25, (.16, -.12, .02), (.01, .03, .02)), (.5, (-.12, -.30, 0), (-.01, -.02, -.015)), (.75, (-.16, -.12, .02), (.01, -.03, -.02))],
        "Chest": R((.05, -.09, -.02, -.02), (.30, .07, -.03, -.03), (.55, -.09, .02, .02), (.80, .07, .03, .03)),
        "Head": R((.10, .02, .05, 0), (.36, -.05, .08, .02), (.60, .02, -.05, 0), (.86, -.05, -.08, -.02)),
        "Jaw": R((0, 0, 0, 0), (.3, -.05, 0, 0), (.55, 0, 0, 0), (.8, -.05, 0, 0)),
    }
    for lr, s, d in (("L", -1, 0), ("R", 1, .06)):
        K["Arm" + lr] = R((.05 + d, .06, 0, .05 * s), (.30 + d, -.02, 0, .13 * s), (.55 + d, .06, 0, .05 * s), (.80 + d, -.02, 0, .13 * s))
        K["Fore" + lr] = R((.08 + d, .20, 0, 0), (.34 + d, .30, 0, 0), (.58 + d, .20, 0, 0), (.84 + d, .30, 0, 0))
        K["Hand" + lr] = R((.12 + d, .05, 0, 0), (.38 + d, .16, 0, 0), (.62 + d, .05, 0, 0), (.88 + d, .16, 0, 0))
    feet(K, STAND, STAND)
    return K, 3.6, True


def guard():
    """Герой рядом: присел, кулаки перед грудью, покачивается и примеривается."""
    K = {
        "Body": [(0, (.24, -.62, -.10), (-.06, .08, .02)), (.25, (0, -.48, -.05), (-.05, 0, 0)), (.5, (-.24, -.62, -.10), (-.06, -.08, -.02)), (.75, (0, -.48, -.05), (-.05, 0, 0))],
        "Chest": R((.04, -.20, .12, -.05), (.29, -.13, 0, 0), (.54, -.20, -.12, .05), (.79, -.13, 0, 0)),
        "Head": R((.08, .16, -.16, 0), (.33, .10, 0, 0), (.58, .16, .16, 0), (.83, .10, 0, 0)),
        "Jaw": R((0, -.08, 0, 0), (.25, -.18, 0, 0), (.5, -.08, 0, 0), (.75, -.18, 0, 0)),
        "ArmL": R((.05, .30, 0, -.30), (.55, .72, 0, -.24)), "ForeL": R((.08, 1.05, 0, 0), (.58, 1.35, 0, 0)), "HandL": R((.12, .10, 0, 0), (.62, .28, 0, 0)),
        "ArmR": R((.05, .72, 0, .24), (.55, .30, 0, .30)), "ForeR": R((.08, 1.35, 0, 0), (.58, 1.05, 0, 0)), "HandR": R((.12, .28, 0, 0), (.62, .10, 0, 0)),
    }
    feet(K, STAND, STAND)
    return K, 1.8, True


# ---------------------------------------------------------------- шаг
# Доли круга и длина шага — как в GiantPose.move: левая встаёт в 0, правая в .5, стоит DUTY круга
WALK_SPEED, DUTY = 9.0, .62
WALK_LEN = (3.4 + .27 * WALK_SPEED) / WALK_SPEED


def walk():
    """Тяжёлый шаг: пятка, вся стопа, носок; таз проседает под каждый удар, плечи и кулаки идут навстречу ногам."""
    half = WALK_SPEED * WALK_LEN * DUTY / 2
    K = {
        "Body": [(.08, (-.14, -.72, -.05), (-.09, -.13, .02)), (.31, (-.30, -.36, .02), (-.05, 0, -.07)), (.46, (-.10, -.50, 0), (-.06, .12, -.03)),
                 (.58, (.14, -.72, -.05), (-.09, .13, -.02)), (.81, (.30, -.36, .02), (-.05, 0, .07)), (.96, (.10, -.50, 0), (-.06, -.12, .03))],
        "Chest": R((.03, -.08, .26, .02), (.13, -.18, .22, .05), (.33, -.06, 0, .10), (.53, -.08, -.26, -.02), (.63, -.18, -.22, -.05), (.83, -.06, 0, -.10)),
        "Head": R((.06, .16, -.12, 0), (.18, .04, -.10, -.03), (.36, .14, 0, -.03), (.56, .16, .12, 0), (.68, .04, .10, .03), (.86, .14, 0, .03)),
        "Jaw": R((.0, -.04, 0, 0), (.12, -.14, 0, 0), (.36, -.04, 0, 0), (.62, -.14, 0, 0), (.86, -.04, 0, 0)),
        "ArmL": R((.07, -.55, 0, -.16), (.30, .05, 0, -.10), (.57, .62, 0, -.08), (.82, .02, 0, -.14)), "ForeL": R((.12, .22, 0, 0), (.36, .45, 0, 0), (.63, .80, 0, 0), (.88, .40, 0, 0)),
        "ArmR": R((.07, .62, 0, .08), (.32, .02, 0, .14), (.57, -.55, 0, .16), (.80, .05, 0, .10)), "ForeR": R((.13, .80, 0, 0), (.38, .40, 0, 0), (.62, .22, 0, 0), (.86, .45, 0, 0)),
        "HandL": R((.16, -.05, 0, 0), (.68, .25, 0, 0)), "HandR": R((.18, .25, 0, 0), (.66, -.05, 0, 0)),
    }
    rows = []
    for on in (0, .5):
        st, air, z = lambda k: (on + DUTY * k) % 1, lambda k: (on + DUTY + (1 - DUTY) * k) % 1, lambda k: half * (2 * k - 1)
        rows.append([(st(0), 0, 0, z(0), .24), (st(.13), 0, 0, z(.13), 0), (st(.4), 0, 0, z(.4), 0), (st(.65), 0, 0, z(.65), -.06), (st(.85), 0, 0, z(.85), -.38), (st(1), 0, .02, z(1), -.72),
                     (air(.22), 0, .42, z(.86), -.85), (air(.48), 0, .72, z(.42), -.42), (air(.72), 0, .62, z(.08), .06), (air(.90), 0, .22, z(-.02), .26)])
    feet(K, *rows)
    return K, WALK_LEN, True


# ---------------------------------------------------------------- удар о землю
HIT_Z = -5.0  # где кулаки встают на землю
PEAK = dict(Body=((0, .22, .30), (.10, 0, 0)), Chest=(.34, 0, 0), Head=(.18, 0, 0), Jaw=(-.42, 0, 0), Arm=(2.72, 0, .02), Fore=(.75, 0, 0), Hand=(.20, 0, 0), foot=-.30)


def pair(K, name, rows):  # обе руки одинаково, z — в сторону
    K[name + "R"] = [(t, r) for t, r in rows]
    K[name + "L"] = [(t, (r[0], -r[1], -r[2])) for t, r in rows]


def slam_windup():
    """Доли замаха: приседает и отводит кулаки, встаёт на носки, кулаки сцеплены над головой, замирает."""
    P = PEAK
    K = {
        "Body": [(0, (0, -.25, 0), (0, 0, 0)), (.24, (0, -1.15, .10), (-.12, 0, 0)), (.34, (0, -1.10, .10), (-.10, 0, 0)), (.62, (0, .10, .25), (.08, 0, 0)), (.80, *P["Body"]), (1, (0, .27, .38), (.13, 0, 0))],
        "Chest": R((0, -.05, 0, 0), (.24, -.42, 0, 0), (.36, -.34, 0, 0), (.64, .26, 0, 0), (.82, *P["Chest"]), (1, .42, 0, 0)),
        "Head": R((0, 0, 0, 0), (.22, .26, 0, 0), (.40, .30, 0, 0), (.66, .06, 0, 0), (.82, *P["Head"]), (1, .10, 0, 0)),
        "Jaw": R((0, 0, 0, 0), (.24, -.05, 0, 0), (.5, -.12, 0, 0), (.72, -.50, 0, 0), (1, *P["Jaw"])),
    }
    pair(K, "Arm", R((0, .1, 0, .08), (.25, -.62, 0, .34), (.35, -.50, 0, .40), (.50, 1.10, 0, .50), (.66, 2.55, 0, .22), (.82, *P["Arm"]), (1, 2.78, 0, -.02)))
    pair(K, "Fore", R((0, .25, 0, 0), (.25, .55, 0, 0), (.36, .60, 0, 0), (.52, 1.00, 0, 0), (.70, .95, 0, 0), (.84, *P["Fore"]), (1, .85, 0, 0)))
    pair(K, "Hand", R((0, .05, 0, 0), (.30, -.20, 0, 0), (.60, .10, 0, 0), (1, *P["Hand"])))
    heel = [(0, 0, 0, 0, 0), (.40, 0, 0, 0, 0), (.66, 0, 0, 0, -.22), (.82, 0, 0, 0, P["foot"]), (1, 0, 0, 0, -.36)]
    feet(K, heel, heel)
    return K, 1.0, False


TIRED = ((0, -1.30, -1.10), -.42, -.52)  # тело, наклон таза, наклон груди: стоит, опершись на кулаки


def down(t, body, tilt, chest, y=0):
    return t, fists((body[1], body[2], tilt), chest, GROUND + y, HIT_Z)


def slam():
    """Секунды от удара сервера: кулаки на земле в .07, вминается, отдача; в конце стоит, опершись на кулаки."""
    body = [(.07, (0, -1.35, -1.25), -.48, -.62), (.12, (0, -1.62, -1.35), -.52, -.72), (.24, (0, -1.10, -1.10), -.40, -.50), (.38, (0, -1.42, -1.18), -.45, -.58), (.80, *TIRED)]
    K = {
        "Body": [(0, (0, .27, .38), (.13, 0, 0)), (.03, (0, -.15, -.25), (-.05, 0, 0))] + [(t, p, (rx, 0, 0)) for t, p, rx, _ in body],
        "Chest": R((0, .42, 0, 0), (.03, .10, 0, 0), *[(t, c, 0, 0) for t, _, _, c in body]),
        "Head": R((0, .10, 0, 0), (.05, .30, 0, 0), (.11, -.10, 0, 0), (.24, .42, 0, 0), (.42, .10, 0, 0), (.80, -.05, 0, 0)),
        "Jaw": R((0, -.42, 0, 0), (.07, -.55, 0, 0), (.26, -.48, 0, 0), (.50, -.15, 0, 0), (.80, -.20, 0, 0)),
    }
    solved = [down(t, p, rx, c) for t, p, rx, c in body]
    pair(K, "Arm", R((0, 2.78, 0, -.02), (.03, 2.35, 0, .02), *[(t, a, 0, .06) for t, (a, _) in solved]))
    pair(K, "Fore", R((0, .85, 0, 0), (.03, .55, 0, 0), *[(t, f, 0, 0) for t, (_, f) in solved]))
    pair(K, "Hand", R((0, .20, 0, 0), (.07, 0, 0, 0), (.80, 0, 0, 0)))
    heel = [(0, 0, 0, 0, -.36), (.07, 0, 0, 0, -.12), (.80, 0, 0, 0, -.12)]
    feet(K, heel, heel)
    return K, .80, False


def tired():
    """Раскрылся после удара: опирается на кулаки и тяжело дышит, голова висит."""
    p, tilt, c = TIRED
    body = [(0, p, tilt, c), (.30, (.10, p[1] + .34, p[2] + .12), tilt + .05, c + .16), (.42, (.10, p[1] + .32, p[2] + .12), tilt + .05, c + .14), (.80, (-.06, p[1] - .06, p[2]), tilt - .01, c - .03)]
    K = {
        "Body": [(t, q, (rx, 0, 0)) for t, q, rx, _ in body], "Chest": R(*[(t, x, 0, 0) for t, _, _, x in body]),
        "Head": R((0, -.05, 0, 0), (.34, .22, .06, .03), (.80, -.16, -.05, -.02)), "Jaw": R((0, -.20, 0, 0), (.32, -.42, 0, 0), (.80, -.14, 0, 0)),
    }
    solved = [down(t, q, rx, x) for t, q, rx, x in body]
    pair(K, "Arm", R(*[(t, a, 0, .06) for t, (a, _) in solved]))
    pair(K, "Fore", R(*[(t, f, 0, 0) for t, (_, f) in solved]))
    pair(K, "Hand", R((0, 0, 0, 0)))
    feet(K, [(0, 0, 0, 0, -.12)], [(0, 0, 0, 0, -.12)])
    return K, 1.25, True


# ---------------------------------------------------------------- бросок валуна
FLY = .71  # доля замаха, с которой валун летит (StrikeFx.boulder: последние .38 с из 1.3)


def throw_windup():
    """Доли замаха: зачерпывает правой у земли, вскидывает валун над плечом, левой целится; рука хлещет к FLY."""
    K = {
        "Body": [(0, (0, -.25, 0), (0, 0, 0)), (.15, (.35, -.85, -.10), (-.12, -.16, .05)), (.36, (.42, -.40, .35), (.06, -.26, .03)), (.60, (.48, -.36, .55), (.09, -.34, .02)), (.68, (.40, -.34, .50), (.08, -.30, 0)),
                 (.76, (-.20, -.62, -.70), (-.12, .22, -.03)), (.84, (-.30, -.80, -.95), (-.16, .30, -.04)), (1, (-.24, -.72, -.88), (-.12, .26, -.03))],
        "Chest": R((0, 0, 0, 0), (.15, -.34, -.30, .06), (.36, .16, -.40, .06), (.60, .26, -.52, .08), (.675, .28, -.56, .08), (.75, -.22, .22, -.06), (.83, -.50, .52, -.10), (1, -.42, .46, -.08)),
        "Head": R((0, 0, 0, 0), (.15, .20, .22, 0), (.38, .06, .50, 0), (.62, -.04, .66, 0), (.70, .06, .60, 0), (.80, .36, -.46, 0), (1, .34, -.46, 0)),
        "Jaw": R((0, 0, 0, 0), (.4, -.10, 0, 0), (.66, -.22, 0, 0), (.75, -.55, 0, 0), (1, -.35, 0, 0)),
        "ArmR": R((0, .1, 0, .08), (.15, 1.05, 0, .24), (.26, 1.50, 0, .42), (.38, 2.75, 0, .16), (.60, 3.02, 0, .05), (.68, 3.10, 0, .05), (.74, 2.10, 0, 0), (.80, 1.25, 0, -.10), (.88, .95, 0, -.22), (1, .95, 0, -.20)),
        "ForeR": R((0, .25, 0, 0), (.06, .62, 0, 0), (.15, .50, 0, 0), (.26, 1.10, 0, 0), (.40, .55, 0, 0), (.68, .80, 0, 0), (.745, .15, 0, 0), (.84, .30, 0, 0), (1, .45, 0, 0)),
        "HandR": R((0, .05, 0, 0), (.15, .35, 0, 0), (.42, -.20, 0, 0), (.68, -.32, 0, 0), (.76, .35, 0, 0), (1, .20, 0, 0)),
        "ArmL": R((0, .1, 0, -.08), (.15, .15, 0, -.35), (.40, 1.10, 0, -.18), (.62, 1.42, 0, -.12), (.70, 1.25, 0, -.18), (.78, -.10, 0, -.42), (.88, -.55, 0, -.38), (1, -.45, 0, -.34)),
        "ForeL": R((0, .25, 0, 0), (.15, .45, 0, 0), (.42, .30, 0, 0), (.66, .18, 0, 0), (.80, .75, 0, 0), (1, .70, 0, 0)),
        "HandL": R((0, .05, 0, 0), (1, .10, 0, 0)),
    }
    # левая поднимается перед броском и врубается вперёд ровно к рывку руки; правая дотягивается носком
    feet(K, [(0, 0, 0, 0, 0), (.44, 0, 0, 0, 0), (.56, 0, .55, -.25, .10), (.66, 0, .62, -.80, .18), (.725, 0, 0, -1.45, .12), (.76, 0, 0, -1.45, 0), (1, 0, 0, -1.45, 0)],
         [(0, 0, 0, 0, 0), (.68, 0, 0, 0, 0), (.80, 0, 0, 0, -.55), (1, 0, 0, 0, -.50)])
    return K, 1.0, False


def throw():
    """Секунды от падения валуна: провожает взглядом, подбирает ногу и выпрямляется."""
    K = {
        "Body": [(0, (-.24, -.72, -.88), (-.12, .26, -.03)), (.12, (-.22, -.80, -.86), (-.13, .24, -.03)), (.36, (.10, -.50, -.30), (-.05, .08, .03)), (.60, (0, -.25, 0), (0, 0, 0)), (.75, (0, -.22, 0), (0, 0, 0))],
        "Chest": R((0, -.42, .46, -.08), (.12, -.46, .42, -.08), (.40, -.10, .06, .02), (.75, -.03, 0, 0)), "Head": R((0, .34, -.46, 0), (.14, .36, -.40, 0), (.44, .08, -.04, 0), (.75, 0, 0, 0)),
        "Jaw": R((0, -.35, 0, 0), (.30, -.10, 0, 0), (.75, 0, 0, 0)),
        "ArmR": R((0, .95, 0, -.20), (.14, .95, 0, -.18), (.45, .20, 0, .10), (.75, .10, 0, .08)), "ForeR": R((0, .45, 0, 0), (.45, .45, 0, 0), (.75, .25, 0, 0)), "HandR": R((0, .20, 0, 0), (.75, .05, 0, 0)),
        "ArmL": R((0, -.45, 0, -.34), (.40, -.05, 0, -.16), (.75, .10, 0, -.08)), "ForeL": R((0, .70, 0, 0), (.75, .25, 0, 0)), "HandL": R((0, .10, 0, 0), (.75, .05, 0, 0)),
    }
    feet(K, [(0, 0, 0, -1.45, 0), (.18, 0, 0, -1.45, -.10), (.33, 0, .45, -.75, -.25), (.48, 0, 0, 0, 0), (.75, 0, 0, 0, 0)], [(0, 0, 0, 0, -.50), (.14, 0, 0, 0, -.44), (.32, 0, 0, 0, 0), (.75, 0, 0, 0, 0)])
    return K, .75, False


# ---------------------------------------------------------------- оглушён, гибель
def stun():
    """Шатается: корпус ходит по кругу, голова болтается следом, руки висят."""
    K = {
        "Body": [(0, (.42, -.50, .10), (.05, .06, -.10)), (.25, (0, -.72, -.20), (-.08, 0, 0)), (.5, (-.42, -.50, .10), (.05, -.06, .10)), (.75, (0, -.62, .30), (.10, 0, 0))],
        "Chest": R((.06, .02, 0, -.10), (.31, -.22, .06, 0), (.56, .02, 0, .10), (.81, .16, -.06, 0)), "Head": R((.12, .02, .10, -.26), (.38, -.28, 0, 0), (.62, .02, -.10, .26), (.88, .24, 0, 0)),
        "Jaw": R((0, -.30, 0, 0), (.5, -.38, 0, 0)),
        "ArmL": R((.10, .02, 0, -.42), (.36, .34, 0, -.20), (.60, .02, 0, -.12), (.86, -.22, 0, -.26)), "ArmR": R((.10, .02, 0, .12), (.36, .34, 0, .20), (.60, .02, 0, .42), (.86, -.22, 0, .26)),
        "ForeL": R((.14, .15, 0, 0), (.5, .40, 0, 0)), "ForeR": R((.0, .40, 0, 0), (.64, .15, 0, 0)), "HandL": R((0, 0, 0, 0)), "HandR": R((0, 0, 0, 0)),
    }
    feet(K, STAND, STAND)
    return K, 1.8, True


def death():
    """Ноги подламываются, рушится на колени и падает ничком."""
    K = {
        "Body": [(0, (0, -.25, 0), (0, 0, 0)), (.07, (0, -.10, .30), (.14, .05, 0)), (.20, (0, -1.55, .10), (-.05, .06, .03)), (.27, (0, -1.75, -.10), (-.22, .06, .03)), (.42, (0, -3.35, -1.35), (-1.20, .06, .02)), (.47, (0, -3.62, -1.60), (-1.42, .06, 0)), (.60, (0, -3.62, -1.60), (-1.44, .06, 0))],
        "Chest": R((0, 0, 0, 0), (.08, .22, .08, 0), (.22, -.20, 0, 0), (.40, .10, 0, 0), (.48, -.06, 0, 0), (.60, -.04, 0, 0)), "Head": R((0, 0, 0, 0), (.08, .30, .20, 0), (.24, -.30, .10, 0), (.44, .30, .25, 0), (.60, .10, .45, 0)),
        "Jaw": R((0, 0, 0, 0), (.08, -.60, 0, 0), (.30, -.35, 0, 0), (.60, -.25, 0, 0)),
        "ArmL": R((0, .1, 0, -.08), (.10, .30, 0, -.60), (.26, .20, 0, -.40), (.42, 1.60, 0, -.55), (.60, 2.30, 0, -.60)), "ArmR": R((0, .1, 0, .08), (.10, .30, 0, .55), (.26, .35, 0, .30), (.42, 1.90, 0, .40), (.60, 2.55, 0, .35)),
        "ForeL": R((0, .25, 0, 0), (.12, .60, 0, 0), (.42, .70, 0, 0), (.60, .35, 0, 0)), "ForeR": R((0, .25, 0, 0), (.12, .60, 0, 0), (.42, .50, 0, 0), (.60, .20, 0, 0)), "HandL": R((0, 0, 0, 0)), "HandR": R((0, 0, 0, 0)),
    }
    feet(K, [(0, 0, 0, 0, 0), (.09, 0, 0, 0, 0), (.22, 0, 0, .55, -.75), (.42, 0, .20, 1.10, -1.20), (.60, 0, .25, 1.35, -1.35)], [(0, 0, 0, 0, 0), (.11, 0, 0, 0, 0), (.24, 0, 0, .75, -.80), (.42, 0, .20, 1.25, -1.20), (.60, 0, .25, 1.50, -1.35)])
    return K, .60, False


ACTIONS = {"Idle": idle, "Guard": guard, "Walk": walk, "SlamWindup": slam_windup, "Slam": slam, "Tired": tired, "ThrowWindup": throw_windup, "Throw": throw, "Stun": stun, "Death": death}
SHARES = {"SlamWindup": 1.1, "ThrowWindup": 1.3}  # с такой длиной замах виден в Blender, игра растягивает его на время сервера


# ---------------------------------------------------------------- сборка файла
def build(glb, out):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.abspath(glb))
    mesh = next(o for o in bpy.data.objects if o.type == "MESH" and o.vertex_groups)
    world = mesh.matrix_world.copy()
    mesh.parent = None
    mesh.matrix_world = world
    for m in list(mesh.modifiers):
        mesh.modifiers.remove(m)
    for o in list(bpy.data.objects):
        if o != mesh:
            bpy.data.objects.remove(o)
    mesh.name = "Голем"
    data = bpy.data.armatures.new("Скелет")
    rig = bpy.data.objects.new("Скелет", data)
    scene = bpy.context.scene
    scene.collection.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    E = data.edit_bones
    tails = {"Body": (0, .8, 0), "Chest": (0, 1.6, 0), "Head": (0, 3.4, -.68), "Jaw": (0, 1.7, -1.7)}
    for n, p in AT.items():
        b = E.new(n)
        b.head = wm.vec(p)
        kid = {"Arm": "Fore", "Fore": "Hand", "Leg": "Shin", "Shin": "Foot"}.get(n[:-1])
        b.tail = wm.vec(tails.get(n) or (AT[kid + n[-1]] if kid else (p[0], p[1], p[2] - 1.2) if n[:4] == "Foot" else (p[0], p[1] - 1.9, p[2])))
    for n, up in UP.items():
        E[n].parent = E[up]
    for lr in "LR":
        p = AT["Foot" + lr]
        h = E.new("Hold" + lr)  # ручка стопы
        h.head, h.tail, h.use_deform = E["Foot" + lr].head, E["Foot" + lr].tail, False
        h = E.new("Knee" + lr)  # куда смотрит колено
        h.head, h.tail, h.use_deform = wm.vec((p[0], AT["Shin" + lr][1], -7)), wm.vec((p[0], AT["Shin" + lr][1] + .6, -7)), False
    for b in E:
        b.align_roll(wm.vec((0, 1, 0)) if abs((b.tail - b.head).normalized().z) < .7 else wm.vec((0, 0, -1)))
    bpy.ops.object.mode_set(mode="OBJECT")
    mesh.modifiers.new("Скелет", "ARMATURE").object = rig
    data.display_type, rig.show_in_front = "STICK", True
    P = rig.pose.bones
    for lr in "LR":
        c = P["Shin" + lr].constraints.new("IK")
        c.target, c.subtarget, c.chain_count, c.pole_target, c.pole_subtarget = rig, "Hold" + lr, 2, rig, "Knee" + lr
        best = None  # угол цели колена подбираем: в покое нога стоит как в модели
        for a in range(-180, 180, 5):
            c.pole_angle = math.radians(a)
            P["Hold" + lr].location = (0, 0, 0)
            bpy.context.view_layer.update()
            d = (P["Shin" + lr].matrix.to_3x3() - P["Shin" + lr].bone.matrix_local.to_3x3())
            e = sum(v * v for r in d for v in r)
            if best is None or e < best[0]:
                best = (e, c.pole_angle)
        c.pole_angle = best[1]
        c = P["Foot" + lr].constraints.new("COPY_ROTATION")
        c.target, c.subtarget = rig, "Hold" + lr
    for name in ("Ручки", "Кости"):
        data.collections.new(name)
    for b in data.bones:
        hand = b.name[:4] in ("Hold", "Knee")
        data.collections["Ручки" if hand else "Кости"].assign(b)
        b.color.palette = "THEME09" if hand else "THEME04"
    for b in P:
        b.rotation_mode = "QUATERNION"
    scene.render.fps = FPS
    rig.animation_data_create()
    for name, make in ACTIONS.items():
        K, length, loop = make()
        frames = SHARES.get(name, length) * FPS
        act = bpy.data.actions.new(name)
        act.use_fake_user = True
        rig.animation_data.action = act
        for b in P:
            b.matrix_basis = Matrix()
        for bone, rows in K.items():
            b = P[bone.replace("Foot", "Hold")]
            rest = b.bone.matrix_local.to_3x3()
            last = None
            for row in sorted(rows, key=lambda r: r[0]):
                f = row[0] * frames if loop or name in SHARES else row[0] * FPS
                q = (rest.transposed() @ wm.turn(row[-1]) @ rest).to_quaternion()
                if last and last.dot(q) < 0:
                    q.negate()
                last = q
                b.rotation_quaternion = q
                b.keyframe_insert("rotation_quaternion", frame=f)
                if len(row) == 3:
                    b.location = rest.transposed() @ wm.vec(row[1])
                    b.keyframe_insert("location", frame=f)
        for fc in wm.curves(act):
            if loop:  # круг замыкается: крайние ключи повторены за его концами
                pts = [tuple(k.co) for k in fc.keyframe_points]
                for x, y in pts[-2:]:
                    fc.keyframe_points.insert(x - frames, y)
                for x, y in pts[:2]:
                    fc.keyframe_points.insert(x + frames, y)
            for k in fc.keyframe_points:
                k.interpolation = "BEZIER"
                k.handle_left_type = k.handle_right_type = "AUTO_CLAMPED"
            fc.update()
        act.use_frame_range = True
        act.frame_start, act.frame_end, act.use_cyclic = 0, frames, loop
    rig.animation_data.action = bpy.data.actions["Walk"]
    scene.frame_start, scene.frame_end = 0, round(WALK_LEN * FPS) - 1
    light = bpy.data.objects.new("Солнце", bpy.data.lights.new("Солнце", "SUN"))
    light.data.energy, light.rotation_euler = 3, (.7, .2, .5)
    scene.collection.objects.link(light)
    bpy.ops.mesh.primitive_plane_add(size=60, location=(0, 0, GROUND))
    bpy.context.object.name, bpy.context.object.hide_select = "Земля", True
    bpy.ops.file.pack_all()
    bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(out), compress=True)
    print("собран", out)


# ---------------------------------------------------------------- перенос в игру
def sample(rig):
    """Кадр: Body (сдвиг и углы), кости BONES (углы), стопы L и R (место подошвы, наклон)."""
    D, A = {}, {}
    for b in rig.pose.bones:
        rest = b.bone.matrix_local
        D[b.name] = wm.M.transposed() @ (b.matrix.to_3x3().normalized() @ rest.to_3x3().transposed()) @ wm.M
        A[b.name] = wm.M.transposed() @ (b.matrix.translation - rest.translation)
    row = [*A["Body"], *wm.angles(D["Body"])]
    for n in BONES:
        row += wm.angles(D[UP[n]].transposed() @ D[n])
    for lr in "LR":
        x, y, z = A["Hold" + lr]
        p = wm.angles(D["Hold" + lr])[0]
        dy, dz = roll(p)
        row += [x, max(0, y - dy), z - dz, p]
    return row


def export(path):
    bpy.ops.wm.open_mainfile(filepath=os.path.abspath(path))
    rig = next(o for o in bpy.data.objects if o.type == "ARMATURE" and "HoldL" in o.pose.bones)
    scene, out = bpy.context.scene, []
    for name in ACTIONS:
        act = bpy.data.actions[name]
        rig.animation_data.action = act
        first, last, loop = act.frame_start, act.frame_end, act.use_cyclic
        slow = name in ("Idle", "Guard", "Tired", "Stun")
        n = max(2, round((last - first) / (6 if slow else 2)))
        rows = []
        for i in range(n if loop else n + 1):
            f = first + (last - first) * i / n
            scene.frame_set(int(f), subframe=f - int(f))
            rows.append("\t\t{ " + ", ".join(wm.number(x) for x in sample(rig)) + " }")
        length = 1 if name in SHARES else (last - first) / scene.render.fps
        out.append("\t%s = { len = %.3f, loop = %s, frames = {\n%s,\n\t} }," % (name, length, "true" if loop else "false", ",\n".join(rows)))
        print("%-12s %.3f с, кадров %d" % (name, length, len(rows)))
    head = """-- ModuleScript "ForestClips" -> StarterPlayerScripts.Client
-- Движения лагерного голема (лесной страж), поставлены в Blender. Файл пишет tools/hdcloud/golem_motion.py, играет ForestPose.
-- Кадр: Body (x y z rx ry rz), %s (rx ry rz), стопы L и R (место подошвы x y z от покоя, наклон).
-- len у замахов 1: игра растягивает их на время сервера.
return {
""" % ", ".join(BONES)
    open(CLIPS, "w", encoding="utf8").write(head + "\n".join(out) + "\n}\n")


if __name__ == "__main__":
    a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    if len(a) == 3 and a[0] == "build":
        build(a[1], a[2])
    elif len(a) == 2 and a[0] == "export":
        export(a[1])
    else:
        sys.exit(__doc__)
