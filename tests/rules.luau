-- Проверка правил боя без Studio: luau tests/rules.luau
-- 1. Обе Цитадели пали в один шаг боя: ничья.
-- 2. Никто снаружи не бьёт цель, стоящую во дворе замка (сквозь стену), и ополчение не бьёт из двора наружу.
-- 3. Ворота линии открываются только после падения всех её башен.
local Config = require("../src/shared/Config")
local Sim = require("../src/shared/BattleSim").new(Config)
local Army = require("../src/shared/Army").new(Config)

local failed = 0
local function check(ok, text)
	if not ok then
		failed += 1
		print("ОШИБКА: " .. text)
	end
end

-- 0. Привратная башня знает свой тип и направление уже в момент появления (графика строит её в onSpawn)
do
	local m = Sim.newMatch()
	local gates, good = 0, 0
	m.onSpawn = function(e)
		if e.kind == "building" and e.name == Config.Buildings.GateTower.name then
			gates += 1
			if e.isGateTower and e.nx and e.nz then
				good += 1
			end
		end
	end
	Sim.buildBases(m)
	check(gates == 12 and good == 12, string.format("привратные башни с направлением при появлении: %d из %d", good, gates))
end

-- 1. Двойной снос
do
	local m = Sim.newMatch()
	Sim.buildBases(m)
	Sim.startWar(m)
	-- по одному копейщику у каждой Цитадели, обе Цитадели на последнем издыхании
	for side = 1, 2 do
		m.citadel[side].hp = 1
		m.lastStandUsed[side] = true
	end
	for _, b in ipairs(m.buildings) do
		if b.btype ~= "Citadel" then
			b.hp = 0 -- башни и казармы уже снесены, цель одна
		end
	end
	for _, u in ipairs(m.units) do
		u.hp = 0 -- ополчение не мешает
	end
	Sim.spawnWave(m, 1, { { class = "Spear", rank = 1, lane = 1 } }, 1)
	Sim.spawnWave(m, 2, { { class = "Spear", rank = 1, lane = 3 } }, 1) -- разные линии, чтобы не пошли друг на друга
	for _, u in ipairs(m.units) do
		if u.hp > 0 then
			local c = m.citadel[3 - u.side]
			u.x, u.z = c.x + ((u.side == 1) and -16 or 16), 0
			u.cd = 0
		end
	end
	for _ = 1, 50 do
		Sim.step(m, 0.1)
		if m.winner then
			break
		end
	end
	check(m.winner == 0, "двойной снос Цитаделей должен давать ничью, а вышло " .. tostring(m.winner))
end

-- 2 и 3. Полсотни матчей волнами с проверкой каждого удара
do
	local hits, bad, earlyGates = 0, 0, 0
	for game = 1, 50 do
		local m = Sim.newMatch()
		m.onHit = function(a, t)
			hits += 1
			if a.kind == "unit" then
				local castle = a.isMilitia and a.side or (3 - a.side)
				local aIn, tIn = Sim.inCastle(castle, a.x, a.z), Sim.inCastle(castle, t.x, t.z)
				if aIn ~= tIn and not (aIn and not a.isMilitia) then
					bad += 1
				end
			end
		end
		m.onGateOpen = function(side, lane)
			if Sim.towerAlive(m, side, lane) then
				earlyGates += 1
			end
		end
		m.buildingHpMult = Config.Army.buildingHpMult
		Sim.buildBases(m)
		Sim.startWar(m)
		local armies = { Army.newState(), Army.newState() }
		for wave = 1, 19 do
			for side = 1, 2 do
				local st = armies[side]
				-- стороны фармят по-разному, чтобы бои шли и в поле, и во дворе
				Army.deposit(st, (side == 1 and 30 or 45) + (game % 5) * 5, "bot")
				if Army.tryOpenChoice(st, 0) then
					Army.resolve(st, 1e9, {})
				end
				Sim.spawnWave(m, side, Army.wave(st, wave), Army.multiplier(st), Config.Army.maxAlivePerLane)
			end
			for _ = 1, 600 do
				Sim.step(m, 0.1)
				if m.winner then
					break
				end
			end
			Sim.prune(m)
			if m.winner then
				break
			end
		end
	end
	check(hits > 1000, "в матчах почти нет ударов, тест ничего не проверил")
	check(bad == 0, bad .. " ударов прошло сквозь стену замка")
	check(earlyGates == 0, earlyGates .. " ворот открылось при живых башнях")
	print(string.format("ударов проверено: %d", hits))
