-- LocalScript "TrialBoss" -> StarterPlayerScripts.Client
-- Выход босса в Коридоре испытаний (только картинка и звук, бой считает сервер):
--   решётка падает за спиной → гул и пыль с потолка → босс поднимается, камера идёт от ног к лицу →
--   карточка с именем → полоса здоровья заполняется, вступают барабаны → топот → рёв и волна пыли.
-- Первая встреча с залом показывается целиком (камера ведёт, есть «Пропустить»), повторная — коротко, поверх игры.
-- Времена и позы — Shared.TrialBosses, начало и длину показа держит сервер (Server.Trials).
--
-- Настоящее существо всё это время стоит на своём месте (атрибут Waking) и спрятано у этого игрока,
-- вместо него двигается копия. Сервер снял Waking — копия убирается. Без этого скрипта бой идёт как обычно.

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bank = require(Shared:WaitForChild("SoundBank"))
local Bosses = require(Shared:WaitForChild("TrialBosses"))
local LiteMode = require(script.Parent:WaitForChild("LiteMode"))
local UiFit = require(script.Parent:WaitForChild("UiFit"))

local remotes = ReplicatedStorage:WaitForChild("TrialRemotes")
local StateEvent = remotes:WaitForChild("State")
local RequestEvent = remotes:WaitForChild("Request")

local player = Players.LocalPlayer
local rng = Random.new()

local ROOM = 60 -- длина зала, как в Server.Trials.Build
local SMOKE_TEX = "rbxasset://textures/particles/smoke_main.dds"
local DUST = Color3.fromRGB(176, 164, 146)
local DARK_STONE = Color3.fromRGB(52, 54, 58)

local function smooth(t)
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

-- доля пути между двумя моментами показа
local function part(t, span)
	return math.clamp((t - span[1]) / (span[2] - span[1]), 0, 1)
end

-- толчки камеры умеет CombatFeel
local function feel(name, ...)
	local f = workspace:FindFirstChild("CombatFeel")
	local e = f and f:FindFirstChild(name)
	if e then
		e:Fire(...)
	end
end

------------------------------------------------------------------
-- Пыль, камешки, волна
------------------------------------------------------------------
local fx = Instance.new("Folder")
fx.Name = "TrialBossFX"
fx.Parent = workspace

local function ghost(name, size, cf)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	p.Size, p.CFrame = size, cf
	p.Transparency = 1
	p.Parent = fx
	return p
end

local function smoke(parent, props)
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = SMOKE_TEX
	pe.Color = ColorSequence.new(DUST)
	pe.Rate = 0
	pe.LightInfluence = 0.6
	pe.Rotation = NumberRange.new(0, 360)
	for k, v in pairs(props) do
		pe[k] = v
	end
	pe.Parent = parent
	return pe
end

local function amount(n)
	return LiteMode.isOn() and math.max(1, math.floor(n * 0.4)) or n
end

-- пыль с потолка над всем залом
local ceiling = ghost("Ceiling", Vector3.new(30, 1, 44), CFrame.new(0, -500, 0))
local drizzle = smoke(ceiling, {
	EmissionDirection = Enum.NormalId.Bottom,
	Size = NumberSequence.new(0.5, 2.2),
	Transparency = NumberSequence.new(0.35, 1),
	Lifetime = NumberRange.new(1.2, 2),
	Speed = NumberRange.new(7, 13),
	SpreadAngle = Vector2.new(8, 8),
})

-- облако у ног: топот, падение решётки, камни голема
local puffAt = ghost("Puff", Vector3.new(6, 0.4, 6), CFrame.new(0, -500, 0))
local puff = smoke(puffAt, {
	Size = NumberSequence.new(1.6, 5),
	Transparency = NumberSequence.new(0.3, 1),
	Lifetime = NumberRange.new(0.6, 1.1),
	Speed = NumberRange.new(4, 10),
	SpreadAngle = Vector2.new(75, 75),
	Drag = 3,
})
local function dust(pos, count, width)
	puffAt.Size = Vector3.new(width or 6, 0.4, 3)
	puffAt.CFrame = CFrame.new(pos + Vector3.new(0, 0.3, 0))
	puff:Emit(amount(count))
end

-- волна пыли во все стороны от босса
local WAVE = 12
local wave = {}
for i = 1, WAVE do
	local a = Instance.new("Attachment")
	a.Name = "BossWave" .. i
	a.Parent = workspace.Terrain
	wave[i] = {
		at = a,
		pe = smoke(a, {
			EmissionDirection = Enum.NormalId.Front,
			Size = NumberSequence.new(2.5, 7),
			Transparency = NumberSequence.new(0.25, 1),
			Lifetime = NumberRange.new(0.7, 1.2),
			Speed = NumberRange.new(26, 40),
			SpreadAngle = Vector2.new(14, 14),
			Drag = 1.5,
		}),
	}
end
local ring = ghost("Ring", Vector3.new(0.2, 1, 1), CFrame.new(0, -500, 0))
ring.Shape = Enum.PartType.Cylinder
ring.Material = Enum.Material.Neon
ring.Color = Color3.fromRGB(255, 226, 180)
local ringAge, ringSpan = nil, 34

