-- Есть ли на каждом уровне армии настоящий выбор: пробные бои, в которых сравниваются три решения.
--   luau --codegen -O2 tests/armyvalue.luau -a 2345678 9   — все уровни
--   luau --codegen -O2 tests/armyvalue.luau -a 29           — только уровни 2 и 9 (уровни можно считать параллельно)
local Config = require("../src/shared/Config")
local Army = require("../src/shared/Army").new(Config)
local Sim = require("../src/shared/BattleSim").new(Config)
local A = Config.Army
local WAVES = 8
local SEEDS = 4
local MARGIN = 3 -- разница меньше стольких пунктов прочности — ничья

local function seeded(s)
	return function()
		s = (s * 1103515245 + 12345) % 2147483648
		return s / 2147483648
	end
end
-- Как армия выбирала раньше: всё в атаку, всё ровно, всё в оборону
local FOES = { { "враг атакует", 1 }, { "враг ровный", 2 }, { "враг в обороне", 3 } }
-- Обстановка: разница уровней врага (с 6 уровня её не берём: один уровень там решает весь бой), прочность внешних башен трёх линий у нас и у врага
local SCENES = {
	{ "поровну", 0, { 1, 1, 1 }, { 1, 1, 1 } },
	{ "нас давят", 1, { 0, 0.4, 0.7 }, { 1, 1, 1 } },
	{ "мы давим", -1, { 1, 1, 1 }, { 0, 0.4, 0.7 } },
	{ "размен", 0, { 0, 0.5, 0.5 }, { 0.5, 0.5, 0 } },
}

local function stateOf(level, pick)
	local st = Army.newState(1)
	st.level = level
	for l = 2, level do
		st.picks[l] = type(pick) == "function" and pick(l) or pick
	end
	return st
end

local function play(mine, foe, scene, repair, seed, swap)
	local m = Sim.newMatch()
	m.buildingHpMult = A.buildingHpMult
	m.rng = seeded(seed * 31 + 7)
	Sim.buildBases(m)
	Sim.startWar(m)
	m.turn, m.phase = 1, "battle"
	local me = swap and 2 or 1
	for k, share in ipairs({ scene[3], scene[4] }) do
		local side = k == 1 and me or 3 - me
		for lane = 1, 3 do
			for i = 1, 2 do
				local t = m.towers[side][lane][i]
				t.hp = t.maxHp * share[lane]
			end
		end
	end
	if repair then
		Sim.repairTowers(m, me, repair)
	end
	local armies = swap and { foe, mine } or { mine, foe }
	for side = 1, 2 do
		Sim.refillMilitia(m, side)
	end
	for w = 1, WAVES do
		for _, side in ipairs(((w % 2 == 1) ~= (seed % 2 == 0)) and { 1, 2 } or { 2, 1 }) do
			local st = armies[side]
			Sim.spawnWave(m, side, Army.wave(st, w), Army.multiplier(st), A.maxAlivePerLane, Army.siegeMult(st))
		end
		for _ = 1, A.waveEvery / 0.1 do
			Sim.step(m, 0.1)
			if m.winner then
				return (m.winner == me and 1 or m.winner == 0 and 0 or -1) * (100 + 5 * (WAVES - w))
			end
		end
		Sim.prune(m)
	end
	local h, hMax = Sim.buildingHp(m, me)
	local e, eMax = Sim.buildingHp(m, 3 - me)
	return h / hMax * 100 - e / eMax * 100
end

local failed = 0
for ch in string.gmatch((...) or "23456789", "%d") do
	local L = tonumber(ch)
	local wins, ties, mean, best = { 0, 0, 0 }, 0, { 0, 0, 0 }, {}
	for si, scene in ipairs(SCENES) do
		local sub = { 0, 0, 0 }
		for fi, enemy in ipairs(FOES) do
			local foe = stateOf(L <= 5 and math.max(1, L + scene[2]) or L, enemy[2])
			local score = { 0, 0, 0 }
			for option = 1, 3 do
				local mine = stateOf(L, function(l)
					return (l + fi + si) % 3 + 1
				end)
				mine.picks[L] = option
				mine.since = { [L] = 0 }
				local o = A.levels[L].options[option]
				for s = 1, SEEDS do
					score[option] += play(mine, foe, scene, o.repair, s * 13 + L, s % 2 == 0) / SEEDS
				end
				mean[option] += score[option] / 12
				sub[option] += score[option] / 3
			end
			local top = math.max(score[1], score[2], score[3])
			local near = 0
			for option = 1, 3 do
				if score[option] >= top - MARGIN then
					near += 1
				end
			end
			if near == 3 then
				ties += 1
			else
				wins[table.find(score, top)] += 1
			end
		end
		table.insert(best, string.format("%s %+.0f %+.0f %+.0f", scene[1], sub[1], sub[2], sub[3]))
	end
	print(string.format("уровень %d: лучше атака %d, ровное %d, оборона %d, всё равно %d | среднее %+.0f %+.0f %+.0f | %s", L, wins[1], wins[2], wins[3], ties,
		mean[1], mean[2], mean[3], table.concat(best, "; ")))
end
