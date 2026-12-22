"""Картинки внутри порталов лобби: шесть закатных сцен из моделей самой игры, рендер Blender (Cycles).

Запуск: python3 tools/portals/scenes.py ПАПКА_МОДЕЛЕЙ ПАПКА_ВЫХОДА [сцена,сцена] [размер] [сэмплов]
Нужен пакет bpy (pip install bpy). ПАПКА_МОДЕЛЕЙ — общая папка проекта: в ней hdcloud/ и blender-proba/.
Каждая сцена рисуется тремя слоями с одной камеры: far (небо и даль), mid (герои и постройки), near (рамка у самого
портала). Слои двигает относительно друг друга src/client/LobbyPortals.client.lua, поэтому за ближним слоем дальний
дорисован целиком: предметы других слоёв камера не видит, но тени и отсветы от них остаются.
Кадр: окно портала 10.2 на 17.2 стада, картинка квадратная 19.4 стада, камера в 22 стадах от портала.
"""
import math, os, random, sys

import bpy
from mathutils import Matrix, Vector

SRC, OUT = sys.argv[1], sys.argv[2]
WHICH = sys.argv[3].split(",") if len(sys.argv) > 3 and sys.argv[3] != "all" else None
SIZE = int(sys.argv[4]) if len(sys.argv) > 4 else 1024
SAMPLES = int(sys.argv[5]) if len(sys.argv) > 5 else 32
LAYERS = ("far", "mid", "near")
SKINS = {"House": "doma/Houses", "CastleWall": "zamok/Castle", "CastleTower": "zamok/Castle", "Gatehouse": "zamok/Castle",
         "Keep": "zamok/Castle", "Cathedral": "gorod/Temple", "Palace": "gorod/City", "Knight": "plaza/Plaza", "Banner": "plaza/Plaza",
         "Lamp": "plaza/Plaza", "Portal": "plaza/Plaza"}


def lin(c):
    return tuple((x / 255 / 12.92) if x / 255 < 0.04045 else ((x / 255 + 0.055) / 1.055) ** 2.4 for x in c)