end

-- Стены: отрезок, срезающий угол замка, блокируется при любой длине, хотя оба конца снаружи
-- (отчёты dot 103 и 109: короткий срез в 1,8 стада проходил на всех 12 углах)
do
	local m = Sim.newMatch()
	Sim.buildBases(m)
	local Map = Config.Map
	local R = Map.CastleApothem - 1
	local corner = R / math.cos(math.rad(30))
	for side = 1, 2 do
		local f = side == 1 and -1 or 1
		for k = 0, 5 do
			local a = math.rad(30 + 60 * k)
			local ux, uz = math.cos(a), math.sin(a)
			for _, len in ipairs({ 0.6, 1.8, 5, 12 }) do
				-- середина отрезка чуть внутри угла, концы снаружи
				local depth = len * 0.1
				local mx, mz = f * Map.CastleX + ux * (corner - depth), uz * (corner - depth)
				local ax, az, bx, bz = mx - uz * len / 2, mz + ux * len / 2, mx + uz * len / 2, mz - ux * len / 2
				check(not Sim.inCastle(side, ax, az) and not Sim.inCastle(side, bx, bz) and Sim.inCastle(side, mx, mz), "срез угла построен верно")
				check(Sim.walled(m, 1, ax, az, bx, bz), string.format("срез угла %d замка %d длиной %.1f блокируется", k, side, len))
			end
		end
	end

	-- Ворота: закрытые не пускают, открытые пускают через проём; дальше сквозь глухую стену — нельзя
	local gx, gz = -Map.GateX[2], Map.GateZ[2]
	check(Sim.walled(m, 2, gx + 6, gz, gx - 6, gz), "закрытые ворота не пускают")
	m.gateOpen[1][2] = true
	check(not Sim.walled(m, 2, gx + 6, gz, gx - 6, gz), "открытые ворота пускают через проём")
	check(Sim.walled(m, 2, gx + 6, gz + 25, gx - 6, gz + 25), "рядом с открытыми воротами стена глухая")
	check(Sim.walled(m, 2, gx + 6, gz, -Map.CastleX - R - 6, gz), "через проём и дальше сквозь заднюю стену нельзя")

	-- Начало и конец ровно на грани: внутрь и изнутри через глухую стену нельзя, наружу от грани и вдоль — можно
	local wall = -Map.CastleX + R -- передняя грань левого замка
	check(Sim.walled(m, 2, wall, gz + 25, wall - 4, gz + 25), "с грани внутрь нельзя")
	check(Sim.walled(m, 2, wall - 4, gz + 25, wall, gz + 25), "изнутри на грань нельзя")
	check(not Sim.walled(m, 2, wall, gz + 25, wall + 4, gz + 25), "с грани наружу можно")
	check(not Sim.walled(m, 2, wall + 4, gz + 25, wall, gz + 25), "снаружи до грани можно")
	check(not Sim.walled(m, 2, wall, gz, wall - 4, gz), "с грани через открытые ворота можно")

	-- Сверка с медленным перебором точек на случайных отрезках (все ворота закрыты)
	local m2 = Sim.newMatch()
	Sim.buildBases(m2)
	math.randomseed(5)
	local wrong = 0
	for _ = 1, 20000 do
		local ax, az = math.random() * 640 - 320, math.random() * 320 - 160
		local t, len = math.random() * math.pi * 2, math.random() * 40
		local bx, bz = ax + math.cos(t) * len, az + math.sin(t) * len
		local slow = false
		for side = 1, 2 do
			local ia = Sim.inCastle(side, ax, az)
			for i = 1, 100 do
				if Sim.inCastle(side, ax + (bx - ax) * i / 100, az + (bz - az) * i / 100) ~= ia then
					slow = true
				end
			end
		end
		-- перебор может пропустить тончайший срез, но найденное им обязан видеть и точный расчёт
		if slow and not Sim.walled(m2, 1, ax, az, bx, bz) then
			wrong += 1
		end
	end
	check(wrong == 0, "точный расчёт стен пропустил " .. wrong .. " пересечений")
