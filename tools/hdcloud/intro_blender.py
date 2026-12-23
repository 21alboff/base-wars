"""Действующие лица и вещи заставки матча в Blender: король, король Детей Полуночи, советник, новобранец, два меча,
щит и карта на стол. Нужен пакет bpy (pip install bpy); Meshy и кредиты не нужны.

    python3 tools/hdcloud/intro_blender.py --src ПАПКА_ИСТОЧНИКОВ --out ПАПКА [--only Intro_King,...]
    python3 tools/hdcloud/hdcloud.py upload tools/hdcloud/intro.json --out ПАПКА      # в Roblox и HDAssets.lua

Источники: mh_Kingdom_Spear.glb и mh_Kingdom_Archer.glb (бойцы Королевства из MakeHuman со скелетом Mixamo) и map.png
(рисунок карты). Лежат в файлах проекта, zastavka/models-src. Людей собирает person(): лишнее оружие снимается,
корона, плащ и ворот добавляются к той же сетке с весами костей, у плаща свои кости Cape1-3 (ими двигает
src/client/MatchIntroStory.lua). Все цвета деталей лежат полоской внизу общей картинки, чтобы у модели был один материал.
Оси здесь: лицо в -Y, вверх Z, рост 1,7; рост в студах задаёт MatchIntroRules.Roles.
"""
import argparse, math, os, tempfile

import bpy, bmesh
import numpy as np
from mathutils import Matrix, Vector
from PIL import Image

SIZE, STRIP = 1024, 32  # картинка тела и полоска с цветами деталей под ней
TMP = tempfile.mkdtemp()
ARGS = None

# острова сетки (номер любой вершины), которые снимаются с готовых бойцов: оружие, щит, колчан
SPEAR, SHIELD = (2355, 2376, 2411), (2243, 2299)
BOW = (2173, 2257, 1943, 1993, 2013, 2029, 2045, 2061, 2077, 2093, 2109, 2125, 2141, 2157)

CUBE = np.array([[x, y, z] for x in (-.5, .5) for y in (-.5, .5) for z in (-.5, .5)])
CUBE_FACES = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
GEM = [(0, 2, 4), (2, 1, 4), (1, 3, 4), (3, 0, 4), (2, 0, 5), (1, 2, 5), (3, 1, 5), (0, 3, 5)]


def fresh():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)


def picture_material(path):
    m = bpy.data.materials.new("body")
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Roughness"].default_value = .75
    b.inputs["Metallic"].default_value = 0
    t = m.node_tree.nodes.new("ShaderNodeTexImage")
    t.image = bpy.data.images.load(path)
    m.node_tree.links.new(t.outputs[0], b.inputs["Base Color"])
    return m


def mesh(name, verts, faces):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], [tuple(f) for f in faces])
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    return o


def save(name, objects):
    os.makedirs(os.path.join(ARGS.out, name), exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    for o in objects:
        o.select_set(True)
    if len(objects) > 1:  # скелет без родителей: стоит на нуле, лицом как у бойцов
        place = objects[0].matrix_world.copy()
        objects[0].parent = None
        objects[0].matrix_world = place
    bpy.ops.export_scene.gltf(
        filepath=os.path.join(ARGS.out, name, "model.glb"), export_format="GLB", use_selection=True,
        export_animations=False, export_skins=True, export_image_format="JPEG", export_image_quality=88,
        export_yup=True, export_def_bones=False)
    me = objects[-1].data
    print(name, len(me.vertices), "вершин", len(me.polygons), "граней")


# --- люди ---------------------------------------------------------------------
class Extras:
    """Детали поверх тела: вершины, грани, номер цвета грани, веса костей вершины."""

    def __init__(self):
        self.v, self.f, self.c, self.w = [], [], [], []

    def add(self, verts, faces, color, weights):
        n = len(self.v)
        self.v += [Vector(p) for p in verts]
        self.f += [tuple(i + n for i in f) for f in faces]
        self.c += [color] * len(faces) if isinstance(color, int) else color
        self.w += [weights(Vector(p)) if callable(weights) else weights for p in verts]


def load_fighter(src):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(ARGS.src, "mh_%s.glb" % src))
    new = [o for o in bpy.data.objects if o not in before]
    for o in [o for o in new if o.name.startswith("Icosphere")]:
        new.remove(o)
        bpy.data.objects.remove(o)
    arm = next(o for o in new if o.type == "ARMATURE")
    body = next(o for o in new if o.type == "MESH")
    if arm.animation_data:
        arm.animation_data_clear()
    for b in arm.pose.bones:
        b.matrix_basis = Matrix()
    bpy.context.view_layer.update()
    top = arm
    while top.parent:
        top = top.parent
    seen = body.evaluated_get(bpy.context.evaluated_depsgraph_get())
    low = min((seen.matrix_world @ v.co).z for v in seen.data.vertices)
    root = bpy.data.objects.new("root", None)  # подошвы на нуле
    bpy.context.scene.collection.objects.link(root)
    top.parent = root
    root.matrix_world = Matrix.Translation((0, 0, -low))
    bpy.context.view_layer.update()
    return arm, body


