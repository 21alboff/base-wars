-- LocalScript "Canopy" -> StarterPlayerScripts.Client
-- Крона дерева между камерой и героем (или вокруг самой камеры) становится почти прозрачной, чтобы был виден бой.
-- Так же и крупные постройки рядом с лагерями: мельницы, палатки, руины, камни (их помечает Visuals/ViewBlock).
-- Только картинка у этого игрока: стволы и стены остаются твёрдыми. Что закрывает вид, решает Shared.CanopyRules.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Rules = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CanopyRules"))

local player = Players.LocalPlayer
local NEAR = 70 -- дальше этого от камеры кроны не проверяем
local NEAR_EVERY = 0.5 -- секунд между поисками ближних крон
local CHECK_EVERY = 0.1
local HOLD = 0.2 -- столько секунд вид должен быть открыт, прежде чем крона вернётся: на самом краю она мигала бы
local SPEED = 6 -- долей прозрачности в секунду

local plants = {} -- [крона или постройка] = { root, start или box, size, parts, goal, now }
local near = {}
local changing = {} -- кроны, чья прозрачность сейчас меняется
local nearIn, checkIn = 0, 0

local function addCrown(part)
	if part:IsA("BasePart") then
		plants[part] = { root = part, parts = { part }, start = part:GetAttribute("CrownStart") or Rules.start(part.Name), goal = 0, now = 0 }
	end
end
local function addBlock(root)
	local box, size = root:GetAttribute("ViewCenter"), root:GetAttribute("ViewSize")
	if box and size then
		plants[root] = { root = root, parts = {}, box = box, size = size, goal = 0, now = 0 }
	end
end
for tag, add in pairs({ [Rules.TAG] = addCrown, [Rules.BLOCK_TAG] = addBlock }) do
	CollectionService:GetInstanceAddedSignal(tag):Connect(add)
	CollectionService:GetInstanceRemovedSignal(tag):Connect(function(root)
		local p = plants[root]
		plants[root] = nil
		if p then
			changing[p] = nil
		end
	end)
	for _, root in ipairs(CollectionService:GetTagged(tag)) do
		add(root)
	end
end

local function want(p, goal)
	if p.goal ~= goal then
		if p.box and p.now == 0 then
			-- детали постройки доезжают с сервера по частям, поэтому список берём перед каждым скрытием
			p.parts = {}
			for _, d in ipairs(p.root:GetDescendants()) do
				if d:IsA("BasePart") then
					table.insert(p.parts, d)
				end
			end
		end
		p.goal = goal
		changing[p] = true
	end
end

local function findNear(eye)
	local list = {}
	for _, p in pairs(plants) do
		if ((p.box or p.root).Position - eye).Magnitude < NEAR then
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
			local goal = 0
			if watching then
				local cf = p.box or p.root.CFrame
				local eye, hero = cf:PointToObjectSpace(camera.CFrame.Position), cf:PointToObjectSpace(root.Position)
				goal = p.box and Rules.hideBox(p.size, eye, hero) or not p.box and Rules.hide(p.root.Size, p.start, eye, hero) or 0
			end
			if goal > 0 then
				p.open = 0
			elseif watching and p.goal > 0 then
				p.open += CHECK_EVERY
				goal = p.open <= HOLD and p.goal or 0
			end
			want(p, goal)
		end
	end
	for p in pairs(changing) do
		local step = SPEED * dt
		p.now += math.clamp(p.goal - p.now, -step, step)
		if math.abs(p.goal - p.now) < 0.001 then
			p.now = p.goal
			changing[p] = nil
		end
		for _, part in ipairs(p.parts) do
			part.LocalTransparencyModifier = p.now
		end
	end
end)
