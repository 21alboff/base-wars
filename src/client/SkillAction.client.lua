-- LocalScript "SkillAction" -> StarterPlayerScripts
-- Экшен в способностях (замечание ilias: «анимация скачка и других способностей ужасная, нужен экшен»).
--   1. Движение тела: у каждой способности трёх классов свой приём (Shared.SkillPoses) — сальто, выпад,
--      подсечка, удар мечом в землю. Видно у себя, у других игроков и у героев-ботов.
--   2. Скачок и рывок: сервер переносит героя мгновенно, а здесь тело долетает до места по дуге, за ним
--      остаются силуэты и полосы скорости, камера едет следом, в конце удар о землю с осколками.
--   3. Свет способностей и ударов: купола, серпы, ленты, осколки (просьба ilias, ролик 22.12). Постановка
--      каждой способности лежит в SkillShow, рисует их StrikeFx.
--   3а. Удары оружием: серия из трёх разных (HeroCombat зовёт событием Strike).
--   4. Падение своего героя от сильного удара (просит CombatFeel событием Down).
--   5. Посох мага в выстреле смотрит навершием вперёд: запястье доворачивает его вслед за рукой.
-- Только картинка: положение героя, урон и правила считает сервер. Выключите скрипт — игра пойдёт так же.
-- Суставы двигаем через Transform в PreSimulation, поверх анимации ходьбы: так работает и у новых аватаров
-- (AnimationConstraint), и у старых (Motor6D). Рассчитано на 6–9 кадров в секунду: эффекты живут от 0,35 с.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Poses = require(Shared:WaitForChild("SkillPoses"))
local Upgrades = require(Shared:WaitForChild("HeroUpgrades")).new(Config)
local Geo = require(Shared:WaitForChild("MapGeo")).new(Config)
local Sight = require(Shared:WaitForChild("Sight"))

local LiteMode = require(script.Parent:WaitForChild("LiteMode"))
local Fx = require(script.Parent:WaitForChild("StrikeFx"))
local Show = require(script.Parent:WaitForChild("SkillShow"))
local StaffTip = require(script.Parent:WaitForChild("StaffTip"))
task.spawn(require(script.Parent:WaitForChild("BlazeFx")).preload)

local player = Players.LocalPlayer
local rng = Random.new()
local DENSITY, FX_DISTANCE -- в лёгкой графике осколков и силуэтов меньше и видны они только рядом
local function readGraphics()
	DENSITY = math.clamp(LiteMode.get("MaxFxParts", 180) / 180, 0.35, 1)
	FX_DISTANCE = LiteMode.isOn() and 110 or 200
end
readGraphics()
LiteMode.Changed:Connect(readGraphics)
local BODY_REACH = 10 -- тело летит последние столько стадов, остальной путь показывают силуэты
local FADE_IN, FADE_OUT = 0.05, 0.15
local BLEND = 0.07 -- из прошлого движения в новое

local folder = Instance.new("Folder")
folder.Name = "SkillAction"

local downEvent = Instance.new("BindableEvent")
downEvent.Name = "Down"
downEvent.Parent = folder
-- Свой удар оружием: HeroCombat зовёт Strike с номером удара серии (1, 2, 3)
local strikeEvent = Instance.new("BindableEvent")
strikeEvent.Name = "Strike"
strikeEvent.Parent = folder
-- Свой удар попал: Freeze(секунды, отдача) — тело замирает в ударе, а потом чуть отскакивает назад (ролик ilias)
local freezeEvent = Instance.new("BindableEvent")
freezeEvent.Name = "Freeze"
freezeEvent.Parent = folder
folder.Parent = workspace

local actors = {} -- [character] = { holder, root, hum, skill, start, travel, down, last, lastT, castAt }

local function near(pos)
	local cam = workspace.CurrentCamera
	return cam ~= nil and (cam.CFrame.Position - pos).Magnitude < FX_DISTANCE
end

local function amount(count)
	return math.max(1, math.floor(count * DENSITY + 0.5))
end

------------------------------------------------------------------
-- Камера: толчки отдаём CombatFeel, у него пружина
------------------------------------------------------------------
local function feel(name, ...)
	local f = workspace:FindFirstChild("CombatFeel")
	local e = f and f:FindFirstChild(name)
	if e then
		e:Fire(...)
	end
end

local glide = nil -- { offset, start, dur }: камера догоняет героя после скачка
local glideApplied = nil

RunService:BindToRenderStep("SkillActionCameraUndo", Enum.RenderPriority.First.Value, function()
	local cam = workspace.CurrentCamera
	if cam and glideApplied then
		cam.CFrame -= glideApplied
	end
	glideApplied = nil
end)

RunService:BindToRenderStep("SkillActionCamera", Enum.RenderPriority.Last.Value, function()
	local cam = workspace.CurrentCamera
	if not glide or not cam then
		return
	end
	local k = (os.clock() - glide.start) / glide.dur
	if k >= 1 or cam.CameraType ~= Enum.CameraType.Custom then
		glide = nil
		return
	end
	glideApplied = glide.offset * (1 - k) * (1 - k)
	cam.CFrame += glideApplied
end)

