-- Script "CosmeticsServer" -> ServerScriptService.Server
-- Подключает облики из коллекции к игрокам (вся сборка — в модуле Server.Cosmetics):
-- атрибуты из профиля, табличка над героем, рукоять меча, знамя на своей базе, «Надеть» и жесты от клиента.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MatchRewards = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("MatchRewards"))
local Profiles = require(script.Parent:WaitForChild("Profiles"))
local Cosmetics = require(script.Parent:WaitForChild("Cosmetics"))

local remotes = Instance.new("Folder")
remotes.Name = "CosmeticsRemotes"
local EquipEvent = Instance.new("RemoteEvent")
EquipEvent.Name = "Equip" -- клиент -> сервер: ячейка ("badge" | "frame" | "sword" | "banner" | "parade"), id облика или "" — снять
EquipEvent.Parent = remotes
local EmoteEvent = Instance.new("RemoteEvent")
EmoteEvent.Name = "Emote" -- клиент -> сервер: id жеста; сервер -> все клиенты: игрок, id жеста (показывает EmoteFX)
EmoteEvent.Parent = remotes
remotes.Parent = ReplicatedStorage

local EMOTE_GAP = 3 -- секунд между жестами одного игрока
local EQUIP_GAP = 0.25

-- Знамя на своей базе игрока, если база сейчас стоит
local function refreshHomeBanner(player)
	local folder = workspace:FindFirstChild("HomeBases")
	local model = folder and folder:FindFirstChild("HomeBase_" .. player.UserId)
	local origin = model and model:GetAttribute("Origin")
	if model and typeof(origin) == "CFrame" then
		pcall(Cosmetics.homeBanner, model, origin, player)
	end
end

local function watchCharacter(player, character)
	task.defer(Cosmetics.refreshTag, player)
	character.ChildAdded:Connect(function(child)
		if child.Name == "HeroSword" then
			task.defer(Cosmetics.refreshSword, player)
		elseif child.Name == "Head" then
			task.defer(Cosmetics.refreshTag, player) -- новый аватар пересобирает тело
		end
	end)
	task.defer(Cosmetics.refreshSword, player)
end

local function onPlayer(player)
	player.CharacterAdded:Connect(function(character)
		watchCharacter(player, character)
	end)
	if player.Character then
		watchCharacter(player, player.Character)
	end
	player:GetAttributeChangedSignal("CosBadge"):Connect(function()
		Cosmetics.refreshTag(player)
	end)
	player:GetAttributeChangedSignal("CosFrame"):Connect(function()
		Cosmetics.refreshTag(player)
	end)
	for _, away in ipairs({ "MatchSide", "InTrials" }) do -- свою нарисованную рамку игрок в бою не видит
		player:GetAttributeChangedSignal(away):Connect(function()
			Cosmetics.refreshTag(player)
		end)
	end
	player:GetAttributeChangedSignal("CosSword"):Connect(function()
		Cosmetics.refreshSword(player)
	end)
	player:GetAttributeChangedSignal("CosBanner"):Connect(function()
		refreshHomeBanner(player)
	end)
end
Players.PlayerAdded:Connect(onPlayer)
for _, p in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayer, p)
end

Profiles.onLoaded(function(player, data)
	Cosmetics.applyLook(player, data)
end)
Profiles.onChanged(function(player, data)
	Cosmetics.applyLook(player, data)
end)

local lastEquip, lastEmote = {}, {}
EquipEvent.OnServerEvent:Connect(function(player, slot, id)
	local now = os.clock()
	if now - (lastEquip[player] or 0) < EQUIP_GAP then
		return
	end
	lastEquip[player] = now
	if type(slot) ~= "string" or type(id) ~= "string" or not MatchRewards.Slots[slot] then
		return
	end
	Profiles.update(player, function(data)
		return MatchRewards.equip(data, slot, id)
	end)
end)

EmoteEvent.OnServerEvent:Connect(function(player, id)
	local now = os.clock()
	if now - (lastEmote[player] or -99) < EMOTE_GAP then
		return
	end
	if not Cosmetics.canEmote(Profiles.get(player), id) then
		return
	end
	local character = player.Character
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return
	end
	lastEmote[player] = now
	EmoteEvent:FireAllClients(player, id)
end)

Players.PlayerRemoving:Connect(function(player)
	lastEquip[player] = nil
	lastEmote[player] = nil
end)
