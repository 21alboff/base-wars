"""Картинки слайдов первого входа в духе баннеров Roblox: матчи, своя база, Коридор. Рендер Blender (Cycles)
из моделей самой игры, помощник тот же, что у порталов лобби (tools/portals/scenes.py).

Запуск: python3 tools/tutorial/scenes.py ПАПКА_МОДЕЛЕЙ ПАПКА_ВЫХОДА [кадр,кадр] [ширина] [сэмплов]
Нужны пакеты bpy, numpy и Pillow. ПАПКА_МОДЕЛЕЙ — общая папка проекта (hdcloud/ и blender-proba/).
Герой — жёлтая фигурка, как персонаж Roblox: по ней видно, где на картинке игрок. На каждом слайде три части слева
направо, подписи к ним ставит игра (Shared.Intro). Верх и низ картинки телефон обрезает, важное держим в середине.
"""
import math, os, sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "portals"))
import scenes as P  # noqa: E402
import bpy  # noqa: E402
import numpy as np  # noqa: E402
from PIL import Image  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

ASPECT = 16 / 9
FRESH = {  # модель: (файл, общая картинка набора)
    "Steward": ("blender-proba/upravlyayushchiy/Goblin_Steward.glb", "blender-proba/upravlyayushchiy/Steward_color.png"),
    "Quest": ("blender-proba/upravlyayushchiy/Prop_QuestMark.glb", "blender-proba/upravlyayushchiy/Steward_color.png"),
    "Citadel": ("blender-proba/citadel/Kingdom_Citadel.glb", "blender-proba/citadel/Citadel_color.png"),
    "Home_Mill": ("blender-proba/ostrov/Home_Mill.glb", "blender-proba/ostrov/Island_color.png"),
}
for n in ("Work_Sawmill", "Work_Quarry", "Work_Blade"):
    FRESH[n] = ("hdcloud/village-v2/%s/model.glb" % n, "blender-proba/ostrov/Village_color.png")
for n in ("Wolf", "WolfLeader", "Boar", "Golem", "Troll"):
    FRESH["Creep_" + n] = ("hdcloud/creeps-v2/Creep_%s/model.glb" % n, None)

GOLD = (255, 196, 60)


