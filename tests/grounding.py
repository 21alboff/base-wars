"""Гиганты и всадники не проваливаются в землю: python3 tests/grounding.py [--meshes ПАПКА_RIGS ПАПКА_ELITE]

Берёт настоящие UnitAnimator, UnitSkeleton, Grounding и GroundRigs, прогоняет бег, удары, попадания с отлётом и гибель
у всех зверей и всадников трёх обликов. Без --meshes проверяет опорные точки. С --meshes ставит в те же позы сами
модели и меряет их вершины (тело без оружия и накладок). Нужен luau (в PATH или LUAU=...).
"""
import os, re, subprocess, sys, tempfile

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
LUAU = os.environ.get("LUAU", "luau")
read = lambda p: open(os.path.join(ROOT, p), encoding="utf8").read()
mod = lambda n, p: "local %s = (function()\n%s\nend)()\n" % (n, read(p))

DRIVER = r'''
local HEIGHT = { [1] = 8, [2] = 8.8, [3] = 13 }
local HALF = 3.6
local function comps(cf)
	local t = { cf:GetComponents() }
	for i, v in ipairs(t) do t[i] = string.format("%.4f", v) end
	return table.concat(t, " ")
end
local function knock(power, age, dirZ) -- как Punch.bend: наклон вокруг ступней
	local push = age
	return CFrame.new(0, 0, dirZ * push * 1.5 * power) * CFrame.new(0, -HALF, 0)
		* CFrame.fromAxisAngle(Vector3.new(dirZ, 0, 0), push * 0.42 * power) * CFrame.new(0, HALF, 0)
end
for _, race in ipairs({ "Kingdom", "Midnight", "Pirates", "Temple" }) do
for _, looks in ipairs({ { 1, 2 }, { 3 } }) do
	local kind = Skeleton.kind(race, "Cavalry", looks[1]) -- у гиганта со своим телом свои движения
	local scenes = {}
	local function scene(name, s, k) table.insert(scenes, { name, s, k }) end
	for i = 0, 15 do scene("бег", { move = 1, phase = i / 16 * math.pi * 2, now = i * 0.07 }) end
	for n = 0, #Skeleton.style(kind).attacks - 1 do
		for i = 1, 4 do scene("замах", { draw = i / 4, atkN = n - 1, combat = 1, now = i }) end
		for i = 0, 13 do scene("удар", { atk = i * 0.05, atkN = n, drawHeld = 1, combat = 1, now = i }) end
	end
	for i = 0, 6 do
		local k = math.sin(i / 6 * math.pi)
		scene("попадание", { hit = i * 0.045, combat = 1, now = i }, knock(1, k, 1))
		scene("попадание сзади", { hit = i * 0.045, combat = 1, now = i }, knock(1, k, -1))
	end
	for _, d in ipairs({ "shot", "melee", "heavy" }) do
		for i = 0, 10 do scene("гибель", { die = i * 0.075, dieKind = d, seed = i % 2 }) end
	end
	for i = 0, 5 do scene("победа", { cheer = i * 0.4 }) end
	for _, look in ipairs(looks) do
		local g = Grounding.new(GroundRigs, kind, look, HEIGHT[look])
		assert(g, "нет точек для " .. kind .. " " .. look)
		assert(Grounding.lift(g, CFrame.new()) == 0, kind .. ": в покое стоит на земле")
		for _, sc in ipairs(scenes) do
			local s = sc[2]
			s.cls, s.kind, s.seed, s.atkTime = "Cavalry", kind, s.seed or 1, Animator.AttackTime.Cavalry
			local pose = Skeleton.pose(s, {})
			Grounding.bend(g, pose)
			local body = Animator.pose(s, {}).Body
			local fixed = Grounding.fix(g, body, sc[3], HALF, s.die and math.min(s.die / Animator.DeathTime, 1) or nil)
			local ground = CFrame.new(0, HALF, 0) * (sc[3] or CFrame.new()) * CFrame.new(0, -HALF, 0)
			local before, after = math.huge, math.huge
			for _, b in ipairs(g.bones) do
				for _, p in ipairs(b.points) do
					before = math.min(before, (ground * body * b.cf * p).Y)
					if not (s.die and b.soft) then -- павший лежит на корпусе, хвост и всадник могут уйти в землю
						after = math.min(after, (ground * fixed * b.cf * p).Y)
					end
				end
			end
			local bones = {}
			for n, r in pairs(pose) do table.insert(bones, string.format("%s %.4f %.4f %.4f", n, r[1], r[2], r[3])) end
			print(table.concat({ kind, look, HEIGHT[look], sc[1], string.format("%.3f", before), string.format("%.3f", after),
				comps(ground * body), comps(ground * fixed), table.concat(bones, ";") }, "|"))
		end
	end
end
end
'''


