"""Модели для «Могильного пламени»: костяная рука в трёх позах, призрак и череп.

    python3 tools/effects/fx_models.py ПАПКА_С_GLB ПАПКА

ПАПКА_С_GLB — облегчённые модели Tripo (ruka, prizrak, cherep, prep_models.py). Рука сжимается сменой поз: скелет ей не нужен.
Основание руки в нуле, пальцы гнутся вперёд; призрак и череп смотрят вперёд, середина в нуле. Высота каждой модели 1.
Кладёт ПАПКА/Fx_Имя/model.glb и пишет габариты в src/shared/FxShapes.lua.
"""
import os
import re
import sys

import bpy
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
SHAPES = os.path.join(HERE, "../../src/shared/FxShapes.lua")
LIN = lambda v: np.array([((c / 255 + .055) / 1.055) ** 2.4 for c in ((v >> 16) & 255, (v >> 8) & 255, v & 255)])
GREEN = (0x001A10, 0x006A3C, 0x18E07A, 0x9DFFC0, 0xF2FFF4)


def smooth(a, b, x):
    k = np.clip((x - a) / (b - a), 0, 1)
    return k * k * (3 - 2 * k)


def turn(p, c, a):
    q = p - c
    s, k = np.sin(a), np.cos(a)
    return c + np.stack([q[:, 0] * k + q[:, 1] * s, -q[:, 0] * s + q[:, 1] * k], 1)


def bend(P, b):  # запястье и пальцы, как в ролике
    k1 = smooth(-.06, .12, P[:, 0] + .4 * P[:, 1])
    k2 = smooth(.12, .3, P[:, 0])
    c1, c2 = np.array([-.05, .12]), np.array([.17, .42])
    q = turn(P[:, :2], c1, b * .55 * k1)
    c2 = turn(c2[None], c1, np.array([b * .55]))
    return np.concatenate([turn(q, c2, b * .8 * k2), P[:, 2:]], 1)


def load(path, tris):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=path)
    o = [x for x in bpy.data.objects if x.type == "MESH"][0]
    bpy.context.view_layer.objects.active = o
    o.select_set(True)
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    m = o.modifiers.new("d", "DECIMATE")
    m.ratio = min(1, tris / len(o.data.polygons))
    bpy.ops.object.modifier_apply(modifier="d")
    return o


def points(o, new=None):
    n = len(o.data.vertices)
    if new is None:
        a = np.empty(n * 3)
        o.data.vertices.foreach_get("co", a)
        a = a.reshape(-1, 3)
        return np.stack([a[:, 0], a[:, 2], -a[:, 1]], 1)  # оси glTF: Y вверх
    o.data.vertices.foreach_set("co", np.stack([new[:, 0], -new[:, 2], new[:, 1]], 1).ravel())
    o.data.update()


def picture(o, paint, size):
    """Оставляет одну цветную картинку, перекрашенную paint(rgb в линейном цвете)"""
    mat = o.data.materials[0]
    nodes = mat.node_tree.nodes
    bsdf = next(n for n in nodes if n.type == "BSDF_PRINCIPLED")
    img = bsdf.inputs["Base Color"].links[0].from_node.image
    img.scale(size, size)
    a = np.empty(size * size * 4, np.float32)
    img.pixels.foreach_get(a)
    a = a.reshape(-1, 4)
    c = np.where(a[:, :3] <= .04045, a[:, :3] / 12.92, ((a[:, :3] + .055) / 1.055) ** 2.4)
    c = np.clip(paint(c), 0, 1)
    a[:, :3] = np.where(c <= .0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - .055)
    a[:, 3] = 1
    new = bpy.data.images.new("skin", size, size)
    new.pixels.foreach_set(a.ravel())
    new.file_format = "PNG"
    new.pack()
    mat = bpy.data.materials.new("skin")
    mat.use_nodes = True
    t = mat.node_tree.nodes.new("ShaderNodeTexImage")
    t.image = new
    b = mat.node_tree.nodes["Principled BSDF"]
    mat.node_tree.links.new(t.outputs[0], b.inputs["Base Color"])
    b.inputs["Metallic"].default_value = 0
    b.inputs["Roughness"].default_value = .8
    o.data.materials.clear()
    o.data.materials.append(mat)


def ghost(lo, hi):
    def f(c):
        g = c.mean(1)
        h = lo + hi * smooth(.03, .5, g)
        out = np.zeros_like(c)
        for (a, b), v in zip(((0, .1), (.08, .3), (.25, .55), (.5, .8), (.78, 1.05)), GREEN):
            k = smooth(a, b, h)[:, None]
            out = out * (1 - k) + LIN(v) * k
        return out * (.6 + .6 * h)[:, None]
    return f


def save(o, name, out, shapes):
    p = points(o)
    lo, hi = p.min(0), p.max(0)
    d = os.path.join(out, name)
    os.makedirs(d, exist_ok=True)
    o.name = name
    for q in o.data.polygons:
        q.use_smooth = True
    bpy.ops.export_scene.gltf(filepath=os.path.join(d, "model.glb"), use_selection=True, export_image_format="AUTO")
    s, c = hi - lo, (hi + lo) / 2  # в игре модель повёрнута на полоборота: X и Z меняют знак
    shapes[name] = '\t["%s"] = { size = { %.3f, %.3f, %.3f }, center = { %.3f, %.3f, %.3f } },' % (name, *s, -c[0], c[1], -c[2])
    print(name, len(o.data.polygons), "треугольников", s.round(2))


def main(src, out):
    shapes = {}
    for i, b in enumerate((-.75, -.1, .5)):
        o = load(os.path.join(src, "ruka.glb"), 2600)
        p = points(o)
        p = bend(p - (p.max(0) + p.min(0)) / 2, b) + np.array([.40, .46, 0])
        c, s = np.cos(.42), np.sin(.42)
        p = np.stack([p[:, 0] * c - p[:, 1] * s, p[:, 0] * s + p[:, 1] * c, p[:, 2]], 1)
        p = np.stack([-p[:, 2], p[:, 1], p[:, 0]], 1)  # пальцы гнутся к +Z
        points(o, p)
        picture(o, lambda c: c * np.array([1.9, 1.95, 1.7]), 512)
        save(o, "Fx_Hand%d" % (i + 1), out, shapes)
    for f, name, tris, lo, hi in (("prizrak", "Fx_Wraith", 4000, .46, .62), ("cherep", "Fx_Skull", 5000, .36, .70)):
        o = load(os.path.join(src, f + ".glb"), tris)
        p = points(o)
        p -= (p.max(0) + p.min(0)) / 2
        points(o, p / np.ptp(p[:, 1]))
        picture(o, ghost(lo, hi), 512)
        save(o, name, out, shapes)
    text = open(SHAPES, encoding="utf8").read()
    for name, line in shapes.items():
        text = re.sub(r'\t\["%s"\].*\n' % name, "", text)
    text = text.rstrip()[:-1] + "\n".join(shapes.values()) + "\n}\n"
    open(SHAPES, "w", encoding="utf8").write(text)


if __name__ == "__main__":
    main(*sys.argv[1:3])