local function blast(pos, big)
	for i, w in ipairs(wave) do
		local a = i / WAVE * 2 * math.pi
		local dir = Vector3.new(math.cos(a), 0.06, math.sin(a))
		local from = pos + Vector3.new(0, 1.2, 0)
		w.at.WorldCFrame = CFrame.lookAt(from + dir * 2, from + dir * 3)
		w.pe:Emit(amount(big and 5 or 2))
	end
	ring.CFrame = CFrame.new(pos + Vector3.new(0, 0.2, 0)) * CFrame.Angles(0, 0, math.rad(90))
	ringAge, ringSpan = 0, big and 34 or 20
end

-- камешки с потолка
local pebbles = {}
local function dropPebble(center)
	if #pebbles >= amount(14) then
		return
	end
	local s = rng:NextNumber(0.25, 0.7)
	local p = ghost("Pebble", Vector3.new(s, s, s),
		CFrame.new(center + Vector3.new(rng:NextNumber(-14, 14), 21, rng:NextNumber(-20, 20))) * CFrame.Angles(rng:NextNumber(0, 6), rng:NextNumber(0, 6), 0))
	p.Color, p.Material, p.Transparency = Color3.fromRGB(104, 98, 90), Enum.Material.Slate, 0
	table.insert(pebbles, { part = p, v = 0, floor = center.Y + s / 2, rest = nil })
end

local function stepEffects(dt)
	for i = #pebbles, 1, -1 do
		local b = pebbles[i]
		if b.rest then
			b.rest -= dt
			if b.rest <= 0 then
				b.part:Destroy()
				table.remove(pebbles, i)
			end
		else
			b.v += 90 * dt
			local cf = b.part.CFrame + Vector3.new(0, -b.v * dt, 0)
			if cf.Y <= b.floor then
				cf = cf + Vector3.new(0, b.floor - cf.Y, 0)
				if b.v > 14 then
					b.v = -b.v * 0.25 -- один-два отскока
				else
					b.rest = 1.2
				end
			end
			b.part.CFrame = cf * CFrame.Angles(dt * 5, 0, dt * 3)
		end
	end
	if ringAge then
		ringAge += dt
		local a = ringAge / 0.55
		if a >= 1 then
			ringAge = nil
			ring.Transparency = 1
		else
			local d = 4 + ringSpan * (1 - (1 - a) * (1 - a))
			ring.Size = Vector3.new(0.2, d, d)
			ring.Transparency = 0.55 + 0.45 * a
		end
	end
end

------------------------------------------------------------------
-- Копии просыпающихся существ
------------------------------------------------------------------
local puppets = {} -- [модель сервера] = { model, rig, order, neon }

local function hideReal(model, hidden)
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") then
			p.LocalTransparencyModifier = hidden and 1 or 0
		end
	end
end

local function dropPuppet(model)
	local pup = puppets[model]
	if not pup then
		return
	end
	puppets[model] = nil
	if pup.model then
		pup.model:Destroy()
	end
	if model.Parent then
		hideReal(model, false)
	end
end

local function buildPuppet(model, pup)
	local parts = 0
	for _, p in ipairs(model:GetDescendants()) do
		parts += p:IsA("BasePart") and 1 or 0
	end
	if not model.PrimaryPart or parts < (model:GetAttribute("Parts") or 1) then
		return -- части ещё едут с сервера
	end
	local copy = model:Clone()
	copy.Name = "BossPuppet"
	copy:SetAttribute("Waking", nil)
	copy:SetAttribute("TrialMonster", nil) -- удары героя копию не видят
	CollectionService:RemoveTag(copy, Bosses.TAG) -- и CreepLife тоже
	for _, d in ipairs(copy:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored, d.CanCollide, d.CanQuery, d.CanTouch = true, false, false, false
			d.LocalTransparencyModifier = 0
		elseif not d:IsA("Bone") and not d:IsA("Model") and not d:IsA("SurfaceAppearance") and not d:IsA("DataModelMesh") then
			d:Destroy() -- суставы, Humanoid: копию двигаем сами
		end
	end
	if copy:FindFirstChild("HD") then
		Bosses.lids(copy, copy:GetAttribute("Shape"), copy.PrimaryPart.CFrame, copy:GetAttribute("Scale") or 1)
	end
	local rig = Bosses.rig(copy)
	if not rig then
		copy:Destroy()
		return -- кости подробной модели ещё едут
	end
	for _, p in ipairs(copy:GetChildren()) do
		if p:IsA("BasePart") and p.Transparency == 1 then
			p:Destroy() -- невидимый каркас копии не нужен
		end
	end
	pup.rig = rig
	pup.neon, pup.lids = {}, { copy:FindFirstChild("LidL"), copy:FindFirstChild("LidR") }
	for _, p in ipairs(pup.rig.parts) do
		if p.Material == Enum.Material.Neon then
			pup.neon[p] = p.Color
			p.Material, p.Color = Enum.Material.Slate, DARK_STONE
		end
	end
	copy.Parent = fx
	pup.model = copy
end

-- k — пробуждение 0..1, act — рёв или топот
local function posePuppet(pup, k, act)
	local rig = pup.rig
	local moves = Bosses.pose(rig, k, act)
	workspace:BulkMoveTo(rig.parts, Bosses.places(rig, moves), Enum.BulkMoveMode.FireCFrameChanged)
	if rig.bones then
		Bosses.bend(rig.bones, moves)
	end
	for _, lid in ipairs(pup.lids) do
		lid.Transparency = k >= Bosses.EYES_AT and 1 or 0
	end
	-- трещины разгораются постепенно, глаза вспыхивают разом
	for p, color in pairs(pup.neon) do
		local eye = p.Name == "EyeL" or p.Name == "EyeR"
		local glow = eye and (k >= Bosses.EYES_AT and 1 or 0) or smooth((k - 0.35) / 0.5)
		if glow > 0 then
			p.Material = Enum.Material.Neon
		end
		p.Color = DARK_STONE:Lerp(color, glow)
	end
end

------------------------------------------------------------------
-- Экран: чёрные полосы, карточка с именем, полоса здоровья, «Пропустить»
------------------------------------------------------------------
local function make(className, props, parent)
	local o = Instance.new(className)
	for k, v in pairs(props) do
		o[k] = v
	end
	o.Parent = parent
	return o
end

local gui = make("ScreenGui", { Name = "TrialBoss", ResetOnSpawn = false, DisplayOrder = 20, IgnoreGuiInset = false,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Enabled = false }, player:WaitForChild("PlayerGui"))
gui:SetAttribute("NoTheme", true)
local film = make("ScreenGui", { Name = "TrialBossFilm", ResetOnSpawn = false, DisplayOrder = 19, IgnoreGuiInset = true,
	Enabled = false }, player.PlayerGui)
film:SetAttribute("NoTheme", true)

local stripes = {}
for i = 0, 1 do
	stripes[i + 1] = make("Frame", { Name = "Stripe", AnchorPoint = Vector2.new(0, i), Position = UDim2.fromScale(0, i),
		Size = UDim2.fromScale(1, 0), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0 }, film)
	stripes[i + 1]:SetAttribute("NoTheme", true)
end

local card = make("Frame", { Name = "Card", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.66),
	Size = UDim2.new(0.9, 0, 0, 104), BackgroundTransparency = 1, Visible = false }, gui)
