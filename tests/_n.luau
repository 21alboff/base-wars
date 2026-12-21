local BotMatch = require("./lib/botmatch")
for seed = 1, 3 do
	local r = BotMatch.play({ diffs = { "hard", "normal" }, seed = seed })
	local b = r.bots[2]
	print(seed, "normal lvl", b.level, "camps", b.stats.camps, "gold", b.stats.gold, "idle", b.stats.idle, "cannon", math.floor(b.stats.cannonTime), "end", r.endTurn)
end
