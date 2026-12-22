-- ModuleScript "KingdomHome" -> ReplicatedStorage.Shared.HomeWorlds
-- База Королевства: остров за замком лобби, с задней стороны от площади. Греция: оливы, кипарисы, лаванда,
-- виноградник на склоне, огороды, деревня вокруг площади и бухта рыбака с причалом.
-- Числа и таблицы, договор — docs/home-worlds.md. Модели ставит Visuals/Homes/KingdomLand.
--
--      +z: замок лобби, видна его задняя сторона; от площади к воротам идёт аллея
--      центр: площадь деревни с фонтаном, дома, слева от аллеи стрельбище, справа чучела
--      запад (-x): огороды, часовня на холме, маяк на мысу; восток (+x): кузница, винодельня, мельница на холме
--      юг (-z): арка в лобби, берег; к юго-западу бухта рыбака

local Home = {}

Home.radius = 290
Home.reach = 320
Home.bottom, Home.top = -32, 52
Home.water = -8
Home.rock = "Limestone"

local PLAZA = { x = 0, z = -20 } -- середина площади
local BAY = { x = -80, z = -188, r = 54 } -- бухта вдаётся в берег
Home.plaza, Home.bay = PLAZA, BAY
Home.gate = { x = 0, z = 150 } -- порог задних ворот замка

Home.spawn = { x = 0, z = -78, yaw = 180 }
Home.exit = { x = 0, z = -96, yaw = 180 }
Home.trials = { x = 46, z = -72, yaw = 38 + 90 }
Home.sign = { x = 0, y = 82, z = 146 }
Home.banner = { x = -9, z = 128, yaw = 0 }

Home.border = {
	{ -146, 148 }, { -200, 96 }, { -238, 20 }, { -232, -84 }, { -206, -158 }, { -140, -196 }, { -118, -244 }, { -36, -244 },
	{ 4, -214 }, { 92, -204 }, { 170, -158 }, { 222, -82 }, { 238, 20 }, { 204, 98 }, { 146, 148 },
}

------------------------------------------------------------------
-- Места под здания
------------------------------------------------------------------
Home.plots = {
	{ id = "market", name = "Рыночные ряды", price = 150, x = -52, z = 26, yaw = -120, w = 30, d = 18 },
	{ id = "forge", name = "Кузница", price = 180, x = 62, z = 12, yaw = 65, w = 26, d = 24 },
	{ id = "stable", name = "Конюшня", price = 220, x = 104, z = -92, yaw = 55, w = 36, d = 26 },
	{ id = "winery", name = "Винодельня", price = 260, x = 118, z = 34, yaw = 78, w = 30, d = 26 },
	{ id = "chapel", name = "Часовня", price = 300, x = -138, z = 74, yaw = -115, w = 26, d = 34 },
	{ id = "mill", name = "Ветряная мельница", price = 340, x = 166, z = -8, yaw = 88, w = 26, d = 26 },
	{ id = "lighthouse", name = "Маяк", price = 400, x = -172, z = -98, yaw = -75, w = 24, d = 24 },
}

-- Дома деревни: x, z, поворот, вариант модели
Home.houses = {
	{ x = -55, z = -40, yaw = -60, n = 1 },
	{ x = -56, z = -12, yaw = -92, n = 2 },
	{ x = 54, z = -26, yaw = 84, n = 3 },
	{ x = 88, z = -40, yaw = 100, n = 4 },
	{ x = -92, z = -44, yaw = -100, n = 3 },
	{ x = -86, z = 4, yaw = -75, n = 4 },
}

