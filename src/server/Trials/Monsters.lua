-- ModuleScript "Monsters" -> ServerScriptService.Server.Trials
-- Существа Арены. Это копии существ лагерей (Heroes/Creeps) со своим кодом и своими числами
-- (TrialRules.Monsters): лагеря матча можно переделывать как угодно, Арена от этого не ломается.
-- Песок ровный, поэтому высота земли одна на всю арену (floorY).
-- Поверх деталей надевается та же подробная модель, что в лагерях (HDModels, CreepShapes), детали становятся
-- невидимым каркасом. В бою существо двигает CreepLife: сервер ставит метку TRIAL_TAG и атрибуты замаха и удара.
--
-- Каждая атака видна заранее, и от каждой есть ответ:
--   волк     — приседает перед укусом; после укуса отскакивает назад и вбок, кружит и заходит с другой стороны;
--   вожак    — пока жив, стая кусает больнее;
--   кабан    — красная полоса на полу, по ней разбег; шагнул в сторону — кабан оглушён и получает больше урона;
--   голем    — красный круг, удар о землю; после удара открыт и получает двойной урон;
--   король троллей — лечится, если его не бить; каждый третий удар дубиной по широкой дуге впереди (красный прямоугольник);
--   труппа   — факир, жонглёр и барабанщик, у каждого свой номер (Circus);
--   огр      — приёмы тростью, хватает и кусает того, кто не отходит, издалека бросает трость (Server/OgreFight).

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Combat = require(Shared:WaitForChild("HeroCombat")).new(Config)
local Rules = require(Shared:WaitForChild("TrialRules"))
local TrialBosses = require(Shared:WaitForChild("TrialBosses"))
local Shapes = require(Shared:WaitForChild("CreepShapes"))
local OgreFight = require(script.Parent.Parent:WaitForChild("OgreFight"))
local Gravedigger = require(script.Parent:WaitForChild("Gravedigger"))
local Circus = require(script.Parent:WaitForChild("Circus"))
local Minds = { minotaur = require(script.Parent:WaitForChild("Minotaur")), robot = require(script.Parent:WaitForChild("Robot")), city = require(script.Parent:WaitForChild("City")),
	paladin = require(script.Parent:WaitForChild("Paladin")),
	yeti = require(script.Parent:WaitForChild("Yeti")),
	gravedigger = Gravedigger, bones = Gravedigger.Bones,
	fakir = Circus.Fakir, juggler = Circus.Juggler, drummer = Circus.Drummer } -- боссы, которые думают сами: свой модуль на облик

local Monsters = {}

------------------------------------------------------------------
-- Модели из деталей (тот же облик, что у существ лагерей)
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
	p.CastShadow = false
	p.Parent = parent
	return p
end

-- Подробная модель name ровно на суставах: body — место туловища стоящего. nil — ещё не скачалась или выключена.
local HDModels = nil
local function hdModel(name, body, scale)
	if HDModels == nil then
		local ok, mod = pcall(function()
			return require(script.Parent.Parent:WaitForChild("Visuals"):WaitForChild("HDModels"))
		end)
		HDModels = ok and mod or false
	end
	local hd, parts
	if HDModels and Shapes[name] then
		hd, parts = HDModels.fitExact(name, body, Shapes[name], scale)
	end
	if hd then
		hd.Name = "HD"
		for _, p in ipairs(parts) do
			p.CastShadow = false
		end
	end
	return hd, parts
end

-- Что есть только у боссов Арены: корона короля, светящиеся глаза, руна и трещины голема.
-- У модели из деталей и у подробной тело разное, поэтому и места свои (в осях туловища).
local GLOW, GOLD = Color3.fromRGB(120, 220, 255), Color3.fromRGB(255, 200, 80)
local function decorate(model, spec, body, detailed)
	local list = {}
	local function add(name, size, cf, color, material)
		table.insert(list, piece(model, name, size, body * cf, color, material))
	end
	local function tilt(deg)
		return CFrame.Angles(0, 0, math.rad(deg))
	end
	local neon = Enum.Material.Neon
	if spec.look == "golem" and detailed then
		add("EyeL", Vector3.new(0.74, 0.3, 0.16), CFrame.new(-0.46, 2.9, -1.9), GLOW, neon)
		add("EyeR", Vector3.new(0.74, 0.3, 0.16), CFrame.new(0.46, 2.9, -1.9), GLOW, neon)
		for _, c in ipairs({ { -0.33, 1.41, 54 }, { 0.33, 1.41, -54 }, { -0.33, 0.51, -54 }, { 0.33, 0.51, 54 } }) do -- руна на груди
			add("Core", Vector3.new(1.13, 0.13, 0.2), CFrame.new(c[1], c[2], -2.2) * tilt(c[3]), GLOW, neon)
		end
		add("Core", Vector3.new(0.14, 0.78, 0.2), CFrame.new(0, 0.96, -2.2), GLOW, neon)
		for _, c in ipairs({ { -1.65, 0.95, -1.76, 1.1, -28 }, { 1.6, 0.8, -1.74, 1.1, 42 }, { 0.1, -1.25, -1.16, 1.5, 12 } }) do
			add("Crack", Vector3.new(c[4], 0.11, 0.3), CFrame.new(c[1], c[2], c[3]) * tilt(c[5]), GLOW, neon)
		end
	elseif spec.look == "golem" then
		add("EyeL", Vector3.new(0.4, 0.3, 0.2), CFrame.new(-0.45, 3.2, -1.3), GLOW, neon)
		add("EyeR", Vector3.new(0.4, 0.3, 0.2), CFrame.new(0.45, 3.2, -1.3), GLOW, neon)
		add("Core", Vector3.new(1.3, 1.3, 0.2), CFrame.new(0, 0.3, -1.66) * tilt(45), GLOW, neon)
		for _, c in ipairs({ { -1.5, 1.1, 1.7, 35 }, { 1.5, -0.7, 1.9, 50 }, { -1.3, -1.3, 1.3, -40 } }) do
			add("Crack", Vector3.new(c[3], 0.16, 0.14), CFrame.new(c[1], c[2], -1.64) * tilt(c[4]), GLOW, neon)
		end
	elseif spec == Rules.Monsters.TrollKing then -- корона: короля видно сразу
		local at = detailed and CFrame.new(0, 3.6, -0.85) or CFrame.new(0, 4, -0.5)
		local w = detailed and 1.95 or 2.3
		add("Crown", Vector3.new(w, 0.45, w + 0.1), at, GOLD, Enum.Material.Metal)
		for _, c in ipairs({ { -1, -1 }, { 0, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } }) do
			add("Crown", Vector3.new(0.35, 0.8, 0.3), at * CFrame.new(c[1] * (w / 2 - 0.17), 0.5, c[2] * (w / 2 - 0.1)), GOLD, Enum.Material.Metal)
		end
	end
	return list
end

local function weld(to, p)
	local w = Instance.new("Weld")
	w.Part0 = to
	w.Part1 = p
	w.C0 = to.CFrame:Inverse() * p.CFrame
	w.Parent = p
end

-- Модели скачиваются на старте сервера: кто появился раньше, того одеваем, как только модель доедет
local DRESS_RETRY, DRESS_TRIES = 2, 30
local function later(model, try, fn)
	if try < DRESS_TRIES then
		task.delay(DRESS_RETRY, function()
			if model.Parent and not model:GetAttribute("DieAt") then
				fn(try + 1)
			end
		end)
	end
end

local function dress(model, spec, try)
	local body = model:FindFirstChild("Body")
	local name = TrialBosses.model(spec)
	local hd, parts = hdModel(name, body.CFrame, spec.scale)
	local function decor(detailed)
		for _, p in ipairs(decorate(model, spec, body.CFrame, detailed)) do
			weld(TrialBosses.ATTACH[p.Name] and model:FindFirstChild(TrialBosses.ATTACH[p.Name]) or body, p)
		end
	end
	if not hd then
		if try == 1 then
			decor(false)
		end
		later(model, try, function(n)
			dress(model, spec, n)
		end)
		return
	end
	for _, p in ipairs(model:GetChildren()) do
		if p.Name == "Crown" or p.Name == "Core" or p.Name == "Crack" or p.Name == "EyeL" or p.Name == "EyeR" then
			p:Destroy()
		elseif p:IsA("BasePart") then
			p.Transparency = 1
		end
	end
	for _, p in ipairs(parts) do
		weld(body, p)
		p.Massless = true
		p.Anchored = false
	end
	decor(true)
	model:SetAttribute("Top", (Shapes[name].center[2] + Shapes[name].size[2] / 2) * spec.scale)
	if spec.look == "ogre" then
		HDModels.ogreCane(hd, body, spec.scale)
	end
	hd.Parent = model
