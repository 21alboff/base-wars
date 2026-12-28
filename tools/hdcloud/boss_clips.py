"""Движения босса из Blender в игру: модель со скелетом и клипы для src/client/BossClips.lua.

    python3 tools/hdcloud/boss_clips.py model ФАЙЛ.blend Boss_Minotaur 8 ПАПКА        ПАПКА/Boss_Minotaur/model.glb и строка CreepShapes.lua;
                                                                                      8 — высота середины каркаса (RootHeight)
    python3 tools/hdcloud/boss_clips.py clips ФАЙЛ.blend minotaur                     src/client/BossClipData/minotaur.lua

Нужен Python с модулями bpy, pygltflib и Pillow (pip install bpy pygltflib Pillow). В файле одна арматура; в игру идут только кости с галочкой Deform, ручки
и вспомогательные кости остаются в Blender. Каждое действие (Action) — отдельный клип под своим именем.
Действие с именем Face… — лицо, второй слой поверх тела: в клип идут только кости, у которых в нём есть ключи.

Поворот кости пишется в осях игры (перёд −Z, правый бок +X, верх +Y) относительно родителя, как Motor6D.Transform.
Лишние кадры выброшены: остаются те, без которых поза ушла бы дальше TOL. Мелочи (борода, рыбки на поясе) хватает грубее:
свойство кости loose — во сколько раз. Скрипт длиннее 200 тысяч знаков Roblox не примет.
"""
import io, math, os, re, sys

import bpy
from mathutils import Matrix, Quaternion, Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
SHAPES = os.path.join(ROOT, "src", "shared", "CreepShapes.lua")
DATA = os.path.join(ROOT, "src", "client", "BossClipData")
G = Matrix(((-1, 0, 0), (0, 0, 1), (0, 1, 0)))  # оси Blender → оси игры
TOL_ROT, TOL_POS = math.radians(0.7), 0.02
SOFT, LOOSE = ("Cape", "Tab"), 4  # у плаща и полотнищ допуск вчетверо шире: на глаз не видно, а чисел вдвое меньше
FPS = 30


def game(v):
    return G @ v


def open_file(path):
    bpy.ops.wm.open_mainfile(filepath=os.path.abspath(path))
    rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    bones = [b.name for b in rig.data.bones if b.use_deform]
    up = {}
    for n in bones:
        p = rig.data.bones[n].parent
        while p and not p.use_deform:
            p = p.parent
        up[n] = p.name if p else None
    return rig, bones, up


def rest(rig):
    for t in rig.animation_data.nla_tracks if rig.animation_data else ():
        t.mute = True
    if rig.animation_data:
        rig.animation_data.action = None
    for b in rig.pose.bones:
        b.matrix_basis = Matrix.Identity(4)
    bpy.context.view_layer.update()


def model(path, name, middle, out):
    rig, bones, up = open_file(path)
    rest(rig)
    lo, hi = Vector((1e9,) * 3), Vector((-1e9,) * 3)
    meshes = [o for o in bpy.data.objects if o.type == "MESH" and o.parent == rig]
    for o in meshes:
        if o.parent_type == "BONE":  # предмет в руке: становится частью модели на одной кости
            at, bone = o.matrix_world.copy(), o.parent_bone
            o.parent_type, o.parent_bone = "OBJECT", ""
            o.matrix_parent_inverse = Matrix.Identity(4)
            o.matrix_basis = Matrix.Identity(4)
            o.data.transform(at)
            o.vertex_groups.new(name=bone).add(range(len(o.data.vertices)), 1.0, "REPLACE")
            o.modifiers.new("Rig", "ARMATURE").object = rig
            bpy.context.view_layer.update()  # иначе matrix_world ниже прежняя
        for v in o.data.vertices:
            p = game(o.matrix_world @ v.co)
            lo, hi = Vector(map(min, lo, p)), Vector(map(max, hi, p))
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes + [rig]:
        o.hide_set(False)
        o.select_set(True)
    d = os.path.join(out, name)
    os.makedirs(d, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(d, "model.glb"), use_selection=True, export_def_bones=True, export_animations=False,
                              export_yup=True, export_image_format="AUTO", export_influence_nb=4)
    one_mesh(os.path.join(d, "model.glb"))
    no_glow(os.path.join(d, "model.glb"))
    size, mid = hi - lo, (hi + lo) / 2 - Vector((0, float(middle), 0))
    row = '\t["%s"] = { size = { %.3f, %.3f, %.3f }, center = { %.3f, %.3f, %.3f } },\n' % (name, *size, *mid)
    text = open(SHAPES, encoding="utf-8").read()
    old = re.compile(r'\t\["%s"\] = .*\n' % re.escape(name))
    text = old.sub(row, text) if old.search(text) else re.sub(r"\n}\s*$", "\n" + row + "}\n", text)
    open(SHAPES, "w", encoding="utf-8").write(text)
    print(row.strip(), len(bones), "костей", sum(len(p.vertices) - 2 for o in meshes for p in o.data.polygons), "треугольников")


