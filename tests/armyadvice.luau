-- Подсказки к прокачке армии без Studio: luau tests/armyadvice.luau
local Config = require("../src/shared/Config")
local Army = require("../src/shared/Army").new(Config)
local ArmyAdvice = require("../src/shared/ArmyAdvice")
local A = ArmyAdvice.new(Config, Army)

local failed = 0
local function check(ok, text)
	if not ok then
		failed += 1
		print("ОШИБКА: " .. text)
	end
end

-- Выборы строкой туда и обратно
local st = Army.newState(1)
st.level, st.picks = 4, { [2] = 2, [3] = 1, [4] = 2 }
local line = ArmyAdvice.packPicks(st.picks, st.level)
check(line == "212", "выборы строкой: " .. line)
local back = A.stateOf(4, line)
check(back.level == 4 and back.picks[2] == 2 and back.picks[3] == 1 and back.picks[4] == 2, "строка обратно в армию")
check(ArmyAdvice.packPicks({}, 1) == "" and A.stateOf(1, "").level == 1, "первый уровень без выборов")

-- Окно: три шкалы и под каждой карточка, которая поднимает именно её
local mine, foe = A.stateOf(5, "1332"), A.stateOf(6, "11131")
for level = 2, Army.maxLevel() do
	local v = A.view(level, mine, foe, { 1, 0.5, 0 })
	check(#v.scales == 3 and #v.options == 3, "три шкалы и три карточки, уровень " .. level)
	for i, o in ipairs(v.options) do
		local s = v.scales[i]
		check(o.scale == s.key and o.from == s.mine and o.to == s.mine + 1, "карточка поднимает свою шкалу на очко: " .. o.name)
		check(o.name and o.icon and o.text and o.facts, "карточка заполнена: уровень " .. level)
	end
end
local v = A.view(6, mine, foe, { 1, 0.5, 0 })
check(v.scales[1].mine == 1 and v.scales[1].theirs == 4 and v.scales[3].mine == 2 and v.scales[3].theirs == 1, "очки сторон")
check(v.options[3].facts == "Урон врага: 4", "прочность напротив урона врага")
check(v.options[2].facts == "Башни врага: 50%", v.options[2].facts)
check(v.focus == "Враг сильнее всего развил урон по врагам: 4", v.focus)
for picks, want in pairs({ ["13"] = "Враг развил урон по врагам и прочность: по 1", ["1122"] = "Враг развил урон по врагам и урон по зданиям: по 2",
	["123"] = "Враг развивает армию ровно", ["1233"] = "Враг сильнее всего развил прочность: 2" }) do
	local said = A.view(6, mine, A.stateOf(#picks + 1, picks)).focus
	check(said == want, picks .. ": " .. said)
end
check(A.view(2, A.stateOf(1, ""), nil).focus == "Враг ещё ничего не усилил", "в начале матча")
-- Кто впервые вышел в бой: каждый вид назван один раз за матч, при любых решениях
local function field(level, picks)
	local units = Army.wave(A.stateOf(level, string.sub(picks, 1, level - 1)), 1)
	for _, u in ipairs(units) do
		u.side, u.wave = 1, true
	end
	return units
end
for _, picks in ipairs({ "11111111", "22222222", "33333333", "12312312" }) do
	local seen, all = {}, ""
	for lv = 1, Army.maxLevel() do
		local units = field(lv, picks)
		local names = ArmyAdvice.arrived(units, 1, seen) or ""
		all ..= names .. ";"
		check((string.find(names, "гиганты", 1, true) ~= nil) == (lv == 8), picks .. ": гиганты на 8 уровне, а не на " .. lv)
		check(ArmyAdvice.arrived(units, 1, seen) == nil, picks .. ": второй раз молчим")
	end
	for _, name in ipairs({ "гиганты", "тяжёлая конница", "тяжёлая пехота", "тяжёлые стрелки" }) do
		check(select(2, string.gsub(all, name, "")) == 1, picks .. ": «" .. name .. "» один раз: " .. all)
	end
end
check(ArmyAdvice.arrived(field(8, "2222222"), 1, { Cavalry2 = true, Spear2 = true }) == "гиганты, осадные орудия и тяжёлые стрелки", "несколько сразу: самые заметные впереди")
check(ArmyAdvice.arrived(field(8, "2222222"), 2, {}) == nil, "чужие бойцы не наши")
check(ArmyAdvice.arrived({ { class = "Spear", look = 2, side = 1 } }, 1, {}) == nil, "защитники Рога не новые бойцы армии")

-- 2 на 2: чьё решение возьмут при споре
local short, long = ArmyAdvice.contest(20, 13.5)
check(short == "Спор решаете вы" and long == "Спор решаете вы: с прошлого уровня вы сдали 20, напарник 13,5", long)
check(ArmyAdvice.contest(1, 2) == "Спор решит напарник" and ArmyAdvice.contest(0, 0) == "Спор: та, что левее", "напарник сдал больше или поровну")
check(#A.view(Army.maxLevel() + 1, mine, foe).options == 0, "выше потолка карточек нет")

-- Совет отстающему в начале хода
do
	local camps = { { name = "Волчья стая", gold = 14, rec = 1 }, { name = "Кабаны", gold = 20, rec = 2 }, { name = "Тролль", gold = 60, rec = 7 } }
	local function say(o)
		local base = { level = 3, enemyLevel = 4, hp = 0.9, enemyHp = 0.9, treasury = 10, nextPrice = 24, heroLevel = 3, camps = camps }
		for k, v in pairs(o) do
			base[k] = v
		end
		return ArmyAdvice.behind(base)
	end
	check(say({}) == "Враг впереди. До 4 уровня армии 14 золота, лагерь «Волчья стая»: +14.", tostring(say({})))
	check(string.find(say({ treasury = 5 }), "19 золота, лагерь «Кабаны»", 1, true) ~= nil, "волков мало — зовём к кабанам")
	check(string.find(say({ nextPrice = 90 }), "«Кабаны»", 1, true) ~= nil, "не хватает никого — самый щедрый по силам, а не тролль")
	check(say({ enemyLevel = 3 }) == nil, "равная армия и постройки — совета нет")
	check(say({ enemyLevel = 3, hp = 0.6 }) ~= nil, "отстал по постройкам")
	check(say({ camps = {} }) == "Враг впереди. До 4 уровня армии 14 золота.", "лес пуст — без кэмпа")
	-- вдвоём: считаются карманы обоих (отчёт dot 288)
	check(string.find(say({ pocket = 7, matePocket = 7 }) or "", "Вдвоём золота уже хватит на 4 уровень", 1, true) ~= nil, tostring(say({ pocket = 7, matePocket = 7 })))
	check(string.find(say({ pocket = 20, matePocket = 7 }), "Золота в кармане хватит", 1, true) ~= nil, "хватает своего — про напарника не говорим")
	check(string.find(say({ matePocket = 20 }), "У напарника уже есть золото на 4 уровень", 1, true) ~= nil, "свой карман пуст")
	local both = say({ pocket = 5, matePocket = 4 })
	check(string.find(both, "вам вдвоём ещё 5 золота", 1, true) ~= nil and utf8.len(both) <= 95, tostring(both))
	check(string.find(say({ pocket = 5 }), "До 4 уровня армии ещё 9 золота сверх кармана", 1, true) ~= nil, tostring(say({ pocket = 5 })))
	check(string.find(say({ pocket = 14 }), "несите его на базу", 1, true) ~= nil and not string.find(say({ pocket = 14 }), "лагерь", 1, true), "золота в кармане хватает — в лагерь не зовём")
	check(string.find(say({ heroLevel = 1, nextPrice = 90 }), "Кабаны", 1, true) ~= nil, "новичка к троллю не зовём")
	-- на телефоне у сообщения боя две строки примерно по 50 букв: с переносом по словам берём запас
	for _, lv in pairs(Config.Creeps.levels) do
		for _, pocket in ipairs({ 0, 5, 400 }) do
			local text = say({ level = 9, enemyLevel = 10, treasury = 10, nextPrice = 300, pocket = pocket, heroLevel = 10, camps = { { name = lv.name, gold = lv.gold, rec = lv.rec } } })
			check(utf8.len(text) <= 95, utf8.len(text) .. " букв: " .. text)
		end
	end
	check(say({ treasury = 30 }) == nil, "золота уже хватает")
end

if failed > 0 then
	error(failed .. " проверок не прошли")
end
print("подсказки к прокачке армии работают")