end

local function addHumanoid(model, spec, hipHeight)
	local hum = Instance.new("Humanoid")
	hum.HipHeight = hipHeight
	hum.MaxHealth = spec.hp
	hum.Health = spec.hp
	hum.WalkSpeed = spec.speed
	hum.DisplayName = spec.name
	-- полоску рисует CreepBars: стандартная пропадает, когда деталь Head невидима под моделью
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.RequiresNeck = false
	hum.BreakJointsOnDeath = false
	-- В этих состояниях Humanoid не держит существо над полом, а детали с полом не сталкиваются
	for _, state in ipairs({ "FallingDown", "Ragdoll", "Physics", "Seated", "Climbing", "Swimming", "PlatformStanding" }) do
		hum:SetStateEnabled((Enum.HumanoidStateType :: any)[state], false)
	end
	hum.Parent = model
	return hum
end

-- Каркас из деталей: невидимый корень, на нём туловище Body, остальное на суставах TrialBosses.joints
local function finishModel(model, root, spec, hipHeight, asleep)
	model.PrimaryPart = root
	-- по этим числам Shared.TrialBosses считает позы
	model:SetAttribute("Look", spec.look)
	model:SetAttribute("Shape", TrialBosses.model(spec))
	model:SetAttribute("Scale", spec.scale)
	model:SetAttribute("RootHeight", hipHeight + root.Size.Y / 2)
	local body = root:Clone()
	body.Name = "Body"
	body.Massless = true
	body.Parent = model
	root.Transparency = 1
	local top = 0
	for _, p in ipairs(model:GetChildren()) do
		top = math.max(top, p.Position.Y + p.Size.Y / 2 - root.Position.Y)
	end
	model:SetAttribute("Top", top) -- макушка над корнем: там висит полоска
	if asleep then
		return nil
	end
	local joints = TrialBosses.joints(spec.look, spec.scale)
	for _, p in ipairs(model:GetChildren()) do
		local j = joints[p.Name]
		if p == body or j then
			local host = p == body and root or model:FindFirstChild(j.parent)
			local pivot = p == body and body.CFrame or body.CFrame * CFrame.new(j.pivot)
			local m = Instance.new("Motor6D")
			m.Name = p.Name
			m.Part0 = host
			m.Part1 = p
			m.C0 = host.CFrame:Inverse() * pivot
			m.C1 = p.CFrame:Inverse() * pivot
			m.Parent = p
		elseif p ~= root then
			weld(TrialBosses.ATTACH[p.Name] and model:FindFirstChild(TrialBosses.ATTACH[p.Name]) or body, p)
		end
	end
	dress(model, spec, 1)
	local hum = addHumanoid(model, spec, hipHeight)
	model:SetAttribute("TrialMonster", true)
	model:SetAttribute("BigBar", spec.leader == true or TrialBosses.isGiant(spec.look))
	CollectionService:AddTag(model, TrialBosses.TAG)
	return hum
end

local function buildBeast(spec, position, asleep)
	local s = spec.scale
	local model = Instance.new("Model")
	model.Name = spec.name
	local boar = spec.look == "boar"
	local fur
	if boar then
		fur = Color3.fromRGB(96, 70, 52)
	else
		fur = spec.leader and Color3.fromRGB(70, 68, 72) or Color3.fromRGB(128, 124, 120)
	end
	local legLen = (boar and 1.1 or 1.4) * s
	local bodySize = boar and Vector3.new(2.2, 1.9, 3.6) or Vector3.new(1.6, 1.6, 3.4)
	local bodyCf = CFrame.new(position + Vector3.new(0, legLen + bodySize.Y / 2 * s, 0))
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
	for _, xz in ipairs({ { "LegFL", -lx, -1.2 }, { "LegFR", lx, -1.2 }, { "LegBL", -lx, 1.2 }, { "LegBR", lx, 1.2 } }) do
		piece(model, xz[1], Vector3.new(0.45 * s, legLen + 0.4 * s, 0.45 * s),
			bodyCf * CFrame.new(xz[2] * s, -(bodySize.Y / 2 - 0.2) * s - legLen / 2, xz[3] * s), fur) -- до самого пола
	end
	local hum = finishModel(model, root, spec, legLen, asleep)
	return model, root, hum, head
end

-- Босс с клипами (BossClips): каркас — невидимые туловище и голова, всё остальное делают кости подробной модели.
-- frame: legs — от пола до туловища, torso и head — размеры, neck — середина головы над серединой туловища
local FRAMES = {
	minotaur = { legs = 5.6, torso = Vector3.new(5, 4.8, 3.4), head = Vector3.new(2.4, 2.4, 3), neck = Vector3.new(0, 5.3, -1.6), color = Color3.fromRGB(150, 82, 44) },
	robot = { legs = 3, torso = Vector3.new(6, 5.2, 5), head = Vector3.new(3, 1.4, 3), neck = Vector3.new(0, 3, -0.3), color = Color3.fromRGB(184, 104, 58) },
	gravedigger = { legs = 3.8, torso = Vector3.new(3.4, 3.4, 2.6), head = Vector3.new(1.6, 1.8, 1.6), neck = Vector3.new(0, 3.1, -0.5), color = Color3.fromRGB(40, 40, 48) },
	fakir = { legs = 3.6, torso = Vector3.new(2.8, 2.8, 2.4), head = Vector3.new(1.6, 1.8, 1.6), neck = Vector3.new(0, 4, -0.2), color = Color3.fromRGB(150, 44, 40) },
	juggler = { legs = 1.8, torso = Vector3.new(2.8, 2.4, 2.4), head = Vector3.new(2, 1.8, 1.8), neck = Vector3.new(0, 2, -0.2), color = Color3.fromRGB(122, 140, 58) },
	drummer = { legs = 2.6, torso = Vector3.new(2.2, 2.8, 2.2), head = Vector3.new(1.4, 1.5, 1.5), neck = Vector3.new(0, 1.9, -0.6), color = Color3.fromRGB(122, 140, 58) },
	paladin = { legs = 5.4, torso = Vector3.new(4.4, 5.2, 3.2), head = Vector3.new(2, 2.4, 2.2), neck = Vector3.new(0, 6, -0.6), color = Color3.fromRGB(214, 206, 196) },
	yeti = { legs = 3.4, torso = Vector3.new(6, 4.4, 4), head = Vector3.new(2.6, 2.6, 2.6), neck = Vector3.new(0, 4.2, -0.5), color = Color3.fromRGB(214, 222, 234) },
	city = { legs = 6, torso = Vector3.new(7, 6, 5), head = Vector3.new(4, 4, 4), neck = Vector3.new(0, 6.5, 0), color = Color3.fromRGB(128, 104, 88) },
}
local function buildClipBoss(spec, position, asleep)
	local f = FRAMES[spec.look]
	local model = Instance.new("Model")
	model.Name = spec.name
	local bodyCf = CFrame.new(position + Vector3.new(0, f.legs + f.torso.Y / 2, 0))
	local root = piece(model, "HumanoidRootPart", f.torso, bodyCf, f.color)
	root.Massless = false
	local head = piece(model, "Head", f.head, bodyCf * CFrame.new(f.neck), f.color)
	local hum = finishModel(model, root, spec, f.legs, asleep)
	return model, root, hum, head
end

-- Скелет могильщика: простые детали, как у скелетов Повелителя мёртвых (Heroes/Skills). Подробный вид надевает NecroLook по метке
local function buildBones(spec, position)
	local model = Instance.new("Model")
	model.Name = "Skeleton"
	local bone = Color3.fromRGB(225, 220, 200)
	local bodyCf = CFrame.new(position + Vector3.new(0, 3, 0))
	local root = piece(model, "HumanoidRootPart", Vector3.new(1.4, 2, 1), bodyCf, bone)
	root.Massless = false
	local head = piece(model, "Head", Vector3.new(1, 1, 1), bodyCf * CFrame.new(0, 1.5, 0), bone)
	piece(model, "LegL", Vector3.new(0.4, 1.8, 0.4), bodyCf * CFrame.new(-0.35, -1.9, 0), bone)
	piece(model, "LegR", Vector3.new(0.4, 1.8, 0.4), bodyCf * CFrame.new(0.35, -1.9, 0), bone)
	piece(model, "Blade", Vector3.new(0.2, 0.2, 2.2), bodyCf * CFrame.new(0.9, 0, -1), bone)
	for _, p in ipairs(model:GetChildren()) do
		if p ~= root then
			weld(root, p)
		end
	end
	model.PrimaryPart = root
	model:SetAttribute("RootHeight", 3)
	return model, root, addHumanoid(model, spec, 2), head
