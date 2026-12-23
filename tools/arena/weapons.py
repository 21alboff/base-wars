"""Десять оружий арены: подробная модель запекается в лёгкую, у всех одна общая картинка.

    python3 weapons.py ПАПКА [размер картинки=2048]     # Arena_Arms_1..10/model.glb, ArenaArms_{color,normal,metal,rough,glow}.png
    python3 weapons.py ПАПКА icons значки.png           # значки оружейной: 5 × 2 клетки по 204 точки, номер в ArenaWeapons.ICONS
    python3 weapons.py ПАПКА shot лист.jpg              # лист со всеми моделями, каким их увидит игра

Нужны bpy, numpy, xatlas, pillow. Оси: z вверх вдоль оружия, x — ширина клинка, y — толщина. Низ рукояти в нуле, кулак на
высоте GRIP, длина около 5 стадов. Габариты пишутся в src/shared/ArenaArmsShapes.lua, список для загрузки — в
tools/hdcloud/arms.json. Ставит оружие src/shared/ArenaWeapons.lua.
"""
import json, math, os, random, sys

import bpy  # раньше bmesh: он появляется вместе с bpy
import bmesh
import numpy as np
from mathutils import Euler, Matrix, Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
GRIP = .8  # середина хвата
pi = math.pi
S = lambda a: math.sin(a)
C = lambda a: math.cos(a)

# вид поверхности: (металл, шероховатость, сила рельефа, потёртость кромок)
KIND = {
    "steel": (1, .30, .25, .9), "iron": (1, .56, .9, .8), "bronze": (1, .40, .45, .9), "gold": (1, .26, .3, .7),
    "wood": (0, .66, 1.0, .5), "leather": (0, .72, .7, .55), "stone": (0, .88, 1.0, .5), "bone": (0, .45, .45, .35),
    "gem": (0, .12, 0, .5), "glow": (0, .4, 0, 0),
}
STEEL, BLUE, IRON, DARK = (168, 170, 176), (146, 162, 186), (92, 87, 85), (56, 54, 60)
BRONZE, GOLD = (150, 108, 62), (222, 170, 76)
OAK, OAK2, WALNUT = (112, 84, 58), (88, 62, 42), (68, 45, 32)
LEATH, LEATH2, NAVY, WINE = (80, 52, 36), (54, 38, 31), (42, 47, 66), (84, 26, 30)
STONE, BASALT, BONE = (122, 116, 106), (62, 64, 72), (208, 188, 150)
CYAN, RED, EMBER = (70, 214, 255), (214, 34, 40), (255, 96, 40)


def lin(c):
    return tuple((min(255, max(0, x)) / 255) ** 2.2 for x in c) + (1.0,)


HI, LO, R = [], [], random.Random(3)
MATS, SWITCH = {}, []
scene = None


# ---------------------------------------------------------------- материалы

def mat(kind):
    if kind in MATS:
        return MATS[kind]
    metal, rough, bump, wear = KIND[kind]
    m = MATS[kind] = bpy.data.materials.new(kind)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    N, L = nt.nodes.new, nt.links.new

    def put(s, v):
        if isinstance(v, (int, float, tuple)):
            s.default_value = v
        else:
            L(v, s)

    def op(o, a, b):
        n = N("ShaderNodeMath")
        n.operation, n.use_clamp = o, True
        put(n.inputs[0], a)
        put(n.inputs[1], b)
        return n.outputs[0]

    def ramp(v, a, b, lo=0.0, hi=1.0):
        n = N("ShaderNodeMapRange")
        L(v, n.inputs[0])
        for i, x in enumerate((a, b, lo, hi)):
            n.inputs[i + 1].default_value = x
        return n.outputs[0]

    def mix(f, a, b, mode="MIX"):
        n = N("ShaderNodeMix")
        n.data_type, n.blend_type = "RGBA", mode
        put(n.inputs[0], f)
        put(n.inputs[6], a)
        put(n.inputs[7], b)
        return n.outputs[2]
    mul = lambda c, k: mix(1.0, c, tuple(k) + (1,), "MULTIPLY")
    at, ca, geo = N("ShaderNodeAttribute"), N("ShaderNodeAttribute"), N("ShaderNodeNewGeometry")
    at.attribute_name, ca.attribute_name = "np", "Col"

    def nz(scale, stretch=(1, 1, 1), detail=4):
        mp, n = N("ShaderNodeMapping"), N("ShaderNodeTexNoise")
        mp.inputs["Scale"].default_value = stretch
        L(at.outputs["Vector"], mp.inputs[0])
        n.inputs["Scale"].default_value, n.inputs["Detail"].default_value = scale, detail
        L(mp.outputs[0], n.inputs["Vector"])
        return n.outputs[0]
    # кромка: где скруглённая нормаль расходится с настоящей
    bv, dot = N("ShaderNodeBevel"), N("ShaderNodeVectorMath")
    bv.samples = 8
    bv.inputs["Radius"].default_value = .035
    dot.operation = "DOT_PRODUCT"
    L(bv.outputs[0], dot.inputs[0])
    L(geo.outputs["True Normal"], dot.inputs[1])
    edge = op("MULTIPLY", ramp(dot.outputs["Value"], .985, .84), ramp(nz(5), .35, .6))
    ao = N("ShaderNodeAmbientOcclusion")
    ao.samples = 16
    ao.inputs["Distance"].default_value = .28
    dirt = ramp(ao.outputs["AO"], .92, .30)
    col, ro, me = ca.outputs["Color"], rough, float(metal)
    height = None
    if metal:
        grain = nz(7 if kind == "iron" else 2.2)
        col = mix(ramp(grain, .34, .66), mul(col, (.70, .68, .68)), mul(col, (1.10, 1.09, 1.06)))
        scr = ramp(nz(16, (1, 1, .06) if kind == "steel" else (.25, 1, 1), 2), .60, .70)  # следы заточки
        spots = ramp(nz(3.1, detail=6), .60, .70)  # пятна времени
        pit = {"steel": .22, "iron": .75, "bronze": .5, "gold": .18}[kind]
        stain = lin((92, 58, 40)) if kind in ("iron", "steel") else lin((70, 96, 78)) if kind == "bronze" else lin((120, 66, 26))
        col = mix(op("MULTIPLY", spots, pit), col, stain)
        col = mix(op("MULTIPLY", dirt, .85), col, mul(col, (.20, .16, .16)))
        col = mix(op("MULTIPLY", edge, wear), col, mix(.62, col, (1, .98, .94, 1)))
        ro = op("ADD", ramp(grain, .3, .7, rough - .08, rough + .10), op("MULTIPLY", op("ADD", spots, dirt), .30))
        ro = op("SUBTRACT", op("ADD", ro, op("MULTIPLY", scr, .10)), op("MULTIPLY", edge, .14))
        me = op("SUBTRACT", 1.0, op("MULTIPLY", op("ADD", op("MULTIPLY", spots, pit), op("MULTIPLY", dirt, .6)), .55))
        height = op("ADD", op("MULTIPLY", grain, .6 if kind == "iron" else .25), op("MULTIPLY", scr, .10))
    elif kind == "wood":
        fib, big = nz(9, (1, 1, .06), 5), nz(1.6, (1, 1, .25), 3)
        col = mix(ramp(big, .32, .68), mul(col, (.66, .60, .56)), mul(col, (1.20, 1.12, 1.02)))
        col = mix(op("MULTIPLY", ramp(fib, .54, .66), .7), col, mul(col, (.42, .36, .34)))
        col = mix(op("MULTIPLY", dirt, .9), col, mul(col, (.24, .18, .18)))
        col = mix(op("MULTIPLY", edge, wear), col, mix(.4, col, lin((172, 140, 104))))
        ro = ramp(fib, .3, .7, .56, .82)
        height = op("SUBTRACT", 1.0, ramp(fib, .42, .70))
    elif kind == "leather":
        gr = N("ShaderNodeTexVoronoi")
        gr.inputs["Scale"].default_value = 26
        L(at.outputs["Vector"], gr.inputs["Vector"])
        col = mix(ramp(nz(2.6), .32, .68), mul(col, (.62, .58, .58)), mul(col, (1.25, 1.18, 1.10)))
        col = mix(op("MULTIPLY", dirt, .9), col, mul(col, (.18, .14, .14)))
        col = mix(op("MULTIPLY", edge, wear), col, mix(.35, col, lin((150, 118, 88))))
        height = op("ADD", op("MULTIPLY", gr.outputs[0], .5), op("MULTIPLY", nz(5), .5))
    elif kind == "stone":
        big, fine = nz(1.5, detail=6), nz(9, detail=5)
        col = mix(ramp(big, .32, .68), mul(col, (.60, .58, .60)), mul(col, (1.24, 1.20, 1.14)))
        col = mix(op("MULTIPLY", ramp(fine, .58, .68), .5), col, mul(col, (.48, .46, .48)))
        col = mix(op("MULTIPLY", dirt, .9), col, mul(col, (.20, .17, .18)))
        col = mix(op("MULTIPLY", edge, wear), col, mix(.45, col, (1, .96, .88, 1)))
        height = op("ADD", op("MULTIPLY", big, .5), op("MULTIPLY", fine, .5))
    elif kind == "bone":
        fib, big = nz(8, (1, 1, .08), 4), nz(1.2, (1, 1, .4), 3)
        col = mix(ramp(big, .34, .66), mul(col, (.74, .64, .52)), mul(col, (1.08, 1.07, 1.05)))
        col = mix(op("MULTIPLY", ramp(fib, .56, .64), .55), col, mul(col, (.56, .42, .30)))
        col = mix(op("MULTIPLY", dirt, .9), col, mul(col, (.34, .22, .15)))
        height = op("SUBTRACT", 1.0, ramp(fib, .5, .66))
        ro = ramp(big, .3, .7, .52, .34)
    elif kind == "gem":
        lw = N("ShaderNodeLayerWeight")
        col = mix(ramp(nz(1.6), .35, .65), mul(col, (.45, .42, .5)), mul(col, (1.35, 1.35, 1.35)))
        col = mix(op("MULTIPLY", edge, .5), col, (1, 1, 1, 1))
    norm = bv.outputs[0]
    if bump:
        b = N("ShaderNodeBump")
        b.inputs["Strength"].default_value, b.inputs["Distance"].default_value = bump, .014
        L(height, b.inputs["Height"])
        L(bv.outputs[0], b.inputs["Normal"])
        norm = b.outputs[0]
    out, df = N("ShaderNodeOutputMaterial"), N("ShaderNodeBsdfDiffuse")
    L(norm, df.inputs["Normal"])
    glow = mix(0.0, ca.outputs["Color"], (0, 0, 0, 1)) if kind == "glow" else (0.0, 0.0, 0.0, 1.0)
    if kind == "gem":
        glow = (.10, .10, .10, 1)
    elif kind == "glow":
        glow = (1.0, 1.0, 1.0, 1.0)
    ems = {"normal": df.outputs[0]}
    for k, v in (("color", col), ("metal", me), ("rough", ro), ("glow", glow)):
        e = N("ShaderNodeEmission")
        if isinstance(v, float):
            v = (v, v, v, 1.0)
        put(e.inputs[0], v)
        ems[k] = e.outputs[0]
    SWITCH.append(lambda k: L(ems[k], out.inputs[0]))
    return m


