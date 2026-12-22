-- LocalScript "SkillAction" -> StarterPlayerScripts
-- Экшен в способностях (замечание ilias: «анимация скачка и других способностей ужасная, нужен экшен»).
--   1. Движение тела: у каждой способности трёх классов свой приём (Shared.SkillPoses) — сальто, выпад,
--      подсечка, удар мечом в землю. Видно у себя, у других игроков и у героев-ботов.
--   2. Скачок и рывок: сервер переносит героя мгновенно, а здесь тело долетает до места по дуге, за ним
--      остаются силуэты и полосы скорости, камера едет следом, в конце удар о землю с осколками.
--   3. Следы ударов: дуга от клинка, трещины и камни от ударов о землю, кристаллы и кости из зон.
--   4. Падение своего героя от сильного удара (просит CombatFeel событием Down).
--   5. Посох мага в выстреле смотрит навершием вперёд: запястье доворачивает его вслед за рукой.
-- Только картинка: положение героя, урон и правила считает сервер. Выключите скрипт — игра пойдёт так же.
-- Суставы двигаем через Transform в PreSimulation, поверх анимации ходьбы: так работает и у новых аватаров
-- (AnimationConstraint), и у старых (Motor6D). Рассчитано на 6–9 кадров в секунду: эффекты живут от 0,35 с.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Poses = require(Shared:WaitForChild("SkillPoses"))
local Geo = require(Shared:WaitForChild("MapGeo")).new(Config)

local LiteMode = require(script.Parent:WaitForChild("LiteMode"))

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
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90))

local folder = Instance.new("Folder")
folder.Name = "SkillAction"

local downEvent = Instance.new("BindableEvent")
downEvent.Name = "Down"
downEvent.Parent = folder
folder.Parent = workspace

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