card:SetAttribute("NoTheme", true)
local cardScale = make("UIScale", { Scale = 1 }, card)
local cardHall = make("TextLabel", { Name = "Hall", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0),
	Size = UDim2.new(0, 96, 0, 22), BackgroundColor3 = Color3.fromRGB(214, 92, 38), Font = Enum.Font.GothamBlack,
	TextSize = 14, TextColor3 = Color3.new(1, 1, 1), Text = "" }, card)
make("UICorner", { CornerRadius = UDim.new(0, 5) }, cardHall)
local cardName = make("TextLabel", { Name = "BossName", Position = UDim2.fromOffset(0, 24), Size = UDim2.new(1, 0, 0, 54),
	BackgroundTransparency = 1, Font = Enum.Font.GothamBlack, TextScaled = true, TextColor3 = Color3.fromRGB(255, 244, 224), Text = "" }, card)
make("UITextSizeConstraint", { MaxTextSize = 52, MinTextSize = 20 }, cardName)
local cardNameLine = make("UIStroke", { Color = Color3.fromRGB(30, 14, 8), Thickness = 3 }, cardName)
local cardTitle = make("TextLabel", { Name = "BossTitle", Position = UDim2.fromOffset(0, 80), Size = UDim2.new(1, 0, 0, 22),
	BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextSize = 17, TextColor3 = Color3.fromRGB(255, 196, 120), Text = "" }, card)
local cardTitleLine = make("UIStroke", { Color = Color3.fromRGB(30, 14, 8), Thickness = 2 }, cardTitle)

local bar = make("Frame", { Name = "BossBar", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 114),
	Size = UDim2.new(0, 460, 0, 24), BackgroundColor3 = Color3.fromRGB(24, 14, 14), BackgroundTransparency = 0.1, Visible = false }, gui)
bar:SetAttribute("NoTheme", true)
make("UICorner", { CornerRadius = UDim.new(0, 6) }, bar)
make("UIStroke", { Color = Color3.fromRGB(255, 214, 150), Thickness = 2 }, bar)
local barLag = make("Frame", { Name = "Lag", Position = UDim2.fromOffset(3, 3), Size = UDim2.new(0, 0, 1, -6),
	BackgroundColor3 = Color3.fromRGB(255, 226, 170), BorderSizePixel = 0 }, bar)
make("UICorner", { CornerRadius = UDim.new(0, 4) }, barLag)
local barFill = make("Frame", { Name = "Fill", Position = UDim2.fromOffset(3, 3), Size = UDim2.new(0, 0, 1, -6),
	BackgroundColor3 = Color3.fromRGB(214, 44, 52), BorderSizePixel = 0 }, bar)
make("UICorner", { CornerRadius = UDim.new(0, 4) }, barFill)
make("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(190, 170, 170)) }, barFill)
local barText = make("TextLabel", { Name = "Numbers", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 3,
	Font = Enum.Font.GothamBlack, TextSize = 14, TextColor3 = Color3.new(1, 1, 1), Text = "" }, bar)
make("UIStroke", { Color = Color3.fromRGB(30, 10, 10), Thickness = 1.5 }, barText)

local skip = make("TextButton", { Name = "Skip", AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -14, 1, -14),
	Size = UDim2.fromOffset(150, 48), BackgroundColor3 = Color3.fromRGB(22, 26, 36), BackgroundTransparency = 0.2,
	Font = Enum.Font.GothamBold, TextSize = 16, TextColor3 = Color3.new(1, 1, 1), Text = "Пропустить", Visible = false }, gui)
