"""Движения волка в Blender: файл .blend со скелетом и ручками лап → клипы в src/client/BeastClips.lua.

    python3 tools/hdcloud/wolf_motion.py build  МОДЕЛЬ.glb volk.blend     собрать файл заново из ключей ниже (стирает правки в нём)
    python3 tools/hdcloud/wolf_motion.py export volk.blend                перенести движения из файла в игру

Нужен Python с модулем bpy (pip install bpy) или сам Blender: blender -b -P wolf_motion.py -- export volk.blend

В файле у каждого движения своё действие (Action). Тело, спину, шею, голову, пасть и хвост крутят сами кости, лапу
ставит ручка Foot*: она держит стопу на месте, а колено и бедро подстраиваются. Pivot* внутри неё наклоняет пятку.
Правку ключей в Blender забирает export; игра берёт каналы BeastPose, а не кости, поэтому лапы стоят на настоящей земле.

Углы и сдвиги в таблицах — в осях игры (перёд -Z, правый бок +X, верх +Y), в радианах и стадах при scale = 1.
"""
import math, os, re, sys

import bpy
from mathutils import Matrix, Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
CLIPS = os.path.join(ROOT, "src", "client", "BeastClips.lua")
FPS = 60
KIND, TITLE, GROUND = "wolf", "Волк", -2.2  # раздел в BeastClips.lua, имя модели в файле, земля. Кабан (boar_motion.py) подставляет своё
SECONDS, SHARES = {"Pounce"}, {"PounceWindup"}  # ключи в секундах; замах: доли, которые игра растягивает
M = Matrix(((-1, 0, 0), (0, 0, 1), (0, 1, 0)))  # оси игры → оси Blender
LEGS = ("FL", "FR", "BL", "BR")

# Суставы: те же, что WOLF в BeastPose.lua
AT = {
    "Body": (0, 0, 0), "Chest": (0, -.10, -.19), "Hips": (0, -.30, .43), "Neck": (0, .28, -1.22), "Head": (0, .56, -1.65), "Jaw": (0, .28, -2.15),
    "Tail": (0, -.48, 1.50), "TailTip": (0, -.99, 2.64), "EarL": (-.52, .94, -1.91), "EarR": (.52, .94, -1.91),
}
UP = {"Chest": "Body", "Hips": "Body", "Neck": "Chest", "Head": "Neck", "Jaw": "Head", "Tail": "Hips", "TailTip": "Tail", "EarL": "Head", "EarR": "Head"}
CHAIN = ("Leg", "Shin", "Hock", "Paw")
for fb, pts in {"F": ((.59, -.41, -.88), (.53, -1.17, -.63), (.52, -1.61, -.83), (.55, -1.92, -.91)),
                "B": ((.40, -.48, .78), (.50, -1.10, .71), (.46, -1.51, 1.26), (.55, -1.92, 1.19))}.items():
    for lr, side in (("L", -1), ("R", 1)):
        up = "Chest" if fb == "F" else "Hips"
        for part, (x, y, z) in zip(CHAIN, pts):
            AT[part + fb + lr], UP[part + fb + lr] = (side * x, y, z), up
            up = part + fb + lr
TAILS = {"Body": (0, .35, 0), "Chest": (0, .20, -1.1), "Hips": (0, -.35, 1.3), "Neck": AT["Head"], "Head": (0, .45, -3.2), "Jaw": (0, .05, -3.0),
         "Tail": AT["TailTip"], "TailTip": (0, -1.0, 4.0), "EarL": (-.75, 1.6, -1.85), "EarR": (.75, 1.6, -1.85)}

# ---------------------------------------------------------------- бег
# Галоп хищника (rotary gallop): задние одна за другой, вытянутый полёт, передние одна за другой, собранный полёт.
# Доли круга: когда лапа встала и когда оторвалась.
STANCE = {"BL": (.00, .21), "BR": (.075, .285), "FR": (.42, .63), "FL": (.505, .715)}
RUN_LEN = .467  # длина круга при родной скорости, с
RUN_SPEED = 17.0  # скорость волка в игре, стадов в секунду


