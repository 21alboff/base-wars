"""Оружие героев из Tripo по частям: кинжал, меч и посох.

    python3 tools/hdcloud/tripo_weapons.py ПАПКА_ГОТОВЫХ --out ПАПКА     # части и строки в src/shared/WeaponShapes.lua
    python3 tools/hdcloud/hdcloud.py upload tools/hdcloud/tripo.json --out ПАПКА

Вход — модели после /mnt/project-files/tripo/skripty/pravka_partii.py (папка tripo/gotovo), нужен модуль bpy.
Ось оружия в игре +Y, кулак в нуле. У клинка отдельной частью без текстуры сделана кромка: её цвет меняется с уровнем
меча. Полотно, гарда и рукоять остаются с рисунком. У посоха кристалл из модели убран, вместо него гранёный
кристалл из двух частей: светящиеся и тёмные грани цвета шара. Собирает оружие src/client/WeaponLook.client.lua.
"""
import argparse, math, os, re

import bpy
import bmesh
import numpy as np
from mathutils import Matrix, Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
# fist — высота кулака в исходной модели, scale — во сколько раз крупнее
# grip — рукоять по высоте; blade — где начинается клинок у оси и у краёв; rim — ширина кромки (в исходной модели)
# horns — рога гарды рядом с клинком: дальше от оси и ниже этой высоты уже не клинок
BLADES = {
    "Weapon_Dagger": {"fist": 0.84, "scale": 1.08, "grip": (0.5, 1.2), "blade": (1.86, 1.62, 0.2), "rim": 0.05},
    "Weapon_Longsword": {"fist": 1.28, "scale": 1.06, "grip": (0.85, 1.72), "blade": (2.75, 2.5, 0.25), "rim": 0.075, "horns": (0.47, 3.4)},
}
# Свечение на рисунке перекрашено под цвета способностей (StrikeFx/BlazeFx): меч зелёный, кинжал фиолетовый.
# hue — какие оттенки менять, to — новый; тёмная ткань и кожа (ярче dark не светятся) остаются как были
GLOW = {
    "Weapon_Dagger": {"hue": (0.22, 0.45), "to": 0.755, "dark": 0.5},
    "Weapon_Longsword": {"hue": (0.70, 0.88), "to": 0.42, "dark": 0.52},
}
STAFF = {"fist": 2.07, "crystal": (5.62, 0.44, 7.5)}  # низ, радиус и верх кристалла
rows = {}


def load(path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=path)
    o = next(o for o in bpy.data.objects if o.type == "MESH" and not o.name.startswith("Icosphere"))
    m = o.matrix_world.copy()
    o.parent, o.matrix_world = None, Matrix.Identity(4)
    o.data.transform(m)
    return o


def recolor(name):
    """Меняет оттенок светящихся мест на картинке оружия."""
    conf = GLOW[name]
    img = next(i for i in bpy.data.images if "basecolor" in i.name)
    w, h = img.size
    px = np.empty(w * h * 4, np.float32)
    img.pixels.foreach_get(px)
    px = px.reshape(-1, 4)
    rgb = px[:, :3]
    hi, lo = rgb.max(1), rgb.min(1)
    d = np.maximum(hi - lo, 1e-5)
    r, g, b = rgb.T
    hue = np.where(hi == r, (g - b) / d % 6, np.where(hi == g, (b - r) / d + 2, (r - g) / d + 4)) / 6
    sat = (hi - lo) / np.maximum(hi, 1e-5)
    mask = np.clip((hi - conf["dark"]) / 0.12, 0, 1) * np.clip((sat - 0.25) / 0.2, 0, 1) * ((hue > conf["hue"][0]) & (hue < conf["hue"][1]))
    pure = np.clip(np.abs((conf["to"] * 6 + np.array([0, 4, 2])) % 6 - 3) - 1, 0, 1)
    new = hi[:, None] * (1 - sat[:, None] * (1 - pure))
    px[:, :3] = rgb + (new - rgb) * mask[:, None]
    img.pixels.foreach_set(px.ravel())
    img.update()
    img.pack()


