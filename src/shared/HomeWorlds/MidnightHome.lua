-- ModuleScript "MidnightHome" -> ReplicatedStorage.Shared.HomeWorlds
-- Локация своей базы расы Midnight: пещера с проломом в своде. Посреди неё замок расы из боя, такой же, как в матче,
-- вокруг кольцом места под здания. Игрок выходит на уступ и видит замок, за ним пропасть с призраком-стражем
-- и гигантские врата. Числа и таблицы: docs/home-worlds.md.

local LEDGE = 26 -- высота уступа, на который приходит игрок
local CHASM = { near = 147, far = 224, floor = -58 } -- пропасть перед вратами
local CAVE = { z = 45, rx = 235, rz = 290 } -- подошва стен, как в модели свода (Blender, cave.py)

local function smooth(a, b, x)
	local t = math.clamp((x - a) / (b - a), 0, 1)
	return t * t * (3 - 2 * t)
end

-- 0 посреди пещеры, 1 у стены
local function toWall(x, z)
	return ((math.abs(x) / CAVE.rx) ^ 3 + (math.abs(z - CAVE.z) / CAVE.rz) ^ 3) ^ (1 / 3)
end

local function height(x, z)
	if x * x + z * z < 104 * 104 then
		return 0 -- круг замка
	end
	local ax = math.abs(x)
	-- край у стен неровный и поднимается, середина площади ровная
	local rough = math.sin(x * 0.11 + 1) * math.cos(z * 0.13) * 2 + math.sin(x * 0.05 - z * 0.07) * 2
	local wall = toWall(x, z)
	local h = smooth(0.74, 1, wall) * (26 + rough * 2)
	-- пропасть; у врат снова ровный выступ
	local wave = math.sin(x * 0.09) * 1.6 + math.sin(x * 0.23 + 2)
	if z > 135 then
		local pit = smooth(CHASM.near + wave, CHASM.near + 11 + wave, z) * (1 - smooth(CHASM.far - 13 + wave, CHASM.far - 1 + wave, z))
		if z > CHASM.near + 20 and ax < 125 then
			h = 0
		end
		h += (CHASM.floor + rough - h) * pit
	end
	-- уступ и спуск с него
	if z < -125 then
		local top = LEDGE * (1 - smooth(-188, -134, z))
		local side = z < -184 and 1 - smooth(28, 40, ax) or 1 - smooth(14, 14 + 14 * math.clamp(top / LEDGE, 0.2, 1), ax)
		h = math.max(h, h + (top - h) * side)
	end
	return h
end

local function material(x, z, h)
	if h < -4 then
		return "Basalt"
	end
	local wall = toWall(x, z)
	local spot = math.sin(x * 0.083 + 2) * math.sin(z * 0.071) + 0.5 * math.sin(x * 0.21 - z * 0.17)
	if wall > 0.8 or (z > 139 and z < 230) then
		return "Basalt"
	end
	return spot > 0.55 and "Basalt" or "Slate"
end

return {
	castle = true, -- замок расы из боя в центре ставит общая основа, круг радиусом 100 вокруг него пуст
	radius = 300,
	reach = 320,
	bottom = -64,
	top = 60,
	height = height,
	material = material,
	rock = "Basalt",

	spawn = { x = 0, z = -203, yaw = 180 },
	exit = { x = 0, z = -218, yaw = 180 },
	trials = { x = -48, z = -136, yaw = -120 },
	sign = { x = 0, y = 74, z = 0 },
	banner = { x = 20, z = -110, yaw = 0 },
	border = {
		{ -25, -226 }, { 25, -226 }, { 27, -187 }, { 70, -180 }, { 122, -156 }, { 158, -112 }, { 170, -20 }, { 166, 80 }, { 142, 143 },
		{ 7, 145 }, { 7, 151 }, { -7, 151 }, { -7, 145 },
		{ -142, 143 }, { -166, 80 }, { -170, -20 }, { -158, -112 }, { -122, -156 }, { -70, -180 }, { -27, -187 },
	},

	-- двор замка со своими узлами 1–10 даёт основа, здесь только дорожки снаружи: первый узел списка — номер 11
	nodes = {
		{ 0, -76 }, { 0, -108 }, { 62, -92 }, { 102, -52 }, { 113, -6 }, { 104, 46 }, { 64, 92 }, { 0, 113 }, { -64, 92 }, { -104, 46 }, { -113, -6 }, { -102, -52 }, { -62, -92 },
	},
	edges = {
		{ 1, 11 }, { 11, 12 },
		{ 12, 13 }, { 13, 14 }, { 14, 15 }, { 15, 16 }, { 16, 17 }, { 17, 18 }, { 18, 19 }, { 19, 20 }, { 20, 21 }, { 21, 22 }, { 22, 23 }, { 23, 12 },
	},
	homes = {},
	guards = {
		{ x = -13, z = -126, yaw = 0, class = "Spear", rank = 2 },
		{ x = 13, z = -126, yaw = 0, class = "Spear", rank = 2 },
		{ x = -13, z = 139, yaw = 180, class = "Spear", rank = 1 },
		{ x = 13, z = 139, yaw = 180, class = "Spear", rank = 1 },
	},

	plots = {
		{ id = "patch", name = "Тыквенный огород", about = "Светящиеся тыквы на грядках. Одна из них, кажется, подмигивает.", price = 120, x = -88, z = -116, yaw = -143, w = 30, d = 30 },
		{ id = "crypt", name = "Склеп", about = "Каменный склеп с тяжёлой дверью. Соседи тихие.", price = 150, x = -132, z = 46, yaw = -71, w = 30, d = 30 },
		{ id = "hut", name = "Зельеварня", about = "Домик, где в котлах булькают зелья всех цветов.", price = 200, x = -142, z = -8, yaw = -93, w = 30, d = 30 },
		{ id = "bats", name = "Башня летучих мышей", about = "Высокая башня, на закате из неё вылетают стаи мышей.", price = 280, x = 132, z = 46, yaw = 71, w = 30, d = 30 },
		{ id = "lab", name = "Лаборатория", about = "Колбы, рычаги и искры. Здесь оживляют не только идеи.", price = 320, x = 88, z = -116, yaw = 143, w = 30, d = 30 },
		{ id = "observatory", name = "Лунная обсерватория", about = "Купол с телескопом: отсюда следят за луной.", price = 380, x = 142, z = -8, yaw = 93, w = 30, d = 30 },
		{ id = "thunder", name = "Громовая катушка", about = "Катушка ловит молнии и освещает всю долину.", price = 450, x = -92, z = 98, yaw = -43, w = 30, d = 30 },
	},

	-- стартовый квест: с уступа к передним воротам; лесопилка и рудник напротив боковых ворот
	arrive = { x = 0, z = -203, yaw = 180 },
	route = { { 0, -160 }, { 0, -108 }, { 0, -76 } },
	sawmill = { x = -126, z = -70, yaw = -119 },
	quarry = { x = 126, z = -70, yaw = 119 },
}
