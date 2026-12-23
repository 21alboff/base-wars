-- ModuleScript "PiratesLife" -> StarterPlayerScripts.Client.HomeLife
-- Пещерный город Пиратов на экране игрока (docs/home-worlds.md): море до горизонта с дорожкой заката в самый вход,
-- пена у берегов, водопад у дальней стены, столб света из пролома, туман, искры жаровен, чайки, качка галеона и лодок,
-- мерцание глазниц скалы-черепа и луч маяка.
-- Лодки помечает атрибутом Bob, глазницы именем Eye, фонарь маяка именем Beacon сервер (Visuals/Homes/PiratesLand).
-- Всё созданное и изменённое убирает остановка.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Shapes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("BirdShapes"))

-- те же картинки воды, что у рек (Water.client.lua)
local NET, SHORE = "rbxassetid://82320247550437", "rbxassetid://137118915299915"
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local SPARK = "rbxasset://textures/particles/sparkles_main.dds"

local SHOULDER = Vector3.new(0.3, 1.32, -0.35) -- правое плечо птицы при масштабе 1 (tools/hdcloud/bird_sculpt.py)
local SCALE = 1.3
-- круги чаек в рамке базы: центр x, z, высота, полуоси, скорость (рад/с), сдвиг
local CIRCLES = {
	{ 10, -290, 62, 56, 34, 0.17, 0 },
	{ -20, -232, 96, 60, 26, -0.2, 2 },
	{ -120, -280, 44, 46, 36, 0.21, 4 },
	{ 0, -20, 74, 62, 60, -0.12, 1 }, -- залетела в пещеру
	{ -100, -268, 72, 36, 40, 0.18, 3 },
	{ 130, -270, 52, 34, 30, 0.24, 5 },
}
-- вода гавани у этого игрока: темнее и зеркальнее, чем реки лобби, чтобы в ней стоял закат
local WATER = { WaterColor = Color3.fromRGB(26, 86, 98), WaterTransparency = 0.55, WaterReflectance = 0.6, WaterWaveSize = 0.12, WaterWaveSpeed = 7 }
local SEA_COLOR = Color3.fromRGB(38, 78, 90)

-- Картинки гавани просим ещё в лобби, если выбраны Пираты
task.spawn(function()
	local player = game:GetService("Players").LocalPlayer
	local skins = ReplicatedStorage:WaitForChild("HavenSkins", 300)
	if not player or not skins then
		return
	end
	while player:GetAttribute("Race") ~= "Pirates" do
		player:GetAttributeChangedSignal("Race"):Wait()
	end
	pcall(function()
		game:GetService("ContentProvider"):PreloadAsync(skins:GetChildren())
	end)
end)

local function ghost(p)
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	return p
end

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
		ghost(p)
		b[what] = { part = p, offset = CFrame.new(Vector3.new(shape.center[1], shape.center[2], shape.center[3]) * SCALE) * p.CFrame.Rotation }
		p.Size *= SCALE
		p.Parent = folder
	end
	return b
end

local function particles(parent, t)
	local e = Instance.new("ParticleEmitter")
	for k, v in pairs(t) do
		e[k] = v
	end
	e.Parent = parent
	return e
end

