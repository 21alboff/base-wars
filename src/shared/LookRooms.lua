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
	Kingdom_Candelabrum = { 1.6, 6, 1.6 },
	Kingdom_RoundTable = { 4.4, 3.6, 4.4 },
	Kingdom_Stool = { 1.7, 1.9, 1.7 },
	Prop_Chest = { 3, 2.2, 2 },
}

-- items: { модель, x, z, yaw, масштаб, solid, y }. solid — сквозь предмет не пройти. y — низ, если не на полу.
-- lights: { x, y, z, цвет, дальность, яркость }, fires: { x, y, z, размер } — живой огонь
-- fixed: чего от обычной комнаты не убрать { x, z, ширина, глубина }: колонны, помост, стол архитектора
local FIRE, CANDLE = { 255, 150, 70 }, { 255, 200, 130 }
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
			{ "Kingdom_RoundTable", 3.45, -1.5, 20, 0.86, true },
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