class Scene:
    # sun — где солнце на небе (азимут от взгляда, высота), key — откуда на самом деле падает свет: сбоку и чуть из-за
    # спины, иначе у героев против солнца были бы чёрные лица; встречный свет от солнца остаётся контуром
    def __init__(self, haze, density, sun, sun_color, sun_power, sky, key=(118, 24), rim=0.45):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        self.sc = bpy.context.scene
        self.cache, self.objs = {}, {k: [] for k in LAYERS}
        self.haze, self.density = lin(haze), density
        self.layer = "mid"
        self.rnd = random.Random(7)
        self.sun_dir = Vector((math.sin(math.radians(sun[0])) * math.cos(math.radians(sun[1])),
                               math.cos(math.radians(sun[0])) * math.cos(math.radians(sun[1])), math.sin(math.radians(sun[1]))))
        a, e = math.radians(key[0]), math.radians(key[1])
        key_dir = Vector((math.sin(a) * math.cos(e), math.cos(a) * math.cos(e), math.sin(e)))
        for way, power in ((key_dir, 1), (self.sun_dir, rim)):
            l = bpy.data.lights.new("Sun", "SUN")
            l.energy, l.color, l.angle = sun_power * power, lin(sun_color), math.radians(1.5)
            o = bpy.data.objects.new("Sun", l)
            o.rotation_euler = way.to_track_quat("Z", "Y").to_euler()
            self.sc.collection.objects.link(o)
        self.world(sky)
        cam = bpy.data.cameras.new("Cam")
        cam.sensor_width, cam.lens, cam.clip_end = 19.4, 22, 9000
        self.cam = bpy.data.objects.new("Cam", cam)
        self.sc.collection.objects.link(self.cam)
        self.sc.camera = self.cam

    # небо: переход от горизонта к зениту, сияние вокруг солнца, полосы облаков
    def world(self, sky):
        rich = lambda c: tuple(max(0, sum(c) / 3 + (v - sum(c) / 3) * 1.55) for v in c)
        horizon, middle, zenith, glow, cloud = [rich(lin(c)) for c in sky[:5]]
        amount = sky[5]
        w = bpy.data.worlds.new("W")
        self.sc.world = w
        nt = w.node_tree
        N, L = nt.nodes, nt.links
        for n in list(N):
            N.remove(n)

        def node(kind, **kw):
            n = N.new(kind)
            for k, v in kw.items():
                setattr(n, k, v)
            return n
        co = node("ShaderNodeTexCoord")
        sep = node("ShaderNodeSeparateXYZ")
        L.new(co.outputs["Generated"], sep.inputs[0])
        ramp = node("ShaderNodeValToRGB")
        e = ramp.color_ramp.elements
        e[0].position, e[0].color = 0.0, (*horizon, 1)
        e[1].position, e[1].color = 0.62, (*zenith, 1)
        m = e.new(0.2)
        m.color = (*middle, 1)
        L.new(sep.outputs["Z"], ramp.inputs[0])
        dot = node("ShaderNodeVectorMath", operation="DOT_PRODUCT")
        dot.inputs[1].default_value = self.sun_dir
        L.new(co.outputs["Generated"], dot.inputs[0])

        def lobe(power, gain):
            c = node("ShaderNodeMath", operation="MAXIMUM")
            c.inputs[1].default_value = 0
            L.new(dot.outputs["Value"], c.inputs[0])
            p = node("ShaderNodeMath", operation="POWER")
            p.inputs[1].default_value = power
            L.new(c.outputs[0], p.inputs[0])
            g = node("ShaderNodeMath", operation="MULTIPLY")
            g.inputs[1].default_value = gain
            L.new(p.outputs[0], g.inputs[0])
            return g.outputs[0]
        # облака: шум на плоскости над головой, вытянутый в полосы
        div = node("ShaderNodeVectorMath", operation="DIVIDE")
        up = node("ShaderNodeMath", operation="ADD")
        up.inputs[1].default_value = 0.09
        L.new(sep.outputs["Z"], up.inputs[0])
        comb = node("ShaderNodeCombineXYZ")
        for i in range(3):
            L.new(up.outputs[0], comb.inputs[i])
        L.new(co.outputs["Generated"], div.inputs[0])
        L.new(comb.outputs[0], div.inputs[1])
        mapn = node("ShaderNodeMapping")
        mapn.inputs["Scale"].default_value = (0.7, 1.5, 0)
        mapn.inputs["Location"].default_value = (sky[6] if len(sky) > 6 else 3.1, 1.7, 0)
        L.new(div.outputs[0], mapn.inputs[0])
        noise = node("ShaderNodeTexNoise")
        noise.inputs["Scale"].default_value, noise.inputs["Detail"].default_value, noise.inputs["Roughness"].default_value = 0.9, 9, 0.58
        noise.inputs["Distortion"].default_value = 0.35
        L.new(mapn.outputs[0], noise.inputs["Vector"])
        cr = node("ShaderNodeMapRange", interpolation_type="SMOOTHSTEP")
        cr.inputs["From Min"].default_value, cr.inputs["From Max"].default_value = 0.5, 0.68
        cr.inputs["To Max"].default_value = amount
        L.new(noise.outputs[0], cr.inputs["Value"])
        mix = node("ShaderNodeMix", data_type="RGBA")
        L.new(cr.outputs[0], mix.inputs["Factor"])
        L.new(ramp.outputs[0], mix.inputs["A"])
        mix.inputs["B"].default_value = (*cloud, 1)
        out = mix.outputs["Result"]
        for power, gain in ((900, 9.0), (60, 0.9), (7, 0.45)):
            add = node("ShaderNodeMix", data_type="RGBA", blend_type="ADD")
            add.clamp_result = False
            L.new(lobe(power, gain), add.inputs["Factor"])
            add.clamp_factor = False
            L.new(out, add.inputs["A"])
            add.inputs["B"].default_value = (*glow, 1)
            out = add.outputs["Result"]
        bg = node("ShaderNodeBackground")
        bg.inputs[1].default_value = 1.15
        L.new(out, bg.inputs[0])
        o = node("ShaderNodeOutputWorld")
        L.new(bg.outputs[0], o.inputs[0])
        self.bg = bg

    # дымка: чем дальше предмет, тем больше в нём цвета закатного воздуха
    def fog(self, m, gain=1.0):
        if m.get("fog"):
            return m
        m["fog"] = 1
        nt = m.node_tree
        N, L = nt.nodes, nt.links
        out = next(n for n in N if n.type == "OUTPUT_MATERIAL" and n.is_active_output)
        src = out.inputs[0].links[0].from_socket
        cd = N.new("ShaderNodeCameraData")
        mul = N.new("ShaderNodeMath")
        mul.operation = "MULTIPLY"
        mul.inputs[1].default_value = -self.density * gain
        ex = N.new("ShaderNodeMath")
        ex.operation = "EXPONENT"
        inv = N.new("ShaderNodeMath")
        inv.operation = "SUBTRACT"
        inv.inputs[0].default_value = 1
        em = N.new("ShaderNodeEmission")
        em.inputs[0].default_value = (*self.haze, 1)
        mix = N.new("ShaderNodeMixShader")
        L.new(cd.outputs["View Distance"], mul.inputs[0])
        L.new(mul.outputs[0], ex.inputs[0])
        L.new(ex.outputs[0], inv.inputs[1])
        L.new(inv.outputs[0], mix.inputs[0])
        L.new(src, mix.inputs[1])
        L.new(em.outputs[0], mix.inputs[2])
        L.new(mix.outputs[0], out.inputs[0])
        return m

    def material(self, name, c0, c1, scale, rough=0.9, bump=0.4, metal=0.0, emit=0.0, stretch=(1, 1, 1), detail=8):
        m = bpy.data.materials.new(name)
        if not m.node_tree:
            m.use_nodes = True
        N, L = m.node_tree.nodes, m.node_tree.links
        b = N["Principled BSDF"]
        g = N.new("ShaderNodeNewGeometry")
        mp = N.new("ShaderNodeMapping")
        mp.inputs["Scale"].default_value = stretch
        L.new(g.outputs["Position"], mp.inputs[0])
        n = N.new("ShaderNodeTexNoise")
        n.inputs["Scale"].default_value, n.inputs["Detail"].default_value, n.inputs["Roughness"].default_value = scale, detail, 0.62
        L.new(mp.outputs[0], n.inputs["Vector"])
        r = N.new("ShaderNodeValToRGB")
        r.color_ramp.elements[0].position, r.color_ramp.elements[0].color = 0.34, (*lin(c0), 1)
        r.color_ramp.elements[1].position, r.color_ramp.elements[1].color = 0.66, (*lin(c1), 1)
        L.new(n.outputs[0], r.inputs[0])
        L.new(r.outputs[0], b.inputs["Base Color"])
        b.inputs["Roughness"].default_value, b.inputs["Metallic"].default_value = rough, metal
        if emit:
            L.new(r.outputs[0], b.inputs["Emission Color"])
            b.inputs["Emission Strength"].default_value = emit
        if bump:
            bp = N.new("ShaderNodeBump")
            bp.inputs["Strength"].default_value, bp.inputs["Distance"].default_value = bump, 0.4
            L.new(n.outputs[0], bp.inputs["Height"])
            L.new(bp.outputs[0], b.inputs["Normal"])
        return self.fog(m)

    def glow(self, color, power):
        m = bpy.data.materials.new("glow")
        if not m.node_tree:
            m.use_nodes = True
        b = m.node_tree.nodes["Principled BSDF"]
        b.inputs["Base Color"].default_value = (*lin(color), 1)
        b.inputs["Emission Color"].default_value = (*lin(color), 1)
        b.inputs["Emission Strength"].default_value = power
        return m

    def add(self, mesh, matrix, mat=None):
        o = bpy.data.objects.new("o", mesh)
        self.sc.collection.objects.link(o)
        o.matrix_world = matrix
        if mat:
            if not mesh.materials:
                mesh.materials.append(mat)
            o.material_slots[0].link = "OBJECT"
            o.material_slots[0].material = mat
        self.objs[self.layer].append(o)
        return o

    # модель игры: середина в начале координат, низ на z = 0, высота 1, лицом к камере
    def mesh(self, name):
        if name in self.cache:
            return self.cache[name]
        path = None
        for root in ("units", "buildings", "map", "decor", "decor2", "pilot", "goblin", "creeps", "houses", "camps-blender", "weapons"):
            p = "%s/hdcloud/%s/%s/model.glb" % (SRC, root, name)
            if os.path.exists(p):
                path = p
                break
        if not path:
            for root in ("doma", "zamok", "gorod", "plaza", "stena"):
                p = "%s/blender-proba/%s/%s.glb" % (SRC, root, name)
                if os.path.exists(p):
                    path = p
                    break
        assert path, name
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=path)
        new = [o for o in bpy.data.objects if o not in before]
        meshes = [o for o in new if o.type == "MESH"]
        for o in meshes:
            o.data = o.data.copy()
            o.data.transform(o.matrix_world)
            o.parent = None
            o.matrix_world = Matrix()
            for md in list(o.modifiers):
                o.modifiers.remove(md)
        bpy.ops.object.select_all(action="DESELECT")
        for o in meshes:
            o.select_set(True)
        bpy.context.view_layer.objects.active = meshes[0]
        if len(meshes) > 1:
            bpy.ops.object.join()
        me = meshes[0].data
        lo = [min(v.co[i] for v in me.vertices) for i in range(3)]
        hi = [max(v.co[i] for v in me.vertices) for i in range(3)]
        h = hi[2] - lo[2]
        me.transform(Matrix.Scale(1 / h, 4) @ Matrix.Translation((-(lo[0] + hi[0]) / 2, -(lo[1] + hi[1]) / 2, -lo[2])))
        if name.startswith("Lobby_"):
            key = next(k for k in SKINS if name[6:].startswith(k))
            mk = "skin_" + SKINS[key]
            m = bpy.data.materials.get(mk)
            if not m:
                m = bpy.data.materials.new(mk)
                if not m.node_tree:
                    m.use_nodes = True
                N, L = m.node_tree.nodes, m.node_tree.links
                b = N["Principled BSDF"]
                b.inputs["Roughness"].default_value = 0.85
                t = N.new("ShaderNodeTexImage")
                t.image = bpy.data.images.load("%s/blender-proba/%s_color.png" % (SRC, SKINS[key]))
                L.new(t.outputs[0], b.inputs["Base Color"])
                # окна на картинке ярко-жёлтые: пусть светятся
                hsv = N.new("ShaderNodeSeparateColor")
                hsv.mode = "HSV"
                L.new(t.outputs[0], hsv.inputs[0])
                mr = N.new("ShaderNodeMapRange")
                mr.inputs["From Min"].default_value, mr.inputs["From Max"].default_value, mr.inputs["To Max"].default_value = 0.72, 0.9, 1.0
                L.new(hsv.outputs[2], mr.inputs["Value"])
                ms = N.new("ShaderNodeMapRange")
                ms.inputs["From Min"].default_value, ms.inputs["From Max"].default_value, ms.inputs["To Max"].default_value = 0.5, 0.65, 1.6
                L.new(hsv.outputs[1], ms.inputs["Value"])
                mm = N.new("ShaderNodeMath")
                mm.operation = "MULTIPLY"
                L.new(mr.outputs[0], mm.inputs[0])
                L.new(ms.outputs[0], mm.inputs[1])
                L.new(t.outputs[0], b.inputs["Emission Color"])
                L.new(mm.outputs[0], b.inputs["Emission Strength"])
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

    def put(self, name, x, y, z, h, yaw=0, lean=0):
        """x вправо, y вглубь, z вверх, h высота, yaw поворот в градусах (0 — лицом к нам, 90 — вправо)."""
        m = Matrix.Translation((x, y, z)) @ Matrix.Rotation(math.radians(yaw), 4, "Z") @ Matrix.Rotation(math.radians(lean), 4, "Y") @ Matrix.Scale(h, 4)
        return self.add(self.mesh(name), m)

    def ground(self, fn, x0, x1, y0, y1, step, mat):
        nx, ny = int((x1 - x0) / step) + 1, int((y1 - y0) / step) + 1
        v = [(x0 + i * step, y0 + j * step, fn(x0 + i * step, y0 + j * step)) for j in range(ny) for i in range(nx)]
        f = [(j * nx + i, j * nx + i + 1, (j + 1) * nx + i + 1, (j + 1) * nx + i) for j in range(ny - 1) for i in range(nx - 1)]
        me = bpy.data.meshes.new("ground")
        me.from_pydata(v, [], f)
        me.polygons.foreach_set("use_smooth", [True] * len(f))
        return self.add(me, Matrix(), mat)

    def box(self, x, y, z, sx, sy, sz, mat, yaw=0, bevel=0.06):
        me = bpy.data.meshes.new("box")
        import bmesh
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1)
        bmesh.ops.transform(bm, matrix=Matrix.Diagonal((sx, sy, sz, 1)), verts=bm.verts)
        if bevel:
            bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=2, affect="EDGES")
        bm.to_mesh(me)
        return self.add(me, Matrix.Translation((x, y, z)) @ Matrix.Rotation(math.radians(yaw), 4, "Z"), mat)

    def tube(self, x, y, z, r0, r1, h, mat, sides=20):
        import bmesh
        me = bpy.data.meshes.new("tube")
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=True, segments=sides, radius1=r0, radius2=r1, depth=h)
        bm.to_mesh(me)
        me.polygons.foreach_set("use_smooth", [len(p.vertices) == 4 for p in me.polygons])
        return self.add(me, Matrix.Translation((x, y, z + h / 2)), mat)

    # трава: пучки из согнутых травинок, рассыпанные по земле
    def grass(self, fn, area, count, h, colors, keep=lambda x, y: True):
        tufts = []
        for c0, c1 in colors:
            mat = self.material("grass", c0, c1, 0.6, 0.7, 0)
            b = mat.node_tree.nodes["Principled BSDF"]
            b.inputs["Transmission Weight"].default_value = 0
            b.inputs["Subsurface Weight"].default_value = 0
            v, f = [], []
            for _ in range(26):
                a, r = self.rnd.random() * 6.28, self.rnd.random() * 0.45
                px, py, d = math.cos(a) * r, math.sin(a) * r, self.rnd.random() * 6.28
                hh, bend, w = 0.55 + self.rnd.random() * 0.45, 0.15 + self.rnd.random() * 0.35, 0.028
                sx, sy = -math.sin(d) * w, math.cos(d) * w
                i = len(v)
                for t, ww in ((0, 1), (0.5, 0.8), (1, 0.05)):
                    ox, oy = px + math.cos(d) * bend * t * t, py + math.sin(d) * bend * t * t
                    v += [(ox - sx * ww, oy - sy * ww, hh * t), (ox + sx * ww, oy + sy * ww, hh * t)]
                f += [(i, i + 1, i + 3, i + 2), (i + 2, i + 3, i + 5, i + 4)]
            me = bpy.data.meshes.new("tuft")
            me.from_pydata(v, [], f)
            me.materials.append(mat)
            tufts.append(me)
        n = 0
        while n < count:
            x = self.rnd.uniform(area[0], area[1])
            y = area[2] + (area[3] - area[2]) * self.rnd.random() ** 1.6
            n += 1
            if not keep(x, y):
                continue
            s = h * self.rnd.uniform(0.6, 1.25)
            self.add(self.rnd.choice(tufts), Matrix.Translation((x, y, fn(x, y) - 0.05)) @ Matrix.Rotation(self.rnd.random() * 6.28, 4, "Z") @ Matrix.Scale(s, 4))

    def mountain(self, x, y, w, h, seed, mat, z=0, sharp=1.0):
        from mathutils import noise
        n = 90
        v, f = [], []
        for j in range(n + 1):
            for i in range(n + 1):
                u, t = i / n * 2 - 1, j / n * 2 - 1
                r = max(0, 1 - math.hypot(u, t))
                k = noise.ridged_multi_fractal(Vector((u * 1.7 + seed, t * 1.7, seed * 3.1)), 0.9, 2.1, 6, 1.0, 2.0)
                v.append((u * w, t * w * 0.6, r ** (1.1 * sharp) * h * (0.45 + 0.38 * k)))
        for j in range(n):
            for i in range(n):
                a = j * (n + 1) + i
                f.append((a, a + 1, a + n + 2, a + n + 1))
        me = bpy.data.meshes.new("mountain")
        me.from_pydata(v, [], f)
        me.polygons.foreach_set("use_smooth", [True] * len(f))
        return self.add(me, Matrix.Translation((x, y, z)), mat)

    def light(self, x, y, z, color, power, size=0.6):
        l = bpy.data.lights.new("P", "POINT")
        l.energy, l.color, l.shadow_soft_size = power, lin(color), size
        o = bpy.data.objects.new("P", l)
        o.location = (x, y, z)
        self.sc.collection.objects.link(o)

    def look(self, eye, pitch, exposure=0.0):
        self.cam.location = eye
        self.cam.rotation_euler = (math.radians(90 + pitch), 0, 0)
        self.exposure = exposure + 0.55

    def render(self, name):
        sc = self.sc
        sc.render.engine = "CYCLES"
        sc.cycles.device = "CPU"
        sc.cycles.samples = SAMPLES
        sc.cycles.use_adaptive_sampling = True
        sc.cycles.adaptive_threshold = 0.05
        sc.cycles.use_denoising = True
        sc.cycles.denoiser = "OPENIMAGEDENOISE"
        sc.cycles.max_bounces, sc.cycles.diffuse_bounces, sc.cycles.transparent_max_bounces = 5, 3, 12
        sc.cycles.sample_clamp_indirect = 4
        sc.render.use_persistent_data = True
        sc.render.resolution_x = sc.render.resolution_y = SIZE
        sc.render.image_settings.file_format = "PNG"
        sc.render.image_settings.color_mode = "RGBA"
        sc.view_settings.view_transform = "AgX"
        sc.view_settings.look = "AgX - Punchy"
        sc.view_settings.exposure = self.exposure
        for layer in LAYERS:
            for k, objs in self.objs.items():
                for o in objs:
                    o.visible_camera = k == layer
            sc.render.film_transparent = layer != "far"
            sc.render.filepath = os.path.join(OUT, "%s_%s.png" % (name, layer))
            bpy.ops.render.render(write_still=True)


