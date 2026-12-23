-- ModuleScript "ArenaMap" -> ReplicatedStorage.Shared
-- Размеры гладиаторской арены и подземелья под ней: одни и те же числа берут сервер (Server.Trials.Hypogeum и Arena
-- строят) и клиент (ArenaCrowd сажает зрителей, TrialBoss ведёт камеру). Проверяет tests/arena.luau.
--
-- Оси обеих построек: +Z — к воротам чудовищ, +X — влево, если смотреть вдоль +Z. Ноль — центр арены.
--
--   Подземелье, вид сверху:            Арена, вид сверху:
--      арки I…X дугой вокруг арены        ворота чудовищ (+Z), над ними глашатай
--      5  6                               песок, радиус FLOOR
--    4      7                             решётка подъёмника, отсюда выходят герои
--    3      8                             трибуны кругом
--    2      9
--    1      10
--     главная комната (−Z)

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
ArenaMap.CELL_STEP = 22.5 -- градусов на арку
ArenaMap.CELL_FIRST = 78.75 -- середина первой арки
ArenaMap.CELLS = 10
ArenaMap.HALL = { x = 58, z0 = -122, z1 = -60 } -- главная комната: половина ширины, южная и северная стена

-- Рамка на полу по углу: лицом (−Z рамки) от центра наружу. Угол 0 — в главную комнату.
-- Если смотреть из комнаты на арену, первая арка слева, десятая справа.
function ArenaMap.polar(deg, r)
	local a = rad(deg)
	local out = Vector3.new(sin(a), 0, -cos(a))
	return CFrame.lookAt(out * r, out * (r + 1))
end

function ArenaMap.cellAngle(hall)
	return ArenaMap.CELL_FIRST + ArenaMap.CELL_STEP * (hall - 1)
end

function ArenaMap.pad(hall)
	return ArenaMap.polar(ArenaMap.cellAngle(hall), ArenaMap.PAD_AT)
end

-- Перед аркой в галерее, лицом к ней: сюда возвращаются из боя
function ArenaMap.before(hall)
	return ArenaMap.polar(ArenaMap.cellAngle(hall), 92) * CFrame.Angles(0, math.pi, 0)
end

-- Место существа в клетке: спит головой к решётке. dx, dz — его сдвиг в TrialRules.Levels
function ArenaMap.bed(hall, dx, dz)
	return ArenaMap.polar(ArenaMap.cellAngle(hall), ArenaMap.SLEEP_AT) * CFrame.new(-dx * 0.75, 0, (dz - 7) * 0.3)
end

-- Места бойцов в главной комнате: рамка у стены, лицом в комнату. Манекен перед стойкой, боец перед манекеном.
ArenaMap.DUMMY_AT = 8
ArenaMap.STAND_AT = 13
ArenaMap.BAY = 23.2 -- пролёт свода; в каждом пролёте стены две ниши бойцов в 5.7 от середины
ArenaMap.Spots = {}
do
	local h, bay = ArenaMap.HALL, ArenaMap.BAY
	for _, x in ipairs({ bay - 5.7, bay + 5.7, 2 * bay - 5.7, 2 * bay + 5.7 }) do -- сначала ближе к статуе, напротив выхода
		for _, s in ipairs({ -1, 1 }) do
			table.insert(ArenaMap.Spots, CFrame.new(s * x, 0, h.z0) * CFrame.Angles(0, math.pi, 0))
		end
	end
	for _, x in ipairs({ bay - 5.7, bay + 5.7 }) do -- ещё четыре у стены по сторонам от выхода
		for _, s in ipairs({ -1, 1 }) do
			table.insert(ArenaMap.Spots, CFrame.new(s * x, 0, h.z1))
		end
	end
end
ArenaMap.SPAWN = CFrame.new(0, 0, -72) -- вход из лобби, лицом к манекенам
ArenaMap.EXIT = CFrame.new(0, 0, -60.5)
ArenaMap.SELLER = CFrame.new(-50.5, 0, -101) * CFrame.Angles(0, rad(-84), 0) -- огр за прилавком у левой стены, лицом в комнату
ArenaMap.PASSAGE = { z = -71.5, half = 7.5 } -- проходы из комнаты в галерею: середина и половина ширины

------------------------------------------------------------------
-- Арена
------------------------------------------------------------------
ArenaMap.FLOOR = 48 -- радиус песка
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

local ROMAN = { "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X" }
function ArenaMap.roman(n)
	return ROMAN[n] or tostring(n)
end

return ArenaMap