def save(bm, name, out, move, mat=None, smooth=True):
    """Часть в своём файле. move: исходная модель → оружие с кулаком в нуле."""
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    if mat:
        me.materials.append(mat)
    me.transform(move)
    for p in me.polygons:
        p.use_smooth = smooth
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    os.makedirs("%s/%s" % (out, name), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath="%s/%s/model.glb" % (out, name), export_format="GLB", use_selection=True, export_image_format="AUTO",
                              export_texcoords=mat is not None)
    P = np.array([v.co for v in me.vertices])
    lo, hi = P.min(0), P.max(0)
    s, c = hi - lo, (hi + lo) / 2
    rows[name] = '["%s"] = { size = { %.3f, %.3f, %.3f }, center = { %.3f, %.3f, %.3f } },' % (name, s[0], s[2], s[1], -c[0], c[2], c[1])  # в игре перед -Z, в glTF +Z
    print(rows[name], len(me.polygons))


def keep(bm, faces):
    """Копия сетки, где остались только эти грани."""
    ids = {f.index for f in faces}
    b = bm.copy()
    b.faces.ensure_lookup_table()
    bmesh.ops.delete(b, geom=[f for f in b.faces if f.index not in ids], context="FACES")
    return b


def silhouette(bm, faces):
    """Расстояние до края силуэта клинка (вид спереди): растр 4 мм."""
    step = 0.004
    tris = np.array([[(l.vert.co.x, l.vert.co.z) for l in f.loops][:3] for f in faces])
    lo, hi = tris.min((0, 1)) - 0.1, tris.max((0, 1)) + 0.1
    n = np.ceil((hi - lo) / step).astype(int)
    img = np.zeros(n, bool)
    for t in tris:
        a, b = np.floor((t.min(0) - lo) / step).astype(int), np.ceil((t.max(0) - lo) / step).astype(int) + 1
        gx, gz = np.meshgrid(np.arange(a[0], b[0]), np.arange(a[1], b[1]), indexing="ij")
        p = np.stack([gx, gz], -1) * step + lo
        s = [(t[(i + 1) % 3][0] - t[i][0]) * (p[..., 1] - t[i][1]) - (t[(i + 1) % 3][1] - t[i][1]) * (p[..., 0] - t[i][0]) for i in range(3)]
        img[gx, gz] |= ((s[0] >= 0) & (s[1] >= 0) & (s[2] >= 0)) | ((s[0] <= 0) & (s[1] <= 0) & (s[2] <= 0))
    from scipy.ndimage import distance_transform_edt, gaussian_filter, map_coordinates
    d = gaussian_filter(distance_transform_edt(img) * step, 4)  # сглаживание: зазубрины не ломают линию кромки
    return lambda x, z: float(map_coordinates(d, [[(x - lo[0]) / step], [(z - lo[1]) / step]], order=1)[0])


def cut(bm, faces, value):
    """Режет грани по линии value = 0: рёбра делятся в точке перехода, грань делится между двумя такими точками."""
    val = {v: value(v.co) for f in faces for v in f.verts}
    for v, x in val.items():
        if abs(x) < 0.004:
            val[v] = 0.0
    edges, new = {e for f in faces for e in f.edges}, set()
    for e in edges:
        a, b = e.verts
        if val[a] * val[b] < 0:
            _, v = bmesh.utils.edge_split(e, a, val[a] / (val[a] - val[b]))
            val[v] = 0.0
    out = []
    for f in list(faces):
        zero = [v for v in f.verts if val[v] == 0.0]
        done = False
        for i, a in enumerate(zero):
            for b in zero[i + 1:]:
                if not done and not any(b in e.verts for e in a.link_edges if e in f.edges):
                    g, _ = bmesh.utils.face_split(f, a, b)
                    out += [f, g]
                    done = True
        if not done:
            out.append(f)
    return out, lambda f: sum(val[v] for v in f.verts)


