-- LocalScript "TrialBoss" -> StarterPlayerScripts.Client
-- Выход босса на Арене (только картинка и звук, бой считает сервер):
--   платформа поднимает героев из-под песка → глашатай объявляет бой → трибуны замирают, гул → ворота распахиваются,
--   босс выходит из темноты, камера идёт от ног к лицу → карточка с именем → полоса здоровья заполняется, барабаны →
--   топот → рёв, волна пыли и волна по трибунам.
-- Показ идёт целиком при каждой встрече (TrialBosses.AlwaysFull): камера ведёт, есть «Пропустить».
-- У босса со своей музыкой (TrialBosses.Own) имя пишет кисть прямо в кадре (BossSign), карточки тогда нет.
-- Времена и позы — Shared.TrialBosses, места — Shared.ArenaMap, начало и длину показа держит сервер (Server.Trials).
--
-- Настоящее существо всё это время стоит на своём месте (атрибут Waking) и спрятано у этого игрока,
-- вместо него двигается копия. Сервер снял Waking — копия убирается. Без этого скрипта бой идёт как обычно.

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local LocalizationService = game:GetService("LocalizationService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bank = require(Shared:WaitForChild("SoundBank"))
local Bosses = require(Shared:WaitForChild("TrialBosses"))
local Rules = require(Shared:WaitForChild("TrialRules"))
local Signs = require(Shared:WaitForChild("BossSigns")) -- имена кистью
local Map = require(Shared:WaitForChild("ArenaMap"))
local Glass = require(script.Parent:WaitForChild("Glass"))
local Beast = require(script.Parent:WaitForChild("BeastPose")) -- походка и рев зверей
local Giant = require(script.Parent:WaitForChild("GiantPose")) -- шаг и рев великанов
local Clips = require(script.Parent:WaitForChild("BossClips")) -- движения из Blender: минотавр
local Styles = require(script.Parent:WaitForChild("BossStyles"))
local Puppet = require(script.Parent:WaitForChild("BossPuppet"))
local Maze = require(script.Parent:WaitForChild("BossMaze")) -- стены лабиринта на выходе минотавра
local Acts = require(script.Parent:WaitForChild("BossActs")) -- своя сценка у каждого босса
local Sign = require(script.Parent:WaitForChild("BossSign"))
local Ogre = require(script.Parent:WaitForChild("OgrePose")) -- движения Стива
local Throne = require(script.Parent:WaitForChild("ThroneShow")) -- выход огра на троне
local CircusShow = require(script.Parent:WaitForChild("CircusShow")) -- выход труппы
local Creep = require(script.Parent:WaitForChild("CreepShow")) -- удар о землю, рев, топот
local Crowd = require(script.Parent:WaitForChild("ArenaCrowd"))
local WallView = require(script.Parent:WaitForChild("ArenaWallView")) -- герой у стены: ближняя сторона арены не закрывает бой
local BossView = require(script.Parent:WaitForChild("BossView")) -- высокий босс не закрывает героя
local HealthJuice = require(script.Parent:WaitForChild("HealthJuice"))
local LiteMode = require(script.Parent:WaitForChild("LiteMode"))
local UiFit = require(script.Parent:WaitForChild("UiFit"))

local remotes = ReplicatedStorage:WaitForChild("TrialRemotes")
local StateEvent = remotes:WaitForChild("State")
local RequestEvent = remotes:WaitForChild("Request")

local player = Players.LocalPlayer
local rng = Random.new()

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

-- песок, который гул поднимает над всей ареной
local shaken = ghost("Shaken", Vector3.new(70, 0.4, 60), CFrame.new(0, -500, 0))
local drizzle = smoke(shaken, {
	Color = ColorSequence.new(Color3.fromRGB(222, 192, 140)),
	Size = NumberSequence.new(0.5, 2.6),
	Transparency = NumberSequence.new(0.45, 1),
	Lifetime = NumberRange.new(0.8, 1.6),
	Speed = NumberRange.new(2, 6),
	SpreadAngle = Vector2.new(20, 20),
})

-- облако у ног: топот, удар ворот, шаги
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

-- пар из ноздрей, вздох великана, пыль с плеча
local breath = ghost("Breath", Vector3.new(0.6, 0.6, 0.6), CFrame.new(0, -500, 0))
local puffs = smoke(breath, {
	Size = NumberSequence.new(0.3, 1.5),
	Transparency = NumberSequence.new(0.35, 1),
	Lifetime = NumberRange.new(0.35, 0.7),
	Speed = NumberRange.new(4, 8),
	SpreadAngle = Vector2.new(16, 16),
	EmissionDirection = Enum.NormalId.Front,
	Drag = 3,
})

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
	local style = pup.clips and Styles[pup.rig.look]
	if style and style.leave then
		style.leave()
	end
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
	local look, body = model:GetAttribute("Look"), model.PrimaryPart.CFrame
	local source, fine = model:FindFirstChild("HD"), nil
	local byClips = Bosses.byClips(look) and source
	if byClips and not Bosses.bones(source, look, body, Clips.names(look)) then
		pup.waitTill = pup.waitTill or os.clock() + 1.5
		if os.clock() < pup.waitTill then
			return -- кости ещё едут
		end
		pup.partial = true -- настоящий босс спрятан, пустой кадр хуже: играем теми костями, что есть
	elseif source and not byClips and (look == "ogre" or Giant.skeleton(look)) then
		-- локти, пальцы и лицо есть только у новой модели: немного ждём их, у старой они не появятся
		local names = look == "ogre" and Ogre.BONES or Giant.skeleton(look).at
		pup.waitTill = pup.waitTill or os.clock() + 1.5
		fine = Bosses.bones(source, look, body, names) ~= nil
		if not fine and os.clock() < pup.waitTill then
			return
		end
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
		Bosses.lids(copy, copy:GetAttribute("Shape"), body, copy:GetAttribute("Scale") or 1)
	end
	local rig = Bosses.rig(copy)
	if not rig then
		copy:Destroy()
		return -- кости подробной модели ещё едут
	end
	for _, p in ipairs(copy:GetChildren()) do
		if p:IsA("BasePart") and p.Transparency == 1 then
			p:Destroy() -- невидимый каркас копии не нужен. С ним уходит корень: дальше у копии нет PrimaryPart, место туловища — body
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
	pup.model, pup.home = copy, rig.ground
	-- зверь с новыми костями идёт на своих лапах: колени, спина, пасть. Старая модель — как раньше
	local hd = copy:FindFirstChild("HD")
	if rig.look == "ogre" then
		pup.ogre = fine and Bosses.bones(hd, rig.look, body, Ogre.BONES)
		if source then
			task.spawn(Throne.fetch, { source }) -- до прыжка с трона стоящий спрятан, картинку надо попросить самим
		end
		-- подробной модели может не быть вовсе: тогда стоит запасная, без костей и трости
		local real, cane = source and source:FindFirstChild("Cane"), hd and hd:FindFirstChild("Cane")
		local grip = real and real:FindFirstChild("Cane") -- сустав «Cane»: C1 — как сетка трости лежит в кулаке
		if cane and grip then
			pup.cane = { cane, grip.C1:Inverse() }
		end
	elseif byClips then
		pup.clips = { actor = Clips.actor(look, Bosses.bones(hd, look, body, Clips.names(look), true)), height = rig.height, hd = hd, holder = copy }
	elseif Giant.skeleton(rig.look) then
		pup.giant = { kind = rig.look, scale = rig.scale, height = rig.height, phase = 0.1, onStep = function(at, power)
			Creep.stomp(at, 0.75 * power, rig.ground.Y, true)
			pup.stepped = at
		end }
		pup.fine = fine and Bosses.bones(hd, rig.look, body, Giant.skeleton(rig.look).at)
		rig.bones = pup.fine or rig.bones
	end
	if hd and not Bosses.isGiant(rig.look) then
		local boar = rig.look == "boar"
		local bones = Bosses.bones(hd, rig.look, body, Beast.skeleton(boar).at)
		pup.beast = bones and Beast.actor(copy, boar, rig.scale, bones)
		if pup.beast then
			pup.beast.onStep = function(_, at, fast)
				if fast > 0.3 then
					Creep.paw(Vector3.new(at.X, rig.ground.Y, at.Z), -rig.ground.LookVector, rig.scale, true, true)
				end
			end
		end
	end
end

-- Пасть: откуда идёт рев и куда. У зверя голова задрана, у великана — над плечами
local MOUTH = { yeti = { 4, -2.5, 0 }, wolf = { 0.86, -3.25, 14 }, boar = { 0.2, -2.6, 8 }, golem = { 3, -1.6, 0 }, troll = { 2.7, -1.8, 0 }, minotaur = { 4.4, -4.6, 0 }, robot = { 0.2, -2.9, 0 }, ogre = { 2, -2.9, 0 }, gravedigger = { 3, -1.4, 0 }, paladin = { 5.6, -1.4, 0 }, city = { 7, -2.5, 0 }, fakir = { 3.7, -0.7, 0 }, juggler = { 1.4, -0.9, 0 }, drummer = { 2, -1.2, 0 } }
local function mouthOf(rig)
	local m = MOUTH[rig.look] or MOUTH.wolf
	return rig.ground * CFrame.new(0, rig.height + m[1] * rig.scale, m[2] * rig.scale) * CFrame.Angles(math.rad(m[3]), 0, 0)
end

-- away — сколько стадов ещё идти до своего места, act — шаг, рёв или топот
local STILL = { __index = function()
	return CFrame.identity
end }
local function posePuppet(pup, k, act, away, dt, scene, t, w, info)
	local rig = pup.rig
	rig.ground = pup.home * (pup.seat or CFrame.new(0, 0, away or 0)) -- seat: едет на троне
	if scene then
		local x, z, yaw = Acts.root(scene, t, w, pup.mirror)
		rig.ground *= CFrame.new(x * rig.scale, 0, z * rig.scale) * CFrame.Angles(0, yaw, 0)
	end
	local moves
	if pup.ogre then
		-- b — доля джаза; короткий показ и приход без трона: шагает и встаёт в стойку, танец тот же
		local b, s = pup.beat, rig.scale
		local pose = b and (pup.seat or b >= 20) and Ogre.show(math.max(b, 0)) or Ogre.clip((away or 0) > 0.1 and "Walk" or "Idle", info and info.now or 0)
		local at = CFrame.new(0, rig.height, 0) * CFrame.new(pose.Body.Position * s) * pose.Body.Rotation
		workspace:BulkMoveTo(rig.parts, Bosses.places(rig, setmetatable({ Body = at }, STILL)), Enum.BulkMoveMode.FireCFrameChanged)
		Ogre.bend(pup.ogre, pose)
		-- на троне вместо стоящей модели сидит отдельная, трость у них одна
		local seated = pose.Seat and pup.throne ~= nil
		if pup.throne then
			Throne.sit(pup.throne, rig.ground * at, seated and pose or nil)
		end
		if seated ~= (pup.seated or false) then
			pup.seated = seated
			for _, p in ipairs(pup.model:GetDescendants()) do
				if p:IsA("BasePart") and p ~= (pup.cane and pup.cane[1]) then
					p.LocalTransparencyModifier = seated and 1 or 0
				end
			end
		end
		if pup.cane then
			local cane = Ogre.cane(pose)
			pup.cane[1].CFrame = rig.ground * at * CFrame.new(cane.Position * s) * cane.Rotation * pup.cane[2]
		end
		return
	end
	if pup.clips then
		pup.clips.ground, pup.clips.away = rig.ground, away or 0
		Puppet.step(pup.clips, Styles[rig.look], info, function(x, z, power)
			local at = rig.ground * Vector3.new(x, 0, -z)
			Creep.stomp(at, power, rig.ground.Y, true)
			pup.stepped = at
		end)
		moves = Bosses.pose(rig, 1, act)
	elseif pup.beast then
		local stand = CFrame.new(0, rig.height, 0)
		moves = setmetatable({ Body = stand * Beast.act(pup.beast, rig.ground * stand, os.clock(), dt, act.roarAge, scene and function(want)
			Acts.beast(scene, t, w, pup.mirror, rig.scale, want)
		end) }, STILL)
	elseif pup.giant then
		moves = Giant.act(pup.giant, rig.ground, os.clock(), dt, act.roarAge, act.lift, act.step, scene and pup.fine and function(pose)
			return Acts.giant(scene, t, w, pose)
		end)
	else
		moves = Bosses.pose(rig, 1, act)
	end
	workspace:BulkMoveTo(rig.parts, Bosses.places(rig, moves), Enum.BulkMoveMode.FireCFrameChanged)
	if rig.bones and not pup.beast then
		Bosses.bend(rig.bones, moves)
	end
	for _, lid in ipairs(pup.lids) do
		lid.Transparency = 1
	end
	-- трещины разгораются постепенно, глаза вспыхивают разом
	for p, color in pairs(pup.neon) do
		local eye = p.Name == "EyeL" or p.Name == "EyeR"
		local glow = eye and 1 or smooth((k - 0.35) / 0.5) -- глаза горят ещё в темноте за воротами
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
film.ScreenInsets = Enum.ScreenInsets.None -- полосы до краёв и под вырезом телефона; надписи и кнопка — в gui, он в безопасной зоне. После IgnoreGuiInset: тот меняет и это свойство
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

-- слова глашатая внизу кадра
local speech = make("TextLabel", { Name = "Herald", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0.86, 0),
	Size = UDim2.new(0.8, 0, 0, 74), BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextSize = 24, TextWrapped = true,
	TextYAlignment = Enum.TextYAlignment.Bottom, TextColor3 = Color3.fromRGB(255, 240, 206), Text = "", Visible = false }, gui)