# ---------------------------------------------------------------- сцены
def rolling(amp, scale, seed):
    from mathutils import noise
    return lambda x, y: noise.noise(Vector((x * scale + seed, y * scale, seed))) * amp


def under(y):
    """Дальняя земля под ногами героев опущена, чтобы не протыкала их поляну."""
    return 3 * max(0, min(1, (44 - y) / 8))


GRASS = [((70, 98, 34), (128, 150, 52)), ((88, 112, 40), (164, 168, 70))]


def duel():
    """1 на 1: два бойца на каменной площадке у обрыва, между ними садится солнце, вдали крепость."""
    s = Scene((196, 150, 170), 0.0011, (2, 5.5), (255, 176, 104), 5.5,
              ((255, 176, 98), (240, 128, 92), (84, 96, 168), (255, 190, 110), (255, 150, 118), 0.8), (-112, 22))
    stone = s.material("stone", (120, 98, 80), (178, 150, 120), 1.6)
    rock = s.material("rock", (98, 74, 62), (150, 116, 90), 0.05, bump=0.8)
    s.layer = "far"
    s.ground(lambda x, y: -34 + 5 * math.sin(x * 0.03) * math.cos(y * 0.02), -400, 400, 10, 900, 8, s.material("valley", (70, 96, 36), (140, 140, 58), 0.05))
    for i, (x, y, w, h) in enumerate(((-260, 760, 260, 190), (240, 820, 300, 230), (-60, 1100, 340, 150), (90, 640, 120, 70))):
        s.mountain(x, y, w, h, i + 2, rock, -40)
    s.put("Lobby_Keep", -44, 330, -22, 110, 10)
    for x, h in ((-80, 58), (-10, 54), (-108, 48), (-128, 44)):
        s.put("Lobby_CastleTower", x, 318, -22, h)
    for x in (-94, -66, -24, 4):
        s.put("Lobby_CastleWall", x, 322, -22, 27)
    for x, y, h in ((44, 260, 26), (58, 280, 30), (74, 262, 24), (36, 290, 28), (88, 290, 32)):
        s.put("Lobby_House" if h % 4 else "Lobby_House_2", x, y, -30, h, h * 7 % 60 - 30)
    for i in range(150):
        x, y = s.rnd.uniform(-150, 150), s.rnd.uniform(90, 310)
        s.put(s.rnd.choice(["Prop_Oak", "Prop_Pine", "Prop_Oak_2"]), x, y, -33, s.rnd.uniform(9, 16), s.rnd.uniform(0, 360))
    s.layer = "mid"
    flag = lambda x, y: 0.0
    for i in range(-5, 6):
        for j in range(0, 6):
            k = 0.5 * (j % 2)
            s.box((i + k) * 2.5, 15 + j * 1.9, -0.25 + s.rnd.uniform(-0.05, 0.05), 2.42, 1.82, 0.5, stone, s.rnd.uniform(-1, 1))
    s.put("Kingdom_Spear", -2.2, 19.5, 0, 6.6, 50)
    s.put("Pirates_Spear", 2.2, 19.5, 0, 6.1, -46)
    s.light(0, 10, 5, (255, 196, 150), 600, 3)
    for x in (-10.5, 10.5):
        s.put("Prop_Brazier", x * 0.52, 25, 0, 2.8)
        s.light(x * 0.52, 24.4, 3.4, (255, 150, 60), 160)
    s.layer = "near"
    for sx in (-1, 1):
        s.put("Prop_Rocks" if sx < 0 else "Prop_Rocks_2", sx * 4.0, 12, -1.0, 2.3, 40 * sx)
        s.put("Prop_Bush", sx * 5.8, 12.8, -0.9, 3, 20)
        s.grass(lambda x, y: -0.9, (sx * 2.6 - 1.3, sx * 2.6 + 1.3, 10.5, 12), 120, 1.3, GRASS)
    s.put("Lobby_Banner", -3.5, 12.6, 4.4, 4.2, 14)
    s.put("Prop_Oak_3", 7.3, 14.5, 2.6, 12, 70)
    s.look((0, 0, 4.6), 3)
    return s


