-- LocalScript "WeaponLook" -> StarterPlayerScripts
-- Красивые меч и посох героев (замечание ilias: «в руках что-то странное и скучное»).
-- Сервер по-прежнему собирает простое оружие HeroSword (Heroes.giveSword): по нему считаются удары,
-- его красят уровни меча и облики, его прячут у пушки и в Испытаниях. Этот скрипт у каждого игрока
-- накрывает простое оружие подробной моделью: гарда с камнем, клинок с долом и светлыми кромками,
-- обмотка рукояти; у посоха — кольца, когти вокруг шара, стеклянная сфера и искры.
-- Цвета и материалы берутся у серверных деталей, поэтому уровни меча и облики работают как раньше.
-- За клинком тянется след взмаха. На правила это не влияет: выключите скрипт — вернётся старый вид.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local DRESS_DISTANCE = 220 -- дальше от камеры оружие не переодеваем: его всё равно не разглядеть
local TRAIL_DISTANCE = 90 -- след взмаха только у близких героев

local folder = Instance.new("Folder")
folder.Name = "WeaponLook"
folder.Parent = workspace

local UPRIGHT = CFrame.Angles(0, 0, math.rad(90)) -- цилиндр Roblox лежит вдоль X, ставим его вдоль Y

local function newPart(shape, size, material)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Shape = shape or Enum.PartType.Block
	p.Size = size
	p.Material = material or Enum.Material.Metal
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	return p
end

local function lighten(c, k)
	return c:Lerp(Color3.new(1, 1, 1), k)
end

local function darken(c, k)
	return c:Lerp(Color3.new(0, 0, 0), k)
end

------------------------------------------------------------------
-- Чертежи. Каждая деталь: форма, размер, смещение от главной серверной детали (рукояти меча или
-- древка посоха) и «краска»: с какой серверной детали брать цвет и как его изменить.
------------------------------------------------------------------
local B, BALL, CYL = Enum.PartType.Block, Enum.PartType.Ball, Enum.PartType.Cylinder

local function sword()
	local list = {}
	local function add(shape, size, offset, paint, material)
		table.insert(list, { shape = shape, size = size, offset = offset, paint = paint, material = material })
	end
	-- рукоять: обмотка и три кожаных ремешка
	add(CYL, Vector3.new(1.05, 0.3, 0.3), CFrame.new(0, 0, 0) * UPRIGHT, { from = "Grip" })
	for _, y in ipairs({ -0.32, 0, 0.32 }) do
		add(CYL, Vector3.new(0.09, 0.35, 0.35), CFrame.new(0, y, 0) * UPRIGHT, { from = "Grip", dark = 0.35 })
	end
	-- навершие: шар и колечко
	add(BALL, Vector3.new(0.4, 0.4, 0.4), CFrame.new(0, -0.7, 0), { from = "Pommel" })
	add(CYL, Vector3.new(0.1, 0.32, 0.32), CFrame.new(0, -0.5, 0) * UPRIGHT, { from = "Pommel", dark = 0.25 })
	-- гарда: середина, два загнутых плеча с шариками, камень цвета клинка
	add(B, Vector3.new(0.46, 0.28, 0.4), CFrame.new(0, 0.64, 0), { from = "Guard" })
	add(B, Vector3.new(0.7, 0.17, 0.26), CFrame.new(0.52, 0.7, 0) * CFrame.Angles(0, 0, math.rad(14)), { from = "Guard" })
	add(B, Vector3.new(0.7, 0.17, 0.26), CFrame.new(-0.52, 0.7, 0) * CFrame.Angles(0, 0, math.rad(-14)), { from = "Guard" })
	add(BALL, Vector3.new(0.25, 0.25, 0.25), CFrame.new(0.9, 0.8, 0), { from = "Guard", light = 0.15 })
	add(BALL, Vector3.new(0.25, 0.25, 0.25), CFrame.new(-0.9, 0.8, 0), { from = "Guard", light = 0.15 })
	add(BALL, Vector3.new(0.2, 0.2, 0.2), CFrame.new(0, 0.64, -0.18), { from = "Blade", gem = true }, Enum.Material.Neon)
	add(BALL, Vector3.new(0.2, 0.2, 0.2), CFrame.new(0, 0.64, 0.18), { from = "Blade", gem = true }, Enum.Material.Neon)
	-- клинок: полотно, светлые кромки, тёмный дол посередине, остриё ступенями
	add(B, Vector3.new(0.3, 3.0, 0.08), CFrame.new(0, 2.28, 0), { from = "Blade", bladeMaterial = true, trail = true })
	add(B, Vector3.new(0.05, 3.0, 0.05), CFrame.new(0.17, 2.28, 0), { from = "Blade", light = 0.45, bladeMaterial = true })
	add(B, Vector3.new(0.05, 3.0, 0.05), CFrame.new(-0.17, 2.28, 0), { from = "Blade", light = 0.45, bladeMaterial = true })
	add(B, Vector3.new(0.07, 2.3, 0.1), CFrame.new(0, 1.98, 0), { from = "Blade", dark = 0.35 })
	add(B, Vector3.new(0.24, 0.2, 0.08), CFrame.new(0, 3.88, 0), { from = "Blade", bladeMaterial = true })
	add(B, Vector3.new(0.15, 0.2, 0.07), CFrame.new(0, 4.06, 0), { from = "Blade", light = 0.15, bladeMaterial = true })
	add(B, Vector3.new(0.06, 0.18, 0.06), CFrame.new(0, 4.23, 0), { from = "Blade", light = 0.35, bladeMaterial = true })
	return list, "Grip", "Blade", { 1.0, 4.1 }
