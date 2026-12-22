-- ModuleScript "TempleHome" -> ReplicatedStorage.Shared.HomeWorlds
-- База Ордена Нефритового Лотоса: монастырь в Гималаях, снежная буря, факелы (docs/home-worlds.md).
--
-- Схема (вид сверху, -z — откуда приходит игрок):
--   z -158   уступ прибытия: точка появления, арка выхода
--   z -128…-64  ущелье, через него каменный мост
--   z  -60…60   двор (y 0): врата, лотос, тренировка; по бокам террасы (y 6) с четырьмя местами под здания
--   z   68…152  верхняя терраса (y 24), к ней большая лестница: храм и ещё два места; седьмое место на скале у ущелья (y 10)
--   дальше отвесные склоны и пики

local Home = {}

Home.radius = 215
Home.reach = 192
Home.bottom, Home.top = -64, 96
Home.rock = "Rock"

------------------------------------------------------------------
-- Рельеф
------------------------------------------------------------------
-- Ровные места: прямоугольник { x0, x1, z0, z1, высота } или круг { x, z, r = радиус, y = высота }
local FLATS = {
	{ -72, 72, -62, 62, 0 }, -- двор
	{ -72, 72, 68, 152, 24 }, -- верхняя терраса
	{ -140, -80, -48, 48, 6 }, -- западная терраса
	{ 80, 140, -48, 48, 6 }, -- восточная терраса
	{ x = -98, z = -88, r = 23, y = 10 }, -- скала колокольни
	{ x = 0, z = -160, r = 33, y = 0 }, -- уступ прибытия
	{ -9, 9, -136, -124, 0 }, -- начало моста
}
-- Подъёмы: { x0, x1, z0, z1, ось подъёма, высота в начале оси, высота в конце }
local RAMPS = {
	{ -12, 12, 20, 68, "z", 0, 24 },
	{ -84, -72, -12, 12, "x", 6, 0 },
	{ 72, 84, -12, 12, "x", 0, 6 },
	{ -108, -88, -66, -48, "z", 10, 6 },
}
local BRIDGE = { x = 8, z0 = -128, z1 = -62 }
-- Крыльцо и цоколь храма: по ним ходят, но это модель, а не земля
local TEMPLE = { x = 0, z = 118, y = 24, floor = 6 }

local function rampAt(x, z)
	for _, r in ipairs(RAMPS) do
		if x >= r[1] and x <= r[2] and z >= r[3] and z <= r[4] then
			local t = r[5] == "z" and (z - r[3]) / (r[4] - r[3]) or (x - r[1]) / (r[2] - r[1])
			return r[6] + (r[7] - r[6]) * t
		end
	end
	return nil
end

-- Ближайшее ровное место: расстояние до него и его высота. У подъёма расстояние 0
local function nearest(x, z)
	local ramp = rampAt(x, z)
	if ramp then
		return 0, ramp
	end
	local best, y = math.huge, 0
	for _, f in ipairs(FLATS) do
		local d, h
		if f.r then
			d, h = math.max(math.sqrt((x - f.x) ^ 2 + (z - f.z) ^ 2) - f.r, 0), f.y
		else
			local dx, dz = math.max(f[1] - x, x - f[2], 0), math.max(f[3] - z, z - f[4], 0)
			d, h = math.sqrt(dx * dx + dz * dz), f[5]
		end
		if d < best then
			best, y = d, h
		end
	end
	return best, y
end

local function smooth(t)
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

-- Гребни скал: 0..1, без случайных чисел, чтобы сервер и клиент считали одинаково
local function ridge(x, z)
	local a = math.sin(x * 0.045 + 1.7 * math.sin(z * 0.031 + 0.6)) * math.cos(z * 0.052 - 1.2 * math.sin(x * 0.027))
	local b = math.sin(x * 0.13 + 0.9 * math.sin(z * 0.11)) * math.cos(z * 0.12 + 0.7 * math.sin(x * 0.09 + 2))
	return (1 - math.abs(a)) * 0.7 + (1 - math.abs(b)) * 0.3