end

local function buildGiant(spec, position, asleep)
	if FRAMES[spec.look] then
		return buildClipBoss(spec, position, asleep)
	end
	local model = Instance.new("Model")
	model.Name = spec.name
	local golem = spec.look == "golem"
	local skin = golem and Color3.fromRGB(120, 118, 112) or spec.look == "ogre" and Color3.fromRGB(92, 38, 88) or Color3.fromRGB(88, 112, 70)
	local mat = golem and Enum.Material.Slate or Enum.Material.Fabric
	local legLen = golem and 3.2 or 3.0
	local torso = golem and Vector3.new(5, 4.4, 3.2) or Vector3.new(4, 4, 2.6)
	local bodyCf = CFrame.new(position + Vector3.new(0, legLen + torso.Y / 2, 0))
	local root = piece(model, "HumanoidRootPart", torso, bodyCf, skin, mat)
	root.Massless = false
	local head = piece(model, "Head", golem and Vector3.new(2, 1.8, 2) or Vector3.new(2, 2, 2.2),
		bodyCf * CFrame.new(0, torso.Y / 2 + 0.9, golem and -0.3 or -0.5), skin, mat)
	if golem then
		piece(model, "Moss", Vector3.new(3.6, 0.5, 2.4), bodyCf * CFrame.new(0, torso.Y / 2 + 0.1, 0.2), Color3.fromRGB(80, 120, 60), Enum.Material.Grass)
	else
		piece(model, "Nose", Vector3.new(0.6, 0.9, 0.7), head.CFrame * CFrame.new(0, -0.1, -1.2), skin)
		piece(model, "TuskL", Vector3.new(0.25, 0.6, 0.25), head.CFrame * CFrame.new(-0.6, -0.8, -1.0), Color3.fromRGB(235, 228, 205), Enum.Material.SmoothPlastic)
		piece(model, "TuskR", Vector3.new(0.25, 0.6, 0.25), head.CFrame * CFrame.new(0.6, -0.8, -1.0), Color3.fromRGB(235, 228, 205), Enum.Material.SmoothPlastic)
		piece(model, "Club", Vector3.new(1.1, 5, 1.1), bodyCf * CFrame.new(3.0, -0.6, -1.2) * CFrame.Angles(math.rad(-60), 0, 0), Color3.fromRGB(100, 70, 45), Enum.Material.Wood)
	end
	local armW = golem and 1.6 or 1.2
	for _, sx in ipairs({ -1, 1 }) do
		local lr = sx < 0 and "L" or "R"
		piece(model, "Arm" .. lr, Vector3.new(armW, torso.Y + 0.8, armW), bodyCf * CFrame.new(sx * (torso.X / 2 + armW / 2), -0.6, 0), skin, mat)
		piece(model, "Leg" .. lr, Vector3.new(armW + 0.2, legLen + 0.4, armW + 0.2),
			bodyCf * CFrame.new(sx * torso.X / 4, -torso.Y / 2 - legLen / 2 + 0.2, 0), skin, mat)
	end
	local hum = finishModel(model, root, spec, legLen, asleep)
	return model, root, hum, head
end

------------------------------------------------------------------
-- Вспомогательное
------------------------------------------------------------------
-- Подсказки для CreepLife (движения существа на клиенте), имена те же, что у существ лагерей
local function show(m, name, value)
	m.model:SetAttribute(name, value)
end

local function stun(m, now, seconds)
	m.stunUntil = math.max(m.stunUntil, now + seconds)
	show(m, "StunUntil", workspace:GetServerTimeNow() + seconds)
end

local function windup(m, now, move, seconds)
	m.windupUntil = now + seconds
	show(m, "Move", move)
	show(m, "WindupLen", seconds)
	show(m, "WindupAt", workspace:GetServerTimeNow())
end

local function stopWindup(m)
	m.windupUntil = nil
	show(m, "WindupAt", nil)
end

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

-- Пол арены ровный, поэтому высоту корня держит опора, а не один Humanoid: сразу после снятия с якоря он ещё не
-- нашёл пол, и существо уходило под песок. Опора отпускает только на время удара, который подбрасывает.
local AIR_GAP = 0.3 -- корень не выше этого над стойкой: приземлился, опора включается снова
local SUNK = 0.05
local standing = setmetatable({}, { __mode = "k" }) -- [существо боя] = true

local function holdUp(m)
	local att = Instance.new("Attachment")
	att.Name = "Stand"
	att.Parent = m.root
	local hold = Instance.new("AlignPosition")
	hold.Name = "Stand"
	hold.Mode = Enum.PositionAlignmentMode.OneAttachment
	hold.Attachment0 = att
	hold.ForceLimitMode = Enum.ForceLimitMode.PerAxis
	hold.ForceRelativeTo = Enum.ActuatorRelativeTo.World
	hold.MaxAxesForce = Vector3.new(0, 1e7, 0) -- только вверх и вниз, ходить не мешает
	hold.MaxVelocity = 60
	hold.Responsiveness = 100
	hold.Position = Vector3.new(0, m.stand, 0)
	hold.Parent = m.root
	m.hold, m.airUntil = hold, 0
	standing[m] = true
end

RunService.Heartbeat:Connect(function()
	local now = os.clock()
	for m in pairs(standing) do
		local root = m.root
		if m.dead or not root.Parent then
			standing[m] = nil
		elseif not root.Anchored then
			local above = root.Position.Y - m.stand
			if above < -SUNK then
				local v = root.AssemblyLinearVelocity
				root.AssemblyLinearVelocity = Vector3.new(v.X, math.max(0, v.Y), v.Z)
				root.CFrame += Vector3.new(0, -above, 0)
			end
			m.hold.Enabled = now >= m.airUntil and (m.hold.Enabled or above <= AIR_GAP)
		end
	end
end)

local function push(m, velocity, duration)
	if velocity.Y > 0.5 then
		m.hold.Enabled = false
		m.airUntil = os.clock() + duration
	end
	local att = Instance.new("Attachment")
	att.Parent = m.root
	local lv = Instance.new("LinearVelocity")
	lv.Attachment0 = att
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.MaxForce = 1e6
	lv.VectorVelocity = velocity
	lv.Parent = m.root
	m.shove = lv
	task.delay(duration, function()
		lv:Destroy()
		att:Destroy()
	end)
end

local function telegraphPart(m, size, cf, shape)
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
	p.Parent = m.folder
	m.telegraph = p
	return p
end

local function clearTelegraph(m)
	if m.telegraph then
		m.telegraph:Destroy()
		m.telegraph = nil
	end
	if m.head.Parent then
		m.head.Color = m.headColor
	end
end

------------------------------------------------------------------
-- Появление и урон
------------------------------------------------------------------
local ogreFight -- объявлена ниже, у поведения
-- kind: ключ TrialRules.Monsters, position: точка на полу, floorY: высота пола зала,
-- folder: куда положить модель, pack: список всех существ этого боя (для воя вожака),
-- flank: сдвиг по кругу вокруг героя в радианах — стая заходит с разных сторон.
-- hp: здоровье по расчёту зала (TrialRules.packHp); без него — число из TrialRules.Monsters.
-- wakeOrder: номер в стае, если бой начинается с выхода босса. Такое существо стоит на якоре, не думает и
-- не получает урона, пока не вызвали Monsters.wake; атрибут Waking говорит клиенту показать пробуждение.
function Monsters.spawn(kind, position, floorY, folder, pack, flank, hp, wakeOrder)
	local spec = Rules.Monsters[kind]
	assert(spec, "нет существа " .. tostring(kind))
	local model, root, hum, head
	local lift = Vector3.new(0, wakeOrder and 0 or 1, 0)
	if spec.look == "bones" then
		model, root, hum, head = buildBones(spec, position)
	elseif TrialBosses.isGiant(spec.look) then
		model, root, hum, head = buildGiant(spec, position + lift)
	else
		model, root, hum, head = buildBeast(spec, position + lift)
	end
	if wakeOrder then
		root.Anchored = true
		local parts = 0
		for _, p in ipairs(model:GetDescendants()) do
			parts += p:IsA("BasePart") and 1 or 0
		end
		model:SetAttribute("Parts", parts) -- клиент ждёт, пока доедут все части
		model:SetAttribute("Waking", wakeOrder)
	end
	if hp then
		hum.MaxHealth, hum.Health = hp, hp
	end
	model:SetAttribute("FloorY", floorY) -- CreepLife ставит ступни на пол зала
	model.Parent = folder
	if spec.look == "bones" then
		CollectionService:AddTag(model, "BoneServant") -- NecroLook надевает подробный вид
	end
	if not wakeOrder then
		pcall(function()
			root:SetNetworkOwner(nil)
		end)
	end
	local m = {
		asleep = wakeOrder ~= nil,
		kind = kind,
		spec = spec,
		model = model,
		root = root,
		hum = hum,
		head = head,
		headColor = head.Color,
		folder = folder,
		floorY = floorY,
		pack = pack,
		flank = flank or 0,
		nextAttack = os.clock() + 1.2, -- дать герою оглядеться
		windupUntil = nil,
		stunUntil = 0,
		exposedUntil = 0,
		retreatUntil = 0,
		arcUntil = os.clock() + 8, -- до этого заходит дугой
		backAt = 0, -- до этого волк доигрывает бросок на месте
		lastHurt = os.clock(),
		trail = {}, -- где был в последние полсекунды: { t, pos }, для hitPoint
		hits = {}, -- [кто бил] = когда: удары каждого из группы считаются отдельно
		steadyUntil = 0, -- до этого тычок не сбивает: группа не держит босса в воздухе
		attacks = 0,
		dead = false,
	}
	if spec.look == "ogre" then
		m.ogre = ogreFight(m)
	end
	m.stand = floorY + model:GetAttribute("RootHeight")
	holdUp(m)
	hum.Died:Connect(function()
		m.dead = true
		if m.ogre then
			m.ogre:stop()
		end
		clearTelegraph(m)
		if Minds[spec.look] and Minds[spec.look].clear then
			Minds[spec.look].clear(m)
		end
		-- корень замирает, а тело роняет и лопает клиент (CreepLife)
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
	end)
	return m