make("UICorner", { CornerRadius = UDim.new(0, 8) }, skip)

local function fitBar()
	local camera = workspace.CurrentCamera
	local w = camera and camera.ViewportSize.X or 1000
	local low = Bosses.phoneTop(camera and camera.ViewportSize, GuiService:GetGuiInset().Y)
	bar.Position = UDim2.new(0.5, 0, 0, low and low.bar or 114)
	bar.Size = UDim2.new(0, low and low.width or math.min(460, w - 48), 0, low and 18 or 24)
	barText.TextSize = low and 12 or 14
end
UiFit.onResize(gui, fitBar) -- телефон повернули посреди боя

local barLagShown = 0
local function setBar(share, now, max, dt)
	barLagShown = share >= barLagShown and share or math.max(share, barLagShown - dt * 0.5) -- светлый след уходит за ударом
	local function width(s)
		return UDim2.new(s, -6 * s, 1, -6)
	end
	barFill.Size, barLag.Size = width(share), width(barLagShown)
	barText.Text = string.format("%d / %d", math.ceil(now), math.ceil(max))
end

------------------------------------------------------------------
-- Состояние показа
------------------------------------------------------------------
local run = nil -- состояние боя с сервера
local show = nil -- идущий показ
local lastStart = nil -- начало последнего показа: пропущенный второй раз не начинаем
local totalHp = 0

local function corridor()
	local all = workspace:FindFirstChild("TrialCorridors")
	return all and all:FindFirstChild("TrialCorridor_" .. player.UserId)
end

-- существа своего боя
local function monsters()
	local c = corridor()
	local out = {}
	for _, m in ipairs(c and c:GetChildren() or {}) do
		if m:GetAttribute("TrialMonster") then
			table.insert(out, m)
		end
	end
	return out
end

-- главный в зале: тот, у кого больше здоровья
local function mainMonster()
	local best, hp = nil, -1
	for _, m in ipairs(monsters()) do
		local hum = m:FindFirstChildOfClass("Humanoid")
		if hum and hum.MaxHealth > hp then
			best, hp = m, hum.MaxHealth
		end
	end
	return best
end

local function voice(model, volume)
	local v = Bosses.Voice[model:GetAttribute("Look")]
	if v and model.PrimaryPart then
		-- чем крупнее, тем ниже голос
		Bank.at(v[1], model.PrimaryPart.Position, { pitch = v[2] / math.sqrt(model:GetAttribute("Scale") or 1), volume = volume or 1,
			life = 5, near = 30, important = true })
	end
end

-- Факелы зала: гаснут на гуле, вспыхивают на рёве, потом горят как были
local function torchesOf(gate)
	local list = {}
	local c = corridor()
	for _, p in ipairs(c and c:GetChildren() or {}) do
		if p.Name == "Torch" and p.Position.Z > gate.Z and p.Position.Z < gate.Z + ROOM then
			table.insert(list, { part = p, color = p.Color, size = p.Size, cf = p.CFrame })
		end
	end
	return list
end
local function lightTorches(list, glow)
	for _, t in ipairs(list) do
		t.part.Color = Color3.fromRGB(60, 34, 22):Lerp(t.color, math.min(1, glow))
		local grow = math.max(0, glow - 1)
		t.part.Size = t.size * (1 + grow)
		t.part.CFrame = t.cf + Vector3.new(0, t.size.Y * grow / 2, 0)
	end
end

-- Поворачивает обычную камеру игрока в сторону dir. Взгляд полого: если смотреть круто вниз, босс оказывается
-- у верхнего края экрана, под таймером и полосой. aside — отвернуть камеру вбок на столько градусов, чтобы герой
-- не заслонял того, на кого смотрит. Расстояние до героя камера Roblox держит своё.
local LOOK_DOWN = math.tan(math.rad(12))
local INTO_HALL = Vector3.new(0, 0, 1) -- от решётки к боссу: коридор тянется по +Z
local function faceCamera(root, dir, aside)
	local camera = workspace.CurrentCamera
	local flat = Vector3.new(dir.X, 0, dir.Z)
	if not camera or not root or flat.Magnitude < 0.01 then
		return
	end
	flat = CFrame.Angles(0, math.rad(aside or 0), 0) * flat
	local look = (flat.Unit - Vector3.new(0, LOOK_DOWN, 0)).Unit
	local head = root.Position + Vector3.new(0, 1.5, 0)
	camera.CFrame = CFrame.lookAt(head - look * 12, head)
end

-- Окна, которые игрок открывает сам. Если за время показа начался матч или игрок вышел из Коридора, обратно их
-- не открываем: они остались бы поверх боя
local OPENED_BY_PLAYER = { Collection = true, LobbyShop = true, Stats = true, MatchReward = true, BattleMapBig = true }

