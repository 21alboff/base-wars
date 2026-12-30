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
-- Облик растёт с уровнем армии и никогда не откатывается; гиганты выходят только под конец и только старшая конница
for class, looks in pairs(A.looks) do
	check(Config.Classes[class] ~= nil and looks[1] == 1, "облик " .. class .. " начинается с обычного")
	for lv = 2, 9 do
		check(Army.look(class, 4, lv) >= Army.look(class, 4, lv - 1), "облик " .. class .. " не откатывается")
	end
end
check(Army.look("Cavalry", 2, 7) == 2 and Army.look("Cavalry", 2, 8) == 3, "гиганты с восьмого уровня армии")
check(Army.look("Cavalry", 1, 9) == 2 and Army.look("Siege", 3, 9) == 1, "младшая конница не гигант, у осады облик один")
for _, u in ipairs(w) do
	check(u.look == 1, "первая волна — обычные бойцы")
end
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
check(Army.scales(st).building == 1 and Army.scales(st).damage == 0 and Army.scales(st).armor == 0, "второе решение подняло урон по зданиям")

-- Время вышло, никто не выбрал: самая слабая шкала, при равенстве карточка левее
Army.deposit(st, P3 - 10, "p1")
Army.tryOpenChoice(st, 0)
check(Army.resolve(st, A.choiceTime - 0.1, { "p1" }) == nil, "таймер ещё идёт")
check(Army.resolve(st, A.choiceTime, { "p1" }) == 1, "по таймеру левая из самых слабых")
do
	local idle = Army.newState()
	local got = {}
	for _ = 1, 6 do
		Army.deposit(idle, 1000, "p")
		Army.tryOpenChoice(idle, 0)
		table.insert(got, Army.resolve(idle, A.choiceTime, { "p" }))
	end
	local s = Army.scales(idle)
	check(s.damage == 2 and s.building == 2 and s.armor == 2, "молчащий игрок растёт ровно: " .. table.concat(got))
end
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
	check(Army.winningOption(s2, {}) == 1, "ушли оба: старые голоса не в счёт, самая слабая шкала")
end

do -- вышел и вернулся: объект игрока новый, UserId тот же — вклад цел
	local back = Army.newState(2)
	local before, after, mate = { UserId = 7 }, { UserId = 7 }, { UserId = 8 }
	Army.deposit(back, 500, before)
	Army.deposit(back, 1, mate)
	Army.tryOpenChoice(back, 0)
	Army.vote(back, after, 2)
	Army.vote(back, mate, 1)
	check(Army.givenBy(back, after) == 500 and Army.dispute(back, { after, mate }).who == after, "вернувшийся не потерял вклад")
	check(Army.resolve(back, 1, { after, mate }) == 2, "и решает спор")
end

-- 2х2: разные голоса — решает тот, кто сдал больше за этот уровень
Army.deposit(st, 30, "a")
Army.deposit(st, 50, "b")
Army.tryOpenChoice(st, 0)
Army.vote(st, "a", 1)
check(Army.resolve(st, 1, { "a", "b" }) == nil, "ждём второго игрока")
Army.vote(st, "b", 2)
local why = Army.dispute(st, { "a", "b" })
check(why and why.who == "b" and why.given == st.given.b and why.other == (st.given.a or 0), "спор: победил b, вклад назван")
do
	local tie = Army.newState(2)
	Army.deposit(tie, 100, "a")
	Army.deposit(tie, 100, "b")
	Army.tryOpenChoice(tie, 0)
	Army.vote(tie, "a", 3)
	check(Army.dispute(tie, { "a", "b" }) == nil, "второй не выбрал: спора нет")
	Army.vote(tie, "b", 2)
	local d = Army.dispute(tie, { "a", "b" })
	check(d and d.who == nil and Army.winningOption(tie, { "a", "b" }) == 2, "вклад равный: меньший номер, победителя нет")
	Army.vote(tie, "b", 3)
	check(Army.dispute(tie, { "a", "b" }) == nil and Army.dispute(tie, { "a" }) == nil, "выбрали одно или решает один: спора нет")
