"""Движения крысолюдов-носильщиков в Blender: ключи ниже → krysolyud.blend → src/client/PorterClips.lua.

    python3 tools/hdcloud/porter_motion.py build  krysolyud.blend КУДА.blend     поставить движения на скелет (porter_rig.py)
    python3 tools/hdcloud/porter_motion.py export КУДА.blend                     перенести их из файла в игру

Нужен bpy. Два действия (Action): Carry — петля в 4 доли, несёт жердь на правом плече; Act — с 11-й по 26-ю долю музыки:
ставит трон, дважды подпрыгивает от стука трости и ещё раз, когда огр спрыгнул, дрожит, выглядывает, подтанцовывает, разворачивается и снова поднимает
жердь, уже левым плечом. Дальше игра играет Carry зеркально. Доля 0,375 с (160 ударов в минуту), 8 кадров на долю.
Правки ключей в Blender забирает export. Сцена и высота жерди — src/client/ThroneShow.lua: числа POLE_* там те же.

Всё в осях модели: рост 1, перёд -Y, верх +Z, левый бок +X. Поворот кости — относительно старшей.
"""
import math, os, sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import porter_rig  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.path.join(ROOT, "src", "client", "PorterClips.lua")
S = porter_rig.HEIGHT  # стадов в единице модели
PER = 8  # кадров на долю
START, END = 11, 26  # доли, которые занимает Act
POLE_X = -.95 / S  # жердь справа от носильщика
POLE_LOW, POLE_HIGH = 1.176 / S, 4.0 / S  # середина жерди: трон на песке и на плечах
STRIDE = 3.5 / S  # столько проходит за долю (два шага)

BONES = porter_rig.bones()
HEAD = {n: np.array(b[0], float) for n, b in BONES.items()}
TAIL = {n: np.array(b[1], float) for n, b in BONES.items()}
UP = {n: b[2] for n, b in BONES.items()}
ORDER = []
while len(ORDER) < len(BONES):
    ORDER += [n for n in BONES if n not in ORDER and (UP[n] is None or UP[n] in ORDER)]


# ---------------------------------------------------------------- повороты
def rot(x=0, y=0, z=0):
    """Наклон вперёд-назад (x > 0 — назад, лицом вверх), крен и поворот, радианы."""
    cx, sx, cy, sy, cz, sz = math.cos(x), -math.sin(x), math.cos(y), math.sin(y), math.cos(z), math.sin(z)
    X = np.array(((1, 0, 0), (0, cx, -sx), (0, sx, cx)))
    Y = np.array(((cy, 0, sy), (0, 1, 0), (-sy, 0, cy)))
    Z = np.array(((cz, -sz, 0), (sz, cz, 0), (0, 0, 1)))
    return Z @ X @ Y


def unit(v):
    return v / max(1e-9, np.linalg.norm(v))


def frame(d, n):
    d = unit(d)
    n = unit(n - d * n.dot(d))
    return np.stack((d, n, np.cross(d, n)), 1)


def vec(R):
    """Матрица → вектор поворота."""
    a = math.acos(max(-1, min(1, (np.trace(R) - 1) / 2)))
    w = np.array((R[2, 1] - R[1, 2], R[0, 2] - R[2, 0], R[1, 0] - R[0, 1]))
    if a < 1e-6:
        return w / 2
    if a > math.pi - 1e-3:
        q, _, _ = np.linalg.svd(R + np.eye(3))
        v = q[:, 0] * a
        return v if v.dot(w) >= 0 else -v
    return w * a / (2 * math.sin(a))


def smooth(x):
    x = max(0., min(1., x))
    return x * x * (3 - 2 * x)


class Track:
    """Ключи (доля, числа…): между ними плавно, вторая запись хода: 'in' разгон, 'out' торможение."""
    def __init__(self, *keys):
        self.k = [(k[0], np.array(k[1], float), k[2] if len(k) > 2 else "") for k in keys]

    def __call__(self, t):
        k = self.k
        if t <= k[0][0]:
            return k[0][1]
        for a, b in zip(k, k[1:]):
            if t < b[0]:
                u = (t - a[0]) / (b[0] - a[0])
                u = u * u if b[2] == "in" else 1 - (1 - u) ** 2 if b[2] == "out" else smooth(u)
                return a[1] + (b[1] - a[1]) * u
        return k[-1][1]