local function stopFilm(s)
	if not s.film then
		return
	end
	for _, c in ipairs(s.links) do
		c:Disconnect()
	end
	player:SetAttribute("BossIntro", nil)
	local here = player:GetAttribute("InTrials") and not player:GetAttribute("MatchSide")
	for _, g in ipairs(s.hidden) do
		if g.Parent and (here or not OPENED_BY_PLAYER[g.Name]) then
			g.Enabled = true
		end
	end
	ProximityPromptService.Enabled = true
	if s.root and s.root.Parent then
		s.root.Anchored = false
	end
	film.Enabled = false
	skip.Visible = false
	local camera = workspace.CurrentCamera
	if camera then
		if here and s.root and s.root.Parent then -- камера возвращается за спину героя, лицом к боссу
			faceCamera(s.root, s.boss and s.boss - s.root.Position or INTO_HALL, 16)
		end
		camera.CameraType = Enum.CameraType.Custom
	end
end

-- насколько решётка поднята, когда открыта (как в Build.lua)
local function gateLift(gate)
	return Vector3.new(0, gate.Size.Y - 0.5, 0)
end

local function finishShow()
	local s = show
	if not s then
		return
	end
	show = nil
	stopFilm(s)
	drizzle.Rate = 0
	card.Visible = false
	if s.torches then
		lightTorches(s.torches, 1)
	end
	if s.gate and s.gate.Parent then
		-- бой уже кончился (герой погиб во время показа), и сервер открыл решётку: оставляем её поднятой
		s.gate.CFrame = s.gate.CanCollide and s.gateClosed or s.gateClosed + gateLift(s.gate)
	end
	for model in pairs(table.clone(puppets)) do
		dropPuppet(model)
	end
end

local function startFilm(s)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local camera = workspace.CurrentCamera
	if not root or not camera or player:GetAttribute("MatchSide") then
		return
	end
	s.film, s.root = true, root
	s.hidden, s.links = {}, {}
	player:SetAttribute("BossIntro", true) -- TrialUI прячет свои окна сам
	for _, g in ipairs(player.PlayerGui:GetChildren()) do
		if g:IsA("ScreenGui") and g ~= gui and g ~= film and g.Name ~= "TrialUI" and g.Enabled then
			g.Enabled = false
			table.insert(s.hidden, g)
		end
	end
	ProximityPromptService.Enabled = false
	root.Anchored = true -- герой стоит, пока смотрит
	camera.CameraType = Enum.CameraType.Scriptable
	film.Enabled, skip.Visible = true, true
	-- матч забрал игрока, он вышел или погиб: камера возвращается сразу
	for _, name in ipairs({ "MatchSide", "InTrials" }) do
		table.insert(s.links, player:GetAttributeChangedSignal(name):Connect(finishShow))
	end
	table.insert(s.links, player.CharacterAdded:Connect(finishShow))
end

local function startShow(state)
	finishShow()
	local s = {
		run = state,
		time = Bosses.timing(state.intro.full),
		startAt = state.intro.startAt,
		once = {},
	}
	show = s
	local c = corridor()
	for _, p in ipairs(c and c:GetChildren() or {}) do
		if p.Name == "Gate" and p:GetAttribute("Hall") == state.level then
			s.gate, s.gateClosed = p, p.CFrame
		end
	end
	if s.gate then
		local size = s.gate.Size
		-- сервер мог ещё не прислать закрытую решётку: низ проёма берём от пола коридора
		local floor = c:FindFirstChild("Floor")
		local floorY = floor and floor.Position.Y + floor.Size.Y / 2 or s.gateClosed.Y - size.Y / 2
		s.floor = Vector3.new(s.gateClosed.X, floorY, s.gateClosed.Z)
		s.gateClosed = CFrame.new(s.floor + Vector3.new(0, size.Y / 2, 0))
		s.torches = torchesOf(s.floor)
		s.center = s.floor + Vector3.new(0, 0, ROOM / 2)
		ceiling.CFrame = CFrame.new(s.center + Vector3.new(0, 22, 0))
	end
	cardHall.Text = "ЗАЛ " .. state.level
	-- string.upper не знает кириллицы: поднимаем буквы сами
	cardName.Text = (string.gsub(state.name, utf8.charpattern, function(ch)
		local code = utf8.codepoint(ch)
		if code >= 0x430 and code <= 0x44F then
			return utf8.char(code - 0x20)
		end
		return code == 0x451 and "Ё" or nil
	end))
	cardTitle.Text = Bosses.Titles[state.level] or ""
	barLagShown = 0
	totalHp = 0
	fitBar()
	gui.Enabled = true
	bar.Visible = false
	if state.intro.full and s.floor then
		startFilm(s)
	end
	local camera = workspace.CurrentCamera
	if not s.film and camera and camera.CameraType == Enum.CameraType.Custom then
		-- короткий выход идёт без показа камерой: герой уже в зале, поворачиваем взгляд от решётки к боссу
		local character = player.Character
		faceCamera(character and character:FindFirstChild("HumanoidRootPart"), INTO_HALL, 16)
	end
end

------------------------------------------------------------------
-- Кадр показа
------------------------------------------------------------------
-- один раз за показ, когда подошло время. Опоздали больше чем на 0,6 с (подвисание) — без звука и толчка
local function once(s, key, t, at, fn)
	if t >= at and not s.once[key] then
		s.once[key] = true
		if t - at < 0.6 then
			fn()
		end
	end
