-- ModuleScript "PiratesHome" -> ReplicatedStorage.Shared.HomeWorlds
-- Локация своей базы расы Pirates: остров с пиратской гаванью (что здесь должно быть — docs/home-worlds.md).
-- Посреди острова замок игрока из матча (его ставит общая основа, круг радиусом 100 свободен). Передние ворота смотрят
-- в -z на портовую площадь и причал с галеоном. Бухта открыта на закат (-x, чуть к +z: там садится солнце профиля
-- LightProfiles/Pirates), у выхода в море скала-череп. Постройки стоят кольцом вокруг замка вдоль дороги.
-- Земля на высоте 0, вода на -4.

local WATER, SEABED = -4, -20
local BAY = -202 -- середина бухты по z

-- от дешёвого к дорогому: цену и доход даёт порядок (Economy)
local PLOTS = {
	{ id = "market", name = "Рыбный рынок", about = "Навесы у причала: рыба, специи и вещи, о прошлом которых не спрашивают.", price = 200, x = 76, z = -122, yaw = 90, w = 38, d = 28 },
	{ id = "tavern", name = "Таверна «Пьяный кракен»", about = "Шумная таверна, где спорят о картах сокровищ.", price = 300, x = -76, z = -122, yaw = -90, w = 34, d = 32 },
	{ id = "lookout", name = "Дом картографа", about = "Дом с картами всех морей и подзорной трубой на балконе.", price = 400, x = -124, z = 54, yaw = -90, w = 26, d = 26 },
	{ id = "battery", name = "Береговая батарея", about = "Пушки смотрят на вход в гавань.", price = 450, x = -140, z = -114, yaw = 0, w = 38, d = 30 },
	{ id = "lighthouse", name = "Маяк", about = "Огонь, по которому свои корабли находят дорогу домой.", price = 500, x = -176, z = -68, yaw = -90, w = 22, d = 22 },
	{ id = "shipyard", name = "Верфь", about = "Стапель, доски и запах смолы: здесь чинят корабли.", price = 600, x = 126, z = -196, yaw = 90, w = 46, d = 32 },
	{ id = "treasury", name = "Сокровищница", about = "Хранилище добычи под семью замками.", price = 800, x = 124, z = 54, yaw = 90, w = 40, d = 34 },
}

-- Лесопилка и каменоломня: площадки 28 на 24 у боковых ворот
local SAWMILL = { x = -136, z = -38, yaw = -90 }
local QUARRY = { x = 136, z = -38, yaw = 90 }

-- Жилые дома, все разные: модель, x, z, поворот
local HOUSES = {
	{ "Wreck", -126, 6, -90 }, { "ShackA", -102, 104, -42 }, { "Round", -54, 128, 0 }, { "Store", 0, 138, 0 },
	{ "Forge", 58, 128, 0 }, { "ShackB", 104, 106, 42 }, { "Stilt", 128, -132, 90 },
}

-- Узлы 1..10 — двор замка, их добавляет основа. Здесь наружные, с одиннадцатого
local NODES = {
	{ 0, -76 }, -- 11 передние ворота
	{ 0, -110 }, -- 12 портовая площадь
	{ 46, -96 }, -- 13
	{ 92, -54 }, -- 14 к каменоломне
	{ 106, -2 }, -- 15
	{ 94, 48 }, -- 16 к сокровищнице
	{ 60, 90 }, -- 17
	{ 0, 108 }, -- 18 за замком
	{ -60, 90 }, -- 19
	{ -94, 48 }, -- 20 к дому картографа
	{ -106, -2 }, -- 21
	{ -92, -54 }, -- 22 к лесопилке
	{ -46, -96 }, -- 23
	{ 0, -146 }, -- 24 начало причала
	{ 0, -196 }, -- 25 площадка у галеона
	{ 102, -98 }, -- 26
	{ 104, -160 }, -- 27 к верфи
	{ -106, -88 }, -- 28
	{ -110, -138 }, -- 29 берег у батареи
}
local FIRST = 11
local EDGES = { { 1, 11 }, { 11, 12 }, { 12, 13 }, { 13, 14 }, { 14, 15 }, { 15, 16 }, { 16, 17 }, { 17, 18 }, { 18, 19 }, { 19, 20 }, { 20, 21 }, { 21, 22 }, { 22, 23 },
	{ 23, 12 }, { 12, 24 }, { 24, 25 }, { 14, 26 }, { 26, 27 }, { 22, 28 }, { 28, 29 } }