speech:SetAttribute("NoTheme", true)
make("UIStroke", { Color = Color3.fromRGB(30, 14, 8), Thickness = 2.5 }, speech)

local bar = make("Frame", { Name = "BossBar", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 114),
	Size = UDim2.new(0, 460, 0, 24), Visible = false }, gui)
Glass.panel(bar, 12, 0.3)
local barLag = make("Frame", { Name = "Lag", Position = UDim2.fromOffset(3, 3), Size = UDim2.new(0, 0, 1, -6),
	BackgroundColor3 = Color3.fromRGB(255, 250, 240), BorderSizePixel = 0 }, bar)
make("UICorner", { CornerRadius = UDim.new(1, 0) }, barLag)
local barFill = make("Frame", { Name = "Fill", Position = UDim2.fromOffset(3, 3), Size = UDim2.new(0, 0, 1, -6),
	BackgroundColor3 = Color3.fromRGB(255, 72, 84), BorderSizePixel = 0 }, bar)
make("UICorner", { CornerRadius = UDim.new(1, 0) }, barFill)
make("UIGradient", { Color = ColorSequence.new(Color3.fromRGB(255, 170, 200), Color3.new(1, 1, 1)) }, barFill)
local barText = make("TextLabel", { Name = "Numbers", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 3,
	Font = Enum.Font.GothamBlack, TextSize = 14, TextColor3 = Color3.new(1, 1, 1), Text = "" }, bar)
make("UIStroke", { Color = Color3.fromRGB(30, 10, 10), Thickness = 1.5 }, barText)
-- пока босса нельзя ранить (город в воздухе, атрибут Immune): серая полоса поверх с надписью
local barShield = make("TextLabel", { Name = "Shield", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(104, 112, 128), BackgroundTransparency = 0.1,
	ZIndex = 4, Font = Enum.Font.GothamBlack, TextSize = 14, TextColor3 = Color3.new(1, 1, 1), Text = "Неуязвим: уходите из кругов", Visible = false }, bar)
make("UICorner", { CornerRadius = UDim.new(0, 12) }, barShield)

local skip = make("TextButton", { Name = "Skip", AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -14, 1, -14),
	Size = UDim2.fromOffset(150, 48),
	Font = Enum.Font.GothamBold, TextSize = 16, TextColor3 = Color3.new(1, 1, 1), Text = "Пропустить", Visible = false }, gui)
