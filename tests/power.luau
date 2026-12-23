-- Сила армий для полосы и мини-карты без Studio: luau tests/power.luau
local Config = require("../src/shared/Config")
local P = require("../src/shared/ArmyPower")
local Army = require("../src/shared/Army").new(Config)
local Sim = require("../src/shared/BattleSim").new(Config)

local failed = 0
local function check(ok, text)
	if not ok then
		failed += 1
		print("ОШИБКА: " .. text)
	end
end
local function near(a, b, eps)
	return math.abs(a - b) <= (eps or 0.01)
end

local function unit(side, lane, hp, dmg, cd, extra)
	local u = { side = side, lane = lane, hp = hp, dmg = dmg, cooldown = cd, x = 0, z = 0 }
	for k, v in pairs(extra or {}) do
		u[k] = v
	end
	return u
end

-- Пустое поле: силы нет, полоса посередине, никто не впереди
local r = P.compute({})
check(r.total[1] == 0 and r.total[2] == 0, "пустое поле: сила 0")
check(P.share(0, 0) == 0.5, "пустое поле: полоса посередине")
check(P.leader(0, 0) == 0, "пустое поле: поровну")

-- Один копейщик: корень из 110 × 10
r = P.compute({ unit(1, 2, 110, 10, 1) })
check(near(r.total[1], math.sqrt(1100)), "один боец: корень из здоровья × урона в секунду")
check(r.total[2] == 0 and r.count[1] == 1, "у врага ноль")

-- Вдвое больше одинаковых бойцов — вдвое больше силы
local one = P.compute({ unit(1, 2, 100, 10, 1) }).total[1]
do
	-- шкалы армии: очки урона дают перевес одинаковым бойцам, очки прочности врага его возвращают
	local same = { unit(1, 2, 100, 10, 1), unit(2, 2, 100, 10, 1) }
	local function shareOf(a, b)
		local p = P.compute(same, { Sim.edge(a, b), Sim.edge(b, a) })
		return P.share(p.lanes[2][1], p.lanes[2][2]), P.share(p.total[1], p.total[2])
	end
	local none = { damage = 0, building = 0, armor = 0 }
	local hit, armor, siege = { damage = 3, building = 0, armor = 0 }, { damage = 0, building = 0, armor = 3 }, { damage = 0, building = 3, armor = 0 }
	local lane, total = shareOf(hit, none)
	check(lane > 0.5 and lane == total, "очки урона видны в силе линии и всей армии")
	check(shareOf(none, none) == 0.5 and shareOf(siege, none) == 0.5, "без очков и с осадой поровну")
	check(shareOf(armor, hit) > 0.5, "прочность сильнее урона, как в бою")
end
local two = P.compute({ unit(1, 2, 100, 10, 1), unit(1, 2, 100, 10, 1) }).total[1]
check(near(two, one * 2), "двое бойцов вдвое сильнее одного")

-- Мёртвые не считаются, перезарядка делит урон
r = P.compute({ unit(1, 1, 0, 50, 1), unit(2, 1, 100, 20, 2) })
check(r.total[1] == 0, "мёртвый боец не даёт силы")
check(near(r.total[2], math.sqrt(100 * 10)), "урон делится на перезарядку")

-- Линии: ополчение в общую силу входит, в силу линии нет
r = P.compute({ unit(1, 1, 100, 10, 1), unit(1, 2, 100, 10, 1, { isMilitia = true }), unit(2, 3, 100, 10, 1) })
check(near(r.lanes[1][1], math.sqrt(1000)) and r.lanes[2][1] == 0 and near(r.lanes[3][2], math.sqrt(1000)), "силы по линиям")
check(near(r.total[1], math.sqrt(200 * 20)), "ополчение входит в общую силу")

-- Кто впереди
check(P.leader(120, 100) == 1, "120 против 100 — мы сильнее")
check(P.leader(100, 104) == 0, "разница 2% — поровну")
check(P.leader(50, 100) == -1, "50 против 100 — враг сильнее")
check(near(P.share(30, 10), 0.75), "доля 75%")

-- Уровень армии поднимает силу волны: волна 3 уровня сильнее волны 1 уровня
local function wavePower(level)
	local st = Army.newState()
	st.level = level
	local m = Sim.newMatch()
	Sim.buildBases(m)
	Sim.spawnWave(m, 1, Army.wave(st, 1), Army.multiplier(st), 99, Army.siegeMult(st))
	return P.compute(m.units).total[1]
end
local p1, p3 = wavePower(1), wavePower(3)
print(string.format("Сила первой волны: 1 уровень %.0f, 3 уровень %.0f", p1, p3))
check(p1 > 0 and p3 > p1, "волна 3 уровня сильнее волны 1 уровня")

-- Пачка для клиента: туда и обратно
local units = {
	unit(1, 1, 100, 10, 1, { x = -300, z = -150 }),
	unit(2, 3, 100, 10, 1, { x = 200, z = 100 }),
	unit(2, 3, 0, 10, 1, { x = 0, z = 0 }),
}
local power = P.compute(units)
local towers = { {}, {} }
for s = 1, 2 do
	for lane = 1, 3 do
		towers[s][lane] = { true, s == 1, false, lane == 2 }
	end
