-- ModuleScript "LobbyLifeRules" -> ReplicatedStorage.Shared
-- Правила живности лобби без Roblox-объектов: смена караула у ворот замка и поведение голубей на площади.
-- Рисует всё клиент (LobbyLife.client.lua). Караул считается только из общего времени сервера,
-- поэтому все игроки видят одну и ту же смену, а по сети ничего не идёт. Проверка: luau tests/lobbylife.luau

local Rules = {}

------------------------------------------------------------------
-- Смена караула. Рамка ворот: начало — середина порога, -Z к площади, X вдоль стены.
-- Места 1 и 2 — первая пара (левый и правый), 3 и 4 — вторая. Пары стоят на посту по очереди.
------------------------------------------------------------------
Rules.CYCLE = 100 -- секунд от смены до смены
Rules.POST = { x = 14, z = -13 } -- пост: сбоку от ворот на террасе
Rules.INSIDE = 9 -- z за воротами, где стражу уже не видно
Rules.WALK = 7 -- стадов в секунду, строевым шагом
Rules.SCALE = 1.7 -- стража крупнее обычного бойца: до ворот больше ста стадов
Rules.GATE_TIME = 2.6 -- ворота открываются столько секунд
local LANE = 3 -- пара идёт в колонну по двое, каждый на столько от середины
local FACE_Z = -20 -- здесь смена поворачивается к посту
local SALUTE = 2.2

local FRONT, INWARD = 0, math.pi -- поворот вокруг Y: 0 — лицом к площади (-Z), π — к воротам

-- Путь { t, x, z } по точкам с постоянной скоростью
local function route(t0, points)
	local out, t = {}, t0
	for i, p in ipairs(points) do
		if i > 1 then
			local q = points[i - 1]
			t += math.sqrt((p[1] - q[1]) ^ 2 + (p[2] - q[2]) ^ 2) / Rules.WALK
		end
		out[i] = { t = t, x = p[1], z = p[2] }
	end
	return out, t
end

local P = Rules.POST
-- смена выходит и встаёт лицом к посту
local comeIn, tMeet = route(Rules.GATE_TIME, { { LANE, Rules.INSIDE }, { LANE, FACE_Z }, { P.x, FACE_Z } })
local tSalute = tMeet + 0.6
-- старый караул уходит внутрь, смена занимает пост
local goOut, tGone = route(tSalute + SALUTE + 0.3, { { P.x, P.z }, { LANE, P.z }, { LANE, Rules.INSIDE } })
local takePost, tDone = route(tSalute + SALUTE + 1.6, { { P.x, FACE_Z }, { P.x, P.z } })
Rules.CEREMONY = math.max(tGone, tDone) + Rules.GATE_TIME

local function along(path, t)
	local n = #path
	if t <= path[1].t then
		return path[1].x, path[1].z, false, nil
	end
	for i = 1, n - 1 do
		local a, b = path[i], path[i + 1]
		if t < b.t then
			local k = (t - a.t) / (b.t - a.t)
			local dx, dz = b.x - a.x, b.z - a.z
			return a.x + dx * k, a.z + dz * k, true, math.atan2(-dx, -dz)
		end
	end
	return path[n].x, path[n].z, false, nil
end

-- Насколько открыты ворота в момент time (общее время сервера): 0 — закрыты, 1 — открыты
function Rules.gate(time)
	local t = time % Rules.CYCLE
	local k = math.min(t / Rules.GATE_TIME, (Rules.CEREMONY - t) / Rules.GATE_TIME)
	k = math.clamp(k, 0, 1)
	return k * k * (3 - 2 * k)
end

