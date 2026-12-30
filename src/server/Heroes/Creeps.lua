-- ModuleScript "Creeps" -> ServerScriptService.Server.Heroes
-- Существа из кэмпов. У каждой стороны свои кэмпы (Config.Creeps.camps), расставлены зеркально.
-- У каждого вида своя механика, её видно заранее:
--   волки   — вожак воем усиливает стаю, его выгодно убить первым; перед укусом волк краснеет;
--   кабаны  — разбег по прямой, перед ним на земле красная полоса: шаг в сторону, и кабан оглушён;
--   голем   — удар о землю по красному кругу; после удара 2,5 с открыт и получает двойной урон, в лагерях 4 и 7 тройной;
--   огр     — приёмы тростью, хватает и кусает того, кто не отходит (Server/OgreFight); если его не бить 3 с, лечится.
-- Награды: опыт за каждого моба поровну между теми, кто его бил; золото за зачистку по доле урона;
-- куски реликвии за зачистку поровну между всеми, кто бил кэмп. Раздаёт награды Heroes (api.onCampCleared).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Combat = require(Shared:WaitForChild("HeroCombat")).new(Config)
local Sight = require(Shared:WaitForChild("Sight"))
local Geo = require(Shared:WaitForChild("MapGeo")).new(Config)
local Shapes = require(Shared:WaitForChild("CreepShapes"))
local Rewards = require(Shared:WaitForChild("Rewards"))
local Levels = require(Shared:WaitForChild("HeroLevels")).new(Config)
local TreeTrunks = require(script.Parent.Parent:WaitForChild("TreeTrunks"))
local Ground = require(script.Parent.Parent:WaitForChild("Ground")) -- настоящая высота земли
local OgreFight = require(script.Parent.Parent:WaitForChild("OgreFight"))

local CC = Config.Creeps
local Creeps = {}

local api = nil -- { damageHero, broadcastHit, onCampCleared, onCreepKilled } от Heroes
local folder = nil
local creeps = {} -- [Model] = данные существа
local camps = {} -- список кэмпов обеих сторон

function Creeps.init(heroApi)
	api = heroApi
end

function Creeps.isCreep(model)
	local c = creeps[model]
	return c ~= nil and c.hum.Health > 0
end

-- Где кабан был ago секунд назад, не дальше PAST: за время пинга он в разбеге пробегает полтора десятка стадов, и честный
-- удар по видимому кабану пропадал. nil — не кабан, мёртв или прошлого не помним. ago считает сервер
local PAST = 0.4
function Creeps.wasAt(model, now, ago)
	local c = creeps[model]
	if not c or not c.trail then
		return nil
	end
	local at = now - math.clamp(ago, 0, PAST)
	local a, b = nil, { t = now, pos = c.root.Position }
	for i = #c.trail, 1, -1 do
		if c.trail[i].t <= at then
			a = c.trail[i]
			break
		end
		b = c.trail[i]
	end
	return a and a.pos:Lerp(b.pos, (at - a.t) / math.max(b.t - a.t, 1e-3))
end

------------------------------------------------------------------
-- Модели из деталей
------------------------------------------------------------------
local function piece(parent, name, size, cf, color, material)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.Fabric
	p.CanCollide = false
	p.CanTouch = false
	p.Massless = true
	p.Parent = parent
	return p
end

-- Суставы для оживления на клиенте (CreepLife.client.lua). Видимое тело — отдельная деталь Body на суставе
-- от невидимого корня: клиент наклоняет, приседает и роняет её, не трогая физику корня. Подвижные детали
-- (голова, лапы, руки, хвост, уши) сидят на Motor6D с осью в плече, бедре, шее; клиент задаёт им Transform.
-- Сервер суставы не крутит: для боя существо неподвижно, как раньше со сварками.
-- rig: { {деталь, родитель, ось (CFrame в мире)} }; attach: { [деталь] = к какой детали приварить }, остальное — к Body.
local function finishModel(model, root, spec, hipHeight, rig, attach)
	local body = root:Clone()
	body.Name = "Body"
	body.Massless = true
	body.Parent = model
	root.Transparency = 1
	local function motor(p0, p1, pivot)
		local m = Instance.new("Motor6D")
		m.Name = p1.Name
		m.Part0 = p0
		m.Part1 = p1
		m.C0 = p0.CFrame:Inverse() * pivot
		m.C1 = p1.CFrame:Inverse() * pivot
		m.Parent = p1
	end
	motor(root, body, root.CFrame)
	local jointed = { [root] = true, [body] = true }
	for _, j in ipairs(rig or {}) do
		local p1, p0 = model:FindFirstChild(j[1]), model:FindFirstChild(j[2])
		if p1 and p0 then
			motor(p0, p1, j[3])
			jointed[p1] = true
		end
	end
	for _, p in ipairs(model:GetChildren()) do
		if p:IsA("BasePart") and not jointed[p] then
			local to = attach and attach[p.Name] and model:FindFirstChild(attach[p.Name]) or body
			local w = Instance.new("Weld")
			w.Part0 = to
			w.Part1 = p
			w.C0 = to.CFrame:Inverse() * p.CFrame
			w.Parent = p
		end
	end
	local hum = Instance.new("Humanoid")
	hum.HipHeight = hipHeight
	hum.MaxHealth = spec.hp
	hum.Health = spec.hp
	hum.WalkSpeed = spec.speed
	hum.DisplayName = spec.name
	-- Полоску здоровья рисует клиент (CreepBars): стандартная пропадает, когда деталь Head невидима под моделью
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.RequiresNeck = false
	hum.BreakJointsOnDeath = false
	-- Детали существа не сталкиваются с землёй, держит его только Humanoid. В этих состояниях он не держит,
	-- и существо после сильного толчка или в воде уходило под землю.
	for _, state in ipairs({ "FallingDown", "Ragdoll", "Physics", "Seated", "Climbing", "Swimming" }) do
		hum:SetStateEnabled((Enum.HumanoidStateType :: any)[state], false)
	end
	hum.Parent = model
	model.PrimaryPart = root
	model:SetAttribute("Creep", true)
	model:SetAttribute("BigBar", spec.leader == true or model:FindFirstChild("ArmR") ~= nil) -- вожак и великаны: полоска крупнее и с именем
	local top = 0
	for _, p in ipairs(model:GetChildren()) do
		if p:IsA("BasePart") then
			top = math.max(top, p.Position.Y + p.Size.Y / 2 - root.Position.Y)
		end
	end
	model:SetAttribute("Top", top) -- макушка над корнем: там висит полоска
	TreeTrunks.walker(model)
	model:SetAttribute("Weight", spec.weight)
	return hum
end

-- Модель со скелетом поверх существа из деталей (tools/hdcloud/creep_sculpt.py). Детали остаются невидимым
-- каркасом: по ним считаются столкновения, попадания и суставы, а клиент (CreepLife) повторяет суставы костями модели.
-- Нет модели (не загрузилась, HD выключены) — существо остаётся из деталей.
local HDModels = nil
-- Модели скачиваются на старте сервера, а первые существа появляются раньше: им модель надевается, как только доедет.
local DRESS_RETRY, DRESS_TRIES = 2, 30
local dress
function dress(model, look, scale, try)
	if HDModels == nil then
		local ok, mod = pcall(function()
			return require(script.Parent.Parent:WaitForChild("Visuals"):WaitForChild("HDModels"))
		end)
		HDModels = ok and mod or false
	end
	local shape, body = Shapes[look], model:FindFirstChild("Body")
	local hd, parts
	if HDModels and shape and body then
		hd, parts = HDModels.fitExact(look, body.CFrame, shape, scale)
	end
	if not hd then
		try = (try or 0) + 1
		if HDModels and shape and body and try <= DRESS_TRIES then
			task.delay(DRESS_RETRY, function()
				if model.Parent and model:GetAttribute("DieAt") == nil then
					dress(model, look, scale, try)
				end
			end)
		end
		return
	end
	for _, p in ipairs(model:GetChildren()) do
		if p:IsA("BasePart") then
			p.Transparency = 1
			p.CastShadow = false
		end
	end
	for _, p in ipairs(parts) do
		local w = Instance.new("Weld")
		w.Part0 = body
		w.Part1 = p
		w.C0 = body.CFrame:Inverse() * p.CFrame
		w.Parent = p
		p.Massless = true
		p.Anchored = false
	end
	model:SetAttribute("Top", (shape.center[2] + shape.size[2] / 2) * scale)
	hd.Name = "HD"
	if look == "Creep_Ogre" then
		HDModels.ogreCane(hd, body, scale)
	end
	hd.Parent = model
end