def run():
    sweep = RUN_SPEED * RUN_LEN * .21  # сколько тело проходит над стоящей стопой
    K = {}
    # тело: (доля круга, сдвиг y, сдвиг z, наклон, рыскание, крен). Выше всего в полётах, ниже всего над опорой
    body = [(.02, -.10, .02, .00, .03, .02), (.14, -.19, .00, .06, .02, .03), (.26, -.05, -.05, .13, -.01, .01), (.355, .15, -.06, .09, -.03, -.01),
            (.47, -.03, -.03, -.04, -.03, -.03), (.60, -.17, .02, -.13, .00, -.03), (.73, -.02, .05, -.13, .03, .00), (.86, .14, .05, -.07, .04, .01)]
    K["Body"] = [(u, (0, y, z), (rx, ry, rz)) for u, y, z, rx, ry, rz in body]
    # спина: собрана перед толчком задних (.93), распрямлена в вытянутом полёте (.34)
    K["Hips"] = [(.93, (.40, -.05, 0)), (.08, (.24, -.05, .05)), (.22, (-.06, .02, .03)), (.34, (-.28, .05, -.02)), (.50, (-.10, .03, -.04)), (.66, (.08, 0, -.02)), (.80, (.30, -.04, 0))]
    K["Chest"] = [(.92, (-.26, .03, 0)), (.08, (-.12, .04, -.02)), (.22, (.07, 0, 0)), (.35, (.22, -.04, .02)), (.48, (.10, -.05, .05)), (.62, (-.06, .02, -.03)), (.78, (-.22, .05, -.03))]
    # голова летит ровно: шея снимает качание тела и груди, в вытянутом полёте тянется вперёд
    K["Neck"] = [(.02, (.04, 0, 0)), (.14, (-.05, 0, 0)), (.26, (-.20, 0, 0)), (.36, (-.30, 0, 0)), (.48, (-.09, 0, 0)), (.60, (.10, 0, 0)), (.73, (.18, 0, 0)), (.88, (.16, 0, 0))]
    K["Head"] = [(.04, (.05, 0, 0)), (.20, (-.02, 0, 0)), (.36, (-.06, 0, 0)), (.54, (.06, 0, 0)), (.70, (.16, 0, 0)), (.88, (.12, 0, 0))]
    K["Jaw"] = [(.10, (-.16, 0, 0)), (.36, (-.34, 0, 0)), (.60, (-.12, 0, 0)), (.86, (-.26, 0, 0))]
    for e in "LR":
        K["Ear" + e] = [(.10, (-.50, 0, 0)), (.36, (-.70, 0, 0)), (.60, (-.42, 0, 0)), (.86, (-.60, 0, 0))]
    # хвост — противовес: вытянут назад, волна доходит до кончика позже
    K["Tail"] = [(.05, (-.42, .05, 0)), (.30, (-.22, -.04, 0)), (.55, (-.16, -.06, 0)), (.80, (-.46, .04, 0))]
    K["TailTip"] = [(.14, (.10, .08, 0)), (.40, (.24, -.04, 0)), (.66, (.02, -.10, 0)), (.90, (-.10, .04, 0))]
    for n, (on, off) in STANCE.items():
        front, side = n[0] == "F", -1 if n[1] == "L" else 1
        x = -side * (.20 if front else .06)  # на бегу лапы идут почти по одной линии
        far = -.92 if front else -1.45  # где встаёт
        lo, sw = far + sweep, 1 - (off - on)
        air = lambda k: (off + sw * k) % 1
        st = lambda k: on + (off - on) * k
        if front:
            foot = [(st(0), (x, 0, far), .10, .34), (st(.5), (x, 0, (far + lo) / 2), 0, -.02), (st(1), (x, 0, lo), -.35, -.55),
                    (air(.10), (x, .26, lo + .22), -1.15, -.95), (air(.26), (x, .62, lo - .15), -1.75, -.95), (air(.44), (x, .74, -.10), -1.60, -.35),
                    (air(.62), (x, .66, -.92), -.95, .50), (air(.80), (x, .55, -1.50), -.25, .74), (air(.92), (x, .26, -1.36), .14, .54)]
        else:
            foot = [(st(0), (x, 0, far), .10, .52), (st(.5), (x, 0, (far + lo) / 2), 0, .22), (st(1), (x, 0, lo), -.55, -.42),
                    (air(.09), (x, .36, lo + .62), -1.25, -.85), (air(.20), (x, .64, lo + .78), -1.60, -.95), (air(.42), (x, .62, .10), -1.35, -.15),
                    (air(.62), (x, .56, -1.10), -.75, .62), (air(.80), (x, .36, -1.78), -.05, .86), (air(.92), (x, .12, -1.70), .16, .74)]
        K["Foot" + n] = [(u, p, (toe, 0, 0)) for u, p, toe, _ in foot]
        K["Hock" + n] = [(u, (h, 0, 0)) for u, _, _, h in foot]
    return K, RUN_LEN, True


