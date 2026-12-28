-- ModuleScript "LookRooms" -> ReplicatedStorage.Shared
-- Обстановка дополнительных интерьеров своей базы: какие предметы где стоят. Рисует клиент (LookDraw), модели ему
-- готовит Server.HomeBase.LookStock, проверяет tests/looks.luau (предметы не пересекаются, везде можно пройти).
-- Рамка комнаты как в Furnish: x вправо, z к задней стене, дверь в -Z, пол на 0.3, лицо предмета при yaw 0 к двери.

local Rooms = {}

Rooms.WALL = 0.5
Rooms.FLOOR = 0.3

-- Предмет: { ширина, высота, глубина } в стадах при s = 1. Look_* сделаны для этих комнат, остальные из HDModels.Decor
Rooms.Size = {
	Look_Hunter_Cauldron = { 4.0, 4.8, 3.6 },
	Look_Hunter_Chandelier = { 2.8, 2.6, 2.6 },
	Look_Hunter_Counter = { 5.6, 3.8, 3.1 },
	Look_Hunter_Fireplace = { 6.2, 8.4, 3.5 },
	Look_Hunter_Shelf = { 6.9, 6.6, 2.7 },
	Look_Hunter_Stool = { 2.1, 1.6, 2.0 },
	Look_Hunter_Table = { 3.57, 2.9, 3.6 },
	Look_Hunter_Wall = { 4.3, 2.6, 0.7 },
	Look_Hunter_Wood = { 4.2, 2.6, 3.2 },
	Look_Kingdom_Armillary = { 2.8, 5.6, 2.7 },
	Look_Kingdom_ArmorStand = { 4.0, 6.4, 1.9 },
	Look_Kingdom_Bookcase = { 5.8, 9, 3.0 },
	Look_Kingdom_Desk = { 5.1, 4.2, 3.2 },
	Look_Kingdom_GardenFountain = { 4.2, 6.4, 4.2 },
	Look_Kingdom_GardenThrone = { 7.8, 9, 5.0 },
	Look_Kingdom_Globe = { 4.4, 4.6, 3.6 },
	Look_Kingdom_IvyColumn = { 2.7, 11.28, 2.7 },
	Look_Kingdom_LanceRack = { 6.0, 6.6, 2.5 },
	Look_Kingdom_LanternTree = { 5.4, 7.6, 2.3 },
	Look_Kingdom_Lectern = { 5.1, 4.8, 2.0 },
	Look_Kingdom_RoseBench = { 5.0, 4.2, 3.1 },
	Look_Kingdom_RoseTree = { 2.7, 5.6, 2.7 },
	Look_Kingdom_TentBed = { 5.7, 8.2, 4.8 },
	Look_Kingdom_ToyHorse = { 5.9, 6, 2.1 },
	Look_Kingdom_Trophies = { 6.6, 6.6, 2.3 },
	Look_Midnight_Clock = { 6.47, 8.6, 2.64 },
	Look_Midnight_Flytrap = { 5.96, 6.6, 4 },
	Look_Midnight_JarShelf = { 5.57, 6.6, 1.41 },
	Look_Midnight_Mirror = { 5.58, 8, 2.51 },
	Look_Midnight_MoonCandles = { 3.35, 6.8, 2.1 },
	Look_Midnight_MoonThrone = { 5.96, 9, 4.05 },
	Look_Midnight_MushroomBed = { 4.98, 4.4, 3.05 },
	Look_Midnight_Organ = { 8.7, 11, 3.75 },
	Look_Midnight_PottingBench = { 6.46, 7.2, 3.07 },
	Look_Midnight_PumpkinBed = { 6.03, 6.6, 5.64 },
	Look_Midnight_PumpkinHearth = { 6.7, 8.4, 4.14 },
	Look_Midnight_PumpkinStack = { 3.61, 5.6, 3.24 },
	Look_Midnight_PumpkinTable = { 4.15, 3.8, 4.16 },
	Look_Midnight_Scarecrow = { 5.77, 6.8, 2.38 },
	Look_Midnight_Terrarium = { 4.29, 6, 4.4 },
	Look_Pirates_AnchorTable = { 3.59, 3.6, 3.57 },
	Look_Pirates_Aquarium = { 5.92, 7.2, 3.39 },
	Look_Pirates_BambooBunk = { 9.44, 9, 7.84 },
	Look_Pirates_BambooTable = { 5.57, 3.4, 5.46 },
	Look_Pirates_BoatCounter = { 7.07, 4.2, 4.75 },
	Look_Pirates_Clam = { 6.25, 5.2, 4.49 },
	Look_Pirates_CoralCandles = { 4.34, 6, 2.71 },
	Look_Pirates_CoralChest = { 5.2, 4.6, 3.67 },
	Look_Pirates_DiveStove = { 4.21, 6.6, 3.96 },
	Look_Pirates_Globe = { 4.73, 5.2, 4.76 },
	Look_Pirates_MapTable = { 6.02, 3.8, 4.42 },
	Look_Pirates_NetShelf = { 7.12, 7, 3.28 },
	Look_Pirates_OarRack = { 7.37, 6.4, 3.11 },
	Look_Pirates_OctoChest = { 5.35, 5, 5.05 },
	Look_Pirates_PalmTub = { 4.62, 6.6, 4.6 },
	Look_Pirates_ParrotIdol = { 3.38, 6.2, 3.37 },
	Look_Pirates_SeaThrone = { 7.37, 8.6, 4.62 },
	Look_Pirates_TikiStove = { 4.97, 7.6, 5 },
	Look_Pirates_WheelLamp = { 3.3, 3.6, 1.45 },
	Look_Temple_BambooFountain = { 5.41, 5.6, 4.83 },
	Look_Temple_DragonLamp = { 2.46, 6.6, 2.72 },
	Look_Temple_DragonThrone = { 7.33, 8.6, 4.66 },
	Look_Temple_Drum = { 5.13, 7, 4.68 },
	Look_Temple_GoTable = { 5.84, 3, 4.65 },
	Look_Temple_KoiPond = { 6.18, 3.8, 6.17 },
	Look_Temple_LotusTable = { 7.91, 2.4, 7.81 },
	Look_Temple_MoonShelf = { 6.24, 6.8, 1.66 },
	Look_Temple_Sakura = { 5.61, 6.4, 4.21 },
	Look_Temple_Screen = { 9.03, 6.2, 2.11 },
	Look_Temple_StaffRack = { 8.49, 6.4, 2.8 },
	Look_Temple_Tatami = { 5.5, 4, 5.7 },
	Look_Temple_TeaCounter = { 6.38, 7.4, 4.2 },
	Look_Temple_Tiger = { 4.96, 6.6, 7.22 },
	Look_Temple_WoodMan = { 3.21, 6.2, 4 },
	Kingdom_Candelabrum = { 1.6, 6, 1.6 },
	Kingdom_Stool = { 1.7, 1.9, 1.7 },
	Pirates_Stool = { 2.3, 2.6, 2.4 },
	Prop_Chest = { 3, 2.2, 2 },
}

