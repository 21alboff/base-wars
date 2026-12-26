-- ModuleScript "MatchIntroStory" -> StarterPlayerScripts.Client
-- Полная заставка матча: сцены истории короля Королевства и короля Детей Полуночи.
-- Время, камера и подписи — Shared.MatchIntroRules, кадры ведёт MatchIntro.client.lua: на каждую сцену он зовёт
-- Story.Scenes.<id>(ctx) и получает покадровую функцию step(t) и уборку finish().
-- Действующих лиц построил сервер (workspace.MatchIntroCast, атрибут Role), войска — в Arena (атрибут IntroCast).
-- Здесь их только двигают, поэтому всё видно лишь на этом экране.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Rules = require(Shared:WaitForChild("MatchIntroRules"))
local Rig = require(Shared:WaitForChild("IntroRig"))
local Bank = require(Shared:WaitForChild("SoundBank"))
local GateLift = require(Shared:WaitForChild("GateLift"))
local LiteMode = require(script.Parent:WaitForChild("LiteMode"))
local Beast = require(script.Parent:WaitForChild("BeastPose"))
local Ogre = require(script.Parent:WaitForChild("OgrePose"))

local Story = {}
local Scenes = {}
Story.Scenes = Scenes

local GOLD = Color3.fromRGB(255, 205, 80)
local BLUE = Color3.fromRGB(47, 104, 224)
local VIOLET = Color3.fromRGB(122, 52, 168)
local STEEL = Color3.fromRGB(255, 240, 205)
local AWAY = CFrame.new(0, -300, 0)

local smooth = Rules.smooth
local sin, cos, max, min, pi = math.sin, math.cos, math.max, math.min, math.pi

-- направление в осях модели: вправо, вверх, вперёд
local function V(right, up, forward)
	return Vector3.new(right, up, -forward)
end

-- k от 0 до 1, пока t идёт от a до b
local function span(t, a, b)
	return smooth((t - a) / (b - a))
end

------------------------------------------------------------------
-- Действующие лица
------------------------------------------------------------------
local actors = {} -- [роль] = { model, rig, feet }
Story.actors = actors
local ctx = nil -- { part, floorAt, side } от MatchIntro.client.lua

function Story.begin(context)
	ctx = context
	table.clear(actors)
	Story.join()
end

-- Берёт в показ тех, кто доехал; опоздавшие встают в сцену, как только появятся
function Story.join()
	local folder = workspace:FindFirstChild("MatchIntroCast")
	for _, m in ipairs(folder and folder:GetChildren() or {}) do
		local role = m:GetAttribute("Role")
		if role and not actors[role] then
			actors[role] = { model = m, rig = Rig.new(m), feet = AWAY, pose = {} }
		end
	end
end

-- показ кончился: сервер убирает модели, ссылки на них не держим
function Story.finish()
	table.clear(actors)
	ctx = nil
end

-- доехали ли все, кого построил сервер
function Story.ready()
	local folder = workspace:FindFirstChild("MatchIntroCast")
	local count = folder and folder:GetAttribute("Count")
	return count ~= nil and #folder:GetChildren() >= count
end

function Story.hide()
	for _, a in pairs(actors) do
		if a.feet ~= AWAY then
			a.feet = AWAY
			a.model:PivotTo(AWAY)
		end
	end
end

-- Ставит модель: ноги в (x, y, z), y = nil — на землю; yaw — куда смотрит: 0 — к замку врага (+X), 90 — к -Z
local function put(role, x, y, z, yaw, tilt)
	local a = actors[role]
	if not a then
		return nil
	end
	local r = math.rad(yaw)
	local pos = Vector3.new(x, y or ctx.floorAt(x, z), z)
	a.feet = CFrame.lookAt(pos, pos + Vector3.new(cos(r), 0, -sin(r)))
	if tilt then
		a.feet *= tilt
	end
	a.model:PivotTo(a.feet)
	return a
end

local function yawTo(x, z, tx, tz)
	return math.deg(math.atan2(-(tz - z), tx - x))
end

local function act(a, pose)
	if a and a.rig then
		a.pose = pose
		Rig.solve(a.rig, pose)
	end
end

-- Плащ: flow — насколько его относит назад, дальше он сам колышется; lean — наклон корпуса вперёд: ниже пояса
-- плащ всё равно свисает к земле
local function cloak(pose, t, flow, lean)
	for i = 1, 3 do
		pose["Cape" .. i] = { (i > 1 and (lean or 0) * 0.55 or 0) - flow * (i == 1 and 0.75 or 0.32) + sin(t * 5.5 - i * 0.9) * (0.03 + flow * 0.1), 0, sin(t * 3.1 - i) * 0.03 }
	end
	return pose
end

-- Дыхание: грудь и голова чуть ходят, иначе стоящий выглядит статуей
local function breathe(pose, t)
	local s = pose.Spine or { 0, 0, 0 }
	pose.Spine = { s[1] + sin(t * 2.2) * 0.025, s[2], s[3] }
	return pose
end

-- Вещь item в руке side у актёра a: blade — куда смотрит клинок (в осях модели). Нет скелета — у бока.
local function hold(item, a, side, blade)
	local it = actors[item]
	if not (it and a) then
		return
	end
	local grip, out
	local hand, fore = a.rig and a.rig.bones[side .. "Hand"], a.rig and a.rig.bones[side .. "ForeArm"]
	if hand and fore then
		out = (hand.at - fore.at).Unit
		grip = hand.at + out * 0.32
	else
		grip, out = V(side == "Left" and -1.3 or 1.3, 3, 0.6), V(0, 0, 1)
	end
	local up = blade.Unit
	local edge = out - up * out:Dot(up)
	edge = edge.Magnitude > 0.05 and edge.Unit or up:Cross(Vector3.new(1, 0, 0)).Unit
	it.feet = a.feet * CFrame.fromMatrix(grip, edge, up)
	it.model:PivotTo(it.feet)
	return it
end

-- Щит на левом предплечье, лицом в face
local function guard(a, face)
	local it = actors.Shield
	if not (it and a) then
		return
	end
	local hand = a.rig and a.rig.bones.LeftHand
	local at = (hand and hand.at or V(-1.3, 3, 0.6)) + face.Unit * 0.45
	it.feet = a.feet * CFrame.lookAt(at, at + face)
	it.model:PivotTo(it.feet)
end

-- где кисть актёра в мире
local function handAt(a, side)
	local hand = a and a.rig and a.rig.bones[side .. "Hand"]
	return a and a.feet * (hand and hand.at or V(side == "Left" and -1.3 or 1.3, 3, 0.6)) or Vector3.zero
end

local function stand()
	return { LeftArm = V(-0.3, -1, 0.05), LeftForeArm = V(-0.12, -1, 0.35), RightArm = V(0.3, -1, 0.05), RightForeArm = V(0.12, -1, 0.35),
		LeftUpLeg = V(-0.12, -1, 0.04), LeftLeg = V(-0.05, -1, -0.04), RightUpLeg = V(0.12, -1, 0), RightLeg = V(0.06, -1, -0.08) }
end

local function with(base, more)
	for k, v in pairs(more) do
		base[k] = v
	end
	return base
end

-- бег: ноги и руки в противоход, корпус вперёд
local function run(t, speed)
	local phase = t * speed
	local pose = { Spine02 = { -0.26, sin(phase) * 0.12, 0 }, Head = { 0.12, 0, 0 } }
	Rig.stride(pose, phase, 0.95)
	local s = sin(phase)
	pose.LeftArm, pose.LeftForeArm = V(-0.35, -1, s * 0.7), V(-0.1, -0.5, 0.75 + s * 0.4)
	pose.RightArm, pose.RightForeArm = V(0.35, -1, -s * 0.7), V(0.1, -0.5, 0.75 - s * 0.4)
	return pose
end

local function walk(t, speed)
	local phase = t * speed
	local pose = stand()
	Rig.stride(pose, phase, 0.42)
	local s = sin(phase)
	pose.LeftArm, pose.RightArm = V(-0.3, -1, s * 0.35), V(0.3, -1, -s * 0.35)
	pose.Spine02 = { -0.04, s * 0.06, 0 }
	return pose
end

------------------------------------------------------------------
-- Позы боя (правая рука с мечом)
------------------------------------------------------------------
local function raised() -- замах над правым плечом
	return { RightArm = V(0.55, 0.65, -0.15), RightForeArm = V(0.1, 0.9, -0.35), LeftArm = V(-0.7, -0.5, 0.4), LeftForeArm = V(-0.3, 0, 0.9),
		LeftUpLeg = V(-0.12, -0.85, 0.5), LeftLeg = V(-0.08, -1, -0.12), RightUpLeg = V(0.2, -0.9, -0.42), RightLeg = V(0.1, -0.9, -0.5),
		Spine02 = { 0.12, -0.45, 0 }, Head = { -0.08, 0.35, 0 } }
end

local function cut() -- удар прошёл слева внизу
	return { RightArm = V(-0.35, -0.35, 0.85), RightForeArm = V(-0.6, -0.35, 0.7), LeftArm = V(-0.75, -0.5, -0.35), LeftForeArm = V(-0.6, -0.7, 0.3),
		LeftUpLeg = V(-0.15, -0.7, 0.75), LeftLeg = V(-0.08, -1, -0.15), RightUpLeg = V(0.2, -0.85, -0.6), RightLeg = V(0.1, -0.7, -0.75),
		Spine02 = { -0.32, 0.55, 0 }, Head = { 0.1, -0.3, 0 } }