# ---------------------------------------------------------------- бросок
# Замах: доли 0..1, игра растягивает их на время замаха. Вес уходит на задние, волк замирает и выстреливает.
def windup():
    K = {
        "Body": [(0, (0, 0, 0), (0, 0, 0)), (.30, (0, -.34, .42), (-.10, 0, 0)), (.62, (0, -.46, .62), (-.07, 0, 0)), (.80, (0, -.58, .80), (.02, 0, 0)), (.90, (0, -.24, .18), (.20, 0, 0)), (1, (0, .22, -.95), (.30, 0, 0))],
        "Hips": [(0, (0, 0, 0)), (.30, (.10, 0, 0)), (.62, (.24, 0, 0)), (.80, (.40, 0, 0)), (.90, (.12, 0, 0)), (1, (-.18, 0, 0))],
        "Chest": [(0, (0, 0, 0)), (.30, (-.22, 0, 0)), (.62, (-.28, 0, 0)), (.80, (-.26, 0, 0)), (.90, (.02, 0, 0)), (1, (.16, 0, 0))],
        "Neck": [(0, (0, 0, 0)), (.30, (-.10, 0, 0)), (.62, (-.12, 0, 0)), (.80, (-.02, 0, 0)), (.92, (-.14, 0, 0)), (1, (-.30, 0, 0))],
        "Head": [(0, (0, 0, 0)), (.30, (.34, 0, 0)), (.62, (.38, 0, 0)), (.80, (.26, 0, 0)), (.92, (.02, 0, 0)), (1, (-.02, 0, 0))],
        "Jaw": [(0, (0, 0, 0)), (.30, (-.10, 0, 0)), (.62, (-.16, 0, 0)), (.80, (-.22, 0, 0)), (.90, (-.45, 0, 0)), (1, (-.95, 0, 0))],
        "EarL": [(0, (0, 0, 0)), (.30, (-.45, 0, 0)), (.80, (-.75, 0, 0)), (1, (-.95, 0, 0))],
        "Tail": [(0, (0, 0, 0)), (.30, (-.20, 0, 0)), (.62, (-.24, .06, 0)), (.80, (-.36, -.04, 0)), (1, (.02, 0, 0))],
        "TailTip": [(0, (0, 0, 0)), (.36, (.06, .14, 0)), (.62, (.06, -.16, 0)), (.84, (-.04, 0, 0)), (1, (-.22, 0, 0))],
    }
    K["EarR"] = K["EarL"]
    # передние отрываются раньше: сначала одна, следом вторая. Задние толкают до конца
    foot("FL", K, [(0, 0, 0, 0, 0, 0), (.80, 0, 0, 0, 0, 0), (.90, .04, .22, -.05, -.7, -.35), (1, .10, .62, -1.15, -.9, .30)])
    foot("FR", K, [(0, 0, 0, 0, 0, 0), (.77, 0, 0, 0, 0, 0), (.88, -.04, .30, -.20, -.8, -.25), (1, -.10, .70, -1.45, -.7, .45)])
    foot("BL", K, [(0, 0, 0, 0, 0, 0), (.36, 0, 0, 0, 0, 0), (.44, 0, .16, -.18, -.5, .1), (.52, 0, 0, -.34, 0, .15), (.88, 0, 0, -.34, 0, .10), (1, 0, 0, -.34, -.75, -.62)])
    foot("BR", K, [(0, 0, 0, 0, 0, 0), (.52, 0, 0, 0, 0, 0), (.60, 0, .16, -.10, -.5, .1), (.68, 0, 0, -.20, 0, .10), (.88, 0, 0, -.20, 0, .08), (1, 0, 0, -.20, -.70, -.55)])
    return K, 1.0, False


