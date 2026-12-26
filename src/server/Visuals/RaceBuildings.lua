-- ModuleScript "RaceBuildings" -> Visuals
-- Свои здания каждой расы: казарма (постройка боя) и четыре здания на площадках двора.
-- Castle вызывает их через Kit.Shape.barracks(k, side, rng) и Kit.Shape.plotBuilding(k, w, d, side, index, rng).
-- Вход смотрит в -Z, y считается от земли. Площадка около 20 на 22, плита высотой 0.5.
-- Здания пока декоративные: что они дают в бою, ещё не решено.

local Kit = require(script.Parent.Kit)
local HDModels = require(script.Parent.HDModels)
local Furnish = require(script.Parent.Furnish)
local C, Mat = Kit.C, Kit.Mat

local RaceBuildings = {}

local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local function glow(part, color, range, brightness)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range
	light.Brightness = brightness or 1.0
	light.Parent = part
	return light
end

-- HD-здания двора из облака (HDModels.house). height — высота всей модели в стадах: дома в масштабе игрока
-- (рост около 5, дверь 7–8, этаж 8–10). Если у здания есть room, внутри комната с дверью и мебелью.
-- Числа rect, door и shift сняты с самих моделей (лучами по мешу, tools/hdcloud/measure.py): где стены, где нарисована
-- дверь. door = "x0,x1,верх,вынос[,начало арки]" повторяет нарисованную дверь (не уже 3,6 и не ниже 6,8, чтобы игрок
-- проходил); style — стиль створок и рамы (HDModels, DOOR_STYLES) под вход здания.
local HOUSES = {
	-- Королевство: дома из Blender с настоящими проёмами (арка 4 на 7), створки стоят в глубине проёма, рамы не нужно.
	-- Габариты и стены: tripo/zamki/zdaniya/yard.py в файлах проекта. Окна светятся сами, на картинке
	Kingdom_Stable = { height = 14.94, shift = { 0, -0.66 }, solids = { { 19, 9, 9.6, 0, 1.7 }, { 1, 7, 13, -9, 0 }, { 1, 7, 13, 9, 0 },
		{ 19, 3.4, 0.8, 0, -6.1 } } },
	Kingdom_SiegeWorkshop = { height = 19.39, shift = { 0, -1.35 }, solids = { { 4.1, 10, 15, -7.45, 0 }, { 4.1, 10, 15, 7.45, 0 },
		{ 19, 10, 0.9, 0, 7.05 } }, fill = function(k)
			HDModels.decor(k, "Kingdom_Catapult", 0, 0.3, 0.6, 0, 1, true)
		end },
	Kingdom_Chapel = { height = 33.64, shift = { 0, -0.08 }, room = { rect = "0.1368,0.8632,0.0879,0.9197", roomHeight = 0.3121,
		door = "-2,2,7,0.5,5", style = "chapel", furnish = Furnish.kingdomChapel, walls = { Color3.fromRGB(226, 220, 204), "Plaster" } } },
	Kingdom_Tavern = { height = 27, shift = { 0, -0.4 }, room = { rect = "0.1712,0.8288,0.1862,0.8564", roomHeight = 0.3185,
		door = "-2,2,7,0.5,5", style = "oakStone", furnish = Furnish.kingdomTavern, walls = { Color3.fromRGB(150, 146, 136), "Stone" } } },
	-- Дети Полуночи: тоже из Blender, tripo/zamki/zdaniya/night.py. Склеп стоит в глубине кладбища, поэтому сдвинут назад
	Midnight_Lab = { height = 27.72, shift = { -0.11, -0.26 }, room = { rect = "0.0897,0.9222,0.0824,0.9489", roomHeight = 0.3102,
		door = "-2,2,7,0.5,5", style = "lab", furnish = Furnish.midnightLab, walls = { Color3.fromRGB(104, 98, 114), "Stone" } } },
	Midnight_GeneratorTower = { height = 29.72, shift = { 0, -0.56 }, solids = { { 9.4, 9.6, 9.4, 0, 0 }, { 2.4, 8, 2.4, -7.6, 3 },
		{ 2.4, 8, 2.4, 7.6, 3 } }, fill = function(k)
			glow(HDModels.lightPoint(k, 0, 27.5, 0), rgb(170, 120, 255), 24, 1.4)
		end },
	Midnight_WolfDen = { height = 25.24, shift = { 0.29, 0 }, solids = { { 16.4, 8.4, 9.2, 0, 1.6 }, { 5.6, 8.4, 3.2, -5.4, -4.6 },
		{ 5.6, 8.4, 3.2, 5.4, -4.6 } } },
	Midnight_Crypt = { height = 16.01, shift = { 0, 4.47 }, solids = { { 9.6, 7.6, 8.6, 0, 5.6 } }, fill = function(k)
			for _, e in ipairs({ -1, 1 }) do
				HDModels.decor(k, "Midnight_Gargoyle", e * 4.6, 0, -1.4, 0, 0.7, true)
			end
			glow(HDModels.lightPoint(k, 0, 4, 0.2), rgb(140, 255, 120), 10, 0.8)
		end },
	Temple_RobotWorkshop = { height = 20.3, solids = { { 17.6, 9, 6.8, 0, 3.1 }, { 3.8, 9, 6.2, -6.9, -3.4 }, { 3.8, 9, 6.2, 6.9, -3.4 } },
		fill = function(k)
			HDModels.decor(k, "Temple_Forge", 0, 0.2, -2.2, 0, 0.6, true)
			glow(HDModels.lightPoint(k, 0, 6.5, -4), rgb(120, 255, 200), 14, 1)
		end },
	-- на площадку под колоколом ведут ступени: каждая по полстада, персонаж всходит сам
	Temple_StupaBell = { height = 29.4, shift = { 0, -0.83 }, solids = { { 11, 3, 11, 0, 0 }, { 4.4, 12, 4.4, 0, 0 }, { 1.2, 13, 1.2, -4, -4 },
		{ 1.2, 13, 1.2, 4, -4 }, { 1.2, 13, 1.2, -4, 4 }, { 1.2, 13, 1.2, 4, 4 }, { 3.1, 0.55, 1.2, 0, -9.9 }, { 3.1, 1.1, 1.2, 0, -8.95 },
		{ 3.1, 1.65, 1.2, 0, -8 }, { 3.1, 2.2, 1.2, 0, -7.05 }, { 3.1, 2.75, 1.2, 0, -6.1 } } },
	Temple_Pagoda = { height = 29, shift = { 0, 5.4 }, solids = { { 8, 9, 8, 0, 5.4 } } },
	Temple_TeaHouse = { height = 27.7, room = { rect = "0.1643,0.8357,0.1703,0.8297", roomHeight = 0.3105,
		door = "-2,2,7,0.5", style = "lacquer", furnish = Furnish.templeTea, walls = { Color3.fromRGB(236, 222, 190), "Plaster" } } },
	Pirates_Shipyard = { height = 15 },
	Pirates_Tavern = { height = 22, shift = { 0, -1.2 }, room = { rect = "0.257,0.745,0.294,0.839", roomHeight = 0.373,
		door = "-4.75,-1.15,6.8,1.48", style = "plank", furnish = Furnish.tavern, walls = { Color3.fromRGB(150, 110, 70), "Planks" } } },
	Pirates_Treasury = { height = 18, shift = { 0, 0.05 }, room = { rect = "0.279,0.721,0.250,0.742", roomHeight = 0.444,
		door = "-3.6,3.6,7.5,1.65,4.2", style = "grate", furnish = Furnish.treasury, walls = { Color3.fromRGB(120, 118, 116), "Stone" } } },
	Pirates_Lighthouse = { height = 28 },
}

-- Свет в окнах HD-зданий: окна у них нарисованы на текстуре, поэтому поверх каждого стоит тонкая светящаяся
-- пластинка (Neon, без источников света, телефонам не тяжело). clear — её прозрачность: сквозь неё виден переплёт.
-- Строка окна: { x, y, z, ширина, высота, ось стены[, круглое] } в стадах от середины подошвы здания; сняты с моделей.
local WARM = Color3.fromRGB(255, 186, 96)
local WINDOWS = {
	Pirates_Tavern = { clear = 0.25, color = WARM,
		{ 0.02, 14.22, -4.97, 1.92, 1.74, "z" }, { 2.45, 10.75, -4.42, 1.13, 1.21, "z" }, { 6.00, 3.28, -4.74, 1.89, 1.96, "z" },
		{ -8.55, 3.66, 3.41, 1.40, 2.04, "x" },
	},
	Pirates_Lighthouse = { clear = 0.15, color = WARM,
		{ -2.85, 17.71, -2.49, 0.75, 1.45, "z" }, { -2.85, 11.83, -3.01, 0.84, 1.54, "z" }, { 1.75, 9.61, -1.95, 0.98, 1.12, "z" },
	},
}
for name, windows in pairs(WINDOWS) do
	HOUSES[name].windows = windows
end

-- Ставит HD-здание «race_what» на площадку; false — шаблона нет, площадка строит старое здание
local function hdHouse(k, race, what, w, d, side, rng)
	local spec = HOUSES[race .. "_" .. what]
	return spec ~= nil and HDModels.house(k, race, what, spec, w, d, side, rng)
end

local function smoke(part, color)
	local s = Instance.new("Smoke")
	s.Color = color or rgb(150, 150, 150)
	s.Size = 1.0
	s.Opacity = 0.12
	s.RiseVelocity = 3
	s.Parent = part
end

-- Двускатная крыша: конёк вдоль Z, скаты на ±X, фронтоны треугольниками из полос
local function gable(k, x, y, z, w, d, h, color, material, wall)
	local half = w / 2
	local len = math.sqrt(half * half + h * h)
	local ang = math.deg(math.atan2(h, half))
	for _, e in ipairs({ -1, 1 }) do
		k.box(len + 0.8, 0.45, d + 1.0, x + e * half / 2, y + h / 2, z, color, material, 0, 0, -e * ang)
	end
	Kit.noShadow(k.box(0.6, 0.6, d + 1.1, x, y + h + 0.1, z, color:Lerp(C.dark, 0.25), material))
	if wall then
		local n = math.max(3, math.floor(h / 0.6))
		for i = 0, n - 1 do
			local t = (i + 0.5) / n
			local ww = w * (1 - t)
			for _, ez in ipairs({ -1, 1 }) do
				Kit.noShadow(k.box(ww, h / n + 0.02, 0.4, x, y + t * h, z + ez * (d / 2 - 0.2), wall, Mat.Plaster))
			end
		end
	end
end

local function chimney(k, x, y, z, h, color)
	k.box(1.4, h, 1.4, x, y + h / 2, z, color or C.stoneDark, Mat.Brick)
	local top = Kit.noShadow(k.box(1.7, 0.4, 1.7, x, y + h + 0.2, z, C.stoneDark, Mat.Stone))
	smoke(top)
end

local function window(k, x, y, z, w, h, lit)
	k.box(w + 0.4, h + 0.4, 0.3, x, y, z, C.woodDark, Mat.Wood)
	Kit.noShadow(k.box(w, h, 0.32, x, y, z - 0.02, lit and C.glow or C.dark, lit and Mat.Neon or Mat.Glass))
	Kit.noShadow(k.box(0.12, h, 0.36, x, y, z - 0.04, C.woodDark, Mat.Wood))
end

local function door(k, x, y, z, w, h)
	k.box(w, h, 0.4, x, y + h / 2, z, C.wood, Mat.Planks)
	Kit.noShadow(k.box(w + 0.2, 0.25, 0.45, x, y + h * 0.3, z - 0.02, C.iron, Mat.Metal))
	Kit.noShadow(k.box(w + 0.2, 0.25, 0.45, x, y + h * 0.75, z - 0.02, C.iron, Mat.Metal))
end