class Shot(P.Scene):
    def mesh(self, name):
        if name in self.cache or name not in FRESH:
            return super().mesh(name)
        path, skin = FRESH[name]
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=os.path.join(P.SRC, path))
        new = [o for o in bpy.data.objects if o not in before]
        parts = [o for o in new if o.type == "MESH" and not o.name.startswith("Icosphere")]
        bpy.ops.object.select_all(action="DESELECT")
        for o in parts:
            o.data = o.data.copy()
            o.data.transform(o.matrix_world)
            o.parent, o.matrix_world = None, Matrix()
            for md in list(o.modifiers):
                o.modifiers.remove(md)
            o.select_set(True)
        bpy.context.view_layer.objects.active = parts[0]
        if len(parts) > 1:
            bpy.ops.object.join()
        me = parts[0].data
        lo = [min(v.co[i] for v in me.vertices) for i in range(3)]
        hi = [max(v.co[i] for v in me.vertices) for i in range(3)]
        me.transform(Matrix.Scale(1 / (hi[2] - lo[2]), 4) @ Matrix.Translation((-(lo[0] + hi[0]) / 2, -(lo[1] + hi[1]) / 2, -lo[2])))
        if skin:
            m = bpy.data.materials.new("skin")
            if not m.node_tree:
                m.use_nodes = True
            t = m.node_tree.nodes.new("ShaderNodeTexImage")
            t.image = bpy.data.images.load(os.path.join(P.SRC, skin))
            b = m.node_tree.nodes["Principled BSDF"]
            b.inputs["Roughness"].default_value = 0.8
            m.node_tree.links.new(t.outputs[0], b.inputs["Base Color"])
            me.materials.clear()
            me.materials.append(m)
        for m in me.materials:
            if m:
                self.fog(m)
        for o in new:
            try:
                bpy.data.objects.remove(o)
            except ReferenceError:
                pass
        self.cache[name] = me
        return me

    def flat(self, color, rough=0.55, metal=0.0, emit=0.0):
        m = bpy.data.materials.new("flat")
        if not m.node_tree:
            m.use_nodes = True
        b = m.node_tree.nodes["Principled BSDF"]
        b.inputs["Base Color"].default_value = (*P.lin(color), 1)
        b.inputs["Roughness"].default_value, b.inputs["Metallic"].default_value = rough, metal
        if emit:
            b.inputs["Emission Color"].default_value = (*P.lin(color), 1)
            b.inputs["Emission Strength"].default_value = emit
        return m

    def hero(self, x, y, z=0, yaw=0, swing=20, sword=True, bag=False):
        """Герой ростом 5: yaw 0 — лицом к нам, 180 — спиной. swing — насколько поднята правая рука с мечом."""
        base = Matrix.Translation((x, y, z)) @ Matrix.Rotation(math.radians(yaw), 4, "Z")
        skin, shirt, pants, hat = self.flat((250, 205, 70)), self.flat((36, 96, 200)), self.flat((60, 66, 84)), self.flat((120, 62, 30))

        def part(cx, cy, cz, sx, sy, sz, mat, turn=Matrix(), bevel=0.12):
            o = self.box(0, 0, 0, sx, sy, sz, mat, 0, bevel)
            o.matrix_world = base @ turn @ Matrix.Translation((cx, cy, cz))
            return o
        part(-0.5, 0, 1, 0.96, 0.95, 2, pants, Matrix.Rotation(math.radians(14), 4, "X"))
        part(0.5, 0, 1, 0.96, 0.95, 2, pants, Matrix.Rotation(math.radians(-14), 4, "X"))
        part(0, 0, 3, 2, 1, 2, shirt)
        part(0, -0.52, 3.1, 0.7, 0.06, 0.8, self.flat(GOLD, 0.4, 0.6))
        part(0, 0, 4.62, 1.25, 1.2, 1.2, skin, bevel=0.3)
        for sx in (-0.26, 0.26):
            part(sx, -0.6, 4.72, 0.16, 0.06, 0.26, self.flat((20, 20, 24)), bevel=0.02)
        black = self.flat((20, 20, 24))
        part(0, -0.6, 4.34, 0.42, 0.06, 0.1, black, bevel=0.02)
        for sx in (-1, 1):  # улыбка
            part(sx * 0.27, -0.6, 4.4, 0.1, 0.06, 0.14, black, bevel=0.02)
        part(0, 0.04, 5.24, 1.4, 1.36, 0.34, hat, bevel=0.14)
        shoulder = lambda side, a: Matrix.Translation((side * 1.5, 0, 3.8)) @ Matrix.Rotation(math.radians(-a), 4, "X")
        part(0, 0, -0.8, 0.92, 0.92, 2, skin, shoulder(1, -12 if not bag else 80))
        arm = shoulder(-1, swing)
        part(0, 0, -0.8, 0.92, 0.92, 2, skin, arm)
        if sword:
            grip = arm @ Matrix.Translation((0, 0, -1.7)) @ Matrix.Rotation(math.radians(80), 4, "X")
            part(0, 0, 0, 0.2, 0.2, 0.9, hat, grip, 0.04)
            part(0, 0, 0.5, 1.1, 0.26, 0.2, self.flat(GOLD, 0.35, 0.8), grip, 0.05)
            part(0, 0, 2.3, 0.44, 0.12, 3.5, self.flat((214, 224, 240), 0.25, 0.7, 0.15), grip, 0.05)

    def dummy(self, x, y):
        """Соломенный манекен с мишенью."""
        wood_m, straw = self.material("wood", (104, 70, 40), (150, 104, 62), 2), self.material("straw", (190, 150, 84), (226, 190, 118), 3)
        red, white = self.flat((206, 40, 36)), self.flat((240, 232, 214))
        self.box(x, y, 0.2, 2.8, 2.8, 0.4, wood_m)
        self.tube(x, y, 0.3, 0.35, 0.3, 2.4, wood_m)
        self.tube(x, y, 2.2, 1.05, 1.25, 2.4, straw)
        self.box(x, y, 3.9, 4.4, 0.5, 0.5, wood_m)
        self.tube(x, y, 4.7, 0.8, 0.7, 1.4, straw)
        for r, m, d in ((0.95, red, 0), (0.62, white, 0.05), (0.3, red, 0.1)):
            self.tube(0, 0, 0, r, r, 0.12, m, 28).matrix_world = Matrix.Translation((x - 0.1, y - 1.3 - d, 3.4)) @ Matrix.Rotation(math.radians(90), 4, "X")

    def coin(self, x, y, z, r=0.5, yaw=0, tilt=80):
        m = self.cache.setdefault("coinmat", self.flat(GOLD, 0.25, 0.75, 0.35))
        o = self.tube(0, 0, 0, r, r, r * 0.28, m, 24)
        o.matrix_world = Matrix.Translation((x, y, z)) @ Matrix.Rotation(math.radians(yaw), 4, "Z") @ Matrix.Rotation(math.radians(tilt), 4, "X")

    def seal(self, x, y, z, r=0.8, yaw=0):
        """Печать, валюта игры: фиолетовый круг с золотым ободом."""
        self.coin(x, y, z, r, yaw)
        o = self.tube(0, 0, 0, r * 0.72, r * 0.72, r * 0.42, self.flat((112, 40, 214), 0.35, 0.1, 0.25), 24)
        o.matrix_world = Matrix.Translation((x, y, z)) @ Matrix.Rotation(math.radians(yaw), 4, "Z") @ Matrix.Rotation(math.radians(80), 4, "X")

    def ring(self, x, y, r, color, power=4, z=0.12):
        m = self.glow(color, power)
        for i in range(28):
            a = i / 28 * 6.2832
            self.box(x + math.cos(a) * r, y + math.sin(a) * r, z, 0.3, r * 0.19, 0.16, m, math.degrees(a), 0.03)

    def lawn(self, path=None, seed=4, colors=((76, 108, 40), (128, 150, 56)), size=(-46, 46, 9, 70)):
        hill = P.rolling(0.7, 0.09, seed)
        fn = lambda x, y: hill(x, y) - 0.25 - max(0, y - 46) * 0.12
        self.ground(fn, *size, 0.7, self.material("lawn", colors[0], colors[1], 0.5))
        self.grass(fn, (-17, 17, 11, 34), 2300, 0.8, P.GRASS, path or (lambda x, y: True))
        return fn

    def shot(self, name):
        sc = self.sc
        for objs in self.objs.values():
            for o in objs:
                o.visible_camera = True
        sc.render.engine = "CYCLES"
        c = sc.cycles
        c.device, c.samples = "CPU", P.SAMPLES
        c.use_adaptive_sampling, c.adaptive_threshold = True, 0.05
        c.use_denoising, c.denoiser = True, "OPENIMAGEDENOISE"
        c.max_bounces, c.diffuse_bounces, c.sample_clamp_indirect = 5, 3, 4
        r = sc.render
        r.resolution_x, r.resolution_y = P.SIZE, round(P.SIZE / ASPECT)
        r.image_settings.file_format, r.image_settings.color_mode = "PNG", "RGB"
        sc.view_settings.view_transform, sc.view_settings.look = "AgX", "AgX - Punchy"
        sc.view_settings.exposure = self.exposure
        r.filepath = os.path.join(P.OUT, "Slide_%s.png" % name)
        bpy.ops.render.render(write_still=True)
        vivid(r.filepath)