def one_mesh(path, share=0.78):
    """Несколько деталей на общем скелете → одна, с общей картинкой: Roblox не обязан сгибать остальные теми же костями.
    Первая (тело) занимает share ширины картинки, предметы в руках — остальное, друг под другом."""
    import numpy as np
    import pygltflib as gl
    from PIL import Image
    g = gl.GLTF2().load(path)
    if len(g.meshes) == 1:
        return
    prims = [m.primitives[0] for m in g.meshes]
    prims.sort(key=lambda p: -g.accessors[p.attributes.POSITION].count)
    assert len(g.skins) == 1, "у деталей должен быть один скелет"
    blob = g.binary_blob()
    kinds = {5126: np.float32, 5123: np.uint16, 5121: np.uint8, 5125: np.uint32}
    wide = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}

    def read(i):
        a = g.accessors[i]
        v = g.bufferViews[a.bufferView]
        n = wide[a.type]
        return np.frombuffer(blob, kinds[a.componentType], a.count * n, (v.byteOffset or 0) + (a.byteOffset or 0)).reshape(-1, n)

    out, views, accs = bytearray(), [], []

    def put(data, target=None):
        while len(out) % 4:
            out.append(0)
        views.append(gl.BufferView(buffer=0, byteOffset=len(out), byteLength=len(data), target=target))
        out.extend(data)
        return len(views) - 1

    def array(a, kind, target=None):
        code = next(k for k, v in kinds.items() if v == a.dtype.type)
        ends = {"min": a.min(0).tolist(), "max": a.max(0).tolist()} if kind == "VEC3" else {}
        accs.append(gl.Accessor(bufferView=put(a.tobytes(), target), componentType=code, count=len(a), type=kind, **ends))
        return len(accs) - 1

    first = np.cumsum([0] + [g.accessors[p.attributes.POSITION].count for p in prims])  # номер первой вершины каждой детали
    more = len(prims) - 1
    joined = {}
    for key, kind in (("POSITION", "VEC3"), ("NORMAL", "VEC3"), ("TEXCOORD_0", "VEC2"), ("JOINTS_0", "VEC4"), ("WEIGHTS_0", "VEC4")):
        pair = [read(getattr(p.attributes, key)).copy() for p in prims]
        if key == "TEXCOORD_0":
            pair = [a.clip(0, 1) for a in pair]
            pair[0][:, 0] *= share
            for i, a in enumerate(pair[1:]):
                a[:, 0], a[:, 1] = share + a[:, 0] * (1 - share), (i + a[:, 1]) / more
        joined[key] = array(np.concatenate(pair), kind, 34962)
    faces = array(np.concatenate([read(p.indices).astype(np.uint32) + np.uint32(n) for p, n in zip(prims, first)]), "SCALAR", 34963)
    binds = array(read(g.skins[0].inverseBindMatrices).copy(), "MAT4")

    def picture(tex, blank):
        if tex is None:
            return Image.new("RGB", (4, 4), blank)
        v = g.bufferViews[g.images[g.textures[tex.index].source].bufferView]
        return Image.open(io.BytesIO(blob[(v.byteOffset or 0):(v.byteOffset or 0) + v.byteLength])).convert("RGB")

    mats = [g.materials[p.material] for p in prims]
    images = []
    for get, blank in ((lambda m: m.pbrMetallicRoughness.baseColorTexture, (128, 128, 128)), (lambda m: m.normalTexture, (128, 128, 255)),
                       (lambda m: m.pbrMetallicRoughness.metallicRoughnessTexture, (0, 200, 0)), (lambda m: m.emissiveTexture, (0, 0, 0))):
        if not any(get(m) for m in mats):
            images.append(None)
            continue
        pics = [picture(get(m), blank) for m in mats]
        side = max(p.height for p in pics)
        cut = round(side * share)
        sheet = Image.new("RGB", (side, side))
        sheet.paste(pics[0].resize((cut, side), Image.LANCZOS), (0, 0))
        for i, p in enumerate(pics[1:]):
            y0, y1 = side * i // more, side * (i + 1) // more
            sheet.paste(p.resize((side - cut, y1 - y0), Image.LANCZOS), (cut, y0))
        f = io.BytesIO()
        sheet.save(f, "JPEG", quality=92)
        images.append(put(f.getvalue()))
    g.images, g.textures = [], []

    def texture(view, kind=gl.TextureInfo):
        if view is None:
            return None
        g.images.append(gl.Image(bufferView=view, mimeType="image/jpeg"))
        g.textures.append(gl.Texture(source=len(g.images) - 1, sampler=0 if g.samplers else None))
        return kind(index=len(g.textures) - 1)

    m = mats[0]
    m.pbrMetallicRoughness.baseColorTexture, m.normalTexture = texture(images[0]), texture(images[1], gl.NormalMaterialTexture)
    m.pbrMetallicRoughness.metallicRoughnessTexture, m.emissiveTexture = texture(images[2]), texture(images[3])
    g.materials = [m]
    keep = next(i for i, x in enumerate(g.meshes) if x.primitives[0] is prims[0])
    drop = [i for i, n in enumerate(g.nodes) if n.mesh is not None and n.mesh != keep]
    assert not any(g.nodes[i].children for i in drop)

    def left(nodes):  # узлы остальных деталей уходят, номера сдвигаются
        return [i - sum(d < i for d in drop) for i in nodes or [] if i not in drop]
    for n in [*g.nodes, *g.scenes]:
        field = "nodes" if isinstance(n, gl.Scene) else "children"
        setattr(n, field, left(getattr(n, field)))
    s = g.skins[0]
    s.joints = left(s.joints)
    s.skeleton = None
    s.inverseBindMatrices = binds
    g.nodes = [n for i, n in enumerate(g.nodes) if i not in drop]
    next(n for n in g.nodes if n.mesh is not None).mesh = 0
    g.meshes = [g.meshes[keep]]
    g.meshes[0].primitives = [gl.Primitive(attributes=gl.Attributes(**joined), indices=faces, material=0)]
    g.bufferViews, g.accessors = views, accs
    g.buffers = [gl.Buffer(byteLength=len(out))]
    g.set_binary_blob(bytes(out))
    g.save_binary(path)


