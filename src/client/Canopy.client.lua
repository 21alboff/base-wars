-- LocalScript "Canopy" -> StarterPlayerScripts.Client
-- Крона дерева между камерой и героем (или вокруг самой камеры) становится почти прозрачной, чтобы был виден бой.
-- Только картинка у этого игрока: стволы остаются твёрдыми. Что закрывает вид, решает Shared.CanopyRules.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Rules = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CanopyRules"))

local player = Players.LocalPlayer
local NEAR = 70 -- дальше этого от камеры кроны не проверяем
local NEAR_EVERY = 0.5 -- секунд между поисками ближних крон
local CHECK_EVERY = 0.1
local SPEED = 6 -- долей прозрачности в секунду

local plants = {} -- [деталь] = { part, start, goal, now }
local near = {}
local changing = {} -- кроны, чья прозрачность сейчас меняется
local nearIn, checkIn = 0, 0

local function add(part)
	if part:IsA("BasePart") then
		plants[part] = { part = part, start = Rules.start(part.Name), goal = 0, now = 0 }
	end
end
CollectionService:GetInstanceAddedSignal(Rules.TAG):Connect(add)
CollectionService:GetInstanceRemovedSignal(Rules.TAG):Connect(function(part)
	local p = plants[part]
	plants[part] = nil
	if p then
		changing[p] = nil
	end
end)
for _, part in ipairs(CollectionService:GetTagged(Rules.TAG)) do
	add(part)
end

local function want(p, goal)
	if p.goal ~= goal then
		p.goal = goal
		changing[p] = true
	end
end

local function findNear(eye)
	local list = {}
	for part, p in pairs(plants) do
		if (part.Position - eye).Magnitude < NEAR then
			table.insert(list, p)
		elseif p.goal ~= 0 then
			want(p, 0)
		end
	end
	near = list
end

RunService.RenderStepped:Connect(function(dt)
	nearIn -= dt
	checkIn -= dt
	if checkIn <= 0 then
		checkIn = CHECK_EVERY
		local camera = workspace.CurrentCamera
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		local watching = camera and root and camera.CameraType == Enum.CameraType.Custom
		if watching and nearIn <= 0 then
			nearIn = NEAR_EVERY
			findNear(camera.CFrame.Position)
		end
		for _, p in ipairs(near) do
			local cf = p.part.CFrame
			want(p, watching and Rules.hide(p.part.Size, p.start, cf:PointToObjectSpace(camera.CFrame.Position),
				cf:PointToObjectSpace(root.Position)) or 0)
		end
	end
	for p in pairs(changing) do
		local step = SPEED * dt
		p.now += math.clamp(p.goal - p.now, -step, step)
		if math.abs(p.goal - p.now) < 0.001 then
			p.now = p.goal
			changing[p] = nil
		end
		p.part.LocalTransparencyModifier = p.now
	end
end)
