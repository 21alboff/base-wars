"""Рисует модели существ лагерей (tools/hdcloud/creep_sculpt.py) без Studio.

    python3 tests/preview/creeps.py ПАПКА_МОДЕЛЕЙ out.png                    все существа с трёх сторон
    python3 tests/preview/creeps.py ПАПКА_МОДЕЛЕЙ out.png --poses Creep_Wolf  позы из настоящего CreepLife.client.lua
"""
import argparse, os, re, subprocess, sys, tempfile

import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import render  # noqa: E402
from rigpose import ROOT, LUAU, Rig  # noqa: E402

FLIP = np.diag([-1.0, 1.0, -1.0])
ORDER = ["Creep_Wolf", "Creep_WolfLeader", "Creep_Boar", "Creep_ForestGolem", "Creep_Troll"]


def skin(rig, mats=None):
    """mats: {кость: 4×4 — движение кости относительно покоя, в осях существа (перед -Z)}. Возвращает вершины в этих осях."""
    P = np.c_[rig.P @ FLIP, np.ones(len(rig.P))]
    if not mats:
        return P[:, :3]
    def move(j):  # кость, которой в позе нет (колено у спящего босса), идёт за старшей
        while rig.g.nodes[j].name not in mats:
            j = rig.parent[j]
        return mats[rig.g.nodes[j].name]
    M = np.stack([move(j) for j in rig.skin.joints])
    out = np.zeros((len(P), 4))
    for k in range(4):
        out += rig.W[:, k:k + 1] * np.einsum("nij,nj->ni", M[rig.J[:, k]], P)
    return out[:, :3]


def draw(rig, V, yaw, pitch, size, scale, foot, bg=(150, 178, 118), tilt=None):
    """Растеризатор с буфером глубины и текстурой. yaw 0 — вид спереди."""
    S = size * 2
    a, b = np.radians(yaw), np.radians(pitch)
    Ry = np.array([[np.cos(a), 0, np.sin(a)], [0, 1, 0], [-np.sin(a), 0, np.cos(a)]])
    Rx = np.array([[1, 0, 0], [0, np.cos(b), -np.sin(b)], [0, np.sin(b), np.cos(b)]])
    R = Rx @ Ry @ FLIP  # камера смотрит на существо с его -Z
    X = (V - [0, foot, 0]) @ R.T
    I = rig.I
    fn = np.cross(X[I[:, 1]] - X[I[:, 0]], X[I[:, 2]] - X[I[:, 0]])
    vn = np.zeros_like(X)
    # нормали общие для вершин в одной точке, чтобы швы развёртки не были видны
    _, w = np.unique(np.round(rig.P, 4), axis=0, return_inverse=True)
    w = w.ravel()
    acc = np.zeros((w.max() + 1, 3))
    for k in range(3):
        np.add.at(acc, w[I[:, k]], fn)
    vn = acc[w]
    vn /= np.linalg.norm(vn, axis=1, keepdims=True) + 1e-9
    L = np.array([-0.45, 0.75, 0.55])
    L /= np.linalg.norm(L)
    img = np.empty((S, S, 3), np.float32)
    img[:] = np.array(bg, np.float32) / 255
    zb = np.full((S, S), -1e9)
    sx, sy = S / 2 + X[:, 0] * scale * 2, S * 0.88 - X[:, 1] * scale * 2
    th, tw, _ = rig.tex.shape
    for t, n in zip(I, fn):
        if n[2] <= 0:
            continue
        x, y = sx[t], sy[t]
        x0, x1, y0, y1 = max(int(x.min()), 0), min(int(x.max()) + 1, S - 1), max(int(y.min()), 0), min(int(y.max()) + 1, S - 1)
        det = (x[1] - x[0]) * (y[2] - y[0]) - (x[2] - x[0]) * (y[1] - y[0])
        if x1 < x0 or y1 < y0 or abs(det) < 1e-9:
            continue
        XX, YY = np.meshgrid(np.arange(x0, x1 + 1), np.arange(y0, y1 + 1))
        w1 = ((XX - x[0]) * (y[2] - y[0]) - (x[2] - x[0]) * (YY - y[0])) / det
        w2 = ((x[1] - x[0]) * (YY - y[0]) - (XX - x[0]) * (y[1] - y[0])) / det
        B = np.stack([1 - w1 - w2, w1, w2], -1)
        z = B @ X[t, 2]
        ok = (B.min(-1) >= -1e-4) & (z > zb[y0:y1 + 1, x0:x1 + 1])
        if not ok.any():
            continue
        B = B[ok]
        uv = B @ rig.UV[t]
        col = rig.tex[np.clip((uv[:, 1] * th).astype(int), 0, th - 1), np.clip((uv[:, 0] * tw).astype(int), 0, tw - 1)] / 255.0
        nn = B @ vn[t]
        nn /= np.linalg.norm(nn, axis=1, keepdims=True)
        dif = np.clip(nn @ L, 0, 1)
        rim = np.clip(1 - nn[:, 2], 0, 1) ** 3 * np.clip(nn[:, 1] + 0.4, 0, 1)
        col = col * (0.62 + 0.55 * dif)[:, None] + 0.12 * rim[:, None] * np.array([1, 0.9, 0.7])
        zb[y0:y1 + 1, x0:x1 + 1][ok] = z[ok]
        img[y0:y1 + 1, x0:x1 + 1][ok] = col
    im = Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8))
    return im.resize((size, size), Image.LANCZOS)


