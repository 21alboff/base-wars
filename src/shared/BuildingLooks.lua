-- ModuleScript "BuildingLooks" -> ReplicatedStorage.Shared
-- Облики зданий своей базы: у каждого дома двора обычный вид и дополнительные варианты фасада и интерьера.
-- Их меняют у стола архитектора в главной башне (Server.HomeBase.Architect, Client.ArchitectUI) или покупают в лавке.
-- Рисует их клиент (LookDraw), на силу в бою они не влияют. Без обращений к Roblox: tests/looks.luau.
--
-- Что хранится в профиле: куплено — shop.owned[id] = true, стоит сейчас — base.buildings[id] = true.
-- id варианта: "facade_Kingdom_Tavern" или "interior_Kingdom_Tavern".

local Looks = {}

Looks.PARTS = { "facade", "interior" }

-- Здания двора по порядку, в котором их листает редактор. room — внутри есть комната
Looks.Buildings = {
	Kingdom = {
		{ id = "Citadel", name = "Цитадель", room = true },
		{ id = "Barracks", name = "Казарма", room = true },
		{ id = "Tavern", name = "Харчевня", room = true },
		{ id = "Chapel", name = "Часовня", room = true },
		{ id = "Stable", name = "Конюшня" },
		{ id = "SiegeWorkshop", name = "Осадная мастерская" },
	},
	Midnight = {
		{ id = "Citadel", name = "Цитадель", room = true },
		{ id = "Barracks", name = "Казарма", room = true },
		{ id = "Lab", name = "Лаборатория", room = true },
		{ id = "GeneratorTower", name = "Башня молний" },
		{ id = "WolfDen", name = "Логово волков" },
		{ id = "Crypt", name = "Склеп" },
	},
	Temple = {
		{ id = "Citadel", name = "Цитадель", room = true },
		{ id = "Barracks", name = "Казарма", room = true },
		{ id = "TeaHouse", name = "Чайный дом", room = true },
		{ id = "RobotWorkshop", name = "Мастерская роботов" },
		{ id = "StupaBell", name = "Колокольня" },
		{ id = "Pagoda", name = "Пагода" },
	},
	Pirates = {
		{ id = "Citadel", name = "Цитадель", room = true },
		{ id = "Barracks", name = "Казарма", room = true },
		{ id = "Tavern", name = "Харчевня", room = true },
		{ id = "Treasury", name = "Сокровищница", room = true },
		{ id = "Shipyard", name = "Верфь" },
		{ id = "Lighthouse", name = "Маяк" },
	},
}

-- Цены одни на все здания: { печати, Robux }
Looks.Price = { facade = { 300, 79 }, interior = { 200, 49 } }

