-- Проверка правил боя без Studio: luau tests/rules.luau
-- 1. Обе Цитадели пали в один шаг боя: ничья.
-- 2. Никто снаружи не бьёт цель, стоящую во дворе замка (сквозь стену), и ополчение не бьёт из двора наружу.
-- 3. Ворота линии открываются только после падения всех её башен.
local Config = require("../src/shared/Config")
local Sim = require("../src/shared/BattleSim").new(Config)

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
	Sim.beginTurn(m, 1)
	-- по одному сильному юниту у каждой Цитадели, обе Цитадели на последнем издыхании
	for side = 1, 2 do
		m.citadel[side].hp = 1
		m.lastStandUsed[side] = true
	end
	for _, b in ipairs(m.buildings) do
		if b.btype ~= "Citadel" then
			b.hp = 0 -- башни и казармы уже снесены, цель одна
		end
	end
	local army = { { { class = "Spear", rank = 1, lane = 1 } }, { { class = "Spear", rank = 1, lane = 3 } } } -- разные линии, чтобы не пошли друг на друга
	Sim.startBattle(m, army)
	for _, u in ipairs(m.units) do
		if not u.isMilitia then
			local c = m.citadel[3 - u.side]
			u.x, u.z = c.x + ((u.side == 1) and -16 or 16), 0
			u.cd = 0
		else
			u.hp = 0
		end
	end
	local done = false
	for _ = 1, 50 do
		done = Sim.step(m, 0.1)
		if done then
			break
		end
	end
	check(done and m.winner == 0, "двойной снос Цитаделей должен давать ничью, а вышло " .. tostring(m.winner))
end

-- 2 и 3. Сотня матчей ботов с проверкой каждого удара
do
	local hits, bad, earlyGates = 0, 0, 0
	for _ = 1, 100 do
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
		Sim.buildBases(m)
		for turn = 1, Config.MaxTurns do
			Sim.beginTurn(m, turn)
			local a1, s1 = Sim.botDraft(m, 1)
			local a2, s2 = Sim.botDraft(m, 2)
			Sim.setCarry(m, 1, s1)
			Sim.setCarry(m, 2, s2)
			Sim.startBattle(m, { a1, a2 })
			local t, done = 0, false
			while t < Config.BattleTime and not done do
				done = Sim.step(m, 0.1)
				t += 0.1
			end
			Sim.endBattle(m)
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

if failed > 0 then
	error(failed .. " проверок не прошло")
end
print("все правила соблюдены")