# ---------------------------------------------------------------- поза
class Pose:
    """root — сдвиг и поворот всего носильщика, hips — сдвиг таза, turn[кость] — свой поворот,
    foot[L/R] — (место носка, высота пятки), hand[L/R] — (место запястья, куда локоть, вес)."""
    def __init__(self):
        self.root, self.yaw, self.hips = np.zeros(3), 0., np.zeros(3)
        self.turn, self.foot, self.hand = {}, {}, {}
        self.grip = {"L": 0., "R": 0.}

    def add(self, name, x=0, y=0, z=0):
        self.turn[name] = self.turn.get(name, np.eye(3)) @ rot(x, y, z)

    def solve(self):
        """Повороты костей относительно старших и сдвиг таза."""
        G, P, M = {}, {}, {}
        for n in ORDER:
            p = UP[n]
            Gp = G[p] if p else np.eye(3)
            P[n] = P[p] + Gp @ (HEAD[n] - HEAD[p]) if p else HEAD[n] + self.hips
            if n in M:  # уже решено обратной задачей
                G[n] = Gp @ M[n]
                continue
            G[n] = Gp @ self.turn.get(n, np.eye(3))
            M[n] = Gp.T @ G[n]
            side = n[-1]
            if n[:-1] == "Clav" and side in self.hand:
                goal, hint, w = self.hand[side]
                self.reach(G, P, M, ("UpArm" + side, "LoArm" + side, "Hand" + side), n, goal, hint, w)
            if n == "Hips":
                for s in "LR":
                    toe, lift, out = self.foot.get(s, (None, 0, 0))
                    toe = HEAD["Toe" + s] if toe is None else toe
                    F = rot(-lift, 0, out)
                    ankle = toe - F @ (HEAD["Toe" + s] - HEAD["Foot" + s])
                    knee = np.array(((.25 if s == "L" else -.25), -1, .1))
                    self.reach(G, P, M, ("Thigh" + s, "Shin" + s, "Foot" + s), "Hips", ankle, knee, 1)
                    shin = G["Hips"] @ M["Thigh" + s] @ M["Shin" + s]
                    M["Foot" + s] = shin.T @ F
                    M["Toe" + s] = rot(lift * .9 if lift > 0 else 0)
        return M

    @staticmethod
    def reach(G, P, M, chain, base, goal, hint, w):
        a, b, c = chain
        Gp = G[base]
        A = P[base] + Gp @ (HEAD[a] - HEAD[base])
        la, lb = np.linalg.norm(HEAD[b] - HEAD[a]), np.linalg.norm(HEAD[c] - HEAD[b])
        d = goal - A
        L = min(np.linalg.norm(d), (la + lb) * .998)
        d = unit(d)
        k = (la * la + L * L - lb * lb) / (2 * L)
        h = math.sqrt(max(0, la * la - k * k))
        n = unit(hint - d * hint.dot(d))
        E, C = A + d * k + n * h, A + d * L
        # плоскость сгиба в покое и в позе; почти прямую в покое конечность гнём туда же, куда зовёт hint
        ra, rb = HEAD[b] - HEAD[a], HEAD[c] - HEAD[b]
        rn = unit(np.cross(ra, rb))
        pn = unit(np.cross(E - A, C - E)) if h > 1e-5 else unit(np.cross(d, -n))
        Ga = frame(E - A, pn) @ frame(ra, rn).T
        Gb = frame(C - E, pn) @ frame(rb, rn).T
        Ma, Mb = Gp.T @ Ga, Ga.T @ Gb
        if w < 1:
            from mathutils import Matrix
            mix = lambda R: np.array(Matrix(np.eye(3)).to_quaternion().slerp(Matrix(R).to_quaternion(), w).to_matrix())
            Ma, Mb = mix(Ma), mix(Mb)
        M[a], M[b] = Ma, Mb


def mirrored(pose):
    m = Pose()
    F = np.diag((-1., 1, 1))
    m.root, m.yaw, m.hips = F @ pose.root, -pose.yaw, F @ pose.hips
    swap = lambda n: n[:-1] + {"L": "R", "R": "L"}[n[-1]] if n[-1] in "LR" and n[:-1] in porter_rig.SIDE else n
    m.turn = {swap(n): F @ R @ F for n, R in pose.turn.items()}
    other = {"L": "R", "R": "L"}
    m.foot = {other[s]: (F @ a, b, -c) for s, (a, b, c) in pose.foot.items()}
    m.hand = {other[s]: (F @ a, F @ b, c) for s, (a, b, c) in pose.hand.items()}
    m.grip = {other[s]: g for s, g in pose.grip.items()}
    return m