# Укус: секунды от удара сервера. Касание около .10–.16, дальше две рывка головой, отпускает и отходит к своему месту
def strike():
    K = {
        "Body": [(0, (0, .22, -.95), (.30, 0, 0)), (.07, (0, .40, -1.85), (.12, 0, 0)), (.14, (0, .02, -2.42), (-.12, 0, 0)), (.21, (0, -.42, -2.46), (-.20, .02, .02)), (.31, (.06, -.36, -2.18), (-.08, -.05, -.05)),
                 (.42, (-.04, -.42, -1.76), (.04, .05, .04)), (.54, (0, -.30, -1.10), (.05, -.02, -.02)), (.67, (0, -.24, -.44), (.00, .02, .02)), (.80, (0, -.16, -.04), (-.02, 0, 0)), (1.05, (0, 0, 0), (0, 0, 0))],
        "Hips": [(0, (-.18, 0, 0)), (.07, (-.26, 0, 0)), (.14, (.02, 0, 0)), (.22, (.34, .04, 0)), (.32, (.22, -.12, .04)), (.42, (.28, .10, -.04)), (.54, (.16, -.06, 0)), (.67, (.12, .05, 0)), (.80, (.08, 0, 0)), (1.05, (0, 0, 0))],
        "Chest": [(0, (.16, 0, 0)), (.07, (.10, 0, 0)), (.14, (-.16, 0, 0)), (.22, (-.30, .06, .03)), (.30, (-.16, -.20, -.12)), (.40, (-.18, .20, .12)), (.52, (-.12, -.06, 0)), (.67, (-.12, .05, 0)), (.80, (-.10, 0, 0)), (1.05, (0, 0, 0))],
        "Neck": [(0, (-.30, 0, 0)), (.07, (-.20, 0, 0)), (.13, (-.04, 0, 0)), (.20, (.06, .04, 0)), (.29, (.10, -.20, -.12)), (.39, (.08, .22, .14)), (.50, (.02, 0, 0)), (.80, (.0, 0, 0)), (1.05, (0, 0, 0))],
        "Head": [(0, (-.02, 0, 0)), (.07, (.04, 0, 0)), (.13, (-.06, 0, 0)), (.20, (.12, .10, .10)), (.29, (.16, -.34, -.34)), (.39, (.12, .36, .36)), (.48, (.20, -.05, -.06)), (.62, (.16, 0, 0)), (.80, (.12, 0, 0)), (1.05, (0, 0, 0))],
        "Jaw": [(0, (-.95, 0, 0)), (.06, (-1.05, 0, 0)), (.10, (-.80, 0, 0)), (.14, (0, 0, 0)), (.40, (0, 0, 0)), (.47, (-.42, 0, 0)), (.56, (-.14, 0, 0)), (.70, (-.28, 0, 0)), (.84, (-.08, 0, 0)), (1.05, (0, 0, 0))],
        "EarL": [(0, (-.95, 0, 0)), (.20, (-1.0, 0, 0)), (.60, (-.80, 0, 0)), (1.05, (0, 0, 0))],
        "Tail": [(0, (.02, 0, 0)), (.10, (.14, 0, 0)), (.22, (-.46, 0, 0)), (.33, (-.36, .18, 0)), (.45, (-.30, -.18, 0)), (.62, (-.22, .08, 0)), (1.05, (0, 0, 0))],
        "TailTip": [(0, (-.22, 0, 0)), (.12, (.18, 0, 0)), (.26, (-.32, 0, 0)), (.38, (-.10, .26, 0)), (.50, (-.04, -.26, 0)), (.70, (0, .10, 0)), (1.05, (0, 0, 0))],
    }
    K["EarR"] = K["EarL"]
    # передние ловят вес врозь, задние догоняют и садятся под брюхо; назад — по одной, крест-накрест
    foot("FL", K, [(0, .10, .62, -1.15, -.9, .30), (.07, .04, .46, -2.05, -.1, .55), (.13, -.06, 0, -2.60, .1, .30), (.36, -.06, 0, -2.60, 0, .10), (.44, -.05, .24, -2.05, -.7, -.1), (.51, -.04, 0, -1.40, 0, .1), (.60, -.03, 0, -1.40, 0, -.1), (.68, -.02, .20, -.75, -.6, -.1), (.75, 0, 0, 0, 0, 0), (1.05, 0, 0, 0, 0, 0)])
    foot("FR", K, [(0, -.10, .70, -1.45, -.7, .45), (.08, -.02, .42, -2.45, 0, .65), (.15, .08, 0, -2.95, .1, .40), (.46, .08, 0, -2.95, 0, -.1), (.55, .05, .24, -1.75, -.7, -.1), (.63, .02, 0, -.70, 0, .15), (.72, .01, 0, -.70, 0, 0), (.79, 0, .14, -.25, -.4, 0), (.86, 0, 0, 0, 0, 0), (1.05, 0, 0, 0, 0, 0)])
    foot("BL", K, [(0, 0, 0, -.34, -.75, -.62), (.05, 0, .24, -.30, -1.2, -.85), (.12, .02, .52, -1.05, -1.1, -.35), (.18, .02, .42, -2.00, -.6, .45), (.24, .02, 0, -2.35, 0, .50), (.40, .02, 0, -2.35, 0, .25), (.48, .02, .22, -1.70, -.5, .1), (.55, 0, 0, -.95, 0, .1), (.66, 0, 0, -.95, 0, .25), (.73, 0, .16, -.45, -.4, .1), (.80, 0, 0, 0, 0, 0), (1.05, 0, 0, 0, 0, 0)])
    foot("BR", K, [(0, 0, 0, -.20, -.70, -.55), (.06, 0, .26, -.15, -1.2, -.85), (.13, -.02, .56, -.80, -1.1, -.45), (.21, -.02, .44, -1.70, -.6, .40), (.28, -.02, 0, -2.05, 0, .45), (.32, -.02, 0, -2.05, 0, .40), (.40, -.02, .20, -1.75, -.5, .1), (.46, 0, 0, -1.40, 0, .1), (.58, 0, 0, -1.40, 0, .40), (.66, 0, .18, -.70, -.4, .1), (.73, 0, 0, 0, 0, 0), (1.05, 0, 0, 0, 0, 0)])
    return K, 1.05, False


