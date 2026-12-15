-- Позы скелета по кадрам для проверки без Studio: luau tests/preview/skeleton.luau -a <модель> <сценарий>
-- Печатает по строке на кадр: «кость x y z; кость x y z; ...». Картинки рисует tests/preview/rigpose.py.
local Skeleton = require("../../src/shared/UnitSkeleton")
local args = { ... }
local kind, scene = args[1], args[2]
local frames = {}
local function frame(s)
	s.kind = kind
	s.seed = s.seed or 1
	local p = Skeleton.pose(s, {})
	local parts = {}
	for bone, r in pairs(p) do
		table.insert(parts, string.format("%s %.4f %.4f %.4f", bone, r[1], r[2], r[3]))
	end
	print(table.concat(parts, ";"))
end
local AT = { Spear = 0.5, Archer = 0.6 }
local cls = string.find(kind, "Archer") and "Archer" or "Spear"
if scene == "walk" then
	for i = 0, 7 do frame({ move = 1, phase = i / 8 * math.pi * 2, now = 0 }) end
elseif scene == "attack" then
	for n = 0, 2 do
		for i = 0, 3 do frame({ atk = ({ 0.2, 0.42, 0.55, 0.75 })[i + 1] * AT[cls], atkTime = AT[cls], atkN = n, combat = 1, now = 0 }) end
	end
elseif scene == "shoot" then
	-- стрелок: натяжение перед выстрелом, затем спуск
	for _, d in ipairs({ 0.3, 0.6, 1 }) do frame({ draw = d, atkN = 0, combat = 1, now = 0 }) end
	for _, t in ipairs({ 0.04, 0.12, 0.3 }) do frame({ atk = t, atkTime = AT[cls], atkN = 1, combat = 1, now = 0 }) end
elseif scene == "strike" then
	-- всадник или зверь: замах (подготовка за DrawTime до удара) и сам удар, по каждому приёму
	local n = #Skeleton.style(kind).attacks
	for k = 0, n - 1 do
		for _, d in ipairs({ 0.5, 1 }) do frame({ draw = d, atkN = k - 1, combat = 1, now = 0 }) end
		for _, t in ipairs({ 0.06, 0.13, 0.35 }) do frame({ atk = t, atkTime = 0.7, atkN = k, combat = 1, now = 0 }) end
	end
elseif scene == "idle" then
	for n = 0, 7 do frame({ now = n * 6.5 + 1.1 - 3.1, seed = 0 }) end
elseif scene == "death" then
	for _, k in ipairs({ "shot", "melee", "heavy" }) do
		for _, t in ipairs({ 0.2, 0.45, 0.75 }) do frame({ die = t, dieKind = k }) end
	end
elseif scene == "cheer" then
	for i = 0, 5 do frame({ cheer = 0.5 + i * 0.23, now = 0 }) end
	frame({ defeat = 1 }); frame({ hit = 0.15 })
end
