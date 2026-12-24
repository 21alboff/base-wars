-- Защита линий и камбэк без Studio: luau tests/lanes.luau
-- Удар героя по солдату, толчок группы, пушка, укрепление башни, упавшее знамя, Рог последнего рубежа.
local Config = require("../src/shared/Config")
local Sim = require("../src/shared/BattleSim").new(Config)
local Army = require("../src/shared/Army").new(Config)
local LD = Config.LaneDefense

local failed = 0
local function check(ok, text)
	if not ok then
		failed += 1
		print("ОШИБКА: " .. text)
	end
end

local function newMatch()
	local m = Sim.newMatch()
	m.buildingHpMult = Config.Army.buildingHpMult
	Sim.buildBases(m)
	Sim.startWar(m)
	return m
end

local function liveUnits(m, side, lane)
	local list = {}
	for _, u in ipairs(m.units) do
		if u.side == side and u.hp > 0 and (lane == nil or u.lane == lane) and not u.isMilitia then
			table.insert(list, u)
		end
	end
	return list
end

-- Удар героя: урон снимается, смерть убирает солдата
do
	local m = newMatch()
	Sim.spawnWave(m, 2, Army.wave(Army.newState(), 1), 1, 16)
	local u = liveUnits(m, 2, 2)[1]
	local hp = u.hp
	check(Sim.hurt(m, u, 5) == 5 and u.hp == hp - 5, "удар героя снимает здоровье солдата")
	check(Sim.hurt(m, u, 9999) == hp - 5 and u.hp <= 0, "добивающий удар снимает только остаток")
	check(Sim.hurt(m, u, 5) == 0, "мёртвого не бьют")

	-- Толчок: солдаты рядом сдвигаются по направлению удара
	local group = liveUnits(m, 2, 1)
	local a = group[1]
	local x0 = a.x
	Sim.pushUnits(m, 2, a.x, a.z, LD.push.radius, 1, 0, LD.push.dist)
	check(math.abs(a.x - (x0 + LD.push.dist)) < 1e-6, "третий удар отталкивает солдата")

	-- Пушка: бьёт по самой плотной группе, урон по кругу
	local c = group[1]
	local target = Sim.cannonTarget(m, 1, c.x - 20, c.z, LD.cannon.range, LD.cannon.radius)
	check(target ~= nil, "пушка находит цель")
	local before = 0
	for _, e in ipairs(Sim.unitsNear(m, 2, target.x, target.z, LD.cannon.radius)) do
		before += 1
	end
	check(Sim.cannonShot(m, 1, target.x, target.z, LD.cannon.radius, 30) == before and before >= 1, "выстрел задевает всех в круге")
	check(Sim.cannonTarget(m, 1, c.x - 200, c.z, LD.cannon.range, LD.cannon.radius) == nil, "далеко пушка не стреляет")
end