def foot(n, K, rows):  # (когда, x, y, z, носок, пятка)
    K["Foot" + n] = [(t, (x, y, z), (toe, 0, 0)) for t, x, y, z, toe, _ in rows]
    K["Hock" + n] = [(t, (h, 0, 0)) for t, *_, h in rows]


ACTIONS = {"Run": run, "PounceWindup": windup, "Pounce": strike}
WINDUP_LEN = .9  # с такой длиной замах виден в Blender (лагерь; на Арене .55)


# ---------------------------------------------------------------- сборка файла
def vec(p):
    return M @ Vector(p)


def turn(r):  # поворот игры CFrame.Angles(rx, ry, rz) в осях Blender
    R = Matrix.Rotation(r[0], 3, "X") @ Matrix.Rotation(r[1], 3, "Y") @ Matrix.Rotation(r[2], 3, "Z")
    return M @ R @ M.transposed()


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
    mesh.name = TITLE
    data = bpy.data.armatures.new("Скелет")
    rig = bpy.data.objects.new("Скелет", data)
    bpy.context.scene.collection.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    E = data.edit_bones
    for name, at in AT.items():
        b = E.new(name)
        b.head = vec(at)
        if name in TAILS:
            b.tail = vec(TAILS[name])
        elif name.startswith("Paw"):
            b.tail = vec((at[0], at[1] - .12, at[2] - .45))
        else:
            b.tail = vec(AT[CHAIN[CHAIN.index(name[:-2]) + 1] + name[-2:]])
    for name, up in UP.items():
        E[name].parent = E[up]
    for n in LEGS:  # ручка стопы и наклон пятки: вращаются вокруг стопы
        paw, hock = AT["Paw" + n], AT["Hock" + n]
        a = E.new("Foot" + n)
        a.head, a.tail = vec(paw), vec((paw[0], paw[1], paw[2] - .8))
        a.use_deform = False
        h = E.new("Pivot" + n)
        h.head, h.tail, h.parent, h.use_deform = vec(paw), vec(hock), a, False
        h.use_inherit_rotation = False
        t = E.new("Tip" + n)  # сюда тянется голень: у цели IK считается голова кости
        t.head, t.tail, t.parent, t.use_deform = vec(hock), vec(hock) + Vector((0, 0, .15)), h, False
        t = E.new("Print" + n)  # стопа с тем же покоем, что у Paw, но под ручкой
        t.head, t.tail, t.parent, t.use_deform = E["Paw" + n].head, E["Paw" + n].tail, a, False
    for b in E:
        b.align_roll(vec((0, 1, 0)) if abs((b.tail - b.head).normalized().z) < .7 else vec((0, 0, -1)))
    bpy.ops.object.mode_set(mode="OBJECT")
    mod = mesh.modifiers.new("Скелет", "ARMATURE")
    mod.object = rig
    for name in ("Ручки", "Кости", "Лапы"):
        data.collections.new(name)
    for b in data.bones:
        hand = b.name[:-2] in ("Foot", "Pivot", "Tip", "Print")
        leg = b.name[:-2] in CHAIN
        data.collections["Ручки" if hand else "Лапы" if leg else "Кости"].assign(b)
        b.color.palette = "THEME09" if hand else "THEME04" if not leg else "THEME08"
    data.collections["Лапы"].is_visible = False
    data.display_type = "STICK"
    rig.show_in_front = True
    P = rig.pose.bones
    for n in LEGS:  # голень тянется к концу ручки пятки, пясть смотрит на стопу, стопа повторяет ручку
        data.bones["Tip" + n].hide = data.bones["Print" + n].hide = True
        c = P["Shin" + n].constraints.new("IK")
        c.target, c.subtarget, c.chain_count = rig, "Tip" + n, 2
        c = P["Hock" + n].constraints.new("DAMPED_TRACK")
        c.target, c.subtarget, c.track_axis = rig, "Foot" + n, "TRACK_Y"
        c = P["Paw" + n].constraints.new("COPY_ROTATION")
        c.target, c.subtarget, c.target_space, c.owner_space = rig, "Print" + n, "WORLD", "WORLD"
    for b in P:
        b.rotation_mode = "QUATERNION"
    scene = bpy.context.scene
    scene.render.fps = FPS
    rig.animation_data_create()
    for name, make in ACTIONS.items():
        K, length, loop = make()
        frames = (WINDUP_LEN if name in SHARES else length) * FPS
        act = bpy.data.actions.new(name)
        act.use_fake_user = True
        act["loop"], act["len"] = loop, length
        rig.animation_data.action = act
        for b in P:
            b.matrix_basis = Matrix()
        for bone, rows in K.items():
            real = "Pivot" + bone[4:] if bone.startswith("Hock") else bone
            b = P[real]
            rest = b.bone.matrix_local.to_3x3()
            last = None
            rows = sorted(rows, key=lambda r: r[0])
            for row in rows:
                f = row[0] * FPS if name in SECONDS else row[0] * frames  # у броска секунды, у остальных доли
                r = row[-1]
                q = (rest.transposed() @ turn(r) @ rest).to_quaternion()
                if last and last.dot(q) < 0:
                    q.negate()
                last = q
                b.rotation_quaternion = q
                b.keyframe_insert("rotation_quaternion", frame=f)
                if len(row) == 3:
                    b.location = rest.transposed() @ vec(row[1])
                    b.keyframe_insert("location", frame=f)
        for fc in curves(act):
            if loop:  # круг замыкается: крайние ключи повторены за его концами
                a, z = (tuple(fc.keyframe_points[i].co) for i in (0, -1))
                fc.keyframe_points.insert(z[0] - frames, z[1])
                fc.keyframe_points.insert(a[0] + frames, a[1])
            for k in fc.keyframe_points:
                k.interpolation = "BEZIER"
                k.handle_left_type = k.handle_right_type = "AUTO_CLAMPED" if "location" in fc.data_path or not loop else "AUTO"
            fc.update()
        act.use_frame_range = True
        act.frame_start, act.frame_end, act.use_cyclic = 0, frames, loop
    rig.animation_data.action = bpy.data.actions["Run"]
    scene.frame_start, scene.frame_end = 0, round(RUN_LEN * FPS) - 1
    light = bpy.data.objects.new("Солнце", bpy.data.lights.new("Солнце", "SUN"))
    light.data.energy, light.rotation_euler = 3, (.7, .2, .5)
    scene.collection.objects.link(light)
    bpy.ops.mesh.primitive_plane_add(size=40, location=(0, 0, GROUND))
    bpy.context.object.name = "Земля"
    bpy.context.object.hide_select = True
    bpy.ops.file.pack_all()
    bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(out), compress=True)
    print("собран", out)


