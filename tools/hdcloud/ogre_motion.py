"""Движения огра-щёголя в Blender: .blend со скелетом и ручками → клипы src/client/OgreClips.lua и OgreShow.lua.

    python3 tools/hdcloud/ogre_motion.py build  ПАПКА ogr.blend     собрать файл заново из ключей ogre_keys.py (стирает правки в нём)
    python3 tools/hdcloud/ogre_motion.py export ogr.blend           перенести движения из файла в игру

ПАПКА — то, что написал ogre_rig.py. Нужен Python с модулем bpy или сам Blender: blender -b -P ogre_motion.py -- export ogr.blend

У каждого движения своё действие (Action). Тело, грудь, голову и челюсть крутят сами кости. Кисть ставит ручка Grip*:
её точка — середина кулака, ось — куда смотрит большой палец (туда же смотрит череп трости). Стопу ставит ручка Step*.
Локти смотрят на Elbow*, колени на Knee*. Кость Cane держит трость в кулаке: сдвиг вдоль неё — где рука взялась.
Живот и подбородок трясутся сами: пружина считается при сборке и ложится обычными ключами.
"""
import math, os, sys

import bpy
from mathutils import Matrix, Quaternion, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ogre_keys as keys  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
FPS, GROUND = 30, -5.0
M = Matrix(((-1, 0, 0), (0, 0, 1), (0, 1, 0)))  # оси игры → оси Blender
MID = {"Body": (0, 0, 0), "Chest": (0, -1.2, .8), "Belly": (0, -.8, -.4), "Head": (0, 2.3, -1.1), "Jaw": (0, 2.55, -1.95), "Chin": (0, 1.75, -2.7)}
SIDE = {"Arm": (2.8, 2.4, .6), "Fore": (4.35, .95, .65), "Hand": (5.75, -.55, .65), "Fing": (6.62, -1.5, .7), "Thumb": (5.8, -1.2, -.1),
        "Leg": (1.75, -2.9, .5), "Shin": (1.85, -3.65, .35), "Foot": (1.9, -4.35, .5)}  # те же, что в ogre_rig.py
UP = {"Chest": "Body", "Belly": "Body", "Head": "Chest", "Jaw": "Head", "Chin": "Jaw", "Arm": "Chest", "Fore": "Arm", "Hand": "Fore",
      "Fing": "Hand", "Thumb": "Hand", "Leg": "Body", "Shin": "Leg", "Foot": "Shin"}
TAIL = {"Body": (0, 1.5, 0), "Chest": (0, 2.2, .3), "Belly": (0, -1.6, -3), "Head": (0, 4.2, -1.6), "Jaw": (0, 2.2, -3.3), "Chin": (0, 1.3, -3.6),
        "Hand": (6.4, -1.4, .7), "Fing": (6.5, -2.5, .7), "Thumb": (5.55, -1.9, -.45), "Foot": (1.9, -4.8, -1.3)}
AT, PARENT, END = dict(MID), {k: UP[k] for k in MID if k in UP}, {}
FIST, THUMBWARD, KNUCKLES = Vector((6.15, -1.85, .60)), Vector((0, 0, -1)), Vector((.3, -.954, 0))  # правый кулак в покое: середина, ось, вперёд
for lr, s in (("L", -1), ("R", 1)):
    for k, p in SIDE.items():
        AT[k + lr] = (s * p[0], p[1], p[2])
        PARENT[k + lr] = UP[k] + (lr if UP[k] in SIDE else "")
        if k in TAIL:
            END[k + lr] = (s * TAIL[k][0], *TAIL[k][1:])
        else:
            q = SIDE[{"Arm": "Fore", "Fore": "Hand", "Leg": "Shin", "Shin": "Foot"}[k]]
            END[k + lr] = (s * q[0], q[1], q[2])
END.update({k: v for k, v in TAIL.items() if k in MID})
NAMES = list(AT)
AT["Cane"], PARENT["Cane"] = tuple(FIST), "HandR"


def vec(p):
    return M @ Vector(p)


