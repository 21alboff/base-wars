-- ModuleScript "TempleLife" -> StarterPlayerScripts.Client.HomeLife
-- Буря над базой Лотоса, вся на экране игрока (docs/home-worlds.md):
--   снег летит вокруг камеры, крупные клочья мглы проносятся мимо, по земле тянет позёмка, порывы то крепче, то тише;
--   у каждой чаши с огнём ореол, который виден сквозь метель: сам огонь вдали съедает мгла;
--   в пропасти перед уступом медленно ползут облака;
--   за пагодой висит луна с ореолом, перед ней бегут рваные тучи;
--   молитвенные флажки бьются на ветру, лотос дышит светом, воет ветер.
-- В лёгкой графике снега в несколько раз меньше, позёмки нет и флажки стоят. Ореолы остаются: это одна картинка на чашу.

local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local IMAGE = { halo = "rbxassetid://75631560951976", snow = "rbxassetid://78097985342660", wisp = "rbxassetid://90049916863310",
	moon = "rbxassetid://110394261962795", glow = "rbxassetid://132656739756361" }
-- голос бури: низкий гул и порывы поверх (ProSoundEffects из Creator Store)
local WIND = { { id = "rbxassetid://9118747853", volume = 0.16, gust = 0.06 }, { id = "rbxassetid://9113286969", volume = 0.08, gust = 0.16 } }

local SNOW_BOX = Vector3.new(90, 46, 90)
local AHEAD = 26 -- снежный ящик сдвинут вперёд по взгляду: за спиной снег не нужен
local WIND_DIR = Vector3.new(0.86, -0.42, 0.28).Unit -- куда летит снег, в рамке локации
local HALO = 17 -- поперечник ореола, стадов
local SWAY_NEAR = 170 -- дальше флажки не качаются
local rgb = Color3.fromRGB

-- Сила порыва 0..1: три волны с несоизмеримыми периодами, поэтому на слух и на глаз не повторяется
local function gustAt(t)
	return math.clamp(0.5 + 0.28 * math.sin(t * 0.41) + 0.2 * math.sin(t * 0.97 + 1.7) + 0.12 * math.sin(t * 2.3 + 0.6), 0, 1)
end

local function curve(...)
	local list = {}
	for i, p in ipairs({ ... }) do
		list[i] = NumberSequenceKeypoint.new(p[1], p[2], p[3] or 0)
	end
	return NumberSequence.new(list)
end

