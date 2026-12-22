-- Script "TestModeServer" -> ServerScriptService.Server
-- Тестовый режим с бесконечной валютой (правила в Shared.TestMode). Доступен всем в Studio, а в опубликованной
-- игре только её владельцу: доступ проверяет сервер, клиент лишь показывает строку в лавке (атрибут TestAllowed).
--
-- TestModeRequest: клиент -> сервер "on" | "new" (с нуля) | "off"; сервер -> клиент: текст ответа.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Economy = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Economy"))
local Profiles = require(script.Parent:WaitForChild("Profiles"))
local HomeBase = require(script.Parent:WaitForChild("HomeBase"))

local RequestEvent = Instance.new("RemoteEvent")
RequestEvent.Name = "TestModeRequest"
RequestEvent.Parent = ReplicatedStorage

local OWNER_RANK = 255 -- ранг владельца группы Roblox
local allowed = {} -- [Player] = true

local function isOwner(player)
	if RunService:IsStudio() then
		return true
	elseif game.CreatorType == Enum.CreatorType.Group then
		local ok, rank = pcall(player.GetRankInGroup, player, game.CreatorId)
		return ok and rank == OWNER_RANK
	end
	return game.CreatorId ~= 0 and player.UserId == game.CreatorId
end

local function onPlayer(player)
	if isOwner(player) and player.Parent == Players then
		allowed[player] = true
		player:SetAttribute("TestAllowed", true)
	end
end
Players.PlayerAdded:Connect(onPlayer)
for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayer, player)
end
Players.PlayerRemoving:Connect(function(player)
	allowed[player] = nil
end)

local TEXT = {
	on = "Тестовый режим включён, настоящий прогресс не меняется.",
	new = "Тестовый режим: начали с нуля, настоящий прогресс не меняется.",
	off = "Тестовый режим выключен, ваш прогресс на месте.",
}

RequestEvent.OnServerEvent:Connect(function(player, action)
	if not allowed[player] or type(action) ~= "string" or not TEXT[action] then
		return
	end
	if player:GetAttribute("MatchSide") or player:GetAttribute("InTrials") or player:GetAttribute("InHomeBase")
		or workspace:GetAttribute("MatchRoom") then
		RequestEvent:FireClient(player, "Переключать тестовый режим можно только в лобби.")
		return
	end
	-- замок стоит по старому прогрессу: убираем, при входе он построится по новому
	if not HomeBase.reset(player) then
		RequestEvent:FireClient(player, "Замок сейчас строится, попробуйте через пару секунд.")
		return
	end
	if not Profiles.setTest(player, action ~= "off", action == "new") then
		RequestEvent:FireClient(player, "Прогресс ещё загружается, попробуйте чуть позже.")
		return
	end
	Profiles.update(player, function(data)
		Economy.rollDeal(data, os.time())
	end)
	RequestEvent:FireClient(player, TEXT[action])
end)