def euler(r):  # повороты порядка CFrame.Angles: X, потом Y, потом Z своих осей
    return Matrix.Rotation(r[0], 3, "X") @ Matrix.Rotation(r[1], 3, "Y") @ Matrix.Rotation(r[2], 3, "Z")


def angles(R):
    return [math.atan2(-R[1][2], R[2][2]), math.asin(max(-1, min(1, R[0][2]))), math.atan2(-R[0][1], R[0][0])]


def frame(axis, ahead):  # поворот, у которого Y — вдоль axis, а -Z ближе всего к ahead
    y = Vector(axis).normalized()
    z = -Vector(ahead)
    z = (z - y * z.dot(y)).normalized()
    return Matrix((y.cross(z), y, z)).transposed()


def grip(lr, axis, ahead):  # поворот кисти от покоя: большой палец по axis, костяшки к ahead
    k = Vector((KNUCKLES.x if lr == "R" else -KNUCKLES.x, KNUCKLES.y, KNUCKLES.z))
    return frame(axis, ahead) @ frame(THUMBWARD, k).transposed()


# ---------------------------------------------------------------- сборка
def build(folder, out):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.fps = FPS

    def load(name, title):
        old = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=os.path.join(folder, name, "model.glb"))
        new = [o for o in bpy.data.objects if o not in old]
        mesh = max((o for o in new if o.type == "MESH"), key=lambda o: len(o.data.vertices))
        w = mesh.matrix_world.copy()
        for mod in list(mesh.modifiers):
            mesh.modifiers.remove(mod)
        mesh.parent = None
        mesh.data.transform(w)
        mesh.matrix_world = Matrix()
        for o in new:
            if o != mesh:
                bpy.data.objects.remove(o)
        mesh.name = title
        return mesh
    body, stick = load("Creep_Ogre", "Огр"), load("Creep_OgreCane", "Трость")
    for o in list(bpy.data.objects):
        if o not in (body, stick):
            bpy.data.objects.remove(o)
    data = bpy.data.armatures.new("Скелет")
    rig = bpy.data.objects.new("Скелет", data)
    scene.collection.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    E = data.edit_bones

    def bone(name, head, tail, up=None, deform=True, roll=None):
        b = E.new(name)
        b.head, b.tail, b.use_deform = vec(head), vec(tail), deform
        b.align_roll(vec(roll) if roll else vec((0, 1, 0)) if abs((b.tail - b.head).normalized().z) < .7 else vec((0, 0, -1)))
        if up:
            b.parent = E[up]
    for n in NAMES:
        bone(n, AT[n], END[n], PARENT.get(n))
    for lr, s in (("L", -1), ("R", 1)):
        f = Vector((s * FIST.x, FIST.y, FIST.z))
        bone("Grip" + lr, f, f + THUMBWARD * 1.4, None, False)
        h = Vector(AT["Hand" + lr])
        bone("Wrist" + lr, h, h + Vector((0, 0, -.4)), "Grip" + lr, False)
        bone("Palm" + lr, h, END["Hand" + lr], "Grip" + lr, False)
        e = Vector((s * 7.5, -2.5, 6))
        bone("Elbow" + lr, e, e + Vector((0, .8, 0)), "Chest", False)
        f = Vector(AT["Foot" + lr])
        bone("Step" + lr, f, f + Vector((0, 0, -2)), None, False)
        bone("Heel" + lr, f, END["Foot" + lr], "Step" + lr, False)
        k = Vector((s * 2.6, -3.0, -7))
        bone("Knee" + lr, k, k + Vector((0, .8, 0)), "Body", False)
    bone("Cane", FIST, FIST + THUMBWARD * 1.2, "HandR", True, -KNUCKLES)
    bpy.ops.object.mode_set(mode="OBJECT")
    mod = body.modifiers.new("Скелет", "ARMATURE")
    mod.object = rig
    # трость: в покое лежит в кулаке, череп по большому пальцу, лицом по костяшкам
    R = M @ frame(THUMBWARD, KNUCKLES) @ M.transposed()
    stick.data.transform(Matrix.Translation(vec(FIST)) @ R.to_4x4())
    stick.vertex_groups.clear()
    stick.vertex_groups.new(name="Cane").add(range(len(stick.data.vertices)), 1, "REPLACE")
    mod = stick.modifiers.new("Скелет", "ARMATURE")
    mod.object = rig
    body.parent = stick.parent = rig
    for name in ("Ручки", "Кости", "Конечности"):
        data.collections.new(name)
    for b in data.bones:
        part = b.name[:-1]
        hand = part in ("Grip", "Step", "Elbow", "Knee", "Wrist", "Palm", "Heel")
        limb = part in SIDE and part not in ("Fing", "Thumb")
        data.collections["Ручки" if hand else "Конечности" if limb else "Кости"].assign(b)
        b.color.palette = "THEME09" if hand else "THEME04" if not limb else "THEME08"
    data.collections["Конечности"].is_visible = False
    data.display_type = "STICK"
    rig.show_in_front = True
    P = rig.pose.bones
    for lr in "LR":
        for low, goal, pole in (("Fore", "Wrist", "Elbow"), ("Shin", "Step", "Knee")):
            c = P[low + lr].constraints.new("IK")
            c.target, c.subtarget, c.chain_count, c.pole_target, c.pole_subtarget = rig, goal + lr, 2, rig, pole + lr
            c.use_stretch = False
            aim(rig, c, "Arm" + lr if low == "Fore" else "Leg" + lr, low + lr, pole + lr, goal + lr)
        for end, goal in (("Hand", "Palm"), ("Foot", "Heel")):
            c = P[end + lr].constraints.new("COPY_ROTATION")
            c.target, c.subtarget = rig, goal + lr
        for n in ("Wrist", "Palm", "Heel"):
            data.bones[n + lr].hide = True
    for b in P:
        b.rotation_mode = "QUATERNION"
    rig.animation_data_create()
    for name, clip in keys.CLIPS.items():
        action(rig, name, clip)
    act = bpy.data.actions["Idle"]
    rig.animation_data.action = act
    scene.frame_start, scene.frame_end = 0, int(act.frame_end) - 1
    light = bpy.data.objects.new("Солнце", bpy.data.lights.new("Солнце", "SUN"))
    light.data.energy, light.rotation_euler = 3, (.7, .2, .5)
    scene.collection.objects.link(light)
    bpy.ops.mesh.primitive_plane_add(size=60, location=(0, 0, GROUND))
    bpy.context.object.name = "Земля"
    bpy.context.object.hide_select = True
    bpy.ops.file.pack_all()
    bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(out), compress=True)
    print("собран", out)