def tail(p, t, amp=.22, lift=0.):
    for i in range(1, 5):
        p.add("Tail%d" % i, x=-lift * (.35 if i > 1 else 1), z=amp * (.5 + .25 * i) * math.sin(t * math.pi - i * .8))


def fist(p, s, k):
    """Пальцы сжаты: кость Fingers гнётся к ладони."""
    p.add("Fingers" + s, y=(1 if s == "L" else -1) * 1.1 * k)


# ---------------------------------------------------------------- походка с жердью
def steps(p, u, speed=1., high=.085, wide=.0):
    """Семенящий бег: u — фаза в парах шагов, стопа стоит половину круга."""
    duty, sweep = .5, STRIDE * .5 * speed
    for s, off, x in (("L", 0., 1), ("R", .5, -1)):
        f = (u + off) % 1
        base = HEAD["Toe" + s] + np.array((x * (wide - .055), .055, 0))
        if f < duty:
            k = f / duty
            y, z, lift = -sweep / 2 + sweep * k, 0, .55 * max(0, k - .55) / .45 * speed
        else:
            k = (f - duty) / (1 - duty)
            y, z, lift = sweep / 2 - sweep * smooth(k), high * math.sin(math.pi * k), .55 * speed * (1 - k) ** 2 - .25 * speed * math.sin(math.pi * k) * k
        p.foot[s] = (base + np.array((0, y, z)), lift, x * .12)


def loaded(p, t, pole, effort=1.):
    """Жердь на правом плече: спина согнута, правая рука держит жердь перед плечом, голова отклонена от неё."""
    e = effort
    p.hips = p.hips + np.array((.015, .02, -.055)) * e
    p.add("Hips", x=-.10 * e)
    p.add("Spine", x=-.13 * e, y=.05 * e)
    p.add("Chest", x=-.10 * e, y=.05 * e, z=-.08 * e)
    p.add("ClavR", y=.12 * e)
    p.add("Neck", x=.16 * e, y=.10 * e, z=.10 * e)
    p.add("Head", x=.16 * e, y=.12 * e, z=.10 * e)
    p.hand["R"] = (np.array((POLE_X - .085, -.17, pole - .055)), np.array((-.9, .15, -.8)), 1.)
    fist(p, "R", 1)


def carry(t):
    p = Pose()
    u = t % 1
    steps(p, u)
    beat = math.cos(4 * math.pi * (u - .1))  # два приседания на долю
    p.hips = np.array((.012 * math.sin(2 * math.pi * u), 0, .010 * beat))
    loaded(p, t, POLE_HIGH)
    p.add("Hips", y=.05 * math.sin(2 * math.pi * u), z=.13 * math.sin(2 * math.pi * u))
    p.add("Chest", z=-.16 * math.sin(2 * math.pi * u), x=.03 * beat)
    p.add("Head", x=-.06 * beat - .05 * math.cos(math.pi * t), y=.05 * math.sin(math.pi * t / 2))
    # левая рука помогает: раз в четыре доли утирает лоб
    wipe = smooth((t - 1.6) / .5) * (1 - smooth((t - 3.1) / .5))
    swing = math.sin(2 * math.pi * u)
    a = np.array((.29, -.10 - .10 * swing, .50 + .03 * swing))
    b = np.array((.115 + .05 * math.sin(2 * math.pi * t), -.235, .845))
    p.hand["L"] = (a + (b - a) * wipe, np.array((.9, .5, -.4)), 1.)
    fist(p, "L", .7 * (1 - wipe))
    tail(p, t * 2, .20, -.25)
    for s in "LR":
        p.add("Ear" + s, x=.18 * math.cos(4 * math.pi * u - 1))
    return p


# ---------------------------------------------------------------- сценка: 11…26
def stand(p, wide=.0, back=0.):
    for s, x in (("L", 1), ("R", -1)):
        p.foot[s] = (HEAD["Toe" + s] + np.array((x * (wide - .02), .03 + back, 0)), 0, x * .25)