# ---------------------------------------------------------------- сетки

def add(kind, col, V, F, M=None, hi=True, lo=True, sharp=38, q=None):
    """V, F — сетка; q — координаты рисунка (вдоль z волокна); hi, lo — в подробную и лёгкую модель"""
    V = np.asarray(V, float)
    q = V if q is None else np.asarray(q, float)
    q = q + np.array([R.uniform(0, 50) for _ in range(3)])
    M = M or Matrix()
    me = bpy.data.meshes.new(kind)
    me.from_pydata([tuple(M @ Vector(p)) for p in V], [], [tuple(int(i) for i in f) for f in F])
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if bm.calc_volume(signed=True) < 0:  # у тонких клинков bmesh иногда путает сторону
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
    for f in bm.faces:
        f.smooth = True
    for e in bm.edges:
        e.smooth = len(e.link_faces) == 2 and e.calc_face_angle(0) < math.radians(sharp)
    bm.to_mesh(me)
    bm.free()
    if hi:
        k = 1 + R.uniform(-.05, .05)
        c = np.tile(np.array(lin([x * k for x in col]), np.float32), len(V))
        me.color_attributes.new("Col", "FLOAT_COLOR", "POINT").data.foreach_set("color", c)
        me.attributes.new("np", "FLOAT_VECTOR", "POINT").data.foreach_set("vector", q.astype(np.float32).ravel())
        me.materials.append(mat(kind))
    ob = bpy.data.objects.new(kind, me)
    scene.collection.objects.link(ob)
    if hi:
        HI.append(ob)
    if lo and not hi:
        LO.append(ob)
    return ob


def rings(secs, cap=True):
    n = len(secs[0])
    V = np.concatenate(secs)
    F = [(i * n + k, i * n + (k + 1) % n, (i + 1) * n + (k + 1) % n, (i + 1) * n + k) for i in range(len(secs) - 1) for k in range(n)]
    if cap:
        F += [tuple(range(n))[::-1], tuple(range((len(secs) - 1) * n, len(secs) * n))]
    return V, F


def frames(path, side=(1, 0, 0)):
    P = np.asarray(path, float)
    T = np.gradient(P, axis=0)
    T /= np.linalg.norm(T, axis=1, keepdims=True)
    U = np.asarray(side, float) - (T @ np.asarray(side, float))[:, None] * T
    U /= np.linalg.norm(U, axis=1, keepdims=True)
    return P, U, np.cross(T, U)


def spline(pts, n):
    """плавная кривая через точки (Кэтмулл — Ром)"""
    P = np.asarray(pts, float)
    if len(P) == 2:
        return P[0] + (P[1] - P[0]) * np.linspace(0, 1, n)[:, None]
    Q = np.vstack([2 * P[0] - P[1], P, 2 * P[-1] - P[-2]])
    out = []
    for t in np.linspace(0, len(P) - 1 - 1e-9, n):
        i, f = int(t), t - int(t)
        a, b, c, d = Q[i:i + 4]
        out.append(.5 * (2 * b + (c - a) * f + (2 * a - 5 * b + 4 * c - d) * f * f + (3 * b - a - 3 * c + d) * f ** 3))
    return np.array(out)


def curve(keys, t):
    k = np.asarray(keys, float)
    return np.interp(t, k[:, 0], k[:, 1])


def dense(ts, path):
    """гнутым деталям нужно вдвое больше сечений, чем прямым"""
    if ts is None or len(path) < 3:
        return ts
    return sorted(set(ts) | {(a + b) / 2 for a, b in zip(ts, ts[1:]) if b - a > .06})