def no_glow(path):
    """Убирает карту свечения: Roblox при загрузке GLB пишет вместо неё битую ссылку (rbxassetid://6), и модель в игре вся серая.
    Светлое должно быть светлым уже в цветной картинке."""
    import pygltflib as gl
    g = gl.GLTF2().load(path)
    blob, lost = g.binary_blob(), set()
    for m in g.materials:
        if m.emissiveTexture:
            lost.add(g.textures[m.emissiveTexture.index].source)
        m.emissiveTexture, m.emissiveFactor = None, [0.0, 0.0, 0.0]
        (m.extensions or {}).pop("KHR_materials_emissive_strength", None)
    for names in (g.extensionsUsed, g.extensionsRequired):
        if names and "KHR_materials_emissive_strength" in names:
            names.remove("KHR_materials_emissive_strength")
    slots = []
    for m in g.materials:
        r = m.pbrMetallicRoughness
        slots += [t for t in (r and r.baseColorTexture, r and r.metallicRoughnessTexture, m.normalTexture, m.occlusionTexture) if t]
    used = sorted({t.index for t in slots})
    for t in slots:
        t.index = used.index(t.index)
    g.textures = [g.textures[i] for i in used]
    pics = sorted({t.source for t in g.textures})
    for t in g.textures:
        t.source = pics.index(t.source)
    dead = {g.images[i].bufferView for i in range(len(g.images)) if i not in pics}
    g.images = [g.images[i] for i in pics]
    out, new, views = bytearray(), {}, []
    for i, v in enumerate(g.bufferViews):
        if i in dead:
            continue
        while len(out) % 4:
            out.append(0)
        data = blob[(v.byteOffset or 0):(v.byteOffset or 0) + v.byteLength]
        new[i], v.byteOffset = len(views), len(out)
        out.extend(data)
        views.append(v)
    for x in [*g.accessors, *g.images]:
        x.bufferView = new[x.bufferView]
    g.bufferViews, g.buffers = views, [gl.Buffer(byteLength=len(out))]
    g.set_binary_blob(bytes(out))
    g.save_binary(path)


def sample(rig, bones, up, action):
    """[кадр][кость] = (поворот, сдвиг) в осях игры относительно родителя"""
    rig.animation_data.action = action
    n = round(action.frame_range[1])
    fps = bpy.context.scene.render.fps
    count, rows = round(n / fps * FPS), []
    home = {b: rig.data.bones[b].matrix_local for b in bones}
    for i in range(count + 1):
        f = i / FPS * fps
        bpy.context.scene.frame_set(int(f), subframe=f % 1)
        now = {b: rig.pose.bones[b].matrix @ home[b].inverted() for b in bones}
        row = {}
        for b in bones:
            d = (now[up[b]].inverted() if up[b] else Matrix.Identity(4)) @ now[b]
            p = home[b].translation
            q = (G.to_4x4() @ d @ G.to_4x4().inverted()).to_quaternion()
            row[b] = (-q if q.w < 0 else q, game(d @ p - p))
        rows.append(row)
    return rows, n / fps