end

-- Дикие склоны вокруг монастыря
local function wild(x, z)
	local ax = math.abs(x)
	local r = ridge(x, z)
	local sides = smooth((ax - 116) / 66) * (52 + 40 * r)
	local back = smooth((z - 146) / 40) * (58 + 34 * r)
	local front = smooth((-z - 172) / 20) * (34 + 40 * r)
	local slope = smooth((z - 30) / 70) * 20 * r
	local rim = smooth((ax - 26) / 30) * smooth((-z - 134) / 24) * (14 + 26 * r) -- скалы по бокам уступа прибытия
	local h = math.max(sides, back, front, slope, rim) + 5 * (r - 0.5)
	local gorge = smooth((-z - 58) / 12) * smooth((z + 142) / 14) * (1 - 0.8 * smooth((ax - 130) / 50))
	return h * (1 - 0.7 * gorge) - (54 + 8 * r) * gorge
end

function Home.ground(x, z)
	local d, y = nearest(x, z)
	if d == 0 then
		return y
	end
	return math.min(y + (wild(x, z) - y) * smooth(d / 13), Home.top - 6)
end

-- Высота, по которой ходят: земля, мост и цоколь храма со ступенями
function Home.height(x, z)
	if math.abs(x) <= BRIDGE.x and z >= BRIDGE.z0 and z <= BRIDGE.z1 then
		return 0
	end
	local tx, tz = math.abs(x - TEMPLE.x), z - TEMPLE.z
	if tx <= 34 and math.abs(tz) <= 26 then
		return TEMPLE.y + TEMPLE.floor
	elseif tx <= 10 and tz < -26 and tz >= -39.2 then
		return TEMPLE.y + TEMPLE.floor * (tz + 39.2) / 13.2
	end
	return Home.ground(x, z)
end

function Home.material(x, z, h)
	local d = nearest(x, z)
	if d == 0 then
		return "Snow"
	end
	local gx = Home.ground(x + 2, z) - Home.ground(x - 2, z)
	local gz = Home.ground(x, z + 2) - Home.ground(x, z - 2)
	if gx * gx + gz * gz > 22 then -- круче 50 градусов снег не держится
		return "Rock"
	end
	return h < -40 and "Glacier" or "Snow"
end

------------------------------------------------------------------
-- Точки
------------------------------------------------------------------
Home.spawn = { x = 0, z = -152, yaw = 180 }
Home.exit = { x = 0, z = -178, yaw = 180 }
Home.trials = { x = -50, z = 48, yaw = -45 }
Home.sign = { x = 0, y = 104, z = 118 }
Home.banner = { x = 15, z = -140, yaw = 0 }
Home.fall = -40

-- Невидимый край: уступ, мост, скала колокольни, террасы, верхняя терраса
Home.border = {
	{ -6.6, -130 }, { -22, -137 }, { -30, -158 }, { -24, -180 }, { 24, -180 }, { 30, -158 }, { 22, -137 }, { 6.6, -130 },
	{ 6.6, -62 }, { 71, -61 }, { 78, -47 }, { 138, -47 }, { 138, 47 }, { 78, 47 }, { 71, 61 },
	{ 71, 150 }, { -71, 150 }, { -71, 61 }, { -78, 47 }, { -138, 47 }, { -138, -47 },
	{ -109, -49 }, { -109, -66 }, { -118, -80 }, { -118, -98 }, { -106, -109 }, { -90, -109 }, { -78, -98 }, { -78, -80 }, { -87, -66 }, { -87, -49 },
	{ -78, -47 }, { -71, -61 }, { -6.6, -62 },
}

Home.dummies = { { -66, -46 }, { -60, -46 }, { -54, -46 }, { 54, -46 }, { 60, -46 }, { 66, -46 } }
Home.targets = { { -48, -52 }, { -42, -52 }, { 42, -52 }, { 48, -52 } }
Home.siege = { { -58, -18 }, { 58, -18 }, { -58, 24 }, { 58, 24 } }