end

-- Угол обзора меняем и возвращаем только внутри кадра: CombatFeel прибавляет к нему толчки и в начале кадра вычитает
local oldFov = nil
local function filmCamera(s, t)
	local T = s.time
	local hero = Vector3.new(s.root.Position.X, s.floor.Y, s.root.Position.Z)
	local boss, high = s.boss, s.high
	local eye, look
	local fov = 62
	if t < T.rumble[1] + 0.2 or not boss then
		-- 1. герой и решётка за его спиной
		eye = hero + Vector3.new(4.5, 3.4, 10 - t * 0.8)
		look = Vector3.new(s.floor.X, s.floor.Y + 6, s.floor.Z)
	elseif t < T.wake[1] then
		-- 2. из-за плеча героя: тихий зал и босс в глубине, камера медленно подъезжает
		local a = part(t, { T.rumble[1] + 0.2, T.wake[1] })
		eye = hero + Vector3.new(1.8, 6.4, -5.2 + a * 1.5)
		look = boss + Vector3.new(0, 2, 0)
		fov = 50 - 8 * a
	elseif t < T.name then
		-- 3. от ног к лицу
		local a = smooth(part(t, { T.wake[1], T.wake[2] + 0.05 }))
		local far = high * 1.15 + 3.4
		eye = boss + Vector3.new(high * 0.35, 0.8 + a * high * 0.62, -far)
		look = boss + Vector3.new(0, 0.5 + a * (high * 0.86 - 0.5), 0)
	elseif t < T.roar[1] - 0.15 then
		-- 4. снизу вверх, босс во весь рост над именем
		local a = part(t, { T.name, T.roar[1] })
		local far = high * 1.9 + 5 + (s.wide or 0) - a * 1.2
		eye = boss + Vector3.new(-high * 0.45, 1.3, -far)
		look = boss + Vector3.new(0, high * 0.42, 0)
	else
		-- 5. рёв: герой маленький на переднем плане
		eye = hero + Vector3.new(-1.8, 6.4, -5.2)
		look = boss + Vector3.new(0, high * 0.5, 0)
		fov = 40
	end
	local camera = workspace.CurrentCamera
	camera.CFrame = CFrame.lookAt(eye, look)
	oldFov = oldFov or camera.FieldOfView
	camera.FieldOfView = fov
end

local function stepShow(s, dt)
	local t = workspace:GetServerTimeNow() - s.startAt
	local T = s.time
	s.t = t

	-- главный босс и его рост: от них считаются камера, пыль и звуки
	if not s.model or not s.model.Parent then
		s.model = mainMonster()
	end
	local main = s.model and puppets[s.model]
	if main and main.rig then
		s.boss, s.high = main.rig.ground.Position, main.rig.top
		if not s.wide then -- стая шире одного босса: камера дальше
			s.wide = 0
			for _, pup in pairs(puppets) do
				if pup.rig then
					s.wide = math.max(s.wide, math.abs(pup.rig.ground.X - s.boss.X))
				end
			end
		end
	end
	local boss = s.boss
	local giant = s.model and Bosses.isGiant(s.model:GetAttribute("Look"))

	-- решётка: падает, ударяется о пол
	if s.gate and s.gate.Parent then
		local a = part(t, T.gate)
		s.gate.CFrame = s.gateClosed + gateLift(s.gate) * (1 - a * a)
		once(s, "gate", t, T.gate[2], function()
			dust(s.floor, 16, 14)
			feel("Rumble", 0.5, 0.35)
			Bank.at("BossGate", s.floor, { near = 30, important = true })
		end)
	end

	-- гул: пыль и камешки с потолка, факелы пригасают
	local rumbling = t >= T.rumble[1] and t < T.rumble[2]
	drizzle.Rate = rumbling and amount(45) or 0
	if s.center then
		once(s, "rumble", t, T.rumble[1], function()
			Bank.at("BossRumble", s.center, { life = T.wake[2] - T.rumble[1] + 0.8, fade = 0.8, near = 40, important = true })
		end)
		if rumbling then
			feel("Rumble", 0.05 + 0.16 * part(t, T.rumble), 0.15)
			if rng:NextNumber() < dt * 9 then
				dropPebble(s.center)
			end
		end
	end

	-- пробуждение
	local roar = part(t, T.roar)
	local lift, side = 0, 1
	for i, at in ipairs(T.steps) do
		if giant and t > at - 0.4 and t <= at then
			local a = (t - at + 0.4) / 0.4
			lift, side = a < 0.7 and smooth(a / 0.7) or 1 - (a - 0.7) / 0.3, i % 2 == 0 and 1 or -1
		end
		once(s, "step" .. i, t, at, function()
			if giant and boss then
				dust(boss + Vector3.new(0, 0, -1), 12, 6)
				feel("Rumble", 0.55, 0.25)
				Bank.at("BossStep", boss, { near = 30, pitch = 0.8, important = true })
			end
		end)
	end
	for _, pup in pairs(puppets) do
		if pup.rig then
			local late = (pup.order - 1) * Bosses.WAKE_STAGGER
			local k = part(t - late, T.wake)
			posePuppet(pup, k, { roar = roar > 0 and roar or nil, lift = lift > 0 and lift or nil, step = side })
		end
	end
	once(s, "rocks", t, T.wake[1], function()
		player:SetAttribute("BossMusic", true)
		if boss then
			dust(boss, 14, 7)
			if s.model:GetAttribute("Look") == "golem" then
				Bank.at("BossRocks", boss, { near = 30, important = true })
			end
		end
	end)

	-- карточка: влетает крупной и шлёпается на место
	local since = t - T.name
	local hold = s.film and 1.35 or 1.3
	card.Visible = since >= 0 and since < hold
	if card.Visible then
		cardScale.Scale = 1 + 1.4 * (1 - math.min(1, since / 0.14)) ^ 2
		local fade = math.clamp((since - hold + 0.3) / 0.3, 0, 1)
		cardHall.TextTransparency, cardHall.BackgroundTransparency = fade, fade
		cardName.TextTransparency, cardTitle.TextTransparency = fade, fade
		cardNameLine.Transparency, cardTitleLine.Transparency = fade, fade
	end
	once(s, "name", t, T.name + 0.12, function()
		feel("Rumble", 0.35, 0.2)
		feel("Kick", 0, -1.5, -4)
		if boss then
			Bank.at("BossName", boss, { near = 60, important = true })
		end
	end)

	-- рёв: босс наклоняется, волна пыли, факелы вспыхивают
	local shout = T.roar[1] + (T.roar[2] - T.roar[1]) * 0.36
	once(s, "roar", t, shout, function()
		if boss then
			voice(s.model)
			blast(boss, giant)
			feel("Rumble", giant and 0.8 or 0.4, 0.7)
			feel("Kick", 0, 2, giant and 9 or 5)
		end
	end)
	if s.torches then
		local glow = 1 - 0.75 * part(t, { T.rumble[1], T.rumble[1] + 0.5 })
		if t >= shout then
			glow = 1 + 1.2 * (1 - part(t, { shout, T.length }))
		elseif t >= T.wake[2] then
			glow = 0.25 + 0.75 * part(t, { T.wake[2], T.wake[2] + 0.4 })
		end
		lightTorches(s.torches, glow)
	end

	if s.film then
		if not s.root.Parent then
			return finishShow()
		end
		local edge = 0.11 * smooth(t / 0.4) * (1 - smooth((t - T.length + 0.3) / 0.3))
		for _, f in ipairs(stripes) do
			f.Size = UDim2.fromScale(1, edge)
		end
		filmCamera(s, t)
	end

	-- сервер почему-то молчит дольше положенного: игру не держим
	if t > T.length + 1.5 then
		finishShow()
	end
