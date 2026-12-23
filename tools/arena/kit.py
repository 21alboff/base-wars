"""Набор для моделей площади лобби: высокая модель из отдельных камней запекается в низкую с одной текстурой.
Оси: x вправо, y вперёд (в Roblox это -Z), z вверх, единица равна одному стаду."""
import bpy, bmesh, math, random, sys, os, time
from mathutils import Vector, Matrix
SAND, DARK, LIGHT, PLASTER = (206,184,144), (164,142,106), (224,204,166), (232,208,164)
TILE, WOOD, GOLD, GLOW, MORTAR = (176,92,58), (98,66,42), (214,164,62), (255,190,84), (104,86,64)
MOSS = 5  # до какой высоты растёт мох
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.engine = 'CYCLES'; scene.cycles.device = 'CPU'; scene.render.use_persistent_data = True

def lin(c, k=1.0):
    return tuple((min(1, max(0, x / 255 * k))) ** 2.2 for x in c) + (1,)

# ---------- материалы высокой модели: цвет + кромки + затенение, как рисованная текстура
def mat(name, kind):
    m = bpy.data.materials.new(name); m.use_nodes = True
    nt = m.node_tree; nt.nodes.clear(); N, L = nt.nodes.new, nt.links.new
    def math_(op, a, b, clamp=False):
        n = N('ShaderNodeMath'); n.operation = op; n.use_clamp = clamp
        for i, v in enumerate((a, b)):
            if isinstance(v, (int, float)): n.inputs[i].default_value = v
            else: L(v, n.inputs[i])
        return n.outputs[0]
    def mix(f, a, b, mode='MIX'):
        n = N('ShaderNodeMix'); n.data_type = 'RGBA'; n.blend_type = mode
        for s, v in ((n.inputs[0], f), (n.inputs[6], a), (n.inputs[7], b)):
            if isinstance(v, (int, float, tuple)): s.default_value = v
            else: L(v, s)
        return n.outputs[2]
    def ramp(v, lo, hi):
        n = N('ShaderNodeMapRange'); L(v, n.inputs[0]); n.inputs[1].default_value = lo; n.inputs[2].default_value = hi
        return n.outputs[0]
    at = N('ShaderNodeAttribute'); at.attribute_name = 'np'
    def nz(scale, stretch=(1, 1, 1)):
        mp = N('ShaderNodeMapping'); mp.inputs['Scale'].default_value = stretch; L(at.outputs['Vector'], mp.inputs[0])
        n = N('ShaderNodeTexNoise'); n.inputs['Scale'].default_value = scale; n.inputs['Detail'].default_value = 3
        L(mp.outputs[0], n.inputs['Vector']); return n.outputs[0]
    ca = N('ShaderNodeAttribute'); ca.attribute_name = 'Col'; col = ca.outputs['Color']
    if kind == 'glow':
        z = N('ShaderNodeSeparateXYZ'); L(at.outputs['Vector'], z.inputs[0])
        col = mix(ramp(nz(.5), .3, .7), col, lin((255, 226, 150)))
    else:
        geo = N('ShaderNodeNewGeometry')
        if kind == 'plaster':
            sep = N('ShaderNodeSeparateXYZ'); L(at.outputs['Vector'], sep.inputs[0])
            br = N('ShaderNodeTexBrick'); br.inputs['Scale'].default_value = 1
            br.inputs['Brick Width'].default_value = 1.1; br.inputs['Row Height'].default_value = .5; br.inputs['Mortar Size'].default_value = .05
            br.inputs['Color1'].default_value = lin((178, 96, 66)); br.inputs['Color2'].default_value = lin((150, 78, 54)); br.inputs['Mortar'].default_value = lin((196, 160, 122))
            uvn = N('ShaderNodeAttribute'); uvn.attribute_name = 'flat'; L(uvn.outputs['Vector'], br.inputs['Vector'])
            col = mix(ramp(nz(.42), .60, .63), col, br.outputs[0])
        s = (1, 1, .12) if kind == 'wood' else (1, 1, 1)
        col = mix(ramp(nz(1.6 if kind == 'wood' else .55, s), .3, .7), mix(1.0, col, (.70, .66, .66, 1), 'MULTIPLY'), mix(1.0, col, (1.12, 1.08, 1.0, 1), 'MULTIPLY'))
        ao = N('ShaderNodeAmbientOcclusion'); ao.samples = 12; ao.inputs['Distance'].default_value = 2.4
        bv = N('ShaderNodeBevel'); bv.samples = 8; bv.inputs['Radius'].default_value = .16
        dot = N('ShaderNodeVectorMath'); dot.operation = 'DOT_PRODUCT'; L(bv.outputs[0], dot.inputs[0]); L(geo.outputs['True Normal'], dot.inputs[1])
        edge = ramp(dot.outputs['Value'], .985, .86)
        # светлая потёртая кромка
        col = mix(math_('MULTIPLY', edge, .5 if kind != 'plaster' else .15), col, mix(.55, col, (1, .93, .78, 1)))
        # холодная тень в швах, мох у земли
        a = ao.outputs['AO']
        if kind == 'stone':
            z = N('ShaderNodeSeparateXYZ'); L(at.outputs['Vector'], z.inputs[0])
            low = ramp(z.outputs[2], MOSS, 0)
            mo = math_('MULTIPLY', math_('MULTIPLY', low, ramp(nz(.8), .46, .58), True), .85)
            col = mix(mo, col, lin((84, 116, 58)))
        col = mix(ramp(a, 1.0, .15), col, mix(1.0, col, (.20, .14, .15, 1), 'MULTIPLY'))
        up = N('ShaderNodeSeparateXYZ'); L(geo.outputs['Normal'], up.inputs[0])
        col = mix(1.0, col, mix(ramp(up.outputs[2], -.8, .8), (.72, .70, .78, 1), (1.12, 1.1, 1.04, 1)), 'MULTIPLY')
    em = N('ShaderNodeEmission'); L(col, em.inputs[0]); o = N('ShaderNodeOutputMaterial'); L(em.outputs[0], o.inputs[0])
    return m
