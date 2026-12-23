-- Какой вариант каждого уровня армии сильнее на деле: замер для Config.Army.trials (пометка «Советуем»).
--   luau --codegen -O2 tests/armyvalue.luau            — все уровни, 36 ситуаций на уровень (около 4 минут)
--   luau --codegen -O2 tests/armyvalue.luau -a 29      — только уровни 2 и 9 (уровни можно считать параллельно)
-- Ситуация: 4 состава армии врага × враг на уровень слабее, равен или сильнее × 3 своих прежних набора.
-- В каждой 7 волн без героев за обе стороны; сравниваем, насколько прочность своей базы больше вражеской.
-- Ошибка, если числа в Config.Army.trials разошлись с замером: перенесите новые.
local Config = require("../src/shared/Config")
local Army = require("../src/shared/Army").new(Config)
local Sim = require("../src/shared/BattleSim").new(Config)
local A = Config.Army

local function seeded(s)
	return function()
		s = (s * 1103515245 + 12345) % 2147483648
		return s / 2147483648
	end
end
-- номера вариантов на уровнях 2..9
local ENEMIES = {
	{ "лучницы", { 2, 1, 1, 1, 2, 1, 2, 2 } },
	{ "всадники", { 2, 2, 2, 1, 1, 1, 1, 1 } },
	{ "осадные", { 1, 1, 2, 2, 1, 2, 2, 1 } },
	{ "копейщики", { 2, 1, 2, 2, 2, 1, 2, 1 } },
}
local MINE = { { 2, 1, 2, 1, 1, 1, 1, 1 }, { 2, 1, 1, 2, 2, 1, 2, 2 }, { 1, 2, 2, 1, 1, 2, 1, 1 } }
local MARGIN = 3 -- разница меньше стольких пунктов прочности — ничья

local function stateOf(picks, level)
	local st = Army.newState(1)
	st.level = level
	for l = 2, level do
		st.picks[l] = picks[l - 1]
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
	local armies = swap and { foe, mine } or { mine, foe }
	for side = 1, 2 do
		Sim.refillMilitia(m, side)
	end
	for w = 1, 7 do
		for _, side in ipairs(((w % 2 == 1) ~= (seed % 2 == 0)) and { 1, 2 } or { 2, 1 }) do
			local st = armies[side]
			Sim.spawnWave(m, side, Army.wave(st, w), Army.multiplier(st), A.maxAlivePerLane, Army.siegeMult(st))
		end
		for _ = 1, A.waveEvery / 0.1 do
			Sim.step(m, 0.1)
			if m.winner then
				break
			end
		end
		Sim.prune(m)
		if m.winner then
			break
		end
	end
	local me = swap and 2 or 1
	local h, hMax = Sim.buildingHp(m, me)
	local e, eMax = Sim.buildingHp(m, 3 - me)
	return h / hMax * 100 - e / eMax * 100
end

local failed = 0
for ch in string.gmatch((...) or "23456789", "%d") do
	local L = tonumber(ch)
	local wins, ties, parts = { 0, 0 }, 0, {}
	for _, enemy in ipairs(ENEMIES) do
		local sum = 0
		for _, shift in ipairs({ -1, 0, 1 }) do
			local foe = stateOf(enemy[2], math.clamp(L + shift, 1, 9))
			for _, prior in ipairs(MINE) do
				local score = { 0, 0 }
				for option = 1, 2 do
					local picks = table.clone(prior)
					picks[L - 1] = option
					for s = 1, 2 do
						score[option] += play(stateOf(picks, L), foe, s * 13 + L, s == 2) / 2
					end
				end
				local diff = score[2] - score[1]
				sum += diff / 9
				if diff > MARGIN then
					wins[2] += 1
				elseif diff < -MARGIN then
					wins[1] += 1
				else
					ties += 1
				end
			end
		end
		table.insert(parts, string.format("%s %+.1f", enemy[1], sum))
	end
	print(string.format("уровень %d: первый лучше в %d, второй в %d, ничья %d; второй минус первый: %s", L, wins[1], wins[2], ties, table.concat(parts, ", ")))
	local t = A.trials[L]
	if t[1] ~= wins[1] or t[2] ~= wins[2] or A.trialCount ~= wins[1] + wins[2] + ties then
		failed += 1
		print(string.format("ОШИБКА: уровень %d, в Config.Army.trials { %d, %d }, а по замеру { %d, %d }", L, t[1], t[2], wins[1], wins[2]))
	end
end
if failed > 0 then
	error(failed .. " советов не совпали с замером")
end
print("советы совпадают с замером")