-- Двери домов: от узла к двери тоже идёт тропинка
local HOMES = {
	{ door = { -108, 6 }, node = 21 },
	{ door = { -92, 94 }, node = 19 },
	{ door = { -50, 113 }, node = 19 },
	{ door = { 0, 124 }, node = 18 },
	{ door = { 50, 113 }, node = 17 },
	{ door = { 93, 95 }, node = 17 },
	{ door = { 106, -132 }, node = 27 },
}

local function smooth(v)
	v = math.clamp(v, 0, 1)
	return v * v * (3 - 2 * v)
end

local function lerp(a, b, t)
	return a + (b - a) * t
end

-- плавные неровности, -1..1
local function wave(x, z)
	return (math.sin(x * 0.061 + 1.3) * math.cos(z * 0.053) + math.sin((x + z) * 0.037 + 2.1) + 0.6 * math.sin(x * 0.13 - z * 0.11)) / 2.6
end

-- Расстояние до кромки бухты (меньше нуля — вода) и до внешнего берега (меньше нуля — море)
local function shores(x, z)
	local w = wave(x, z)
	local dx = math.max(x - 40, 0)
	local half = 56 + math.max(-110 - x, 0) * 0.32 -- к морю бухта шире
	local ex, ez = x / 206, (z + 66) / 244
	return math.sqrt(dx * dx + (z - BAY) ^ 2) - half + w * 2, (1 - math.sqrt(ex * ex + ez * ez)) * 206 + w * 5
end

local PATHS = {} -- отрезки дорог и тропинок
for _, e in ipairs(EDGES) do
	local a, b = NODES[e[1] - FIRST + 1], NODES[e[2] - FIRST + 1]
	if a and b then
		table.insert(PATHS, { a, b })
	end
end
for _, h in ipairs(HOMES) do
	table.insert(PATHS, { NODES[h.node - FIRST + 1], h.door })
end

local function pathDistance(x, z)
	local best = math.huge
	for _, p in ipairs(PATHS) do
		local a, b = p[1], p[2]
		local dx, dz = b[1] - a[1], b[2] - a[2]
		local t = math.clamp(((x - a[1]) * dx + (z - a[2]) * dz) / (dx * dx + dz * dz), 0, 1)
		local px, pz = x - a[1] - dx * t, z - a[2] - dz * t
		best = math.min(best, px * px + pz * pz)
	end
	return math.sqrt(best)
end

-- Ровные места: здания, лесопилка, каменоломня и дома. { x, z, половина ширины по x, половина по z }
local FLAT = { { SAWMILL.x, SAWMILL.z, 12, 14 }, { QUARRY.x, QUARRY.z, 12, 14 } }
for _, p in ipairs(PLOTS) do
	local turned = p.yaw % 180 ~= 0
	table.insert(FLAT, { p.x, p.z, (turned and p.d or p.w) / 2, (turned and p.w or p.d) / 2 })
end
for _, h in ipairs(HOUSES) do
	table.insert(FLAT, { h[2], h[3], 15, 15 })
end

-- Расстояние до ближайшего ровного места, 0 — внутри
local function flatDistance(x, z)
	local best = math.huge
	for _, f in ipairs(FLAT) do
		best = math.min(best, math.max(math.abs(x - f[1]) - f[3], math.abs(z - f[2]) - f[4], 0))
	end
	return best
end

local function ground(x, z)
	local bay, sea = shores(x, z)
	if sea < -45 then
		return nil -- открытое море: дна не видно
	end
	local shore = math.min(bay, sea)
	if shore < 0 then
		return math.max(SEABED, WATER + shore * 0.62)
	end
	local h = WATER * (1 - smooth(shore / 8))
	-- холмы по внешнему краю острова: закрывают море за спиной
	local rise = smooth((62 - sea) / 30) * smooth(sea / 12) * smooth((bay - 6) / 26)
	local tall = 24 + 11 * wave(x * 1.7, z * 1.7)
	tall *= 0.35 + 0.65 * smooth((x + 190) / 100) -- к закату ниже: солнце и скала-череп видны
	rise *= smooth((flatDistance(x, z) - 2) / 12) * smooth((pathDistance(x, z) - 6) / 10)
	return lerp(h, math.max(h, tall), rise)
