-- Зависит ли лучшее решение от шкал врага: пробные бои за каждое из трёх решений против трёх врагов.
--   luau --codegen -O2 tests/armyvalue.luau           — уровни 3–8 (матчи доходят до 5–8)
--   luau --codegen -O2 tests/armyvalue.luau -a 36     — только уровни 3 и 6 (уровни можно считать параллельно)
-- Враг развил урон → лучше прочность, осаду → урон, прочность → осаду. В скобках — разница прочности баз в пунктах.
local Config = require("../src/shared/Config")
local Army = require("../src/shared/Army").new(Config)
local Sim = require("../src/shared/BattleSim").new(Config)
local A = Config.Army
local WAVES = 6
local SEEDS = 6

local function seeded(s)
	return function()
		s = (s * 1103515245 + 12345) % 2147483648
		return s / 2147483648
	end
end
-- Во что враг вкладывался до этого уровня и какой ответ должен быть лучшим
local FOES = { { "урон", 1, 3 }, { "здания", 2, 1 }, { "прочность", 3, 2 } }

local function stateOf(level, pick)
	local st = Army.newState(1)
	st.level = level
	for l = 2, level do
		st.picks[l] = pick(l)
	end
	return st
end

local function play(mine, foe, seed, swap)
	local m = Sim.newMatch()
	m.buildingHpMult = A.buildingHpMult
	m.rng = seeded(seed * 31 + 7)
	Sim.buildBases(m)
	Sim.startWar(m)
	m.turn, m.phase = 1, "battle"
	local me = swap and 2 or 1
	local armies = swap and { foe, mine } or { mine, foe }
	m.scales = { Army.scales(armies[1]), Army.scales(armies[2]) }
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

-- Последние два решения — один и тот же ответ: одно очко тонет в разбросе боя
local good, total = 0, 0
for ch in string.gmatch((...) or "345678", "%d") do
	local L = tonumber(ch)
	local parts = {}
	for _, foe in ipairs(FOES) do
		local enemy = stateOf(L, function()
			return foe[2]
		end)
		local score = { 0, 0, 0 }
		for option = 1, 3 do
			local mine = stateOf(L, function(l)
				return l >= L - 1 and option or l % 3 + 1
			end)
			for s = 1, SEEDS do
				score[option] += play(mine, enemy, s * 13 + L, s % 2 == 0) / SEEDS
			end
		end
		local best = table.find(score, math.max(score[1], score[2], score[3]))
		total += 1
		good += best == foe[3] and 1 or 0
		table.insert(parts, string.format("враг %s: %s (%+.0f %+.0f %+.0f)", foe[1], best == foe[3] and "да" or "НЕТ, лучше " .. FOES[best][1], score[1], score[2], score[3]))
	end
	print(string.format("уровень %d: %s", L, table.concat(parts, "; ")))
end
print(string.format("ответ на шкалу врага оказался лучшим в %d случаях из %d", good, total))