def team():
    """2 на 2: пиратская бухта, две пары бойцов на песке, маяк и корабль."""
    s = Scene((150, 176, 208), 0.0011, (-9, 8), (255, 184, 116), 5.2,
              ((255, 196, 126), (244, 152, 118), (70, 116, 178), (255, 208, 140), (255, 176, 150), 0.75, 8.4), (-158, 28))
    rock = s.material("rock", (92, 80, 66), (150, 126, 96), 0.08, bump=0.9)
    sand = s.material("sand", (188, 150, 100), (222, 186, 130), 1.2)
    s.layer = "far"
    sea = s.material("sea", (16, 92, 112), (28, 134, 142), 0.03, rough=0.08, bump=0)
    b = sea.node_tree.nodes["Principled BSDF"]
    N, L = sea.node_tree.nodes, sea.node_tree.links
    g, n, bp = N.new("ShaderNodeNewGeometry"), N.new("ShaderNodeTexNoise"), N.new("ShaderNodeBump")
    mp = N.new("ShaderNodeMapping")
    mp.inputs["Scale"].default_value = (0.22, 0.5, 1)
    L.new(g.outputs["Position"], mp.inputs[0])
    L.new(mp.outputs[0], n.inputs["Vector"])
    n.inputs["Detail"].default_value = 6
    bp.inputs["Strength"].default_value, bp.inputs["Distance"].default_value = 0.5, 0.5
    L.new(n.outputs[0], bp.inputs["Height"])
    L.new(bp.outputs[0], b.inputs["Normal"])
    s.ground(lambda x, y: -3, -900, 900, 8, 2600, 60, sea)
    s.mountain(-190, 460, 170, 150, 5, rock, -10)
    s.mountain(230, 560, 210, 210, 9, rock, -10)
    s.mountain(36, 170, 40, 26, 4, rock, -6)
    s.put("Pirates_Lighthouse", 22, 150, 5, 44, -20)
    s.put("Pirates_Shipyard", -24, 130, -5, 40, 24)
    s.put("Pirates_Tavern", 40, 205, 4, 24, -30)
    s.layer = "mid"
    dune = rolling(0.5, 0.15, 3)
    s.ground(lambda x, y: dune(x, y) - max(0, y - 25) * 0.5, -24, 24, 11, 34, 0.5, sand)
    s.put("Kingdom_Archer", -3.9, 25, 0, 5.4, 40)
    s.put("Kingdom_Spear", -1.9, 20, 0, 5.3, 48)
    s.put("Pirates_Archer", 2.0, 20, 0, 5.2, -46)
    s.put("Pirates_Cavalry", 4.4, 27, 0, 6.4, -30)
    s.put("Prop_Chest", 0.1, 25, 0, 1.9, 10)
    s.light(0, 11, 5, (255, 206, 160), 900, 3)
    s.layer = "near"
    s.put("Prop_Barrel", -2.9, 12, -0.7, 1.9, 20)
    s.put("Prop_Crate", -4.6, 13.2, -0.7, 2.5, 24)
    s.put("Prop_Anchor", 2.9, 12, -0.6, 3.2, -24, 12)
    s.put("Prop_Oak", -9.4, 15, 4.2, 11, 10)
    s.put("Prop_Rocks_3", 5.6, 12.6, -1, 3.6, 70)
    s.put("Prop_Rocks", -7.4, 12, -1, 3.8, 10)
    s.look((0, 0, 4.4), 3.5)
    return s


