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

-- Стены: отрезок, срезающий угол замка, блокируется, хотя оба конца снаружи (отчёт dot 103)
do
	local m = Sim.newMatch()
	Sim.buildBases(m)
	local found, blocked = 0, 0
	for x = -260, 260, 1.5 do
		for z = -200, 200, 1.5 do
			for _, d in ipairs({ { 3.5, 3.5 }, { 3.5, -3.5 } }) do
				local ax, az, bx, bz = x - d[1] / 2, z - d[2] / 2, x + d[1] / 2, z + d[2] / 2
				for side = 1, 2 do
					if not Sim.inCastle(side, ax, az) and not Sim.inCastle(side, bx, bz) and Sim.inCastle(side, x, z) then
						found += 1
						if Sim.walled(m, 1, ax, az, bx, bz) then
							blocked += 1
						end
					end
				end
			end
		end
	end
	check(found > 0 and blocked == found, string.format("срез угла замка блокируется (%d из %d)", blocked, found))
end

if failed > 0 then
	error(failed .. " проверок не прошло")
end
print("все правила соблюдены")
