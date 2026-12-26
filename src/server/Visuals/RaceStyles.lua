-- ModuleScript "RaceStyles" -> Visuals
-- Как выглядит каждая раса. Названия и описания рас лежат в Shared.Races, здесь только графика.
--   palette   — какие цвета Kit.C раса подменяет на время сборки своих моделей
--   materials — какие материалы Kit.Mat подменяет
--   shapes    — свои узлы: крыши, зубцы, флаги, украшения замка (модуль RaceShapes)
--               и голова, скакун, осадная машина юнитов (модуль RaceUnits)
--   units     — свои модели юнитов по классам (Spear, Cavalry, Archer, Siege); чего нет, берётся общая модель
-- Цвета команд (синий и красный на знамёнах, щитах и одежде) у всех рас общие:
-- по ним свою армию видно даже в бою двух одинаковых рас.

local Kit = require(script.Parent.Kit)
local RaceShapes = require(script.Parent.RaceShapes)
local RaceUnits = require(script.Parent.RaceUnits)
local RaceMidnight = require(script.Parent.RaceMidnight)
local RaceTemple = require(script.Parent.RaceTemple)
local RacePirates = require(script.Parent.RacePirates)
local RaceBuildings = require(script.Parent.RaceBuildings)

local M = Enum.Material
local Mat = Kit.Mat

local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local RaceStyles = {}