def bot():
    """1 против бота: механический монах у пагоды, цветущие вишни, горы в золотом свете."""
    s = Scene((176, 186, 214), 0.0011, (7, 9), (255, 200, 124), 5.6,
              ((255, 214, 142), (250, 180, 120), (110, 140, 186), (255, 222, 156), (255, 206, 160), 0.7, 1.4), (122, 26))
    rock = s.material("snow", (124, 104, 98), (236, 220, 208), 0.03, bump=0.7)
    stone = s.material("stone", (140, 122, 98), (196, 174, 140), 1.6)
    hill = rolling(1.2, 0.05, 5)
    s.layer = "far"
    for i, (x, y, w, h) in enumerate(((-220, 700, 260, 330), (200, 760, 280, 400), (10, 980, 330, 360))):
        s.mountain(x, y, w, h, i + 11, rock, -60, 1.2)
    s.ground(lambda x, y: -10 + hill(x, y) * 3, -300, 300, 12, 600, 6, s.material("meadow", (96, 104, 44), (160, 146, 66), 0.05))
    s.put("Temple_Tower", -17, 92, -9, 42, 18)
    s.put("Temple_StupaBell", 26, 104, -9, 26, -20)
    s.put("Temple_Tower", 44, 190, -10, 46, -18)
    s.put("Temple_RobotWorkshop", -52, 170, -10, 26, 26)
    for i in range(34):
        x, y = s.rnd.uniform(-90, 90), s.rnd.uniform(66, 230)
        if abs(x) > 8:
            s.put(s.rnd.choice(["Prop_CherryTree", "Prop_CherryTree", "Prop_Pine"]), x, y, -10.5, s.rnd.uniform(9, 14), s.rnd.uniform(0, 360))
    s.layer = "mid"
    for j in range(9):
        s.box(s.rnd.uniform(-0.1, 0.1), 13.5 + j * 1.9, -0.2, 6.4 + s.rnd.uniform(-0.5, 0.5), 1.8, 0.4, stone, s.rnd.uniform(-1.5, 1.5))
    lawn = lambda x, y: hill(x, y) * 0.3 - 0.2 - max(0, y - 29) * 0.6
    s.ground(lawn, -22, 22, 11, 38, 0.5, s.material("lawn", (84, 98, 38), (134, 138, 54), 0.5))
    s.grass(lawn, (-12, 12, 12, 30), 1500, 0.9, GRASS, lambda x, y: abs(x) > 3.4)
    s.put("Temple_Archer", 0, 20.5, 0, 6.6, -8)
    for sx in (-1, 1):
        s.put("Prop_GuardianLion", sx * 4.6, 26, 0, 5.2, -sx * 14)
    s.layer = "near"
    s.put("Prop_CherryTree", -8.6, 14, 2.8, 12.5, 30)
    s.put("Prop_PaperLantern", 2.5, 12.4, 6.9, 1.5)
    s.put("Prop_PaperLantern_2", 3.2, 13, 5.8, 1.4)
    s.light(3.4, 11, 7, (255, 120, 60), 60)
    s.put("Prop_Flowers", 3.1, 11.5, -0.6, 1.5)
    s.put("Prop_Flowers_2", 4.2, 12, -0.6, 1.8, 40)
    s.put("Prop_Flowers", -3.2, 11.5, -0.6, 1.5, 80)
    s.look((0, 0, 4.4), 4)
    return s


