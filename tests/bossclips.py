"""Клипы боссов без Studio: проигрыватель BossClips, слои и клипы, названные в BossStyles.
Запуск: LUAU=путь/к/luau python3 tests/bossclips.py [ФАЙЛ.blend] — с файлом минотавра ещё сверяет суставы с Blender (нужен bpy)."""
import glob, os, re, subprocess, sys, tempfile

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
LUAU = os.environ.get("LUAU", "luau")
read = lambda p: open(os.path.join(ROOT, p), encoding="utf8").read()
looks = [os.path.basename(p)[:-4] for p in sorted(glob.glob(os.path.join(ROOT, "src/client/BossClipData/*.lua")))]
times = [(c, t) for c, ts in {"Idle": (0, 1.3), "Walk": (.2, .77), "ChargeWindup": (.5, 1.4), "ChargeRun": (.13, .4), "ChargeStuck": (.1, 1.4, 2.5),
                              "AxeSweep": (.9, 1.1, 1.3), "AxeSlam": (1.1, 1.3, 2.2), "RageRoar": (.7, 1.5), "Kneel": (0,), "Rise": (1.1,), "Death": (.6, 1.2)}.items() for t in ts]
dump = len(sys.argv) > 1
fix = lambda s: re.sub(r'require\(script\.Parent:WaitForChild\("(\w+)"\)\)', r'__req("\1")', re.sub(r'require\("(\w+)"\)', r'__req("\1")', s))
src = [read("tests/preview/shim.luau"), "local DATA = {}"]
src += ["DATA.%s = (function()\n%s\nend)()" % (n, read("src/client/BossClipData/%s.lua" % n)) for n in looks]
src += ["""local __M, __C = {}, {}
local function __req(n) if __C[n] == nil then __C[n] = __M[n]() end return __C[n] end
local __folder = { FindFirstChild = function(_, n) return DATA[n] end, WaitForChild = function(_, n) return DATA[n] end }
local script = { Parent = { WaitForChild = function() return __folder end } }
local function require(x) return x end"""]
src += ["__M.%s = function()\n%s\nend" % (n, fix(read("src/client/%s.lua" % n))) for n in ("BossClips", "BossStyles", "BossPuppet", "BossFeet")]
robot = read("src/client/RobotFx.lua").replace('local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")', "")
src += ["__M.RobotRules = function()\n%s\nend" % read("src/shared/RobotRules.lua"),
        "__M.RobotFx = function()\n%s\nend" % fix(re.sub(r'require\(Shared:WaitForChild\("(\w+)"\)\)', r'__req("\1")', robot))]
grave = read("src/client/GravediggerFx.lua").replace('local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")', "")
src += ["__M.GravediggerRules = function()\n%s\nend" % read("src/shared/GravediggerRules.lua"),
        "__M.GravediggerFx = function()\n%s\nend" % fix(re.sub(r'require\(Shared:WaitForChild\("(\w+)"\)\)', r'__req("\1")', grave))]
paladin = read("src/client/PaladinFx.lua").replace('local Shared = ReplicatedStorage:WaitForChild("Shared")', "")
yeti = read("src/client/YetiFx.lua").replace('local Shared = ReplicatedStorage:WaitForChild("Shared")', "")
src += ["__M.YetiRules = function()\n%s\nend" % read("src/shared/YetiRules.lua"),
        "__M.YetiFx = function()\n%s\nend" % fix(re.sub(r'require\(Shared:WaitForChild\("(\w+)"\)\)', r'__req("\1")', yeti)),
        "local MOODS = {}", "__M.ArenaCrowd = function() return { mood = function(name) table.insert(MOODS, name) end } end"]
city = read("src/client/CityFx.lua").replace('local Shared = ReplicatedStorage:WaitForChild("Shared")', "")
src += ["__M.CityRules = function()\n%s\nend" % read("src/shared/CityRules.lua"),
        "__M.CityFx = function()\n%s\nend" % fix(re.sub(r'require\(Shared:WaitForChild\("(\w+)"\)\)', r'__req("\1")', city)),
        "__M.PaladinRules = function()\n%s\nend" % read("src/shared/PaladinRules.lua"),
        "__M.PaladinFx = function()\n%s\nend" % fix(re.sub(r'require\(Shared:WaitForChild\("(\w+)"\)\)', r'__req("\1")', paladin)),
        "local DUSK = 0", "__M.LightDirector = function() return { dusk = function(k) DUSK = k end } end"]
