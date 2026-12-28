-- ModuleScript "ArenaMap" -> ReplicatedStorage.Shared
-- Размеры гладиаторской арены и подземелья под ней: одни и те же числа берут сервер (Server.Trials.Hypogeum и Arena
-- строят) и клиент (ArenaCrowd сажает зрителей, TrialBoss ведёт камеру). Проверяет tests/arena.luau.
--
-- Оси обеих построек: +Z — к воротам чудовищ, +X — влево, если смотреть вдоль +Z. Ноль — центр арены.
--
--   Подземелье, вид сверху:            Арена, вид сверху:
--      арки II…XIV дугой вокруг арены     ворота чудовищ (+Z), над ними глашатай
--       8                                 песок, радиус FLOOR
--    7      9                             решётка подъёмника, отсюда выходят герои
--    6      10                            трибуны кругом
--    5      11
--    4      12
--    3      13
--    2   1  14
--  портал  главная комната (−Z)  огр
--
--   Арка I прямо в главной комнате, посреди северной стены: её новичок видит сразу. Остальные по порядку налево от неё.

local ArenaMap = {}

local rad, sin, cos = math.rad, math.sin, math.cos

------------------------------------------------------------------
-- Подземелье
------------------------------------------------------------------
ArenaMap.CEILING = 21.6
ArenaMap.RING_IN, ArenaMap.RING_OUT = 84, 100 -- галерея: внутренняя и внешняя стена
ArenaMap.CELL_BACK = 56 -- задняя стена комнаты с платформой
ArenaMap.BARS = 67 -- решётка, за которой спит босс
ArenaMap.SLEEP_AT = 61.5
ArenaMap.PAD_AT, ArenaMap.PAD = 75.5, 12 -- платформа: расстояние от центра и сторона
ArenaMap.PAD_REACH = 7.5 -- платформа с запасом в полтора шага: от середины до края по каждой стороне, углы тоже считаются
ArenaMap.PAD_SUNK = 0.12 -- на столько ниже плит светится рамка платформы
ArenaMap.CELLS = 14
ArenaMap.SLOTS = ArenaMap.CELLS - 2 -- пролёты галереи 0…SLOTS, в них арки II…XIV
ArenaMap.CELL_STEP = 270 / (ArenaMap.SLOTS + 1) -- градусов на арку: галерея идёт от угла главной комнаты до угла, это три четверти круга
ArenaMap.CELL_FIRST = 45 + 1.5 * ArenaMap.CELL_STEP -- середина пролёта 1
-- Сетки галереи нарисованы для пролёта в 22,5° (tools/arena/gallery.py). Стены пролёта прямые, поэтому под другой шаг их
-- достаточно сузить по ширине. Комната первой арки стоит в главной комнате, она прежней ширины.
ArenaMap.MESH_STEP = 22.5
function ArenaMap.cellStep(hall)
	return hall == 1 and ArenaMap.MESH_STEP or ArenaMap.CELL_STEP
end
ArenaMap.SQUEEZE = math.tan(math.rad(ArenaMap.CELL_STEP / 2)) / math.tan(math.rad(ArenaMap.MESH_STEP / 2))
ArenaMap.HALL = { x = 58, z0 = -122, z1 = -60 } -- главная комната: половина ширины, южная и северная стена

-- Рамка на полу по углу: лицом (−Z рамки) от центра наружу. Угол 0 — в главную комнату.
function ArenaMap.polar(deg, r)
	local a = rad(deg)
	local out = Vector3.new(sin(a), 0, -cos(a))
	return CFrame.lookAt(out * r, out * (r + 1))
end

-- Пролёт галереи: угол середины. Если смотреть из комнаты на арену, первый слева.
function ArenaMap.slotAngle(slot)
	return ArenaMap.CELL_FIRST + ArenaMap.CELL_STEP * (slot - 1)
end

function ArenaMap.isOpenSlot(slot)
	return slot >= 0 and slot < ArenaMap.CELLS - 1
end

-- Рамка комнаты уровня: стена с аркой, решётка и платформа стоят в ней на расстояниях RING_IN, BARS и PAD_AT по −Z.
-- У арок галереи это центр арены, а комната первой арки сдвинута к главной комнате: её арка в северной стене.
local FIRST = CFrame.new(0, 0, ArenaMap.HALL.z1 + ArenaMap.RING_IN)
function ArenaMap.cell(hall)
	return hall == 1 and FIRST or ArenaMap.polar(ArenaMap.slotAngle(hall - 2), 0)
end

function ArenaMap.at(hall, r)
	return ArenaMap.cell(hall) * CFrame.new(0, 0, -r)
end

function ArenaMap.pad(hall)
	return ArenaMap.at(hall, ArenaMap.PAD_AT)
end

