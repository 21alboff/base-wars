-- Полный матч «Главнокомандующего» бот против бота без Studio: волны, казна, лес, пушка, укрепление, Рог.
-- Те же правила и числа, что на сервере (BattleServer + BotHero + LaneDefense). Его зовут tests/bot.luau и tests/balance.luau.
--
-- local BotMatch = require("./lib/botmatch")
-- local r = BotMatch.play({ diffs = { "normal", "hard" }, seed = 1, classes = { "mage", nil },
--   off = { cannon = true, fortify = true, horn = true, forest = true, side = 2 }, -- что выключить (side — только у одной)
--   farmPerWave = { nil, 20 } })                                       -- сторона без героя: золото «с леса» за волну
-- r = { winner, endTurn, turns = { [ход] = { hp = {..}, maxHp = {..}, army = {..}, treasury, income = {..} } },
--       bots, armies, cannonHits, cannonShots, fortified, horns }
local Config = require("../../src/shared/Config")
local Geo = require("../../src/shared/MapGeo").new(Config)
local Army = require("../../src/shared/Army").new(Config)
local Sim = require("../../src/shared/BattleSim").new(Config)
local HeroLevels = require("../../src/shared/HeroLevels")
local Brain = require("../../src/shared/BotBrain").new(Config, HeroLevels)
local A = Config.Army
local LD = Config.LaneDefense

local BotMatch = {}
BotMatch.Config = Config
BotMatch.Brain = Brain
BotMatch.Sim = Sim
BotMatch.Army = Army
BotMatch.Geo = Geo

-- Поток случайных чисел из зерна. Соседние зёрна обязаны давать НЕсвязанные потоки: раньше тут был простой
-- множитель, и числа красного бота всегда отличались от чисел синего на одну и ту же добавку. Поэтому «равные»
-- боты, например, играли некромант против мага десятки раз, а маг против некроманта ни разу.
local function mul32(a, b) -- умножение по модулю 2^32 без потери точности
	local ah, al = bit32.rshift(a, 16), bit32.band(a, 65535)
	return (bit32.lshift(bit32.band(ah * b % 65536, 65535), 16) + al * b) % 4294967296
end
local function mix(x)
	x = mul32(bit32.bxor(x, bit32.rshift(x, 16)), 0x85ebca6b)
	x = mul32(bit32.bxor(x, bit32.rshift(x, 13)), 0xc2b2ae35)
	return bit32.bxor(x, bit32.rshift(x, 16))
end
function BotMatch.seeded(seed)
	local s = mix(seed % 4294967296)
	return function()
		s = (s + 0x9e3779b9) % 4294967296
		return mix(s) / 4294967296
	end
end