end

local function block() -- меч поперёк груди, пятится
	return { RightArm = V(0.35, -0.35, 0.8), RightForeArm = V(-0.75, 0.35, 0.5), LeftArm = V(-0.5, -0.15, 0.8), LeftForeArm = V(0.45, 0.65, 0.55),
		LeftUpLeg = V(-0.25, -0.8, 0.5), LeftLeg = V(-0.12, -1, -0.1), RightUpLeg = V(0.3, -0.75, -0.65), RightLeg = V(0.12, -0.75, -0.6),
		Spine02 = { 0.26, 0.1, 0 }, Head = { -0.12, 0, 0 } }
end

local BLADE_UP, BLADE_CUT, BLADE_BLOCK = V(-0.35, 1, -0.55), V(-0.75, -0.25, 0.75), V(-1, 0.35, 0.15)

-- Взмах: from — начало замаха, hit — миг удара. Возвращает позу и куда смотрит клинок.
local function swing(t, from, hit, rest, restBlade)
	local pose = Rig.track({ { from, rest }, { hit - 0.14, raised() }, { hit, cut() }, { hit + 0.35, cut() }, { hit + 0.8, rest } }, t)
	local blade
	if t < hit - 0.14 then
		blade = restBlade:Lerp(BLADE_UP, span(t, from, hit - 0.14))
	elseif t < hit + 0.35 then
		-- клинок идёт вперёд по дуге, а не кратчайшим путём сквозь тело
		local k = math.clamp((t - hit + 0.14) / 0.14, 0, 1)
		blade = k < 0.5 and BLADE_UP:Lerp(V(0.1, 0.45, 1), k * 2) or V(0.1, 0.45, 1):Lerp(BLADE_CUT, k * 2 - 1)
	else
		blade = BLADE_CUT:Lerp(restBlade, span(t, hit + 0.35, hit + 0.8))
	end
	return pose, blade
end

------------------------------------------------------------------
-- Звери. Волк и кабан двигаются так же, как в бою (BeastPose): идут своими лапами, припадают, прыгают, таранят.
-- Голем и модель со старыми костями дышат и качают лапами
------------------------------------------------------------------
-- Зверь для BeastPose; false — костей не хватает
local function animal(a, role)
	if a.beast ~= nil then
		return a.beast
	end
	a.beast = false
	local bones = a.rig and a.rig.bones
	if not bones or role == "Golem" then
		return false
	end
	local boar = string.find(role, "Boar") ~= nil
	local sk, list = Beast.skeleton(boar).at, {}
	for name in pairs(sk) do
		local b = bones[name]
		if not b then
			return false
		end
		list[name] = { b.bone, b.rest, b.inv }
	end
	local s = (bones.LegBL.pos - bones.LegFL.pos).Magnitude / (sk.LegBL - sk.LegFL).Magnitude
	local note = {} -- то, что в бою пишет в атрибуты сервер
	a.beast = Beast.actor({ GetAttribute = function(_, name)
		return note[name]
	end }, boar, s, list)
	a.beast.note, a.beast.middle, a.beast.seed = note, CFrame.new(bones.LegFL.pos - sk.LegFL * s), #role + string.byte(role, -1)
	return a.beast
end

-- hits — секунды сцены, когда зверь бьёт: волк прыгает, кабан таранит (разбег и замах — до этой секунды)
local WINDUP, DASH = 0.6, 0.4
local function fight(st, t, hits)
	local note, boar = st.note, st.boar
	note.Move, note.WindupAt, note.WindupLen, note.StrikeAt, note.DashUntil = boar and "charge" or "bite", nil, nil, nil, nil
	for _, at in ipairs(hits or {}) do
		local go = boar and at - DASH or at
		if t >= go - WINDUP and t < go then
			note.WindupAt, note.WindupLen = go - WINDUP, WINDUP
		elseif t >= go then
			note.StrikeAt = not boar and at or nil
			note.DashUntil = boar and at or nil
		end
	end
end

local function wild(role, x, y, z, yaw, t, hits, tilt, hurt)
	local a = actors[role]
	local st = a and animal(a, role)
	if not st then
		return false
	end
	local dt = t - (st.last or -1)
	st.last = t
	if dt < 0 or dt > 0.5 then -- новая сцена: прежний шаг и удары забыты
		st.gait, st.windup, st.attacks, st.hurtAt, st.ran, dt = nil, nil, nil, nil, nil, 1 / 60
	end
	fight(st, t, hits)
	st.note.HurtAt = hurt
	st.near = true
	put(role, x, y, z, yaw, tilt)
	local body = Beast.act(st, a.feet * st.middle, t, dt)
	a.model:PivotTo(a.feet * st.middle * body * st.middle:Inverse())
	return true
end

local function beast(role, x, y, z, yaw, t, bite, tilt)
	local a = put(role, x, y, z, yaw, tilt)
	if a and a.rig then
		local pose = { Head = { 0.05 * sin(t * 4 + x) + (bite or 0) * 0.35, 0, 0 }, Jaw = { -(bite or 0) * 0.5, 0, 0 },
			Tail = { 0, sin(t * 7 + z) * 0.35, 0 } }
		for i, leg in ipairs({ "LegFL", "LegBR", "LegFR", "LegBL" }) do
			pose[leg] = { (i <= 2 and 1 or -1) * sin(t * 9 + x) * 0.12 + (bite or 0) * (i % 2 == 1 and 0.7 or -0.5), 0, 0 }
		end
		act(a, pose)
	end
	return a
end

-- Огр: те же клипы, что в бою (OgrePose). plan — что играть и когда, hits — секунды, когда его бьют
local SMALL = CFrame.new(0, -3.1, -0.095) -- середина нижнего края трости от её места в кулаке
local FLESH = { Chest = true, Head = true, Jaw = true, Belly = true, Chin = true }
local function dandy(x, y, z, yaw, t, plan, hits)
	local a = put("Ogre", x, y, z, yaw)
	if not (a and a.rig) then
		return
	end
	if not a.ogre then
		local b = a.rig.bones
		for name in pairs(Ogre.BONES) do
			if not b[name] then
				return -- костей не хватает: стоит как есть
			end
		end
		local list, s = {}, (b.ArmR.pos - b.ArmL.pos).Magnitude / (Ogre.AT.ArmR - Ogre.AT.ArmL).Magnitude
		for name in pairs(Ogre.BONES) do
			list[name] = { b[name].bone, b[name].rest, b[name].inv }
		end
		a.ogre = { bones = list, scale = s, middle = CFrame.new(b.Chest.pos - Ogre.AT.Chest * s) }
	end
	local pose
	for i, p in ipairs(plan) do
		if t >= p[1] or i == 1 then
			local now = Ogre.clip(p[2], p[3] + (t - p[1]) * p[4])
			local k = p[5] > 0 and smooth((t - p[1]) / p[5]) or 1
			pose = pose and Ogre.mix(pose, now, k) or now
		end
	end
	for _, at in ipairs(hits) do
		local u = t - at
		if u >= 0 and u < Ogre.length("Hurt") and plan[#plan][1] > t then
			Ogre.add(pose, Ogre.clip("Hurt", u, FLESH), 1)
		end
	end
	local st = a.ogre
	st.pose = pose
	local function sized(cf)
		return CFrame.new(cf.Position * st.scale) * cf.Rotation
	end
	local body = a.feet * st.middle * sized(pose.Body)
	a.model:PivotTo(body * st.middle:Inverse())
	Ogre.bend(st.bones, pose)
	local cane = actors.OgreCane
	if cane then
		cane.feet = body * sized(Ogre.cane(pose)) * sized(SMALL)
		cane.model:PivotTo(cane.feet)
	end
end

------------------------------------------------------------------
-- Частицы из деталей и дым. Детали строятся в начале сцены, поэтому ничего не дёргается посреди кадра.
------------------------------------------------------------------
local function amount(n)
	return LiteMode.isOn() and math.ceil(n * 0.5) or n
end

-- Разлёт: n деталей из точки from(миг взрыва at). Возвращает покадровую функцию.
local function burst(n, at, from, colors, opts)
	opts = opts or {}
	local rng = Random.new(opts.seed or 7)
	local list = {}
	for i = 1, amount(n) do
		local s = (opts.size or 0.5) * rng:NextNumber(0.6, 1.3)
		local coin = opts.coin
		local p = ctx.part("Chip", coin and Vector3.new(0.18, 0.9, 0.9) or Vector3.new(s, s, s), AWAY, colors[(i - 1) % #colors + 1],
			coin and Enum.Material.Metal or opts.neon and Enum.Material.Neon or Enum.Material.Slate, coin and { Shape = Enum.PartType.Cylinder } or nil)
		local a = rng:NextNumber(0, 2 * pi)
		local power = (opts.power or 14) * rng:NextNumber(0.4, 1)
		local lift = rng:NextNumber(0.3, 1.1) * (opts.lift or 1)
		local push = opts.push or Vector3.zero
		list[i] = { part = p, v = Vector3.new(cos(a) * power * 0.7, power * lift, sin(a) * power * 0.7) + push,
			spin = Vector3.new(rng:NextNumber(-9, 9), rng:NextNumber(-9, 9), rng:NextNumber(-9, 9)), late = rng:NextNumber(0, opts.spread or 0) }
	end
	local gravity, floor, life = opts.gravity or 40, opts.floor or -1e9, opts.life or 1.6
	return function(t)
		for _, c in ipairs(list) do
			local u = t - at - c.late
			if u <= 0 or u > life then
				c.part.CFrame = AWAY
			else
				local pos = from + c.v * u - Vector3.new(0, gravity * u * u / 2, 0)
				if pos.Y < floor + 0.3 then
					pos = Vector3.new(pos.X, floor + 0.3, pos.Z)
				end
				c.part.CFrame = CFrame.new(pos) * CFrame.Angles(c.spin.X * u, c.spin.Y * u, c.spin.Z * u)
			end
		end
	end
end

-- Источник дыма или огня в точке. rate — клубов в секунду, size — их размер.
local function smoke(pos, size, color, rate, opts)
	opts = opts or {}
	local holder = ctx.part("Smoke", opts.area or Vector3.new(1, 1, 1), CFrame.new(pos), color, Enum.Material.SmoothPlastic, { Transparency = 1 })
	local e = Instance.new("ParticleEmitter")
	e.Texture = opts.fire and "rbxasset://textures/particles/fire_main.dds" or "rbxasset://textures/particles/smoke_main.dds"
	e.Color = ColorSequence.new(color)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size * 0.5), NumberSequenceKeypoint.new(1, size * 1.5) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.15, opts.clear or 0.35), NumberSequenceKeypoint.new(1, 1) })
	e.Lifetime = NumberRange.new((opts.life or 2) * 0.7, opts.life or 2)
	e.Speed = NumberRange.new((opts.speed or 3) * 0.5, opts.speed or 3)
	e.SpreadAngle = Vector2.new(opts.spread or 40, opts.spread or 40)
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = NumberRange.new(-25, 25)
	e.LightEmission = opts.fire and 0.8 or 0
	e.LightInfluence = opts.fire and 0 or 1
	e.Rate = amount(rate)
	e.Enabled = opts.on ~= false
	e.Parent = holder
	return e
