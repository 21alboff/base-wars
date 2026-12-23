"""Готовит модели арены к загрузке: python shapes.py <папка моделей> <папка для загрузки>
Каждая сетка становится <папка>/Arena_Имя/model.glb без картинок. Пишет src/shared/ArenaShapes.lua (габарит, центр и общая
картинка каждой) и tools/hdcloud/arena.json. Зрители, глашатай и трубачи сохраняются застывшими в позе, рука глашатая отдельно."""
from scenekit import *
import json, shutil, glob
D, OUT = sys.argv[1], sys.argv[2]; ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..'))
SKIN = {'hy': 'HypogeumSkin', 'ri': 'ArenaRingSkin', 'co': 'ArenaSkin', 'pr': 'ArenaPropsSkin', 'pb': 'ArenaGoodsSkin', 'pe': 'ArenaPeopleSkin', 'og': 'ArenaSmithSkin'}
SKIP = ('pr/Weapon_', 'pr/Dummy', 'pr/Statue', 'pr/Flame', 'pe/', 'co/Arena_Pennant')  # старые варианты, огонь без картинки, люди в позах ниже
rows = {}
def asset(n): return n if n.startswith('Arena_') else 'Arena_' + n
def note(n, skin, lo, hi, joint=None, extra=None):
    f = lambda v: (v[0], v[2], -v[1]); a, b = f(lo), f(hi); size = [max(abs(a[i]-b[i]), .05) for i in range(3)]; c = [(a[i]+b[i])/2 for i in range(3)]
    rows[asset(n)] = dict(skin=skin, size=size, center=c, joint=f(joint) if joint else None)
def skin_of(k, n):
    """общая картинка: _T камень и дерево на повторяющихся полосах (trims.py), _F плиты пола"""
    if n.endswith('_F'): return 'ArenaFlagsSkin'
    if n.endswith('_T'): return 'ArenaMarbleSkin' if k == 'co' or n.startswith('Arena_Imperial') else 'ArenaStoneSkin'
    return SKIN.get(k) or ('ArenaStatueSkin' if n == 'Statue' else 'ArenaDummySkin')
def box(obs): P = [o.matrix_world @ v.co for o in obs for v in o.data.vertices]; return [min(p[i] for p in P) for i in range(3)], [max(p[i] for p in P) for i in range(3)]
def folder(n): d = os.path.join(OUT, asset(n)); os.makedirs(d, exist_ok=True); return os.path.join(d, 'model.glb')
def export(n, me, skin, joint=None):
    """сетка в мировых координатах без материалов"""
    me.materials.clear(); o = bpy.data.objects.new(asset(n), me); sc.collection.objects.link(o); bpy.ops.object.select_all(action='DESELECT'); o.select_set(True); bpy.context.view_layer.objects.active = o; bpy.context.view_layer.update()
    note(n, skin, *box([o]), joint); bpy.ops.export_scene.gltf(filepath=folder(n), use_selection=True, export_animations=False); me.calc_loop_triangles(); print('DONE', asset(n), len(me.loop_triangles)); bpy.data.objects.remove(o)
def drop(os_):
    for o in list(os_): bpy.data.objects.remove(o)
files = [(k, f) for k in SKIN for f in sorted(glob.glob(f'{D}/{k}/[A-Z]*.glb'))] + [('st', f) for f in sorted(glob.glob(f'{D}/st/[A-Z]*.glb'))]
for k, f in files:
    n = os.path.basename(f)[:-4]
    if any(f'{k}/{n}'.startswith(s) for s in SKIP): continue
    os_ = load(f); bpy.context.view_layer.update(); note(n, skin_of(k, n), *box([o for o in os_ if o.type == 'MESH' and not o.name.startswith('Icosphere')])); drop(os_); shutil.copy(f, folder(n))
