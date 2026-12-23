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
check(not Army.vote(st, "p1", 4), "несуществующий вариант отклонён")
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
-- Что делают решения: собираем армию из одного решения уровня
local function with(level, find)
	local s3 = Army.newState()
	s3.level = level
	for i, o in ipairs(A.levels[level].options) do
		if find(o) then
			s3.picks[level], s3.since = i, { [level] = 5 }
			return s3, o
		end
	end
	error("на уровне " .. level .. " нет такого решения")
end
local function count(wave, ok)
	local n = 0
	for _, u in ipairs(wave) do
		n += ok(u) and 1 or 0
	end
	return n
end
do
	local s3, o = with(4, function(o) return o.rush end)
	local size = #o.rush.add * 3
	check(#Army.wave(s3, 5) == 9 and #Army.wave(s3, 6) == 9 + size, "подмога выходит со следующей волны")
	check(#Army.wave(s3, 5 + o.rush.waves) == 9 + size and #Army.wave(s3, 6 + o.rush.waves) == 9, "и ровно заявленное число волн")
	check(count(Army.wave(s3, 6), function(u) return u.fresh end) == size, "подмога помечена как новое решение")
	local s4, o4 = with(3, function(o) return o.up and o.style == "defence" end)
	check(count(Army.wave(s4, 1), function(u) return u.class == o4.up.class and u.fresh and u.hp == 1 + o4.up.hp end) == 6, "усилен только выбранный вид бойцов")
	check(count(Army.wave(s4, 1), function(u) return u.class ~= o4.up.class and u.hp == 1 and not u.fresh end) == 3, "остальные прежние")
	local s5 = with(5, function(o) return o.add and o.add[1].banner end)
	check(count(Army.wave(s5, 1), function(u) return u.banner end) == 3, "знаменосец на каждой линии")
	local s8 = with(8, function(o) return o.add and o.add[1].rotate end)
	for w = 1, 3 do
		check(count(Army.wave(s8, w), function(u) return u.rank == 4 and u.lane == w end) == 1
			and count(Army.wave(s8, w), function(u) return u.rank == 4 end) == 1, "легенда одна на волну, линия " .. w)
	end
	local m = Sim.newMatch()
	Sim.buildBases(m)
	local t = m.towers[1][1]
	t[1].hp, t[2].hp = 0, t[2].maxHp * 0.5
	check(Sim.repairTowers(m, 1, 0.4) == 1 and t[1].hp == 0 and math.abs(t[2].hp - t[2].maxHp * 0.9) < 1e-6, "починка: павшая башня не встаёт")
	Sim.repairTowers(m, 1, 1)
	check(t[2].hp == t[2].maxHp, "починка не выше полной прочности")
end

-- На каждом уровне три решения: атака, ровно, оборона
for lv = 2, 9 do
	local o = A.levels[lv].options
	check(#o == 3 and o[1].style == "attack" and o[2].style == "balance" and o[3].style == "defence" and A.levels[lv].ask ~= nil, "три решения на уровне " .. lv)
end
local full = Army.newState()
for lv = 2, 9 do
	Army.deposit(full, A.levels[lv].price, "p")
	check(Army.tryOpenChoice(full, 0), "выбор уровня " .. lv)
	Army.vote(full, "p", 3)
	Army.resolve(full, 0, { "p" })
end
check(full.level == 9 and full.treasury == 0, "9 уровень")
Army.deposit(full, 1000, "p")
check(not Army.tryOpenChoice(full, 0), "выше 9 уровня не растёт")
check(math.abs(Army.multiplier(full) - (1 + 8 * 0.06)) < 1e-9, "сила 9 уровня")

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