Glass.button(skip)
skip.BackgroundColor3, skip.BackgroundTransparency = Glass.DARK, 0.3 -- поверх кадра

local function fitBar()
	local camera = workspace.CurrentCamera
	local w = camera and camera.ViewportSize.X or 1000
	local low = Bosses.phoneTop(camera and camera.ViewportSize, GuiService:GetGuiInset().Y)
	bar.Position = UDim2.new(0.5, 0, 0, low and low.bar or 114)
	bar.Size = UDim2.new(0, low and low.width or math.min(460, w - 48), 0, low and 18 or 24)
	barText.TextSize = low and 12 or 14
	barShield.TextSize = barText.TextSize
	speech.TextSize = low and 17 or 24
end
UiFit.onResize(gui, fitBar) -- телефон повернули посреди боя

-- Плавный спад, белый кусок, вспышка, дрожь и цвет по остатку — HealthJuice. direct — показ перед боем сам ведёт полосу.
local barMax = 0
local fitPlate = HealthJuice.plate(bar, 2)
local barJuice = HealthJuice.new({ frame = bar, fill = barFill, trail = barLag, shake = 5, sparks = bar, width = function(s)
	return UDim2.new(s, -6 * s, 1, -6)
end, onShow = function(s)
	barText.Text = string.format("%d / %d", math.ceil(s * barMax - 0.01), math.ceil(barMax))
	fitPlate(barText.Text)
end })
local function setBar(share, max, direct)
	if direct or max ~= barMax then
		barMax = max
		barJuice:snap(share)
	else
		barJuice:set(share)
	end
end

------------------------------------------------------------------
-- Состояние показа
------------------------------------------------------------------
local run = nil -- состояние боя с сервера
local show = nil -- идущий показ
local lastStart = nil -- начало последнего показа: пропущенный второй раз не начинаем
local totalHp = 0

local arenaName = nil -- арена, на которой игрок сейчас стоит
local function trials()
	return workspace:FindFirstChild("TrialCorridors")
end
local function arena()
	local all = trials()
	return all and arenaName and all:FindFirstChild(arenaName)
end

-- существа своего боя
local function monsters()
	local c = arena()
	local out = {}
	for _, m in ipairs(c and c:GetChildren() or {}) do
		if m:GetAttribute("TrialMonster") then
			table.insert(out, m)
		end
	end
	return out
end

-- главный: тот, у кого больше здоровья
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

-- Жаровни и факелы арены: гаснут на гуле, вспыхивают на рёве, потом горят как были
local function torchesOf(model)
	local list = {}
	for _, p in ipairs(model:GetChildren()) do
		if p.Name == "Torch" then
			local light = p:FindFirstChildOfClass("PointLight")
			table.insert(list, { part = p, color = p.Color, size = p.Size, cf = p.CFrame, light = light, shine = light and light.Brightness, shade = light and light.Color })
		end
	end
	return list
end
local function lightTorches(list, all, dark, own) -- dark: вместе с огнём гаснет и его свет на песке; own(номер) → сила и цвет своего факела
	for i, t in ipairs(list) do
		local glow, tint = all, nil
		if own then
			glow, tint = own((i - 1) % 10)
		end
		if t.light then
			t.light.Color = tint or t.shade
		end
		if t.light then
			t.light.Brightness = t.shine * (dark and math.min(1, glow) or 1)
		end
		t.part.Color = Color3.fromRGB(60, 34, 22):Lerp(tint or t.color, math.min(1, glow))
		local grow = math.max(0, glow - 1)
		t.part.Size = t.size * (1 + grow)
		t.part.CFrame = t.cf + Vector3.new(0, t.size.Y * grow / 2, 0)
	end
end

-- Створки ворот: open 0..1. Распахиваются внутрь, в темноту
local function swingGate(s, open)
	for _, leaf in ipairs(s.leaves) do
		if leaf.model.Parent then
			local turn = CFrame.Angles(0, leaf.side * math.rad(100) * open, 0)
			leaf.model:PivotTo(leaf.hinge * turn * leaf.hinge:Inverse() * leaf.pivot)
		end
	end
end

-- Правая рука глашатая поднимается, когда он говорит
local function raiseHand(s, up)
	local h = s.herald
	if h and h.arm.Parent then
		h.arm.CFrame = h.shoulder * CFrame.Angles(math.rad(165) * up, 0, 0) * h.rest
	end
end

-- Поворачивает обычную камеру игрока в сторону dir. Взгляд полого: если смотреть круто вниз, босс оказывается
-- у верхнего края экрана, под таймером и полосой. aside — отвернуть камеру вбок на столько градусов, чтобы герой
-- не заслонял того, на кого смотрит. Расстояние до героя камера Roblox держит своё.
local LOOK_DOWN = math.tan(math.rad(12))
local INTO_HALL = Vector3.new(0, 0, 1) -- от подъёмника к воротам: они у арены со стороны +Z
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

-- Окна, которые игрок открывает сам. Если за время показа начался матч или игрок ушёл с Арены, обратно их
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
		if here and s.stand then
			s.root.CFrame = s.stand
		end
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

-- Платформа, на которой поднимаются герои: настоящий люк на это время спрятан
local function dropLift(s)
	if s.lift then
		s.lift:Destroy()
		s.lift = nil
	end
	if s.hatch and s.hatch.Parent then
		s.hatch.LocalTransparencyModifier = 0
	end
	for other, cf in pairs(s.mates or {}) do -- товарищей двигали только у себя: ставим, где они стоят на сервере
		if other.Parent then
			other.CFrame = cf
		end
	end
	s.mates = nil
end

local function finishShow()
	local s = show
	if not s then
		return
	end
	show = nil
	stopFilm(s)
	dropLift(s)
	drizzle.Rate = 0
	card.Visible, speech.Visible = false, false
	if s.sign then
		Sign.destroy(s.sign)
	end
	if s.throne then
		Throne.destroy(s.throne)
	end
	if s.circus then
		CircusShow.destroy(s.circus)
	end
	if s.maze then
		Maze.destroy(s.maze)
		s.maze = nil
	end
	if s.torches then
		lightTorches(s.torches, 1)
	end
	if s.leaves then
		swingGate(s, 0) -- босс вышел, ворота закрыты: из боя не сбежать
	end
	if s.herald then
		raiseHand(s, 0)
	end
	Crowd.mood("idle")
	for model in pairs(table.clone(puppets)) do
		dropPuppet(model)
	end
end