------------------------------------------------------------------
-- Дорожки: ломаные { ширина, { x, z }, ... }
------------------------------------------------------------------
Home.paths = {
	{ 7, { 0, -96 }, { 0, -52 } },
	{ 9, { 0, 12 }, { 0, 60 }, { 0, 150 } }, -- аллея к воротам замка
	{ 5, { -28, -36 }, { -62, -66 }, { -86, -104 }, { -84, -126 } }, -- к бухте
	{ 4, { -86, -104 }, { -128, -92 }, { -154, -95 }, { -162, -96 } }, -- к маяку
	{ 4, { -32, -16 }, { -70, 16 }, { -104, 44 }, { -130, 68 } }, -- к часовне
	{ 4, { -62, -66 }, { -108, -62 }, { -132, -30 }, { -104, 44 } }, -- вокруг огородов
	{ 5, { 32, -14 }, { 74, -8 }, { 104, 6 }, { 140, -2 }, { 160, -6 } }, -- к мельнице
	{ 4, { 104, 6 }, { 112, 22 } }, -- к винодельне
	{ 4, { 27, -42 }, { 60, -62 }, { 90, -84 } }, -- к конюшне
	{ 3.5, { 60, -62 }, { 66, -110 }, { 50, -150 }, { 30, -172 } }, -- к берегу
}

------------------------------------------------------------------
-- Жители и караул
------------------------------------------------------------------
Home.dummies = { { 24, 62 }, { 33, 62 }, { 42, 62 }, { 24, 84 }, { 33, 84 }, { 42, 84 } }
Home.targets = { { -24, 58 }, { -33, 58 }, { -42, 58 }, { -51, 60 } }
Home.siege = { { 16, -166 }, { 34, -164 }, { 52, -160 }, { 70, -154 } } -- береговая батарея, стреляет в море
Home.nodes = {
	{ 0, 14 }, { -24, -4 }, { 24, -4 }, { -22, -38 }, { 22, -38 }, { 0, -56 }, -- 1–6 вокруг фонтана
	{ 0, 60 }, { 0, 104 }, { 18, 74 }, { -30, 84 }, { 0, 132 }, -- 7–11 аллея и тренировочный двор
	{ -62, -66 }, { -86, -104 }, { -84, -120 }, -- 12–14 к бухте
	{ 60, -62 }, { 66, -110 }, { 42, -146 }, -- 15–17 к берегу
	{ 74, -8 }, { 104, 6 }, -- 18–19 к холму мельницы
	{ -70, 16 }, { -104, 44 }, -- 20–21 к часовне
}
Home.edges = {
	{ 1, 2 }, { 1, 3 }, { 2, 4 }, { 3, 5 }, { 4, 6 }, { 5, 6 }, { 1, 7 }, { 7, 8 }, { 7, 9 }, { 8, 9 }, { 7, 10 }, { 8, 10 }, { 8, 11 },
	{ 4, 12 }, { 12, 13 }, { 13, 14 }, { 5, 15 }, { 15, 16 }, { 16, 17 }, { 3, 18 }, { 18, 19 }, { 2, 20 }, { 20, 21 },
}
Home.homes = {
	{ door = { -45, -45 }, node = 4 },
	{ door = { -45, -12 }, node = 2 },
	{ door = { 43, -25 }, node = 3 },
	{ door = { -82, -45 }, node = 12 },
	{ door = { 0, 146 }, node = 11 },
}
Home.guards = {
	{ x = -12, z = 141, yaw = 0, class = "Spear", rank = 2 },
	{ x = 12, z = 141, yaw = 0, class = "Spear", rank = 2 },
	{ x = -9, z = -92, yaw = 180, class = "Spear" },
	{ x = 9, z = -92, yaw = 180, class = "Spear" },
}

------------------------------------------------------------------
-- Форма земли
------------------------------------------------------------------
local function smooth(t)
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

-- Ровные места: x, z, радиус ровного, ширина схода; высота берётся с холма под серединой
local FLAT = {}
local function flat(x, z, r, fade)
	table.insert(FLAT, { x = x, z = z, r = r, fade = fade or 14 })
end
flat(PLAZA.x, PLAZA.z, 48, 20)
flat(0, -84, 24)
flat(0, 74, 62, 16)
flat(0, 140, 60, 24)
flat(-84, -122, 12, 8) -- у причала
for _, p in ipairs(Home.plots) do
	flat(p.x, p.z, math.sqrt(p.w ^ 2 + p.d ^ 2) / 2 + 1)
end
for _, h in ipairs(Home.houses) do
	flat(h.x, h.z, 15, 10)
end