-- Какие дополнительные варианты уже готовы: фасад — другая модель дома (Look_House_*, size — её габарит в стадах,
-- shift — где середина её габарита относительно середины стен: x вправо, z назад, перед в -Z;
-- parts — подвижные части отдельными моделями: габарит и at, середина части от середины стен у земли),
-- интерьер — обстановка из LookRooms. chips — три главных цвета варианта для карточки
Looks.Extra = {
	facade_Kingdom_Tavern = { name = "Охотничий дом", size = { 21.91, 28.36, 22.51 }, shift = { -0.58, -1.75 }, chips = { { 132, 88, 56 }, { 104, 118, 72 }, { 150, 146, 136 } } },
	facade_Kingdom_Citadel = { name = "Замок роз", size = { 36.85, 58.73, 35.26 }, shift = { -0.79, 0 }, chips = { { 226, 221, 210 }, { 58, 98, 156 }, { 214, 92, 120 } },
		parts = { Look_House_Kingdom_Citadel_Roses = { 30.61, 27.46, 27.62, at = { 0.37, 12.87, -0.48 } } } },
	facade_Kingdom_Barracks = { name = "Турнирный шатёр", size = { 29.72, 31.66, 23.86 }, shift = { 0.9, -0.67 }, chips = { { 46, 108, 184 }, { 240, 236, 224 }, { 92, 62, 42 } } },
	facade_Kingdom_Chapel = { name = "Библиотека с башней", size = { 21.17, 27.64, 24.2 }, shift = { 1.61, -0.9 }, chips = { { 58, 98, 156 }, { 236, 224, 200 }, { 214, 164, 62 } } },
	facade_Kingdom_Stable = { name = "Соломенная конюшня", size = { 25.14, 22.23, 18.5 }, shift = { 0, -0.75 }, chips = { { 222, 176, 92 }, { 138, 98, 62 }, { 186, 180, 168 } } },
	facade_Kingdom_SiegeWorkshop = { name = "Мастерская-мельница", size = { 24.23, 33.2, 18.92 }, shift = { -1.39, -0.74 }, chips = { { 120, 116, 68 }, { 232, 218, 186 }, { 176, 170, 150 } },
		parts = { Look_House_Kingdom_SiegeWorkshop_Sails = { 18.8, 18.8, 0.4, at = { 0, 21.2, -7.5 } } } },
	facade_Midnight_Citadel = { name = "Лунный замок", size = { 43.73, 53.66, 41.43 }, shift = { 0, -0.02 }, chips = { { 112, 92, 176 }, { 74, 62, 112 }, { 110, 230, 120 } } },
	facade_Midnight_Barracks = { name = "Ведьмина тыква", size = { 38.34, 31.82, 27.53 }, shift = { 0.06, -0.71 }, chips = { { 236, 120, 32 }, { 120, 60, 160 }, { 90, 120, 50 } } },
	facade_Midnight_Lab = { name = "Стеклянная оранжерея", size = { 23.43, 25.8, 20.79 }, shift = { 0, -0.46 }, chips = { { 120, 220, 120 }, { 84, 82, 96 }, { 170, 70, 200 } } },
	facade_Midnight_GeneratorTower = { name = "Обсерватория", size = { 16.21, 30, 18.22 }, shift = { -0.01, 0.01 }, chips = { { 196, 120, 80 }, { 104, 84, 136 }, { 180, 110, 240 } } },
	facade_Midnight_WolfDen = { name = "Волчье дерево", size = { 23.04, 23.9, 19.02 }, shift = { 0, 0.04 }, chips = { { 92, 74, 66 }, { 112, 72, 140 }, { 240, 180, 80 } } },
	facade_Midnight_Crypt = { name = "Старый мавзолей", size = { 12.08, 17.33, 12.02 }, shift = { -0.03, 5.7 }, chips = { { 150, 148, 140 }, { 96, 172, 150 }, { 70, 120, 50 } } },
	facade_Temple_Citadel = { name = "Дворец дракона", size = { 38.71, 42.61, 38.67 }, shift = { -0.01, 0 }, chips = { { 190, 46, 38 }, { 46, 150, 110 }, { 230, 176, 60 } } },
	facade_Temple_Barracks = { name = "Чёрный зал стражи", size = { 33.24, 25.79, 30.25 }, shift = { -0.05, 0.3 }, chips = { { 58, 58, 66 }, { 96, 66, 54 }, { 232, 176, 60 } } },
	facade_Temple_TeaHouse = { name = "Дом под сакурой", size = { 24.19, 27.4, 25.19 }, shift = { 0.11, -1.77 }, chips = { { 240, 150, 190 }, { 70, 70, 80 }, { 222, 176, 110 } } },
	facade_Temple_RobotWorkshop = { name = "Бамбуковая мастерская", size = { 23.44, 20.4, 19.11 }, shift = { 0.9, 0 }, chips = { { 60, 150, 110 }, { 180, 160, 80 }, { 112, 82, 58 } } },
	facade_Temple_StupaBell = { name = "Беседка с гонгом", size = { 19.73, 21.59, 19.47 }, shift = { 0, 0.01 }, chips = { { 60, 170, 130 }, { 220, 166, 60 }, { 164, 162, 154 } } },
	facade_Temple_Pagoda = { name = "Пагода золотого лотоса", size = { 17.95, 28.52, 15.17 }, shift = { 0, 5.39 }, chips = { { 48, 140, 110 }, { 176, 96, 54 }, { 236, 186, 70 } } },
	facade_Pirates_Citadel = { name = "Коралловый дворец", size = { 40.06, 49.73, 40.33 }, shift = { 0.04, -0.02 }, chips = { { 230, 140, 140 }, { 90, 190, 200 }, { 222, 196, 164 } } },
	facade_Pirates_Barracks = { name = "Хижина с тотемами", size = { 35.4, 29.99, 26.2 }, shift = { 0.01, 0.29 }, chips = { { 222, 180, 70 }, { 170, 100, 60 }, { 206, 60, 50 } } },
	facade_Pirates_Tavern = { name = "Дом под лодкой", size = { 21.42, 28.8, 23.03 }, shift = { -1.51, -2.34 }, chips = { { 74, 128, 170 }, { 186, 84, 70 }, { 170, 140, 100 } } },
	facade_Pirates_Treasury = { name = "Логово осьминога", size = { 25.2, 27.62, 20.16 }, shift = { -0.05, 0.15 }, chips = { { 150, 70, 200 }, { 92, 74, 62 }, { 240, 140, 60 } } },
	facade_Pirates_Shipyard = { name = "Верфь в костях кита", size = { 21.15, 20.97, 22.27 }, shift = { 0.22, 0.03 }, chips = { { 230, 226, 216 }, { 140, 98, 66 }, { 176, 70, 52 } } },
	facade_Pirates_Lighthouse = { name = "Полосатый маяк", size = { 17.33, 33.9, 16.5 }, shift = { 2.4, 1.57 }, chips = { { 200, 50, 44 }, { 236, 232, 222 }, { 206, 150, 70 } } },
	interior_Kingdom_Tavern = { name = "Удачливый охотник", chips = { { 132, 88, 56 }, { 70, 120, 60 }, { 226, 206, 168 } } },
	interior_Kingdom_Citadel = { name = "Королевский сад", chips = { { 86, 128, 58 }, { 236, 232, 220 }, { 42, 70, 150 } } },
	interior_Kingdom_Barracks = { name = "Турнирный лагерь", chips = { { 42, 104, 178 }, { 236, 232, 220 }, { 224, 168, 60 } } },
	interior_Kingdom_Chapel = { name = "Монастырская библиотека", chips = { { 92, 62, 42 }, { 44, 82, 142 }, { 214, 176, 90 } } },
	interior_Midnight_Citadel = { name = "Лунный бал", chips = { { 122, 72, 176 }, { 190, 196, 210 }, { 120, 220, 180 } } },
	interior_Midnight_Barracks = { name = "Тыквенная ночь", chips = { { 232, 124, 36 }, { 112, 76, 150 }, { 96, 130, 60 } } },
	interior_Midnight_Lab = { name = "Оранжерея чудовищ", chips = { { 84, 150, 60 }, { 84, 200, 230 }, { 150, 84, 190 } } },
	interior_Temple_Citadel = { name = "Зал дракона", chips = { { 46, 140, 92 }, { 226, 166, 52 }, { 190, 40, 40 } } },
	interior_Temple_Barracks = { name = "Зал тигра", chips = { { 120, 130, 110 }, { 190, 170, 110 }, { 176, 44, 40 } } },
	interior_Temple_TeaHouse = { name = "Чайный сад сакуры", chips = { { 236, 130, 176 }, { 176, 48, 44 }, { 220, 196, 140 } } },
	interior_Pirates_Citadel = { name = "Зал морского царя", chips = { { 236, 112, 120 }, { 56, 176, 190 }, { 120, 130, 220 } } },
	interior_Pirates_Barracks = { name = "Тропический лагерь", chips = { { 206, 160, 86 }, { 70, 140, 60 }, { 40, 130, 170 } } },
	interior_Pirates_Tavern = { name = "Рыбацкий причал", chips = { { 48, 140, 190 }, { 188, 130, 66 }, { 214, 70, 50 } } },
	interior_Pirates_Treasury = { name = "Затонувший корабль", chips = { { 140, 60, 190 }, { 226, 176, 60 }, { 60, 150, 160 } } },
}

