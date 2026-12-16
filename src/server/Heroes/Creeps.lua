-- ModuleScript "Creeps" -> ServerScriptService.Server.Heroes
-- Существа из кэмпов. Пока одна тренировочная волчья стая у стены каждой базы, чтобы проверить бой героя:
-- два волка и вожак. Пока вожак жив, стая бьёт сильнее, поэтому его выгодно убить первым.
-- Укус видно заранее: волк приседает и краснеет, от укуса можно уйти кувырком или закрыться блоком.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Combat = require(Shared:WaitForChild("HeroCombat")).new(Config)
local Geo = require(Shared:WaitForChild("MapGeo")).new(Config)

local CC = Config.Creeps
local Creeps = {}

local api = nil -- { damageHero, broadcastHit } от Heroes
local folder = nil
local creeps = {} -- [Model] = данные существа
local camps = {} -- [side] = { center = Vector3, members = { Model }, clearedAt = время? }

function Creeps.init(heroApi)
	api = heroApi
end

function Creeps.isCreep(model)
	local c = creeps[model]
	return c ~= nil and c.hum.Health > 0
end

------------------------------------------------------------------
-- Модель волка из деталей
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

local function buildWolf(spec, position)
	local s = spec.scale
	local model = Instance.new("Model")
	model.Name = spec.name
	local fur = spec == CC.WolfLeader and Color3.fromRGB(70, 68, 72) or Color3.fromRGB(128, 124, 120)
	local legLen = 1.4 * s
	local bodyCf = CFrame.new(position + Vector3.new(0, legLen + 0.8 * s, 0))

	local root = piece(model, "HumanoidRootPart", Vector3.new(1.6, 1.6, 3.4) * s, bodyCf, fur)
	root.Massless = false
	local head = piece(model, "Head", Vector3.new(1.2, 1.2, 1.4) * s, bodyCf * CFrame.new(0, 0.5 * s, -2.1 * s), fur)
	piece(model, "Snout", Vector3.new(0.6, 0.5, 0.8) * s, head.CFrame * CFrame.new(0, -0.2 * s, -1.0 * s), fur)
	piece(model, "EarL", Vector3.new(0.3, 0.5, 0.2) * s, head.CFrame * CFrame.new(-0.35 * s, 0.8 * s, 0.2 * s), fur)
	piece(model, "EarR", Vector3.new(0.3, 0.5, 0.2) * s, head.CFrame * CFrame.new(0.35 * s, 0.8 * s, 0.2 * s), fur)
	piece(model, "Tail", Vector3.new(0.4, 0.4, 1.6) * s, bodyCf * CFrame.new(0, 0.4 * s, 2.2 * s) * CFrame.Angles(math.rad(25), 0, 0), fur)
	for _, xz in ipairs({ { -0.55, -1.2 }, { 0.55, -1.2 }, { -0.55, 1.2 }, { 0.55, 1.2 } }) do
		piece(model, "Leg", Vector3.new(0.4 * s, legLen + 0.4 * s, 0.4 * s),
			bodyCf * CFrame.new(xz[1] * s, -(legLen + 0.4 * s) / 2 - 0.4 * s, xz[2] * s), fur)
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
	hum.HipHeight = legLen
	hum.MaxHealth = spec.hp
	hum.Health = spec.hp
	hum.WalkSpeed = spec.speed
	hum.DisplayName = spec.name
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOn
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Viewer
	hum.NameDisplayDistance = 60
	hum.HealthDisplayDistance = 60
	hum.RequiresNeck = false
	hum.BreakJointsOnDeath = false
	hum.Parent = model
	model.PrimaryPart = root
	model:SetAttribute("Creep", true)
	model:SetAttribute("Weight", spec.weight)
	return model, root, hum, head
end

------------------------------------------------------------------
-- Кэмпы
------------------------------------------------------------------
local function facingOf(side)
	return side == 1 and 1 or -1
end

local function campCenter(side)
	local x = -facingOf(side) * CC.trainingCamp.x
	local z = CC.trainingCamp.z
	return Vector3.new(x, Geo.walkHeight(x, z), z)
end

local function heroes()
	local list = {}
	for _, p in ipairs(Players:GetPlayers()) do
		local character = p.Character
		local hum = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if hum and root and hum.Health > 0 then
			table.insert(list, { player = p, root = root })
		end
	end
	return list
end

local function spawnCamp(side)
	local center = campCenter(side)
	local camp = { side = side, center = center, members = {}, clearedAt = nil, damageBy = {}, gold = CC.trainingGold }
	camps[side] = camp
	local layout = {
		{ CC.WolfLeader, Vector3.new(0, 0, 0) },
		{ CC.Wolf, Vector3.new(-4, 0, 3) },
		{ CC.Wolf, Vector3.new(4, 0, 3) },
	}
	for _, entry in ipairs(layout) do
		local spec, offset = entry[1], entry[2]
		local pos = center + offset
		pos = Vector3.new(pos.X, Geo.walkHeight(pos.X, pos.Z), pos.Z)
		local model, root, hum, head = buildWolf(spec, pos)
		model.Parent = folder
		root:SetNetworkOwner(nil)
		local c = {
			model = model,
			root = root,
			hum = hum,
			head = head,
			headColor = head.Color,
			spec = spec,
			camp = camp,
			home = pos,
			target = nil, -- Player
			nextAttack = 0,
			windupUntil = nil,
			stunUntil = 0,
			returning = false,
		}
		creeps[model] = c
		table.insert(camp.members, model)
		hum.Died:Connect(function()
			creeps[model] = nil
			for _, p in ipairs(model:GetDescendants()) do
				if p:IsA("BasePart") then
					p.Color = Color3.fromRGB(60, 50, 50)
				end
			end
			task.delay(1.5, function()
				model:Destroy()
			end)
			local alive = 0
			for _, m in ipairs(camp.members) do
				if creeps[m] then
					alive += 1
				end
			end
			if alive == 0 then
				camp.clearedAt = os.clock()
				if api and api.onCampCleared then
					task.spawn(api.onCampCleared, camp)
				end
			end
		end)
	end