# цепь платформы: четыре звена подряд одной сеткой
import bmesh
ch = [o for o in load(f'{D}/pr/Chain.glb') if o.type == 'MESH' and not o.name.startswith('Icosphere')][0]; bpy.context.view_layer.update(); bm = bmesh.new()
for k in range(4): m_ = ch.data.copy(); m_.transform(T(0, 0, -3.75*k) @ RZ(90*(k % 2)) @ ch.matrix_world); bm.from_mesh(m_)
me = bpy.data.meshes.new('cl'); bm.to_mesh(me); bm.free(); export('ChainLong', me, 'ArenaPropsSkin')
# огонь и окна светятся сами, картинка им не нужна
fl = [o for o in load(f'{D}/pr/Flame.glb') if o.type == 'MESH'][0]; bpy.context.view_layer.update(); me = fl.data.copy(); me.transform(fl.matrix_world); export('Flame', me, None)
def solid(n, polys): V, F = [], []; [(F.append(range(len(V), len(V) + len(p))), V.extend(p)) for p in polys]; me = bpy.data.meshes.new(n); me.from_pydata(V, [], [tuple(f) for f in F]); me.update(); export(n, me, None)
arch = [(-2.55, .04, 14.25)] + [(-2.55*math.cos(math.pi*i/10), .04, 16.2 + 2.05*math.sin(math.pi*i/10)) for i in range(11)] + [(2.55, .04, 14.25)]
solid('Pane', [arch[::-1]]); bar = lambda x0, x1, z0, z1: [(x1, .14, z0), (x0, .14, z0), (x0, .14, z1), (x1, .14, z1)]
solid('PaneBars', [bar(x - .1, x + .1, 14.25, 16.2 + 2.05*math.sqrt(1 - (x/2.55)**2) + .05) for x in (-1.7, -.85, 0, .85, 1.7)] + [bar(-2.5, 2.5, z - .1, z + .1) for z in (15.4, 16.7)])
# люди: кость -> повороты, как в scene_arena.py
def person(src, n, poses, scale=1, split=None):
    arm, ms = figure(f'{D}/pe/_{src}_full.glb', SC(scale), poses); o = ms[0]; dg = bpy.context.evaluated_depsgraph_get(); me = bpy.data.meshes.new_from_object(o.evaluated_get(dg)); me.transform(o.matrix_world); j = None
    if split:
        ids = {g.index for g in o.vertex_groups if g.name in split}; own = {v.index for v in o.data.vertices if sum(g.weight for g in v.groups if g.group in ids) > .5}; j = tuple(arm.matrix_world @ arm.pose.bones[split[0]].matrix.translation)
        import bmesh
        for name, keep in ((n, False), (n + 'Arm', True)):
            bm = bmesh.new(); bm.from_mesh(me); bm.verts.ensure_lookup_table(); bmesh.ops.delete(bm, geom=[f for f in bm.faces if (sum(v.index in own for v in f.verts) > len(f.verts)/2) != keep], context='FACES'); m2 = me.copy(); bm.to_mesh(m2); bm.free(); export(name, m2, 'ArenaPeopleSkin', j if keep else None)
    else: export(n, me, 'ArenaPeopleSkin')
    drop(ms + [arm])
