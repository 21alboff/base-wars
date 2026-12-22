-- ModuleScript "KingdomLife" -> StarterPlayerScripts.Client.HomeLife
-- Живность острова Королевства на экране игрока (docs/home-worlds.md): чайки кружат над бухтой и маяком,
-- лодки качаются на воде, крутятся крылья мельницы. Лодки и крылья ставит сервер заготовками с атрибутами Bob и Spin
-- (Visuals/Homes/KingdomLand), здесь двигаются только их детали. Всё созданное убирает остановка.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Shapes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("BirdShapes"))

local SHOULDER = Vector3.new(0.3, 1.32, -0.35) -- правое плечо птицы при масштабе 1 (tools/hdcloud/bird_sculpt.py)
local SCALE = 1.3
-- круги чаек в рамке базы: центр x, z, высота, полуоси, скорость (рад/с), сдвиг
local CIRCLES = {
	{ -84, -178, 34, 46, 30, 0.2, 0 },
	{ -150, -118, 52, 60, 36, -0.16, 2 },
	{ -60, -150, 26, 34, 44, 0.24, 4 },
	{ 60, -190, 44, 80, 30, -0.13, 1 },
	{ 180, -30, 58, 54, 50, 0.15, 3 },
}

local function bird(folder)
	local models = ReplicatedStorage:FindFirstChild("WeaponModels")
	local b = {}
	for _, what in ipairs({ "Body", "WingR", "WingL" }) do
		local name = "Bird_Gull_" .. what
		local shape, hd = Shapes[name], models and models:FindFirstChild(name)
		local mesh = hd and hd:FindFirstChildWhichIsA("BasePart", true)
		local p = mesh and mesh:Clone() or Instance.new("Part")
		if not mesh then
			p.Material = Enum.Material.SmoothPlastic
			p.Color = Color3.fromRGB(236, 236, 232)
			p.Size = what == "Body" and Vector3.new(0.8, 0.8, 2.6) or Vector3.new(shape.size[1], 0.12, shape.size[3] * 0.8)
		end
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		b[what] = { part = p, offset = CFrame.new(Vector3.new(shape.center[1], shape.center[2], shape.center[3]) * SCALE) * p.CFrame.Rotation }
		p.Size *= SCALE
		p.Parent = folder
	end
	return b
end

return function(world)
	local origin, land = world.origin, world.land
	local folder = Instance.new("Folder")
	folder.Name = "KingdomLife"
	folder.Parent = workspace
	local birds = {}
	for i = 1, world.lite and 2 or #CIRCLES do
		birds[i] = bird(folder)
	end

	-- Детали лодок и крыльев этой базы. Модели приезжают не сразу и меняются при покупке, поэтому список обновляется
	local movers = {} -- [деталь] = { base = CFrame, frame = CFrame заготовки, bob = номер лодки или nil }
	local function scan()
		local bases = workspace:FindFirstChild("HomeBases")
		for p in pairs(movers) do
			if not p.Parent then
				movers[p] = nil
			end
		end
		for _, m in ipairs(bases and bases:GetDescendants() or {}) do
			local bob, spin = m:GetAttribute("Bob"), m:GetAttribute("Spin")
			local frame = (bob or spin) and m:GetAttribute("Frame")
			if frame and (frame.Position - origin.Position).Magnitude < land.radius + 40 then
				for _, p in ipairs(m:GetDescendants()) do
					if p:IsA("BasePart") and not movers[p] then
						movers[p] = { base = p.CFrame, frame = frame, bob = bob, half = m:GetAttribute("Box").Y / 2 }
					end
				end
			end
		end
	end

	local nextScan = 0
	local parts, frames = {}, {}
	local link = RunService.RenderStepped:Connect(function()
		local now = os.clock()
		if now > nextScan then
			nextScan = now + 2
			scan()
		end
		table.clear(parts)
		table.clear(frames)
		for p, e in pairs(movers) do
			local motion
			if e.bob then
				local t = now + e.bob * 2.1
				motion = CFrame.new(0, math.sin(t * 0.9) * 0.22, 0) * CFrame.Angles(math.sin(t * 0.7) * 0.025, 0, math.sin(t * 1.1) * 0.05)
			else -- крылья вращаются вокруг середины модели
				motion = CFrame.new(0, e.half, 0) * CFrame.Angles(0, 0, now * 0.45) * CFrame.new(0, -e.half, 0)
			end
			table.insert(parts, p)
			table.insert(frames, e.frame * motion * e.frame:ToObjectSpace(e.base))
		end
		for i, b in ipairs(birds) do
			local c = CIRCLES[i]
			local a = now * c[6] + c[7]
			local s = c[6] > 0 and 1 or -1
			local pos = origin * Vector3.new(c[1] + math.cos(a) * c[4], c[3] + math.sin(now * 0.37 + i) * 4, c[2] + math.sin(a) * c[5])
			local dir = origin:VectorToWorldSpace(Vector3.new(-math.sin(a) * c[4], 0, math.cos(a) * c[5]) * s)
			local cf = CFrame.lookAt(pos, pos + dir) * CFrame.Angles(0, 0, -s * 0.28)
			local glide = math.sin(now * 0.45 + i * 3) > -0.1
			b.beat = (b.beat or 0) + ((glide and 0 or 1) - (b.beat or 0)) * 0.08
			local flap = 0.12 + math.sin(now * 6.5 + i) * (0.06 + 0.55 * b.beat)
			local d = SHOULDER * SCALE
			table.insert(parts, b.Body.part)
			table.insert(frames, cf * b.Body.offset)
			table.insert(parts, b.WingR.part)
			table.insert(frames, cf * CFrame.new(d.X, d.Y, d.Z) * CFrame.Angles(0, 0, flap) * b.WingR.offset)
			table.insert(parts, b.WingL.part)
			table.insert(frames, cf * CFrame.new(-d.X, d.Y, d.Z) * CFrame.Angles(0, 0, -flap) * b.WingL.offset)
		end
		workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end)

	return function()
		link:Disconnect()
		for p, e in pairs(movers) do
			if p.Parent then
				p.CFrame = e.base
			end
		end
		folder:Destroy()
	end
end