def vivid(path):
    """Сочные цвета и контраст, как на баннерах игр."""
    x = np.asarray(Image.open(path).convert("RGB"), np.float32) / 255
    x = np.clip(x * 1.08, 0, 1)
    x = x + (x * x * (3 - 2 * x) - x) * 0.55
    g = (x @ np.array([0.3, 0.59, 0.11], np.float32))[..., None]
    Image.fromarray((np.clip(g + (x - g) * 1.5, 0, 1) * 255 + 0.5).astype(np.uint8)).save(path)


DAY = ((255, 226, 170), (150, 200, 232), (64, 132, 210), (255, 226, 160), (255, 246, 230), 0.75)


def day(sun=(-24, 24), key=(-140, 40), power=5.2, seed=3.1):
    return Shot((186, 206, 224), 0.0014, sun, (255, 226, 178), power, (*DAY, seed), key, 0.5)


def wood(s, x0, y0, y1, n, gap):
    for _ in range(n):
        x, y = s.rnd.uniform(-x0, x0), s.rnd.uniform(y0, y1)
        if abs(x) > gap:
            s.put(s.rnd.choice(["Prop_Oak", "Prop_Oak_2", "Prop_Oak_3", "Prop_Pine", "Prop_Pine_2"]), x, y, -0.6, s.rnd.uniform(10, 17), s.rnd.uniform(0, 360))


def lens(s, mm=15):
    s.cam.data.lens = mm