local function barrel(k, x, y, z, s)
	if HDModels.propAt(k, "Barrel", x, y, z, 0, { 1.06, 1.3, 1.06 }, s) then
		return
	end
	k.tube(1.0 * s, 1.3 * s, x, y + 0.65 * s, z, C.wood, Mat.Planks)
	Kit.noShadow(k.tube(1.06 * s, 0.1 * s, x, y + 0.25 * s, z, C.iron, Mat.Metal))
	Kit.noShadow(k.tube(1.06 * s, 0.1 * s, x, y + 1.05 * s, z, C.iron, Mat.Metal))
end

local function hay(k, x, y, z, s)
	if HDModels.propAt(k, "HayBlock", x, y, z, 0, { 1.6, 1.0, 1.0 }, s) then
		return
	end
	k.box(1.6 * s, 1.0 * s, 1.0 * s, x, y + 0.5 * s, z, C.hay, Mat.Fabric)
	Kit.noShadow(k.box(1.65 * s, 0.1 * s, 1.05 * s, x, y + 0.3 * s, z, C.rope, Mat.Fabric))
end

-- Вывеска на кронштейне
local function hangingSign(k, x, y, z, color)
	k.box(0.25, 0.25, 2.0, x, y, z - 1.0, C.iron, Mat.Metal)
	k.box(1.6, 1.2, 0.15, x, y - 0.8, z - 1.6, color, Mat.Planks)
end

local G = 0.5 -- высота плиты площадки

------------------------------------------------------------------
-- Королевство
------------------------------------------------------------------
local Kingdom = {}

-- Конюшня: длинный деревянный сарай со стойлами, сено, поилка
local function stable(k, w, d, side, rng)
	local L, W = 16, 9
	Kit.solid(k.box(W, 5, L, 0, G + 2.5, 0, C.wood, Mat.Planks))
	for i = -3, 3 do
		Kit.noShadow(k.box(0.4, 5, 0.4, -W / 2 - 0.1, G + 2.5, i * 2.6, C.woodDark, Mat.Wood))
	end
	gable(k, 0, G + 5, 0, W + 1, L, 3.6, C.roof, Mat.Shingles, C.wood)
	-- открытые стойла со стороны двора (-X), головы коней
	for i = -2, 2 do
		local z = i * 3.0
		k.box(0.3, 1.6, 2.8, -W / 2 - 0.2, G + 1.6, z, C.woodDark, Mat.Wood)
		Kit.noShadow(k.box(0.2, 2.6, 2.2, -W / 2 - 0.05, G + 3.0, z, C.dark, Mat.Smooth))
		if i % 2 == 0 then
			local h = k.sub(-W / 2 - 0.6, G + 3.0, z, 0, -90, 0)
			h.box(0.7, 0.8, 1.4, 0, 0, -0.3, C.horse, Mat.Smooth)
			Kit.noShadow(h.box(0.2, 0.6, 0.6, 0, 0.5, 0.2, C.horseDark, Mat.Fabric))
		end
	end
	-- сеновал над воротами, поилка и сено
	Kit.noShadow(k.box(2.2, 1.6, 0.3, 0, G + 6.2, -L / 2 - 0.2, C.dark, Mat.Smooth))
	hay(k, 0, G + 6.0, -L / 2 - 0.6, 0.8)
	door(k, 0, G, -L / 2 - 0.1, 3.2, 3.8)
	k.box(1.0, 0.8, 4.0, -W / 2 - 2.2, G + 0.4, -3, C.woodDark, Mat.Planks)
	Kit.noShadow(k.box(0.8, 0.1, 3.8, -W / 2 - 2.2, G + 0.75, -3, C.water, Mat.Glass))
	hay(k, -W / 2 - 2.4, G, 4.5, 1.0)
	hay(k, -W / 2 - 2.0, G + 1.0, 4.6, 0.9)
end

-- Часовня: каменный неф, колокольня со шпилем, витражное окно
local function chapel(k, w, d, side, rng)
	Kit.solid(k.box(8, 7, 12, 0, G + 3.5, 1.5, C.stoneLight, Mat.Stone))
	gable(k, 0, G + 7, 1.5, 9, 12, 4, C.roofDark, Mat.Slate, C.stoneLight)
	for _, z in ipairs({ -1, 2.5, 6 }) do
		for _, e in ipairs({ -1, 1 }) do
			window(k, e * 4.05, G + 4, z, 0.9, 2.4, true)
		end
	end
	-- колокольня спереди
	Kit.solid(k.box(5, 13, 5, 0, G + 6.5, -6.5, C.stone, Mat.Stone))
	k.box(5.4, 0.5, 5.4, 0, G + 9, -6.5, C.stoneLight, Mat.Brick)
	for f = 0, 3 do
		local s = k.sub(0, 0, -6.5, 0, f * 90, 0)
		Kit.noShadow(s.box(1.8, 2.6, 0.2, 0, G + 11, -2.52, C.dark, Mat.Smooth))
	end
	k.tube(1.6, 1.6, 0, G + 11, -6.5, C.brass, Mat.Metal)
	for i = 0, 9 do
		local t = i / 10
		Kit.noShadow(k.box(5.2 * (1 - t) + 0.3, 0.7, 5.2 * (1 - t) + 0.3, 0, G + 13.3 + i * 0.7, -6.5, C.roofDark, Mat.Slate))
	end
	Kit.noShadow(k.box(0.2, 1.6, 0.2, 0, G + 21, -6.5, C.gold, Mat.Metal))
	Kit.noShadow(k.box(0.9, 0.2, 0.2, 0, G + 21.3, -6.5, C.gold, Mat.Metal))
	-- витражная роза над входом
	local rose = Kit.noShadow(k.tube(2.0, 0.2, 0, G + 6.5, -9.05, C.glow, Mat.Neon, 90, 0, 0))
	Kit.noShadow(k.tube(2.4, 0.18, 0, G + 6.5, -9.02, C.stoneDark, Mat.Stone, 90, 0, 0))
	glow(rose, C.glow, 8, 0.6)
	door(k, 0, G, -9.05, 2.0, 3.6)
end

-- Мастерская осадных машин: навес, недостроенная катапульта, кран
local function siegeWorkshop(k, w, d, side, rng)
	-- открытый навес на столбах
	for _, x in ipairs({ -6, 6 }) do
		for _, z in ipairs({ -6, 0, 6 }) do
			k.box(0.6, 6, 0.6, x, G + 3, z, C.woodDark, Mat.Wood)
		end
	end
	gable(k, 0, G + 6, 0, 13, 13, 3, C.roof, Mat.Shingles, nil)
	Kit.solid(k.box(13, 6, 0.6, 0, G + 3, 6.5, C.wood, Mat.Planks)) -- задняя стена
	-- рама катапульты без колёс
	local c = k.sub(-1, G, -1, 0, 30, 0)
	for _, e in ipairs({ -1, 1 }) do
		c.box(0.5, 0.5, 5.6, e * 1.4, 0.9, 0, C.woodLight, Mat.Wood)
		c.box(0.4, 3.2, 0.4, e * 1.1, 2.4, -0.4, C.woodLight, Mat.Wood)
	end
	c.box(3.2, 0.4, 0.4, 0, 3.8, -0.4, C.woodLight, Mat.Wood)
	c.box(0.4, 4.6, 0.4, 0, 2.6, 0.6, C.woodLight, Mat.Wood, 60, 0, 0)
	Kit.noShadow(c.tube(2.2, 0.4, 2.8, 1.1, 1.0, C.woodDark, Mat.Wood, 0, 0, 90)) -- колесо прислонено
	-- деревянный кран-журавль у выхода
	k.box(0.6, 8, 0.6, 5, G + 4, -8.5, C.woodDark, Mat.Wood)
	k.box(0.5, 0.5, 6, 5, G + 7.6, -6.2, C.woodDark, Mat.Wood, -12, 0, 0)
	Kit.noShadow(k.box(0.08, 4, 0.08, 5, G + 5.5, -3.6, C.rope, Mat.Fabric))
	k.box(1.4, 1.0, 1.4, 5, G + 3.2, -3.6, C.stoneLight, Mat.Stone)
	for i = 0, 3 do
		Kit.noShadow(k.box(0.3, 0.3, 4.5, -5 + i * 0.4, G + 0.15 + (i % 2) * 0.3, -4, C.woodLight, Mat.Planks))
	end
end

-- Таверна: два этажа фахверка, выступающий верх, вывеска с хлебом, дым из трубы
local function tavern(k, w, d, side, rng)
	Kit.solid(k.box(11, 4.5, 10, 0, G + 2.25, 1, C.stoneLight, Mat.Stone))
	Kit.solid(k.box(12, 4.2, 11, 0, G + 6.6, 1, C.plaster, Mat.Plaster))
	for f = 0, 3 do
		local s = k.sub(0, 0, 1, 0, f * 90, 0)
		local half = (f % 2 == 0) and 5.5 or 6
		for _, x in ipairs({ -5.6, -2.8, 0, 2.8, 5.6 }) do
			if math.abs(x) <= half + 0.2 then
				Kit.noShadow(s.box(0.4, 4.2, 0.3, x, G + 6.6, -half - 0.05, C.woodDark, Mat.Wood))
			end
		end
		Kit.noShadow(s.box(12, 0.4, 0.3, 0, G + 4.7, -half - 0.05, C.woodDark, Mat.Wood))
		window(s, -2.8, G + 6.8, -half - 0.1, 1.2, 1.4, true)
		window(s, 2.8, G + 6.8, -half - 0.1, 1.2, 1.4, f ~= 2)
	end
	gable(k, 0, G + 8.7, 1, 12.6, 11.4, 4, C.roof, Mat.RoofTiles, C.plaster)
	chimney(k, 3.5, G + 9, 4, 5)
	door(k, 0, G, -4.1, 2.2, 3.4)
	window(k, -3.4, G + 2.4, -4.1, 1.6, 1.6, true)
	window(k, 3.4, G + 2.4, -4.1, 1.6, 1.6, true)
	hangingSign(k, 4.6, G + 4.2, -4.4, C.woodLight)
	Kit.noShadow(k.box(1.1, 0.5, 0.12, 4.6, G + 3.4, -6.12, rgb(205, 132, 58), Mat.Smooth)) -- каравай на вывеске
	-- столы на улице
	for _, x in ipairs({ -5, 5 }) do
		k.tube(2.0, 0.2, x, G + 1.4, -7, C.wood, Mat.Planks)
		k.tube(0.3, 1.3, x, G + 0.7, -7, C.woodDark, Mat.Wood)
		barrel(k, x + 1.6, G, -7.6, 0.6)
	end
end

local KINGDOM_PLOTS = { stable, chapel, siegeWorkshop, tavern }
-- HD-здание из облака на месте здания из деталей (размеры в HOUSES); false — площадка без здания (сад, кладбище)
local KINGDOM_PLOTS_HD = { "Stable", "Chapel", "SiegeWorkshop", "Tavern" }
function Kingdom.plotBuilding(k, w, d, side, index, rng)
	local i = (index - 1) % #KINGDOM_PLOTS + 1
	local hd = KINGDOM_PLOTS_HD[i]
	if hd and hdHouse(k, "Kingdom", hd, w, d, side, rng) then
		return
	end
	KINGDOM_PLOTS[i](k, w, d, side, rng)
end

------------------------------------------------------------------
-- Дети Полуночи
------------------------------------------------------------------
local Midnight = {}
local PUMPKIN = rgb(236, 120, 30)
local VOLT = rgb(170, 120, 255)

