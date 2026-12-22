-- ModuleScript "PiratesHome" -> ReplicatedStorage.Shared.HomeWorlds
-- Локация своей базы расы Pirates: остров с пиратской гаванью (что здесь должно быть — docs/home-worlds.md).
-- Остров — подкова вокруг бухты, открытой на закат (-x, чуть к +z: там садится солнце профиля LightProfiles/Pirates).
-- Восток: терраса с крепостью капитана, игрок появляется на ней лицом к бухте. Ниже площадь, от неё причал с галеоном.
-- По берегам бухты места под здания, у входа в бухту скала-череп. Уровень воды 0, набережная 3, терраса 14.

local QUAY, TERRACE, SEABED = 3, 14, -16

local PLOTS = {
	{ id = "tavern", name = "Таверна «Пьяный кракен»", price = 300, x = 40, z = -80, yaw = 180, w = 34, d = 32 },
	{ id = "market", name = "Рыбный рынок", price = 200, x = -10, z = -92, yaw = 180, w = 38, d = 28 },
	{ id = "shipyard", name = "Верфь", price = 600, x = -66, z = -94, yaw = 180, w = 46, d = 32 },
	{ id = "lighthouse", name = "Маяк", price = 500, x = -136, z = -84, yaw = 180, w = 22, d = 22 },
	{ id = "treasury", name = "Сокровищница", price = 800, x = 44, z = 90, yaw = 0, w = 40, d = 34 },
	{ id = "lookout", name = "Дом картографа", price = 400, x = -12, z = 102, yaw = 0, w = 26, d = 26 },
	{ id = "battery", name = "Береговая батарея", price = 450, x = -74, z = 108, yaw = 0, w = 38, d = 30 },
}

local NODES = {
	{ 56, 0 }, -- 1 площадь
	{ 52, -48 }, -- 2 к таверне
	{ 8, -68 }, -- 3 у рынка
	{ -40, -72 }, -- 4 у верфи
	{ -100, -72 }, -- 5 северная коса
	{ -122, -66 }, -- 6 у маяка
	{ 56, 48 }, -- 7 к сокровищнице
	{ 8, 78 }, -- 8 южная набережная
	{ -40, 85 }, -- 9 у батареи
	{ -108, 88 }, -- 10 южная коса
	{ 98, 0 }, -- 11 терраса
	{ 20, 0 }, -- 12 начало причала
	{ -50, 0 }, -- 13 причал у галеона
}
local EDGES = { { 1, 2 }, { 2, 3 }, { 3, 4 }, { 4, 5 }, { 5, 6 }, { 1, 7 }, { 7, 8 }, { 8, 9 }, { 9, 10 }, { 1, 11 }, { 1, 12 }, { 12, 13 } }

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
	local bx, bz = (x + 70) / 92, (z - 5) / 62
	local b = math.sqrt(bx * bx + bz * bz)
	b = lerp(b, math.min(b, math.abs(z - 20) / 58), smooth((-45 - x) / 60)) -- выход в море
	local ex, ez = (x - 10) / 190, z / 185
	return (b - 1) * 62 + w * 2, (1 - math.sqrt(ex * ex + ez * ez)) * 185 + w * 5
end

local function pathDistance(x, z)
	local best = math.huge
	for _, e in ipairs(EDGES) do
		local a, b = NODES[e[1]], NODES[e[2]]
		local dx, dz = b[1] - a[1], b[2] - a[2]
		local t = math.clamp(((x - a[1]) * dx + (z - a[2]) * dz) / (dx * dx + dz * dz), 0, 1)
		local px, pz = x - a[1] - dx * t, z - a[2] - dz * t
		best = math.min(best, px * px + pz * pz)
	end
	return math.sqrt(best)
end

-- Хижины лагеря: модель, x, z, поворот
local SHACKS = { { "ShackA", 77, -76, 125 }, { "ShackB", 78, 79, 50 }, { "ShackA", 14, 98, 0 }, { "ShackB", -112, 112, 0 }, { "ShackA", -104, -100, 180 } }

-- Насколько точка внутри ровной площадки места: 1 — внутри, 0 — дальше 10 стадов от края
local function flatness(x, z)
	local best = 0
	for _, p in ipairs(PLOTS) do -- все места повёрнуты на 0 или 180, поэтому стороны вдоль осей
		local d = math.max(math.abs(x - p.x) - p.w / 2, math.abs(z - p.z) - p.d / 2)
		best = math.max(best, smooth(1 - (d - 2) / 10))
	end
	for _, h in ipairs(SHACKS) do
		best = math.max(best, smooth(1 - (math.sqrt((x - h[2]) ^ 2 + (z - h[3]) ^ 2) - 15) / 10))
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
		return math.max(SEABED, shore * 0.62)
	end
	local h = QUAY * smooth(shore / 7)
	-- терраса крепости: обрыв к площади, посередине пологий подъём
	local side = smooth((76 - math.abs(z)) / 10)
	local ramp = smooth((12 - math.abs(z)) / 5)
	local up = lerp(smooth((x - 82) / 5), math.clamp((x - 62) / 26, 0, 1), ramp) * side
	h = lerp(h, TERRACE, up)
	-- холмы по внешнему краю острова: закрывают море за спиной
	local rise = smooth((62 - sea) / 30) * smooth(sea / 12)
	local tall = 27 + 11 * wave(x * 1.7, z * 1.7)
	tall *= 0.35 + 0.65 * smooth((x + 175) / 90) -- к косам ниже: солнце и скала-череп видны
	rise *= 1 - flatness(x, z)
	rise *= smooth((pathDistance(x, z) - 6) / 10)
	if x > 82 and x < 176 and math.abs(z) < 62 then
		rise *= smooth((math.max(math.abs(z) - 42, x - 164) + 4) / 12)
	end
	return lerp(h, math.max(h, tall), rise)
