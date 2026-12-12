-- Прогон матчей без Studio: luau tests/sim.luau -a 300 [bot]
-- Сторона 1 играет случайно (как неопытный игрок), сторона 2 — бот.
local Config = require("../src/shared/Config")
local BattleSim = require("../src/shared/BattleSim")
local Sim = BattleSim.new(Config)

local args = { ... }
local N = tonumber(args[1]) or 200
local MODE = args[2] or "random" -- random | bot (бот против бота)

local function randomDraft(m)
	local draft, spent = {}, 0
	for _ = 1, 40 do
		local r = math.random(#Config.Ranks)
		local rk = Config.Ranks[r]
		if rk.unlockTurn <= m.turn and spent + rk.cost <= m.gold[1] and #draft < Config.ArmySlots then
			spent += rk.cost
			table.insert(draft, {
				class = Config.ClassOrder[math.random(#Config.ClassOrder)],
				rank = r,
				lane = math.random(3),
			})
		end
	end
	return draft
end

local wins = { [0] = 0, 0, 0 }
local turnsSum, byCitadel, timeouts, battles = 0, 0, 0, 0
local towersLost = { 0, 0 }
local turnHist = {}
for i = 1, N do
	math.randomseed(i)
	local m = Sim.newMatch()
	Sim.buildBases(m)
	local lastTurn = 0
	for turn = 1, Config.MaxTurns do
		lastTurn = turn
		Sim.beginTurn(m, turn)
		local a1, s1
		if MODE == "bot" then
			a1, s1 = Sim.botDraft(m, 1)
		else
			a1, s1 = Sim.validateDraft(randomDraft(m), m.gold[1], turn)
		end
		local a2, s2 = Sim.botDraft(m, 2)
		Sim.setCarry(m, 1, s1)
		Sim.setCarry(m, 2, s2)
		Sim.startBattle(m, { a1, a2 })
		local t, done = 0, false
		while t < Config.BattleTime and not done do
			done = Sim.step(m, 0.1)
			t += 0.1
		end
		battles += 1
		if not done then
			timeouts += 1
		end
		Sim.endBattle(m)
		if m.winner then
			byCitadel += 1
			break
		end
	end
	for side = 1, 2 do
		for lane = 1, 3 do
			for _, t in ipairs(m.towers[side][lane]) do
				if t.hp <= 0 then
					towersLost[side] += 1
				end
			end
		end
	end
	wins[Sim.decideWinner(m)] += 1
	turnsSum += lastTurn
	turnHist[lastTurn] = (turnHist[lastTurn] or 0) + 1
end

print(string.format("матчей %d | игрок %d, бот %d, ничьих %d", N, wins[1], wins[2], wins[0]))
print(string.format("средняя длина %.2f хода | разрушением Цитадели %d%% | боёв по таймеру %d%%",
	turnsSum / N, byCitadel / N * 100, timeouts / battles * 100))
print(string.format("башен потеряно за матч: игрок %.2f, бот %.2f", towersLost[1] / N, towersLost[2] / N))
local h = {}
for t = 1, Config.MaxTurns do
	table.insert(h, t .. ":" .. (turnHist[t] or 0))
end
print("матчей по длине (ход:кол-во)  " .. table.concat(h, "  "))