------------------------------------------------------------------
-- Детали эффектов
------------------------------------------------------------------
local function fxPart(shape, size, cf, color, material, transparency)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Shape = shape
	p.Material = material or Enum.Material.Neon
	p.Color = color
	p.Size = size
	p.CFrame = cf
	p.Transparency = transparency or 0
	p.Parent = folder
	return p
end

local function tween(part, time, goal, style, dir)
	TweenService:Create(part, TweenInfo.new(time, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), goal):Play()
end

-- Земля под точкой. floor — где стоит герой: в замке, на базе и в Испытаниях пол выше карты, там берём его.
local function ground(x, z, floor)
	local y = Geo.walkHeight(x, z)
	return math.abs(y - floor) < 5 and y or floor
end
-- Для постановок землю ищем лучом: в замке, на мосту и на лестнице она не там, где рельеф карты.
-- Героев, существ и детали эффектов луч не замечает.
local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Exclude
groundParams.RespectCanCollide = true
groundParams.IgnoreWater = true
local groundListAt = -math.huge
Fx.setGround(function(x, z, y)
	local now = os.clock()
	if now - groundListAt > 0.5 then
		groundListAt = now
		local skip = { folder }
		for _, name in ipairs({ "SkillFx", "Creeps" }) do
			table.insert(skip, workspace:FindFirstChild(name))
		end
		for character in pairs(actors) do
			table.insert(skip, character)
		end
		for _, m in ipairs(CollectionService:GetTagged("TrialCreep")) do
			table.insert(skip, m) -- существа Коридора лежат вне папки Creeps
		end
		groundParams.FilterDescendantsInstances = skip
	end
	local hit = workspace:Raycast(Vector3.new(x, y + 2, z), Vector3.new(0, -12, 0), groundParams)
	return hit and hit.Position.Y or ground(x, z, y)
end)

-- Рамка героя для серпов: стоит ровно, даже если тело наклонено
local function flatFrame(root)
	local look = root.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	return CFrame.lookAt(root.Position, root.Position + (flat.Magnitude > 0.05 and flat.Unit or Vector3.zAxis))
end

-- Кого накрыла зона: из-под этих мобов вырываются костяные руки. Список собираем, только когда он нужен постановке
local function foesNear(center, radius)
	return function()
		local list = {}
		local function add(m)
			local part = m:IsA("Model") and (m:FindFirstChild("HumanoidRootPart") or m.PrimaryPart)
			local hum = part and m:FindFirstChildOfClass("Humanoid")
			local d = part and part.Position - center
			if hum and hum.Health > 0 and math.abs(d.Y) < 10 and Vector3.new(d.X, 0, d.Z).Magnitude <= radius + 1 then
				table.insert(list, part.Position)
			end
		end
		local camp = workspace:FindFirstChild("Creeps")
		for _, m in ipairs(camp and camp:GetChildren() or {}) do
			add(m)
		end
		for _, m in ipairs(CollectionService:GetTagged("TrialCreep")) do
			add(m)
		end
		return list
	end
end

-- Хватка мёртвых: где сейчас на экране зверь, которого сервер видел в точке p, и не за стеной ли место для руки
local function holdFor(c, a, owner)
	local used = {}
	function c.prey(p)
		local best, bestD = nil, 9
		local function look(m)
			local part = m:IsA("Model") and not used[m] and (m:FindFirstChild("HumanoidRootPart") or m.PrimaryPart)
			local d = part and (part.Position - p).Magnitude or bestD
			if d < bestD then
				best, bestD = m, d
			end
		end
		local camp = workspace:FindFirstChild("Creeps")
		for _, m in ipairs(camp and camp:GetChildren() or {}) do
			look(m)
		end
		for _, m in ipairs(CollectionService:GetTagged("TrialCreep")) do
			look(m)
		end
		if not best then
			return nil
		end
		used[best] = true
		local part, hum = best:FindFirstChild("HumanoidRootPart") or best.PrimaryPart, best:FindFirstChildOfClass("Humanoid")
		return function()
			return part and part.Parent and hum and hum.Health > 0 and part.Position or nil
		end
	end
	function c.clear(at)
		local from = a and a.root.Position or c.center + Vector3.new(0, 3, 0)
		return Sight.clear(from, at + Vector3.new(0, 3, 0), { a and a.character }, owner and owner:GetAttribute("MatchSide"), true)
	end
end

-- То же по списку сервера "x,y,z;x,y,z": он знает точно, кого достала способность
local function foesFrom(text)
	local list = {}
	for x, y, z in string.gmatch(text, "([^,;]+),([^,;]+),([^,;]+)") do
		table.insert(list, Vector3.new(tonumber(x), tonumber(y), tonumber(z)))
	end
	return function()
		return list
	end
end

-- Силуэт героя: крупные части тела цветом класса, тают на месте
local GHOST = { "Head", "UpperTorso", "LowerTorso", "RightUpperArm", "LeftUpperArm", "RightUpperLeg", "LeftUpperLeg", "RightLowerLeg", "LeftLowerLeg" }
local GHOST_LITE = { "Head", "UpperTorso", "LowerTorso" }
local function ghost(character, shift, color, life)
	for _, name in ipairs(LiteMode.isOn() and GHOST_LITE or GHOST) do
		local b = character:FindFirstChild(name)
		if b and b:IsA("BasePart") then
			local p = fxPart(Enum.PartType.Block, b.Size * 0.95, b.CFrame + shift, color, nil, 0.45)
			tween(p, life, { Transparency = 1 })
			Debris:AddItem(p, life + 0.05)
		end
	end