function Looks.id(part, race, building)
	return part .. "_" .. tostring(race) .. "_" .. tostring(building)
end

function Looks.parse(id)
	if type(id) ~= "string" then
		return nil
	end
	local part, race, building = string.match(id, "^(%l+)_(%a+)_(%a+)$")
	if not part or not table.find(Looks.PARTS, part) or not Looks.building(race, building) then
		return nil
	end
	return part, race, building
end

function Looks.building(race, building)
	for i, b in ipairs(Looks.Buildings[race] or {}) do
		if b.id == building then
			return b, i
		end
	end
	return nil
end

-- Все нарисованные варианты по порядку зданий: { id, part, race, building, name, title, price, robux }
function Looks.list(races)
	local out = {}
	for _, part in ipairs(Looks.PARTS) do
		for _, race in ipairs(races) do
			for _, b in ipairs(Looks.Buildings[race] or {}) do
				local id = Looks.id(part, race, b.id)
				local extra = Looks.Extra[id]
				if extra then
					table.insert(out, { id = id, part = part, race = race, building = b.id, name = extra.name,
						title = b.name .. ": " .. extra.name, price = Looks.Price[part][1], robux = Looks.Price[part][2] })
				end
			end
		end
	end
	return out
end

function Looks.owns(data, id)
	return data.shop.owned[id] == true
end

-- Стоит ли сейчас дополнительный вариант id. Не купленный не показываем, даже если он записан
function Looks.isOn(data, id)
	return Looks.Extra[id] ~= nil and data.base.buildings[id] == true and Looks.owns(data, id)
end

-- Поставить вариант (on = true) или вернуть обычный. true или false и причина. Зовите внутри Profiles.update
function Looks.choose(data, id, on)
	if not Looks.parse(id) or not Looks.Extra[id] then
		return false, "Такого облика нет."
	elseif on and not Looks.owns(data, id) then
		return false, "Этот облик ещё не куплен."
	end
	data.base.buildings[id] = on and true or nil
	return true
end

return Looks
