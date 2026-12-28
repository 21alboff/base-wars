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
	x0 = a.x
	Sim.pushUnit(m, a, -1, 0, LD.push.dist)
	check(math.abs(a.x - (x0 - LD.push.dist)) < 1e-6, "волна толкает одного бойца своим направлением")

	-- Толчок не ставит бойца внутрь стоящей башни, с какой стороны ни бей (отчёт dot 392)
	local tower
	for _, b in ipairs(m.buildings) do
		tower = tower or b.btype == "Tower" and b.lane == a.lane and b
	end
	local ax, az = a.x, a.z
	local function inTower()
		return math.abs(a.x - tower.x) < tower.hx + a.hx - 1e-6 and math.abs(a.z - tower.z) < tower.hz + a.hz - 1e-6
	end
	local deep, stuck = 0, 0
	for i = 0, 35 do
		local dx, dz = math.cos(math.rad(i * 10)), math.sin(math.rad(i * 10))
		for _, far in ipairs({ 1, 2, 3 }) do
			local r = (tower.hx + a.hx) * 1.45 + far
			a.x, a.z = tower.x + dx * r, tower.z + dz * r
			Sim.pushUnit(m, a, -dx, -dz, r) -- прямо в середину
			deep += inTower() and 1 or 0
		end
		a.x, a.z = tower.x + dx * 0.5, tower.z + dz * 0.5
		local sx = a.x
		Sim.pushUnit(m, a, dx, dz, 2) -- уже внутри: наружу толкать можно
		stuck += math.abs(a.x - sx) < 1e-6 and math.abs(dx) > 0.1 and 1 or 0
	end
	check(deep == 0, "толчок ставит бойца внутрь башни: " .. deep)
	check(stuck == 0, "изнутри башни толчок не выпускает: " .. stuck)
	tower.hp, a.x, a.z = 0, tower.x + 12, tower.z
	Sim.pushUnit(m, a, -1, 0, 12)
	check(inTower(), "упавшая башня толчку не мешает")
	tower.hp = tower.maxHp

	-- Толкучка своих у башни: скользит вдоль края, внутрь не заходит, но и не прилипает (отчёт dot 404)
	local edge = tower.x + tower.hx + a.hx
	a.x, a.z = edge - 2, tower.z + 1.5
	Sim.keepOut(m, a, edge, tower.z + 1)
	check(not inTower() and a.z == tower.z + 1.5, "толкучка вдавила бойца в башню")
	a.x, a.z = edge - 1.5, tower.z
	Sim.keepOut(m, a, edge - 1, tower.z)
	check(a.x == edge - 1, "стоявший внутри края ушёл глубже")
	a.x, a.z = edge - 0.5, tower.z
	Sim.keepOut(m, a, edge - 1, tower.z)
	check(a.x == edge - 0.5, "из башни толкучка выпускает")
	a.x, a.z = ax, az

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

