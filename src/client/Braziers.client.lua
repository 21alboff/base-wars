-- LocalScript: свет жаровен дрожит вместе с огнём. Огонь ставит Castle.brazier и метит его LiveFire
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local NEAR = 110 -- дальше дрожь не видна
local fires = {} -- деталь -> { свет, его яркость, сдвиг }

local function add(part)
	local light = part:FindFirstChildOfClass("PointLight") or part:WaitForChild("PointLight", 10)
	if light then
		local p = part.Position
		fires[part] = { light = light, power = light.Brightness, seed = (p.X * 0.7 + p.Z * 1.3) % 6.283 }
	end
end

CollectionService:GetInstanceAddedSignal("LiveFire"):Connect(add)
CollectionService:GetInstanceRemovedSignal("LiveFire"):Connect(function(part)
	fires[part] = nil
end)
for _, part in ipairs(CollectionService:GetTagged("LiveFire")) do
	task.spawn(add, part)
end

local wait = 0
RunService.Heartbeat:Connect(function(dt)
	wait += dt
	local camera = workspace.CurrentCamera
	if wait < 1 / 15 or not camera then
		return
	end
	wait = 0
	local eye, t = camera.CFrame.Position, os.clock()
	for part, f in pairs(fires) do
		if (part.Position - eye).Magnitude < NEAR then
			f.light.Brightness = f.power * (0.9 + 0.16 * math.sin(t * 9.1 + f.seed) + 0.1 * math.sin(t * 15.7 + f.seed * 2))
		end
	end
end)