local function pumpkin(k, x, y, z, s, lit)
	if HDModels.propAt(k, lit and "JackLantern" or "Pumpkin", x, y, z, 0, { 1.1, 1.2, 1.1 }, s) then
		if lit then
			glow(HDModels.lightPoint(k, x, y + 0.5 * s, z - 0.3 * s), rgb(255, 170, 70), 6 * s, 0.7)
		end
		return
	end
	k.ball(1.0 * s, x, y + 0.45 * s, z, PUMPKIN, Mat.Smooth)
	Kit.noShadow(k.ball(0.85 * s, x - 0.25 * s, y + 0.42 * s, z, PUMPKIN:Lerp(C.dark, 0.1), Mat.Smooth))
	Kit.noShadow(k.tube(0.15 * s, 0.3 * s, x, y + 1.0 * s, z, rgb(80, 110, 50), Mat.Wood))
	if lit then
		local face = Kit.noShadow(k.box(0.5 * s, 0.14 * s, 0.1, x, y + 0.35 * s, z - 0.5 * s, rgb(255, 200, 80), Mat.Neon))
		glow(face, rgb(255, 170, 70), 6 * s, 0.7)
	end
end

local function grave(k, x, y, z, rng)
	local tilt = rng:NextNumber(-12, 12)
	if HDModels.propAt(k, "Grave", x, y, z, tilt, { 1.4, 2.4, 2.2 }, 1, rng) then
		return
	end
	if rng:NextNumber() < 0.5 then
		k.box(1.4, 2.0, 0.4, x, y + 1.0, z, C.stoneLight, Mat.Slate, tilt * 0.4, 0, tilt)
		Kit.noShadow(k.tube(1.4, 0.4, x, y + 2.0, z, C.stoneLight, Mat.Slate, 90, 0, tilt))
	else
		k.box(0.4, 2.4, 0.4, x, y + 1.2, z, C.stone, Mat.Slate, 0, 0, tilt)
		k.box(1.4, 0.4, 0.4, x, y + 1.7, z, C.stone, Mat.Slate, 0, 0, tilt)
	end
	Kit.noShadow(k.box(1.4, 0.2, 2.2, x, y + 0.1, z + 1.2, C.mud or C.moss, Mat.Ground))
end

-- Казарма: операционная — каменный зал, стеклянный купол, громоотвод с катушкой
function Midnight.barracks(k, side, rng)
	local team = Kit.Team[side]
	Kit.solid(k.box(12.4, 2, 12.4, 0, 0.6, 0, C.stoneDark, Mat.Stone))
	Kit.solid(k.box(11.4, 7, 11.4, 0, 5, 0, C.stone, Mat.Stone))
	for f = 0, 3 do
		local s = k.sub(0, 0, 0, 0, f * 90, 0)
		for _, x in ipairs({ -3, 3 }) do
			window(s, x, 5.5, -5.75, 1.2, 2.6, true)
		end
		for _, x in ipairs({ -5.5, 5.5 }) do
			s.box(0.8, 7.6, 0.8, x, 5, -5.5, C.stoneDark, Mat.Stone)
		end
	end
	-- стеклянный купол с зелёным светом
	local dome = k.ball(8, 0, 8.6, 0, C.glow, Mat.Glass)
	dome.Transparency = 0.4
	Kit.noShadow(k.tube(9, 0.6, 0, 8.6, 0, C.steel, Mat.Metal))
	for i = 0, 5 do
		local s = k.sub(0, 8.6, 0, 0, i * 60, 0)
		Kit.noShadow(s.box(0.3, 4.2, 0.3, 0, 1.4, -2.6, C.iron, Mat.Metal, -38, 0, 0))
	end
	local table_ = k.box(3, 1, 1.4, 0, 9, 0, C.steelDark, Mat.Metal)
	glow(table_, C.glow, 14, 1.0)
	k.tube(0.3, 5, 0, 15, 0, C.iron, Mat.Metal)
	for i = 0, 2 do
		Kit.noShadow(k.tube(1.2 - i * 0.25, 0.2, 0, 13.6 + i * 0.6, 0, C.steel, Mat.Metal))
	end
	local orb = Kit.noShadow(k.ball(1.0, 0, 17.6, 0, VOLT, Mat.Neon))
	glow(orb, VOLT, 16, 1.2)
	-- двери с молнией и знамёна
	door(k, 0, 1.6, -5.8, 3, 4.4)
	Kit.noShadow(k.box(0.3, 1.4, 0.1, 0, 4.0, -6.05, C.glow, Mat.Neon, 0, 0, 25))
	for _, x in ipairs({ -4.3, 4.3 }) do
		k.box(1.6, 3.6, 0.15, x, 6.8, -5.85, team, Mat.Fabric)
	end
end

-- Кладбище со склепом
local function graveyard(k, w, d, side, rng)
	-- кованая ограда
	for i = 0, 15 do
		local x = -w / 2 + 1 + i * (w - 2) / 15
		Kit.noShadow(k.box(0.12, 2.2, 0.12, x, G + 1.1, -d / 2 + 1, C.iron, Mat.Metal))
	end
	Kit.noShadow(k.box(w - 2, 0.15, 0.15, 0, G + 1.9, -d / 2 + 1, C.iron, Mat.Metal))
	-- склеп в глубине: из Blender, а пока модель не загрузилась, из деталей
	local hd = hdHouse(k, "Midnight", "Crypt", w, d, side, rng)
	if not hd then
		Kit.solid(k.box(7, 5, 6, 0, G + 2.5, 5.5, C.stone, Mat.Stone))
		gable(k, 0, G + 5, 5.5, 7.6, 6.6, 2.2, C.roofDark, Mat.Slate, C.stone)
		for _, x in ipairs({ -2.6, 2.6 }) do
			k.tube(0.8, 4.6, x, G + 2.3, 2.3, C.stoneLight, Mat.Marble)
		end
		k.box(2.6, 3.4, 0.3, 0, G + 1.7, 2.45, C.dark, Mat.Smooth)
		local eye = Kit.noShadow(k.box(1.2, 0.3, 0.1, 0, G + 4.2, 2.35, C.glow, Mat.Neon))
		glow(eye, C.glow, 8, 0.7)
	end
	-- надгробия рядами
	for row = 0, 2 do
		for i = -3, 3 do
			if not (row == 0 and math.abs(i) < 1) and not (hd and row > 0 and math.abs(i) < 3) then
				grave(k, i * 2.5 + rng:NextNumber(-0.4, 0.4), G, -6 + row * 3.4, rng)
			end
		end
	end
	-- мёртвое дерево и ворон
	local t = k.sub(-7, G, 6, 0, 30, 0)
	t.tube(0.9, 6, 0, 3, 0, C.barkDark, Mat.Wood)
	t.box(0.4, 3, 0.4, 0.8, 5.5, 0, C.barkDark, Mat.Wood, 0, 0, -40)
	t.box(0.35, 2.4, 0.35, -0.7, 6, 0, C.barkDark, Mat.Wood, 0, 0, 45)
	Kit.noShadow(t.ball(0.5, 1.8, 6.6, 0, C.dark, Mat.Smooth))
end

-- Тыквенная грядка с пугалом и ведьминым котлом
local function pumpkinPatch(k, w, d, side, rng)
	for row = 0, 3 do
		Kit.noShadow(k.box(w - 4, 0.3, 1.6, 0, G + 0.15, -7 + row * 3.4, C.woodDark:Lerp(C.dark, 0.3), Mat.Ground))
		for i = -3, 3 do
			if rng:NextNumber() < 0.75 then
				pumpkin(k, i * 2.2 + rng:NextNumber(-0.4, 0.4), G + 0.3, -7 + row * 3.4, rng:NextNumber(0.9, 1.6), rng:NextNumber() < 0.3)
			end
		end
		-- плети
		Kit.noShadow(k.box(w - 4, 0.12, 0.3, 0, G + 0.35, -7 + row * 3.4 + 0.6, rgb(70, 110, 50), Mat.Leaf))
	end
	-- пугало
	local p = k.sub(5, G, 0, 0, -20, 0)
	p.tube(0.3, 6, 0, 3, 0, C.wood, Mat.Wood)
	p.box(4, 0.3, 0.3, 0, 4.6, 0, C.wood, Mat.Wood)
	p.box(1.6, 2.2, 0.8, 0, 4.0, 0, rgb(110, 80, 60), Mat.Fabric)
	pumpkin(p, 0, 5.2, 0, 1.2, true)
	p.tube(1.8, 0.15, 0, 6.5, 0, C.hay, Mat.Fabric)
	p.tube(0.9, 0.9, 0, 6.9, 0, C.dark, Mat.Fabric)
	-- котёл с варевом на огне
	local c = k.sub(-5, G, 6, 0, 0, 0)
	if HDModels.prop(c, "Cauldron", nil, { 3.4, 3.4, 3.4 }) then
		local brew = HDModels.lightPoint(c, 0, 2.4, 0)
		glow(brew, C.glow, 10, 1.0)
		smoke(brew, rgb(140, 220, 120))
		return
	end
	for i = 0, 2 do
		local s = c.sub(0, 0, 0, 0, i * 120, 0)
		Kit.noShadow(s.tube(0.2, 3.2, 0, 1.5, -1.0, C.woodDark, Mat.Wood, 20, 0, 0))
	end
	c.tube(2.6, 1.8, 0, 1.5, 0, C.iron, Mat.Metal)
	local brew = Kit.noShadow(c.tube(2.2, 0.2, 0, 2.35, 0, C.glow, Mat.Neon))
	glow(brew, C.glow, 10, 1.0)
	smoke(brew, rgb(140, 220, 120))
	Kit.noShadow(c.ball(0.6, 0.4, 2.5, 0.2, C.glow, Mat.Neon))
	local fire = Kit.noShadow(c.ball(1.2, 0, 0.4, 0, rgb(120, 240, 90), Mat.Neon))
	glow(fire, rgb(120, 240, 90), 8, 0.8)
end

-- Башня-генератор: решётчатая вышка, огромная катушка, молнии к соседним столбам
local function generatorTower(k, w, d, side, rng)
	Kit.solid(k.box(6, 2, 6, 0, G + 1, 0, C.stoneDark, Mat.Stone))
	for _, ex in ipairs({ -1, 1 }) do
		for _, ez in ipairs({ -1, 1 }) do
			k.box(0.5, 14, 0.5, ex * 2.2, G + 8, ez * 2.2, C.iron, Mat.Metal, ez * -4, 0, ex * 4)
		end
	end
	for i = 0, 4 do
		Kit.noShadow(k.box(4.8 - i * 0.3, 0.3, 4.8 - i * 0.3, 0, G + 3 + i * 2.6, 0, C.iron, Mat.Metal))
	end
	for i = 0, 10 do
		Kit.noShadow(k.tube(2.4 - i * 0.08, 0.35, 0, G + 3 + i * 0.9, 0, (i % 2 == 0) and C.steel or C.steelDark, Mat.Metal))
	end
	k.tube(4, 0.8, 0, G + 15.4, 0, C.steel, Mat.Metal)
	local orb = Kit.noShadow(k.ball(2.4, 0, G + 16.8, 0, VOLT, Mat.Neon))
	glow(orb, VOLT, 24, 1.4)
	-- два столба-приёмника и дуги разрядов
	for _, e in ipairs({ -1, 1 }) do
		k.tube(0.4, 7, e * 7, G + 3.5, 5, C.iron, Mat.Metal)
		local top = Kit.noShadow(k.ball(0.9, e * 7, G + 7.2, 5, VOLT, Mat.Neon))
		glow(top, VOLT, 8, 0.8)
		for j = 0, 3 do
			local t = (j + 0.5) / 4
			Kit.noShadow(k.box(0.15, 0.15, 2.8, e * 7 * t, G + 16.8 - (16.8 - 7.2) * t + (j % 2) * 0.6, 5 * t, VOLT, Mat.Neon,
				-20 + j * 13, e * 50, 0))
		end
	end
	-- рубильник и пульт
	k.box(2, 2.4, 1.2, 0, G + 3.2, -3.6, C.iron, Mat.Metal)
	Kit.noShadow(k.box(1.4, 0.8, 0.1, 0, G + 3.6, -4.22, C.glow, Mat.Neon))
