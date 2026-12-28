"""Предметы окна «Инвентарь» (src/client/ItemStage.lua): нашивка, три рамки нашивки, знамёна четырёх рас, бусты
и три горки печатей для лавки гоблина.
Лепит модели Blender (пакет bpy), без Meshy, Tripo и кредитов. Герб на знамени берётся из assets/icons/race_*.png.

    pip install bpy pillow numpy
    python3 tools/hdcloud/collection_blender.py --out ПАПКА [--only Имя] [--sheet лист.png]
    python3 tools/hdcloud/hdcloud.py upload tools/hdcloud/collection.json --out ПАПКА

Лицо модели смотрит в -Y Blender: такой модели yaw не нужен (180 ставят тем, что смотрят в +Y). Цвет, металл и шероховатость
запекаются в одну развёртку: Roblox читает из glb только картинки.
"""
import argparse
import math
import os

import bpy
import numpy as np
from mathutils import Matrix, Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
ICONS = os.path.join(ROOT, "assets", "icons")

GOLD = ((0.70, 0.36, 0.07), 1.0, 0.28)
STEEL = ((0.50, 0.62, 0.76), 1.0, 0.30)
IRON = ((0.16, 0.20, 0.27), 0.9, 0.42)
WOOD = ((0.17, 0.085, 0.04), 0.0, 0.65)
STONE = ((0.25, 0.25, 0.26), 0.0, 0.85)
ENAMEL = ((0.03, 0.16, 0.42), 0.1, 0.22)
MINT = ((0.10, 0.72, 0.52), 0.1, 0.25)
NIGHT = ((0.035, 0.05, 0.085), 0.0, 0.55)
UMBER = ((0.10, 0.045, 0.018), 0.0, 0.5)
RED = ((0.42, 0.03, 0.03), 0.0, 0.5)
OBSIDIAN = ((0.16, 0.10, 0.34), 0.7, 0.30)
VIOLET = ((0.10, 0.03, 0.22), 0.0, 0.45)
ICE = ((0.12, 0.72, 0.95), 0.0, 0.16)

BANNERS = {  # знамя: иконка герба, цвет полотна, цвет каймы полотна
    "Reward_Banner_Kingdom": ("race_kingdom", (0.045, 0.13, 0.46), (0.02, 0.05, 0.2)),
    "Reward_Banner_Midnight": ("race_midnight", (0.17, 0.05, 0.33), (0.06, 0.015, 0.13)),
    "Reward_Banner_Temple": ("race_lotus", (0.03, 0.30, 0.19), (0.01, 0.12, 0.08)),
    "Reward_Banner_Pirates": ("race_brotherhood", (0.02, 0.17, 0.30), (0.008, 0.06, 0.12)),
}


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    s = bpy.context.scene
    s.render.engine = "CYCLES"
    s.cycles.device = "CPU"
    s.world = bpy.data.worlds.new("w")
    s.world.use_nodes = True


def material(name, look):
    m = bpy.data.materials.get(name)
    if m:
        return m
    color, metal, rough = look
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*color, 1)
    b.inputs["Metallic"].default_value = metal
    b.inputs["Roughness"].default_value = rough
    return m


def finish(o, mat, bevel=0.0, segments=3):
    o.data.materials.clear()
    o.data.materials.append(mat)
    if bevel:
        mod = o.modifiers.new("b", "BEVEL")
        mod.width, mod.segments, mod.limit_method, mod.angle_limit = bevel, segments, "ANGLE", math.radians(35)
        mod.harden_normals = False
    for p in o.data.polygons:
        p.use_smooth = True
    w = o.modifiers.new("n", "WEIGHTED_NORMAL")
    w.keep_sharp = True
    return o


def plate(points, y0, y1, mat, bevel=0.0, holes=()):
    """Плита по контуру в плоскости XZ, от y0 (лицо, ближе к -Y) до y1."""
    c = bpy.data.curves.new("c", "CURVE")
    c.dimensions, c.fill_mode = "2D", "BOTH"
    for loop in (points, *holes):
        sp = c.splines.new("POLY")
        sp.points.add(len(loop) - 1)
        for p, (x, z) in zip(sp.points, loop):
            p.co = (x, z, 0, 1)
        sp.use_cyclic_u = True
    c.extrude = (y1 - y0) / 2
    o = bpy.data.objects.new("plate", c)
    bpy.context.collection.objects.link(o)
    bpy.context.view_layer.objects.active = o
    o.rotation_euler = (math.radians(90), 0, 0)
    o.location = (0, (y0 + y1) / 2, 0)
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.ops.object.convert(target="MESH")
    o = bpy.context.object
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.remove_doubles(threshold=1e-5)
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    return finish(o, mat, bevel)


def ball(at, r, mat, squash=1.0):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=20 if r > 0.1 else 10, ring_count=12 if r > 0.1 else 6, radius=r, location=at)
    o = bpy.context.object
    o.scale = (1, squash, 1)
    bpy.ops.object.transform_apply(scale=True, location=False, rotation=False)
    return finish(o, mat)


def rod(a, b, r, mat, r2=None, sides=20):
    a, b = Vector(a), Vector(b)
    bpy.ops.mesh.primitive_cone_add(vertices=sides, radius1=r, radius2=r if r2 is None else r2, depth=(b - a).length, location=(a + b) / 2)
    o = bpy.context.object
    o.rotation_euler = (b - a).to_track_quat("Z", "Y").to_euler()
    bpy.ops.object.transform_apply(rotation=True, location=False)
    return finish(o, mat, min(r, r2 or r) * 0.25, 2)


def star(at, big, small, mat, thick=0.16, n=5):
    """Огранённая звезда: грани сходятся к середине."""
    x, y, z = at
    ring = []
    for i in range(2 * n):
        a = math.pi / 2 + i * math.pi / n
        r = big if i % 2 == 0 else small
        ring.append((x + r * math.cos(a), y, z + r * math.sin(a)))
    verts = [(x, y - thick, z), (x, y + thick * 0.4, z)] + ring
    k = len(ring)
    faces = []
    for i in range(k):
        j = (i + 1) % k
        faces += [(0, 2 + j, 2 + i), (1, 2 + i, 2 + j)]
    me = bpy.data.meshes.new("star")
    me.from_pydata(verts, [], faces)
    me.validate()
    o = bpy.data.objects.new("star", me)
    bpy.context.collection.objects.link(o)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    o.data.materials.append(mat)
    return o