end

local function staff()
	local list = {}
	local function add(shape, size, offset, paint, material)
		table.insert(list, { shape = shape, size = size, offset = offset, paint = paint, material = material })
	end
	-- ось древка — +Y, кулак в нуле; серверное древко от -1,6 до 4,0
	add(CYL, Vector3.new(5.3, 0.27, 0.27), CFrame.new(0, 1.15, 0) * UPRIGHT, { from = "Shaft" }, Enum.Material.Wood)
	add(CYL, Vector3.new(0.85, 0.34, 0.34), CFrame.new(0, 0, 0) * UPRIGHT, { from = "Shaft", dark = 0.45 }, Enum.Material.Fabric)
	for _, y in ipairs({ -0.5, 0.5, 2.2, 3.45 }) do
		add(CYL, Vector3.new(0.12, 0.36, 0.36), CFrame.new(0, y, 0) * UPRIGHT, { from = "Ring" })
	end
	-- нижний наконечник
	add(CYL, Vector3.new(0.35, 0.33, 0.33), CFrame.new(0, -1.55, 0) * UPRIGHT, { from = "Ring", dark = 0.2 })
	add(B, Vector3.new(0.14, 0.3, 0.14), CFrame.new(0, -1.85, 0) * CFrame.Angles(0, math.rad(45), 0), { from = "Ring", dark = 0.2 })
	-- навершие: чаша, четыре когтя вокруг шара, сам шар и стеклянная сфера
	add(CYL, Vector3.new(0.3, 0.52, 0.52), CFrame.new(0, 3.78, 0) * UPRIGHT, { from = "Ring" })
	for i = 0, 3 do
		local a = math.rad(i * 90 + 45)
		local out = CFrame.Angles(0, a, 0)
		add(B, Vector3.new(0.1, 0.95, 0.12), out * CFrame.new(0, 4.28, -0.36) * CFrame.Angles(math.rad(-22), 0, 0), { from = "Ring" })
		add(BALL, Vector3.new(0.16, 0.16, 0.16), out * CFrame.new(0, 4.72, -0.5), { from = "Orb", gem = true }, Enum.Material.Neon)
	end
	add(BALL, Vector3.new(0.85, 0.85, 0.85), CFrame.new(0, 4.4, 0), { from = "Orb", gem = true, core = true }, Enum.Material.Neon)
	add(BALL, Vector3.new(1.2, 1.2, 1.2), CFrame.new(0, 4.4, 0), { from = "Orb", glass = true }, Enum.Material.Glass)
	return list, "Shaft", "Orb", nil
end

------------------------------------------------------------------
-- Переодетое оружие
------------------------------------------------------------------
local dressed = {} -- [HeroSword model] = { main, parts, offsets, recipe, originals, shown, trail }

