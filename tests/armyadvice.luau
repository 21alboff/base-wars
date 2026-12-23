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

-- Карточки: на каждом уровне три, без совета; у каждой видно, что она меняет
local base = A.stateOf(1, "")
for level = 2, Army.maxLevel() do
	local mine = A.stateOf(level - 1, string.rep("2", level - 2))
	local list = A.options(level, mine, mine, { 1, 0.5, 0 })
	check(#list == 3, "три решения на уровне " .. level)
	for _, o in ipairs(list) do
		check(o.power[1] == 50, "равные армии: сейчас 50%")
		check(o.power[2] > 50 and o.power[2] < 100, "решение прибавляет силу: " .. o.name .. " " .. o.power[2])
		check(o.name and o.text and o.icon and o.style and o.term, "карточка заполнена: уровень " .. level)
		check(o.towers[1] == 50, "башни сейчас: " .. o.towers[1])
	end
	-- решения различаются: ни одно не лучше другого сразу во всём
	for i = 1, 3 do
		for j = 1, 3 do
			local a, b = list[i], list[j]
			local function rush(k)
				return Config.Army.levels[level].options[k].rush ~= nil
			end
			local add = Config.Army.levels[level].options[j].add
			if i ~= j and not rush(i) and not (add and add[1].banner) then -- прибавку знамени числа не показывают, она в тексте
				local all = a.hp >= b.hp and a.near >= b.near and a.far >= b.far and a.siege >= b.siege and a.towers[2] >= b.towers[2]
				check(not all, string.format("уровень %d: «%s» во всём не хуже, чем «%s»", level, a.name, b.name))
			end
		end
	end
end
check(#A.options(Army.maxLevel() + 1, base) == 0, "выше потолка карточек нет")
-- починка: живым башням возвращается доля, павшие не встают
local def = A.options(4, A.stateOf(3, "22"), base, { 0.5, 0.25, 0 }, { { true, true, true, true }, { true, false, false, false }, { false, false, false, false } })[3]
check(def.towers[1] == 25 and def.towers[2] == 38, "починка на карточке: " .. def.towers[1] .. " → " .. def.towers[2])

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