end

------------------------------------------------------------------
-- Полоса здоровья всего зала, шаги великанов, дыхание спящих
------------------------------------------------------------------
local function stepBar(dt)
	if not run then
		return
	end
	local now, max = 0, 0
	for _, m in ipairs(monsters()) do
		local hum = m:FindFirstChildOfClass("Humanoid")
		if hum then
			now += math.max(0, hum.Health)
			max += hum.MaxHealth
		end
	end
	totalHp = math.max(totalHp, max) -- погибшего сервер убирает, общее число остаётся
	if totalHp <= 0 then
		return
	end
	if show then
		local T = show.time
		bar.Visible = show.t ~= nil and show.t >= T.bar[1]
		local a = show.t and smooth(part(show.t, T.bar)) or 0
		setBar(a, totalHp * a, totalHp, dt)
	else
		bar.Visible = true
		setBar(math.clamp(now / totalHp, 0, 1), now, totalHp, dt)
	end
end

-- Камера плавно поднимается на время боя (TrialBosses.CameraLift) и опускается после него
local lift = 0
local function stepLift(dt)
	local goal = run and not run.intro and Bosses.CameraLift[run.level] or 0
	if lift == 0 and goal == 0 then
		return
	end
	lift = math.abs(goal - lift) < 0.02 and goal or lift + (goal - lift) * math.min(1, dt * 4)
	local character = player.Character
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.CameraOffset = Vector3.new(0, lift, 0)
	end
end

local stepAt = {} -- [модель] = когда следующий шаг
local function stepGiants()
	if not run or run.intro then
		return
	end
	local now = os.clock()
	for _, m in ipairs(monsters()) do
		local root = m.PrimaryPart
		local hum = m:FindFirstChildOfClass("Humanoid")
		if root and hum and hum.Health > 0 and Bosses.isGiant(m:GetAttribute("Look")) then
			local v = root.AssemblyLinearVelocity
			if v.X * v.X + v.Z * v.Z > 16 and now >= (stepAt[m] or 0) then
				stepAt[m] = now + 0.55
				local foot = (root.CFrame * CFrame.new(0, -(m:GetAttribute("RootHeight") or 5), 0)).Position
				dust(foot, 4, 4)
				local cam = workspace.CurrentCamera
				local near = cam and math.clamp(1 - (cam.CFrame.Position - foot).Magnitude / 60, 0, 1) or 0
				feel("Rumble", 0.16 * near, 0.12)
				Bank.at("BossStep", foot, { volume = 0.5, pitch = 0.9, life = 2 })
			end
		end
	end
end

