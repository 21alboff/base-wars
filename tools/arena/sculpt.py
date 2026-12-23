"""Общая лепка персонажей: объёмы (SDF), упрощение, запекание, скелет. Пользуются ogre.py и будущие жители."""
import sys, os, math, random
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from skimage.measure import marching_cubes
from citykit import *
out = sys.argv[1]; tex = int(sys.argv[2]) if len(sys.argv) > 2 else 1024; DRAFT = 1.7 if 'draft' in sys.argv else 1.0
kit.MOSS = -99
for m_ in kit.MATS.values():
    for n in m_.node_tree.nodes:
        if n.type == 'AMBIENT_OCCLUSION': n.inputs['Distance'].default_value = .55
        if n.type == 'BEVEL': n.inputs['Radius'].default_value = .02
A3 = lambda *p: np.array(p, float)
SKIN, SKIN2, SKIND, PINK = A3(146,170,66), A3(176,194,92), A3(104,128,50), A3(204,126,92); WINE, WINE2 = A3(122,34,58), A3(88,22,44); EMERALD, EMERALD2 = A3(30,124,100), A3(20,92,76); GOLDC, GOLD2 = A3(236,186,74), A3(190,138,48); CREAMC, WHITE = A3(240,226,198), A3(240,238,232); DARK_, BLACK = A3(54,40,48), A3(34,28,34); BONE_ = A3(238,226,190); BLUE_, BLUE2 = A3(42,82,172), A3(28,56,124); HAIR = A3(128,66,40); LEATH, LEATH2 = A3(124,76,44), A3(84,50,32); PAPER = A3(240,224,182)
# ---------- объёмы
def ell(c, r, ax=None):
    c, r = A3(*c), A3(*r)
    def f(p): q = (p - c) if ax is None else (p - c) @ ax; k0 = np.linalg.norm(q / r, axis=-1); k1 = np.linalg.norm(q / (r*r), axis=-1) + 1e-9; return k0 * (k0 - 1) / k1
    return f
def cone(a, b, r0, r1, flat=None):
    a, b = A3(*a), A3(*b); d = b - a; L = d @ d
    def f(p):
        t = np.clip(((p - a) @ d) / L, 0, 1); q = p - a - t[..., None] * d
        if flat is not None: q = q / flat
        e = np.linalg.norm(q, axis=-1) - (r0 + (r1 - r0) * t); return e * (min(flat) if flat is not None else 1)
    return f
def tor(c, n, R_, r):
    c, n = A3(*c), A3(*n); n = n / np.linalg.norm(n)
    def f(p): q = p - c; h = q @ n; s = np.linalg.norm(q - h[..., None] * n, axis=-1); return np.hypot(s - R_, h) - r
    return f
def cyl(c, n, R0, R1, h, e=.05):  # усечённый конус вдоль n от c, высота h, скруглённый
    c, n = A3(*c), A3(*n); n = n / np.linalg.norm(n)
    def f(p): q = p - c; z = q @ n; s = np.linalg.norm(q - z[..., None] * n, axis=-1); rr = R0 + (R1 - R0) * np.clip(z / h, 0, 1); a, b = s - rr + e, np.abs(z - h/2) - h/2 + e; return np.minimum(np.maximum(a, b), 0) + np.hypot(np.maximum(a, 0), np.maximum(b, 0)) - e
    return f
class Blob:
    def __init__(s): s.ops = []
    def add(s, f, col, k=.08): s.ops.append((f, A3(*col), k, 1)); return s
    def sub(s, f, k=.05, col=None): s.ops.append((f, col, k, -1)); return s
    def __call__(s, p):
        d, c = None, None
        for f, col, k, op in s.ops:
            e = f(p)
            if d is None: d, c = e, np.broadcast_to(col, p.shape).copy(); continue
            if op > 0:
                h = np.clip(.5 + .5*(d - e)/k, 0, 1); d = d + (e - d)*h - k*h*(1-h); w = np.clip(.5 + .5*(d*0 + (f(p)*0 + (h - .5)*2)) * 1.6, 0, 1)[..., None]; c = c*(1-w) + col*w
            else:
                h = np.clip(.5 - .5*(d + e)/k, 0, 1); d = d + (-e - d)*h + k*h*(1-h)
                if col is not None: w = h[..., None]; c = c*(1-w) + A3(*col)*w
        return d, c
