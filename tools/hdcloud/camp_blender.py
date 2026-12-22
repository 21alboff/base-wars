"""Обстановка лесных лагерей в Blender: подробная модель (доски, соломины, колотые камни, вырезанные руны) запекается
в лёгкую с картой цвета и картой рельефа. Нужен пакет bpy (pip install bpy), Meshy и кредиты не нужны.

    python3 tools/hdcloud/camp_blender.py --out ПАПКА [--only Camp_Menhir,...] [--size 1024] [--shot ПАПКА_СНИМКОВ]
    python3 tools/hdcloud/hdcloud.py upload tools/hdcloud/camps.json --out ПАПКА      # в Roblox и HDAssets.lua

Каждый предмет печётся своим процессом. Оси здесь: x вправо, y вперёд (в Roblox это -Z), z вверх, единица — стад, земля
в нуле; низ модели уходит под землю, чтобы на склоне не было щели. Габариты пишутся в src/shared/CampShapes.lua,
расставляет предметы src/server/Visuals/Camps.lua.
"""
import argparse, json, math, os, random, subprocess, sys

import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

STONE, STONE2, STONE3 = (150, 146, 156), (172, 162, 150), (118, 114, 130)
HAY, HAY2, HAYD = (222, 176, 78), (244, 212, 124), (164, 116, 48)
WOOD, WOOD2, WOOD3, ROPE = (138, 88, 52), (112, 70, 42), (162, 110, 66), (196, 162, 106)
IRON, GOLD, BONE, DBONE = (78, 78, 92), (214, 164, 62), (228, 214, 182), (196, 174, 134)
CRYS, CRYS2, GLOW, DARK = (58, 200, 236), (190, 246, 255), (150, 246, 255), (26, 22, 32)
APPLE, LEAF = (196, 48, 36), (96, 142, 54)

# руны: отрезки (x1, z1, x2, z2) в клетке от -1 до 1, x — вправо для того, кто смотрит на камень
RUNES = {
    "eye": [(0, 1, .7, 0), (.7, 0, 0, -1), (0, -1, -.7, 0), (-.7, 0, 0, 1), (0, .35, 0, -.35)],
    "peak": [(0, 1, .75, -.35), (.75, -.35, -.75, -.35), (-.75, -.35, 0, 1), (-.5, -.95, .5, -.95)],
    "bolt": [(-.5, 1, -.5, -1), (-.5, 1, .55, .35), (.55, .35, -.5, -.2), (-.5, -.2, .6, -1)],
    "hand": [(0, 1, 0, -1), (-.6, .7, -.6, -.1), (.6, .7, .6, -.1), (-.6, -.1, 0, -.6), (.6, -.1, 0, -.6)],
}


def lin(c, k=1.0):
    return tuple(min(1, max(0, x / 255 * k)) ** 2.2 for x in c) + (1.0,)


