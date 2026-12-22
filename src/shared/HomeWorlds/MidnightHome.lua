-- ModuleScript "MidnightHome" -> ReplicatedStorage.Shared.HomeWorlds
-- Локация своей базы расы Midnight: пещера с проломом в своде. Игрок выходит на уступ над площадью и видит крепость,
-- за ней пропасть, в которой стоит призрак-страж, и гигантские врата. Числа и таблицы: docs/home-worlds.md.

local LEDGE = 26 -- высота уступа, на который приходит игрок
local CHASM = { near = 105, far = 178, floor = -58 } -- пропасть перед вратами
local CAVE = { z = 35, rx = 185, rz = 245 } -- подошва стен, как в модели свода (Blender, cave.py)

local function smooth(a, b, x)
	local t = math.clamp((x - a) / (b - a), 0, 1)
	return t * t * (3 - 2 * t)
end

-- 0 посреди пещеры, 1 у стены
local function toWall(x, z)
	return ((math.abs(x) / CAVE.rx) ^ 3 + (math.abs(z - CAVE.z) / CAVE.rz) ^ 3) ^ (1 / 3)
end

local function height(x, z)
	local ax = math.abs(x)
	-- край у стен неровный и поднимается, середина площади ровная
	local rough = math.sin(x * 0.11 + 1) * math.cos(z * 0.13) * 2 + math.sin(x * 0.05 - z * 0.07) * 2
	local wall = toWall(x, z)
	local h = smooth(0.74, 1, wall) * (26 + rough * 2)
	-- пропасть; у врат снова ровный выступ
	local wave = math.sin(x * 0.09) * 1.6 + math.sin(x * 0.23 + 2)
	if z > 95 then
		local pit = smooth(CHASM.near + wave, CHASM.near + 11 + wave, z) * (1 - smooth(CHASM.far - 13 + wave, CHASM.far - 1 + wave, z))
		if z > CHASM.near + 20 and ax < 112 then
			h = 0
		end
		h += (CHASM.floor + rough - h) * pit
	end
	-- уступ и спуск с него
	if z < -90 then
		local top = LEDGE * (1 - smooth(-152, -102, z))
		local side = ax < 30 and z < -148 and 1 - smooth(27, 36, ax) or 1 - smooth(14, 14 + 14 * math.clamp(top / LEDGE, 0.2, 1), ax)
		if z < -148 then
			side = 1 - smooth(28, 40, ax)
		end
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
	if wall > 0.8 or (z > 97 and z < 184) then
		return "Basalt"
	end
	return spot > 0.55 and "Basalt" or "Slate"
end

return {
	radius = 270,
	reach = 256,
	bottom = -64,
	top = 60,
	height = height,
	material = material,
	rock = "Basalt",

	spawn = { x = 0, z = -168, yaw = 180 },
	exit = { x = 0, z = -184, yaw = 180 },
	trials = { x = -52, z = -124, yaw = -120 },
	sign = { x = 0, y = 92, z = 0 },
	banner = { x = 17, z = -42, yaw = 0 },
	border = {
		{ -25, -192 }, { 25, -192 }, { 27, -152 }, { 60, -148 }, { 104, -130 }, { 128, -95 }, { 134, -20 }, { 132, 60 }, { 116, 101 },
		{ 7, 103 }, { 7, 109 }, { -7, 109 }, { -7, 103 },
		{ -116, 101 }, { -132, 60 }, { -134, -20 }, { -128, -95 }, { -104, -130 }, { -60, -148 }, { -27, -152 },
	},

	dummies = { { -24, -88 }, { -33, -88 }, { -42, -88 }, { 24, -88 }, { 33, -88 }, { 42, -88 } },
	targets = { { -56, -98 }, { -66, -98 }, { 56, -98 }, { 66, -98 } },
	siege = { { -24, 88 }, { 24, 88 }, { -36, 84 }, { 36, 84 } },

	nodes = { { 0, -72 }, { -40, -54 }, { 40, -54 }, { -62, -14 }, { 62, -14 }, { -50, 38 }, { 50, 38 }, { 0, 72 }, { 0, -42 } },
	edges = { { 1, 2 }, { 2, 4 }, { 4, 6 }, { 6, 8 }, { 8, 7 }, { 7, 5 }, { 5, 3 }, { 3, 1 }, { 1, 9 } },
	homes = { { door = { 0, -32 }, node = 9 }, { door = { -31, 0 }, node = 4 }, { door = { 31, 0 }, node = 5 } },
	guards = {
		{ x = -9, z = -37, yaw = 0, class = "Spear", rank = 2 },
		{ x = 9, z = -37, yaw = 0, class = "Spear", rank = 2 },
		{ x = -13, z = 97, yaw = 180, class = "Spear", rank = 1 },
		{ x = 13, z = 97, yaw = 180, class = "Spear", rank = 1 },
	},

	plots = {
		{ id = "patch", name = "Тыквенный огород", price = 120, x = -95, z = -60, yaw = -90, w = 30, d = 30 },
		{ id = "crypt", name = "Склеп", price = 150, x = -97, z = 34, yaw = -90, w = 30, d = 30 },
		{ id = "hut", name = "Зельеварня", price = 200, x = -104, z = -13, yaw = -90, w = 30, d = 30 },
		{ id = "bats", name = "Башня летучих мышей", price = 280, x = 97, z = 34, yaw = 90, w = 30, d = 30 },
		{ id = "lab", name = "Лаборатория", price = 320, x = 95, z = -60, yaw = 90, w = 30, d = 30 },
		{ id = "observatory", name = "Лунная обсерватория", price = 380, x = 104, z = -13, yaw = 90, w = 30, d = 30 },
		{ id = "thunder", name = "Громовая катушка", price = 450, x = -66, z = 80, yaw = -25, w = 30, d = 30 },
	},
}