def noise3(p, s, seed=0): return (np.sin(p[...,0]*s*1.3 + seed) * np.sin(p[...,1]*s*1.7 + seed*2 + 1) * np.sin(p[...,2]*s*1.1 + seed*3 + 2) + .5*np.sin(p[...,0]*s*2.9 + p[...,2]*s*2.3 + seed) * np.sin(p[...,1]*s*3.1 + seed))
def narrow(field, xs, ys, zs, res, b=8):
    """поле на решётке: точно считаются только кубики b*b*b рядом с поверхностью, остальные получают расстояние от своей середины"""
    n = [len(xs), len(ys), len(zs)]; m = [-(-k // b) for k in n]; mid = [a[0] + (np.arange(k)*b + (b - 1)/2)*res for a, k in zip((xs, ys, zs), m)]
    c = field(np.stack(np.meshgrid(*mid, indexing='ij'), -1).reshape(-1, 3))[0].reshape(m); D = np.repeat(np.repeat(np.repeat(c, b, 0), b, 1), b, 2)
    o = np.stack(np.meshgrid(*[np.arange(b)]*3, indexing='ij'), -1).reshape(-1, 3); near = np.argwhere(np.abs(c) < b*res*1.45); ax = [np.append(a, a[-1] + res*np.arange(1, b)) for a in (xs, ys, zs)]
    for i in range(0, len(near), 900):
        I = (near[i:i+900, None]*b + o).reshape(-1, 3); D[I[:, 0], I[:, 1], I[:, 2]] = field(np.stack([ax[k][I[:, k]] for k in range(3)], -1))[0]
    return D[:n[0], :n[1], :n[2]]
def layer(g, field, lo, hi, tris, res=.032, kind='cloth', paint=None, dens=1.0, low_=None):
    """field(p) -> (расстояние, цвет). Высокая модель это вся поверхность, низкая это она же, упрощённая до tris"""
    res *= DRAFT; lo, hi = A3(*lo), A3(*hi); n = np.ceil((hi - lo) / res).astype(int) + 1; xs, ys, zs = (lo[i] + np.arange(n[i]) * res for i in range(3))
    D = narrow(field, xs, ys, zs, res)
    V, Fc, _, _ = marching_cubes(D, 0, spacing=(res,)*3); V = V + lo; _, C = field(V)
    e = 1e-3; Nn = np.stack([field(V + d)[0] - field(V - d)[0] for d in np.eye(3) * e], -1)
    a, b, c = (V[Fc[:, i]] for i in range(3)); gn = np.cross(b - a, c - a); 
    if (gn * Nn[Fc[:, 0]]).sum() < 0: Fc = Fc[:, ::-1]
    if paint: C = paint(V, C)
    me = bpy.data.meshes.new(g.name + 'H'); O = np.array(g.off.translation); me.from_pydata((V + O).tolist(), [], Fc.tolist()); me.polygons.foreach_set('use_smooth', np.ones(len(Fc), bool)); me.materials.append(kit.MATS[kind]); ob = bpy.data.objects.new(g.name + 'H', me); kit.scene.collection.objects.link(ob)
    lc = np.ones((len(V), 4)); lc[:, :3] = np.clip(C / 255, 0, 1) ** 2.2
    for nme, ty, dat in (('Col', 'FLOAT_COLOR', lc), ('np', 'FLOAT_VECTOR', V * 2.2), ('flat', 'FLOAT_VECTOR', V)): at = me.color_attributes.new(nme, ty, 'POINT') if ty == 'FLOAT_COLOR' else me.attributes.new(nme, ty, 'POINT'); at.data.foreach_set('color' if ty == 'FLOAT_COLOR' else 'vector', dat.astype(np.float32).ravel())
    g.hi.append(ob); low = ob.copy(); low.data = me.copy(); low.data.vertices.foreach_set('co', V.astype(np.float32).ravel()); low.data.update(); kit.scene.collection.objects.link(low); md = low.modifiers.new('d', 'DECIMATE'); md.ratio = min(1, tris / len(Fc)); kit.select([low], low); bpy.ops.object.modifier_apply(modifier='d')
    if low_: low.data.clear_geometry(); low.data.from_pydata([tuple(v) for v in low_[0]], [], low_[1]); low.data.update()
    bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0); bpy.ops.object.mode_set(mode='OBJECT')
    L = low.data; uv = L.uv_layers.active.data; P = np.array([v.co for v in L.vertices]); grad = np.stack([field(P + d)[0] - field(P - d)[0] for d in np.eye(3) * .02], -1); grad /= np.linalg.norm(grad, axis=1, keepdims=True) + 1e-9
    a3 = auv = 0
    for q in L.polygons: u = [uv[i].uv for i in q.loop_indices]; a3 += q.area; auv += abs((u[1][0]-u[0][0])*(u[2][1]-u[0][1]) - (u[2][0]-u[0][0])*(u[1][1]-u[0][1])) / 2
    k = math.sqrt(a3 / max(auv, 1e-9)) * dens; shift = len(g.v)
    used = set()
    for q in L.polygons:
        ky = [tuple(round(c, 3) for c in P[v]) for v in q.vertices]
        if len(set(ky)) < 3 or q.area < 1e-6 or frozenset(ky) in used: continue  # выродившиеся после упрощения
        used.add(frozenset(ky)); i = len(g.v); g.v += [Vector(P[v]) + g.off.translation for v in q.vertices]; g.f.append(tuple(range(i, i+3))); g.uv.append([(uv[j].uv[0]*k + shift, uv[j].uv[1]*k) for j in q.loop_indices]); fn = np.array(q.normal); g.n.append([Vector(grad[v] if grad[v] @ fn > .2 else fn) for v in q.vertices])
    bpy.data.objects.remove(low); print('LAYER', g.name, len(Fc), '->', len(L.polygons) if False else tris, flush=True)
rotx = lambda a: np.array([[1,0,0],[0,math.cos(a),-math.sin(a)],[0,math.sin(a),math.cos(a)]])
solid = lambda f, col: (lambda p: (f(p), np.broadcast_to(A3(*col), p.shape).copy()))
def U(*fs): return lambda p: np.min([f(p) for f in fs], axis=0)
def lidmesh(c, nl, R0):
    """верхнее веко: половина шара с ободком внутрь; c центр глаза, nl куда смотрит купол, R0 радиус глаза"""
    ex = A3(1, 0, 0); ey = np.cross(nl, ex); k = R0/.29; LV = [c + (ex*R*math.cos(h)*math.cos(a) + ey*R*math.cos(h)*math.sin(a) + nl*R*math.sin(h))*k for R, h in ((.285, 0), (.35, 0), (.355, .5), (.355, 1.02)) for a in np.linspace(0, 2*math.pi, 14, endpoint=False)] + [c + nl*.352*k]
    return LV, [f for r_ in range(3) for i in range(14) for f in ((r_*14+i, r_*14+(i+1)%14, r_*14+14+(i+1)%14), (r_*14+i, r_*14+14+(i+1)%14, r_*14+14+i))] + [(42+i, 42+(i+1)%14, 56) for i in range(14)]
def build(name, atlas, BONES):
    """запечь все группы (их имена это имена костей), собрать скелет, записать <name>.glb без картинок и _<name>_full.glb с ними"""
    print('TRIS', {g.name: len(g.f) for g in Group.all}, sum(len(g.f) for g in Group.all), flush=True)
    for g in Group.all: g.uv = [[(x*2.6, y*2.6) for x, y in u] for u in g.uv]
    low = {g.name: g for g in Group.all}; kit.FILL = True; kit.bake(atlas, out, tex, cage=.05, ray=.15, assemble=False, single=True, around=False)
    arm = bpy.data.objects.new(name + '_Rig', bpy.data.armatures.new('Rig')); kit.scene.collection.objects.link(arm); kit.select([arm], arm); bpy.ops.object.mode_set(mode='EDIT')
    for n, (par, h) in BONES.items(): b = arm.data.edit_bones.new(n); b.head = h; b.tail = Vector(h) + Vector((0, 0, .4)); b.parent = arm.data.edit_bones[par] if par else None
    bpy.ops.object.mode_set(mode='OBJECT'); obs = []
    for n, g in low.items(): o = g.low; ns = [l.vector.copy() for l in o.data.corner_normals]; o.data.transform(g.off.inverted()); o.data.normals_split_custom_set(ns); o.hide_render = False; vg = o.vertex_groups.new(name=n); vg.add(range(len(o.data.vertices)), 1.0, 'REPLACE'); obs.append(o)
    kit.select(obs, obs[0]); bpy.ops.object.join(); o = bpy.context.view_layer.objects.active; o.name = o.data.name = name; o.parent = arm; o.modifiers.new('a', 'ARMATURE').object = arm; V = [v.co for v in o.data.vertices]; o.data.calc_loop_triangles()
    print('DONE', name, len(o.data.loop_triangles), [round(min(v[k] for v in V), 2) for k in range(3)], [round(max(v[k] for v in V), 2) for k in range(3)])
    for fn, im in ((name + '.glb', 'NONE'), ('_' + name + '_full.glb', 'AUTO')): kit.select([arm, o], arm); bpy.ops.export_scene.gltf(filepath=os.path.join(out, fn), use_selection=True, export_image_format=im, export_animations=False)
