-- LocalScript "WeaponLook" -> StarterPlayerScripts
-- Оружие героев по классам: у мага посох, у Лиходея кинжал, у Повелителя мёртвых длинный меч (просьба ilias).
-- Сервер по-прежнему собирает простое оружие HeroSword (Heroes.giveSword): по нему считаются удары,
-- его красят уровни меча и облики, его прячут у пушки и в Испытаниях. Этот скрипт у каждого игрока
-- накрывает простое оружие моделью из ReplicatedStorage.WeaponModels (кладёт WeaponModels.server.lua).
-- Пока модели не загрузились, на их месте оружие из простых деталей; доехали — оно переодевается само.
-- Цвет клинка берётся у серверной детали: уровни меча и облики работают как раньше.
-- За клинком тянется след взмаха. На правила это не влияет: выключите скрипт — вернётся старый вид.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local LiteMode = require(script.Parent:WaitForChild("LiteMode"))
local StaffTip = require(script.Parent:WaitForChild("StaffTip"))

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
	return list, { 1.0, 4.1 }
end

-- Запасной кинжал из деталей, пока модель не загрузилась
local function plainDagger()
	local list = {}
	local function add(shape, size, offset, paint, material)
		table.insert(list, { shape = shape, size = size, offset = offset, paint = paint, material = material })
	end
	add(CYL, Vector3.new(1.0, 0.28, 0.28), CFrame.new(0, 0, 0) * UPRIGHT, { from = "Grip" })
	add(BALL, Vector3.new(0.34, 0.34, 0.34), CFrame.new(0, -0.6, 0), { from = "Pommel" })
	add(B, Vector3.new(0.9, 0.18, 0.3), CFrame.new(0, 0.56, 0) * CFrame.Angles(0, 0, math.rad(12)), { from = "Guard" })
	add(B, Vector3.new(0.36, 1.5, 0.08), CFrame.new(0, 1.4, 0), { from = "Blade", bladeMaterial = true, trail = true })
	add(B, Vector3.new(0.06, 1.5, 0.05), CFrame.new(0.19, 1.4, 0), { from = "Blade", light = 0.45, bladeMaterial = true })
	add(B, Vector3.new(0.24, 0.3, 0.07), CFrame.new(0.06, 2.25, 0), { from = "Blade", bladeMaterial = true })
	add(B, Vector3.new(0.1, 0.3, 0.06), CFrame.new(0.12, 2.5, 0), { from = "Blade", light = 0.3, bladeMaterial = true })
	return list, { 0.8, 2.5 }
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
	return list, nil
end

------------------------------------------------------------------
-- Модели: части оружия и краска. Рукоять, гарда, посох и полотно клинка приходят с текстурой (жила цвета класса
-- на полотне нарисована), кромка клинка без неё: её цвет меняется с уровнем меча. Кристалл посоха — две сетки: светящиеся и тёмные грани цвета шара.
------------------------------------------------------------------
local MESHES = {
	staff = {
		{ name = "Weapon_Staff", paint = { from = "Shaft", texture = true } },
		-- из кристалла вылетает заряд
		{ name = "Weapon_Staff_Gem", paint = { from = "Orb", gem = true, core = true }, material = Enum.Material.Neon },
		{ name = "Weapon_Staff_Facet", paint = { from = "Orb", dark = 0.2 }, material = Enum.Material.Glass },
	},
	longsword = {
		{ name = "Weapon_Longsword_Guard", paint = { from = "Guard", texture = true } },
		{ name = "Weapon_Longsword_Grip", paint = { from = "Grip", texture = true } },
		{ name = "Weapon_Longsword_Edge", paint = { from = "Blade", light = 0.4, bladeMaterial = true, trail = true } },
		{ name = "Weapon_Longsword_Core", paint = { from = "Core", texture = true } },
		span = { 1.6, 5.25 },
	},
	dagger = {
		{ name = "Weapon_Dagger_Guard", paint = { from = "Guard", texture = true } },
		{ name = "Weapon_Dagger_Grip", paint = { from = "Grip", texture = true } },
		{ name = "Weapon_Dagger_Edge", paint = { from = "Blade", light = 0.4, bladeMaterial = true, trail = true } },
		{ name = "Weapon_Dagger_Core", paint = { from = "Core", texture = true } },
		span = { 0.9, 2.95 },
	},
}
-- Цвета рукояти и гарды без облика (Heroes.giveSword): с ними видна своя текстура модели, а купленный
-- облик меча её снимает и красит форму в свои цвета
local DEFAULT = { Grip = Color3.fromRGB(92, 60, 36), Guard = Color3.fromRGB(150, 120, 60) }

