-- Опыт: насколько выгодно бросить всю армию в одну линию. luau tests/onelane.luau -a <LostClashBonus> <LostBuildingBonus>
local Config = require("../src/shared/Config")
local args = { ... }
-- без аргументов берутся бонусы из Config.lua
Config.LostClashBonus = tonumber(args[1]) or Config.LostClashBonus
Config.LostBuildingBonus = tonumber(args[2]) or Config.LostBuildingBonus
args[1], args[2] = tostring(Config.LostClashBonus), tostring(Config.LostBuildingBonus)
local Sim = require("../src/shared/BattleSim").new(Config)
local function run(oneLane, N)
	local w, turns, bonus = 0, 0, 0
	for i = 1, N do
		local m = Sim.newMatch(); Sim.buildBases(m)
		local side = (i % 2) + 1
		local lane = (i % 3) + 1
		local last = 0
		for turn = 1, Config.MaxTurns do
			last = turn
			Sim.beginTurn(m, turn)
			local a, sp = {}, {}
			for s = 1, 2 do
				a[s], sp[s] = Sim.botDraft(m, s)
				if s == side and oneLane then
					-- сколько разрешено, в одну линию; остальное в соседнюю
					local n = 0
					for _, it in ipairs(a[s]) do
						n += 1
						it.lane = (n <= (Config.LaneSlots or 99)) and lane or (lane % 3 + 1)
					end
				end
				Sim.setCarry(m, s, sp[s])
			end
			Sim.startBattle(m, a)
			local t, done = 0, false
			while t < Config.BattleTime and not done do done = Sim.step(m, 0.1); t += 0.1 end
			Sim.endBattle(m)
			bonus += m.bonus[side]
			if m.winner then break end
		end
		Sim.decideWinner(m)
		if m.winner == side then w += 1 end
		turns += last
	end
	return w / N * 100, turns / N
end
local a, b = run(true, 300)
local c, d = run(false, 300)
print(string.format("бонусы %s/%s | максимум в одну линию: %.0f%% побед, %.2f хода | по трём линиям (зеркало): %.0f%%, %.2f хода", args[1], args[2], a, b, c, d))
