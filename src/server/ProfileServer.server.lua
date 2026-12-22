-- Script "ProfileServer" -> ServerScriptService.Server
-- Запускает сохранение прогресса игрока (вся логика в модуле Server.Profiles)
-- и помнит последнюю выбранную расу: при следующем заходе она выбрана сразу.

local Races = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Races"))
local Profiles = require(script.Parent:WaitForChild("Profiles"))

Profiles.onLoaded(function(player, data)
	local current = player:GetAttribute("Race")
	if Races.isValid(current) then
		Profiles.setLastRace(player, current) -- выбрал или приехал с ней в комнату раньше, чем загрузился профиль
	else
		player:SetAttribute("Race", Races.isValid(data.lastRace) and data.lastRace or Races.Default)
	end
	player:GetAttributeChangedSignal("Race"):Connect(function()
		local race = player:GetAttribute("Race")
		if Races.isValid(race) then
			Profiles.setLastRace(player, race)
		end
	end)
end)