def match():
    """Матч: герой бьёт волков, золото летит в сундук казны, армия идёт на Цитадель."""
    s = day(seed=5.2)
    lens(s)
    s.lawn(lambda x, y: x < -3.4 and math.hypot(x + 6, (y - 20) * 0.7) > 4.4)
    dirt = s.material("dirt", (150, 118, 78), (196, 160, 112), 0.7)
    road = lambda y: 6.6 + (y - 18) * 0.13
    for j in range(24):
        y = 12 + j * 2
        s.box(road(y) - max(0, 18 - y) * 0.3, y, -0.14, 9 + s.rnd.uniform(-0.6, 0.6), 2.2, 0.5, dirt, s.rnd.uniform(-3, 3))
    for _ in range(46):
        x, y = s.rnd.uniform(-52, 6), s.rnd.uniform(34, 66)
        if x < -4 or y > 60:
            s.put(s.rnd.choice(["Prop_Oak", "Prop_Oak_2", "Prop_Pine", "Prop_Pine_2"]), x, y, -0.6, s.rnd.uniform(10, 17), s.rnd.uniform(0, 360))
    s.hero(-10.0, 18.6, 0, 74, 104)
    s.put("Creep_WolfLeader", -5.0, 20.5, 0, 5.2, -48)
    s.put("Creep_Wolf", -8.2, 28, 0, 4.0, -20)
    s.put("Creep_Wolf", -2.6, 28.5, 0, 4.0, -30)
    stone = s.material("stone", (176, 160, 136), (222, 206, 178), 1.4)
    s.tube(0.7, 19.6, -0.3, 3.0, 2.9, 0.6, stone, 40)
    s.put("Treasury_Coins", 0.7, 19.6, 0.3, 4.0, 0)
    for i in range(9):
        t = i / 8
        s.coin(-4.6 + t * 5.2, 17.4 + t, 3.0 + 3.6 * math.sin(t * 2.9) + t * 0.6, 0.46, i * 47)
    s.put("Citadel", 23, 104, -1.5, 34, -8)
    for x, y in ((5, 84), (44, 84)):
        s.put("Kingdom_Tower", x, y, -1, 19, 0)
    for i in range(5):
        y = 20 + i * 4.6
        for d in (-1.7, 1.7):
            n = "Kingdom_Cavalry" if i == 4 else "Kingdom_Archer" if i == 2 else "Kingdom_Spear"
            s.put(n, road(y) + 0.6 + d, y, 0.1, 5.8 if i == 4 else 4.7, 166)
    s.put("Lobby_Banner", 4.6, 24, 0, 7.6, 10)
    s.look((0, 0, 5.0), -1)
    return s


def base():
    """Своя база: договор у гоблина, здания острова, монеты."""
    s = day((-30, 24), (150, 38), seed=1.4)
    lens(s)
    s.lawn(lambda x, y: abs(x + 6) > 5.4 or y > 27)
    path = s.material("path", (178, 154, 122), (218, 194, 158), 0.8)
    for i in range(6):
        for j in range(8):
            s.box(-11.4 + i * 2.2 + (j % 2) * 0.8, 12 + j * 1.9, -0.12 + s.rnd.uniform(-0.03, 0.03), 2.1, 1.8, 0.5, path, s.rnd.uniform(-1, 1))
    s.put("Lobby_Keep", -3, 118, -2, 62)
    s.put("Lobby_Gatehouse", -3, 90, -2, 22)
    for sx in (-1, 1):
        s.put("Lobby_CastleTower", -3 + sx * 13, 90, -2, 30)
        s.put("Lobby_CastleTower", -3 + sx * 36, 98, -2, 33)
        s.put("Lobby_CastleWall", -3 + sx * 24, 94, -2, 15)
    s.put("Steward", -4.4, 20.6, 0.1, 5.6, 180 - 34)
    s.hero(-10.6, 18.6, 0.1, 58, 84, False)
    paper, ink, wax = s.flat((250, 238, 206), 0.8, 0, 0.3), s.flat((90, 74, 60)), s.flat((210, 36, 36), 0.35)
    tilt = Matrix.Translation((-7.1, 17.2, 4.7)) @ Matrix.Rotation(math.radians(-8), 4, "Y")
    for cx, cz, sx, sz, mat, dy in ((0, 0, 2.4, 3.1, paper, 0), (0, 1.0, 1.4, 0.24, ink, -0.1), (0, 0.5, 1.8, 0.12, ink, -0.1),
                                    (0, 0.15, 1.8, 0.12, ink, -0.1), (-0.15, -0.2, 1.5, 0.12, ink, -0.1), (-0.4, -1.0, 0.9, 0.1, ink, -0.1)):
        s.box(0, 0, 0, sx, 0.12, sz, mat, 0, 0.04).matrix_world = tilt @ Matrix.Translation((cx, dy, cz))
    s.tube(0, 0, 0, 0.4, 0.4, 0.2, wax).matrix_world = tilt @ Matrix.Translation((0.65, -0.12, -0.95)) @ Matrix.Rotation(math.radians(90), 4, "X")
    s.put("Work_Sawmill", 3.4, 37, -0.2, 8.6, 14)
    s.put("Work_Blade", 1.2, 25.5, -0.2, 3.4, 60)
    s.put("Work_Quarry", 21, 44, -0.2, 11, -18)
    s.put("Home_Mill", 14, 58, -0.4, 20, -10)
    s.put("Prop_Chest", 8.4, 19.6, 0, 3.8, -20)
    for i in range(20):
        a = i * 2.4
        s.coin(8.2 + math.cos(a) * (2.2 + i * 0.08), 18.4 + math.sin(a) * 1.3, 0.3 + (i % 3) * 0.16, 0.44, i * 31, 8 + i * 5 % 20)
    for i, (x, z, r) in enumerate(((8.4, 6.6, 1.05), (6.4, 5.6, 0.75), (10.5, 5.7, 0.75), (7.4, 8.2, 0.6), (9.8, 8.0, 0.6))):
        s.coin(x, 18.4, z, r, 10 - i * 8)
    for x, y in ((-13, 23), (13, 21), (4.6, 17)):
        s.put("Prop_Flowers", x, y, -0.2, 1.7, x * 50)
    s.look((0, 0, 5.0), 1)
    return s