-- Четвероногий зверь: волк или кабан
local function buildBeast(spec, position)
	local s = spec.scale
	local model = Instance.new("Model")
	model.Name = spec.name
	local boar = spec.behavior == "charge"
	local fur
	if boar then
		fur = Color3.fromRGB(96, 70, 52)
	else
		fur = spec.leader and Color3.fromRGB(70, 68, 72) or Color3.fromRGB(128, 124, 120)
	end
	local legLen = (boar and 1.1 or 1.4) * s
	local bodyCf = CFrame.new(position + Vector3.new(0, legLen + 0.8 * s, 0))
	local bodySize = boar and Vector3.new(2.2, 1.9, 3.6) or Vector3.new(1.6, 1.6, 3.4)
	local root = piece(model, "HumanoidRootPart", bodySize * s, bodyCf, fur)
	root.Massless = false
	local head = piece(model, "Head", (boar and Vector3.new(1.5, 1.4, 1.4) or Vector3.new(1.2, 1.2, 1.4)) * s,
		bodyCf * CFrame.new(0, (boar and 0.1 or 0.5) * s, -2.1 * s), fur)
	if boar then
		piece(model, "Snout", Vector3.new(0.9, 0.7, 0.5) * s, head.CFrame * CFrame.new(0, -0.2 * s, -0.9 * s), Color3.fromRGB(150, 110, 100))
		local tusk = Color3.fromRGB(235, 228, 205)
		piece(model, "TuskL", Vector3.new(0.18, 0.5, 0.18) * s, head.CFrame * CFrame.new(-0.45 * s, -0.25 * s, -0.95 * s) * CFrame.Angles(math.rad(-30), 0, 0), tusk, Enum.Material.SmoothPlastic)
		piece(model, "TuskR", Vector3.new(0.18, 0.5, 0.18) * s, head.CFrame * CFrame.new(0.45 * s, -0.25 * s, -0.95 * s) * CFrame.Angles(math.rad(-30), 0, 0), tusk, Enum.Material.SmoothPlastic)
		piece(model, "Mane", Vector3.new(0.5, 0.4, 2.8) * s, bodyCf * CFrame.new(0, 1.05 * s, -0.2 * s), Color3.fromRGB(60, 44, 34))
	else
		piece(model, "Snout", Vector3.new(0.6, 0.5, 0.8) * s, head.CFrame * CFrame.new(0, -0.2 * s, -1.0 * s), fur)
		piece(model, "EarL", Vector3.new(0.3, 0.5, 0.2) * s, head.CFrame * CFrame.new(-0.35 * s, 0.8 * s, 0.2 * s), fur)
		piece(model, "EarR", Vector3.new(0.3, 0.5, 0.2) * s, head.CFrame * CFrame.new(0.35 * s, 0.8 * s, 0.2 * s), fur)
		piece(model, "Tail", Vector3.new(0.4, 0.4, 1.6) * s, bodyCf * CFrame.new(0, 0.4 * s, 2.2 * s) * CFrame.Angles(math.rad(25), 0, 0), fur)
	end
	local lx = boar and 0.7 or 0.55
	-- перед зверя -Z, правый бок +X
	local rig = {
		{ "Head", "Body", bodyCf * CFrame.new(0, 0.3 * s, -1.5 * s) },
		{ "Tail", "Body", bodyCf * CFrame.new(0, 0.5 * s, 1.6 * s) },
		{ "EarL", "Head", head.CFrame * CFrame.new(-0.35 * s, 0.55 * s, 0.2 * s) },
		{ "EarR", "Head", head.CFrame * CFrame.new(0.35 * s, 0.55 * s, 0.2 * s) },
	}
	for _, xz in ipairs({ { "LegFL", -lx, -1.2 }, { "LegFR", lx, -1.2 }, { "LegBL", -lx, 1.2 }, { "LegBR", lx, 1.2 } }) do
		piece(model, xz[1], Vector3.new(0.45 * s, legLen + 0.4 * s, 0.45 * s),
			bodyCf * CFrame.new(xz[2] * s, -(legLen + 0.4 * s) / 2 - 0.4 * s, xz[3] * s), fur)
		table.insert(rig, { xz[1], "Body", bodyCf * CFrame.new(xz[2] * s, -0.45 * s, xz[3] * s) })
	end
	local hum = finishModel(model, root, spec, legLen, rig, { Snout = "Head", TuskL = "Head", TuskR = "Head" })
	dress(model, boar and "Creep_Boar" or spec.leader and "Creep_WolfLeader" or "Creep_Wolf", s)
	return model, root, hum, head
end

-- Двуногий великан: голем или тролль
local function buildGiant(spec, position)
	local model = Instance.new("Model")
	model.Name = spec.name
	local golem, ogre = spec.behavior == "slam", spec.look == "ogre"
	local skin = golem and Color3.fromRGB(120, 118, 112) or ogre and Color3.fromRGB(92, 38, 88) or Color3.fromRGB(88, 112, 70)
	local mat = golem and Enum.Material.Slate or Enum.Material.Fabric
	local legLen = golem and 3.2 or 3.0
	local torso = golem and Vector3.new(5, 4.4, 3.2) or Vector3.new(4, 4, 2.6)
	local bodyCf = CFrame.new(position + Vector3.new(0, legLen + torso.Y / 2, 0))
	local root = piece(model, "HumanoidRootPart", torso, bodyCf, skin, mat)
	root.Massless = false
	local head = piece(model, "Head", golem and Vector3.new(2, 1.8, 2) or Vector3.new(2, 2, 2.2),
		bodyCf * CFrame.new(0, torso.Y / 2 + 0.9, golem and -0.3 or -0.5), skin, mat)
	if golem then
		local eye = Color3.fromRGB(120, 220, 255)
		piece(model, "EyeL", Vector3.new(0.4, 0.3, 0.2), head.CFrame * CFrame.new(-0.45, 0.1, -1.0), eye, Enum.Material.Neon)
		piece(model, "EyeR", Vector3.new(0.4, 0.3, 0.2), head.CFrame * CFrame.new(0.45, 0.1, -1.0), eye, Enum.Material.Neon)
		piece(model, "Moss", Vector3.new(3.6, 0.5, 2.4), bodyCf * CFrame.new(0, torso.Y / 2 + 0.1, 0.2), Color3.fromRGB(80, 120, 60), Enum.Material.Grass)
	else
		piece(model, "Nose", Vector3.new(0.6, 0.9, 0.7), head.CFrame * CFrame.new(0, -0.1, -1.2), skin)
		piece(model, "TuskL", Vector3.new(0.25, 0.6, 0.25), head.CFrame * CFrame.new(-0.6, -0.8, -1.0), Color3.fromRGB(235, 228, 205), Enum.Material.SmoothPlastic)
		piece(model, "TuskR", Vector3.new(0.25, 0.6, 0.25), head.CFrame * CFrame.new(0.6, -0.8, -1.0), Color3.fromRGB(235, 228, 205), Enum.Material.SmoothPlastic)
		piece(model, "Club", Vector3.new(1.1, 5, 1.1), bodyCf * CFrame.new(3.0, -0.6, -1.2) * CFrame.Angles(math.rad(-60), 0, 0), Color3.fromRGB(100, 70, 45), Enum.Material.Wood)
	end
	local armW = golem and 1.6 or 1.2
	local rig = {
		{ "Head", "Body", bodyCf * CFrame.new(0, torso.Y / 2, golem and -0.3 or -0.5) },
	}
	for _, sx in ipairs({ -1, 1 }) do
		local lr = sx < 0 and "L" or "R"
		local ax = sx * (torso.X / 2 + armW / 2)
		piece(model, "Arm" .. lr, Vector3.new(armW, torso.Y + 0.8, armW), bodyCf * CFrame.new(ax, -0.6, 0), skin, mat)
		piece(model, "Leg" .. lr, Vector3.new(armW + 0.2, legLen + 0.4, armW + 0.2),
			bodyCf * CFrame.new(sx * torso.X / 4, -torso.Y / 2 - legLen / 2 + 0.2, 0), skin, mat)
		table.insert(rig, { "Arm" .. lr, "Body", bodyCf * CFrame.new(ax, torso.Y / 2 - 0.5, 0) })
		table.insert(rig, { "Leg" .. lr, "Body", bodyCf * CFrame.new(sx * torso.X / 4, -torso.Y / 2 + 0.2, 0) })
	end
	local hum = finishModel(model, root, spec, legLen, rig, {
		EyeL = "Head", EyeR = "Head", Nose = "Head", TuskL = "Head", TuskR = "Head", Club = "ArmR",
	})
	model:SetAttribute("Look", ogre and "ogre" or nil) -- остальных клиент узнаёт по деталям
	model:SetAttribute("Forest", golem or nil) -- движения лесного стража (ForestPose); босс Арены — прежний Creep_Golem
	dress(model, golem and "Creep_ForestGolem" or ogre and "Creep_Ogre" or "Creep_Troll", 1)
	return model, root, hum, head
end

------------------------------------------------------------------
-- Кэмпы
------------------------------------------------------------------
local function facingOf(side)
	return side == 1 and 1 or -1
end

local function heroes()
	local list = {}
	for _, p in ipairs(Players:GetPlayers()) do
		local character = p.Character
		local hum = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if hum and root and hum.Health > 0 then
			table.insert(list, { player = p, root = root, character = character })
		end
	end
	return list
end

-- Метка над кэмпом: уровень и цвет. Стены её закрывают; клиент (CampLabels) показывает только ближайшую к герою
local function buildMarker(camp)
	local old = camp.marker
	if old then
		old:Destroy()
	end
	local lv = CC.levels[camp.level]
	local anchor = Instance.new("Part")
	anchor.Name = "CampMarker"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(1, 1, 1)
	anchor.CFrame = CFrame.new(camp.center + Vector3.new(0, 16, 0))
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(150, 74)
	gui.AlwaysOnTop = false
	gui.LightInfluence = 0 -- ночью надпись не темнеет
	gui.MaxDistance = 80
	local text = Instance.new("TextLabel")
	text.Name = "Level"
	text.Size = UDim2.new(1, 0, 0, 50)
	text.BackgroundTransparency = 1
	text.Text = tostring(camp.level)
	text.TextColor3 = Color3.fromRGB(lv.color[1], lv.color[2], lv.color[3])
	text.TextStrokeTransparency = 0.2
	text.Font = Enum.Font.GothamBlack
	text.TextScaled = true
	text.Parent = gui
	-- Подпись: название и с какого уровня героя идти. Клиент красит метку по своему уровню (SkillsUI).
	local sub = Instance.new("TextLabel")
	sub.Name = "Hint"
	sub.Size = UDim2.new(1, 0, 0, 22)
	sub.Position = UDim2.fromOffset(0, 50)
	sub.BackgroundTransparency = 1
	sub.Text = string.format("%s · герой %d+", lv.name, lv.rec)
	sub.TextColor3 = Color3.new(1, 1, 1)
	sub.TextStrokeTransparency = 0.3
	sub.Font = Enum.Font.GothamBold
	sub.TextScaled = true
	sub.Parent = gui
	gui.Parent = anchor
	anchor:SetAttribute("CampLevel", camp.level)
	anchor:SetAttribute("RecLevel", lv.rec)
	anchor:SetAttribute("CampSide", camp.side)
	anchor:SetAttribute("CampKind", camp.kind) -- подсказка над лагерем при первой встрече (Client/TutorialUI)
	anchor.Parent = folder
	camp.marker = anchor
