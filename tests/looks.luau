-- Облики зданий своей базы без Studio: luau tests/looks.luau
local Economy = require("../src/shared/Economy")
local Looks = require("../src/shared/BuildingLooks")
local Products = require("../src/shared/ShopProducts")
local Races = require("../src/shared/Races")
local Schema = require("../src/shared/ProfileSchema")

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
