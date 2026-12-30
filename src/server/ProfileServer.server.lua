-- Script "ProfileServer" -> ServerScriptService.Server
-- Запускает сохранение прогресса игрока (вся логика в модуле Server.Profiles)
-- и помнит последнюю выбранную расу и класс героя: при следующем заходе они выбраны сразу.

local Races = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Races"))
local Profiles = require(script.Parent:WaitForChild("Profiles"))
local Heroes = require(script.Parent:WaitForChild("Heroes"))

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

-- Класс, который игрок выбрал сам (метка ClassPicked), запоминается. Маг, поставленный по умолчанию, выбором не считается
-- и сохранённый класс не затирает (отчёт dot 497)
local function applyClass(player, data)
	local picked = player:GetAttribute("ClassPicked")
	if Heroes.isClass(picked) then
		Profiles.setLastClass(player, picked)
	else
		Heroes.restoreClass(player, data.lastClass)
	end
end

Profiles.onReloaded(function(player, data)
	applyRace(player, data)
	applyClass(player, data)
end)
Profiles.onLoaded(function(player, data)
	applyRace(player, data)
	applyClass(player, data)
	player:GetAttributeChangedSignal("ClassPicked"):Connect(function()
		local class = player:GetAttribute("ClassPicked")
		if Heroes.isClass(class) then
			Profiles.setLastClass(player, class)
		end
	end)
	player:GetAttributeChangedSignal("Race"):Connect(function()
		local race = player:GetAttribute("Race")
		if Races.isValid(race) then
			Profiles.setLastRace(player, race)
		end
	end)
end)