end

local function setMarkerVisible(camp, on)
	if camp.marker then
		local gui = camp.marker:FindFirstChildOfClass("BillboardGui")
		if gui then
			gui.Enabled = on
		end
	end
end

local function aliveCount(camp)
	local alive = 0
	for _, m in ipairs(camp.members) do
		if creeps[m] then
			alive += 1
		end
	end
	return alive
end

-- Ярость: кабан без напарника, тролль при малом здоровье. Быстрее, чаще, больнее; голова наливается красным.
local function enrage(c, cfg)
	if c.enraged then
		return
	end
	c.enraged = true
	c.model:SetAttribute("Rage", true) -- для CreepLife: ярость видна по движениям
	c.cdMult = cfg.cooldown or 1
	c.dmgRage = cfg.damage or 1
	if cfg.speed then
		c.hum.WalkSpeed = c.spec.speed * cfg.speed
	end
	c.headColor = Color3.fromRGB(150, 25, 20)
	c.head.Color = c.headColor
	if c.model:FindFirstChild("HD") and not c.head:FindFirstChild("RageLight") then
		-- у модели со скелетом голова из деталей невидима: ярость показывает красный свет на морде
		local l = Instance.new("PointLight")
		l.Name = "RageLight"
		l.Color = Color3.fromRGB(255, 50, 30)
		l.Range = 9
		l.Brightness = 4
		l.Shadows = false
		l.Parent = c.head
	end
	if api and api.broadcastHit then
		api.broadcastHit(nil, c.model, c.root.Position, 0, "rage")
	end
	if c.ogre then
		c.ogre:laugh(os.clock(), 1.7)
	end
end

-- Кэмп успокоился и вылечился: ярость проходит
local function calmDown(c)
	if c.enraged then
		c.enraged = false
		c.model:SetAttribute("Rage", nil)
		c.cdMult = nil
		c.dmgRage = nil
		c.hum.WalkSpeed = c.spec.speed
		c.headColor = c.baseHeadColor
		local light = c.head:FindFirstChild("RageLight")
		if light then
			light:Destroy()
		end
		c.head.Color = c.headColor
	end
	c.nextRoar = nil
	c.swings = 0
	if c.ogre then
		c.ogre:reset(os.clock())
	end
end

local ogreFight -- объявлена ниже, у поведения
local function spawnCamp(camp)
	camp.members = {}
	camp.clearedAt = nil
	camp.clearedTurn = nil
	camp.spawnTurn = workspace:GetAttribute("BattleTurn") or 1 -- с какой силой кэмп появился (BotHero передаёт мозгу бота)
	camp.damageBy = {}
	camp.botDealt = {} -- [герой-бот] = урон: золото кэмпа делится и с ботами
	camp.goldSplit = nil
	setMarkerVisible(camp, true)
	-- Кэмпы матереют с ходами матча и крепче, если на стороне двое героев (Config.Creeps.scale,
	-- тот же расчёт в BotBrain.campScale). Вне матча — обычная сила.
	local hpScale, dmgScale = 1, 1
	local S, turn = CC.scale, workspace:GetAttribute("BattleTurn")
	if S and turn then
		local t = math.clamp(turn - S.fromTurn, 0, S.maxTurn - S.fromTurn)
		local extra = math.max(0, (workspace:GetAttribute("SideHeroes" .. camp.side) or 1) - 1)
		hpScale = (1 + S.hp * t) * (1 + S.teamHp * extra)
		dmgScale = (1 + S.dmg * t) * (1 + S.teamDmg * extra)
	end
	for _, entry in ipairs(CC.packs[camp.kind]) do
		local spec = CC[entry[1]]
		local f = facingOf(camp.side)
		local pos = camp.center + Vector3.new(entry[2] * f, 0, entry[3])
		pos = Vector3.new(pos.X, Ground.y(pos.X, pos.Z) + 1, pos.Z) -- с запасом: зверь встаёт на землю, а не в неё
		local model, root, hum, head
		if spec.behavior == "slam" or entry[1] == "Troll" then
			model, root, hum, head = buildGiant(spec, pos)
		else
			model, root, hum, head = buildBeast(spec, pos)
		end
		-- Сила существ по уровню кэмпа
		local lvDef = CC.levels[camp.level]
		hum.MaxHealth = math.floor(spec.hp * (lvDef.hpMult or 1) * hpScale + 0.5)
		hum.Health = hum.MaxHealth
		model.Parent = folder
		root:SetNetworkOwner(nil)
		local c = {
			dmgMult = (lvDef.dmgMult or 1) * dmgScale,
			-- у опасностей кэмпа рост с ходами ограничен: один обвал не убивает с полного здоровья (отчёт dot 109)
			hazardMult = (lvDef.dmgMult or 1) * math.min(dmgScale, CC.hazardGrowthMax),
			model = model,
			root = root,
			hum = hum,
			head = head,
			headColor = head.Color,
			baseHeadColor = head.Color,
			spec = spec,
			camp = camp,
			home = pos,
			target = nil, -- Player
			nextAttack = 0,
			windupUntil = nil,
			stunUntil = 0,
			exposedUntil = 0,
			lastHurt = 0,
			returning = false,
			hitBy = {}, -- [Player] = время последнего удара (защита от двойного попадания)
			hurtBy = {}, -- [Player] = true: кто бил этого моба, делят опыт
		}
		creeps[model] = c
		table.insert(camp.members, model)
		if spec.look == "ogre" then
			c.ogre = ogreFight(c)
		end
		hum.Died:Connect(function()
			creeps[model] = nil
			if c.ogre then
				c.ogre:stop()
			end
			-- кабан, у которого убили напарника, свирепеет
			for _, m in ipairs(camp.members) do
				local o = creeps[m]
				if o and o.spec.avenge and o.hum.Health > 0 then
					enrage(o, o.spec.avenge)
				end
			end
			if c.telegraph then
				c.telegraph:Destroy()
				c.telegraph = nil
			end
			-- Корень замирает на месте, а клиент роняет тело набок и опускает его в землю (CreepLife)
			root.Anchored = true
			model:SetAttribute("WindupAt", nil)
			model:SetAttribute("DieAt", workspace:GetServerTimeNow())
			for _, p in ipairs(model:GetDescendants()) do
				if p:IsA("BasePart") then
					p.Color = Color3.fromRGB(60, 50, 50)
				end
			end
			task.delay(1.5, function()
				model:Destroy()
			end)
			-- Опыт за моба: его доля опыта кэмпа по здоровью, поровну между теми, кто его бил
			if api and api.onCreepKilled then
				local campHp = 0
				for _, e in ipairs(CC.packs[camp.kind]) do
					campHp += CC[e[1]].hp
				end
				local xp = Levels.campXp(camp.level, workspace:GetAttribute("BattleTurn")) * spec.hp / campHp
				task.spawn(api.onCreepKilled, c.hurtBy, xp, root.Position, c.lastHitBy, model)
			end
			if aliveCount(camp) == 0 then
				camp.clearedAt = os.clock()
				camp.clearedTurn = workspace:GetAttribute("BattleTurn")
				setMarkerVisible(camp, false)
				camp.goldSplit = camp.goldSplit or Creeps.goldSplit(camp) -- до раздачи: damageBy после неё пуст
				if api and api.onCampCleared then
					task.spawn(api.onCampCleared, camp)
				end
			end
		end)
	end
end

local clearHazards -- объявлена ниже, у опасностей кэмпа
local function clearCamp(camp)
	if clearHazards then
		clearHazards(camp)
	end
	for _, m in ipairs(camp.members) do
		local c = creeps[m]
		if c and c.ogre then
			c.ogre:stop()
		end
		if c and c.telegraph then
			c.telegraph:Destroy()
		end
		creeps[m] = nil
		m:Destroy()
	end
	camp.members = {}
end

local function ensureCamps()
	if folder then
		return
	end
	folder = Instance.new("Folder")
	folder.Name = "Creeps"
	folder.Parent = workspace
	for side = 1, 2 do
		local f = facingOf(side)
		for _, def in ipairs(CC.camps) do
			local x, z = -f * def.x, def.z
			local camp = {
				side = side,
				kind = def.kind,
				level = def.level,
				center = Vector3.new(x, Ground.y(x, z), z),
				members = {},
				damageBy = {},
				gold = CC.levels[def.level].gold,
				shards = CC.levels[def.level].shards,
			}
			table.insert(camps, camp)
			buildMarker(camp)
			spawnCamp(camp)
		end
	end
end

-- Кэмпы появляются при первом ходе матча (или сразу вне матча) и потом живут по своим правилам
function Creeps.spawnTrainingCamps()
	ensureCamps()
end

-- Новый ход матча. На первом ходу все кэмпы обновляются заново, дальше зачищенный кэмп
-- возвращается, когда прошло respawnTurns ходов.
function Creeps.onTurn(turn)
	ensureCamps()
	for _, camp in ipairs(camps) do
		if turn == 1 then
			clearCamp(camp)
			spawnCamp(camp)
		elseif camp.clearedAt then
			local wait = CC.levels[camp.level].respawnTurns
			if not camp.clearedTurn or turn - camp.clearedTurn >= wait then
				spawnCamp(camp)
			end
		end
	end
end

function Creeps.campList()
	return camps
end

-- Кэмпы одной стороны в порядке Config.Creeps.camps (так их считает бот: Shared/BotBrain)
function Creeps.campsOf(side)
	local list = {}
	for _, camp in ipairs(camps) do
		if camp.side == side then
			table.insert(list, camp)
		end
	end
	return list
end

function Creeps.aliveIn(camp)
	local list = {}
	for _, m in ipairs(camp.members) do
		local c = creeps[m]
		if c and c.hum.Health > 0 then
			table.insert(list, c)
		end
	end
	return list
end