end

-- Логово оборотней: полуразрушенный сарай со следами когтей и обглоданными костями
local function wolfDen(k, w, d, side, rng)
	Kit.solid(k.box(10, 5, 9, 0, G + 2.5, 3, C.woodDark, Mat.Planks))
	-- провалившаяся крыша: один скат целый, второй обломан
	k.box(6.6, 0.4, 10, -2.5, G + 6.5, 3, C.roofDark, Mat.Shingles, 0, 0, 32)
	k.box(3.5, 0.4, 6, 3.2, G + 6.0, 1.5, C.roofDark, Mat.Shingles, 0, 10, -40)
	-- рваный вход и следы когтей
	k.box(3.4, 3.6, 0.3, 0, G + 1.8, -1.55, C.dark, Mat.Smooth)
	for i = 0, 2 do
		Kit.noShadow(k.box(0.15, 2.2, 0.1, -3.4 + i * 0.4, G + 3, -1.6, rgb(200, 180, 150), Mat.Wood, 0, 0, 20))
		Kit.noShadow(k.box(0.15, 2.2, 0.1, 2.6 + i * 0.4, G + 2.6, -1.6, rgb(200, 180, 150), Mat.Wood, 0, 0, -15))
	end
	-- кости, светящиеся глаза в темноте, луна-фонарь на шесте
	for i = 0, 6 do
		Kit.noShadow(k.box(0.3, 0.3, 1.4, rng:NextNumber(-6, 6), G + 0.2, rng:NextNumber(-8, -3), C.plaster, Mat.Smooth, 0, rng:NextNumber(0, 180), 0))
	end
	for _, e in ipairs({ -1, 1 }) do
		Kit.noShadow(k.box(0.3, 0.16, 0.1, e * 0.4, G + 2.4, -1.72, rgb(255, 210, 60), Mat.Neon))
	end
	k.tube(0.3, 8, -6.5, G + 4, -6, C.woodDark, Mat.Wood)
	local moon = Kit.noShadow(k.ball(1.8, -6.5, G + 8.8, -6, rgb(240, 240, 210), Mat.Neon))
	glow(moon, rgb(220, 230, 255), 14, 0.8)
	-- рваное знамя стаи и цепь
	k.box(2, 3, 0.1, 4, G + 3.2, -1.7, Kit.Team[side]:Lerp(C.dark, 0.3), Mat.Fabric, 0, 0, 6)
	for j = 0, 5 do
		Kit.noShadow(k.box(0.3, 0.55, 0.12, -6 + j * 0.5, G + 0.25, -0.6, C.iron, Mat.Metal, 0, (j % 2) * 90, 90))
	end
end

local MIDNIGHT_PLOTS = { graveyard, pumpkinPatch, generatorTower, wolfDen }
-- HD-здание из облака на месте здания из деталей (размеры в HOUSES); false — площадка без здания (сад, кладбище)
local MIDNIGHT_PLOTS_HD = { false, "Lab", "GeneratorTower", "WolfDen" } -- лаборатория встаёт вместо тыквенной грядки
function Midnight.plotBuilding(k, w, d, side, index, rng)
	local i = (index - 1) % #MIDNIGHT_PLOTS + 1
	local hd = MIDNIGHT_PLOTS_HD[i]
	if hd and hdHouse(k, "Midnight", hd, w, d, side, rng) then
		return
	end
	MIDNIGHT_PLOTS[i](k, w, d, side, rng)
end

------------------------------------------------------------------
-- Орден Нефритового Лотоса
------------------------------------------------------------------
local Temple = {}
local LACQUER = rgb(168, 40, 34)
local PAPER = rgb(250, 220, 160)

-- Широкая кровля с загнутыми углами
local function templeRoof(k, x, y, z, w, d, color)
	k.box(w, 0.6, d, x, y, z, color, Mat.RoofTiles)
	k.box(w * 0.8, 0.6, d * 0.8, x, y + 0.6, z, color, Mat.RoofTiles)
	k.box(w * 0.55, 0.6, d * 0.55, x, y + 1.2, z, color:Lerp(C.dark, 0.1), Mat.RoofTiles)
	Kit.noShadow(k.box(w * 0.6, 0.5, 0.6, x, y + 1.7, z, color:Lerp(C.dark, 0.2), Mat.RoofTiles))
	Kit.noShadow(k.box(w + 0.3, 0.2, d + 0.3, x, y - 0.35, z, C.gold, Mat.Metal))
	for _, ex in ipairs({ -1, 1 }) do
		for _, ez in ipairs({ -1, 1 }) do
			Kit.noShadow(k.box(0.6, 0.5, 2.0, x + ex * w / 2, y + 0.4, z + ez * d / 2, color, Mat.RoofTiles, ez * -25, ex * ez * 45, 0))
			Kit.noShadow(k.ball(0.45, x + ex * (w / 2 + 0.3), y + 0.9, z + ez * (d / 2 + 0.3), C.gold, Mat.Metal))
		end
	end
	for _, e in ipairs({ -1, 1 }) do
		Kit.noShadow(k.box(0.5, 1.0, 0.5, x + e * w * 0.3, y + 2.3, z, C.gold, Mat.Metal)) -- рыбы-хранители на коньке
	end
end

local function lantern(k, x, y, z, s)
	if HDModels.propAt(k, "PaperLantern", x, y - 0.95 * s, z, 0, { 0.9, 2.0, 0.9 }, s) then
		glow(HDModels.lightPoint(k, x, y, z), rgb(255, 190, 110), 7 * s, 0.7)
		return
	end
	Kit.noShadow(k.tube(0.06 * s, 0.6 * s, x, y + 0.75 * s, z, C.dark, Mat.Smooth))
	local b = Kit.noShadow(k.tube(0.75 * s, 0.7 * s, x, y, z, PAPER, Mat.Neon))
	Kit.noShadow(k.tube(0.8 * s, 0.14 * s, x, y + 0.38 * s, z, LACQUER, Mat.Wood))
	Kit.noShadow(k.tube(0.8 * s, 0.14 * s, x, y - 0.38 * s, z, LACQUER, Mat.Wood))
	glow(b, rgb(255, 190, 110), 7 * s, 0.7)
end

-- Казарма: додзё на каменном цоколе, красные колонны, бумажные стены, кровля с загнутыми углами
function Temple.barracks(k, side, rng)
	local team = Kit.Team[side]
	Kit.solid(k.box(13, 1.6, 13, 0, 0.6, 0, C.stoneDark, Mat.Stone))
	Kit.solid(k.box(10.6, 6, 10.6, 0, 4.4, 0, PAPER, Mat.Fabric))
	for f = 0, 3 do
		local s = k.sub(0, 0, 0, 0, f * 90, 0)
		for _, x in ipairs({ -5.6, -2.8, 0, 2.8, 5.6 }) do
			s.box(0.6, 6.4, 0.6, x, 4.6, -5.6, LACQUER, Mat.Wood)
		end
		for _, y in ipairs({ 3, 5.2 }) do
			Kit.noShadow(s.box(10.8, 0.12, 0.2, 0, y, -5.36, C.woodDark, Mat.Wood))
		end
		Kit.noShadow(s.box(11.4, 0.5, 0.7, 0, 7.6, -5.6, C.gold, Mat.Metal))
	end
	templeRoof(k, 0, 8.3, 0, 14, 14, C.roof)
	-- раздвижные двери, табличка, фонари и знамёна команды
	k.box(3.6, 4.6, 0.25, 0, 3.6, -5.45, C.woodDark, Mat.Wood)
	Kit.noShadow(k.box(3.2, 4.2, 0.27, 0, 3.6, -5.47, PAPER, Mat.Neon))
	k.box(3.4, 1.2, 0.3, 0, 6.8, -5.95, C.gold, Mat.Metal)
	Kit.noShadow(k.box(2.6, 0.7, 0.1, 0, 6.8, -6.12, C.roof, Mat.RoofTiles))
	for _, x in ipairs({ -4.2, 4.2 }) do
		lantern(k, x, 6.4, -6.4, 1.0)
		k.box(1.2, 3.4, 0.12, x, 4.2, -5.95, team, Mat.Fabric)
	end
end

-- Сад камней с прудом, красным мостиком и цветущей вишней
local function zenGarden(k, w, d, side, rng)
	Kit.noShadow(k.box(w - 2, 0.1, d - 2, 0, G + 0.05, 0, rgb(226, 220, 200), Mat.Sand))
	for i = 0, 6 do
		Kit.noShadow(k.box(w - 2.4, 0.05, 0.12, 0, G + 0.12, -8 + i * 1.0, rgb(200, 194, 176), Mat.Sand)) -- борозды грабель
	end
	-- в глубине сада пагода из Blender; тогда пруд, вишня и фонарь стоят перед ней
	local hd = hdHouse(k, "Temple", "Pagoda", w, d, side, rng)
	local px, pz = 2, 3
	if hd then
		px, pz = 3.2, -4.4
	end
	for _, p in ipairs(hd and { { -2.6, -8, 1.2 }, { -7.6, 0.4, 1.6 } } or { { -5, -6, 2.2 }, { -3.6, -5, 1.2 }, { 5.6, -7, 1.6 } }) do
		k.ball(p[3], p[1], G + p[3] * 0.3, p[2], C.stoneDark, Mat.Slate)
	end
	-- пруд с карпами
	local pond = k.tube(9, 0.2, px, G + 0.1, pz, rgb(60, 120, 140), Mat.Glass)
	pond.Transparency = 0.2
	Kit.noShadow(k.tube(9.6, 0.3, px, G + 0.05, pz, C.stoneDark, Mat.Slate))
	for i = 0, 3 do
		Kit.noShadow(k.box(0.5, 0.15, 1.0, px + math.cos(i * 1.7) * 2.5, G + 0.25, pz + math.sin(i * 1.7) * 2.5, (i % 2 == 0) and PAPER or rgb(240, 120, 40), Mat.Smooth, 0, i * 50, 0))
	end
	-- арочный мостик
	for i = 0, 6 do
		local t = (i - 3) / 3
		k.box(1.4, 0.3, 2.2, px - 4.5 + i * 1.5, G + 1.4 - t * t * 1.2, pz, LACQUER, Mat.Wood, 0, 0, -t * 25)
	end
	-- вишня в цвету
	local tr = k.sub(-6, G, hd and -5 or 6, 0, 0, 0)
	if not HDModels.prop(tr, "CherryTree", nil, { 7, 8, 7 }) then
		tr.tube(0.8, 4, 0, 2, 0, C.barkDark, Mat.Wood)
		tr.box(0.5, 3, 0.5, 0.8, 4.4, 0, C.barkDark, Mat.Wood, 0, 0, -35)
		for _, p in ipairs({ { 0, 5.4, 0, 3.4 }, { 1.6, 5.6, 0.6, 2.6 }, { -1.2, 5.0, -0.6, 2.4 }, { 0.6, 6.4, -0.4, 2.2 } }) do
			Kit.noShadow(tr.ball(p[4], p[1], p[2], p[3], rgb(246, 180, 200), Mat.Leaf))
		end
	end
	-- каменный фонарь
	local l = k.sub(hd and 7.4 or 6, G, hd and 2.6 or 6, 0, 0, 0)
	l.box(1.2, 2.2, 1.2, 0, 1.1, 0, C.stoneLight, Mat.Stone)
	l.box(2.0, 0.4, 2.0, 0, 2.4, 0, C.stoneLight, Mat.Stone)
	local lit = Kit.noShadow(l.box(1.1, 1.0, 1.1, 0, 3.1, 0, PAPER, Mat.Neon))
	l.box(2.2, 0.5, 2.2, 0, 3.8, 0, C.stoneLight, Mat.Stone)
	glow(lit, rgb(255, 200, 120), 8, 0.6)