def hall(fire=(255, 150, 60), haze=(70, 62, 120)):
    s = Shot(haze, 0.003, (4, 30), (210, 214, 255), 2.6,
             ((176, 150, 220), (96, 92, 190), (40, 44, 110), (220, 190, 255), (170, 150, 220), 0.7), (150, 46), 0.7)
    stone = s.material("stone", (104, 100, 122), (164, 158, 180), 1.1, bump=0.6)
    dark = s.material("dark", (74, 70, 100), (122, 114, 146), 1.4, bump=0.6)
    for i in range(22):
        for j in range(-6, 7):
            s.box(j * 2.7 + (i % 2) * 1.3, 9 + i * 2.7, -0.3 + s.rnd.uniform(-0.05, 0.05), 2.6, 2.6, 0.6, stone, 0, 0.09)
    for sx in (-1, 1):
        for y in range(12, 66, 5):
            for r in range(8):
                s.box(sx * (17 + s.rnd.uniform(-0.12, 0.12)), y + (r % 2) * 2.2, 1.2 + r * 2.4, 1.6, 4.8, 2.3, dark)
        for y in (30, 46):
            s.box(sx * 13.6, y, 0.7, 2.8, 2.8, 1.4, dark)
            s.tube(sx * 13.6, y, 1.4, 1.1, 0.95, 14, stone)
        for y in (25, 40):
            s.put("Prop_Brazier", sx * 10.6, y, 0, 3.4)
            s.light(sx * 10.6, y - 0.4, 4.6, fire, 420)
    for i in range(12):
        for r in range(9):
            s.box((i - 5.5) * 3.2 + (r % 2) * 1.5, 64, 1.2 + r * 2.4, 3.1, 1.6, 2.3, dark)
    s.box(0, 66, 12, 44, 1, 26, dark)  # чтобы между камнями не просвечивало небо
    for sx in (-1, 1):
        s.box(sx * 18.4, 38, 12, 1, 60, 24, dark)
    s.box(0, 62.6, 6, 9, 1.4, 12, s.flat((40, 26, 54)), 0, 0.3)
    s.light(0, 10, 10, (255, 236, 214), 1300, 3)
    return s