end

-- Полосы скорости вдоль пути
local function speedLines(from, to, color)
	local d = to - from
	if d.Magnitude < 3 then
		return
	end
	local frame = CFrame.lookAt(from, to)
	for i = 1, amount(7) do
		local len = d.Magnitude * rng:NextNumber(0.35, 0.8)
		local z = rng:NextNumber(len / 2, d.Magnitude - len / 2)
		local p = fxPart(Enum.PartType.Block, Vector3.new(0.14, 0.14, len),
			frame * CFrame.new(rng:NextNumber(-1.8, 1.8), rng:NextNumber(-2, 2.4), -z), color:Lerp(Color3.new(1, 1, 1), i % 2 * 0.5), nil, 0.2)
		tween(p, 0.4, { Transparency = 1, Size = Vector3.new(0.04, 0.04, len * 0.6) })
		Debris:AddItem(p, 0.45)
	end
end

------------------------------------------------------------------
-- Герои: суставы, текущее движение и перенос
------------------------------------------------------------------
local JOINTS = {
	root = { "LowerTorso", "Root" }, waist = { "UpperTorso", "Waist" }, neck = { "Head", "Neck" },
	rs = { "RightUpperArm", "RightShoulder" }, re = { "RightLowerArm", "RightElbow" }, rw = { "RightHand", "RightWrist" },
	ls = { "LeftUpperArm", "LeftShoulder" }, le = { "LeftLowerArm", "LeftElbow" },
	rh = { "RightUpperLeg", "RightHip" }, rk = { "RightLowerLeg", "RightKnee" },
	lh = { "LeftUpperLeg", "LeftHip" }, lk = { "LeftLowerLeg", "LeftKnee" },
}


-- Сустав ищем каждый раз: новые аватары пересобирают тело через полсекунды после появления
local function joint(character, key)
	local where = JOINTS[key]
	local part = character:FindFirstChild(where[1])
	local j = part and part:FindFirstChild(where[2])
	if j and (j:IsA("Motor6D") or j:IsA("AnimationConstraint")) then
		return j
	end
	return nil
end

local function turn(r)
	return CFrame.Angles(0, math.rad(r[2]), 0) * CFrame.Angles(math.rad(r[1]), 0, 0) * CFrame.Angles(0, 0, math.rad(r[3]))
end

local function classOf(a)
	return a.holder:GetAttribute("HeroClass")
end

local function colorOf(a)
	local id = classOf(a)
	local cls = id and table.find(Config.HeroClasses.order, id) and Config.HeroClasses[id]
	local c = cls and cls.color or { 255, 255, 255 }
	return Color3.fromRGB(c[1], c[2], c[3])
end

local function isStaff(character)
	local w = character:FindFirstChild("HeroSword")
	return (w and w:GetAttribute("Weapon") == "staff") or character:FindFirstChild("Staff") ~= nil
end

-- Что поставила анимация. Она двигает не каждый сустав: где с прошлого шага осталось наше значение,
-- берём запомненное, иначе поза копилась бы сама на себя.
local function restOf(a, key, j)
	local now = j.Transform
	if a.wrote[key] == nil or now ~= a.wrote[key] then
		a.rest[key] = now
	end
	return a.rest[key]
end

local function write(a, key, j, value)
	j.Transform = value
	a.wrote[key] = j.Transform
end

-- Движение кончилось: суставы, которые анимация не трогает, вернуть на место
local function release(a)
	for key, value in pairs(a.wrote) do
		local j = joint(a.character, key)
		if j and j.Transform == value then
			j.Transform = a.rest[key]
		end
	end
	table.clear(a.wrote)
	table.clear(a.rest)
end

-- Поза с силой w (0 — анимация ходьбы, 1 — только поза), carry — сдвиг тела в осях героя
-- legs — сколько от позы достаётся ногам и сдвигу корпуса: удар на бегу бьёт только верхом тела
local LEGS = { rh = true, rk = true, lh = true, lk = true }
local function applyPose(a, pose, blade, w, carry, legs)
	legs = legs or 1
	local character = a.character
	local size = a.hum and a.hum.HipHeight > 0 and math.clamp(a.hum.HipHeight / 2, 0.6, 1.8) or 1
	for _, key in ipairs(Poses.JOINTS) do
		local j = joint(character, key)
		if j then
			local r = pose[key]
			local target = r and turn(r) or CFrame.new()
			if key == "root" then
				if r then
					target = CFrame.new(r[4] * size * legs, r[5] * size * legs, r[6] * size * legs) * target
				end
				write(a, key, j, CFrame.new(carry or Vector3.zero) * restOf(a, key, j):Lerp(target, w))
			else
				write(a, key, j, restOf(a, key, j):Lerp(target, LEGS[key] and w * legs or w))
			end
		end
	end
	local wrist = blade and joint(character, "rw")
	if wrist then
		write(a, "rw", wrist, restOf(a, "rw", wrist):Lerp(Poses.wrist(CFrame, pose, blade, a.staff), w))
	end
end

