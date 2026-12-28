-- Облики зданий своей базы без Studio: luau tests/looks.luau
local Economy = require("../src/shared/Economy")
local Looks = require("../src/shared/BuildingLooks")
local Products = require("../src/shared/ShopProducts")
local Races = require("../src/shared/Races")
local Schema = require("../src/shared/ProfileSchema")
local Rooms = require("../src/shared/LookRooms")
local Assets = require("../src/shared/HDAssets")

local failed = 0
local function check(ok, text)
	if not ok then
		failed += 1
		print("ОШИБКА: " .. text)
	end
end

local NOW = 1800000000
for _, race in ipairs(Races.Order) do
	local list = Looks.Buildings[race]
	check(list ~= nil and #list == 6 and list[1].id == "Citadel", "у расы шесть зданий, первой Цитадель: " .. race)
end
for id in pairs(Looks.Extra) do
	local part, race, building = Looks.parse(id)
	check(part ~= nil, "вариант с непонятным id: " .. id)
	check(part ~= "interior" or Looks.building(race, building).room, "интерьер у здания без комнаты: " .. id)
	check(Products[id] ~= nil, "нет строки в ShopProducts: " .. id)
	local show = Rooms.showpiece(part, race, building)
	check(show ~= nil and Assets[show] ~= nil, "на карточке лавки нечего показать: " .. id)
	for name, size in pairs(Looks.Extra[id].parts or {}) do
		check(Assets[name] ~= nil and #size == 3 and size.at and #size.at == 3, "у подвижной части нет модели, размера или места: " .. name)
	end
end
-- Обстановка: у каждого интерьера есть комната, предметы внутри, не стоят друг в друге, вход свободен и от двери
-- можно дойти до любого места, где хватает места стоять
local R = 1.05 -- радиус героя
for id in pairs(Looks.Extra) do
	local part, race, building = Looks.parse(id)
	if part == "interior" then
		local look = race .. "_" .. building
		local room = Rooms.List[look]
		check(room ~= nil, "нет обстановки: " .. id)
		local X, Z = room.size[1] / 2 - Rooms.WALL, room.size[3] / 2 - Rooms.WALL
		local solid = {}
		for _, f in ipairs(room.fixed or {}) do
			table.insert(solid, { f[1] - f[3] / 2, f[1] + f[3] / 2, f[2] - f[4] / 2, f[2] + f[4] / 2, "колонна или стол архитектора" })
		end
		for _, it in ipairs(room.items) do
			local size = Rooms.Size[it[1]]
			check(size ~= nil, "нет размера: " .. it[1])
			local a = math.rad(it[4])
			local c, s = math.abs(math.cos(a)), math.abs(math.sin(a))
			local w, d = (size[1] * c + size[3] * s) * it[5] / 2, (size[1] * s + size[3] * c) * it[5] / 2
			local b = { it[2] - w, it[2] + w, it[3] - d, it[3] + d, it[1] }
			local top = (it[7] or Rooms.FLOOR) + size[2] * it[5]
			check(b[1] > -X - 0.3 and b[2] < X + 0.3 and b[3] > -Z - 0.3 and b[4] < Z + 0.3 and top < room.size[2] + 0.2,
				string.format("%s: %s вылез из комнаты (%.1f..%.1f, %.1f..%.1f, верх %.1f)", look, it[1], b[1], b[2], b[3], b[4], top))
			if it[6] then
				for _, q in ipairs(solid) do
					local deep = math.min(math.min(b[2], q[2]) - math.max(b[1], q[1]), math.min(b[4], q[4]) - math.max(b[3], q[3]))
					check(deep < 0.3, string.format("%s: %s стоит в %s на %.1f", look, it[1], q[5], deep))
				end
				table.insert(solid, b)
			end
		end
		local step, free, seen, queue = 0.25, {}, {}, {}
		for i = math.ceil((-X + R) / step), math.floor((X - R) / step) do
			for j = math.ceil((-Z + R) / step), math.floor((Z - R) / step) do
				local ok = true
				for _, q in ipairs(solid) do
					local x, z = i * step, j * step
					local dx, dz = math.max(q[1] * 0.95 + q[2] * 0.05 - x, x - q[2] * 0.95 - q[1] * 0.05, 0), math.max(q[3] * 0.95 + q[4] * 0.05 - z, z - q[4] * 0.95 - q[3] * 0.05, 0)
					ok = ok and dx * dx + dz * dz >= R * R
				end
				free[i .. "," .. j] = ok and { i, j } or nil
			end
		end
		local function visit(i, j)
			local key = i .. "," .. j
			if free[key] and not seen[key] then
				seen[key] = true
				table.insert(queue, { i, j })
			end
		end
		local n = 0
		visit(0, math.ceil((-Z + R) / step))
		check(#queue == 1, look .. ": вход загорожен")
		while n < #queue do
			n += 1
			local q = queue[n]
			visit(q[1] + 1, q[2]); visit(q[1] - 1, q[2]); visit(q[1], q[2] + 1); visit(q[1], q[2] - 1)
		end
		local lost, where = 0, nil
		for key, q in pairs(free) do
			if not seen[key] then
				lost += step * step
				where = q
			end
		end
		check(lost < 1.2, string.format("%s: не пройти к %.1f кв. стада, например x %.1f z %.1f", look, lost, where and where[1] * step or 0, where and where[2] * step or 0))
		check(#queue * step * step > 12, look .. ": в комнате негде ходить")
	end
end
for _, wrong in ipairs({ "facade_Atlantis_Tavern", "roof_Kingdom_Tavern", "facade_Kingdom_Moon", "facade_Kingdom", "", 7 }) do
	check(Looks.parse(wrong) == nil, "принят неверный id: " .. tostring(wrong))
end

local id = "facade_Kingdom_Tavern"
local data = Schema.defaults()
check(not Looks.isOn(data, id), "новый игрок видит обычный облик")
check(not Looks.choose(data, id, true) and not Looks.isOn(data, id), "некупленный облик поставился")
data.base.buildings[id] = true
check(not Looks.isOn(data, id), "некупленный облик виден, если записан в профиль")
data.base.buildings[id] = nil

local view = Economy.view(data, id, NOW)
check(view.price == Looks.Price.facade[1] and not view.owned and not view.locked, "товар фасада: цена и доступность")
data.currencies.seals = view.price - 1
check(not Economy.buy(data, id, view.key, "Kingdom", NOW, view.price), "покупка без печатей")
data.currencies.seals = view.price
check(Economy.buy(data, id, view.key, "Kingdom", NOW, view.price) and data.currencies.seals == 0, "покупка за печати")
check(Looks.isOn(data, id), "купленный облик стоит сразу")
check(not Economy.buy(data, id, view.key, "Kingdom", NOW, view.price), "второй раз не продаётся")
check(Looks.choose(data, id, false) and not Looks.isOn(data, id) and Looks.owns(data, id), "обычный вернулся, купленный остался")
check(Looks.choose(data, id, true) and Looks.isOn(data, id), "купленный ставится снова")
check(not Looks.choose(data, "facade_Kingdom_Stable", true), "ещё не нарисованный облик не ставится")

local paid = "interior_Kingdom_Tavern"
check(Economy.grantPaid(data, paid, NOW) and Looks.isOn(data, paid), "покупка за Robux выдаёт интерьер")
local stones = data.trials.stones
check(Economy.grantPaid(data, paid, NOW) and data.trials.stones > stones, "оплаченный второй раз облик заменяют камни")

if failed > 0 then
	error("облики зданий: ошибок " .. failed)
end
print("облики зданий: все проверки пройдены")