-- Расстояние от берега внутрь острова (меньше нуля — море)
local function inland(x, z)
	local dx, dz = x, z - 30
	local a = math.atan2(dz, dx)
	local r = math.sqrt(dx * dx + dz * dz)
	local shore = 222 + 12 * math.sin(2 * a + 0.9) + 8 * math.sin(5 * a + 2) + 4 * math.sin(11 * a)
	if z > 60 then
		shore += 60 * smooth((z - 60) / 90) -- на севере остров тянется под замок
	end
	local d = shore - r
	local bx, bz = x - BAY.x, z - BAY.z
	return math.min(d, math.sqrt(bx * bx + bz * bz) - BAY.r)
end
Home.inland = inland

-- Насколько берег крутой: 0 — пляж, 1 — скала. Пляж в бухте и на юге, дальше обрывы.
local function cliff(x, z)
	return smooth((z + 150) / 60) * smooth((math.abs(x) - 60) / 60) + smooth((math.abs(x) - 150) / 30) * (1 - smooth((z + 150) / 60))
end

local function hill(x, z, cx, cz, r, h)
	local d = math.sqrt((x - cx) ^ 2 + (z - cz) ^ 2) / r
	return h * smooth(1 - d)
end

local function relief(x, z)
	return hill(x, z, 176, 0, 100, 17) + hill(x, z, 140, 70, 74, 7) + hill(x, z, -152, 82, 86, 13) + hill(x, z, -176, -100, 66, 9)
		+ 0.9 * math.noise(x / 37 + 5.1, z / 37 - 2.7)
end
for _, f in ipairs(FLAT) do
	f.h = f.x == PLAZA.x and math.abs(f.z) < 100 and 0 or relief(f.x, f.z)
end
FLAT[4].h = 6 -- у ворот замка земля поднимается
FLAT[5].h = -3

function Home.height(x, z)
	local h = relief(x, z)
	-- ближние к середине места важнее дальних: каждое тянет землю к своей высоте
	local sum, near = 0, 0
	for _, f in ipairs(FLAT) do
		local d = math.sqrt((x - f.x) ^ 2 + (z - f.z) ^ 2) - f.r
		if d < f.fade then
			local w = smooth(1 - d / f.fade)
			sum += (w ^ 3) * f.h
			near = math.max(near, w)
			f.w = w ^ 3
		else
			f.w = 0
		end
	end
	if near > 0 then
		local total = 0
		for _, f in ipairs(FLAT) do
			total += f.w
		end
		h += (sum / total - h) * near
	end
	local d = inland(x, z)
	if d < 40 then
		local steep = cliff(x, z)
		local beach = -8 + (h + 8) * smooth((d + 3) / 34)
		local rock = h + (-20 - h) * smooth((9 - d + 2.5 * math.noise(x / 9, z / 9)) / 9)
		h = beach + (rock - beach) * steep
		if d < 0 then
			h = math.min(h, -8 + d * (0.35 + 0.8 * steep))
		end
	end
	return math.max(h, -28)
end

local function pathDistance(x, z)
	local best = math.huge
	for _, p in ipairs(Home.paths) do
		for i = 2, #p - 1 do
			local a, b = p[i], p[i + 1]
			local vx, vz = b[1] - a[1], b[2] - a[2]
			local t = math.clamp(((x - a[1]) * vx + (z - a[2]) * vz) / (vx * vx + vz * vz), 0, 1)
			local d = math.sqrt((x - a[1] - vx * t) ^ 2 + (z - a[2] - vz * t) ^ 2) - p[1] / 2
			best = math.min(best, d)
		end
	end
	return best
end
-- Расстояние до ближайшей дорожки (меньше нуля — на ней)
Home.pathDistance = pathDistance

function Home.material(x, z, h)
	local d = inland(x, z)
	if h < -20 then
		return "Limestone"
	end
	local slope = math.max(math.abs(h - Home.height(x + 3, z)), math.abs(h - Home.height(x, z + 3))) / 3
	if slope > 0.85 then
		return "Limestone"
	end
	if h < -4.5 or d < 12 + 5 * math.noise(x / 14, z / 14) and h < -1.5 then
		return "Sand"
	end
	if pathDistance(x, z) < 0.6 then
		return "Ground"
	end
	if math.noise(x / 26 + 9.2, z / 26 - 4.4) > 0.14 then
		return "LeafyGrass"
	end
	return "Grass"
end

return Home