def strip(me, islands):
    """Убирает острова сетки, в которых лежат вершины islands (швы картинки остров не рвут)."""
    ids = {}
    weld = [ids.setdefault(tuple(round(c, 4) for c in v.co), len(ids)) for v in me.vertices]
    near = {}
    for e in me.edges:
        a, b = (weld[i] for i in e.vertices)
        near.setdefault(a, []).append(b)
        near.setdefault(b, []).append(a)
    gone, queue = set(), [weld[i] for i in islands]
    while queue:
        a = queue.pop()
        if a not in gone:
            gone.add(a)
            queue += near.get(a, [])
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.verts.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[bm.verts[i] for i in range(len(weld)) if weld[i] in gone], context="VERTS")
    bm.to_mesh(me)
    bm.free()


def atlas(source, tint, colors, path):
    a = Image.open(source).convert("RGB").resize((SIZE, SIZE), Image.LANCZOS)
    if tint:
        q = np.asarray(a).astype(float) / 255
        q = (q * .55 + q.mean(2, keepdims=True) * .45) * np.array(tint)
        a = Image.fromarray((np.clip(q, 0, 1) * 255).astype("uint8"))
    out = Image.new("RGB", (SIZE, SIZE + STRIP))
    out.paste(a, (0, 0))
    for i, c in enumerate(colors):
        out.paste(tuple(int(v * 255) for v in c), (i * STRIP, SIZE, (i + 1) * STRIP, SIZE + STRIP))
    out.save(path)


def person(name, src, islands, colors, tint=None, dress=None):
    fresh()
    arm, body = load_fighter(src)
    strip(body.data, islands)
    place = arm.matrix_world.copy()
    joints = {b.name: place @ b.head_local for b in arm.data.bones}
    k = Extras()
    cape_line = dress(k, joints) if dress else None
    if cape_line:
        bpy.context.view_layer.objects.active = arm
        bpy.ops.object.mode_set(mode="EDIT")
        bones, back = arm.data.edit_bones, place.inverted()
        parent = bones["Spine"]
        for i in range(3):
            b = bones.new("Cape%d" % (i + 1))
            b.head, b.tail, b.parent = back @ cape_line[i], back @ cape_line[i + 1], parent
            parent = b
        bpy.ops.object.mode_set(mode="OBJECT")
    img = next(n.image for n in body.data.materials[0].node_tree.nodes if n.type == "TEX_IMAGE")
    raw, done = os.path.join(TMP, name + "_src.png"), os.path.join(TMP, name + ".png")
    img.filepath_raw, img.file_format = raw, "PNG"
    img.save()
    atlas(raw, tint, colors, done)
    material = picture_material(done)
    layer = body.data.uv_layers.active
    for d in layer.data:
        d.uv = (d.uv[0], (d.uv[1] * SIZE + STRIP) / (SIZE + STRIP))
    if k.v:
        back = body.matrix_world.inverted()
        extra = mesh("extra", [back @ v for v in k.v], k.f)
        extra.matrix_world = body.matrix_world
        uv = extra.data.uv_layers.new(name=layer.name)
        for face, c in zip(extra.data.polygons, k.c):
            for loop in face.loop_indices:
                uv.data[loop].uv = ((c + .5) * STRIP / SIZE, STRIP * .5 / (SIZE + STRIP))
        for i, weights in enumerate(k.w):
            for bone, a in weights.items():
                (extra.vertex_groups.get(bone) or extra.vertex_groups.new(name=bone)).add([i], a, "REPLACE")
        extra.data.materials.append(material)
    body.data.materials.clear()
    body.data.materials.append(material)
    if k.v:
        bpy.ops.object.select_all(action="DESELECT")
        extra.select_set(True)
        body.select_set(True)
        bpy.context.view_layer.objects.active = body
        bpy.ops.object.join()
    body.name = body.data.name = name
    save(name, [arm, body])