end
check(Army.resolve(st, 1, { "a", "b" }) == 2, "решает тот, кто сдал больше")
check(st.level == 4, "уровень 4")
-- На каждом уровне три решения, по одному на шкалу, в одном и том же порядке
for lv = 2, 9 do
	local o = A.levels[lv].options
	check(#o == 3 and o[1].scale == "damage" and o[2].scale == "building" and o[3].scale == "armor" and A.levels[lv].ask ~= nil, "три решения на уровне " .. lv)
end
do
	local s8 = Army.newState()
	s8.level = 9
	for lv = 2, 9 do
		s8.picks[lv] = 3
	end
	check(Army.scales(s8).armor == 8, "все решения в одну шкалу: 8 очков")
	for w = 1, 3 do
		local n, there = 0, false
		for _, u in ipairs(Army.wave(s8, w)) do
			if u.rank == 4 then
				n += 1
				there = u.lane == w
			end
		end
		check(n == 1 and there, "легенда одна на волну, линия " .. w)
	end
	s8.level = 8
	local fresh = 0
	for _, u in ipairs(Army.wave(s8, 1)) do
		fresh += u.fresh and 1 or 0
	end
	check(fresh == 3, "боец последнего решения помечен на каждой линии")
	-- шкалы в бою: урон усиливает, прочность гасит, лишняя прочность не даёт ничего
	local function sc(d, a)
		return { damage = d, building = 0, armor = a }
	end
	check(Sim.edge(sc(0, 0), sc(0, 0)) == 1 and Sim.edge(sc(3, 0), sc(0, 0)) > 1.3, "очки урона усиливают удар")
	check(Sim.edge(sc(3, 0), sc(0, 3)) < 1, "равная прочность гасит урон с запасом")
	check(Sim.edge(sc(0, 0), sc(0, 5)) == 1 and Sim.edge(sc(2, 0), sc(0, 5)) == Sim.edge(sc(2, 0), sc(0, 2)), "прочность сверх урона врага не работает")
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

-- Гиганты с флагом проходят в ворота (мостовая в проёме на 2 стада выше основания стены), легенда выше обычного гиганта
do
	local HDAssets = require("../src/shared/HDAssets")
	local clear = Config.Map.GateHeight - 2
	check(A.giantTop + 0.5 <= clear, "гигант с флагом не проходит под перемычкой ворот")
	for _, race in ipairs({ "Kingdom", "Midnight", "Pirates", "Temple" }) do
		local h = HDAssets[race .. "_Cavalry_3"].height
		local plain, legend = h * (1 + Config.RankScale), math.min(h * (1 + Config.RankScale * 3), A.giantTop)
		check(plain < A.giantTop and legend > plain * 1.05, race .. ": легенда не выше обычного гиганта")
	end
end

-- Лёгкий не обгоняет того, кто сдал меньше; сравнялся по золоту — снова до maxLead. Средний, как раньше, до 3 уровней
do
	local L = Config.Bot.levels
	local bot, player = Army.newState(1), Army.newState(1)
	Army.deposit(bot, 100, "bot")
	Army.deposit(player, 40, "a")
	check(Army.tooFarAhead(L.easy, bot, player), "Лёгкий обогнал игрока, который сдал меньше")
	check(not Army.tooFarAhead(L.normal, bot, player), "Средний ждёт отставшего игрока")
	player.level = 2
	check(not Army.tooFarAhead(L.easy, bot, player), "Лёгкий не догоняет игрока")
	player.level = 1
	Army.deposit(player, 60, "a")
	check(not Army.tooFarAhead(L.easy, bot, player), "Лёгкий ждёт игрока, который сдал столько же")
	bot.level = 2
	check(Army.tooFarAhead(L.easy, bot, player), "Лёгкий ушёл дальше maxLead")
	check(not Army.tooFarAhead(nil, bot, player), "сторона без бота никого не ждёт")
end

if failed == 0 then
	print("казна и уровни армии работают")
else
	print("провалено проверок: " .. failed)
	os.exit(1)
end