def shield(w, h, s=1.0, n=14):
    """Контур геральдического щита: прямой верх с выемками, бока сходятся в остриё."""
    pts = [(-w / 2, h * 0.42), (-w * 0.25, h * 0.46), (0, h * 0.5), (w * 0.25, h * 0.46), (w / 2, h * 0.42)]
    for i in range(1, n + 1):
        t = i / n
        pts.append((w / 2 * math.cos(t * math.pi / 2) ** 0.75 if t < 1 else 0, h * 0.08 - h * 0.58 * t ** 1.25))
    pts += [(-x, z) for x, z in reversed(pts[5:-1])]
    return [(x * s, z * s) for x, z in pts]


def rounded(w, h, r, n=8, cut=False):
    pts = []
    for cx, cz, a0 in ((w / 2 - r, h / 2 - r, 0), (-w / 2 + r, h / 2 - r, 90), (-w / 2 + r, -h / 2 + r, 180), (w / 2 - r, -h / 2 + r, 270)):
        for i in range(n + 1):
            a = math.radians(a0 + 90 * i / n)
            if cut:  # вогнутый угол, как у старых табличек
                a2 = math.radians(a0 + 270 - 90 * i / n)
                sx, sz = (1 if cx > 0 else -1), (1 if cz > 0 else -1)
                pts.append((cx + sx * r + r * math.cos(a2), cz + sz * r + r * math.sin(a2)))
            else:
                pts.append((cx + r * math.cos(a), cz + r * math.sin(a)))
    return pts


def leaf(at, angle, length, mat, side):
    """Лавровый лист: вытянутая линза с жилкой."""
    n = 10
    pts = []
    for i in range(n + 1):
        t = i / n
        pts.append((t * length, math.sin(t * math.pi) ** 0.8 * length * 0.2))
    ring = pts + [(x, -z) for x, z in reversed(pts[1:-1])]
    ca, sa = math.cos(angle), math.sin(angle)
    ring3 = [(at[0] + x * ca - z * sa, at[1], at[2] + x * sa + z * ca) for x, z in ring]
    ridge = [(at[0] + t * length * ca, at[1] - 0.07 * math.sin(t * math.pi) ** 0.6 - 0.005, at[2] + t * length * sa) for t in (0.15, 0.5, 0.85)]
    me = bpy.data.meshes.new("leaf")
    verts = ring3 + ridge
    m, k = len(ring3), len(ring3)
    faces = []
    for i in range(m):
        j = (i + 1) % m
        # ближайшая точка жилки
        def near(q):
            x = ring[q][0] / length
            return k + (0 if x < 0.33 else 1 if x < 0.67 else 2)
        a, b = near(i), near(j)
        faces.append((i, j, a))
        if a != b:
            faces.append((j, b, a))
    faces.append(tuple(range(m)))
    me.from_pydata(verts, [], faces)
    me.validate()
    o = bpy.data.objects.new("leaf", me)
    bpy.context.collection.objects.link(o)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    o.data.materials.append(mat)
    for p in o.data.polygons:
        p.use_smooth = len(p.vertices) == 3
    return o


# ---------------------------------------------------------------- модели
def badge():
    gold, enamel, mint = material("gold", GOLD), material("enamel", ENAMEL), material("mint", MINT)
    red = material("red", RED)
    # ленты позади щита
    for s in (-1, 1):
        plate([(s * 0.15, -0.55), (s * 0.95, -0.75), (s * 1.12, -1.75), (s * 0.80, -1.52), (s * 0.45, -1.80)], 0.06, 0.16, red, 0.02)
        plate([(s * 0.62, -0.68), (s * 0.80, -0.72), (s * 0.93, -1.60), (s * 0.80, -1.52), (s * 0.72, -1.56)], 0.03, 0.12, gold, 0.01)
    outer, inner = shield(2.3, 2.7), shield(2.3, 2.7, 0.83)
    plate(outer, -0.16, 0.16, gold, 0.06, [inner])
    plate(shield(2.3, 2.7, 0.86), -0.06, 0.10, enamel, 0.0)
    star((0, -0.10, 0.12), 0.74, 0.33, gold, 0.24)
    for s in (-1, 1):
        ball((s * 0.95, -0.17, 0.95), 0.085, mint, 0.7)
    # шеврон новичка под звездой
    plate([(-0.42, -0.52), (0, -0.78), (0.42, -0.52), (0.42, -0.68), (0, -0.95), (-0.42, -0.68)], -0.15, 0.0, mint, 0.025)


def frame(rim, dark, back, veteran):
    w, h = 3.6, 1.7
    plate(rounded(w, h, 0.34, cut=True), -0.12, 0.14, rim, 0.05, [rounded(w - 0.46, h - 0.46, 0.26, cut=True)])
    plate(rounded(w - 0.40, h - 0.40, 0.26, cut=True), -0.02, 0.08, back)
    plate(rounded(w - 0.62, h - 0.62, 0.22, cut=True), -0.055, 0.0, rim, 0.012, [rounded(w - 0.70, h - 0.70, 0.20, cut=True)])
    for sx in (-1, 1):
        for sz in (-1, 1):
            ball((sx * (w / 2 - 0.13), -0.08, sz * (h / 2 - 0.13)), 0.15, dark, 0.8)
            ball((sx * (w / 2 - 0.13), -0.17, sz * (h / 2 - 0.13)), 0.075, rim, 0.8)