def rod(kind, col, pts, r, M=None, n=(28, 8), seg=(60, 4), flat=1.0, side=(1, 0, 0), rough=0.0, low=True, hi=True, sharp=38, lok=None):
    """Стержень по кривой. r — число, ключи [(t, r)] или функция (t, угол); rough — неровность; lok — отсчёты лёгкой модели"""
    n, lok = (n[0], round(n[1] * 1.4)), dense(lok, pts)
    f = r if callable(r) else (lambda t, a: np.full_like(a, curve(r, t))) if isinstance(r, (list, tuple)) else (lambda t, a: np.full_like(a, r))
    ph = [R.uniform(0, 9) for _ in range(4)]
    for is_hi, nn, ss in ((True, n[0], seg[0]), (False, n[1], seg[1])):
        if not (hi if is_hi else low):
            continue
        ts = np.linspace(0, 1, ss + 1) if is_hi or lok is None else np.asarray(lok, float)
        full = spline(pts, 201)
        P, U, W = frames(full, side)
        ix = np.clip(np.round(ts * 200).astype(int), 0, 200)
        a = np.arange(nn) * 2 * pi / nn
        secs, q, run = [], [], 0
        for t, i in zip(ts, ix):
            rr = np.maximum(f(t, a), .002)
            if rough:
                rr = rr * (1 + rough * (np.sin(2 * a + 5 * t * 4 + ph[0]) * .5 + np.sin(3 * a - 9 * t * 3 + ph[1]) * .35 + np.sin(5 * a + 23 * t + ph[2]) * .25))
            secs.append(P[i] + np.outer(np.cos(a) * rr, U[i]) + np.outer(np.sin(a) * rr * flat, W[i]))
            z = t * np.linalg.norm(np.diff(full, axis=0), axis=1).sum()
            q.append(np.c_[np.cos(a) * rr, np.sin(a) * rr, np.full(nn, z)])
        V, F = rings(secs)
        add(kind, col, V, F, M, is_hi, not is_hi, sharp, np.concatenate(q))


def turned(kind, col, prof, M=None, n=(48, 10), low=True, flat=1.0, lo=None, sharp=38):
    """Точёная деталь: prof — [(радиус, высота)]"""
    for is_hi, nn, pr in ((True, n[0], prof), (False, n[1] if sharp < 20 else round(n[1] * 1.4), lo or prof)):
        if not is_hi and not low:
            continue
        a = np.arange(nn) * 2 * pi / nn
        k = 1 if is_hi else 1 / C(pi / nn) ** .5
        V, F = rings([np.c_[np.cos(a) * max(r, .002) * k, np.sin(a) * max(r, .002) * k * flat, np.full(nn, z)] for r, z in pr])
        add(kind, col, V, F, M, is_hi, not is_hi, sharp)


def ball(kind, col, at, r, low=False, M=None, n=14):
    r = (r,) * 3 if isinstance(r, (int, float)) else r
    pr = lambda k: [(S(pi * i / k), -C(pi * i / k)) for i in range(k + 1)]
    T = (M or Matrix()) @ Matrix.Translation(at) @ Matrix.Diagonal((r[0], r[1], r[2], 1))
    turned(kind, col, pr(n), T, (n * 2, 8), low, lo=pr(4), sharp=70)


def blade(kind, col, path, left, right, thick, M=None, seg=(90, 9), side=(1, 0, 0), bevel=(.3, .3), fuller=None, nick=0.0, lok=None, edges=(0, 0), low=True):
    """Клинок вдоль кривой. left, right, thick — ключи (t, стады) ширины в обе стороны и полутолщины; bevel — доля ширины под
    заточку слева и справа; fuller — (t0, t1, полуширина, глубина) дол; edges — толщина кромки (0 острая, 1 обух)"""
    full, lok = spline(path, 401), dense(lok, path)
    P, U, W = frames(full, side)
    ph = R.uniform(0, 99)
    for is_hi, ss in ((True, seg[0]), (False, seg[1])):
        if not is_hi and not low:
            continue
        ts = np.linspace(0, 1, ss + 1) if is_hi or lok is None else np.asarray(lok, float)
        secs = []
        for t in ts:
            i = int(round(t * 400))
            l, r, h = curve(left, t), curve(right, t), curve(thick, t)
            if is_hi and nick:  # зазубрины
                g = lambda s: nick * max(0, S(t * 71 + ph + s) * S(t * 37 + 2 * ph + s) * S(t * 13 + s) - .12)
                l, r = l - g(0) * (edges[0] < .5), r - g(5) * (edges[1] < .5)
            bl, br = l * bevel[0], r * bevel[1]
            el, er = h * edges[0], h * edges[1]
            if not is_hi:
                top = [(-l, el), (-l + bl, h), (r - br, h), (r, er)]
            else:
                d, w = 0, .02
                if fuller:
                    t0, t1, w0, dep = fuller
                    u = np.clip(min(t - t0, t1 - t) / .06, 0, 1)
                    d, w = dep * u, max(w0 * u, .012)
                c = (r - br - l + bl) / 2
                w = min(w, max(r - br + l - bl, .001) / 2.6)  # у узкого острия дол не шире грани
                top = [(-l, el), (-l + bl, h), (c - w * 1.25, h), (c - w * .6, h - d * .8), (c, h - d), (c + w * .6, h - d * .8), (c + w * 1.25, h), (r - br, h), (r, er)]
            eps = .004
            ring = [(x, max(y, eps)) for x, y in top] + [(x, -max(y, eps)) for x, y in top[::-1]]
            ring = np.array(ring)
            secs.append(P[i] + np.outer(ring[:, 0], U[i]) + np.outer(ring[:, 1], W[i]))
        V, F = rings(secs)
        add(kind, col, V, F, M, is_hi, not is_hi, 14 if is_hi else 24)


def rock(kind, col, half, M=None, chips=14, seed=1, bevel=.03, low=True):
    """Колотый камень: у лёгкой модели те же сколы без фасок"""
    for is_hi in (True, False):
        if not is_hi and not low:
            continue
        rr = random.Random(seed)
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=2)
        for v in bm.verts:
            v.co = Vector((v.co.x * half[0], v.co.y * half[1], v.co.z * half[2]))
        m = min(half)
        for i in range(chips):
            w = [1, 1, 1]
            if rr.random() < .65:
                w[rr.randrange(3)] = rr.uniform(0, .3)
            nrm = Vector([rr.choice((-1, 1)) * w[j] * rr.uniform(.5, 1) for j in range(3)]).normalized()
            d = max(v.co.dot(nrm) for v in bm.verts) - m * rr.uniform(.06, .20)
            if not is_hi and i >= 14:
                continue
            g = bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=nrm * d, plane_no=nrm, clear_outer=True)
            es = [e for e in g["geom_cut"] if isinstance(e, bmesh.types.BMEdge)]
            if es:
                bmesh.ops.holes_fill(bm, edges=es)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=.01)
        if is_hi and bevel:
            es = [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0) > .15]
            bmesh.ops.bevel(bm, geom=es, offset=bevel, segments=2, profile=.6, affect="EDGES", clamp_overlap=True)
        bm.verts.index_update()
        V, F = [tuple(v.co) for v in bm.verts], [[v.index for v in f.verts] for f in bm.faces]
        bm.free()
        add(kind, col, V, F, M, is_hi, not is_hi, 30)


def box(kind, col, half, M=None, bevel=.02, low=True):
    rock(kind, col, half, M, 0, 1, bevel, low)


T = lambda x=0, y=0, z=0: Matrix.Translation((x, y, z))
def E(x=0, y=0, z=0):
    return Euler([math.radians(a) for a in (x, y, z)], "XYZ").to_matrix().to_4x4()


def straight(z0, z1, x=0, y=0):
    return [(x, y, z0), (x, y, z1)]


def wrap(col, z0, z1, r, turns=9, flat=1.0, kind="leather", n=8):
    """Обмотка рукояти ремнём внахлёст"""
    def f(t, a):
        s = (t * turns + a / (2 * pi)) % 1
        return r * (1 + .16 * np.minimum(1, s * 1.25) - .10 * (s > .93))
    rod(kind, col, straight(z0, z1), f, seg=(turns * 22, 1), n=(40, n), flat=flat, low=False, sharp=60)
    rod(kind, col, straight(z0, z1), r * 1.12, seg=(1, 1), n=(8, n), flat=flat, hi=False)