def aim(rig, c, top, low, pole, goal):
    """Подбирает pole_angle: сгиб должен смотреть ровно на Elbow или Knee."""
    P, view = rig.pose.bones, bpy.context.view_layer
    g = P[goal] if goal.startswith("Step") else P["Grip" + goal[-1]]
    g.location = g.bone.matrix_local.to_3x3().transposed() @ (vec((0, 1.2, -1.0)) if goal.startswith("Step") else vec((0, 1.5, -2)))  # согнуть, чтобы было видно

    def miss(a):
        c.pole_angle = a
        view.update()
        s, e, w = P[top].head, P[low].head, P[low].tail
        d = (w - s).normalized()
        flat = lambda v: (v - d * v.dot(d)).normalized()
        return -flat(e - s).dot(flat(P[pole].head - s))
    best = min((math.radians(k) for k in range(-180, 180, 15)), key=miss)
    for step in (5, 1):
        best = min((best + math.radians(k * step) for k in range(-3, 4)), key=miss)
    c.pole_angle = best
    g.location = (0, 0, 0)
    view.update()


def carrier(rig, where, f):  # рамка кисти в кадре f: грудь, тело или земля, в осях игры
    if where == "W":
        return Matrix()
    bpy.context.scene.frame_set(int(f), subframe=f - int(f))
    b, m4 = rig.pose.bones["Chest" if where == "C" else "Body"], M.to_4x4()
    return m4.transposed() @ (b.matrix @ b.bone.matrix_local.inverted()) @ m4