RaceStyles.List = {
	-- Королевство людей: базовые цвета Kit как есть
	Kingdom = {
		palette = {},
		materials = {},
		shapes = { decor = "Kingdom" }, -- двор замка обставлен своими моделями «Kingdom_Что» (HDModels.Decor)
	},

	-- Дети Полуночи: замок-лаборатория из тёмного камня, фиолетовые кровли, зелёный свет колб
	Midnight = {
		palette = {
			stone = rgb(84, 80, 92),
			stoneLight = rgb(110, 104, 118),
			stoneDark = rgb(52, 48, 60),
			stoneWarm = rgb(96, 88, 96),
			mortar = rgb(36, 32, 42),
			moss = rgb(70, 96, 60),
			roof = rgb(76, 50, 104),
			roofDark = rgb(46, 30, 66),
			wood = rgb(84, 64, 56),
			woodLight = rgb(116, 94, 80),
			woodDark = rgb(50, 38, 36),
			iron = rgb(58, 56, 62),
			steel = rgb(190, 120, 70),
			steelDark = rgb(130, 82, 52),
			gold = rgb(236, 140, 40),
			brass = rgb(170, 110, 60),
			cloth = rgb(130, 120, 110),
			clothDark = rgb(56, 52, 60),
			plaster = rgb(220, 214, 196),
			skin = rgb(140, 170, 128),
			hair = rgb(30, 28, 34),
			glow = rgb(140, 255, 120),
			fire = rgb(120, 240, 90),
		},
		materials = {
			Stone = M.Cobblestone,
			Brick = M.Slate,
			RoofTiles = M.Slate,
			Shingles = M.Slate,
			Pavement = Mat.Basalt,
			Rock = Mat.Basalt,
		},
		units = RaceMidnight.builders,
		-- двор обставлен моделями «Midnight_Что», огни зелёные; decorLamp — где у фонарного столба висит фонарь (x, y)
		shapes = { decor = "Midnight", decorLight = rgb(150, 255, 130), decorLamp = { -1.7, 4.9 } },
	},

	-- Орден Нефритового Лотоса: светлый камень и красный лак храма, нефритовая черепица, золото, бронза роботов
	Temple = {
		palette = {
			stone = rgb(198, 180, 150),
			stoneLight = rgb(224, 210, 182),
			stoneDark = rgb(110, 104, 98),
			stoneWarm = rgb(206, 182, 146),
			mortar = rgb(120, 110, 100),
			moss = rgb(80, 120, 70),
			roof = rgb(36, 112, 96),
			roofDark = rgb(24, 80, 70),
			wood = rgb(150, 50, 40),
			woodLight = rgb(186, 74, 56),
			woodDark = rgb(100, 34, 30),
			iron = rgb(70, 64, 60),
			steel = rgb(196, 146, 74),
			steelDark = rgb(140, 100, 52),
			gold = rgb(244, 196, 72),
			brass = rgb(214, 160, 70),
			cloth = rgb(232, 142, 40),
			clothDark = rgb(120, 34, 30),
			plaster = rgb(236, 226, 204),
			skin = rgb(192, 142, 72),
			hair = rgb(40, 36, 34),
			glow = rgb(120, 255, 190),
			fire = rgb(255, 200, 90),
		},
		materials = {
			Stone = Mat.Plaster,
			Brick = Mat.Limestone,
			Pavement = M.Marble,
			RoofTiles = Mat.RoofTiles,
			Shingles = Mat.RoofTiles,
		},
		units = RaceTemple.builders,
		-- двор обставлен моделями «Temple_Что»; огонь фонаря горит внутри каменного столба
		shapes = { decor = "Temple", decorLamp = { 0, 5.6 } },
	},

	-- Вольное Братство: просоленное корабельное дерево, песок, латунь, яркие паруса
	Pirates = {
		palette = {
			stone = rgb(140, 104, 70),
			stoneLight = rgb(176, 138, 96),
			stoneDark = rgb(92, 68, 48),
			stoneWarm = rgb(156, 116, 76),
			mortar = rgb(70, 52, 38),
			moss = rgb(90, 120, 80),
			roof = rgb(150, 60, 44),
			roofDark = rgb(100, 40, 32),
			wood = rgb(138, 96, 60),
			woodLight = rgb(176, 132, 86),
			woodDark = rgb(84, 58, 38),
			iron = rgb(56, 56, 60),
			steel = rgb(196, 200, 206),
			steelDark = rgb(120, 124, 132),
			gold = rgb(250, 204, 64),
			brass = rgb(200, 156, 70),
			cloth = rgb(236, 226, 200),
			clothDark = rgb(60, 70, 96),
			plaster = rgb(230, 220, 196),
			skin = rgb(214, 162, 116),
			hair = rgb(60, 40, 28),
			glow = rgb(255, 214, 130),
			fire = rgb(255, 160, 60),
		},
		materials = {
			Stone = M.WoodPlanks,
			Brick = M.Wood,
			Limestone = M.WoodPlanks,
			Pavement = Mat.Sand,
			Rock = M.Wood,
		},
		units = RacePirates.builders,
		-- двор обставлен моделями «Pirates_Что»; фонарь висит на перекладине столба
		shapes = { decor = "Pirates", decorLamp = { 1.55, 4.6 } },
	},

	-- Лесной народ: стены из коры и живого дерева, кровли из листвы, бронза и зелень
	Sylvan = {
		palette = {
			stone = rgb(112, 92, 66),
			stoneLight = rgb(140, 118, 84),
			stoneDark = rgb(78, 62, 44),
			stoneWarm = rgb(126, 104, 70),
			mortar = rgb(64, 84, 46),
			moss = rgb(70, 128, 54),
			roof = rgb(58, 112, 52),
			roofDark = rgb(40, 84, 40),
			wood = rgb(110, 82, 52),
			woodLight = rgb(150, 118, 78),
			woodDark = rgb(70, 50, 32),
			iron = rgb(92, 76, 50),
			steel = rgb(186, 150, 84),
			steelDark = rgb(132, 104, 60),
			gold = rgb(222, 196, 96),
			brass = rgb(176, 140, 70),
			cloth = rgb(176, 190, 140),
			clothDark = rgb(70, 86, 58),
			plaster = rgb(198, 188, 140),
			thatch = rgb(120, 150, 70),
			skin = rgb(222, 196, 160),
			hair = rgb(196, 164, 96),
			glow = rgb(210, 255, 170),
			fire = rgb(150, 230, 110),
		},
		materials = {
			Stone = M.Wood,
			Brick = M.WoodPlanks,
			Pavement = Mat.Ground,
			Rock = M.Wood,
			Slate = Mat.Leaf,
			RoofTiles = Mat.Leaf,
			Shingles = Mat.Leaf,
			Metal = M.Metal,
		},
	},

	-- Подгорные кланы: тёмный базальт, медь и латунь, сланцевые кровли, жар кузниц
	Deepforge = {
		palette = {
			stone = rgb(92, 88, 90),
			stoneLight = rgb(124, 116, 110),
			stoneDark = rgb(60, 56, 60),
			stoneWarm = rgb(110, 96, 86),
			mortar = rgb(48, 44, 46),
			moss = rgb(96, 88, 70),
			roof = rgb(70, 72, 84),
			roofDark = rgb(46, 48, 58),
			wood = rgb(104, 70, 46),
			woodLight = rgb(140, 98, 62),
			woodDark = rgb(64, 42, 30),
			iron = rgb(62, 58, 58),
			steel = rgb(196, 122, 74),
			steelDark = rgb(138, 84, 52),
			gold = rgb(232, 180, 70),
			brass = rgb(190, 140, 60),
			cloth = rgb(150, 120, 96),
			clothDark = rgb(76, 60, 52),
			plaster = rgb(150, 136, 120),
			skin = rgb(222, 166, 128),
			hair = rgb(168, 84, 40),
			glow = rgb(255, 176, 90),
			fire = rgb(255, 120, 40),
		},
		materials = {
			Stone = Mat.Basalt,
			Brick = Mat.Basalt,
			Limestone = Mat.Basalt,
			RoofTiles = M.Slate,
			Shingles = M.Slate,
			Pavement = M.Slate,
		},
	},

	-- Костяной легион: чёрный камень, кость, ржавое железо, зелёные призрачные огни
	Bone = {
		palette = {
			stone = rgb(70, 66, 78),
			stoneLight = rgb(98, 92, 106),
			stoneDark = rgb(42, 40, 50),
			stoneWarm = rgb(84, 76, 86),
			mortar = rgb(30, 28, 36),
			moss = rgb(60, 82, 60),
			roof = rgb(58, 44, 70),
			roofDark = rgb(36, 28, 46),
			wood = rgb(78, 66, 60),
			woodLight = rgb(110, 98, 88),
			woodDark = rgb(46, 40, 38),
			iron = rgb(64, 58, 56),
			steel = rgb(140, 136, 128),
			steelDark = rgb(90, 84, 80),
			gold = rgb(160, 200, 120),
			brass = rgb(120, 110, 84),
			cloth = rgb(110, 100, 104),
			clothDark = rgb(50, 46, 54),
			plaster = rgb(214, 206, 182),
			skin = rgb(226, 218, 196),
			hair = rgb(60, 56, 60),
			glow = rgb(150, 255, 150),
			fire = rgb(90, 230, 120),
		},
		materials = {
			Stone = M.Slate,
			Brick = M.Slate,
			Limestone = M.Slate,
			Pavement = M.Slate,
			RoofTiles = M.Slate,
			Shingles = M.Slate,
			Metal = M.CorrodedMetal,
		},
	},

	-- Клыкастая орда: тёмные брёвна частокола, шкуры, кость, ржавое железо, красная охра
	Tusk = {
		palette = {
			stone = rgb(96, 74, 54),
			stoneLight = rgb(122, 96, 70),
			stoneDark = rgb(64, 48, 36),
			stoneWarm = rgb(110, 82, 58),
			mortar = rgb(50, 40, 32),
			moss = rgb(88, 96, 50),
			roof = rgb(140, 110, 70),
			roofDark = rgb(96, 74, 48),
			wood = rgb(98, 70, 46),
			woodLight = rgb(130, 98, 64),
			woodDark = rgb(60, 42, 28),
			iron = rgb(70, 60, 54),
			steel = rgb(130, 120, 110),
			steelDark = rgb(90, 82, 76),
			gold = rgb(220, 210, 180),
			brass = rgb(150, 70, 50),
			cloth = rgb(150, 120, 86),
			clothDark = rgb(90, 66, 46),
			plaster = rgb(200, 186, 150),
			skin = rgb(118, 150, 82),
			hair = rgb(40, 34, 30),
			glow = rgb(255, 190, 110),
			fire = rgb(255, 140, 50),
		},
		materials = {
			Stone = M.Wood,
			Brick = M.Wood,
			Limestone = M.Wood,
			Rock = M.Wood,
			RoofTiles = Mat.Leather,
			Shingles = Mat.Leather,
			Pavement = Mat.Mud,
			Metal = M.CorrodedMetal,
		},
	},

	-- Чешуйчатые племена: песчаник храмов, нефрит, бирюза и золото солнца
	Scaled = {
		palette = {
			stone = rgb(196, 170, 120),
			stoneLight = rgb(222, 200, 150),
			stoneDark = rgb(150, 126, 86),
			stoneWarm = rgb(206, 172, 116),
			mortar = rgb(120, 100, 70),
			moss = rgb(60, 130, 80),
			roof = rgb(40, 140, 120),
			roofDark = rgb(28, 100, 90),
			wood = rgb(120, 86, 52),
			woodLight = rgb(160, 120, 76),
			woodDark = rgb(80, 56, 34),
			iron = rgb(60, 110, 96),
			steel = rgb(70, 170, 150),
			steelDark = rgb(40, 120, 106),
			gold = rgb(240, 196, 70),
			brass = rgb(214, 160, 60),
			cloth = rgb(220, 196, 140),
			clothDark = rgb(150, 70, 50),
			plaster = rgb(230, 214, 170),
			skin = rgb(90, 150, 110),
			hair = rgb(200, 80, 50),
			glow = rgb(255, 230, 140),
			fire = rgb(255, 190, 70),
		},
		materials = {
			Stone = Mat.Limestone,
			Brick = Mat.Limestone,
			Pavement = Mat.Limestone,
			Rock = Mat.Limestone,
			RoofTiles = M.Marble,
			Shingles = M.Marble,
		},
	},
}

for _, source in ipairs({ RaceShapes, RaceUnits, RaceBuildings, { Midnight = RaceMidnight.shapes, Temple = RaceTemple.shapes, Pirates = RacePirates.shapes } }) do
	for id, shapes in pairs(source) do
		local style = RaceStyles.List[id]
		if type(shapes) == "table" and style then
			style.shapes = style.shapes or {}
			for key, fn in pairs(shapes) do
				style.shapes[key] = fn
			end
		end
	end
end

-- Модели юнитов рас (модуль на расу, рядом с Units)

function RaceStyles.get(id)
	return RaceStyles.List[id] or RaceStyles.List.Kingdom
end

return RaceStyles