Home.nodes = {
	{ 0, -44 }, { -24, -30 }, { 24, -30 }, { -26, 8 }, { 26, 8 }, { 0, 14 }, -- 1–6 двор вокруг лотоса
	{ -68, 0 }, { 68, 0 }, { -90, 0 }, { 90, 0 }, -- 7–10 подъёмы на террасы
	{ 0, 73 }, { -38, 77 }, { 38, 77 }, { 0, 94 }, -- 11–14 верхняя терраса и крыльцо храма
	{ -98, -44 }, { -98, -68 }, -- 15–16 к колокольне
}
Home.edges = {
	{ 1, 2 }, { 1, 3 }, { 2, 4 }, { 3, 5 }, { 4, 6 }, { 5, 6 }, { 2, 7 }, { 4, 7 }, { 3, 8 }, { 5, 8 },
	{ 7, 9 }, { 8, 10 }, { 6, 11 }, { 11, 12 }, { 11, 13 }, { 11, 14 }, { 9, 15 }, { 15, 16 },
}
Home.homes = {
	{ door = { 0, 101 }, node = 14 },
	{ door = { -31, -41 }, node = 2 },
	{ door = { 31, -41 }, node = 3 },
}
Home.guards = {
	{ x = -10.5, z = -50, yaw = 0, class = "Spear", rank = 3 },
	{ x = 10.5, z = -50, yaw = 0, class = "Spear", rank = 3 },
	{ x = -10, z = 74, yaw = 0, class = "Spear", rank = 4 },
	{ x = 10, z = 74, yaw = 0, class = "Spear", rank = 4 },
}

Home.plots = {
	{ id = "teahouse", name = "Чайный дом", price = 200, x = -114, z = -28, yaw = -90, w = 28, d = 24 },
	{ id = "stable", name = "Тигриный двор", price = 300, x = -114, z = 28, yaw = -90, w = 28, d = 24 },
	{ id = "forge", name = "Мастерская монахов", price = 400, x = 114, z = -28, yaw = 90, w = 28, d = 24 },
	{ id = "hall", name = "Зал медитации", price = 500, x = 114, z = 28, yaw = 90, w = 28, d = 24 },
	{ id = "library", name = "Башня свитков", price = 650, x = -56, z = 100, yaw = 0, w = 26, d = 24 },
	{ id = "garden", name = "Нефритовая теплица", price = 800, x = 56, z = 100, yaw = 0, w = 26, d = 24 },
	{ id = "bell", name = "Колокольня грома", price = 1000, x = -98, z = -92, yaw = 180, w = 24, d = 24 },
}

-- Чаши с огнём: { x, z, y (если не на земле), key = светит и в лёгкой графике, shadow = тень от огня }.
-- Сервер ставит чашу, свет и пламя, клиент (TempleLife) — ореол, который пробивается сквозь метель.
Home.torches = {
	{ -13, -138, key = true }, { 13, -138, key = true }, { -20, -168 }, { 20, -168 },
	{ -5.2, -120 }, { 5.2, -120 }, { -5.2, -104 }, { 5.2, -104 }, { -5.2, -88 }, { 5.2, -88 }, { -5.2, -72 }, { 5.2, -72 },
	{ -19, -46 }, { 19, -46 }, { -36, -14, key = true }, { 36, -14, key = true }, { -36, 34 }, { 36, 34 },
	{ -15, 17, shadow = true }, { 15, 17, shadow = true }, { -15, 71 }, { 15, 71 }, { -14, 90, y = 30, key = true }, { 14, 90, y = 30, key = true },
	{ -88, -15 }, { -88, 15 }, { 88, -15 }, { 88, 15 }, { -86, -72 }, { -110, -72 },
}
Home.FLAME = 5.6 -- высота огня над подножием чаши

return Home