end

-- Долг ровно в 1,5 с — это 15 шагов до новой волны, а не 14; недобранный шаг не засчитывается
do
	local acc, n = 1.5, 0
	while Sim.stepDue(acc, 0.1) do
		acc -= 0.1
		n += 1
	end
	check(n == 15, "1,5 с боя — 15 шагов, вышло " .. n)
	check(not Sim.stepDue(0.0999, 0.1), "неполный шаг не засчитывается")
end

-- Разбег кабана: удар ровно по метке, и быстрый кабан никого не перепрыгивает между шагами
do
	local Combat = require("../src/shared/HeroCombat").new(Config)
	local len = Combat.dashLength(55, 0.45)
	local half = Combat.DASH_WIDTH / 2
	local function hit(along, side, dy)
		local done = 0
		for t = 1, 5 do
			local to = math.min(5.5 * t, 55 * 0.45)
			if Combat.inDash(along, side, dy or 0, 1, 0, done, to, len) then
				return true
			end
			done = to
		end
		return false
	end
	for along = 0, math.floor(len) do
		check(hit(along, half - 0.1) and hit(along, 0.1 - half), "в полосе разбега на " .. along .. " кабан задевает")
		check(not hit(along, half + 0.1) and not hit(along, -half - 0.1), "шаг из полосы на " .. along .. " спасает")
	end
	check(not hit(len + 0.1, 0) and not hit(-0.1, 0), "за концами полосы безопасно")
	check(not hit(10, 0, 5), "кабана можно перепрыгнуть")
end

-- Рывок кабана не проходит сквозь гору: на всём пути земля поднимается полого, а в крутой склон он упирается
do
	local Geo = require("../src/shared/MapGeo").new(Config)
	local stopped, full, steep = 0, 0, 0
	for x = -270, 270, 15 do
		for z = -140, 140, 20 do
			for k = 0, 7 do
				local a = k / 8 * math.pi * 2
				local dx, dz = math.cos(a), math.sin(a)
				local run = Geo.dashRun(x, z, dx, dz, 24)
				local prev = Geo.walkHeight(x, z)
				for d = 1, run do
					local h = Geo.walkHeight(x + dx * d, z + dz * d)
					if h - prev > 1.4 + 1e-6 then
						steep += 1
					end
					prev = h
				end
				if run >= 24 then full += 1 else stopped += 1 end
			end
		end
	end
	check(steep == 0, "рывок прошёл сквозь крутой склон: " .. steep)
	check(stopped > 0 and full > 0, "у гор рывок короче, на ровном месте полный")
end

-- Толкучка у стены замка не вдавливает бойцов внутрь (отчёт dot 172)
do
	local m = Sim.newMatch()
	Sim.buildBases(m)
	local wall = -Config.Map.CastleX + Config.Map.CastleApothem - 1
	local z = Config.Map.GateZ[2] + 25
	local st = Army.newState(1)
	for w = 1, 3 do
		Sim.spawnWave(m, 1, Army.wave(st, w), 1, 99, 1)
	end
	local n = 0
	for _, u in ipairs(m.units) do
		u.x, u.z, u.lane = wall + 0.2 + (n % 2) * 0.3, z + n * 0.1, 2
		n += 1
	end
	local bad = 0
	for _ = 1, 20 do
		Sim.step(m, 0.1)
		for _, u in ipairs(m.units) do
			if u.hp > 0 and Sim.inCastle(1, u.x, u.z) then
				bad += 1
			end
		end
	end
	check(n >= 2 and bad == 0, "толкучка у стены: внутри оказались " .. bad .. " раз, бойцов " .. n)
end

if failed > 0 then
	error(failed .. " проверок не прошло")
end
print("все правила соблюдены")
