-- Script "ProfileServer" -> ServerScriptService.Server
-- Запускает сохранение прогресса игрока (вся логика в модуле Server.Profiles)
-- и помнит последнюю выбранную расу: при следующем заходе она выбрана сразу.

local Races = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Races"))
local Profiles = require(script.Parent:WaitForChild("Profiles"))

Profiles.onLoaded(function(player, data)
	if player:GetAttribute("Race") == nil and data.lastRace and Races.isValid(data.lastRace) then
		player:SetAttribute("Race", data.lastRace)
	end
	player:GetAttributeChangedSignal("Race"):Connect(function()
		local race = player:GetAttribute("Race")
		if Races.isValid(race) then
			Profiles.setLastRace(player, race)
		end
	end)
end)