MATS = {}
def materials(): MATS.update({k: mat(k, k) for k in ('stone', 'wood', 'tile', 'plaster', 'gold', 'glow')})


def tint(rnd, base, alt=DARK, amt=.5, v=.09):
    t = rnd.random() ** 1.6 * amt; k = 1 + rnd.uniform(-v, v)
    return lin([b + (a - b) * t for b, a in zip(base, alt)], k)

class Group:
    """Часть модели. inst: где стоят её копии; все копии берут одну и ту же текстуру."""
    all = []
    def __init__(s, name, inst=None):
        s.T, s.round = Matrix(), False  # T переносит всё, что рисуется дальше; round: узор повторяется через 90°
        s.name, s.inst, s.hi, s.v, s.f, s.uv, s.n = name, inst or [Matrix()], [], [], [], [], []; Group.all.append(s)
    # --- низкая модель
    def quad(s, pts, uvs=None, nrm=None):
        pts = [s.T @ Vector(p) for p in pts]; i = len(s.v)
        if nrm: nrm = [(s.T.to_3x3() @ Vector(q)).normalized() for q in nrm]
        s.v += pts; s.f.append(tuple(range(i, i + len(pts))))
        if uvs is None:
            n = (pts[1] - pts[0]).cross(pts[2] - pts[0]).normalized(); x = (pts[1] - pts[0]).normalized(); y = n.cross(x)
            uvs = [((p - pts[0]).dot(x), (p - pts[0]).dot(y)) for p in pts]
        s.uv.append(uvs); s.n.append(nrm)
    # --- высокая модель
    def np(s, p):
        if not s.round: return p
        r, a = math.hypot(p.x, p.y), 4 * math.atan2(p.y, p.x); return Vector((r / 4 * math.cos(a), r / 4 * math.sin(a), p.z))
    def solid(s, kind, col, faces, bevel=.12, seg=2):
        bm = bmesh.new()
        for f in faces: bm.faces.new([bm.verts.new(s.T @ Vector(p)) for p in f])
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
        if bevel:
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
            es = [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0) > .4]
            bmesh.ops.bevel(bm, geom=es, offset=bevel, segments=seg, profile=.6, affect='EDGES', clamp_overlap=True)
        me = bpy.data.meshes.new(s.name); bm.to_mesh(me); bm.free(); me.materials.append(MATS[kind])
        ob = bpy.data.objects.new(s.name, me); scene.collection.objects.link(ob)
        c = me.color_attributes.new('Col', 'FLOAT_COLOR', 'POINT'); a = me.attributes.new('np', 'FLOAT_VECTOR', 'POINT'); fl = me.attributes.new('flat', 'FLOAT_VECTOR', 'POINT')
        for i, v in enumerate(me.vertices): c.data[i].color = col; a.data[i].vector = s.np(v.co); fl.data[i].vector = (v.co.x + v.co.y, v.co.z, 0)
        s.hi.append(ob)
    # --- готовые детали
    def box(s, kind, col, x, y, z, skip='', bevel=.12, low=True, hi=True):
        """x, y, z: пары (от, до). skip: какие грани не нужны низкой модели (F перед, B зад, L, R, T верх, D низ)"""
        f = box_faces(x, y, z)
        if hi: s.solid(kind, col, f.values(), bevel)
        if low: [s.quad(p) for k, p in f.items() if k not in skip]
    def masonry(s, x, z, y, rows, per, base=SAND, alt=DARK, seed=0, depth=1.0, side=None, wrap=False):
        """кладка на плоскости y; side='R': на плоскости x=y, а x задаёт глубину"""
        R = random.Random(seed); g = .06; T = Matrix() if side is None else Matrix(((0,1,0,0),(-1,0,0,0),(0,0,1,0),(0,0,0,1)))
        def put(kind, col, xx, yy, zz, bevel): s.solid(kind, col, [[T @ p for p in f] for f in box_faces(xx, yy, zz).values()], bevel)
        put('stone', lin(MORTAR), x, (y - depth, y - .22), z, 0)
        h = (z[1] - z[0]) / rows; w = (x[1] - x[0]) / per
        for r in range(rows):
            cuts = [x[0]] + [x[0] + w * (i + (.5 if r % 2 else 0) + R.uniform(-.14, .14)) for i in range(0 if r % 2 else 1, per)] + [x[1]]
            cs = [tint(R, base, alt) for _ in cuts[1:]]
            if wrap and r % 2: cs[-1] = cs[0]; cuts[0] -= .6; cuts[-1] += .6  # камень переходит на соседнюю панель, стык не виден
            for a, b, cc in zip(cuts, cuts[1:], cs):
                put('stone', cc, (a + g, b - g), (y - depth, y + R.uniform(-.05, .08)), (z[0] + r*h + g, z[0] + (r+1)*h - g), .16)
        s.quad([T @ Vector(p) for p in ((x[1], y, z[0]), (x[0], y, z[0]), (x[0], y, z[1]), (x[1], y, z[1]))])
    def prism(s, kind, col, poly, y, bevel=.12, low='FS'):
        """многоугольник (x, z) против часовой, если смотреть спереди, вытянутый по y. low: F перед, B зад, S или номера боков"""
        if sum(a[0]*b[1] - b[0]*a[1] for a, b in zip(poly, poly[1:] + poly[:1])) > 0: poly = poly[::-1]  # лицом вперёд
        F = [Vector((a, y[1], b)) for a, b in poly]; B = [Vector((a, y[0], b)) for a, b in poly]; n = len(poly)
        sides = [[F[i], B[i], B[(i+1) % n], F[(i+1) % n]] for i in range(n)]
        s.solid(kind, col, [F, B[::-1]] + sides, bevel)
        if 'F' in low: s.quad(F)
        if 'B' in low: s.quad(B[::-1])
        for i in range(n):
            if 'S' in low or str(i) in low: s.quad(sides[i])
    def window(s, x, y, z, w, h, seed=0, fw=.6, d=.6, sill=True, base=LIGHT, bars=2):
        """арочное окно с каменным наличником; (x, z) середина подоконника на плоскости y"""
        R = random.Random(seed); arc = lambda W, H, n: [(x - W/2, z)] + [(x - W/2 * math.cos(math.pi*i/n), z + H - W/2 + W/2 * math.sin(math.pi*i/n)) for i in range(n+1)] + [(x + W/2, z)]
        Q = lambda pts, yy: [Vector((a, yy, b)) for a, b in pts]
        s.solid('glow', lin(GLOW), [Q(arc(w, h, 12), y + .12)], 0); s.quad(Q(arc(w, h, 4), y + .15))
        b = w * .05
        for a0, a1, c0, c1 in [(x-b, x+b, z, z+h)] + [(x-w/2, x+w/2, z+h*(k+1)/(bars+1)-b, z+h*(k+1)/(bars+1)+b) for k in range(bars)]:
            s.solid('wood', lin(WOOD), [Q([(a1,c0),(a0,c0),(a0,c1),(a1,c1)], y + .16)], 0)
        inn, ou = arc(w, h, 6), arc(w + 2*fw, h + fw, 6); f = lambda A, B, t: (A[0]+(B[0]-A[0])*t, A[1]+(B[1]-A[1])*t); cut = []
        for i in range(len(inn) - 1):
            n = max(2, round((h - w/2) / 1.6)) if i in (0, len(inn) - 2) else 1
            cut += [(f(inn[i], inn[i+1], k/n), f(ou[i], ou[i+1], k/n), f(ou[i], ou[i+1], (k+1)/n), f(inn[i], inn[i+1], (k+1)/n)) for k in range(n)]
        for c in cut: s.prism('stone', tint(R, base, DARK, .4), c, (y - .4, y + d), .1, low='')
        inn, ou = arc(w, h, 4), arc(w + 2*fw, h + fw, 4)
        for p, q, pp, qq in zip(inn, inn[1:], ou, ou[1:]):
            s.quad(Q([p, pp, qq, q], y + d)); V = lambda a, yy: Vector((a[0], yy, a[1]))
            s.quad([V(q, y+.15), V(p, y+.15), V(p, y+d), V(q, y+d)]); s.quad([V(pp, y-.3), V(qq, y-.3), V(qq, y+d), V(pp, y+d)])
        if sill: s.box('stone', lin(base), (x - w/2 - fw - .3, x + w/2 + fw + .3), (y - .3, y + d + .35), (z - .6, z), skip='B', bevel=.12)
    # --- круглые детали: одна четверть, остальные ставит inst
    def cblock(s, kind, col, a0, a1, po, pi_, bevel=.16, na=4):
        g = lambda i, p: Vector((p[0] * math.cos(a0 + (a1-a0)*i/na), p[0] * math.sin(a0 + (a1-a0)*i/na), p[1])); F = []; (ob, ot), (ib, it) = po, pi_
        for i in range(na): F += [[g(i,ob), g(i+1,ob), g(i+1,ot), g(i,ot)], [g(i,ib), g(i,it), g(i+1,it), g(i+1,ib)], [g(i,ot), g(i+1,ot), g(i+1,it), g(i,it)], [g(i,ob), g(i,ib), g(i+1,ib), g(i+1,ob)]]
        s.solid(kind, col, F + [[g(i,ob), g(i,ot), g(i,it), g(i,ib)] for i in (0, na)], bevel)
    def band(s, prof, n=5, kind=None, col=None):
        """поверхность вращения на 90°; с kind рисует и высокую модель"""
        Q = math.pi / 2; P = lambda r, a, z: Vector((r * math.cos(a), r * math.sin(a), z)); v0 = 0; ru = max(p[0] for p in prof); hi = []
        for (r0, z0), (r1, z1) in zip(prof, prof[1:]):
            ln = math.hypot(r1-r0, z1-z0); nr, nz = (z1-z0)/ln, (r0-r1)/ln
            for i in range(n):
                a, b = Q*i/n, Q*(i+1)/n; q = [P(r0,a,z0), P(r0,b,z0), P(r1,b,z1), P(r1,a,z1)]; k = 3 if r1 < .02 else 4
                s.quad(q[:k], [(a*ru,v0), (b*ru,v0), (b*ru,v0+ln), (a*ru,v0+ln)][:k], [P(nr,a,nz), P(nr,b,nz), P(nr,b,nz), P(nr,a,nz)][:k])
            hi += [[P(r0,Q*i/24,z0), P(r0,Q*(i+1)/24,z0), P(r1,Q*(i+1)/24,z1), P(r1,Q*i/24,z1)][:3 if r1 < .02 else 4] for i in range(24)]; v0 += ln
        if kind: s.solid(kind, col, hi, 0)
    def courses(s, kind, prof, rows, per, base, alt, seed=0, depth=1.2, low=True, mortar=MORTAR, bevel=.18, step=0, amt=.5, n=5, jut=.08):
        """ряды камня или черепицы вдоль отрезка prof=((r,z),(r,z)); step: насколько низ ряда нависает (черепица)"""
        (r0, z0), (r1, z1) = prof; R = random.Random(seed); Q = math.pi / 2; f = lambda t, o=0: (r0 + (r1-r0)*t + o, z0 + (z1-z0)*t)
        P = lambda r, i, z: Vector((r * math.cos(Q*i/24), r * math.sin(Q*i/24), z)); b0, b1 = f(0, -.25), f(1, -.25)
        s.solid(kind, lin(mortar), [[P(b0[0],i,b0[1]), P(b0[0],i+1,b0[1]), P(b1[0],i+1,b1[1]), P(b1[0],i,b1[1])] for i in range(24)], 0)
        for k in range(rows):
            m = per if isinstance(per, int) else per[k]; c = [(i + (.5 if k % 2 else 0) + R.uniform(-.13, .13)) / m for i in range(m)]; c.append(c[0] + 1); t0, t1 = k/rows, (k+1)/rows
            for ci, (a, b) in enumerate(zip(c, c[1:])):
                g = .06 / max(f(t0)[0], 1); j = R.uniform(-.05, jut); A, B = f(t0, j + step), f(t1, j + step*.3); e = .06 if z1 != z0 else 0; col = tint(R, *(base(k, ci) if callable(base) else (base, alt)), amt)  # base может быть функцией (ряд, номер): узор черепицы
                for sh in ((0, -1) if b > 1 else (0, 1) if a < 0 else (0,)):  # камень на стыке четвертей нужен с обеих сторон
                  s.cblock(kind, col, (a+sh)*Q + g, (b+sh)*Q - g, [(A[0], A[1] + e), (B[0], B[1] - e)], [(A[0] - depth, A[1] + e), (B[0] - depth, B[1] - e)], bevel)
        if low: s.band([f(0, step), f(1, step*.3)], n)
    def slope(s, kind, col_base, col_alt, w0, w1, y0, y1, z0, z1, rows, seed=0, mortar=(60, 40, 34)):
        """скат черепицы: трапеция от (ширина w0, y0, z0) до (w1, y1, z1)"""
        R = random.Random(seed); L = math.hypot(y1-y0, z1-z0); up = Vector((0, y1-y0, z1-z0)) / L; no = Vector((0, z1-z0, y0-y1)) / L; o = Vector((0, y0, z0))
        P = lambda u, v, d: o + Vector((u, 0, 0)) + up * v + no * d; W = lambda v: (w0 + (w1-w0) * v / L) / 2; h = L / rows
        s.solid(kind, lin(mortar), [[P(W(0),0,-.2), P(-W(0),0,-.2), P(-W(L),L,-.2), P(W(L),L,-.2)][:4 if w1 > .02 else 3]], 0)
        for r in range(rows):
            v0, v1 = r*h, (r+1)*h - .04; n = max(2, round(2*W(v0) / 2.3)); e = [-W(v0)] + [-W(v0) + 2*W(v0) * (i + (.5 if r % 2 else 0)) / n for i in range(0 if r % 2 else 1, n)] + [W(v0)]
            for a, b in zip(e, e[1:]):
                a, b = a + .04, b - .04; ta, tb = max(a, -W(v1)), min(b, W(v1)); lo_, hi_ = -.5, .3
                if tb - ta < .05: ta = tb = max(-W(v1), min(W(v1), (a+b)/2))
                bot, top = ([P(a,v0,d), P(b,v0,d), P(tb,v1,d - (.22 if d > 0 else 0)), P(ta,v1,d - (.22 if d > 0 else 0))] for d in (lo_, hi_))
                if tb - ta < .05: bot, top = bot[:3], top[:3]
                k = len(bot); s.solid(kind, tint(R, col_base, col_alt, .9), [bot, top[::-1]] + [[bot[i], bot[(i+1)%k], top[(i+1)%k], top[i]] for i in range(k)], .1)
        s.quad([P(W(0),0,.2), P(-W(0),0,.2), P(-W(L),L,.2), P(W(L),L,.2)][:4 if w1 > .02 else 3])
    def lathe(s, kind, col, prof, at=(0, 0), n=8, hin=40):
        P = lambda r, a, z: Vector((at[0] + r * math.cos(a), at[1] + r * math.sin(a), z)); v0 = 0; ru = max(p[0] for p in prof); hi = []
        for (r0, z0), (r1, z1) in zip(prof, prof[1:]):
            ln = math.hypot(r1 - r0, z1 - z0); nr, nz = (z1 - z0) / ln, (r0 - r1) / ln
            for m, out in ((n, 0), (hin, 1)):
                for i in range(m):
                    a, b = 2 * math.pi * i / m, 2 * math.pi * (i + 1) / m; q = [P(r0, a, z0), P(r0, b, z0), P(r1, b, z1), P(r1, a, z1)]
                    if out: hi.append(q)
                    else:
                        na, nb = (Vector((nr * math.cos(t), nr * math.sin(t), nz)) for t in (a, b))
                        s.quad(q, [(a * ru, v0), (b * ru, v0), (b * ru, v0 + ln), (a * ru, v0 + ln)], [na, nb, nb, na])
            v0 += ln
        s.solid(kind, col, hi, 0)