local function paintOf(spec, source)
	local p = spec.paint
	local src = source[p.from]
	if not src then
		return Color3.fromRGB(150, 150, 150), spec.material or Enum.Material.Metal
	end
	local c = src.Color
	if p.light then
		c = lighten(c, p.light)
	elseif p.dark then
		c = darken(c, p.dark)
	end
	if p.gem then
		c = lighten(c, 0.2)
	end
	local material = spec.material or Enum.Material.Metal
	if p.bladeMaterial then
		-- клинок сервер делает неоновым с 7 уровня меча: у нас тоже
		material = src.Material == Enum.Material.Neon and Enum.Material.Neon or Enum.Material.Metal
	elseif not spec.material and p.from ~= "Blade" then
		material = src.Material -- облики меча задают материал гарды и рукояти (ткань, фольга)
	end
	return c, material
end

local function repaint(d)
	for i, spec in ipairs(d.recipe) do
		local c, m = paintOf(spec, d.source)
		local part = d.parts[i]
		part.Color = c
		part.Material = m
		part.Transparency = spec.paint.glass and 0.72 or 0
	end
	if d.light then
		d.light.Color = d.source.Orb and d.source.Orb.Color or d.light.Color
	end
	if d.trail then
		local blade = d.source.Blade
		local c = blade and blade.Color or Color3.new(1, 1, 1)
		d.trail.Color = ColorSequence.new(lighten(c, 0.6), c)
	end
end

local function sourceKey(source)
	local parts = {}
	for name, p in pairs(source) do
		table.insert(parts, name .. tostring(p.Color) .. tostring(p.Material))
	end
	table.sort(parts)
	return table.concat(parts)
end

local function undress(model)
	local d = dressed[model]
	if not d then
		return
	end
	dressed[model] = nil
	for _, p in ipairs(d.parts) do
		p:Destroy()
	end
	for _, o in ipairs(d.originals) do
		if o.Parent then
			o.LocalTransparencyModifier = 0
		end
	end
end

local function dress(model)
	if dressed[model] then
		return
	end
	local isStaff = model:GetAttribute("Weapon") == "staff"
	local recipe, mainName, _, trailSpan
	if isStaff then
		recipe, mainName = staff()
	else
		recipe, mainName, _, trailSpan = sword()
	end
	local main = model:FindFirstChild(mainName)
	if not main or not main:IsA("BasePart") then
		return
	end
	local source, originals = {}, {}
	for _, p in ipairs(model:GetChildren()) do
		if p:IsA("BasePart") then
			source[p.Name] = p
			table.insert(originals, p)
		end
	end
	local d = { model = model, main = main, recipe = recipe, source = source, originals = originals, parts = {}, offsets = {}, index = {}, shown = true }
	for i, spec in ipairs(recipe) do
		local p = newPart(spec.shape, spec.size, spec.material)
		p.Name = "Look" .. i
		p.CFrame = main.CFrame * spec.offset
		p.Parent = folder
		d.parts[i] = p
		d.offsets[i] = spec.offset
		if spec.paint.core then
			d.index.core = i
		elseif spec.paint.trail then
			d.index.trail = i
		end
	end
	if isStaff then
		-- свет и искры у шара посоха
		local orbPart = d.parts[d.index.core]
		d.light = Instance.new("PointLight")
		d.light.Range = 9
		d.light.Brightness = 1.6
		d.light.Parent = orbPart
		local pe = Instance.new("ParticleEmitter")
		pe.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		pe.LightEmission = 1
		pe.LightInfluence = 0
		pe.Size = NumberSequence.new(0.35, 0)
		pe.Lifetime = NumberRange.new(0.6, 1)
		pe.Speed = NumberRange.new(0.5, 1.5)
		pe.SpreadAngle = Vector2.new(180, 180)
		pe.Rate = 5
		pe.Parent = orbPart
		d.sparkle = pe
	elseif trailSpan then
		-- след взмаха по клинку: две точки на полотне, между ними тянется светлая лента
		local bladePart = d.parts[d.index.trail] -- полотно клинка
		local a0 = Instance.new("Attachment")
		a0.Position = Vector3.new(0, trailSpan[1] - 2.28, 0)
		a0.Parent = bladePart
		local a1 = Instance.new("Attachment")
		a1.Position = Vector3.new(0, trailSpan[2] - 2.28, 0)
		a1.Parent = bladePart
		local t = Instance.new("Trail")
		t.Attachment0, t.Attachment1 = a0, a1
		t.Lifetime = 0.16
		t.MinLength = 0.15
		t.LightEmission = 0.7
		t.LightInfluence = 0
		t.FaceCamera = false
		t.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1) })
		t.WidthScale = NumberSequence.new(1, 0.4)
		t.Parent = bladePart
		d.trail = t
	end
	d.key = sourceKey(source)
	repaint(d)
	dressed[model] = d
	model.AncestryChanged:Connect(function()
		if not model:IsDescendantOf(workspace) then
			undress(model)
		end
	end)