end

-- Показ закончен: существо снимается с якоря и вступает в бой
function Monsters.wake(m)
	if not m.asleep then
		return
	end
	m.asleep = false
	m.model:SetAttribute("Waking", nil)
	m.root.Anchored = false
	pcall(function()
		m.root:SetNetworkOwner(nil)
	end)
	m.nextAttack = os.clock() + 1.2
	m.lastHurt = os.clock()
	if m.ogre then
		m.ogre:reset(os.clock())
	end
end

-- Спящая фигура в клетке за аркой: голем сидит, свесив голову, волк лежит на брюхе. Только картинка: без Humanoid
-- и суставов, на якоре. at — рамка на полу, лицом по −Z; awake — стоит с открытыми глазами (огр-продавец). Туловище ставит сервер, а кости подробной модели сгибает клиент
-- (TrialBoss): Bone.Transform с сервера не пересылается. BodyFrame — место туловища, от него клиент их считает.
local DARK_STONE = Color3.fromRGB(52, 54, 58)
local function fillSleeper(model, spec, at, try, awake)
	local build = TrialBosses.isGiant(spec.look) and buildGiant or buildBeast
	local figure = build(spec, at.Position, true)
	local body = figure:FindFirstChild("Body").CFrame
	local name = TrialBosses.model(spec)
	local hd = hdModel(name, body, spec.scale)
	if hd then
		for _, p in ipairs(figure:GetChildren()) do
			p.Transparency = 1 -- каркас спящему не нужен: ниже он уходит вместе с figure
		end
		hd.Parent = figure
		figure:SetAttribute("Top", (Shapes[name].center[2] + Shapes[name].size[2] / 2) * spec.scale)
	end
	decorate(figure, spec, body, hd ~= nil)
	if hd and not awake then
		TrialBosses.lids(figure, name, body, spec.scale)
	end
	local rig = assert(TrialBosses.rig(figure, true), "спящий не собран")
	rig.ground = at
	local moves = TrialBosses.pose(rig, awake and 1 or 0)
	for i, cf in ipairs(TrialBosses.places(rig, moves)) do
		local p = rig.parts[i]
		p.CFrame = cf
		p.Anchored, p.CanQuery = true, false
		if p.Material == Enum.Material.Neon and not awake then -- глаза и трещины погашены
			p.Material, p.Color = Enum.Material.Slate, DARK_STONE
		end
	end
	model:ClearAllChildren()
	for name_, value in pairs({ Look = spec.look, Scale = spec.scale, RootHeight = rig.height, BodyFrame = at * moves.Body, Awake = awake or nil }) do
		model:SetAttribute(name_, value)
	end
	for _, p in ipairs(rig.parts) do
		if not (hd and p:IsDescendantOf(hd)) then
			p.Parent = model
		end
	end
	if hd then
		hd.Parent = model
	else
		local function wait(n) -- модель ещё качается: переодеваем один раз, когда она есть
			local store = ServerStorage:FindFirstChild("HDModels")
			if store and store:FindFirstChild(name) then
				fillSleeper(model, spec, at, n, awake)
			else
				later(model, n, wait)
			end
		end
		later(model, try, wait)
	end
	figure:Destroy()
end

function Monsters.sleeper(kind, at, folder)
	local spec = Rules.Monsters[kind]
	local model = Instance.new("Model")
	model.Name = spec.name
	model.Parent = folder
	fillSleeper(model, spec, at, 1)
	return model
end

local SELLER = table.clone(Rules.Monsters.TrollKing) -- без короны: её носит только сам король (decorate)
-- Огр-оружейник за прилавком: тело прежнего мостового тролля, поверх кожаный фартук и перевязь. Дышит и поднимает голову
-- у клиента (ArenaHub).
function Monsters.seller(at, folder)
	local model = Instance.new("Model")
	model.Name = "OgreSeller"
	model.Parent = folder
	fillSleeper(model, SELLER, at, 1, true)
	return model
end

function Monsters.alive(m)
	return not m.dead and m.hum.Health > 0 and m.model.Parent ~= nil
end

-- Против группы: урон и темп по ArenaRules.bossScale (здоровье уже передано в spawn)
local GROUP_STEADY = 0.9
function Monsters.scale(m, scale)
	local spec = table.clone(m.spec)
	if spec.behavior ~= "slam" then -- круг голема и так бьёт всех разом: с ростом урона вчетвером было труднее, чем одному (отчёт dot 315)
		spec.damage *= scale.damage
	end
	spec.sweepDamage = spec.sweepDamage and spec.sweepDamage * scale.damage
	spec.cooldown *= scale.tempo
	m.spec, m.grouped = spec, true
end

-- Удар оружием Арены. dir — направление удара по земле. Возвращает нанесённый урон и подпись ("light"/"crit"/…) не меняет.
function Monsters.damage(m, amount, dir, knockKind, sprint, who)
	if not Monsters.alive(m) or m.asleep or m.immune then -- immune: ходячий город в воздухе
		return 0
	end
	local now = os.clock()
	who = who or m
	if not Combat.canHitAgain(m.hits[who] or -math.huge, now) then
		return 0
	end
	m.hits[who] = now
	local spec = m.spec
	if now < m.exposedUntil then
		amount *= spec.exposedMult or 1 -- голем открыт после удара о землю
	elseif spec.stunnedMult and now < m.stunUntil and not m.dashUntil then
		amount *= spec.stunnedMult -- кабан оглушён после промаха
	end
	amount = math.floor(amount + 0.5)
	local dealt = math.min(amount, m.hum.Health)
	m.lastHurt = now
	m.hum:TakeDamage(amount)
	show(m, "HurtAt", workspace:GetServerTimeNow())
	if m.ogre then
		m.ogre:struck(now, who)
	end

	-- Тычок: на миг скорость задаёт удар. Разбег кабана и замах великана тычок не сбивает.
	local side, up = Combat.knockSpeed(knockKind, sprint, spec.weight, false)
	if m.grouped then
		if now < m.steadyUntil then
			return dealt, amount
		elseif side > 0.5 or up > 0.5 then
			m.steadyUntil = now + GROUP_STEADY
		end
	end
	if (side > 0.5 or up > 0.5) and not m.dashUntil and not (m.windupUntil and spec.weight >= 0.7) and not (m.ogre and m.ogre:busy()) then
		m.stunUntil = math.max(m.stunUntil, now + Config.Hero.knock.duration)
		stopWindup(m)
		clearTelegraph(m)
		push(m, dir * side + Vector3.new(0, up, 0), Config.Hero.knock.duration)
	end
	return dealt, amount
end

