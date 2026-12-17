-- Способности героя-бота без Studio: luau tests/botskills.luau
local Config = require("../src/shared/Config")
local HeroLevels = require("../src/shared/HeroLevels")
local S = require("../src/shared/BotSkills").new(Config, HeroLevels)
local HC = Config.HeroClasses

local failed = 0
local function check(ok, text)
	if not ok then
		failed += 1
		print("ОШИБКА: " .. text)
	end
end

local function first(n)
	return 1
end
local function last(n)
	return n
end

for _, class in ipairs(HC.order) do
	local p = S.pick(class, 1, {}, first)
	check(p.Q == "A" and p.W == nil and p.E == nil, class .. ": на 1 уровне только первая способность")
	S.pick(class, 3, p, last)
	check(p.Q == "A" and p.W == "C", class .. ": на 3 уровне открылась вторая, первая не меняется")
	S.pick(class, 5, p, last)
	check(p.E == "C", class .. ": на 5 уровне пассивная")
	for slot, v in pairs(p) do
		check(HC[class][slot][v] ~= nil, class .. " " .. slot .. v .. ": такой вариант есть у класса")
	end
	-- применение: сначала вторая, потом первая, потом ждём перезарядку
	local ready = {}
	local slot, sk, cd = S.next(class, 5, p, ready, 0)
	check(slot == "W" and sk == HC[class].W.C and cd > 0, class .. ": сначала вторая способность")
	ready.W = cd
	slot = S.next(class, 5, p, ready, 0)
	check(slot == "Q", class .. ": потом первая")
	ready.Q = 100
	check(S.next(class, 5, p, ready, 1) == nil, class .. ": обе на перезарядке")
	check(S.next(class, 5, p, ready, cd) == "W", class .. ": вторая снова готова")
end
-- у разных классов разные способности
check(HC.mage.Q.A.name ~= HC.rogue.Q.A.name and HC.rogue.Q.A.name ~= HC.necro.Q.A.name, "у классов разные первые способности")
check(S.pick("нет", 5, {}, first).Q == nil, "неизвестный класс ничего не выбирает")

if failed == 0 then
	print("botskills: всё в порядке")
else
	print("botskills: ошибок " .. failed)
	os.exit(1)
end
