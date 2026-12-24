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
	local B = Config.Bot
	local function sc(d, b, a)
		return { damage = d, building = b, armor = a }
	end
	local none = sc(0, 0, 0)
	for lv = 2, Army.maxLevel() do
		local opts = A.levels[lv].options
		check(Brain.pick(hard, lv, opts, none, sc(2, 0, 0)) == 3, "на урон врага сложный бот отвечает прочностью, уровень " .. lv)
		check(Brain.pick(hard, lv, opts, none, sc(0, 2, 0)) == 1, "на осаду врага — уроном по бойцам, уровень " .. lv)
		check(Brain.pick(hard, lv, opts, none, sc(0, 0, 2)) == 2, "на прочность врага — уроном по зданиям, уровень " .. lv)
		check(Brain.pick(hard, lv, opts, sc(0, 0, 2), sc(2, 0, 0)) == (B.plan[lv] == 3 and 1 or B.plan[lv]),
			"ответ уже есть — план, но без лишней прочности, уровень " .. lv)
		check(opts[B.plan[lv]] ~= nil, "в плане бота есть решение уровня " .. lv)
	end
	local normal = Brain.create({ side = 1, difficulty = "normal", world = w, rng = seeded(4) })
	for lv = 2, Army.maxLevel() do
		local p = Brain.pick(normal, lv, A.levels[lv].options, none, none)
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
		horn = function(lane) table.insert(log, "horn" .. lane) return true end,
		deposit = function(g) table.insert(log, "deposit" .. g) end,
	}
	local function lanes(pressure, towerHp)
		local l = {}
		for lane = 1, 3 do
			l[lane] = { pressure = lane == 3 and pressure or 0, towerHp = lane == 3 and towerHp or 1, cannonOk = true, fortifyReady = true,
				gatePressure = 0, gateHp = 1 }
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
	-- бот сдаёт золото в казну
	log = {}
	local carrier = Brain.create({ side = 1, difficulty = "normal", world = w, rng = seeded(6), hooks = hooks })
	carrier.pocket = 50
	run(carrier, 60, { turn = 3, phase = "battle", lanes = lanes(2, 0.3), treasury = 0, nextPrice = 300 })
	check(has("deposit50"), "бот несёт 50 золота в казну")
	-- Рог: трубит, когда он готов и у ворот враги, на линии с самыми слабыми башнями ворот
	local function hornBot(difficulty, phase, gates, allowed)
		log = {}
		local l = lanes(0, 0)
		for lane, g in pairs(gates) do
			l[lane].gatePressure, l[lane].gateHp, l[lane].horn = g[1], g[2], g[3]
		end
		local bot = Brain.create({ side = 1, difficulty = difficulty, world = w, rng = seeded(6), hooks = hooks })
		run(bot, 0.1, { turn = 3, phase = phase, lanes = l, treasury = 0, nextPrice = 300, hornAllowed = allowed })
		return bot.stats.horns
	end
	local two = { [1] = { 3, 0.8 }, [3] = { 3, 0.3 } }
	check(hornBot("normal", "battle", two, true) == 1 and has("horn3"), "бот трубит в Рог на слабой линии")
	check(hornBot("normal", "battle", two, false) == 0, "Рог закрыт или перезаряжается — бот не трубит")
	check(hornBot("normal", "pause", two, true) == 0, "в передышку бот Рог бережёт")
	check(hornBot("normal", "battle", {}, true) == 0, "у ворот никого — бот Рог бережёт")
	check(hornBot("normal", "battle", { [1] = { 3, 0.8 }, [3] = { 3, 0.3, true } }, true) == 1 and has("horn1"), "на линии уже действует Рог — бот берёт другую")
	check(hornBot("easy", "battle", two, true) == 0, "лёгкий бот в Рог не трубит")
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

