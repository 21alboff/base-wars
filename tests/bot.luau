-- Бот-соперник без Studio: luau tests/bot.luau
-- Проверяет мозг бота (Shared/BotBrain) и гоняет полные матчи «Главнокомандующего» бот против бота:
-- волны, казна, лес, пушка, укрепление башен и Рог — те же правила, что на сервере.
local Config = require("../src/shared/Config")
local Geo = require("../src/shared/MapGeo").new(Config)
local Army = require("../src/shared/Army").new(Config)
local Sim = require("../src/shared/BattleSim").new(Config)
local HeroLevels = require("../src/shared/HeroLevels")
local Brain = require("../src/shared/BotBrain").new(Config, HeroLevels)
local A = Config.Army
local LD = Config.LaneDefense
local CC = Config.Creeps

local failed = 0
local function check(ok, text)
	if not ok then
		failed += 1
		print("ОШИБКА: " .. text)
	end
end

local function seeded(seed)
	local s = seed
	return function()
		s = (s * 1103515245 + 12345) % 2147483648
		return s / 2147483648
	end
end

------------------------------------------------------------------
-- Карта бота
------------------------------------------------------------------
for side = 1, 2 do
	local w = Brain.world(Geo, side)
	check(w.inCastle(w.altar.x, w.altar.z), "алтарь в замке, сторона " .. side)
	check(w.inCastle(w.treasury.x, w.treasury.z), "казна в замке")
	for lane = 1, 3 do
		local g = w.gates[lane]
		check(w.inCastle(g.inside.x, g.inside.z), "точка у ворот изнутри в замке, линия " .. lane)
		check(not w.inCastle(g.outside.x, g.outside.z), "точка у ворот снаружи вне замка, линия " .. lane)
		check(not w.inCastle(w.cannons[lane].x, w.cannons[lane].z), "пушка вне замка")
	end
	for i, c in ipairs(w.camps) do
		check(not w.inCastle(c.x, c.z), "кэмп " .. i .. " вне замка")
		check((side == 1) == (c.x < 0), "кэмп " .. i .. " на своей половине")
	end
	-- дорога из замка в лес идёт через ворота
	local bot = Brain.create({ side = side, difficulty = "normal", world = w, rng = seeded(1) })
	local path = Brain.route(bot, w.camps[1])
	check(#path == 3, "из замка в лес три отрезка: изнутри ворот, снаружи, кэмп")
end

------------------------------------------------------------------
-- Лестница кэмпов: героем 1 уровня бот не берёт все шесть
------------------------------------------------------------------
do
	local w = Brain.world(Geo, 1)
	for _, diff in ipairs(Config.Bot.order) do
		local bot = Brain.create({ side = 1, difficulty = diff, world = w, rng = seeded(2) })
		local n = 0
		for i = 1, #w.camps do
			if Brain.canTake(bot, i) then
				n += 1
			end
		end
		check(n >= 1 and n <= 3, diff .. ": на 1 уровне бот идёт в 1–3 кэмпа, а не во все (" .. n .. ")")
		bot.level = 10
		local n10 = 0
		for i = 1, #w.camps do
			if Brain.canTake(bot, i) then
				n10 += 1
			end
		end
		check(n10 == #w.camps, diff .. ": на 10 уровне все кэмпы по силам")
	end
	local easy = Brain.create({ side = 1, difficulty = "easy", world = w, rng = seeded(3) })
	local hard = Brain.create({ side = 1, difficulty = "hard", world = w, rng = seeded(3), class = easy.class })
	check(Brain.clearTime(easy, 1) > Brain.clearTime(hard, 1), "лёгкий бот возится с кэмпом дольше сложного")
	local t1 = Brain.clearTime(hard, 1)
	check(t1 > 8 and t1 < 40, string.format("волков сложный бот 1 уровня бьёт 8–40 с (%.1f)", t1))
end

------------------------------------------------------------------
-- Выбор уровней армии
------------------------------------------------------------------
do
	local w = Brain.world(Geo, 1)
	local hard = Brain.create({ side = 1, difficulty = "hard", world = w, rng = seeded(4) })
	-- у врага одни всадники: против них копейщик (3 уровень: копейщик или всадник)
	local wave = {}
	for _ = 1, 9 do
		table.insert(wave, { class = "Cavalry", rank = 1, lane = 1 })
	end
	check(Brain.pick(hard, 3, A.levels[3].options, wave, 6) == 1, "сложный бот против всадников берёт копейщика")
	-- у врага одни копейщики: всадник от копий проигрывает, лучница их не боится
	local spears = {}
	for _ = 1, 9 do
		table.insert(spears, { class = "Spear", rank = 1, lane = 1 })
	end
	check(Brain.pick(hard, 3, A.levels[3].options, spears, 6) == 1, "сложный бот против копейщиков не берёт всадника")
	check(Brain.pick(hard, 8, A.levels[8].options, spears, 6) ~= nil, "8 уровень выбирается")
	local normal = Brain.create({ side = 1, difficulty = "normal", world = w, rng = seeded(4) })
	for lv = 2, Army.maxLevel() do
		local p = Brain.pick(normal, lv, A.levels[lv].options, wave, 6)
		check(A.levels[lv].options[p] ~= nil, "средний бот выбирает существующий вариант на уровне " .. lv)
	end
end

------------------------------------------------------------------
-- Защита линии: пушка, укрепление, Рог
------------------------------------------------------------------
do
	local w = Brain.world(Geo, 1)
	local log = {}
	local hooks = {
		sit = function(lane) table.insert(log, "sit" .. lane) end,
		stand = function() table.insert(log, "stand") end,
		fortify = function(lane) table.insert(log, "fortify" .. lane) end,
		horn = function(lane) table.insert(log, "horn" .. lane) end,
		deposit = function(g) table.insert(log, "deposit" .. g) end,
	}
	local function lanes(pressure, towerHp)
		local l = {}
		for lane = 1, 3 do
			l[lane] = { pressure = lane == 3 and pressure or 0, towerHp = lane == 3 and towerHp or 1, cannonOk = true, fortifyReady = true }
		end
		return l
	end
	local function run(bot, seconds, v)
		for _ = 1, seconds * 10 do
			Brain.update(bot, 0.1, v)
		end
	end
	local function has(what)
		for _, e in ipairs(log) do
			if e == what then
				return true
			end
		end
		return false
	end
	-- сложный: на нижнюю линию давят 10 врагов, башни на 40% — укрепить и за пушку
	local hard = Brain.create({ side = 1, difficulty = "hard", world = w, rng = seeded(5), hooks = hooks })
	run(hard, 40, { turn = 2, phase = "battle", lanes = lanes(10, 0.4), treasury = 0, nextPrice = 30 })
	check(has("fortify3"), "сложный бот укрепляет просевшую башню")
	check(has("sit3"), "сложный бот садится за пушку на трудной линии")
	check(Brain.doing(hard) == "за пушкой", "подпись: за пушкой (" .. Brain.doing(hard) .. ")")
	-- враги ушли — встаёт
	run(hard, Config.Bot.calmLeave + 2, { turn = 2, phase = "battle", lanes = lanes(0, 0.4), treasury = 0, nextPrice = 30 })
	check(has("stand"), "без врагов бот встаёт из-за пушки")
	-- средний на той же линии садится за пушку, но не укрепляет
	log = {}
	local normal = Brain.create({ side = 1, difficulty = "normal", world = w, rng = seeded(5), hooks = hooks })
	run(normal, 40, { turn = 2, phase = "battle", lanes = lanes(10, 0.4), treasury = 0, nextPrice = 30 })
	check(has("sit3") and not has("fortify3"), "средний садится за пушку и не укрепляет")
	-- лёгкий не защищает линию
	log = {}
	local easy = Brain.create({ side = 1, difficulty = "easy", world = w, rng = seeded(5), hooks = hooks })
	run(easy, 40, { turn = 2, phase = "battle", lanes = lanes(10, 0.4), treasury = 0, nextPrice = 30 })
	check(not has("sit3"), "лёгкий бот за пушку не садится")
	-- Рог: бот с кусками реликвии сдаёт золото и трубит на самой слабой линии
	log = {}
	local horn = Brain.create({ side = 1, difficulty = "normal", world = w, rng = seeded(6), hooks = hooks })
	horn.shards = 12
	horn.pocket = 50
	run(horn, 60, { turn = 3, phase = "battle", lanes = lanes(2, 0.3), treasury = 0, nextPrice = 300, hornAllowed = true })
	check(has("deposit50"), "бот несёт 50 золота в казну")
	check(has("horn3"), "бот трубит в Рог на слабой линии")
	check(horn.stats.horns == 1, "Рог трубит один раз")
	-- в передышку бот сдаёт даже немного золота
	log = {}
	local pause = Brain.create({ side = 1, difficulty = "normal", world = w, rng = seeded(7), hooks = hooks })
	pause.pocket = 6
	run(pause, 30, { turn = 2, phase = "pause", lanes = lanes(0, 1), treasury = 0, nextPrice = 300 })
	check(has("deposit6"), "в передышку бот сдаёт золото")
	-- кэмп зачистил игрок: бот бросает этот кэмп
	local stolen = Brain.create({ side = 1, difficulty = "normal", world = w, rng = seeded(8), hooks = hooks })
	run(stolen, 2, { turn = 1, phase = "battle", lanes = lanes(0, 1), treasury = 0, nextPrice = 30 })
	local target = stolen.task and stolen.task.camp
	check(target ~= nil, "бот идёт в лес")
	if target then
		Brain.campGone(stolen, target)
		check(stolen.task == nil, "кэмп зачистил игрок — бот выбирает другой")
		check(not stolen.camps[target].alive, "зачищенный игроком кэмп помечен")
	end
end

------------------------------------------------------------------
-- Полный матч: два бота, всё как на сервере
------------------------------------------------------------------
local function playMatch(diffA, diffB, seed)
	local m = Sim.newMatch()
	m.buildingHpMult = A.buildingHpMult
	Sim.buildBases(m)
	Sim.startWar(m)
	m.hornUsed = { false, false }
	local armies = { Army.newState(), Army.newState() }
	m.onKill = function(e)
		if e.kind == "building" and (e.btype == "Tower" or e.btype == "GateTower") then
			Army.deposit(armies[3 - e.side], A.towerIncome)
		end
	end
	local rng = seeded(seed)
	local bots, gunner, fortReady, nextShot = {}, {}, {}, { 0, 0 }
	local clock = 0
	local diffs = { diffA, diffB }
	for side = 1, 2 do
		local w = Brain.world(Geo, side)
		bots[side] = Brain.create({
			side = side, difficulty = diffs[side], world = w, rng = rng,
			hooks = {
				deposit = function(gold)
					Army.deposit(armies[side], gold, "bot")
				end,
				sit = function(lane)
					gunner[side] = lane
				end,
				stand = function()
					gunner[side] = nil
				end,
				fortify = function(lane)
					local weakest = nil
					for i, t in ipairs(m.towers[side][lane]) do
						if i <= 2 and t.hp > 0 and (not weakest or t.hp < weakest.hp) then
							weakest = t
						end
					end
					if weakest then
						Sim.fortify(m, weakest, LD.fortify.duration)
						fortReady[side * 10 + lane] = clock + LD.fortify.cooldown
					end
				end,
				horn = function(lane)
					if not Sim.hornBlock(m, side) then
						m.hornUsed[side] = true
						Sim.horn(m, side, lane)
					end
				end,
			},
		})
	end
	local function view(side)
		local st = armies[side]
		local lanes = Brain.lanes(m, side, Sim, bots[side].world)
		for lane = 1, 3 do
			lanes[lane].fortifyReady = clock >= (fortReady[side * 10 + lane] or 0)
		end
		return {
			turn = m.turn, phase = m.phase, lanes = lanes,
			treasury = st.treasury, nextPrice = Army.nextPrice(st),
			hornAllowed = Sim.hornBlock(m, side) == nil,
		}
	end
	local dt = 0.1
	local cannonHits = { 0, 0 }
	local function tick()
		Sim.step(m, dt)
		clock += dt
		for side = 1, 2 do
			Brain.update(bots[side], dt, view(side))
			local lane = gunner[side]
			if lane and clock >= nextShot[side] then
				local c = bots[side].world.cannons[lane]
				local target = Sim.cannonTarget(m, side, c.x, c.z, LD.cannon.range, LD.cannon.radius)
				if target then
					nextShot[side] = clock + LD.cannon.every
					cannonHits[side] += Sim.cannonShot(m, side, target.x, target.z, LD.cannon.radius,
						LD.cannon.base + LD.cannon.perTurn * (m.turn - 1))
				end
			end
			local st = armies[side]
			while Army.tryOpenChoice(st, 0) do
				local lv = st.choice.level
				local enemyTowers = 0
				for l = 1, 3 do
					for _, t in ipairs(m.towers[3 - side][l]) do
						if t.hp > 0 then
							enemyTowers += 1
						end
					end
				end
				Army.vote(st, "bot", Brain.pick(bots[side], lv, A.levels[lv].options, Army.wave(armies[3 - side], 1), enemyTowers))
				Army.resolve(st, 0, {})
			end
		end
	end
	local waveIndex = 0
	for turn = 1, A.turns do
		m.turn = turn
		m.phase = "battle"
		for side = 1, 2 do
			Sim.refillMilitia(m, side)
		end
		for _ = 1, Army.wavesIn(turn) do
			waveIndex += 1
			for side = 1, 2 do
				Army.deposit(armies[side], A.waveIncome)
				Sim.spawnWave(m, side, Army.wave(armies[side], waveIndex), Army.multiplier(armies[side]), A.maxAlivePerLane)
				Sim.hornWave(m, side)
			end
			for _ = 1, A.waveEvery / dt do
				tick()
				if m.winner then
					break
				end
			end
			Sim.prune(m)
			if m.winner then
				break
			end
		end
		if m.winner or turn == A.turns then
			break
		end
		m.phase = "pause"
		for _ = 1, A.pause / dt do
			tick()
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
	m.phase = "ended"
	return m.winner, bots, armies, cannonHits, m.turn
end

local t0 = os.clock()
local results = {}
local matches = {
	{ "normal", "normal", 11 },
	{ "hard", "easy", 12 },
	{ "easy", "hard", 13 },
	{ "hard", "normal", 14 },
}
for _, mt in ipairs(matches) do
	local winner, bots, armies, hits, lastTurn = playMatch(mt[1], mt[2], mt[3])
	local line = {}
	for side = 1, 2 do
		local b, st = bots[side], armies[side]
		table.insert(line, string.format("%s: ур.героя %d, кэмпов %d, сдал %d, армия %d, предметов %d, за пушкой %d с (%d попаданий), укреплений %d, Рогов %d",
			b.D.name, b.level, b.stats.camps, b.stats.deposited, st.level, #b.items, math.floor(b.stats.cannonTime), hits[side], b.stats.fortified, b.stats.horns))
		check(b.stats.camps >= 5, b.D.name .. ": за матч бот зачистил хотя бы 5 кэмпов")
		check(b.stats.deposited > 0, b.D.name .. ": бот сдаёт золото в казну")
		check(st.level >= 3, b.D.name .. ": армия бота растёт")
		check(b.level >= 3, b.D.name .. ": герой бота качается")
		if not b.D.cannonAt then
			check(b.stats.cannonTime == 0, b.D.name .. ": лёгкий бот за пушку не садится")
		end
	end
	print(string.format("%s против %s, до хода %d, победа: %s", mt[1], mt[2], lastTurn,
		winner == 0 and "ничья" or (winner == 1 and "синие" or "красные")))
	print("  синие   " .. line[1])
	print("  красные " .. line[2])
	results[#results + 1] = { mt = mt, winner = winner, bots = bots, armies = armies }
end
-- сложный зарабатывает больше лёгкого
do
	local r = results[2]
	check(r.bots[1].stats.deposited > r.bots[2].stats.deposited, "сложный бот приносит в казну больше лёгкого")
	check(r.armies[1].level >= r.armies[2].level, "армия сложного бота не ниже армии лёгкого")
	local r3 = results[3]
	check(r3.bots[2].stats.deposited > r3.bots[1].stats.deposited, "и с другой стороны карты тоже")
end
print(string.format("матчи: %.1f с", os.clock() - t0))

if failed == 0 then
	print("bot: все проверки прошли")
else
	print("bot: ошибок " .. failed)
	error("bot: есть ошибки")
end