-- Ярость: время зала вышло. Существо краснеет и несётся на героя, гибель героя считает Trials.
function Monsters.enrage(m)
	if not Monsters.alive(m) then
		return
	end
	for _, p in ipairs(m.model:GetDescendants()) do
		if p:IsA("BasePart") then
			p.Color = Color3.fromRGB(220, 40, 30)
		end
	end
	if m.model:FindFirstChild("HD") then -- подробную модель цветом не покрасить: красная плёнка поверх
		local glow = Instance.new("Highlight")
		glow.Name = "RageGlow"
		glow.FillColor = Color3.fromRGB(230, 40, 25)
		glow.FillTransparency = 0.5
		glow.OutlineColor = Color3.fromRGB(255, 90, 50)
		glow.DepthMode = Enum.HighlightDepthMode.Occluded
		glow.Adornee = m.model
		glow.Parent = m.model
	end
	m.headColor = m.head.Color
	show(m, "Rage", true)
	show(m, "StunUntil", nil)
	m.stunUntil = 0
	m.raging = true
	m.hum.WalkSpeed = m.spec.speed * 2
end

function Monsters.destroy(m)
	if m.ogre then
		m.ogre:stop()
	end
	clearTelegraph(m)
	if Minds[m.spec.look] and Minds[m.spec.look].clear then
		Minds[m.spec.look].clear(m)
	end
	if m.model.Parent then
		m.model:Destroy()
	end
	m.dead = true
end

------------------------------------------------------------------
-- Поведение
------------------------------------------------------------------
local tools -- приёмы, общие для боссов со своим модулем (Minds): заполняются ниже
local function leaderAlive(m)
	for _, o in ipairs(m.pack) do
		if o ~= m and o.spec.leader and Monsters.alive(o) then
			return o
		end
	end
	return nil
end

-- api: { damageHero(player, amount, model, fromPos, opts), broadcast(model, position, label) }
local shoved = setmetatable({}, { __mode = "k" }) -- [корень героя] = до какого времени его несёт от удара
local SHOVED = Config.Hero.knock.duration + 0.3 -- отброс и запас на пинг: толчок живёт на клиенте
-- from — откуда пришёл удар: от этого места героя отбросит. Без него — от самого существа.
-- drag — вместо отброса тащит: { velocity, time }, крюк йети
local function hitHero(m, hero, damage, api, from, knock, drag)
	knock = knock or m.spec.knock
	local result = api.damageHero(hero.player, math.max(1, math.floor(damage + 0.5)), m.model, from or m.root.Position, {
		kind = (knock == "strong" or knock == "huge") and "heavy" or "light",
		knock = knock,
		drag = drag,
	})
	local landed = result == "hit" or result == "blocked"
	if landed then -- увернулся или неуязвим: его не толкнуло
		shoved[hero.root] = os.clock() + SHOVED + (drag and drag.time or 0)
	end
	return landed
end

-- Волк не лезет под ноги герою: там его закрывает от игрока сам герой. Укусил (BITE_HOLD — бросок доигрывается на
-- месте), коротко отскочил к BACK_UNTIL, переступил вбок и бьёт снова. На 28 студах в секунду задом наперёд его корёжило. Время между укусами прежнее.
local BITE_HOLD, BACK_UNTIL = 0.28, 0.7
local BACK_SPEED, CIRCLE_SPEED = 0.45, 0.4 -- доли обычной скорости
local NEAR, CIRCLE = 3.5, 5.5 -- на сколько подходит к герою и на сколько от него кружит
local BACK_TURN, SIDE_TURN = math.rad(12), math.rad(50) -- отходит почти прямо назад: под большим углом он ехал боком

local function pace(m, k)
	local speed = m.spec.speed * (m.raging and 2 or k)
	if m.hum.WalkSpeed ~= speed then
		m.hum.WalkSpeed = speed
	end
end

local function turned(v, a) -- поворот по земле на угол a
	local c, s = math.cos(a), math.sin(a)
	return Vector3.new(v.X * c - v.Z * s, 0, v.X * s + v.Z * c)
end

-- Спиной вперёд за край песка не уходит. К герою (near) подходит ближе к стене: иначе у неё волк не доставал бы героя,
-- а меч доставал бы волка (отчёт dot 246)
local function inside(m, goal, near)
	local d, far = m.center and flat(goal - m.center), m.leash and (near and m.leash or m.leash - 3)
	if d and d.Magnitude > far then
		return m.center + d.Unit * far
	end
	return goal
end

-- Остальные раньше заходили прямо в героя и стояли в нём. Теперь держат расстояние: оно меньше дальности удара
local ROOM = { golem = 3.6, troll = 2.6, ogre = 5 }
local BACK_STEP = 0.6 -- пятится медленнее, чем идёт
local rng = Random.new()
local function approach(m, hero, away, dist)
	local room = ROOM[m.spec.look]
	if dist > room then
		pace(m, 1)
		m.hum:MoveTo(hero.root.Position)
	elseif dist < room - 1.5 then
		pace(m, BACK_STEP)
		m.hum:MoveTo(inside(m, m.root.Position + away * 3))
	else
		m.hum:MoveTo(m.root.Position)
	end
end

-- Три быстрых укуса подряд, потом волк отскакивает подальше и вбок, припадает к песку и крадётся, замирая, — и
-- срывается в бросок (просьба ilias 24.12). Пауза то короче, то длиннее, в среднем прежняя.
local QUICK, SLOW, SERIES = 0.68, 1.4, 3 -- доли spec.cooldown; SLOW — после каждого SERIES-го укуса
local FAR_SPEED, FAR_TURN, FAR_UNTIL = 1.25, math.rad(75), 0.95 -- после серии разворачивается и убегает
local SNEAK, SNEAK_FROM, SNEAK_TO = 0.32, 5.8, 26 -- доля скорости и расстояния до героя, на которых крадётся
local RUSH, RUSH_LEAD, RUSH_TIME = 1.25, 0.3, 0.55 -- бросок: скорость, за сколько до укуса сорвётся и сколько длится
local function stalk(m, on)
	if (m.stalking or false) ~= on then
		m.stalking = on
		show(m, "Stalk", on)
	end
end

local function running(hero)
	if os.clock() < (shoved[hero.root] or 0) then -- его отбросило, а не он бежит
		return false
	end
	local v = hero.root.AssemblyLinearVelocity
	return v ~= nil and flat(v).Magnitude > 6
end

-- Где герой будет через t секунд: боссы целят с упреждением. Считаем от места, где он на экране игрока
local function lag(hero)
	local p = hero.player
	return Rules.lag(typeof(p) == "Instance" and p:IsA("Player") and p:GetNetworkPing() or 0)
end
local function ahead(m, hero, t)
	local b, h = m.root.Position, hero.root.Position
	if not running(hero) then
		return h
	end
	t += lag(hero)
	local v = hero.root.AssemblyLinearVelocity
	local x, z = Rules.ahead(b.X, b.Z, h.X, h.Z, v.X, v.Z, t)
	return Vector3.new(x, h.Y, z)
end

-- Достал ли удар: inside(место) — в опасной ли зоне. Герой цел, если вышел хотя бы на экране игрока: сервер видит его позади
local function caught(hero, inside)
	local h = hero.root.Position
	if not inside(h) then
		return false
	end
	return not running(hero) or inside(h + flat(hero.root.AssemblyLinearVelocity) * lag(hero))
end

-- У стоящего героя сбавляет ход: раньше влетал в замах на полной скорости и вставал как вкопанный.
-- За убегающим гонится в полную силу, иначе от волка можно просто уйти
local function ease(hero, dist)
	if running(hero) then
		return 1
	end
	return math.clamp((dist - 3) / 6, 0.45, 1)
end