def band(kind, col, z, r, h=.2, th=.05, studs=0, M=None, flat=1.0, n=10, stud=.045):
    e = th * .35
    turned(kind, col, [(r - .03, -h / 2), (r + th - e, -h / 2), (r + th, -h / 2 + e), (r + th, h / 2 - e), (r + th - e, h / 2), (r - .03, h / 2)],
           (M or Matrix()) @ T(z=z), (48, n), flat=flat, lo=[(r + th, -h / 2), (r + th, h / 2)])
    for i in range(studs):
        a = 2 * pi * i / studs
        ball(kind, col, (C(a) * (r + th), S(a) * (r + th) * flat, z), stud, M=M, n=8)


def rune(kind, col, lines, M, w=.02, d=.012, low=False):
    """Насечка: отрезки (x1, z1, x2, z2) на обеих плоскостях y = ±d"""
    for x1, z1, x2, z2 in lines:
        L = math.hypot(x2 - x1, z2 - z1)
        for s in (-1, 1):
            K = M @ T((x1 + x2) / 2, s * d, (z1 + z2) / 2) @ E(0, math.degrees(math.atan2(x2 - x1, z2 - z1)), 0)
            box(kind, col, (w, .012, L / 2 + w * .6), K, .006, low)


# ---------------------------------------------------------------- оружие

def w1():  # дубовая палка: кривой сук с наростами и обломками веток
    p = [(0, 0, 0), (.05, .02, 1.2), (-.07, -.03, 2.5), (.08, .02, 3.8), (.02, 0, 5.0)]
    rod("wood", OAK, p, [(0, .15), (.05, .19), (.3, .17), (.6, .24), (.82, .36), (.94, .38), (.985, .28), (1, .14)], rough=.10, seg=(110, 9), n=(40, 9),
        lok=[0, .05, .3, .5, .66, .82, .93, .985, 1])
    for z, a, l, r in ((2.3, 30, .30, .10), (3.3, 200, .34, .13), (3.95, 95, .30, .15), (4.45, 300, .32, .15)):  # сучки
        M = T(0, 0, z) @ E(0, 0, a) @ E(0, 62, 0)
        rod("wood", OAK2, [(0, 0, 0), (0, 0, .2 + l)], [(0, r * 1.5), (.55, r * 1.05), (.9, r * .9), (1, r * .7)], M, (20, 6), (14, 2), rough=.12)
        turned("wood", (206, 164, 108), [(r * .62, 0), (r * .5, .02), (.01, .025)], M @ T(z=.2 + l - .005), (18, 6), False)
    for z in (4.15, 3.55, 4.65):
        ball("wood", OAK2, (.24 * C(z * 7), .24 * S(z * 7), z), (.2, .2, .17))


def w2():  # окованная дубина: точёное древко, железные обручи с шипами, кожа на рукояти
    rod("wood", OAK2, straight(.1, 5.0), [(0, .15), (.3, .15), (.42, .2), (.72, .36), (.93, .42), (1, .34)], rough=.02, seg=(80, 6), n=(48, 10), lok=[0, .3, .42, .72, .93, 1])
    turned("iron", IRON, [(.02, 0), (.2, .02), (.25, .1), (.22, .2), (.14, .24)], lo=[(.18, 0), (.25, .1), (.15, .24)])
    wrap(LEATH, .24, 1.5, .155)
    band("iron", IRON, 1.56, .16, .12, .05)
    for z, r in ((3.02, .31), (3.72, .375), (4.42, .425)):
        band("iron", IRON, z, r, .24, .05)
        for i in range(8):
            a = 2 * pi * (i + (z > 3.5) * .5 * (z < 4)) / 8
            K = T(C(a) * (r + .03), S(a) * (r + .03), z) @ E(0, 0, math.degrees(a)) @ E(0, 90, 0)
            turned("iron", STEEL, [(.105, 0), (.09, .04), (.05, .13), (.012, .24)], K, (16, 4), lo=[(.105, 0), (.012, .24)])
    turned("iron", IRON, [(.36, 4.93), (.35, 5.0), (.22, 5.07), (.02, 5.1)], lo=[(.36, 4.93), (.22, 5.07), (.02, 5.1)])
    for i in range(4):  # продольные полосы между обручами
        a = pi / 4 + i * pi / 2
        rod("iron", IRON, [(C(a) * .33, S(a) * .33, 3.1), (C(a) * .385, S(a) * .385, 3.7), (C(a) * .43, S(a) * .43, 4.4)], .05, seg=(12, 1), n=(8, 4), low=False)


def grip(col, z1, r=.13, pommel="iron", pc=IRON, flat=.8, turns=8):
    turned(pommel, pc, [(.05, 0), (.17, .02), (.22, .1), (.2, .2), (.12, .27)], flat=flat, lo=[(.12, 0), (.22, .1), (.13, .27)])
    wrap(col, .25, z1, r, turns, flat)


def w3():  # железный тесак: широкое рубящее лезвие, грубая ковка, клёпаная рукоять
    rod("wood", WALNUT, straight(.05, 1.32), [(0, .19), (.12, .2), (.3, .15), (.7, .165), (1, .15)], flat=.62, side=(1, 0, 0), n=(32, 8), seg=(40, 4), lok=[0, .12, .3, 1])
    for z in (.35, .75, 1.12):
        for s in (-1, 1):
            ball("bronze", BRONZE, (0, s * .1, z), (.055, .03, .055), n=8)
    band("iron", DARK, 1.3, .16, .16, .04, flat=.7)
    box("iron", IRON, (.46, .13, .075), T(.02, 0, 1.42), .03)
    for s in (-1, 1):
        ball("iron", IRON, (.02 + s * .46, 0, 1.42), .115, True, n=10)
    p = [(0, 0, 1.45), (0, 0, 3.4), (-.05, 0, 5.0)]
    blade("iron", (132, 130, 132), p, [(0, .20), (.5, .22), (.8, .28), (.93, .22), (1, -.02)], [(0, .24), (.3, .30), (.62, .46), (.82, .52), (.93, .36), (1, .04)],
          [(0, .085), (.8, .06), (1, .02)], bevel=(.12, .42), edges=(.75, 0), nick=.07, lok=[0, .3, .62, .82, .93, 1], fuller=(.04, .62, .05, .035))
    for z, x in ((4.42, -.02),):
        turned("iron", DARK, [(.095, 0), (.095, .15)], T(x, -.075, z) @ E(-90, 0, 0), (20, 6), False)