end

-- Мастерская роботов: открытая кузня, монах-робот на сборочной раме, искры
local function robotWorkshop(k, w, d, side, rng)
	for _, x in ipairs({ -6, 6 }) do
		for _, z in ipairs({ -5, 5 }) do
			k.box(0.8, 6, 0.8, x, G + 3, z, LACQUER, Mat.Wood)
		end
	end
	templeRoof(k, 0, G + 6.4, 0, 14, 12, C.roof)
	Kit.solid(k.box(13, 6, 0.6, 0, G + 3, 5.5, C.stoneLight, Mat.Plaster))
	-- горн с огнём
	k.box(3, 2.4, 2.4, -3.5, G + 1.2, 3.4, C.stoneDark, Mat.Brick)
	local fire = Kit.noShadow(k.box(2.2, 0.4, 1.6, -3.5, G + 2.5, 3.4, C.fire, Mat.Neon))
	glow(fire, C.fire, 10, 1.0)
	chimney(k, -3.5, G + 2.4, 4.6, 6, C.stoneDark)
	-- сборочная рама и полусобранный робот
	for _, e in ipairs({ -1, 1 }) do
		k.box(0.4, 6, 0.4, 3 + e * 1.8, G + 3, 0, C.iron, Mat.Metal)
	end
	k.box(4, 0.4, 0.4, 3, G + 6, 0, C.iron, Mat.Metal)
	local r = k.sub(3, G + 0.8, 0, 0, 0, 0)
	r.box(1.6, 1.8, 0.9, 0, 3.2, 0, C.steel, Mat.Metal)
	r.ball(1.0, 0, 4.6, 0, C.steel, Mat.Metal)
	Kit.noShadow(r.box(0.7, 0.1, 0.06, 0, 4.6, -0.5, C.glow, Mat.Neon))
	r.box(0.5, 1.6, 0.5, -0.4, 1.4, 0, C.steelDark, Mat.Metal)
	local core = Kit.noShadow(r.tube(0.5, 0.1, 0, 3.4, -0.46, C.glow, Mat.Neon, 90, 0, 0))
	glow(core, C.glow, 6, 0.8)
	Kit.noShadow(r.box(0.5, 1.4, 0.5, 1.6, 0.5, -1.2, C.steelDark, Mat.Metal, 0, 30, 70)) -- рука лежит рядом
	-- наковальня и искры
	k.box(1.6, 0.8, 0.8, -0.5, G + 1.6, -2, C.iron, Mat.Metal)
	k.box(0.8, 1.2, 0.6, -0.5, G + 0.6, -2, C.iron, Mat.Metal)
	for i = 0, 4 do
		Kit.noShadow(k.ball(0.15, -0.5 + rng:NextNumber(-0.8, 0.8), G + 2.2 + rng:NextNumber(0, 1), -2 + rng:NextNumber(-0.6, 0.6), C.fire, Mat.Neon))
	end
end

-- Ступа с большим бронзовым колоколом под навесом
local function stupaBell(k, w, d, side, rng)
	Kit.solid(k.box(8, 1.2, 8, 0, G + 0.6, 3, C.stoneLight, Mat.Stone))
	k.ball(6.4, 0, G + 3.2, 3, PAPER:Lerp(C.white, 0.4), Mat.Plaster)
	k.box(2.4, 1.4, 2.4, 0, G + 6.4, 3, C.stoneLight, Mat.Stone)
	for i = 0, 7 do
		Kit.noShadow(k.tube(1.8 - i * 0.18, 0.4, 0, G + 7.4 + i * 0.5, 3, C.gold, Mat.Metal))
	end
	local pearl = Kit.noShadow(k.ball(0.7, 0, G + 11.6, 3, C.glow, Mat.Neon))
	glow(pearl, C.glow, 10, 0.9)
	Kit.noShadow(k.tube(6.6, 0.4, 0, G + 2.0, 3, C.roof, Mat.RoofTiles)) -- нефритовый пояс
	-- молитвенные флажки от ступы к столбам
	for _, e in ipairs({ -1, 1 }) do
		k.tube(0.3, 6, e * 8, G + 3, -2, LACQUER, Mat.Wood)
		for j = 0, 4 do
			local t = (j + 0.5) / 5
			local cols = { rgb(60, 110, 220), C.white, rgb(200, 50, 40), rgb(60, 170, 80), rgb(240, 200, 60) }
			Kit.noShadow(k.box(0.6, 0.8, 0.06, e * 8 * (1 - t), G + 6 + t * 2 - 0.5, -2 + t * 5, cols[j + 1], Mat.Fabric, 0, e * 40, 0))
		end
	end
	-- навес с колоколом и било
	for _, x in ipairs({ -2.4, 2.4 }) do
		k.box(0.6, 6, 0.6, x, G + 3, -5.5, LACQUER, Mat.Wood)
	end
	templeRoof(k, 0, G + 6.4, -5.5, 6.4, 4, C.roof)
	k.tube(1.6, 0.8, 0, G + 5.2, -5.5, C.steel, Mat.Metal)
	k.tube(2.4, 2.0, 0, G + 3.8, -5.5, C.steel, Mat.Metal)
	Kit.noShadow(k.tube(2.6, 0.3, 0, G + 2.8, -5.5, C.steel, Mat.Metal))
	Kit.noShadow(k.tube(2.45, 0.15, 0, G + 4.0, -5.5, C.glow, Mat.Neon))
	k.tube(0.5, 2.6, 2.2, G + 4.2, -5.5, C.woodLight, Mat.Wood, 0, 0, 90)
end

-- Тренировочный двор: деревянные манекены с рычагами, стойка с шестами, гонг
local function trainingYard(k, w, d, side, rng)
	Kit.noShadow(k.box(w - 3, 0.12, d - 3, 0, G + 0.06, 0, C.stoneLight, Mat.Limestone))
	for row = 0, 1 do
		for i = -1, 1 do
			local m = k.sub(i * 4.5, G, -4 + row * 6, 0, 0, 0)
			m.tube(1.0, 5, 0, 2.5, 0, C.wood, Mat.Wood)
			for _, a in ipairs({ { 4.0, -40 }, { 3.6, 40 }, { 2.6, 0 } }) do
				Kit.noShadow(m.box(0.25, 0.25, 1.4, (a[2] == 0) and 0 or (a[2] / 80), a[1], -0.8, C.woodDark, Mat.Wood, 0, a[2], 0))
			end
			Kit.noShadow(m.box(0.25, 1.4, 0.25, 0, 1.2, -0.9, C.woodDark, Mat.Wood, 30, 0, 0))
		end
	end
	-- стойка с шестами
	k.box(5, 0.4, 0.6, -6, G + 3.4, 7, LACQUER, Mat.Wood)
	k.box(5, 0.4, 0.6, -6, G + 1.0, 7, LACQUER, Mat.Wood)
	for i = 0, 4 do
		Kit.noShadow(k.tube(0.2, 5.4, -8 + i * 1.0, G + 2.7, 7.1, C.woodLight, Mat.Wood, 8, 0, 0))
	end
	-- гонг
	for _, x in ipairs({ 4.4, 7.6 }) do
		k.box(0.4, 5, 0.4, x, G + 2.5, 7, LACQUER, Mat.Wood)
	end
	k.box(4, 0.5, 0.5, 6, G + 5, 7, LACQUER, Mat.Wood)
	k.tube(2.6, 0.2, 6, G + 3.0, 7, C.gold, Mat.Metal, 90, 0, 0)
	Kit.noShadow(k.tube(1.0, 0.22, 6, G + 3.0, 6.98, C.steelDark, Mat.Metal, 90, 0, 0))
end

local TEMPLE_PLOTS = { zenGarden, robotWorkshop, stupaBell, trainingYard }
-- HD-здание из облака на месте здания из деталей (размеры в HOUSES); false — площадка без здания (сад, кладбище)
local TEMPLE_PLOTS_HD = { false, "RobotWorkshop", "StupaBell", "TeaHouse" } -- чайный дом вместо площадки для тренировок (плац есть во дворе)
function Temple.plotBuilding(k, w, d, side, index, rng)
	local i = (index - 1) % #TEMPLE_PLOTS + 1
	local hd = TEMPLE_PLOTS_HD[i]
	if hd and hdHouse(k, "Temple", hd, w, d, side, rng) then
		return
	end
	TEMPLE_PLOTS[i](k, w, d, side, rng)
end

------------------------------------------------------------------
-- Вольное Братство
------------------------------------------------------------------
local Pirates = {}
local SAIL = rgb(240, 232, 210)
local JOLLY = rgb(26, 24, 28)

local function chest(k, x, y, z, s, yaw)
	if HDModels.propAt(k, "Chest", x, y, z, yaw, { 1.7, 1.3, 1.05 }, s) then
		return HDModels.lightPoint(k, x, y + 1.0 * s, z) -- к ней вешают свет золота
	end
	local c = k.sub(x, y, z, 0, yaw or 0, 0, s)
	c.box(1.6, 0.9, 1.0, 0, 0.45, 0, C.woodDark, Mat.Planks)
	c.box(1.6, 0.4, 1.0, 0, 1.05, 0.15, C.woodDark, Mat.Planks, -25, 0, 0)
	Kit.noShadow(c.box(1.7, 0.12, 1.05, 0, 0.9, 0, C.gold, Mat.Metal))
	return Kit.noShadow(c.box(1.4, 0.3, 0.8, 0, 0.95, -0.05, C.gold, Mat.Neon))
end

-- Корпус лодки из досок: нос в -Z
local function hull(k, x, y, z, len, wid, hgt, color)
	local n = 7
	for i = 0, n - 1 do
		local t = (i + 0.5) / n
		local ww = wid * math.sin(math.pi * math.min(1, t * 1.15)) + 0.4
		k.box(ww, hgt * (0.7 + 0.3 * math.sin(math.pi * t)), len / n + 0.05, x, y + hgt / 2, z - len / 2 + t * len, color, Mat.Planks)
	end
	Kit.noShadow(k.box(0.5, 0.5, len, x, y + 0.2, z, C.woodDark, Mat.Wood)) -- киль
end

-- Казарма: кубрик — перевёрнутый корпус корабля вместо крыши
function Pirates.barracks(k, side, rng)
	local team = Kit.Team[side]
	Kit.solid(k.box(12.4, 1.6, 12.4, 0, 0.6, 0, C.stoneDark, Mat.Stone))
	Kit.solid(k.box(11, 5, 11, 0, 3.8, 0, C.wood, Mat.Planks))
	-- перевёрнутый корпус: борта скатами, киль коньком
	for _, e in ipairs({ -1, 1 }) do
		k.box(7.2, 0.6, 12.4, e * 2.9, 8.0, 0, C.woodDark, Mat.Planks, 0, 0, -e * 38)
	end
	Kit.noShadow(k.box(0.8, 0.8, 13.2, 0, 10.3, 0, C.wood, Mat.Wood))
	Kit.noShadow(k.box(0.6, 3, 0.6, 0, 11, -6.6, C.wood, Mat.Wood, -20, 0, 0)) -- форштевень
	for f = 0, 3 do
		local s = k.sub(0, 0, 0, 0, f * 90, 0)
		for _, x in ipairs({ -3, 3 }) do
			Kit.noShadow(s.tube(1.2, 0.3, x, 4.4, -5.55, C.brass, Mat.Metal, 90, 0, 0))
			Kit.noShadow(s.tube(0.9, 0.32, x, 4.4, -5.57, C.glow, Mat.Neon, 90, 0, 0))
		end
	end
	door(k, 0, 1.4, -5.6, 2.6, 3.8)
	-- чёрный флаг и бочки у входа
	k.tube(0.3, 6, 4.8, 9, -4.8, C.woodDark, Mat.Wood)
	k.box(2.6, 1.7, 0.1, 6.2, 11, -4.8, JOLLY, Mat.Fabric)
	Kit.noShadow(k.box(2.6, 0.25, 0.12, 6.2, 10.1, -4.8, team, Mat.Fabric))
	Kit.noShadow(k.ball(0.6, 6.2, 11.2, -4.86, C.white, Mat.Smooth))
	barrel(k, -4.2, 1.4, -6.6, 0.9)
	barrel(k, -3.0, 1.4, -6.9, 0.9)