end

local function lamp(parent, color, range, brightness)
	local l = Instance.new("PointLight")
	l.Color, l.Range, l.Brightness = color, range, brightness
	l.Parent = parent
	return l
end

-- Светящееся кольцо на земле из коротких брусков
local function ring(color)
	local n = LiteMode.isOn() and 14 or 24
	local list = {}
	for i = 1, n do
		list[i] = ctx.part("Ring", Vector3.new(0.16, 0.12, 1), AWAY, color, Enum.Material.Neon)
	end
	return function(center, radius, alpha)
		for i, p in ipairs(list) do
			local a = i * 2 * pi / n
			p.Size = Vector3.new(0.16, 0.12, 2 * pi * radius / n + 0.04)
			p.CFrame = center and CFrame.new(center) * CFrame.Angles(0, a, 0) * CFrame.new(radius, 0, 0) or AWAY
			p.Transparency = alpha or 0
		end
	end
end

-- След за клинком: лента, которую рисует сам Roblox, пока след включён
local function trail(item, color)
	local a = actors[item]
	if not a then
		return function() end
	end
	local body = a.model:FindFirstChildWhichIsA("BasePart", true)
	if not body then
		return function() end
	end
	local h = Rules.role(item).height
	local low, tip = Instance.new("Attachment"), Instance.new("Attachment")
	low.Name, tip.Name = "IntroTrail", "IntroTrail"
	low.Parent, tip.Parent = body, body
	low.WorldPosition = (a.model:GetPivot() * CFrame.new(0, h * 0.35, 0)).Position
	tip.WorldPosition = (a.model:GetPivot() * CFrame.new(0, h * 0.86, 0)).Position
	local tr = Instance.new("Trail")
	tr.Name = "IntroTrail"
	tr.Attachment0, tr.Attachment1 = low, tip
	tr.Color = ColorSequence.new(color)
	tr.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 1) })
	tr.LightEmission, tr.Lifetime, tr.FaceCamera = 0.8, 0.22, false
	tr.Enabled = false
	tr.Parent = body
	return function(on)
		tr.Enabled = on
	end
end

local function clearTrails()
	for _, item in ipairs({ "Sword", "DarkSword" }) do
		for _, d in ipairs(actors[item] and actors[item].model:GetDescendants() or {}) do
			if d.Name == "IntroTrail" then
				d:Destroy()
			end
		end
	end
end

-- Дело один раз, когда настал его миг
local function cues(list)
	local at = 1
	return function(t)
		while list[at] and t >= list[at][1] do
			list[at][2]()
			at += 1
		end
	end
end

local function sound(name)
	return function()
		Bank.ui(name)
	end
end

------------------------------------------------------------------
-- Войска
------------------------------------------------------------------
-- боец n стороны side стоит в (x, z) и смотрит вдоль dir по X
local function soldier(side, n, x, z, dir)
	local m = ctx.cast[side][n]
	local root = m and m.PrimaryPart
	if root then
		local pos = Vector3.new(x, ctx.floorAt(x, z) + root.Size.Y / 2, z)
		root.CFrame = CFrame.lookAt(pos, pos + Vector3.new(dir, 0, 0))
	end
end

------------------------------------------------------------------
-- Стол с картой на крыше Цитадели
------------------------------------------------------------------
local TX, TY, TZ = Rules.TABLE[1], Rules.TABLE[2], Rules.TABLE[3]
local TOP = TY + 2.92 -- верх карты
local POLE = 1.3

local function flag(x, z, color, height, yaw)
	local w = height * 0.62
	local parts = {
		{ ctx.part("Pole", Vector3.new(height, 0.07, 0.07), AWAY, Color3.fromRGB(86, 52, 28), Enum.Material.Wood, { Shape = Enum.PartType.Cylinder }),
			CFrame.new(0, height / 2, 0) * CFrame.Angles(0, 0, pi / 2) },
		{ ctx.part("Foot", Vector3.new(0.08, 0.26, 0.26), AWAY, GOLD, Enum.Material.Metal, { Shape = Enum.PartType.Cylinder }),
			CFrame.new(0, 0.04, 0) * CFrame.Angles(0, 0, pi / 2) },
		{ ctx.part("Cloth", Vector3.new(w, height * 0.34, 0.04), AWAY, color, Enum.Material.Fabric), CFrame.new(w / 2, height * 0.8, 0) },
	}
	local turn = CFrame.Angles(0, math.rad(yaw or 0), 0)
	local function move(pos)
		for _, p in ipairs(parts) do
			p[1].CFrame = CFrame.new(pos) * turn * p[2]
		end
	end
	move(Vector3.new(x, TOP, z))
	return move
end

-- Стол, карта, флаги обеих сторон и свечи; планы нужны в четырёх сценах подряд
local function council(center)
	local wood = Color3.fromRGB(92, 58, 34)
	ctx.part("Table", Vector3.new(4.8, 0.24, 7), CFrame.new(TX, TOP - 0.17, TZ), wood, Enum.Material.Wood, { CastShadow = true })
	for _, a in ipairs({ -2.1, 2.1 }) do
		for _, b in ipairs({ -3.1, 3.1 }) do
			ctx.part("Leg", Vector3.new(0.36, 2.3, 0.36), CFrame.new(TX + a, TOP - 1.4, TZ + b), wood, Enum.Material.Wood)
		end
	end
	local map = actors.Map
	if map then
		map.feet = CFrame.new(TX, TOP - 0.05, TZ) * CFrame.Angles(0, pi, 0)
		map.model:PivotTo(map.feet)
	else
		ctx.part("Paper", Vector3.new(4.2, 0.05, 6.4), CFrame.new(TX, TOP - 0.02, TZ), Color3.fromRGB(196, 178, 132), Enum.Material.Fabric)
	end
	for _, f in ipairs({ { -1.6, 0.12 }, { -1.2, -1.3 }, { -1.2, 1.5 }, { -0.75, -2.1 }, { -0.45, 2.3 } }) do
		flag(TX + f[1], TZ + f[2], BLUE, 0.95, 20)
	end
	for _, f in ipairs({ { 1.6, 0 }, { 1.2, -1.4 }, { 1.2, 1.4 }, { 0.8, 0.5 }, { 0.6, -1.9 } }) do
		flag(TX + f[1], TZ + f[2], VIOLET, 0.95, 160)
	end
	local fires = {}
	for i, c in ipairs({ { -1.9, -3 }, { 1.8, 3 } }) do
		local pos = Vector3.new(TX + c[1], TOP, TZ + c[2])
		ctx.part("Dish", Vector3.new(0.08, 0.6, 0.6), CFrame.new(pos + Vector3.new(0, 0.04, 0)) * CFrame.Angles(0, 0, pi / 2), GOLD, Enum.Material.Metal, { Shape = Enum.PartType.Cylinder })
		ctx.part("Wax", Vector3.new(0.7, 0.22, 0.22), CFrame.new(pos + Vector3.new(0, 0.4, 0)) * CFrame.Angles(0, 0, pi / 2), Color3.fromRGB(240, 228, 200), Enum.Material.SmoothPlastic, { Shape = Enum.PartType.Cylinder })
		local fire = ctx.part("Fire", Vector3.new(0.13, 0.32, 0.13), CFrame.new(pos + Vector3.new(0, 0.92, 0)), Color3.fromRGB(255, 176, 72), Enum.Material.Neon)
		fires[i] = { fire = fire, light = lamp(fire, Color3.fromRGB(255, 170, 90), 11, 1.6) }
	end
	local ring_
	if center then
		flag(TX, TZ, GOLD, POLE, 20)
	else
		ring_ = ring(Color3.fromRGB(214, 40, 34)) -- пустое место: последний флаг
	end
	return function(t, planted)
		for i, f in ipairs(fires) do
			f.light.Brightness = 1.5 + 0.35 * sin(t * 11 + i * 2) + 0.2 * sin(t * 17 + i)
		end
		if ring_ then
			ring_(not planted and Vector3.new(TX, TOP + 0.02, TZ) or nil, 0.36 + 0.03 * sin(t * 5), 0.1)
		end
	end