def crown(k, joints, color, dark=False, gem=None):
    head, r, up, teeth = joints["Head"] + Vector((0, .005, 0)), .108, .215, 8
    n, verts, faces = teeth * 4, [], []
    for i in range(n):
        a = i * 2 * math.pi / n
        high = .13 * (1.6 if dark else 1) if i % 4 == 0 else .05 * (1.4 if dark else 1)
        for rr in (r, r * .86):
            x, y = math.cos(a) * rr, math.sin(a) * rr * 1.12
            verts += [head + Vector((x, y, up)), head + Vector((x * 1.1, y * 1.1, up + high))]
    for i in range(n):
        a, b = i * 4, (i + 1) % n * 4
        faces += [(a, b, b + 1, a + 1), (a + 2, a + 3, b + 3, b + 2), (a + 1, b + 1, b + 3, a + 3), (a, a + 2, b + 2, b)]
    k.add(verts, faces, color, {"Head": 1})
    if gem is not None:
        for i in range(teeth):
            a = i * 2 * math.pi / teeth
            stone(k, head + Vector((math.cos(a) * r * 1.06, math.sin(a) * r * 1.18, up + .035)), (.016, .016, .016), gem)


def stone(k, p, size, color):
    k.add([p + Vector((x * size[0], y * size[1], z * size[2])) for x, y, z in
           ((1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1))], GEM, color, {"Head": 1})


def eyes(k, joints, color):
    for side in (-1, 1):
        stone(k, joints["Head"] + Vector((side * .036, -.152, .112)), (.0182, .014, .0098), color)


def cape(k, joints, color, trim, fur, length, width):
    """Плащ в два слоя с каймой и меховой ворот. Возвращает четыре точки для костей Cape1-3."""
    top, nx, nz = joints["neck"] + Vector((0, .055, -.045)), 11, 14

    def point(u, t):
        back = .075 - .10 * u * u * (1 - t * .6) + .27 * min(1, t * 1.55) ** 1.2 + .02 * math.sin(u * 9) * t
        return top + Vector((u * (width * .62 + width * .65 * t), back, -length * t))

    def weights(p):
        x = max(0, min(1, (top.z - p.z) / length)) * 3
        if x < .35:
            return {"Spine": 1 - x / .7, "Cape1": x / .7}
        x = max(0, min(2, x - .5))
        i = min(1, int(x))
        return {"Cape%d" % (i + 1): 1 - (x - i), "Cape%d" % (i + 2): x - i}

    verts = [point(i / (nx - 1) * 2 - 1, j / (nz - 1)) + Vector((0, .012 * side, 0))
             for side in (0, 1) for j in range(nz) for i in range(nx)]
    faces, colors = [], []
    for side in (0, 1):
        for j in range(nz - 1):
            for i in range(nx - 1):
                a = side * nx * nz + j * nx + i
                quad = (a, a + 1, a + nx + 1, a + nx)
                faces.append(quad if side == 0 else quad[::-1])
                colors.append(trim if j == nz - 2 or i in (0, nx - 2) else color)
    k.add(verts, faces, colors, weights)
    ring, m = [], 12
    for i in range(m + 1):
        a = math.pi * (-.15 + 1.3 * i / m)
        out = Vector((math.cos(a), math.sin(a), 0))
        p = joints["neck"] + Vector((math.cos(a) * .155, math.sin(a) * .10, -.045 + .02 * math.sin(a)))
        ring += [p + out * math.cos(b * math.pi / 3) * .034 + Vector((0, 0, math.sin(b * math.pi / 3) * .034)) for b in range(6)]
    tube = [(i * 6 + b, i * 6 + (b + 1) % 6, i * 6 + 6 + (b + 1) % 6, i * 6 + 6 + b) for i in range(m) for b in range(6)]
    k.add(ring, tube + [tuple(range(6))[::-1], tuple(m * 6 + b for b in range(6))], fur, {"Spine": 1})
    return [point(0, 0), point(0, .33), point(0, .66), point(0, 1)]


def king():
    def dress(k, j):
        crown(k, j, 0, gem=2)
        return cape(k, j, 1, 0, 3, .93, .30)
    person("Intro_King", "Kingdom_Spear", SPEAR + SHIELD,
           [(.95, .70, .20), (.13, .27, .66), (.75, .1, .14), (.93, .90, .83)], dress=dress)


def lord():
    def dress(k, j):
        crown(k, j, 0, dark=True, gem=2)
        line = cape(k, j, 1, 4, 3, .95, .32)
        eyes(k, j, 2)
        return line
    person("Intro_Lord", "Kingdom_Spear", SPEAR + SHIELD,
           [(.17, .13, .24), (.30, .10, .42), (.45, 1, .5), (.13, .11, .17), (.62, .52, .72)], (.40, .30, .56), dress)


def advisor():
    person("Intro_Advisor", "Kingdom_Archer", BOW, [(.42, .12, .16), (.80, .62, .25), (1, 1, 1), (.45, .32, .2)],
           dress=lambda k, j: cape(k, j, 0, 1, 3, .9, .27))