-- Укреплённая башня получает на 40% меньше урона, знамя ослабляет армию, Рог усиливает башни
local function towerDamage(setup)
	local m = newMatch()
	setup(m)
	local tower = m.towers[1][2][1]
	local hp = tower.hp
	-- вражеский копейщик бьёт башню
	m.units = {}
	Sim.spawnWave(m, 2, { { class = "Spear", rank = 1, lane = 2 } }, 1, 16)
	local u = m.units[#m.units]
	u.x, u.z = tower.x + 3, tower.z
	u.cd = 0
	for _ = 1, 3 do
		Sim.step(m, 0.1)
	end
	return hp - tower.hp, m
end
local plain = towerDamage(function() end)
local fort = towerDamage(function(m)
	Sim.fortify(m, m.towers[1][2][1], LD.fortify.duration)
end)
check(plain > 0, "копейщик бьёт башню (" .. plain .. ")")
check(math.abs(fort - plain * (1 - LD.fortify.reduce)) < 1e-6, string.format("укреплённая башня получает меньше: %.1f из %.1f", fort, plain))
local weak = towerDamage(function(m)
	Sim.weaken(m, 2, LD.banner.duration, LD.banner.mult)
end)
check(math.abs(weak - plain * LD.banner.mult) < 1e-6, string.format("упавшее знамя ослабляет армию: %.1f из %.1f", weak, plain))
local late = towerDamage(function(m)
	Sim.weaken(m, 2, 0, LD.banner.mult) -- знамя уже поднято
end)
check(math.abs(late - plain) < 1e-6, "знамя действует ограниченное время")

-- Рог: защитники у ворот выбранной линии, башни линии бьют сильнее две волны
do
	local m = newMatch()
	local before = #m.units
	Sim.horn(m, 1, 3)
	check(#m.units == before + LD.horn.guards, "Рог ставит защитников")
	local guards = 0
	for _, u in ipairs(m.units) do
		if u.guard then
			guards += 1
			check(u.lane == 3 and u.rank == LD.horn.guardRank and u.side == 1, "защитник на своей линии и нужного ранга")
		end
	end
	check(guards == LD.horn.guards, "все защитники стоят у ворот")
	-- защитники не уходят от ворот без врагов
	local g
	for _, u in ipairs(m.units) do
		if u.guard then
			g = u
		end
	end
	local gx = g.x
	for _ = 1, 50 do
		Sim.step(m, 0.1)
	end
	check(math.abs(g.x - gx) < 1, "без врагов защитник стоит на месте")
	-- Рог протрубил посреди хода: текущая волна не в счёт, сила держится ещё две полные волны
	Sim.hornWave(m, 1) -- выходит первая полная волна
	Sim.hornWave(m, 1) -- выходит вторая
	check(Sim.hornOn(m, 1, 3), "Рог действует всю вторую полную волну")
	Sim.hornWave(m, 1) -- третья: Рог отыграл
	check(not Sim.hornOn(m, 1, 3), "после двух полных волн Рог отыграл")
end

-- Башня линии с Рогом бьёт сильнее
local function towerShot(withHorn)
	local m = newMatch()
	if withHorn then
		Sim.horn(m, 1, 2)
	end
	m.units = {}
	local tower = m.towers[1][2][1]
	Sim.spawnWave(m, 2, { { class = "Spear", rank = 1, lane = 2 } }, 1, 16)
	local u = m.units[#m.units]
	u.x, u.z = tower.x + 10, tower.z
	local hp = u.hp
	for _, b in ipairs(m.buildings) do
		b.cd = (b == tower) and 0 or 99
	end
	Sim.step(m, 0.1)
	return hp - u.hp
end
local normal, horned = towerShot(false), towerShot(true)
check(normal > 0 and math.abs(horned - normal * LD.horn.towerMult) < 1e-6, string.format("башня с Рогом бьёт сильнее: %.1f против %.1f", horned, normal))

-- Рог: открывается стороне, когда пали внешние башни всех трёх линий; перезарядка у каждого места своя
do
	local m = Sim.newMatch()
	Sim.buildBases(m)
	Sim.startWar(m)
	local function fall(side, lane, i)
		m.towers[side][lane][i].hp = 0
	end
	for lane = 1, 3 do
		check(Sim.hornBlock(m, 1, 1, 0) ~= nil, "Рог закрыт, пока цела внешняя башня линии " .. lane)
		fall(1, lane, 1)
		check(not Sim.hornOpen(m, 1), "одной башни пары мало")
		fall(1, lane, 2)
	end
	check(Sim.hornBlock(m, 1, 1, 0) == nil, "все внешние башни пали — Рог открыт")
	check(Sim.hornBlock(m, 2, 1, 0) ~= nil, "у соперника внешние башни целы — Рога нет")
	check(Sim.blowHorn(m, 2, 1, 1, 0) ~= nil and not Sim.hornOn(m, 2, 1), "закрытый Рог не трубит")

	local cd = LD.horn.cooldown
	check(Sim.blowHorn(m, 1, 1, 2, 100) == nil and Sim.hornOn(m, 1, 2), "Рог протрубил на своей линии")
	check(not Sim.hornOn(m, 1, 1) and not Sim.hornOn(m, 2, 2), "других линий и врага он не касается")
	check(Sim.blowHorn(m, 1, 1, 1, 100 + cd - 1) ~= nil, "до конца перезарядки второй раз нельзя")
	check(Sim.blowHorn(m, 1, 2, 3, 101) == nil, "у напарника своя перезарядка")
	check(Sim.hornOn(m, 1, 2) and Sim.hornOn(m, 1, 3), "Рог напарника не гасит первый")
	check(Sim.blowHorn(m, 1, 1, 1, 100 + cd) == nil, "после перезарядки Рог снова готов")

	for lane = 1, 3 do
		fall(2, lane, 1)
		fall(2, lane, 2)
	end
	check(Sim.hornBlock(m, 2, 1, 0) == nil, "Рог могут получить обе стороны")
	for lane = 1, 3 do
		fall(1, lane, 3)
		fall(1, lane, 4)
	end
	check(Sim.hornOpen(m, 1), "пали и башни ворот — Рог остаётся")
	m.phase = "ended"
	check(Sim.hornBlock(m, 1, 2, 1e9) ~= nil, "после конца матча Рога нет")
end

-- Потолок дохода с леса за ход (сейчас выключен: лес — весь доход казны; проверяем на включённом)
do
	local F = { cap = 45, over = 0.5 }
	local saved = Config.Army.forest
	Config.Army.forest = F
	local st = Army.newState()
	local got = Army.forestDeposit(st, F.cap - 5, 1)
	check(got == F.cap - 5, "до потолка лес идёт полностью")
	got = Army.forestDeposit(st, 15, 1)
	check(math.abs(got - (5 + 10 * F.over)) < 1e-9, string.format("сверх потолка с множителем: %.1f", got))
	check(Army.forestLeft(st, 1) == 0, "потолок хода выбран")
	got = Army.forestDeposit(st, 10, 2)
	check(got == 10 and Army.forestLeft(st, 2) == F.cap - 10, "новый ход — новый потолок")
	Config.Army.forest = saved
	st = Army.newState()
	check(Army.forestDeposit(st, 500, 1) == 500, "без потолка всё сданное идёт в казну")
end

-- Стены (отчёт тестера 25): защитник Рога не бьёт сквозь закрытую стену, толчок не переносит бойца через неё
do
	local M = Config.Map
	local inside, outside = -(M.GateX[2] + 6), -(M.GateX[2] - 8)
	local m = newMatch()
	check(Sim.walled(m, 2, inside, 0, outside, 0), "между двором и полем закрытая стена")
	check(not Sim.walled(m, 2, outside, 0, outside + 10, 0), "в поле стены нет")
	m.gateOpen[1][2] = true
	check(not Sim.walled(m, 2, inside, 0, outside, 0), "открытые ворота стену убирают")
	check(Sim.walled(m, 2, inside, 20, outside, 20), "открытые ворота не убирают сплошную стену рядом с проёмом")

	m = newMatch()
	for _, b in ipairs(m.buildings) do
		b.hp = 1e9
		b.maxHp = 1e9
		b.dmg = 0 -- башни и Цитадель в этой проверке не стреляют
	end
	m.units = {}
	Sim.horn(m, 1, 2)
	local g = liveUnits(m, 1, 2)[1]
	-- враг во дворе прямо за стеной, а защитник стоит перед воротами снаружи
	Sim.spawnWave(m, 2, { { class = "Spear", rank = 1, lane = 2 } }, 1, 16)
	local e = liveUnits(m, 2, 2)[1]
	e.x, e.z = -(M.GateX[2] + 4), Sim.laneZ(2, -(M.GateX[2] + 4)) + 6
	e.speed = 0
	-- в бою только защитники и этот враг (ополчение во дворе вправе его бить)
	local keep = {}
	for _, u in ipairs(m.units) do
		if u.guard or u == e then
			table.insert(keep, u)
		end
	end
	m.units = keep
	local hp = e.hp
	for _ = 1, 30 do
		Sim.step(m, 0.1)
		e.x, e.z = -(M.GateX[2] + 4), Sim.laneZ(2, -(M.GateX[2] + 4)) + 6
	end
	check(g and not Sim.inCastle(1, g.x, g.z) and Sim.inCastle(1, e.x, e.z), "защитник Рога снаружи, враг во дворе")
	check(e.hp >= hp - 1e-6, string.format("защитник Рога не бьёт сквозь стену (%.0f из %.0f)", e.hp, hp))

	-- толчок у стены: боец во дворе не вылетает наружу сквозь стену
	e.hp = hp
	local before = e.x
	Sim.pushUnits(m, 2, e.x, e.z, 3, 1, 0, 20)
	check(e.x == before and Sim.inCastle(1, e.x, e.z), "толчок не переносит бойца через стену")
end

if failed == 0 then
	print("защита линий и Рог в порядке")
else
	print("ошибок: " .. failed)
	os.exit(1)
end