local function startFilm(s)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local camera = workspace.CurrentCamera
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not camera or player:GetAttribute("MatchSide") or hum and hum.Health <= 0 then
		return
	end
	for _, m in ipairs(run and run.group or s.run.group) do
		if m.id == player.UserId and not m.alive then
			return -- погиб ещё до показа, товарищи бьются без него: камеру не забираем и после возрождения
		end
	end
	s.film, s.root = true, root
	-- место на платформе берём из правил, а не от героя: его перенос мог ещё не доехать с сервера
	s.stand = s.at * Map.start(s.run.slot or 1, #s.run.group)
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
	if hum then
		table.insert(s.links, hum.Died:Connect(finishShow))
	end
end

-- string.upper не знает кириллицы: поднимаем буквы сами
local function upper(text)
	return (string.gsub(text, utf8.charpattern, function(ch)
		local code = utf8.codepoint(ch)
		if code >= 0x430 and code <= 0x44F then
			return utf8.char(code - 0x20)
		end
		return code == 0x451 and "Ё" or nil
	end))
end

-- Имя кистью: по-русски тем, у кого Roblox на русском или соседних языках, остальным по-английски
local function signLang()
	local code = string.sub(LocalizationService.RobloxLocaleId, 1, 2)
	return (code == "ru" or code == "uk" or code == "be" or code == "kk") and "ru" or "en"
end

local function startShow(state)
	finishShow()
	local own, T = Bosses.Own[state.level], Bosses.timing(state.intro.full, state.level)
	local theme = own and Bank.Music[own.music]
	player:SetAttribute("BossFight", nil)
	player:SetAttribute("BossNext", own and own.music)
	-- музыка босса сразу вместо лобби: её первая доля падает на выход из ворот, а в коротком показе — так, чтобы бой вступил вовремя
	player:SetAttribute("BossThemeAt", theme and state.intro.startAt + (T.music and T.walk[1] or T.length - theme.fight))
	player:SetAttribute("BossTheme", theme and own.music)
	player:SetAttribute("BossMusic", true) -- нет своей темы — барабаны
	local s = {
		run = state,
		time = T,
		startAt = state.intro.startAt,
		calm = GuiService.ReducedMotionEnabled == true, -- «Уменьшение движения»: те же планы, но камера стоит, а имя не прыгает
		once = {},
	}
	show = s
	local c = arena()
	s.at = c and c:GetAttribute("At")
	if s.at then
		s.leaves = {}
		for _, m in ipairs(c:GetChildren()) do
			if m.Name == "GateLeaf" then
				table.insert(s.leaves, { model = m, side = m:GetAttribute("Side"), hinge = m:GetAttribute("Hinge"), pivot = m:GetPivot() })
			end
		end
		s.floor = (s.at * CFrame.new(Map.LIFT)).Position
		s.gateAt = (s.at * CFrame.new(Map.GATE)).Position
		s.center = s.at.Position
		s.torches = torchesOf(c)
		shaken.CFrame = CFrame.new(s.center + Vector3.new(0, 0.3, 0))
		local herald = c:FindFirstChild("Herald")
		local arm = herald and herald:FindFirstChild("ArmR")
		if arm then
			local shoulder = arm:GetAttribute("Shoulder") or arm.CFrame * CFrame.new(0, 1, 0)
			s.herald = { arm = arm, shoulder = shoulder, rest = shoulder:Inverse() * arm.CFrame }
		end
	end
	local ru = signLang() == "ru"
	local bossName = not ru and Bosses.English[state.level] and Bosses.English[state.level][1] or state.name
	cardHall.Text = (ru and "БОЙ " or "FIGHT ") .. Map.roman(state.level)
	cardName.Text = upper(ru and bossName or string.upper(bossName))
	local names = {}
	for _, m in ipairs(state.group or {}) do
		table.insert(names, m.name)
	end
	s.words = not ru and { "“Citizens! On the sand: " .. table.concat(names, ", ") .. "!”", "“And behind the gate… " .. string.upper(bossName) .. "!”" } or { "«Граждане! На песке " .. table.concat(names, ", ") .. "!»", "«А за воротами… " .. upper(state.name) .. "!»" }
	local rule = Rules.Levels[state.level]
	if rule and Bosses.night(Rules.Monsters[rule.pack[1][1]].look) then
		s.night = true
		s.words[2] = ru and "«Огни погасли… Тише! Он уже за дверью»" or "“The torches are out… Hush! He is behind the door”"
	end
	if T.circus then
		s.words[2] = ru and "«А теперь… Почему так темно? Кто пустил сюда цирк?!»" or "“And now… Why is it so dark? Who let the circus in?!”"
	end
	cardTitle.Text = (ru and Bosses.Titles[state.level] or not ru and Bosses.English[state.level] and Bosses.English[state.level][2]) or ""
	barLagShown = 0
	totalHp = 0
	fitBar()
	gui.Enabled = true
	bar.Visible = false
	if state.intro.full and s.at then
		startFilm(s)
	end
	local camera = workspace.CurrentCamera
	if not s.film and camera and camera.CameraType == Enum.CameraType.Custom then
		-- короткий выход идёт без показа камерой: герой уже на песке, поворачиваем взгляд к воротам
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

-- Звук, пыль и толчок камеры в нужный миг сценки. t — время внутри сценки.
-- Плевок записан целиком под клип, поэтому его высоту по росту не меняем: он разошёлся бы с губами
local SOUND = { sniff = "BossSniff", snarl = "BossSnarl", snap = "BossCrack", snort = "BossSnort", grind = "BossGrind", crack = "BossCrack",
	thump = "BossStep", plant = "BossStep", groan = "BossGroan", sigh = "BossGroan", clink = "BossCrack",
	spit = "GraveSpit" }
local PITCH = { snap = 1.5, clink = 2.2, sigh = 0.75, groan = 0.9, snarl = 1 }
local function actCues(s, pup, role, t, giant)
	local rig = pup.rig
	for i, cue in ipairs(role.cues) do
		once(s, tostring(role) .. pup.order .. "cue" .. i, t, cue[1], function()
			local kind, floor = cue[2], pup.home.Y
			local at = rig.ground.Position
			if SOUND[kind] then
				Bank.at(SOUND[kind], at + Vector3.new(0, rig.height, 0), { near = 30, life = kind == "grind" and 1.1 or 3, fade = 0.2,
					pitch = kind == "spit" and 1 or (PITCH[kind] or 1) / math.sqrt(rig.scale), important = true })
			end
			if kind == "dig" then
				local foot = rig.ground * Vector3.new(0.7 * rig.scale, 0, -0.8 * rig.scale)
				Creep.paw(Vector3.new(foot.X, floor, foot.Z), -rig.ground.LookVector, rig.scale * 1.3, true, true)
			elseif kind == "snort" or kind == "sigh" then
				breath.CFrame = mouthOf(rig) * CFrame.Angles(math.rad(-25), 0, 0)
				puffs:Emit(amount(giant and 9 or 6))
			elseif kind == "plant" then
				dust(rig.ground * Vector3.new(3.8, 0, -3), 8, 3)
				feel("Rumble", 0.25, 0.2)
			elseif kind == "moss" then
				breath.CFrame = rig.ground * CFrame.new(-3.2, rig.height + 2.6, -1) * CFrame.Angles(math.rad(-40), 0, 0)
				puffs:Emit(amount(12))
			elseif kind == "thump" then
				feel("Rumble", giant and 0.4 or 0.3, 0.2)
				if not giant then
					dust(at, 10, 4)
				end
			end
		end)
	end
end

-- Угол обзора меняем и возвращаем только внутри кадра: CombatFeel прибавляет к нему толчки и в начале кадра вычитает
local oldFov = nil
-- wide — на экране уже такого отношения сторон угол шире: в кадр должна влезть надпись
local function widen(fov, wide)
	if not wide then
		return fov
	end
	local view = workspace.CurrentCamera.ViewportSize
	local k = math.max(1, wide / (view.X / math.max(1, view.Y)))
	return math.deg(2 * math.atan(math.tan(math.rad(fov) / 2) * k))
end
local function filmCamera(s, t)
	local T = s.time
	local boss, high = s.boss, s.high
	local eye, look
	local fov = 62
	local at = s.at.Position
	local function pan(a) -- доля проезда камеры
		return s.calm and 1 or a
	end
	if t < T.lift[2] then
		-- 1. из шахты наверх: темнота, свет в проёме, потом ворота и полные трибуны
		local a = pan(part(t, T.lift))
		local up = s.floor + Vector3.new(0, s.rise or 0, 0)
		eye = up + Vector3.new(4.6, 3.6 + a * 2.2, -5.6)
		look = eye + Vector3.new(-3, 7 - 6.2 * smooth(a), 12)
		fov = 72
	elseif t < T.herald[2] then
		-- 2. глашатай на балконе над воротами
		local a = pan(part(t, T.herald))
		eye = at + Vector3.new(7 - a * 4, 13 + a * 3, 12)
		look = at + Map.HERALD + Vector3.new(0, 3.2 - a * 0.6, -1)
		fov = 34 - 7 * a
	elseif s.circus and t >= T.walk[1] - 1 then
		-- 3в. труппа: свои планы от закрытых ворот до боя
		local wide
		eye, look, fov, wide = CircusShow.camera(t - T.walk[1], s.calm)
		eye, look = s.circus.stage * eye, s.circus.stage * look
		fov = widen(fov, wide)
	elseif boss and s.stage and s.act and s.act.entry and t < (s.act.film and T.length + 1 or T.act[1]) then -- film (паладин): до самого боя
		-- 3а. могильщик: свои планы от ворот до сценки
		local wide
		local pup = puppets[s.model]
		eye, look, fov, wide = Acts.entry(s.act, t - T.walk[1], s.stage, s.model:GetAttribute("Scale") or 1, pup and pup.away or 0, s.calm)
		fov = widen(fov, wide)
	elseif t < T.walk[1] + 0.5 or not boss then
		-- 3. низко над песком к воротам: гул, створки расходятся, в темноте глаза
		local a = pan(part(t, { T.herald[2], T.walk[1] + 0.5 }))
		eye = at + Vector3.new(-3, 2.4 + a * 0.6, 4 + a * 9)
		look = at + Vector3.new(0, 8 - a * 2, 47)
		fov = 58 - 8 * a
	elseif s.throne and s.stage then
		-- у огра на троне свои планы от ворот до боя
		local wide
		eye, look, fov, wide = Throne.camera((t - T.walk[1]) / T.beat, s.calm)
		eye, look = s.stage * eye, s.stage * look
		fov = widen(fov, wide)
	elseif t < T.walk[2] + 0.02 then
		-- 4. босс идёт, камера пятится перед ним и поднимается от ног к лицу
		local a = smooth(part(t, { T.walk[1] + 0.5, T.walk[2] + 0.05 }))
		local far = high * 1.15 + 4.4
		if s.calm then -- камера стоит у места босса и ждёт его там
			a, boss = 1, (s.stage or CFrame.new(boss)).Position
		end
		eye = boss + Vector3.new(high * 0.35, 0.8 + a * high * 0.62, -far)
		look = boss + Vector3.new(0, 0.5 + a * (high * 0.86 - 0.5), 0)
	elseif t < T.act[2] then
		-- 5. сценка: у каждой свои планы (BossActs), от места босса, в его размерах
		if not s.act or not s.xs then
			return
		end
		local wide
		eye, look, fov, wide = Acts.camera(s.act, t - T.act[1], s.stage, s.model:GetAttribute("Scale") or 1, s.xs, s.calm)
		fov = widen(fov, wide)
	elseif t < T.roar[1] - 0.15 then
		-- 6. снизу вверх, босс во весь рост над именем, за ним ворота
		local a = pan(part(t, { T.name, T.roar[1] }))
		local far = high * 1.9 + 5 + (s.wide or 0) - a * 1.2
		if not Bosses.isGiant(s.model:GetAttribute("Look")) then
			far = math.min(far, 15 - a * 1.2) -- дальше стоят герои: спина закрывала стаю
		end
		eye = boss + Vector3.new(-high * 0.45, 1.3, -far)
		look = boss + Vector3.new(0, high * 0.42, 0)
	else
		-- 7. рёв: герои маленькие на переднем плане, вокруг встаёт вся арена
		--    зверь невысок: камера низко и рядом с ним, иначе рев и удар о песок теряются вдали
		local beast = not Bosses.isGiant(s.model:GetAttribute("Look"))
		eye = Vector3.new(at.X, s.floor.Y, s.floor.Z) + Vector3.new(-3, 7.6, -11)
		look = boss + Vector3.new(0, high * 0.62 + 1, 0)
		fov = 56
		if beast then
			local far = high * 1.25 + 4.5 + (s.wide or 0)
			eye = boss + Vector3.new(-far * 0.5, high * 0.8, -far)
			look = boss + Vector3.new(0.4, high * 0.5, 0)
		end
	end
	local camera = workspace.CurrentCamera
	camera.CFrame = CFrame.lookAt(eye, look)
	oldFov = oldFov or camera.FieldOfView
	camera.FieldOfView = fov
end

-- Трон огра: носилки, пыль и удары под музыку. Модели ещё не приехали к выходу — босс идёт пешком
local function stepThrone(s, t)
	local T = s.time
	if not T.throne or not s.film or not s.stage then
		return
	end
	local b = (t - T.walk[1]) / T.beat
	local pup = puppets[s.model]
	if pup then
		pup.beat = b
	end
	if not s.throne then
		if t < T.walk[1] and pup and pup.ogre then -- стоящий с костями готов: ему с трона вставать. Иначе выйдет пешком
			s.throne = Throne.new(fx)
		end
		return
	end
	Throne.step(s.throne, s.stage, b)
	if pup then
		pup.seat, pup.throne = Throne.boss(math.max(b, 0)), s.throne
	end
	local seat = (s.stage * Throne.throne(math.max(b, 0))).Position
	local floor = Vector3.new(seat.X, s.stage.Y, seat.Z)
	for i = 1, Throne.DOWN - 1 do -- лапы носильщиков: облачко на каждую долю
		once(s, "scurry" .. i, b, i, function()
			dust(floor, 3, 8)
		end)
	end
	once(s, "throne", b, Throne.DOWN, function()
		dust(floor, 22, 11)
		feel("Rumble", 0.55, 0.3)
		Bank.at("BossStep", floor, { near = 40, pitch = 0.8, important = true })
	end)
	for i, at in ipairs(Throne.KNOCKS) do
		once(s, "knock" .. i, b, at, function()
			feel("Rumble", 0.3, 0.15)
			Bank.at("BossCrack", seat + Vector3.new(0, 5, 0), { near = 40, pitch = 0.7, important = true })
		end)
	end
	once(s, "landed", b, Throne.LAND, function()
		Creep.stomp(s.stage.Position, 1.2, s.stage.Y, true)
		feel("Rumble", 0.9, 0.45)
		Bank.at("BossStep", s.stage.Position, { near = 40, pitch = 0.65, important = true })
	end)
	once(s, "point", b, Throne.POINT, function() -- трость смотрит на игрока
		feel("Rumble", 0.35, 0.2)
		feel("Kick", 0, -1.5, -5)
		Bank.at("OgreLaugh", s.stage.Position + Vector3.new(0, 7, 0), { near = 60, important = true })
	end)
	for i, at in ipairs({ 3, 9 }) do -- хихикает, пока его несут
		once(s, "giggle" .. i, b, at, function()
			Bank.at("OgreGiggle" .. i, seat + Vector3.new(0, 8, 0), { near = 40, important = true })
		end)
	end
end

-- Труппа: места и клипы артистов, прожектор, бомба, огонь. Звуки записаны в дорожке музыки
local function stepCircus(s, t, dt)
	local T = s.time
	if not T.circus or not s.at then
		return
	end
	s.circus = s.circus or CircusShow.new(CircusShow.stage(s.at), fx)
	local now, list = t - T.walk[1], {}
	for _, pup in pairs(puppets) do
		if pup.rig and pup.clips then
			local look = pup.rig.look
			pup.seat = pup.home:Inverse() * s.circus.stage * CircusShow.place(look, now)
			pup.clips.play = { CircusShow.clip(look, now) }
			list[look] = pup.clips
		end
	end
	CircusShow.step(s.circus, now, dt, list, feel)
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
		-- в сценке босс ходит вокруг своего места, а камера за ним не бегает; здоровье у пары одинаковое, главный — первый
		s.boss, s.high = (t < T.walk[2] and main.rig.ground or main.home).Position, main.rig.top
		s.stage = main.home
		for _, pup in pairs(puppets) do
			s.stage = pup.order == 1 and pup.home or s.stage
		end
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

	-- подъём: герой, товарищи и платформа едут из шахты. Только у этого игрока: на сервере все уже стоят на песке
	if s.film and T.lift then
		s.rise = -Map.LIFT_DEPTH * (1 - smooth(part(t, T.lift)))
		if t < T.lift[2] + 0.1 then
			local up = Vector3.new(0, s.rise, 0)
			s.root.CFrame = s.stand + up
			local hatch = arena() and (arena():FindFirstChild("LiftSkin") or arena():FindFirstChild("Lift"))
			if hatch and not s.lift then
				s.hatch, s.hatchAt = hatch, hatch.CFrame
				s.lift = hatch:Clone()
				s.lift.CanCollide, s.lift.LocalTransparencyModifier = false, 0
				s.lift.Parent = fx
				hatch.LocalTransparencyModifier = 1
			end
			if s.lift then
				s.lift.CFrame = s.hatchAt + up
			end
			s.mates = s.mates or {}
			for _, m in ipairs(s.run.group) do
				local p = m.id ~= player.UserId and Players:GetPlayerByUserId(m.id)
				local root = p and p.Character and p.Character:FindFirstChild("HumanoidRootPart")
				if root then
					s.mates[root] = s.mates[root] or root.CFrame
					root.CFrame = s.mates[root] + up
				end
			end
		elseif s.lift then
			dropLift(s)
			s.root.CFrame = s.stand
			dust(s.floor, 14, 14)
		end
		once(s, "lift", t, 0, function()
			Bank.at("ArenaLift", s.floor, { life = T.lift[2] + 0.4, fade = 0.5, near = 40, important = true })
		end)
		once(s, "sand", t, T.lift[2] - 0.7, function()
			Crowd.mood("cheer")
			Bank.at("CrowdCheer", s.center, { near = 90, far = 400, life = 4, fade = 1, important = true })
		end)
		-- глашатай: рог, поднятая рука, две фразы
		local a = part(t, T.herald)
		raiseHand(s, smooth(a / 0.2) * (1 - smooth((a - 0.9) / 0.1)))
		speech.Visible = a > 0.04 and a < 1
		speech.Text = s.words[a < 0.52 and 1 or 2]
		once(s, "herald", t, T.herald[1], function()
			Bank.at("Horn", s.gateAt + Vector3.new(0, 26, 0), { near = 90, far = 300, life = 3, fade = 0.6, important = true })
		end)
	end

	-- трибуны замирают, гул из-под ворот, песок подпрыгивает, огонь пригасает
	local rumbling = t >= T.rumble[1] and t < T.rumble[2]
	drizzle.Rate = rumbling and amount(45) or 0
	if s.center then
		once(s, "rumble", t, T.rumble[1], function()
			Crowd.mood("hush")
			Bank.at("BossRumble", s.gateAt, { life = T.rumble[2] - T.rumble[1] + 0.8, fade = 0.8, near = 60, important = true })
		end)
		if rumbling then
			feel("Rumble", 0.05 + 0.16 * part(t, T.rumble), 0.15)
		end
	end

	-- ворота: распахиваются с разгоном и бьют о стены хода
	if s.leaves then
		local a = part(t, T.gate)
		swingGate(s, s.night and a ^ 1.4 or a * a * (1 + 0.06 * math.sin(a * math.pi))) -- к могильщику створки ползут медленно и ровно
		once(s, "chain", t, T.gate[1], function()
			Bank.at("GateChain", s.gateAt, { near = 50, important = true, volume = 1.4 })
		end)
		once(s, "gate", t, T.gate[2], function()
			dust(s.gateAt, 24, Map.GATE_W)
			feel("Rumble", 0.6, 0.4)
			Bank.at("BossGate", s.gateAt, { near = 50, important = true })
		end)
	end

	-- выход: босс идёт из темноты к своему месту
	local roar = part(t, T.roar)
	local lift, side = 0, 1
	for i, at in ipairs(T.steps) do
		if giant and t > at - 0.4 and t <= at then
			local a = (t - at + 0.4) / 0.4
			lift, side = a < 0.7 and smooth(a / 0.7) or 1 - (a - 0.7) / 0.3, i % 2 == 0 and 1 or -1
		end
		once(s, "step" .. i, t, at, function()
			if giant and boss and not (main and main.clips) then -- у босса с клипами копыта стучат по клипу
				Creep.stomp(boss + Vector3.new(side * -1.2, 0, -1), 1, boss.Y, true)
				feel("Rumble", 0.55, 0.25)
				Bank.at("BossStep", boss, { near = 30, pitch = 0.8, important = true })
			end
		end)
	end
	s.act = s.model and Acts.Looks[s.model:GetAttribute("Look")] or Acts.Levels[s.run.level]
	if s.film and s.act and s.act.maze and s.stage and not s.mazeDone then
		local since = t - T.walk[1]
		s.maze = s.maze or Maze.new(s.stage, fx, T.walk[2] - T.walk[1])
		Maze.step(s.maze, since)
		local gap = s.stage * Vector3.new(0, 0, Maze.WALL)
		once(s, "mazeUp", since, Maze.RISE[1], function()
			Bank.at("BossGrind", gap, { near = 50, life = 1.3, fade = 0.3, important = true })
			dust(gap, 26, 30)
		end)
		once(s, "mazeBreak", since, s.maze.breakAt, function()
			for i = -1, 1 do
				dust(gap + Vector3.new(i * 6, 4 + 3 * (i % 2), -2), 14, 10)
			end
			Bank.at("BossRocks", gap, { near = 50, important = true, volume = 1.3 })
			Bank.at("BossGate", gap, { near = 50, important = true })
			Crowd.mood("cheer")
			feel("Rumble", 0.9, 0.5)
			feel("Kick", 0, 1.5, 6)
		end)
		if since > Maze.SINK[2] then
			Maze.destroy(s.maze)
			s.maze, s.mazeDone = nil, true
		end
	end
	local actAt, actW, roles = Acts.at(s.act, t - T.act[1], T.act[2] - T.act[1], s.film)
	local shout = T.roar[1] + (T.roar[2] - T.roar[1]) * 0.36
	if s.stage then -- кто где стоит вбок от первого: каждый кадр, товарищ мог загрузиться позже
		s.xs = { 0 }
		for _, mate in pairs(puppets) do
			if mate.home then
				s.xs[mate.order] = s.stage:PointToObjectSpace(mate.home.Position).X
			end
		end
	end
	stepThrone(s, t)
	stepCircus(s, t, dt)
	local solo = s.throne or s.circus -- рёва и удара о песок нет: всё ведёт своя сценка
	for model, pup in pairs(puppets) do
		if pup.rig then
			local late = (pup.order - 1) * Bosses.WAKE_STAGGER
			local a = part(t - late, T.walk)
			local away, phase, stride = Bosses.walk(pup.rig, a)
			local speed = math.abs(away - (pup.away or away)) / math.max(dt, 1e-3)
			pup.away = away
			local role = roles and roles[pup.order]
			if role and actAt and s.stage then
				pup.mirror = Acts.mirror(s.act, pup.order, s.xs)
				actCues(s, pup, role, actAt, giant)
			end
			posePuppet(pup, a, { roar = roar > 0 and not solo and roar or nil, lift = lift > 0 and lift or nil, step = side,
				roarAge = solo and -9 or t - shout + Beast.SLAM_AT, walk = phase, stride = a > 0 and stride or 0 }, away, dt, actAt and role, actAt, actW,
				{ a = a, speed = speed, role = actAt and role, t = actAt, shout = t - shout, left = T.length - t, now = workspace:GetServerTimeNow() % 1000, dt = dt,
					beat = T.beat and (t - T.walk[1]) / T.beat, unit = T.beat })
			if pup.stepped then -- ступня встала
				if model == s.model and a > 0 and a < 1 then
					feel("Rumble", 0.35, 0.16)
					Bank.at("BossStep", pup.stepped, { near = 40, volume = 0.9, pitch = 0.85, important = true })
				end
				pup.stepped = nil
			end
		end
	end
	if s.film and T.music and s.act and s.act.sign and Signs[s.run.level] and s.stage then
		if not s.sign then -- ставим заранее, пока идёт подъём: картинкам нужно время
			s.sign = Sign.new(s.act.sign, Signs[s.run.level], signLang(), s.circus and s.circus.stage or s.stage, s.model:GetAttribute("Scale") or 1, fx)
			task.spawn(Sign.load, s.sign)
		end
		local at = t - T.act[1]
		s.signed = s.signed or at < s.act.sign.sag - 1.5 and Sign.loaded(s.sign) -- не скачалась: будет обычная карточка
		Sign.step(s.sign, s.signed and at or -99, s.calm)
	end
	if t >= T.walk[1] and not s.once.rocks then
		s.once.rocks = true
		if s.model and s.model:GetAttribute("Look") == "golem" and boss and t - T.walk[1] < 0.6 then
			Bank.at("BossRocks", boss, { near = 40, important = true })
		end
	end

	-- карточка: влетает крупной и шлёпается на место
	local since = t - T.name
	local hold = s.film and 1.35 or 1.3
	card.Visible = since >= 0 and since < hold and not s.signed
	if card.Visible then
		-- влетает крупной, но целиком в экране: на узком телефоне меньше
		local view = workspace.CurrentCamera.ViewportSize
		local pop = math.clamp(math.min(view.X * 0.98 / math.max(1, cardName.TextBounds.X, cardTitle.TextBounds.X), view.Y * 0.66 / card.Size.Y.Offset), 1, 2.4) - 1
		cardScale.Scale = s.calm and 1 or 1 + pop * (1 - math.min(1, since / 0.14)) ^ 2
		local fade = math.clamp((since - hold + 0.3) / 0.3, 0, 1)
		cardHall.TextTransparency, cardHall.BackgroundTransparency = fade, fade
		cardName.TextTransparency, cardTitle.TextTransparency = fade, fade
		cardNameLine.Transparency, cardTitleLine.Transparency = fade, fade
	end
	once(s, "name", t, T.name + 0.12, function()
		if s.signed then
			return
		end
		feel("Rumble", 0.35, 0.2)
		feel("Kick", 0, -1.5, -4)
		if boss then
			Bank.at("BossName", boss, { near = 60, important = true })
		end
	end)

	-- рёв: зверь встаёт на дыбы и бьёт лапами о песок, великан топает; волна пыли, факелы вспыхивают
	local pup = puppets[s.model]
	local act = pup and pup.rig and not solo and { s = pup.rig.scale, big = giant, floor = pup.home.Y, len = 0.42, time = 0.6, cf = function()
		return pup.rig.ground
	end, hit = giant and pup.home * (s.act and s.act.hit and Vector3.new(table.unpack(s.act.hit)) or Vector3.new(0, 0, -5)) or nil, mouth = function()
		return mouthOf(pup.rig)
	end }
	once(s, "gather", t, shout - 0.42, function()
		if act then
			Creep.gather(act)
		end
	end)
	once(s, "howl", t, shout + 0.12, function()
		if act then
			Creep.howl(act)
		end
	end)
	once(s, "roar", t, shout, function()
		if boss then
			if not solo then -- Стив не ревёт, а хохочет (stepThrone)
				voice(s.model)
			end
			if act then
				Creep.slam(act)
			end
			Crowd.mood("cheer")
			Crowd.wave()
			Bank.at("CrowdRoar", s.center, { near = 90, far = 400, life = 5, fade = 1.5, important = true })
			if not solo then
				feel("Rumble", giant and 0.9 or 0.65, 0.8)
				feel("Kick", 0, 2, giant and 10 or 7)
			end
		end
	end)
	if s.torches then
		local glow = 1 - 0.75 * part(t, { T.rumble[1], T.rumble[1] + 0.5 })
		if t >= shout then
			glow = 1 + 1.2 * (1 - part(t, { shout, T.length }))
		elseif t >= T.walk[2] then
			glow = 0.25 + 0.75 * part(t, { T.walk[2], T.walk[2] + 0.4 })
		end
		if s.night then -- до самого рёва огни едва тлеют: светит только его фонарь
			glow = t < shout and 0.12 or 0.5
		end
		if s.circus then -- до выдоха факира темно, потом арена при обычном свете
			glow = CircusShow.dark(t - T.walk[1]) and 0.12 or math.max(1, glow)
		end
		local style = s.film and T.beat and s.model and Styles[s.model:GetAttribute("Look")]
		lightTorches(s.torches, glow, s.night or s.circus ~= nil, style and style.torch and function(i)
			return style.torch((t - T.walk[1]) / T.beat, i)
		end)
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

	-- бой начинается по общим часам: сообщение сервера могло опоздать, а босс уже бьёт
	if t > T.length + 0.2 then
		finishShow()
	end
end

------------------------------------------------------------------
-- Полоса здоровья всех существ боя, шаги великанов, дыхание спящих
------------------------------------------------------------------
local function stepBar()
	if not run then
		return
	end
	local now, max = 0, 0
	local immune = false
	for _, m in ipairs(monsters()) do
		immune = immune or m:GetAttribute("Immune") == true
		local hum = m:FindFirstChildOfClass("Humanoid")
		if hum then
			now += math.max(0, hum.Health)
			max += hum.MaxHealth
		end
	end
	barShield.Visible = immune
	totalHp = math.max(totalHp, max) -- погибшего сервер убирает, общее число остаётся
	if totalHp <= 0 then
		return
	end
	if show then
		local T = show.time
		bar.Visible = show.t ~= nil and show.t >= T.bar[1]
		local a = show.t and smooth(part(show.t, T.bar)) or 0
		setBar(a, totalHp, true)
	else
		bar.Visible = true
		setBar(math.clamp(now / totalHp, 0, 1), totalHp)
	end
end

-- Ночь на арене могильщика: с первой секунды показа (просьба ilias 27.12) до конца боя. Профиль света ставит ArenaHub
local function stepDark()
	local rule = run and Rules.Levels[run.level]
	local dark = rule ~= nil and Bosses.night(Rules.Monsters[rule.pack[1][1]].look)
	local own = run and Bosses.Own[run.level]
	if own and own.circus and run.intro then -- труппа выходит в темноте, а дерётся при свете
		dark = CircusShow.dark(workspace:GetServerTimeNow() - run.intro.startAt - own.walk[1])
	end
	dark = dark and (run.intro and "show" or "fight") or nil -- в бою NightHero подсвечивает бойцов, в показе светит только фонарь
	if player:GetAttribute("ArenaDark") ~= dark then
		player:SetAttribute("ArenaDark", dark)
	end
	-- арена, где игрок сейчас бьётся сам: погиб или вышел — nil. По ней босс решает, темнить ли небо (PaladinFx)
	local fight = run and run.arena or nil
	for _, m in ipairs(run and run.group or {}) do
		if m.id == player.UserId and not m.alive then
			fight = nil
		end
	end
	if player:GetAttribute("ArenaFight") ~= fight then
		player:SetAttribute("ArenaFight", fight)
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

-- Гул трибун весь бой, крики время от времени
local nextIdle, nextCheer = 0, 0
local seated = nil -- арена, вокруг которой сидят зрители
local function stepSeats()
	local model = arena()
	if model ~= seated then
		seated = model
		if model then
			Crowd.fill(model:GetAttribute("At"))
		else
			Crowd.clear()
		end
	end
	Crowd.refresh()
end
local function stepCrowd(dt)
	stepSeats()
	Crowd.step(dt)
	local model = seated
	if not model then
		return
	end
	local now = os.clock()
	local at = model:GetAttribute("At").Position
	if now >= nextIdle then
		nextIdle = now + 8
		Bank.at("CrowdIdle", at, { near = 90, far = 400, life = 9, fade = 1.5 })
	end
	if run and not run.intro then
		if nextCheer == 0 then
			nextCheer = now + 6
			Crowd.mood("idle")
		elseif now >= nextCheer then
			nextCheer = now + rng:NextNumber(12, 20)
			Crowd.mood("cheer")
			Bank.at("CrowdCheer", at, { near = 90, far = 400, life = 4, fade = 1.5, volume = 0.6 })
			task.delay(2.5, function()
				if run and not run.intro then
					Crowd.mood("idle")
				end
			end)
		end
	else
		nextCheer = 0
	end
end

-- Пыль под ступнёй рисует CreepLife и отмечает шаг атрибутом Footfall; здесь звук и дрожь камеры
local stepAt = {} -- [модель] = последний услышанный шаг
local function stepGiants()
	if not run or run.intro then
		return
	end
	for _, m in ipairs(monsters()) do
		local at, root = m:GetAttribute("Footfall"), m.PrimaryPart
		if at and at ~= stepAt[m] and root then
			stepAt[m] = at
			local foot = (root.CFrame * CFrame.new(0, -(m:GetAttribute("RootHeight") or 5), 0)).Position
			local cam = workspace.CurrentCamera
			local near = cam and math.clamp(1 - (cam.CFrame.Position - foot).Magnitude / 60, 0, 1) or 0
			feel("Rumble", 0.2 * near, 0.12)
			Bank.at("BossStep", foot, { volume = 0.5, pitch = 0.9, life = 2 })
		end
	end
end

-- Спящие. Кости подробной модели сгибает клиент: сервер прислал её туловище уже на месте, а лапы и голова прямые.
-- Волк, кабан и тролль дышат: тело чуть поднимается, только в ближних клетках. Дальних (Config.Graphics.SleeperView)
-- не рисуем: они за стенами, а телефону десять клеток сразу ни к чему.
local sleepers = setmetatable({}, { __mode = "k" }) -- [модель] = { hd, posed, rest, hidden }
local breathAcc = 0
local function stepSleepers(dt)
	breathAcc += dt
	if not player:GetAttribute("InTrials") then
		return
	end
	local all = trials()
	local hub = all and all:FindFirstChild("Hypogeum")
	local list = not arenaName and hub and hub:FindFirstChild("Sleepers")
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
		if hd and Bosses.byClips(look) then -- спит по клипу: первый кадр ставим всегда, дышит только вблизи
			st.clips = st.clips or Bosses.bones(hd, look, frame, Clips.names(look))
			if st.clips and (not st.posed or breathe and (frame.Position - cam.CFrame.Position).Magnitude < 75) then
				st.actor = st.actor or Clips.actor(look, st.clips)
				st.actor:play(1, Styles[look].sleep, os.clock() * 0.6 % 1000)
				st.actor:step(1 / 20)
				st.posed = true
			end
		elseif hd and not st.posed then
			local bones = Bosses.bones(hd, look, frame)
			if bones then
				Bosses.bend(bones, Bosses.pose({ look = look, scale = m:GetAttribute("Scale") or 1, height = m:GetAttribute("RootHeight") }, 0))
				st.posed = true
				local fine = (look == "troll" or look == "golem") and Bosses.bones(hd, look, frame, Giant.skeleton(look).at)
				if fine then
					Giant.asleep(look, function(name, move)
						local b = fine[name]
						b[1].Transform = b[3] * move * b[2]
					end)
				end
			end
		end
		if breathe then
			local away = (frame.Position - cam.CFrame.Position).Magnitude
			local hidden = away > view * (st.hidden and 1 or 1.1)
			if hidden ~= (st.hidden or false) then
				st.hidden = hidden
				hideReal(m, hidden)
			end
			if look ~= "golem" and not Bosses.byClips(look) and away < 75 then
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
local THRONE_LEVEL = 1
for level, own in pairs(Bosses.Own) do
	THRONE_LEVEL = own.throne and level or THRONE_LEVEL
end
StateEvent.OnClientEvent:Connect(function(state)
	if typeof(state) ~= "table" then
		return
	end
	local before = run
	run = state.run
	local rule = run and Rules.Levels[run.level]
	-- трон Стива качаем заранее, как только он может понадобиться: в арку рядом или уже в показе (гость в чужой группе)
	if state.inside and (state.reached or 1) >= THRONE_LEVEL - 1 or run and Bosses.Own[run.level] and Bosses.Own[run.level].throne then
		Throne.load()
	end
	Creep.arena(run and run.level, rule and Rules.Monsters[rule.pack[1][1]].look) -- у каждого босса свои эффекты
	arenaName = state.inside and state.arena or nil
	if state.pad and Bosses.Own[state.pad.hall] then
		player:SetAttribute("BossNext", Bosses.Own[state.pad.hall].music) -- Audio скачает её, пока идёт отсчёт
	end
	stepSeats() -- зрители сидят уже к первому кадру показа
	if state.result and not state.result.late and arena() then
		Crowd.mood(state.result.win and "cheer" or "boo")
		Bank.at(state.result.win and "CrowdRoar" or "CrowdBoo", arena():GetAttribute("At").Position,
			{ near = 90, far = 400, life = 6, fade = 2, important = true })
	end
	local camera = workspace.CurrentCamera
	if typeof(state.face) == "Vector3" and camera and camera.CameraType == Enum.CameraType.Custom then
		-- вошёл в подземелье или вернулся из боя: смотрим в комнату, а не в стену за спиной
		local character = player.Character
		faceCamera(character and character:FindFirstChild("HumanoidRootPart"), state.face)
	end
	if run and run.intro and run.intro.startAt then
		if lastStart ~= run.intro.startAt then
			lastStart = run.intro.startAt
			startShow(run)
		end
		local alive = 0
		for _, m in ipairs(run.group or {}) do
			alive += m.alive and 1 or 0
		end
		local word = signLang() == "ru" and "Пропустить" or "Skip"
		skip.Text = (run.skips or 0) > 0 and string.format("%s %d/%d", word, run.skips, alive) or word
	else
		finishShow() -- бой начался, показ пропущен или всё закончилось
	end
	if run and run.enraged and not (before and before.enraged) then
		local m = mainMonster()
		if m and m.PrimaryPart then -- время вышло: тот же рёв, что на выходе
			voice(m, 1.2)
			local root = m.PrimaryPart -- рев длится дольше кадра: существо могут убрать, пока он идёт
			local floor = root.Position.Y - (m:GetAttribute("RootHeight") or 3)
			local c = { s = m:GetAttribute("Scale") or 1, big = Bosses.isGiant(m:GetAttribute("Look")), floor = floor, time = 0.7, cf = function()
				return root.CFrame
			end, mouth = function()
				return mouthOf({ look = m:GetAttribute("Look"), scale = m:GetAttribute("Scale") or 1, height = 0, ground = root.CFrame })
			end }
			Creep.slam(c)
			Creep.howl(c)
			feel("Rumble", 0.7, 0.8)
		end
	end
	if run and not run.intro then
		local own = Bosses.Own[run.level]
		if not player:GetAttribute("BossFight") then
			player:SetAttribute("BossFightAt", workspace:GetServerTimeNow())
		end
		player:SetAttribute("BossFight", true) -- музыка босса становится тише
		player:SetAttribute("BossTheme", own and own.music) -- показа не было или его пропустили: Audio начнёт с места, где вступает бой
		player:SetAttribute("BossMusic", true)
		gui.Enabled = true
	elseif not run then
		player:SetAttribute("BossMusic", nil)
		player:SetAttribute("BossTheme", nil)
		player:SetAttribute("BossThemeAt", nil)
		player:SetAttribute("BossFight", nil)
		gui.Enabled = false
		bar.Visible = false
		totalHp = 0
		table.clear(stepAt)
	end
end)

-- В группе показ пропускается, когда нажали все: до этого кнопка говорит, сколько уже согласны
skip.Activated:Connect(function()
	RequestEvent:FireServer("skip")
	if show and #show.run.group < 2 then
		finishShow()
	end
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
				if pup and pup.partial and m.PrimaryPart and m:FindFirstChild("HD")
					and Bosses.bones(m.HD, m:GetAttribute("Look"), m.PrimaryPart.CFrame, Clips.names(m:GetAttribute("Look"))) then
					dropPuppet(m) -- последние кости доехали: в тот же кадр собираем целого
					pup = { order = pup.order }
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
		stepBar()
		stepGiants()
	end
	stepLift(dt)
	if show and not show.at and arena() and arena():GetAttribute("At") then
		startShow(show.run) -- арена доехала с сервера позже команды: показ идёт с того же места
	end
	if show and show.at and show.run.intro.full and not show.film then
		startFilm(show) -- в миг начала не было героя или камеры: показ забирает камеру, как только они есть
	end
	if show then
		stepShow(show, dt)
	end
	stepDark()
	stepCrowd(dt)
	local camera = workspace.CurrentCamera
	local free = not show and camera and camera.CameraType == Enum.CameraType.Custom
	local rule = run and not run.intro and Rules.Levels[run.level]
	for _, p in ipairs(rule and run.group or {}) do
		if p.id == player.UserId and not p.alive then
			rule = nil -- погиб, а товарищи ещё бьются: камера возвращается к обычной
		end
	end
	BossView.step(rule and Rules.Monsters[rule.pack[1][1]].look, rule and monsters() or {}, free and camera or nil, dt)
	WallView.step(free and arena() or nil, camera)
	stepSleepers(dt)
end)