def lineup(src, out, size, only):
    views = [(-32, 14), (-90, 8), (145, 20)]
    names = [n for n in ORDER if os.path.exists(os.path.join(src, n, "model.glb")) and (not only or n in only)]
    sheet = Image.new("RGB", (size * len(views), size * len(names)))
    for r, n in enumerate(names):
        rig = Rig(os.path.join(src, n, "model.glb"))
        V = skin(rig)
        lo, hi = V.min(0), V.max(0)
        sc = size * 0.78 / max(hi[1] - lo[1], np.hypot(hi[0] - lo[0], hi[2] - lo[2]) * 0.95)
        for c, (yw, p) in enumerate(views):
            sheet.paste(draw(rig, V, yw, p, size, sc, lo[1]), (c * size, r * size))
        ImageDraw.Draw(sheet).text((8, r * size + 6), n, fill=(20, 20, 20))
    sheet.save(out)


def bundle(name, scenario="tests/preview/creeps.luau"):
    """Настоящие модули игры, заглушка Roblox и сценарий одним файлом."""
    def fix(path):
        src = open(os.path.join(ROOT, path), encoding="utf8").read()
        return render.REQ.sub(lambda m: '__req("%s")' % (re.findall(r'"([A-Za-z_]\w*)"', m[1]) or re.findall(r"\.([A-Za-z_]\w*)", m[1]))[-1], src)
    mods = {k: render.MODULES[k] for k in ("Config", "HeroLevels", "HeroCombat", "MapGeo", "Kit", "Solids", "HDModels", "KeepWalls", "Grounding", "GroundRigs", "Creeps", "CreepShapes", "Sight", "TreeTrunks", "Ground") if k in render.MODULES}
    mods["StrikeFx"], mods["HitPunch"], mods["FxShapes"] = "src/client/StrikeFx.lua", "src/client/HitPunch.lua", "src/shared/FxShapes.lua"
    mods["ZoneShow"], mods["CreepShow"] = "src/client/ZoneShow.lua", "src/client/CreepShow.lua"
    mods["BossFx"], mods["Rewards"] = "src/client/BossFx.lua", "src/shared/Rewards.lua"
    mods["BeastPose"], mods["BeastClips"] = "src/client/BeastPose.lua", "src/client/BeastClips.lua"
    mods["GiantPose"], mods["BossActs"] = "src/client/GiantPose.lua", "src/client/BossActs.lua"
    mods["ForestPose"], mods["ForestClips"] = "src/client/ForestPose.lua", "src/client/ForestClips.lua"
    mods["BossSign"], mods["BossSigns"] = "src/client/BossSign.lua", "src/shared/BossSigns.lua"
    mods["ThroneShow"], mods["PorterClips"] = "src/client/ThroneShow.lua", "src/client/PorterClips.lua"
    mods["OgrePose"], mods["OgreClips"], mods["OgreShow"] = "src/client/OgrePose.lua", "src/client/OgreClips.lua", "src/client/OgreShow.lua"
    mods["OgreFight"], mods["OgreRules"], mods["SoundBank"] = "src/server/OgreFight.lua", "src/shared/OgreRules.lua", "src/shared/SoundBank.lua"
    mods["CreepLife"], mods["CreepBars"] = "src/client/CreepLife.client.lua", "src/client/CreepBars.client.lua"
    mods["DamageJuice"], mods["HealthJuice"] = "src/shared/DamageJuice.lua", "src/client/HealthJuice.lua"
    mods["Monsters"], mods["TrialRules"], mods["TrialBosses"] = "src/server/Trials/Monsters.lua", "src/shared/TrialRules.lua", "src/shared/TrialBosses.lua"
    mods["ArenaRules"], mods["BossViewRules"] = "src/shared/ArenaRules.lua", "src/shared/BossViewRules.lua"
    for mind in ("Minotaur", "Robot", "City", "Gravedigger", "Paladin", "Yeti", "Circus"):  # их зовёт Monsters
        mods[mind], mods[mind + "Rules"] = "src/server/Trials/%s.lua" % mind, "src/shared/%sRules.lua" % mind
    mods["CampLabels"] = "src/client/CampLabels.client.lua"
    out = [fix("tests/preview/shim.luau"), """
__NOW = 100
local os = { clock = function() return __NOW end }
rawset(workspace, "GetServerTimeNow", function() return __NOW end)
__SIGNALS.PreSimulation = true
PART_CLASSES.MeshPart = true
local __MODULES, __CACHE = {}, {}
local function __req(n)
	if __CACHE[n] == nil then
		__CACHE[n] = assert(__MODULES[n], "нет модуля " .. n)() or true
	end
	return __CACHE[n]
end"""]
    for k, path in mods.items():
        out.append('__MODULES["%s"] = function()\nlocal script = { Parent = { Parent = {} } }\n%s\nend' % (k, fix(path)))
    out.append('__MODULES["LiteMode"] = function() return { get = function(_, default) return default end, isOn = function() return false end, Changed = { Connect = function() end } } end')
    out.append('__MODULES["BossClips"] = function() return { has = function() return false end } end')  # боссов с клипами ведёт BossLife
    out.append('__MODULES["UiFit"] = function() return { compact = function() return __COMPACT == true end, setSlot = function(_, h) __SLOT = h end, slotPlace = function(_, name) local c = __COMPACT == true return 68 + (not name and __SLOT and __SLOT + 5 or 0), c and 152 or nil, c and 260 or nil end } end')
    out.append('local LOOK = "%s"\n%s' % (name, fix(scenario)))
    f = tempfile.NamedTemporaryFile("w", suffix=".luau", delete=False, encoding="utf8")
    f.write("\n".join(out))
    f.close()
    return f.name