-- Удар героя бота: только урон, без тычка и без погони (существа гоняются лишь за игроками).
-- Опыт бот считает сам, поэтому в hurtBy его нет. Урон копится в camp.botDealt: золото кэмпа делится между
-- ботом и игроками по урону, а не выдаётся каждому целиком (отчёт dot 173).
function Creeps.botHit(model, amount, who)
	local c = creeps[model]
	if not c or c.hum.Health <= 0 then
		return
	end
	c.lastHurt = os.clock() -- тролль не лечится, пока его бьют
	c.camp.botDealt[who] = (c.camp.botDealt[who] or 0) + math.min(amount, c.hum.Health)
	c.hum:TakeDamage(amount)
end

-- Золото кэмпа целыми монетами по урону: { people = монет всем игрокам, bots = { [бот] = монет } }.
-- Делится одним расчётом, поэтому сумма всегда равна золоту кэмпа (отчёт dot 233: 14 раздавались как 4, 4 и 7).
-- finisher — бот, который добивает кэмп сейчас: оставшееся здоровье зверей тоже его урон.
function Creeps.goldSplit(camp, finisher)
	local dealt, people = {}, 0
	for who, d in pairs(camp.botDealt) do
		if not who.gone then -- бота сменил вернувшийся игрок: его монеты иначе не достались бы никому (отчёт dot 242)
			dealt[who] = d
		end
	end
	if finisher then
		dealt[finisher] = dealt[finisher] or 0
		for _, c in ipairs(Creeps.aliveIn(camp)) do
			dealt[finisher] += c.hum.Health
		end
	end
	for p, d in pairs(camp.damageBy) do
		if typeof(p) == "Instance" and p.Parent then
			people += d
		end
	end
	local list = { { who = "people", dealt = people } }
	for who, d in pairs(dealt) do
		table.insert(list, { who = who, dealt = d })
	end
	local split = { people = 0, bots = {} }
	for _, r in ipairs(Rewards.byDamage(camp.gold or CC.levels[camp.level].gold, list)) do
		if r.who == "people" then
			split.people = r.got
		else
			split.bots[r.who] = r.got
		end
	end
	return split
end

-- Кэмп сейчас бьёт игрок: кто-то из зверей гонится за ним
function Creeps.playerFights(camp)
	for _, m in ipairs(camp.members) do
		local c = creeps[m]
		if c and c.hum.Health > 0 and typeof(c.target) == "Instance" and (camp.damageBy[c.target] or 0) > 0 then
			return true
		end
	end
	return false
end

local function leaderAlive(camp)
	for _, m in ipairs(camp.members) do
		local c = creeps[m]
		if c and c.spec.leader then
			return true
		end
	end
	return false
end

-- Корень заметно ниже, чем должен стоять над землёй: поднимаем. Во время толчка и разбега не вмешиваемся.
local SUNK = 1.2
local footParams = RaycastParams.new()
footParams.FilterType = Enum.RaycastFilterType.Include
footParams.IgnoreWater = true
local footAt = -math.huge
local function liftSunk(c, now)
	if c.dashUntil or now < (c.liftAt or 0) then
		return
	end
	c.liftAt = now + (c.target and 0.2 or 1)
	if now - footAt > 5 then
		footAt = now
		local world = workspace:FindFirstChild("World")
		footParams.FilterDescendantsInstances = { workspace.Terrain, world and world:FindFirstChild("Roads") }
	end
	local pos = c.root.Position
	-- сначала от самого корня (под мостом настил над головой — не земля), и только если земли ниже нет — сверху
	local hit = workspace:Raycast(pos + Vector3.new(0, 1, 0), Vector3.new(0, -13, 0), footParams)
		or workspace:Raycast(pos + Vector3.new(0, 14, 0), Vector3.new(0, -14, 0), footParams)
	if not hit then
		return
	end
	local stand = hit.Position.Y + c.hum.HipHeight + c.root.Size.Y / 2
	if pos.Y < stand - SUNK then
		local v = c.root.AssemblyLinearVelocity
		c.root.AssemblyLinearVelocity = Vector3.new(v.X, 0, v.Z)
		c.root.CFrame += Vector3.new(0, stand + 0.1 - pos.Y, 0)
	end
end

local function push(c, velocity, duration)
	local att = Instance.new("Attachment")
	att.Parent = c.root
	local lv = Instance.new("LinearVelocity")
	lv.Attachment0 = att
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.MaxForce = 1e6
	lv.VectorVelocity = velocity
	lv.Parent = c.root
	task.delay(duration, function()
		lv:Destroy()
		att:Destroy()
	end)
	return lv
end

-- Метки для анимаций на клиенте (CreepLife.client.lua). Время — серверное (workspace:GetServerTimeNow()),
-- оно одинаково на клиенте. На бой метки не влияют.
--   Move + WindupAt + WindupLen — начался замах (melee, charge, slam, sweep, throw, roar);
--   StrikeAt — удар; HurtAt — существо ранили; StunUntil — оглушено; DashUntil — разбег кабана;
--   ExposedUntil — голем раскрылся после удара о землю; Rage — ярость; DieAt — погибло.
local function signal(c, name, value)
	c.model:SetAttribute(name, value)
end

local function windupSignal(c, move, len)
	signal(c, "Move", move)
	signal(c, "WindupLen", len)
	signal(c, "WindupAt", workspace:GetServerTimeNow())
end

local function clearTelegraph(c)
	signal(c, "WindupAt", nil)
	if c.telegraph then
		c.telegraph:Destroy()
		c.telegraph = nil
	end
	c.special = nil
	c.head.Color = c.headColor
	if c.windupMark then
		c.windupMark:Destroy()
		c.windupMark = nil
	end
end

-- Удар героя по существу. dir — направление удара по земле (единичный Vector3).
-- opts: { skill = true — навык (без защиты от частых попаданий), taunt = Model — агрится на призванного,
--         noKnock = true — без тычка }. Возвращает нанесённый урон (0 — не попал).
function Creeps.damage(model, amount, attacker, dir, knockKind, sprint, opts)
	opts = opts or {}
	local c = creeps[model]
	if not c or c.hum.Health <= 0 then
		return 0
	end
	-- Пока идёт матч, кэмпы принадлежат матчу: бьют только его участники. Вне матча это тренировочные
	-- цели для всех. Иначе игрок из лобби мог бы забрать чужое золото и опыт (отчёт тестера 28).
	if workspace:GetAttribute("BattleTurn") and not (typeof(attacker) == "Instance" and attacker:GetAttribute("MatchSide")) then
		return 0
	end
	local now = os.clock()
	if not opts.skill then
		if not Combat.canHitAgain(c.hitBy[attacker], now) then
			return 0
		end
		c.hitBy[attacker] = now
	end
	local note = nil -- как подписать цифру урона у героя
	if now < c.exposedUntil then
		amount *= CC.levels[c.camp.level].exposedMult or c.spec.exposedMult or 1 -- голем открыт после удара о землю
		note = c.spec.stoneSkin and "exposed" or nil
	elseif c.spec.stoneSkin then
		amount *= c.spec.stoneSkin -- каменная кожа: бейте, когда голем раскрылся после удара о землю
		note = "stone"
	end
	-- Урон по кэмпу копится по игрокам: золото за зачистку делится по доле урона
	local dealt = math.min(amount, c.hum.Health)
	c.camp.damageBy[attacker] = (c.camp.damageBy[attacker] or 0) + dealt
	c.hurtBy[attacker] = true
	c.lastHurt = now
	c.lastHitBy = attacker
	c.hum:TakeDamage(amount)
	signal(c, "HurtAt", workspace:GetServerTimeNow())
	if c.ogre then
		c.ogre:struck(now, attacker)
	end
	-- Будит весь кэмп, цель — тот, кто ударил (или призванный скелет, который бьёт за героя)
	local aggro = opts.taunt or attacker
	for _, m in ipairs(c.camp.members) do
		local other = creeps[m]
		if other and not other.target then
			other.target = aggro
		end
	end
	c.target = aggro -- скелет Повелителя мёртвых перетягивает существо на себя

	c.returning = false
	if opts.noKnock then
		return dealt, note
	end

	-- Тычок: на короткое время скорость задаёт сила удара, а не ноги существа. Разбег кабана не сбивается.
	local side, up = Combat.knockSpeed(knockKind, sprint, c.spec.weight, false)
	side *= opts.knockMult or 1
	-- Голема и тролля в замахе не сбить: от их удара надо уходить, а не перебивать его
	if (side > 0 or up > 0) and not c.dashUntil and not (c.spec.poise and c.windupUntil) and not (c.ogre and c.ogre:busy()) then
		c.stunUntil = math.max(c.stunUntil, now + Config.Hero.knock.duration)
		signal(c, "StunUntil", workspace:GetServerTimeNow() + Config.Hero.knock.duration)
		c.windupUntil = nil
		clearTelegraph(c)
		push(c, dir * side + Vector3.new(0, up, 0), Config.Hero.knock.duration)
	end
	return dealt, note
end

-- Для навыков: живые существа в круге, данные существа, оглушение и замедление
function Creeps.inRadius(position, radius)
	local list = {}
	for model, c in pairs(creeps) do
		if c.hum.Health > 0 then
			local d = c.root.Position - position
			if Vector3.new(d.X, 0, d.Z).Magnitude <= radius + 1.5 then
				table.insert(list, model)
			end
		end
	end
	return list
end

function Creeps.get(model)
	return creeps[model]
end

function Creeps.stun(model, seconds)
	local c = creeps[model]
	if c then
		c.stunUntil = math.max(c.stunUntil, os.clock() + seconds)
		signal(c, "StunUntil", workspace:GetServerTimeNow() + seconds)
		if c.ogre then
			c.ogre:stop() -- оглушили — выпустил того, кого держал
		end
		c.windupUntil = nil
		clearTelegraph(c)
		c.hum:MoveTo(c.root.Position)
	end
end

function Creeps.slow(model, mult, seconds)
	local c = creeps[model]
	if c then
		c.hum.WalkSpeed = c.spec.speed * mult
		local token = {}
		c.slowToken = token
		task.delay(seconds, function()
			if c.slowToken == token and c.hum.Parent then
				c.hum.WalkSpeed = c.spec.speed
			end
		end)
	end
