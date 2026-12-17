-- Заглушка сохранения прогресса для предпросмотра: настоящий Profiles ждёт DataStore и игроков Roblox.
-- Сам Profiles проверяет tests/profile.luau.
local Profiles = { matches = {} }
function Profiles.recordMatch(player, result, mode)
	table.insert(Profiles.matches, { player, result, mode })
end
function Profiles.finishMatch(player, result, mode, matchId, tutorial, info)
	table.insert(Profiles.matches, { player, result, mode, info = info })
	return { result = result, lines = {}, seals = 0, unlocked = {} }
end
Profiles.rewardsSent = {}
function Profiles.sendReward(player, out)
	table.insert(Profiles.rewardsSent, { player, out })
end
return setmetatable(Profiles, { __index = function() return function() end end })