def teambot():
    """2 против 2 ботов: лесная поляна с ручьём, двое героев спиной к нам против голема и тролля."""
    s = Scene((150, 190, 176), 0.0022, (-5, 13), (255, 208, 128), 6,
              ((255, 222, 140), (214, 212, 140), (104, 152, 160), (255, 226, 150), (255, 224, 180), 0.6, 5.2), (128, 30))
    s.layer = "far"
    moss = s.material("moss", (66, 88, 32), (124, 136, 52), 0.3)
    rock = s.material("cliff", (84, 84, 70), (142, 132, 100), 0.12, bump=1.0)
    land = rolling(2, 0.06, 2)
    s.ground(lambda x, y: land(x, y) + abs(x) * 0.05 - 1 - under(y), -120, 120, 10, 260, 2, moss)
    s.mountain(-46, 170, 60, 74, 21, rock, -6, 0.6)
    s.mountain(52, 185, 66, 88, 25, rock, -6, 0.6)
    for i in range(80):
        x, y = s.rnd.uniform(-70, 70), s.rnd.uniform(40, 170)
        if abs(x) > 5 + y * 0.055:
            s.put(s.rnd.choice(["Prop_Oak", "Prop_Oak_2", "Prop_Oak_3", "Prop_Pine", "Prop_Pine_2", "Prop_Birch"]), x, y, land(x, y) - 1, s.rnd.uniform(11, 21), s.rnd.uniform(0, 360))
    s.put("Kingdom_Tower", 7, 150, -2, 34)
    s.layer = "mid"
    glade = rolling(0.5, 0.12, 8)
    lawn = lambda x, y: glade(x, y) - 0.2 - max(0, y - 33) * 0.5
    s.ground(lawn, -26, 26, 11, 42, 0.5, s.material("lawn", (70, 92, 32), (120, 134, 48), 0.5))
    s.grass(lawn, (-14, 14, 12, 34), 2200, 0.85, GRASS, lambda x, y: abs(x) > 1.2 + 0.4 * math.sin(y))
    s.put("Creep_Golem", 2.7, 29, 0, 8.6, -20)
    s.put("Creep_Troll", -3.4, 28, 0, 6.8, 22)
    s.put("Kingdom_Spear", -2.1, 17.2, 0, 4.7, 165)
    s.put("Temple_Spear", 2.0, 17.4, 0, 4.5, 195)
    s.put("Camp_Menhir", 8.2, 30, -0.3, 6, -20)
    s.put("Camp_Menhir_2", -8.4, 31, -0.3, 6.6, 20)
    s.put("Prop_Mushrooms", 5.4, 18, -0.1, 1.4)
    s.layer = "near"
    s.put("Prop_Oak_2", -9.9, 15, 2.4, 14, 50)
    s.put("Prop_Bush", 3.9, 11.8, -1.0, 2.2, 30)
    s.put("Prop_Bush_2", 6, 12.8, -1, 3, 80)
    s.put("Prop_Mushrooms_2", 3.0, 11, -0.5, 1.2)
    s.put("Prop_Bush_2", -3.9, 11.8, -1.0, 2.0, 10)
    s.put("Prop_Flowers", -2.9, 10.8, -0.5, 1.2)
    s.look((0, 0, 4.5), 3)
    return s