def w4():  # волчий клинок: полированная сталь с долом, гарда из двух клыков, волчья голова на навершии
    wrap(NAVY, .42, 1.36, .115, 10, .85)
    band("steel", BLUE, .44, .11, .08, .04, flat=.85)
    band("steel", BLUE, 1.36, .12, .08, .05, flat=.85)
    # голова волка, морда вниз
    rod("steel", BLUE, [(0, 0, .42), (0, -.02, .26), (0, -.05, .1), (0, -.07, -.06)], [(0, .12), (.2, .2), (.45, .19), (.62, .12), (.95, .085), (1, .05)], n=(28, 8), seg=(30, 4), lok=[0, .2, .45, .62, 1], flat=.95)
    for s in (-1, 1):
        rod("steel", BLUE, [(s * .12, .02, .3), (s * .2, .05, .43), (s * .25, .06, .58)], [(0, .085), (.5, .06), (1, .01)], n=(14, 4), seg=(10, 1), flat=.6)
        ball("gem", CYAN, (s * .085, -.15, .22), (.035, .03, .022), n=8)
        # клыки гарды
        rod("bone", BONE, [(s * .1, 0, 1.45), (s * .42, 0, 1.44), (s * .72, 0, 1.62), (s * .82, 0, 1.95)], [(0, .115), (.4, .105), (.8, .055), (1, .008)], n=(22, 7), seg=(30, 5), side=(0, 1, 0))
        band("steel", BLUE, 0, .105, .1, .035, M=T(s * .3, 0, 1.44) @ E(0, 90, 0), n=8)
    rock("steel", BLUE, (.21, .15, .15), T(0, 0, 1.47), 4, 5, .02)
    ball("gem", CYAN, (0, -.15, 1.47), (.075, .04, .075), True, n=10)
    ball("gem", CYAN, (0, .15, 1.47), (.075, .04, .075), True, n=10)
    p = straight(1.55, 5.25)
    blade("steel", (168, 180, 200), p, [(0, .25), (.05, .29), (.6, .25), (.86, .21), (1, .0)], [(0, .25), (.05, .29), (.6, .25), (.86, .21), (1, .0)], [(0, .085), (.8, .06), (1, .015)],
          bevel=(.5, .5), fuller=(.03, .68, .055, .04), lok=[0, .05, .6, .86, 1], nick=.015)
    for i in range(3):  # след когтей
        rune("steel", DARK, [(-.13 + i * .09, 1.86, -.06 + i * .09, 2.22)], Matrix(), .012, .075)


def w5():  # каменный молот: колотая глыба в железной оковке на длинном древке
    rod("wood", OAK2, straight(.08, 4.95), [(0, .15), (.5, .14), (1, .17)], rough=.03, seg=(70, 3), n=(36, 8))
    turned("iron", IRON, [(.1, 0), (.2, .03), (.22, .14), (.17, .24)], lo=[(.17, 0), (.22, .14), (.16, .24)])
    wrap(LEATH, .26, 1.55, .15, 10)
    band("iron", IRON, 1.6, .15, .1, .04)
    H = T(0, 0, 4.35)
    rock("stone", STONE, (1.02, .52, .56), H, 18, 11, .035)
    for x in (-.52, .52):  # оковка
        for hx, hy, hz, y, z in ((.09, .03, .6, .535, 0), (.09, .03, .6, -.535, 0), (.09, .565, .03, 0, .575), (.09, .565, .03, 0, -.575)):
            box("iron", IRON, (hx, hy, hz), H @ T(x, y, z), .015)
        for z in (-.36, 0, .36):
            for s in (-1, 1):
                ball("iron", IRON, (x, s * .565, 4.35 + z), .05, n=8)
    turned("iron", IRON, [(.27, 0), (.25, .28), (.19, .34)], T(0, 0, 3.52), (32, 8), lo=[(.27, 0), (.19, .34)])
    turned("iron", IRON, [(.27, 0), (.24, .12), (.1, .2)], T(0, 0, 4.92), (32, 8), lo=[(.27, 0), (.1, .2)])
    rune("stone", (62, 58, 56), [(0, -.3, 0, .3), (0, .3, .2, .08), (0, .05, .2, -.17), (0, .1, -.2, -.1)], H, .035, .52)


def w6():  # гроза троллей: двойной боевой топор, травлёная сталь с зеленью, пика сверху
    rod("wood", WALNUT, straight(.1, 4.42), [(0, .13), (.5, .125), (1, .145)], n=(32, 8), seg=(50, 2), rough=.015)
    turned("bronze", BRONZE, [(.03, 0), (.14, .06), (.21, .16), (.14, .3)], lo=[(.05, 0), (.21, .16), (.14, .3)])
    wrap((62, 74, 48), .3, 1.6, .13, 11)
    band("bronze", BRONZE, 1.64, .13, .1, .04)
    band("bronze", BRONZE, 3.1, .14, .16, .05, studs=6)
    for s in (-1, 1):
        for y in (-.14, .14):  # щёчки
            if s > 0:
                box("iron", IRON, (.07, .025, .4), T(0, y, 3.45), .012, False)
        # лезвие: сечение идёт от проушины к кромке
        n = 40
        for is_hi, ts in ((True, np.linspace(0, 1, n + 1)), (False, np.array([0, .3, .62, .84, 1]))):
            m = 25 if is_hi else 7
            secs = []
            for t in ts:
                v = np.linspace(-1, 1, m)
                half = .26 + .10 * t + .62 * t ** 2.6
                x = s * (.12 + .92 * t + .16 * t * (1 - v ** 2) - .10 * t * v ** 2)
                z = 4.05 + v * half - .05 * t * (1 - v)
                h = curve([(0, .13), (.3, .085), (.8, .06), (1, .004)], t) * np.ones(m)
                secs.append(np.r_[np.c_[x, h, z], np.c_[x, -h, z][::-1]])
            V, F = rings(secs)
            add("steel", (140, 154, 146), V, F, None, is_hi, not is_hi, 24)
        rune("gem", (70, 190, 90), [(s * .42, 3.86, s * .42, 4.24), (s * .42, 4.05, s * .62, 4.24), (s * .42, 4.05, s * .62, 3.86)], Matrix(), .02, .070)
        rune("gem", (70, 190, 90), [(s * .74, 3.8, s * .74, 4.3)], Matrix(), .02, .058)
    box("iron", IRON, (.2, .17, .36), T(0, 0, 4.05), .04)
    for y in (-.17, .17):
        ball("gem", (60, 200, 90), (0, y, 4.05), (.1, .06, .1), True, n=12)
    turned("bronze", BRONZE, [(.2, 4.4), (.2, 4.46), (.13, 4.54)], lo=[(.2, 4.4), (.13, 4.54)])
    blade("steel", STEEL, straight(4.5, 5.35), [(0, .10), (.25, .15), (1, 0)], [(0, .10), (.25, .15), (1, 0)], [(0, .08), (.25, .08), (1, .01)], bevel=(.95, .95), seg=(20, 3), lok=[0, .25, 1])


def w7():  # кабаний клык: огромный бивень в бронзовой оправе со стальной кромкой
    wrap(LEATH2, .3, 1.3, .135, 8)
    turned("bronze", BRONZE, [(.04, 0), (.15, .03), (.24, .12), (.2, .24), (.14, .32)], lo=[(.1, 0), (.24, .12), (.14, .32)])
    turned("bronze", BRONZE, [(.17, 1.26), (.2, 1.32), (.33, 1.42), (.36, 1.5), (.3, 1.58), (.32, 1.9), (.36, 1.96), (.34, 2.04)], T(), (48, 10), lo=[(.17, 1.26), (.36, 1.48), (.31, 1.7), (.36, 2.02)])
    for i in range(10):
        a = 2 * pi * i / 10
        ball("bronze", BRONZE, (C(a) * .32, S(a) * .32, 1.74), (.05, .05, .09), n=8)
    for s in (-1, 1):  # малые клыки у гарды
        rod("bone", BONE, [(s * .25, 0, 1.5), (s * .6, 0, 1.5), (s * .82, 0, 1.78)], [(0, .1), (.5, .085), (1, .01)], n=(20, 6), seg=(20, 3), side=(0, 1, 0))
    p = [(0, 0, 1.95), (.30, 0, 2.8), (.32, 0, 3.7), (-.02, 0, 4.6), (-.52, 0, 5.2)]
    rod("bone", BONE, p, lambda t, a: curve([(0, .33), (.3, .33), (.7, .24), (.92, .10), (1, .01)], t) * (1 + .02 * np.sin(a * 6 + t * 5)), n=(40, 9), seg=(80, 8), flat=.62, side=(1, 0, 0))
    blade("steel", STEEL, p, [(0, 0), (1, 0)], [(0, .30), (.08, .46), (.3, .48), (.7, .37), (.9, .2), (1, .02)], [(0, .06), (1, .02)], bevel=(.2, .55), lok=[0, .08, .3, .5, .7, .9, 1], nick=.03)
    q = spline(p, 201)
    for t in (.2, .42, .62):  # бронзовые кольца на бивне
        i = int(t * 200)
        d = Vector(q[i + 1] - q[i - 1]).normalized()
        K = T(*q[i]) @ Vector((0, 0, 1)).rotation_difference(d).to_matrix().to_4x4()
        r = curve([(0, .33), (.3, .33), (.7, .24)], t)
        band("bronze", BRONZE, 0, r, .1, .035, M=K, flat=.66, n=9)
    rune("bone", (96, 58, 34), [(.18, 2.75, .30, 2.95), (.30, 2.95, .18, 3.1), (.30, 2.72, .30, 3.12)], Matrix(), .016, .2)


