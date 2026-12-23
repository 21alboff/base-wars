-- Script "TutorialPortal" -> ServerScriptService.Server
-- Вешает кнопку «Войти» на портал «Учебный матч» площади лобби (сам портал строит Visuals/LobbyCastle).
-- Бой просит клиент (TutorialUI: он же ведёт урок), сервер начинает его в BattleServer.

local Server = script.Parent
local Visuals = require(Server:WaitForChild("Visuals"))

while not Visuals.worldBuilt do
	task.wait(0.5)
end
-- в комнате матча (отдельный сервер одного боя) учебного боя нет
if require(Server:WaitForChild("Rooms")).isMatchServer() then
	return
end
local veil = Visuals.lobbyPortal("tutorial")
if not veil then
	warn("Обучение: на площади лобби нет портала «Учебный матч»")
	return
end
local prompt = Instance.new("ProximityPrompt")
prompt.Name = "TutorialPortal"
prompt.ActionText = "Войти"
prompt.ObjectText = "Учебный матч"
prompt.HoldDuration = 0
prompt.MaxActivationDistance = 10
prompt.RequiresLineOfSight = false
prompt.Parent = veil