def trials():
    """Коридор испытаний: каменная галерея с жаровнями, в конце чудовище в столбе света."""
    s = Scene((150, 70, 66), 0.0028, (4, 24), (255, 176, 110), 3.4,
              ((255, 156, 84), (220, 110, 76), (70, 60, 96), (255, 190, 110), (255, 150, 110), 0.7), (150, 40), 0.8)
    stone = s.material("stone", (74, 62, 58), (128, 106, 92), 1.1, bump=0.6)
    dark = s.material("dark", (52, 44, 44), (92, 76, 70), 1.4, bump=0.6)
    fire = s.glow((255, 150, 50), 9)

    def bay(y, x=7.4, h=15):
        for sx in (-1, 1):
            s.box(sx * x, y, 0.7, 2.6, 2.6, 1.4, dark)
            s.tube(sx * x, y, 1.4, 1.0, 0.86, h - 3, stone)
            s.box(sx * x, y, h - 1.1, 2.4, 2.4, 1.1, dark)
        for i in range(9):
            a = math.pi * (i + 0.5) / 9
            o = s.box(math.cos(a) * x, y, h - 0.6 + math.sin(a) * x * 0.8, 2.9, 1.8, 1.7, stone)
            o.rotation_euler = (0, -(a - math.pi / 2), 0)

    def walls(y0, y1):
        for sx in (-1, 1):
            s.box(sx * 12.4, (y0 + y1) / 2, 9, 1.2, y1 - y0, 21, dark)
            y = y0
            while y < y1:
                for r in range(8):
                    w = s.rnd.uniform(3.4, 5)
                    s.box(sx * (11.6 + s.rnd.uniform(-0.12, 0.12)), y + (r % 2) * 1.6, 1.2 + r * 2.4, 1.6, 4.4, 2.3, dark)
                y += 4.5
    s.layer = "far"
    for i in range(-8, 40):
        for j in range(-4, 5):
            s.box(j * 2.7 + (i % 2) * 1.3, 34 + i * 2.7, (-0.3 if i >= 0 else -1.2) + s.rnd.uniform(-0.05, 0.05), 2.6, 2.6, 0.6, stone, 0, 0.09)
    walls(14, 118)
    for y in (46, 62, 78, 94, 110):
        bay(y)
        for sx in (-1, 1):
            s.put("Prop_Brazier", sx * 4.9, y - 4, 0, 3.2)
            s.light(sx * 4.9, y - 4, 4, (255, 140, 50), 520)
    s.put("Midnight_Tower", 0, 215, -6, 74)
    s.mountain(-70, 420, 150, 150, 3, dark, -10)
    s.mountain(110, 460, 170, 190, 6, dark, -10)
    s.layer = "mid"
    for i in range(9):
        for j in range(-4, 5):
            s.box(j * 2.7 + (i % 2) * 1.3, 11 + i * 2.7, -0.3 + s.rnd.uniform(-0.05, 0.05), 2.6, 2.6, 0.6, stone, 0, 0.09)
    bay(30)
    s.put("Creep_Troll", 0.2, 28, 0, 8.4, 6)
    for sx in (-1, 1):
        s.put("Prop_Brazier", sx * 4.0, 22.5, 0, 2.8)
        s.light(sx * 4.0, 22, 3.8, (255, 140, 50), 420)
    s.light(0, 17, 9, (255, 170, 96), 380, 2)
    s.layer = "near"
    bay(13.4, 5.2, 10.4)
    s.put("Prop_WeaponRack", 3.6, 11.8, -0.4, 2, -30)
    s.put("Camp_Bones", -3.2, 11, -0.3, 1.2, 20)
    s.light(-3, 9.5, 5, (255, 150, 70), 90)
    s.light(3, 9.5, 5, (255, 150, 70), 90)
    s.look((0, 0, 4.6), 3, 0.25)
    return s


