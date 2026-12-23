-- ModuleScript "MidnightLife" -> StarterPlayerScripts.Client.HomeLife
-- Живность и погода пещеры Детей Полуночи на экране игрока (docs/home-worlds.md): летучие мыши, призрак-страж
-- качается и следит за игроком взглядом, лунный луч из пролома свода, туман, огоньки, мерцание пламени и молнии
-- над катушкой. Модели призрака ставит сервер (Homes.MidnightLand, модель Guardian), здесь они только двигаются.

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local rgb = Color3.fromRGB
local TEAL, VIOLET, MOON = rgb(90, 235, 220), rgb(178, 120, 255), rgb(170, 200, 255)
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local SPARK = "rbxasset://textures/particles/sparkles_main.dds"

local BATS, LITE_BATS = 16, 5
local GHOST = CFrame.new(0, 4, 192) -- как в MidnightLand
local NECK = CFrame.new(0, 140, 0) -- вокруг этой точки поворачивается голова
local HOLE = Vector3.new(13, 299, -72) -- пролом в своде

-- Картинку плит, тыкв и фонарей просим заранее: иначе первые десять секунд на базе они гладкие
task.spawn(function()
	local skin = ReplicatedStorage:WaitForChild("NightTownSkin", 300)
	if skin then
		pcall(function()
			ContentProvider:PreloadAsync({ skin })
		end)
	end
end)

local function newPart(class, size, color, material, parent)
	local p = Instance.new(class)
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Size, p.Color, p.Material = size, color, material or Enum.Material.SmoothPlastic
	p.Parent = parent
	return p
end

------------------------------------------------------------------
-- Летучие мыши: тело, глаза и крылья из двух перепонок. Каждая летает по своей петле под сводом
------------------------------------------------------------------
local function newBat(parent, i, rng)
	local s = rng:NextNumber(1.3, 2.3)
	local dark, web = rgb(44, 34, 62), rgb(78, 52, 104)
	local bat = {
		size = s,
		rx = rng:NextNumber(50, 160), rz = rng:NextNumber(60, 165),
		y = i % 4 == 0 and rng:NextNumber(26, 40) or rng:NextNumber(60, 175),
		dip = rng:NextNumber(5, 16),
		speed = rng:NextNumber(0.16, 0.3) * (i % 2 == 0 and 1 or -1),
		phase = rng:NextNumber(0, 2 * math.pi),
		flap = rng:NextNumber(9, 14),
	}
	bat.body = newPart("Part", Vector3.new(0.7, 0.75, 1.5) * s, dark, nil, parent)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = bat.body
	bat.eyes = newPart("Part", Vector3.new(0.42, 0.1, 0.1) * s, rgb(255, 176, 90), Enum.Material.Neon, parent)
	bat.wings = {}
	for _, side in ipairs({ -1, 1 }) do
		-- у тела прямая перепонка, дальше клин: передний край ровный, задний сходится к концу крыла
		table.insert(bat.wings, {
			side = side,
			inner = newPart("Part", Vector3.new(0.08, 1.3, 1.3) * s, web, nil, parent),
			outer = newPart("WedgePart", Vector3.new(0.08, 1.9, 1.3) * s, web, nil, parent),
		})
	end
	return bat
end

local function batPoint(bat, t)
	local a = bat.phase + t * bat.speed
	return Vector3.new(
		math.cos(a) * bat.rx + math.sin(a * 2.7 + bat.phase) * 12,
		bat.y + math.sin(a * 3 + bat.phase) * bat.dip,
		20 + math.sin(a) * bat.rz + math.cos(a * 2.3) * 10
	)
end