-- Чертёж из моделей или nil, если загрузились ещё не все части
local function meshRecipe(kind)
	local shared = ReplicatedStorage:FindFirstChild("WeaponModels")
	if not shared then
		return nil
	end
	local set, list = MESHES[kind], {}
	for _, piece in ipairs(set) do
		local template = shared:FindFirstChild(piece.name)
		if not template then
			return nil
		end
		local found = false
		for _, p in ipairs(template:GetDescendants()) do
			if p:IsA("BasePart") then
				found = true
				table.insert(list, { mesh = p, offset = p.CFrame, paint = piece.paint, material = piece.material })
			end
		end
		if not found then
			return nil -- модель пришла раньше своих деталей
		end
	end
	return list, set.span
end

local PLAIN = { staff = staff, longsword = sword, dagger = plainDagger }

------------------------------------------------------------------
-- Переодетое оружие
------------------------------------------------------------------
local dressed = {} -- [HeroSword model] = { main, parts, offsets, recipe, originals, shown, trail }

local function paintOf(spec, source)
	local p = spec.paint
	if p.color then
		return p.color, spec.material
	end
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
		if spec.paint.texture then
			local plain = DEFAULT[spec.paint.from]
			if d.source[spec.paint.from] and plain and math.abs(c.R - plain.R) + math.abs(c.G - plain.G) + math.abs(c.B - plain.B) > 0.02 then
				-- облик меча: форма остаётся, цвет и материал — от облика
				for _, sa in ipairs(part:GetChildren()) do
					if sa:IsA("SurfaceAppearance") then
						sa:Destroy()
					end
				end
				pcall(function()
					part.TextureID = ""
				end)
				part.Color = c
				part.Material = m
			end
		else
			part.Color = c
			part.Material = m
		end
		part.Transparency = spec.paint.glass and 0.72 or d.model:GetAttribute("Ghost") or 0 -- у копии мага посох полупрозрачный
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

-- Свет и искры посоха: видны вместе с ним, а в лёгкой графике погашены, как остальной свет
local function glow(d)
	local lit = d.shown and LiteMode.get("Lights", true) ~= false and d.model:GetAttribute("Ghost") == nil
	if d.sparkle then
		d.sparkle.Enabled = lit
	end
	if d.light then
		d.light.Enabled = lit
		StaffTip.set(d.model, d.shown and d.parts[d.index.core] or nil)
	end
end
LiteMode.Changed:Connect(function()
	for _, d in pairs(dressed) do
		glow(d)
	end
end)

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
	StaffTip.set(model, nil)
	for _, p in ipairs(d.parts) do
		p:Destroy()
	end
	for _, o in ipairs(d.originals) do
		if o.Parent then
			o.LocalTransparencyModifier = 0
		end
	end
end

-- Чем вооружён герой: { kind, main, base } — вид оружия, деталь, за которой едет модель, и кулак в её осях.
-- model — HeroSword игрока или сама фигура бота (у бота посох и меч — детали Staff и Sword в теле).
local STAFF_BASE = CFrame.new(0, -1.2, 0) -- кулак ниже середины древка
local BOT_SWORD_BASE = CFrame.new(0, 0, 2) * CFrame.Angles(math.rad(-90), 0, 0) -- клинок бота лежит вдоль -Z

local function weaponOf(model, holder)
	local class = holder and holder:GetAttribute("HeroClass")
	local blade = class == "rogue" and "dagger" or "longsword"
	if model:GetAttribute("BotHero") then
		local shaft = model:FindFirstChild("Staff")
		if shaft then
			return "staff", shaft, STAFF_BASE, { Shaft = shaft, Orb = model:FindFirstChild("Orb") }
		end
		local s = model:FindFirstChild("Sword")
		return blade, s, BOT_SWORD_BASE, { Blade = s }
	end
	local source = {}
	for _, p in ipairs(model:GetChildren()) do
		if p:IsA("BasePart") then
			source[p.Name] = p
		end
	end
	if model:GetAttribute("Weapon") == "staff" then
		return "staff", source.Shaft, STAFF_BASE, source
	end
	return blade, source.Grip, CFrame.new(), source
end

local holders = {} -- [model] = игрок или фигура бота, у которых лежит атрибут HeroClass

