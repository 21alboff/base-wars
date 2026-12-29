-- ModuleScript "BotBrain" -> ReplicatedStorage.Shared
-- Мозг бота-соперника «Главнокомандующего». Чистая логика без Instance: её гоняет tests/bot.luau,
-- в мире её водит Server/BotHero, а в симуляциях баланса (A8) её можно крутить без Roblox.
--
-- Бот играет так же, как игрок: у него виртуальный герой с опытом и уровнем, он ходит по своему лесу,
-- зачищает кэмпы по силам, носит золото в казну, покупает у гоблина предметы, трубит в Рог, садится за пушку
-- и укрепляет башни, когда на линию давят. Числа в Config.Bot.
--
-- bot = Brain.create({ side, difficulty, world, hooks, rng, class })
--   world  — точки на карте { altar, treasury, goblin, camps = { {x,z,level,kind} }, cannons[lane], towers[lane],
--            gates[lane] = { inside, outside }, inCastle(x,z) }. Точки — таблицы { x =, z = }.
--   hooks  — что сделать в мире: deposit(gold), campCleared(i), sit(lane), stand(), fortify(lane), horn() -> true, если протрубил, buy(id);
--            taken(i) — кэмп i уже бьёт другой бот этой стороны (необязательно)
-- Brain.update(bot, dt, view) — шаг. view = { turn, phase, treasury, nextPrice, hornAllowed, hornOn,
--   lanes[lane] = { pressure = врагов у пушки, surplus = на сколько врагов на линии больше, чем своих, towerHp = 0..1 пары внешних башен, fortifyReady, cannonOk,
--     gatePressure = врагов у ворот } }
-- Brain.pick(bot, options, myState, enemyWave, enemyTowers) — какой вариант уровня армии взять

local BotBrain = {}