-- Перед аркой, лицом к ней: сюда возвращаются из боя
function ArenaMap.before(hall)
	return ArenaMap.at(hall, 92) * CFrame.Angles(0, math.pi, 0)
end

-- Место существа в клетке: спит головой к решётке. dx, dz — его сдвиг в TrialRules.Levels
function ArenaMap.bed(hall, dx, dz)
	return ArenaMap.at(hall, ArenaMap.SLEEP_AT) * CFrame.new(-dx * 0.75, 0, (dz - 7) * 0.3)
end

-- Места бойцов в главной комнате: рамка у стены, лицом в комнату. Манекен перед стойкой, боец перед манекеном.
ArenaMap.DUMMY_AT = 8
ArenaMap.STAND_AT = 13
ArenaMap.BAY = 23.2 -- пролёт свода; в каждом пролёте стены две ниши бойцов в 5.7 от середины
ArenaMap.Spots = {}
do
	local h, bay = ArenaMap.HALL, ArenaMap.BAY
	local niches = { bay - 5.7, bay + 5.7, 2 * bay - 5.7 } -- угловые ниши пусты: там портал, лавка огра и проходы
	for _, x in ipairs(niches) do -- сначала рядом с первой аркой: манекен и бой видны вместе
		for _, s in ipairs({ 1, -1 }) do
			table.insert(ArenaMap.Spots, CFrame.new(s * x, 0, h.z1))
		end
	end
	for _, x in ipairs(niches) do -- потом у южной стены, по сторонам от статуи
		for _, s in ipairs({ 1, -1 }) do
			table.insert(ArenaMap.Spots, CFrame.new(s * x, 0, h.z0) * CFrame.Angles(0, math.pi, 0))
		end
	end
end
ArenaMap.EXIT = CFrame.new(57.5, 0, -106.5) * CFrame.Angles(0, rad(90), 0) -- портал в лобби: левая стена, напротив огра
ArenaMap.SPAWN = CFrame.lookAt(Vector3.new(30, 0, -99), Vector3.new(0, 0, -60)) -- вход перед порталом: между колоннами видна первая арка
ArenaMap.SELLER = CFrame.new(-50.5, 0, -101) * CFrame.Angles(0, rad(-84), 0) -- огр за прилавком у левой стены, лицом в комнату
ArenaMap.PASSAGE = { z = -71.5, half = 7.5 } -- проходы из комнаты в галерею: середина и половина ширины

-- Путь по полу подземелья: точки от from до to (обе в осях постройки) вокруг колонн, через проход и по дуге галереи.
-- Дорожку к цели рисует клиент (ArenaGuide).
local AISLE, BEHIND, GALLERY = -80, -91, 92 -- свободный ряд у северной стены; ряд колонн; середина галереи
local PORCH = Vector3.new(0, 0, -72) -- перед первой аркой
local function bearing(p) -- угол вокруг арены: 0 — главная комната, растёт налево
	return math.deg(math.atan2(p.X, -p.Z)) % 360
end
local function inHall(p)
	return math.abs(p.X) < ArenaMap.HALL.x and p.Z < ArenaMap.HALL.z1 + ArenaMap.RING_IN - ArenaMap.CELL_BACK
end
function ArenaMap.path(from, to)
	local out = { Vector3.new(from.X, 0, from.Z) }
	local function add(x, z)
		table.insert(out, Vector3.new(x, 0, z))
	end
	-- из комнаты первой арки и в неё — только через саму арку
	local goal, porch = to, ArenaMap.HALL.z1 - 1
	if inHall(from) and from.Z > porch and not (inHall(to) and to.Z > porch) then
		from = PORCH
		add(from.X, from.Z)
	elseif inHall(to) and to.Z > porch and not (inHall(from) and from.Z > porch) then
		to = PORCH
	end
	local here, there = inHall(from), inHall(to)
	local a, b = bearing(from), bearing(to)
	if here and there then
		local line = Vector3.new(to.X - from.X, 0, to.Z - from.Z)
		local blocked = false
		for _, x in ipairs({ -34.8, -11.6, 11.6, 34.8 }) do -- колонны 4 на 4
			local d = Vector3.new(x - from.X, 0, BEHIND - from.Z)
			local near = from + line * math.clamp(d:Dot(line) / math.max(line:Dot(line), 0.01), 0, 1)
			blocked = blocked or Vector3.new(near.X - x, 0, near.Z - BEHIND).Magnitude < 4.5
		end
		if blocked then -- между колоннами проходим прямо, а не наискосок сквозь них
			add(from.Z < BEHIND and from.X or to.X, AISLE)
		end
	else
		local s = (here and b or a) <= 180 and 1 or -1 -- ближний из двух проходов
		if here and from.Z < AISLE - 4 then
			add(from.X, AISLE)
		end
		local function door(back)
			local points = { { 50, -79 }, { 62, ArenaMap.PASSAGE.z }, { 65, -65 } }
			for i = 1, 3 do
				local p = points[back and 4 - i or i]
				add(s * p[1], p[2])
			end
		end
		if here then
			door(false)
			a = s > 0 and 45 or 315
		elseif there then
			b = s > 0 and 45 or 315
		end
		local n = math.max(1, math.ceil(math.abs(b - a) / 11))
		for i = here and 1 or 0, there and n - 1 or n do
			local cf = ArenaMap.polar(a + (b - a) * i / n, GALLERY)
			add(cf.X, cf.Z)
		end
		if there then
			door(true)
			if to.Z < AISLE - 4 then
				add(to.X, AISLE)
			end
		end
	end
	add(to.X, to.Z)
	if goal ~= to then
		add(goal.X, goal.Z)
	end
	return out
