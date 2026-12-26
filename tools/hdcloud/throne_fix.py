"""Трон огра (модель Tripo): длинные носила, цвета светлее, игровой размер.

    python3 tools/hdcloud/throne_fix.py ИСХОДНИК.glb tron.blend ПАПКА      # ПАПКА/Boss_Throne/model.glb

Нужен bpy. Tripo укоротил носила до золотых муфт под рамой: муфты остаются, из них выходят новые жерди.
Начало координат на земле под серединой сиденья, перёд на -Y, единица = стад.
"""
import math, os, sys

import bpy
import numpy as np
from mathutils import Vector

WIDTH = 10.5  # размер исходника: по нему высота
SPREAD = 1.143  # шире под сидящего Стива: 12 по подлокотникам, между ними около 8
FRONT, BACK = 1.1, .84  # подлокотники вперёд, под конец трости; спинка ближе к его спине
ARMS = .8
TEXTURE = 2048
POLE_X, POLE_Z = .262, .112  # ось муфт в исходнике (ширина 1)
POLE_R, POLE_END = .36, 8.6  # стады


def brighten(im):
    im.scale(TEXTURE, TEXTURE)
    a = np.empty(len(im.pixels), np.float32)
    im.pixels.foreach_get(a)
    a = a.reshape(-1, 4)
    c = a[:, :3]
    grey = c.mean(1, keepdims=True)
    a[:, :3] = np.clip(1 - (1 - np.clip(grey + (c - grey) * 1.12, 0, 1)) ** 1.35, 0, 1)
    im.pixels.foreach_set(a.ravel())
    im.pack()
    return a.reshape(TEXTURE, TEXTURE, 4)[:, :, :3]


def patch(body, tex, want, colour, size):
    """Ровный кусочек раскраски нужного цвета: середина квадрата со стороной size (в долях)."""
    uv = body.data.uv_layers.active.data
    half, best = int(size * TEXTURE / 2), None
    for p in body.data.polygons:
        if not want(p):
            continue
        c = sum((uv[i].uv for i in p.loop_indices), Vector((0, 0))) / len(p.loop_indices)
        x, y = int(c.x % 1 * TEXTURE), int(c.y % 1 * TEXTURE)
        if min(x, y) < half or max(x, y) >= TEXTURE - half:
            continue
        q = tex[y - half:y + half, x - half:x + half].reshape(-1, 3)
        bad = q.std(0).sum() + np.abs(q.mean(0) - colour).sum()
        if best is None or bad < best[0]:
            best = (bad, (x / TEXTURE, y / TEXTURE), q.mean(0))
    print("кусочек", colour, "->", best)
    return best[1]


def pole(x, z, wood, gold, size):
    """Жердь вдоль Y: дерево, золотые обмотки у плеч носильщиков и круглые наконечники."""
    half, sides = [], 10
    # (расстояние от середины, радиус, цвет участка до следующего кольца)
    half = [(3.0, 1, wood), (5.2, 1, wood), (5.2, 1.18, gold), (5.5, 1.18, gold), (5.5, 1, wood),
            (7.7, 1, wood), (7.7, 1.25, gold), (7.95, 1.4, gold), (8.3, 1.35, gold), (POLE_END, .7, gold), (POLE_END + .05, .05, gold)]
    V, F, U = [], [], []
    for sgn in (-1, 1):
        base = len(V)
        for y, r, _ in half:
            for k in range(sides):
                a = 2 * math.pi * k / sides
                V.append((x + math.cos(a) * r * POLE_R, sgn * y, z + math.sin(a) * r * POLE_R))
        for i in range(len(half) - 1):
            c = half[i + 1][2] if half[i][0] == half[i + 1][0] else half[i][2]
            if i == 0 or half[i][2] is wood and half[i + 1][2] is wood:
                c = wood
            for k in range(sides):
                n = (k + 1) % sides
                q = [base + i * sides + k, base + i * sides + n, base + (i + 1) * sides + n, base + (i + 1) * sides + k]
                F.append(q[::-1] if sgn > 0 else q)
                u = [(k / sides, half[i][0] / 9), ((k + 1) / sides, half[i][0] / 9), ((k + 1) / sides, half[i + 1][0] / 9), (k / sides, half[i + 1][0] / 9)]
                u = [(c[0] + (s - .5) * size * .8, c[1] + (t - .5) * size * .8) for s, t in u]
                U += u[::-1] if sgn > 0 else u
    return V, F, U


