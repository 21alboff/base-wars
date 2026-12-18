-- Казна, уровни армии и волны без Studio: luau tests/army.luau
-- В конце прогоняет полный матч «Главнокомандующего» бот против бота: 5 ходов волнами.
local Config = require("../src/shared/Config")
local Army = require("../src/shared/Army").new(Config)
local Sim = require("../src/shared/BattleSim").new(Config)
local A = Config.Army

local failed = 0
local function check(ok, text)
	if not ok then
		failed += 1
		print("ОШИБКА: " .. text)
	end
end

-- Старт: 1 уровень, волна 2 копейщика + 1 лучница на каждую линию
local st = Army.newState()
local w = Army.wave(st, 1)
check(#w == 9, "стартовая волна 3 бойца на 3 линии")
check(Army.multiplier(st) == 1, "сила на 1 уровне 100%")
local P2, P3 = A.levels[2].price, A.levels[3].price
check(Army.nextPrice(st) == P2, "2 уровень стоит " .. P2)
check(Army.maxLevel() == 9, "потолок 9 уровень")

-- Пока не хватает, выбор не открывается
Army.deposit(st, P2 - 1, "p1")
check(not Army.tryOpenChoice(st, 0), (P2 - 1) .. " золота мало")
Army.deposit(st, 11, "p1")
check(Army.tryOpenChoice(st, 0), (P2 + 10) .. " золота: выбор открыт")
check(not Army.tryOpenChoice(st, 0), "второй раз не открывается")
check(Army.resolve(st, 1, { "p1" }) == nil, "без голоса и до конца таймера выбор открыт")
check(Army.vote(st, "p1", 2), "голос принят")
check(not Army.vote(st, "p1", 3), "несуществующий вариант отклонён")
check(Army.resolve(st, 1, { "p1" }) == 2, "выбран второй вариант")
check(st.level == 2 and st.treasury == 10, "уровень 2, в казне остаток 10")
check(#Army.wave(st, 2) == 12, "вторая лучница: 4 бойца на линию")
check(math.abs(Army.multiplier(st) - 1.06) < 1e-9, "+6% за уровень")

-- Время вышло, никто не выбрал: первый вариант
Army.deposit(st, P3 - 10, "p1")
Army.tryOpenChoice(st, 0)
check(Army.resolve(st, A.choiceTime - 0.1, { "p1" }) == nil, "таймер ещё идёт")
check(Army.resolve(st, A.choiceTime, { "p1" }) == 1, "по таймеру первый вариант")
check(st.level == 3 and st.treasury == 0, "уровень 3")

-- 2х2: голос вышедшего напарника не решает выбор (отчёт dot 63)
do
	local s2 = Army.newState()
	Army.deposit(s2, P2, "left")
	Army.deposit(s2, 10, "stay")
	Army.tryOpenChoice(s2, 0)
	Army.vote(s2, "left", 2)
	Army.vote(s2, "stay", 1)
	check(Army.winningOption(s2, { "stay" }) == 1, "голос вышедшего напарника не считается")
	Army.vote(s2, "stay", 2)
	check(Army.winningOption(s2, {}) == 1, "ушли оба: старые голоса не в счёт, первый вариант")
end

-- 2х2: разные голоса — решает тот, кто сдал больше за этот уровень
Army.deposit(st, 30, "a")
Army.deposit(st, 50, "b")
Army.tryOpenChoice(st, 0)
Army.vote(st, "a", 1)
check(Army.resolve(st, 1, { "a", "b" }) == nil, "ждём второго игрока")
Army.vote(st, "b", 2)
check(Army.resolve(st, 1, { "a", "b" }) == 2, "решает тот, кто сдал больше")
check(st.level == 4, "уровень 4")
local banners = 0
for _, u in ipairs(Army.wave(st, 1)) do
	if u.banner then
		banners += 1
	end
end
check(banners == 3, "знаменосец на каждой линии")

-- До 9 уровня: легенда одна на волну, ветераны, бонус +10%
local full = Army.newState()
local picks = { [2] = 1, [3] = 2, [4] = 1, [5] = 1, [6] = 1, [7] = 2, [8] = 1, [9] = 1 }
for lv = 2, 9 do
	Army.deposit(full, A.levels[lv].price, "p")
	check(Army.tryOpenChoice(full, 0), "выбор уровня " .. lv)
	Army.vote(full, "p", picks[lv])
	Army.resolve(full, 0, { "p" })
end
check(full.level == 9 and full.treasury == 0, "9 уровень за 1150")
Army.deposit(full, 1000, "p")
check(not Army.tryOpenChoice(full, 0), "выше 9 уровня не растёт")
local wave = Army.wave(full, 1)
local legends, lanes = 0, {}
for _, u in ipairs(wave) do
	if u.rank == 4 then
		legends += 1
		lanes[u.lane] = true
	end
end
check(legends == 1 and lanes[1], "легенда одна на волну, первая волна по верхней линии")
for _, u in ipairs(Army.wave(full, 2)) do
	if u.rank == 4 then
		check(u.lane == 2, "вторая волна: легенда по центру")
	end
end
check((#wave - 1) / 3 == 10, "на 9 уровне 10 бойцов на линию плюс легенда")
check(math.abs(Army.multiplier(full) - (1 + 8 * 0.06 + 0.10)) < 1e-9, "сила 9 уровня 158%")

-- Ветераны: рекруты становятся рангом II
local vet = Army.newState()
for lv = 2, 8 do
	Army.deposit(vet, A.levels[lv].price, "p")
	Army.tryOpenChoice(vet, 0)
	Army.vote(vet, "p", lv == 8 and 2 or 1)
	Army.resolve(vet, 0, { "p" })
end
local recruits = 0
for _, u in ipairs(Army.wave(vet, 1)) do
	if u.rank == 1 then
		recruits += 1
	end
end
check(recruits == 0, "ветераны: рекрутов не осталось")

------------------------------------------------------------------
-- Полный матч волнами: бот против бота
------------------------------------------------------------------
local function playMatch(farmA, farmB)
	local m = Sim.newMatch()
	m.buildingHpMult = A.buildingHpMult
	Sim.buildBases(m)
	Sim.startWar(m)
	local armies = { Army.newState(), Army.newState() }
	local farm = { farmA, farmB }
	m.onKill = function(e)
		if e.kind == "building" and (e.btype == "Tower" or e.btype == "GateTower") then
			Army.deposit(armies[3 - e.side], A.towerIncome)
		end
	end
	local waveIndex, peak = 0, 0
	local dt = 0.1
	for turn = 1, A.turns or 5 do
		m.turn = turn
		for side = 1, 2 do
			Sim.refillMilitia(m, side)
		end
		for _ = 1, Army.wavesIn(turn) do
			waveIndex += 1
			for side = 1, 2 do
				local s = armies[side]
				Army.deposit(s, A.waveIncome + farm[side])
				while Army.tryOpenChoice(s, 0) do
					Army.vote(s, "bot", Army.botPick(s))
					Army.resolve(s, 0, {})
				end
				Sim.spawnWave(m, side, Army.wave(s, waveIndex), Army.multiplier(s), A.maxAlivePerLane)
			end
			for _ = 1, A.waveEvery / dt do
				Sim.step(m, dt)
				if m.winner then
					break
				end
			end
			Sim.prune(m)
			peak = math.max(peak, #m.units)
			if m.winner then
				break
			end
		end
		if m.winner then
			break
		end
		for _ = 1, A.pause / dt do
			Sim.step(m, dt)
			if m.winner then
				break
			end
		end
		Sim.prune(m)
		if m.winner then
			break
		end
	end
	Sim.decideWinner(m)
	return m.winner, armies, peak, m.turn
end


math.randomseed(7)
local N = 20
local wins = { [0] = 0, 0, 0 }
local peakMax, levels, turnsSum = 0, { 0, 0 }, 0
local N_SHORT = 0
for _ = 1, N do
	local winner, armies, peak, turns = playMatch(A.botFarmPerWave, A.botFarmPerWave)
	wins[winner] += 1
	peakMax = math.max(peakMax, peak)
	levels[1] += armies[1].level
	levels[2] += armies[2].level
	turnsSum += turns
	if turns < 4 then
		N_SHORT += 1
	end
end
print(string.format("Равные боты, %d матчей: синие %d, красные %d, ничьи %d. Средний уровень армии %.1f / %.1f, ходов %.1f, пик бойцов %d",
	N, wins[1], wins[2], wins[0], levels[1] / N, levels[2] / N, turnsSum / N, peakMax))
check(N_SHORT <= N * 0.2, "матч между равными редко кончается раньше 4 хода")
check(peakMax <= 2 * 3 * A.maxAlivePerLane + 4 + 2, "бойцов на поле не больше предела")

-- Кто лучше фармит, тот чаще побеждает
local farmWins = 0
for _ = 1, N do
	local winner = playMatch(A.botFarmPerWave * 2, 0)
	if winner == 1 then
		farmWins += 1
	end
end
print(string.format("Сильный фарм против пустого леса: побед %d из %d", farmWins, N))
check(farmWins >= N * 0.6, "фарм должен давать заметное преимущество")

if failed == 0 then
	print("казна и уровни армии работают")
else
	print("провалено проверок: " .. failed)
	os.exit(1)
end
