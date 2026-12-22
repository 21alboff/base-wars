-- LocalScript "HomePlots" -> StarterPlayerScripts.Client
-- Свободные места своего замка: подошёл к табличке, и на месте проступает белый прозрачный контур будущего здания.
-- Невидимую модель Ghost кладёт на место сервер (Visuals.Homes.ghost). Показана всегда одна, ближняя.
-- Окно с описанием и покупкой открывает HomeQuestUI.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HomeWorlds = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("HomeWorlds"))
local player = Players.LocalPlayer

local REACH = 24 -- столько стадов от края места
local CLEAR = 0.8 -- прозрачность белой модели

local outline = Instance.new("Highlight")
outline.Name = "HomePlotOutline"
outline.FillTransparency = 1
outline.OutlineColor = Color3.new(1, 1, 1)
outline.OutlineTransparency = 0
outline.DepthMode = Enum.HighlightDepthMode.Occluded
outline.Enabled = false
outline.Parent = player:WaitForChild("PlayerGui")

local shown = nil
local function paint(ghost, transparency)
	for _, p in ipairs(ghost:GetChildren()) do
		if p:IsA("BasePart") and p.Transparency ~= transparency then
			p.Transparency = transparency
		end
	end
end

local function nearest()
	local origin, race = player:GetAttribute("HomeOrigin"), player:GetAttribute("HomeRace")
	local root = player.Character and player.Character.PrimaryPart
	local bases = workspace:FindFirstChild("HomeBases")
	if not origin or not race or not root or not bases then
		return nil
	end
	local land = HomeWorlds.get(race)
	local at = origin:PointToObjectSpace(root.Position)
	local best, bestD = nil, math.huge
	for _, plot in ipairs(land.plots) do
		local d = math.sqrt((plot.x - at.X) ^ 2 + (plot.z - at.Z) ^ 2) - math.max(plot.w, plot.d) / 2
		if d < REACH and d < bestD then
			best, bestD = plot, d
		end
	end
	if not best then
		return nil
	end
	for _, base in ipairs(bases:GetChildren()) do
		local o = base:GetAttribute("Origin")
		if o and (o.Position - origin.Position).Magnitude < 1 then
			local holder = base:FindFirstChild("Plot_" .. best.id)
			return holder and holder:FindFirstChild("Ghost")
		end
	end
	return nil
end

while true do
	local ghost = nearest()
	if shown and shown ~= ghost then
		if shown.Parent then
			paint(shown, 1)
		end
		shown = nil
	end
	if ghost then
		shown = ghost
		paint(ghost, CLEAR) -- каждый раз: части могли подгрузиться позже
	end
	outline.Adornee, outline.Enabled = ghost, ghost ~= nil
	task.wait(0.2)
end