-- Где волк, пока не кусает. away — от героя к волку, единичный
local LATE = 2 -- столько секунд волк пробует догнать по-своему
local function prowl(m, now, hero, away, dist)
	local side = m.side or 1
	local sneaks = not m.raging and now >= m.retreatUntil and now < m.nextAttack - RUSH_LEAD and dist > SNEAK_FROM and dist < SNEAK_TO
	if m.stalking and not sneaks then
		m.rushUntil = now + RUSH_TIME
	end
	stalk(m, sneaks)
	if sneaks then
		local beat = (now + m.attacks * 0.37) % 0.8 -- крадётся, замер с поднятой лапой, снова крадётся
		if beat > 0.55 then
			m.hum:MoveTo(m.root.Position)
		else
			pace(m, SNEAK)
			m.hum:MoveTo(inside(m, hero.root.Position + turned(away, side * 0.7) * NEAR, true))
		end
	elseif now < (m.rushUntil or 0) and dist > NEAR and not m.raging then
		pace(m, RUSH * ease(hero, dist))
		m.hum:MoveTo(inside(m, hero.root.Position + away * NEAR, true))
	elseif now < m.backAt then
		m.hum:MoveTo(m.root.Position)
	elseif now < m.retreatUntil then
		local far = m.attacks % SERIES == 0
		pace(m, far and FAR_SPEED or BACK_SPEED)
		if not far and hero.player == m.bitten then
			m.retreat = away -- герой бежит — волк пятится от него самого, а не от места укуса
		end
		m.hum:MoveTo(inside(m, m.root.Position + turned(m.retreat or away, side * (far and FAR_TURN or BACK_TURN)) * 10))
	elseif now < m.nextAttack - 0.15 and dist < CIRCLE + 1 then
		pace(m, CIRCLE_SPEED)
		m.hum:MoveTo(inside(m, hero.root.Position + turned(away, side * SIDE_TURN) * CIRCLE))
	else
		-- издалека бежит дугой, стая расходится: у каждого волка свой бок (flank). За убегающим гонится прямо
		pace(m, ease(hero, dist))
		if #m.pack > 1 and now - math.max(m.nextAttack, m.arcUntil) > LATE and dist > NEAR then
			-- герой бегает кругами, и волк стаи бежит за ним по своему кругу, не приближаясь: срезаем наперерез
			local ahead = flat(hero.root.AssemblyLinearVelocity) * math.min(dist / m.spec.speed, 1)
			m.hum:MoveTo(inside(m, hero.root.Position + ahead, true))
			return
		end
		local arc = m.flank ~= 0 and m.flank or side * SIDE_TURN
		m.hum:MoveTo(inside(m, hero.root.Position + turned(away, arc * math.clamp((dist - (now < m.arcUntil and 3 or 7)) / 5, 0, 1)) * NEAR, true))
	end
end

-- Кабан ждёт разбега, а не бодается вплотную: тяжело рысит вокруг героя, всегда рылом вперёд. Вбок не ходит, а
-- заворачивает по дуге; перед разбегом сбавляет ход и доворачивается на героя (просьба ilias 25.12)
local TROT = 0.8 -- доля скорости: в среднем та же, что была у рывков вбок с остановками
local TROT_TURN = 2.6 -- быстрее не поворачивает, рад/с
local TROT_ROOM = 14 -- ближе этого дуга уводит прочь: до разбега герою его просто так не достать
local AIM, AIM_PACE = 0.4, 0.6 -- за столько секунд до разбега доворачивается на героя, доля скорости
local FLIP = { 2.4, 4 } -- раз в столько секунд заходит с другого бока
local function trot(m, now, hero, away, dist)
	local look = flat(m.root.CFrame.LookVector)
	if not m.trotAt or now - m.trotAt > 0.4 then -- начал дугу: бок тот, к которому уже повёрнут
		m.heading = look.Magnitude > 0.1 and look.Unit or -away
		m.trotSide = away:Cross(m.heading).Y > 0 and -1 or 1
		m.trotFlip = now + rng:NextNumber(FLIP[1], FLIP[2])
		m.trotAt = now
	end
	if now >= m.trotFlip then
		m.trotSide = -m.trotSide
		m.trotFlip = now + rng:NextNumber(FLIP[1], FLIP[2])
	end
	local far = dist > m.spec.range -- далеко: бежит к герою, но и тут заворачивает, а не крутится на месте
	local pos, aims = m.root.Position, far or now > m.nextAttack - AIM
	local want = -away
	if not aims then
		want = turned(away, m.trotSide * math.rad(90 - 35 * math.clamp((TROT_ROOM - dist) / 6, -0.5, 1)))
		local goal = flat(inside(m, pos + want * 6) - pos) -- у стены заворачивает вдоль неё
		want = goal.Magnitude > 0.5 and goal.Unit or -away
	end
	local most = TROT_TURN * math.clamp(now - m.trotAt, 0, 0.2)
	local off = math.atan2(m.heading.X * want.Z - m.heading.Z * want.X, m.heading:Dot(want))
	m.heading = turned(m.heading, math.clamp(off, -most, most))
	m.trotAt = now
	pace(m, far and 1 or aims and (dist < 8 and 0.15 or AIM_PACE) or TROT)
	m.hum:MoveTo(pos + m.heading * 5)
end

-- Замахнувшись на бегущего, волк через раз бежит за ним и встаёт только перед самым укусом: раньше его можно было
-- водить кругами без риска. Рывок и спринт по-прежнему уводят из-под укуса
local CHASE, CHASE_STOP = 1.45, 0.1 -- доля скорости; за столько до укуса уже не догоняет
local CHASE_MAX = 19 -- герой быстрее: это спринт или рывок
local function chases(m, hero)
	return m.spec.look == "wolf" and m.attacks % 2 == 1 and running(hero) and flat(hero.root.AssemblyLinearVelocity).Magnitude < CHASE_MAX
end
local function chase(m, now, hero)
	if not m.chasing then
		return
	end
	if now < m.windupUntil - CHASE_STOP and chases(m, hero) then
		pace(m, CHASE)
		m.hum:MoveTo(inside(m, hero.root.Position, true))
	else
		m.chasing = false
		m.hum:MoveTo(m.root.Position)
	end
end

local SWEEP_BACK = 1 -- удар по дуге достаёт и чуть позади великана, метка это показывает

-- Очередь ударов стаи: попадания по одному герою разведены на m.spread секунд (TrialRules.Levels), иначе от двух
-- ударов сразу не увернуться (отчёт dot 278). Кабан занимает весь разбег. Очередь не хранится: смотрим, кто замахнулся
-- сейчас, поэтому отменённый удар и погибший волк её не держат. Возвращает, когда можно начать замах, или nil — уже сейчас.
local QUEUE_KEEP, QUEUE_NEAR = 2, 2 -- очередь ждущего держим столько секунд и пока он не дальше стольких студов от удара
-- Удар по площади достаёт и чужого героя: стоит ли он в зоне удара o (или встал бы, если o ударит сейчас)
local function inArea(o, hero, sweep)
	local spec = o.spec
	local far = spec.behavior == "charge" and Combat.dashLength(spec.dashSpeed, spec.dashTime)
		or spec.behavior == "slam" and spec.radius
		or sweep and spec.sweepRadius
	if not far then
		return false
	end
	local from = o.dashUntil and o.dashFrom or o.windupUntil and o.strikePos or o.root.Position
	local d = flat(hero.root.Position - from)
	if spec.behavior == "charge" and (o.windupUntil or o.dashUntil) then
		local along = d:Dot(o.dashDir)
		return along > -3 and along < far + 3 and (d - o.dashDir * along).Magnitude < Combat.DASH_WIDTH / 2 + 1
	end
	return d.Magnitude <= far + 1
end

local function waitTurn(m, now, hero, heroes)
	if not m.spread or m.raging then
		return nil
	end
	local spec = m.spec
	local sweep = spec.sweepEvery and (m.attacks + 1) % spec.sweepEvery == 0
	local lead = sweep and spec.sweepWindup or spec.windup
	local from = now + lead
	local till = from + (spec.behavior == "charge" and spec.dashTime or 0)
	local free = nil
	for _, o in ipairs(m.pack) do
		local same = o.target == hero.player
		if o == m or not Monsters.alive(o) then
			continue
		elseif not same and (o.windupUntil or o.dashUntil) then
			same = inArea(o, hero, o.sweep)
			for _, h in ipairs(same and {} or heroes) do -- или наш удар по площади заденет того, кого бьёт o
				same = same or h.player == o.target and inArea(m, h, sweep)
			end
		end
		if not same then
			continue
		end
		-- кто ждёт дольше и стоит рядом, бьёт раньше: иначе за бегущим героем один волк кружил бы весь бой
		if o.queued and o.target == hero.player and now - o.queued < QUEUE_KEEP and o.queued < (m.queued or now) and now >= o.stunUntil
			and flat(hero.root.Position - o.root.Position).Magnitude <= o.spec.range + QUEUE_NEAR then
			free = math.max(free or 0, now + 0.1, o.nextAttack + 0.05)
		end
		if o.windupUntil or o.dashUntil then
			local first = o.windupUntil or now
			local last = o.dashUntil or o.windupUntil + (o.spec.behavior == "charge" and o.spec.dashTime or 0)
			if from < last + m.spread - 1e-6 and till > first - m.spread + 1e-6 then
				free = math.max(free or 0, last + m.spread - lead)
			end
		end
	end
	return free
end