-- Крепкий кэмп не ловушка (отчёт dot 122): доступно только Святилище, которое за один ход не зачистить.
-- Урон по нему копится от хода к ходу, и бот его всё-таки берёт.
do
	local w = Brain.world(Geo, 1)
	local bot = Brain.create({ side = 1, difficulty = "normal", class = "mage", world = w, rng = seeded(3), sideHeroes = 2 })
	Brain.addXp(bot, 100000)
	bot.level = 8
	local hp = nil
	local function lanes()
		local l = {}
		for lane = 1, 3 do
			l[lane] = { pressure = 0, towerHp = 1, cannonOk = true, fortifyReady = true }
		end
		return l
	end
	local shrine
	for i, c in ipairs(w.camps) do
		if c.kind == "shrine" then
			shrine = i
		end
	end
	bot.turn = 12
	for i, st in ipairs(bot.camps) do
		st.alive, st.clearedTurn, st.spawnTurn = i == shrine, 99, 12
	end
	local need = Brain.fullTime(bot, shrine)
	check(need > 160, string.format("Святилище не зачистить за один ход (%.0f с)", need))
	local turnsUsed = nil
	for t = 12, 15 do
		for k = 1, 1600 do
			Brain.update(bot, 0.1, { turn = t, phase = "battle", lanes = lanes(), treasury = 0, nextPrice = 9999, left = 160 - k * 0.1 })
			if not bot.camps[shrine].alive then
				turnsUsed = turnsUsed or t - 11
			end
		end
		Brain.sendHome(bot)
		if not turnsUsed then
			check((bot.camps[shrine].hp or 1) < (hp or 1), "урон по кэмпу сохранился после хода " .. t)
			hp = bot.camps[shrine].hp
		end
	end
	check(turnsUsed ~= nil and turnsUsed <= 4, "бот зачистил Святилище за несколько ходов (" .. tostring(turnsUsed) .. ")")
	-- мало времени до конца хода: новый кэмп, который успеть нельзя, вместо сдачи золота не берёт
	local late = Brain.create({ side = 1, difficulty = "normal", class = "mage", world = w, rng = function() return 0.99 end })
	late.pocket = 5
	Brain.update(late, 0.1, { turn = 1, phase = "battle", lanes = lanes(), treasury = 0, nextPrice = 9999, left = 12 })
	check(late.task and late.task.kind == "deposit", "под конец хода бот несёт золото, а не начинает кэмп")
end

-- Рядом игрок (отчёт dot 173): занятая пушка не держит бота, золото кэмпа делится по урону
do
	local w = Brain.world(Geo, 1)
	local function lanes(pressure)
		local l = {}
		for lane = 1, 3 do
			l[lane] = { pressure = lane == 2 and pressure or 0, towerHp = 1, cannonOk = true, fortifyReady = false }
		end
		return l
	end
	local tries = 0
	local bot = Brain.create({ side = 1, difficulty = "normal", class = "mage", world = w, rng = function() return 0.99 end,
		hooks = { sit = function() tries += 1 return false end, campShare = function() return 0.25 end } })
	for _ = 1, 600 do
		Brain.update(bot, 0.1, { turn = 1, phase = "battle", lanes = lanes(10), treasury = 0, nextPrice = 9999 })
	end
	check(tries >= 1 and tries <= 3, "к занятой пушке бот не возвращается сразу (" .. tries .. ")")
	check(bot.stats.cannonTime == 0, "за занятой пушкой бот не сидит")
	check(bot.stats.camps >= 1, "вместо пушки бот идёт в лес")
	local two = Brain.create({ side = 1, difficulty = "normal", class = "mage", world = w, rng = function() return 0.99 end,
		hooks = { campShare = function() return 0.25 end } })
	local cleared = nil
	for _ = 1, 900 do
		if two.stats.camps == 0 then
			cleared = two.task and two.task.camp or cleared
			Brain.update(two, 0.1, { turn = 1, phase = "battle", lanes = lanes(0), treasury = 0, nextPrice = 9999 })
		end
	end
	local full = Config.Creeps.levels[w.camps[cleared].level].gold
	check(two.stats.gold == math.floor(full * 0.25 + 0.5), "бот взял четверть золота (" .. two.stats.gold .. " из " .. full .. ")")
	-- недобитый ботом кэмп добил игрок: боту его доля, а нетронутый — ничего
	local three = Brain.create({ side = 1, difficulty = "normal", class = "mage", world = w })
	Brain.campGone(three, 1, 0.5)
	Brain.campGone(three, 2, 0)
	check(three.pocket == math.floor(Config.Creeps.levels[w.camps[1].level].gold * 0.5 + 0.5), "доля за недобитый кэмп")
end

------------------------------------------------------------------
-- Полный матч: два бота, всё как на сервере
------------------------------------------------------------------
local BotMatch = require("./lib/botmatch")
local function playMatch(diffA, diffB, seed)
	local r = BotMatch.play({ diffs = { diffA, diffB }, seed = seed })
	for side = 1, 2 do
		local b = r.bots[side]
		local tx = math.max(math.abs(b.world.treasury.x - b.world.altar.x), math.abs(b.world.treasury.z - b.world.altar.z))
		check(r.pauses == 0 or r.pauseAway[side] <= tx + 4,
			string.format("%s: в передышку герой на своей базе (отошёл от алтаря на %.0f, казна в %.0f)", b.D.name, r.pauseAway[side], tx))
	end
	return r.winner, r.bots, r.armies, r.cannonHits, r.endTurn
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
		check(b.level >= (lastTurn >= 5 and 3 or 2), b.D.name .. ": герой бота качается") -- в коротком матче (сложный сносит лёгкого к 4 ходу) лёгкий успевает до 2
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