end

-- Верфь: недостроенный корабль на стапеле, рёбра шпангоутов, леса
local function shipyard(k, w, d, side, rng)
	-- стапель
	for i = 0, 5 do
		Kit.noShadow(k.box(6, 0.4, 0.5, 0, G + 0.3, -7 + i * 2.8, C.woodDark, Mat.Wood))
	end
	-- обшитая часть кормы и голые рёбра у носа
	hull(k, 0, G + 0.6, 3, 9, 5.6, 3.6, C.wood)
	for i = 0, 4 do
		local z = -2.5 - i * 1.3
		local ww = 5.4 - i * 0.8
		for _, e in ipairs({ -1, 1 }) do
			k.box(0.3, 3.6, 0.3, e * ww / 2, G + 2.4, z, C.woodLight, Mat.Wood, 0, 0, e * -12)
		end
		Kit.noShadow(k.box(ww, 0.3, 0.3, 0, G + 0.8, z, C.woodLight, Mat.Wood))
	end
	Kit.noShadow(k.box(0.5, 0.5, 14, 0, G + 0.7, -1, C.woodDark, Mat.Wood)) -- киль
	k.box(0.5, 5, 0.5, 0, G + 3, -9, C.woodDark, Mat.Wood, -25, 0, 0) -- форштевень
	-- мачта лежит рядом, леса и бочка смолы
	k.tube(0.6, 12, 6.5, G + 0.4, 0, C.wood, Mat.Wood, 90, 0, 0)
	for _, z in ipairs({ -4, 2 }) do
		for _, e in ipairs({ -1, 1 }) do
			k.box(0.3, 5, 0.3, e * 4.5, G + 2.5, z, C.woodDark, Mat.Wood)
		end
		Kit.noShadow(k.box(9.4, 0.3, 1.2, 0, G + 4.2, z, C.woodLight, Mat.Planks))
	end
	barrel(k, -6.5, G, -6, 1.0)
	local tar = Kit.noShadow(k.tube(0.9, 0.1, -6.5, G + 1.35, -6, C.dark, Mat.Smooth))
	smoke(tar, rgb(60, 60, 60))
end

-- Таверна «Ржавый якорь»: двухэтажная, якорь на стене, бочки, штурвал над дверью
local function pirateTavern(k, w, d, side, rng)
	Kit.solid(k.box(11, 4.5, 10, 0, G + 2.25, 1, C.woodDark, Mat.Planks))
	Kit.solid(k.box(12, 4, 11, 0, G + 6.5, 1, C.wood, Mat.Planks))
	for f = 0, 3 do
		local s = k.sub(0, 0, 1, 0, f * 90, 0)
		local half = (f % 2 == 0) and 5.5 or 6
		for _, x in ipairs({ -3, 3 }) do
			Kit.noShadow(s.tube(1.2, 0.3, x, G + 6.6, -half - 0.1, C.brass, Mat.Metal, 90, 0, 0))
			Kit.noShadow(s.tube(0.9, 0.32, x, G + 6.6, -half - 0.12, C.glow, Mat.Neon, 90, 0, 0))
		end
	end
	gable(k, 0, G + 8.5, 1, 12.6, 11.4, 3.6, C.roof, Mat.Shingles, C.wood)
	chimney(k, -3.5, G + 8.8, 4, 4.5)
	door(k, 0, G, -4.1, 2.4, 3.4)
	-- штурвал над дверью и якорь на стене
	k.tube(2.4, 0.3, 0, G + 4.6, -4.2, C.woodDark, Mat.Wood, 90, 0, 0)
	for i = 0, 7 do
		local r = k.sub(0, G + 4.6, -4.3, 0, 0, i * 45)
		Kit.noShadow(r.box(0.2, 1.6, 0.2, 0, 0.8, 0, C.wood, Mat.Wood))
	end
	local a = k.sub(-3.8, G + 1.5, -4.3, 0, 0, 0)
	a.box(0.35, 2.6, 0.3, 0, 0.6, 0, C.iron, Mat.Metal)
	a.box(1.4, 0.3, 0.3, 0, 1.5, 0, C.iron, Mat.Metal)
	for _, e in ipairs({ -1, 1 }) do
		Kit.noShadow(a.box(0.3, 1.0, 0.3, e * 0.45, -0.6, 0, C.iron, Mat.Metal, 0, 0, e * 45))
	end
	hangingSign(k, 4.4, G + 4.4, -4.4, C.woodLight)
	Kit.noShadow(k.box(1.0, 0.8, 0.1, 4.4, G + 3.6, -6.12, C.iron, Mat.Metal))
	-- бочки пирамидой и стол
	for i = 0, 2 do
		barrel(k, -5.5 + i * 1.1, G, -6.5, 0.9)
	end
	barrel(k, -4.95, G + 1.2, -6.5, 0.9)
	k.tube(2.0, 0.2, 4.5, G + 1.4, -7.5, C.wood, Mat.Planks)
	barrel(k, 4.5, G, -7.5, 1.0)
end

-- Сокровищница: каменное хранилище с решёткой, горы золота, сундуки
local function treasury(k, w, d, side, rng)
	Kit.solid(k.box(10, 6, 8, 0, G + 3, 4, C.stoneDark, Mat.Stone))
	gable(k, 0, G + 6, 4, 10.6, 8.6, 2.4, C.roofDark, Mat.Slate, C.stoneDark)
	-- проём с решёткой и золотом внутри
	k.box(5, 4.4, 0.3, 0, G + 2.2, -0.05, C.dark, Mat.Smooth)
	for i = 0, 5 do
		Kit.noShadow(k.box(0.2, 4.4, 0.2, -2.2 + i * 0.88, G + 2.2, -0.3, C.iron, Mat.Metal))
	end
	local hoard = Kit.noShadow(k.ball(4.0, 0, G + 0.4, 1.4, C.gold, Mat.Neon))
	glow(hoard, rgb(255, 210, 90), 12, 1.0)
	-- перед входом: сундуки, монеты, скрещённые пушки
	for i, p in ipairs({ { -4, -3, 20 }, { 4, -3.5, -25 }, { -2.2, -6, 0 } }) do
		local g = chest(k, p[1], G, p[2], 1.4, p[3])
		if i == 1 then
			glow(g, rgb(255, 210, 90), 8, 0.7)
		end
	end
	for i = 0, 11 do
		Kit.noShadow(k.tube(0.45, 0.1, rng:NextNumber(-6, 6), G + 0.08, rng:NextNumber(-8, -1), C.gold, Mat.Metal))
	end
	for _, e in ipairs({ -1, 1 }) do
		local c = k.sub(e * 6.5, G, -6, 0, e * 30, 0)
		c.tube(0.9, 3, 0, 1.0, 0, C.iron, Mat.Metal, 90, 0, 0)
		c.box(1.4, 0.6, 1.8, 0, 0.4, 0.4, C.woodDark, Mat.Wood)
	end
	-- охранник-попугай на жердочке
	k.tube(0.2, 3, 5.6, G + 1.5, 0, C.woodDark, Mat.Wood)
	k.box(0.4, 0.6, 0.5, 5.6, G + 3.3, 0, rgb(40, 180, 70), Mat.Smooth)
	k.ball(0.38, 5.6, G + 3.75, -0.1, rgb(40, 180, 70), Mat.Smooth)
end

-- Маяк: белая башня в красную полоску с фонарём наверху
local function lighthouse(k, w, d, side, rng)
	Kit.solid(k.tube(7, 2, 0, G + 1, 2, C.stoneDark, Mat.Stone))
	local stripes = 6
	for i = 0, stripes - 1 do
		local dd = 5.6 - i * 0.35
		Kit.solid(k.tube(dd, 2.4, 0, G + 3.2 + i * 2.4, 2, (i % 2 == 0) and SAIL or rgb(200, 50, 40), Mat.Plaster))
	end
	local top = G + 2 + stripes * 2.4
	k.tube(4.6, 0.6, 0, top + 0.3, 2, C.iron, Mat.Metal)
	for i = 0, 7 do
		local s = k.sub(0, top, 2, 0, i * 45, 0)
		Kit.noShadow(s.box(0.15, 1.2, 0.15, 0, 1.2, -2.2, C.iron, Mat.Metal))
	end
	local lamp = k.tube(2.6, 2.6, 0, top + 1.9, 2, rgb(255, 230, 150), Mat.Neon)
	glow(lamp, rgb(255, 220, 140), 30, 1.6)
	for i = 0, 7 do
		local s = k.sub(0, top + 1.9, 2, 0, i * 45, 0)
		Kit.noShadow(s.box(0.2, 2.6, 0.2, 0, 0, -1.35, C.iron, Mat.Metal))
	end
	for i = 0, 5 do
		Kit.noShadow(k.tube(2.8 - i * 0.45, 0.4, 0, top + 3.4 + i * 0.4, 2, rgb(200, 50, 40), Mat.Metal))
	end
	Kit.noShadow(k.ball(0.5, 0, top + 5.9, 2, C.gold, Mat.Metal))
	door(k, 0, G + 2, -0.7, 1.6, 2.8)
	-- домик смотрителя, сеть на кольях, лодка
	k.box(4, 3, 3.6, -6, G + 1.5, 5, SAIL, Mat.Plaster)
	gable(k, -6, G + 3, 5, 4.6, 4.2, 1.8, rgb(200, 50, 40), Mat.Shingles, SAIL)
	hull(k, 5.5, G, -5, 5, 2.2, 1.0, C.woodLight)
	for _, z in ipairs({ -8, -3 }) do
		k.tube(0.2, 3, -5, G + 1.5, z, C.woodDark, Mat.Wood)
	end
	local net = Kit.noShadow(k.box(0.1, 2.2, 4.8, -5, G + 1.7, -5.5, C.rope, Mat.Fabric))
	net.Transparency = 0.4
end

local PIRATE_PLOTS = { shipyard, pirateTavern, treasury, lighthouse }
-- HD-здание из облака на месте здания из деталей (размеры в HOUSES); false — площадка без здания (сад, кладбище)
local PIRATE_PLOTS_HD = { "Shipyard", "Tavern", "Treasury", "Lighthouse" }
function Pirates.plotBuilding(k, w, d, side, index, rng)
	local i = (index - 1) % #PIRATE_PLOTS + 1
	local hd = PIRATE_PLOTS_HD[i]
	if hd and hdHouse(k, "Pirates", hd, w, d, side, rng) then
		return
	end
	PIRATE_PLOTS[i](k, w, d, side, rng)
end

------------------------------------------------------------------
-- Цитадели своей формы. R — высота пола крыши-штаба; корпус доходит до R - 2,
-- сзади у z = 15.6 стоит лестница, перед ней оставляем свободно.
------------------------------------------------------------------