local function moveBat(bat, origin, t, parts, cframes)
	local p, q = batPoint(bat, t), batPoint(bat, t + 0.12)
	local f = origin * CFrame.lookAt(p, q) * CFrame.Angles(0, 0, math.sin(t * bat.speed * 2.7 + bat.phase) * 0.35)
	local s = bat.size
	local beat = math.sin(t * bat.flap + bat.phase)
	f *= CFrame.new(0, -beat * 0.18 * s, 0)
	table.insert(parts, bat.body)
	table.insert(cframes, f)
	table.insert(parts, bat.eyes)
	table.insert(cframes, f * CFrame.new(0, 0.14 * s, -0.68 * s))
	for _, w in ipairs(bat.wings) do
		-- плечо у тела, второй сустав на конце первой перепонки; высота клина (Y) идёт вдоль крыла
		local root = f * CFrame.new(w.side * 0.25 * s, 0.1 * s, 0) * CFrame.Angles(0, 0, w.side * (beat * 0.75 - math.pi / 2))
		local tip = root * CFrame.new(0, 1.3 * s, 0) * CFrame.Angles(0, 0, w.side * (math.sin(t * bat.flap + bat.phase - 0.9) * 0.5 - 0.15))
		table.insert(parts, w.inner)
		table.insert(cframes, root * CFrame.new(0, 0.65 * s, 0))
		table.insert(parts, w.outer)
		table.insert(cframes, tip * CFrame.new(0, 0.95 * s, 0) * CFrame.Angles(0, math.pi, 0))
	end
end

------------------------------------------------------------------
-- Частицы и лунный луч (в лёгкой графике не создаются)
------------------------------------------------------------------
local function emitter(parent, props)
	local e = Instance.new("ParticleEmitter")
	for key, value in pairs(props) do
		e[key] = value
	end
	e.Parent = parent
	return e
end

local function fade(peak) -- прозрачность: появиться, повисеть, растаять
	return NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.25, peak), NumberSequenceKeypoint.new(0.7, peak), NumberSequenceKeypoint.new(1, 1),
	})
end

local function weather(origin, folder)
	local function zone(size, x, y, z)
		local p = newPart("Part", size, TEAL, nil, folder)
		p.Transparency = 1
		p.CFrame = origin * CFrame.new(x, y, z)
		return p
	end
	-- туман поднимается из пропасти и стелется по площади
	emitter(zone(Vector3.new(300, 2, 60), 0, -36, 186), {
		Texture = SMOKE, Color = ColorSequence.new(rgb(96, 214, 206), rgb(70, 110, 170)), Size = NumberSequence.new(26, 48), Transparency = fade(0.86),
		LightEmission = 0.35, LightInfluence = 0.3, Lifetime = NumberRange.new(9, 14), Rate = 5, Speed = NumberRange.new(2, 5), SpreadAngle = Vector2.new(20, 20),
		RotSpeed = NumberRange.new(-8, 8), Rotation = NumberRange.new(0, 360),
	})
	emitter(zone(Vector3.new(300, 1, 250), 0, 1, -10), {
		Texture = SMOKE, Color = ColorSequence.new(rgb(108, 124, 186)), Size = NumberSequence.new(18, 30), Transparency = fade(0.92),
		LightEmission = 0.1, LightInfluence = 0.6, Lifetime = NumberRange.new(10, 16), Rate = 5, Speed = NumberRange.new(0.3, 1), SpreadAngle = Vector2.new(80, 80),
		RotSpeed = NumberRange.new(-5, 5), Rotation = NumberRange.new(0, 360),
	})
	-- огоньки душ
	emitter(zone(Vector3.new(290, 26, 270), 0, 14, 0), {
		Texture = SPARK, Color = ColorSequence.new(TEAL, VIOLET), Size = NumberSequence.new(0.5, 0.2), Transparency = fade(0.25),
		LightEmission = 1, LightInfluence = 0, Lifetime = NumberRange.new(6, 10), Rate = 12, Speed = NumberRange.new(0.4, 1.4), SpreadAngle = Vector2.new(180, 180),
		Acceleration = Vector3.new(0, 0.12, 0),
	})
	-- лунный луч: несколько лент разной ширины, поэтому край мягкий
	local anchor = zone(Vector3.new(1, 1, 1), HOLE.X, HOLE.Y, HOLE.Z)
	local top, bottom = Instance.new("Attachment"), Instance.new("Attachment")
	top.Position, bottom.Position = Vector3.new(4, 60, -30), Vector3.new(-6, -HOLE.Y, 30)
	top.Parent, bottom.Parent = anchor, anchor
	for i, width in ipairs({ 26, 44, 62, 80 }) do
		local b = Instance.new("Beam")
		b.Attachment0, b.Attachment1 = top, bottom
		b.Width0, b.Width1 = width * 0.8, width * 1.25
		b.FaceCamera, b.Segments = true, 1
		b.Color = ColorSequence.new(MOON)
		b.LightEmission, b.LightInfluence = 1, 0
		b.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.9 + i * 0.012), NumberSequenceKeypoint.new(0.75, 0.95 + i * 0.008), NumberSequenceKeypoint.new(1, 1) })
		b.Parent = anchor
	end