end

-- Король у стола: корпус над картой, левая рука на столе, правая тянется в точку point (мир)
local KX = TX - 2.8
local function plotting(t, point, more)
	local a = put("King", KX, Rules.DECK, TZ, 0)
	if not a then
		return nil
	end
	local pose = with(stand(), { Spine02 = { -0.24, 0, 0 }, Spine = { -0.26 + 0.02 * sin(t * 2), 0, 0 }, Head = { -0.12, 0, 0 } })
	pose = cloak(with(pose, more or {}), t, 0.05, 0.5)
	if a.rig then
		Rig.reach(a.rig, pose, "Left", a.feet:PointToObjectSpace(Vector3.new(TX - 1.75, TOP + 0.25, TZ - 1.25)), V(-1, 0.2, -0.3))
		Rig.reach(a.rig, pose, "Right", a.feet:PointToObjectSpace(point), V(1, 0.3, -0.2))
	end
	act(a, pose)
	return a
end

function Scenes.map()
	local table_ = council(false)
	return function(t)
		table_(t)
	end
end

function Scenes.flag()
	local table_ = council(false)
	local move = flag(TX, TZ, GOLD, POLE, 20)
	local cue = cues({ { 1.72, sound("BossStep") } })
	return function(t)
		table_(t, t >= 1.72)
		-- рука несёт флаг, медлит над пустым местом и ставит его
		local over = Vector3.new(TX, TOP + 1.15, TZ)
		local point = Vector3.new(TX - 1.2, TOP + 2.6, TZ + 1.7):Lerp(over, span(t, 0, 1.1))
		if t < 1.35 then
			point += Vector3.new(0, 0, sin(t * 3) * 0.03)
		end
		point += Vector3.new(0, -0.12 * span(t, 1.45, 1.72), 0)
		local a = plotting(t, point + Vector3.new(0, 1.2 * span(t, 2.2, 3), 0) - Vector3.new(0.9 * span(t, 2.2, 3), 0, 0))
		local hand = a and handAt(a, "Right") or point
		if t < 1.72 then
			move(Vector3.new(hand.X + 0.28, max(TOP, hand.Y - POLE * 0.86), hand.Z))
		else
			move(Vector3.new(TX, TOP, TZ))
		end
		cue(t)
	end
end

local function advisor(t, x, z, yaw, walking)
	local a = put("Advisor", x, Rules.DECK, z, yaw)
	if a then
		local pose = walking and walk(t, 9) or with(stand(), { RightArm = V(0.35, -0.8, 0.45), RightForeArm = V(-0.5, 0.05, 0.85),
			LeftArm = V(-0.35, -0.8, 0.4), LeftForeArm = V(0.5, 0, 0.85), Head = { -0.22 + 0.08 * sin(t * 2.6), 0, 0 } })
		act(a, cloak(breathe(pose, t), t, walking and 0.25 or 0.04))
	end
end

function Scenes.plan()
	local table_ = council(true)
	return function(t)
		table_(t)
		-- советник подходит к столу, король, не поднимая головы, ведёт рукой по карте от своих к чужим
		local k = min(1, t / 1.9)
		advisor(t, TX - 0.6, -10.5 + 4.6 * k, -80, k < 1)
		local point = Vector3.new(TX - 0.9, TOP + 0.5, TZ + 1.3):Lerp(Vector3.new(TX + 0.2, TOP + 0.55, TZ + 0.5), span(t, 0.6, 1.8))
			:Lerp(Vector3.new(TX - 0.2, TOP + 0.7, TZ - 0.9), span(t, 2.2, 3.4))
		plotting(t, point, { Head = { -0.12 + 0.22 * span(t, 1.9, 2.5), -0.6 * span(t, 1.9, 2.5), 0 } })
	end
end

function Scenes.point()
	local table_ = council(true)
	return function(t)
		table_(t)
		advisor(t, TX - 0.4, 5.4, 25, false)
		-- выпрямился, рука идёт дугой по горизонту и застывает на чёрном замке; потом он разворачивается к камере
		local turn = span(t, 4.25, 5)
		local a = put("King", KX - 0.4 - 2.1 * turn, Rules.DECK, -0.6 + 2.1 * turn, 150 * turn)
		local pose = with(stand(), { Spine02 = { -0.05, 0, 0 }, LeftArm = V(-0.6, -0.8, 0.1), LeftForeArm = V(0.5, -0.55, 0.65) })
		local raise, sweep = span(t, 0.3, 1.3), span(t, 1.3, 2.9)
		local dir = V(0.3, -1, 0.1):Lerp(V(0.95, 0.05, 0.45), raise):Lerp(V(0.06, 0.02, 1), sweep)
		pose.RightArm, pose.RightForeArm = dir, dir + V(0, 0.08, 0)
		pose.Spine = { 0, -0.35 * raise + 0.35 * sweep, 0 }
		pose.Head = { 0, -0.5 * raise + 0.5 * sweep, 0 }
		act(a, cloak(breathe(pose, t), t, 0.2 + 1.1 * turn))
	end
end

------------------------------------------------------------------
-- Пролёт и антагонист
------------------------------------------------------------------
-- войско антагониста: два ряда вдоль Z, лицом к своему королю
local function ranks(x)
	for i = 1, 12 do
		local row = (i - 1) % 2
		soldier(2, i, x + row * 6, -23 + (i - 1) * 3.6, -1)
	end
end

function Scenes.flight()
	Bank.ui("BossRumble")
	ranks(227)
	return function() end
end

function Scenes.lord()
	ranks(227)
	Bank.ui("BossStep")
	local spark = smoke(Vector3.new(219, ctx.floorAt(219, -4) + 0.4, -4), 5, Color3.fromRGB(96, 70, 130), 10, { area = Vector3.new(14, 1, 26), clear = 0.75, life = 3, speed = 1.5 })
	spark.Name = "Mist"
	local steps = {}
	for i = 1, 6 do
		steps[i] = { i * 0.68, sound("BossStep") }
	end
	table.insert(steps, { 4.9, sound("BossGrowl") })
	local cue = cues(steps)
	local pale = ctx.part("Pale", Vector3.new(0.2, 0.2, 0.2), AWAY, VIOLET, Enum.Material.Neon, { Transparency = 1 })
	lamp(pale, Color3.fromRGB(206, 226, 255), 17, 2.6) -- он весь тёмный: холодный свет спереди, чтобы было видно доспех
	return function(t)
		cue(t)
		-- идёт вдоль строя, останавливается и поднимает клинок в сторону Королевства
		local z = 3 - 1.9 * min(t, 4.3)
		local stop = span(t, 4.2, 4.8)
		local a = put("Lord", 219.3, nil, z, 90 + 90 * stop)
		pale.CFrame = CFrame.new(215, ctx.floorAt(219, z) + 7, z - 4.5)
		local pose = t < 4.3 and walk(t, 4.6) or stand()
		pose.Head = { 0, -0.75 * sin(min(1, t / 4.2) * pi) * (1 - stop), 0 } -- поглядывает на строй справа от себя
		local lift = span(t, 4.6, 5.3)
		pose.RightArm = V(0.55, -0.8, 0.15):Lerp(V(0.25, 0.3, 1), lift)
		pose.RightForeArm = V(0.35, -0.5, 0.7):Lerp(V(0.05, 0.25, 1), lift)
		act(a, cloak(breathe(pose, t), t, 0.32))
		hold("DarkSword", a, "Right", V(0.35, 0.75, 0.75):Lerp(V(-0.02, 0.3, 1), lift))
	end
end

------------------------------------------------------------------
-- Выход из ворот
------------------------------------------------------------------
local function gate(side, lane)
	local arena = workspace:FindFirstChild("Arena")
	for _, m in ipairs(arena and arena:GetChildren() or {}) do
		if m.Name == "Gate" and m:GetAttribute("Side") == side and m:GetAttribute("Lane") == lane and m.PrimaryPart
			and m:GetAttribute("ClosedCFrame") and m:GetAttribute("OpenCFrame") then
			return m
		end
	end
	return nil
end