def box_faces(x, y, z):
    (a, b), (c, d), (e, f) = x, y, z; V = lambda *p: Vector(p)
    return {'F': [V(b,d,e), V(a,d,e), V(a,d,f), V(b,d,f)], 'B': [V(a,c,e), V(b,c,e), V(b,c,f), V(a,c,f)], 'L': [V(a,d,e), V(a,c,e), V(a,c,f), V(a,d,f)],
            'R': [V(b,c,e), V(b,d,e), V(b,d,f), V(b,c,f)], 'T': [V(a,c,f), V(b,c,f), V(b,d,f), V(a,d,f)], 'D': [V(a,d,e), V(b,d,e), V(b,c,e), V(a,c,e)]}
def select(obs, act):
    bpy.ops.object.select_all(action='DESELECT'); [o.select_set(True) for o in obs]; bpy.context.view_layer.objects.active = act

CTX = []  # предметы, которые только дают тень при запекании
FILL = False
def bake(name, out, tex=512, cage=.4, ray=1.1, assemble=True, single=False, around=True):
    """single: детали стоят далеко друг от друга, поэтому их можно запечь за один проход"""
    t0 = time.time(); objs, copies = [], []
    for g in Group.all:
        if len(g.hi) > 1: select(g.hi, g.hi[0]); bpy.ops.object.join()
        g.hi = g.hi[0]
        for m in g.inst[1:] if around else ():  # копии в сцене нужны, чтобы затенение было верным
            c = g.hi.copy(); c.matrix_world = m; scene.collection.objects.link(c); copies.append(c)
        if not g.f: g.low = None; continue  # вся деталь на полосах (trims.py)
        me = bpy.data.meshes.new('L_' + g.name); ids = {}; ix = [ids.setdefault(tuple(round(c, 4) for c in p), len(ids)) for p in g.v]
        me.from_pydata([Vector(k) for k in ids], [], [[ix[i] for i in f] for f in g.f]); me.update()
        ob = bpy.data.objects.new(me.name, me); scene.collection.objects.link(ob); uv = me.uv_layers.new(name='UVMap'); ns = []
        for p, u, n in zip(me.polygons, g.uv, g.n):
            for li, c in zip(p.loop_indices, u): uv.data[li].uv = (c[0] * .02, c[1] * .02)
            ns += n if n else [p.normal.copy()] * len(p.loop_indices); p.use_smooth = True
        me.normals_split_custom_set(ns); g.low = ob; objs.append(ob)
    bpy.context.view_layer.update(); select(objs, objs[0]); bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.uv.select_all(action='SELECT')
    bpy.ops.uv.pack_islands(rotate=True, scale=True, margin_method='FRACTION', margin=.004, shape_method='CONCAVE'); bpy.ops.object.mode_set(mode='OBJECT')
    m = bpy.data.materials.new(name); m.use_nodes = True; nt = m.node_tree; bsdf = nt.nodes['Principled BSDF']; bsdf.inputs['Roughness'].default_value = .85
    b = scene.render.bake; b.use_selected_to_active = True; b.use_clear = False; b.margin = 12; b.max_ray_distance = ray; b.cage_extrusion = cage
    for o in objs: o.data.materials.append(m)
    tn = {}; pairs = [(g.hi, g.low) for g in Group.all if g.low]
    if single:
        tmp = []
        for o in objs: c = o.copy(); c.data = o.data.copy(); scene.collection.objects.link(c); tmp.append(c); o.hide_render = True
        select(tmp, tmp[0]); bpy.ops.object.join(); hs = [g.hi for g in Group.all]; select(hs, hs[0]); bpy.ops.object.join(); pairs = [(hs[0], tmp[0])]
        for g in Group.all: g.hi = None
    for kind, typ, smp in (('color', 'EMIT', 6), ('normal', 'NORMAL', 2)):
        im = bpy.data.images.new(f'{name}_{kind}', tex*2, tex*2, alpha=False); im.colorspace_settings.name = 'sRGB' if kind == 'color' else 'Non-Color'
        tn[kind] = nt.nodes.new('ShaderNodeTexImage'); tn[kind].image = im; nt.nodes.active = tn[kind]; scene.cycles.samples = smp
        for h, l in pairs:
            for x in objs: x.hide_render = x is not l
            select([h, l], l); bpy.ops.object.bake(type=typ)
        im.filepath_raw = os.path.join(out, f'{name}_{kind}.png'); im.file_format = 'PNG'; im.save()
        from PIL import Image as PI  # сглаженное уменьшение вдвое: косые балки без зубцов
        src = PI.open(im.filepath_raw).convert('RGB')
        if FILL:  # лучи, прошедшие мимо, дают чёрные точки: берём цвет соседа
            import numpy as np; from scipy.ndimage import distance_transform_edt, binary_dilation
            A = np.array(src)
            if kind == 'color': miss = binary_dilation(A.max(2) < 3, iterations=1)
            A = A[tuple(distance_transform_edt(miss, return_distances=False, return_indices=True))]; A = A.copy(); A[A[..., 2] < 135] = ((128, 128, 255) if kind == 'normal' else A[A[..., 2] < 135]); src = PI.fromarray(A)
        src.resize((tex, tex), PI.LANCZOS).save(im.filepath_raw); im.reload()
    nt.links.new(tn['color'].outputs[0], bsdf.inputs['Base Color'])
    nm = nt.nodes.new('ShaderNodeNormalMap'); nt.links.new(tn['normal'].outputs[0], nm.inputs['Color']); nt.links.new(nm.outputs[0], bsdf.inputs['Normal'])
    for o in copies + CTX + ([x for p in pairs for x in p] if single else [g.hi for g in Group.all]): bpy.data.objects.remove(o)
    if not assemble: return
    parts = []
    for g in Group.all:
        for mt in g.inst:
            c = g.low.copy(); c.data = g.low.data.copy(); c.hide_render = False; scene.collection.objects.link(c); c.matrix_world = mt; parts.append(c)
        bpy.data.objects.remove(g.low)
    select(parts, parts[0]); bpy.ops.object.transform_apply(location=True, rotation=True, scale=False); bpy.ops.object.join()
    t = bpy.context.view_layer.objects.active; t.name = t.data.name = name; t.data.calc_loop_triangles()
    lo = [round(min(v.co[i] for v in t.data.vertices), 2) for i in range(3)]; hi = [round(max(v.co[i] for v in t.data.vertices), 2) for i in range(3)]
    bpy.ops.export_scene.gltf(filepath=os.path.join(out, name + '.glb'), use_selection=True)
    print('DONE', name, 'треугольников', len(t.data.loop_triangles), 'от', lo, 'до', hi, 'секунд', round(time.time() - t0))