def blade(name, conf, src, out):
    o = load("%s/%s.glb" % (src, name))
    recolor(name)
    mat = o.data.materials[0]
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    peak, side, half = conf["blade"]
    start = lambda x: side + (peak - side) * max(0, 1 - abs(x) / half)
    centre = lambda f: f.calc_center_median()
    wide, top = conf.get("horns", (0, 0))
    horn = lambda p: abs(p.x) > wide and p.z < top
    long = [f for f in bm.faces if centre(f).z > side and not horn(centre(f))]
    bmesh.ops.subdivide_edges(bm, edges=list({e for f in long for e in f.edges}), cuts=1, use_grid_fill=True)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    steel = [f for f in bm.faces if centre(f).z > start(centre(f).x) and not horn(centre(f))]
    far = silhouette(bm, [f for f in bm.faces if centre(f).z > side - 0.3 and not horn(centre(f))])
    steel, inside = cut(bm, steel, lambda p: far(p.x, p.z) - conf["rim"])
    edge = [f for f in steel if inside(f) < 0]
    bm.faces.index_update()
    rim, face = set(edge), set(steel) - set(edge)
    grip = {f for f in bm.faces if f not in rim and f not in face and conf["grip"][0] < centre(f).z < conf["grip"][1] and abs(centre(f).x) < 0.24}
    move = Matrix.Scale(conf["scale"], 4) @ Matrix.Translation((0, 0, -conf["fist"]))
    save(keep(bm, rim), name + "_Edge", out, move, None, False)
    save(keep(bm, face), name + "_Core", out, move, mat)
    save(keep(bm, grip), name + "_Grip", out, move, mat)
    save(keep(bm, [f for f in bm.faces if f not in rim and f not in face and f not in grip]), name + "_Guard", out, move, mat)


def crystal(lo, r, hi, part):
    """Шестигранный кристалл с двумя остриями; part 0 и 1 — грани через одну."""
    bm = bmesh.new()
    ring = lambda z, k, t: [bm.verts.new((math.cos(t + i * math.pi / 3) * r * k, math.sin(t + i * math.pi / 3) * r * k, z)) for i in range(6)]
    h = hi - lo
    a, b = ring(lo + h * 0.3, 0.9, 0.2), ring(lo + h * 0.66, 1, 0.2)
    top, bot = bm.verts.new((r * 0.12, 0, hi)), bm.verts.new((0, 0, lo))
    for i in range(6):
        j = (i + 1) % 6
        if i % 2 == part:
            bm.faces.new((a[i], a[j], b[j], b[i]))
        else:
            bm.faces.new((b[i], b[j], top))
            bm.faces.new((a[j], a[i], bot))
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    return bm


def staff(src, out):
    o = load("%s/Weapon_Staff.glb" % src)
    mat = o.data.materials[0]
    img = next(i for i in bpy.data.images if "basecolor" in i.name)
    w, h = img.size
    px = np.empty(w * h * 4, np.float32)
    img.pixels.foreach_get(px)
    px = px.reshape(h, w, 4)
    bm = bmesh.new()
    bm.from_mesh(o.data)
    uv = bm.loops.layers.uv.active
    lo, r, hi = STAFF["crystal"]
    blue = []
    for f in bm.faces:
        c = f.calc_center_median()
        u = sum((l[uv].uv for l in f.loops), Vector((0, 0))) / len(f.loops)
        p = px[min(h - 1, int(u.y * h)), min(w - 1, int(u.x * w))]
        if c.z > lo - 0.1 and math.hypot(c.x, c.y) < r + 0.12 and p[2] > p[0] + 0.02:
            blue.append(f)
    print("граней старого кристалла", len(blue))
    bmesh.ops.delete(bm, geom=blue, context="FACES")
    move = Matrix.Translation((0, 0, -STAFF["fist"]))
    save(bm, "Weapon_Staff", out, move, mat)
    save(crystal(lo, r, hi, 0), "Weapon_Staff_Gem", out, move, None, False)
    save(crystal(lo, r, hi, 1), "Weapon_Staff_Facet", out, move, None, False)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("src")
    ap.add_argument("--out", required=True)
    a = ap.parse_args()
    for name, conf in BLADES.items():
        blade(name, conf, a.src, a.out)
    staff(a.src, a.out)
    path = os.path.join(ROOT, "src", "shared", "WeaponShapes.lua")
    text = open(path, encoding="utf8").read()
    for name, row in rows.items():
        text, n = re.subn(r'\["%s"\] = .*' % name, row, text)
        if not n:  # новая часть: строкой после посоха
            text = re.sub(r'(\t\["Weapon_Staff"\] = .*\n)', lambda m: m.group(1) + "\t" + row + "\n", text)
    open(path, "w", encoding="utf8").write(text)


if __name__ == "__main__":
    main()
