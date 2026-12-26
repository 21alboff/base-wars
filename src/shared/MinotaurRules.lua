-- ModuleScript "MinotaurRules" -> ReplicatedStorage.Shared
-- Бой с минотавром, арка «Лабиринт»: выбор приёма и форма опасных зон. Без Roblox-сервисов, проверяет tests/minotaur.luau.
-- Числа урона и темпа — в TrialRules.Monsters.Minotaur, поведение на сервере — Server.Trials.Minotaur.
--
--   таран  — полоса до самой стены; добежал — рог застрял, STUCK секунд его можно бить, удары по нему сильнее;
--   взмах  — сектор спереди, за спиной безопасно;
--   удар   — трещины квадратными кольцами, как ходы лабиринта: между кольцами безопасно, в каждом кольце есть проход;
--   ярость — с FURY_AT здоровья ревёт и дальше бьёт сериями по SERIES приёмов почти без пауз.

local R = {}

R.STUCK = 3 -- сколько секунд рог сидит в стене
R.LANE = 8 -- ширина полосы тарана
R.NOSE = 7 -- рога впереди корня
R.SWEEP_R, R.SWEEP_HALF = 14, 75 -- радиус взмаха и половина дуги в градусах
R.HIT_X, R.HIT_Z = 2.6, -9.5 -- куда приходит секира при ударе в пол, в осях минотавра
R.CORE = 3.2 -- вокруг секиры бьёт всегда
R.RINGS = { 6.5, 12.5, 18.5 } -- трещины: половина стороны каждого квадрата
R.CRACK = 0.8 -- половина ширины трещины
R.DOOR = 5 -- ширина прохода в кольце
R.TOUCH = 0.9 -- насколько тело героя шире точки
R.JUMP = 3 -- подпрыгнул выше этого над полом — трещина не задела
R.FURY_AT = 0.35
R.SERIES = 3
R.FURY_WINDUP = 0.8 -- в ярости замах короче, но не короче, чем нужно, чтобы уйти шагом
R.SHORTEST = { sweep = 1.45, slam = 1.15, charge = 1.2 }
R.REACH = 27 -- дальше трещины не достают
R.CHASE = 3 -- столько секунд идёт к далёкому герою, потом снова таран
R.NEAR, R.FAR = 13, 20 -- ближе — взмах, дальше — таран, между ними удар в пол

-- Чем бить. dist — до героя; n — который это приём с начала боя; last — прошлый приём. nil — рано, пусть подойдёт
function R.pick(dist, n, last)
	if dist > R.FAR then
		if last ~= "charge" then
			return "charge"
		end
		return dist <= R.REACH and "slam" or nil -- таран за тараном не идёт: сначала подходит или бьёт трещинами
	end
	if n % 4 == 0 and last ~= "charge" then
		return "charge" -- таран — время игрока бить: он приходит, даже если держаться вплотную
	end
	if dist <= R.NEAR then
		return last == "sweep" and "slam" or "sweep"
	end
	return last == "slam" and "charge" or "slam"
end

-- Сколько пробежит от (px, pz) в сторону (dx, dz), пока рога не войдут в стену круглой арены радиуса r с серединой (cx, cz)
function R.toWall(px, pz, dx, dz, cx, cz, r)
	local ox, oz = px - cx, pz - cz
	local b = ox * dx + oz * dz
	local c = ox * ox + oz * oz - r * r
	local root = b * b - c
	if root <= 0 then
		return 0
	end
	return math.max(0, -b + math.sqrt(root) - R.NOSE)
end

-- Герой в секторе взмаха: (x, z) — его место в осях минотавра, перёд −Z
function R.inSweep(x, z)
	local d = math.sqrt(x * x + z * z)
	if d > R.SWEEP_R + R.TOUCH then
		return false
	end
	if d < 2.5 then -- вплотную
		return z < 1
	end
	return math.deg(math.acos(math.clamp(-z / d, -1, 1))) <= R.SWEEP_HALF
end

-- Сторона, в которой у кольца i проход: 0 — дальняя (−Z), 1 — правая, 2 — ближняя, 3 — левая. turn сдвигает рисунок
function R.doorSide(i, turn)
	return (i + turn) % 4
end

-- Сколько длится замах: seconds — из TrialRules
function R.windup(move, seconds, fury)
	return fury and math.min(seconds, math.max(seconds * R.FURY_WINDUP, R.SHORTEST[move])) or seconds
end

-- Прямоугольники трещин: { середина x, середина z, размер x, размер z } от точки удара
function R.cracks(turn)
	local out = {}
	local w = R.CRACK * 2
	for i, r in ipairs(R.RINGS) do
		for side = 0, 3 do
			local along = side % 2 == 0 -- тянется по X
			local s = (side == 0 or side == 3) and -1 or 1
			local function add(mid, len)
				table.insert(out, along and { mid, s * r, len, w } or { s * r, mid, w, len })
			end
			local full = r * 2 + (along and w or -w) -- углы достаются дальней и ближней сторонам
			if side == R.doorSide(i, turn) then
				local len = (full - R.DOOR) / 2
				add(-(R.DOOR + len) / 2, len)
				add((R.DOOR + len) / 2, len)
			else
				add(0, full)
			end
		end
	end
	return out
end

-- Каким рисовать прямоугольник трещины: ровно там, где он бьёт
function R.shown(c)
	return c[3] + R.TOUCH, c[4] + R.TOUCH
end

-- Герой на трещине или под самой секирой; (x, z) — от точки удара, up — высота ног над полом
function R.onCrack(list, x, z, up)
	if up > R.JUMP then
		return false
	end
	if x * x + z * z <= R.CORE * R.CORE then
		return true
	end
	for _, c in ipairs(list) do
		if math.abs(x - c[1]) <= c[3] / 2 + R.TOUCH * 0.5 and math.abs(z - c[2]) <= c[4] / 2 + R.TOUCH * 0.5 then
			return true
		end
	end
	return false
end

return R