end

-- Причал: ствол от набережной и площадка поперёк
local DECK = 0.2
local function onPier(x, z)
	return (math.abs(x) < 6 and z < -138 and z > -193) or (math.abs(x) < 18 and z <= -192 and z > -216)
end

local function height(x, z)
	if onPier(x, z) then
		return DECK
	end
	return ground(x, z) or SEABED
end

local function material(x, z)
	local bay, sea = shores(x, z)
	local shore = math.min(bay, sea)
	if shore < 0 then
		return "Sand"
	end
	local dx = (ground(x + 3, z) or 0) - (ground(x - 3, z) or 0)
	local dz = (ground(x, z + 3) or 0) - (ground(x, z - 3) or 0)
	if dx * dx + dz * dz > 90 then
		return "Rock"
	end
	if math.abs(x) < 54 and z > -146 and z < -92 then
		return "Cobblestone" -- портовая площадь
	end
	local path = pathDistance(x, z)
	if path < 5 then
		return "Ground"
	end
	if shore < 8 + 4 * wave(x * 2, z * 2) then
		return "Sand"
	end
	if (ground(x, z) or 0) > 3 or wave(x * 3, z * 3) > 0.25 then
		return "LeafyGrass"
	end
	return path < 7.5 and "Ground" or "Grass"
end

return {
	castle = true, -- посреди острова замок расы из матча
	radius = 330,
	reach = 320,
	bottom = -24,
	top = 60,
	water = WATER,
	fall = -18,
	rock = "Rock",
	ground = ground,
	height = height,
	material = material,
	arrive = { x = 0, z = -199, yaw = 180, y = DECK },
	route = { { 0, -186 }, { 0, -110 }, { 0, -76 } },
	spawn = { x = 0, z = -124, yaw = 180 },
	exit = { x = -34, z = -108, yaw = 180 },
	trials = { x = 34, z = -108, yaw = 180 },
	sign = { x = 0, y = 78, z = 0 },
	banner = { x = 14, z = -104, yaw = 0 },
	border = { { 156, -60 }, { 156, 86 }, { 124, 134 }, { 60, 158 }, { -60, 158 }, { -124, 134 }, { -156, 86 }, { -160, -20 }, { -194, -44 }, { -194, -90 },
		{ -172, -136 }, { -150, -156 }, { -70, -258 }, { 90, -258 }, { 156, -232 } },
	nodes = NODES,
	edges = EDGES,
	homes = HOMES,
	guards = {
		{ x = -9, z = -140, yaw = 0, class = "Spear", rank = 2 },
		{ x = 9, z = -140, yaw = 0, class = "Spear", rank = 2 },
		{ x = -15, z = -195, yaw = 90, class = "Archer", rank = 1 },
	},
	plots = PLOTS,
	sawmill = SAWMILL,
	quarry = QUARRY,
	-- ниже поля только этой локации: их читают PiratesLand и PiratesLife
	shores = shores,
	pathDistance = pathDistance,
	flatDistance = flatDistance,
	flats = FLAT,
	bay = BAY,
	pier = { x = 0, z = -204, y = DECK }, -- площадка на конце причала
	ship = { x = 24, z = -237, yaw = 90 }, -- нос к выходу из бухты
	skull = { x = -212, z = -232, yaw = -90 }, -- лицом к гавани
	houses = HOUSES,
	lamps = { { -9, -100, 0 }, { 9, -100, 0 }, { -24, -139, 0 }, { 24, -139, 0 }, { -53, -100, -45 }, { 53, -100, 45 }, { 107, -74, 90 }, { -108, -70, -90 }, { 112, 18, 90 },
		{ -112, 24, -90 }, { 80, 86, 45 }, { -80, 86, -45 }, { 24, 118, 0 }, { -24, 118, 0 }, { 110, -152, 90 }, { -118, -134, 0 }, { 5.2, -160, 90 }, { -5.2, -176, -90 }, { 16, -194, 0 } },
	fires = { { -36, -128 }, { 34, 124 } },
}