-- свои бойцы идут за королём: место каждого относительно него
local ESCORT = { { -8, -3.6 }, { -8, 3.6 }, { -13, -5.4 }, { -13, 5.4 }, { -18, -3.4 }, { -18, 3.4 }, { -22, 0 }, { -11, 0 }, { -16.5, 0 }, { -29, 0 } }
local function escort(x, z)
	for i, at in ipairs(ESCORT) do
		soldier(1, i, x + at[1], z + at[2], 1)
	end
end

function Scenes.charge()
	local door = gate(1, 2)
	if door then
		GateLift.set(door, true)
	end
	Bank.ui("Horn")
	local dust = smoke(AWAY.Position, 3.4, Color3.fromRGB(190, 165, 125), 26, { area = Vector3.new(10, 0.6, 8), clear = 0.6, life = 1.2, speed = 3 })
	dust.Name = "Dust"
	local sunny = ctx.part("Sunny", Vector3.new(0.2, 0.2, 0.2), AWAY, STEEL, Enum.Material.Neon, { Transparency = 1 })
	lamp(sunny, Color3.fromRGB(255, 224, 176), 26, 2.4) -- солнце за замком, поэтому лицо короля подсвечено спереди
	return function(t)
		local x = -185 + 7.1 * t
		escort(x, 0)
		local a = put("King", x, nil, 0, 0)
		local pose = run(t, 10.5)
		pose.RightArm, pose.RightForeArm = V(0.45, 0.85, 0.3), V(0.15, 1, 0.3 + 0.12 * sin(t * 10.5))
		if a then
			a.feet *= CFrame.new(0, 0.25 * math.abs(sin(t * 10.5)), 0)
			a.model:PivotTo(a.feet)
		end
		act(a, cloak(pose, t * 1.5, 0.65))
		hold("Sword", a, "Right", V(0.1, 1, 0.45))
		sunny.CFrame = CFrame.new(x + 8, ctx.floorAt(x, 0) + 8, 5)
		dust.Parent.CFrame = CFrame.new(x - 7, ctx.floorAt(x - 7, 0) + 0.6, 0)
	end, function()
		if door and door.Parent then
			GateLift.set(door, false)
		end
	end
end

------------------------------------------------------------------
-- Лагерь волков: до и после
------------------------------------------------------------------
local CX, CZ = -150, -66

function Scenes.struggle()
	Bank.ui("BossHowl")
	local cue = cues({ { 1.0, sound("StaffHit") }, { 2.1, sound("BossGrowl") }, { 2.2, sound("StaffHit") }, { 3.5, sound("StaffHit") } })
	local sparks = {}
	for i, at in ipairs({ 1.0, 2.2, 3.5 }) do
		sparks[i] = burst(9, at, Vector3.new(CX - 2.4 - i * 0.5, ctx.floorAt(CX, CZ) + 3.8, CZ + 0.4), { STEEL, GOLD }, { size = 0.16, power = 9, neon = true, life = 0.5, seed = i })
	end
	return function(t)
		cue(t)
		for _, s in ipairs(sparks) do
			s(t)
		end
		-- каждый бросок вожака отодвигает короля на шаг
		local back = 0
		for _, at in ipairs({ 1.0, 2.2, 3.5 }) do
			back += span(t, at, at + 0.35)
		end
		local kx, kz = CX - 2.2 - back * 1.15, CZ + 1.2 + back * 0.55
		local yaw = yawTo(kx, kz, CX + 2, CZ - 1.2)
		local a = put("King", kx, nil, kz, yaw)
		local shake = 0
		for _, at in ipairs({ 1.0, 2.2, 3.5 }) do
			shake = max(shake, 1 - math.abs(t - at - 0.12) / 0.3)
		end
		local pose = Rig.mix(block(), with(block(), { Spine02 = { 0.5, 0.2, 0.1 }, Head = { -0.35, 0, 0.1 }, RightArm = V(0.5, 0.1, 0.55), LeftArm = V(-0.65, 0.2, 0.6) }), max(0, shake))
		local blade = BLADE_BLOCK
		if t > 4 then
			-- отбился: упёрся мечом в землю и переводит дух
			local tired = with(stand(), { Spine02 = { -0.35, 0, 0 }, Head = { -0.15, 0, 0 }, RightArm = V(0.3, -0.75, 0.55), RightForeArm = V(-0.1, -0.7, 0.7) })
			pose = Rig.mix(pose, tired, span(t, 4, 4.6))
			blade = blade:Lerp(V(0, -1, 0.35), span(t, 4, 4.6))
		end
		act(a, cloak(breathe(pose, t * 2), t, 0.15 + 0.3 * max(0, shake)))
		hold("Sword", a, "Right", blade)
		-- вожак бросается, рядом кружат двое
		local leap = 0
		for _, at in ipairs({ 1.0, 2.2, 3.5 }) do
			leap = max(leap, 1 - math.abs(t - at) / 0.38)
		end
		leap = smooth(leap)
		local lx, lz = kx + (6.6 - 2.3 * leap) * cos(math.rad(yaw)), kz - (6.6 - 2.3 * leap) * sin(math.rad(yaw))
		if not wild("Leader", kx + 7.6 * cos(math.rad(yaw)), nil, kz - 7.6 * sin(math.rad(yaw)), yaw + 180, t, { 1.0, 2.2, 3.5 }) then
			beast("Leader", lx, ctx.floorAt(lx, lz) + 1.5 * leap, lz, yaw + 180, t, leap, CFrame.Angles(0.42 * leap, 0, 0))
		end
		for i, w in ipairs({ { 8.5, -5.5, 200 }, { 0.5, -8, 160 } }) do
			local x, z = CX + w[1] + sin(t * 0.9 + i) * 1.2 - back * 0.6, CZ + w[2] + cos(t * 0.9 + i) * 0.8
			if not wild("Wolf" .. i, x, nil, z, yawTo(x, z, kx, kz), t) then
				beast("Wolf" .. i, x, nil, z, yawTo(x, z, kx, kz), t + i, 0.2 + 0.2 * sin(t * 5 + i))
			end
		end
	end
end

function Scenes.levelup()
	local y = ctx.floorAt(CX, CZ)
	local rings = { ring(GOLD), ring(GOLD), ring(GOLD) }
	local beam = ctx.part("Beam", Vector3.new(60, 5, 5), AWAY, GOLD, Enum.Material.Neon, { Shape = Enum.PartType.Cylinder })
	local glow = lamp(ctx.part("Glow", Vector3.new(0.2, 0.2, 0.2), CFrame.new(CX - 2, y + 5, CZ + 2.5), GOLD, Enum.Material.Neon, { Transparency = 1 }), GOLD, 26, 0)
	local sparks = burst(26, 0.9, Vector3.new(CX, y + 2.6, CZ), { GOLD }, { size = 0.2, power = 11, neon = true, gravity = 9, life = 2.6, spread = 0.7 })
	local cue = cues({ { 0.1, sound("LevelCharge") }, { 0.9, sound("LevelUp") }, { 1.7, sound("ShopBuy") }, { 2.4, sound("Ready") } })
	return function(t)
		cue(t)
		sparks(t)
		local up = span(t, 0.7, 1.3)
		local a = put("King", CX, y, CZ, -118)
		-- устал, поднял голову, выпрямился в луче; щит и меч уже новые
		local low = with(stand(), { Spine02 = { -0.4, 0, 0 }, Head = { -0.3, 0, 0 }, RightArm = V(0.35, -0.85, 0.3) })
		local proud = with(stand(), { Spine02 = { 0.08, 0, 0 }, Head = { 0.12, 0, 0 }, RightArm = V(0.5, 0.75, 0.2), RightForeArm = V(0.1, 1, 0.12),
			LeftArm = V(-0.65, -0.45, 0.4), LeftForeArm = V(0.15, 0.1, 1), LeftUpLeg = V(-0.22, -1, 0.12), RightUpLeg = V(0.25, -1, -0.12) })
		act(a, cloak(breathe(Rig.mix(low, proud, up), t), t * 1.4, 0.08 + 0.7 * up * (1 - 0.6 * span(t, 2.4, 3.6))))
		hold("Sword", a, "Right", V(0.1, -1, 0.5):Lerp(V(0.05, 1, 0.1), up))
		if t >= 1.7 then
			guard(a, V(-0.35, 0, 1))
		end
		for i, r in ipairs(rings) do
			local u = ((t - 0.7) * 0.8 + i / 3) % 1
			if t > 0.7 then
				r(Vector3.new(CX, y + 0.15 + u * 6, CZ), 2.6 + 0.4 * sin(u * pi), 0.1 + 0.8 * u)
			end
		end
		local light = up * (1 - 0.7 * span(t, 2.2, 3.6))
		beam.CFrame = up > 0 and CFrame.new(CX, y + 30, CZ) * CFrame.Angles(0, 0, pi / 2) or AWAY
		beam.Transparency = 1 - 0.28 * light
		glow.Brightness = 1.8 * light
	end
end