def lower(t):
    """Трон ставят: жердь с плеч до песка к удару на 12-й доле. Игра берёт ту же кривую."""
    return POLE_HIGH + (POLE_LOW - POLE_HIGH) * max(0, min(1, (t - 11.15) / .85)) ** 1.7


def put(t, off=0.):
    """11…13: присел с жердью, отпустил, выпрямился и отряхнул лапы."""
    p = Pose()
    pole = lower(t)
    k = (POLE_HIGH - pole) / (POLE_HIGH - POLE_LOW)
    rise = smooth((t - 12.15) / .75)
    go = max(0, 1 - max(0, t - 11) / .9)
    steps(p, t % 1, go, .06 * go)
    k *= 1 - rise
    loaded(p, t, pole, (1 - .5 * k) * (1 - rise))
    p.hips = p.hips + np.array((-.02, .05, -.135)) * k
    p.add("Hips", x=-.32 * k)
    p.add("Spine", x=-.22 * k)
    p.add("Chest", x=-.12 * k, y=-.12 * k)
    p.add("Head", x=.42 * k)
    grab = np.array((POLE_X - .02, -.20, pole + .075))
    free = smooth((t - 12.1) / .45)
    dustoff = .03 * math.sin((t - 12) * 6 * math.pi)
    p.hand["R"] = (grab * (1 - free) + free * np.array((-.05, -.27, .56 + dustoff)), np.array((-.9, .3, -.5)), 1.)
    both = smooth((t - 11.1) / .4)
    p.hand["L"] = ((1 - both) * np.array((.29, -.10, .50)) + both * ((1 - free) * np.array((POLE_X + .02, -.31, pole + .075)) + free * np.array((.05, -.27, .56 - dustoff))), np.array((.9, .3, -.5)), 1.)
    tail(p, t * 2, .16, -.1)
    return p


def fright(t, hit, size=1.):
    """Стук трости на доле hit: подскок, лапы на голову, присел и дрожит."""
    p = Pose()
    a = t - hit
    air = max(0, min(1, (a - .06) / .62))
    jump = 4 * air * (1 - air) * .17 * size
    low = smooth((a - .55) / .25)
    shock = smooth(a / .12) * (1 - low)
    shake = math.sin(t * 2 * math.pi * 4) * low
    p.root = np.array((0, .0, jump))
    for s, x in (("L", 1), ("R", -1)):
        p.foot[s] = (HEAD["Toe" + s] + np.array((x * (.04 * shock - .02), .03, 0)), .7 * (jump > .01) * min(1, jump * 12), x * (.25 + .5 * shock))
    p.hips = np.array((.006 * shake, .03 * low, .02 * shock - .15 * low))
    p.add("Hips", x=-.22 * low + .10 * shock)
    p.add("Spine", x=-.30 * low + .10 * shock)
    p.add("Chest", x=-.25 * low + .12 * shock, z=.03 * shake)
    p.add("Head", x=-.05 * low + .30 * shock, y=.05 * shake)
    over = np.array((.12, -.10, .99)) * shock + np.array((.10, -.25, .68)) * low
    k = smooth(a / .16)
    over = over + (1 - shock - low) * np.array((.05, -.27, .56))
    for s, x in (("L", 1), ("R", -1)):
        g = over * np.array((x, 1, 1))
        p.hand[s] = (g + np.array((0, 0, .006 * shake)), np.array((x, .3, -.2)), 1.)
        p.add("Ear" + s, x=.6 * low + -.4 * shock)
        fist(p, s, -.3 * shock)
    tail(p, t * 4, .06 + .1 * shock, .9 * shock - .1)
    return p


def groove(t, k=1.):
    """Подтанцовывает: на каждую долю кивок и хлопок на слабую."""
    p = Pose()
    f = t % 1
    kick = math.exp(-3.5 * f)
    side = math.cos(math.pi * t)
    stand(p, .01)
    p.hips = np.array((.030 * side * k, .02, -.045 - .035 * kick * k))
    p.add("Hips", y=.10 * side * k, x=-.06)
    p.add("Spine", y=-.08 * side * k)
    p.add("Chest", x=-.05 - .06 * kick * k, z=.10 * side * k)
    p.add("Head", x=.12 - .22 * kick * k, y=.12 * side * k)
    # хлопок на 2 и 4
    away = abs((t % 2) - 1)  # до ближайшей слабой доли
    clap = math.exp(-(away * 3.5) ** 2)
    for s, x in (("L", 1), ("R", -1)):
        p.hand[s] = (np.array((x * (.135 - .10 * clap * k), -.27, .60 + .05 * clap)), np.array((x, .4, -.6)), 1.)
        p.add("Ear" + s, x=-.25 * kick)
    tail(p, t, .32, .25)
    return p


