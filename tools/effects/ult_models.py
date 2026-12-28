"""Готовит модели ультимейтов к игре: Костяной исполин и Арумагус.

    python3 tools/effects/ult_models.py ИСТОЧНИКИ ПАПКА

ИСТОЧНИКИ — /mnt/project-files/ultimates (ispolin/model/ispolin-dvizheniya.blend, arumagus/model/anim.blend).
Кладёт в ПАПКУ giant.blend и arumagus.blend, дальше их разбирает boss_clips.py:

    python3 tools/hdcloud/boss_clips.py model ПАПКА/giant.blend Ult_BoneGiant 0 ПАПКА
    python3 tools/hdcloud/boss_clips.py clips ПАПКА/giant.blend bonegiant

У исполина свечение из розового становится зелёным, как у остальных способностей Повелителя мёртвых.
Арумагус облегчён до предела Roblox (20 тысяч треугольников на модель), ядро, глаза и кольцо склеены в одну деталь
с картинкой-палитрой: свечения материалов Roblox из GLB не берёт, поэтому они светлые уже в цвете.
"""
import os
import sys

import bpy
import numpy as np

GREEN = 0.42


def pixels(img):
    px = np.empty(img.size[0] * img.size[1] * 4, np.float32)
    img.pixels.foreach_get(px)
    return px.reshape(-1, 4)


def shrink():
    for img in bpy.data.images:
        side = 1024 if "basecolor" in img.name else 512 if "rm" in img.name else 1024
        if img.size[0] > side:
            img.scale(side, side)
            img.pack()


def recolor(img):
    px = pixels(img)
    rgb = px[:, :3]
    hi, lo = rgb.max(1), rgb.min(1)
    d = np.maximum(hi - lo, 1e-5)
    r, g, b = rgb.T
    hue = np.where(hi == r, (g - b) / d % 6, np.where(hi == g, (b - r) / d + 2, (r - g) / d + 4)) / 6
    sat = d / np.maximum(hi, 1e-5)
    mask = np.clip((hi - 0.62) / 0.14, 0, 1) * np.clip((sat - 0.25) / 0.2, 0, 1) * ((hue > 0.74) & (hue < 0.95))
    pure = np.clip(np.abs((GREEN * 6 + np.array([0, 4, 2])) % 6 - 3) - 1, 0, 1)
    new = hi[:, None] * (1 - np.minimum(sat, 0.85)[:, None] * (1 - pure))
    px[:, :3] = rgb + (new - rgb) * mask[:, None]
    mute(px)
    img.pixels.foreach_set(px.ravel())
    img.update()
    img.pack()


def mute(px):
    """Краски исполина на солнце в игре (проверка в Studio 28.12.2026): ткань пурпурная, свечение бирюзовое. Ткань делаем
    почти чёрной со сливовым отливом, свечение — глубоким зелёным, кость чуть старее. px — [N, 3+], 0..1"""
    rgb = px[:, :3]
    hi, lo = rgb.max(1), rgb.min(1)
    d = np.maximum(hi - lo, 1e-5)
    r, g, b = rgb.T
    hue = np.where(hi == r, (g - b) / d % 6, np.where(hi == g, (b - r) / d + 2, (r - g) / d + 4)) / 6
    sat = d / np.maximum(hi, 1e-5)
    cloth = np.clip((sat - 0.22) / 0.2, 0, 1) * ((hue > 0.58) & (hue < 0.99))
    glow = np.clip((sat - 0.15) / 0.2, 0, 1) * ((hue > 0.25) & (hue <= 0.58))
    grey = rgb @ np.array([0.3, 0.59, 0.11])[:, None]
    dark = (grey + (rgb - grey) * 0.42) * np.array([0.62, 0.60, 0.60])
    k = hi[:, None]
    green = k * np.array([0.05, 0.62, 0.24]) + np.clip(k - 0.8, 0, 1) * np.array([0.6, 0.5, 0.4])
    bone = (grey + (rgb - grey) * 0.85) * np.array([0.93, 0.92, 0.88])
    px[:, :3] = bone * (1 - cloth - glow)[:, None] + dark * cloth[:, None] + green * glow[:, None]


def giant(src, out):
    bpy.ops.wm.open_mainfile(filepath=src)
    shrink()
    recolor(next(i for i in bpy.data.images if "basecolor" in i.name))
    bpy.ops.wm.save_as_mainfile(filepath=out)


PALETTE = {"Core": (0.42, 0.30, 1.0), "Eyes": (1.0, 0.95, 1.0), "Gold": (0.93, 0.70, 0.30), "Bronze": (0.62, 0.42, 0.20), "Rune": (0.82, 0.70, 1.0)}
LIGHT = {"Ult_Arumagus": 14600, "Ult_ArumagusCore": 1700, "Ult_RuneRing": 2900}


def lighter(o, want):
    count = sum(len(p.vertices) - 2 for p in o.data.polygons)
    if count > want:
        m = o.modifiers.new("Lighter", "DECIMATE")
        m.ratio = want / count
        while o.modifiers[0] != m:
            o.modifiers.move(len(o.modifiers) - 1, 0)
        with bpy.context.temp_override(object=o, active_object=o, selected_objects=[o]):
            bpy.ops.object.modifier_apply(modifier=m.name)


def arumagus(src, out):
    bpy.ops.wm.open_mainfile(filepath=src)
    shrink()
    names = list(PALETTE)
    img = bpy.data.images.new("palette", 80, 16)
    px = np.ones((16, 80, 4), np.float32)
    for i, n in enumerate(names):
        px[:, i * 16:i * 16 + 16, :3] = PALETTE[n]
    img.pixels.foreach_set(px.ravel())
    img.pack()
    mat = bpy.data.materials.new("Palette")
    mat.use_nodes = True
    tex = mat.node_tree.nodes.new("ShaderNodeTexImage")
    tex.image = img
    mat.node_tree.links.new(tex.outputs["Color"], next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs["Base Color"])
    small = []
    for o in [o for o in bpy.data.objects if o.type == "MESH"]:
        lighter(o, LIGHT.get(o.name, 1e9))
        if o.name == "Ult_Arumagus":
            continue
        me = o.data
        uv = me.uv_layers.active or me.uv_layers.new(name="UVMap")
        uv.name = "UVMap"
        for p in me.polygons:
            at = (names.index(me.materials[p.material_index].name) + 0.5) / len(names)
            for k in p.loop_indices:
                uv.data[k].uv = (at, 0.5)
        for p in me.polygons:
            p.material_index = 0
        me.materials.clear()
        me.materials.append(mat)
        small.append(o)
    with bpy.context.temp_override(object=small[0], active_object=small[0], selected_objects=small, selected_editable_objects=small):
        bpy.ops.object.join()
    for o in bpy.data.objects:
        if o.type == "MESH":
            print(o.name, sum(len(p.vertices) - 2 for p in o.data.polygons), [m.type for m in o.modifiers], len(o.vertex_groups))
    bpy.ops.wm.save_as_mainfile(filepath=out)


if __name__ == "__main__":
    src, out = sys.argv[1:3]
    os.makedirs(out, exist_ok=True)
    giant(os.path.join(src, "ispolin/model/ispolin-dvizheniya.blend"), os.path.join(os.path.abspath(out), "giant.blend"))
    arumagus(os.path.join(src, "arumagus/model/anim.blend"), os.path.join(os.path.abspath(out), "arumagus.blend"))