def thin(track, loose=1):
    """Какие кадры оставить, чтобы прямая между ними не ушла от настоящей позы дальше TOL × loose"""
    keep, stack = {0, len(track) - 1}, [(0, len(track) - 1)]
    while stack:
        a, b = stack.pop()
        worst, at = float(loose), None
        for i in range(a + 1, b):
            k = (i - a) / (b - a)
            q, p = track[a][0].slerp(track[b][0], k), track[a][1].lerp(track[b][1], k)
            off = max(q.rotation_difference(track[i][0]).angle, 0)
            off = min(off, 2 * math.pi - off)
            bad = max(off / TOL_ROT, (p - track[i][1]).length / TOL_POS) / k_tol
            if bad > worst:
                worst, at = bad, i
        if at:
            keep.add(at)
            stack += [(a, at), (at, b)]
    return sorted(keep)


def keyed(action):
    """Кости, у которых в действии есть ключи"""
    curves = [c for l in action.layers for s in l.strips for bag in s.channelbags for c in bag.fcurves]
    return {m[1] for c in curves if (m := re.match(r'pose\.bones\["(.+?)"\]', c.data_path))}


def clips(path, look):
    rig, bones, up = open_file(path)
    out = ["-- Движения босса «%s». Файл пишет tools/hdcloud/boss_clips.py из Blender, руками не править." % look,
           "-- rest[кость] = { родитель, точка сустава от пола }; clips[имя] = { len, loop, [кость] = ключи }.",
           "-- cuts — кадры, до которых от прежнего идёт рывок (локоть перекинуло): между ними позу не смешивать.",
           "-- Ключ: кадр (%d в секунду), поворот x, y, z кватерниона × 1000 (w ≥ 0); у костей из moves ещё сдвиг × 1000." % FPS,
           "return {", "\tfps = %d," % FPS, "\trest = {"]
    for b in bones:
        p = game(rig.data.bones[b].head_local)
        out.append('\t\t%s = { "%s", %.3f, %.3f, %.3f },' % (b, up[b] or "", *p))
    out.append("\t},")
    data, moved, count = {}, set(), 0
    loose = {b: rig.data.bones[b].get("loose", 1) for b in bones}
    for a in sorted(bpy.data.actions, key=lambda a: a.name):
        data[a.name] = (*sample(rig, bones, up, a), a.use_cyclic)
        own = [b for b in bones if not a.name.startswith("Face") or b in keyed(a)]
        if not own:
            sys.exit("%s: ключи только у ручек, а клипу лица нужны ключи у самих костей" % a.name)
        data[a.name] += (own,)
        moved |= {b for row in data[a.name][0] for b in own if row[b][1].length > TOL_POS * loose[b]}
    out.append("\tmoves = { %s }," % ", ".join("%s = true" % b for b in bones if b in moved))
    out.append("\tclips = {")
    for name, (rows, length, loop, own) in data.items():
        cuts = [i for i in range(1, len(rows)) if any(abs(rows[i - 1][b][0].dot(rows[i][b][0])) < math.cos(math.radians(45)) for b in own if b not in moved and not b.startswith(SOFT))]
        out.append("\t\t%s = { len = %.3f, loop = %s, %skeys = {" % (name, length, "true" if loop else "false", "cuts = { %s }, " % ", ".join(map(str, cuts)) if cuts else ""))
        for b in own:
            track = [r[b] for r in rows]
            line = []
            for i in thin(track, LOOSE if b.startswith(SOFT) else max(loose[b], 1.7 if look == "paladin" else 1)):
                q, p = track[i]
                line += [i, *(round(c * 1000) for c in (q.x, q.y, q.z))]
                if b in moved:
                    line += [round(c * 1000) for c in p]
            count += len(line)
            out.append("\t\t\t%s = { %s }," % (b, ", ".join(map(str, line))))
        out.append("\t\t} },")
    out += ["\t},", "}", ""]
    os.makedirs(DATA, exist_ok=True)
    to = os.path.join(DATA, look + ".lua")
    open(to, "w", encoding="utf-8").write("\n".join(out))
    print(to, len(data), "клипов,", len(bones), "костей,", count, "чисел,", os.path.getsize(to) // 1024, "КБ, сдвиг у", sorted(moved))


if __name__ == "__main__":
    a = sys.argv[1:]
    if len(a) == 5 and a[0] == "model":
        model(*a[1:])
    elif len(a) == 3 and a[0] == "clips":
        clips(*a[1:])
    else:
        sys.exit(__doc__)