function BotBrain.new(Config, HeroLevels)
	local B = Config.Bot
	local CC = Config.Creeps
	local Levels = HeroLevels.new(Config)
	local M = {}

	local itemById = {}
	for _, it in ipairs(Config.Goblin.items) do
		itemById[it.id] = it
	end

	local function campHp(kind, level)
		local hp = 0
		for _, e in ipairs(CC.packs[kind]) do
			local sp = CC[e[1]]
			-- каменная кожа: бить в полную силу можно только в окно после удара о землю, бой выходит дольше
			hp += sp.hp * (sp.stoneSkin and 1.35 or 1)
		end
		return hp * (CC.levels[level].hpMult or 1)
	end
	M.campHp = campHp

	-- Насколько кэмп крепче на этом ходу и при стольких героях на стороне (Config.Creeps.scale).
	-- Тот же расчёт в Server/Heroes/Creeps (spawnCamp).
	function M.campScale(turn, heroes)
		local S = CC.scale
		if not S then
			return 1, 1
		end
		local t = math.clamp((turn or 1) - S.fromTurn, 0, S.maxTurn - S.fromTurn)
		local extra = math.max(0, (heroes or 1) - 1)
		return (1 + S.hp * t) * (1 + S.teamHp * extra), (1 + S.dmg * t) * (1 + S.teamDmg * extra)
	end

	local function dist(a, b)
		local dx, dz = a.x - b.x, a.z - b.z
		return math.sqrt(dx * dx + dz * dz)
	end

	function M.create(opts)
		local diffId = B.levels[opts.difficulty or ""] and opts.difficulty or B.default
		local rng = opts.rng or math.random
		local classes = { "mage", "rogue", "necro" }
		local world = opts.world
		local bot = {
			side = opts.side,
			difficulty = diffId,
			D = B.levels[diffId],
			world = world,
			hooks = opts.hooks or {},
			rng = rng,
			class = opts.class or classes[math.floor(rng() * 3) + 1],
			pos = { x = world.altar.x, z = world.altar.z },
			xp = 0,
			level = 1,
			pocket = 0,
			shards = 0,
			items = {},
			stash = {}, -- куплено вдали, лежит на базе и ещё не действует (как Stash у игрока)
			camps = {},
			task = nil,
			path = nil,
			turn = 0,
			time = 0,
			sideHeroes = opts.sideHeroes or 1, -- героев на стороне бота (в 2 на 2 кэмпы крепче)
			stats = { camps = 0, gold = 0, deposited = 0, cannonTime = 0, fortified = 0, horns = 0, idle = 0 },
		}
		for i = 1, #world.camps do
			bot.camps[i] = { alive = true, clearedTurn = nil }
		end
		return bot
	end

	------------------------------------------------------------------
	-- Сила героя бота
	------------------------------------------------------------------
	-- Предметы прибавляют по цене, одинаково у всех классов. Раньше считались только прибавки к урону меча, и
	-- бот-Лиходей обыгрывал ботов других классов в 98% матчей: у них в предметах здоровье и способности,
	-- которых этот расчёт не видел.
	function M.power(bot)
		local price = 0
		for _, id in ipairs(bot.items) do
			price += itemById[id] and itemById[id].price or 0
		end
		return 1 + B.itemPower * price
	end

	function M.dps(bot)
		return (B.dps.base + B.dps.perLevel * (bot.level - 1)) * M.power(bot) * bot.D.skill
	end

	-- Сколько секунд бот возится с нетронутым кэмпом i
	function M.fullTime(bot, i)
		local c = bot.world.camps[i]
		local rec = CC.levels[c.level].rec
		local over = math.max(0, rec - bot.level)
		-- сила кэмпа — та, с которой он появился (как на сервере: Creeps.spawnCamp), а не по текущему ходу
		local hpScale = M.campScale(bot.camps[i].spawnTurn or 1, bot.sideHeroes)
		-- опасности кэмпа (лужи, сферы, обвал) бот обходит, и бой выходит дольше: +hazardSlow за каждую
		local nh = 0
		for _ in pairs(CC.levels[c.level].hazards or {}) do
			nh += 1
		end
		return campHp(c.kind, c.level) * hpScale / M.dps(bot) * (1 + B.risk * over) * (1 + (B.hazardSlow or 0) * nh)
	end

	-- То же с учётом уже нанесённого урона: недобитый в прошлый раз кэмп добивает быстрее
	function M.clearTime(bot, i)
		return M.fullTime(bot, i) * (bot.camps[i].hp or 1)
	end

	function M.canTake(bot, i)
		local c = bot.world.camps[i]
		return bot.camps[i].alive and CC.levels[c.level].rec <= bot.level + bot.D.reach
			and not (bot.hooks.taken and bot.hooks.taken(i)) -- кэмп уже бьёт напарник-бот
	end

	------------------------------------------------------------------
	-- Дорога: через ворота, если одна точка в замке, а другая снаружи
	------------------------------------------------------------------
	local function nearestGate(bot, p)
		local best, bestD = nil, math.huge
		for lane, g in pairs(bot.world.gates) do
			local d = dist(p, g.inside)
			if d < bestD then
				best, bestD = lane, d
			end
		end
		return bot.world.gates[best]
	end

	function M.route(bot, to)
		local w = bot.world
		local from = bot.pos
		local path = {}
		local fromIn = w.inCastle and w.inCastle(from.x, from.z) or false
		local toIn = w.inCastle and w.inCastle(to.x, to.z) or false
		if fromIn and not toIn then
			local g = nearestGate(bot, to)
			table.insert(path, g.inside)
			table.insert(path, g.outside)
		elseif toIn and not fromIn then
			local g = nearestGate(bot, from)
			table.insert(path, g.outside)
			table.insert(path, g.inside)
		end
		table.insert(path, { x = to.x, z = to.z })
		return path
	end

	function M.travelTime(bot, to)
		local t, p = 0, bot.pos
		for _, q in ipairs(M.route(bot, to)) do
			t += dist(p, q) / B.walkSpeed
			p = q
		end
		return t
	end

	------------------------------------------------------------------
	-- Решения
	------------------------------------------------------------------
	local function setTask(bot, task, dest)
		bot.task = task
		bot.path = dest and M.route(bot, dest) or nil
	end

	-- Самая трудная линия: где больше всего врагов у пушки (и пушка ещё может стрелять)
	-- Линия в беде: врагов у пушки заметно больше, чем своих
	local function losing(l)
		return (l.surplus or l.pressure) >= B.cannonSurplus
	end

	-- need — брать только линии в беде, где врагов не меньше стольких
	local function hotLane(bot, view, need)
		local best, bestP = nil, 0
		for lane = 1, 3 do
			local l = view.lanes and view.lanes[lane]
			local busy = bot.busyLane and bot.time < (bot.busyLane[lane] or 0)
			if l and l.cannonOk and not busy and l.pressure > bestP and (not need or (l.pressure >= need and losing(l))) then
				best, bestP = lane, l.pressure
			end
		end
		return best, bestP
	end

	-- left — секунд до конца хода: в передышку героя переносит на базу, поэтому кэмп, на который времени уже
	-- не хватает, бот не начинает (отчёт dot 122). partial — успевающих нет: взять самый близкий к зачистке,
	-- урон по нему сохранится до следующего хода.
	local SPARE = 10
	local function bestCamp(bot, left, partial)
		local best, bestScore = nil, -math.huge
		local options = {}
		left = left or math.huge
		for i, c in ipairs(bot.world.camps) do
			if M.canTake(bot, i) then
				local lv = CC.levels[c.level]
				local way, fight = M.travelTime(bot, c), M.clearTime(bot, i)
				local score = (lv.gold + Levels.campXp(c.level, bot.turn) * 0.1 + lv.shards * 2) / (way + fight)
				local fits = way + fight + SPARE <= left
				if partial then
					score = -fight
					fits = way + SPARE <= left
				end
				if fits then
					table.insert(options, i)
					if score > bestScore then
						best, bestScore = i, score
					end
				end
			end
		end
		if bot.difficulty == "easy" and not partial and #options > 0 then
			return options[math.floor(bot.rng() * #options) + 1] -- лёгкий бот берёт что попало
		end
		return best
	end

	local function wantsDeposit(bot, view)
		if bot.pocket <= 0 then
			return false
		end
		if view.phase == "pause" then
			return true -- в передышку все несут золото в казну
		end
		if bot.pocket >= bot.D.carry then
			return true
		end
		if bot.D.carryLevel and view.nextPrice and (view.treasury or 0) + bot.pocket >= view.nextPrice then
			return true
		end
		return false
	end

	local function defendTask(bot, view)
		local D = bot.D
		if not D.cannonAt then
			return nil
		end
		local lane = hotLane(bot, view, D.cannonAt)
		if not lane then
			return nil
		end
		local l = view.lanes[lane]
		-- дорога до пушки съедает время леса: издалека бежим, только когда лес пуст
		-- или башня линии вот-вот падёт
		if (l.towerHp or 1) >= 0.5 and M.travelTime(bot, bot.world.cannons[lane]) > B.cannonTrip and bestCamp(bot, view.left) then
			return nil
		end
		if D.fortify and l.fortifyReady and (l.towerHp or 1) <= (D.fortifyBelow or 0) then
			return { kind = "fortify", lane = lane }, bot.world.towers[lane]
		end
		return { kind = "cannon", lane = lane }, bot.world.cannons[lane]
	end

	-- Начало хода (передышка): героя переносит на базу, ворота закрыты до конца передышки (правило ilias)
	function M.sendHome(bot)
		if bot.task and bot.task.kind == "cannon" and bot.hooks.stand then
			bot.hooks.stand()
		end
		bot.task = nil
		bot.path = nil
		bot.pos = { x = bot.world.altar.x, z = bot.world.altar.z }
	end

	function M.think(bot, view)
		local D = bot.D
		if view.phase == "pause" then
			-- в передышку с базы не выйти: сдать золото и ждать у алтаря
			if bot.pocket > 0 then
				return setTask(bot, { kind = "deposit" }, bot.world.treasury)
			end
			return setTask(bot, { kind = "idle", left = 2 }, bot.world.altar)
		end
		local task, dest = defendTask(bot, view)
		if task then
			return setTask(bot, task, dest)
		end
		if wantsDeposit(bot, view) then
			return setTask(bot, { kind = "deposit" }, bot.world.treasury)
		end
		if bot.rng() < D.idle then
			bot.stats.idle += 1
			return setTask(bot, { kind = "idle", left = 3 + bot.rng() * 3 })
		end
		local i = bestCamp(bot, view.left)
		if i then
			return setTask(bot, { kind = "farm", camp = i }, bot.world.camps[i])
		end
		if bot.pocket > 0 then
			return setTask(bot, { kind = "deposit" }, bot.world.treasury)
		end
		i = bestCamp(bot, view.left, true)
		if i then
			return setTask(bot, { kind = "farm", camp = i }, bot.world.camps[i])
		end
		-- лес пуст: ждём у самой трудной линии или у алтаря
		local lane = hotLane(bot, view)
		if lane and D.cannonAt then
			return setTask(bot, { kind = "cannon", lane = lane }, bot.world.cannons[lane])
		end
		return setTask(bot, { kind = "idle", left = D.think + 2 }, bot.world.altar)
	end

	------------------------------------------------------------------
	-- Шаг
	------------------------------------------------------------------
	local function walk(bot, dt)
		local path = bot.path
		local left = B.walkSpeed * dt
		while path and #path > 0 and left > 0 do
			local q = path[1]
			local d = dist(bot.pos, q)
			if d <= left then
				bot.pos = { x = q.x, z = q.z }
				left -= d
				table.remove(path, 1)
			else
				bot.pos = { x = bot.pos.x + (q.x - bot.pos.x) * left / d, z = bot.pos.z + (q.z - bot.pos.z) * left / d }
				left = 0
			end
		end
		if path and #path == 0 then
			bot.path = nil
		end
		return bot.path == nil -- пришли
	end

	local function addXp(bot, xp)
		bot.xp += xp
		local lv = Levels.levelFor(bot.xp)
		if lv ~= bot.level then
			bot.level = lv
			if bot.hooks.levelUp then
				bot.hooks.levelUp(lv)
			end
		end
	end

	M.addXp = addXp

	-- Другая сложность посреди боя: за базу вышедших против новичка доигрывает Лёгкий (BotHero.setLevel)
	function M.setLevel(bot, difficulty)
		bot.difficulty, bot.D = difficulty, B.levels[difficulty]
	end

	-- Рог: трубит, как только он готов, а к воротам подошли враги. Идти никуда не надо.
	-- hornOn — Рог напарника ещё действует: свой бот приберегает
	local function blowHorn(bot, view)
		if not bot.D.horn or not view.hornAllowed or view.hornOn or view.phase ~= "battle" or not bot.hooks.horn then
			return
		end
		for lane = 1, 3 do
			local l = view.lanes and view.lanes[lane]
			if l and l.gatePressure > 0 then
				if bot.hooks.horn() then
					bot.stats.horns += 1
				end
				return
			end
		end
	end

	-- Следующий предмет из плана, если на него хватает реликвий, и старый, который ради него продают
	local function nextBuy(bot)
		if not bot.D.items then
			return nil
		end
		local build = B.builds[bot.class] or {}
		bot.bought = bot.bought or #bot.items
		local nextId = build[bot.bought + 1]
		local it = nextId and itemById[nextId]
		if not it then
			return
		end
		if #bot.items + #bot.stash < (Config.Goblin.maxItems or 4) then
			return bot.shards >= it.price and it or nil
		end
		if not bot.world.inCastle(bot.pos.x, bot.pos.z) or #bot.items == 0 then
			return nil -- продать старое можно только дома
		end
		-- руки заняты: самый ранний предмет продаётся за полцены, если с выручкой хватает на новый
		local old = itemById[bot.items[1]]
		local refund = old and math.floor(old.price * (Config.Goblin.sellShare or 0.5)) or 0
		if not old or old.price >= it.price or bot.shards + refund < it.price then
			return nil
		end
		return it, old, refund
	end

	-- Покупает откуда угодно, как только хватает реликвий; забирает купленное, когда дома (правило игрока: Heroes.buy)
	local function shop(bot)
		local home = bot.world.inCastle(bot.pos.x, bot.pos.z)
		if home and #bot.stash > 0 then
			table.move(bot.stash, 1, #bot.stash, #bot.items + 1, bot.items)
			table.clear(bot.stash)
		end
		local it, old, refund = nextBuy(bot)
		if not it then
			return
		end
		if old then
			table.remove(bot.items, 1)
			bot.shards += refund
			bot.stats.sold = (bot.stats.sold or 0) + 1
			if bot.hooks.sell then
				bot.hooks.sell(old.id)
			end
		end
		bot.shards -= it.price
		bot.bought += 1
		table.insert(home and bot.items or bot.stash, it.id)
		if bot.hooks.buy then
			bot.hooks.buy(it.id)
		end
	end

	-- Золото уходит в казну само, пока бот внутри стен своего замка: то же правило, что у игрока (Heroes.bankGold).
	-- Время то же, а сдаётся разом, когда оно вышло.
	local function bankGold(bot, dt)
		if bot.pocket <= 0 or not bot.world.inCastle(bot.pos.x, bot.pos.z) then
			bot.banking = nil
			return
		end
		bot.banking = (bot.banking or bot.pocket / Config.Army.depositRate) - dt
		if bot.banking > 0 then
			return
		end
		local gold = bot.pocket
		bot.pocket, bot.banking = 0, nil
		bot.stats.deposited += gold
		if bot.hooks.deposit then
			bot.hooks.deposit(gold)
		end
	end

	local function finish(bot)
		bot.task = nil
		bot.path = nil
	end

	-- Новый ход: зачищенные кэмпы возвращаются по тем же правилам, что у Creeps.onTurn
	local function newTurn(bot, turn)
		bot.turn = turn
		for i, st in ipairs(bot.camps) do
			local c = bot.world.camps[i]
			if turn == 1 then
				st.alive, st.clearedTurn, st.spawnTurn, st.hp = true, nil, 1, nil
			elseif not st.alive and (not st.clearedTurn or turn - st.clearedTurn >= CC.levels[c.level].respawnTurns) then
				st.alive, st.clearedTurn, st.spawnTurn, st.hp = true, nil, turn, nil
			end
		end
	end

	-- Кэмп добил кто-то другой (игрок). gold — монеты боту за его урон, если он этот кэмп бил.
	function M.campGone(bot, i, gold)
		local st = bot.camps[i]
		if st and st.alive then
			if (gold or 0) > 0 then
				bot.pocket += gold
				bot.stats.gold += gold
			end
			st.alive, st.clearedTurn = false, bot.turn
			if bot.task and bot.task.kind == "farm" and bot.task.camp == i then
				finish(bot)
			end
		end
	end

	function M.update(bot, dt, view)
		bot.time += dt
		if view.turn and view.turn ~= bot.turn then
			newTurn(bot, view.turn)
		end
		if view.phase == "ended" then
			return
		end
		blowHorn(bot, view)
		bankGold(bot, dt)
		shop(bot)
		local task = bot.task
		if not task then
			bot.nextThink = bot.nextThink or 0
			if bot.time < bot.nextThink then
				return
			end
			M.think(bot, view)
			bot.nextThink = bot.time + bot.D.think
			task = bot.task
			if not task then
				return
			end
		end

		-- В пути: срочная защита линии важнее похода в лес (не чаще раза в think секунд)
		if bot.path and task.kind == "farm" and bot.time >= (bot.nextThink or 0) then
			bot.nextThink = bot.time + bot.D.think
			local defend, dest = defendTask(bot, view)
			if defend then
				setTask(bot, defend, dest)
				task = bot.task
			end
		end

		if bot.path then
			-- золото сдано по дороге: до алтаря идти незачем
			if task.kind == "deposit" and bot.pocket <= 0 then
				return finish(bot)
			end
			if not walk(bot, dt) then
				return
			end
		end

		local kind = task.kind
		if kind == "idle" then
			task.left -= dt
			if task.left <= 0 then
				finish(bot)
			end
		elseif kind == "farm" then
			local i = task.camp
			if not bot.camps[i].alive then
				return finish(bot)
			end
			task.left = task.left or M.clearTime(bot, i)
			task.total = task.total or task.left
			task.left -= dt
			bot.camps[i].hp = math.max(0, task.left) / M.fullTime(bot, i) -- отозвали на базу — урон не пропадает
			if task.left <= 0 then
				local c = bot.world.camps[i]
				local lv = CC.levels[c.level]
				bot.camps[i].alive, bot.camps[i].clearedTurn = false, bot.turn
				local gold = bot.hooks.campGold and bot.hooks.campGold(i) or lv.gold
				bot.pocket += gold
				bot.shards += lv.shards
				bot.stats.camps += 1
				bot.stats.gold += gold
				addXp(bot, Levels.campXp(c.level, bot.turn))
				if bot.hooks.campCleared then
					bot.hooks.campCleared(i)
				end
				finish(bot)
			end
		elseif kind == "deposit" then
			if bot.pocket <= 0 then
				finish(bot)
			end
		elseif kind == "fortify" then
			task.left = task.left or Config.LaneDefense.fortify.hold
			task.left -= dt
			if task.left <= 0 then
				local l = view.lanes and view.lanes[task.lane]
				if l and l.fortifyReady then
					bot.stats.fortified += 1
					if bot.hooks.fortify then
						bot.hooks.fortify(task.lane)
					end
				end
				-- сразу за пушку той же линии
				setTask(bot, { kind = "cannon", lane = task.lane }, bot.world.cannons[task.lane])
			end
		elseif kind == "cannon" then
			local l = view.lanes and view.lanes[task.lane]
			if not task.seated then
				if not l or not l.cannonOk then
					return finish(bot)
				end
				task.seated = true
				task.since = 0
				task.calm = 0
				if bot.hooks.sit and bot.hooks.sit(task.lane) == false then
					-- место у пушки занято (игроком): не стоим впустую, 20 с на эту линию не смотрим
					bot.busyLane = bot.busyLane or {}
					bot.busyLane[task.lane] = bot.time + 20
					return finish(bot)
				end
			end
			task.since += dt
			bot.stats.cannonTime += dt
			if l and l.pressure > 0 and (l.surplus or l.pressure) > 0 then
				task.calm = 0
			else
				task.calm += dt
			end
			local leave = not l or not l.cannonOk or task.calm >= B.calmLeave or view.phase == "pause"
			-- засиделся, а в лесу ждёт добыча и на линии уже не жарко
			if task.since >= B.cannonStay and l and (l.pressure < (bot.D.cannonAt or 0) or not losing(l)) then
				leave = true
			end
			if leave then
				if bot.hooks.stand then
					bot.hooks.stand()
				end
				finish(bot)
			end
		end
	end

	-- Что сейчас делает бот: для подписи над героем
	function M.doing(bot)
		local t = bot.task
		if not t then
			return "думает"
		end
		if bot.path then
			return t.kind == "farm" and "идёт в лес" or (t.kind == "deposit" and "несёт золото") or "бежит к линии"
		end
		return ({ farm = "бьёт лагерь", deposit = "сдаёт золото", cannon = "за пушкой", fortify = "укрепляет башню", idle = "отдыхает" })[t.kind] or t.kind
	end

	------------------------------------------------------------------
	-- Карта для бота стороны side и что творится на его линиях (общее для сервера и проверок)
	------------------------------------------------------------------
	function M.world(Geo, side)
		local Map = Config.Map
		local f = side == 1 and 1 or -1
		local function bx(d)
			return -f * d
		end
		local ax = bx(Map.CitadelX - Config.Hero.altarForward)
		local w = {
			altar = { x = ax, z = 0 },
			treasury = { x = ax, z = Config.Army.treasuryOffset },
			goblin = { x = ax, z = Config.Goblin.offset },
			camps = {},
			cannons = {},
			towers = {},
			gates = {},
			inCastle = function(x, z)
				return f * x < 0 and Geo.castleDist(x, z) < 0
			end,
		}
		for _, def in ipairs(CC.camps) do
			table.insert(w.camps, { x = bx(def.x), z = def.z, level = def.level, kind = def.kind })
		end
		local cx = bx(Map.CastleX)
		for lane = 1, 3 do
			local x = bx(Map.OuterTowerX + 9)
			w.cannons[lane] = { x = x, z = Geo.laneZ(lane, x) }
			local tx = bx(Map.OuterTowerX)
			w.towers[lane] = { x = tx, z = Geo.laneZ(lane, tx) }
			local gx, gz = bx(Map.GateX[lane]), Map.GateZ[lane]
			local dx, dz = gx - cx, gz
			local len = math.sqrt(dx * dx + dz * dz)
			dx, dz = dx / len, dz / len
			w.gates[lane] = {
				inside = { x = gx - dx * 12, z = gz - dz * 12 },
				outside = { x = gx + dx * 14, z = gz + dz * 14 },
			}
		end
		return w
	end

	-- Откуда стреляет пушка линии: балкон первой живой внешней башни, на GUN_OUT стадов к врагу от её середины
	-- (как место стрелка в Server/LaneDefense). world.cannons — точка у двери, куда бот бежит. Обе башни пали — nil.
	local GUN_OUT = 6
	function M.gun(m, side, lane)
		for i, t in ipairs((m.towers and m.towers[side] and m.towers[side][lane]) or {}) do
			if i <= 2 and t.hp > 0 then
				return { x = t.x + (side == 1 and GUN_OUT or -GUN_OUT), z = t.z }
			end
		end
		return nil
	end

	-- Линии стороны side: давление врагов у пушки, прочность внешней пары башен, может ли пушка стрелять
	function M.lanes(m, side, Sim, world)
		local lanes = {}
		for lane = 1, 3 do
			local c, gate = M.gun(m, side, lane) or world.cannons[lane], world.gates[lane].outside
			local hp, maxHp, alive = 0, 0, false
			for i, t in ipairs((m.towers and m.towers[side] and m.towers[side][lane]) or {}) do
				if i <= 2 then
					hp += math.max(t.hp, 0)
					maxHp += t.maxHp
					alive = alive or t.hp > 0
				end
			end
			local pressure = #Sim.unitsNear(m, 3 - side, c.x, c.z, B.cannonRadius)
			lanes[lane] = {
				pressure = pressure,
				surplus = Sim.aliveOnLane(m, 3 - side, lane) - Sim.aliveOnLane(m, side, lane), -- на сколько врагов на линии больше, чем своих
				towerHp = maxHp > 0 and hp / maxHp or 0,
				cannonOk = alive,
				fortifyReady = false,
				gatePressure = #Sim.unitsNear(m, 3 - side, gate.x, gate.z, B.gateRadius or B.cannonRadius),
			}
		end
		return lanes
	end

	------------------------------------------------------------------
	-- Выбор уровня армии
	------------------------------------------------------------------
	-- options — решения уровня из Config.Army.levels[n].options; mine и theirs — шкалы сторон (Army.scales)
	local ANSWER = { damage = "building", building = "armor", armor = "damage" } -- наша шкала → на какую шкалу врага она отвечает
	function M.pick(bot, level, options, mine, theirs)
		local how = bot.D.picks
		if how == "random" then
			return math.min(#options, math.floor(bot.rng() * #options) + 1)
		end
		local plan = B.plan[level]
		plan = (plan and options[plan]) and plan or 1
		if how ~= "counter" or not mine or not theirs then
			return plan
		end
		-- отвечаем на то, чего у врага больше, чем у нас ответа; поровну — по плану. Прочность впрок не берём:
		-- пока весь урон врага погашен, лишнее очко ничего не даёт, вместо неё — урон.
		local best, need = plan, 0
		for i, o in ipairs(options) do
			if options[plan].scale == "armor" and o.scale == "damage" then
				best = i
			end
		end
		for i, o in ipairs(options) do
			local n = theirs[ANSWER[o.scale]] - mine[o.scale]
			if n > need then
				best, need = i, n
			end
		end
		return best
	end

	return M
end

return BotBrain