-- Где страж места slot (1..4): x, z, поворот, идёт ли, видно ли его, секунды приветствия или nil
function Rules.guard(slot, time)
	local side = slot % 2 == 1 and -1 or 1
	local pair = slot <= 2 and 0 or 1
	local t = time % Rules.CYCLE
	local relief = pair == math.floor(time / Rules.CYCLE) % 2 -- в этой смене пара заступает
	local salute = t >= tSalute and t < tSalute + SALUTE and t - tSalute or nil
	local x, z, moving, yaw
	if relief then
		if t < tMeet then
			x, z, moving, yaw = along(comeIn, t)
			yaw = yaw or FRONT
		else
			x, z, moving, yaw = along(takePost, t)
			yaw = (moving or t < tDone) and INWARD or FRONT
		end
		-- до открытия ворот стоит в тёмном проходе
		return x * side, z, yaw * (yaw == INWARD and 1 or side), moving, t > 0.4, salute
	end
	x, z, moving, yaw = along(goOut, t)
	yaw = yaw or (t < tGone and FRONT or INWARD)
	return x * side, z, yaw * (yaw == INWARD and 1 or side), moving, t < tGone, salute
end

------------------------------------------------------------------
-- Голуби. Координаты — от центра площади.
------------------------------------------------------------------
Rules.SCARE = 13 -- ближе этого игрок спугивает голубя
Rules.PANIC = 9 -- вспорхнувший голубь поднимает соседей в таком радиусе
Rules.CLEAR = 24 -- стая садится только туда, где в этом радиусе никого нет
-- Места кормёжки: в стороне от кругов боя, порталов, палатки и статуи
Rules.Feeding = { { x = -38, z = -26 }, { x = 30, z = 0 }, { x = -14, z = 46 }, { x = -10, z = -46 }, { x = -46, z = 4 } }
Rules.FEED_R = 6
-- Куда взлетают: зубцы стены и башни у обрыва (угол, радиус, высота от пола)
Rules.Roosts = {
	{ deg = -104, r = 65.3, y = 47, eave = 10.7 }, { deg = 104, r = 65.3, y = 47, eave = 10.7 },
	{ deg = -40, r = 73.4, y = 25.6 }, { deg = 20, r = 73.4, y = 25.6 }, { deg = 60, r = 73.4, y = 25.6 },
}
-- Место на насесте: t — сдвиг вдоль стены от его середины. Возвращает x, y, z от центра площади.
-- Высоты сняты с моделей Lobby_Wall и Lobby_WallTower: на башне сидят по краю круглой крыши (eave — её радиус),
-- на стене середина приходится на просвет между зубцами, по бокам — верх зубцов.
function Rules.seat(roost, t)
	local r, y = roost.r, roost.y
	if roost.eave then
		r += roost.eave - math.sqrt(math.max(roost.eave ^ 2 - t * t, 0))
	elseif math.abs(t) < 2.3 then
		y = 23.3
	end
	local a = math.rad(roost.deg)
	return math.cos(a) * r - math.sin(a) * t, y, math.sin(a) * r + math.cos(a) * t
end

-- Ближайший игрок к точке: расстояние по земле. people — список { x, z }
function Rules.nearest(x, z, people)
	local best = math.huge
	for _, p in ipairs(people) do
		best = math.min(best, math.sqrt((p.x - x) ^ 2 + (p.z - z) ^ 2))
	end
	return best
end

-- Свободное место кормёжки: никого рядом и не занято другой стаей. Среди подходящих — случайное; nil, если таких нет
function Rules.feedingSpot(people, taken, rng)
	local free = {}
	for i, s in ipairs(Rules.Feeding) do
		if not taken[i] and Rules.nearest(s.x, s.z, people) > Rules.CLEAR then
			table.insert(free, i)
		end
	end
	return free[1] and free[rng:NextInteger(1, #free)] or nil
end

-- Самый дальний от испугавшего насест (стая летит прочь)
function Rules.roost(x, z)
	local best, far = 1, -1
	for i, s in ipairs(Rules.Roosts) do
		local a = math.rad(s.deg)
		local d = (math.cos(a) * s.r - x) ^ 2 + (math.sin(a) * s.r - z) ^ 2
		if d > far then
			best, far = i, d
		end
	end
	return best
end

-- Дуга полёта: доля k от a к b с подъёмом lift посередине
function Rules.arc(a, b, lift, k)
	return a + (b - a) * k + lift * 4 * k * (1 - k)
end

return Rules
