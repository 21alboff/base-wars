-- Script "ProfileServer" -> ServerScriptService.Server
-- Запускает сохранение прогресса игрока (вся логика в модуле Server.Profiles)
-- и помнит последнюю выбранную расу: при следующем заходе она выбрана сразу.

local Races = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Races"))
local Profiles = require(script.Parent:WaitForChild("Profiles"))

local function applyRace(player, data)
	local current = player:GetAttribute("Race")
	if Races.isValid(current) then
		Profiles.setLastRace(player, current) -- выбрал или приехал с ней в комнату раньше, чем загрузился профиль
	elseif Races.isValid(data.lastRace) then
		player:SetAttribute("Race", data.lastRace)
	elseif not Profiles.isBusy(player) then
		player:SetAttribute("Race", Races.Default)
	end
	-- профиль занят другим сервером: расу не ставим (бой и так возьмёт расу по умолчанию), иначе после
	-- догрузки её было бы не отличить от выбора игрока (отчёт dot 125)
end

Profiles.onReloaded(applyRace)
Profiles.onLoaded(function(player, data)
	applyRace(player, data)
	player:GetAttributeChangedSignal("Race"):Connect(function()
		local race = player:GetAttribute("Race")
		if Races.isValid(race) then
			Profiles.setLastRace(player, race)
		end
	end)
end)