function Scenes.smash()
	local y = ctx.floorAt(CX, CZ)
	local HIT = 1.45
	local cue = cues({ { 0.2, sound("Horn") }, { HIT, sound("BossRocks") }, { HIT + 0.05, sound("BossGrowl") }, { HIT + 0.5, sound("CampReward") } })
	local furs = { Color3.fromRGB(96, 98, 110), Color3.fromRGB(66, 68, 80), GOLD }
	local chips = burst(44, HIT, Vector3.new(CX + 2.5, y + 2.4, CZ - 1.5), furs, { size = 0.42, power = 20, floor = y, life = 2.3, push = Vector3.new(6, 0, -3) })
	local coins = burst(18, HIT + 0.1, Vector3.new(CX + 3, y + 2, CZ - 1), { GOLD }, { coin = true, power = 14, lift = 1.5, floor = y, life = 2.5, seed = 3 })
	local slash = trail("Sword", STEEL)
	local dust = smoke(Vector3.new(CX + 3, y + 1, CZ - 1.5), 5, Color3.fromRGB(196, 176, 140), 0, { area = Vector3.new(7, 1, 7), life = 1.4, speed = 9, spread = 80 })
	local blown = false
	local fly = { { "Leader", 2.4, -1.4, 9, -4, 12 }, { "Wolf1", 7, -4.4, 12, 1, 9 }, { "Wolf2", 1.2, -5, 4, -11, 11 } }
	return function(t)
		cue(t)
		chips(t)
		coins(t)
		slash(t > HIT - 0.3 and t < HIT + 0.2)
		if t >= HIT and not blown then
			blown = true
			dust:Emit(amount(30))
		end
		-- вбегает в тот же лагерь, один широкий удар с разворотом
		local k = min(1, t / (HIT - 0.25))
		local kx, kz = CX - 13 + 10.6 * k, CZ + 7.5 - 6.2 * k
		local yaw = yawTo(kx - 1, kz + 0.5, CX + 2.4, CZ - 1.4)
		local a = put("King", kx, nil, kz, yaw)
		local pose, blade
		local ready = with(run(t, 10.5), { RightArm = V(0.6, 0.3, -0.5), RightForeArm = V(0.3, 0.75, -0.55), LeftArm = V(-0.4, -0.5, 0.7), LeftForeArm = V(0.45, 0.25, 0.8) })
		if t < HIT - 0.3 then
			pose, blade = ready, V(0.2, 0.8, -0.75)
		else
			pose, blade = swing(t, HIT - 0.4, HIT, raised(), BLADE_UP)
		end
		act(a, cloak(pose, t * 1.4, 0.55 - 0.3 * span(t, HIT + 0.4, 3.6)))
		hold("Sword", a, "Right", blade)
		guard(a, V(-0.55, 0.1, 0.9))
		for i, w in ipairs(fly) do
			local u = max(0, t - HIT)
			local x, z = CX + w[2] + w[4] * u, CZ + w[3] + w[5] * u
			local h = w[6] * u - 17 * u * u
			if u > 0 and h < -2 then
				put(w[1], 0, -300, 0, 0)
			else
				local y, yaw_ = ctx.floorAt(x, z) + max(0, h), yawTo(x, z, kx, kz) + 260 * u
				local spin = CFrame.new(0, 2, 0) * CFrame.Angles(4.2 * u, 0, 2.6 * u * (i - 2)) * CFrame.new(0, -2, 0)
				if not wild(w[1], x, y, z, yaw_, t, nil, spin, u > 0 and HIT or nil) then
					beast(w[1], x, y, z, yaw_, t, u > 0 and 0 or 0.4, spin)
				end
			end
		end
	end, clearTrails
end

------------------------------------------------------------------
-- Казна и отбор
------------------------------------------------------------------
local HX, HZ = -222, 14

function Scenes.treasury()
	local y = ctx.floorAt(HX, HZ)
	local hoard = put("Hoard", HX - 1.5, y, HZ, 0)
	if hoard then
		lamp(ctx.part("Shine", Vector3.new(0.2, 0.2, 0.2), CFrame.new(HX + 1, y + 5, HZ + 2), GOLD, Enum.Material.Neon, { Transparency = 1 }), Color3.fromRGB(255, 196, 96), 14, 1.4)
	end
	local OPEN = 2.7
	local coins = burst(26, OPEN, Vector3.new(HX + 2.4, y + 3.4, HZ + 0.6), { GOLD }, { coin = true, power = 7, lift = 0.7, floor = y + 0.4, life = 2.6, spread = 0.9, push = Vector3.new(-3.6, 1.5, 0), gravity = 24 })
	local cue = cues({ { 0.3, sound("StepSpear") }, { OPEN - 0.2, sound("TreasuryOpen") }, { OPEN + 0.1, sound("DepositBig") }, { OPEN + 1.1, sound("ArmyUp") } })
	return function(t)
		cue(t)
		coins(t)
		-- несёт сундук к казне, наклоняет, золото сыплется в кучу
		local k = min(1, t / 2.2)
		local x = HX + 13 - 8 * k
		local pour = span(t, OPEN - 0.35, OPEN + 0.2)
		local a = put("King", x, nil, HZ + 0.6, 180)
		local pose = k < 1 and walk(t, 7.5) or stand()
		pose.Spine02 = { 0.1 - 0.38 * pour, 0, 0 }
		pose.Head = { -0.1 - 0.15 * pour, 0, 0 }
		local bob = k < 1 and math.abs(sin(t * 7.5)) * 0.12 or 0
		local cy, cf = 2.75 + bob + 0.35 * pour, 1.75 + 0.55 * pour
		if a and a.rig then
			Rig.reach(a.rig, pose, "Right", V(0.85, cy + 0.35, cf), V(1, -0.6, -0.3))
			Rig.reach(a.rig, pose, "Left", V(-0.85, cy + 0.35, cf), V(-1, -0.6, -0.3))
		end
		act(a, cloak(breathe(pose, t), t, k < 1 and 0.3 or 0.08))
		local chest = actors.Chest
		if a and chest then
			chest.feet = a.feet * CFrame.new(V(0, cy, cf + 0.35)) * CFrame.Angles(-0.95 * pour, 0, 0)
			chest.model:PivotTo(chest.feet)
		end
	end
end

function Scenes.recruit()
	put("Hoard", HX - 1.5, nil, HZ, 0)
	local mark = ring(GOLD)
	local PICK = 2.2
	local cue = cues({ { 0.2, sound("StepSpear") }, { PICK, sound("Ready") }, { 3.3, sound("StaffHit") }, { 4.2, sound("ArmyUp") } })
	local line = { -8.4, -4.4, -0.4, 3.6, 7.6 }
	return function(t)
		cue(t)
		-- двое подбегают и встают перед королём; строй ждёт сзади
		local k = span(t, 0, 1.5)
		local rx = -199 - 12 * k
		for i, z in ipairs(line) do
			if i ~= 4 then
				soldier(1, ({ 1, 5, 2, 6, 3 })[i], -198, z, -1)
			end
		end
		local kingAt = put("King", -217.5, nil, 0.4, 0)
		local pose = stand()
		local aim = span(t, 1.5, PICK) * (1 - span(t, 3.7, 4.3))
		pose.RightArm = V(0.3, -1, 0.05):Lerp(V(0.1, 0.02, 1), aim)
		pose.RightForeArm = V(0.12, -1, 0.35):Lerp(V(0.05, 0.05, 1), aim)
		pose.Head = { 0, -0.4 + 0.5 * span(t, 1.2, PICK), 0 } -- смотрит на одного, потом на другого
		pose.LeftArm, pose.LeftForeArm = V(-0.65, -0.75, 0), V(0.6, -0.5, 0.55)
		act(kingAt, cloak(breathe(pose, t), t, 0.12))

		-- выбранный отдаёт честь, разворачивается и бежит в строй
		local go = span(t, 4.2, 5.8)
		local turned = span(t, 4.0, 4.4)
		local r = put("Recruit", rx + 13 * go, nil, -0.8 + 4.4 * go, 180 - 180 * turned * (go < 0.98 and 1 or 0))
		local rp = (k < 0.97 or (go > 0.02 and go < 0.97)) and run(t, 10) or stand()
		if k >= 0.97 and go <= 0.02 then
			local s = span(t, 2.6, 3.0)
			if r and r.rig then
				local salute = Rig.mix(rp, {}, 0)
				Rig.reach(r.rig, salute, "Right", r.rig.bones.Head.pos + V(0.75, 0.75, 0.75), V(1, 0.1, -0.1))
				rp = Rig.mix(rp, salute, s)
			end
		end
		act(r, rp)
		-- второй стоит, потом опускает голову
		local o = put("Rejected", rx + 3.4, nil, 3.6, 180)
		local op = k < 0.97 and run(t, 10.4) or stand()
		op.Head = { -0.45 * span(t, 2.4, 3.1), 0, 0 }
		act(o, op)
		if t > PICK and go < 0.05 then
			local pulse = 1.9 + 0.12 * sin(t * 6)
			mark(Vector3.new(rx, ctx.floorAt(rx, -0.8) + 0.1, -0.8), pulse, 0.1)
		else
			mark(nil, 1, 1)
		end
	end
end

