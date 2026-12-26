"""Крысолюд-носильщик трона огра (модель Tripo): скелет и веса в Blender.

    python3 tools/hdcloud/porter_rig.py ИСХОДНИК.glb krysolyud.blend ПАПКА      # ПАПКА/Boss_Porter/model.glb

Нужен bpy. Модель смотрит на -Y, верх +Z, рост 1; в игре рост задаёт HEIGHT. Движения — porter_motion.py.
"""
import os, sys

import bpy
import numpy as np
from mathutils import Vector

HEIGHT = 5.0  # стадов
TEXTURE = 2048
# Кость: (начало, конец, старшая). Левые (x > 0), правые отражаются
MID = {
    "Hips": ((0, .02, .41), (0, .02, .50), None),
    "Spine": ((0, .02, .50), (0, .025, .62), "Hips"),
    "Chest": ((0, .025, .62), (0, -.03, .765), "Spine"),
    "Neck": ((0, -.03, .765), (0, -.10, .815), "Chest"),
    "Head": ((0, -.10, .815), (0, -.34, .80), "Neck"),
    "Tail1": ((0, .11, .35), (0, .17, .235), "Hips"),
    "Tail2": ((0, .17, .235), (0, .27, .195), "Tail1"),
    "Tail3": ((0, .27, .195), (0, .345, .27), "Tail2"),
    "Tail4": ((0, .345, .27), (0, .32, .45), "Tail3"),
}
SIDE = {
    "Ear": ((.075, -.08, .885), (.125, -.075, .93), "Head"),
    "Clav": ((.05, -.01, .755), (.165, .02, .765), "Chest"),
    "UpArm": ((.165, .02, .755), (.285, -.01, .605), "Clav"),
    "LoArm": ((.285, -.01, .605), (.345, -.07, .51), "UpArm"),
    "Hand": ((.345, -.07, .51), (.36, -.095, .42), "LoArm"),
    "Fingers": ((.36, -.095, .42), (.355, -.10, .335), "Hand"),
    "Thigh": ((.105, .01, .41), (.16, -.05, .225), "Hips"),
    "Shin": ((.16, -.05, .225), (.145, .06, .135), "Thigh"),
    "Foot": ((.145, .06, .135), (.185, -.065, .03), "Shin"),
    "Toe": ((.185, -.065, .03), (.21, -.17, .012), "Foot"),
}


def bones():
    out = dict(MID)
    for n, (a, b, up) in SIDE.items():
        for s, lr in ((1, "L"), (-1, "R")):
            out[n + lr] = ((s * a[0], *a[1:]), (s * b[0], *b[1:]), up + lr if up in SIDE else up)
    return out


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
    body.name = body.data.name = "Porter"
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.remove_doubles(threshold=1e-5)  # швы развёртки Blender хранит в углах, вершины сливаем
    bpy.ops.object.mode_set(mode="OBJECT")
    for p in body.data.polygons:
        p.use_smooth = True

    # раскраска: Tripo темнее остальных моделей игры
    mat = body.data.materials[0]
    tree = mat.node_tree
    bsdf = next(n for n in tree.nodes if n.type == "BSDF_PRINCIPLED")
    node = bsdf.inputs["Base Color"].links[0].from_node
    while node.type != "TEX_IMAGE":
        node = next(i for i in node.inputs if i.links).links[0].from_node
    im = node.image
    im.scale(TEXTURE, TEXTURE)
    a = np.empty(len(im.pixels), np.float32)
    im.pixels.foreach_get(a)
    a = a.reshape(-1, 4)
    c = a[:, :3]
    grey = c.mean(1, keepdims=True)
    a[:, :3] = np.clip(1 - (1 - np.clip(grey + (c - grey) * 1.12, 0, 1)) ** 1.3, 0, 1)
    im.pixels.foreach_set(a.ravel())
    im.pack()
    for name in ("Metallic", "Roughness", "Normal"):
        for link in list(bsdf.inputs[name].links):
            tree.links.remove(link)
    bsdf.inputs["Metallic"].default_value, bsdf.inputs["Roughness"].default_value = 0, .8
    for i in list(bpy.data.images):
        if i != im:
            bpy.data.images.remove(i)

    arm = bpy.data.objects.new("Rig", bpy.data.armatures.new("Rig"))
    bpy.context.scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    for n, (h, t, up) in bones().items():
        b = arm.data.edit_bones.new(n)
        b.head, b.tail = Vector(h), Vector(t)
        if up:
            b.parent = arm.data.edit_bones[up]
    bpy.ops.object.mode_set(mode="OBJECT")
    bpy.ops.object.select_all(action="DESELECT")
    body.select_set(True)
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")
    clean(body)
    os.makedirs(os.path.join(folder, "Boss_Porter"), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(blend))
    bpy.ops.export_scene.gltf(filepath=os.path.join(folder, "Boss_Porter", "model.glb"), export_format="GLB", export_animations=False,
                              export_image_format="JPEG", export_jpeg_quality=92, export_influence_nb=4)
    print("костей %d, вершин %d, треугольников %d" % (len(arm.data.bones), len(body.data.vertices), sum(len(p.vertices) - 2 for p in body.data.polygons)))


def clean(body):
    """Голова с усами и колпаком твёрдая, рука не тянет жилет, у вершины не больше четырёх костей."""
    names = [g.name for g in body.vertex_groups]
    W = np.zeros((len(body.data.vertices), len(names)), np.float32)
    for v in body.data.vertices:
        for g in v.groups:
            W[v.index, g.group] = g.weight
    P = np.array([v.co for v in body.data.vertices])
    x, y, z = np.abs(P[:, 0]), P[:, 1], P[:, 2]
    ix = {n: i for i, n in enumerate(names)}
    ears = np.maximum(W[:, ix["EarL"]], W[:, ix["EarR"]])
    step = lambda a, b, t: (lambda k: k * k * (3 - 2 * k))(np.clip((t - a) / (b - a), 0, 1))
    head = step(-.13, -.17, y) * step(.68, .70, z)  # морда, усы, зубы
    head = np.maximum(head, step(.86, .885, z) * (1 - step(.06, .1, x) * (y > -.12)))  # макушка и колпак
    head = np.maximum(head * (ears < .5), 0)
    for n, i in ix.items():
        W[:, i] *= 1 - head
    W[:, ix["Head"]] += head
    # сидящие в воздухе вершины без веса
    lost = W.sum(1) < 1e-4
    if lost.any():
        from scipy.spatial import cKDTree
        W[lost] = W[~lost][cKDTree(P[~lost]).query(P[lost])[1]]
        print("вершин без веса:", lost.sum())
    keep = np.argsort(-W, 1)[:, :4]
    full = np.zeros_like(W)
    np.put_along_axis(full, keep, np.take_along_axis(W, keep, 1), 1)
    full /= full.sum(1, keepdims=True)
    for i, g in enumerate(body.vertex_groups):
        g.remove(range(len(P)))
        for v in np.flatnonzero(full[:, i] > .004):
            g.add([int(v)], float(full[v, i]), "REPLACE")


if __name__ == "__main__":
    main(*sys.argv[1:4])