circus = read("src/client/CircusFx.lua").replace('local Shared = ReplicatedStorage:WaitForChild("Shared")', "")
src += ["__M.CircusRules = function()\n%s\nend" % read("src/shared/CircusRules.lua"), "__M.ArenaMap = function()\n%s\nend" % read("src/shared/ArenaMap.lua"),
        "__M.CircusFx = function()\n%s\nend" % fix(re.sub(r'require\(Shared:WaitForChild\("(\w+)"\)\)', r'__req("\1")', circus)),
        "__M.CircusShow = function()\n%s\nend" % fix(re.sub(r'require\(Shared:WaitForChild\("(\w+)"\)\)', r'__req("\1")', read("src/client/CircusShow.lua").replace('local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")', "")))]
src += ["""local FX = {} -- что рисует StrikeFx, подставляет сама проверка
__M.StrikeFx = function() return setmetatable({}, { __index = function(_, k) return FX[k] end }) end
__NOW = 100
local os = { clock = function() return __NOW end }
rawset(workspace, "GetServerTimeNow", function() return __NOW end)
rawset(game:GetService("LocalizationService"), "RobloxLocaleId", "ru-ru")
__SIGNALS.PreSimulation = true
__SIGNALS.AncestryChanged = true
local SOUNDS = {}
__M.SoundBank = function() return { Sfx = {}, assetId = tostring, at = function(name) SOUNDS[name] = (SOUNDS[name] or 0) + 1 end } end
local POPPED, STOMPS, BONES = {}, 0, {}
__M.HitPunch = function() return { bend = function() return nil end, pop = function(m) POPPED[m] = true end } end
__M.CreepShow = function() return { stomp = function(p) assert(p.X == p.X) STOMPS += 1 end } end
__M.TrialBosses = function() return { TAG = "TrialCreep", bones = function(_, _, _, names, some)
	for n in pairs(names or {}) do
		if not BONES[n] then return some and table.clone(BONES) or nil end
	end
	return table.clone(BONES)
end } end"""]
trial = read("src/shared/TrialBosses.lua")
src += ["__M.Bosses = function()\n%s\nend" % trial, "__M.BossActs = function()\n%s\nend" % re.sub(r'require\(game:GetService.*?"TrialBosses"\)\)', '__req("Bosses")', read("src/client/BossActs.lua"))]
life = re.sub(r'require\(ReplicatedStorage.*?"TrialBosses"\)\)', '__req("TrialBosses")', fix(read("src/client/BossLife.client.lua")))
src += ["__M.BossLife = function()\n%s\nreturn true\nend" % life]
src += ["__M.BossFx = function()\n%s\nend" % fix(read("src/client/BossFx.lua"))]
src += ["local DUMP = { %s }" % ", ".join('{ "%s", %s }' % q for q in times if dump), fix(read("tests/bossclips.luau"))]
with tempfile.NamedTemporaryFile("w", suffix=".luau", delete=False, encoding="utf8") as f:
    f.write("\n".join(src))
r = subprocess.run([LUAU, f.name], capture_output=True, text=True)
os.remove(f.name)
rows = [l.split() for l in r.stdout.splitlines() if l.startswith("@")]
print("\n".join(l for l in r.stdout.splitlines() if not l.startswith("@")) + r.stderr)
if r.returncode or "всё верно" not in r.stdout:
    sys.exit(1)
if dump:
    sys.path.insert(0, os.path.join(ROOT, "tools/hdcloud"))
    import bpy
    import boss_clips as bc
    from mathutils import Vector
    rig, bones, up = bc.open_file(sys.argv[1])
    far = turn = 0
    for clip, t in times:
        rig.animation_data.action = bpy.data.actions[clip]
        f = t * bpy.context.scene.render.fps
        bpy.context.scene.frame_set(int(f), subframe=f % 1)
        for _, c, tt, bone, *v in rows:
            if c == clip and float(tt) == t:
                v = Vector(map(float, v[:3])), Vector(map(float, v[3:]))
                d = rig.pose.bones[bone].matrix @ rig.data.bones[bone].matrix_local.inverted()
                far = max(far, (bc.game(rig.pose.bones[bone].matrix.translation) - v[0]).length)
                turn = max(turn, bc.game(d.to_3x3() @ Vector((0, -1, 0))).angle(v[1]))
    print("против Blender: сустав не дальше %.3f стада, поворот не больше %.1f°" % (far, turn * 57.3))
    sys.exit(far > .25 or turn > .12)