------------------------------------------------------------------
-- Соперничество
------------------------------------------------------------------
-- Стив, огр-щёголь: король бьёт раньше, чем тот успевает ударить тростью
function Scenes.ogre()
	local x0, z0 = -55, -62
	local y = ctx.floorAt(x0, z0)
	Bank.ui("OgreLaugh")
	local hits = { 0.75, 1.55, 2.3 }
	-- { с какой секунды, клип, с какого места клипа, во сколько раз быстрее, за сколько перейти }
	local plan = { { 0, "HitWindup", 0, 0.9, 0 }, { hits[1], "Guard", 0, 1, 0.15 }, { 0.98, "SmashWindup", 0, 1.6, 0.15 }, { hits[2], "Stun", 0, 1, 0.12 },
		{ hits[3], "Death", 0.05, 1.7, 0.08 } }
	local cloth = { Color3.fromRGB(112, 58, 150), Color3.fromRGB(78, 40, 110), GOLD }
	local chips = {}
	for i, at in ipairs(hits) do
		chips[i] = burst(i == 3 and 34 or 12, at, Vector3.new(x0 + 0.4, y + 5 + i * 0.6, z0 + 0.4), cloth, { size = 0.34, power = i == 3 and 20 or 12, floor = y, seed = i, life = 1.2 })
	end
	local cue = cues({ { hits[1], sound("StaffHit") }, { hits[2], sound("StaffHit") }, { hits[3], sound("BossRocks") } })
	local slash = trail("Sword", STEEL)
	return function(t)
		cue(t)
		for _, c in ipairs(chips) do
			c(t)
		end
		-- три удара подряд, последний — в прыжке
		local jump = t > 1.75 and max(0, sin(min(1, (t - 1.75) / 1.0) * pi)) * 3.4 or 0
		local kx, kz = x0 - 4.2 + 0.7 * span(t, 1.75, 2.3), z0 + 3.4
		local a = put("King", kx, y + jump, kz, yawTo(kx, kz, x0, z0))
		local n = t < 1.15 and 1 or t < 1.95 and 2 or 3
		local pose, blade = swing(t, hits[n] - 0.5, hits[n], raised(), BLADE_UP)
		act(a, cloak(pose, t * 1.5, 0.5 + jump * 0.15))
		hold("Sword", a, "Right", blade)
		guard(a, V(-0.55, 0.1, 0.9))
		slash(t > hits[n] - 0.25 and t < hits[n] + 0.12)
		dandy(x0 + 0.8, y, z0 - 0.6, yawTo(x0, z0, kx, kz), t, plan, hits)
	end, clearTrails
end

function Scenes.rival()
	local x0, z0 = 55, 65
	Bank.ui("BossGrowl")
	local cue = cues({ { 0.8, sound("StaffHit") }, { 1.9, sound("StaffHit") } })
	return function(t)
		cue(t)
		-- кабаны напирают, он отмахивается, но их не меньше; оборачивается туда, где уходит вперёд король
		local lx, lz = x0 + 2.6 + 0.5 * span(t, 0.8, 1.1), z0 - 3 - 0.5 * span(t, 1.9, 2.2)
		local a = put("Lord", lx, nil, lz, yawTo(lx, lz, x0 - 2.4, z0 + 1.4))
		local rest = block()
		local pose, blade
		if t < 1.4 then
			pose, blade = swing(t, 0.25, 0.8, rest, BLADE_BLOCK)
		else
			pose, blade = swing(t, 1.4, 1.9, rest, BLADE_BLOCK)
		end
		local look = span(t, 2.2, 2.7)
		pose = Rig.mix(pose, with(block(), { Spine02 = { 0.05, 0.5, 0 }, Head = { 0.05, 1.15, 0 } }), look)
		act(a, cloak(pose, t, 0.35))
		hold("DarkSword", a, "Right", blade)
		for i, b in ipairs({ { -3.4, -0.4, 0.9 }, { -0.8, 4.6, 2.0 } }) do
			local rush = max(0, 1 - math.abs(t - b[3]) / 0.45)
			local x, z = x0 + b[1], z0 + b[2]
			local yaw = yawTo(x, z, lx, lz)
			x, z = x + cos(math.rad(yaw)) * 1.5 * rush, z - sin(math.rad(yaw)) * 1.5 * rush
			-- таран: берёт разбег в полтора шага, бьёт и отходит обратно
			local run_ = -2.6 + 4.1 * math.clamp((t - b[3] + DASH) / DASH, 0, 1) - 1.5 * span(t, b[3] + 0.5, b[3] + 1.2)
			local wx, wz = x0 + b[1] + cos(math.rad(yaw)) * run_, z0 + b[2] - sin(math.rad(yaw)) * run_
			if not wild("Boar" .. i, wx, nil, wz, yaw, t, { b[3] }) then
				beast("Boar" .. i, x, nil, z, yaw, t * 1.3 + i, rush)
			end
		end
		beast("Golem", x0 - 9.5, nil, z0 - 5, yawTo(x0 - 9, z0 - 5, lx, lz) + 4 * sin(t * 2), t)
	end
end

function Scenes.golem()
	local x0, z0 = -120, -35
	local y = ctx.floorAt(x0, z0)
	local HIT = 1.9
	Bank.ui("BossRoar")
	local grey = { Color3.fromRGB(140, 140, 142), Color3.fromRGB(104, 106, 110), Color3.fromRGB(176, 170, 156), GOLD }
	local rocks = burst(60, HIT, Vector3.new(x0 + 2, y + 5.4, z0 - 1), grey, { size = 1.15, power = 22, floor = y, life = 2.4, seed = 5, lift = 0.8 })
	local coins = burst(20, HIT + 0.15, Vector3.new(x0 + 2, y + 3, z0 - 1), { GOLD }, { coin = true, power = 15, lift = 1.4, floor = y, life = 2.2, seed = 8 })
	local dust = smoke(Vector3.new(x0 + 2, y + 2, z0 - 1), 8, Color3.fromRGB(176, 168, 150), 0, { area = Vector3.new(8, 4, 8), life = 1.8, speed = 10, spread = 120 })
	local flash = ctx.part("Flash", Vector3.new(1, 1, 1), AWAY, STEEL, Enum.Material.Neon, { Shape = Enum.PartType.Ball })
	local shine = lamp(flash, GOLD, 30, 0)
	local cue = cues({ { 0.55, sound("Teleport") }, { HIT, sound("BossRocks") }, { HIT, sound("BossStep") }, { HIT + 0.5, sound("CampReward") }, { HIT, function()
		dust:Emit(amount(40))
	end } })
	local slash = trail("Sword", STEEL)
	return function(t)
		cue(t)
		rocks(t)
		coins(t)
		-- разбег, высокий прыжок, меч обеими руками сверху вниз
		local up = math.clamp((t - 0.5) / (HIT - 0.5), 0, 1)
		local kx, kz = x0 - 10 + 4 * min(1, t / 0.5) + 4.8 * up, z0 + 7 - 2.4 * min(1, t / 0.5) - 3.2 * up
		local h = t < HIT and sin(up * pi * 0.78) * 11 or max(0, 6 - 34 * (t - HIT) ^ 2 - 4 * (t - HIT))
		local a = put("King", kx, y + h, kz, yawTo(kx - 1, kz + 0.7, x0 + 2, z0 - 1))
		local over = with(raised(), { RightArm = V(0.25, 1, -0.1), RightForeArm = V(-0.1, 0.9, -0.5), LeftArm = V(-0.4, 0.9, 0.15), LeftForeArm = V(0.35, 0.85, -0.1),
			LeftUpLeg = V(-0.12, -0.35, 1), LeftLeg = V(-0.08, -1, -0.2), RightUpLeg = V(0.15, -1, -0.45), RightLeg = V(0.1, -0.3, -1), Spine02 = { 0.3, 0, 0 } })
		local down = with(cut(), { RightArm = V(0.1, -0.35, 1), RightForeArm = V(-0.1, -0.75, 0.7), LeftArm = V(-0.3, -0.35, 0.9), LeftForeArm = V(0.35, -0.75, 0.6), Spine02 = { -0.6, 0, 0 } })
		local landed = with(down, { LeftUpLeg = V(-0.2, -0.35, 1), LeftLeg = V(-0.1, -1, -0.1), RightUpLeg = V(0.2, -1, -0.25), RightLeg = V(0.1, -0.15, -1) })
		local pose = t < 0.5 and run(t, 11) or Rig.track({ { 0.5, over }, { HIT - 0.16, over }, { HIT, down }, { HIT + 0.4, landed } }, t)
		act(a, cloak(pose, t * 1.5, 0.6 + (t < HIT and up * 0.5 or 0)))
		local blade = V(0, 0.75, -0.85)
		if t > HIT - 0.16 then
			local k = math.clamp((t - HIT + 0.16) / 0.16, 0, 1)
			blade = k < 0.5 and blade:Lerp(V(0, 1, 0.8), k * 2) or V(0, 1, 0.8):Lerp(V(0, -0.45, 1), k * 2 - 1)
		end
		hold("Sword", a, "Right", blade)
		slash(t > 0.8 and t < HIT + 0.1)
		if t < HIT then
			-- голем заносит кулаки навстречу
			local b = put("Golem", x0 + 2, y, z0 - 1, yawTo(x0 + 2, z0 - 1, kx, kz), CFrame.Angles(0.1 * up, 0, 0))
			act(b, { Head = { 0.5 * up, 0, 0 }, ArmR = { 0.9 + 0.5 * up, 0, 0.3 }, ArmL = { 0.7 + 0.3 * up, 0, -0.5 } })
		else
			put("Golem", 0, -300, 0, 0)
		end
		local f = math.clamp(1 - (t - HIT) / 0.25, 0, 1)
		if t >= HIT and f > 0 then
			flash.Size = Vector3.new(1, 1, 1) * (2 + 7 * (1 - f))
			flash.CFrame, flash.Transparency = CFrame.new(x0 + 1.6, y + 6.4, z0 - 0.6), 1 - 0.7 * f
			shine.Brightness = 6 * f
		else
			flash.CFrame, shine.Brightness = AWAY, 0
		end
	end, clearTrails
