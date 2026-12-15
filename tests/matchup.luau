-- Встречи отрядов на одной линии: все составы из 4 рекрутов против всех, с обеих сторон.
-- luau tests/matchup.luau  → доля побед каждого состава и средняя «ценность» каждого класса.
-- Нужен, чтобы видеть, как правки поведения (тактика юнитов) сдвигают баланс классов.
local Config = require("../src/shared/Config")
local Sim = require("../src/shared/BattleSim").new(Config)

local classes = Config.ClassOrder
local comps = {}
local function gen(start, cur)
	if #cur == 4 then
		table.insert(comps, table.clone(cur))
		return
	end
	for i = start, #classes do
		table.insert(cur, classes[i])
		gen(i, cur)
		table.remove(cur)
	end
end
gen(1, {})

local function army(comp, lane)
	local a = {}
	for _, c in ipairs(comp) do
		table.insert(a, { class = c, rank = 1, lane = lane })
	end
	return a
end

local function fight(c1, c2)
	local m = Sim.newMatch()
	Sim.buildBases(m)
	Sim.beginTurn(m, 1)
	Sim.startBattle(m, { army(c1, 2), army(c2, 2) })
	local t = 0
	while t < 60 and not m.laneWinner[2] do
		Sim.step(m, 0.1)
		t += 0.1
	end
	local w = m.laneWinner[2] or 0
	Sim.endBattle(m)
	return w
end

local score = {}
local classScore, classN = {}, {}
local pair = {}
for i, a in ipairs(comps) do
	score[i] = 0
	for j, b in ipairs(comps) do
		if i ~= j then
			local w1 = fight(a, b) -- a слева
			local w2 = fight(b, a) -- a справа
			local s = (w1 == 1 and 1 or w1 == 0 and 0.5 or 0) + (w2 == 2 and 1 or w2 == 0 and 0.5 or 0)
			score[i] += s / 2
		end
	end
	score[i] /= (#comps - 1)
	for _, c in ipairs(a) do
		classScore[c] = (classScore[c] or 0) + score[i]
		classN[c] = (classN[c] or 0) + 1
	end
end
-- чистые отряды друг против друга
for _, x in ipairs(classes) do
	local row = {}
	for _, y in ipairs(classes) do
		local w1 = fight({ x, x, x, x }, { y, y, y, y })
		local w2 = fight({ y, y, y, y }, { x, x, x, x })
		table.insert(row, string.format("%s:%s", string.sub(y, 1, 3), (w1 == 1 and "W" or w1 == 0 and "=" or "L") .. (w2 == 2 and "W" or w2 == 0 and "=" or "L")))
	end
	print(string.format("%-8s против  %s", x, table.concat(row, "  ")))
end
for _, c in ipairs(classes) do
	print(string.format("%-8s средняя доля побед составов с ним: %.1f%%", c, classScore[c] / classN[c] * 100))
end
local order = {}
for i in ipairs(comps) do
	table.insert(order, i)
end
table.sort(order, function(x, y)
	return score[x] > score[y]
end)
for k = 1, 5 do
	print(string.format("лучший %d: %s %.0f%%", k, table.concat(comps[order[k]], "+"), score[order[k]] * 100))
end