-- Спящие. Кости подробной модели сгибает клиент: сервер прислал её туловище уже на месте, а лапы и голова прямые.
-- Волк, кабан и тролль дышат: тело чуть поднимается, только в ближнем зале. Дальних (Config.Graphics.SleeperView)
-- не рисуем: за ними стены и решётки, а телефону десять залов сразу ни к чему.
local sleepers = setmetatable({}, { __mode = "k" }) -- [модель] = { hd, posed, rest, hidden }
local breathAcc = 0
local function stepSleepers(dt)
	breathAcc += dt
	if not player:GetAttribute("InTrials") then
		return
	end
	local c = corridor()
	local list = c and c:FindFirstChild("Sleepers")
	local cam = workspace.CurrentCamera
	if not list or not cam then
		return
	end
	local breathe = breathAcc >= 1 / 20
	if breathe then
		breathAcc = 0
	end
	local view = LiteMode.get("SleeperView", 300)
	for _, m in ipairs(list:GetChildren()) do
		local look, frame = m:GetAttribute("Look"), m:GetAttribute("BodyFrame")
		if not look or not frame then
			continue
		end
		local st = sleepers[m]
		local hd = m:FindFirstChild("HD")
		if not st or st.hd ~= hd then -- новый или только что одет в подробную модель
			st = { hd = hd, rest = {} }
			sleepers[m] = st
		end
		if hd and not st.posed then
			local bones = Bosses.bones(hd, look, frame)
			if bones then
				Bosses.bend(bones, Bosses.pose({ look = look, scale = m:GetAttribute("Scale") or 1, height = m:GetAttribute("RootHeight") }, 0))
				st.posed = true
			end
		end
		if breathe then
			local away = (frame.Position - cam.CFrame.Position).Magnitude
			local hidden = away > view * (st.hidden and 1 or 1.1)
			if hidden ~= (st.hidden or false) then
				st.hidden = hidden
				hideReal(m, hidden)
			end
			if look ~= "golem" and away < 75 then
				local up = Vector3.new(0, 0.07 * (m:GetAttribute("Scale") or 1) * math.sin(os.clock() * 1.9 + frame.X), 0)
				for _, p in ipairs(m:GetDescendants()) do
					if p:IsA("BasePart") and string.sub(p.Name, 1, 3) ~= "Leg" and p.Name ~= "Club" then
						st.rest[p] = st.rest[p] or p.CFrame
						p.CFrame = st.rest[p] + up
					end
				end
			end
		end
	end
end

------------------------------------------------------------------
-- Сервер и кадры
------------------------------------------------------------------
StateEvent.OnClientEvent:Connect(function(state)
	if typeof(state) ~= "table" then
		return
	end
	local before = run
	run = state.run
	local camera = workspace.CurrentCamera
	if typeof(state.face) == "Vector3" and camera and camera.CameraType == Enum.CameraType.Custom then
		-- вошёл в Коридор или вернулся после гибели: смотрим в зал, а не в стену за спиной
		local character = player.Character
		faceCamera(character and character:FindFirstChild("HumanoidRootPart"), state.face)
	end
	if run and run.intro and run.intro.startAt then
		if lastStart ~= run.intro.startAt then
			lastStart = run.intro.startAt
			startShow(run)
		end
	else
		finishShow() -- бой начался, показ пропущен или всё закончилось
	end
	if run and run.enraged and not (before and before.enraged) then
		local m = mainMonster()
		if m and m.PrimaryPart then -- время вышло: тот же рёв, что на выходе
			voice(m, 1.2)
			blast(m.PrimaryPart.Position - Vector3.new(0, m:GetAttribute("RootHeight") or 3, 0), true)
			feel("Rumble", 0.7, 0.8)
		end
	end
	if run and not run.intro then
		player:SetAttribute("BossMusic", true)
		gui.Enabled = true
	elseif not run then
		player:SetAttribute("BossMusic", nil)
		gui.Enabled = false
		bar.Visible = false
		totalHp = 0
		table.clear(stepAt)
	end
end)

skip.Activated:Connect(function()
	RequestEvent:FireServer("skip")
	finishShow()
end)

-- после камеры Roblox, но до CombatFeel (Last): его тряска ложится поверх нашей камеры
RunService:BindToRenderStep("TrialBoss", Enum.RenderPriority.Camera.Value + 1, function(dt)
	dt = math.min(dt, 0.1)
	if oldFov and not (show and show.film) and workspace.CurrentCamera then
		workspace.CurrentCamera.FieldOfView = oldFov
		oldFov = nil
	end
	if run then
		for _, m in ipairs(monsters()) do
			if m:GetAttribute("Waking") then
				local pup = puppets[m]
				if show and not pup then
					pup = { order = m:GetAttribute("Waking") }
					puppets[m] = pup
				end
				if pup then
					hideReal(m, true)
					if not pup.model then
						buildPuppet(m, pup)
					end
				end
			end
		end
		for m in pairs(table.clone(puppets)) do
			if not m.Parent or not m:GetAttribute("Waking") then
				dropPuppet(m)
			end
		end
		stepBar(dt)
		stepGiants()
	end
	stepLift(dt)
	if show then
		stepShow(show, dt)
	end
	stepEffects(dt)
	stepSleepers(dt)
end)