def recruit():
    person("Intro_Recruit", "Kingdom_Spear", SPEAR, [(.95, .70, .20)])


# --- вещи ---------------------------------------------------------------------
def thing(name, pieces):
    """pieces: (вершины, грани, цвет). Все цвета кладутся в одну картинку."""
    fresh()
    colors, verts, faces, index = [], [], [], []
    for v, f, c in pieces:
        if c not in colors:
            colors.append(c)
        n = len(verts)
        verts += [tuple(p) for p in v]
        faces += [tuple(i + n for i in q) for q in f]
        index += [colors.index(c)] * len(f)
    img = Image.new("RGB", (256, 32))
    for i, c in enumerate(colors):
        img.paste(tuple(int(255 * v) for v in c), (i * 32, 0, i * 32 + 32, 32))
    path = os.path.join(TMP, name + ".png")
    img.save(path)
    o = mesh(name, verts, faces)
    uv = o.data.uv_layers.new()
    for face, i in zip(o.data.polygons, index):
        for loop in face.loop_indices:
            uv.data[loop].uv = ((i + .5) / 8, .5)
    o.data.materials.append(picture_material(path))
    save(name, [o])


def sword(name, length, steel, gold):
    """Клинок вдоль +Z, рукоять в нуле."""
    w, t, top = .2, .05, length - .7
    blade = [(-w, 0, .4), (0, -t, .4), (w, 0, .4), (0, t, .4), (-w, 0, top), (0, -t, top), (w, 0, top), (0, t, top), (0, 0, length)]
    sides = [(0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7), (4, 5, 8), (5, 6, 8), (6, 7, 8), (7, 4, 8)]
    box = lambda x, y, z, at, c: (CUBE * [x, y, z] + [0, 0, at], CUBE_FACES, c)
    thing(name, [(blade, sides, steel), box(1.15, .22, .18, .36, gold), box(.15, .15, .9, -.1, (.25, .12, .07)),
                 box(.3, .3, .26, -.62, gold)])


def shield():
    """Щит-капля, лицом в -Y."""
    outline = [(-1, 1.15), (0, 1.35), (1, 1.15), (1, .1), (.62, -.8), (0, -1.45), (-.62, -.8), (-1, .1)]

    def plate(s, y, c):
        front = [(a * s, y + .16 * a * a * s, b * s) for a, b in outline] + [(0, y - .22 * s, 0)]
        back = [(a * s, y + .12 + .16 * a * a * s, b * s) for a, b in outline] + [(0, y + .1, 0)]
        ring = [((i + 1) % 8, i, 8) for i in range(8)] + [(9 + i, 9 + (i + 1) % 8, 17) for i in range(8)]
        return front + back, ring + [(i, (i + 1) % 8, 9 + (i + 1) % 8, 9 + i) for i in range(8)], c

    bar = lambda x, z: (CUBE * [x, .14, z] + [0, -.33, .12], CUBE_FACES, (.92, .68, .2))
    thing("Intro_Shield", [plate(1.0, 0, (.75, .78, .82)), plate(.84, -.09, (.13, .30, .72)), bar(.16, 1.5), bar(1.1, .16)])


def table_map():
    fresh()
    path = os.path.join(TMP, "Intro_Map.png")
    Image.open(os.path.join(ARGS.src, "map.png")).convert("RGB").resize((1024, 672)).save(path)
    sheet = [(-2.1, -3.2), (-2.1, 3.2), (2.1, 3.2), (2.1, -3.2)]
    o = mesh("Intro_Map", [(x, y, z) for z in (0, -.05) for x, y in sheet],
             [(3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)])
    uv, corner = o.data.uv_layers.new(), [(0, 0), (0, 1), (1, 1), (1, 0)]
    for face in o.data.polygons:
        for loop in face.loop_indices:
            uv.data[loop].uv = corner[o.data.loops[loop].vertex_index % 4] if face.index == 0 else (.005, .005)
    o.data.materials.append(picture_material(path))
    save("Intro_Map", [o])


ITEMS = {
    "Intro_King": king, "Intro_Lord": lord, "Intro_Advisor": advisor, "Intro_Recruit": recruit,
    "Intro_Sword": lambda: sword("Intro_Sword", 4.2, (.87, .91, .96), (.85, .62, .18)),
    "Intro_DarkSword": lambda: sword("Intro_DarkSword", 4.6, (.42, .36, .55), (.30, .24, .40)),
    "Intro_Shield": shield, "Intro_Map": table_map,
}

if __name__ == "__main__":
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--src", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--only", default="")
    ARGS = ap.parse_args()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for item, build in ITEMS.items():
        if not ARGS.only or item in ARGS.only.split(","):
            build()