local BODY = { -- способности, у которых эффект идёт от тела героя, а не от детали сервера
	["mage.Q.B"] = "mage.Q.B", ["mage.W.C"] = "mage.W.C", ["mage.R.A"] = "mage.R.A", ["rogue.W.A"] = "rogue.W.A", ["rogue.W.B"] = "rogue.W.B",
	["necro.W.A"] = "necro.W.A.self", ["necro.W.B"] = "necro.W.B.self",
}
local function castFx(a)
	local class, variant = classOf(a), a.variant
	local tag = BODY[class .. "." .. a.slot .. "." .. variant]
	if not tag or not near(a.root.Position) then
		return
	end
	local cfg = Config.HeroClasses[class][a.slot][variant]
	local serial = a.serial
	a.casts[tag] = serial
	local owner = Players:GetPlayerFromCharacter(a.character)
	-- карточки усилений меняют затмение: рисуем столько шаров и такой круг, какие на деле
	local up = tag == "mage.W.C" and owner and Upgrades.totals(Upgrades.split(owner:GetAttribute("Upgrades"))) or {}
	local shield = tag == "mage.Q.B" and owner or nil
	local broken = shield and shield:GetAttribute("ShieldBroken") -- сервер прибавляет единицу, когда щит пробит
	local side = owner and owner:GetAttribute("MatchSide")
	Show.play(tag, {
		who = a.holder, cf = flatFrame(a.root), r = up.radius or cfg.radius or cfg.range or 6, dur = cfg.duration or 1, orbs = up.orbs or cfg.orbs, places = cfg.places,
		frame = function()
			return flatFrame(a.root)
		end,
		follow = function()
			return a.root.Position
		end,
		alive = function() -- герой погиб, ушёл или применил то же ещё раз: старый эффект гаснет
			return a.root.Parent ~= nil and a.hum.Health > 0 and a.casts[tag] == serial
				and (not shield or shield:GetAttribute("ShieldBroken") == broken)
				-- матч решён или герой ушёл из него: шары затмения не кружат дальше (отчёт dot 423)
				and (tag ~= "mage.W.C" or not side or owner:GetAttribute("MatchSide") == side and not workspace:GetAttribute("MatchOver"))
		end,
		gone = function() -- погас не потому, что пробит
			return a.root.Parent == nil or a.hum.Health <= 0 or a.casts[tag] ~= serial
		end,
	})
end

local function strikeFx(a)
	local skill, root = a.skill, a.root
	if skill.strike then
		if a.character:GetAttribute("FormHidden") then
			return -- бьёт тень, а не он
		end
		if near(root.Position) then
			Show.strike(classOf(a), a.strike, flatFrame(root), a.holder)
		end
		if a.mine and a.strike == 3 then
			feel("Kick", 0, -1.6, -3)
			feel("Rumble", 0.15, 0.2)
		end
		return
	end
	if a.mine then
		if skill.quake then
			feel("Kick", 0, -2.6, -4)
			feel("Rumble", 0.35, 0.28)
		elseif skill.recoil then
			feel("Kick", 0, 3, 8)
			feel("Rumble", 0.2, 0.15)
		end
	end
end

-- Новое движение начинается из того положения, где тело сейчас, а не из покоя: удары серии сливаются в одно
local function begin(a, skill)
	a.prev = a.skill and a.pose or nil
	a.skill, a.start = skill, os.clock()
	a.exitAt, a.struck, a.slashed = nil, false, false
	a.frozen, a.recoil = nil, nil
	a.staff = isStaff(a.character)
end

local function startSkill(a, slot, variant)
	local skill = Poses.get(classOf(a), slot, variant)
	if not skill or a.down then
		return
	end
	begin(a, skill)
	a.slot, a.variant, a.strike = slot, variant, nil
	a.serial = (a.serial or 0) + 1
	castFx(a)
	if not joint(a.character, "rs") then
		return -- тело R6: суставы другие, поз для него нет, пусть остаётся обычный взмах
	end
	a.character:SetAttribute("SkillPose", true) -- плечо отпускает HeroCombat, след клинка включает WeaponLook
	if a.mine then
		feel("Kick", rng:NextNumber() < 0.5 and -2 or 2, -0.8, 6)
	end
end

-- Удар серии. Способность важнее: пока она не дошла до своего удара, взмах её не перебивает.
local strikes = {}
-- shade — «Танец теней»: героя не видно, но серию он бьёт, с него берут позы тени (UltShow)
local function startStrike(a, index, late, shade)
	local class = classOf(a) or "mage"
	local base = Poses.strikeOf(class, index)
	if not base or a.down or a.travel or a.character:GetAttribute("FormHidden") and not shade then
		return -- «Арумагус»: тела нет, вместо взмаха луч (FormShow)
	end
	if not shade and a.skill and not a.skill.strike and os.clock() - a.start < Poses.settle(a.skill) then
		return
	end
	local skill = strikes[base]
	if not skill then
		skill = { strike = true, keys = base.keys }
		strikes[base] = skill
	end
	begin(a, skill)
	a.start -= late or 0
	a.strike = index
	if class == "mage" and not late and a.watchStaff and near(a.root.Position) then
		local orb = a.character:FindFirstChild("HeroSword") and a.character.HeroSword:FindFirstChild("Orb")
		local began = a.start
		if orb then
			Show.staffCharge({ power = index, time = Config.Hero.light.hitDelay, tip = function()
				if index == 3 then -- посох идёт колесом: сила собирается впереди, откуда уйдёт залп
					return a.root.Position + a.root.CFrame.LookVector * 3.8 + Vector3.new(0, 1, 0)
				end
				return StaffTip.of(a.character) or orb.Position
			end, look = function()
				return a.root.CFrame.LookVector
			end, alive = function() -- сбили, погиб или убрал посох: заряд гаснет
				return a.strike == index and a.start == began and orb.Parent ~= nil and orb:IsDescendantOf(workspace)
			end })
		end
	end
	if joint(a.character, "rs") then
		a.character:SetAttribute("SkillPose", true)
	end
