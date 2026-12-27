"""Зверя не корёжит (ilias 27.12.2026): герой бьёт его серией и бегает вокруг, думает настоящий Monsters.think.
Считает рывки: сустав лапы повернулся за кадр (1/60 с) больше чем на 60°, тело или спина крутятся быстрее живых.
Запуск: LUAU=путь/к/luau python3 tests/beasttwist.py"""
import math
import os
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tests", "preview"))
import attackfilm  # noqa: E402

LUAU = os.environ.get("LUAU", "luau")
UP = {"Chest": "Body", "Hips": "Body", "Neck": "Chest", "Head": "Neck"}
for side in "LR":
    for fb, up in (("F", "Chest"), ("B", "Hips")):
        for part in ("Leg", "Shin", "Hock", "Paw"):
            UP[part + fb + side], up = up, part + fb + side
PLANS = """
local function hits(_, d) return d > 5 and 0.8 or 0, 0, d < 7 end
local function ring(t, d, _, m) -- бежит по кругу, волк внутри
	local h = HERO or { x = 0, z = 0 }
	local ox, oz = h.x, h.z + 8
	local l = math.max(0.1, math.sqrt(ox * ox + oz * oz))
	ox, oz = ox / l, oz / l
	local side, pull = math.floor(t / 3) % 2 == 0 and 1 or -1, math.clamp((6 - l) / 2, -1, 1)
	local gx, gz = ox * pull - oz * side, oz * pull + ox * side
	local g = math.sqrt(gx * gx + gz * gz)
	local ux, uz = (root.Position.X - h.x) / d, (root.Position.Z - h.z) / d
	return (gx * ux + gz * uz) / g, (gz * ux - gx * uz) / g, false
end
duel("hits", "x", 10, hits)
duel("ring", "x", 10, ring)
"""
# рывков лап за сцену, градусов в секунду у тела и у спины. До правки волк под ударами давал 184, 876 и 1023
LIMITS = {"hits": (10, 640, 800), "ring": (10, 900, 1150)}


def once(s, a, b):
    assert s.count(a) == 1, a
    return s.replace(a, b)


def script(look):
    s = attackfilm.script(look)
    a, b = s.index('if model:FindFirstChild("ArmR") then\n\tlocal v'), s.index("local DUEL = {")
    s = s[:a] + 'local Creep, Rules = __req("CreepShow"), __req("TrialRules")\n' + s[b:s.index("-- игрок сначала смотрит и получает")]
    s = once(s, "local FPS = 30\nlocal giantView", "local FPS = 60\nlocal giantView")
    s = once(s, "heroRoot.Position = V3(hero.x, 3, hero.z)", "heroRoot.Position = V3(hero.x, 3, hero.z) heroRoot.AssemblyLinearVelocity = V3(hero.vx, 0, hero.vz) HERO = hero")
    return s + PLANS


def turn(a, b):  # угол между поворотами; поворот — строки right, up, back
    return math.degrees(math.acos(max(-1, min(1, (sum(x * y for p, q in zip(a, b) for x, y in zip(p, q)) - 1) / 2))))


def basis(r, u):
    return r, u, (r[1] * u[2] - r[2] * u[1], r[2] * u[0] - r[0] * u[2], r[0] * u[1] - r[1] * u[0])


def rel(up, b):  # b в осях up
    return [[sum(x * y for x, y in zip(p, q)) for q in up] for p in b]


def vec(t):
    return tuple(map(float, t.split(",")))


def measure(text):
    out, clip, was = {}, None, None
    for line in text.splitlines():
        if line.startswith("CLIP "):
            clip, was = line[5:].split("|")[0], None
            out[clip] = [0, [], []]
        elif line.startswith("C "):
            w = line.split(" ")
            base = basis(vec(w[4]), vec(w[5]))
            bones = {}
            for b in w[6].split(";"):
                name, *v = b.split(",")
                v = list(map(float, v))
                bones[name] = basis(v[3:6], v[6:9])
            now = {n: rel(bones[up], bones[n]) for n, up in UP.items()}
            now["Body"] = [[sum(r[i] * base[i][k] for i in range(3)) for k in range(3)] for r in bones["Body"]]
            if was:
                step = {n: turn(was[n], now[n]) for n in now}
                out[clip][0] += sum(a > 60 for n, a in step.items() if n[-2:] in ("FL", "FR", "BL", "BR"))
                out[clip][1].append(step["Body"] * 60)
                out[clip][2].append(max(step[n] for n in ("Chest", "Hips", "Neck", "Head")) * 60)
            was = now
    return {k: (n, *(sorted(v)[int(len(v) * 0.99)] for v in (a, b))) for k, (n, a, b) in out.items()}


bad = False
for look in ("Creep_Wolf", "Creep_WolfLeader", "Creep_Boar"):
    with tempfile.NamedTemporaryFile("w", suffix=".luau", delete=False, encoding="utf8") as f:
        f.write(script(look))
    r = subprocess.run([LUAU, f.name], capture_output=True, text=True)
    os.remove(f.name)
    if r.returncode:
        sys.exit(look + ": " + r.stderr[-1500:])
    for clip, got in measure(r.stdout).items():
        over = any(g > m for g, m in zip(got, LIMITS[clip]))
        bad = bad or over
        print("%-16s %-5s рывков лап %4d, тело %4d °/с, спина и голова %4d °/с%s" % (look, clip, *got, "  МНОГО" if over else ""))
if bad:
    sys.exit("зверя корёжит")
print("звери не дёргаются: все проверки пройдены")