end

-- Серверное оружие видно, только пока его детали непрозрачны: у пушки и в Испытаниях сервер
-- ставит им Transparency = 1, и тогда прячем и нашу модель
local function serverShown(d)
	for _, o in ipairs(d.originals) do
		if o.Parent and o.Transparency < 0.99 then
			return true
		end
	end
	return false
end

local function setShown(d, on)
	if d.shown == on then
		return
	end
	d.shown = on
	for i, p in ipairs(d.parts) do
		p.LocalTransparencyModifier = on and 0 or 1
		if not on then
			p.Transparency = 1
		end
	end
	if on then
		repaint(d)
	end
	if d.trail then
		d.trail.Enabled = on
	end
	if d.sparkle then
		d.sparkle.Enabled = on
	end
	if d.light then
		d.light.Enabled = on
	end
end

------------------------------------------------------------------
-- Поиск оружия: у всех героев в мире (свой, чужие игроки), появление и смена класса
------------------------------------------------------------------
local function watchCharacter(character)
	local function check(child)
		if child.Name == "HeroSword" and child:IsA("Model") then
			-- детали оружия могут доехать чуть позже модели
			task.delay(0.1, function()
				if child.Parent then
					dress(child)
				end
			end)
		end
	end
	for _, c in ipairs(character:GetChildren()) do
		check(c)
	end
	character.ChildAdded:Connect(check)
end

local function watchPlayer(p)
	if p.Character then
		watchCharacter(p.Character)
	end
	p.CharacterAdded:Connect(watchCharacter)
end

for _, p in ipairs(Players:GetPlayers()) do
	watchPlayer(p)
end
Players.PlayerAdded:Connect(watchPlayer)

------------------------------------------------------------------
-- Кадр: модель едет за рукоятью, после всех поворотов руки (взмахи меча в HeroCombat)
------------------------------------------------------------------
local moveParts, moveCFrames = {}, {}
local repaintAcc = 0

RunService:BindToRenderStep("WeaponLook", Enum.RenderPriority.Last.Value, function(dt)
	local cam = workspace.CurrentCamera
	local camPos = cam and cam.CFrame.Position or Vector3.zero
	repaintAcc += dt
	local checkPaint = repaintAcc > 0.5
	if checkPaint then
		repaintAcc = 0
	end
	table.clear(moveParts)
	table.clear(moveCFrames)
	for model, d in pairs(dressed) do
		local main = d.main
		if not main.Parent or not model.Parent then
			undress(model)
		else
			local far = (main.Position - camPos).Magnitude > DRESS_DISTANCE
			local shown = not far and serverShown(d)
			setShown(d, shown)
			-- серверное оружие прячем у себя каждый кадр: камера Roblox может вернуть ему видимость
			for _, o in ipairs(d.originals) do
				o.LocalTransparencyModifier = shown and 1 or 0
			end
			if shown then
				if checkPaint then
					local key = sourceKey(d.source)
					if key ~= d.key then
						d.key = key
						repaint(d) -- новый меч на уровне или облик
					end
				end
				if d.trail then
					d.trail.Enabled = (main.Position - camPos).Magnitude < TRAIL_DISTANCE
				end
				local cf = main.CFrame
				for i, p in ipairs(d.parts) do
					table.insert(moveParts, p)
					table.insert(moveCFrames, cf * d.offsets[i])
				end
			end
		end
	end
	if #moveParts > 0 then
		workspace:BulkMoveTo(moveParts, moveCFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end)
