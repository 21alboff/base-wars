-- Подсказки к прокачке армии без Studio: luau tests/armyadvice.luau
local Config = require("../src/shared/Config")
local ArmyPower = require("../src/shared/ArmyPower")
local Army = require("../src/shared/Army").new(Config)
local ArmyAdvice = require("../src/shared/ArmyAdvice")
local A = ArmyAdvice.new(Config, ArmyPower, Army)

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

-- Бойцы врага: стартовая волна — 6 копейщиков и 3 лучницы на трёх линиях
local start = A.count(A.stateOf(1, ""))
check(start.Spear == 6 and start.Archer == 3 and not start.Cavalry, "состав стартовой волны")

-- Карточки: на каждом уровне две, ровно один совет, у всех есть роль и количество
for level = 2, Army.maxLevel() do
	local list = A.options(level, A.stateOf(1, ""))
	local best = 0
	for _, o in ipairs(list) do
		best += o.best and 1 or 0
		check(o.role ~= nil and o.amount ~= nil and o.wins ~= nil, "карточка уровня " .. level .. " заполнена: " .. o.name)
	end
	check(#list == 2 and best == 1, "уровень " .. level .. ": два варианта и один совет")
	local t = Config.Army.trials[level]
	check(t[1] + t[2] <= Config.Army.trialCount, "уровень " .. level .. ": побед не больше, чем проверок")
end
check(#A.options(Army.maxLevel() + 1, nil) == 0, "выше потолка карточек нет")
local three = A.options(3, A.stateOf(1, ""))
check(three[1].versus == "Урон ×1,5 по всадникам, у врага их нет", three[1].versus)
check(three[2].versus == "Урон ×1,5 по лучницам, у врага их 3", three[2].versus)

-- Картина боя
local function kind(side, lanes, my, their)
	local list, p = A.battle(side, lanes, my, their)
	return p.kind, p.lane, list
end
local full = { 1, 1, 1 }
check(kind(1, nil, nil, nil) == "calm", "без сводки: спокойно")
check(kind(1, { { 50, 50 }, { 0, 0 }, { 60, 61 } }, full, full) == "even", "поровну")
local k, lane = kind(1, { { 40, 80 }, { 90, 40 }, { 45, 80 } }, { 1, 1, 0.2 }, full)
check(k == "hold" and lane == 3, "важнее линия, где свои башни слабее")
k, lane = kind(1, { { 40, 80 }, { 50, 50 }, { 50, 50 } }, { 0, 1, 1 }, full)
check(k == "open" and lane == 1, "башни пали — линия открыта")
k, lane = kind(1, { { 50, 50 }, { 90, 40 }, { 50, 50 } }, full, { 1, 0.3, 1 })
check(k == "stuck" and lane == 2, "мы давим, мешают башни")
-- у стороны 2 всё зеркально
local k2, lane2, list2 = kind(2, { { 80, 40 }, { 50, 50 }, { 50, 50 } }, full, full)
check(k2 == "hold" and lane2 == 1 and list2[1].mine == 40 and list2[1].leader == -1, "сторона 2 видит бой со своей стороны")

if failed > 0 then
	error(failed .. " проверок не прошли")
end
print("подсказки к прокачке армии работают")
