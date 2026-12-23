"""Модель крупно на нейтральном фоне: python shot_model.py <файл.glb> <картинка> <имя,имя> [ширина] [проб] [бронза 0/1]"""
from scenekit import *
F, OUT = sys.argv[1], sys.argv[2]; names = sys.argv[3].split(','); W = int(sys.argv[4]) if len(sys.argv) > 4 else 1200; N = int(sys.argv[5]) if len(sys.argv) > 5 else 32
lib(F)
if len(sys.argv) > 6 and sys.argv[6] == '1': bronze(names[0])
TINT = {'DummyTint': (190, 44, 38)}
for i, a in enumerate((18, -38)):
    for n in names: put(n, T(-3.1 + 6.2*i) @ RZ(180 + a), TINT.get(n))
bpy.ops.mesh.primitive_plane_add(size=400); m = bpy.data.materials.new('g'); m.use_nodes = True; m.node_tree.nodes['Principled BSDF'].inputs[0].default_value = (.16, .10, .075, 1); m.node_tree.nodes['Principled BSDF'].inputs['Roughness'].default_value = .9; bpy.context.object.data.materials.append(m)
world((.30, .34, .46), .7); light('AREA', (-9, -13, 15), 4200, (1, .84, .62), 5, to=(0, 0, 5)); light('AREA', (12, 8, 12), 3800, (.55, .70, 1), 5, to=(0, 0, 6)); light('AREA', (8, -14, 5), 700, (1, .75, .5), 6, to=(0, 0, 5))
shot(OUT, (0, -26, 7.0), (0, 0, 5.35), 31, W, W*4//5, N)