-- Дети Полуночи: круглая башня безумного учёного с колбами, трубами и двумя громоотводами выше крыши
function Midnight.citadelBody(k, side, rng, R)
	local team = Kit.Team[side]
	Kit.solid(k.tube(34, 4, 0, 1, 0, C.stoneDark, Mat.Stone))
	for i = 0, 2 do
		Kit.solid(k.box(12 - i * 0.6, 1, 2, 0, 0.5 + i, -18 - (2 - i) * 1.6, C.stoneLight, Mat.Pavement))
	end
	-- корпус сужается кверху, под крышей снова расширяется карнизом
	Kit.solid(k.tube(30, 12, 0, 9, 0, C.stone, Mat.Stone))
	Kit.solid(k.tube(27, 12, 0, 21, 0, C.stone, Mat.Stone))
	Kit.solid(k.tube(29, 7, 0, R - 5.5, 0, C.stoneDark, Mat.Stone))
	for _, y in ipairs({ 15, 27 }) do
		Kit.noShadow(k.tube((y < 20) and 30.6 or 27.6, 0.8, 0, y, 0, C.steel, Mat.Metal))
	end
	-- кольца зелёных окон
	for row, y in ipairs({ 10, 21, R - 6 }) do
		local r = ({ 15, 13.5, 14.5 })[row]
		for i = 0, 9 do
			local s = k.sub(0, 0, 0, 0, i * 36 + row * 10, 0)
			if not (row == 1 and (i == 0 or i == 9)) then
				Kit.noShadow(s.box(1.6, 3, 0.3, 0, y, -r - 0.05, C.glow, Mat.Neon))
				Kit.noShadow(s.box(2.2, 0.4, 0.6, 0, y - 1.7, -r - 0.1, C.stoneLight, Mat.Stone))
			end
		end
	end
	-- огромные колбы по бокам с трубами в стену
	for _, e in ipairs({ -1, 1 }) do
		local x = e * 18.5
		k.tube(5.4, 1.4, x, 4.6, -4, C.iron, Mat.Metal)
		local vat = k.tube(4.4, 12, x, 11.3, -4, C.glow, Mat.Neon)
		vat.Transparency = 0.25
		glow(vat, C.glow, 18, 1.0)
		Kit.noShadow(k.tube(5.0, 1.2, x, 17.8, -4, C.steel, Mat.Metal))
		Kit.noShadow(k.box(4, 0.8, 0.8, x - e * 2.4, 16, -4, C.steel, Mat.Metal))
		Kit.noShadow(k.ball(1.2, x, 8 + e, -4.6, C.dark, Mat.Smooth)) -- что-то плавает внутри
	end
	-- ворота с молнией
	k.box(9, 12, 1.2, 0, 8, -15.2, C.stoneDark, Mat.Stone)
	door(k, 0, 2.5, -15.9, 6, 9)
	for _, y in ipairs({ 5.5, 9.5 }) do
		Kit.noShadow(k.box(1.0, 0.3, 0.12, 0, y, -16.2, C.glow, Mat.Neon, 0, 0, 30))
	end
	for _, x in ipairs({ -6.5, 6.5 }) do
		k.box(2.2, 10, 0.2, x, 13, -15.1, team, Mat.Fabric)
	end
	-- два громоотвода выше крыши по задним углам
	for _, e in ipairs({ -1, 1 }) do
		local x, z = e * 13, 9
		Kit.solid(k.tube(4.4, R + 6, x, (R + 6) / 2, z, C.stoneDark, Mat.Stone))
		for i = 0, 5 do
			Kit.noShadow(k.tube(4.8 - i * 0.2, 0.4, x, R + 8 + i * 1.2, z, C.steel, Mat.Metal))
		end
		k.tube(0.6, 14, x, R + 13, z, C.iron, Mat.Metal)
		local orb = Kit.noShadow(k.ball(2.2, x, R + 21, z, rgb(170, 120, 255), Mat.Neon))
		glow(orb, rgb(170, 120, 255), 26, 1.4)
	end
	Kit.noShadow(k.box(26, 0.2, 0.2, 0, R + 19, 9, rgb(170, 120, 255), Mat.Neon)) -- разряд между ними
end

-- Орден Лотоса: большой храм-пагода на подиуме, ярусы с загнутыми карнизами, павильоны над углами крыши
function Temple.citadelBody(k, side, rng, R)
	local team = Kit.Team[side]
	-- подиум с широкой лестницей
	Kit.solid(k.box(34, 6, 34, 0, 3, 0, C.stoneLight, Mat.Stone))
	Kit.noShadow(k.box(34.6, 0.6, 34.6, 0, 5.8, 0, C.gold, Mat.Metal))
	for i = 0, 5 do
		Kit.solid(k.box(12, 1, 1.6, 0, 0.5 + i, -17.8 - (5 - i) * 1.4, C.stoneLight, Mat.Stone))
	end
	for _, e in ipairs({ -1, 1 }) do
		k.box(1.2, 7, 9, e * 6.6, 3, -21, C.stoneLight, Mat.Stone, -38, 0, 0) -- перила лестницы
	end
	-- первый ярус: зал с красными колоннами
	Kit.solid(k.box(24, 11, 24, 0, 11.5, 0, PAPER, Mat.Fabric))
	for f = 0, 3 do
		local s = k.sub(0, 0, 0, 0, f * 90, 0)
		for i = -3, 3 do
			s.box(1.0, 11, 1.0, i * 3.9, 11.5, -12.6, LACQUER, Mat.Wood)
		end
		Kit.noShadow(s.box(24.6, 0.8, 0.8, 0, 16.6, -12.6, C.gold, Mat.Metal))
	end
	templeRoof(k, 0, 17.6, 0, 33, 33, C.roof)
	-- второй ярус
	Kit.solid(k.box(22, 8, 22, 0, 23, 0, LACQUER, Mat.Wood))
	for f = 0, 3 do
		local s = k.sub(0, 0, 0, 0, f * 90, 0)
		for _, x in ipairs({ -6, 0, 6 }) do
			Kit.noShadow(s.box(2.4, 4, 0.2, x, 23, -11.1, PAPER, Mat.Neon))
		end
	end
	templeRoof(k, 0, 27.6, 0, 30, 30, C.roof)
	-- третий ярус держит крышу-штаб
	Kit.solid(k.box(26, 4.6, 26, 0, R - 4.3, 0, C.stoneLight, Mat.Stone))
	Kit.noShadow(k.box(26.6, 0.6, 26.6, 0, R - 2.2, 0, C.gold, Mat.Metal))
	-- врата: золотая доска, фонари, знамёна команды
	k.box(8, 9, 0.4, 0, 10.5, -12.2, C.woodDark, Mat.Wood)
	Kit.noShadow(k.box(7, 8, 0.42, 0, 10.5, -12.25, PAPER, Mat.Neon))
	k.box(8, 2, 0.4, 0, 17.8, -16.7, C.gold, Mat.Metal)
	for _, x in ipairs({ -8, 8 }) do
		lantern(k, x, 14, -13.6, 1.4)
		k.box(2, 6, 0.15, x, 10, -12.75, team, Mat.Fabric)
	end
	-- павильоны над углами крыши (снаружи парапета)
	for _, ex in ipairs({ -1, 1 }) do
		for _, ez in ipairs({ -1, 1 }) do
			local x, z = ex * 16.2, ez * 16.2
			Kit.solid(k.box(3.4, R + 2, 3.4, x, (R + 2) / 2, z, LACQUER, Mat.Wood))
			templeRoof(k, x, R + 3, z, 6, 6, C.roof)
			for i = 0, 3 do
				Kit.noShadow(k.tube(1.0 - i * 0.18, 0.4, x, R + 5.6 + i * 0.5, z, C.gold, Mat.Metal))
			end
			local p = Kit.noShadow(k.ball(0.7, x, R + 8, z, C.glow, Mat.Neon))
			glow(p, C.glow, 10, 0.8)
		end
	end
end

-- Вольное Братство: Цитадель — пиратская бухта. Форт на скале, под ним грот контрабандистов,
-- перед скалой лагуна с причалом и пришвартованным шлюпом, маяк с чёрным флагом выше крыши.
function Pirates.citadelBody(k, side, rng, R)
	local team = Kit.Team[side]
	local rock = rgb(120, 112, 100)
	local rockDark = rgb(90, 84, 78)
	-- скала: неровные глыбы вокруг сплошного ядра
	Kit.solid(k.box(28, 15, 28, 0, 7.5, 0, rock, Mat.Rock))
	local r2 = Random.new(77)
	for i = 0, 17 do
		local a = math.rad(i * 20 + r2:NextNumber(-8, 8))
		local dist = r2:NextNumber(13, 16)
		local sz = r2:NextNumber(5, 8)
		local x, z = math.cos(a) * dist, math.sin(a) * dist
		if not (math.abs(x) < 3 and z > 12) then -- сзади у лестницы свободно
			k.box(sz, r2:NextNumber(8, 15), sz, x, r2:NextNumber(3, 6), z, Kit.vary((i % 2 == 0) and rock or rockDark, r2, 0.05), Mat.Rock,
				r2:NextNumber(-10, 10), r2:NextNumber(0, 90), r2:NextNumber(-10, 10))
		end
	end
	-- грот контрабандистов в скале со светом сокровищ
	k.box(8, 7, 2, 0, 3.5, -14.6, C.dark, Mat.Smooth)
	local hoard = Kit.noShadow(k.ball(4, 0, 1.2, -13.6, C.gold, Mat.Neon))
	glow(hoard, rgb(255, 210, 90), 14, 1.0)
	chest(k, -2.4, 0.5, -15.5, 1.2, 20)
	-- форт на скале: бревенчатые стены и каменные углы
	Kit.solid(k.box(26, R - 2 - 15, 26, 0, 15 + (R - 17) / 2, 0, C.wood, Mat.Planks))
	for _, ex in ipairs({ -1, 1 }) do
		for _, ez in ipairs({ -1, 1 }) do
			Kit.solid(k.box(4, R - 15, 4, ex * 12.5, 15 + (R - 15) / 2 - 1, ez * 12.5, C.stoneDark, Mat.Stone))
		end
	end
	for f = 0, 3 do
		local s = k.sub(0, 0, 0, 0, f * 90, 0)
		Kit.noShadow(s.box(26.4, 0.8, 0.4, 0, 22, -13.1, team, Mat.Wood))
		for _, x in ipairs({ -6, 0, 6 }) do
			if not (f == 2 and x == 0) then
				Kit.noShadow(s.box(2.4, 2.0, 0.3, x, 26, -13.15, C.dark, Mat.Smooth)) -- пушечный порт
				Kit.noShadow(s.tube(1.0, 1.8, x, 26, -13.9, C.iron, Mat.Metal, 90, 0, 0))
			end
		end
		Kit.noShadow(s.box(26.6, 0.5, 0.6, 0, 18, -13.1, C.woodDark, Mat.Wood))
	end
	door(k, 0, 15, -13.2, 3, 4.4)
	k.box(5, 0.4, 3, 0, 15.2, -15, C.woodLight, Mat.Planks) -- площадка у двери
	-- деревянная лестница-серпантин по скале к двери
	for i = 0, 6 do
		Kit.noShadow(k.box(3, 0.4, 1.4, 6 - i * 1.4, 1 + i * 2, -16.5 + (i % 2) * 0.6, C.woodLight, Mat.Planks, 0, 0, -10))
	end
	-- лагуна перед скалой, песчаный берег и каменные мысы
	local water = k.box(30, 0.3, 16, 0, 0.35, -26, rgb(50, 120, 150), Mat.Glass)
	water.Transparency = 0.15
	Kit.noShadow(k.box(34, 0.2, 4, 0, 0.3, -17.5, C.stoneLight, Mat.Sand))
	for _, e in ipairs({ -1, 1 }) do
		for i = 0, 4 do
			k.box(r2:NextNumber(3.5, 5), r2:NextNumber(2.5, 5), r2:NextNumber(3.5, 5), e * (15 + r2:NextNumber(-1, 1)), 1.2, -18 - i * 3.6, rockDark, Mat.Rock, 0, r2:NextNumber(0, 90), 0)
		end
	end
	-- причал на сваях
	for i = 0, 4 do
		Kit.noShadow(k.box(4, 0.4, 2.4, 8, 1.6, -18 - i * 2.4, C.woodLight, Mat.Planks))
		for _, e in ipairs({ -1, 1 }) do
			k.tube(0.5, 2.4, 8 + e * 1.8, 0.8, -18 - i * 2.4, C.woodDark, Mat.Wood)
		end
	end
	barrel(k, 8.8, 1.8, -20, 0.9)
	barrel(k, 7.4, 1.8, -24, 0.9)
	-- пришвартованный шлюп
	hull(k, 1.5, 0.3, -27, 11, 4.6, 2.6, C.woodDark)
	Kit.noShadow(k.box(4.6, 0.5, 9, 1.5, 2.8, -27, team, Mat.Wood))
	k.tube(0.5, 12, 1.5, 8, -26, C.wood, Mat.Wood)
	k.tube(0.3, 7, 1.5, 11, -26, C.woodDark, Mat.Wood, 0, 0, 90)
	for j = 0, 2 do
		k.box(6.4 - j * 0.3, 1.8, 0.12, 1.5, 10.1 - j * 1.8, -26.6 - math.sin(j) * 0.6, (j % 2 == 0) and SAIL or team, Mat.Fabric, 8, 0, 0)
	end
	k.box(2.4, 1.6, 0.1, 2.8, 13.4, -26, JOLLY, Mat.Fabric)
	Kit.noShadow(k.box(0.12, 0.12, 6, 4.8, 2.2, -22.5, C.rope, Mat.Fabric, 0, -35, 0)) -- швартов
	-- кран на краю форта поднимает сетку с грузом
	k.box(0.6, 0.6, 7, -9, R - 1, -15, C.woodDark, Mat.Wood, -15, 0, 0)
	Kit.noShadow(k.box(0.1, 10, 0.1, -9, R - 7, -18.2, C.rope, Mat.Fabric))
	k.box(2.4, 2, 2.4, -9, R - 12.5, -18.2, C.rope, Mat.Fabric)
	-- маяк над задним углом крыши с чёрным флагом
	local x, z = 13, 9
	Kit.solid(k.tube(5, R + 8, x, (R + 8) / 2, z, SAIL, Mat.Plaster))
	for i = 0, 3 do
		Kit.noShadow(k.tube(5.2, 2, x, R - 6 + i * 4, z, rgb(200, 50, 40), Mat.Plaster))
	end
	k.tube(5.6, 0.6, x, R + 8.3, z, C.iron, Mat.Metal)
	local lamp = k.tube(3, 3, x, R + 10.1, z, rgb(255, 230, 150), Mat.Neon)
	glow(lamp, rgb(255, 220, 140), 40, 1.8)
	for i = 0, 4 do
		Kit.noShadow(k.tube(3.4 - i * 0.6, 0.5, x, R + 11.8 + i * 0.5, z, rgb(200, 50, 40), Mat.Metal))
	end
	k.tube(0.3, 6, x, R + 17, z, C.woodDark, Mat.Wood)
	k.box(3.6, 2.4, 0.1, x + 1.9, R + 18.6, z, JOLLY, Mat.Fabric)
	Kit.noShadow(k.ball(0.9, x + 1.9, R + 18.8, z - 0.08, C.white, Mat.Smooth))
