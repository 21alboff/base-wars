-- Script "TrialServer" -> ServerScriptService.Server
-- Запускает Коридор испытаний (вся логика в модуле Server.Trials) и ставит арку входа в лобби:
-- на поляне у точки появления, в 22 стадах к югу от неё. К северу (z −22) вход на свою базу.

local Trials = require(script.Parent:WaitForChild("Trials"))
local Build = require(script.Parent.Trials:WaitForChild("Build"))

local OFFSET = Vector3.new(0, 0, 22)

-- В комнате матча (отдельный сервер одного боя) Коридора нет: туда ходят из лобби
if require(script.Parent:WaitForChild("Rooms")).isMatchServer() then
	return
end

local spawn = workspace:WaitForChild("LobbySpawn", 300)
if not spawn then
	warn("Коридор: нет точки появления лобби, арка входа не поставлена")
	return
end

-- Земля под аркой: та же формула высоты, что у точки появления (рельеф может ещё строиться)
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Geo = require(Shared:WaitForChild("MapGeo")).new(require(Shared:WaitForChild("Config")))
local p = spawn.Position + OFFSET
local y = spawn:GetAttribute("FloorY") or Geo.walkHeight(p.X, p.Z) -- в замке-лобби пол ровный

-- Арка поперёк дороги от точки появления: проход вдоль Z
local cf = CFrame.lookAt(Vector3.new(p.X, y, p.Z), Vector3.new(spawn.Position.X, y, spawn.Position.Z))
local _, enterPrompt = Build.lobbyArch(cf, workspace)
enterPrompt.Triggered:Connect(function(player)
	Trials.enter(player)
end)