function BotMatch.play(opts)
	local off = opts.off or {}
	local m = Sim.newMatch()
	m.buildingHpMult = A.buildingHpMult
	-- разброс урона: свой поток случайных чисел на матч (opts.noSpread — без разброса)
	if not opts.noSpread then
		m.rng = BotMatch.seeded((opts.seed or 1) * 31 + 7)
	end
	m.berserkRng = BotMatch.seeded((opts.seed or 1) * 31 + 11) -- разброс ударов в берсерке есть и на сервере
	Sim.buildBases(m)
	Sim.startWar(m)
	local armies = { Army.newState(opts.heroes), Army.newState(opts.heroes) }
	-- startGold = { a, b }: фора на старте (замер снежного кома)
	for side = 1, 2 do
		if opts.startGold and opts.startGold[side] then
			Army.deposit(armies[side], opts.startGold[side])
		end
	end
	local bots = {}
	-- доля дохода казны (учебный бот получает меньше)
	local function incomeMult(side)
		local D = bots[side] and bots[side].D
		return D and D.incomeMult or 1
	end
	local income = { { forest = 0, waves = 0, towers = 0 }, { forest = 0, waves = 0, towers = 0 } }
	m.onKill = function(e)
		if e.kind == "building" and (e.btype == "Tower" or e.btype == "GateTower") then
			local got = math.floor((A.towerIncome or 0) * incomeMult(3 - e.side) + 0.5)
			if got > 0 then
				Army.deposit(armies[3 - e.side], got)
				income[3 - e.side].towers += got
			end
			local b = bots[3 - e.side]
			if b and (A.towerXp or 0) > 0 then
				Brain.addXp(b, A.towerXp)
			end
			-- как на сервере: золото за башню падает герою в карман, в казну его ещё надо донести
			if b and (A.towerPocket or 0) > 0 then
				b.pocket += A.towerPocket
				income[3 - e.side].towers += A.towerPocket
			end
		end
	end
	local rng = BotMatch.seeded(opts.seed or 1)
	local gunner, fortReady, nextShot = {}, {}, { 0, 0 }
	local clock = 0
	local diffs = opts.diffs or { "normal", "normal" }
	local farmPerWave = opts.farmPerWave or {}
	local cannonHits, cannonShots, fortified, horns = { 0, 0 }, { 0, 0 }, { 0, 0 }, { 0, 0 }
	for side = 1, 2 do
		if not farmPerWave[side] then
			local w = Brain.world(Geo, side)
			bots[side] = Brain.create({
				-- у каждого бота свой поток случайностей: общий поток давал синим ходить первыми в каждом шаге
				side = side, difficulty = diffs[side], world = w, rng = BotMatch.seeded((opts.seed or 1) * 17 + side * 7919),
				class = opts.classes and opts.classes[side] or nil,
				hooks = {
					deposit = function(gold)
						-- forestUntil[side]: после этого хода сторона перестаёт носить золото с леса (замер камбэка)
						if opts.forestUntil and opts.forestUntil[side] and (m.turn or 1) > opts.forestUntil[side] then
							return
						end
						gold = math.floor(gold * incomeMult(side) + 0.5) -- учебный бот получает долю
						income[side].forest += Army.forestDeposit(armies[side], gold, m.turn or 1, "bot")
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
							if i <= 2 and t.hp > 0 and (not weakest or t.hp / t.maxHp < weakest.hp / weakest.maxHp) then
								weakest = t
							end
						end
						if weakest then
							Sim.fortify(m, weakest, LD.fortify.duration)
							fortReady[side * 10 + lane] = clock + LD.fortify.cooldown
							fortified[side] += 1
						end
					end,
					horn = function()
						if Sim.blowHorn(m, side, 1, clock) then
							return false
						end
						horns[side] += 1
						return true
					end,
				},
			})
			local D = bots[side].D
			-- выключатели для замеров: та же сложность, но без пушки, укрепления или Рога (off.side — только этой стороне)
			local hit = not off.side or off.side == side
			if hit and (off.cannon or off.fortify or off.horn or off.forest) then
				local copy = table.clone(D)
				if off.cannon then
					copy.cannonAt = nil
				end
				if off.fortify then
					copy.fortify = false
				end
				if off.horn then
					copy.horn = false
				end
				bots[side].D = copy
			end
			if hit and off.forest then
				bots[side].hooks.deposit = function() end
			end
		end
	end
	local turnEnds = nil -- когда кончится ход
	local function view(side)
		local st = armies[side]
		local lanes = Brain.lanes(m, side, Sim, bots[side].world)
		for lane = 1, 3 do
			lanes[lane].fortifyReady = clock >= (fortReady[side * 10 + lane] or 0)
		end
		return {
			turn = m.campTurn or m.turn, phase = m.phase, lanes = lanes,
			left = m.phase == "battle" and turnEnds and math.max(0, turnEnds - clock) or nil, -- как на сервере
			treasury = st.treasury, nextPrice = Army.nextPrice(st),
			hornAllowed = Sim.hornBlock(m, side, 1, clock) == nil,
			hornOn = Sim.hornOn(m, side),
		}
	end
	local dt = 0.1
	local tickN = 0
	local function tick()
		Sim.step(m, dt)
		clock += dt
		tickN += 1
		-- шкалы до этого шага: решая в один миг, ни один бот не видит ответа другого (как на сервере)
		local seen = { Army.scales(armies[1]), Army.scales(armies[2]) }
		-- кто из ботов думает первым, меняется каждый шаг (как и порядок волн)
		for _, side in ipairs(tickN % 2 == 1 and { 1, 2 } or { 2, 1 }) do
			if bots[side] then
				Brain.update(bots[side], dt, view(side))
			end
			local lane = gunner[side]
			if lane and clock >= nextShot[side] then
				local c = Brain.gun(m, side, lane) -- обе башни пали — стрелять неоткуда
				local target = c and Sim.cannonTarget(m, side, c.x, c.z, LD.cannon.range, LD.cannon.radius)
				if target then
					nextShot[side] = clock + LD.cannon.every
					cannonShots[side] += 1
					cannonHits[side] += Sim.cannonShot(m, side, target.x, target.z, LD.cannon.radius,
						LD.cannon.base + LD.cannon.perTurn * (m.turn - 1))
				end
			end
			local st = armies[side]
			local D = bots[side] and bots[side].D
			local wait = D and D.armyFromTurn and (m.turn or 1) < D.armyFromTurn -- учебный бот копит казну
			if D and D.afterEnemy and armies[3 - side].level < 2 and (m.turn or 1) < D.afterEnemy then
				wait = true -- и ждёт первого бойца соперника (как на сервере)
			end
			if D and D.maxLead and st.level >= armies[3 - side].level + D.maxLead then
				wait = true -- не уходит вперёд больше чем на maxLead уровней (как на сервере)
			end
			while not wait and not (D and D.maxLead and st.level >= armies[3 - side].level + D.maxLead) and Army.tryOpenChoice(st, 0) do
				local lv = st.choice.level
				local pick = 1
				if bots[side] then
					pick = Brain.pick(bots[side], lv, A.levels[lv].options, Army.scales(st), seen[3 - side])
				else
					pick = Army.botPick(st, rng)
				end
				Army.vote(st, "bot", pick)
				Army.resolve(st, 0, {})
				m.scales = { Army.scales(armies[1]), Army.scales(armies[2]) }
			end
		end
	end
	local function snapshot()
		local s = { hp = {}, maxHp = {}, army = {}, gold = {}, heroLevel = {} }
		for side = 1, 2 do
			s.hp[side], s.maxHp[side] = Sim.buildingHp(m, side)
			s.army[side] = armies[side].level
			s.gold[side] = armies[side].totalIncome
			s.heroLevel[side] = bots[side] and bots[side].level or 0
		end
		return s
	end
	local turns = {}
	local pauseAway, pauses = { 0, 0 }, 0
	local waveIndex = 0
	local lastTurn = opts.lastTurn or Army.lastTurn()
	for turn = 1, lastTurn do
		m.turn = turn
		m.campTurn = turn
		m.phase = "battle"
		-- switch = { side, turn, difficulty }: с этого хода бот стороны играет иначе (замер камбэка)
		local sw = opts.switch
		if sw and sw.turn == turn and bots[sw.side] then
			bots[sw.side].difficulty = sw.difficulty
			bots[sw.side].D = Config.Bot.levels[sw.difficulty]
		end
		for side = 1, 2 do
			Sim.refillMilitia(m, side)
		end
		turnEnds = clock + Army.wavesIn(turn) * A.waveEvery
		for _ = 1, Army.wavesIn(turn) do
			waveIndex += 1
			-- как на сервере: кто выходит первым, меняется каждую волну
			local first = (waveIndex % 2 == 1) ~= (opts.redFirst == true)
			for _, side in ipairs(first and { 1, 2 } or { 2, 1 }) do
				local got = math.floor(A.waveIncome * incomeMult(side) + 0.5)
				Army.deposit(armies[side], got)
				income[side].waves += got
				if farmPerWave[side] then
					Army.deposit(armies[side], farmPerWave[side])
					income[side].forest += farmPerWave[side]
				end
				Sim.spawnWave(m, side, Army.wave(armies[side], waveIndex), Army.multiplier(armies[side]), A.maxAlivePerLane, Army.siegeMult(armies[side]))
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
		turns[turn] = snapshot()
		if m.winner or turn == lastTurn then
			break
		end
		-- передышка: волн нет, кэмпы уже вернулись (на сервере BattleTurn = следующий ход)
		m.phase = "pause"
		m.campTurn = turn + 1
		pauses += 1
		-- как на сервере: в начале хода герои ботов на своей базе, ворота закрыты до конца передышки
		for side = 1, 2 do
			if bots[side] then
				Brain.sendHome(bots[side])
			end
		end
		for _ = 1, A.pause / dt do
			tick()
			-- проверка правила: в передышку бот не уходит от своей базы дальше, чем до казны
			for side = 1, 2 do
				local b = bots[side]
				if b then
					local d = math.max(math.abs(b.pos.x - b.world.altar.x), math.abs(b.pos.z - b.world.altar.z))
					pauseAway[side] = math.max(pauseAway[side], d)
				end
			end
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
	return {
		pauseAway = pauseAway, -- насколько далеко от алтаря бот отходил в передышки
		pauses = pauses,
		winner = m.winner,
		endTurn = m.turn,
		destroyed = m.citadel[1].hp <= 0 or m.citadel[2].hp <= 0, -- кончился сносом Цитадели, а не по прочности после 5 хода
		turns = turns,
		final = snapshot(),
		bots = bots,
		armies = armies,
		income = income,
		cannonHits = cannonHits,
		cannonShots = cannonShots,
		fortified = fortified,
		horns = horns,
		m = m,
	}
end

return BotMatch