end

local function stopSkill(a)
	a.skill, a.travel, a.prev, a.pose, a.strike = nil, nil, nil, nil, nil
	release(a)
	a.character:SetAttribute("SkillPose", nil)
end

-- Герой перенёсся: from — где стоял. Тело и камера долетают до нового места.
local function startTravel(a, from, to)
	local skill = a.skill
	local d = from - to
	local color = colorOf(a)
	a.travel = { offset = d * math.min(1, BODY_REACH / d.Magnitude), start = os.clock(), dur = skill.travel, arc = skill.arc }
	a.start = os.clock()
	if near(to) then
		-- силуэты вдоль пути, у скачка — по дуге
		local steps = math.max(2, amount(4))
		for i = 0, steps - 1 do
			local k = i / steps
			ghost(a.character, to - a.root.Position + d * (1 - k) + Vector3.new(0, skill.arc * 4 * k * (1 - k), 0), color, 0.35 + 0.25 * k)
		end
		speedLines(from, to, color)
	end
	if a.mine then
		glide = { offset = d, start = os.clock(), dur = skill.travel + 0.08 }
		feel("Kick", 0, 1.5, 10)
	end
end

local function finishTravel(a)
	local skill = a.skill
	a.travel = nil
	if not skill or not near(a.root.Position) then
		return
	end
	if a.mine then
		feel("Kick", skill.fall and 0 or 3, -3, -6)
		feel("Rumble", skill.fall and 0.45 or 0.2, 0.3)
	end
end

-- Перенос заметен по прыжку положения больше, чем герой успел бы пробежать
local function watchJump(a, now)
	local pos = a.root.Position
	local last, dt = a.last, now - (a.lastT or now)
	a.last, a.lastT = pos, now
	if not last then
		return
	end
	local d = Vector3.new(pos.X - last.X, 0, pos.Z - last.Z).Magnitude
	if d < 3 then
		return
	end
	local dash = Poses.get(classOf(a), "Q", "A")
	if not dash or not dash.travel or a.holder:GetAttribute("Skill_Q") ~= "A" then
		return
	end
	local readyAt = a.holder:GetAttribute("CD_Q")
	local cast = a.castAt and now - a.castAt < 0.6 and a.slot == "Q" and not a.travel
	if not cast and a.holder:GetAttribute("Stock_Q") == nil and type(readyAt) == "number" and readyAt > workspace:GetServerTimeNow() + 0.3
		and not (a.castAt and now - a.castAt < 0.6) then
		-- способность перезаряжается: это перенос игрой (алтарь, возврат в лобби). Или перезарядка уже пришла,
		-- а её событие ещё нет: тогда движение начнёт onCast по запомненному прыжку
		if d >= 3 + 26 * dt and d <= 30 then
			a.maybe = { from = last, to = pos, at = now }
		end
		return
	end
	if d > 30 or d < (cast and 3 + 26 * dt or 5 + 45 * dt) then
		return
	end
	if a.skill ~= dash or not cast then
		startSkill(a, "Q", "A") -- перенос пришёл раньше перезарядки
		a.jumpAt = now
	end
	if a.skill == dash then
		a.castAt = nil
		startTravel(a, last, pos)
	end
end

local function onCast(a, slot)
	local variant = a.holder:GetAttribute("Skill_" .. slot)
	local now = os.clock()
	if slot == "Q" and a.jumpAt and now - a.jumpAt < 0.6 then
		a.jumpAt = nil
		return -- движение уже идёт с момента переноса
	end
	a.castAt = now
	startSkill(a, slot, variant)
	local m = a.maybe
	a.maybe = nil
	if slot == "Q" and m and now - m.at < 0.3 and a.skill and a.skill.travel then
		a.castAt = nil
		startTravel(a, m.from, m.to)
	end
end

