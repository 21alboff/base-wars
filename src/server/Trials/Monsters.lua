-- ModuleScript "Monsters" -> ServerScriptService.Server.Trials
-- Существа Коридора испытаний. Это копии существ лагерей (Heroes/Creeps) со своим кодом и своими числами
-- (TrialRules.Monsters): лагеря матча можно переделывать как угодно, Коридор от этого не ломается.
-- Пол в залах ровный, поэтому высота земли одна на весь зал (floorY).
--
-- Каждая атака видна заранее, и от каждой есть ответ:
--   волк     — голова краснеет перед укусом; после укуса отскакивает назад; стая заходит с боков;
--   вожак    — пока жив, стая кусает больнее;
--   кабан    — красная полоса на полу, по ней разбег; шагнул в сторону — кабан оглушён и получает больше урона;
--   голем    — красный круг, удар о землю; после удара открыт и получает двойной урон;
--   тролль   — лечится, если его не бить; каждый третий удар дубиной по широкой дуге впереди (красный прямоугольник).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Combat = require(Shared:WaitForChild("HeroCombat")).new(Config)
local Rules = require(Shared:WaitForChild("TrialRules"))
local TrialBosses = require(Shared:WaitForChild("TrialBosses"))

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

-- asleep: спящая фигура в зале до боя — только картинка, без Humanoid и сварки, стоит на якоре
local function finishModel(model, root, spec, hipHeight, asleep)
	model.PrimaryPart = root
	-- по этим числам Shared.TrialBosses раскладывает части спящего и поднимает их
	model:SetAttribute("Look", spec.look)
	model:SetAttribute("Scale", spec.scale)
	model:SetAttribute("RootHeight", hipHeight + root.Size.Y / 2)
	if asleep then
		for _, p in ipairs(model:GetChildren()) do
			p.Anchored = true
			p.CanQuery = false
		end
		return nil
	end
	for _, p in ipairs(model:GetChildren()) do
		if p ~= root and p:IsA("BasePart") then
			local w = Instance.new("WeldConstraint")
			w.Part0 = root
			w.Part1 = p
			w.Parent = p
		end
	end
	local hum = Instance.new("Humanoid")
	hum.HipHeight = hipHeight
	hum.MaxHealth = spec.hp
	hum.Health = spec.hp
	hum.WalkSpeed = spec.speed
	hum.DisplayName = spec.name
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOn
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Viewer
	hum.NameDisplayDistance = 80
	hum.HealthDisplayDistance = 80
	hum.RequiresNeck = false
	hum.BreakJointsOnDeath = false
	hum.Parent = model
	model:SetAttribute("TrialMonster", true)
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
	for _, xz in ipairs({ { -lx, -1.2 }, { lx, -1.2 }, { -lx, 1.2 }, { lx, 1.2 } }) do
		piece(model, "Leg", Vector3.new(0.45 * s, legLen + 0.4 * s, 0.45 * s),
			bodyCf * CFrame.new(xz[1] * s, -(bodySize.Y / 2 - 0.2) * s - legLen / 2, xz[2] * s), fur) -- до самого пола
	end
	local hum = finishModel(model, root, spec, legLen, asleep)
	return model, root, hum, head
end