def follow(rig, rows, loop):
    """Пока тело быстро крутится, между ключами кисти добавляются свои, чтобы рука шла с ним по дуге, а не по прямой."""
    out = []
    for i, r in enumerate(rows):
        out.append(r)
        n = rows[i + 1] if i + 1 < len(rows) else None
        if loop or not n or r[4] != n[4] or r[4] == "W":
            continue
        a, b = r[0] * FPS, n[0] * FPS
        path, last, k = 0, carrier(rig, r[4], a).to_quaternion(), a + 1
        while k < b:
            q = carrier(rig, r[4], k).to_quaternion()
            path, last, k = path + last.rotation_difference(q).angle, q, k + 1
        if path < .3:
            continue
        steps = max(2, round((b - a) / 1.5))
        for j in range(1, steps):
            u = j / steps
            mix = lambda p, q: tuple(x + (y - x) * u for x, y in zip(p, q))
            out.append((r[0] + (n[0] - r[0]) * u, mix(r[1], n[1]), mix(r[2], n[2]), mix(r[3], n[3]), r[4]))
    return out


def action(rig, name, clip):
    """clip: len (с), loop, и дорожки ключей; время — секунды. Кисти: (t, точка, ось, вперёд, рамка), рамка C грудь, B тело, W земля."""
    scene, P = bpy.context.scene, rig.pose.bones
    act = bpy.data.actions.new(name)
    act.use_fake_user = True
    frames = clip["len"] * FPS
    act["loop"], act["shares"], act["file"] = clip.get("loop", False), clip.get("shares", False), clip.get("file", "Clips")
    rig.animation_data.action = act
    for b in P:
        b.matrix_basis = Matrix()

    def put(b, f, turn=None, shift=None, last={}):
        rest = b.bone.matrix_local.to_3x3()
        if turn is not None:
            q = (rest.transposed() @ (M @ turn @ M.transposed()) @ rest).to_quaternion()
            k = (name, b.name)
            if k in last and last[k].dot(q) < 0:
                q.negate()
            last[k] = q
            b.rotation_quaternion = q
            b.keyframe_insert("rotation_quaternion", frame=f)
        if shift is not None:
            b.location = rest.transposed() @ vec(shift)
            b.keyframe_insert("location", frame=f)
    T = clip["tracks"]
    for r in T.get("Body", [(0, 0, 0, 0, 0, 0, 0)]):
        put(P["Body"], r[0] * FPS, euler(r[4:7]), r[1:4])
    for n in ("Chest", "Head", "Belly", "Chin"):
        for r in T.get(n, [(0, 0, 0, 0)] if n in ("Chest", "Head") else []):
            put(P[n], r[0] * FPS, euler(r[1:4]))
    for r in T.get("Jaw", [(0, 0)]):
        put(P["Jaw"], r[0] * FPS, euler((-r[1], 0, 0)))
    tidy(act, frames)  # кисти в рамке груди читают уже готовое тело
    for lr, s in (("L", -1), ("R", 1)):
        for t, at, axis, ahead, where in follow(rig, T["Grip" + lr], act["loop"]):
            f = t * FPS
            G = carrier(rig, where, f)
            R = G.to_3x3() @ grip(lr, axis, ahead)
            put(P["Grip" + lr], f, R, G @ Vector(at) - Vector((s * FIST.x, FIST.y, FIST.z)))
        for t, curl, thumb in T.get("Curl" + lr, [(0, .75, .5) if lr == "R" else (0, .1, .1)]):
            put(P["Fing" + lr], t * FPS, euler((0, 0, -s * curl)))
            put(P["Thumb" + lr], t * FPS, euler((0, 0, -s * thumb * .3)) @ euler((-.5 * thumb, 0, 0)))
        for r in T.get("Step" + lr, [(0, 0, 0, 0, 0, 0, 0)]):
            put(P["Step" + lr], r[0] * FPS, euler(r[4:7]), r[1:4])
        for r in T.get("Elbow" + lr, []):
            put(P["Elbow" + lr], r[0] * FPS, None, r[1:4])
    for t, hold, twirl, roll, *tilt in T.get("Cane", [(0, .6, 0, 0)]):  # где рука на трости, вращение в пальцах, поворот вокруг своей оси
        b = P["Cane"]
        turn = Matrix.Rotation(twirl, 3, "Z") @ Matrix.Rotation(-sum(tilt), 3, "X") @ Matrix.Rotation(roll, 3, "Y")
        last = b.rotation_quaternion.copy()
        q = turn.to_quaternion()
        if last.dot(q) < 0:
            q.negate()
        b.rotation_quaternion = q
        b.location = turn @ Vector((0, -hold, 0))
        b.keyframe_insert("rotation_quaternion", frame=t * FPS)
        b.keyframe_insert("location", frame=t * FPS)
    tidy(act, frames)
    act.use_frame_range = True
    act.frame_start, act.frame_end, act.use_cyclic = 0, frames, act["loop"]
    if clip.get("wobble", 1):
        wobble(rig, act, frames, T)