class Prop:
    """Подробная модель. Каждая деталь с low=True участвует и в лёгкой модели, остальные только в рисунке и рельефе."""

    def __init__(self, seed=1):
        import bpy
        bpy.ops.wm.read_factory_settings(use_empty=True)
        self.bpy, self.scene = bpy, bpy.context.scene
        self.R, self.mats, self.high, self.low, self.flat = random.Random(seed), {}, [], [], {}

    # ------------------------------------------------ материалы: цвет + пятна + потёртая кромка + тень в щелях

    def mat(self, kind):
        if kind in self.mats:
            return self.mats[kind]
        m = self.bpy.data.materials.new(kind)
        m.use_nodes = True
        nt = m.node_tree
        nt.nodes.clear()
        N, L = nt.nodes.new, nt.links.new

        def put(sock, v):
            if isinstance(v, (int, float, tuple)):
                sock.default_value = v
            else:
                L(v, sock)

        def math_(op, a, b):
            n = N("ShaderNodeMath")
            n.operation, n.use_clamp = op, True
            put(n.inputs[0], a)
            put(n.inputs[1], b)
            return n.outputs[0]

        def mix(f, a, b, mode="MIX"):
            n = N("ShaderNodeMix")
            n.data_type, n.blend_type = "RGBA", mode
            put(n.inputs[0], f)
            put(n.inputs[6], a)
            put(n.inputs[7], b)
            return n.outputs[2]

        def ramp(v, lo, hi):
            n = N("ShaderNodeMapRange")
            L(v, n.inputs[0])
            n.inputs[1].default_value, n.inputs[2].default_value = lo, hi
            return n.outputs[0]
        at, ca = N("ShaderNodeAttribute"), N("ShaderNodeAttribute")
        at.attribute_name, ca.attribute_name = "np", "Col"
        geo = N("ShaderNodeNewGeometry")
        up, pos = N("ShaderNodeSeparateXYZ"), N("ShaderNodeSeparateXYZ")
        L(geo.outputs["Normal"], up.inputs[0])
        L(geo.outputs["Position"], pos.inputs[0])

        def nz(scale, stretch=(1, 1, 1), detail=3, src=None):
            mp, n = N("ShaderNodeMapping"), N("ShaderNodeTexNoise")
            mp.inputs["Scale"].default_value = stretch
            L(src or at.outputs["Vector"], mp.inputs[0])
            n.inputs["Scale"].default_value, n.inputs["Detail"].default_value = scale, detail
            L(mp.outputs[0], n.inputs["Vector"])
            return n.outputs[0]
        mul = lambda c, k: mix(1.0, c, k + (1,), "MULTIPLY")
        col = ca.outputs["Color"]
        if kind != "glow":
            long_ = (1, 1, .10) if kind == "wood" else (1, 1, 1)
            col = mix(ramp(nz(3.2 if kind == "wood" else 1.1, long_), .32, .68), mul(col, (.68, .64, .66)), mul(col, (1.14, 1.10, 1.02)))
            if kind == "wood":  # волокна
                col = mix(math_("MULTIPLY", ramp(nz(9, (1, 1, .05), 2), .56, .66), .55), col, mul(col, (.52, .46, .44)))
            if kind in ("stone", "bone"):
                # крапины и тонкие трещины
                k = 7 if kind == "stone" else 5
                col = mix(math_("MULTIPLY", ramp(nz(k, detail=2), .62, .68), .30), col, mul(col, (.62, .58, .62)))
                vo = N("ShaderNodeTexVoronoi")
                vo.feature = "DISTANCE_TO_EDGE"
                vo.inputs["Scale"].default_value = .62 if kind == "stone" else 1.4
                wob, add = N("ShaderNodeTexNoise"), N("ShaderNodeVectorMath")
                wob.inputs["Scale"].default_value = 2.4
                L(at.outputs["Vector"], wob.inputs["Vector"])
                add.operation = "MULTIPLY_ADD"
                L(wob.outputs["Color"], add.inputs[0])
                add.inputs[1].default_value = (.5, .5, .5)
                L(at.outputs["Vector"], add.inputs[2])
                L(add.outputs[0], vo.inputs["Vector"])
                line = math_("MULTIPLY", ramp(vo.outputs[0], .026, .010), ramp(nz(.7), .50, .58))
                col = mix(math_("MULTIPLY", line, .85), col, mul(col, (.26, .22, .27)))
            if kind:
                bv, dot = N("ShaderNodeBevel"), N("ShaderNodeVectorMath")
                bv.samples = 8
                bv.inputs["Radius"].default_value = .10
                dot.operation = "DOT_PRODUCT"
                L(bv.outputs[0], dot.inputs[0])
                L(geo.outputs["True Normal"], dot.inputs[1])
                edge = {"straw": 0, "leaf": 0, "bone": .15, "crystal": .9}.get(kind, .55)
                if edge:
                    col = mix(math_("MULTIPLY", ramp(dot.outputs["Value"], .985, .86), edge), col, mix(.5, col, (.72, 1, 1, 1) if kind == "crystal" else (1, .94, .82, 1)))
            if kind == "stone":  # мох: сверху пятнами и каймой у земли
                n1 = nz(.9, src=geo.outputs["Position"])
                top = math_("MULTIPLY", ramp(up.outputs[2], .62, .86), ramp(n1, .50, .57))
                foot = math_("MULTIPLY", ramp(pos.outputs[2], 1.5, .1), ramp(n1, .40, .52))
                moss = mix(ramp(nz(6, src=geo.outputs["Position"], detail=4), .38, .62), lin((62, 96, 40)), lin((128, 162, 66)))
                col = mix(math_("MULTIPLY", math_("MAXIMUM", top, foot), .92), col, moss)
            ao = N("ShaderNodeAmbientOcclusion")
            ao.samples = 12
            ao.inputs["Distance"].default_value = .35 if kind == "straw" else 1.3
            col = mix(ramp(ao.outputs["AO"], 1.0, .12), col, mul(col, (.34, .24, .22) if kind in ("straw", "leaf") else (.20, .15, .18)))
            if kind != "straw":
                col = mix(1.0, col, mix(ramp(up.outputs[2], -.8, .8), (.74, .72, .80, 1), (1.12, 1.10, 1.05, 1)), "MULTIPLY")
        em, o = N("ShaderNodeEmission"), N("ShaderNodeOutputMaterial")
        L(col, em.inputs[0])
        L(em.outputs[0], o.inputs[0])
        self.mats[kind] = m
        return m

    # ------------------------------------------------ детали

    def tint(self, c, v=.08):
        return lin(c, 1 + self.R.uniform(-v, v))

    def mesh(self, kind, col, V, F, np_=None, low=True, smooth=False, bm=None):
        """col — цвет или список цветов по вершинам; np_ — координаты рисунка (по z — вдоль волокон)."""
        me = self.bpy.data.meshes.new(kind)
        if bm is not None:
            bm.to_mesh(me)
            bm.free()
        else:
            me.from_pydata([tuple(map(float, p)) for p in V], [], [tuple(int(i) for i in f) for f in F])
        me.materials.append(self.mat(kind))
        ob = self.bpy.data.objects.new(kind, me)
        self.scene.collection.objects.link(ob)
        n = len(me.vertices)
        P = np.empty(n * 3)
        me.vertices.foreach_get("co", P)
        P = P.reshape(-1, 3)
        c = np.asarray(col, np.float32)
        c = np.broadcast_to(c, (n, 4)) if c.ndim == 1 else c
        me.color_attributes.new("Col", "FLOAT_COLOR", "POINT").data.foreach_set("color", c.ravel())
        q = P if np_ is None else np_(P)
        q = np.asarray(q, np.float32) + np.array([self.R.uniform(0, 60) for _ in range(3)], np.float32)
        me.attributes.new("np", "FLOAT_VECTOR", "POINT").data.foreach_set("vector", q.ravel())
        me.polygons.foreach_set("use_smooth", [smooth] * len(me.polygons))
        self.high.append(ob)
        if low:
            self.low.append(ob)
        return ob

    def block(self, kind, col, at, half, rot=(0, 0, 0), bevel=.08, chips=0, taper=1.0, cut=(), low=True, chip=.32):
        """Брусок или колотый камень: chips — сколько углов и рёбер отбито, cut — вырезы (сетки) на лице."""
        import bmesh
        from mathutils import Euler, Matrix, Vector
        M = Matrix.Translation(at) @ Euler([math.radians(a) for a in rot], "XYZ").to_matrix().to_4x4()
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=2)
        for v in bm.verts:
            k = taper if v.co.z > 0 else 1
            v.co = Vector((v.co.x * half[0] * k, v.co.y * half[1] * k, v.co.z * half[2]))
        m = min(half)
        for _ in range(chips):
            s = [self.R.choice((-1, 1)) for _ in range(3)]
            w = [1, 1, 1]
            if self.R.random() < .6:
                w[self.R.randrange(3)] = self.R.uniform(0, .25)
            n = Vector((s[0] * w[0] * self.R.uniform(.5, 1), s[1] * w[1] * self.R.uniform(.5, 1), s[2] * w[2] * self.R.uniform(.5, 1))).normalized()
            corner = max((v.co.dot(n) for v in bm.verts))
            d = corner - m * self.R.uniform(.35, 1) * chip
            r = bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=n * d, plane_no=n, clear_outer=True)
            es = [e for e in r["geom_cut"] if isinstance(e, bmesh.types.BMEdge)]
            if es:
                bmesh.ops.holes_fill(bm, edges=es)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-3)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        if bevel:
            es = [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0) > .15]
            bmesh.ops.bevel(bm, geom=es, offset=min(bevel, m * .5), segments=2, profile=.6, affect="EDGES", clamp_overlap=True)
        axis = max(range(3), key=lambda i: half[i])  # волокна вдоль длинной стороны
        order = [i for i in range(3) if i != axis] + [axis]
        inv = np.array(M.inverted())
        bm.transform(M)
        c = self.tint(col)
        ob = self.mesh(kind, c, None, None, lambda P: (P @ inv[:3, :3].T + inv[:3, 3])[:, order], low, False, bm)
        self.flat[ob.name] = c
        for V, F in cut:
            self.carve(ob, V, F)
        return ob

    def carve(self, ob, V, F):
        """Вырезать из ob объём; дно остаётся цвета камня, свечение кладётся отдельно."""
        import bmesh
        if ob in self.low:  # лёгкая модель остаётся ровной: вырез живёт в цвете и рельефе
            self.low[self.low.index(ob)] = ob.copy()
        me = self.bpy.data.meshes.new("cut")
        me.from_pydata([tuple(map(float, p)) for p in V], [], F)
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(me)
        bm.free()
        c = self.bpy.data.objects.new("cut", me)
        self.scene.collection.objects.link(c)
        md = ob.modifiers.new("cut", "BOOLEAN")
        md.operation, md.object, md.solver = "DIFFERENCE", c, "EXACT"
        self.bpy.context.view_layer.update()
        ev = ob.evaluated_get(self.bpy.context.evaluated_depsgraph_get())
        new = self.bpy.data.meshes.new_from_object(ev, preserve_all_data_layers=True, depsgraph=self.bpy.context.evaluated_depsgraph_get())
        ob.modifiers.clear()
        ob.data = new
        # у вершин выреза нет ни цвета, ни координат рисунка: заполняем заново
        n = len(new.vertices)
        P = np.empty(n * 3)
        new.vertices.foreach_get("co", P)
        new.attributes["Col"].data.foreach_set("color", np.tile(np.array(self.flat[ob.name], np.float32), n))
        new.attributes["np"].data.foreach_set("vector", P.astype(np.float32))
        self.bpy.data.objects.remove(c)

    def rune(self, ob, name, x, z, s, y, side=1, w=.10, depth=.16):
        """Вырезать руну в ob и положить на дно свет. y — плоскость лица, side: 1 перед (+y), -1 зад."""
        for x1, z1, x2, z2 in RUNES[name]:
            # спереди смотрят навстречу +y, поэтому право зрителя — это -x
            a, b = np.array((-side * x1 * s + x, z1 * s + z)), np.array((-side * x2 * s + x, z2 * s + z))
            d = (b - a) / np.linalg.norm(b - a)
            q = np.array((-d[1], d[0]))
            for half, y0, y1, glow in ((w, -depth, .5, False), (w * .86, -depth - .05, -depth + .06, True)):
                p = [a - d * half - q * half, b + d * half - q * half, b + d * half + q * half, a - d * half + q * half]
                V = [(u[0], y + side * yy, u[1]) for yy in (y0, y1) for u in p]
                F = [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)]
                if glow:  # лицом наружу: изнанка запекается чёрной
                    self.mesh("glow", lin(GLOW), V, F if side > 0 else [f[::-1] for f in F], low=False)
                else:
                    self.carve(ob, V, F)

    def tube(self, kind, col, pts, r, n=12, low=True, twist=0.0, flat=1.0):
        """Палка, кость, верёвка: pts — точки оси, r — радиус или радиусы по точкам."""
        P = np.array(pts, float)
        r = np.broadcast_to(np.asarray(r, float), (len(P),))
        T = np.gradient(P, axis=0) if len(P) > 1 else P
        T /= np.linalg.norm(T, axis=1, keepdims=True)
        ref = np.array((0, 0, 1.0)) if abs(T[0][2]) < .9 else np.array((1.0, 0, 0))
        V, Q, run = [], [], 0
        for i, (p, t) in enumerate(zip(P, T)):
            u = np.cross(ref, t)
            u /= np.linalg.norm(u)
            w = np.cross(t, u)
            ref = np.cross(t, u) if abs(t @ ref) > .95 else ref
            run += np.linalg.norm(P[i] - P[i - 1]) if i else 0
            for k in range(n):
                a = 2 * math.pi * k / n
                rr = r[i] * (1 + twist * math.cos(3 * a + run * 14))
                V.append(p + u * math.cos(a) * rr + w * math.sin(a) * rr * flat)
                Q.append((math.cos(a) * r[i], math.sin(a) * r[i], run))
        F = [(i * n + k, i * n + (k + 1) % n, (i + 1) * n + (k + 1) % n, (i + 1) * n + k) for i in range(len(P) - 1) for k in range(n)]
        F += [tuple(range(n))[::-1], tuple(range((len(P) - 1) * n, len(P) * n))]
        return self.mesh(kind, self.tint(col), V, F, lambda _: Q, low, True)

    def line(self, kind, col, a, b, r, seg=6, wob=0.0, **k):
        a, b = np.array(a, float), np.array(b, float)
        pts = [a + (b - a) * i / seg + (np.array([self.R.uniform(-wob, wob) for _ in range(3)]) if 0 < i < seg else 0) for i in range(seg + 1)]
        r = np.interp(np.linspace(0, 1, seg + 1), np.linspace(0, 1, len(np.atleast_1d(r))), np.atleast_1d(r))
        return self.tube(kind, col, pts, r, **k)

    def lathe(self, kind, col, prof, at=(0, 0, 0), n=48, low=True, wave=0.0):
        V = [(at[0] + r * (1 + wave * math.sin(5 * a + z)) * math.cos(a), at[1] + r * (1 + wave * math.sin(5 * a + z)) * math.sin(a), at[2] + z)
             for r, z in prof for a in np.arange(n) * 2 * math.pi / n]
        F = [(i * n + k, i * n + (k + 1) % n, (i + 1) * n + (k + 1) % n, (i + 1) * n + k) for i in range(len(prof) - 1) for k in range(n)]
        F += [tuple(range(n))[::-1], tuple(range((len(prof) - 1) * n, len(prof) * n))]
        return self.mesh(kind, self.tint(col, .03), V, F, None, low, True)

    def ball(self, kind, col, at, r, n=20, low=True):
        r = (r,) * 3 if isinstance(r, (int, float)) else r
        prof = [(math.sin(math.pi * i / n), -math.cos(math.pi * i / n)) for i in range(n + 1)]
        m = n * 2
        V = [(at[0] + max(q, 1e-3) * r[0] * math.cos(a), at[1] + max(q, 1e-3) * r[1] * math.sin(a), at[2] + z * r[2]) for q, z in prof for a in np.arange(m) * 2 * math.pi / m]
        F = [(i * m + k, i * m + (k + 1) % m, (i + 1) * m + (k + 1) % m, (i + 1) * m + k) for i in range(n) for k in range(m)]
        return self.mesh(kind, self.tint(col), V, F, None, low, True)

    def blades(self, kind, cols, items, seg=3):
        """Соломины и травинки одной сеткой: items — (корень, направление, наружу, длина, ширина, прогиб)."""
        V, F, C = [], [], []
        for p, d, out, L, w, bend in items:
            p, d, out = (np.asarray(q, float) for q in (p, d, out))
            d = d / np.linalg.norm(d)
            side = np.cross(d, out)
            side /= max(np.linalg.norm(side), 1e-6)
            c = np.array(self.tint(self.R.choice(cols), .14))
            i0 = len(V)
            for i in range(seg + 1):
                t = i / seg
                m = p + d * L * t + out * bend * t * t
                ww = w * (1 - .75 * t ** 2) / 2
                # сечение уголком: у каждой соломины светлая и тёмная грань
                V += [m - side * ww, m + out * ww * .7, m + side * ww]
                k = np.array((.80 + .35 * t,) * 3 + (1,))
                C += [np.clip(c * k * .88, 0, 1), np.clip(c * k * 1.1, 0, 1), np.clip(c * k * .88, 0, 1)]
            for i in range(seg):
                a = i0 + i * 3
                F += [(a, a + 1, a + 4, a + 3), (a + 1, a + 2, a + 5, a + 4)]
        if V:
            self.mesh(kind, np.array(C), V, F, None, False, False)

    def sdf(self, kind, build, voxel=.03, low=True, tris=60000):
        """Мягкие формы (кости, похлёбка, языки пламени) из объёмов creep_sculpt. build(m) складывает их в осях игры."""
        from creep_sculpt import Sculpt
        m = Sculpt({"Body": (0, 0, 0)}, -2.2, voxel, tris)
        build(m)
        V, F = m.mesh()
        c = np.stack([p[2] for p in m.prims])[m.dist(V).argmin(1)]
        C = np.c_[c ** 2.2, np.ones(len(V))]
        W = np.stack([V[:, 0], -V[:, 2], V[:, 1]], 1)
        return self.mesh(kind, C, W, F, None, low, True)

    # ------------------------------------------------ запекание

    def bake(self, name, out, tris, size, voxel, cage=.22, floor=-1.0):
        """Лёгкая модель — упрощённая оболочка деталей low; на неё ложатся цвет и рельеф подробной."""
        import fast_simplification, xatlas
        bpy, scene = self.bpy, self.scene
        dg = bpy.context.evaluated_depsgraph_get()
        parts, n = ([], []), 0
        for ob in self.low:
            me = ob.data
            me.calc_loop_triangles()
            v = np.empty(len(me.vertices) * 3)
            me.vertices.foreach_get("co", v)
            f = np.empty(len(me.loop_triangles) * 3, np.int64)
            me.loop_triangles.foreach_get("vertices", f)
            parts[0].append(v.reshape(-1, 3))
            parts[1].append(f.reshape(-1, 3) + n)
            n += len(me.vertices)
        me = bpy.data.meshes.new("shell")
        me.from_pydata(np.concatenate(parts[0]).tolist(), [], np.concatenate(parts[1]).tolist())
        ob = bpy.data.objects.new("shell", me)
        scene.collection.objects.link(ob)
        md = ob.modifiers.new("r", "REMESH")
        md.mode, md.voxel_size = "VOXEL", voxel
        bpy.context.view_layer.update()
        dg = bpy.context.evaluated_depsgraph_get()
        me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
        me.calc_loop_triangles()
        V = np.empty(len(me.vertices) * 3, np.float32)
        me.vertices.foreach_get("co", V)
        F = np.empty(len(me.loop_triangles) * 3, np.int32)
        me.loop_triangles.foreach_get("vertices", F)
        V, F = V.reshape(-1, 3), F.reshape(-1, 3)
        bpy.data.objects.remove(ob)
        # внутренние полости оболочки не видны: оставляем только внешние куски
        from scipy.sparse import coo_matrix
        from scipy.sparse.csgraph import connected_components
        k, lab = connected_components(coo_matrix((np.ones(len(F) * 2), (np.r_[F[:, 0], F[:, 1]], np.r_[F[:, 1], F[:, 2]])), (len(V),) * 2), False)
        vol = np.bincount(lab[F[:, 0]], np.einsum("ij,ij->i", V[F[:, 0]], np.cross(V[F[:, 1]], V[F[:, 2]])), k)
        F = F[(vol > 1e-3)[lab[F[:, 0]]]]
        F = F[(V[F][:, :, 2] > floor).any(1)]
        for agg in (4, 6, 8, 9):
            if len(F) > tris * 1.05:
                V, F = fast_simplification.simplify(V, F, target_count=tris, agg=agg)
        at = xatlas.Atlas()
        at.add_mesh(V, F.astype(np.uint32))
        co, po = xatlas.ChartOptions(), xatlas.PackOptions()
        co.max_cost, co.normal_deviation_weight = 3.0, 1.2
        po.resolution, po.padding, po.bilinear = size, max(2, size // 256), True
        at.generate(chart_options=co, pack_options=po)
        vm, FI, UV = at[0]
        V, F = V[vm], FI.astype(int)
        me = bpy.data.meshes.new(name)
        me.from_pydata(V.tolist(), [], F.tolist())
        me.uv_layers.new(name="UVMap").data.foreach_set("uv", UV[F.ravel()].astype(np.float32).ravel())
        # гладко внутри грани, излом на рёбрах круче 50°
        import bmesh
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
        for e in bm.edges:
            e.smooth = len(e.link_faces) == 2 and e.calc_face_angle(0) < math.radians(50)
        bm.to_mesh(me)
        bm.free()
        me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
        lo = bpy.data.objects.new(name, me)
        scene.collection.objects.link(lo)
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        nt = m.node_tree
        bsdf = nt.nodes["Principled BSDF"]
        bsdf.inputs["Roughness"].default_value = .85
        me.materials.append(m)

        def select(obs, act):
            bpy.ops.object.select_all(action="DESELECT")
            for o in obs:
                o.select_set(True)
            bpy.context.view_layer.objects.active = act
        select(self.high, self.high[0])
        bpy.ops.object.join()
        hi = self.high[0]
        scene.render.engine, scene.cycles.device = "CYCLES", "CPU"
        scene.render.threads_mode, scene.render.threads = "FIXED", int(os.environ.get("BAKE_THREADS", "4"))
        b = scene.render.bake
        b.use_selected_to_active, b.use_clear, b.margin = True, True, 12
        b.cage_extrusion, b.max_ray_distance = cage, cage * 2.6
        tex = {}
        for kind, typ, smp, px in (("color", "EMIT", 5, size), ("normal", "NORMAL", 4, size // 2)):
            im = bpy.data.images.new("%s_%s" % (name, kind), px, px, alpha=False)
            im.colorspace_settings.name = "sRGB" if kind == "color" else "Non-Color"
            t = nt.nodes.new("ShaderNodeTexImage")
            t.image = im
            nt.nodes.active = t
            scene.cycles.samples = smp
            select([hi, lo], lo)
            bpy.ops.object.bake(type=typ)
            im.filepath_raw = os.path.join(out, "%s.png" % kind)
            im.file_format = "PNG"
            im.save()
            tex[kind] = t
        nt.links.new(tex["color"].outputs[0], bsdf.inputs["Base Color"])
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nt.links.new(tex["normal"].outputs[0], nm.inputs["Color"])
        nt.links.new(nm.outputs[0], bsdf.inputs["Normal"])
        bpy.data.objects.remove(hi)
        select([lo], lo)
        # перед в файле смотрит в +Z glTF, как у существ: загрузчик Roblox разворачивает его в -Z
        for back in (False, True):
            lo.rotation_euler = (0, 0, math.pi)
            bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)
            if not back:
                bpy.ops.export_scene.gltf(filepath=os.path.join(out, "model.glb"), use_selection=True)
        a, z = V.min(0), V.max(0)
        # в осях игры: x, вверх, -вперёд
        return {"size": [float(z[0] - a[0]), float(z[2] - a[2]), float(z[1] - a[1])],
                "center": [float(a[0] + z[0]) / 2, float(a[2] + z[2]) / 2, -float(a[1] + z[1]) / 2], "tris": len(F)}

    def shot(self, path, dist, yaw=28, pitch=16, look=2.5, px=700):
        """Снимок лёгкой модели при солнце, каким её увидит игра."""
        from mathutils import Vector
        bpy, scene = self.bpy, self.scene
        w = scene.world = bpy.data.worlds.new("w")
        w.use_nodes = True
        w.node_tree.nodes["Background"].inputs[0].default_value = (.42, .52, .70, 1)
        sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
        sun.data.energy, sun.data.angle, sun.data.color = 3.2, .03, (1, .93, .80)
        sun.rotation_euler = (math.radians(-48), 0, math.radians(35))
        scene.collection.objects.link(sun)
        me = bpy.data.meshes.new("ground")
        me.from_pydata([(-60, -60, 0), (60, -60, 0), (60, 60, 0), (-60, 60, 0)], [], [(0, 1, 2, 3)])
        g = bpy.data.objects.new("ground", me)
        gm = bpy.data.materials.new("g")
        gm.use_nodes = True
        gm.node_tree.nodes["Principled BSDF"].inputs[0].default_value = (.12, .22, .07, 1)
        me.materials.append(gm)
        scene.collection.objects.link(g)
        cam = scene.camera = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
        scene.collection.objects.link(cam)
        a, b = math.radians(yaw), math.radians(pitch)
        eye = Vector((math.sin(a) * math.cos(b) * dist, math.cos(a) * math.cos(b) * dist, look + math.sin(b) * dist))
        cam.location = eye
        cam.rotation_euler = (Vector((0, 0, look)) - eye).to_track_quat("-Z", "Y").to_euler()
        scene.render.resolution_x, scene.render.resolution_y = px, int(px * .85)
        scene.cycles.samples, scene.cycles.use_denoising = 24, False
        scene.view_settings.view_transform = "Standard"
        scene.render.filepath = path
        bpy.ops.render.render(write_still=True)


# ---------------------------------------------------------------- узлы, общие для нескольких предметов

def polar(a, r, z=0.0):
    a = math.radians(a)
    return np.array((math.cos(a) * r, math.sin(a) * r, z))


def hay_cover(m, prof, n, L=(.7, 1.25), wild=.10, w=(.06, .11), centre=(0, 0)):
    """Соломины внахлёст по телу вращения prof [(r, z) сверху вниз]: каждая висит вдоль склона стога."""
    R = m.R
    seg = [(np.array(a), np.array(b)) for a, b in zip(prof, prof[1:])]
    area = [np.linalg.norm(b - a) * (a[0] + b[0]) for a, b in seg]
    it = []
    for _ in range(n):
        a, b = R.choices(seg, area)[0]
        t, ang = R.random(), R.uniform(0, 360)
        r, z = a + (b - a) * t
        d2 = (b - a) / np.linalg.norm(b - a)
        o, side = polar(ang, 1), polar(ang + 90, 1)
        down = o * d2[0] + np.array((0, 0, d2[1]))
        out = o * -d2[1] + np.array((0, 0, d2[0]))
        free = R.random() < wild
        d = down + side * R.gauss(0, .55 if free else .20) + out * (R.uniform(.1, .5) if free else .03)
        p = np.array((centre[0], centre[1], 0)) + o * r + np.array((0, 0, z)) + out * R.uniform(-.03, .13)
        it.append((p, d, out, R.uniform(*L) * (.8 if free else 1), R.uniform(*w), R.uniform(-.08, .10)))
    m.blades("straw", [HAY, HAY, HAY2, HAY2, HAYD], it)


def tuft(m, pts, r, n):
    """Клок сена: торчит из стога и весь укрыт соломинами."""
    pts = np.array(pts)
    m.tube("straw", HAY, pts, r, 8)
    it = []
    for _ in range(n):
        t = m.R.uniform(0, .9) * (len(pts) - 1)
        i = min(int(t), len(pts) - 2)
        d = pts[i + 1] - pts[i]
        d /= np.linalg.norm(d)
        u = np.cross(d, (0, 0, 1.0))
        u /= np.linalg.norm(u)
        a = m.R.uniform(0, 2 * math.pi)
        o = u * math.cos(a) + np.cross(u, d) * math.sin(a)
        q = r[i] + (r[i + 1] - r[i]) * (t - i)
        it.append((pts[i] + (pts[i + 1] - pts[i]) * (t - i) + o * (q + m.R.uniform(-.01, .07)), d - o * .25, o, m.R.uniform(.35, .65), .11, .02))
    m.blades("straw", [HAY, HAY2, HAY2, HAYD], it)


def fork(m, tip, end, flat=(1, 0, 0)):
    """Вилы: tip — острие среднего зуба, end — конец черенка."""
    tip, end = np.array(tip, float), np.array(end, float)
    d = (end - tip) / np.linalg.norm(end - tip)
    side = np.array(flat, float)
    side -= d * (side @ d)
    side /= np.linalg.norm(side)
    out = np.cross(side, d)
    neck = tip + d * 1.45
    m.line("wood", WOOD3, neck + d * .1, end, (.115, .13, .12, .135), 8, .015)
    m.line("metal", IRON, neck - d * .05, neck + d * .75, (.17, .15, .145), 3)
    for q in (.2, .62):
        m.line("metal", IRON, neck + d * q, neck + d * (q + .1), .185, 1)
    for k in (-1, 0, 1):
        a = neck + side * .46 * k
        pts = [neck, neck + side * .30 * k - d * .02, a - d * .22, a - d * .8 + out * .05, a - d * 1.45] if k else [neck, neck - d * .5, neck - d * 1.0, neck - d * 1.5]
        m.tube("metal", IRON, pts, np.linspace(.105, .045, len(pts)), 10)


def apple(m, at, r, col=APPLE):
    prof = [(.05, -.80), (.45, -.88), (.86, -.45), (1, .1), (.84, .62), (.45, .86), (.10, .66)]
    m.lathe("fruit", col, [(a * r, b * r) for a, b in prof], at, 24)
    x, y, z = at
    m.line("wood", WOOD2, (x, y, z + r * .6), (x + r * .15, y, z + r * 1.35), r * .08, 2, low=False)
    m.blades("leaf", [LEAF], [((x, y, z + r * .95), (1, .4, .35), (0, 0, 1), r * .9, r * .5, -.05)])


def bone(m, a, b, r, low=True):
    a, b = np.array(a, float), np.array(b, float)
    d = (b - a) / np.linalg.norm(b - a)
    side = np.cross(d, (0, 0, 1.0))
    side = side / np.linalg.norm(side) * r * .8 if np.linalg.norm(side) > .2 else np.array((r * .8, 0, 0))
    m.line("bone", BONE, a, b, (r * 1.15, r * .8, r * .72, r * .8, r * 1.15), 8, low=low)
    for p in (a, b):
        for s in (-1, 1):
            m.ball("bone", BONE, p + side * s, r * 1.35, 10, low)


def skull(m, at, s, yaw=0.0):
    """Череп смотрит в +y (для игры -Z), yaw поворачивает его вокруг вертикали."""
    from bones_sculpt import skull as sk
    from creep_sculpt import rot
    m.sdf("bone", lambda k: sk(k, (at[0], at[2], -at[1]), s, rot(0, yaw, 0)), .017 * s / .6, tris=12000)


def rocks(m, spots, chips=9):
    """Камни у подножия: (x, y, размер)."""
    for x, y, r in spots:
        m.block("stone", m.R.choice((STONE, STONE2, STONE3)), (x, y, r * .25), (r, r * m.R.uniform(.75, 1), r * .75),
                [m.R.uniform(-12, 12), m.R.uniform(-12, 12), m.R.uniform(0, 90)], .05, chips, chip=.7)


def frame(ob, m, x, z, hx, hz, y, side=1, w=.045):
    """Вырезанная рамка вокруг рун."""
    for a, b, c, d in ((x - hx, z - hz, x + hx, z - hz + 2 * w), (x - hx, z + hz - 2 * w, x + hx, z + hz),
                       (x - hx, z - hz, x - hx + 2 * w, z + hz), (x + hx - 2 * w, z - hz, x + hx, z + hz)):
        V = [(u, y + side * yy, v) for yy in (-.07, .5) for u, v in ((a, b), (c, b), (c, d), (a, d))]
        F = [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)]
        m.carve(ob, V, F if side < 0 else [f[::-1] for f in F])


# ---------------------------------------------------------------- предметы: (функция, треугольников, шаг оболочки, снимок)

def haystack(m):
    prof = [(.30, 5.15), (.62, 4.75), (1.15, 4.1), (1.80, 3.35), (2.38, 2.4), (2.72, 1.4), (2.85, .55), (2.75, -.9)]
    m.lathe("straw", HAYD, [(r + .02, z) for r, z in prof[::-1]], wave=.012)
    for i in range(13):  # крупные клочья: ими стог ломает ровный силуэт
        a, k = i * 137.5, i % 4
        r0, z0, r1, z1 = ((2.2, 1.9, 3.15, .85), (2.6, .9, 3.35, -.1), (1.45, 3.4, 2.35, 2.45), (2.6, .8, 3.25, -.1))[k]
        pts = [polar(a, r0, z0), polar(a + 3, (r0 + r1) / 2 + .12, (z0 + z1) / 2 + .1), polar(a + 6, r1, z1)]
        tuft(m, pts, (.40, .32, .06), 420)
    hay_cover(m, prof, 9000, w=(.09, .15))
    # верёвки с узлами, жердь с обвязкой, вилы
    for z, r in ((2.95, 2.16),):
        m.tube("rope", ROPE, [polar(a, r, z + .10 * math.sin(math.radians(a * 2))) for a in range(0, 361, 8)], .085, 10, twist=.22)
        k = polar(68, r + .05, z)
        m.ball("rope", ROPE, k, .19, 10)
        for s in (-1, 1):
            m.tube("rope", ROPE, [k, k + polar(68, .16, -.25) + polar(158, .10 * s), k + polar(68, .16, -.75) + polar(158, .17 * s)], .07, 8, twist=.2)
    m.line("wood", WOOD2, (0, 0, 4.4), (.12, .05, 6.35), (.17, .15, .13), 6, .02)
    m.tube("rope", ROPE, [polar(a, .20 + .02 * math.sin(a), 5.05 + a / 360 * .11) for a in range(0, 1441, 24)], .06, 8, twist=.2)
    fork(m, (-.95, 2.15, 1.65), (-2.5, 4.3, 4.9), (1, -.3, 0))
    fork(m, (1.55, .9, 2.75), (4.0, 1.7, 5.6), (0, -1, .3))


def haypile(m):
    prof = [(.05, 1.18), (.6, 1.08), (1.2, .74), (1.75, .28), (2.05, -.4)]
    m.lathe("straw", HAYD, prof[::-1], wave=.05)
    hay_cover(m, prof, 3600, (.6, 1.1), .16, (.08, .13))
    for i in range(8):
        a = i * 45 + m.R.uniform(-10, 10)
        tuft(m, [polar(a, 1.4, .42), polar(a + 4, 2.0, .16), polar(a + 9, 2.45, -.06)], (.30, .24, .05), 220)
    fork(m, (.25, .15, -.05), (.75, -.35, 5.2), (1, -.2, 0))
    for x, y, r in ((-1.7, 1.35, .42), (-1.05, 1.95, .36), (1.85, 1.15, .40), (.6, 1.95, .34)):
        apple(m, (x, y, r * .8), r)


def trough(m):
    for s in (-1, 1):
        for i in range(3):  # борт из трёх досок с щелями
            m.block("wood", (WOOD, WOOD3, WOOD2)[(i + (s > 0)) % 3], (m.R.uniform(-.04, .04), s * (.60 + i * .105), .62 + i * .37), (2.36, .075, .172), (s * -16, 0, m.R.uniform(-.6, .6)), .035)
        for i in range(3):  # торец
            m.block("wood", (WOOD2, WOOD, WOOD3)[i], (s * 2.18, 0, .62 + i * .35), (.08, .60 + i * .10, .165), (0, 0, 0), .035)
        for q in (-1, 1):  # ножки накрест
            m.block("wood", WOOD2, (s * 1.62, q * .62, .30), (.13, .12, .95), (q * 17, 0, 0), .04)
        m.block("wood", WOOD, (s * 1.62, 0, .22), (.10, .60, .10), (0, 0, 0), .035)
        for x in (-1.15, 1.15):  # железные полосы с гвоздями
            m.block("metal", IRON, (x, s * .82, 1.0), (.13, .035, .58), (s * -16, 0, 0), .02)
            for z in (.66, 1.02, 1.38):
                m.ball("metal", IRON, (x, s * (.80 + (z - 1.0) * .29 + .055), z), .055, 8, False)
        m.block("wood", WOOD3, (0, s * .95, 1.52), (2.44, .11, .06), (0, 0, 0), .03)
        m.block("wood", WOOD3, (s * 2.22, 0, 1.52), (.11, .86, .055), (0, 0, 0), .03)
    m.block("wood", WOOD2, (0, 0, .45), (2.2, .60, .07), (0, 0, 0), .03)
    m.block("straw", HAYD, (0, 0, .95), (2.08, .66, .33), (0, 0, 0), 0)
    it = [((m.R.uniform(-1.9, 1.9), m.R.uniform(-.5, .5), 1.30), (m.R.uniform(-1, 1), m.R.uniform(-.25, .25), .10), (0, 0, 1), m.R.uniform(.4, .9), .08, -.12) for _ in range(900)]
    m.blades("straw", [HAY, HAY2, HAYD], it)
    for i, (x, y) in enumerate(((-1.5, .15), (-.95, -.25), (-.35, .2), (.35, -.15), (.95, .25), (1.55, -.1))):
        apple(m, (x, y, 1.48), .35, (APPLE, (206, 84, 40), (142, 168, 60))[i % 3])


def den(m):
    B = lambda c, at, h, r, n=12: m.block("stone", c, at, h, r, .10, n, chip=.55)
    for s in (-1, 1):
        B(STONE2 if s > 0 else STONE, (s * 3.0, .9, 1.4), (1.1, 1.2, 1.95), (-4, s * 9, s * -18))
        B(STONE, (s * 3.25, -1.3, 1.3), (1.35, 1.4, 1.95), (5, s * 6, s * 14))
        B(STONE3, (s * 4.35, 1.4, .42), (.72, .75, .78), (-10, s * 14, s * -30))
        B(STONE2, (s * 3.9, 2.35, .2), (.45, .5, .45), (8, 4, s * 40))
        # столбы у входа, обвязанные верёвкой
        m.line("wood", WOOD2, (s * 1.95, 1.75, -.4), (s * 1.72, 1.55, 3.35), (.29, .25, .23), 8, .035)
        m.tube("rope", ROPE, [np.array((s * 1.74, 1.57, 3.0)) + polar(a, .28, a / 360 * .12) for a in range(0, 1081, 24)], .06, 8, twist=.2)
    m.line("wood", WOOD, (-2.75, 1.6, 3.3), (2.7, 1.68, 3.42), (.24, .28, .25), 10, .03)
    B(STONE2, (.2, .35, 4.0), (3.65, 1.75, .62), (6, 3, -4), 16)
    B(STONE, (-.3, -.7, 4.75), (2.3, 1.5, .70), (-8, -4, 10), 14)
    B(STONE3, (1.5, -.4, 5.3), (.9, .8, .42), (4, 8, 30))
    B(STONE3, (0, -2.3, 1.6), (2.8, .8, 2.2), (8, 0, 0))
    m.ball("dark", DARK, (0, -1.0, 1.3), (2.3, 1.5, 2.3), 16)
    for i in range(5):  # когти на перекладине и подвески из костей
        x = -1.1 + i * .55
        L = .55 + .2 * (i % 2)
        m.line("rope", ROPE, (x, 1.88, 3.32), (x, 1.92, 3.32 - L), .035, 3, n=6, low=False)
        m.line("bone", BONE, (x, 1.92, 3.36 - L), (x + .05, 2.02, 2.85 - L), (.10, .075, .015), 5, n=8)
    skull(m, (0, 1.95, 3.72), .62)
    # подстилка и кости у входа
    m.lathe("straw", HAY, [(2.1, -.3), (1.9, .08), (.9, .26), (.02, .3)], (0, 1.6, 0), 32)
    it = [(polar(m.R.uniform(0, 360), m.R.uniform(0, 1.9), .30) + (0, 1.6, 0), polar(m.R.uniform(0, 360), 1, .1), (0, 0, 1), m.R.uniform(.5, 1), .085, -.1) for _ in range(3500)]
    m.blades("straw", [HAY, HAYD, HAYD, HAY2], it)
    bone(m, (-1.5, 2.7, .42), (.1, 3.1, .38), .13)
    bone(m, (.9, 2.9, .42), (2.1, 3.1, .34), .12)
    skull(m, (1.25, 2.3, .74), .55, -20)


def bones(m):
    # грудная клетка, наполовину в земле
    pts = np.array([(-2.3, -.3, .72), (-1.2, -.15, 1.12), (0, 0, 1.30), (1.2, -.1, 1.1), (2.2, -.25, .68)])
    x = np.linspace(-2.3, 2.2, 13)
    sp = np.stack([x, np.interp(x, pts[:, 0], pts[:, 1]), .72 + .58 * (1 - (x / 2.3) ** 2)], 1)
    m.tube("bone", DBONE, sp, .13, 10)
    for i, p in enumerate(sp):  # позвонки с отростками
        m.block("bone", BONE, p, (.145, .20, .20), (0, 8 * p[0], 0), .06, 2)
        m.line("bone", BONE, p, p + (.06, 0, .42), (.10, .08, .04), 3, n=8)
    for i, q in enumerate((-1.75, -1.1, -.45, .2, .85, 1.5)):
        z, L = .72 + .55 * (1 - (q / 2.3) ** 2), 1.42 - .13 * q * q
        for s in (-1, 1):
            c = [(q + .10 * t, s * L * math.sin(t * math.pi * .72), z + .22 * math.sin(t * math.pi) - t ** 2 * (z + .30)) for t in np.linspace(0, .58 if (i, s) in ((1, 1), (4, -1)) else 1, 10)]
            m.tube("bone", BONE, c, np.linspace(.135, .085, 10), 10, flat=.75)
    skull(m, (-3.05, .45, .66), .82, 25)
    bone(m, (1.6, 2.0, .18), (3.0, 1.5, .2), .15)
    bone(m, (-.9, 2.2, .18), (.4, 1.9, .2), .13)


def crystal(m, a, b, r, k=0.0):
    """Шестигранный кристалл: у основания тёмный, к вершине светлый, каждая грань своей светлоты."""
    a, b = np.array(a, float), np.array(b, float)
    L = np.linalg.norm(b - a)
    d = (b - a) / L
    u = np.cross(d, (.3, 1.0, .1))
    u /= np.linalg.norm(u)
    w = np.cross(d, u)
    V, F, C = [], [], []
    top = b + (u * m.R.uniform(-.25, .25) + w * m.R.uniform(-.25, .25)) * r
    rr = [m.R.uniform(.82, 1.12) * r for _ in range(6)]
    cut = [m.R.uniform(.62, .80) for _ in range(6)]
    ring = lambda i, t, q: a + d * L * t + (u * math.cos(i * math.pi / 3) + w * math.sin(i * math.pi / 3)) * rr[i % 6] * q
    base, tip = np.array(lin(CRYS)), np.array(lin(CRYS2))

    def face(P, T, g):
        i = len(V)
        V.extend(P)
        F.append(tuple(range(i, i + len(P))))
        for t in T:
            c = base * (.45 + .5 * t) + (tip - base) * max(0, t + k - .25) ** 1.4 * .75
            C.append(np.clip(np.r_[c[:3] * g, 1], 0, 1))
    n = 6
    for i in range(6):
        g = (1.22, .82, 1.04, .74, 1.12, .90)[i] * m.R.uniform(.94, 1.06)
        for j in range(n):
            t0, t1 = j / n, (j + 1) / n
            face([ring(i, cut[i] * t0, .82 + .18 * t0), ring(i + 1, cut[(i + 1) % 6] * t0, .82 + .18 * t0),
                  ring(i + 1, cut[(i + 1) % 6] * t1, .82 + .18 * t1), ring(i, cut[i] * t1, .82 + .18 * t1)],
                 (cut[i] * t0, cut[(i + 1) % 6] * t0, cut[(i + 1) % 6] * t1, cut[i] * t1), g)
        face([ring(i, cut[i], 1), ring(i + 1, cut[(i + 1) % 6], 1), top], (cut[i], cut[(i + 1) % 6], 1.1), g * 1.15)
    face([ring(i, 0, .82) for i in range(5, -1, -1)], (0,) * 6, .6)
    return m.mesh("crystal", np.array(C), V, F)


def crystals(m):
    m.block("stone", STONE3, (0, 0, .15), (1.75, 1.45, .62), (-4, -5, -15), .08, 14, chip=.6)
    rocks(m, ((-1.5, .8, .8), (1.6, -.6, .78), (.9, 1.35, .5), (-.8, -1.35, .55), (2.05, .7, .35)), 10)
    for a, b, r, k in (((0, 0, .3), (.25, -.2, 4.7), .58, 0), ((-.6, .2, .3), (-1.65, .75, 3.3), .42, .1), ((.7, .2, .3), (1.9, .6, 2.9), .40, .05),
                       ((.3, -.7, .3), (.9, -1.7, 2.5), .34, .1), ((-.5, -.7, .3), (-1.2, -1.6, 2.0), .30, 0), ((.1, .8, .3), (.2, 1.75, 1.9), .30, .15),
                       ((-1.5, .9, .3), (-2.4, 1.5, 1.4), .22, .1), ((.75, .9, .3), (1.25, 1.55, 1.25), .17, .2), ((-.55, 1.0, .3), (-.85, 1.7, 1.2), .16, .2),
                       ((1.5, -.6, .4), (2.2, -1.1, 1.35), .18, .15), ((-.35, .35, .5), (-.55, .75, 2.6), .22, .2), ((.45, .3, .5), (.75, .7, 2.3), .20, .2)):
        crystal(m, a, b, r, k)


def stonehand(m):
    B = lambda c, at, h, r, n=10: m.block("stone", c, at, h, r, .09, n, chip=.42)
    B(STONE3, (0, -.1, .4), (1.12, .92, 1.3), (0, 0, -6))
    # каменный браслет с золотой полосой
    m.block("stone", STONE2, (0, -.05, 1.35), (1.42, 1.08, .26), (0, 0, -3), .07, 6, chip=.3)
    m.block("gold", GOLD, (0, -.05, 1.35), (1.47, 1.13, .09), (0, 0, -3), .03)
    palm = m.block("stone", STONE2, (0, 0, 2.95), (1.72, .88, 1.32), (3, 2, 0), .12, 12, chip=.30)
    m.rune(palm, "eye", 0, 2.9, .78, .86, 1, .10, .16)
    for x, L, t in ((-1.32, 1.45, 9), (-.44, 1.85, 3), (.44, 1.75, -3), (1.32, 1.25, -9)):
        a = math.radians(t)
        B(STONE, (x - math.sin(a) * .5, .1, 4.72), (.39, .47, .55), (6, -t, 0), 7)
        B(STONE2, (x - math.sin(a) * 1.05, .28, 5.22 + L * .22), (.37, .43, L * .24), (18, -t, 0), 7)
        B(STONE, (x - math.sin(a) * 1.55, .62, 5.25 + L * .66), (.33, .38, L * .20), (34, -t, 0), 7)
    m.block("gold", GOLD, (.44 + .03, .12, 4.78), (.44, .52, .11), (6, 3, 0), .03)  # перстень
    B(STONE, (2.05, .25, 2.55), (.45, .5, .80), (8, 38, 0), 8)
    B(STONE2, (2.70, .5, 3.45), (.38, .42, .58), (20, 12, 0), 8)
    rocks(m, ((-1.7, .7, .62), (1.5, 1.0, .5), (1.4, -1.0, .7), (-1.2, -1.1, .55), (-.4, 1.35, .32), (2.1, .2, .35)))


def menhir(kind):
    def f(m):
        a = kind == 1
        ob = m.block("stone", STONE, (0, 0, 2.7), (1.48, 1.02, 3.75), (0, 0, 0), .11, 9, .88, chip=.42)
        for side in (1, -1):
            y = .955
            frame(ob, m, 0, 3.65, 1.0, 2.35, side * y, side)
            m.rune(ob, ("peak" if a else "bolt") if side > 0 else ("hand" if a else "eye"), 0, 4.65, .82, side * y, side)
            m.rune(ob, "eye" if side > 0 else "peak", 0, 2.55, .52, side * y, side, .075)
        if a:
            m.block("stone", STONE2, (0, 0, 6.72), (1.42, 1.08, .26), (0, 0, 1), .08, 6, chip=.4)
            m.block("stone", STONE2, (-.08, 0, 7.18), (1.02, .80, .30), (0, -3, -3), .08, 8, chip=.5)
        else:  # верх отколот наискось
            m.block("stone", STONE3, (-.42, 0, 6.6), (.80, .80, .72), (4, -28, 6), .07, 10, chip=.6)
            m.block("stone", STONE, (.75, .1, 6.45), (.42, .55, .28), (0, 16, -12), .06, 7, chip=.6)
        for x, y, h in ((-1.55, .35, .42), (1.55, -.2, .50), (0, 1.12, .30), (0, -1.12, .34)):  # обкладка у подножия
            m.block("stone", STONE3, (x, y, .05), (.42 if x else 1.1, .85 if x else .36, h), (0, 0, m.R.uniform(-8, 8)), .06, 8, chip=.6)
        rocks(m, ((-1.75, 1.0, .36), (1.65, 1.05, .42), (1.7, -1.1, .30)))
    return f


def lintel(m):
    ob = m.block("stone", STONE2, (0, 0, .8), (3.8, 1.02, .78), (0, 1.0, 0), .10, 12, chip=.55)
    for side in (1, -1):
        frame(ob, m, 0, .8, 3.15, .60, side * 1.0, side)
        for n, x in (("bolt", -2.2), ("eye", 0), ("peak", 2.2)):
            m.rune(ob, n, x, .8, .38, side * 1.0, side, .065)
    for x in (-3.35, 3.35):
        m.block("gold", GOLD, (x, 0, .8), (.16, 1.08, .84), (0, 1, 0), .04)


def altar(m):
    # две ступени из отдельных камней
    for z, hx, hy, n in ((-.1, 2.95, 2.05, 5), (.42, 2.65, 1.78, 4)):
        for y in (-1, 1):
            for i in range(n):
                w = hx / n
                m.block("stone", (STONE3, STONE, STONE2)[(i + (y > 0)) % 3], (-hx + w * (2 * i + 1), y * hy / 2, z), (w - .025, hy / 2 - .02, .33 if z > 0 else .5), (0, 0, m.R.uniform(-1, 1)), .06, 5, chip=.22)
    ob = m.block("stone", STONE, (0, 0, 1.5), (2.2, 1.35, .92), (0, 0, 0), .06, 4, chip=.2)
    for n, x, s in (("bolt", -1.32, .40), ("eye", 0, .52), ("peak", 1.32, .40)):
        m.rune(ob, n, x, 1.52, s, 1.35, 1, .075)
        m.rune(ob, n, x, 1.52, s, -1.35, -1, .075)
    for x in (-2.12, -.68, .68, 2.12):  # пилястры
        for y in (-1, 1):
            m.block("stone", STONE2, (x, y * 1.38, 1.5), (.17, .15, .86), (0, 0, 0), .04, 3, chip=.3)
    m.block("stone", STONE2, (0, 0, 2.38), (2.95, 1.95, .24), (0, 0, 0), .08, 9, chip=.6)
    m.block("gold", GOLD, (0, 0, 2.38), (2.90, 1.90, .06), (0, 0, 0), .02, low=False)
    m.block("stone", STONE, (0, 0, 2.17), (2.55, 1.62, .10), (0, 0, 0), .04)
    # чаша с золотым ободом: над ней парит шар
    m.lathe("stone2", STONE3, [(.02, 2.55), (.62, 2.58), (.95, 2.72), (1.12, 2.98), (.96, 3.0), (.80, 2.84), (.02, 2.76)])
    m.tube("gold", GOLD, [polar(a, 1.04, 2.98) for a in range(0, 361, 10)], .075, 8)
    m.lathe("glow", GLOW, [(.90, 2.86), (.45, 2.90), (.02, 2.92)], n=32)
    for x, y, h, r in ((-2.35, 1.2, .75, .20), (-1.9, 1.35, .45, .16), (2.35, 1.15, .62, .19), (2.05, -1.2, .8, .2), (-2.3, -1.15, .5, .18)):
        m.lathe("wax", (240, 224, 190), [(r * 1.5, 2.58), (r * 1.25, 2.66), (r, 2.72), (r * .96, 2.6 + h), (r * .6, 2.57 + h), (.02, 2.56 + h)], (x, y, 0), 20)
        m.lathe("glow", (255, 206, 96), [(.03, 0), (.085, .10), (.05, .24), (.01, .38)], (x, y, 2.6 + h), 12)


def cauldron(m):
    m.lathe("metal", IRON, [(.02, .62), (.7, .68), (1.18, .98), (1.50, 1.5), (1.58, 2.0), (1.45, 2.5), (1.28, 2.75), (1.32, 2.86), (1.55, 2.95), (1.58, 3.10), (1.36, 3.14), (1.25, 2.95), (1.22, 2.85), (.02, 2.85)])
    for z, r in ((1.52, 1.53), (2.42, 1.50)):  # обручи с заклёпками
        m.lathe("metal", (104, 100, 110), [(r - .05, z - .13), (r + .045, z - .12), (r + .045, z + .12), (r - .05, z + .13)])
        for a in range(0, 360, 24):
            m.ball("metal", (128, 122, 128), polar(a, r + .05, z), .055, 6, False)
    for s in (-1, 1):  # кольца-ручки
        m.ball("metal", IRON, (s * 1.55, 0, 2.62), .17, 10)
        m.tube("metal", IRON, [(s * 1.72, math.sin(q) * .36, 2.32 + math.cos(q) * .36) for q in np.linspace(0, 2 * math.pi, 25)], .07, 8)
    m.lathe("stew", (120, 176, 52), [(1.27, 2.84), (1.2, 2.93), (.6, 2.97), (.02, 2.98)], wave=.01)
    for x, y, r in ((-.45, .3, .30), (.5, -.2, .24), (.05, .7, .19), (-.75, -.3, .15), (.3, .25, .13), (.8, .35, .16)):
        m.ball("stew", (168, 214, 84), (x, y, 2.98), (r, r, r * .85), 12)
    for s in (0, 1, 2):  # подтёки
        a = 40 + s * 115
        m.tube("stew", (120, 176, 52), [polar(a, 1.40, 3.12), polar(a, 1.62, 3.02), polar(a, 1.60, 2.8), polar(a, 1.53, 2.45 - .15 * s)], (.13, .13, .09, .12), 8)
    m.line("wood", WOOD, (.2, -.4, 2.8), (1.5, -1.3, 5.0), (.12, .13, .17), 6, .01)
    m.ball("wood", WOOD, (1.52, -1.31, 5.02), .19, 10)
    bone(m, (-.7, -.4, 2.8), (-1.35, -.7, 4.0), .13)
    for i in range(3):
        a = 30 + 120 * i
        m.tube("metal", IRON, [polar(a, 1.0, 1.15), polar(a, 1.38, .6), polar(a, 1.50, -.15)], (.20, .15, .19), 10)
    for i in range(5):
        a = 72 * i + 8
        m.line("wood", WOOD2, polar(a, .25, .50), polar(a, 2.05, .10), (.21, .25, .24), 6, .02)
        m.ball("wood", WOOD3, polar(a, 2.06, .10), (.20, .20, .20), 8)
        # пламя: оранжевый язык и жёлтая сердцевина перед ним
        q = a + 36
        for r, h, w, c in ((.95, 1.35, .36, (255, 122, 34)), (1.12, .95, .22, (255, 206, 84)), (1.25, .7, .15, (255, 140, 40))):
            m.tube("glow", c, [polar(q, r, .1), polar(q + 5, r + .02, .1 + h * .35), polar(q - 3, r - .06, .1 + h * .72), polar(q + 6, r - .12, .1 + h)], (w * .8, w, w * .5, .02), 10)
    for i in range(10):
        q = polar(36 * i + 9, 2.42)
        r = m.R.uniform(.34, .44)
        m.block("stone", (STONE, STONE2, STONE3)[i % 3], (q[0], q[1], .10), (r, r * .85, .34), (m.R.uniform(-8, 8), 8, 36 * i), .06, 9, chip=.6)
    m.lathe("dark", (52, 44, 44), [(2.3, -.2), (2.2, .04), (.02, .08)])


# имя: (функция, треугольников, шаг оболочки, отступ луча, размер текстуры к общему, расстояние снимка)
ITEMS = {
    "Camp_Haystack": (haystack, 3000, .07, .26, 1, 15), "Camp_HayPile": (haypile, 1800, .055, .24, 1, 10.5), "Camp_Trough": (trough, 1900, .045, .14, 1, 7.5),
    "Camp_Den": (den, 4200, .075, .20, 1, 17), "Camp_Bones": (bones, 2600, .045, .12, .5, 9.5), "Camp_Crystals": (crystals, 2200, .05, .20, 1, 11),
    "Camp_StoneHand": (stonehand, 2600, .065, .18, 1, 14), "Camp_Menhir": (menhir(1), 1500, .06, .20, 1, 15), "Camp_Menhir_2": (menhir(2), 1500, .06, .20, 1, 15),
    "Camp_Lintel": (lintel, 700, .06, .20, 1, 11), "Camp_Altar": (altar, 2800, .05, .18, 1, 11), "Camp_Cauldron": (cauldron, 3000, .05, .18, 1, 11),
}


def write_shapes(shapes):
    path = os.path.join(ROOT, "src", "shared", "CampShapes.lua")
    with open(path, "w", encoding="utf8") as f:
        f.write('-- ModuleScript "CampShapes" -> ReplicatedStorage.Shared\n'
                "-- Габариты предметов лесных лагерей и их центры относительно точки на земле, в стадах. Пишет tools/hdcloud/camp_blender.py,\n"
                "-- по ним Visuals/Camps.lua ставит модели в точный размер.\nreturn {\n")
        for n in sorted(shapes):
            s = shapes[n]
            f.write('\t["%s"] = { size = { %.3f, %.3f, %.3f }, center = { %.3f, %.3f, %.3f } },\n' % (n, *s["size"], *s["center"]))
        f.write("}\n")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True)
    ap.add_argument("--only", default="")
    ap.add_argument("--size", type=int, default=1024)
    ap.add_argument("--shot", default="")
    ap.add_argument("--one", default="")
    a = ap.parse_args()
    if a.one:
        f, tris, voxel, cage, k, dist = ITEMS[a.one]
        d = os.path.join(a.out, a.one)
        os.makedirs(d, exist_ok=True)
        p = Prop(len(a.one))
        f(p)
        s = p.bake(a.one, d, tris, int(a.size * k), voxel, cage)
        json.dump(s, open(os.path.join(d, "shape.json"), "w"))
        print("%-16s %5d треуг., %.2f × %.2f × %.2f" % (a.one, s["tris"], *s["size"]), flush=True)
        if a.shot:
            os.makedirs(a.shot, exist_ok=True)
            p.shot(os.path.join(a.shot, a.one + ".png"), dist, look=min(3.4, (s["center"][1] + s["size"][1] / 2) * .45))
        return
    from concurrent.futures import ThreadPoolExecutor
    names = [n for n in ITEMS if not a.only or n in a.only.split(",")]
    env = dict(os.environ, BAKE_THREADS="1", OMP_NUM_THREADS="1")

    def run(n):
        r = subprocess.run([sys.executable, os.path.abspath(__file__), "--out", a.out, "--size", str(a.size), "--one", n] + (["--shot", a.shot] if a.shot else []),
                           env=env, capture_output=True, text=True)
        out = [s for s in r.stdout.splitlines() if s.startswith("Camp_")]
        print("\n".join(out) if r.returncode == 0 and out else "%s: ОШИБКА\n%s" % (n, (r.stdout + r.stderr)[-1500:]), flush=True)
        return r.returncode
    with ThreadPoolExecutor(os.cpu_count()) as ex:
        codes = list(ex.map(run, names))
    have = {n: os.path.join(a.out, n, "shape.json") for n in ITEMS}
    write_shapes({n: json.load(open(p)) for n, p in have.items() if os.path.exists(p)})
    sys.exit(max(codes))


if __name__ == "__main__":
    main()