end

------------------------------------------------------------------
-- То, что поставил сервер: призрак, огни и катушка. Модель может прийти позже, поэтому ищем её время от времени
------------------------------------------------------------------
local function findBase(origin)
	local bases = workspace:FindFirstChild("HomeBases")
	for _, m in ipairs(bases and bases:GetChildren() or {}) do
		local land = m:FindFirstChild("Land")
		local guardian = land and land:FindFirstChild("Guardian")
		if guardian then
			for _, site in ipairs(guardian:GetChildren()) do
				local f = site:GetAttribute("Frame")
				if typeof(f) == "CFrame" and (f.Position - origin.Position).Magnitude < 340 then
					return m, guardian
				end
			end
		end
	end
	return nil
end

local function start(world)
	local origin, lite = world.origin, world.lite
	local rng = Random.new()
	local folder = Instance.new("Folder")
	folder.Name = "MidnightLife"
	folder.Parent = workspace

	local bats = {}
	for i = 1, lite and LITE_BATS or BATS do
		bats[i] = newBat(folder, i, rng)
	end
	if not lite then
		weather(origin, folder)
	end

	local ghost = {} -- { part, home, kind }
	local flames = {} -- огни, которые мерцают: { light, brightness, phase }
	local glow, coil, base = nil, nil, nil
	local turnX, turnY = 0, 0

	local function restore()
		for _, g in ipairs(ghost) do
			if g.part.Parent then
				g.part.CFrame = g.home
			end
		end
		table.clear(ghost)
	end

	-- слабый огонёк за спиной своего героя: в общем полумраке он терялся. Горит и в лёгкой графике
	local lantern = nil
	local function lightHero()
		local me = Players.LocalPlayer
		local root = me and me.Character and me.Character.PrimaryPart
		if not root or (lantern and lantern.Parent == root) then
			return
		end
		if lantern then
			lantern:Destroy()
		end
		lantern = Instance.new("Attachment")
		lantern.Name = "NightLantern"
		lantern.Position = Vector3.new(0, 4, 5)
		local l = Instance.new("PointLight")
		l.Color, l.Range, l.Brightness, l.Shadows = rgb(255, 232, 204), 14, 0.8, false
		l:SetAttribute("KeepInLite", true)
		l.Parent = lantern
		lantern.Parent = root
	end

	local function scan()
		local model, guardian = findBase(origin)
		if not model then
			restore()
			base, coil = nil, nil
			return
		end
		local parts = 0
		for _, site in ipairs(guardian:GetChildren()) do
			parts += site:FindFirstChildWhichIsA("MeshPart", true) and 1 or 0
		end
		if model ~= base or parts ~= #ghost or (ghost[1] and not ghost[1].part.Parent) then
			restore()
			base = model
			for _, site in ipairs(guardian:GetChildren()) do
				local p = site:FindFirstChildWhichIsA("MeshPart", true)
				if p then
					local name = site:GetAttribute("HD")
					local kind = (name == "Night_GhostHead" or name == "Night_GhostEyes") and "head" or name == "Night_GhostBody" and "body" or "sword"
					table.insert(ghost, { part = p, home = p.CFrame, kind = kind, eyes = name == "Night_GhostEyes", color = p.Color })
				end
			end
			-- мягкое свечение всего призрака, видно и на телефоне
			if glow then
				glow:Destroy()
			end
			glow = Instance.new("Highlight")
			glow.Adornee = guardian
			glow.DepthMode = Enum.HighlightDepthMode.Occluded
			glow.FillColor, glow.FillTransparency, glow.OutlineTransparency = TEAL, 0.78, 1
			glow.Parent = folder
		end
		table.clear(flames)
		coil = nil
		for _, d in ipairs(model:GetDescendants()) do
			if d:IsA("PointLight") and d.Color.R > 0.9 and d.Color.B < 0.5 and not lite then
				local was = d:GetAttribute("Base") or d.Brightness
				d:SetAttribute("Base", was)
				table.insert(flames, { light = d, power = was, phase = #flames * 1.7 })
			end
		end
		local plot = model:FindFirstChild("Plot_thunder")
		if plot and plot:GetAttribute("Built") and world.land.plots then
			for _, p in ipairs(world.land.plots) do
				if p.id == "thunder" then
					coil = (origin * CFrame.new(p.x, world.land.height(p.x, p.z) + 43, p.z)).Position
				end
			end
		end
	end

	-- молния: ломаная из светящихся палочек, живёт долю секунды
	local bolt, boltEnd, nextBolt = {}, 0, 3
	local function strike(from)
		local a = rng:NextNumber(0, 2 * math.pi)
		local to = from + Vector3.new(math.cos(a) * rng:NextNumber(12, 22), rng:NextNumber(-26, 8), math.sin(a) * rng:NextNumber(12, 22))
		local last, n = from, 6
		for i = 1, n do
			local p = from:Lerp(to, i / n) + (i < n and Vector3.new(rng:NextNumber(-2, 2), rng:NextNumber(-2, 2), rng:NextNumber(-2, 2)) or Vector3.zero)
			local b = newPart("Part", Vector3.new(0.35, 0.35, (p - last).Magnitude + 0.2), rgb(206, 170, 255), Enum.Material.Neon, folder)
			b.CFrame = CFrame.lookAt((p + last) / 2, p)
			table.insert(bolt, b)
			last = p
		end
	end

	local clock, nextScan = 0, 0
	local conn = RunService.RenderStepped:Connect(function(dt)
		clock += dt
		if clock >= nextScan then
			nextScan = clock + 1
			lightHero()
			scan()
		end
		local parts, cframes = {}, {}
		for _, bat in ipairs(bats) do
			moveBat(bat, origin, clock, parts, cframes)
		end

		if ghost[1] then
			local root = Players.LocalPlayer.Character and Players.LocalPlayer.Character.PrimaryPart
			local frame = origin * GHOST
			local wantX, wantY = 0, 0
			if root then
				local d = (frame * NECK):PointToObjectSpace(root.Position)
				wantY = math.clamp(math.atan2(-d.X, -d.Z), -0.6, 0.6)
				wantX = math.clamp(math.atan2(d.Y, math.sqrt(d.X * d.X + d.Z * d.Z)), -0.35, 0.1)
			end
			local k = 1 - math.exp(-dt * 1.1)
			turnX += (wantX - turnX) * k
			turnY += (wantY - turnY) * k
			local lift = math.sin(clock * 0.55) * 2.6
			local body = CFrame.new(0, lift, 0) * CFrame.Angles(math.sin(clock * 0.4) * 0.012, turnY * 0.12, math.sin(clock * 0.31) * 0.014)
			local sword = CFrame.new(0, math.sin(clock * 0.55 - 0.5) * 2.2, 0) * CFrame.Angles(0, turnY * 0.12, 0)
			local head = body * NECK * CFrame.Angles(0, turnY * 0.88, 0) * CFrame.Angles(turnX, 0, 0) * NECK:Inverse()
			local blink = 0.8 + 0.2 * math.sin(clock * 2.3) * math.sin(clock * 0.9)
			for _, g in ipairs(ghost) do
				local move = g.kind == "head" and head or g.kind == "body" and body or sword
				table.insert(parts, g.part)
				table.insert(cframes, frame * move * frame:ToObjectSpace(g.home))
				if g.eyes then
					g.part.Color = g.color:Lerp(Color3.new(0, 0.2, 0.2), 1 - blink)
				end
			end
		end
		workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)

		for _, f in ipairs(flames) do
			f.light.Brightness = f.power * (0.88 + 0.12 * math.sin(clock * 9 + f.phase) * math.sin(clock * 5.3 + f.phase * 2))
		end

		if coil and clock > nextBolt then
			nextBolt, boltEnd = clock + rng:NextNumber(1.6, 4.5), clock + 0.14
			strike(coil)
		end
		if bolt[1] and clock > boltEnd then
			for _, b in ipairs(bolt) do
				b:Destroy()
			end
			table.clear(bolt)
		end
	end)

	return function()
		conn:Disconnect()
		restore()
		if lantern then
			lantern:Destroy()
		end
		for _, f in ipairs(flames) do
			f.light.Brightness = f.power
		end
		folder:Destroy()
	end
end

return start