def curves(act):
    for layer in act.layers:
        for strip in layer.strips:
            for bag in strip.channelbags:
                yield from bag.fcurves


def tidy(act, frames):
    for fc in curves(act):
        if act["loop"] and fc.keyframe_points[0].co.x >= 0 and len(fc.keyframe_points) > 1:
            pts = [tuple(k.co) for k in fc.keyframe_points if -.01 <= k.co.x < frames - .01]
            for x, y in pts[-2:]:
                fc.keyframe_points.insert(x - frames, y)
            for x, y in pts[:2]:
                fc.keyframe_points.insert(x + frames, y)
        for k in fc.keyframe_points:
            k.interpolation = "BEZIER"
            k.handle_left_type = k.handle_right_type = "AUTO_CLAMPED"
        fc.update()


def wobble(rig, act, frames, T):
    """Живот и подбородок — грузы на пружинах: отстают от тела и докачиваются после него."""
    scene, P = bpy.context.scene, rig.pose.bones
    n = max(2, round(frames))
    spots = {"Belly": (Vector((0, -1.6, -3)), 11.0, .20, .30, .034, "Body"), "Chin": (Vector((0, 1.4, -3.5)), 15.0, .18, .34, .030, "Jaw")}
    track = {k: [] for k in spots}
    for i in range(n + 1):
        scene.frame_set(i)
        for k, (p, *_, up) in spots.items():
            b = P[up]
            D = b.matrix @ b.bone.matrix_local.inverted()
            track[k].append((M.transposed() @ (D @ vec(p)), (M.transposed() @ D.to_3x3() @ M).copy()))
    for k, (p, w, z, top, gain, up) in spots.items():
        if k in T:
            continue
        x, v, out = Vector(), Vector(), []
        pos, sub, dt = track[k], 4, 1 / FPS / 4
        at = lambda i: pos[i % n][0] if act["loop"] else pos[max(0, min(n, i))][0]
        for i in range(-2 * n if act["loop"] else 0, n + 1):
            a = (at(i + 1) - 2 * at(i) + at(i - 1)) * FPS * FPS
            a = pos[i % n if act["loop"] else i][1].transposed() @ a
            a = a * min(1, 260 / max(a.length, 1e-6))
            for _ in range(sub):
                v += (-a - w * w * x - 2 * z * w * v) * dt
                x += v * dt
            if i >= 0:
                out.append(x.copy())
        for i, x in enumerate(out):
            if i % 2 and i != n:
                continue
            lim = lambda q: top * math.tanh(q / top)
            r = euler((lim(x.y * gain * 22), lim(-x.x * gain * 22), 0))
            b = P[k]
            rest = b.bone.matrix_local.to_3x3()
            b.rotation_quaternion = (rest.transposed() @ (M @ r @ M.transposed()) @ rest).to_quaternion()
            b.keyframe_insert("rotation_quaternion", frame=i)


# ---------------------------------------------------------------- перенос в игру
ORDER = NAMES + ["Cane"]