def w8():  # коготь вожака: чёная сталь с алым лезвием, по обуху три когтя
    wrap(WINE, .34, 1.4, .125, 10, .85)
    rod("steel", DARK, [(0, 0, .36), (.04, 0, .16), (.2, 0, -.02), (.42, 0, .02)], [(0, .13), (.4, .15), (.8, .07), (1, .01)], n=(22, 7), seg=(24, 4), side=(0, 1, 0))
    band("gold", GOLD, .36, .12, .08, .04, flat=.85)
    band("gold", GOLD, 1.4, .125, .09, .05, flat=.85)
    for s, up in ((-1, 1), (1, -1)):  # гарда-когти в разные стороны
        rod("steel", DARK, [(s * .05, 0, 1.52), (s * .42, 0, 1.52), (s * .68, 0, 1.52 + up * .16), (s * .78, 0, 1.52 + up * .46)], [(0, .13), (.5, .11), (.85, .05), (1, .008)], n=(22, 7), seg=(26, 4), side=(0, 1, 0))
    ball("gem", RED, (0, -.12, 1.52), (.12, .07, .12), True, n=12)
    ball("gem", RED, (0, .12, 1.52), (.12, .07, .12), True, n=12)
    p = [(0, 0, 1.6), (-.12, 0, 2.5), (-.02, 0, 3.5), (.38, 0, 4.5), (.86, 0, 5.15)]
    L_, R_ = [(0, .22), (.5, .24), (.8, .20), (1, .0)], [(0, .24), (.3, .28), (.62, .36), (.85, .26), (1, .0)]
    blade("steel", (96, 92, 104), p, L_, R_, [(0, .09), (.7, .065), (1, .012)], bevel=(.25, .15), edges=(.6, .5), lok=[0, .18, .36, .54, .72, .88, 1], fuller=(.05, .7, .05, .04))
    q = spline(p, 401)
    _, U, _ = frames(q)
    blade("steel", (190, 38, 40), q + U * curve(R_, np.linspace(0, 1, 401))[:, None] * .85, [(0, .02), (1, .0)], [(0, .06), (.1, .13), (.8, .13), (1, .0)], [(0, .055), (.8, .04), (1, .01)],
          bevel=(.1, .95), lok=[0, .1, .36, .62, .85, 1], nick=.02)
    for t, l in ((.30, .62), (.50, .72), (.70, .62)):  # когти на обухе
        i = int(t * 400)
        a = q[i] - U[i] * .1
        d = np.array((q[i + 4] - q[i - 4]))
        d /= np.linalg.norm(d)
        rod("bone", (70, 44, 46), [a, a - U[i] * l * .5 + d * .10, a - U[i] * l * .78 + d * l * .62], [(0, .15), (.5, .09), (1, .006)], n=(18, 6), seg=(20, 3), flat=.6, side=tuple(d))
    for t in (.12, .22):
        i = int(t * 400)
        for s in (-1, 1):
            ball("gold", GOLD, tuple(q[i] + np.array((0, s * .085, 0))), (.05, .02, .05), n=8)


def w9():  # сердце голема: базальтовая глыба, в бронзовой клетке бьётся светящийся кристалл
    rod("iron", DARK, straight(.08, 4.9), [(0, .13), (1, .15)], n=(32, 8), seg=(20, 1))
    turned("bronze", BRONZE, [(.02, 0), (.18, .04), (.24, .16), (.2, .28), (.14, .34)], lo=[(.12, 0), (.24, .16), (.14, .34)])
    wrap(LEATH2, .34, 1.6, .135, 10)
    for z in (1.64, 2.5, 3.2):
        band("bronze", BRONZE, z, .145, .12, .05)
    H = T(0, 0, 4.25)
    for s in (-1, 1):
        rock("stone", BASALT, (.42, .56, .62), H @ T(s * .76, 0, 0), 14, 20 + s, .03)
        box("bronze", BRONZE, (.07, .62, .68), H @ T(s * .38, 0, 0), .03)
        rock("bronze", BRONZE, (.07, .42, .46), H @ T(s * 1.17, 0, 0), 0, 2, .035)
        for y in (-1, 1):
            for z in (-1, 1):
                ball("bronze", GOLD, (s * .455, y * .52, 4.25 + z * .57), .055, n=8)
        # светящиеся трещины
        for j, (x1, z1, x2, z2) in enumerate(((.5, .05, .68, .2), (.68, .2, .82, .1), (.82, .1, 1.05, .3), (.68, .2, .74, .45), (.6, -.12, .8, -.26), (.8, -.26, 1.02, -.14), (.8, -.26, .86, -.48))):
            rune("glow", CYAN, [(s * x1, z1, s * x2, z2)], H, .016, .555)
    # кристалл сердца
    for is_hi in (True, False):
        a = np.arange(6) * pi / 3
        V, F = rings([np.c_[np.cos(a) * r, np.sin(a) * r, np.full(6, z)] for r, z in ((.02, -.62), (.33, -.22), (.36, .16), (.02, .62))])
        add("glow", (96, 214, 255), V, F, H, is_hi, not is_hi, 10)
    for y in (-1, 1):  # прутья клетки
        for x in (-.2, .2):
            rod("bronze", BRONZE, [(x, y * .3, 3.62), (x * .9, y * .54, 4.25), (x, y * .3, 4.88)], .05, n=(12, 5), seg=(18, 2))
        rod("bronze", BRONZE, [(-.36, y * .5, 4.25), (0, y * .56, 4.25), (.36, y * .5, 4.25)], .045, n=(12, 5), seg=(12, 2), side=(0, 0, 1))
    for z, k in ((3.58, 1), (4.92, -1)):
        turned("bronze", BRONZE, [(.2, -.12 * k), (.36, 0), (.4, .06 * k), (.3, .1 * k)], T(0, 0, z), (36, 8), lo=[(.2, -.12 * k), (.4, .06 * k)])
    turned("gem", CYAN, [(.16, 5.02), (.17, 5.1), (.02, 5.4)], n=(6, 6), sharp=10)