end

------------------------------------------------------------------
-- Поведение
------------------------------------------------------------------
-- radius — настоящий радиус удара у круглой метки (атрибут Radius для клиентских эффектов): на склоне сама
-- деталь шире него. Ставится до появления детали в мире, иначе клиент успеет прочесть пустой.
local function telegraphPart(size, cf, shape, windup, radius)
	local p = Instance.new("Part")
	p.Name = "Telegraph"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Color = Color3.fromRGB(230, 50, 40)
	p.Transparency = 0.45
	if shape then
		p.Shape = shape
	end
	p.Size = size
	p.CFrame = cf
	if shape == Enum.PartType.Cylinder then
		p:SetAttribute("Radius", radius or size.Y / 2)
	end
	p.Parent = folder
	-- Внутри метки растёт яркая заливка: когда она заполнит метку целиком, придёт удар.
	-- Так видно не только где, но и когда, даже если край метки прячется под крупным существом.
	if windup and windup > 0 then
		local fill = p:Clone()
		fill.Name = "Fill"
		fill.Transparency = 0.15
		fill.Color = Color3.fromRGB(255, 90, 60)
		local full = size + Vector3.new(0.02, 0, 0)
		if shape == Enum.PartType.Cylinder then
			fill.Size = Vector3.new(full.X, 0.4, 0.4)
		else
			fill.Size = Vector3.new(full.X, size.Y + 0.02, 0.4)
		end
		fill.CFrame = cf
		fill.Parent = p
		TweenService:Create(fill, TweenInfo.new(windup, Enum.EasingStyle.Linear), {
			Size = shape == Enum.PartType.Cylinder and full or Vector3.new(full.X, size.Y + 0.02, size.Z),
		}):Play()
	end
	return p
end

-- Замах: всё существо обводится красным контуром, видным сквозь стены и с любой камеры.
-- Метка на земле у крупных существ прячется под их телом, контур — главный сигнал «уходи».
local function markWindup(c)
	c.head.Color = Color3.fromRGB(200, 60, 50)
	if not c.windupMark then
		local h = Instance.new("Highlight")
		h.Name = "Windup"
		h.FillColor = Color3.fromRGB(255, 40, 30)
		h.FillTransparency = 0.55
		h.OutlineColor = Color3.fromRGB(255, 60, 40)
		h.OutlineTransparency = 0
		h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		h.Parent = c.model
		c.windupMark = h
	end
end

-- Цель существа: игрок (герой) или призванный скелет (Model с Humanoid)
local function targetParts(target)
	if typeof(target) ~= "Instance" then
		return nil, nil
	end
	local model = target:IsA("Player") and target.Character or target
	local hum = model and model:FindFirstChildOfClass("Humanoid")
	local root = model and model:FindFirstChild("HumanoidRootPart")
	if hum and root and hum.Health > 0 and model.Parent then
		return root, hum
	end
	return nil, nil
end

local function hitHero(c, target, damage, extra)
	extra = extra or {}
	-- кэмпы высокого уровня бьют больнее; у луж, сфер и обвала свой множитель (extra.mult)
	damage = math.max(1, math.floor(damage * (extra.mult or (c.dmgMult or 1) * (c.dmgRage or 1)) + 0.5))
	if typeof(target) == "Instance" and not target:IsA("Player") then
		-- скелет героя: просто урон
		local _, hum = targetParts(target)
		if hum then
			hum:TakeDamage(damage)
		end
		return
	end
	-- дымовая шашка Лиходея: в дыму существа промахиваются
	if api.missChance and math.random() < api.missChance(target) then
		api.broadcastHit(nil, target.Character, c.root.Position, 0, "dodge")
		return
	end
	local knock = extra.knock or c.spec.knock
	local result = api.damageHero(target, damage, c.model, extra.from or c.root.Position, { -- from: откуда пришёл удар, туда и отбросит
		kind = (knock == "strong" or knock == "huge") and "heavy" or "light",
		knock = knock,
		stun = extra.stun,
	})
	return result == "hit" or result == "blocked"
end

-- Бой огра (Server/OgreFight): чем он в лагере отличается от Арены
function ogreFight(c)
	return OgreFight.new({
		model = c.model, root = c.root, hum = c.hum,
		hit = function(h, mult, extra)
			return hitHero(c, h.player, c.spec.damage * mult, extra)
		end,
		mark = function(at, radius, windup)
			local y = Ground.y(at.X, at.Z) + 0.15
			c.telegraph = telegraphPart(Vector3.new(0.2, radius * 2, radius * 2),
				CFrame.new(at.X, y, at.Z) * CFrame.Angles(0, 0, math.rad(90)), Enum.PartType.Cylinder, windup)
		end,
		take = function()
			local circle = c.telegraph
			c.telegraph = nil
			return circle
		end,
		unmark = function()
			clearTelegraph(c)
		end,
		warn = function(on)
			if on then
				markWindup(c)
			elseif c.windupMark then
				c.windupMark:Destroy()
				c.windupMark = nil
				c.head.Color = c.headColor
			end
		end,
		onGround = function(root)
			return Geo.onFloor(root.Position)
		end,
		say = function(at, label)
			api.broadcastHit(nil, c.model, at, 0, label)
		end,
		rage = function()
			return c.cdMult or 1
		end,
	}, os.clock())
end

-- Сколько кабан пробежит рывком в сторону dir: до склона горы, обрыва, воды, стены или дерева. Раньше он летел
-- по прямой сквозь гору, если герой стоял на ней (замечание ilias 22.12).
local function dashRun(c, dir)
	local pos = c.root.Position
	local run = Geo.dashRun(pos.X, pos.Z, dir.X, dir.Z, c.spec.dashSpeed * c.spec.dashTime)
	-- стены и деревья: короткими отрезками вдоль земли, чтобы луч не упирался в сам склон
	local lift = math.clamp(pos.Y - Ground.y(pos.X, pos.Z), 1, 5)
	local from, done = pos, 0
	while done < run do
		local step = math.min(6, run - done)
		local x, z = from.X + dir.X * step, from.Z + dir.Z * step
		local to = Vector3.new(x, Ground.y(x, z) + lift, z)
		if not Sight.clear(from, to, { c.model }, nil, true) then
			local stop = Sight.reach(from, to, { c.model }, nil, 2)
			return done + Vector3.new(stop.X - from.X, 0, stop.Z - from.Z).Magnitude
		end
		from, done = to, done + step
	end
	return run
end

-- Скорость рывка: вперёд и вдоль земли, чтобы кабан бежал по склону, а не сквозь него
local function dashVelocity(c)
	local pos, dir, speed = c.root.Position, c.dashDir, c.dashPace
	local up = -math.huge
	for _, t in ipairs({ 0.05, 0.1 }) do
		local y = Ground.y(pos.X + dir.X * speed * t, pos.Z + dir.Z * speed * t) + c.dashLift
		up = math.max(up, (y - pos.Y) / t)
	end
	return dir * speed + Vector3.new(0, math.clamp(up, -40, 60), 0)
end

local SWEEP_BACK = 1.5 -- размах тролля достаёт и чуть позади его корня

-- Начало атаки: замах и подсказка, куда придёт удар
local function startAttack(c, now, targetRoot)
	local spec = c.spec
	local pos = c.root.Position
	c.windupUntil = now + spec.windup
	c.nextAttack = now + spec.cooldown * (c.cdMult or 1)
	c.hum:MoveTo(pos)
	markWindup(c)
	local ground = Ground.y(pos.X, pos.Z) + 0.15
	c.strikePos = pos -- удар придёт туда, где нарисована метка, даже если существо потом сдвинули (отчёт dot 118)
	c.biteTarget = c.target
	c.swings = (c.swings or 0) + 1
	if spec.sweep and c.swings % spec.sweep.every == 0 then
		-- размах дубиной: широкая полоса перед собой (красный прямоугольник 2R×R), долгий замах — уйти за спину
		local S = spec.sweep
		local d = targetRoot.Position - pos
		d = Vector3.new(d.X, 0, d.Z)
		c.sweepDir = d.Magnitude > 0.1 and d.Unit or c.root.CFrame.LookVector
		c.special = "sweep"
		c.windupUntil = now + S.windup
		-- метка захватывает и SWEEP_BACK за корнем: прижаться вплотную не спасает, и это видно
		local mid = Vector3.new(pos.X, ground, pos.Z) + c.sweepDir * ((S.radius - SWEEP_BACK) / 2)
		c.telegraph = telegraphPart(Vector3.new(S.radius * 2, 0.2, S.radius + SWEEP_BACK), CFrame.lookAt(mid, mid + c.sweepDir), nil, S.windup)
		c.root.CFrame = CFrame.lookAt(pos, pos + c.sweepDir)
		windupSignal(c, "sweep", S.windup)
		return
	end
	windupSignal(c, spec.behavior or "melee", spec.windup)
	if spec.behavior == "charge" then
		-- Направление разбега выбрано сейчас и больше не меняется: от него можно уйти шагом в сторону
		local d = targetRoot.Position - pos
		d = Vector3.new(d.X, 0, d.Z)
		c.dashDir = d.Magnitude > 0.1 and d.Unit or c.root.CFrame.LookVector
		c.dashRun = dashRun(c, c.dashDir)
		c.dashLift = math.clamp(pos.Y - Ground.y(pos.X, pos.Z), 1, 5) -- корень над землёй
		-- путь короче полного — впереди склон или стена: удар не достаёт за препятствие (отчёт dot 126)
		local blocked = c.dashRun < spec.dashSpeed * spec.dashTime - 0.1
		local len = c.dashRun + (blocked and 1 or Combat.DASH_NOSE)
		c.dashFrom, c.dashLen, c.dashDone = pos, len, 0
		-- полоса наклонена по склону: от начала до конца разбега
		local a = Vector3.new(pos.X, ground, pos.Z)
		local b = a + c.dashDir * len
		b = Vector3.new(b.X, Ground.y(b.X, b.Z) + 0.15, b.Z)
		-- бугор посреди пути не прячет полосу
		local bump = 0
		for k = 1, 7 do
			local p = a:Lerp(b, k / 8)
			bump = math.max(bump, Ground.y(p.X, p.Z) + 0.15 - p.Y)
		end
		bump = Vector3.new(0, math.min(bump, 2), 0)
		a, b = a + bump, b + bump
		c.telegraph = telegraphPart(Vector3.new(Combat.DASH_WIDTH, 0.2, (b - a).Magnitude),
			CFrame.lookAt((a + b) / 2, b), nil, spec.windup)
		c.root.CFrame = CFrame.lookAt(pos, pos + c.dashDir)
	elseif spec.behavior == "slam" then
		local r = spec.radius
		c.telegraph = telegraphPart(Vector3.new(0.2, r * 2, r * 2),
			CFrame.new(pos.X, ground, pos.Z) * CFrame.Angles(0, 0, math.rad(90)), Enum.PartType.Cylinder, spec.windup)
	end