end

------------------------------------------------------------------
-- Верх углового бастиона соты: Castle вызывает Kit.Shape.bastionTop(k, d, height, side, rng)
-- вместо обычной жаровни. Рамка k стоит в центре бастиона на земле, height — высота площадки.
------------------------------------------------------------------

-- Полночь: катушка Теслы в медных кольцах, зелёные колбы по кругу
function Midnight.bastionTop(k, d, height, side, rng)
	local y = height + 0.8
	k.tube(5, 0.8, 0, y + 0.4, 0, C.stoneDark, Mat.Stone)
	k.tube(1.6, 9, 0, y + 5.3, 0, C.iron, Mat.Metal)
	for i = 0, 5 do
		Kit.noShadow(k.tube(3.4 - i * 0.3, 0.45, 0, y + 1.6 + i * 1.3, 0, C.steel, Mat.Metal))
	end
	local orb = k.ball(2.6, 0, y + 10.8, 0, C.glow, Mat.Neon)
	glow(orb, C.glow, 34, 1.6)
	Kit.noShadow(k.tube(4.4, 0.3, 0, y + 10.8, 0, C.steel, Mat.Metal))
	for i = 0, 3 do
		local s = k.sub(0, 0, 0, 0, i * 90 + 45, 0)
		Kit.noShadow(s.tube(1.5, 0.4, 0, y + 0.2, -(d / 2 - 2.6), C.iron, Mat.Metal))
		local flask = Kit.noShadow(s.tube(1.2, 2.4, 0, y + 1.6, -(d / 2 - 2.6), C.glow, Mat.Glass))
		flask.Transparency = 0.35
		Kit.noShadow(s.tube(0.8, 1.6, 0, y + 1.4, -(d / 2 - 2.6), C.glow, Mat.Neon))
		Kit.noShadow(s.tube(1.5, 0.3, 0, y + 2.9, -(d / 2 - 2.6), C.steel, Mat.Metal))
		-- медный провод от колбы к катушке
		Kit.noShadow(s.box(0.14, 0.14, d / 2 - 3, 0, y + 3.2, -(d / 4 - 1.0), C.steel, Mat.Metal))
	end
end

-- Орден: шестигранная беседка под нефритовой крышей с золотым навершием и фонарями
function Temple.bastionTop(k, d, height, side, rng)
	local y = height + 0.8
	k.tube(d - 4.5, 0.6, 0, y + 0.3, 0, C.stoneLight, Mat.Marble)
	for i = 0, 5 do
		local s = k.sub(0, 0, 0, 0, i * 60, 0)
		s.tube(0.7, 5.4, 0, y + 3.3, -(d / 2 - 3.4), C.wood, Mat.Wood)
		Kit.noShadow(s.tube(1.0, 0.3, 0, y + 0.75, -(d / 2 - 3.4), C.gold, Mat.Metal))
		Kit.noShadow(s.tube(1.0, 0.3, 0, y + 5.85, -(d / 2 - 3.4), C.gold, Mat.Metal))
		-- скат крыши с загнутым краем
		s.box(d * 0.56, 0.4, d * 0.5, 0, y + 7.1, -(d * 0.2), C.roof, Mat.RoofTiles, 22, 0, 0)
		Kit.noShadow(s.box(d * 0.6, 0.4, 1.6, 0, y + 6.25, -(d * 0.46), C.roofDark, Mat.RoofTiles, -12, 0, 0))
		Kit.noShadow(s.box(d * 0.6, 0.2, 0.3, 0, y + 6.45, -(d * 0.52), C.gold, Mat.Metal, -12, 0, 0))
		if i % 2 == 0 then
			lantern(s, 0, y + 4.4, -(d / 2 - 2.2), 0.9)
		end
	end
	k.tube(d * 0.5, 0.5, 0, y + 8.1, 0, C.roofDark, Mat.RoofTiles)
	k.tube(1.0, 2.2, 0, y + 9.3, 0, C.gold, Mat.Metal)
	Kit.noShadow(k.ball(1.5, 0, y + 10.6, 0, C.gold, Mat.Metal))
	-- нефритовый шар-ядро под крышей светится
	local core = k.ball(2.2, 0, y + 2.6, 0, C.glow, Mat.Neon)
	glow(core, C.glow, 26, 1.3)
	Kit.noShadow(k.tube(3.0, 0.8, 0, y + 1.0, 0, C.brass, Mat.Metal))
end

-- Пираты: батарея пушек по кругу, мачта с «вороньим гнездом» и чёрным флагом
function Pirates.bastionTop(k, d, height, side, rng)
	local y = height + 0.8
	for i = 0, 2 do
		local s = k.sub(0, 0, 0, 0, i * 60 - 60, 0) -- пушки смотрят наружу, в поле
		s.box(1.8, 0.8, 2.6, 0, y + 0.5, -(d / 2 - 2.6), C.woodDark, Mat.Wood)
		Kit.noShadow(s.tube(1.0, 0.4, -1.0, y + 0.5, -(d / 2 - 2.6), C.iron, Mat.Metal, 0, 0, 90))
		Kit.noShadow(s.tube(1.0, 0.4, 1.0, y + 0.5, -(d / 2 - 2.6), C.iron, Mat.Metal, 0, 0, 90))
		s.tube(1.0, 4.2, 0, y + 1.4, -(d / 2 - 1.6), C.iron, Mat.Metal, 80, 0, 0)
		Kit.noShadow(s.tube(1.25, 0.4, 0, y + 1.75, -(d / 2 + 0.3), C.brass, Mat.Metal, 80, 0, 0))
		-- пирамидка ядер
		for j = 0, 2 do
			Kit.noShadow(s.ball(0.6, 1.7 + (j % 2) * 0.6, y + 0.3 + (j == 2 and 0.5 or 0), -(d / 2 - 3.4) + (j == 2 and 0.3 or 0), C.iron, Mat.Metal))
		end
	end
	k.tube(0.8, 15, 0, y + 7.5, 0, C.woodDark, Mat.Wood)
	k.tube(3.6, 0.4, 0, y + 9.6, 0, C.wood, Mat.Planks)
	Kit.noShadow(k.tube(3.8, 1.2, 0, y + 10.4, 0, C.woodLight, Mat.Planks)).Transparency = 0
	Kit.noShadow(k.tube(3.2, 1.3, 0, y + 10.45, 0, C.woodDark, Mat.Wood))
	k.box(4.2, 2.8, 0.1, 2.3, y + 13.4, 0, rgb(24, 24, 28), Mat.Fabric)
	Kit.noShadow(k.ball(1.1, 2.3, y + 13.7, -0.08, C.white, Mat.Smooth))
	Kit.noShadow(k.ball(1.1, 2.3, y + 13.7, 0.08, C.white, Mat.Smooth))
	Kit.noShadow(k.ball(0.7, 0, y + 15.2, 0, C.gold, Mat.Metal))
	-- фонарь на мачте и сундук с золотом
	local lamp = Kit.noShadow(k.box(0.7, 0.9, 0.7, 0.8, y + 4.6, 0, C.glow, Mat.Neon))
	glow(lamp, C.glow, 22, 1.2)
	chest(k, -2.6, y, 2.4, 1.0, 30)
	for i = 1, 3 do
		Kit.noShadow(k.tube(0.4, 0.5 + i * 0.4, 1.8 + i * 0.5, y + 0.2 + i * 0.2, 2.6, C.rope or C.cloth, Mat.Fabric, 0, 0, 90))
	end
end

-- Королевство: «аура» старших рангов. III ранг — сияние за шлемом, IV — золотой круг и лучи у ног.
function Kingdom.aura(k, class, rank)
	if rank < 3 or class == "Siege" then
		return
	end
	local dy = (class == "Cavalry") and 1.95 or 0
	local gold = rgb(255, 220, 120)
	local halo = Kit.noShadow(k.tube(1.5, 0.08, 0, 4.8 + dy, 0.7, gold, Mat.Neon, 90, 0, 0))
	halo.Transparency = 0.3
	if rank >= 4 then
		local wide = (class == "Cavalry") and 5 or 2.8
		local ring = Kit.noShadow(k.tube(wide, 0.1, 0, 0.2, 0, gold, Mat.Neon))
		ring.Transparency = 0.35
		glow(ring, gold, 10, 1.0)
		for i = 0, 7 do
			local s = k.sub(0, 0, 0, 0, i * 45, 0)
			Kit.noShadow(s.box(0.16, 0.1, 0.7, 0, 0.22, -(wide / 2 + 0.5), gold, Mat.Neon))
		end
	end
end

RaceBuildings.Kingdom = Kingdom
RaceBuildings.Midnight = Midnight
RaceBuildings.Temple = Temple
RaceBuildings.Pirates = Pirates

return RaceBuildings