def w10():  # корона гор: золотой меч с гардой-короной, самоцветы и золотая насечка
    wrap(WINE, .46, 1.36, .115, 11, .9)
    turned("gold", GOLD, [(.03, 0), (.12, .04), (.15, .1)], T(0, 0, -.02), (32, 8), lo=[(.05, 0), (.15, .1)])
    ball("gem", RED, (0, 0, .22), .185, True, n=16)
    for i in range(6):  # лапки камня
        a = 2 * pi * i / 6
        rod("gold", GOLD, [(C(a) * .1, S(a) * .1, .04), (C(a) * .205, S(a) * .205, .22), (C(a) * .1, S(a) * .1, .42)], .03, n=(8, 3), seg=(14, 2), low=False)
    band("gold", GOLD, .45, .12, .1, .05, studs=8, stud=.028)
    band("gold", GOLD, 1.38, .12, .1, .05, studs=8, stud=.028)
    # гарда: дуга вверх, на ней зубцы короны
    arc = [(-.95, 0, 1.86), (-.6, 0, 1.56), (0, 0, 1.5), (.6, 0, 1.56), (.95, 0, 1.86)]
    rod("gold", GOLD, arc, [(0, .05), (.12, .11), (.5, .16), (.88, .11), (1, .05)], n=(28, 8), seg=(60, 8), side=(0, 1, 0), flat=.9)
    for s in (-1, 1):
        ball("gem", (60, 120, 230), (s * .98, 0, 1.93), .09, True, n=12)
        for x, z, l in ((.5, 1.6, .5), (.76, 1.74, .34)):
            blade("gold", GOLD, [(s * x, 0, z), (s * (x + .05), 0, z + l)], [(0, .10), (.35, .12), (1, 0)], [(0, .10), (.35, .12), (1, 0)], [(0, .07), (1, .01)], bevel=(.9, .9), seg=(16, 3), lok=[0, .35, 1])
            ball("gold", GOLD, (s * (x + .05), 0, z + l + .02), .035, n=8)
            ball("gem", RED if x < .6 else (60, 120, 230), (s * x, -.09, z + .06), (.05, .04, .05), True, n=8)
            ball("gem", RED if x < .6 else (60, 120, 230), (s * x, .09, z + .06), (.05, .04, .05), True, n=8)
    for y in (-1, 1):
        turned("gold", GOLD, [(.21, 0), (.21, .04), (.15, .07)], T(0, y * .12, 1.54) @ E(-90 * y, 0, 0), (32, 8), lo=[(.21, 0), (.15, .07)])
        ball("gem", RED, (0, y * .18, 1.54), (.13, .08, .13), True, n=14)
    p = straight(1.6, 5.45)
    W_ = [(0, .30), (.06, .36), (.16, .27), (.62, .31), (.84, .27), (1, 0)]
    blade("steel", (190, 188, 182), p, W_, W_, [(0, .10), (.8, .07), (1, .015)], bevel=(.42, .42), lok=[0, .06, .16, .62, .84, 1], seg=(110, 6))
    # золотая насечка по долу
    blade("gold", GOLD, straight(1.62, 4.55), [(0, .10), (.85, .075), (1, 0)], [(0, .10), (.85, .075), (1, 0)], [(0, .112), (1, .083)], bevel=(.12, .12), edges=(.9, .9), low=False)
    zig = []
    for k in range(9):
        z = 1.95 + k * .27
        zig += [(-.05, z, 0, z + .1), (0, z + .1, .05, z), (0, z + .1, 0, z + .19)]
    rune("steel", (120, 60, 24), zig, Matrix(), .009, .108)


WEAPONS = [w1, w2, w3, w4, w5, w6, w7, w8, w9, w10]


# ---------------------------------------------------------------- запекание

def join(obs, name):
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    for o in obs:
        bm.from_mesh(o.data)
    bm.to_mesh(me)
    bm.free()
    return me


def select(obs, act):
    bpy.ops.object.select_all(action="DESELECT")
    for o in obs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = act


def tris(me):
    me.calc_loop_triangles()
    F = np.empty(len(me.loop_triangles) * 3, np.int32)
    me.loop_triangles.foreach_get("vertices", F)
    V = np.empty(len(me.vertices) * 3, np.float32)
    me.vertices.foreach_get("co", V)
    return V.reshape(-1, 3), F.reshape(-1, 3)


def fresh():
    global scene
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene


def make(out, size):
    import xatlas
    fresh()
    his, lows = [], []
    for i, f in enumerate(WEAPONS):
        HI.clear(), LO.clear()
        f()
        # спрятанные грани лёгкой модели (торцы внутри соседних деталей) оставляем: их мало
        lows.append(join(LO, "lo%d" % i))
        for o in LO:
            bpy.data.objects.remove(o)
        select(HI, HI[0])
        bpy.ops.object.join()
        his.append(HI[0])
    at = xatlas.Atlas()
    for me in lows:
        V, F = tris(me)
        at.add_mesh(V, F.astype(np.uint32))
    co, po = xatlas.ChartOptions(), xatlas.PackOptions()
    co.max_cost, co.normal_deviation_weight = 4.0, 1.0
    po.resolution, po.padding, po.bilinear, po.rotate_charts = size, max(3, size // 512), True, True
    at.generate(chart_options=co, pack_options=po)
    print("листов", at.atlas_count, "заполнено", at.utilization)
    objs = []
    for i, src in enumerate(lows):
        vm, FI, UV = at[i]
        V, _ = tris(src)
        me = bpy.data.meshes.new("Arena_Arms_%d" % (i + 1))
        P = V[vm]
        me.from_pydata(P.tolist(), [], FI.astype(int).tolist())
        me.uv_layers.new(name="UVMap").data.foreach_set("uv", UV[FI.astype(int).ravel()].astype(np.float32).ravel())
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
        for e in bm.edges:
            e.smooth = len(e.link_faces) == 2 and e.calc_face_angle(0) < math.radians(50)
        for f in bm.faces:
            f.smooth = True
        bm.to_mesh(me)
        bm.free()
        o = bpy.data.objects.new(me.name, me)
        scene.collection.objects.link(o)
        m = bpy.data.materials.new(me.name)
        m.use_nodes = True
        me.materials.append(m)
        objs.append(o)
    scene.render.engine, scene.cycles.device = "CYCLES", "CPU"
    b = scene.render.bake
    b.use_selected_to_active, b.use_clear, b.margin = True, False, 6
    b.cage_extrusion, b.max_ray_distance = .05, .14
    for kind, typ, smp in (("color", "EMIT", 8), ("normal", "NORMAL", 6), ("metal", "EMIT", 4), ("rough", "EMIT", 4), ("glow", "EMIT", 2)):
        im = bpy.data.images.new(kind, size, size, alpha=False)
        im.colorspace_settings.name = "sRGB" if kind == "color" else "Non-Color"
        im.generated_color = {"normal": (.5, .5, 1, 1), "rough": (.6, .6, .6, 1), "color": (.2, .15, .1, 1)}.get(kind, (0, 0, 0, 1))
        for sw in SWITCH:
            sw(kind)
        scene.cycles.samples = smp
        for i, (hi, lo) in enumerate(zip(his, objs)):
            for j, h in enumerate(his):
                h.hide_render = j != i
                objs[j].hide_render = j != i
            nt = lo.data.materials[0].node_tree
            t = nt.nodes.new("ShaderNodeTexImage")
            t.image = im
            nt.nodes.active = t
            select([hi, lo], lo)
            bpy.ops.object.bake(type=typ)
        im.filepath_raw, im.file_format = os.path.join(out, "ArenaArms_%s.png" % kind), "PNG"
        im.save()
        print("запечено", kind, flush=True)
    rows = []
    for o in objs:
        o.data.materials.clear()
        d = os.path.join(out, o.name)
        os.makedirs(d, exist_ok=True)
        select([o], o)
        bpy.ops.export_scene.gltf(filepath=os.path.join(d, "model.glb"), use_selection=True, export_materials="NONE")
        V, F = tris(o.data)
        a, z = V.min(0), V.max(0)
        rows.append((o.name, (z[0] - a[0], z[2] - a[2], z[1] - a[1]), ((a[0] + z[0]) / 2, (a[2] + z[2]) / 2, -(a[1] + z[1]) / 2)))
        print("DONE", o.name, "треугольников", len(F), "высота %.2f" % (z[2] - a[2]))
    v3 = lambda v: "{ %.3f, %.3f, %.3f }" % tuple(x + 0. for x in v)
    with open(os.path.join(ROOT, "src/shared/ArenaArmsShapes.lua"), "w") as f:
        f.write('-- ModuleScript "ArenaArmsShapes" -> ReplicatedStorage.Shared\n-- Оружие арены: габарит и его центр от низа рукояти (ось +Y, лицо в -Z) в стадах.\n'
                '-- Файл пишет tools/arena/weapons.py, ставит оружие Shared.ArenaWeapons.\nreturn {\n')
        for n, s, c in rows:
            f.write('\t["%s"] = { size = %s, center = %s },\n' % (n, v3(s), v3(c)))
        f.write("}\n")
    json.dump({"comment": "Оружие арены по уровням: tools/arena/weapons.py, без Meshy и кредитов. Картинка общая (assets/materials/ArenaArmsSkin). Загрузка: hdcloud.py upload tools/hdcloud/arms.json --out ПАПКА",
               "items": [{"name": n, "yaw": 180} for n, _, _ in rows]}, open(os.path.join(ROOT, "tools/hdcloud/arms.json"), "w"), ensure_ascii=False, indent=1)


# ---------------------------------------------------------------- лист

def looks(out):
    """материал из запечённых картинок"""
    m = bpy.data.materials.new("arms")
    m.use_nodes = True
    nt = m.node_tree
    bs = nt.nodes["Principled BSDF"]
    for kind, sock in (("color", "Base Color"), ("metal", "Metallic"), ("rough", "Roughness"), ("normal", None), ("glow", "Emission Strength")):
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = bpy.data.images.load(os.path.abspath(os.path.join(out, "ArenaArms_%s.png" % kind)))
        t.image.colorspace_settings.name = "sRGB" if kind == "color" else "Non-Color"
        if kind == "color":
            nt.links.new(t.outputs[0], bs.inputs["Emission Color"])
        if kind == "normal":
            n = nt.nodes.new("ShaderNodeNormalMap")
            nt.links.new(t.outputs[0], n.inputs["Color"])
            nt.links.new(n.outputs[0], bs.inputs["Normal"])
        elif kind == "glow":
            k = nt.nodes.new("ShaderNodeMath")
            k.operation = "MULTIPLY"
            k.inputs[1].default_value = 2.2
            nt.links.new(t.outputs[0], k.inputs[0])
            nt.links.new(k.outputs[0], bs.inputs[sock])
        else:
            nt.links.new(t.outputs[0], bs.inputs[sock])
    return m


def bring(out, i, m, K):
    bpy.ops.import_scene.gltf(filepath=os.path.join(out, "Arena_Arms_%d" % i, "model.glb"))
    o = [q for q in bpy.context.selected_objects if q.type == "MESH"][0]
    o.data.materials.clear()
    o.data.materials.append(m)
    o.parent, o.matrix_world = None, K @ o.matrix_world


def icons(out, path):
    fresh()
    m, cell = looks(out), 4.7
    for i in range(1, 11):
        bring(out, i, m, T(((i - 1) % 5 - 2) * cell, 0, -((i - 1) // 5) * cell) @ E(0, 42, 0) @ T(0, 0, -2.68) @ E(0, 0, 20))
    w = scene.world = bpy.data.worlds.new("w")
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (.55, .58, .68, 1)
    for at, e, col, s in (((-12, -14, 9), 3600, (1, .9, .74), 8), ((13, -10, -4), 1800, (.68, .8, 1), 8), ((2, 9, 9), 3600, (1, .78, .5), 6)):
        l = bpy.data.lights.new("l", "AREA")
        l.energy, l.color, l.size = e, col, s
        o = bpy.data.objects.new("l", l)
        o.location, o.rotation_euler = at, (Vector((0, 0, -cell / 2)) - Vector(at)).to_track_quat("-Z", "Y").to_euler()
        scene.collection.objects.link(o)
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
    scene.collection.objects.link(cam)
    scene.camera, cam.data.type, cam.data.ortho_scale = cam, "ORTHO", cell * 5
    cam.location, cam.rotation_euler = (0, -30, -cell / 2), (pi / 2, 0, 0)
    scene.render.film_transparent = True
    scene.render.resolution_x, scene.render.resolution_y = 1020, 408
    scene.render.engine, scene.cycles.device, scene.cycles.samples, scene.cycles.use_denoising = "CYCLES", "CPU", 48, True
    scene.view_settings.view_transform = "Standard"
    scene.render.image_settings.file_format, scene.render.image_settings.color_mode = "PNG", "RGBA"
    scene.render.filepath = os.path.abspath(path)
    bpy.ops.render.render(write_still=True)


def shot(out, path, only=None, W=1800):
    fresh()
    m = looks(out)
    ids = only or list(range(1, 11))
    cols = min(5, len(ids))
    rows = math.ceil(len(ids) / cols)
    for j, i in enumerate(ids):
        bring(out, i, m, T((j % cols - (cols - 1) / 2) * 3.5, 0, -(j // cols) * 6.3) @ E(0, 0, 24) @ E(0, 6, 0))
    w = scene.world = bpy.data.worlds.new("w")
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (.30, .33, .42, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = .55
    mid = -(rows - 1) * 3.15 + 2.6

    def area(at, e, col, s):
        l = bpy.data.lights.new("l", "AREA")
        l.energy, l.color, l.size = e, col, s
        o = bpy.data.objects.new("l", l)
        o.location = at
        o.rotation_euler = (Vector((0, 0, mid)) - Vector(at)).to_track_quat("-Z", "Y").to_euler()
        scene.collection.objects.link(o)
    area((-9, -12, mid + 9), 2600, (1, .86, .66), 5)
    area((11, -9, mid + 1), 1500, (.62, .76, 1), 6)
    area((0, -14, mid - 6), 500, (1, .8, .6), 8)
    area((3, 9, mid + 8), 2600, (1, .72, .45), 4)
    bpy.ops.mesh.primitive_plane_add(size=80, location=(0, 5, 0), rotation=(pi / 2, 0, 0))
    g = bpy.data.materials.new("g")
    g.use_nodes = True
    g.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (.045, .036, .034, 1)
    g.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = .95
    bpy.context.object.data.materials.append(g)
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
    scene.collection.objects.link(cam)
    scene.camera = cam
    cam.data.type, H = "ORTHO", rows * 6.3 + .1
    cam.data.ortho_scale = max(cols * 3.5, H)
    cam.location, cam.rotation_euler = (0, -30, mid), (pi / 2, 0, 0)
    scene.render.resolution_x, scene.render.resolution_y = W, int(W * H / (cols * 3.5))
    scene.render.engine, scene.cycles.device, scene.cycles.samples, scene.cycles.use_denoising = "CYCLES", "CPU", 20, True
    scene.view_settings.view_transform, scene.view_settings.exposure = "AgX", .5
    scene.view_settings.look = "AgX - Medium High Contrast"
    scene.render.image_settings.file_format, scene.render.image_settings.quality = "JPEG", 92
    scene.render.filepath = os.path.abspath(path)
    bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    if len(sys.argv) > 2 and sys.argv[2] == "icons":
        icons(sys.argv[1], sys.argv[3])
    elif len(sys.argv) > 2 and sys.argv[2] == "shot":
        shot(sys.argv[1], sys.argv[3], [int(x) for x in sys.argv[4].split(",")] if len(sys.argv) > 4 else None)
    else:
        os.makedirs(sys.argv[1], exist_ok=True)
        make(sys.argv[1], int(sys.argv[2]) if len(sys.argv) > 2 else 2048)