local function stepActor(a, now)
	if a.hum.Health <= 0 then
		-- погиб посреди способности: поза, полёт и камера дальше не идут
		if a.skill or a.down then
			a.down = nil
			stopSkill(a)
		end
		if a.mine then
			glide = nil
		end
		return
	end
	watchJump(a, now)
	if a.down then
		local d = a.down
		local t = now - d.start
		if now > d.untilT + Poses.UP or a.hum.Health <= 0 then
			a.down = nil
			release(a)
			a.character:SetAttribute("SkillPose", nil)
			return
		end
		local w = math.clamp(t / Poses.DOWN, 0, 1)
		w = w * w * math.clamp((d.untilT + Poses.UP - now) / Poses.UP, 0, 1)
		applyPose(a, d.back and Poses.down.back or Poses.down.front, nil, w)
		return
	end
	local skill = a.skill
	if not skill then
		-- посох держим навершием вверх и чуть вперёд, куда бы ни ушла рука: в выстреле он бьёт вперёд
		if a.watchStaff then
			local rs, re, rw = joint(a.character, "rs"), joint(a.character, "re"), joint(a.character, "rw")
			if rs and re and rw then
				local arm = rs.Transform
				local own = a.mine and a.shoulder
				if own and own.Value ~= CFrame.identity then
					arm = own.Value -- замах HeroCombat
				end
				arm = arm * re.Transform
				local down = arm:VectorToWorldSpace(Vector3.new(0, -1, 0))
				local lift = math.deg(math.atan2(-down.Z, -down.Y))
				restOf(a, "rw", rw)
				write(a, "rw", rw, arm.Rotation:Inverse() * CFrame.Angles(math.rad(-math.clamp(lift, -20, 110) * 0.45), 0, 0))
			end
		elseif next(a.wrote) then
			release(a) -- посох убран или далеко
		end
		return
	end
	local t = now - a.start
	if a.frozen and now < a.frozen.untilT then
		t = a.frozen.t
	end
	local length = Poses.length(skill)
	local carry
	local tr = a.travel
	if tr then
		local k = (now - tr.start) / tr.dur
		if k >= 1 then
			finishTravel(a)
		else
			local world = tr.offset * (1 - k) + Vector3.new(0, tr.arc * 4 * k * (1 - k), 0)
			carry = a.root.CFrame:VectorToObjectSpace(world)
		end
	end
	local back = a.recoil
	if back and now >= back.start and not carry then
		local k = (now - back.start) / 0.26
		carry = k < 1 and Vector3.new(0, 0, back.power * math.sin(math.sqrt(k) * math.pi)) or nil
	end
	if not a.struck and t >= skill.keys[2][1] * 0.7 then
		a.struck = true
		strikeFx(a)
	end
	if skill.slash and not a.slashed and t >= skill.slash then
		a.slashed = true
		if a.mine then
			feel("Kick", -3.5, -0.8, -3)
		end
	end
	local v = a.root.AssemblyLinearVelocity
	local running = Vector3.new(v.X, 0, v.Z).Magnitude > 4
	-- дошёл до удара и побежал дальше: ноги отпускаем
	if not a.exitAt and not skill.strike and t >= Poses.settle(skill) and running then
		a.exitAt = now
	end
	local w = (a.prev and 1 or math.clamp(t / FADE_IN, 0.35, 1)) * math.clamp((length - t) / FADE_OUT, 0, 1)
	if a.exitAt then
		w = math.min(w, math.clamp(1 - (now - a.exitAt) / FADE_OUT, 0, 1))
	end
	if t >= length or (a.exitAt and w <= 0) or a.hum.Health <= 0 then
		stopSkill(a)
		return
	end
	local pose, blade = Poses.sample(skill, t)
	pose.blade = blade
	if a.prev and t < BLEND then
		pose = Poses.mix(a.prev, pose, t / BLEND)
	end
	a.pose = pose
	applyPose(a, pose, pose.blade, w, carry, skill.strike and (running and 0 or 1) or nil)
end

------------------------------------------------------------------
-- Кто в мире: игроки и герои-боты
------------------------------------------------------------------
local shoulderPose = nil
task.spawn(function()
	local combat = script.Parent:WaitForChild("HeroCombat", 30)
	shoulderPose = combat and combat:WaitForChild("ShoulderPose", 30)
	for _, a in pairs(actors) do
		if a.mine then
			a.shoulder = shoulderPose
		end
	end
end)

local function addActor(character, holder)
	local root = character:WaitForChild("HumanoidRootPart", 15)
	local hum = character:WaitForChild("Humanoid", 15)
	if not root or not hum or not character.Parent then
		return
	end
	local mine = holder == player
	actors[character] = { character = character, holder = holder, root = root, hum = hum, mine = mine, wrote = {}, rest = {}, casts = {}, shoulder = mine and shoulderPose or nil }
end

local function onSwing(a, value)
	local index = string.match(tostring(value), "^(%w+):")
	if a and index then
		startStrike(a, tonumber(index) or index, 0.08) -- весть пришла уже в момент удара: замах пропускаем
	end
end

strikeEvent.Event:Connect(function(index)
	local a = player.Character and actors[player.Character]
	if not a then
		return
	end
	startStrike(a, index)
end)

freezeEvent.Event:Connect(function(seconds, back)
	local a = player.Character and actors[player.Character]
	if not a or not a.skill or not a.skill.strike or a.frozen then
		return
	end
	local now = os.clock()
	a.frozen = { t = now - a.start, untilT = now + seconds }
	a.start += seconds
	a.recoil = { start = now + seconds, power = back }
	Fx.freeze(seconds)
end)