def poses(src, out, size, name):
    """Кадры из tests/preview/creeps.luau: он гоняет настоящий CreepLife на модели из Heroes/Creeps."""
    rig = Rig(os.path.join(src, name, "model.glb"))
    path = bundle(name)
    res = subprocess.run([LUAU, path], capture_output=True, text=True)
    os.remove(path)
    if res.returncode:
        sys.exit(res.stdout + res.stderr)
    frames, low = [], []
    at = {rig.g.nodes[j].name: np.linalg.inv(m)[:3, 3] @ FLIP for j, m in zip(rig.skin.joints, rig.IBM)}
    for line in res.stdout.strip().splitlines():
        if line.startswith("SKEL "):
            n, up, *p = line.split()[1:]
            node = [i for i in rig.skin.joints if rig.g.nodes[i].name == n]
            if not node:
                sys.exit("%s: в модели нет кости %s" % (name, n))
            if np.abs(at[n] - np.array(p, float)).max() > 0.002 or rig.g.nodes[rig.parent[node[0]]].name != up:
                sys.exit("%s: кость %s в модели и в BeastPose (GiantPose) стоит по-разному" % (name, n))
        if "|" not in line:
            continue
        label, rest = line.split("|", 1)
        label, _, ground = label.partition("@")
        mats = {}
        for part in filter(None, rest.split(";")):
            b, *nums = part.split()
            f = np.array(nums, float)
            M = np.eye(4)
            M[:3, 3], M[:3, :3] = f[:3], f[3:].reshape(3, 3)
            mats[b] = M
        frames.append((label, mats))
        if ground:
            h, sx, sz = map(float, ground.split())
            V = skin(rig, mats)
            feet = np.char.startswith(np.array([rig.g.nodes[j].name for j in rig.skin.joints])[rig.J[np.arange(len(V)), rig.W.argmax(1)].astype(int)], next((f for f in ("Paw", "Foot") if any(k.startswith(f) for _, m in frames for k in m)), "Leg"))
            over = (V[:, 1] - h - sx * V[:, 0] - sz * V[:, 2])[feet]
            low.append((over.min(), label))
    V0 = skin(rig)
    # перепонки: ребро, которое в какой-то позе растянулось далеко от своей длины (рука срослась с поясом и т. п.)
    E = np.r_[rig.I[:, :2], rig.I[:, 1:], rig.I[:, [0, 2]]]
    L0 = np.linalg.norm(V0[E[:, 0]] - V0[E[:, 1]], axis=1)
    grow = np.max([np.linalg.norm(V[E[:, 0]] - V[E[:, 1]], axis=1) - L0 for V in (skin(rig, m) for _, m in frames)], 0)
    H = np.ptp(V0[:, 1])
    bad = grow > 0.16 * H
    names = [rig.g.nodes[j].name for j in rig.skin.joints]
    dom = rig.J[np.arange(len(V0)), rig.W.argmax(1)].astype(int)
    pairs = sorted({"/".join(sorted((names[dom[a]], names[dom[b]]))) for a, b in E[bad]})
    print("%s: %d поз, растянутых рёбер %d %s, самое длинное +%.0f%% роста" % (name, len(frames), bad.sum(), " ".join(pairs), 100 * grow.max() / H))
    for d, label in low:
        print("  %-28s ступня над землёй %+.2f" % (label, d))
    sunk = [label for d, label in low if d < (-0.6 if ":" in label else -0.25)]  # в ударе ступне можно чуть глубже
    if sunk or not low:
        sys.exit("%s: ступни под землёй: %s" % (name, ", ".join(sunk) or "нет ни одного кадра с землёй"))
    foot = V0[:, 1].min()
    sc = size * 0.55 / max(np.ptp(V0[:, 1]), np.ptp(V0[:, 2]))
    cols = 5
    sheet = Image.new("RGB", (size * cols, size * ((len(frames) + cols - 1) // cols)))
    for i, (label, mats) in enumerate(frames):
        im = draw(rig, skin(rig, mats), -52, 12, size, sc, foot)
        ImageDraw.Draw(im).text((6, 4), label, fill=(20, 20, 20))
        sheet.paste(im, (i % cols * size, i // cols * size))
    sheet.save(out)


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("src")
    ap.add_argument("out")
    ap.add_argument("--poses")
    ap.add_argument("--only", default="")
    ap.add_argument("--size", type=int, default=420)
    a = ap.parse_args()
    if a.poses:
        poses(a.src, a.out, a.size, a.poses)
    else:
        lineup(a.src, a.out, a.size, [x for x in a.only.split(",") if x])
