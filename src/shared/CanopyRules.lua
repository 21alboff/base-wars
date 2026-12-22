-- ModuleScript "CanopyRules" -> ReplicatedStorage.Shared
-- Кроны и обзор боя: сколько места оставить вокруг арен и какая крона закрывает героя от камеры.
-- Чистая математика без Instance (проверяет tests/canopy.luau). Деревья ставит Visuals/Nature, прячет Canopy.client.lua.
local CanopyRules = {}

CanopyRules.TAG = "Canopy" -- метка CollectionService на кронах карты
CanopyRules.ArenaView = 20 -- на столько стадов от центра арены не заходит ни одна крона: там дерутся и туда смотрят
CanopyRules.Between = 0.88 -- прозрачность кроны между камерой и героем
CanopyRules.Inside = 0.96 -- и кроны, в которую попала сама камера: листья перед глазами в несколько слоёв
CanopyRules.Margin = 2.5 -- запас вокруг кроны: ветки закрывают и край экрана
CanopyRules.Behind = 10 -- на столько стадов за героем крона тоже мешает: там стоит тот, с кем он дерётся

-- Радиус кроны при масштабе 1 и доля высоты, с которой она начинается (замерено по моделям Green_*)
CanopyRules.Radius = { oak = 10.8, pine = 10.1, birch = 3.4, bush = 2.9 }
local START = { Olive = 0.1, Pine = 0.38 }

-- Сколько места для кроны в точке (x, z): до ближайшей арены минус обзор. Меньше нуля — на самой поляне
function CanopyRules.room(x, z, camps)
	local best = math.huge
	for _, c in ipairs(camps) do
		best = math.min(best, math.sqrt((x - c.x) ^ 2 + (z - c.z) ^ 2) - CanopyRules.ArenaView)
	end
	return best
end

-- Доля высоты, ниже которой у растения с таким именем голый ствол
function CanopyRules.start(name)
	return START[string.match(name, "^Green_(%a-)Far$") or string.match(name, "^Green_(%a+)") or ""] or 0
end

-- Эллипсоид кроны: центр по высоте (от середины детали) и полуоси с запасом. size — размер детали
function CanopyRules.crown(size, start)
	local m = CanopyRules.Margin
	return start * size.Y / 2, size.X / 2 + m, (1 - start) * size.Y / 2 + m, size.Z / 2 + m
end

-- Закрывает ли крона вид. eye и hero — камера и герой в осях детали { X, Y, Z }.
-- Возвращает нужную прозрачность (0 — не мешает).
function CanopyRules.hide(size, start, eye, hero)
	local cy, rx, ry, rz = CanopyRules.crown(size, start)
	-- в осях, где крона — шар радиуса 1 с центром в нуле
	local ax, ay, az = eye.X / rx, (eye.Y - cy) / ry, eye.Z / rz
	if ax * ax + ay * ay + az * az <= 1 then
		return CanopyRules.Inside
	end
	-- луч идёт к точке за героем на его же высоте, а не под землю
	local wx, wz = hero.X - eye.X, hero.Z - eye.Z
	local flat = math.sqrt(wx * wx + wz * wz)
	if flat < 0.01 then
		return 0
	end
	local far = 1 + CanopyRules.Behind / flat
	local dx, dy, dz = wx * far / rx, (hero.Y - eye.Y) / ry, wz * far / rz
	local dd = dx * dx + dy * dy + dz * dz
	local t = math.clamp(-(ax * dx + ay * dy + az * dz) / dd, 0, 1)
	local px, py, pz = ax + dx * t, ay + dy * t, az + dz * t
	return px * px + py * py + pz * pz <= 1 and CanopyRules.Between or 0
end

return CanopyRules
