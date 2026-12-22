-- LocalScript "LobbyWater" -> StarterPlayerScripts.Client
-- Вода в чаше фонтана на площади лобби: отражает небо, по ней бегут блики. Блики — одна картинка в два слоя,
-- слои плывут навстречу. Рисует клиент; в лёгкой графике слой один и стоит на месте.

local RunService = game:GetService("RunService")
local LiteMode = require(script.Parent:WaitForChild("LiteMode"))

local CAUSTICS = "rbxassetid://92651644799884" -- tools/textures: Caustics_color
local SEE = 260 -- дальше от камеры блики не двигаются

local function layer(water, studs, transparency)
	local t = Instance.new("Texture")
	t.Name = "Caustics"
	t.Texture = CAUSTICS
	t.Face = Enum.NormalId.Right -- у стоячего цилиндра верх — это +X
	t.StudsPerTileU = studs
	t.StudsPerTileV = studs
	t.Transparency = transparency
	t.Color3 = Color3.fromRGB(214, 246, 255)
	t.Parent = water
	return t
end

local function dress(water)
	water.Color = Color3.fromRGB(34, 118, 140)
	water.Reflectance = 0.22
	local a, b = layer(water, 13, 0.45), layer(water, 19, 0.62)
	local function lite()
		b.Transparency = LiteMode.isOn() and 1 or 0.62
	end
	lite()
	local changed = LiteMode.Changed:Connect(lite)
	local t = 0
	local beat
	beat = RunService.Heartbeat:Connect(function(dt)
		if not water:IsDescendantOf(workspace) then
			beat:Disconnect()
			changed:Disconnect()
			return
		end
		local camera = workspace.CurrentCamera
		if LiteMode.isOn() or not camera or (camera.CFrame.Position - water.Position).Magnitude > SEE then
			return
		end
		t += dt
		a.OffsetStudsU, a.OffsetStudsV = (t * 0.55) % 13, (t * 0.35) % 13
		b.OffsetStudsU, b.OffsetStudsV = (-t * 0.4) % 19, (t * 0.5) % 19
	end)
end

-- площадь может прийти позже скрипта и прийти снова после боя
local function check(d)
	if d.Name == "FountainWater" and d:IsA("BasePart") and not d:FindFirstChild("Caustics") then
		dress(d)
	end
end
local function watch(lobby)
	lobby.DescendantAdded:Connect(check)
	for _, d in ipairs(lobby:GetDescendants()) do
		check(d)
	end
end
workspace.ChildAdded:Connect(function(child)
	if child.Name == "LobbyCastle" then
		watch(child)
	end
end)
if workspace:FindFirstChild("LobbyCastle") then
	watch(workspace.LobbyCastle)
end
