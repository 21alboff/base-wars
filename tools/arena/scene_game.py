"""Арена глазами игры: детали ровно там, где их ставит код, свет приблизительный.
  python3 tests/preview/render.py trials@hd ПАПКА > детали.txt
  python scene_game.py детали.txt <папка для загрузки> <папка моделей> <картинка> <вид> [ширина] [проб]
Виды: VIEWS или hall@x,y,z:x,y,z:угол (arena@...) в осях Roblox от середины арены: глаз, цель, угол обзора."""
from scenekit import *
TXT, UP, D, OUT, VIEW = sys.argv[1:6]; W = int(sys.argv[6]) if len(sys.argv) > 6 else 1200; N = int(sys.argv[7]) if len(sys.argv) > 7 else 12
VIEWS = {'zal': ('hall', (3, 7, -66), (-14, 7, -122), 85), 'zal2': ('hall', (30, 7, -118), (-40, 6, -70), 85), 'prohod': ('hall', (40, 7, -86), (60, 8, -70), 85), 'galereya': ('hall', (95.5, 7, 2), (80, 7.5, 42), 82), 'kletka': ('hall', (-97, 7, 10), (-70, 7, 4), 75), 'vorota': ('arena', (-9, 7.2, -36), (1.6, 20.5, 47), 70), 'lozha': ('arena', (10, 9, 22), (-2, 20, -56), 62), 'podyom': ('arena', (0, 12, -34), (0, 4, 10), 70), 'ogr': ('hall', (-30, 7, -98), (-52, 6, -102), 75)}
tag, eye, aim, fov = VIEWS[VIEW] if VIEW in VIEWS else (VIEW.split('@')[0],) + tuple(tuple(map(float, q.split(','))) for q in VIEW.split('@')[1].split(':')[:2]) + (float(VIEW.split(':')[2]),)
SK = {'ArenaStoneSkin': 'sh/Stone', 'ArenaMarbleSkin': 'sh/Marble', 'ArenaFlagsSkin': 'sh/Flags', 'HypogeumSkin': 'hy/Hypo', 'ArenaRingSkin': 'ri/Ring', 'ArenaSkin': 'co/Arena', 'ArenaPropsSkin': 'pr/Props', 'ArenaGoodsSkin': 'pb/Goods', 'ArenaPeopleSkin': 'pe/People', 'ArenaSmithSkin': 'og/OgreSmith', 'ArenaStatueSkin': 'st/Statue', 'ArenaDummySkin': 'st/Dummy'}
import re
SHAPE = {m[0]: m[1] for m in re.findall(r'\["(\w+)"\].*?skin = "(\w+)"', open(os.path.join(os.path.dirname(os.path.abspath(__file__)), '../../src/shared/ArenaShapes.lua')).read())}
C = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))  # оси Roblox -> Blender
base = (0, 40, 1500) if tag == 'hall' else (0, 110, 1500); mats, lib_ = {}, {}
PROBA = '/mnt/project-files/blender-proba/'
CITY = {'Lobby_CastleWall': ('zamok/', 'zamok/Castle'), 'Lobby_Keep': ('zamok/', 'zamok/Castle'), 'Lobby_Cathedral': ('gorod/', 'gorod/Temple'), 'Lobby_WallTower': ('', None), 'Lobby_BellTower': ('zamok/', None)}
def material(key, col, neon, tex):
    k = (key, col, neon)
    if k in mats: return mats[k]
    m = bpy.data.materials.new('m'); m.use_nodes = True; nt = m.node_tree; b = nt.nodes['Principled BSDF']; b.inputs['Roughness'].default_value = .85; c = tuple(x**2.2 for x in col) + (1,)
    if neon: b.inputs['Base Color'].default_value = c; b.inputs['Emission Color'].default_value = c; b.inputs['Emission Strength'].default_value = 2.2
    elif tex:
        t = nt.nodes.new('ShaderNodeTexImage'); t.image = bpy.data.images.load(tex + '_color.png', check_existing=True); mx = nt.nodes.new('ShaderNodeMix'); mx.data_type = 'RGBA'; mx.blend_type = 'MULTIPLY'; mx.inputs[0].default_value = 1; nt.links.new(t.outputs[0], mx.inputs[6]); mx.inputs[7].default_value = c; nt.links.new(mx.outputs[2], b.inputs['Base Color'])
        q = nt.nodes.new('ShaderNodeTexImage'); q.image = bpy.data.images.load(tex + '_normal.png', check_existing=True); q.image.colorspace_settings.name = 'Non-Color'; n = nt.nodes.new('ShaderNodeNormalMap'); nt.links.new(q.outputs[0], n.inputs[1]); nt.links.new(n.outputs[0], b.inputs['Normal'])
    else: b.inputs['Base Color'].default_value = c
    mats[k] = m; return m