def frame_guard():
    steel, iron = material("steel", STEEL), material("iron", IRON)
    frame(steel, iron, material("night", NIGHT), False)
    # щит караула и два скрещённых копья в середине
    for s in (-1, 1):
        rod((-s * 0.95, -0.10, -0.42), (s * 0.95, -0.10, 0.42), 0.035, material("wood", WOOD), sides=12)
        rod((s * 0.95, -0.10, 0.42), (s * 1.22, -0.10, 0.54), 0.085, steel, 0.004, 4)
    plate([(x, z + 0.02) for x, z in shield(0.92, 1.08)], -0.22, -0.05, steel, 0.03, [[(x, z + 0.02) for x, z in shield(0.92, 1.08, 0.8)]])
    plate([(x, z + 0.02) for x, z in shield(0.92, 1.08, 0.84)], -0.17, -0.06, material("enamel", ENAMEL))
    star((0, -0.17, 0.06), 0.27, 0.12, steel, 0.09, 4)
    for x in (-0.9, 0.9):
        for z in (-0.74, 0.74):
            ball((x, -0.12, z), 0.05, iron, 0.8)


def frame_veteran():
    gold, umber = material("gold", GOLD), material("umber", UMBER)
    frame(gold, material("red", RED), umber, True)
    # лавровые ветви дугой по обе стороны звезды
    for s in (-1, 1):
        for i in range(7):
            a = math.radians(-78 + i * 21)
            r = 0.60
            x, z = s * (r * math.cos(a) + 0.05), r * math.sin(a) * 0.86
            along = a + math.pi / 2
            for k, turn in ((0.30, 0.62), (0.26, -0.62)):
                ang = along + turn
                leaf((x, -0.09 - 0.01 * i, z), ang if s > 0 else math.pi - ang, k, gold, s)
    star((0, -0.08, 0.04), 0.40, 0.18, gold, 0.20)
    # венец наверху рамки
    plate([(-0.46, 0.72), (0.46, 0.72), (0.58, 1.16), (0.27, 0.96), (0, 1.27), (-0.27, 0.96), (-0.58, 1.16)], -0.20, 0.10, gold, 0.035)
    for x, z in ((-0.58, 1.18), (0, 1.30), (0.58, 1.18)):
        ball((x, -0.05, z), 0.075, gold)
    ball((0, -0.21, 0.88), 0.09, material("red", RED), 0.7)


def crystal(at, angle, length, r, mat):
    """Огранённый кристалл: шестигранная призма с остриём. angle — наклон от вертикали в плоскости XZ, градусы."""
    a = math.radians(angle)
    way = Vector((math.sin(a), 0, math.cos(a)))
    side, front = Vector((math.cos(a), 0, -math.sin(a))), Vector((0, -1, 0))
    verts, faces = [], []
    for along, k in ((0, 0.72), (length * 0.62, 1.0)):
        for i in range(6):
            t = math.pi * i / 3
            verts.append(Vector(at) + way * along + (side * math.sin(t) + front * math.cos(t)) * r * k)
    verts += [Vector(at) + way * length, Vector(at)]
    for i in range(6):
        j = (i + 1) % 6
        faces += [(i, j, 6 + j, 6 + i), (6 + i, 6 + j, 12), (j, i, 13)]
    me = bpy.data.meshes.new("crystal")
    me.from_pydata(verts, [], faces)
    me.validate()
    o = bpy.data.objects.new("crystal", me)
    bpy.context.collection.objects.link(o)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    o.data.materials.append(mat)
    return o


def frame_conqueror(middle=True):
    """Только из набора «Для всех режимов»: крылатая рамка с короной из ледяных кристаллов.
    middle=False — без клинков и камня: там в табличке над героем стоит надпись."""
    gold, dark, ice = material("gold", GOLD), material("obsidian", OBSIDIAN), material("ice", ICE)
    frame(gold, ice, material("violet", VIOLET), True)
    # крылья: по четыре клинка с каждого бока, верхний самый длинный
    for s in (-1, 1):
        for i, (up, out, z) in enumerate(((1.30, 1.02, 0.30), (0.86, 1.06, 0.06), (0.40, 0.98, -0.18), (-0.02, 0.80, -0.40))):
            y = 0.02 + 0.035 * i
            root, tip = (1.62, z), (1.72 + out, z + up)
            blade = [(root[0], root[1] + 0.20), (root[0] + out * 0.55, z + up * 0.42 + 0.24), tip, (root[0] + out * 0.72, z + up * 0.34 - 0.04), (root[0], root[1] - 0.16)]
            plate([(s * x, h) for x, h in blade], y - 0.07, y + 0.05, dark, 0.03)
            vein = [(root[0] + 0.1, z + 0.09), (root[0] + out * 0.58, z + up * 0.42 + 0.12), (tip[0] - 0.06, tip[1] - 0.07), (root[0] + out * 0.62, z + up * 0.38 + 0.03), (root[0] + 0.1, z)]
            plate([(s * x, h) for x, h in vein], y - 0.10, y - 0.05, gold, 0.008)
    # корона кристаллов на золотом гребне
    plate([(-0.95, 0.70), (0.95, 0.70), (0.74, 0.92), (0.30, 0.98), (0, 1.12), (-0.30, 0.98), (-0.74, 0.92)], -0.20, 0.12, gold, 0.035)
    for x, z, lean, size, r in ((0, 0.92, 0, 0.98, 0.20), (-0.36, 0.86, -14, 0.70, 0.15), (0.36, 0.86, 14, 0.70, 0.15), (-0.68, 0.80, -27, 0.46, 0.115), (0.68, 0.80, 27, 0.46, 0.115)):
        crystal((x, -0.04, z), lean, size, r, ice)
    if middle:
        # в середине два скрещённых клинка и гранёный камень
        for s in (-1, 1):
            a = math.radians(-58 * s)
            blade = [(-0.09, -0.98), (0.09, -0.98), (0.09, 0.90), (0, 1.16), (-0.09, 0.90)]
            plate([(x * math.cos(a) - z * math.sin(a), x * math.sin(a) + z * math.cos(a)) for x, z in blade], -0.13 - 0.03 * s, -0.07 - 0.03 * s, material("steel", STEEL), 0.02)
        n = 6
        gem = [(math.cos(math.radians(60 * i + 30)), math.sin(math.radians(60 * i + 30))) for i in range(n)]
        plate([(0.52 * x, 0.56 * z) for x, z in gem], -0.26, -0.05, gold, 0.04)
        star((0, -0.24, 0), 0.40, 0.33, ice, 0.18, 3)
    # клин снизу держит рамку тяжёлой
    plate([(-0.42, -0.72), (0.42, -0.72), (0.18, -0.92), (0, -1.22), (-0.18, -0.92)], -0.18, 0.08, gold, 0.03)
    ball((0, -0.19, -0.88), 0.085, ice, 0.7)