return function(world)
	local origin, land = world.origin, world.land
	local folder = Instance.new("Folder")
	folder.Name = "PiratesLife"
	folder.Parent = workspace

	local function anchor(size, x, y, z)
		local p = ghost(Instance.new("Part"))
		p.Size, p.CFrame, p.Transparency = size, origin * CFrame.new(x, y, z), 1
		p.Parent = folder
		return p
	end

	------------------------------------------------------------------
	-- Вода
	------------------------------------------------------------------
	local terrain = workspace.Terrain
	local before = {}
	for k, v in pairs(WATER) do
		before[k] = terrain[k]
		terrain[k] = v
	end

	-- Море рядом — настоящая вода рельефа (land.sea). Дальше NEAR, куда мир уже не подгружается, его продолжают плиты:
	-- туда смотрят почти вдоль воды, и стык не виден
	local NEAR, FAR = 500, 1500
	for _, s in ipairs({ { -NEAR, NEAR, -FAR, -NEAR }, { -FAR, -NEAR, -FAR, NEAR }, { NEAR, FAR, -FAR, NEAR } }) do
		local p = ghost(Instance.new("Part"))
		p.Name = "Sea"
		p.Size = Vector3.new(s[2] - s[1], 1, s[4] - s[3])
		p.CFrame = origin * CFrame.new((s[1] + s[2]) / 2, land.water - 0.8, (s[3] + s[4]) / 2)
		p.Color, p.Material, p.Reflectance = SEA_COLOR, Enum.Material.SmoothPlastic, 0.3
		p.Parent = folder
	end

	-- лента, лежащая на воде от a до b (точки рамки базы)
	local rig = anchor(Vector3.one, 0, 0, 0)
	local ribbons = {}
	local function ribbon(a, b, opt)
		local along = (b - a).Unit
		local ends = {}
		for i, pos in ipairs({ a, b }) do
			ends[i] = Instance.new("Attachment")
			ends[i].CFrame = CFrame.fromMatrix(pos, along, along:Cross(Vector3.yAxis))
			ends[i].Parent = rig
		end
		local beam = Instance.new("Beam")
		beam:SetAttribute("KeepInLite", true)
		beam.Attachment0, beam.Attachment1 = ends[1], ends[2]
		beam.Width0, beam.Width1 = opt.w0, opt.w1 or opt.w0
		beam.FaceCamera, beam.Segments = false, 1
		beam.Texture, beam.TextureMode, beam.TextureLength, beam.TextureSpeed = opt.tex, Enum.TextureMode.Stretch, opt.tiles or 1, 0
		beam.Color = ColorSequence.new(opt.color or Color3.new(1, 1, 1))
		beam.Transparency = opt.alpha
		beam.LightEmission, beam.LightInfluence = opt.glow or 0, opt.influence or 1
		beam.Parent = rig
		table.insert(ribbons, { beam = beam, speed = opt.speed, sway = opt.sway })
	end

	-- дорожка заката у горизонта. Ближе её не кладём: сверху видно, что это лента с прямыми краями
	local gold = Color3.fromRGB(255, 176, 96)
	for layer = 1, world.lite and 1 or 2 do
		local y = land.water + 0.3 + layer * 0.12
		ribbon(Vector3.new(-50, y, -560), Vector3.new(-140, y, -1450), { tex = NET, w0 = 40 * layer, w1 = 110 * layer, tiles = 7, speed = layer == 1 and 0.05 or -0.035,
			alpha = NumberSequence.new(1, 0.35), glow = 1, influence = 0, color = gold })
	end

	-- пена вокруг берегов: от середины каждого берега к морю, запоминаем кромку
	local step = world.lite and 15 or 9
	for _, c in ipairs(land.capes) do
		local last
		for a = 95, 265 + (world.lite and 5 or 10), step do -- скала стоит с другой стороны (+z)
			local dx, dz = math.sin(math.rad(a)), math.cos(math.rad(a))
			local edge
			for r = c[3] + 14, c[3] - 20, -1 do
				local x, z = c[1] + dx * r, c[2] + dz * r
				if land.ground(x, z) > land.water - 0.7 then
					edge = Vector3.new(x, land.water + 0.32, z)
					break
				end
			end
			if edge and last then
				ribbon(last, edge, { tex = SHORE, w0 = 5, speed = 0.05, alpha = NumberSequence.new(0.25), glow = 0.15, sway = a * 0.05 })
			end
			last = edge
		end
	end

	-- водопад у дальней стены: три полосы разной скорости, за ними скала
	local fall = land.waterfall
	local function drape(x0, x1, z, y0, y1, w, speed, alpha)
		local ends = {}
		for i, pos in ipairs({ Vector3.new(x0, y1, z + 3), Vector3.new(x1, y0, z - 2) }) do
			ends[i] = Instance.new("Attachment")
			ends[i].CFrame = CFrame.fromMatrix(pos, -Vector3.yAxis, Vector3.xAxis)
			ends[i].Parent = rig
		end
		local beam = Instance.new("Beam")
		beam:SetAttribute("KeepInLite", true)
		beam.Attachment0, beam.Attachment1 = ends[1], ends[2]
		beam.Width0, beam.Width1, beam.FaceCamera, beam.Segments = w, w * 1.25, true, 1
		beam.Texture, beam.TextureMode, beam.TextureLength, beam.TextureSpeed = NET, Enum.TextureMode.Stretch, 2, 0
		beam.Color = ColorSequence.new(Color3.fromRGB(206, 232, 236))
		beam.Transparency = NumberSequence.new(alpha)
		beam.LightEmission, beam.LightInfluence = 0.25, 0.6
		beam.Parent = rig
		table.insert(ribbons, { beam = beam, speed = speed })
	end
	for i = 1, world.lite and 2 or 4 do
		local off = (i - 2.5) * 3
		drape(fall.x + off, fall.x + off * 1.3, fall.z, land.water, fall.top, 9, 0.5 + i * 0.13, 0.35)
	end

	-- столб света из пролома в своде
	for i = 1, world.lite and 1 or 3 do
		local a, b = Instance.new("Attachment"), Instance.new("Attachment")
		local off = (i - 2) * 11
		a.Position, b.Position = Vector3.new(land.hole.x + off, 118, land.hole.z - off * 0.5), Vector3.new(land.hole.x + off * 1.5 - 8, land.water, land.hole.z + 26 - off * 0.7)
		a.Parent, b.Parent = rig, rig
		local beam = Instance.new("Beam")
		beam:SetAttribute("KeepInLite", true)
		beam.Attachment0, beam.Attachment1 = a, b
		beam.Width0, beam.Width1, beam.FaceCamera, beam.Segments = 16, 26, true, 1
		beam.Color = ColorSequence.new(Color3.fromRGB(255, 214, 178))
		beam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.92), NumberSequenceKeypoint.new(0.6, 0.96), NumberSequenceKeypoint.new(1, 1) })
		beam.LightEmission, beam.LightInfluence = 1, 0
		beam.Parent = rig
	end

	------------------------------------------------------------------
	-- Воздух: туман над водой, искры, пылинки в закатном свете
	------------------------------------------------------------------
	if not world.lite then
		for _, m in ipairs({ { 0, -190, 90, 60 }, { 0, 120, 200, 60 }, { -130, 0, 60, 160 }, { 130, 0, 60, 160 }, { fall.x, fall.z - 6, 24, 10 } }) do
			particles(anchor(Vector3.new(m[3], 2, m[4]), m[1], land.water + 3, m[2]), {
				Texture = SMOKE, Rate = 1.6, Lifetime = NumberRange.new(12, 16), Speed = NumberRange.new(0.3, 0.8), SpreadAngle = Vector2.new(80, 80),
				Size = NumberSequence.new(22, 38), Rotation = NumberRange.new(0, 360), RotSpeed = NumberRange.new(-3, 3), LightInfluence = 0.6, LightEmission = 0.2,
				Color = ColorSequence.new(Color3.fromRGB(255, 208, 170)),
				Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.4, 0.9), NumberSequenceKeypoint.new(1, 1) }),
			})
		end
		for _, f in ipairs(land.fires) do
			particles(anchor(Vector3.new(2, 1, 2), f[1], land.height(f[1], f[2]) + 1.5, f[2]), {
				Texture = SPARK, Rate = 7, Lifetime = NumberRange.new(2, 3.6), Speed = NumberRange.new(4, 8), SpreadAngle = Vector2.new(16, 16),
				Size = NumberSequence.new(0.3, 0.05), Color = ColorSequence.new(Color3.fromRGB(255, 176, 84), Color3.fromRGB(255, 84, 30)),
				LightEmission = 1, LightInfluence = 0, Acceleration = Vector3.new(-1.2, 0.6, 0), Drag = 0.6,
			})
		end
		particles(anchor(Vector3.new(110, 24, 70), 0, 12, -130), {
			Texture = SPARK, Rate = 9, Lifetime = NumberRange.new(6, 10), Speed = NumberRange.new(0.3, 1), SpreadAngle = Vector2.new(180, 180),
			Size = NumberSequence.new(0.16), Color = ColorSequence.new(Color3.fromRGB(255, 214, 150)), LightEmission = 0.8, LightInfluence = 0.3,
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.35), NumberSequenceKeypoint.new(1, 1) }),
		})
	end

	------------------------------------------------------------------
	-- Движение: чайки, качка, огни
	------------------------------------------------------------------
	local birds = {}
	for i = 1, world.lite and 2 or #CIRCLES do
		birds[i] = bird(folder)
	end

	-- Детали лодок и огни этой базы. Модели приезжают не сразу и меняются при покупке, поэтому список обновляется
	local movers, eyes, beacon, lamp = {}, {}, nil, nil
	local function scan()
		for p, e in pairs(movers) do
			if p.Parent and p.Transparency >= 1 then -- вместо коробки приехала модель
				p.CFrame = e.base
				movers[p] = nil
			elseif not p.Parent then
				movers[p] = nil
			end
		end
		local bases = workspace:FindFirstChild("HomeBases")
		for _, m in ipairs(bases and bases:GetDescendants() or {}) do
			local bob = m:GetAttribute("Bob")
			local frame = bob and m:GetAttribute("Frame")
			if frame and (frame.Position - origin.Position).Magnitude < land.radius then
				for _, p in ipairs(m:GetDescendants()) do
					-- невидимые палубы стоят на месте, иначе хозяина на них трясёт
					if p:IsA("BasePart") and p.Transparency < 1 and not movers[p] then
						movers[p] = { base = p.CFrame, frame = frame, ship = bob == 0, phase = frame.Position.X }
					end
				end
			elseif (m.Name == "Eye" or m.Name == "Beacon") and m:IsA("BasePart") and (m.Position - origin.Position).Magnitude < land.radius then
				if m.Name == "Beacon" then
					beacon = m
				elseif not eyes[m] then
					local l = m:FindFirstChildOfClass("PointLight")
					eyes[m] = l and { light = l, base = l.Brightness }
				end
			end
		end
	end

	-- два луча маяка в разные стороны
	local function lightLamp()
		lamp = anchor(Vector3.one, 0, 0, 0)
		for _, s in ipairs({ -1, 1 }) do
			local a, b = Instance.new("Attachment"), Instance.new("Attachment")
			a.Position, b.Position = Vector3.new(0, 0, s * 3), Vector3.new(0, -8, s * 190)
			a.Parent, b.Parent = lamp, lamp
			local beam = Instance.new("Beam")
			beam:SetAttribute("KeepInLite", true)
			beam.Attachment0, beam.Attachment1 = a, b
			beam.Width0, beam.Width1, beam.FaceCamera, beam.Segments = 3, 34, true, 4
			beam.Color = ColorSequence.new(Color3.fromRGB(255, 220, 160))
			beam.Transparency = NumberSequence.new(0.7, 1)
			beam.LightEmission, beam.LightInfluence = 1, 0
			beam.Parent = lamp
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
		for _, r in ipairs(ribbons) do
			r.beam:SetTextureOffset((-now * r.speed) % 1)
			if r.sway then -- прибой: пена то шире, то уже
				local w = 4.6 + 1.6 * math.sin(now * 0.8 + r.sway)
				r.beam.Width0, r.beam.Width1 = w, w
			end
		end
		for p, e in pairs(eyes) do
			if p.Parent then
				e.light.Brightness = e.base * (0.85 + 0.15 * math.noise(now * 2.2, p.Position.Z) * 2)
			end
		end
		if beacon and beacon.Parent then
			if not lamp then
				lightLamp()
			end
			lamp.CFrame = CFrame.new(beacon.Position) * CFrame.Angles(0, now * 0.35, 0)
		end
		table.clear(parts)
		table.clear(frames)
		for p, e in pairs(movers) do
			local t = now + e.phase
			local motion = e.ship and CFrame.new(0, math.sin(t * 0.6) * 0.1, 0) * CFrame.Angles(math.sin(t * 0.45) * 0.003, 0, math.sin(t * 0.55) * 0.009)
				or CFrame.new(0, math.sin(t * 0.9) * 0.2, 0) * CFrame.Angles(math.sin(t * 0.7) * 0.025, 0, math.sin(t * 1.1) * 0.05)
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
		for p, e in pairs(eyes) do
			if p.Parent then
				e.light.Brightness = e.base
			end
		end
		for k, v in pairs(before) do
			terrain[k] = v
		end
		folder:Destroy()
	end
end