def mesh(name):
    """сетка, приведённая к единичному габариту в осях Roblox"""
    if name in lib_: return lib_[name]
    city = name.startswith('Lobby_'); d, tex = CITY.get(name, ('doma/', 'doma/Houses')) if city else ('', None); path = PROBA + d + name + '.glb' if city else f'{UP}/{name}/model.glb'
    os_ = [o for o in load(path) if o.type == 'MESH' and not o.name.startswith('Icosphere')]; bpy.context.view_layer.update(); V, F, uv, mi = [], [], [], None
    o = os_[0]; me = o.data.copy(); me.transform(C.inverted() @ o.matrix_world); lo, hi = ([f(v.co[i] for v in me.vertices) for i in range(3)] for f in (min, max)); me.transform(Matrix.Diagonal([1/max(b-a, .05) for a, b in zip(lo, hi)] + [1]) @ Matrix.Translation([-(a+b)/2 for a, b in zip(lo, hi)]))
    own = o.data.materials[0] if city and not tex and o.data.materials else None
    for x in os_: x.hide_render = True
    lib_[name] = (me, (PROBA + tex) if tex else f'{D}/{SK[SHAPE[name]]}' if name in SHAPE else None, own); return lib_[name]
bpy.ops.mesh.primitive_cube_add(size=1); cube = bpy.context.object.data; bpy.data.objects.remove(bpy.context.object); bpy.ops.mesh.primitive_cylinder_add(radius=.5, depth=1, rotation=(0, math.pi/2, 0)); bpy.ops.object.transform_apply(); cyl = bpy.context.object.data; bpy.data.objects.remove(bpy.context.object); bpy.ops.mesh.primitive_uv_sphere_add(radius=.5); ball = bpy.context.object.data; bpy.data.objects.remove(bpy.context.object)
n = 0; seen = {}
for l in open(TXT):
    q = l.strip().split('|')
    if q[0] == '-- деталь' and q[1] == tag:
        kind, name = q[2], q[3]; f = lambda s: [float(x) for x in s.split(',')]; p, r, s, c = f(q[4]), f(q[5]), f(q[6]), tuple(f(q[7])); neon = 'Neon' in q[8]; own = None
        M = Matrix((r[0:3] + [p[0]-base[0]], r[3:6] + [p[1]-base[1]], r[6:9] + [p[2]-base[2]], [0, 0, 0, 1])) @ Matrix.Diagonal(s + [1])
        if 'PartType' in kind: me, tex = ball if 'Ball' in kind else cyl if 'Cylinder' in kind else cube, (f'{D}/co/Sand' if 0 else None)
        elif not (kind.startswith('Lobby_') or os.path.exists(f'{UP}/{kind}/model.glb')): continue
        else: me, tex, own = mesh(kind)
        key = (me.name, c, neon)
        if key not in seen: x = me.copy(); x.materials.clear(); x.materials.append(own or material(tex, c, neon, tex)); seen[key] = x
        o = bpy.data.objects.new('p', seen[key]); sc.collection.objects.link(o); o.matrix_world = C @ M; n += 1
        if kind.startswith('Lobby_'): o.visible_shadow = False
    elif q[0] == '-- свет' and q[1] == tag:
        p, c = [float(x) for x in q[3].split(',')], [float(x)**2.2 for x in q[4].split(',')]; light('POINT', C @ Vector([a-b for a, b in zip(p, base)]) + Vector((0, 0, .4)), 60*float(q[6])*float(q[5]), c, .5).data.use_shadow = False
print('деталей', n)
if tag == 'hall': world((.42, .36, .34), 1.6)
else: world((.42, .60, .95), .9); su = light('SUN', (0, 0, 0), 4.6, (1, .84, .60)); su.data.angle = .012; su.rotation_euler = Vector((-.62, -.55, -.62)).to_track_quat('-Z', 'Y').to_euler()
shot(OUT, C @ Vector(eye), C @ Vector(aim), fov, W, W*9//16, N, exposure=.25)