local function dress(model)
	local holder = holders[model]
	if dressed[model] or not holder then
		return
	end
	local kind, main, base, source = weaponOf(model, holder)
	if not main then
		return
	end
	local isStaff = kind == "staff"
	local recipe, trailSpan = meshRecipe(kind)
	local meshes = recipe ~= nil
	if not recipe then
		recipe, trailSpan = PLAIN[kind]()
	end
	local originals = {}
	for _, p in pairs(source) do
		table.insert(originals, p)
	end
	local d = { model = model, main = main, kind = kind, meshes = meshes, recipe = recipe, source = source, originals = originals, parts = {}, offsets = {}, index = {}, shown = true }
	for i, spec in ipairs(recipe) do
		local p
		if spec.mesh then
			p = spec.mesh:Clone()
			p.Anchored = true
			p.CastShadow = false
		else
			p = newPart(spec.shape, spec.size, spec.material)
		end
		p.Name = "Look" .. i
		d.offsets[i] = base * spec.offset
		p.CFrame = main.CFrame * d.offsets[i]
		p.Parent = folder
		d.parts[i] = p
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
		local at = recipe[d.index.trail].offset
		local a0 = Instance.new("Attachment")
		a0.Position = at:PointToObjectSpace(Vector3.new(0, trailSpan[1], 0))
		a0.Parent = bladePart
		local a1 = Instance.new("Attachment")
		a1.Position = at:PointToObjectSpace(Vector3.new(0, trailSpan[2], 0))
		a1.Parent = bladePart
		local t = Instance.new("Trail")
		t.Attachment0, t.Attachment1 = a0, a1
		t.Lifetime = 0.22
		t.MinLength = 0.15
		t.LightEmission = 0.7
		t.LightInfluence = 0
		t.FaceCamera = false
		t.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1) })
		t.WidthScale = NumberSequence.new(1, 0.4)
		t.Enabled = false
		t.Parent = bladePart
		d.trail = t
	end
	d.key = sourceKey(source)
	repaint(d)
	dressed[model] = d
	glow(d)
end

local function redress(model)
	undress(model)
	dress(model)
	local d = dressed[model]
	for _, o in ipairs(d and d.originals or {}) do
		o.LocalTransparencyModifier = 1 -- простое оружие не мелькает в кадре переодевания
	end
end

-- Новое оружие в мире: запоминаем, чьё оно, и переодеваем вслед за сменой класса
local function adopt(model, holder)
	if holders[model] then
		return
	end
	holders[model] = holder
	dress(model)
	local classConn = holder:GetAttributeChangedSignal("HeroClass"):Connect(function()
		if model.Parent then
			redress(model)
		end
	end)
	local conn
	conn = model.AncestryChanged:Connect(function()
		if not model:IsDescendantOf(workspace) then
			undress(model)
			holders[model] = nil
			classConn:Disconnect()
			conn:Disconnect()
		end
	end)
end

-- Модели доехали: кто пока держит оружие из простых деталей, переодевается
local upgradePending = false
local function upgrade()
	if upgradePending then
		return
	end
	upgradePending = true
	task.delay(0.5, function()
		upgradePending = false
		for model in pairs(holders) do
			local d = dressed[model]
			if model.Parent and (not d or (not d.meshes and meshRecipe(d.kind))) then
				redress(model)
			end
		end
	end)
end

task.spawn(function()
	local shared = ReplicatedStorage:WaitForChild("WeaponModels", 120)
	if shared then
		shared.DescendantAdded:Connect(upgrade)
		upgrade()
	end
end)

-- Серверное оружие видно, только пока его детали непрозрачны: у пушки и в Испытаниях сервер
-- ставит им Transparency = 1, и тогда прячем и нашу модель
local function serverShown(d)
	local body = d.model.Parent
	if body and (body:GetAttribute("FormHidden") or body:GetAttribute("EditorHidden")) then
		return false -- «Арумагус»: вместо тела сгусток энергии (FormShow); или комнату смотрят в редакторе обликов
	end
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
	if d.trail and not on then
		d.trail.Enabled = false -- включает след только удар
	end
	glow(d)
end