UP = ({'RightArm': (165, 0, -14), 'LeftArm': (168, 0, 12), 'RightForeArm': (8, 0, 0), 'Head': (6, 0, 0)}, {'RightArm': (150, 0, -8), 'RightForeArm': (30, 0, 0), 'LeftArm': (30, 0, 6), 'LeftForeArm': (70, 0, -20)})
CLAP = {'RightArm': (52, 0, 6), 'RightForeArm': (62, 0, 34), 'LeftArm': (52, 0, -6), 'LeftForeArm': (62, 0, -34)}
CALM = {'RightArm': (14, 0, 0), 'RightForeArm': (38, 0, 30), 'LeftArm': (12, 0, 0), 'LeftForeArm': (34, 0, -30)}
for i in range(1, 9): person(f'Crowd_{i}', f'Crowd_{i}_Up', UP[i % 2], .91); person(f'Crowd_{i}', f'Crowd_{i}', CLAP if i % 3 == 0 else CALM, .91)
person('Herald', 'Herald', {'LeftArm': (40, 0, 6), 'LeftForeArm': (66, 0, -24), 'Head': (6, 0, 0)}, 1.12, ('RightArm', 'RightForeArm', 'RightHand'))
person('Herald', 'Emperor', {'LeftArm': (26, 0, 4), 'LeftForeArm': (58, 0, -40), 'RightArm': (96, 0, 10), 'RightForeArm': (24, 0, 10)}, 1.08)
person('Trumpeter', 'Trumpeter', {'RightArm': (112, 0, 16), 'RightForeArm': (34, 0, 22), 'LeftArm': (28, 0, 4), 'LeftForeArm': (74, 0, -46)}, 1.08)
# Облегчение: на вид то же, треугольников вдвое-втрое меньше. Огней в зале 78, цепей 40, манекенов 12; дальние статуи
# на трибунах арены берут StatueFar. Ниже этих долей форма уже ломается (у статуи пропадает меч, у цепи рвутся звенья)
def lighter(src, dst, ratio, skin):
    drop(o for o in list(bpy.data.objects)); os_ = load(folder(src)); o = [o for o in os_ if o.type == 'MESH' and not o.name.startswith('Icosphere')][0]; bpy.context.view_layer.update()
    me = o.data.copy(); me.transform(o.matrix_world); drop(os_); q = bpy.data.objects.new('light', me); sc.collection.objects.link(q); bpy.ops.object.select_all(action='DESELECT'); q.select_set(True); bpy.context.view_layer.objects.active = q
    bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.mesh.remove_doubles(threshold=1e-5, use_sharp_edge_from_normals=True); bpy.ops.object.mode_set(mode='OBJECT')
    m = q.modifiers.new('d', 'DECIMATE'); m.ratio = ratio; bpy.ops.object.modifier_apply(modifier='d'); me = q.data.copy(); bpy.data.objects.remove(q); export(dst, me, skin)
for a_, b_, r_ in (('Flame', 'Flame', .3), ('ChainLong', 'ChainLong', .62), ('Dummy', 'Dummy', .5), ('DummyTint', 'DummyTint', .5), ('Statue', 'StatueFar', .42)): lighter(a_, b_, r_, rows[asset(a_)]['skin'])
v3 = lambda v: '{ %.3f, %.3f, %.3f }' % tuple(x + 0. for x in v)
with open(os.path.join(ROOT, 'src/shared/ArenaShapes.lua'), 'w') as f:
    f.write('-- ModuleScript "ArenaShapes" -> ReplicatedStorage.Shared\n-- Сетки арены и подземелья: габарит, его центр от нуля модели (перед в -Z) в стадах и общая картинка (ServerStorage).\n-- joint — плечо руки глашатая. Файл пишет tools/arena/shapes.py, расставляет сетки Server.Trials.ArenaHD.\nreturn {\n')
    for n, r in sorted(rows.items()): f.write('\t["%s"] = { size = %s, center = %s%s%s },\n' % (n, v3(r['size']), v3(r['center']), ', skin = "%s"' % r['skin'] if r['skin'] else '', ', joint = ' + v3(r['joint']) if r['joint'] else ''))
    f.write('}\n')
json.dump({'comment': 'Арена гладиаторов и подземелье под ней: слеплены скриптами tools/arena, без Meshy и кредитов. Картинки общие, см. ArenaShapes.lua. Подготовка: tools/arena/shapes.py, загрузка: hdcloud.py upload tools/hdcloud/arena.json --out ПАПКА', 'items': [{'name': n, 'yaw': 180} for n in sorted(rows)]}, open(os.path.join(ROOT, 'tools/hdcloud/arena.json'), 'w'), ensure_ascii=False, indent=1)
print('моделей', len(rows))