end

------------------------------------------------------------------
-- Арена
------------------------------------------------------------------
ArenaMap.FLOOR = 48 -- радиус песка
ArenaMap.SAND = ArenaMap.FLOOR + 8 -- край ровного песка, дальше он на ладонь ниже
ArenaMap.CITY = 122 -- отсюда поднимается городская стена
ArenaMap.WALL = 11 -- высота стены перед трибунами
ArenaMap.SIDES = 24
ArenaMap.TIERS = 6
ArenaMap.TIER_DEPTH, ArenaMap.TIER_RISE = 5, 3
ArenaMap.LIFT = Vector3.new(0, 0, -14) -- середина подъёмника
ArenaMap.LIFT_DEPTH = 13
ArenaMap.BOSS = Vector3.new(0, 0, 3) -- от этой точки считаются места существ (pack в TrialRules)
ArenaMap.GATE = Vector3.new(0, 0, 47) -- порог ворот
ArenaMap.GATE_W, ArenaMap.GATE_H = 18, 19
ArenaMap.TUNNEL = 22 -- глубина тёмного хода за воротами
ArenaMap.HERALD = Vector3.new(0, 25.5, 45.5) -- пол балкона над воротами
ArenaMap.IMPERIAL = 56.7 -- ложа императора напротив ворот: расстояние от центра, пол и ряды, которые она занимает
ArenaMap.IMPERIAL_Y = 17
ArenaMap.LEASH = 45 -- дальше от центра существо не уходит

-- Где стоит герой на подъёмнике: i из n, лицом к воротам
function ArenaMap.start(i, n)
	local p = ArenaMap.LIFT + Vector3.new(n == 1 and 0 or (i - (n + 1) / 2) * 3.2, 3.5, 0)
	return CFrame.lookAt(p, p + Vector3.new(0, 0, 1))
end

-- Сторона s из SIDES: угол середины. Стороны у ворот заняты порталом ворот.
function ArenaMap.sideAngle(s)
	return 360 / ArenaMap.SIDES * s
end
function ArenaMap.isGateSide(s)
	local a = math.abs((ArenaMap.sideAngle(s) - 180 + 180) % 360 - 180)
	return a <= 15.1
end

-- Ряд k: внутренний радиус и высота сиденья
function ArenaMap.tier(k)
	return ArenaMap.FLOOR + 2 + (k - 1) * ArenaMap.TIER_DEPTH, ArenaMap.WALL - 0.5 + (k - 1) * ArenaMap.TIER_RISE
end

-- Места зрителей: рамки на сиденьях лицом к песку. share — доля занятых мест, порядок всегда один и тот же.
function ArenaMap.seats(share)
	local rng, out = Random.new(64), {}
	for k = 1, ArenaMap.TIERS do
		local r, y = ArenaMap.tier(k)
		r += ArenaMap.TIER_DEPTH * 0.55
		for s = 0, ArenaMap.SIDES - 1 do
			if not ArenaMap.isGateSide(s) and not (s == 0 and k > 1) then -- за ложей императора никто не сидит
				local half = r * math.tan(math.pi / ArenaMap.SIDES)
				local n = math.floor(half * 2 / 2.7)
				local cf = ArenaMap.polar(ArenaMap.sideAngle(s), r) * CFrame.Angles(0, math.pi, 0)
				for i = 1, n do
					local taken, dx, dz = rng:NextNumber(), rng:NextNumber(-0.3, 0.3), rng:NextNumber(-0.4, 0.4)
					if taken < share then
						table.insert(out, cf * CFrame.new((i - (n + 1) / 2) * 2.7 + dx, y, dz))
					end
				end
			end
		end
	end
	return out
end

local ROMAN = { "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X", "XI", "XII", "XIII", "XIV" }
function ArenaMap.roman(n)
	return ROMAN[n] or tostring(n)
end

return ArenaMap