-- Способность сработала: сервер ставит перезарядку CD_<слот>. С карточкой «Второй заряд» перезарядка
-- меняется и сама по себе, поэтому тогда смотрим, что запас Stock_<слот> уменьшился.
local function watchPlayer(p)
	local stock, cd = {}, {}
	-- Чужие удары: сервер пишет в Swing «удар:номер», когда засчитал взмах. Свой рисуем сразу при нажатии.
	if p ~= player then
		p:GetAttributeChangedSignal("Swing"):Connect(function()
			onSwing(p.Character and actors[p.Character], p:GetAttribute("Swing"))
		end)
	end
	p.AttributeChanged:Connect(function(name)
		local kind, slot = string.match(name, "^(%u%l*%u?)_([QWR])$")
		if kind ~= "CD" and kind ~= "Stock" then
			return
		end
		local v = p:GetAttribute(name)
		local cast = false
		if kind == "Stock" then
			cast = type(v) == "number" and type(stock[slot]) == "number" and v < stock[slot]
			stock[slot] = v
		else
			local prev = cd[slot]
			cd[slot] = v
			cast = p:GetAttribute("Stock_" .. slot) == nil and type(v) == "number" and v > workspace:GetServerTimeNow() + 0.3
				and (type(prev) ~= "number" or v > prev + 0.3)
		end
		local a = cast and p.Character and actors[p.Character]
		if a then
			onCast(a, slot)
		end
	end)
	p.CharacterAdded:Connect(function(c)
		addActor(c, p)
	end)
	if p.Character then
		task.spawn(addActor, p.Character, p)
	end
end

for _, p in ipairs(Players:GetPlayers()) do
	watchPlayer(p)
end
Players.PlayerAdded:Connect(watchPlayer)

-- Эффекты бота: деталей в SkillFx у него нет, поэтому зоны и лучи строим сами по точке CastAt
local function botFx(a, slot, variant, at)
	local class = classOf(a)
	local tag = class .. "." .. slot .. "." .. variant
	local cfg = Config.HeroClasses[class][slot][variant]
	if BODY[tag] == tag or typeof(at) ~= "Vector3" or not near(at) then
		return
	end
	local me = a.root.Position
	local d = Vector3.new(at.X - me.X, 0, at.Z - me.Z)
	local look = d.Magnitude > 0.5 and d.Unit or a.root.CFrame.LookVector
	local c = { who = a.holder, r = cfg.radius or cfg.burstRadius or 6, dur = cfg.duration or 1, from = me, center = Fx.ground(at) }
	if tag == "necro.Q.A" then
		local mid, half = me + look * 6, look:Cross(Vector3.yAxis) * (cfg.length / 2)
		c.from, c.to = Fx.ground(mid - half), Fx.ground(mid + half)
	elseif cfg.length or cfg.distance then
		c.to = me + look * math.min(d.Magnitude, cfg.length or cfg.distance)
	elseif tag == "rogue.Q.B" or tag == "necro.Q.B" or tag == "necro.W.C" then
		c.center = Fx.ground(me) -- эти способности встают вокруг самого героя
		c.cf, c.foes = flatFrame(a.root), foesNear(c.center, c.r)
		if tag == "necro.Q.B" then
			local all = c.foes
			holdFor(c, a, a.holder)
			c.foes = function() -- списка сервера у бота нет: стену проверяем сами
				local list = {}
				for _, p in ipairs(all()) do
					if c.clear(p - Vector3.new(0, 3, 0)) then
						table.insert(list, p)
					end
				end
				return list
			end
		end
	elseif tag == "rogue.W.C" then
		c.cf, c.dur, c.follow = flatFrame(a.root), 1.5, function()
			return at
		end
	elseif tag == "necro.W.B" then
		c.to = at
	end
	Show.play(tag, c)
end

-- Бот: сервер пишет в атрибут Cast фигуры «слот, вариант, номер» (BotHero)
local function watchBot(m)
	if not m:IsA("Model") or not string.match(m.Name, "^BotHero%d$") then
		return
	end
	task.spawn(function()
		addActor(m, m)
		m:GetAttributeChangedSignal("Swing"):Connect(function()
			onSwing(actors[m], m:GetAttribute("Swing"))
		end)
		m:GetAttributeChangedSignal("Cast"):Connect(function()
			local a = actors[m]
			local slot, variant = string.match(tostring(m:GetAttribute("Cast")), "^(%u)(%u)")
			if a and slot then
				startSkill(a, slot, variant)
				botFx(a, slot, variant, m:GetAttribute("CastAt"))
			end
		end)
	end)
end
for _, m in ipairs(workspace:GetChildren()) do
	watchBot(m)
end
workspace.ChildAdded:Connect(watchBot)

downEvent.Event:Connect(function(seconds, back)
	local a = player.Character and actors[player.Character]
	if not a or a.hum.Health <= 0 then
		return
	end
	stopSkill(a)
	local now = os.clock()
	if a.down then
		a.down.untilT = math.max(a.down.untilT, now + seconds)
	else
		a.down = { start = now, untilT = now + seconds, back = back }
	end
	a.character:SetAttribute("SkillPose", "down")
end)

------------------------------------------------------------------
-- Зоны способностей: сервер рисует кольцо в workspace.SkillFx, мы поднимаем из него шипы
------------------------------------------------------------------
-- Сервер подписывает детали способностей атрибутом Fx ("mage.W.A"). Саму деталь прячем и рисуем вместо неё
-- постановку из SkillShow. Подписи нет (предметы, пассивки) — деталь остаётся как была.
local function heroAt(userId)
	local p = type(userId) == "number" and Players:GetPlayerByUserId(userId)
	return p and p.Character and actors[p.Character] or nil