end

-- Удар по кругу: задет тот, кто стоял в нём и в миг удара, и чуть позже, когда до сервера дошли шаги, сделанные
-- на экране игрока до удара (Config.Creeps.late). Кто вбежал в круг после удара, тот цел.
local function inCircle(root, center, radius)
	local d = root.Position - center
	return Vector3.new(d.X, 0, d.Z).Magnitude <= radius and Geo.onFloor(root.Position)
end

local function strikeCircle(c, now, list, center, radius, damage, extra)
	c.late = c.late or {}
	for _, h in ipairs(list) do
		if inCircle(h.root, center, radius) then
			local wait = math.min(CC.lateMax, CC.late + h.player:GetNetworkPing())
			table.insert(c.late, { at = now + wait, player = h.player, root = h.root, center = center, radius = radius, damage = damage, extra = extra })
		end
	end
end

local function landLate(c, now, list)
	for i = #c.late, 1, -1 do
		local s = c.late[i]
		if now >= s.at then
			table.remove(c.late, i)
			for _, h in ipairs(list) do
				-- тот же корень: погибший и возродившийся за это время не в счёт
				if h.player == s.player and h.root == s.root and inCircle(h.root, s.center, s.radius) then
					hitHero(c, h.player, s.damage, s.extra)
				end
			end
		end
	end
end

-- Конец замаха: удар
local function finishAttack(c, now, list)
	local spec = c.spec
	local pos = c.root.Position
	local special = c.special
	-- Полоса разбега видна, пока удар ещё считается: на DASH_SEEN дольше самого бега (отчёты dot 121 и 499), убирает
	-- её конец разбега в think, срок в Debris — на случай, если кабан до него не дожил. Имя другое,
	-- чтобы клиентские эффекты не приняли её за новую метку замаха.
	if spec.behavior == "charge" and not special and c.telegraph then
		local lane = c.telegraph:Clone()
		lane:ClearAllChildren()
		lane.Name = "DashLane"
		lane.Transparency = 0.7
		lane.Parent = folder
		c.lane = lane
		Debris:AddItem(lane, math.max(0.1, c.dashRun / spec.dashSpeed) + Combat.DASH_SEEN + 0.2)
	end
	local strikePos = c.strikePos or pos -- центр метки размаха, удара о землю и рёва
	clearTelegraph(c)
	signal(c, "StrikeAt", workspace:GetServerTimeNow())
	if special == "sweep" then
		local S = spec.sweep
		for _, h in ipairs(list) do
			local d = h.root.Position - strikePos
			d = Vector3.new(d.X, 0, d.Z)
			-- попадание ровно по метке: прямоугольник перед троллем (и вплотную к нему)
			local ahead = d:Dot(c.sweepDir)
			local side = math.abs(d.X * c.sweepDir.Z - d.Z * c.sweepDir.X)
			if ahead >= -SWEEP_BACK and ahead <= S.radius and side <= S.radius and Geo.onFloor(h.root.Position) then
				hitHero(c, h.player, spec.damage * S.mult, { knock = "strong" })
			end
		end
		api.broadcastHit(nil, c.model, strikePos, 0, "slam")
		return
	elseif special == "throw" then
		local T = spec.throw
		strikeCircle(c, now, list, c.throwPos, T.radius, T.damage, { knock = "medium" })
		api.broadcastHit(nil, c.model, c.throwPos, 0, "slam")
		return
	elseif special == "roar" then
		local R = CC.levels[c.camp.level].roar
		for _, h in ipairs(list) do
			local d = h.root.Position - strikePos
			if Vector3.new(d.X, 0, d.Z).Magnitude <= R.radius and Geo.onFloor(h.root.Position) then
				hitHero(c, h.player, R.damage, { knock = "weak", stun = R.stun })
			end
		end
		-- стая подлечивается от рёва
		for _, m in ipairs(c.camp.members) do
			local o = creeps[m]
			if o and o ~= c and o.hum.Health > 0 then
				o.hum.Health = math.min(o.hum.MaxHealth, o.hum.Health + o.hum.MaxHealth * R.healPack)
			end
		end
		api.broadcastHit(nil, c.model, strikePos, 0, "roar")
		return
	end
	if spec.behavior == "charge" then
		-- упёрся в склон раньше — рывок короче: кабан врезается и сразу оглушён
		local time = math.max(0.1, c.dashRun / spec.dashSpeed)
		c.dashPace = c.dashRun / time -- совсем короткий рывок медленнее, но не дальше склона
		c.dashUntil = now + time
		c.dashHit = {}
		c.dashNow, c.dashSeen = 0, { { t = now, done = 0 } }
		if c.dashRun >= 1 then
			c.dashPush = push(c, dashVelocity(c), time)
		end
		signal(c, "DashUntil", workspace:GetServerTimeNow() + time)
	elseif spec.behavior == "slam" then
		strikeCircle(c, now, list, strikePos, spec.radius, spec.damage)
		c.exposedUntil = now + spec.exposed -- после удара голем открыт
		signal(c, "ExposedUntil", workspace:GetServerTimeNow() + spec.exposed)
		api.broadcastHit(nil, c.model, strikePos, 0, "slam")
		if spec.stoneSkin then
			-- раскрылся: светится золотым, пока по нему проходит двойной урон
			local h = Instance.new("Highlight")
			h.Name = "Exposed"
			h.FillColor = Color3.fromRGB(255, 200, 60)
			h.FillTransparency = 0.45
			h.OutlineColor = Color3.fromRGB(255, 240, 150)
			h.Parent = c.model
			Debris:AddItem(h, spec.exposed)
			task.delay(0.35, function()
				if creeps[c.model] == c and c.hum.Health > 0 then -- лагерь могли сбросить
					api.broadcastHit(nil, c.model, c.root.Position + Vector3.new(0, 3, 0), 0, "opened")
				end
			end)
		end
	else
		-- Укус достаётся тому, на кого замахивались: удар напарника в этот миг не переводит его на другого
		-- игрока. Призванный скелет перетягивает удар и в замахе.
		local target = c.target
		if typeof(target) == "Instance" and target:IsA("Player") and c.biteTarget then
			target = c.biteTarget
		end
		local targetRoot = targetParts(target)
		if targetRoot and (targetRoot.Position - pos).Magnitude <= spec.range + 1.5 then
			local mult = (not spec.leader and leaderAlive(c.camp)) and CC.howlMult or 1 -- вой вожака
			hitHero(c, target, math.max(1, math.floor(spec.damage * mult + 0.5)))
		end
	end
end

-- Огр ближе этого к герою не подходит: пузом его не толкает
local OGRE_ROOM = 5
-- Приёмы по площади достают героев и призванного скелета, за которым огр гонится
local function inReach(list, target, targetRoot)
	if typeof(target) == "Instance" and target:IsA("Player") then
		return list
	end
	local all = table.clone(list)
	table.insert(all, { player = target, root = targetRoot })
	return all
end