def assemble(models, pieces, out, together=None):
    """models: имя -> [(деталь, матрица)]; pieces: деталь -> (низкая сетка, где она стояла при запекании). Файлы без картинок"""
    done = []
    for name, ps in models.items():
        obs = []
        for n, m in ps:
            low, off = pieces[n]
            if not low: continue
            o = low.copy(); o.data = low.data.copy(); o.hide_render = False; scene.collection.objects.link(o); o.data.transform(off.inverted())
            ns = [l.vector.copy() for l in o.data.corner_normals]; o.data.transform(m); it = m.to_3x3().inverted_safe().transposed(); o.data.normals_split_custom_set([(it @ v).normalized() for v in ns]); obs.append(o)
        if not obs: continue
        select(obs, obs[0]); bpy.ops.object.join(); o = bpy.context.view_layer.objects.active; o.name = o.data.name = name
        o.data.calc_loop_triangles(); V = [v.co for v in o.data.vertices]
        print('DONE', name, 'треугольников', len(o.data.loop_triangles), [round(min(v[k] for v in V), 2) for k in range(3)], [round(max(v[k] for v in V), 2) for k in range(3)])
        select([o], o); bpy.ops.export_scene.gltf(filepath=os.path.join(out, name + '.glb'), use_selection=True, export_image_format='NONE'); done.append(o)
    if together: select(done, done[0]); bpy.ops.export_scene.gltf(filepath=os.path.join(out, together), use_selection=True)