def curves(act):
    for layer in act.layers:
        for strip in layer.strips:
            for bag in strip.channelbags:
                yield from bag.fcurves


# ---------------------------------------------------------------- перенос в игру
def angles(R):  # углы порядка CFrame.Angles: R = X · Y · Z
    return [math.atan2(-R[1][2], R[2][2]), math.asin(max(-1, min(1, R[0][2]))), math.atan2(-R[0][1], R[0][0])]


def sample(rig):
    D, A = {}, {}
    for b in rig.pose.bones:
        rest = b.bone.matrix_local
        d = (b.matrix.to_3x3().normalized() @ rest.to_3x3().transposed())
        D[b.name] = M.transposed() @ d @ M  # поворот от покоя в осях игры
        A[b.name] = M.transposed() @ (b.matrix.translation - rest.translation)
    own = lambda n: angles(D[UP[n]].transposed() @ D[n])
    row = [*A["Body"], *angles(D["Body"])]
    for n in ("Chest", "Hips", "Neck", "Head", "Tail", "TailTip"):
        row += own(n)
    for n in LEGS:
        x, y, z = A["Foot" + n]
        toe = angles(D["Foot" + n])[0]
        row += [x, max(0, y), z, toe, angles(D["Pivot" + n])[0]]
    return row + [own("Jaw")[0], (own("EarL")[0] + own("EarR")[0]) / 2]