local function think(c, now, list)
	if c.hum.Health <= 0 then
		return
	end
	-- Зверь провалился под землю: возвращаем домой, пока он не улетел за предел мира.
	-- Если его детали уже уничтожены, считаем погибшим, иначе кэмп нельзя зачистить.
	if not c.root.Parent then
		c.hum.Health = 0
		return
	end
	if c.root.Position.Y < c.home.Y - 25 then
		c.target = nil
		c.returning = false
		c.windupUntil = nil
		c.dashUntil = nil
		c.trail = nil
		clearTelegraph(c)
		c.root.AssemblyLinearVelocity = Vector3.zero
		c.model:PivotTo(CFrame.new(c.home + Vector3.new(0, 2, 0)) * c.root.CFrame.Rotation)
		return
	end
	liftSunk(c, now)
	if c.late then
		landLate(c, now, list)
	end
	local spec = c.spec
	local camp = c.camp
	local pos = c.root.Position
	if spec.behavior == "charge" then
		c.trail = c.trail or {}
		table.insert(c.trail, { t = now, pos = pos })
		if #c.trail > 6 then
			table.remove(c.trail, 1)
		end
	end

	-- Разбег кабана: кого задел — того отбросило; после разбега кабан оглушён
	if c.dashUntil then
		local dir = c.dashDir
		c.dashNow = math.max(c.dashNow, (pos - c.dashFrom):Dot(dir))
		local done = math.max(c.dashDone, Combat.dashSeen(c.dashSeen, now, c.dashNow))
		for _, h in ipairs(list) do
			local d = h.root.Position - c.dashFrom
			if not c.dashHit[h.player]
				and Combat.inDash(d.X, d.Z, h.root.Position.Y - pos.Y, dir.X, dir.Z, c.dashDone, done, c.dashLen)
				and Sight.clear(pos, h.root.Position, { c.model, h.character }, nil) then
				c.dashHit[h.player] = true
				-- отбрасывает ровно по ходу разбега, где бы на полосе герой ни стоял
				hitHero(c, h.player, spec.damage, { from = h.root.Position - dir * 6 })
			end
		end
		c.dashDone = done
		if c.dashPush and c.dashPush.Parent then
			c.dashPush.VectorVelocity = dashVelocity(c)
		end
		if now >= c.dashUntil then
			c.dashPush = nil
			c.root.AssemblyLinearVelocity = Vector3.zero -- встал: разгон не подбрасывает его на склоне
		end
		if now >= c.dashUntil + Combat.DASH_SEEN then
			c.dashUntil = nil
			if c.lane then
				c.lane:Destroy()
				c.lane = nil
			end
			c.stunUntil = now + spec.stun
			signal(c, "StunUntil", workspace:GetServerTimeNow() + spec.stun)
			api.broadcastHit(nil, c.model, pos, 0, "stun")
		end
		return
	end

	-- Тролль лечится, если его давно не били
	if spec.regen and now - c.lastHurt >= spec.regenDelay and c.hum.Health < c.hum.MaxHealth then
		c.hum.Health = math.min(c.hum.MaxHealth, c.hum.Health + c.hum.MaxHealth * spec.regen * 0.1)
	end

	if now < c.stunUntil then
		return
	end
	-- Голем раскрылся после удара о землю: опирается на кулаки, не идёт и не бьёт
	if now < c.exposedUntil then
		c.hum:MoveTo(pos)
		return
	end

	-- Проснуться: герой подошёл к кэмпу
	if not c.target and not c.returning then
		for _, h in ipairs(list) do
			if (h.root.Position - camp.center).Magnitude <= CC.aggro then
				c.target = h.player
				break
			end
		end
	end

	local targetRoot = nil
	if c.target then
		local hum
		targetRoot, hum = targetParts(c.target)
		if not hum or not targetRoot
			or (targetRoot.Position - camp.center).Magnitude > CC.leash
			or (pos - camp.center).Magnitude > CC.leash then
			-- Призванный скелет пропал: существо не уходит домой, а ищет героя рядом с кэмпом
			local wasSummon = typeof(c.target) == "Instance" and not c.target:IsA("Player")
			c.target = nil
			targetRoot = nil
			c.returning = not wasSummon or (pos - camp.center).Magnitude > CC.leash
			c.windupUntil = nil
			if c.ogre then
				c.ogre:stop()
			end
			clearTelegraph(c)
		end
	end

	if c.returning then
		c.hum:MoveTo(c.home)
		local back = pos - c.home
		if Vector3.new(back.X, 0, back.Z).Magnitude < 3 then -- по земле: гигант выше точки дома тоже дома
			c.returning = false
			c.hum.Health = c.hum.MaxHealth -- бросили погоню — вылечились
			calmDown(c)
			-- Весь кэмп успокоился: старый урон не считается, делёж наград начинается заново
			local calm = true
			for _, m in ipairs(camp.members) do
				local o = creeps[m]
				if o and (o.target or o.returning) then
					calm = false
				end
			end
			if calm then
				camp.damageBy = {}
				camp.botDealt = {}
				camp.heals = (camp.heals or 0) + 1 -- мозг бота узнаёт, что его урон зажил
				for _, m in ipairs(camp.members) do
					local o = creeps[m]
					if o then
						o.hurtBy = {}
						o.hitBy, o.lastHitBy = {}, nil -- и ссылки на ушедших игроков не держим до гибели зверя
					end
				end
			end
		end
		return
	end

	if not targetRoot then
		local away = pos - c.home
		if Vector3.new(away.X, 0, away.Z).Magnitude > 6 then
			c.returning = true -- цели нет, а существо далеко от дома
		end
		return
	end

	if c.windupUntil then
		if now >= c.windupUntil then
			c.windupUntil = nil
			finishAttack(c, now, list)
		end
		return
	end

	local dist = (targetRoot.Position - pos).Magnitude
	local ground = Ground.y(pos.X, pos.Z) + 0.15

	-- Тролль при малом здоровье свирепеет
	if spec.enrage and not c.enraged and not (c.ogre and c.ogre:busy()) and c.hum.Health < c.hum.MaxHealth * spec.enrage.below then
		enrage(c, spec.enrage)
	end

	-- Рёв тролля логова: большой круг, оглушает и лечит стаю
	local R = CC.levels[camp.level] and CC.levels[camp.level].roar
	if R and spec.regen and not (c.ogre and (c.ogre:busy() or c.ogre:throwing())) then
		c.nextRoar = c.nextRoar or (now + R.first)
		if now >= c.nextRoar then
			c.nextRoar = now + R.every
			c.special = nil
			c.hum:MoveTo(pos)
			markWindup(c)
			c.telegraph = telegraphPart(Vector3.new(0.2, R.radius * 2, R.radius * 2),
				CFrame.new(pos.X, ground, pos.Z) * CFrame.Angles(0, 0, math.rad(90)), Enum.PartType.Cylinder, R.windup)
			c.telegraph.Transparency = 0.65
			c.special = "roar"
			c.strikePos = pos
			c.windupUntil = now + R.windup
			windupSignal(c, "roar", R.windup)
			if c.ogre then
				c.ogre:laugh(now, R.windup) -- хохочет на весь лагерь
			end
			c.nextAttack = math.max(c.nextAttack, c.windupUntil + 0.6)
			return
		end
	end

	if c.ogre then
		if not c.ogre:step(now, inReach(list, c.target, targetRoot), { player = c.target, root = targetRoot }) then
			local gap = Vector3.new(targetRoot.Position.X - pos.X, 0, targetRoot.Position.Z - pos.Z).Magnitude
			c.hum:MoveTo(gap > OGRE_ROOM and targetRoot.Position or pos)
		end
		return
	end

	-- Голем: кто держится на расстоянии, в того летит валун
	local T = spec.throw
	if T and dist > T.range and now >= (c.nextThrow or 0) then
		c.nextThrow = now + T.cooldown
		local tp = targetRoot.Position
		c.throwPos = Vector3.new(tp.X, 0, tp.Z)
		c.hum:MoveTo(pos)
		markWindup(c)
		local gy = Ground.y(tp.X, tp.Z) + 0.15
		c.telegraph = telegraphPart(Vector3.new(0.2, T.radius * 2, T.radius * 2),
			CFrame.new(tp.X, gy, tp.Z) * CFrame.Angles(0, 0, math.rad(90)), Enum.PartType.Cylinder, T.windup)
		c.special = "throw"
		c.windupUntil = now + T.windup
		signal(c, "ThrowAt", Vector3.new(tp.X, gy, tp.Z)) -- у каждого броска свой круг: двое могут бросать разом
		windupSignal(c, "throw", T.windup)
		c.root.CFrame = CFrame.lookAt(pos, Vector3.new(tp.X, pos.Y, tp.Z))
		return
	end

	local reach = spec.range
	-- Между кабаном и героем склон или стена: рывок не достанет. Сначала обходит шагом, а если за 3 с не вышло —
	-- бросается как есть, врезается и оглушён.
	if spec.behavior == "charge" and dist <= reach and dist > 8 and now >= c.nextAttack then
		local d = Vector3.new(targetRoot.Position.X - pos.X, 0, targetRoot.Position.Z - pos.Z)
		if d.Magnitude > 1 and dashRun(c, d.Unit) + Combat.DASH_NOSE < d.Magnitude then
			c.blockedAt = c.blockedAt or now
			if now - c.blockedAt < 3 then
				c.hum:MoveTo(targetRoot.Position)
				return
			end
		end
	end
	if dist <= reach and now >= c.nextAttack then
		c.blockedAt = nil
		startAttack(c, now, targetRoot)
	elseif spec.behavior == "charge" and dist <= reach then
		c.hum:MoveTo(pos) -- кабан ждёт разбега, а не бодается вплотную
	else
		c.hum:MoveTo(targetRoot.Position)
	end
end


------------------------------------------------------------------
-- Опасности кэмпа (просьба ilias 21.12: механики креативнее, ошибка может убить и на своём уровне).
-- Не привязаны к удару одного существа, работают, пока кэмп в бою (кто-то из стаи гонится за героем).
-- Config.Creeps.levels[n].hazards:
--   void — под героями проступает метка, потом лужа тьмы: стоять в ней больно, пока не рассосётся;
--   orbs — сферы кружат вокруг центра кэмпа и ходят от края к центру: задели — урон и отброс;
--   safe — по всему кэмпу метка обвала, безопасны только несколько зелёных кругов: найдите их.
------------------------------------------------------------------
local hazardFolder = nil
local function hazardPart(name, size, cf, color, transparency, shape, radius)
	if not hazardFolder or not hazardFolder.Parent then
		hazardFolder = Instance.new("Folder")
		hazardFolder.Name = "CampHazards"
		hazardFolder.Parent = workspace
	end
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Transparency = transparency or 0.4
	if shape then
		p.Shape = shape
	end
	p.Size = size
	p.CFrame = cf
	if radius then
		p:SetAttribute("Radius", radius)
	end
	p.Parent = hazardFolder
	return p
end

local VOID = Color3.fromRGB(120, 40, 200)
local ORB = Color3.fromRGB(255, 120, 40)
local SAFE = Color3.fromRGB(80, 230, 110)

local function disc(x, z, r, color, transparency, windup)
	-- круг лежит по склону: на ровном месте он плоский, на холме край не уходит под землю
	local h, sx, sz, bump = Geo.groundTilt(x, z, r, Ground.y)
	local up = Vector3.new(-sx, 1, -sz).Unit
	local right = up:Cross(Vector3.zAxis).Unit
	local cf = CFrame.fromMatrix(Vector3.new(x, h + 0.2 + math.min(bump, 1.5), z), up, -right)
	-- наклонённый круг сверху кажется уже настоящего: опасный растягиваем, чтобы накрыл всю зону удара,
	-- а зелёный оставляем — он не должен обещать лишнего
	local seen = color == SAFE and r or r * math.sqrt(1 + sx * sx + sz * sz)
	if windup then
		local p = telegraphPart(Vector3.new(0.2, seen * 2, seen * 2), cf, Enum.PartType.Cylinder, windup, r)
		p.Color = color
		return p
	end
	return hazardPart("Hazard", Vector3.new(0.25, seen * 2, seen * 2), cf, color, transparency, Enum.PartType.Cylinder, r)