end
local camps = { true, false, true, false, false, true, true, true, false, false, false, true }
local known = { true, true, true, true, true, true, false, false, true, true, true, true }
local b = P.pack({ total = power.total, lanes = power.lanes, towers = towers, camps = camps, campsKnown = known,
	heroes = { { 1, -120.5, 33.25, true }, { 2, 10, -20 } }, units = units }, Config.Map.HalfX, Config.Map.HalfZ)
local u = P.unpack(b, Config.Map.HalfX, Config.Map.HalfZ)
check(u ~= nil, "пачка читается")
check(near(u.total[1], power.total[1], 0.01) and near(u.lanes[3][2], power.lanes[3][2], 0.01), "силы доходят")
check(#u.dots == 2, "в пачке только живые бойцы")
check(u.dots[1][1] == 1 and near(u.dots[1][2], -300, 3) and near(u.dots[1][3], -150, 2), "точка бойца на месте")
check(u.dots[2][1] == 2 and near(u.dots[2][2], 200, 3) and near(u.dots[2][3], 100, 2), "точка врага на месте")
check(u.towers[1][2][2] == true and u.towers[2][2][2] == false and u.towers[2][2][4] == true and u.towers[1][1][3] == false, "башни доходят")
for i = 1, 12 do
	check(u.camps[i] == camps[i] and u.campsKnown[i] == known[i], "кэмп " .. i)
end
check(#u.heroes == 2, "двое героев")
check(u.heroes[1][1] == 1 and near(u.heroes[1][2], -120.5, 0.2) and near(u.heroes[1][3], 33.25, 0.2) and u.heroes[1][4] == true, "свой герой с меткой «вы»")
check(u.heroes[2][1] == 2 and near(u.heroes[2][2], 10, 0.2) and u.heroes[2][4] == false, "вражеский герой")

-- Туман войны: что видит сторона
local function tower(x, z, alive)
	return { x, z, alive }
end
local world = {
	units = {
		unit(1, 2, 100, 10, 1, { x = -60, z = 0 }), -- свой боец у центра
		unit(2, 2, 100, 10, 1, { x = -35, z = 10 }), -- враг в 27 от него: виден
		unit(2, 1, 100, 10, 1, { x = 120, z = -130 }), -- враг далеко на верхней линии: скрыт
		unit(2, 3, 0, 10, 1, { x = -55, z = 0 }), -- мёртвый враг рядом: не шлём
	},
	heroes = {
		{ 1, -150, -60 }, -- наш герой у волков
		{ 1, 250, 120 }, -- напарник глубоко у врага: свой виден всегда
		{ 2, -110, -70 }, -- вражеский герой в 41 от нашего: виден
		{ 2, 60, 90 }, -- вражеский герой в своём лесу: скрыт
	},
	towers = { { tower(-86, 130, true), tower(-86, -130, false) }, { tower(86, -130, true) } },
	camps = { { 1, -150, -65 }, { 2, 55, 65 }, { 2, -30, 5 } },
}
local v = P.forSide(1, world, Config.Map)
local function hasUnitAt(list, x)
	for _, it in ipairs(list) do
		if it.x == x then
			return true
		end
	end
	return false
end
local function hasHeroAt(list, x)
	for _, it in ipairs(list) do
		if it[2] == x then
			return true
		end
	end
	return false
end
check(hasUnitAt(v.units, -60), "свой боец виден")
check(hasUnitAt(v.units, -35), "враг рядом с нашим бойцом виден")
check(not hasUnitAt(v.units, 120), "враг вдали скрыт")
check(not hasUnitAt(v.units, -55), "мёртвый враг не попадает в пачку")
check(hasHeroAt(v.heroes, -150) and hasHeroAt(v.heroes, 250), "свои герои и напарник видны всегда")
check(hasHeroAt(v.heroes, -110), "вражеский герой рядом с нашим виден")
check(not hasHeroAt(v.heroes, 60), "вражеский герой в своём лесу скрыт")
check(v.campsKnown[1] and not v.campsKnown[2] and v.campsKnown[3], "свой лагерь известен, чужой — только в обзоре")
-- живая башня даёт обзор, сломанная — нет
local nearTower = { units = { unit(2, 1, 100, 10, 1, { x = -60, z = 125 }), unit(2, 1, 100, 10, 1, { x = -60, z = -125 }) }, heroes = {}, towers = world.towers, camps = {} }
v = P.forSide(1, nearTower, Config.Map)
check(hasUnitAt(v.units, -60) and #v.units == 1 and v.units[1].z == 125, "враг у живой башни виден, у сломанной — нет")
-- свой замок видит подходы
v = P.forSide(2, { units = { unit(1, 2, 100, 10, 1, { x = 160, z = 0 }), unit(1, 2, 100, 10, 1, { x = 60, z = 0 }) }, heroes = {}, towers = {}, camps = {} }, Config.Map)
check(#v.units == 1 and v.units[1].x == 160, "враг у стен замка виден, в поле — нет")
-- от сводки стороны 2 нельзя узнать, где скрытый герой стороны 1: его просто нет в пачке
-- (обзор взаимный: вражеский герой в 51 от нашего видит и нас, поэтому здесь он в своём лесу)
local hidden = P.forSide(2, { units = {}, heroes = { { 1, -150, -60 }, { 2, 60, 90 } }, towers = {}, camps = {} }, Config.Map)
check(#hidden.heroes == 1 and hidden.heroes[1][1] == 2, "сторона 2 видит только своего героя")
local packed = P.unpack(P.pack({ total = { 0, 0 }, lanes = { { 0, 0 }, { 0, 0 }, { 0, 0 } }, heroes = hidden.heroes, units = hidden.units }, Config.Map.HalfX, Config.Map.HalfZ), Config.Map.HalfX, Config.Map.HalfZ)
for _, h in ipairs(packed.heroes) do
	check(h[1] == 2 or math.abs(h[2] - -150) > 1, "скрытый герой стороны 1 не уходит стороне 2")
end
check(P.unpack(buffer.create(3), 1, 1) == nil, "битая пачка не роняет клиента")
print(string.format("Размер пачки на 2 бойцов и 2 героев: %d байт, на 200 бойцов: %d байт", buffer.len(b), buffer.len(b) + 198 * 3))

-- Фронт на линии: своя база в минусе, вражеская в плюсе — для обеих сторон одинаково
do
	local function all(v)
		return { { v, v, v, v }, { v, v, v, v }, { v, v, v, v } }
	end
	local function front(side, dots, towers, lane)
		return P.front(side, lane or 2, { dots = dots, towers = towers or { all(true), all(true) } }, Config.Map, Sim.laneZ, Sim.inCastle)
	end
	check(front(1, {}) == 0 and front(2, {}) == 0, "без бойцов и при целых башнях фронт посередине")
	check(front(1, { { 1, 40, 0 }, { 2, 60, 0 } }) == 40 and front(2, { { 1, 40, 0 }, { 2, 60, 0 } }) == -40, "мы давим: фронт у наших передовых, у врага то же место")
	check(front(1, { { 1, 40, 0 }, { 2, 36, 0 } }) == 38, "строи смешались: фронт между ними")
	check(front(1, { { 1, -190, 0 } }) == 0, "новая волна у ворот фронт назад не тянет")
	check(front(1, { { 1, 60, 90 } }) == 0, "боец в лесу фронт не сдвигает")
	check(front(1, { { 2, -50, 0 } }) == -50, "враг перешёл реку, наших нет: фронт у него")
	local fallen = { all(true), all(true) }
	fallen[2][2] = { false, false, true, true }
	check(front(1, {}, fallen) > 0 and front(2, {}, fallen) < 0, "внешние башни врага пали: фронт ближе к нему")
	for lane = 1, 3 do
		local g = Config.Map.GateX[lane]
		check(math.abs(front(1, { { 1, g - 1, Sim.laneZ(lane, g - 1) } }, nil, lane)) <= g, "фронт не заходит за ворота")
	end
	-- прорыв во двор: фронт стоит у открытых ворот, а не откатывается
	local open = { all(true), all(true) }
	open[2][1] = { false, false, false, false }
	check(front(1, { { 1, 250, -5 } }, open, 1) == Config.Map.GateX[1], "наши во вражеском дворе: фронт у его ворот")
	check(front(2, { { 1, 250, -5 } }, open, 1) == -Config.Map.GateX[1], "враг в нашем дворе: фронт у наших ворот")
	check(front(1, { { 1, 250, -5 } }, open, 2) == 0, "на линии с целыми башнями прорыв ничего не меняет")
	check(front(1, { { 2, 250, -5 } }, open, 1) < Config.Map.GateX[1], "защитники в своём дворе — не прорыв")
	local center = { all(true), all(true) }
	center[2][2] = { false, false, false, false }
	local side = { { 1, 200, Sim.laneZ(1, 200) } } -- идёт по верхней линии сбоку от замка, вне стен
	check(front(1, side, center, 2) == front(1, {}, center, 2), "боец другой линии сбоку от замка не двигает фронт центра")
	check(front(1, { { 1, 240, 0 } }, center, 2) == Config.Map.GateX[2], "боец внутри стен двигает фронт к воротам центра")
	local a, b = P.percent(58.4, 41.6)
	check(a == 58 and b == 42 and P.percent(0, 0) == nil, "проценты в сумме 100, пустая линия без них")
	check(P.percent(1, 9999) == 1 and P.percent(9999, 1) == 99 and P.percent(5, 0) == 100, "живые бойцы не показывают 0%")
	check(Config.lanePlace(1, 1) == 1 and Config.lanePlace(1, 2) == 3 and Config.lanePlace(2, 2) == 2, "у красных линия 1 внизу карты")
end

if failed == 0 then
	print("power: всё в порядке")
else
	print("power: ошибок " .. failed)
	error("tests failed")
end
