-- Заглушка сохранения прогресса для предпросмотра: настоящий Profiles ждёт DataStore и игроков Roblox.
-- Сам Profiles проверяет tests/profile.luau.
local Profiles = { matches = {} }
function Profiles.recordMatch(player, result, mode)
	table.insert(Profiles.matches, { player, result, mode })
end
return setmetatable(Profiles, { __index = function() return function() end end })