end

------------------------------------------------------------------
-- Штурм и падение Цитадели
------------------------------------------------------------------
local function citadel()
	local folder = workspace:FindFirstChild("MatchIntroCast")
	return folder and folder:FindFirstChild("Citadel2")
end

local FIRE, SMOKE = Color3.fromRGB(255, 120, 34), Color3.fromRGB(74, 66, 70)
local WOUNDS = { { 38, 3 }, { 28, -7 }, { 20, 5 }, { 33, -2 } } -- высота и Z попаданий в стену

local function burning(y, late)
	local list = {}
	for i, w in ipairs(WOUNDS) do
		if i > (late or 0) then
			table.insert(list, smoke(Vector3.new(237, y + w[1], w[2]), 5, FIRE, 9, { fire = true, clear = 0.1, life = 0.9, speed = 5 }))
			table.insert(list, smoke(Vector3.new(237, y + w[1] + 3, w[2]), 9, SMOKE, 7, { life = 3, speed = 8, spread = 18 }))
		end
	end
	return list
end

function Scenes.siege()
	local y = ctx.floorAt(225, 0)
	burning(y, 2)
	local shots = {}
	for i, w in ipairs(WOUNDS) do
		local at = 0.55 + i * 0.75
		local ball = ctx.part("Shot", Vector3.new(1.7, 1.7, 1.7), AWAY, FIRE, Enum.Material.Neon, { Shape = Enum.PartType.Ball })
		lamp(ball, FIRE, 18, 3)
		smoke(Vector3.zero, 1.8, SMOKE, 24, { life = 0.6, speed = 1 }).Parent = ball
		local hit = Vector3.new(237, y + w[1], w[2])
		shots[i] = { ball = ball, at = at, hit = hit, from = Vector3.new(196, y + 5, -10 + i * 5),
			chips = burst(14, at, hit, { Color3.fromRGB(76, 72, 88), Color3.fromRGB(104, 98, 116) }, { size = 1.1, power = 17, life = 1.8, seed = i, push = Vector3.new(-8, 0, 0) }),
			boom = smoke(hit, 6, FIRE, 0, { fire = true, clear = 0, life = 0.7, speed = 14, spread = 180 }) }
	end
	local list = {}
	for _, s in ipairs(shots) do
		table.insert(list, { s.at - 0.7, sound("Volley") })
		table.insert(list, { s.at, function()
			Bank.ui("BossRocks")
			s.boom:Emit(amount(18))
		end })
	end
	table.sort(list, function(a, b)
		return a[1] < b[1]
	end)
	local cue = cues(list)
	local model = citadel()
	local home = model and model:GetPivot()
	return function(t)
		cue(t)
		-- войско уже у стен, король впереди показывает мечом на Цитадель
		local x = 203 + 1.6 * t
		for i, at in ipairs({ { 6, -6 }, { 6, 7 }, { 2, -11 }, { 1, 11 }, { -1, -6 }, { -2, 6.4 }, { -5, -11 }, { 3, -16 }, { 4, 16 }, { 8, 19 } }) do
			soldier(1, i, x + at[1], at[2], 1)
		end
		local a = put("King", x + 1, nil, 0.4, 0)
		local pose = walk(t, 6)
		pose.RightArm, pose.RightForeArm = V(0.3, 0.55, 0.85), V(0.05, 0.6, 0.9)
		act(a, cloak(pose, t, 0.45))
		hold("Sword", a, "Right", V(0, 0.65, 1))
		guard(a, V(-0.75, 0, 0.75))
		local shake = 0
		for _, s in ipairs(shots) do
			s.chips(t)
			local u = (t - s.at + 0.7) / 0.7
			s.ball.CFrame = (u > 0 and u < 1) and CFrame.new(s.from:Lerp(s.hit, u) + Vector3.new(0, sin(u * pi) * 9, 0)) or AWAY
			shake = max(shake, 1 - math.abs(t - s.at - 0.1) / 0.2)
		end
		if model then
			model:PivotTo(home * CFrame.new(max(0, shake) * 0.25 * sin(t * 60), 0, 0))
		end
	end, function()
		if model and model.Parent then
			model:PivotTo(home)
		end
	end
end

function Scenes.fall()
	local y = ctx.floorAt(208, 0)
	local fires = burning(ctx.floorAt(225, 0))
	local model = citadel()
	local home = model and model:GetPivot()
	for i = 1, 5 do -- дым, из которого потом поднимается меч
		smoke(Vector3.new(210 + i % 2 * 5, y + 0.8, -9 + i * 3), 9, Color3.fromRGB(150, 132, 128), 5, { area = Vector3.new(6, 1, 5), life = 3, speed = 3, clear = 0.3 })
	end
	local boom = smoke(Vector3.new(240, y + 3, 0), 16, Color3.fromRGB(120, 108, 108), 0, { area = Vector3.new(24, 6, 34), life = 4, speed = 16, spread = 70, clear = 0.15 })
	local rocks = burst(40, 0.5, Vector3.new(236, y + 22, 0), { Color3.fromRGB(76, 72, 88), Color3.fromRGB(104, 98, 116) }, { size = 2.2, power = 26, life = 2.6, spread = 1.3, floor = y })
	local list = { { 0.15, sound("BossRumble") }, { 0.3, sound("BossRocks") }, { 3.0, sound("BossRoar") }, { 4.4, sound("Horn") } }
	for i = 0, 3 do
		table.insert(list, { 0.5 + i * 0.5, function()
			boom:Emit(amount(16))
		end })
	end
	table.sort(list, function(a, b)
		return a[1] < b[1]
	end)
	local cue = cues(list)
	local rays = lamp(ctx.part("Rays", Vector3.new(0.2, 0.2, 0.2), CFrame.new(205, y + 12, 0), GOLD, Enum.Material.Neon, { Transparency = 1 }), Color3.fromRGB(255, 190, 110), 34, 0)
	return function(t)
		cue(t)
		rocks(t)
		-- стена с огнём уходит вниз: огонь не должен остаться висеть в воздухе
		for _, e in ipairs(fires) do
			e.Enabled = t < 0.9
		end
		-- Цитадель кренится и уходит вниз
		if model then
			local k = math.clamp((t - 0.3) / 2.6, 0, 1)
			k *= k
			model:PivotTo(home * CFrame.new(sin(t * 47) * 0.25 * (1 - k), -46 * k, 0) * CFrame.Angles(0.24 * k, 0, 0.17 * k))
		end
		-- сначала над дымом только клинок, потом рука и сам король
		local rise = span(t, 2.5, 4.4)
		if rise > 0 then
			local a = put("King", 208, y - 9.5 + 9.7 * rise, 0, 196)
			local pose = with(stand(), { RightArm = V(0.2, 1, 0.05), RightForeArm = V(0, 1, 0.05), LeftArm = V(-0.6, -0.75, 0.05), LeftForeArm = V(-0.1, -0.8, 0.5),
				LeftUpLeg = V(-0.3, -1, 0.15), RightUpLeg = V(0.3, -1, -0.12), Head = { 0.22, 0, 0 }, Spine = { 0.08, 0, 0 } })
			act(a, cloak(breathe(pose, t), t, 0.55))
			hold("Sword", a, "Right", V(0, 1, 0))
			rays.Brightness = 3.5 * rise
		end
	end, function()
		if model and model.Parent then
			model:PivotTo(home)
		end
	end
end

------------------------------------------------------------------
-- Свет сцен: оттенок поверх обычного освещения карты
------------------------------------------------------------------
local LOOKS = {
	table = { TintColor = Color3.fromRGB(255, 226, 190), Contrast = 0.12, Saturation = -0.05, Brightness = -0.04 },
	dusk = { TintColor = Color3.fromRGB(206, 176, 255), Contrast = 0.16, Saturation = -0.1, Brightness = -0.06 },
	day = { TintColor = Color3.fromRGB(255, 246, 232), Contrast = 0.08, Saturation = 0.1, Brightness = 0 },
	gold = { TintColor = Color3.fromRGB(255, 226, 164), Contrast = 0.14, Saturation = 0.08, Brightness = -0.03 },
	fire = { TintColor = Color3.fromRGB(255, 206, 172), Contrast = 0.16, Saturation = 0.05, Brightness = -0.02 },
}
local grade = nil

function Story.look(name)
	local look = LOOKS[name or ""]
	if not look then
		if grade then
			grade:Destroy()
			grade = nil
		end
		return
	end
	if not grade then
		grade = Instance.new("ColorCorrectionEffect")
		grade.Name = "MatchIntroGrade"
		grade.Parent = Lighting
	end
	for k, v in pairs(look) do
		grade[k] = v
	end
end

return Story