end

local function onSkillPart(obj)
	local tag = obj:GetAttribute("Fx")
	if not tag or not obj.Parent or not obj:IsA("BasePart") then
		return
	end
	-- издалека постановку не рисуем, и простая деталь сервера остаётся видна тем, кто подойдёт позже
	if tag ~= "hidden" and not near(obj.Position) then
		return
	end
	if obj.Name ~= "BoneWall" then
		obj.LocalTransparencyModifier = 1
	end
	local a = heroAt(obj:GetAttribute("FxOwner"))
	local size, cf, pos = obj.Size, obj.CFrame, obj.Position
	local c = { who = Players:GetPlayerByUserId(obj:GetAttribute("FxOwner") or 0), center = Fx.ground(pos), r = size.Y / 2, dur = obj:GetAttribute("FxTime") or 1, from = obj:GetAttribute("FxFrom"), power = obj:GetAttribute("FxPower") }
	if obj.Name == "BoneWall" then
		local half = cf.RightVector * (size.X / 2)
		c.from, c.to = Fx.ground(pos - half), Fx.ground(pos + half)
	elseif obj.Shape == Enum.PartType.Block then
		c.from, c.to = pos - cf.LookVector * (size.Z / 2), pos + cf.LookVector * (size.Z / 2)
	elseif obj.Shape == Enum.PartType.Ball then
		c.r = size.X / 2
		c.follow = function()
			return obj.Position
		end
	end
	if a then
		c.cf = flatFrame(a.root)
	end
	if tag == "necro.Q.B" then
		local held = obj:GetAttribute("FxSpots")
		c.foes, c.root = held and foesFrom(held) or foesNear(c.center, c.r), obj:GetAttribute("FxTime")
		holdFor(c, a, Players:GetPlayerByUserId(obj:GetAttribute("FxOwner") or 0))
	elseif tag == "necro.W.B" and a then
		a.souls = (a.souls or 0) + 1
		c.n = a.souls
	end
	if tag == "necro.W.C" then
		c.dur = Config.HeroClasses.necro.W.C.window -- столько секунд убитые в круге встают скелетами
	end
	if a and tag == "mage.W.A" then
		c.from = a.root.Position
	end
	c.n = obj:GetAttribute("FxCount") or c.n -- какой по счёту удар «Танца теней»
	if a and tag == "rogue.R.A.hit" then
		startStrike(a, (c.n - 1) % 3 + 1, 0.05, true)
	elseif a and tag == "rogue.R.A.end" then
		stopSkill(a)
		startSkill(a, "R", "B") -- вышел из тени на колено
	end
	Show.play(tag, c)
end
task.spawn(function()
	workspace:WaitForChild("SkillFx").ChildAdded:Connect(function(obj)
		task.defer(onSkillPart, obj)
	end)
end)

-- Чёрная метка: на кого упала, узнаём из события попаданий (она же перескакивает после убийства)
local mark = nil
ReplicatedStorage:WaitForChild("HeroRemotes"):WaitForChild("Hit").OnClientEvent:Connect(function(data)
	if typeof(data) ~= "table" or data.label ~= "mark" or typeof(data.target) ~= "Instance" then
		return
	end
	local target = data.target
	local root = target:FindFirstChild("HumanoidRootPart") or target.PrimaryPart
	if not root or not near(root.Position) then
		return
	end
	local hum = target:FindFirstChildOfClass("Humanoid")
	local a = data.attacker and data.attacker.Character and actors[data.attacker.Character]
	local id = {}
	if a and a.mine then
		mark = id -- у своей метки одна цель: прошлый прицел гаснет
	end
	-- метка перескакивает с остатком времени, а карточка «Долгая метка» его удлиняет: срок знает сервер
	local ends = data.attacker and data.attacker:GetAttribute("MarkUntil") or 0
	local left = ends - workspace:GetServerTimeNow()
	Show.play("rogue.W.C", { who = data.attacker, cf = a and flatFrame(a.root) or root.CFrame, dur = left > 0 and left or Config.HeroClasses.rogue.W.C.duration, follow = function()
		return root.Position
	end, alive = function()
		return root.Parent ~= nil and target.Parent ~= nil and (not hum or hum.Health > 0) and (not (a and a.mine) or mark == id)
	end })
end)

------------------------------------------------------------------
-- Кадр. Перенос ищем и перед отрисовкой: иначе герой на кадр мелькнёт уже на новом месте.
------------------------------------------------------------------
RunService:BindToRenderStep("SkillActionJump", Enum.RenderPriority.First.Value + 1, function()
	local now = os.clock()
	for _, a in pairs(actors) do
		if a.root.Parent and not a.travel then
			watchJump(a, now)
			if a.travel then
				stepActor(a, now)
			end
		end
	end
end)

RunService.PreSimulation:Connect(function()
	local now = os.clock()
	local cam = workspace.CurrentCamera
	local eye = cam and cam.CFrame.Position
	for character, a in pairs(actors) do
		if not character.Parent or not a.root.Parent then
			actors[character] = nil
		else
			a.watchStaff = eye ~= nil and (a.root.Position - eye).Magnitude < 90 and isStaff(character)
			stepActor(a, now)
		end
	end
end)