def sample(rig):
    """Числа кадра: сдвиг тела, повороты всех костей относительно старших, трость относительно кисти."""
    D, A = {}, {}
    for n in ORDER:
        b = rig.pose.bones[n]
        rest = b.bone.matrix_local
        D[n] = M.transposed() @ (b.matrix.to_3x3().normalized() @ rest.to_3x3().transposed()) @ M
        A[n] = M.transposed() @ b.matrix.translation
    row = list(A["Body"])
    for n in NAMES:
        row += angles(D[PARENT[n]].transposed() @ D[n]) if n in PARENT else angles(D[n])
    h = D["HandR"]
    at = h.transposed() @ (A["Cane"] - A["HandR"]) + Vector(AT["HandR"])
    return row + list(at) + angles(h.transposed() @ D["Cane"])


def frames_of(rig, act):
    scene = bpy.context.scene
    rig.animation_data.action = act
    n = round(act.frame_end)
    rows = []
    for i in range(n + 1):
        scene.frame_set(i)
        rows.append(sample(rig))
    for c in range(3, len(rows[0])):  # углы без скачков через пол-оборота
        if 3 + 3 * len(NAMES) <= c < 6 + 3 * len(NAMES):
            continue
        for i in range(1, len(rows)):
            rows[i][c] += round((rows[i - 1][c] - rows[i][c]) / (2 * math.pi)) * 2 * math.pi
    return rows


def thin(v, eps):
    """Лишние ключи убираются: между оставшимися игра идёт по прямой, ошибка не больше eps."""
    keep, stack = {0, len(v) - 1}, [(0, len(v) - 1)]
    while stack:
        a, b = stack.pop()
        if b - a < 2:
            continue
        worst, at = max((abs(v[i] - (v[a] + (v[b] - v[a]) * (i - a) / (b - a))), i) for i in range(a + 1, b))
        if worst > eps:
            keep.add(at)
            stack += [(a, at), (at, b)]
    return sorted(keep)


def export(path, out=None):
    bpy.ops.wm.open_mainfile(filepath=os.path.abspath(path))
    rig = next(o for o in bpy.data.objects if o.type == "ARMATURE" and "GripR" in o.pose.bones)
    files = {}
    for act in bpy.data.actions:
        if "file" not in act:
            continue
        rows = frames_of(rig, act)
        lines = []
        for c in range(len(rows[0])):
            v = [round(r[c] * 1000) for r in rows]
            if max(map(abs, v)) < 4:
                continue
            ks = [0] if max(v) - min(v) < 6 else thin(v, 9 if c >= 3 else 12)
            lines.append("[%d]={%s}" % (c + 1, ",".join("%d,%d" % (k, v[k]) for k in ks)))
        files.setdefault(act["file"], []).append((act.name, "\t%s = { len = %.3f, loop = %s, n = %d,\n\t\t%s },\n" % (
            act.name, act.frame_end / FPS, "true" if act["loop"] else "false", len(rows) - 1, ",".join(lines))))
        print("%-14s %.2f с" % (act.name, act.frame_end / FPS))
    for f, clips in files.items():
        p = os.path.join(out or os.path.join(ROOT, "src", "client"), "Ogre%s.lua" % f)
        with open(p, "w", encoding="utf8") as w:
            w.write('-- ModuleScript "Ogre%s" -> StarterPlayerScripts.Client\n-- Движения огра из Blender. Пишет tools/hdcloud/ogre_motion.py, руками не править.\n' % f)
            w.write("-- [канал] = { кадр, число × 1000, ... }; 30 кадров в секунду, между ключами по прямой. Порядок каналов — в OgrePose.\nreturn {\n")
            w.write("".join(t for _, t in sorted(clips)) + "}\n")
        print(p, os.path.getsize(p) // 1024, "КБ")


if __name__ == "__main__":
    a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    if len(a) == 3 and a[0] == "build":
        build(a[1], a[2])
    elif len(a) in (2, 3) and a[0] == "export":
        export(*a[1:])
    else:
        sys.exit(__doc__)