def main(src, blend, folder):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src)
    body = next(o for o in bpy.data.objects if o.type == "MESH")
    bpy.context.view_layer.objects.active = body
    body.select_set(True)
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    for o in list(bpy.data.objects):
        if o != body:
            bpy.data.objects.remove(o)
    body.name = body.data.name = "Throne"
    P = np.array([v.co for v in body.data.vertices])
    lo, hi = P.min(0), P.max(0)
    k = WIDTH / (hi[0] - lo[0])
    mid = Vector(((lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2, lo[2]))
    for v in body.data.vertices:
        x, y, z = (v.co - mid) * k
        x, y = x * SPREAD, y * (FRONT if y < 0 else BACK)
        # подлокотник над рамой вытянут вперёд, чтобы свободная ладонь легла на него
        arm = min(1, max(0, (abs(x) - 3.3) / .6)) * min(1, max(0, (z - 2.2) / .8)) * min(1, max(0, (1 - y) / 2))
        v.co = (x, y - ARMS * arm, z)

    mat = body.data.materials[0]
    tree = mat.node_tree
    bsdf = next(n for n in tree.nodes if n.type == "BSDF_PRINCIPLED")
    node = bsdf.inputs["Base Color"].links[0].from_node
    while node.type != "TEX_IMAGE":
        node = next(i for i in node.inputs if i.links).links[0].from_node
    im = node.image
    tex = brighten(im)
    for name in ("Metallic", "Roughness", "Normal"):
        for link in list(bsdf.inputs[name].links):
            tree.links.remove(link)
    bsdf.inputs["Metallic"].default_value, bsdf.inputs["Roughness"].default_value = 0, .7
    for i in list(bpy.data.images):
        if i != im:
            bpy.data.images.remove(i)

    size = .022
    wood = patch(body, tex, lambda p: p.normal.y > .8 and 3 < p.center.z < 6 and abs(p.center.x) < 3.4, (.42, .2, .12), size)
    gold = patch(body, tex, lambda p: p.center.z < 6.5, (.9, .66, .25), size)
    V, F, U = [], [], []
    for x in (-POLE_X, POLE_X):
        v, f, u = pole(x * WIDTH * SPREAD, POLE_Z * WIDTH, wood, gold, size)
        F += [[i + len(V) for i in q] for q in f]
        V += v
        U += u
    me = bpy.data.meshes.new("Poles")
    me.from_pydata(V, [], F)
    me.uv_layers.new(name=body.data.uv_layers.active.name).data.foreach_set("uv", np.array(U, np.float32).ravel())
    me.materials.append(mat)
    poles = bpy.data.objects.new("Poles", me)
    bpy.context.scene.collection.objects.link(poles)
    poles.select_set(True)
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.join()
    for p in body.data.polygons:
        p.use_smooth = True
    os.makedirs(os.path.join(folder, "Boss_Throne"), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(blend))
    bpy.ops.export_scene.gltf(filepath=os.path.join(folder, "Boss_Throne", "model.glb"), export_format="GLB", export_animations=False,
                              export_image_format="JPEG", export_jpeg_quality=92)
    print("треугольников", sum(len(p.vertices) - 2 for p in body.data.polygons), "размер", tuple(round(v, 2) for v in body.dimensions))


if __name__ == "__main__":
    main(*sys.argv[1:4])
