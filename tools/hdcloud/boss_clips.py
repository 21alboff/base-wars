"""Движения босса из Blender в игру: модель со скелетом и клипы для src/client/BossClips.lua.

    python3 tools/hdcloud/boss_clips.py model ФАЙЛ.blend Boss_Minotaur 8 ПАПКА        ПАПКА/Boss_Minotaur/model.glb и строка CreepShapes.lua;
                                                                                      8 — высота середины каркаса (RootHeight)
    python3 tools/hdcloud/boss_clips.py clips ФАЙЛ.blend minotaur                     src/client/BossClipData/minotaur.lua

Нужен Python с модулем bpy (pip install bpy). В файле одна арматура; в игру идут только кости с галочкой Deform, ручки
и вспомогательные кости остаются в Blender. Каждое действие (Action) — отдельный клип под своим именем.
Действие с именем Face… — лицо, второй слой поверх тела: в клип идут только кости, у которых в нём есть ключи.

Поворот кости пишется в осях игры (перёд −Z, правый бок +X, верх +Y) относительно родителя, как Motor6D.Transform.
Лишние кадры выброшены: остаются те, без которых поза ушла бы дальше TOL.
"""
import math, os, re, sys

import bpy
from mathutils import Matrix, Quaternion, Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
SHAPES = os.path.join(ROOT, "src", "shared", "CreepShapes.lua")
DATA = os.path.join(ROOT, "src", "client", "BossClipData")
G = Matrix(((-1, 0, 0), (0, 0, 1), (0, 1, 0)))  # оси Blender → оси игры
TOL_ROT, TOL_POS = math.radians(0.7), 0.02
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
    size, mid = hi - lo, (hi + lo) / 2 - Vector((0, float(middle), 0))
    row = '\t["%s"] = { size = { %.3f, %.3f, %.3f }, center = { %.3f, %.3f, %.3f } },\n' % (name, *size, *mid)
    text = open(SHAPES, encoding="utf-8").read()
    old = re.compile(r'\t\["%s"\] = .*\n' % re.escape(name))
    text = old.sub(row, text) if old.search(text) else re.sub(r"\n}\s*$", "\n" + row + "}\n", text)
    open(SHAPES, "w", encoding="utf-8").write(text)
    print(row.strip(), len(bones), "костей", sum(len(p.vertices) - 2 for o in meshes for p in o.data.polygons), "треугольников")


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


def thin(track):
    """Какие кадры оставить, чтобы прямая между ними не ушла от настоящей позы дальше TOL"""
    keep, stack = {0, len(track) - 1}, [(0, len(track) - 1)]
    while stack:
        a, b = stack.pop()
        worst, at = 1.0, None
        for i in range(a + 1, b):
            k = (i - a) / (b - a)
            q, p = track[a][0].slerp(track[b][0], k), track[a][1].lerp(track[b][1], k)
            off = max(q.rotation_difference(track[i][0]).angle, 0)
            off = min(off, 2 * math.pi - off)
            bad = max(off / TOL_ROT, (p - track[i][1]).length / TOL_POS)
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
           "-- Ключ: кадр (%d в секунду), поворот x, y, z кватерниона × 1000 (w ≥ 0); у костей из moves ещё сдвиг × 1000." % FPS,
           "return {", "\tfps = %d," % FPS, "\trest = {"]
    for b in bones:
        p = game(rig.data.bones[b].head_local)
        out.append('\t\t%s = { "%s", %.3f, %.3f, %.3f },' % (b, up[b] or "", *p))
    out.append("\t},")
    data, moved, count = {}, set(), 0
    for a in sorted(bpy.data.actions, key=lambda a: a.name):
        data[a.name] = (*sample(rig, bones, up, a), a.use_cyclic)
        own = [b for b in bones if not a.name.startswith("Face") or b in keyed(a)]
        if not own:
            sys.exit("%s: ключи только у ручек, а клипу лица нужны ключи у самих костей" % a.name)
        data[a.name] += (own,)
        moved |= {b for row in data[a.name][0] for b in own if row[b][1].length > TOL_POS}
    out.append("\tmoves = { %s }," % ", ".join("%s = true" % b for b in bones if b in moved))
    out.append("\tclips = {")
    for name, (rows, length, loop, own) in data.items():
        out.append("\t\t%s = { len = %.3f, loop = %s, keys = {" % (name, length, "true" if loop else "false"))
        for b in own:
            track = [r[b] for r in rows]
            line = []
            for i in thin(track):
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