local function start(world)
	local origin, land, lite = world.origin, world.land, world.lite
	local folder = Instance.new("Folder")
	folder.Name = "TempleLife"
	folder.Parent = workspace
	local connections = {}

	local function carrier(name, size)
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.Transparency = 1
		p.Anchored = true
		p.CanCollide, p.CanTouch, p.CanQuery, p.CastShadow = false, false, false, false
		p.CFrame = origin
		p.Parent = folder
		return p
	end

	local function emitter(part, props)
		local e = Instance.new("ParticleEmitter")
		e:SetAttribute("KeepInLite", true) -- буря нужна и в лёгкой графике, число снежинок там уменьшено здесь
		e.EmissionDirection = Enum.NormalId.Front
		e.Shape = Enum.ParticleEmitterShape.Box
		e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
		for key, value in pairs(props) do
			e[key] = value
		end
		e.Parent = part
		return e
	end

	------------------------------------------------------------------
	-- Снег и мгла вокруг камеры
	------------------------------------------------------------------
	local blow = origin:VectorToWorldSpace(WIND_DIR)
	local flat = Vector3.new(blow.X, 0, blow.Z).Unit
	local box = carrier("Snow", SNOW_BOX)
	local drops = emitter(box, {
		Name = "Drops",
		Texture = IMAGE.snow,
		Color = ColorSequence.new(rgb(240, 246, 255)),
		Orientation = Enum.ParticleOrientation.VelocityParallel,
		Size = curve({ 0, 0.55, 0.2 }, { 1, 0.55, 0.2 }),
		Squash = curve({ 0, 1.1 }, { 1, 1.1 }), -- штрих вытянут вдоль полёта
		Transparency = curve({ 0, 1 }, { 0.12, 0.15 }, { 0.85, 0.15 }, { 1, 1 }),
		LightEmission = 0.15,
		LightInfluence = 0.8, -- рядом с огнём снежинки теплеют
		Lifetime = NumberRange.new(0.9, 1.4),
		Speed = NumberRange.new(34, 52),
		SpreadAngle = Vector2.new(9, 9),
		Rate = lite and 80 or 380,
	})
	emitter(box, {
		Name = "Clouds",
		Texture = IMAGE.wisp,
		Color = ColorSequence.new(rgb(150, 166, 214)),
		Size = curve({ 0, 18, 5 }, { 1, 34, 8 }),
		Transparency = curve({ 0, 1 }, { 0.3, 0.84 }, { 0.7, 0.86 }, { 1, 1 }),
		LightEmission = 0,
		LightInfluence = 1,
		Lifetime = NumberRange.new(2.2, 3.4),
		Speed = NumberRange.new(26, 40),
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-14, 14),
		Rate = lite and 1.5 or 6,
	})
	local ground, drift
	if not lite then
		ground = carrier("Drift", Vector3.new(80, 1, 80))
		drift = emitter(ground, {
			Name = "Drift",
			Texture = IMAGE.wisp,
			Color = ColorSequence.new(rgb(196, 210, 250)),
			Size = curve({ 0, 3, 1 }, { 1, 9, 2 }),
			Squash = curve({ 0, -0.7 }, { 1, -0.9 }), -- низкий и длинный клок
			Transparency = curve({ 0, 1 }, { 0.25, 0.72 }, { 0.6, 0.78 }, { 1, 1 }),
			LightEmission = 0,
			LightInfluence = 1,
			Lifetime = NumberRange.new(1.2, 2),
			Speed = NumberRange.new(18, 28),
			Rate = 26,
		})
	end

	-- облака в пропасти: крупные, редкие, стоят на месте, а не ходят за камерой
	for _, x in ipairs({ -170, 170 }) do
		local sea = carrier("Abyss", Vector3.new(200, 26, 340)) -- «перёд» ящика повёрнут вдоль ветра
		sea.CFrame = origin * CFrame.new(x, -78, -260) * CFrame.Angles(0, math.rad(-90), 0)
		emitter(sea, {
			Name = "Sea",
			Texture = IMAGE.wisp,
			Color = ColorSequence.new(rgb(120, 138, 196)),
			Size = curve({ 0, 70, 14 }, { 1, 105, 20 }),
			Transparency = curve({ 0, 1 }, { 0.25, 0.62 }, { 0.75, 0.62 }, { 1, 1 }),
			LightEmission = 0,
			LightInfluence = 1,
			Lifetime = NumberRange.new(12, 18),
			Speed = NumberRange.new(3, 7),
			Rotation = NumberRange.new(0, 360),
			RotSpeed = NumberRange.new(-3, 3),
			Rate = lite and 0.5 or 1.6,
		})
	end

	------------------------------------------------------------------
	-- Луна: картинка, а не часть неба, поэтому встаёт ровно за верхними ярусами пагоды и мгла её не прячет
	------------------------------------------------------------------
	local moon = land.MOON
	local moonPart = carrier("Moon", Vector3.new(1, 1, 1))
	local moonGuis = {}
	for i, m in ipairs({ { IMAGE.glow, moon.glow, rgb(150, 178, 255), 0.25 }, { IMAGE.moon, moon.size, rgb(255, 252, 240), 0 } }) do
		local gui = Instance.new("BillboardGui")
		gui.Name = i == 1 and "Glow" or "Disc"
		gui.Size = UDim2.fromScale(m[2], m[2])
		gui.StudsOffset = Vector3.new(0, 0, (i - 2) * 6) -- ореол позади диска
		gui.LightInfluence = 0
		gui.Brightness = 1.6
		gui.Adornee = moonPart
		local image = Instance.new("ImageLabel")
		image.BackgroundTransparency = 1
		image.Size = UDim2.fromScale(1, 1)
		image.Image = m[1]
		image.ImageColor3 = m[3]
		image.ImageTransparency = m[4]
		image.Parent = gui
		gui.Parent = moonPart
		moonGuis[i] = { gui = gui, size = m[2] }
	end
	local function placeMoon(eye)
		local at = origin:PointToObjectSpace(eye)
		local tilt = math.deg(math.atan2(moon.top - at.Y, math.max(moon.z - at.Z, 60)))
		tilt = math.clamp(tilt, moon.low, moon.high)
		local a = math.rad(tilt)
		moonPart.CFrame = origin * CFrame.new(at.X, at.Y + moon.away * math.sin(a), at.Z + moon.away * math.cos(a))
		local grow = 1 + 0.5 * math.clamp((tilt - 20) / 20, 0, 1) -- вблизи пагода крупнее, луна вместе с ней
		for _, m in ipairs(moonGuis) do
			m.gui.Size = UDim2.fromScale(m.size * grow, m.size * grow)
		end
	end
	if not lite then
		local veil = carrier("Veil", Vector3.new(10, 90, 60))
		veil.CFrame = origin * CFrame.new(-170, 250, 560) * CFrame.Angles(0, math.rad(-90), 0)
		emitter(veil, {
			Name = "Veil",
			Texture = IMAGE.wisp,
			Color = ColorSequence.new(rgb(150, 168, 222)),
			Size = curve({ 0, 90, 20 }, { 1, 150, 30 }),
			Squash = curve({ 0, -0.6 }, { 1, -0.8 }),
			Transparency = curve({ 0, 1 }, { 0.3, 0.72 }, { 0.7, 0.72 }, { 1, 1 }),
			LightEmission = 0.2,
			LightInfluence = 0,
			Lifetime = NumberRange.new(16, 20),
			Speed = NumberRange.new(14, 22),
			Rate = 0.6,
		})
	end

	------------------------------------------------------------------
	-- Ореолы огней
	------------------------------------------------------------------
	local halos = {}
	local fires = {}
	for _, t in ipairs(land.torches) do
		table.insert(fires, { x = t[1], y = (t.y or land.height(t[1], t[2])) + land.FLAME + 1.2, z = t[2], size = HALO })
	end
	for _, t in ipairs(land.lanterns) do
		table.insert(fires, { x = t[1], y = t[3] + land.LANTERN, z = t[2], size = HALO * 0.6 })
	end
	for i, t in ipairs(fires) do
		local at = (origin * CFrame.new(t.x, t.y, t.z)).Position
		local p = carrier("Halo", Vector3.new(0.2, 0.2, 0.2))
		p.CFrame = CFrame.new(at)
		local gui = Instance.new("BillboardGui")
		gui.Size = UDim2.fromScale(t.size, t.size)
		gui.StudsOffset = Vector3.new(0, 0, 2.5) -- ближе к глазам, чтобы чаша и столбы не резали ореол
		gui.LightInfluence = 0
		gui.Brightness = lite and 1 or 1.4
		gui.Adornee = p
		local image = Instance.new("ImageLabel")
		image.BackgroundTransparency = 1
		image.Size = UDim2.fromScale(1, 1)
		image.Image = IMAGE.halo
		image.ImageColor3 = rgb(255, 176, 88)
		image.Parent = gui
		gui.Parent = p
		halos[i] = { at = at, image = image, gui = gui, size = t.size, seed = i * 2.399 }
	end

	------------------------------------------------------------------
	-- Флажки и лотос: модели сервера, приходят по сети не сразу, поэтому список обновляется
	------------------------------------------------------------------
	local bases = workspace:FindFirstChild("HomeBases")
	local flags, seen = {}, {}
	local petals = nil -- свет лотоса
	local function find()
		for _, d in ipairs(bases and bases:GetDescendants() or {}) do
			if d:IsA("BasePart") and not seen[d] and (d.Position - origin.Position).Magnitude < land.radius + 60 then
				if d:IsA("MeshPart") and (d.Name == "Lotus_Flags" or d.Parent.Name == "Lotus_Flags") then
					seen[d] = true
					-- порыв относит полотнища по ветру, с какой бы стороны ни стояла модель
					local side = d.CFrame:VectorToObjectSpace(flat).Z > 0 and -1 or 1
					table.insert(flags, { part = d, home = d.CFrame, side = side, seed = #flags * 1.3 })
				elseif not petals and d:FindFirstChild("LotusLight") then
					petals = { light = d.LotusLight, brightness = d.LotusLight.Brightness }
				end
			end
		end
	end

	------------------------------------------------------------------
	-- Ветер
	------------------------------------------------------------------
	local sounds = {}
	for i, w in ipairs(WIND) do
		local s = Instance.new("Sound")
		s.Name = "Wind" .. i
		s.SoundId = w.id
		s.Looped = true
		s.Volume = 0
		s.SoundGroup = SoundService:FindFirstChild("Effects") -- общая громкость звуков, см. Audio
		s.Parent = folder
		s:Play()
		sounds[i] = { sound = s, volume = w.volume, gust = w.gust }
	end

	------------------------------------------------------------------
	-- Кадр
	------------------------------------------------------------------
	local t0, slow, search = os.clock(), 0, 0
	local rateDrops, rateDrift = drops.Rate, drift and drift.Rate or 0
	table.insert(connections, RunService.RenderStepped:Connect(function()
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		local now = os.clock()
		local t = now - t0
		local gust = gustAt(t)
		local eye = camera.CFrame.Position
		placeMoon(eye)
		-- ящик стоит против ветра от точки перед глазами: снежинки успевают разлететься по всему кадру
		local center = eye + camera.CFrame.LookVector * AHEAD - blow * 22
		box.CFrame = CFrame.lookAt(center, center + blow)
		if ground then
			local rel = origin:PointToObjectSpace(eye + camera.CFrame.LookVector * 20 - flat * 16)
			local spot = (origin * CFrame.new(rel.X, land.height(rel.X, rel.Z) + 1.2, rel.Z)).Position
			ground.CFrame = CFrame.lookAt(spot, spot + flat)
		end
		for i, f in ipairs(flags) do
			if f.part.Parent and (f.home.Position - eye).Magnitude < SWAY_NEAR then
				-- верёвка наверху модели вдоль оси x: полотнища качаются вокруг неё
				local top = f.part.Size.Y / 2
				local a = (0.18 + 0.4 * gust) * math.sin(t * 5.2 + f.seed) + 0.35 * gust * f.side
				f.part.CFrame = f.home * CFrame.new(0, top, 0) * CFrame.Angles(a, 0, 0) * CFrame.new(0, -top, 0)
			end
		end

		if now < slow then
			return
		end
		slow = now + 1 / 20
		drops.Rate = rateDrops * (0.6 + 0.4 * gust)
		if drift then
			drift.Rate = rateDrift * (0.25 + 0.75 * gust)
		end
		for _, s in ipairs(sounds) do
			s.sound.Volume = math.min(1, t / 2) * (s.volume + s.gust * gust)
		end
		for _, h in ipairs(halos) do
			local far = (h.at - eye).Magnitude
			local flicker = 0.5 + 0.3 * math.sin(t * 9.1 + h.seed) + 0.2 * math.sin(t * 15.7 + h.seed * 2)
			-- вплотную ореол почти гаснет, издали горит в полную силу и чуть крупнее
			local power = math.clamp((far - 6) / 40, 0.12, 1) * (0.82 + 0.18 * flicker)
			h.image.ImageTransparency = 1 - power
			local size = h.size * (1 + math.clamp((far - 60) / 260, 0, 0.7)) * (0.96 + 0.06 * flicker)
			h.gui.Size = UDim2.fromScale(size, size)
		end
		if petals and petals.light.Parent then
			petals.light.Brightness = petals.brightness * (0.85 + 0.25 * math.sin(t * 0.9))
		end
		if not lite and now > search then
			search = now + (t < 12 and 3 or 15)
			find()
		end
	end))

	return function()
		for _, c in ipairs(connections) do
			c:Disconnect()
		end
		for _, f in ipairs(flags) do
			if f.part.Parent then
				f.part.CFrame = f.home
			end
		end
		if petals and petals.light.Parent then
			petals.light.Brightness = petals.brightness
		end
		folder:Destroy()
	end
end

return start