def trials():
    """Коридор: удары по манекену, тролль в зале, сундук с печатями."""
    s = hall()
    lens(s)
    s.dummy(-5.6, 20)
    s.hero(-10.0, 18.6, 0, 74, 96)
    star = s.glow((255, 214, 70), 1.8)
    for i in range(9):
        s.box(0, 0, 0, 0.18, 0.16, 1.1, star, 0, 0.02).matrix_world = (
            Matrix.Translation((-7.3, 17.4, 4.6)) @ Matrix.Rotation(i / 9 * 6.2832, 4, "Y") @ Matrix.Translation((0, 0, 1.0)))
    s.light(-7.5, 16.4, 5, (255, 224, 150), 200, 0.4)
    s.put("Creep_Troll", 1.2, 28, 0, 10.8, -4)
    s.ring(1.0, 24, 4.4, (255, 34, 24), 1.5)
    s.light(1.2, 20, 8, (255, 206, 160), 900, 2)
    s.put("Prop_Chest", 8.4, 20, 0, 4.0, -20)
    for i, (px, pz, r) in enumerate(((8.4, 6.9, 1.1), (6.4, 5.9, 0.8), (10.5, 6.0, 0.8), (7.3, 8.6, 0.65), (9.7, 8.5, 0.65))):
        s.seal(px, 18.6, pz, r, 10 - i * 8)
    for i in range(9):
        s.seal(5.6 + i * 0.75, 17.6 + (i % 3) * 0.5, 0.3, 0.5, i * 40)
    s.light(8.6, 15, 7, (255, 220, 160), 500, 1)
    s.look((0, 0, 5.0), -1, 0.45)
    return s


def portal():
    """Портал «Учебный матч»: учебный двор, герой с мечом машет нам, рядом манекен. Три слоя, как у прочих порталов."""
    s = Shot((176, 214, 226), 0.0012, (-14, 16), (255, 224, 160), 5.4,
             ((255, 226, 160), (140, 206, 226), (52, 140, 206), (255, 226, 160), (255, 244, 226), 0.75, 4.4), (-136, 34), 0.5)
    s.layer = "far"
    rock = s.material("rock", (92, 100, 92), (160, 160, 134), 0.05, bump=0.8)
    land = P.rolling(2.4, 0.04, 4)
    s.ground(lambda x, y: land(x, y) - 2 - P.under(y), -220, 220, 10, 420, 4, s.material("meadow", (78, 116, 44), (136, 160, 62), 0.08))
    for i, (x, y, w, h) in enumerate(((-220, 640, 240, 190), (230, 700, 260, 230), (10, 900, 320, 170))):
        s.mountain(x, y, w, h, i + 41, rock, -20)
    s.put("Kingdom_Tower", -13, 96, -2, 32, 12)
    s.put("Kingdom_Tower", 15, 120, -2, 36, -14)
    for _ in range(70):
        x, y = s.rnd.uniform(-70, 70), s.rnd.uniform(48, 170)
        if abs(x) > 6:
            s.put(s.rnd.choice(["Prop_Oak", "Prop_Oak_2", "Prop_Pine", "Prop_Pine_2"]), x, y, land(x, y) - 2.4, s.rnd.uniform(9, 16), s.rnd.uniform(0, 360))
    s.layer = "mid"
    stone = s.material("stone", (166, 146, 112), (208, 188, 150), 1.4)
    lawn = lambda x, y: -0.25 - max(0, y - 32) * 0.4
    s.ground(lawn, -28, 28, 11, 42, 0.6, s.material("lawn", (78, 112, 42), (130, 152, 58), 0.5))
    s.grass(lawn, (-14, 14, 12, 34), 1700, 0.8, P.GRASS, lambda x, y: abs(x) > 4.4)
    for i in range(-2, 2):
        for j in range(12):
            s.box((i + 0.5) * 2.2 + (j % 2) * 0.4, 12 + j * 1.8, -0.1 + s.rnd.uniform(-0.04, 0.04), 2.1, 1.7, 0.5, stone, s.rnd.uniform(-1, 1))
    s.dummy(2.7, 23.5)
    s.hero(-1.8, 19.5, 0.1, 52, 112)
    s.put("Prop_WeaponRack", -5.2, 27, 0, 4.4, 24)
    s.layer = "near"
    s.put("Prop_Bush", -4.2, 12, -1.0, 2.6, 20)
    s.put("Prop_Bush_2", 4.6, 12, -1.0, 2.6, 80)
    s.put("Prop_Flowers", -2.9, 11, -0.6, 1.4)
    s.put("Prop_Flowers_2", 3.2, 11, -0.6, 1.4, 60)
    s.put("Prop_Oak_2", -9.6, 15, 2.8, 13, 50)
    s.look((0, 0, 4.5), 3)
    return s


if __name__ == "__main__":
    os.makedirs(P.OUT, exist_ok=True)
    for fn in (match, base, trials):
        if not P.WHICH or fn.__name__ in P.WHICH:
            fn().shot(fn.__name__)
    if not P.WHICH or "portal" in P.WHICH:
        portal().render("tutorial")  # слои для tools/portals/bake.py, квадрат: ширина 1024