local function buildGiant(spec, position, asleep)
	local model = Instance.new("Model")
	model.Name = spec.name
	local golem = spec.look == "golem"
	local skin = golem and Color3.fromRGB(120, 118, 112) or Color3.fromRGB(88, 112, 70)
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
		-- ядро в груди и трещины: разгораются, когда голем просыпается
		piece(model, "Core", Vector3.new(1.3, 1.3, 0.2), bodyCf * CFrame.new(0, 0.3, -torso.Z / 2 - 0.06) * CFrame.Angles(0, 0, math.rad(45)), eye, Enum.Material.Neon)
		for _, c in ipairs({ { -1.5, 1.1, 1.7, 35 }, { 1.5, -0.7, 1.9, 50 }, { -1.3, -1.3, 1.3, -40 } }) do
			piece(model, "Crack", Vector3.new(c[3], 0.16, 0.14), bodyCf * CFrame.new(c[1], c[2], -torso.Z / 2 - 0.04) * CFrame.Angles(0, 0, math.rad(c[4])), eye, Enum.Material.Neon)
		end
	else
		piece(model, "Nose", Vector3.new(0.6, 0.9, 0.7), head.CFrame * CFrame.new(0, -0.1, -1.2), skin)
		piece(model, "TuskL", Vector3.new(0.25, 0.6, 0.25), head.CFrame * CFrame.new(-0.6, -0.8, -1.0), Color3.fromRGB(235, 228, 205), Enum.Material.SmoothPlastic)
		piece(model, "TuskR", Vector3.new(0.25, 0.6, 0.25), head.CFrame * CFrame.new(0.6, -0.8, -1.0), Color3.fromRGB(235, 228, 205), Enum.Material.SmoothPlastic)
		piece(model, "Club", Vector3.new(1.1, 5, 1.1), bodyCf * CFrame.new(3.0, -0.6, -1.2) * CFrame.Angles(math.rad(-60), 0, 0), Color3.fromRGB(100, 70, 45), Enum.Material.Wood)
	end
	if spec == Rules.Monsters.TrollKing then -- корона: короля видно сразу
		local gold = Color3.fromRGB(255, 200, 80)
		piece(model, "Crown", Vector3.new(2.3, 0.4, 2.5), head.CFrame * CFrame.new(0, 1.1, 0), gold, Enum.Material.Metal)
		for _, c in ipairs({ { -0.95, -1.05 }, { 0, -1.05 }, { 0.95, -1.05 }, { -0.95, 1.05 }, { 0.95, 1.05 } }) do
			piece(model, "Crown", Vector3.new(0.35, 0.8, 0.3), head.CFrame * CFrame.new(c[1], 1.6, c[2]), gold, Enum.Material.Metal)
		end
	end
	local armW = golem and 1.6 or 1.2
	for _, sx in ipairs({ -1, 1 }) do
		piece(model, "Arm", Vector3.new(armW, torso.Y + 0.8, armW), bodyCf * CFrame.new(sx * (torso.X / 2 + armW / 2), -0.6, 0), skin, mat)
		piece(model, "Leg", Vector3.new(armW + 0.2, legLen + 0.4, armW + 0.2),
			bodyCf * CFrame.new(sx * torso.X / 4, -torso.Y / 2 - legLen / 2 + 0.2, 0), skin, mat)
	end
	local hum = finishModel(model, root, spec, legLen, asleep)
	return model, root, hum, head
end

------------------------------------------------------------------
-- Вспомогательное
------------------------------------------------------------------
local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