def frames():
    code = (read("tests/preview/shim.luau") + "\n" + mod("Animator", "src/shared/UnitAnimator.lua") + mod("Skeleton", "src/shared/UnitSkeleton.lua")
            + mod("GroundRigs", "src/shared/GroundRigs.lua") + mod("Grounding", "src/shared/Grounding.lua") + DRIVER)
    with tempfile.TemporaryDirectory() as d:
        f = os.path.join(d, "g.luau")
        open(f, "w", encoding="utf8").write(code)
        r = subprocess.run([LUAU, f], capture_output=True, text=True)
    if r.returncode:
        sys.exit("ОШИБКА: " + (r.stderr or r.stdout)[-600:])
    return [l.split("|") for l in r.stdout.splitlines() if l.count("|") == 8]


def main():
    rows, bad = frames(), 0
    # туша конницы лежит не меньше полсекунды, даже когда падение ждёт прилёта стрелы (до 0.35 с)
    corpse = float(re.search(r"corpseTime = \{ Cavalry = ([\d.]+)", read("src/shared/Config.lua"))[1])
    fall = float(re.search(r"Animator\.DeathTime = ([\d.]+)", read("src/shared/UnitAnimator.lua"))[1])
    if corpse < 0.35 + fall + 0.5:
        sys.exit("ОШИБКА: туша конницы исчезает раньше, чем успевает полежать")
    worst = {}
    for kind, look, h, scene, before, after, *_ in rows:
        k = (kind, look, scene)
        w = worst.get(k, (0, 0))
        worst[k] = (min(w[0], float(before)), min(w[1], float(after)))
        if float(after) < -(0.171 if scene == "гибель" and kind == "Midnight_Cavalry" else 0.041 if scene == "гибель" else 0.011) * float(h) - 0.02:  # туша вминается глубже
            bad += 1
    if "--meshes" in sys.argv:
        import numpy as np
        sys.path.insert(0, os.path.join(ROOT, "tools", "hdcloud"))
        import groundrigs as G
        rigs, elite = sys.argv[sys.argv.index("--meshes") + 1:][:2]
        real, cache = {}, {}
        for kind, look, h, scene, _, _, before, after, bones in rows:
            if (kind, look) not in cache:
                name = kind + ("_" + look if look != "1" and not kind.endswith("_" + look) else "")
                rig = G.Rig(os.path.join(rigs if look == "1" else elite, name, "model.glb"))
                lo, hi = rig.P.min(0), rig.P.max(0)
                cache[kind, look] = rig, np.array([(lo[0] + hi[0]) / 2, lo[1], (lo[2] + hi[2]) / 2]), hi[1] - lo[1], G.body_mask(rig, kind.split("_")[0], look != "1")[0]
            rig, foot, H, ok = cache[kind, look]
            rots = {b.split()[0]: G.euler(*map(float, b.split()[1:])) for b in filter(None, bones.split(";"))}
            V = (rig.pose(rots) - foot) / H * float(h) * np.array([-1, 1, -1])
            low = []
            for m in (before, after):
                c = list(map(float, m.split()))
                y = V @ np.array(c[6:9]) + c[1]
                low += [y[ok].min(), y[~ok].min() if (~ok).any() else 0]
            w = real.get((kind, look, scene), (0, 0, 0, 0))
            real[kind, look, scene] = tuple(min(a, b) for a, b in zip(w, low))
        for k, w in real.items():
            print("%-17s облик %s %-16s тело: было %.2f стало %.2f   оружие и накладки: было %.2f стало %.2f" % (*k, w[0], w[2], w[1], w[3]))
    print("поз: %d, под землёй после поправки: %d; глубже всего было %.2f, стало %.2f" % (
        len(rows), bad, min(w[0] for w in worst.values()), min(w[1] for w in worst.values())))
    sys.exit(1 if bad or not rows else 0)


if __name__ == "__main__":
    main()