end

-- Тренировочные кэмпы появляются один раз за запуск сервера и потом возрождаются сами
function Creeps.spawnTrainingCamps()
	if folder then
		return
	end
	folder = Instance.new("Folder")
	folder.Name = "Creeps"
	folder.Parent = workspace
	for side = 1, 2 do
		spawnCamp(side)
	end
end

local function leaderAlive(camp)
	for _, m in ipairs(camp.members) do
		local c = creeps[m]
		if c and c.spec == CC.WolfLeader then
			return true
		end
	end
	return false
end

-- Удар героя по существу. dir — направление удара по земле (единичный Vector3)
function Creeps.damage(model, amount, attacker, dir, knockKind, sprint)
	local c = creeps[model]
	if not c or c.hum.Health <= 0 then
		return false
	end
	local now = os.clock()
	c.hitBy = c.hitBy or {}
	if not Combat.canHitAgain(c.hitBy[attacker], now) then
		return false
	end
	c.hitBy[attacker] = now
	-- Урон по кэмпу копится по игрокам: золото за зачистку делится по доле урона
	local dealt = math.min(amount, c.hum.Health)
	c.camp.damageBy[attacker] = (c.camp.damageBy[attacker] or 0) + dealt
	c.hum:TakeDamage(amount)
	-- Будит всю стаю, цель — тот, кто ударил
	for _, m in ipairs(c.camp.members) do
		local other = creeps[m]
		if other and not other.target then
			other.target = attacker
		end
	end
	c.target = attacker
	c.returning = false

	-- Тычок: на короткое время скорость задаёт сила удара, а не ноги волка
	local side, up = Combat.knockSpeed(knockKind, sprint, c.spec.weight, false)
	if side > 0 or up > 0 then
		c.stunUntil = now + Config.Hero.knock.duration
		c.windupUntil = nil
		local att = Instance.new("Attachment")
		att.Parent = c.root
		local lv = Instance.new("LinearVelocity")
		lv.Attachment0 = att
		lv.RelativeTo = Enum.ActuatorRelativeTo.World
		lv.MaxForce = 1e6
		lv.VectorVelocity = dir * side + Vector3.new(0, up, 0)
		lv.Parent = c.root
		task.delay(Config.Hero.knock.duration, function()
			lv:Destroy()
			att:Destroy()
		end)
	end
	return true
end

------------------------------------------------------------------
-- Поведение
------------------------------------------------------------------
local function setWindupLook(c, on)
	c.head.Color = on and Color3.fromRGB(200, 60, 50) or c.headColor
end

local function think(c, now, list)
	if c.hum.Health <= 0 or now < c.stunUntil then
		return
	end
	local camp = c.camp
	local pos = c.root.Position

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
		local character = c.target.Character
		local hum = character and character:FindFirstChildOfClass("Humanoid")
		targetRoot = character and character:FindFirstChild("HumanoidRootPart")
		if not hum or hum.Health <= 0 or not targetRoot
			or (targetRoot.Position - camp.center).Magnitude > CC.leash
			or (pos - camp.center).Magnitude > CC.leash then
			c.target = nil
			targetRoot = nil
			c.returning = true
			c.windupUntil = nil
			setWindupLook(c, false)
		end
	end

	if c.returning then
		c.hum:MoveTo(c.home)
		if (pos - c.home).Magnitude < 3 then
			c.returning = false
			c.hum.Health = c.hum.MaxHealth -- бросили погоню — вылечились
			-- Вся стая успокоилась: старый урон не считается, делёж золота начинается заново
			local calm = true
			for _, m in ipairs(camp.members) do
				local o = creeps[m]
				if o and (o.target or o.returning) then
					calm = false
				end
			end
			if calm then
				camp.damageBy = {}
			end
		end
		return
	end

	if not targetRoot then
		return
	end

	-- Укус после замаха: попадает, только если герой всё ещё рядом
	if c.windupUntil then
		if now >= c.windupUntil then
			c.windupUntil = nil
			setWindupLook(c, false)
			if (targetRoot.Position - pos).Magnitude <= c.spec.range + 1.5 then
				local mult = leaderAlive(camp) and CC.howlMult or 1
				api.damageHero(c.target, math.max(1, math.floor(c.spec.damage * mult + 0.5)), c.model, pos, {
					kind = "light",
					knock = "weak",
				})
			end
		end
		return
	end

	local dist = (targetRoot.Position - pos).Magnitude
	if dist <= c.spec.range and now >= c.nextAttack then
		c.hum:MoveTo(pos)
		c.windupUntil = now + c.spec.windup
		c.nextAttack = now + c.spec.cooldown
		setWindupLook(c, true)
	else
		c.hum:MoveTo(targetRoot.Position)
	end
end

local acc = 0
RunService.Heartbeat:Connect(function(dt)
	acc += dt
	if acc < 0.1 then
		return
	end
	acc = 0
	local now = os.clock()
	local list = heroes()
	for _, c in pairs(creeps) do
		think(c, now, list)
	end
	for side, camp in pairs(camps) do
		if camp.clearedAt and now - camp.clearedAt >= CC.respawn then
			spawnCamp(side)
		end
	end
end)

return Creeps