-- Удар о землю: волна, трещины и камни, которые подлетают и падают
local STONE = Color3.fromRGB(120, 110, 98)
local function slam(pos, radius, color)
	local y = ground(pos.X, pos.Z, pos.Y - 3)
	local center = Vector3.new(pos.X, y + 0.3, pos.Z)
	local ring = fxPart(Enum.PartType.Cylinder, Vector3.new(0.5, 2, 2), CFrame.new(center) * UPRIGHT, color, nil, 0.15)
	tween(ring, 0.42, { Size = Vector3.new(0.3, radius * 2, radius * 2), Transparency = 1 })
	Debris:AddItem(ring, 0.45)
	local spin = rng:NextNumber(0, 6)
	for i = 1, amount(6) do
		local a = spin + i * math.pi / 3 + rng:NextNumber(-0.25, 0.25)
		local len = radius * rng:NextNumber(0.5, 0.9)
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		local at = center + dir * (len / 2 + 0.6)
		at = Vector3.new(at.X, ground(at.X, at.Z, y) + 0.12, at.Z)
		local crack = fxPart(Enum.PartType.Block, Vector3.new(0.45, 0.16, len), CFrame.lookAt(at, at + dir), color:Lerp(Color3.new(1, 1, 1), 0.3))
		tween(crack, 0.9, { Transparency = 1, Size = Vector3.new(0.08, 0.1, len) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		Debris:AddItem(crack, 0.95)
	end
	for _ = 1, amount(8) do
		local a = rng:NextNumber(0, 2 * math.pi)
		local r = rng:NextNumber(0.4, 0.9) * radius
		local s = rng:NextNumber(0.4, 0.95)
		local out = Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
		local rock = fxPart(Enum.PartType.Block, Vector3.new(s, s * 0.8, s), CFrame.new(center + out * 0.3) * CFrame.Angles(a, a * 2, 0), STONE, Enum.Material.Slate)
		local top = CFrame.new(center + out * 0.75 + Vector3.new(0, rng:NextNumber(2, 4), 0)) * CFrame.Angles(a * 3, a, 1)
		local fall = CFrame.new(center + out - Vector3.new(0, 0.6, 0)) * CFrame.Angles(a * 5, a, 2)
		tween(rock, 0.22, { CFrame = top })
		task.delay(0.22, function()
			if rock.Parent then
				tween(rock, 0.32, { CFrame = fall }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			end
		end)
		Debris:AddItem(rock, 0.65)
	end
end

-- Дуга от клинка вокруг героя: from и to — углы от взгляда, градусы; высота от земли — y
local function slashArc(cf, radius, from, to, y, color)
	local count = math.max(5, amount(11))
	local step = (to - from) / count
	local seg = 2 * math.pi * radius * math.abs(step) / 360 * 1.15
	for i = 1, count do
		local k = (i - 0.5) / count
		local thick = math.sin(k * math.pi) -- серп: к концам тоньше
		local at = cf * CFrame.new(0, y, 0) * CFrame.Angles(0, math.rad(from + step * (i - 0.5)), 0)
		local p = fxPart(Enum.PartType.Block, Vector3.new(seg, 0.12 + 0.2 * thick, 0.35 + 1.1 * thick), at * CFrame.new(0, 0, -radius),
			color:Lerp(Color3.new(1, 1, 1), 0.35 + 0.35 * thick), nil, 0.05)
		tween(p, 0.4, { Transparency = 1, CFrame = at * CFrame.new(0, 0, -radius - 1.2) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		Debris:AddItem(p, 0.45)
	end
end

-- Из земли в зоне способности вырываются шипы: кристаллы мага или кости Повелителя мёртвых
local BONE = Color3.fromRGB(226, 218, 196)
local function eruption(center, radius, color, bones)
	local count = amount(10)
	for i = 1, count do
		local a = i / count * 2 * math.pi + rng:NextNumber(-0.2, 0.2)
		local r = radius * (i % 2 == 0 and rng:NextNumber(0.65, 0.9) or rng:NextNumber(0.2, 0.55))
		local x, z = center.X + math.cos(a) * r, center.Z + math.sin(a) * r
		local h = rng:NextNumber(2.2, 4) * (bones and 0.85 or 1.15)
		local lean = CFrame.new(x, ground(x, z, center.Y), z) * CFrame.Angles(0, -a, 0) * CFrame.Angles(0, 0, math.rad(bones and 16 or -16))
		local size = bones and Vector3.new(0.45, h, 0.45) or Vector3.new(0.8, h, 0.8)
		local low, high = lean * CFrame.new(0, -h * 0.6, 0), lean * CFrame.new(0, h * 0.42, 0)
		local pieces = { { fxPart(Enum.PartType.Block, size, low, bones and BONE or color, bones and Enum.Material.Slate or nil, bones and 0 or 0.1), CFrame.new() } }
		if bones then
			-- костяная рука: три пальца, загнутых к центру
			for f = -1, 1 do
				local rel = CFrame.new(-0.18, h / 2 + 0.3, f * 0.32) * CFrame.Angles(math.rad(f * 14), 0, math.rad(28))
				table.insert(pieces, { fxPart(Enum.PartType.Block, Vector3.new(0.18, 0.85, 0.18), low * rel, BONE, Enum.Material.Slate), rel })
			end
		end
		for _, piece in ipairs(pieces) do
			local p, rel = piece[1], piece[2]
			tween(p, 0.16, { CFrame = high * rel }, Enum.EasingStyle.Back)
			task.delay(0.65, function()
				if p.Parent then
					tween(p, 0.35, { CFrame = low * rel, Transparency = bones and 0 or 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
				end
			end)
			Debris:AddItem(p, 1.05)
		end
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

local actors = {} -- [character] = { holder, root, hum, skill, start, travel, down, last, lastT, castAt }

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
local function applyPose(a, pose, blade, w, carry)
	local character = a.character
	local size = a.hum and a.hum.HipHeight > 0 and math.clamp(a.hum.HipHeight / 2, 0.6, 1.8) or 1
	for _, key in ipairs(Poses.JOINTS) do
		local j = joint(character, key)
		if j then
			local r = pose[key]
			local target = r and turn(r) or CFrame.new()
			if key == "root" then
				if r then
					target = CFrame.new(r[4] * size, r[5] * size, r[6] * size) * target
				end
				write(a, key, j, CFrame.new(carry or Vector3.zero) * restOf(a, key, j):Lerp(target, w))
			else
				write(a, key, j, restOf(a, key, j):Lerp(target, w))
			end
		end
	end
	local wrist = blade and joint(character, "rw")
	if wrist then
		write(a, "rw", wrist, restOf(a, "rw", wrist):Lerp(Poses.wrist(CFrame, pose, blade, a.staff), w))
	end
end

local function strikeFx(a)
	local skill, root = a.skill, a.root
	if not near(root.Position) then
		return
	end
	local color = colorOf(a)
	if skill.quake then
		local at = root.Position + root.CFrame.LookVector * 2.5
		slam(at, 5, color)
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

local function startSkill(a, slot, variant)
	local skill = Poses.get(classOf(a), slot, variant)
	if not skill or a.down then
		return
	end
	a.skill, a.start, a.slot = skill, os.clock(), slot
	a.exitAt, a.struck, a.slashed = nil, false, false
	a.staff = isStaff(a.character)
	if not joint(a.character, "rs") then
		return -- тело R6: суставы другие, поз для него нет, пусть остаётся обычный взмах
	end
	a.character:SetAttribute("SkillPose", true) -- плечо отпускает HeroCombat, след клинка включает WeaponLook
	if a.mine then
		feel("Kick", rng:NextNumber() < 0.5 and -2 or 2, -0.8, 6)
	end
end

local function stopSkill(a)
	a.skill, a.travel = nil, nil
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
	if skill.fall then
		slam(a.root.Position, 7, colorOf(a))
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
	if not a.struck and t >= skill.keys[2][1] * 0.7 then
		a.struck = true
		strikeFx(a)
	end
	if skill.slash and not a.slashed and t >= skill.slash then
		a.slashed = true
		if near(a.root.Position) then
			local color = colorOf(a)
			if skill.low then
				slashArc(a.root.CFrame, 6, 170, -170, -2.3, color)
			else
				slashArc(a.root.CFrame, 5, 130, -130, 0.2, color)
			end
			if a.mine then
				feel("Kick", -3.5, -0.8, -3)
			end
		end
	end
	-- дошёл до удара и побежал дальше: ноги отпускаем
	if not a.exitAt and t >= Poses.settle(skill) then
		local v = a.root.AssemblyLinearVelocity
		if Vector3.new(v.X, 0, v.Z).Magnitude > 4 then
			a.exitAt = now
		end
	end
	local w = math.clamp(t / FADE_IN, 0.35, 1) * math.clamp((length - t) / FADE_OUT, 0, 1)
	if a.exitAt then
		w = math.min(w, math.clamp(1 - (now - a.exitAt) / FADE_OUT, 0, 1))
	end
	if t >= length or (a.exitAt and w <= 0) or a.hum.Health <= 0 then
		stopSkill(a)
		return
	end
	local pose, blade = Poses.sample(skill, t)
	applyPose(a, pose, blade, w, carry)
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
	actors[character] = { character = character, holder = holder, root = root, hum = hum, mine = mine, wrote = {}, rest = {}, shoulder = mine and shoulderPose or nil }
end

-- Способность сработала: сервер ставит перезарядку CD_<слот>. С карточкой «Второй заряд» перезарядка
-- меняется и сама по себе, поэтому тогда смотрим, что запас Stock_<слот> уменьшился.
local function watchPlayer(p)
	local stock, cd = {}, {}
	p.AttributeChanged:Connect(function(name)
		local kind, slot = string.match(name, "^(%u%l*%u?)_([QW])$")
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

-- Бот: сервер пишет в атрибут Cast фигуры «слот, вариант, номер» (BotHero)
local function watchBot(m)
	if not m:IsA("Model") or not string.match(m.Name, "^BotHero%d$") then
		return
	end
	task.spawn(function()
		addActor(m, m)
		m:GetAttributeChangedSignal("Cast"):Connect(function()
			local a = actors[m]
			local slot, variant = string.match(tostring(m:GetAttribute("Cast")), "^(%u)(%u)")
			if a and slot then
				startSkill(a, slot, variant)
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
local ERUPT = {
	{ Color3.fromRGB(150, 120, 255), false }, -- Искажение реальности
	{ Color3.fromRGB(120, 200, 120), true }, -- Хватка мёртвых
	{ Color3.fromRGB(190, 110, 200), true }, -- Армия павших
}
task.spawn(function()
	local fx = workspace:WaitForChild("SkillFx", 60)
	if not fx then
		return
	end
	fx.ChildAdded:Connect(function(obj)
		task.defer(function()
			if not obj.Parent or not obj:IsA("Part") or obj.Shape ~= Enum.PartType.Cylinder or obj.Size.X >= 1 then
				return
			end
			local radius = obj.Size.Y / 2
			if radius < 5 or not near(obj.Position) then
				return
			end
			for _, e in ipairs(ERUPT) do
				local c = e[1]
				if math.abs(obj.Color.R - c.R) + math.abs(obj.Color.G - c.G) + math.abs(obj.Color.B - c.B) < 0.02 then
					eruption(obj.Position - Vector3.new(0, 3, 0), math.min(radius, 14), e[1], e[2])
				end
			end
		end)
	end)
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