def home():
    """Мой замок: крепость с синими крышами в сиреневых сумерках, дорожка через сад к воротам."""
    s = Scene((156, 142, 206), 0.0011, (-38, 9), (255, 178, 132), 4.8,
              ((255, 190, 158), (212, 156, 186), (92, 98, 168), (255, 186, 150), (255, 170, 180), 0.8, 6.3), (-122, 22))
    s.layer = "far"
    rock = s.material("rock", (96, 86, 108), (158, 136, 148), 0.05, bump=0.8)
    land = rolling(3, 0.03, 4)
    slope = lambda x, y: land(x, y) - 3 + max(0, y - 60) * 0.06 - under(y)
    s.ground(slope, -260, 260, 10, 420, 4, s.material("meadow", (78, 104, 52), (132, 144, 72), 0.08))
    for i, (x, y, w, h) in enumerate(((-250, 720, 260, 210), (250, 760, 280, 260), (0, 1000, 330, 190))):
        s.mountain(x, y, w, h, i + 31, rock, -20)
    s.put("Lobby_Keep", 0, 172, 1, 88)
    s.put("Lobby_Gatehouse", 0, 142, 0, 30)
    for sx in (-1, 1):
        s.put("Lobby_CastleTower", sx * 14, 140, 0, 40)
        s.put("Lobby_CastleTower", sx * 40, 150, 0, 46)
        s.put("Lobby_CastleWall", sx * 27, 146, 0, 21)
    path = s.material("path", (150, 126, 104), (196, 170, 140), 0.8)
    s.ground(lambda x, y: slope(x, y) + 0.35, -3.2, 3.2, 10, 140, 1.6, path)
    for i in range(60):
        x, y = s.rnd.uniform(-80, 80), s.rnd.uniform(52, 136)
        if abs(x) > 9:
            s.put(s.rnd.choice(["Prop_Oak", "Prop_Oak_3", "Prop_Pine_3", "Prop_CherryTree", "Prop_Bush"]), x, y, slope(x, y) - 0.4, s.rnd.uniform(6, 11), s.rnd.uniform(0, 360))
    s.put("Lobby_House", -20, 92, slope(-20, 92), 15, 40)
    s.put("Lobby_House_3", 21, 98, slope(21, 98), 15, -38)
    s.layer = "mid"
    lawn = lambda x, y: land(x, y) * 0.1 - 0.2 - max(0, y - 34) * 0.4
    s.ground(lawn, -28, 28, 11, 42, 0.5, s.material("lawn", (76, 100, 44), (124, 140, 62), 0.5))
    s.grass(lawn, (-15, 15, 12, 36), 2000, 0.8, GRASS, lambda x, y: abs(x) > 2.4)
    for j in range(13):
        s.box(s.rnd.uniform(-0.15, 0.15), 12.5 + j * 1.9, -0.15, 4.2 + s.rnd.uniform(-0.4, 0.4), 1.75, 0.5, path, s.rnd.uniform(-3, 3))
    s.put("Prop_LampPost", -3.4, 21, 0, 6, 0)
    s.put("Prop_LampPost", 4.0, 27, 0, 6, 180)
    s.light(-3.2, 19.6, 4.6, (255, 190, 100), 90)
    s.put("Prop_Well", 4.6, 24, -0.1, 3.8, -20)
    s.put("Kingdom_Cavalry", -0.2, 25.5, 0.1, 6, 14)
    for x, y in ((-5.2, 16.4), (-6.2, 18), (5.2, 16.6), (-5.6, 24), (6.6, 25)):
        s.put(s.rnd.choice(["Prop_Flowers", "Prop_Flowers_2"]), x, y, -0.2, 1.5, x * 60)
    s.layer = "near"
    s.put("Prop_CherryTree", 8.7, 14, 3.0, 12, 200)
    s.put("Prop_Flowers_2", -3.2, 11.4, -0.6, 1.5)
    s.put("Prop_Flowers", -4.3, 11.8, -0.7, 1.9, 60)
    s.put("Prop_Bush_2", -5.7, 12.6, -1, 2.8, 60)
    s.put("Prop_Flowers", 3.3, 11.2, -0.7, 1.6, 100)
    s.look((0, 0, 4.4), 4.5)
    return s


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for fn in (duel, team, bot, teambot, trials, home):
        if not WHICH or fn.__name__ in WHICH:
            fn().render(fn.__name__)