def peek(t):
    """19…20: поднимает голову и косится на огра (он впереди, посередине: справа от носильщика)."""
    p = groove(t, .0)
    k = smooth((t - 19) / .8)
    p.hips = p.hips + np.array((0, .02, -.06 * (1 - k)))
    p.add("Head", x=.12, z=-.45 * k)
    p.add("Chest", z=-.12 * k)
    for s, x in (("L", 1), ("R", -1)):
        g = np.array((x * .07, -.26, .66 - .06 * k))
        p.hand[s] = (g, np.array((x, .4, -.6)), 1.)
    return p


def blend(a, b, k):
    if k <= 0:
        return a
    if k >= 1:
        return b
    from mathutils import Matrix
    A, B = a.solve(), b.solve()
    out = Pose()
    out.fixed = {n: np.array(Matrix(A[n]).to_quaternion().slerp(Matrix(B[n]).to_quaternion(), k).to_matrix()) for n in ORDER}
    out.hips, out.root, out.yaw = a.hips + (b.hips - a.hips) * k, a.root + (b.root - a.root) * k, a.yaw + (b.yaw - a.yaw) * k
    out.solve = lambda: out.fixed
    return out


TURN = (22.2, 23.6)  # разворот на месте мелкими шажками


def act(t):
    if t < 13:
        return put(t)
    if t < 15:
        return blend(put(12.999), fright(t, 13), smooth((t - 13) / .12))
    if t < 18:
        return blend(fright(14.999, 13), fright(t, 15, .75), smooth((t - 15) / .12))
    if t < 20.3:
        return blend(blend(fright(17.999, 15, .75), fright(t, 18, .55), smooth((t - 18) / .12)), peek(t), smooth((t - 19) / .6))
    if t < 23.7:
        p = blend(peek(t), groove(t), smooth((t - 20.3) / .6))
        if t > TURN[0]:
            k = smooth((t - TURN[0]) / (TURN[1] - TURN[0]))
            q = groove(t, .3)
            steps(q, t * 2 % 1, .18, .05)
            w = min(1, (t - TURN[0]) / .25, max(0, (TURN[1] - t) / .25))
            p = blend(groove(t), q, max(0, w))
            p.yaw = math.pi * k
        return p
    # дальше стоит лицом к воротам, жердь слева: те же движения зеркально и задом наперёд
    back = mirrored(put(11 + max(0, 26 - t) / 2.3 * 1.15 if t < 26 else 11.0))
    p = blend(groove(t), back, smooth((t - 23.7) / .55))
    p.yaw = math.pi
    return p


def lift(t):
    """Высота жерди, когда трон поднимают: та же, что видят лапы в act()."""
    return lower(11 + max(0, min(1, (26 - t) / 2.3)) * 1.15)


# ---------------------------------------------------------------- Blender
def bake(arm, name, fn, start, beats, loop):
    import bpy
    from mathutils import Matrix, Quaternion, Vector
    action = bpy.data.actions.new(name)
    action.use_fake_user = True
    arm.animation_data_create().action = action
    rest = {b.name: np.array(b.matrix_local.to_3x3()) for b in arm.data.bones}
    last = {}
    for i in range(beats * PER + 1):
        t = start + i / PER
        p = fn((t - start) % beats + start if loop else t)
        M = p.solve()
        f = i + 1
        for n in ORDER:
            pb = arm.pose.bones[n]
            pb.rotation_mode = "QUATERNION"
            q = Matrix(rest[n].T @ M[n] @ rest[n]).to_quaternion()
            if n in last and q.dot(last[n]) < 0:
                q.negate()
            last[n] = q
            pb.rotation_quaternion = q
            pb.keyframe_insert("rotation_quaternion", frame=f, group=n)
        hips = arm.pose.bones["Hips"]
        hips.location = Vector(rest["Hips"].T @ p.hips)
        hips.keyframe_insert("location", frame=f, group="Hips")
        arm.location, arm.rotation_euler = p.root, (0, 0, p.yaw)
        arm.keyframe_insert("location", frame=f, group="Место")
        arm.keyframe_insert("rotation_euler", frame=f, group="Место")
    return action


