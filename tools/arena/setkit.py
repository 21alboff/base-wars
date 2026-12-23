"""Детали, которые печатаются в общую текстуру один раз, и модели, собранные из их копий."""
import kit
from kit import *
Q = math.pi / 2; T = lambda x=0, y=0, z=0: Matrix.Translation((x, y, z)); SC = lambda x=1, y=1, z=1: Matrix.Diagonal((x, y, z, 1))
ROT = [Matrix.Rotation(Q * i, 4, 'Z') for i in range(4)]; HALF = [ROT[0], ROT[2]]
R = random.Random(5); PIECE, MODEL = {}, {}; cur = [None]
KitGroup = kit.Group; MOSSY = set()  # MOSSY: детали, у которых внизу растёт мох
class Group(KitGroup):
    """деталь: печётся один раз в стороне от остальных, а в модель попадает копиями"""
    off = Matrix()
    def __init__(s, name, inst=None):
        KitGroup.__init__(s, name); s.off = T(len(PIECE) * 150); s.T = Matrix(); PIECE[name] = s
        if cur[0]: Use(name, [Matrix()] if inst is None else inst)
    T = property(lambda s: s._t, lambda s, m: setattr(s, '_t', s.off @ m))
    def np(s, p):  # у повторяемых ярусов мха нет
        return KitGroup.np(s, s.off.inverted() @ p) + Vector((0, 0, 0 if s.name in MOSSY else 40))
def Use(name, inst, z=0): MODEL[cur[0]] += [(name, m @ T(z=z)) for m in inst]

def begin(name): cur[0] = name; MODEL[name] = []
def surf(g, kind, col, f, hi, lo, two=False, size=(1, 1)):
    """гнутая поверхность f(u, v), u и v от 0 до 1; лицо там, куда смотрит du x dv. hi, lo: число клеток; col: цвет или функция(i)"""
    e = 1e-3
    def nrm(u, v): return (f(min(u+e, 1), v) - f(max(u-e, 0), v)).cross(f(u, min(v+e, 1)) - f(u, max(v-e, 0))).normalized()
    G = lambda n, m: [[(i/n, j/m), ((i+1)/n, j/m), ((i+1)/n, (j+1)/m), (i/n, (j+1)/m)] for i in range(n) for j in range(m)]
    cells = G(*hi)
    if callable(col):
        by = {}
        for c in cells: by.setdefault(col((c[0][0] + c[1][0]) / 2, (c[0][1] + c[2][1]) / 2), []).append(c)
    else: by = {col: cells}
    for c, cs in by.items():
        g.solid(kind, c, [[f(*p) for p in q] for q in cs], 0)
    for q in G(*lo):
        P, N = [f(*p) for p in q], [nrm(*p) for p in q]; uv = [(p[0] * size[0], p[1] * size[1]) for p in q]
        g.quad(P, uv, N)
        if two: g.quad(P[::-1], uv[::-1], [-n for n in N[::-1]])  # изнанка с той же картинкой
def strips(models, pieces, out):
    """сетки из граней с полосами (trims.py): <модель>_T камень и дерево, <модель>_F плиты пола"""
    for name, ps in models.items():
        for kind in 'TF':
            V, F, UV, NR = [], [], [], []
            for n, m in ps:
                g = pieces[n]; M = m @ g.off.inverted(); it = M.to_3x3().inverted_safe().transposed(); flip = M.determinant() < 0
                for k, P, uv, nr in g.__dict__.get('tr', []):
                    if k != kind: continue
                    P = [M @ p for p in P]; no = (P[1]-P[0]).cross(P[2]-P[0]).normalized(); N = [(it @ q).normalized() for q in nr] if nr else [no]*len(P)
                    if flip: P, uv, N = P[::-1], uv[::-1], N[::-1] if nr else [-no]*len(P)
                    F.append(range(len(V), len(V)+len(P))); V += P; UV += uv; NR += N
            if not F: continue
            me = bpy.data.meshes.new(name + '_' + kind); me.from_pydata(V, [], [tuple(f) for f in F]); lay = me.uv_layers.new(name='UVMap')
            for i, u in enumerate(UV): lay.data[i].uv = u
            for p in me.polygons: p.use_smooth = True
            me.normals_split_custom_set(NR); o = bpy.data.objects.new(me.name, me); scene.collection.objects.link(o); bpy.context.view_layer.update(); select([o], o)
            bpy.ops.export_scene.gltf(filepath=os.path.join(out, me.name + '.glb'), use_selection=True); me.calc_loop_triangles(); print('DONE', me.name, 'треугольников', len(me.loop_triangles)); bpy.data.objects.remove(o)
DENSITY = {}  # деталь -> во сколько раз крупнее её место на общей картинке
def finish(name, out, tex, together, **k):
    for g in Group.all: q = DENSITY.get(g.name, 1); g.uv = [[(x*q, y*q) for x, y in u] for u in g.uv]
    strips(MODEL, PIECE, out)
    bake(name, out, tex, assemble=False, single=True, **k); assemble(MODEL, {k_: (g.low, g.off) for k_, g in PIECE.items()}, out, together)
