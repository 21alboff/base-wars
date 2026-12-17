-- LocalScript "AwayFromLobby" -> StarterPlayerScripts.Client
-- Пока игрок на своей базе (атрибут InHomeBase) или в Коридоре испытаний (InTrials), интерфейс лобби и боя
-- ему не нужен и закрывает середину экрана: верхняя плашка «Выберите расу и вид боя», выбор умений,
-- кнопка «Учебный матч», панель навыков. Этот скрипт выключает их окна целиком и включает обратно при выходе.
-- Свои окна у базы (HomeBaseUI) и Коридора (TrialUI) остаются.
-- В матче (атрибут MatchSide) ничего не прячется никогда: правило в Shared.HomeBaseRules.hideLobbyUi.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Rules = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("HomeBaseRules"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- Окна лобби и боя по именам ScreenGui
local HIDE = Rules.LobbyGuis

local hidden = {} -- окно -> было ли оно включено до того, как мы его спрятали

local function away()
	return Rules.hideLobbyUi(player:GetAttribute("InHomeBase"), player:GetAttribute("InTrials"), player:GetAttribute("MatchSide"))
end

local function apply()
	if away() then
		for _, name in ipairs(HIDE) do
			local g = playerGui:FindFirstChild(name)
			if g and g:IsA("ScreenGui") and hidden[g] == nil then
				hidden[g] = g.Enabled
				g.Enabled = false
			end
		end
	else
		for g, was in pairs(hidden) do
			if g.Parent then
				g.Enabled = was
			end
		end
		table.clear(hidden)
	end
end

player:GetAttributeChangedSignal("InHomeBase"):Connect(apply)
player:GetAttributeChangedSignal("InTrials"):Connect(apply)
player:GetAttributeChangedSignal("MatchSide"):Connect(apply) -- начался матч: интерфейс боя включается сразу
-- окна создаются своими скриптами в любом порядке: появилось окно, пока игрок не в лобби, прячем и его
playerGui.ChildAdded:Connect(function(g)
	if table.find(HIDE, g.Name) then
		task.defer(apply)
	end
end)
apply()