def number(x):
    s = ("%.3f" % x).rstrip("0").rstrip(".")
    return "0" if s in ("-0", "") else s.replace("0.", ".", 1) if s.startswith(("0.", "-0.")) else s


def export(path):
    bpy.ops.wm.open_mainfile(filepath=os.path.abspath(path))
    rig = next(o for o in bpy.data.objects if o.type == "ARMATURE" and "FootFL" in o.pose.bones)
    scene, src = bpy.context.scene, open(CLIPS, encoding="utf8").read()
    head, rest = src.split("\t%s = {\n" % KIND, 1)
    wolf, tail = rest.split("\n\t},\n", 1)
    wolf += "\n"
    for name in ACTIONS:
        act = bpy.data.actions[name]
        rig.animation_data.action = act
        first, last = act.frame_start, act.frame_end
        loop, step = act.use_cyclic, 2 if not act.use_cyclic else 1
        n = max(2, round((last - first) / step))
        rows = []
        for i in range(n if loop else n + 1):
            f = first + (last - first) * i / n
            scene.frame_set(int(f), subframe=f - int(f))
            rows.append("\t\t\t{ " + ", ".join(number(x) for x in sample(rig)) + " }")
        length = 1 if name in SHARES else (last - first) / scene.render.fps
        text = "\t\t%s = { len = %.3f, loop = %s, speed = %.2f, frames = {\n%s,\n\t\t} },\n" % (name, length, "true" if loop else "false", RUN_SPEED if loop else 0, ",\n".join(rows))
        wolf = re.sub(r"\t\t%s = \{ len.*?\n\t\t\} \},\n" % name, "", wolf, flags=re.S) + text
        print("%-13s %.3f с, кадров %d" % (name, length, len(rows)))
    note = "-- Run, PounceWindup и Pounce волка сделаны в Blender, их пишет tools/hdcloud/wolf_motion.py; после лап ещё пасть и уши.\n"
    if KIND == "wolf" and note not in head:
        head = head.replace("return {\n", note + "return {\n")
    open(CLIPS, "w", encoding="utf8").write(head + "\t%s = {\n" % KIND + wolf + "\t},\n" + tail)


if __name__ == "__main__":
    a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    if len(a) == 3 and a[0] == "build":
        build(a[1], a[2])
    elif len(a) == 2 and a[0] == "export":
        export(a[1])
    else:
        sys.exit(__doc__)
