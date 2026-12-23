-- Script "TrialServer" -> ServerScriptService.Server
-- Запускает Арену гладиаторов (вся логика в модуле Server.Trials) и вешает кнопку «Войти»
-- на портал Арены на площади лобби (сам портал строит Visuals/LobbyCastle).

local Trials = require(script.Parent:WaitForChild("Trials"))
local Build = require(script.Parent.Trials:WaitForChild("Build"))

-- В комнате матча (отдельный сервер одного боя) Арены нет: туда ходят из лобби
if require(script.Parent:WaitForChild("Rooms")).isMatchServer() then
	return
end

local spawn = workspace:WaitForChild("LobbySpawn", 300)
if not spawn then
	warn("Арена: нет точки появления лобби, вход не поставлен")
	return
end

local veil = require(script.Parent:WaitForChild("Visuals")).lobbyPortal("trials")
if not veil then
	warn("Арена: на площади лобби нет портала, вход не поставлен")
	return
end
local enterPrompt = Build.lobbyPrompt(veil)
enterPrompt.Triggered:Connect(function(player)
	Trials.enter(player)
end)