local function push(m, velocity, duration)
	local att = Instance.new("Attachment")
	att.Parent = m.root
	local lv = Instance.new("LinearVelocity")
	lv.Attachment0 = att
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.MaxForce = 1e6
	lv.VectorVelocity = velocity
	lv.Parent = m.root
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
	if TrialBosses.isGiant(spec.look) then
		model, root, hum, head = buildGiant(spec, position + lift)
	else
		model, root, hum, head = buildBeast(spec, position + lift)
	end
	if wakeOrder then
		root.Anchored = true
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		local parts = 0
		for _, p in ipairs(model:GetChildren()) do
			parts += p:IsA("BasePart") and 1 or 0
		end
		model:SetAttribute("Parts", parts) -- клиент ждёт, пока доедут все части
		model:SetAttribute("Waking", wakeOrder)
	end
	if hp then
		hum.MaxHealth, hum.Health = hp, hp
	end
	model.Parent = folder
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
		lastHurt = os.clock(),
		lastHit = -math.huge,
		attacks = 0,
		dead = false,
	}
	hum.Died:Connect(function()
		m.dead = true
		clearTelegraph(m)
		for _, p in ipairs(model:GetDescendants()) do
			if p:IsA("BasePart") then
				p.Color = Color3.fromRGB(60, 50, 50)
			end
		end
		task.delay(1.2, function()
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
	m.hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Viewer
	m.root.Anchored = false
	pcall(function()
		m.root:SetNetworkOwner(nil)
	end)
	m.nextAttack = os.clock() + 1.2
	m.lastHurt = os.clock()
end

-- Спящая фигура в зале до боя: груда камня, волк на брюхе, тролль сидя. position — точка на полу.
local DARK_STONE = Color3.fromRGB(52, 54, 58)
function Monsters.sleeper(kind, position, folder)
	local spec = Rules.Monsters[kind]
	local build = TrialBosses.isGiant(spec.look) and buildGiant or buildBeast
	local model = build(spec, position, true)
	local rig = TrialBosses.rig(model)
	for i, cf in ipairs(TrialBosses.pose(rig, 0)) do
		local p = rig.parts[i]
		p.CFrame = rig.ground * cf
		if p.Material == Enum.Material.Neon then -- глаза и трещины погашены
			p.Material, p.Color = Enum.Material.Slate, DARK_STONE
		end
	end
	model.Parent = folder
	return model
end

function Monsters.alive(m)
	return not m.dead and m.hum.Health > 0 and m.model.Parent ~= nil
end

-- Удар оружием Коридора. dir — направление удара по земле. Возвращает нанесённый урон и подпись ("light"/"crit"/…) не меняет.
function Monsters.damage(m, amount, dir, knockKind, sprint)
	if not Monsters.alive(m) or m.asleep then
		return 0
	end
	local now = os.clock()
	if not Combat.canHitAgain(m.lastHit, now) then
		return 0
	end
	m.lastHit = now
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

	-- Тычок: на миг скорость задаёт удар. Разбег кабана и замах великана тычок не сбивает.
	local side, up = Combat.knockSpeed(knockKind, sprint, spec.weight, false)
	if (side > 0.5 or up > 0.5) and not m.dashUntil and not (m.windupUntil and spec.weight >= 0.7) then
		m.stunUntil = math.max(m.stunUntil, now + Config.Hero.knock.duration)
		m.windupUntil = nil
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
	m.headColor = m.head.Color
	m.stunUntil = 0
	m.hum.WalkSpeed = m.spec.speed * 2
end

function Monsters.destroy(m)
	clearTelegraph(m)
	if m.model.Parent then
		m.model:Destroy()
	end
	m.dead = true
end

------------------------------------------------------------------
-- Поведение
------------------------------------------------------------------
local function leaderAlive(m)
	for _, o in ipairs(m.pack) do
		if o ~= m and o.spec.leader and Monsters.alive(o) then
			return o
		end
	end
	return nil
end

-- api: { damageHero(player, amount, model, fromPos, opts), broadcast(model, position, label) }
local function hitHero(m, hero, damage, api)
	api.damageHero(hero.player, math.max(1, math.floor(damage + 0.5)), m.model, m.root.Position, {
		kind = m.spec.knock == "strong" and "heavy" or "light",
		knock = m.spec.knock,
	})
end

local SWEEP_BACK = 1 -- удар по дуге достаёт и чуть позади великана, метка это показывает

local function startAttack(m, now, hero)
	local spec = m.spec
	local pos = m.root.Position
	m.hum:MoveTo(pos)
	m.head.Color = Color3.fromRGB(200, 60, 50)
	local ground = m.floorY + 0.15
	m.attacks += 1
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
		m.windupUntil = now + spec.windup
		m.nextAttack = now + spec.cooldown
	elseif spec.behavior == "slam" then
		local r = spec.radius
		telegraphPart(m, Vector3.new(0.2, r * 2, r * 2),
			CFrame.new(pos.X, ground, pos.Z) * CFrame.Angles(0, 0, math.rad(90)), Enum.PartType.Cylinder)
		m.windupUntil = now + spec.windup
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
		m.windupUntil = now + spec.sweepWindup
		m.nextAttack = now + spec.cooldown + 0.6
	else
		m.windupUntil = now + spec.windup
		m.nextAttack = now + spec.cooldown
	end
end

local function finishAttack(m, now, hero, api)
	local spec = m.spec
	local pos = m.root.Position
	local strikePos = m.strikePos or pos
	clearTelegraph(m)
	if spec.behavior == "charge" then
		m.dashUntil = now + spec.dashTime
		m.dashHit = false
		push(m, m.dashDir * spec.dashSpeed, spec.dashTime)
	elseif spec.behavior == "slam" then
		local d = flat(hero.root.Position - strikePos)
		if d.Magnitude <= spec.radius and math.abs(hero.root.Position.Y - pos.Y) < 10 then
			hitHero(m, hero, spec.damage, api)
		end
		m.exposedUntil = now + spec.exposed
		api.broadcast(m.model, strikePos, "slam")
	elseif m.sweep then
		m.sweep = false
		local d = flat(hero.root.Position - strikePos)
		local look = m.sweepLook
		local along = d:Dot(look)
		local across = (d - look * along).Magnitude
		if along >= -SWEEP_BACK and along <= spec.sweepRadius and across <= spec.sweepRadius then
			hitHero(m, hero, spec.sweepDamage, api)
		end
		api.broadcast(m.model, strikePos, "slam")
	else
		if (hero.root.Position - pos).Magnitude <= spec.range + 1.5 then
			local leader = not spec.leader and leaderAlive(m)
			local mult = leader and leader.spec.howlMult or 1
			hitHero(m, hero, spec.damage * mult, api)
		end
		if spec.look == "wolf" then
			m.retreatUntil = now + 0.7 -- укусил — отскок назад, потом снова в бой
		end
	end
end

-- Один шаг мысли существа (раз в 0.1 с). hero: { player, root } или nil, если герой мёртв.
function Monsters.think(m, now, hero, api)
	if not Monsters.alive(m) or m.asleep then
		return
	end
	if not m.root.Parent then
		m.hum.Health = 0
		return
	end
	local spec = m.spec
	local pos = m.root.Position

	-- Провалился сквозь пол: вернуть в зал
	if pos.Y < m.floorY - 20 and m.home then
		m.root.AssemblyLinearVelocity = Vector3.zero
		m.model:PivotTo(CFrame.new(m.home + Vector3.new(0, 4, 0)))
		return
	end

	-- Разбег кабана
	if m.dashUntil then
		local dir = m.dashDir
		local done = math.max(m.dashDone, (pos - m.dashFrom):Dot(dir))
		if hero and not m.dashHit then
			local d = hero.root.Position - m.dashFrom
			if Combat.inDash(d.X, d.Z, hero.root.Position.Y - pos.Y, dir.X, dir.Z, m.dashDone, done, m.dashLen) then
				m.dashHit = true
				hitHero(m, hero, spec.damage, api)
			end
		end
		m.dashDone = done
		if now >= m.dashUntil then
			m.dashUntil = nil
			-- Промахнулся — оглушён надолго; попал — встаёт быстро
			m.stunUntil = now + (m.dashHit and spec.stun * 0.4 or spec.stun)
			api.broadcast(m.model, pos, "stun")
		end
		return
	end

	-- Тролль лечится, если его давно не били
	if spec.regen and now - m.lastHurt >= spec.regenDelay and m.hum.Health < m.hum.MaxHealth then
		m.hum.Health = math.min(m.hum.MaxHealth, m.hum.Health + m.hum.MaxHealth * spec.regen * 0.1)
	end

	if now < m.stunUntil then
		return
	end
	if not hero then
		m.hum:MoveTo(pos)
		m.windupUntil = nil
		clearTelegraph(m)
		return
	end

	if m.windupUntil then
		if now >= m.windupUntil then
			m.windupUntil = nil
			finishAttack(m, now, hero, api)
		end
		return
	end

	local toHero = flat(hero.root.Position - pos)
	local dist = toHero.Magnitude
	if now < m.retreatUntil and dist > 0.1 then
		m.hum:MoveTo(pos - toHero.Unit * 6)
		return
	end
	if dist <= spec.range and now >= m.nextAttack then
		startAttack(m, now, hero)
	elseif spec.behavior == "charge" and dist <= spec.range then
		m.hum:MoveTo(pos) -- кабан ждёт разбега, а не бодается вплотную
	elseif spec.look == "wolf" and dist > 3 then
		-- стая заходит с разных сторон: каждый волк целит в свою точку вокруг героя
		local base = dist > 0.1 and -toHero.Unit or Vector3.xAxis
		local c, s = math.cos(m.flank), math.sin(m.flank)
		local around = Vector3.new(base.X * c - base.Z * s, 0, base.X * s + base.Z * c)
		m.hum:MoveTo(hero.root.Position + around * 3)
	else
		m.hum:MoveTo(hero.root.Position)
	end
end

return Monsters