local function startAttack(m, now, hero)
	local spec = m.spec
	local pos = m.root.Position
	m.head.Color = Color3.fromRGB(200, 60, 50)
	local ground = m.floorY + 0.15
	m.attacks += 1
	m.chasing = chases(m, hero)
	if not m.chasing then
		m.hum:MoveTo(pos)
	end
	m.bite = nil
	m.strikePos = pos -- удар придёт туда, где нарисована метка
	if spec.behavior == "charge" then
		-- Направление разбега выбрано сейчас и больше не меняется: от него уходят шагом в сторону
		local d = flat(hero.root.Position - pos)
		m.dashDir = d.Magnitude > 0.1 and d.Unit or flat(m.root.CFrame.LookVector).Unit
		local len = Combat.dashLength(spec.dashSpeed, spec.dashTime)
		m.dashFrom, m.dashLen, m.dashDone = pos, len, 0
		local mid = Vector3.new(pos.X, ground, pos.Z) + m.dashDir * (len / 2)
		telegraphPart(m, Vector3.new(Combat.DASH_WIDTH, 0.2, len), CFrame.lookAt(mid, mid + m.dashDir))
		m.root.CFrame = CFrame.lookAt(pos, pos + m.dashDir)
		windup(m, now, "charge", spec.windup)
		m.nextAttack = now + spec.cooldown
	elseif spec.behavior == "slam" then
		local r = spec.radius
		telegraphPart(m, Vector3.new(0.2, r * 2, r * 2),
			CFrame.new(pos.X, ground, pos.Z) * CFrame.Angles(0, 0, math.rad(90)), Enum.PartType.Cylinder)
		windup(m, now, "slam", spec.windup)
		m.nextAttack = now + spec.cooldown
	elseif spec.sweepEvery and m.attacks % spec.sweepEvery == 0 then
		-- Удар дубиной по дуге: прямоугольник перед великаном, за спиной безопасно
		local d = flat(hero.root.Position - pos)
		local look = d.Magnitude > 0.1 and d.Unit or flat(m.root.CFrame.LookVector).Unit
		m.sweepLook = look
		m.root.CFrame = CFrame.lookAt(pos, pos + look)
		local r = spec.sweepRadius
		local mid = Vector3.new(pos.X, ground, pos.Z) + look * ((r - SWEEP_BACK) / 2)
		telegraphPart(m, Vector3.new(r * 2, 0.2, r + SWEEP_BACK), CFrame.lookAt(mid, mid + look))
		m.sweep = true
		windup(m, now, "sweep", spec.sweepWindup)
		m.nextAttack = now + spec.cooldown + 0.6
	else
		m.bite = hero.player -- замах видел он: другому этот удар не достанется
		windup(m, now, "melee", spec.windup)
		local wolf = spec.look == "wolf"
		m.nextAttack = now + spec.cooldown * (not wolf and 1 or m.attacks % SERIES == 0 and SLOW or QUICK)
		if wolf then
			stalk(m, false)
			m.rushUntil = 0
		end
	end
end

-- hero — цель удара; heroes — все живые: удар по площади достаёт каждого, кто в ней стоит
-- Прыжком волк на экране дотягивается до бегущего и секунду стоит впереди корня (CreepLife: REACH, SLIP_*). Меч касается
-- волка, а до корня дальше предела, и удар пропадал. Поэтому место для удара по нему — ближнее из двух: корень или где
-- волк виден. Урон и попадания самого волка считаются по-прежнему от корня
local LEAP, LEAP_FROM, LEAP_LAG = 5, 5.5, 2 -- дальше не дотягивается; с какого расстояния; на экране волк отстаёт
local LEAP_POSE = 2 -- и ещё на столько тело впереди корня в самой позе прыжка (BeastPose, POUNCE и HOOK)
local LEAP_STAY, LEAP_BACK = 0.8, 8 -- стоит (с запасом на пинг), потом отходит к корню
local function leapt(m, now, hero)
	local d = flat(hero.root.Position - m.root.Position)
	local len = math.clamp(d.Magnitude + (running(hero) and LEAP_LAG or 0) - LEAP_FROM * m.spec.scale, 0, LEAP)
	len = len > 0.1 and len + LEAP_POSE or 0
	m.leap = len > 0.1 and { at = now, from = m.root.Position, dir = d.Unit, len = len } or nil
end
local function seenAt(m, pos, now)
	local leap = m.leap
	if not leap or now < leap.at then
		return pos
	end
	local len = leap.len - math.max(0, now - leap.at - LEAP_STAY) * LEAP_BACK - math.max(0, flat(pos - leap.from):Dot(leap.dir))
	if len <= 0 then
		return pos
	end
	return pos + leap.dir * len
end
-- Игрок бьёт по тому, что видит, а видит он прошлое: пока картинка дошла и удар вернулся, волк на сервере уже отошёл.
-- Поэтому смотрим и на то место, где существо было ago секунд назад. ago считает сервер, не дальше PAST
local PAST = 0.35
function Monsters.hitPoint(m, from, now, ago)
	local best = m.root.Position
	local function try(pos)
		if flat(pos - from).Magnitude < flat(best - from).Magnitude then
			best = pos
		end
	end
	try(seenAt(m, best, now))
	local at = now - math.clamp(ago or 0, 0, PAST)
	local a, b = nil, nil -- соседние отметки вокруг нужного мига
	for _, p in ipairs(m.trail) do
		if p.t <= at then
			a = p
		elseif not b then
			b = p
		end
	end
	if a then
		local pos = b and a.pos:Lerp(b.pos, (at - a.t) / (b.t - a.t)) or a.pos
		try(seenAt(m, pos, at))
	end
	return best
end

local function finishAttack(m, now, hero, heroes, api)
	local spec = m.spec
	local pos = m.root.Position
	local strikePos = m.strikePos or pos
	if spec.behavior ~= "charge" then -- полоса кабана лежит до конца разбега: урон идёт всё это время
		clearTelegraph(m)
		show(m, "StrikeAt", workspace:GetServerTimeNow())
	end
	if spec.behavior == "charge" then
		m.dashUntil = now + spec.dashTime
		show(m, "DashUntil", workspace:GetServerTimeNow() + spec.dashTime)
		m.dashHit, m.gored = {}, false
		m.dashNow, m.dashSeen = 0, { { t = now, done = 0 } }
		push(m, m.dashDir * spec.dashSpeed, spec.dashTime)
	elseif spec.behavior == "slam" then
		for _, h in ipairs(heroes) do
			if math.abs(h.root.Position.Y - pos.Y) < 10 and caught(h, function(p)
				return flat(p - strikePos).Magnitude <= spec.radius
			end) then
				hitHero(m, h, spec.damage, api)
			end
		end
		m.exposedUntil = now + spec.exposed
		show(m, "ExposedUntil", workspace:GetServerTimeNow() + spec.exposed)
		api.broadcast(m.model, strikePos, "slam")
	elseif m.sweep then
		m.sweep = false
		local look = m.sweepLook
		for _, h in ipairs(heroes) do
			if caught(h, function(p)
				local d = flat(p - strikePos)
				local along = d:Dot(look)
				return along >= -SWEEP_BACK and along <= spec.sweepRadius and (d - look * along).Magnitude <= spec.sweepRadius
			end) then
				hitHero(m, h, spec.sweepDamage, api)
			end
		end
		api.broadcast(m.model, strikePos, "slam")
	else
		if spec.look == "wolf" then
			leapt(m, now, hero)
		end
		local function bitten(p)
			return (p - pos).Magnitude <= spec.range + 1.5
		end
		if spec.look == "wolf" and bitten(hero.root.Position) or spec.look ~= "wolf" and caught(hero, bitten) then
			local leader = not spec.leader and leaderAlive(m)
			local mult = leader and leader.spec.howlMult or 1
			hitHero(m, hero, spec.damage * mult, api)
		end
		if spec.look == "wolf" then
			m.backAt, m.retreatUntil = now + BITE_HOLD, now + (m.attacks % SERIES == 0 and FAR_UNTIL or BACK_UNTIL - 0.05)
			m.arcUntil = m.retreatUntil + 0.8
			m.side = -(m.side or 1)
			local off = flat(pos - hero.root.Position)
			m.bitten = hero.player
			m.retreat = off.Magnitude > 0.1 and off.Unit or nil -- отходит от того, кого кусал, даже если тот погиб или вышел
		end
	end
end

