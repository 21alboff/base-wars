-- Уровни героя, мечи и ранги навыков без Studio: luau tests/herolevels.luau
local Config = require("../src/shared/Config")
local Levels = require("../src/shared/HeroLevels").new(Config)
local HC = Config.HeroClasses
local L = Config.HeroLevels

local failed = 0
local function check(ok, text)
	if not ok then
		failed += 1
		print("ОШИБКА: " .. text)
	end
end

-- Уровни по опыту: 1..10, потолок 10
check(Levels.levelFor(0) == 1, "0 опыта — 1 уровень")
check(Levels.levelFor(199) == 1, "199 опыта — 1 уровень")
check(Levels.levelFor(200) == 2, "200 опыта — 2 уровень")
check(Levels.levelFor(L.xp[#L.xp]) == 10, "последний порог — 10 уровень")
check(Levels.levelFor(10 ^ 6) == 10, "выше 10 уровня не растёт")
for i = 2, #L.xp do
	check(L.xp[i] > L.xp[i - 1], "пороги опыта растут")
end
local cur, need = Levels.progress(250)
check(cur == 50 and need == 180, "прогресс со 2 на 3 уровень: 50 из 180")
check(Levels.progress(10 ^ 6) == nil, "на 10 уровне прогресса нет")

-- Здоровье и урон растут с уровнем, некромант крепче на 20%
check(Levels.maxHp(1) == Config.Hero.hp, "здоровье на 1 уровне")
check(Levels.maxHp(10) == Config.Hero.hp + 9 * L.hpPerLevel, "здоровье на 10 уровне")
check(Levels.maxHp(1, "necro") == math.floor(Config.Hero.hp * 1.2 + 0.5), "некромант +20% здоровья")
check(Levels.swordDamage(10) > Levels.swordDamage(1), "урон меча растёт")

-- Мечи открываются на 1, 4, 7, 10 уровнях
local expect = { [1] = 1, [3] = 1, [4] = 2, [6] = 2, [7] = 3, [9] = 3, [10] = 4 }
for lv, idx in pairs(expect) do
	local _, i = Levels.sword(lv)
	check(i == idx, string.format("на %d уровне меч №%d (а не %d)", lv, idx, i))
end

-- Ранги: Q с 1 уровня, W с 3, E с 4, R с 6; на 10 уровне всё прокачано до конца
for slot, at in pairs(HC.unlock) do
	check(Levels.rank(slot, at - 1) == 0, slot .. " закрыт до " .. at .. " уровня")
	check(Levels.rank(slot, at) == 1, slot .. " открыт на " .. at .. " уровне")
	check(Levels.rank(slot, 10) == #HC.ranks[slot], slot .. " полностью прокачан на 10 уровне")
end
check(Levels.byRank({ 1, 2, 3 }, 2) == 2, "значение по рангу из таблицы")
check(Levels.byRank({ 1, 2 }, 5) == 2, "ранг выше таблицы берёт последнее")
check(Levels.byRank(7, 3) == 7, "одно число от ранга не зависит")

-- У каждого класса две активные способности и пассивная: первая из двух вариантов, вторая и пассивная из трёх
for _, id in ipairs(HC.order) do
	local c = HC[id]
	check(c.name and c.stat and c.bonus and c.color, id .. ": название, характеристика, бонус, цвет")
	for v, sk in pairs(c.R or {}) do -- ультимейт пока не у всех классов
		check(sk.name and sk.note and #sk.cooldown == #HC.ranks.R and Levels.skillCost(id, "R") == 0, id .. ".R." .. v .. ": имя, описание, перезарядка, без маны и душ")
	end
	local want = { Q = { "A", "B" }, W = { "A", "B", "C" }, E = { "A", "B", "C" } }
	for slot, vs in pairs(want) do
		check(c[slot] ~= nil, id .. ": есть " .. slot)
		for _, v in ipairs(vs) do
			local sk = c[slot] and c[slot][v]
			check(sk ~= nil, id .. " " .. slot .. v .. ": есть")
			if sk then
				check(type(sk.name) == "string" and type(sk.note) == "string", id .. " " .. slot .. v .. ": название и описание")
				if slot ~= "E" then
					check(type(sk.cooldown) == "table" and #sk.cooldown == #HC.ranks[slot], id .. " " .. slot .. v .. ": перезарядка на каждый ранг")
				end
				check(Levels.skill(id, slot, v) == sk, id .. " " .. slot .. v .. ": находится")
			end
		end
	end
end
check(HC.keys.Q and HC.keys.W and HC.keys.E == nil, "клавиши только у двух активных")

-- Карточки усилений: 7 штук за матч, три на выбор, без повторов, только подходящие
local Upgrades = require("../src/shared/HeroUpgrades").new(Config)
check(Upgrades.earned(1) == 0 and Upgrades.earned(2) == 1 and Upgrades.earned(3) == 1, "первая карточка на 2 уровне")
check(Upgrades.earned(10) == 7, "за 10 уровней 7 карточек")
-- на 2 уровне вторая способность ещё закрыта: карточек для неё нет ни у одного класса,
-- и у карточек разных способностей разные названия
do
	local bad, names = nil, {}
	for _, cls in ipairs(Config.HeroClasses.order) do
		for _ = 1, 60 do
			for _, id in ipairs(Upgrades.offer(cls, {}, { Q = "A" })) do
				if Upgrades.card(id).slot == "W" then
					bad = id
				end
			end
		end
	end
	local dup = nil
	for _, c in ipairs(Config.HeroUpgrades.cards) do
		local key = (c.class or "") .. "|" .. c.name
		if names[key] then
			dup = c.name
		end
		names[key] = true
	end
	check(bad == nil, "на 2 уровне нет карточек для закрытой второй способности (" .. tostring(bad) .. ")")
	check(dup == nil, "названия карточек не повторяются (" .. tostring(dup) .. ")")
end
for _, id in ipairs(HC.order) do
	local taken = {}
	local skills = { Q = "A", W = "C", E = "A" }
	for round = 1, 7 do
		local offer = Upgrades.offer(id, taken, skills)
		check(#offer == 3, id .. ": три карточки в раунде " .. round)
		local uniq = {}
		for _, cid in ipairs(offer) do
			local card = Upgrades.card(cid)
			check(not uniq[cid] and not table.find(taken, cid), id .. ": карточка " .. cid .. " не повторяется")
			uniq[cid] = true
			check(card.class == nil or card.class == id, id .. ": карточка своего класса")
		end
		table.insert(taken, offer[1])
	end
end
for _, cid in ipairs(Upgrades.offer("necro", {}, { Q = "B", W = "B" })) do
	check(cid ~= "necroHorde" and cid ~= "necroWall", "без скелетов и стены их карточки не выпадают")
end
for _, id in ipairs(Config.HeroClasses.order) do
	local c = Config.HeroClasses[id]
	check(c.weapon ~= nil or type(c.blade) == "string", "у класса " .. id .. " названо оружие")
end
local t = Upgrades.totals({ "powerQ", "cdW", "chargeQ", "necroHide", "necroDark", "mageWell", "mageReach" })
check(Levels.costText("mage", "Q") == "30 маны" and Levels.costText("necro", "Q") == "1 душа" and Levels.costText("necro", "W") == "2 души" and Levels.costText("rogue", "W") == nil, "цена способности словами")
check(Levels.maxResource("necro", 10, { souls = 3 }) == 13 and Levels.maxResource("rogue", 10) == 0, "запас: души с карточкой, у Лиходея нет")
check(t.power.Q == 0.25 and t.cd.W == 0.15 and t.charges.Q == 2 and t.hp == 50 and t.sword == 0.1 and t.mana == 30 and t.souls == 0 and t.reach == 6, "карточки складываются")
check(#Upgrades.split("powerQ,нет,necroHide") == 2, "неизвестные id отбрасываются")

-- У каждого класса свои карточки: общих карточек характеристик нет, а карточки способностей
-- в окне называются по способности класса
do
	local pools = {}
	for _, id in ipairs(HC.order) do
		local names = {}
		local skills = { Q = "A", W = "A", E = "A" }
		for _, cid in ipairs(Config.HeroUpgrades.cards) do
			local card = Upgrades.card(cid.id)
			if Upgrades.allowed(card, id, {}, skills) then
				names[Upgrades.title(card, HC[id], function(slot) return skills[slot] end)] = true
			end
		end
		pools[id] = names
	end
	for i, a in ipairs(HC.order) do
		for j, b in ipairs(HC.order) do
			if i < j then
				local same = nil
				for name in pairs(pools[a]) do
					if pools[b][name] then
						same = name
					end
				end
				check(same == nil, a .. " и " .. b .. ": одинаковая карточка «" .. tostring(same) .. "»")
			end
		end
	end
	for _, c in ipairs(Config.HeroUpgrades.cards) do
		check(c.class ~= nil or c.slot ~= nil, "карточка " .. c.id .. ": либо своего класса, либо карточка способности")
	end
	local mage = HC.mage
	check(Upgrades.title(Upgrades.card("powerQ"), mage, function() return "A" end) == "Мощь: " .. mage.Q.A.name, "карточка способности называется по ней")
	check(Upgrades.title(Upgrades.card("powerQ"), mage, function() return nil end) == "Мощь (Q)", "без способности остаётся общее название")
end

-- «Мощь» не предлагается для способностей без урона и силы (отчёт dot 65)
do
	local power = Upgrades.card("powerQ")
	check(not Upgrades.allowed(power, "rogue", {}, { Q = "B" }), "«Мощь» не для дымовой шашки")
	check(not Upgrades.allowed(power, "necro", {}, { Q = "A" }), "«Мощь» не для костяной стены")
	check(not Upgrades.allowed(power, "necro", {}, { Q = "B" }), "«Мощь» не для хватки мёртвых")
	check(Upgrades.allowed(power, "mage", {}, { Q = "B" }), "«Мощь» для магического щита есть")
	check(Upgrades.allowed(Upgrades.card("cdQ"), "rogue", {}, { Q = "B" }), "перезарядка для шашки есть")
end

-- Ранний опыт: волки и кабаны на первых двух ходах (решение ilias 27.12.2026)
do
	local function row(turn)
		return Levels.campXp(1, turn) .. " " .. Levels.campXp(2, turn) .. " " .. Levels.campXp(3, turn)
	end
	check(row(1) == "100 130 100" and row(2) == "100 130 100", "ходы 1 и 2: волки 100, кабаны 130, голем как был")
	check(row(3) == "50 70 100" and row(nil) == "50 70 100", "с третьего хода и вне матча опыт прежний")
end

if failed == 0 then
	print("herolevels: всё в порядке")
else
	print("herolevels: ошибок " .. failed)
	os.exit(1)
end