end

-- Большая метка обвала из плиток по рельефу: плоский круг в 20 стадов на холме почти весь под землёй
local TILE = 5
local function dangerTiles(cx, cz, area, parts)
	local n = math.ceil(area / TILE)
	for i = -n, n do
		for j = -n, n do
			local x, z = cx + i * TILE, cz + j * TILE
			if math.sqrt((x - cx) ^ 2 + (z - cz) ^ 2) <= area - TILE * 0.3 and not Geo.isWet(x, z) then
				local h, sx, sz, bump = Geo.groundTilt(x, z, TILE / 2, Ground.y)
				local up = Vector3.new(-sx, 1, -sz).Unit
				local right = up:Cross(Vector3.zAxis).Unit
				local cf = CFrame.fromMatrix(Vector3.new(x, h + 0.12 + math.min(bump, 1), z), -right, up)
				-- без швов: между плитками обвал бьёт так же, и щель не должна казаться безопасной
				local size = Vector3.new(TILE * math.sqrt(1 + sx * sx), 0.15, TILE * math.sqrt(1 + sz * sz))
				table.insert(parts, hazardPart("HazardTile", size, cf,
					Color3.fromRGB(230, 50, 40), 0.55))
			end
		end
	end
end

local function flatDist(a, b)
	local d = a - b
	return Vector3.new(d.X, 0, d.Z).Magnitude
end

-- герои в бою с этим кэмпом: ближе leash к центру
local function campHeroes(camp, list)
	local out = {}
	for _, h in ipairs(list) do
		if flatDist(h.root.Position, camp.center) <= CC.leash then
			table.insert(out, h)
		end
	end
	return out
end

local function sourceOf(camp)
	for _, m in ipairs(camp.members) do
		local c = creeps[m]
		if c and c.hum.Health > 0 then
			return c
		end
	end
	return nil
end

local function engaged(camp)
	for _, m in ipairs(camp.members) do
		local c = creeps[m]
		if c and c.hum.Health > 0 and c.target then
			return true
		end
	end
	return false
end

function clearHazards(camp)
	local hz = camp.hazard
	if not hz then
		return
	end
	for _, z in ipairs(hz.voids or {}) do
		if z.part then
			z.part:Destroy()
		end
	end
	for _, o in ipairs(hz.orbs or {}) do
		o.part:Destroy()
	end
	for _, p in ipairs(hz.safeParts or {}) do
		p:Destroy()
	end
	camp.hazard = nil
end
Creeps.clearHazards = clearHazards

local ORB_BODY = 0.75 -- полтуловища героя: сфера ранит, когда касается его на вид
local function hazardTick(camp, now, dt, list)
	local def = CC.levels[camp.level]
	local H = def and def.hazards
	if not H then
		return
	end
	local src = sourceOf(camp)
	if not src or not engaged(camp) then
		clearHazards(camp)
		return
	end
	local hz = camp.hazard
	if not hz then
		hz = { voids = {}, orbs = {}, voidHit = {}, nextVoid = now + (H.void and H.void.first or 0), nextSafe = now + (H.safe and H.safe.first or 0), t = 0 }
		camp.hazard = hz
	end
	local near = campHeroes(camp, list)
	local mult = src.hazardMult

	-- Лужи тьмы
	local V = H.void
	if V then
		if now >= hz.nextVoid and #near > 0 then
			hz.nextVoid = now + V.every
			for i = 1, V.count do
				local h = near[((i - 1) % #near) + 1]
				local p = h.root.Position
				-- вторая и дальше — рядом с героем, чтобы не встать под одну и ту же
				local a = (i - 1) * 2.4
				local off = i == 1 and Vector3.zero or Vector3.new(math.cos(a), 0, math.sin(a)) * (V.radius * 1.6)
				local x, z = p.X + off.X, p.Z + off.Z
				table.insert(hz.voids, { x = x, z = z, armAt = now + V.windup, endAt = now + V.windup + V.life,
					part = disc(x, z, V.radius, VOID, nil, V.windup) })
				hz.voids[#hz.voids].part:SetAttribute("Warn", "WarnVoid") -- какой сигнал играет клиент (Audio)
			end
		end
		for i = #hz.voids, 1, -1 do
			local zn = hz.voids[i]
			if now >= zn.endAt then
				zn.part:Destroy()
				table.remove(hz.voids, i)
			else
				if now >= zn.armAt and not zn.armed then
					zn.armed = true
					zn.part:Destroy()
					zn.part = disc(zn.x, zn.z, V.radius, VOID, 0.25)
				end
				if now >= zn.armAt + V.grace then -- разлилась, но первые мгновения ещё не жжёт: есть время выйти
					for _, h in ipairs(near) do
						local p = h.root.Position
						if Vector3.new(p.X - zn.x, 0, p.Z - zn.z).Magnitude <= V.radius and Geo.onFloor(p)
							and now >= (hz.voidHit[h.player] or 0) then
							-- тик один на кэмп: две лужи внахлёст не жгут вдвое; без отброса, чтобы не мешать выйти
							hz.voidHit[h.player] = now + V.tick
							hitHero(src, h.player, V.damage, { knock = "none", mult = mult })
						end
					end
				end
			end
		end
	end

	-- Кружащие сферы: ходят по кругу и «дышат» от края к центру — место у центра не спасает
	local O = H.orbs
	if O then
		hz.t += dt
		if #hz.orbs == 0 then
			hz.orbsLive = now + O.warn -- сначала бледные и безвредные: видно, где они ходят
			for i = 1, O.count do
				local part = hazardPart("Orb", Vector3.new(O.size, O.size, O.size), CFrame.new(camp.center), ORB, 0.75, Enum.PartType.Ball)
				local light = Instance.new("PointLight")
				light.Color = ORB
				light.Range = 10
				light.Parent = part
				table.insert(hz.orbs, { part = part, phase = (i - 1) / O.count * math.pi * 2, nextHit = {} })
			end
		end
		local live = now >= hz.orbsLive
		for _, o in ipairs(hz.orbs) do
			if live and not o.live then
				o.live = true
				o.part.Transparency = 0.1
			end
			local a = o.phase + hz.t * O.speed
			local r = O.inner + (O.orbit - O.inner) * (0.5 + 0.5 * math.sin(hz.t * O.breathe + o.phase))
			local x, z = camp.center.X + math.cos(a) * r, camp.center.Z + math.sin(a) * r
			local pos = Vector3.new(x, Ground.y(x, z) + 2.2, z)
			o.part.CFrame = CFrame.new(pos)
			for _, h in ipairs(near) do
				if live and (h.root.Position - pos).Magnitude <= O.size / 2 + ORB_BODY and now >= (o.nextHit[h.player] or 0) then
					o.nextHit[h.player] = now + O.hitCooldown
					hitHero(src, h.player, O.damage, { knock = "medium", mult = mult })
				end
			end
		end
	end

	-- Обвал: безопасны только зелёные круги
	local S = H.safe
	if S then
		if not hz.safeAt and now >= hz.nextSafe and #near > 0 then
			local c = camp.center
			-- круги только там, где можно стоять: не в воде, не на обрыве, и дойти можно (отчёт dot 109)
			local spots = Geo.safeSpots(c.X, c.Z, S.area, S.safeRadius, S.count, math.random() * math.pi * 2)
			if #spots == 0 then
				hz.nextSafe = now + S.every -- спастись негде: без обвала
			else
				hz.safeAt = now + S.windup
				hz.safeSpots = spots
				hz.safeParts = {}
				local danger = disc(c.X, c.Z, S.area, Color3.fromRGB(230, 50, 40), nil, S.windup)
				danger.Transparency = 0.7
				danger:SetAttribute("Warn", "WarnCollapse")
				table.insert(hz.safeParts, danger)
				dangerTiles(c.X, c.Z, S.area, hz.safeParts)
				for _, sp in ipairs(spots) do
					local p = disc(sp.x, sp.z, S.safeRadius, SAFE, 0.2)
					p.Size += Vector3.new(0.3, 0, 0)
					table.insert(hz.safeParts, p)
				end
			end
		elseif hz.safeAt and now >= hz.safeAt then
			for _, h in ipairs(near) do
				local p = h.root.Position
				if flatDist(p, camp.center) <= S.area and Geo.onFloor(p) then
					local safe = false
					for _, s in ipairs(hz.safeSpots) do
						if Vector3.new(p.X - s.x, 0, p.Z - s.z).Magnitude <= S.safeRadius then
							safe = true
						end
					end
					if not safe then
						hitHero(src, h.player, S.damage, { knock = "strong", stun = S.stun, mult = mult })
					end
				end
			end
			api.broadcastHit(nil, src.model, camp.center, 0, "slam")
			for _, p in ipairs(hz.safeParts) do
				p:Destroy()
			end
			hz.safeParts = {}
			hz.safeAt = nil
			hz.nextSafe = now + S.every
		end
	end
end
-- для проверок без Studio
Creeps.hazardTick = hazardTick
Creeps.think = think
Creeps.campHazard = function(camp)
	return camp.hazard
end

local acc = 0
RunService.Heartbeat:Connect(function(dt)
	acc += dt
	if acc < 0.1 then
		return
	end
	local step = acc
	acc = 0
	local now = os.clock()
	local list = heroes()
	for _, c in pairs(creeps) do
		think(c, now, list)
	end
	for _, camp in ipairs(camps) do
		local ok, err = pcall(hazardTick, camp, now, step, list)
		if not ok then
			warn("Опасности кэмпа: " .. tostring(err))
			clearHazards(camp)
		end
	end
	-- Вне матча зачищенный кэмп возвращается сам через полминуты, чтобы было на ком тренироваться
	if not workspace:GetAttribute("BattleTurn") then
		for _, camp in ipairs(camps) do
			if camp.clearedAt and now - camp.clearedAt >= CC.respawn then
				spawnCamp(camp)
			end
		end
	end
end)

return Creeps
