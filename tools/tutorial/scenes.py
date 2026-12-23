"""Картинки слайдов первого входа в духе баннеров Roblox: матчи, своя база, Коридор. На каждой одно действие. Рендер Blender (Cycles)
из моделей самой игры, помощник тот же, что у порталов лобби (tools/portals/scenes.py).

Запуск: python3 tools/tutorial/scenes.py ПАПКА_МОДЕЛЕЙ ПАПКА_ВЫХОДА [кадр,кадр] [ширина] [сэмплов]
Нужны пакеты bpy, numpy и Pillow. ПАПКА_МОДЕЛЕЙ — общая папка проекта (hdcloud/ и blender-proba/).
Герой — жёлтая фигурка, как персонаж Roblox: по ней видно, где на картинке игрок. Текста на картинке нет, он в полосе под
ней (Shared.Intro). Края картинки экран обрезает, важное держим в середине.
"""
import math, os, sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "portals"))
import scenes as P  # noqa: E402
import bpy  # noqa: E402
import numpy as np  # noqa: E402
from PIL import Image  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

ASPECT = 2.2  # на телефоне полоса с текстом внизу срезает верх и низ, на планшете — бока
FRESH = {  # модель: (файл, общая картинка набора)
    "Steward": ("blender-proba/upravlyayushchiy/Goblin_Steward.glb", "blender-proba/upravlyayushchiy/Steward_color.png"),
    "Quest": ("blender-proba/upravlyayushchiy/Prop_QuestMark.glb", "blender-proba/upravlyayushchiy/Steward_color.png"),
    "Citadel": ("blender-proba/citadel/Kingdom_Citadel.glb", "blender-proba/citadel/Citadel_color.png"),
    "Home_Forge": ("blender-proba/ostrov/Home_Forge.glb", "blender-proba/ostrov/Island_color.png"),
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


def fighter(s, x, y, yaw, arm=(110, 130), left=20, stride=24, lean=0, tool="sword", side=1):
    """Герой слайдов: фигурка Roblox со скруглёнными краями, шлем с пером и красный плащ. Рост 5.
    yaw 0 — лицом к нам, 90 — вправо. arm — наклон руки и предмета в ней: 0 вниз, 90 вперёд, 180 вверх;
    side — какая рука его держит: 1 левая, -1 правая (выбираем дальнюю от камеры, чтобы не закрыть лицо)."""
    base = Matrix.Translation((x, y, 0)) @ Matrix.Rotation(math.radians(yaw), 4, "Z")
    skin, blue, pants = s.flat((255, 206, 60), 0.4), s.flat((24, 104, 226), 0.45), s.flat((44, 58, 96), 0.5)
    steel, gold, red, dark = s.flat((196, 206, 222), 0.3, 0.6), s.flat(GOLD, 0.3, 0.6), s.flat((214, 28, 34), 0.6), s.flat((22, 20, 26))
    turn = lambda a, p: Matrix.Translation(p) @ Matrix.Rotation(math.radians(-a), 4, "X") @ Matrix.Translation([-v for v in p])
    body = base @ turn(-lean, (0, 0, 2))

    def part(at, p, size, mat, bevel=0.16):
        s.box(0, 0, 0, *size, mat, 0, bevel).matrix_world = at @ Matrix.Translation(p)

    def round_(at, p, r0, r1, h, mat, sides=36):
        o = s.tube(0, 0, 0, r0, r1, h, mat, sides)
        o.matrix_world = at @ Matrix.Translation(p)
        md = o.modifiers.new("b", "BEVEL")
        md.width, md.segments, md.limit_method = 0.1, 3, "ANGLE"
    for foot, a in ((-1, stride), (1, -stride)):
        leg = base @ turn(a, (0, 0, 2))
        part(leg, (foot * 0.5, 0, 1.25), (0.97, 0.97, 1.6), pants)
        part(leg, (foot * 0.5, -0.06, 0.3), (1.02, 1.12, 0.6), dark, 0.12)
    part(body, (0, 0, 3), (2, 1, 2), blue)
    part(body, (0, 0, 2.18), (2.06, 1.08, 0.3), dark, 0.06)
    part(body, (0, -0.55, 2.18), (0.5, 0.1, 0.4), gold, 0.04)
    part(body, (0, -0.53, 3.25), (0.8, 0.1, 0.8), gold, 0.04)
    round_(body, (0, 0, 4.55), 0.66, 0.66, 1.14, skin)
    for sx in (-0.23, 0.23):
        part(body, (sx, -0.63, 4.62), (0.15, 0.1, 0.32), dark, 0.03)
    for i in range(-6, 7):  # улыбка дугой
        part(body, (i * 0.045, -0.64, 4.23 + i * i * 0.0036), (0.075, 0.08, 0.075), dark, 0.02)
    round_(body, (0, 0, 5.05), 0.76, 0.76, 0.3, gold)
    round_(body, (0, 0, 5.38), 0.74, 0.42, 0.42, steel)
    for i in range(5):
        part(body @ turn(-22 * (i - 1), (0, 0, 5.1)), (0, 0, 6.0), (0.24, 0.5, 0.7), red, 0.1)
    v, f = [], []  # плащ: изогнутое полотно, расходится книзу
    for i in range(15):
        k = i / 14
        for q in range(13):
            u = q / 6 - 1
            v.append((u * (0.9 + 0.45 * k), 0.6 + 1.5 * k * k + 0.12 * k * math.sin(u * 7), 3.95 - 3.1 * k))
    for i in range(14):
        for q in range(12):
            a = i * 13 + q
            f.append((a, a + 1, a + 14, a + 13))
    me = bpy.data.meshes.new("cape")
    me.from_pydata(v, [], f)
    me.polygons.foreach_set("use_smooth", [True] * len(f))
    md = s.add(me, body, red).modifiers.new("t", "SOLIDIFY")
    md.thickness = 0.1
    la, ra = body @ turn(left, (-side * 1.5, 0, 3.7)), body @ turn(arm[0], (side * 1.5, 0, 3.7))
    for at, sx in ((la, -side * 1.5), (ra, side * 1.5)):
        part(at, (sx, 0, 3.3), (0.97, 0.97, 1.4), blue)
        part(at, (sx, 0, 2.35), (0.93, 0.93, 0.9), skin)
    grip = ra @ Matrix.Translation((side * 1.5, 0, 2.05)) @ Matrix.Rotation(math.radians(180 - (arm[1] - arm[0])), 4, "X")
    if tool == "sword":
        part(grip, (0, 0, 0), (0.24, 0.24, 1.0), dark, 0.05)
        part(grip, (0, 0, 0.6), (0.3, 1.3, 0.24), gold, 0.06)
        me = bpy.data.meshes.new("blade")  # клинок с ребром посередине и остриём
        o, w, d = [], 0.27, 0.09
        for h_ in (0.7, 3.6):
            o += [(0, -w, h_), (d, 0, h_), (0, w, h_), (-d, 0, h_)]
        o.append((0, 0, 4.4))
        me.from_pydata(o, [], [(k, (k + 1) % 4, (k + 1) % 4 + 4, k + 4) for k in range(4)] + [(k + 4, (k + 1) % 4 + 4, 8) for k in range(4)])
        s.add(me, grip, s.flat((226, 236, 250), 0.25, 0.4, 0.1))
    else:
        wood_m = s.flat((140, 84, 40), 0.7)
        part(grip, (0, 0, 0.6), (0.26, 0.26, 2.4), wood_m, 0.05)
        part(grip, (0, 0, 1.8), (0.9, 1.7, 0.9), steel, 0.12)


def aim(s, eye, target, mm, focus, blur=0.14, exposure=0.0):
    """Камера из eye в target. blur — размер размытия фона в стадах на расстоянии фокуса."""
    s.look(eye, 0, exposure)
    s.cam.rotation_euler = (Vector(target) - Vector(eye)).to_track_quat("-Z", "Y").to_euler()
    c = s.cam.data
    c.lens, c.dof.use_dof, c.dof.focus_distance, c.dof.aperture_fstop = mm, True, focus, mm / 1000 / blur


SKY = ((206, 234, 255), (112, 190, 250), (30, 112, 226), (255, 244, 214), (255, 255, 255), 0.8)


def outdoors(seed, key=(-128, 42)):
    """Ясный день: ровный луг до горизонта (всё, что на нём стоит, стоит на z = 0), вдали холмы и полоса леса."""
    s = Shot((176, 214, 246), 0.0011, (-30, 40), (255, 240, 208), 5.0, (*SKY, seed), key, 0.5)
    s.ground(lambda x, y: 0, -420, 420, -10, 700, 10, s.material("lawn", (88, 142, 44), (122, 174, 60), 0.12, bump=0))
    hill = s.material("hill", (84, 140, 62), (112, 164, 78), 0.02, bump=0)
    for i, (x, w, h) in enumerate(((-230, 190, 46), (-40, 220, 34), (190, 210, 52))):
        import bmesh
        me, bm = bpy.data.meshes.new("hill"), bmesh.new()
        bmesh.ops.create_uvsphere(bm, u_segments=48, v_segments=24, radius=1)
        bm.to_mesh(me)
        me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
        s.add(me, Matrix.Translation((x, 430 + i * 20, 0)) @ Matrix.Diagonal((w, 90, h, 1)), hill)
    return s


def trees(s, spots):
    for i, (x, y, h) in enumerate(spots):
        s.put(("Prop_Oak", "Prop_Oak_2", "Prop_Oak_3")[i % 3], x, y, -0.4, h, i * 70)


def road(s, way, width, y1, color):
    """Дорожка по земле: way(y) — где её середина. По краям трава и цветы, чтобы не было ровной линейки."""
    v, n = [], 160
    for i in range(n + 1):
        y = 2 + (y1 - 2) * (i / n) ** 2
        w = width / 2 * (1 + 0.04 * math.sin(y * 0.55))
        v += [(way(y) - w, y, 0.012), (way(y) + w, y, 0.012)]
    me = bpy.data.meshes.new("road")
    me.from_pydata(v, [], [(2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2) for i in range(n)])
    s.add(me, Matrix(), s.material("dirt", *color, 0.3, bump=0))
    s.grass(lambda x, y: 0, (-24, 24, 9, 60), 2600, 0.55, (((84, 140, 40), (126, 178, 58)), ((96, 152, 48), (140, 190, 70))),
            lambda x, y: abs(x - way(y)) > width / 2 + 0.2)


def match():
    """Матч: герой ведёт отряд на вражескую Цитадель."""
    s = outdoors(5.2)
    way = lambda y: -5 + 17 * (min(1, max(0, (y - 14) / 60)) ** 1.2)
    road(s, way, 8.5, 72, ((200, 160, 104), (222, 186, 130)))
    s.put("Citadel", 14, 74, 0, 13.6, -14)
    pole, red = s.flat((90, 60, 36)), s.flat((226, 24, 30), 0.7)  # красный флаг: крепость чужая
    s.box(14, 74, 15.4, 0.3, 0.3, 5, pole)
    s.box(15.9, 74, 16.7, 3.6, 0.16, 2.2, red)
    trees(s, ((-46, 110, 14), (-34, 122, 16), (-20, 112, 13), (42, 104, 14), (54, 112, 16)))
    fighter(s, -5.4, 20, 58, (100, 128), -30, 30, 8)
    for x, y in ((-0.2, 30), (3.6, 31), (2.6, 38), (6.6, 39.5)):
        s.put("Kingdom_Spear", x, y, 0, 5, 150)
    aim(s, (0, 0, 3.0), (0, 22, 3.3), 17.5, 20)
    return s


def base():
    """Своя база: герой с молотом у нового дома, рядом заработанные монеты, вдали его замок."""
    s = outdoors(1.4)
    way = lambda y: -2.4 - 13 * (min(1, max(0, (y - 14) / 70)) ** 1.3)
    road(s, way, 7, 88, ((210, 178, 126), (230, 202, 154)))
    s.put("Lobby_Keep", -17, 96, 0, 24, 0)
    trees(s, ((-50, 112, 14), (-40, 122, 16), (34, 80, 13), (46, 88, 15), (2, 116, 13)))
    s.put("Home_Forge", 8.5, 36, 0, 8.6, -14)
    fighter(s, -5.2, 20, 26, (96, 168), 12, 10, 0, "hammer", -1)
    s.put("Prop_Chest", 3.2, 19, 0, 2.8, -16)
    for i in range(3):
        for k in range(5 - i * 2 + i):
            s.coin(5.7 + i * 1.1, 18.6 + (i % 2) * 0.6, 0.1 + k * 0.16, 0.5, i * 40 + k * 15, 0)
    aim(s, (0, 0, 3.0), (0, 22, 3.3), 17.5, 20)
    return s


def trials():
    """Коридор: герой против тролля в тёмном зале."""
    s = Shot((40, 34, 84), 0.006, (4, 30), (190, 196, 255), 1.3,
             ((90, 76, 150), (56, 52, 120), (24, 26, 70), (120, 100, 200), (90, 80, 150), 0.0), (-130, 46), 0.4)
    stone, wall = s.material("stone", (92, 88, 120), (122, 116, 150), 0.25, bump=0.1), s.material("wall", (58, 52, 96), (80, 72, 122), 0.2, bump=0.1)
    s.ground(lambda x, y: -0.3, -60, 60, -10, 80, 10, s.flat((40, 38, 62)))
    for i in range(12):
        for j in range(-7, 8):
            s.box(j * 5 + (i % 2) * 2.5, 6 + i * 5, -0.3, 4.9, 4.9, 0.6, stone, 0, 0.12)
    s.box(0, 60, 15, 90, 2, 32, wall)
    for sx in (-1, 1):
        for x in (12, 25):
            s.box(sx * x, 52, 1, 5, 5, 2, wall, 0, 0.3)
            s.tube(sx * x, 52, 2, 1.9, 1.7, 26, wall, 32)
        s.put("Prop_Brazier", sx * 7.4, 46, 0, 4.4)
        s.light(sx * 7.4, 45, 6, (255, 140, 50), 1500)
    gate = s.flat((0, 0, 0), 1)  # светящийся проход в глубине, в каменной арке
    e = gate.node_tree.nodes["Principled BSDF"].inputs
    e["Emission Color"].default_value, e["Emission Strength"].default_value = (*P.lin((132, 44, 255)), 1), 0.75
    for r_, y, m in ((6.2, 58.8, stone), (4.7, 58.6, gate)):
        v = [(r_, y, 0)] + [(r_ * math.cos(k / 32 * math.pi), y, 9 + r_ * math.sin(k / 32 * math.pi)) for k in range(33)] + [(-r_, y, 0)]
        me = bpy.data.meshes.new("arch")
        me.from_pydata(v, [], [tuple(range(len(v)))])
        s.add(me, Matrix(), m)
    s.light(0, 48, 12, (130, 80, 255), 2500, 3)
    fighter(s, -5.2, 21, 66, (102, 132), -20, 26, 6)
    s.put("Creep_Troll", 4.8, 24, 0, 7.4, -42)
    s.light(-1, 6, 11, (255, 236, 214), 5200, 3)
    s.light(11, 30, 8, (255, 120, 50), 1500, 2)
    s.light(-12, 28, 8, (130, 110, 255), 1500, 2)
    aim(s, (0, 0, 3.6), (0, 22, 3.3), 17.5, 21, 0.14, 0.7)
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