-- Бой огра (Server/OgreFight): чем он на Арене отличается от лагеря
function ogreFight(m)
	return OgreFight.new({
		model = m.model, root = m.root, hum = m.hum,
		hit = function(h, mult, extra)
			return hitHero(m, h, m.spec.damage * mult, m.api, extra.from, extra.knock)
		end,
		mark = function(at, radius)
			telegraphPart(m, Vector3.new(0.2, radius * 2, radius * 2),
				CFrame.new(at.X, m.floorY + 0.15, at.Z) * CFrame.Angles(0, 0, math.rad(90)), Enum.PartType.Cylinder)
		end,
		sharp = true, -- на Арене замахи короче и идут за героем (OgreRules.Sharp)
		ahead = function(h, t)
			return ahead(m, h, t)
		end,
		aim = function(at, locked) -- красный круг едет за героем, замер — вспыхнул
			if m.telegraph then
				m.telegraph.CFrame += Vector3.new(at.X - m.telegraph.Position.X, 0, at.Z - m.telegraph.Position.Z)
				m.telegraph.Transparency = locked and 0.15 or 0.45
			end
		end,
		flash = function()
			local glow = Instance.new("Highlight")
			glow.Name = "LockGlow"
			glow.FillColor, glow.FillTransparency = Color3.fromRGB(255, 120, 70), 0.4
			glow.OutlineColor = Color3.fromRGB(255, 235, 200)
			glow.DepthMode = Enum.HighlightDepthMode.Occluded
			glow.Adornee = m.model
			glow.Parent = m.model
			Debris:AddItem(glow, 0.3)
		end,
		take = function()
			local circle = m.telegraph
			m.telegraph = nil
			return circle
		end,
		unmark = function()
			clearTelegraph(m)
		end,
		warn = function(on)
			m.head.Color = on and Color3.fromRGB(200, 60, 50) or m.headColor
		end,
		caught = caught,
		onGround = function(root)
			return math.abs(root.Position.Y - m.root.Position.Y) < 10
		end,
		say = function(at, label)
			m.api.broadcast(m.model, at, label)
		end,
		rage = function()
			return m.spec.cooldown / Rules.Monsters[m.kind].cooldown -- против группы бьёт чаще (Monsters.scale)
		end,
	}, os.clock())
end

-- За кем идёт существо: ближний герой. Уже выбранного меняет, только когда другой заметно ближе, иначе вертелось бы
-- между двумя. Начатый удар цель не меняет. Стая расходится: номер волка сдвигает, кого он берёт первым.
local KEEP_TARGET = 7
local function pickHero(m, heroes)
	local best, bestDist = nil, math.huge
	for i, h in ipairs(heroes) do
		local d = flat(h.root.Position - m.root.Position).Magnitude
		if m.windupUntil and m.target == h.player then
			return h
		elseif m.target == h.player then
			d -= KEEP_TARGET
		elseif not m.target and #m.pack > 1 then
			d += (i + (table.find(m.pack, m) or 0)) % #heroes * KEEP_TARGET
		end
		if d < bestDist then
			best, bestDist = h, d
		end
	end
	m.target = best and best.player
	return best
end

tools = { show = show, stun = stun, windup = windup, stopWindup = stopWindup, push = push, telegraph = telegraphPart, clear = clearTelegraph, hit = hitHero,
	ahead = ahead, caught = caught }

-- Один шаг мысли существа (раз в 0.1 с). heroes: живые герои боя { player, root }.
function Monsters.think(m, now, heroes, api)
	if not Monsters.alive(m) or m.asleep then
		return
	end
	if not m.root.Parent then
		m.hum.Health = 0
		return
	end
	local spec = m.spec
	local pos = m.root.Position

	table.insert(m.trail, { t = now, pos = pos })
	if #m.trail > 6 then
		table.remove(m.trail, 1)
	end

	-- Провалился сквозь пол или вылетел за край арены: вернуть на место
	local sunk = pos.Y < m.floorY - 8
	local out = sunk or m.center and flat(pos - m.center).Magnitude > m.leash + 6
	if out and not sunk and m.dashUntil and m.dashFrom then
		-- кабан вылетел на разбеге: встаёт, но сначала досчитываем, кого задел (отчёт dot 301), домой вернётся после
		if m.shove then
			m.shove:Destroy()
			m.shove = nil
		end
		m.root.AssemblyLinearVelocity = Vector3.zero
		m.dashUntil = math.min(m.dashUntil, now)
	elseif m.home and out then
		m.dashUntil = nil
		show(m, "DashUntil", nil)
		if m.shove then -- толчок разбега живёт до своего срока и бросал кабана ещё раз, уже из дома
			m.shove:Destroy()
			m.shove = nil
		end
		clearTelegraph(m)
		table.clear(m.trail) -- прошлое место осталось за краем
		m.leap = nil
		m.root.AssemblyLinearVelocity = Vector3.zero
		m.model:PivotTo(CFrame.new(m.home + Vector3.new(0, 4, 0)))
		return
	end

	local mind = Minds[spec.look]
	if mind then
		return mind.think(m, now, heroes, pickHero(m, heroes), api, tools)
	end

	-- Разбег кабана
	if m.dashUntil then
		local dir = m.dashDir
		m.dashNow = math.max(m.dashNow, (pos - m.dashFrom):Dot(dir))
		local done = math.max(m.dashDone, Combat.dashSeen(m.dashSeen, now, m.dashNow))
		for _, h in ipairs(heroes) do
			local d = h.root.Position - m.dashFrom
			if not m.dashHit[h.player] and Combat.inDash(d.X, d.Z, h.root.Position.Y - pos.Y, dir.X, dir.Z, m.dashDone, done, m.dashLen) and caught(h, function(p)
				local o = p - m.dashFrom
				return math.abs(o.X * dir.Z - o.Z * dir.X) <= Combat.DASH_WIDTH / 2
			end) then
				m.dashHit[h.player] = true
				-- отбрасывает ровно по ходу разбега, где бы на полосе герой ни стоял
				m.gored = hitHero(m, h, spec.damage, api, h.root.Position - dir * 6) or m.gored
			end
		end
		m.dashDone = done
		if now >= m.dashUntil + Combat.DASH_SEEN then
			m.dashUntil = nil
			clearTelegraph(m)
			-- Промахнулся или герой увернулся — оглушён надолго; попал — встаёт быстро
			stun(m, now, m.gored and spec.stun * 0.4 or spec.stun)
			api.broadcast(m.model, pos, "stun")
		end
		return
	end

	-- Тролль лечится, если его давно не били
	if spec.regen and now - m.lastHurt >= spec.regenDelay and m.hum.Health < m.hum.MaxHealth then
		m.hum.Health = math.min(m.hum.MaxHealth, m.hum.Health + m.hum.MaxHealth * spec.regen * 0.1)
	end

	if now < m.stunUntil then
		stalk(m, false)
		return
	end
	local hero = pickHero(m, heroes)
	if not hero then
		m.hum:MoveTo(pos)
		stopWindup(m)
		if m.ogre then
			m.ogre:stop()
		end
		clearTelegraph(m)
		return
	end
	if m.ogre then
		m.api = api
		if not m.ogre:step(now, heroes, { player = hero.player, root = hero.root }) then
			local off = flat(pos - hero.root.Position)
			approach(m, hero, off.Magnitude > 0.1 and off.Unit or Vector3.xAxis, off.Magnitude)
		end
		return
	end

	if m.windupUntil then
		if m.bite and m.bite ~= hero.player then -- тот, на кого замахнулись, погиб или вышел: новый замах с начала
			m.bite = nil
			stopWindup(m)
			clearTelegraph(m)
			m.nextAttack = now + 0.4
		elseif now >= m.windupUntil then
			m.bite = nil
			stopWindup(m)
			finishAttack(m, now, hero, heroes, api)
		else
			chase(m, now, hero)
		end
		return
	end

	local toHero = flat(hero.root.Position - pos)
	local dist = toHero.Magnitude
	if now < m.retreatUntil then
		prowl(m, now, hero, dist > 0.1 and -toHero.Unit or Vector3.xAxis, dist)
		return
	end
	local ready = dist <= spec.range and now >= m.nextAttack
	local turn = ready and waitTurn(m, now, hero, heroes)
	if turn then
		m.queued = m.queued and now - m.queued < QUEUE_KEEP and m.queued or now
		m.nextAttack = math.max(turn, now + 0.05) -- до своей очереди кружит, а не стоит
		ready = false
	end
	if ready then
		m.queued = nil
		startAttack(m, now, hero)
	elseif spec.behavior == "charge" then
		trot(m, now, hero, dist > 0.1 and -toHero.Unit or Vector3.xAxis, dist)
	elseif spec.look == "wolf" then
		prowl(m, now, hero, dist > 0.1 and -toHero.Unit or Vector3.xAxis, dist)
	else
		approach(m, hero, dist > 0.1 and -toHero.Unit or Vector3.xAxis, dist)
	end
end

return Monsters