def cloth_material(name, icon, color, edge):
    """Полотно: цвет расы, тёмная кайма и герб. UV «cloth» — вид спереди."""
    from PIL import Image, ImageDraw, ImageFilter
    W, H = 768, 1408
    def srgb(c):
        return tuple(int(255 * (12.92 * v if v <= 0.0031308 else 1.055 * v ** (1 / 2.4) - 0.055)) for v in c)
    img = Image.new("RGB", (W, H), srgb(color))
    d = ImageDraw.Draw(img)
    # лёгкий узор ткани: ромбы чуть светлее основы
    lite = tuple(min(255, int(v * 1.14 + 4)) for v in srgb(color))
    step = 96
    for y in range(-step, H + step, step):
        for x in range(-step, W + step, step):
            ox = step // 2 if (y // step) % 2 else 0
            cx, cy = x + ox, y
            d.polygon([(cx, cy - 11), (cx + 9, cy), (cx, cy + 11), (cx - 9, cy)], fill=lite)
    gold = (214, 160, 62)
    d.rectangle((0, 0, W, H), outline=srgb(edge), width=44)
    d.rectangle((44, 44, W - 45, H - 45), outline=gold, width=9)
    crest = Image.open(os.path.join(ICONS, icon + ".png")).convert("RGBA")
    crest = crest.crop(crest.getchannel("A").getbbox())
    k = min(560 / crest.width, 720 / crest.height)
    crest = crest.resize((int(crest.width * k), int(crest.height * k)), Image.LANCZOS)
    at = ((W - crest.width) // 2, 560 - crest.height // 2)
    shade = Image.new("L", (W, H), 0)
    shade.paste(crest.getchannel("A").point(lambda v: v * 0.55), (at[0] + 6, at[1] + 12))
    img = Image.composite(Image.new("RGB", (W, H), srgb(edge)), img, shade.filter(ImageFilter.GaussianBlur(12)))
    img.paste(crest, at, crest)
    path = "/tmp/%s_cloth.png" % name
    img.save(path)
    m = bpy.data.materials.new("cloth")
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    b.inputs["Roughness"].default_value = 0.8
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(path)
    uv = nt.nodes.new("ShaderNodeUVMap")
    uv.uv_map = "cloth"
    nt.links.new(uv.outputs[0], tex.inputs[0])
    nt.links.new(tex.outputs[0], b.inputs["Base Color"])
    return m


def banner(name):
    icon, color, edge = BANNERS[name]
    gold, wood, stone = material("gold", GOLD), material("wood", WOOD), material("stone", STONE)
    # основание: две ступени и кольцо
    rod((0, 0, 0), (0, 0, 0.38), 1.05, stone, sides=8)
    rod((0, 0, 0.36), (0, 0, 0.72), 0.72, stone, 0.6, sides=8)
    rod((0, 0, 0.70), (0, 0, 0.92), 0.34, gold)
    rod((0, 0, 0.7), (0, 0, 12.6), 0.17, wood)
    for z in (4.4, 8.4, 11.6):
        rod((0, 0, z), (0, 0, z + 0.22), 0.25, gold)
    # остриё
    rod((0, 0, 12.5), (0, 0, 12.75), 0.32, gold)
    rod((0, 0, 12.75), (0, 0, 13.05), 0.12, gold, 0.24, 8)
    rod((0, 0, 13.05), (0, 0, 13.9), 0.24, gold, 0.01, 8)
    # перекладина
    y = -0.32
    rod((-2.2, y, 11.72), (2.2, y, 11.72), 0.12, gold)
    for s in (-1, 1):
        ball((s * 2.28, y, 11.72), 0.22, gold)
        rod((s * 0.1, 0, 12.35), (s * 1.75, y, 11.76), 0.035, gold, sides=8)
    # полотно с волной, внизу «ласточкин хвост»
    w, top, length, nx, nz = 3.7, 11.62, 6.6, 20, 30
    verts, faces, uvs = [], [], []
    def wave(u, v):
        fall = min(1, v * 1.6)
        return y - 0.02 + fall * (0.24 * math.sin(u * 7.2 + v * 2.2) + 0.10 * math.sin(u * 13 - v * 4)) - 0.25 * v * v * math.sin(v * 3)
    for j in range(nz + 1):
        v = j / nz
        for i in range(nx + 1):
            u = i / nx
            tail = 1.15 * (1 - abs(2 * u - 1)) * v ** 6  # середина низа короче краёв
            verts.append(((u - 0.5) * w * (1 - 0.03 * v), wave(u, v), top - v * length + tail))
            uvs.append((u, 1 - v * (1 - tail / length)))
    for j in range(nz):
        for i in range(nx):
            a = j * (nx + 1) + i
            faces.append((a, a + nx + 1, a + nx + 2, a + 1))
    me = bpy.data.meshes.new("cloth")
    me.from_pydata(verts, [], faces)
    layer = me.uv_layers.new(name="cloth")
    for lp in me.loops:
        layer.data[lp.index].uv = uvs[lp.vertex_index]
    o = bpy.data.objects.new("cloth", me)
    bpy.context.collection.objects.link(o)
    o.data.materials.append(cloth_material(name, icon, color, edge))
    for p in me.polygons:
        p.use_smooth = True
    s = o.modifiers.new("s", "SOLIDIFY")
    s.thickness, s.offset = 0.09, 0
    # петли на перекладине и бахрома
    for i in range(6):
        x = (i / 5 - 0.5) * (w - 0.5)
        rod((x - 0.13, y, 11.72), (x + 0.13, y, 11.72), 0.17, gold, sides=16)
    for i in range(nx // 2 + 1):
        u = i / (nx // 2)
        tail = 1.15 * (1 - abs(2 * u - 1))
        x, yy, z = (u - 0.5) * w * 0.97, wave(u, 1), top - length + tail
        ball((x, yy, z - 0.05), 0.085, gold)
        rod((x, yy, z - 0.08), (x, yy, z - 0.36), 0.035, gold, 0.07, 8)


def lathe(profile, mat, sides=28, bevel=0.0):
    """Тело вращения вокруг Z: profile — список (радиус, высота) снизу вверх."""
    verts, faces = [], []
    for r_, z in profile:
        for i in range(sides):
            a = 2 * math.pi * i / sides
            verts.append((r_ * math.cos(a), r_ * math.sin(a), z))
    n = len(profile)
    for j in range(n - 1):
        for i in range(sides):
            k = (i + 1) % sides
            faces.append((j * sides + i, j * sides + k, (j + 1) * sides + k, (j + 1) * sides + i))
    faces.append(tuple(reversed(range(sides))))
    faces.append(tuple((n - 1) * sides + i for i in range(sides)))
    me = bpy.data.meshes.new("lathe")
    me.from_pydata(verts, [], faces)
    o = bpy.data.objects.new("lathe", me)
    bpy.context.collection.objects.link(o)
    return finish(o, mat, bevel)


def stone():
    """Точильный камень: брусок в кожаной обмотке с латунной пряжкой и искрой."""
    grey, dark = material("whet", ((0.30, 0.36, 0.42), 0.0, 0.8)), material("whet2", ((0.13, 0.17, 0.22), 0.0, 0.9))
    leather, gold = material("leather", ((0.20, 0.075, 0.025), 0.0, 0.6)), material("gold", GOLD)
    plate(rounded(3.2, 1.0, 0.10, 3), -0.42, 0.10, grey, 0.07)
    plate(rounded(3.2, 1.0, 0.10, 3), 0.10, 0.42, dark, 0.07)
    for x in (-1.05, 0.62):
        plate([(x, -0.56), (x + 0.44, -0.56), (x + 0.44, 0.56), (x, 0.56)], -0.49, 0.49, leather, 0.05)
        ball((x + 0.22, -0.50, 0.30), 0.075, gold, 0.6)
        ball((x + 0.22, -0.50, -0.30), 0.075, gold, 0.6)
    star((-0.22, -0.46, 0.02), 0.34, 0.10, material("mint", MINT), 0.10, 4)


def elixir():
    """Эликсир спокойствия: круглая склянка с сиреневым зельем, пробка и золотой ворот."""
    glass, liquid = material("glass", ((0.42, 0.60, 0.72), 0.0, 0.12)), material("liquid", ((0.30, 0.10, 0.62), 0.0, 0.18))
    lite, gold = material("lite", ((0.52, 0.30, 0.90), 0.0, 0.2)), material("gold", GOLD)
    lathe([(0.6, 0)] + [(1.2 * math.cos(math.radians(a)), 0.88 + 0.92 * math.sin(math.radians(a))) for a in range(-56, 29, 7)], liquid)
    lathe([(1.06, 1.31), (1.10, 1.34), (1.02, 1.42)], lite)
    lathe([(1.01, 1.42), (0.93, 1.60), (0.79, 1.77), (0.62, 1.91), (0.46, 2.03), (0.38, 2.14), (0.36, 2.30), (0.36, 2.62)], glass)
    lathe([(0.44, 2.52), (0.50, 2.58), (0.50, 2.70), (0.44, 2.76)], gold)
    lathe([(0.40, 2.12), (0.46, 2.16), (0.46, 2.26), (0.40, 2.30)], gold)
    lathe([(0.30, 2.74), (0.36, 3.10), (0.30, 3.16)], material("cork", ((0.42, 0.22, 0.09), 0.0, 0.8)))
    for x, z, r_ in ((-0.45, 0.72, 0.10), (0.30, 1.02, 0.07), (0.52, 0.55, 0.12), (-0.10, 0.45, 0.06)):
        ball((x, -math.sqrt(max(0, 1.15 ** 2 - x * x)), z), r_, lite, 0.4)
    # золотой знак месяца на склянке
    n = 16
    moon = [(0.42 * math.cos(math.radians(60 + 240 * i / n)), 0.42 * math.sin(math.radians(60 + 240 * i / n))) for i in range(n + 1)]
    moon += [(0.20 + 0.36 * math.cos(math.radians(270 - 180 * i / n)) - 0.02, 0.36 * math.sin(math.radians(270 - 180 * i / n))) for i in range(1, n)]
    plate([(x, z + 0.85) for x, z in moon], -1.30, -1.08, gold, 0.02)


def power():
    """Сила ×2: два скрещённых меча на щите с алым камнем."""
    gold, steel, red = material("gold", GOLD), material("steel", STEEL), material("red", RED)
    blade = [(-0.13, -0.5), (0.13, -0.5), (0.13, 1.75), (0, 2.05), (-0.13, 1.75)]
    for s in (-1, 1):
        a = math.radians(-42 * s)
        def turn(pts):
            return [(x * math.cos(a) - z * math.sin(a), x * math.sin(a) + z * math.cos(a)) for x, z in pts]
        y = -0.02 if s < 0 else 0.10
        plate(turn(blade), y - 0.05, y + 0.05, steel, 0.035)
        plate(turn([(-0.42, -0.66), (0.42, -0.66), (0.48, -0.48), (-0.48, -0.48)]), y - 0.13, y + 0.13, gold, 0.03)
        p, q = turn([(0, -0.6), (0, -1.25)])
        rod((p[0], y, p[1]), (q[0], y, q[1]), 0.09, material("leather", ((0.20, 0.075, 0.025), 0.0, 0.6)))
        ball((q[0], y, q[1]), 0.16, gold)
    n = 8
    ring = [(0.82 * math.cos(math.radians(22.5 + 45 * i)), 0.82 * math.sin(math.radians(22.5 + 45 * i))) for i in range(n)]
    plate([(x, z + 0.25) for x, z in ring], -0.36, -0.12, gold, 0.06)
    plate([(x * 0.78, z * 0.78 + 0.25) for x, z in ring], -0.42, -0.30, material("umber", UMBER), 0.02)
    star((0, -0.40, 0.25), 0.55, 0.30, red, 0.24, 4)


def seal(at, r=0.8, tip=0.0, turn=0.0, roll=0.0):
    """Сургучная печать с короной. tip: 0 — лицом к зрителю, 90 — лежит лицом вверх; turn — вокруг вертикали, roll — в своей плоскости."""
    wax, deep = material("wax", ((0.36, 0.006, 0.010), 0.0, 0.3)), material("waxdeep", ((0.12, 0.002, 0.006), 0.0, 0.4))
    crown = material("waxlite", ((0.62, 0.022, 0.020), 0.0, 0.25))
    n = 40
    edge = [(1 + 0.045 * math.sin(8 * 2 * math.pi * i / n) + 0.02 * math.sin(3 * 2 * math.pi * i / n + 1)) for i in range(n)]
    t = r * 0.17
    # валик по краю: сечение обходит печать по кругу, волна растёт к наружной кромке
    cut = [(0.69, 0.8), (0.69, -0.45), (0.74, -0.85), (0.82, -1), (0.90, -0.9), (0.97, -0.6), (1, -0.1), (0.98, 0.5), (0.90, 0.9), (0.80, 1)]
    verts = [(r * k * (1 + (e - 1) * (k - 0.69) / 0.31) * math.cos(2 * math.pi * i / n), t * y, r * k * (1 + (e - 1) * (k - 0.69) / 0.31) * math.sin(2 * math.pi * i / n))
             for i, e in enumerate(edge) for k, y in cut]
    c = len(cut)
    faces = [(i * c + j, (i + 1) % n * c + j, (i + 1) % n * c + (j + 1) % c, i * c + (j + 1) % c) for i in range(n) for j in range(c)]
    me = bpy.data.meshes.new("rim")
    me.from_pydata(verts, [], faces)
    rim = bpy.data.objects.new("rim", me)
    bpy.context.collection.objects.link(rim)
    parts = [finish(rim, wax), plate([(0.74 * r * math.cos(2 * math.pi * i / n), 0.74 * r * math.sin(2 * math.pi * i / n)) for i in range(n)], -t * 0.35, t * 0.8, deep),
             plate([(x * r, z * r) for x, z in ((-0.36, -0.27), (0.36, -0.27), (0.47, 0.18), (0.20, -0.02), (0, 0.38), (-0.20, -0.02), (-0.47, 0.18))],
                   -t * 0.95, 0, crown, r * 0.03)]
    m = Matrix.Translation(at) @ Matrix.Rotation(math.radians(turn), 4, "Z") @ Matrix.Rotation(math.radians(-tip), 4, "X") @ Matrix.Rotation(math.radians(roll), 4, "Y")
    for o in parts:
        o.matrix_world = m @ o.matrix_world


def seals_few():
    """Горсть печатей: одна стоит, прислонившись к стопке."""
    for i in range(3):
        seal((0.35 + 0.05 * (i % 2), 0.45, 0.16 + i * 0.29), 0.85, 90, i * 40)
    seal((-0.35, -0.42, 0.80), 0.85, 18, 8, 6)
    seal((0.95, -0.75, 0.15), 0.62, 84, 20, 25)


def seals_pouch():
    """Кожаный мешочек, из которого высыпаются печати."""
    leather, dark, gold = material("leather", ((0.17, 0.062, 0.02), 0.0, 0.7)), material("hide", ((0.10, 0.035, 0.012), 0.0, 0.8)), material("gold", GOLD)
    lathe([(0.75, 0), (0.98, 0.04), (1.16, 0.15), (1.28, 0.33), (1.35, 0.56), (1.36, 0.80), (1.30, 1.04), (1.19, 1.26), (1.04, 1.46), (0.87, 1.62), (0.72, 1.72), (0.70, 1.80), (0.86, 1.98), (1.06, 2.16), (1.10, 2.20),
           (1.00, 2.18), (0.72, 1.98)], leather, 40)
    lathe([(0.73, 1.66), (0.81, 1.72), (0.81, 1.82), (0.73, 1.88)], gold)
    lathe([(0.80, 2.02), (0.86, 2.06), (0.60, 2.08)], dark)
    seal((-0.28, -0.12, 2.42), 0.56, 14, 14, 10)
    seal((0.38, 0.06, 2.34), 0.54, 20, -22, -20)
    seal((-1.15, -1.30, 0.60), 0.64, 16, 14, -8)
    seal((-0.15, -1.45, 0.13), 0.62, 86, 0, 30)
    seal((1.05, -1.25, 0.13), 0.62, 86, 30, 60)
    seal((1.10, -1.28, 0.58), 0.58, 35, -22, 12)


def seals_chest():
    """Открытый сундук, доверху полный печатей."""
    wood, gold, iron = material("wood", ((0.13, 0.052, 0.02), 0.0, 0.6)), material("gold", GOLD), material("iron", IRON)
    w, d, h = 3.4, 2.0, 1.35
    plate([(-w / 2, 0), (w / 2, 0), (w / 2, h), (-w / 2, h)], -d / 2, d / 2, wood, 0.05)
    for x in (-w / 2 + 0.16, 0, w / 2 - 0.16):
        plate([(x - 0.15, -0.03), (x + 0.15, -0.03), (x + 0.15, h + 0.04), (x - 0.15, h + 0.04)], -d / 2 - 0.05, d / 2 + 0.05, gold, 0.03)
    plate([(-w / 2 - 0.05, h - 0.16), (w / 2 + 0.05, h - 0.16), (w / 2 + 0.05, h + 0.06), (-w / 2 - 0.05, h + 0.06)], -d / 2 - 0.06, -d / 2 + 0.12, gold, 0.03)
    plate([(-0.30, 0.62), (0.30, 0.62), (0.30, 1.28), (-0.30, 1.28)], -d / 2 - 0.16, -d / 2, iron, 0.05)
    ball((0, -d / 2 - 0.16, 0.98), 0.10, gold, 0.6)
    # откинутая крышка: половина бочонка, видна изнутри
    n, r = 12, d / 2
    arc = [(-r * math.cos(math.pi * i / n), 0.62 * r * math.sin(math.pi * i / n)) for i in range(n + 1)]
    inner = [(x * 0.86, z * 0.82) for x, z in arc]
    lid = []
    for x0, x1, pts, mat in ((-w / 2, w / 2, arc + inner[::-1], wood), (-w / 2, -w / 2 + 0.14, arc, wood), (w / 2 - 0.14, w / 2, arc, wood),
                             (-w / 2 - 0.04, -w / 2 + 0.28, [(x * 1.04, z * 1.06) for x, z in arc] + inner[::-1], gold),
                             (w / 2 - 0.28, w / 2 + 0.04, [(x * 1.04, z * 1.06) for x, z in arc] + inner[::-1], gold)):
        o = plate(pts, x0, x1, mat, 0.02)
        lid.append((o, Matrix.Rotation(math.radians(90), 4, "Z")))
    hinge = Matrix.Translation((0, d / 2, h)) @ Matrix.Rotation(math.radians(-105), 4, "X") @ Matrix.Translation((0, -d / 2, 0))
    for o, m in lid:
        o.matrix_world = hinge @ m @ o.matrix_world
    # печати горкой
    spots = [(-1.15, -0.45, 1.42, 62, 12), (-0.40, -0.55, 1.46, 58, -8), (0.40, -0.50, 1.44, 64, 14), (1.12, -0.45, 1.42, 60, -14),
             (-0.80, 0.05, 1.72, 40, 16), (0.02, -0.02, 1.80, 34, -4), (0.82, 0.05, 1.72, 40, -16), (-0.40, 0.42, 2.06, 24, 10), (0.44, 0.42, 2.06, 24, -12)]
    for i, (x, y, z, tip, turn) in enumerate(spots):
        seal((x, y, z), 0.52, tip, turn, i * 37)
    seal((-1.20, -1.42, 0.13), 0.55, 86, 10, 20)
    seal((1.35, -1.36, 0.50), 0.55, 20, -16, 8)


MODELS = {"Reward_Seals_1": seals_few, "Reward_Seals_2": seals_pouch, "Reward_Seals_3": seals_chest, "Reward_Stone": stone, "Reward_Elixir": elixir, "Reward_Power": power, "Reward_Badge": badge, "Reward_FrameGuard": frame_guard, "Reward_FrameVeteran": frame_veteran, "Reward_FrameConqueror": frame_conqueror}
for _n in BANNERS:
    MODELS[_n] = lambda n=_n: banner(n)


# ---------------------------------------------------------------- запекание
def join():
    objs = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    for o in objs:
        bpy.ops.object.select_all(action="DESELECT")
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
        for m in list(o.modifiers):
            bpy.ops.object.modifier_apply(modifier=m.name)
        if "cloth" not in o.data.uv_layers:
            for l in list(o.data.uv_layers):
                o.data.uv_layers.remove(l)
            o.data.uv_layers.new(name="cloth")
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = max(objs, key=lambda o: o.name.startswith("cloth"))
    bpy.ops.object.join()
    o = bpy.context.object
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    o.data.uv_layers.new(name="bake")
    o.data.uv_layers.active = o.data.uv_layers["bake"]
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.004)
    if "cloth" in [m.name.split(".")[0] for m in o.data.materials]:
        # полотну с гербом половина развёртки: кладём его прямоугольником, остальное сжимаем рядом
        bpy.ops.object.mode_set(mode="OBJECT")
        ci = [m.name.split(".")[0] for m in o.data.materials].index("cloth")
        src, dst = o.data.uv_layers["cloth"].data, o.data.uv_layers["bake"].data
        for p in o.data.polygons:
            for li in p.loop_indices:
                if p.material_index == ci:
                    u, v = src[li].uv
                    back = p.normal.y > 0.2
                    dst[li].uv = (0.005 + u * 0.44, 0.005 + v * 0.99) if not back else (0.45 + u * 0.14, 0.005 + v * 0.40)
                else:
                    u, v = dst[li].uv
                    dst[li].uv = (0.60 + u * 0.395, 0.005 + v * 0.99)
    else:
        bpy.ops.object.mode_set(mode="OBJECT")
    return o


def bake(o, name, size):
    s = bpy.context.scene
    maps = {}
    ao = bpy.data.images.new("ao", size, size, float_buffer=True)
    def target(img):
        for m in o.data.materials:
            nt = m.node_tree
            n = nt.nodes.get("target") or nt.nodes.new("ShaderNodeTexImage")
            n.name, n.image = "target", img
            nt.nodes.active = n
    o.data.uv_layers.active = o.data.uv_layers["bake"]
    s.render.bake.margin = 6
    s.cycles.samples = 48
    target(ao)
    bpy.ops.object.bake(type="AO")
    s.cycles.samples = 1
    # свойства краски выводим светом, чтобы запечь их без освещения
    for key in ("Base Color", "Metallic", "Roughness"):
        img = bpy.data.images.new(key, size, size, float_buffer=True)
        for m in o.data.materials:
            nt = m.node_tree
            b = nt.nodes["Principled BSDF"]
            e = nt.nodes.get("emit") or nt.nodes.new("ShaderNodeEmission")
            e.name = "emit"
            for l in list(e.inputs["Color"].links):
                nt.links.remove(l)
            inp = b.inputs[key]
            if inp.is_linked:
                nt.links.new(inp.links[0].from_socket, e.inputs["Color"])
            else:
                v = inp.default_value
                e.inputs["Color"].default_value = tuple(v) if key == "Base Color" else (v, v, v, 1)
            out = next(n for n in nt.nodes if n.type == "OUTPUT_MATERIAL")
            nt.links.new(e.outputs[0], out.inputs[0])
        target(img)
        bpy.ops.object.bake(type="EMIT")
        maps[key] = np.array(img.pixels[:]).reshape(size, size, 4)[..., :3]
    a = np.array(ao.pixels[:]).reshape(size, size, 4)[..., :1]
    color = maps["Base Color"] * (0.45 + 0.55 * np.clip(a, 0, 1) ** 1.2)
    srgb = np.where(color <= 0.0031308, 12.92 * color, 1.055 * np.clip(color, 1e-6, 1) ** (1 / 2.4) - 0.055)
    # в рамке карточки (ViewportFrame) отражать нечего: чистый металл вышел бы чёрным, поэтому блеск умеренный
    orm = np.concatenate([a, maps["Roughness"][..., :1], maps["Metallic"][..., :1] * 0.4], -1)
    from PIL import Image
    paths = []
    for key, arr in (("color", srgb), ("orm", orm)):
        p = "/tmp/%s_%s.png" % (name, key)
        Image.fromarray((np.clip(arr[::-1], 0, 1) * 255 + 0.5).astype("uint8")).save(p)
        paths.append(p)
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    c = nt.nodes.new("ShaderNodeTexImage")
    c.image = bpy.data.images.load(paths[0])
    nt.links.new(c.outputs[0], b.inputs["Base Color"])
    r = nt.nodes.new("ShaderNodeTexImage")
    r.image = bpy.data.images.load(paths[1])
    r.image.colorspace_settings.name = "Non-Color"
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(r.outputs[0], sep.inputs[0])
    nt.links.new(sep.outputs[1], b.inputs["Roughness"])
    nt.links.new(sep.outputs[2], b.inputs["Metallic"])
    o.data.materials.clear()
    o.data.materials.append(m)
    for p in o.data.polygons:
        p.material_index = 0
    o.data.uv_layers.remove(o.data.uv_layers["cloth"])
    o.name = o.data.name = name


def picture(o, path, res=520):
    s = bpy.context.scene
    lo = Vector([min((o.matrix_world @ Vector(c))[i] for c in o.bound_box) for i in range(3)])
    hi = Vector([max((o.matrix_world @ Vector(c))[i] for c in o.bound_box) for i in range(3)])
    mid, r = (lo + hi) / 2, (hi - lo).length / 2
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    s.collection.objects.link(cam)
    cam.data.angle = math.radians(30)
    d = Vector((-0.42, -1, 0.16)).normalized()
    cam.location = mid + d * r / math.sin(math.radians(15)) * 0.92
    cam.rotation_euler = (mid - cam.location).to_track_quat("-Z", "Y").to_euler()
    s.camera = cam
    for loc, e, sz in (((-3, -5, 5), 900, 3), ((5, -4, 1), 350, 3), ((0, 4, 5), 500, 2)):
        l = bpy.data.lights.new("l", "AREA")
        l.energy, l.size = e * (r / 2.2) ** 2, sz * r / 2
        lo_ = bpy.data.objects.new("l", l)
        lo_.location = mid + Vector(loc) * r / 2.2
        lo_.rotation_euler = (mid - lo_.location).to_track_quat("-Z", "Y").to_euler()
        s.collection.objects.link(lo_)
    s.world.node_tree.nodes["Background"].inputs[0].default_value = (0.35, 0.42, 0.5, 1)
    s.render.film_transparent = True
    s.cycles.samples = 48
    s.render.resolution_x = s.render.resolution_y = res
    s.render.filepath = path
    bpy.ops.render.render(write_still=True)


def tag(path, res=512):
    """Картинка рамки покорителя для таблички над героем (Server.Cosmetics): ровно спереди, середина пустая, поля нет."""
    reset()
    frame_conqueror(False)
    o = join()
    picture(o, path, res)
    s = bpy.context.scene
    lo = Vector([min(c[i] for c in o.bound_box) for i in range(3)])
    hi = Vector([max(c[i] for c in o.bound_box) for i in range(3)])
    cam = s.camera
    cam.data.type, cam.data.ortho_scale = "ORTHO", (hi - lo).x
    cam.location, cam.rotation_euler = ((lo + hi) / 2 + Vector((0, -10, 0))), (math.radians(90), 0, 0)
    s.render.resolution_x, s.render.resolution_y = res, round(res * (hi - lo).z / (hi - lo).x)
    bpy.ops.render.render(write_still=True)
    from PIL import Image, ImageEnhance
    img = Image.open(path).convert("RGBA")
    alpha = img.getchannel("A")
    rgb = ImageEnhance.Color(img.convert("RGB").point([round(255 * (i / 255) ** 1.7) for i in range(256)] * 3)).enhance(1.25)
    rgb.putalpha(alpha)  # темнее и гуще: белая надпись читается и на светлом небе
    rgb.save(path)
    print("рамка таблички: %d×%d, середина окна по высоте %.3f" % (s.render.resolution_x, s.render.resolution_y, hi.z / (hi - lo).z))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True)
    ap.add_argument("--only")
    ap.add_argument("--size", type=int, default=1024)
    ap.add_argument("--tag", help="только картинка рамки покорителя для таблички над героем")
    a = ap.parse_args()
    if a.tag:
        return tag(a.tag)
    for name, make in MODELS.items():
        if a.only and name not in a.only.split(","):
            continue
        reset()
        make()
        o = join()
        bake(o, name, a.size)
        d = os.path.join(a.out, name)
        os.makedirs(d, exist_ok=True)
        bpy.ops.object.select_all(action="DESELECT")
        o.select_set(True)
        bpy.ops.export_scene.gltf(filepath=os.path.join(d, "model.glb"), export_format="GLB", use_selection=True, export_apply=True)
        o.data.calc_loop_triangles()
        size = [round(v, 3) for v in o.dimensions]
        print("%-24s треугольников %d, габарит %s" % (name, len(o.data.loop_triangles), size))
        picture(o, os.path.join(d, "preview.png"))


if __name__ == "__main__":
    main()