-- Рог: защитники у ворот каждой линии, все башни бьют сильнее две волны
do
	local m = newMatch()
	local before = #m.units
	Sim.horn(m, 1)
	check(#m.units == before + 3 * LD.horn.guards, "Рог ставит защитников")
	local guards, perLane = 0, { 0, 0, 0 }
	for _, u in ipairs(m.units) do
		if u.guard then
			guards += 1
			perLane[u.lane] += 1
			check(u.rank == LD.horn.guardRank and u.side == 1, "защитник своей стороны и нужного ранга")
		end
	end
	check(guards == 3 * LD.horn.guards and perLane[1] == perLane[2] and perLane[2] == perLane[3], "защитники стоят у всех трёх ворот")
	-- защитники не занимают места волны, а их самих у ворот не больше предела
	local wave = {}
	for _ = 1, 16 do
		table.insert(wave, { class = "Spear", rank = 1, lane = 2 })
	end
	Sim.horn(m, 1)
	Sim.horn(m, 1)
	local crowd, spots = 0, {}
	for _, u in ipairs(m.units) do
		if u.guard and u.lane == 2 then
			crowd += 1
			spots[u.guard.x .. " " .. u.guard.z] = true
		end
	end
	local free = 0
	for _ in pairs(spots) do
		free += 1
	end
	check(crowd == LD.horn.guardsMax and free == crowd, "защитников не больше предела, и каждый на своём месте")
	check(Sim.spawnWave(m, 1, wave, 1, 16) == 16, "после Рога волна выходит целиком")
	m.units = {}
	Sim.horn(m, 1)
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
	check(Sim.hornOn(m, 1), "Рог действует всю вторую полную волну")
	Sim.hornWave(m, 1) -- третья: Рог отыграл
	check(not Sim.hornOn(m, 1), "после двух полных волн Рог отыграл")
end

-- Башня линии с Рогом бьёт сильнее
local function towerShot(withHorn)
	local m = newMatch()
	if withHorn then
		Sim.horn(m, 1)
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
	check(Sim.blowHorn(m, 2, 1, 0) ~= nil and not Sim.hornOn(m, 2), "закрытый Рог не трубит")

	local cd = LD.horn.cooldown
	check(Sim.blowHorn(m, 1, 1, 100) == nil and Sim.hornOn(m, 1), "Рог протрубил")
	check(not Sim.hornOn(m, 2), "врага он не усиливает")
	check(Sim.blowHorn(m, 1, 1, 100 + cd - 1) ~= nil, "до конца перезарядки второй раз нельзя")
	check(Sim.blowHorn(m, 1, 2, 101) == nil, "у напарника своя перезарядка")
	check(Sim.blowHorn(m, 1, 1, 100 + cd) == nil, "после перезарядки Рог снова готов")

	m.winner = 2
	check(Sim.hornBlock(m, 1, 1, 100 + 9 * cd) ~= nil, "после победы, во время празднования, Рог молчит")
	m.winner = nil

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
	Sim.horn(m, 1)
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

-- Берсерк: с хода from бойцы обеих сторон бьют сильнее, по постройкам особенно
do
	local B = Config.Army.berserk
	check(Sim.berserk(B.from - 1) == nil and Sim.berserk(nil) == nil, "до хода from берсерка нет")
	check(Sim.berserk(B.from) == 1 + B.unit and Sim.berserk(B.from + 1, true) == 1 + 2 * B.building, "урон растёт с каждым ходом")
	for side = 1, 2 do
		local function loss(turn)
			local m = newMatch()
			m.berserkRng = function()
				return 0.5 -- без разброса
			end
			m.turn = turn
			Sim.spawnWave(m, side, Army.wave(Army.newState(), 1), 1, 16)
			local u, t = liveUnits(m, side, 2)[1], m.towers[3 - side][2][1]
			m.units = { u }
			u.x, u.z = t.x, t.z + (side == 1 and -1 or 1) * (t.size[3] / 2 + 2)
			local before = t.hp
			for _ = 1, 200 do
				u.hp = u.maxHp
				Sim.step(m, 0.1)
				if t.hp < before then
					break
				end
			end
			return before - t.hp
		end
		check(math.abs(loss(B.from) / loss(B.from - 1) - (1 + B.building)) < 0.01, "берсерк сильнее бьёт по башне, сторона " .. side)
	end
end

-- Цитадель падает на глазах: сколько бы ни били бойцы, с целой до нуля не быстрее citadelFall.seconds
do
	local F = Config.Army.citadelFall
	local m = newMatch()
	Sim.spawnWave(m, 1, Army.wave(Army.newState(), 1), 1, 16)
	local units, c = liveUnits(m, 1), m.citadel[2]
	m.units = units
	m.lastStandUsed[2] = true -- последний залп здесь не проверяем
	for i, u in ipairs(units) do
		u.dmg = 1e6
		u.x, u.z = c.x - c.size[1] / 2 - 2, c.z + (i - #units / 2)
	end
	for lane = 1, 3 do
		for _, t in ipairs(m.towers[2][lane]) do
			Sim.hurt(m, t, 1e9)
		end
	end
	local first, t, worst, before = nil, 0, 0, c.hp
	while c.hp > 0 and t < 120 do
		for _, u in ipairs(units) do
			u.hp = u.maxHp
		end
		Sim.step(m, 0.1)
		t += 0.1
		if c.hp < before then
			first = first or t
			worst = math.max(worst, (before - c.hp) / c.maxHp)
			before = c.hp
		end
	end
	check(c.hp <= 0, "Цитадель всё же падает")
	check(first and t - first >= F.seconds - 0.3, string.format("Цитадель падает не быстрее %d с (%.1f)", F.seconds, t - (first or t)))
	check(worst <= F.burst + 0.001, string.format("один миг не сносит Цитадель (%.2f)", worst))

	-- слабый отряд царапал Цитадель, потом подошла сильная волна: защита действует и тогда
	local m2 = newMatch()
	local c2 = m2.citadel[2]
	Sim.spawnWave(m2, 1, Army.wave(Army.newState(), 1), 1, 16)
	local u = liveUnits(m2, 1, 2)[1]
	m2.units = { u }
	for lane = 1, 3 do
		for _, tw in ipairs(m2.towers[2][lane]) do
			Sim.hurt(m2, tw, 1e9)
		end
	end
	u.x, u.z = c2.x - c2.size[1] / 2 - 2, c2.z
	local function hitOnce(dmg)
		local was = c2.hp
		u.dmg = dmg
		for _ = 1, 100 do
			u.hp = u.maxHp
			Sim.step(m2, 0.1)
			if c2.hp < was then
				break
			end
		end
		return (was - c2.hp) / c2.maxHp
	end
	for _, b in ipairs(m2.buildings) do
		if b.side == 2 and b ~= c2 and b.hp > 0 then
			Sim.hurt(m2, b, 1e9)
		end
	end
	check(hitOnce(1) > 0, "царапина прошла")
	for _ = 1, 10 do
		hitOnce(1)
		m2.now += 1
	end
	local stands, from, blow = 0, m2.now, 0
	m2.onLastStand = function()
		stands += c2.hp > 0 and 1 or 0
	end
	for _ = 1, 60 do
		if c2.hp > 0 then
			blow = math.max(blow, hitOnce(1e6))
		end
	end
	check(c2.hp <= 0 and m2.now - from >= F.seconds - 1.5, string.format("после царапин Цитадель падает не быстрее (%.1f с)", m2.now - from))
	check(blow <= F.burst + 0.001, "после царапин удар не снимает больше burst")
	check(stands == 1, "Последний рубеж срабатывает до падения")
end

-- Кнопка «Укрепить башню» видна с любой стороны каждой башни, хотя земля вокруг неровная; у обеих сторон одинаково
do
	local Geo = require("../src/shared/MapGeo").new(Config)
	local m = newMatch()
	local HERO, SPARE = 3, 0.5 -- середина героя над землёй; рельеф Roblox расходится с расчётным
	local worst = { 0, 0 }
	for side = 1, 2 do
		for lane = 1, 3 do
			for i, t in ipairs(m.towers[side][lane]) do
				local base = t.isGateTower and Config.Map.BaseHeight or Geo.heightAt(t.x, t.z)
				local far = 0
				for a = 0, 350, 10 do
					local x, z = t.x + 10 * math.cos(math.rad(a)), t.z + 10 * math.sin(math.rad(a))
					local up = base + LD.fortify.height - Geo.walkHeight(x, z) - HERO
					far = math.max(far, math.sqrt(100 + up * up))
				end
				worst[side] = math.max(worst[side], far)
				check(far + SPARE <= LD.fortify.reach, string.format("башня %d.%d.%d: до кнопки «Укрепить» %.1f стада", side, lane, i, far))
			end
		end
	end
	check(math.abs(worst[1] - worst[2]) < 0.1, string.format("кнопка «Укрепить»: у сторон разное расстояние, %.1f и %.1f", worst[1], worst[2]))
end

if failed == 0 then
	print("защита линий и Рог в порядке")
else
	print("ошибок: " .. failed)
	os.exit(1)
end