def build(src, dst):
    import bpy
    bpy.ops.wm.open_mainfile(filepath=os.path.abspath(src))
    arm = bpy.data.objects["Rig"]
    for a in list(bpy.data.actions):
        bpy.data.actions.remove(a)
    bake(arm, "Act", act, START, END - START, False)
    bake(arm, "Carry", carry, 0, 4, True)
    sc = bpy.context.scene
    sc.render.fps, sc.render.fps_base = 64, 3  # 8 кадров на долю в 0,375 с
    sc.frame_start, sc.frame_end = 1, 4 * PER + 1
    bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(dst))
    print("собрано:", dst)


ALPHA = "".join(chr(c) for c in range(35, 127) if chr(c) not in "\\")  # 91 знак


def pack(x):
    """Число -4…4 → два знака, шаг 0,001."""
    n = max(0, min(91 * 91 - 1, round(x * 1000) + 4140))
    return ALPHA[n // 91] + ALPHA[n % 91]


def export(src):
    import bpy
    bpy.ops.wm.open_mainfile(filepath=os.path.abspath(src))
    arm = bpy.data.objects["Rig"]
    rest = {b.name: np.array(b.matrix_local.to_3x3()) for b in arm.data.bones}
    G = np.array(((-1., 0, 0), (0, 0, 1), (0, 1, 0)))  # оси Blender → оси игры (перёд -Z, правый бок +X)
    lines = []
    for name, beats in (("Carry", 4), ("Act", END - START)):
        arm.animation_data.action = bpy.data.actions[name]
        if hasattr(arm.animation_data, "action_slot") and arm.animation_data.action_slot is None:
            arm.animation_data.action_slot = arm.animation_data.action.slots[0]
        n = beats * PER + 1
        data = {b: [] for b in ["Root", "Shift"] + ORDER}
        for i in range(n):
            bpy.context.scene.frame_set(i + 1)
            data["Shift"].append(G @ np.array(rest["Hips"] @ np.array(arm.pose.bones["Hips"].location)))
            r = G @ np.array(arm.location)
            data["Root"].append(np.array((r[1], arm.rotation_euler.z, 0)))
            for b in ORDER:
                q = np.array(arm.pose.bones[b].rotation_quaternion.to_matrix())
                v = vec(rest[b] @ q @ rest[b].T)
                v = G @ v * np.linalg.det(G)
                if data[b]:  # без перескока через пол-оборота
                    a = np.linalg.norm(v)
                    if a > 1e-6:
                        v = min((v, v * (1 - 2 * math.pi / a)), key=lambda c: np.linalg.norm(c - data[b][-1]))
                data[b].append(v)
        lines.append("\t%s = { beats = %d, bones = {" % (name, beats))
        for b, vs in data.items():
            if np.abs(np.array(vs)).max() < .004:
                continue
            lines.append('\t\t%s = "%s",' % (b, "".join(pack(c) for v in vs for c in v)))
        lines.append("\t} },")
    with open(OUT, "w", encoding="utf8", newline="\n") as f:
        f.write('''-- ModuleScript "PorterClips" -> StarterPlayerScripts.Client
-- Движения крысолюдов, которые несут трон огра. Пишет tools/hdcloud/porter_motion.py из файла Blender, руками не менять.
-- PER кадров на долю музыки. На кадр три числа: вектор поворота кости в осях туловища относительно старшей кости;
-- Shift — сдвиг таза, Root — { вверх, поворот всего носильщика }. Сдвиги при росте 1. Число — два знака, шаг 0,001.
return { PER = %d, START = %d, HEIGHT = %g, ALPHA = "%s", ZERO = 4140,
%s
}
''' % (PER, START, S, ALPHA.replace('"', '\\"'), "\n".join(l.replace("bones = {", "bones = {") for l in lines)))
    print("записано:", OUT, os.path.getsize(OUT), "байт")


if __name__ == "__main__":
    if sys.argv[1] == "build":
        build(*sys.argv[2:4])
    else:
        export(sys.argv[2])