end

local HEAD = { x0 = -86, x1 = -62, z0 = -8, z1 = 28 } -- площадка на конце причала
local function onPier(x, z)
	return (x > -62 and x < 24 and math.abs(z) < 6) or (x > HEAD.x0 and x <= HEAD.x1 and z > HEAD.z0 and z < HEAD.z1)
end

local function height(x, z)
	if onPier(x, z) then
		return QUAY + 0.2
	end
	return ground(x, z) or SEABED
end

local function material(x, z, h)
	local bay, sea = shores(x, z)
	local shore = math.min(bay, sea)
	if shore < 0 then
		return "Sand"
	end
	local dx = (ground(x + 3, z) or 0) - (ground(x - 3, z) or 0)
	local dz = (ground(x, z + 3) or 0) - (ground(x, z - 3) or 0)
	if dx * dx + dz * dz > 42 then
		return math.abs(z) < 12 and x > 60 and x < 92 and "Cobblestone" or "Rock"
	end
	if h > 7 and x > 84 and x < 116 and math.abs(z) < 48 then
		return "Cobblestone" -- плац перед крепостью
	end
	local path = pathDistance(x, z)
	if path < 5 or (x - 48) ^ 2 + z * z < 26 ^ 2 then
		return (x > 18 and math.abs(z) < 30) and "Cobblestone" or "Ground"
	end
	if shore < 13 + 4 * wave(x * 2, z * 2) then
		return "Sand"
	end
	if h > 16 then
		return "LeafyGrass"
	end
	return path < 7.5 and "Ground" or "Grass"
end

return {
	radius = 230,
	reach = 320, -- вода рельефа тянется дальше острова
	bottom = -20,
	top = 60,
	water = 0,
	rock = "Rock",
	ground = ground,
	height = height,
	material = material,
	spawn = { x = 95, z = 0, yaw = 90 },
	exit = { x = 104, z = -40, yaw = 90 },
	trials = { x = 104, z = 40, yaw = 90 },
	sign = { x = 119, y = 78, z = 0 },
	banner = { x = 92, z = -20, yaw = 90 },
	border = { { 116, -58 }, { 116, 58 }, { 84, 112 }, { 20, 128 }, { -100, 134 }, { -150, 118 }, { -158, 60 }, { -152, 30 }, { -152, -50 }, { -152, -104 },
		{ -60, -122 }, { 40, -112 }, { 84, -100 } },
	dummies = { { 30, -34 }, { 37, -34 }, { 44, -34 }, { 51, -34 }, { 58, -34 }, { 65, -34 } },
	targets = { { 34, 14 }, { 42, 14 }, { 66, 14 }, { 74, 14 } },
	siege = { { 70, 60 }, { -100, 100 }, { 12, -54 }, { -106, -88 } },
	nodes = NODES,
	edges = EDGES,
	homes = {
		{ door = { 76, -56 }, node = 2 },
		{ door = { 76, 62 }, node = 7 },
		{ door = { 14, 88 }, node = 8 },
		{ door = { -106, 100 }, node = 10 },
		{ door = { 114, 0 }, node = 11 },
	},
	guards = {
		{ x = 106, z = -12, yaw = 90, class = "Spear", rank = 2 },
		{ x = 106, z = 12, yaw = 90, class = "Spear", rank = 2 },
		{ x = -78, z = 22, yaw = 90, class = "Archer", rank = 1 },
		{ x = 22, z = -9, yaw = -90, class = "Archer", rank = 1 },
	},
	plots = PLOTS,
	-- ниже поля только этой локации: их читают PiratesLand и PiratesLife
	quay = QUAY,
	shores = shores,
	pathDistance = pathDistance,
	onPier = onPier,
	ship = { x = -50, z = -23, yaw = 90 }, -- нос к выходу из бухты
	skull = { x = -186, z = -8, yaw = -90 }, -- лицом к гавани
	shacks = SHACKS,
	lamps = { { 84, -16, 90 }, { 84, 16, 90 }, { 28, -14, 0 }, { 28, 14, 180 }, { 63, -48, 180 }, { 14, -74, 180 }, { -36, -78, 180 }, { -112, -74, 180 },
		{ 64, 50, 0 }, { 14, 84, 0 }, { -46, 91, 0 }, { -4, 5.2, 0 }, { -40, 5.2, 0 }, { -84, 26, 0 }, { -64, 26, 0 } },
	fires = { { 48, 0 }, { -96, 78 } },
}
