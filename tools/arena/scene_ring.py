"""Кадр галереи: python scene_ring.py <папка моделей> <картинка> [ширина] [проб] [galereya|kletka|lozha]"""
from scenekit import *
D, OUT = sys.argv[1], sys.argv[2]; W = int(sys.argv[3]) if len(sys.argv) > 3 else 960; N = int(sys.argv[4]) if len(sys.argv) > 4 else 32; KIND = sys.argv[5] if len(sys.argv) > 5 else 'galereya'
FIRE = (1, .68, .40)
for f in ('/hy/_hypo.glb', '/pr/_props.glb', '/ri/_ring.glb'): lib(D + f)
fm = flame(); LIB['Flame'].data.materials.clear(); LIB['Flame'].data.materials.append(fm); GT = emis('word', (1, .66, .26), .9); WHITE = emis('white', (1, .92, .78), .55)
def word(s, m, size, mt=GT):
    c = bpy.data.curves.new('t', 'FONT'); c.body = s; c.align_x = 'CENTER'; c.align_y = 'CENTER'; c.size = size; o = bpy.data.objects.new('t', c); sc.collection.objects.link(o); o.matrix_world = m @ RZ(180) @ RX(90); c.materials.append(mt)
R10 = ('I', 'II', 'III', 'IV', 'V', 'VI', 'VII', 'VIII', 'IX', 'X')
exec(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'ring_props.py')).read())
def cell(i, S):
    word(f'{R10[i-1]} · {NAMES10[i-1]}', S @ T(0, 85.46, 16.72), 1.05)
    put('Plaque', S @ T(12.6, 84.2, 5.6) @ SC(.78, 1, 2.0)); word('Лучшее время\n2:14' if i % 3 else 'Не пройден', S @ T(12.6, 84.52, 5.7), .85, WHITE)
    light('AREA', S @ Vector((0, 75.5, 22.5)), 5200, (1, .88, .66), 10, to=S @ Vector((0, 75.5, 0)))  # дневной свет из люка
ring(range(2, 9), name=cell)
gol = '/mnt/project-files/hdcloud/creeps-v2/Creep_Golem/model.glb'
def beast(path, m, h):
    os_ = [o for o in load(path)]; bpy.context.view_layer.update(); ms = [o for o in os_ if o.type == 'MESH']; P = [o.matrix_world @ Vector(c) for o in ms for c in o.bound_box]; lo, hi = (Vector([f(p[k] for p in P) for k in range(3)]) for f in (min, max)); s = h/(hi.z - lo.z)
    for o in os_:
        if o.parent is None: o.matrix_world = m @ SC(s) @ T(-(lo.x+hi.x)/2, -(lo.y+hi.y)/2, -lo.z) @ o.matrix_world
beast(gol, seg(5) @ T(0, 62) @ RZ(180), 11)
world((.20, .25, .42), .55)
if KIND == 'galereya':
    fog((-104, -104, -1), (104, 104, 21), .0011); S = seg(4.05); a, b = S @ Vector((-13.5, 95.8, 7.0)), seg(5.0) @ Vector((1.5, 86, 7.6)); shot(OUT, a, b, 82, W, W*9//16, N, exposure=.3)
else: S = seg(5); shot(OUT, S @ Vector((3.2, 97.4, 6.6)), S @ Vector((0, 72, 7.6)), 70, W, W*9//16, N, exposure=.3)