------------------------------------------------------------------
-- Поиск оружия: у всех героев в мире (свой, чужие игроки), появление и смена класса
------------------------------------------------------------------
local function watchCharacter(character, holder)
	local function check(child)
		if child.Name == "HeroSword" and child:IsA("Model") then
			-- детали оружия могут доехать чуть позже модели
			task.delay(0.1, function()
				if child.Parent then
					adopt(child, holder)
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
		watchCharacter(p.Character, p)
	end
	p.CharacterAdded:Connect(function(c)
		watchCharacter(c, p)
	end)
end

for _, p in ipairs(Players:GetPlayers()) do
	watchPlayer(p)
end
Players.PlayerAdded:Connect(watchPlayer)

-- копии мага (CloneShow): тела лежат в своей папке, посох у них такой же, как у хозяина
task.spawn(function()
	local clones = workspace:WaitForChild("SkillClones")
	local function watch(body)
		local owner = Players:GetPlayerByUserId(body:GetAttribute("CloneOf") or 0)
		if owner then
			watchCharacter(body, owner)
		end
	end
	for _, body in ipairs(clones:GetChildren()) do
		watch(body)
	end
	clones.ChildAdded:Connect(watch)
end)

-- герои-боты стоят прямо в workspace, оружие вшито в их фигуру
local function checkBot(m)
	if m:IsA("Model") and string.match(m.Name, "^BotHero%d$") then
		task.delay(0.3, function()
			if m.Parent and m:GetAttribute("BotHero") then
				adopt(m, m)
			end
		end)
	end
end
for _, m in ipairs(workspace:GetChildren()) do
	checkBot(m)
end
workspace.ChildAdded:Connect(checkBot)

------------------------------------------------------------------
-- Кадр: модель едет за рукоятью, после всех поворотов руки (взмахи меча в HeroCombat)
------------------------------------------------------------------
local moveParts, moveCFrames = {}, {}
local repaintAcc = 0

-- След клинка — только в ударе и в способностях: на бегу он при низком числе кадров превращался в белый
-- треугольник. Удар своего героя виден по плечу (ShoulderPose у HeroCombat), способности любого героя —
-- по атрибуту SkillPose (ставит SkillAction; "down" — герой сбит с ног).
local TRAIL_JUMP = 5 -- рукоять за кадр ушла дальше: рывок или перенос, полосу через всё поле не тянем
local shoulderPose = nil
task.spawn(function()
	local combat = script.Parent:WaitForChild("HeroCombat", 30)
	shoulderPose = combat and combat:WaitForChild("ShoulderPose", 30)
end)

local function characterOf(model)
	local holder = holders[model]
	return holder and (holder:IsA("Player") and holder.Character or holder)
end

-- В приседе и приземлении нижний конец посоха уходил под пол, у невысоких героев заметно: на время
-- способности посох скользит в кулаке вверх ровно настолько, чтобы стоять на земле
local STAFF_END = 3.27 -- от середины древка до нижнего конца (Shared.WeaponShapes)
local function staffSlide(model, cf)
	local character = characterOf(model)
	if not character or character:GetAttribute("SkillPose") ~= true or cf.UpVector.Y < 0.5 then
		return cf
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	local hum = character:FindFirstChildOfClass("Humanoid")
	if not root or not hum then
		return cf
	end
	local floor = root.Position.Y - root.Size.Y / 2 - hum.HipHeight
	local sunk = floor - (cf.Position.Y - cf.UpVector.Y * STAFF_END)
	return cf * CFrame.new(0, math.clamp(sunk / cf.UpVector.Y, 0, 1.8), 0)
end

local function striking(model)
	local holder = holders[model]
	local character = characterOf(model)
	if character and character:GetAttribute("SkillPose") == true then
		return true
	end
	if holder == Players.LocalPlayer and shoulderPose then
		local pose = shoulderPose.Value
		return pose.UpVector.Y < 0.97 or pose.LookVector.Z > -0.97
	end
	return false
end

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
	local repainted = nil -- переодеваем после обхода: внутри него таблицу менять нельзя
	for model, d in pairs(dressed) do
		local main = d.main
		if not main.Parent or not model.Parent then
			undress(model)
		else
			local far = (main.Position - camPos).Magnitude > DRESS_DISTANCE
			local shown = not far and serverShown(d)
			setShown(d, shown)
			-- серверное оружие прячем у себя каждый кадр: камера Roblox может вернуть ему видимость
			local gone = shown or model.Parent:GetAttribute("FormHidden") ~= nil or model.Parent:GetAttribute("EditorHidden") ~= nil
			for _, o in ipairs(d.originals) do
				o.LocalTransparencyModifier = gone and 1 or 0
			end
			if shown then
				if checkPaint then
					local key = sourceKey(d.source)
					if key ~= d.key then
						repainted = repainted or {}
						table.insert(repainted, model) -- новый меч на уровне или облик
					end
				end
				if d.trail then
					local pos = main.Position
					local jumped = d.lastPos and (pos - d.lastPos).Magnitude > TRAIL_JUMP
					d.lastPos = pos
					d.trail.Enabled = not jumped and (pos - camPos).Magnitude < TRAIL_DISTANCE and striking(model)
				end
				local cf = main.CFrame
				if d.kind == "staff" then
					cf = staffSlide(model, cf)
				end
				for i, p in ipairs(d.parts) do
					table.insert(moveParts, p)
					table.insert(moveCFrames, cf * d.offsets[i])
				end
			end
		end
	end
	for _, model in ipairs(repainted or {}) do
		redress(model)
	end
	if #moveParts > 0 then
		workspace:BulkMoveTo(moveParts, moveCFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end)