-- items: { модель, x, z, yaw, масштаб, solid, y }. solid — сквозь предмет не пройти. y — низ, если не на полу.
-- lights: { x, y, z, цвет, дальность, яркость }, fires: { x, y, z, размер } — живой огонь
-- fixed: чего от обычной комнаты не убрать { x, z, ширина, глубина }: колонны, помост, стол архитектора
local FIRE, CANDLE = { 255, 150, 70 }, { 255, 200, 130 }
-- Отделка: decor — плоские детали { x, y, z, ширина, высота, глубина, цвет, материал }. Обычный ковёр комнаты при этом спрятан
local function join(...)
	local out = {}
	for _, list in ipairs({ ... }) do
		table.move(list, 1, #list, #out + 1, out)
	end
	return out
end
local function rug(x, z, w, d, color, trim, material)
	return { { x, Rooms.FLOOR + 0.05, z, w + 0.4, 0.06, d + 0.4, trim, "Fabric" }, { x, Rooms.FLOOR + 0.07, z, w, 0.06, d, color, material or "Fabric" } }
end
-- Гирлянда под потолком: шнур от x0 до x1 и n огоньков, цвета по очереди, шнур провисает к середине
local function garland(x0, x1, y, z, n, size, colors)
	local out = {}
	for i = 1, n do
		local t = (i - 0.5) / n
		local x, drop = x0 + (x1 - x0) * t, 1.1 * (1 - (2 * t - 1) ^ 2)
		table.insert(out, { x, y - drop - size / 2, z, size, size, size, colors[(i - 1) % #colors + 1], "Neon" })
		table.insert(out, { x, y - drop, z, (x1 - x0) / n + 0.05, 0.08, 0.08, { 70, 52, 40 }, "Fabric" })
	end
	return out
end
-- Мелочь на полу вокруг точки: лепестки, монеты
local function scatter(x, z, w, d, n, size, color, material)
	local out = {}
	for i = 1, n do
		local a, r = i * 2.4, math.sqrt((i - 0.3) / n)
		table.insert(out, { x + math.cos(a) * r * w / 2, Rooms.FLOOR + 0.1 + (i % 3) * 0.015, z + math.sin(a) * r * d / 2, size, 0.04, size * 0.8, color, material })
	end
	return out
end
-- Первым в items — самый заметный предмет: он же на карточке в лавке гоблина (Rooms.showpiece)
Rooms.List = {
	-- «Удачливый охотник»: та же харчевня, обставленная как охотничий дом
	Kingdom_Tavern = {
		size = { 13.6, 8.6, 12.6 },
		items = {
			{ "Look_Hunter_Fireplace", 0, 4.15, 0, 0.86, true },
			{ "Look_Hunter_Shelf", -5.3, 3.45, 270, 0.6, true },
			{ "Look_Hunter_Counter", -5.0, -0.8, 270, 0.72, true },
			{ "Look_Hunter_Wood", -4.95, -4.15, 270, 0.7, true },
			{ "Look_Hunter_Cauldron", 4.55, 3.95, 90, 0.76, true },
			{ "Look_Hunter_Wall", 5.95, 0, 90, 0.95, false, 4.5 },
			{ "Look_Hunter_Table", 3.45, -1.5, 20, 1, true },
			{ "Look_Hunter_Stool", 1.55, 0.2, 50, 0.85 },
			{ "Look_Hunter_Stool", 5.1, 0.45, 160, 0.85 },
			{ "Look_Hunter_Stool", 1.7, -3.35, 290, 0.85 },
			{ "Look_Hunter_Stool", 5.1, -3.5, 20, 0.85 },
			{ "Look_Hunter_Chandelier", 0, -0.6, 0, 0.95, false, 5.9 },
		},
		lights = { { 0, 2.2, 2.4, FIRE, 15, 1.5 }, { 0, 6.6, -0.6, CANDLE, 16, 1.1 } },
		fires = { { 0, 1.15, 3.35, 1.7 }, { 4.55, 0.5, 3.95, 0.9 } },
	},
	-- «Королевский сад»: трон из живых корней, фонтан, фонарные деревья, плющ на колоннах
	Kingdom_Citadel = {
		size = { 23.8, 14, 19.5 },
		items = {
			{ "Look_Kingdom_GardenThrone", 0, 7.05, 0, 0.85, true, 1.5 },
			{ "Look_Kingdom_RoseTree", -4.0, 6.7, 0, 0.72, true, 0.9 },
			{ "Look_Kingdom_RoseTree", 4.0, 6.7, 0, 0.72, true, 0.9 },
			{ "Look_Kingdom_LanternTree", -9.1, 7.9, 0, 0.8, true },
			{ "Look_Kingdom_LanternTree", 9.1, 7.9, 0, 0.8, true },
			{ "Look_Kingdom_RoseBench", -9.95, -7.0, 270, 0.85, true },
			{ "Look_Kingdom_RoseBench", 9.95, -7.0, 90, 0.85, true },
			{ "Look_Kingdom_GardenFountain", 9.4, -0.5, 90, 0.82, true },
			{ "Look_Kingdom_IvyColumn", -7.8, -4, 0, 1, false, 0.4 },
			{ "Look_Kingdom_IvyColumn", 7.8, -4, 90, 1, false, 0.4 },
			{ "Look_Kingdom_IvyColumn", -7.8, 3, 180, 1, false, 0.4 },
			{ "Look_Kingdom_IvyColumn", 7.8, 3, 270, 1, false, 0.4 },
		},
		lights = { { -8.9, 6, 6.4, CANDLE, 14, 1.1 }, { 8.9, 6, 6.4, CANDLE, 14, 1.1 }, { 0, 8, 2, { 255, 236, 200 }, 20, 0.7 } },
		fixed = { { -7.8, -4, 2.2, 2.2 }, { 7.8, -4, 2.2, 2.2 }, { -7.8, 3, 2.2, 2.2 }, { 7.8, 3, 2.2, 2.2 }, { -10, -0.5, 2.8, 4.8 } },
	},
	-- «Турнирный лагерь»: койки под шатрами, деревянный конь, кубки
	Kingdom_Barracks = {
		size = { 23.2, 11, 17.2 },
		items = {
			{ "Look_Kingdom_TentBed", -8.8, -0.7, 270, 0.92, true },
			{ "Look_Kingdom_TentBed", -8.8, 5.1, 270, 0.92, true },
			{ "Look_Kingdom_TentBed", 8.8, -0.7, 90, 0.92, true },
			{ "Look_Kingdom_TentBed", 8.8, 5.1, 90, 0.92, true },
			{ "Look_Kingdom_Trophies", 0, 7.0, 0, 1, true },
			{ "Look_Kingdom_ToyHorse", 0.3, -0.6, 8, 0.85, true },
			{ "Look_Kingdom_ArmorStand", -4.9, -7.2, 180, 0.85, true },
			{ "Look_Kingdom_ArmorStand", 4.9, -7.2, 180, 0.85, true },
			{ "Look_Kingdom_LanceRack", -10.1, -5.75, 270, 0.7, true },
			{ "Look_Kingdom_LanceRack", 10.1, -5.75, 90, 0.7, true },
			{ "Prop_Chest", -4.9, 7.1, 0, 0.9, true },
			{ "Prop_Chest", 4.9, 7.1, 0, 0.9, true },
		},
		lights = { { 0, 7.5, 3.5, CANDLE, 20, 1.2 }, { 0, 7.5, -4, CANDLE, 18, 0.9 } },
	},
	-- «Монастырская библиотека»: книжные шкафы между окнами, орёл с книгой, стол писца
	Kingdom_Chapel = {
		size = { 11.2, 10.5, 17.6 },
		items = {
			{ "Look_Kingdom_Lectern", 0, 6.3, 0, 0.95, true, 0.9 },
			{ "Look_Kingdom_Armillary", 3.8, 6.8, 0, 0.9, true, 0.9 },
			{ "Kingdom_Candelabrum", -3.9, 6.9, 0, 1, true, 0.9 },
			{ "Look_Kingdom_Bookcase", -4.25, 2.65, 270, 0.56, true },
			{ "Look_Kingdom_Bookcase", 4.25, 2.65, 90, 0.56, true },
			{ "Look_Kingdom_Bookcase", 4.25, -3.1, 90, 0.56, true },
			{ "Look_Kingdom_Desk", -3.8, -1.7, 270, 0.78, true },
			{ "Kingdom_Stool", -1.9, -1.7, 30, 0.8 },
			{ "Look_Kingdom_Globe", -3.45, -6.2, 330, 0.62, true },
		},
		lights = { { -3.9, 7, 6.2, CANDLE, 13, 1.1 }, { 0, 7.5, 0, CANDLE, 16, 0.8 }, { -3, 4.6, -1.7, CANDLE, 8, 0.7 } },
	},
	-- У Полуночи экспозиция высокая (LightProfiles): лампы ярче 0,5 выжигают светлые вещи до белого
	-- «Лунный бал»: трон с полумесяцем, орган, напольные часы и зеркало
	Midnight_Citadel = {
		size = { 16.7, 14, 16 },
		items = {
			{ "Look_Midnight_MoonThrone", 0, 5.2, 0, 0.85, true, 0.9 },
			{ "Look_Midnight_Organ", 6.4, -1.9, 90, 0.75, true },
			{ "Look_Midnight_Clock", 5.2, 6.5, 0, 0.72, true, 0.9 },
			{ "Look_Midnight_Mirror", -5.2, 6.5, 0, 0.8, true, 0.9 },
			{ "Look_Midnight_MoonCandles", -6.3, -5.9, 180, 0.8, true },
			{ "Look_Midnight_MoonCandles", 6.3, -6.6, 180, 0.8, true },
		},
		decor = join(rug(0, -2.6, 2.8, 9, { 66, 40, 104 }, { 176, 182, 200 }),
			garland(-7.4, 7.4, 11.4, -4, 9, 0.24, { { 214, 220, 255 }, { 178, 140, 255 } }),
			garland(-7.4, 7.4, 11.4, 1, 9, 0.24, { { 178, 140, 255 }, { 214, 220, 255 } })),
		lights = { { -5, 6, 4.8, { 140, 255, 190 }, 12, 0.35 }, { 5, 6.5, 4.8, { 140, 255, 190 }, 12, 0.3 }, { 4.4, 5, -1.9, { 186, 130, 255 }, 11, 0.4 } },
		fixed = { { -6.4, -1.9, 2.8, 4.8 } },
	},
	-- «Тыквенная ночь»: кровати в тыквах, очаг с клыками, пугало
	Midnight_Barracks = {
		size = { 25, 11, 19 },
		items = {
			{ "Look_Midnight_PumpkinBed", 9.45, -1.7, 90, 0.85, true },
			{ "Look_Midnight_PumpkinBed", -9.45, -1.7, 270, 0.85, true },
			{ "Look_Midnight_PumpkinBed", 9.45, 3.7, 90, 0.85, true },
			{ "Look_Midnight_PumpkinBed", -9.45, 3.7, 270, 0.85, true },
			{ "Look_Midnight_PumpkinHearth", 0, 6.95, 0, 0.95, true },
			{ "Look_Midnight_PumpkinTable", 0, -0.6, 15, 0.95, true },
			{ "Look_Midnight_PumpkinStack", -10.3, 7.6, 0, 0.8, true },
			{ "Look_Midnight_PumpkinStack", 10.3, 7.6, 0, 0.8, true },
			{ "Look_Midnight_Scarecrow", -8.6, -7.4, 180, 0.85, true },
			{ "Look_Midnight_PumpkinStack", 9.2, -7.1, 200, 0.85, true },
		},
		decor = join(rug(0, -1.6, 6, 10, { 74, 48, 108 }, { 222, 120, 40 }),
			garland(-11.4, 11.4, 9.6, -4.5, 13, 0.35, { { 255, 140, 40 }, { 170, 100, 230 }, { 130, 220, 90 } }),
			garland(-11.4, 11.4, 9.6, 2, 13, 0.35, { { 130, 220, 90 }, { 255, 140, 40 }, { 170, 100, 230 } })),
		lights = { { -8, 4, 6.5, { 255, 156, 60 }, 13, 0.5 }, { 8, 4, 6.5, { 255, 156, 60 }, 13, 0.5 }, { 9, 3.5, -5.2, { 255, 156, 60 }, 11, 0.4 } },
		fires = { { 0, 1.1, 5.6, 2 } },
	},
	-- «Оранжерея чудовищ»: зубастый цветок, грядки со светящимися грибами, склянки
	Midnight_Lab = {
		size = { 15.4, 8.6, 14.4 },
		items = {
			{ "Look_Midnight_Flytrap", 0, 4.7, 0, 0.95, true },
			{ "Look_Midnight_PottingBench", -5.95, 2.4, 270, 0.8, true },
			{ "Look_Midnight_JarShelf", 6.55, 3.5, 90, 0.85, true },
			{ "Look_Midnight_MushroomBed", -5.85, -3.8, 270, 0.85, true },
			{ "Look_Midnight_MushroomBed", 5.85, -1.0, 90, 0.8, true },
			{ "Look_Midnight_Terrarium", 5.4, -4.9, 0, 0.72, true },
		},
		decor = join(rug(0, -1.8, 4.4, 8.6, { 70, 104, 52 }, { 96, 70, 46 }, "Grass"),
			garland(-6.8, 6.8, 8, -3.4, 9, 0.28, { { 120, 255, 170 }, { 90, 200, 255 } })),
		lights = { { -4.4, 3.6, -3.8, { 90, 220, 255 }, 11, 0.5 }, { 4.4, 3.6, -1, { 190, 120, 255 }, 11, 0.5 }, { 0, 7, 1.5, { 140, 255, 190 }, 13, 0.3 } },
	},
	-- «Зал дракона»: нефритовый трон с драконами, пруд с карпами, барабан
	Temple_Citadel = {
		size = { 19.2, 14, 18.9 },
		items = {
			{ "Look_Temple_DragonThrone", 0, 5.6, 0, 0.9, true, 0.9 },
			{ "Look_Temple_KoiPond", 6.4, -1.5, 90, 0.85, true },
			{ "Look_Temple_Drum", 7.25, 7.0, 0, 0.66, true, 0.9 },
			{ "Look_Temple_Sakura", -7.1, 7.0, 0, 0.68, true, 0.9 },
			{ "Look_Temple_DragonLamp", -4.35, 5.6, 0, 0.85, true, 0.9 },
			{ "Look_Temple_DragonLamp", 4.35, 5.6, 0, 0.85, true, 0.9 },
			{ "Look_Temple_BambooFountain", -7.2, -5.7, 180, 0.68, true },
			{ "Look_Temple_DragonLamp", 7.6, -6.7, 180, 0.95, true },
		},
		decor = join(rug(0, -2.4, 2.8, 9.4, { 158, 34, 34 }, { 214, 166, 70 }),
			garland(-8.8, 8.8, 11.6, -4.5, 9, 0.49, { { 255, 96, 64 } }), garland(-8.8, 8.8, 11.6, 0.5, 9, 0.49, { { 255, 96, 64 } })),
		lights = { { -4.5, 5.6, 4.4, { 255, 120, 70 }, 14, 1.1 }, { 4.5, 5.6, 4.4, { 255, 120, 70 }, 14, 1.1 }, { 7.4, 5, -5.2, { 255, 120, 70 }, 11, 0.9 }, { 0, 9, -1, { 255, 236, 200 }, 20, 0.7 } },
		fixed = { { -7.6, -1.4, 2.8, 4.8 } },
	},
	-- «Зал тигра»: каменный тигр, татами, стол для го, деревянные манекены
	Temple_Barracks = {
		size = { 25, 11, 19 },
		items = {
			{ "Look_Temple_Tiger", 0, 5.75, 0, 0.85, true },
			{ "Look_Temple_Tatami", -9.35, 1.2, 270, 0.9, true },
			{ "Look_Temple_Tatami", -9.35, 6.35, 270, 0.9, true },
			{ "Look_Temple_Tatami", 9.35, 1.2, 90, 0.9, true },
			{ "Look_Temple_Tatami", 9.35, 6.35, 90, 0.9, true },
			{ "Look_Temple_GoTable", 0, -1.4, 0, 0.8, true },
			{ "Look_Temple_StaffRack", 8.2, -7.8, 180, 0.72, true },
			{ "Look_Temple_WoodMan", -10.2, -6.8, 180, 0.9, true },
			{ "Look_Temple_WoodMan", -5.0, -6.9, 180, 0.9, true },
			{ "Look_Temple_DragonLamp", -4.7, 7.6, 0, 0.95, true },
			{ "Look_Temple_DragonLamp", 4.7, 7.6, 0, 0.95, true },
		},
		decor = join(rug(0, -3.0, 11, 7.6, { 204, 188, 136 }, { 44, 96, 72 }), { { 0, 0.42, -3.0, 0.14, 0.04, 7.6, { 44, 96, 72 }, "Fabric" }, { 0, 0.42, -3.0, 11, 0.04, 0.14, { 44, 96, 72 }, "Fabric" } },
			garland(-11.4, 11.4, 9.4, -3, 9, 0.39, { { 255, 196, 120 } })),
		lights = { { -4.7, 5, 6.2, { 255, 196, 120 }, 15, 1.2 }, { 4.7, 5, 6.2, { 255, 196, 120 }, 15, 1.2 }, { 0, 8, -3, { 255, 196, 120 }, 20, 0.9 } },
	},
	-- «Чайный сад сакуры»: цветущее дерево, прилавок с фонарями, столик с подушками-лотосами
	Temple_TeaHouse = {
		size = { 15.4, 8.6, 14.4 },
		items = {
			{ "Look_Temple_Sakura", -5.2, -4.1, 270, 0.85, true },
			{ "Look_Temple_TeaCounter", 3.6, 4.5, 0, 0.9, true },
			{ "Look_Temple_MoonShelf", -3.7, 5.95, 0, 0.85, true },
			{ "Look_Temple_LotusTable", 0.2, -0.7, 45, 0.6 },
			{ "Look_Temple_Screen", 6.45, -2.6, 90, 0.62, true },
		},
		decor = join(rug(0.2, -0.8, 10.4, 8.4, { 206, 190, 140 }, { 176, 60, 64 }), { { 0.2, 0.42, -0.8, 0.12, 0.04, 8.4, { 120, 92, 60 }, "Fabric" } },
			scatter(-4.2, -3.6, 5.6, 5.4, 22, 0.3, { 240, 142, 184 }, "SmoothPlastic"),
			garland(-7, 7, 8, -3.2, 8, 0.32, { { 255, 160, 190 }, { 255, 226, 190 } })),
		lights = { { 1.4, 5, 2.4, { 255, 170, 170 }, 12, 1 }, { 5.8, 5, 2.4, { 255, 170, 170 }, 12, 1 }, { -4, 6.6, -2, { 255, 196, 120 }, 14, 0.9 } },
	},
	-- «Зал морского царя»: трон-раковина, жемчужница, аквариум
	Pirates_Citadel = {
		size = { 20.8, 14, 18.4 },
		items = {
			{ "Look_Pirates_SeaThrone", 0, 5.4, 0, 0.9, true, 0.9 },
			{ "Look_Pirates_Clam", 7.85, -1.4, 90, 0.9, true },
			{ "Look_Pirates_CoralCandles", -5.5, 5.9, 0, 0.9, true, 0.9 },
			{ "Look_Pirates_CoralCandles", 5.5, 5.9, 0, 0.9, true, 0.9 },
			{ "Look_Pirates_Aquarium", -7.1, -7.1, 180, 0.8, true },
			{ "Look_Pirates_Globe", 7.7, -6.6, 200, 0.72, true },
		},
		decor = join(rug(0, -2.6, 2.8, 9.4, { 28, 120, 138 }, { 230, 196, 130 }),
			garland(-9.4, 9.4, 11.4, -4.2, 11, 0.29, { { 130, 230, 240 }, { 236, 240, 255 } }), garland(-9.4, 9.4, 11.4, 0.8, 11, 0.29, { { 236, 240, 255 }, { 130, 230, 240 } })),
		lights = { { -5.5, 6.4, 4.6, CANDLE, 14, 1.1 }, { 5.5, 6.4, 4.6, CANDLE, 14, 1.1 }, { 6, 3, -1.4, { 190, 200, 255 }, 12, 1.2 }, { -7, 4, -4.8, { 110, 214, 230 }, 12, 1.1 } },
		fixed = { { -8.3, -1.6, 2.8, 4.8 } },
	},
	-- «Тропический лагерь»: бамбуковые койки с гамаками, печь-тотем, пальмы и вёсла
	Pirates_Barracks = {
		size = { 25, 10.5, 19 },
		items = {
			{ "Look_Pirates_BambooBunk", -9.2, 5.5, 270, 0.7, true },
			{ "Look_Pirates_BambooBunk", -9.2, -1.4, 270, 0.7, true },
			{ "Look_Pirates_BambooBunk", 9.2, 5.5, 90, 0.7, true },
			{ "Look_Pirates_BambooBunk", 9.2, -1.4, 90, 0.7, true },
			{ "Look_Pirates_TikiStove", 0, 6.5, 0, 0.95, true },
			{ "Look_Pirates_BambooTable", 0, -0.8, 10, 0.75, true },
			{ "Look_Pirates_PalmTub", -4.7, 7.2, 0, 0.72, true },
			{ "Look_Pirates_PalmTub", 4.7, 7.2, 90, 0.72, true },
			{ "Look_Pirates_OarRack", 7.9, -7.7, 180, 0.75, true },
			{ "Look_Pirates_PalmTub", -9.8, -7.0, 0, 0.78, true },
		},
		decor = join(rug(0, -1.8, 9, 11, { 226, 200, 140 }, { 196, 158, 92 }, "Sand"),
			garland(-11.4, 11.4, 9.4, -4.6, 13, 0.29, { { 255, 214, 110 }, { 90, 210, 220 }, { 255, 120, 90 } })),
		lights = { { 0, 7.4, 2, { 255, 236, 200 }, 20, 1 }, { -8, 7, -5, { 255, 196, 120 }, 16, 0.8 }, { 8, 7, -5, { 255, 196, 120 }, 16, 0.8 } },
		fires = { { 0, 2.25, 5.65, 1.3 } },
	},
	-- «Рыбацкий причал»: прилавок-лодка, печь из водолазного шлема, люстра-штурвал
	Pirates_Tavern = {
		size = { 15.4, 9, 14.4 },
		items = {
			{ "Look_Pirates_BoatCounter", -3.3, 1.5, 0, 0.82, true },
			{ "Look_Pirates_NetShelf", -4.1, 5.4, 0, 0.75, true },
			{ "Look_Pirates_DiveStove", 4.9, 4.7, 0, 0.9, true },
			{ "Look_Pirates_AnchorTable", 4.5, -1.4, 20, 0.9, true },
			{ "Look_Pirates_AnchorTable", -4.5, -4.0, 50, 0.9, true },
			{ "Pirates_Stool", 2.2, -2.4, 60, 0.7 },
			{ "Pirates_Stool", 5.7, -3.7, 150, 0.7 },
			{ "Pirates_Stool", -2.3, -3.0, 300, 0.7 },
			{ "Pirates_Stool", -5.9, -1.8, 30, 0.7 },
			{ "Look_Pirates_WheelLamp", 0, -1, 0, 0.95, false, 5.3 },
		},
		decor = join(rug(0, -3.2, 3, 5.4, { 40, 108, 150 }, { 232, 226, 206 }),
			garland(-7, 7, 8.4, -4.2, 8, 0.29, { { 255, 214, 130 } })),
		lights = { { 0, 5.6, -1.6, CANDLE, 17, 1.3 }, { 3.2, 2.4, 2.4, FIRE, 11, 1 }, { -3.3, 6, 3.6, { 110, 214, 230 }, 11, 0.6 } },
	},
	-- «Затонувший корабль»: осьминог на сундуке, золото в кораллах, идол-попугай
	Pirates_Treasury = {
		size = { 16, 9.2, 13.4 },
		items = {
			{ "Look_Pirates_OctoChest", 0, 3.4, 0, 1, true },
			{ "Look_Pirates_CoralChest", 5.9, -0.2, 90, 0.82, true },
			{ "Look_Pirates_ParrotIdol", -5.6, 4.3, 20, 0.88, true },
			{ "Look_Pirates_CoralCandles", 5.2, 4.9, 0, 0.85, true },
			{ "Look_Pirates_MapTable", -5.7, -1.0, 270, 0.74, true },
			{ "Look_Pirates_Globe", 5.7, -4.3, 200, 0.6, true },
		},
		decor = join(rug(0, -0.6, 8.6, 10, { 214, 190, 134 }, { 190, 160, 104 }, "Sand"),
			scatter(0, 1.2, 8, 7, 26, 0.34, { 244, 196, 70 }, "Metal"),
			garland(-7.2, 7.2, 8.6, -2.6, 8, 0.25, { { 120, 230, 240 } })),
		lights = { { 0, 5.6, 0.6, { 255, 200, 90 }, 13, 1.2 }, { 5.2, 5.6, 3.6, CANDLE, 11, 0.9 }, { -4, 7, -3, { 110, 214, 230 }, 16, 1 } },
	},
}

-- Чем показать облик на карточке лавки: фасад целым домом, интерьер его главным предметом, он в списке первый
function Rooms.showpiece(part, race, building)
	if part == "facade" then
		return "Look_House_" .. race .. "_" .. building
	end
	local room = Rooms.List[race .. "_" .. building]
	return room and room.items[1][1] or nil
end

-- Модели, которые нужны обликам расы
function Rooms.models(race)
	local seen, out = {}, {}
	for look, room in pairs(Rooms.List) do
		if string.match(look, "^%a+") == race then
			for _, it in ipairs(room.items) do
				if not seen[it[1]] then
					seen[it[1]] = true
					table.insert(out, it[1])
				end
			end
		end
	end
	table.sort(out)
	return out
end

return Rooms
