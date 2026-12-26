-- LocalScript "LobbyFolk" -> StarterPlayerScripts.Client
-- Жители площади лобби, всё на экране игрока (сервер и сеть не нагружаются):
--   хозяйка на балконе развешивает бельё, отдыхает у перил и снимает его, вещи колышутся на ветру;
--   на другом балконе старый моряк с фонарём, у бочки беседуют трактирщик и кузнец, рядом сидит кошка;
--   жительница носит воду от фонтана к оливе, мельник тащит мешок в кассу, звонарь гуляет над обрывом с собакой.
-- Подошёл игрок — поворачивают голову и приветствуют, идущие пропускают его, собака подбегает и виляет хвостом.
-- Модели кладёт сервер в ReplicatedStorage.FolkModels, кто где и как заменить модель — Shared.LobbyFolkRules.
-- Сколько жителей: Config.Graphics.LobbyLife.Folk, в лёгкой графике меньше.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Rules = require(Shared:WaitForChild("LobbyFolkRules"))
local LifeRules = require(Shared:WaitForChild("LobbyLifeRules"))
local LiteMode = require(script.Parent:WaitForChild("LiteMode"))

local NEAR = 260 -- камера дальше этого от центра площади: жителей нет
local VIEW = 120 -- дальше от камеры житель стоит без движения рук
local GREET = 11 -- ближе этого игрока замечают
local BLOCK = 3.6 -- ближе этого на пути игрока пропускают
local PATIENCE = 5 -- но не дольше стольких секунд

local sin, rad, abs, max, clamp = math.sin, math.rad, math.abs, math.max, math.clamp

if workspace:GetAttribute("MatchRoom") then
	return
end
local castle = workspace:WaitForChild("LobbyCastle", 300)
local floor = castle and castle:WaitForChild("Floor", 60)
local models = floor and ReplicatedStorage:WaitForChild("FolkModels", 300)
if not models then
	return
end
local CENTER = floor.Position + Vector3.new(0, floor.Size.X / 2 + 0.25, 0) -- верх мозаики

local folder = Instance.new("Folder")
folder.Name = "LobbyFolk"
folder.Parent = workspace

local function turn(from, to, k)
	return from + ((to - from + math.pi) % (2 * math.pi) - math.pi) * k
end
local function bump(t, a, b) -- 0, горка от a до b, снова 0
	return t > a and t < b and sin((t - a) / (b - a) * math.pi) or 0
end

------------------------------------------------------------------
-- Фигура: копия модели и её кости. Позы — таблица { кость = { x, y, z } } в градусах, в осях фигуры
-- (перед -Z, правая рука +X), кости тянутся к ним плавно, поэтому смена занятий не дёргается.
------------------------------------------------------------------
local REACH = 9 -- скорость, с которой кости догоняют позу

-- Пришла ли модель целиком: сетки и кости доезжают до клиента по одной, пустую копию потом не починить
local function whole(template)
	local parts, pieces = 0, 0
	for _, d in ipairs(template:GetDescendants()) do
		if d:IsA("BasePart") then
			parts, pieces = parts + 1, pieces + 1
		elseif d:IsA("Bone") then
			pieces += 1
		end
	end
	return parts > 0 and pieces >= (template:GetAttribute("Pieces") or 0)
end

local function newFigure(names)
	for _, name in ipairs(names) do
		local template = models:FindFirstChild(name)
		if template and whole(template) then
			local m = template:Clone()
			local f = { model = m, name = name, bones = {}, seed = (#name * 1.7) % 5, yaw = nil, gait = 0, phase = 0, look = 0, nod = 0 }
			for _, d in ipairs(m:GetDescendants()) do
				if d:IsA("BasePart") then
					d.CastShadow = not LiteMode.isOn()
				end
			end
			m.Parent = folder
			local pivot = m:GetPivot()
			for _, d in ipairs(m:GetDescendants()) do
				if d:IsA("Bone") then
					local rest = pivot:ToObjectSpace(d.WorldCFrame).Rotation
					f.bones[d.Name] = { bone = d, rest = rest, back = rest:Inverse(), x = 0, y = 0, z = 0 }
				end
			end
			f.rigged = next(f.bones) ~= nil
			return f
		end
	end
	return nil
end

local ZERO = { 0, 0, 0 }
-- quick — кости, которые встают сразу (ноги: шаг и так плавный)
local function applyPose(f, pose, dt)
	local k = 1 - math.exp(-REACH * dt)
	for name, b in pairs(f.bones) do
		local to = pose[name] or ZERO
		local q = (to.quick or not f.posed) and 1 or k
		b.x += (to[1] - b.x) * q
		b.y += (to[2] - b.y) * q
		b.z += (to[3] - b.z) * q
		b.bone.Transform = b.back * CFrame.Angles(rad(b.x), rad(b.y), rad(b.z)) * b.rest
	end
	f.posed = true
end

-- Игроки у площади: { x, y, z } от её центра
local crowd = {}
local function people()
	local list = {}
	for _, player in ipairs(Players:GetPlayers()) do
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root then
			local p = root.Position - CENTER
			if p.X * p.X + p.Z * p.Z < 100 * 100 and abs(p.Y) < 40 then
				table.insert(list, p)
			end
		end
	end
	return list
end
local function nearest(pos)
	local best, bestD = nil, math.huge
	for _, p in ipairs(crowd) do
		local d = math.sqrt((p.X - pos.X) ^ 2 + (p.Z - pos.Z) ^ 2)
		if d < bestD then
			best, bestD = p, d
		end
	end
	return best, bestD
end

-- Куда повернуть голову, чтобы смотреть на игрока: градусы вбок и вверх
local function lookAt(f, pos, height, hero)
	local dx, dz = hero.X - pos.X, hero.Z - pos.Z
	local side = math.deg((math.atan2(-dx, -dz) - f.yaw + math.pi) % (2 * math.pi) - math.pi)
	local up = math.deg(math.atan2(hero.Y + 1.5 - pos.Y - height * 0.85, math.sqrt(dx * dx + dz * dz) + 0.1))
	return clamp(side, -65, 65), clamp(up, -40, 25)
end

------------------------------------------------------------------
-- Люди
------------------------------------------------------------------
-- Поза человека. o: gait 0..1, swing — размах шага, phase, look, up — голова, act — занятие, t — секунд в занятии,
-- near — рядом игрок, met — секунд с тех пор, как он подошёл
local function humanPose(f, o, now)
	local t = now + f.seed * 3
	local breath = sin(t * 2.1)
	local pose = {
		Spine = { 0.8 * breath, 2 * sin(t * 0.55), 0 },
		Head = { o.up + breath, o.look, 0 },
		RightArm = { 2 * breath, 0, 4 }, RightForeArm = { 8, 0, 0 },
		LeftArm = { 2 * breath, 0, -4 }, LeftForeArm = { 8, 0, 0 },
	}
	-- шаг: ноги, встречный мах свободных рук, корпус чуть вперёд
	local s = sin(o.phase) * o.swing * o.gait
	pose.RightLeg, pose.LeftLeg = { s, 0, 0, quick = true }, { -s, 0, 0, quick = true }
	pose.RightArm[1] -= s * 0.9
	pose.LeftArm[1] += s * 0.9
	pose.Spine[1] -= 3 * o.gait
	-- руки, занятые предметом
	local hold = Rules.Hold[f.name] or {}
	for bone, a in pairs(hold) do
		pose[bone] = { a[1] + breath, a[2], a[3] }
	end
	local free = hold.RightArm and "Left" or "Right"
	local out = free == "Right" and 1 or -1 -- наружу от тела
	local arm, fore = pose[free .. "Arm"], pose[free .. "ForeArm"]

	local act = o.act
	if act == "talk" then
		-- говорят по очереди: одни семь секунд жестикулирует, другие слушает и кивает
		local mine = (math.floor(now / 7) % 2 == 0) == (o.first == true)
		if mine then
			arm[1], arm[3] = 22 + 14 * sin(t * 2.3), (14 + 6 * sin(t * 1.4)) * out
			fore[1] = 62 + 20 * sin(t * 3.1)
			pose.Spine[2] += 5 * sin(t * 1.2)
			pose.Head[1] += 4 * sin(t * 4.2)
		else
			pose.Head[1] -= 9 * max(0, sin(t * 3.4)) * bump(t % 5, 1, 3)
			arm[1], fore[1] = 6, 14
		end
	elseif act == "sip" then
		local k = bump(o.t, 0, 2.6)
		local add = Rules.Sip[f.name] or Rules.Sip.Worker_Tavern
		for i = 1, 3 do
			pose.LeftArm[i] += add[1][i] * k
			pose.LeftForeArm[i] += add[2][i] * k
		end
		pose.Head[1] += 14 * k
	elseif act == "fill" or act == "pour" then
		local k = clamp(o.t / 0.9, 0, 1) * clamp((o.wait - 0.6 - o.t) / 0.9, 0, 1)
		pose.Spine[1] -= 24 * k
		pose.Head[1] += 6 * k
		pose.RightArm = { 38 * k, 0, 0 }
		pose.RightForeArm = { (act == "pour" and 34 or 10) * k, 0, 0 }
	elseif act == "ring" then
		local k = bump(o.t, 0.5, o.wait - 0.5)
		pose.RightForeArm = { 80, 0, 26 * k * sin(now * 10) }
		pose.Spine[3] = 2 * k * sin(now * 10)
	elseif act == "hang" or act == "take" then
		pose.RightArm = { 12 + 111 * o.reach, 0, -4 }
		pose.RightForeArm = { 30 - 18 * o.reach, 0, 0 }
		pose.Spine[1] -= 9 * o.reach
		pose.Head[1] += 6 * o.reach
	end
	-- приветствие: машет свободной рукой, моряк поднимает фонарь
	local hail = o.met and bump(o.met, 0.3, 3) or 0
	if hail > 0 and act ~= "hang" and act ~= "take" and act ~= "sip" then
		if f.name == "Folk_Sailor" or f.name == "Worker_Lighthouse" then
			pose.LeftArm = { 28 + 50 * hail, 0, -6 }
			pose.LeftForeArm = { 12 + 20 * hail, 0, 10 + 8 * sin(now * 5) }
		else
			arm[1], arm[3] = 60, 30 * out
			fore[1], fore[3] = 80, 24 * sin(now * 9)
		end
	end
	return pose
end

local folk = {} -- [роль] = состояние
local balconies = {} -- [сторона] = рамка у стены

-- общий конец шага: поворот, взгляд, поза, место
local function settle(st, pos, yaw, moving, o, now, dt, lift)
	local f = st.fig
	f.yaw = f.yaw and turn(f.yaw, yaw, 1 - math.exp(-6 * dt)) or yaw
	local hero, d = nil, math.huge
	if st.greet > 0 then
		hero, d = nearest(pos)
	end
	if d < st.greet then
		st.metAt = st.metAt or now
		st.leftAt = nil
	elseif st.metAt then
		st.leftAt = st.leftAt or now
		if now - st.leftAt > 8 then -- отошёл надолго: в следующий раз поздороваются снова
			st.metAt, st.leftAt = nil, nil
		end
		hero = nil
	else
		hero = nil
	end
	local look, up = o.look or 0, o.up or 0
	if hero then
		look, up = lookAt(f, pos, st.height, hero)
	end
	f.look, f.nod = look, up
	f.gait += ((moving and 1 or 0) - f.gait) * (1 - math.exp(-8 * dt))
	o.look, o.up, o.gait, o.swing, o.phase = look, up, f.gait, st.swing, f.phase
	o.met = hero and st.metAt and now - st.metAt or nil
	local bob = 0
	if f.rigged then
		if (workspace.CurrentCamera.CFrame.Position - (st.base or CFrame.new(CENTER)) * pos).Magnitude < VIEW then
			applyPose(f, st.pose(f, o, now), dt)
		end
		bob = abs(math.cos(f.phase)) * 0.09 * f.gait
	else -- у модели нет костей: дышит и покачивается целиком
		bob = abs(sin(now * (moving and 7 or 1.6) + f.seed)) * (moving and 0.16 or 0.05)
	end
	f.model:PivotTo((st.base or CFrame.new(CENTER)) * CFrame.new(pos.X, pos.Y + bob + (lift or 0), pos.Z) * CFrame.Angles(0, f.yaw, 0))
end

-- фаза шага от скорости: чем короче шаг, тем чаще ноги
local function stride(st, speed, dt)
	st.fig.phase += speed * dt * math.pi / (2 * st.height * 0.44 * sin(rad(st.swing)) * 1.15)
end

local function stepStander(st, now, dt)
	local x, z, yaw = Rules.stand(st.who)
	local act, t = "talk", 0
	if st.who == "innkeeper" and now % 16 < 2.6 then -- отпивает чай
		act, t = "sip", now % 16
	end
	settle(st, Vector3.new(x, 0, z), yaw, false, { act = act, t = t, first = st.who == "innkeeper" }, now, dt)
end

local function stepWalker(st, now, dt, time)
	st.time = st.time or time
	local x, z, yaw, moving, act, t = Rules.walk(st.who, st.time)
	local hold = false
	if moving then -- игрок прямо на пути: остановиться и подождать
		for _, p in ipairs(crowd) do
			local dx, dz = p.X - x, p.Z - z
			local ahead = -dx * sin(yaw) - dz * math.cos(yaw)
			if ahead > -0.5 and dx * dx + dz * dz < BLOCK * BLOCK then
				hold = true
			end
		end
	end
	st.held = hold and (st.held or 0) + dt or max(0, (st.held or 0) - dt * 0.5)
	if hold and st.held < PATIENCE then
		moving = false
	else
		st.time += dt
	end
	if moving then
		stride(st, Rules.Routes[st.who].speed, dt)
	end
	st.pos = Vector3.new(x, 0, z)
	-- звонарь отзывается на смену караула за рекой
	if st.who == "ringer" and not moving and time % LifeRules.CYCLE < 6 then
		act, t = "ring", time % LifeRules.CYCLE
	end
	settle(st, st.pos, yaw, moving, { act = act, t = t, wait = act == "ring" and 6 or st.waits, first = true }, now, dt)
end

------------------------------------------------------------------
-- Балконы: начало осей на стене, -Z к площади; координаты жителя — в этих осях
------------------------------------------------------------------
local B = Rules.BALCONY
local FLOOR = B.floor * B.scale
local function newCloth(name, x, base)
	local template = models:FindFirstChild(name)
	local part = template and whole(template) and template:FindFirstChildWhichIsA("BasePart", true)
	if not part then
		return nil
	end
	local p = part:Clone()
	p.CastShadow = false
	p.Parent = folder
	return { part = p, size = part.Size * Rules.LAUNDRY_SCALE, offset = part.CFrame, x = x, base = base, seed = x * 1.3 }
end

-- k: 0 — в корзине, 1 — на верёвке; hand — откуда достают
local function poseCloth(c, k, hand, now)
	if k <= 0.02 then
		if c.k ~= 0 then
			c.k = 0
			c.part.Transparency = 1
		end
		return
	end
	if c.k == 0 or not c.k then
		c.part.Transparency = 0
	end
	if c.k ~= k then
		c.part.Size = c.size * (0.25 + 0.75 * k)
	end
	c.k = k
	local s = Rules.LAUNDRY_SCALE * (0.25 + 0.75 * k)
	local at = hand:Lerp(Vector3.new(c.x, Rules.ropeY(c.x), B.rope.z * B.scale), k)
	-- ветер: общая волна вдоль стены и своё дрожание
	local swing = 7 * sin(now * 1.5 + c.seed) + 3 * sin(now * 3.9 + c.seed * 2) - 5
	c.part.CFrame = c.base * CFrame.new(at) * CFrame.Angles(rad(swing) * k, rad(3 * sin(now * 1.1 + c.seed)), rad(1.5 * sin(now * 2.3 + c.seed)))
		* CFrame.new(c.offset.Position * s) * c.offset.Rotation
end

-- игроки в осях балкона, чтобы житель сверху смотрел на них
local function fromBalcony(base)
	local list = {}
	for _, p in ipairs(crowd) do
		table.insert(list, base:PointToObjectSpace(CENTER + p))
	end
	return list
end

local function onBalcony(st, x, yaw, moving, o, now, dt)
	local world = crowd
	crowd = fromBalcony(st.base)
	local pos = Vector3.new(x, FLOOR, Rules.STEP_Z)
	settle(st, pos, yaw, moving, o, now, dt)
	crowd = world
end

local function stepLaundress(st, now, dt, time)
	local x, way, act, reach, shown = Rules.laundry(time)
	st.greet = act == "rest" and 26 or 0 -- занята — вниз не смотрит
	if way ~= 0 then
		stride(st, 1.8, dt)
	end
	local o = { act = act, reach = reach, up = act == "rest" and -14 or 0, look = act == "rest" and 24 * sin(now * 0.4) or 0 }
	onBalcony(st, x, -way * 1.1, way ~= 0, o, now, dt)
	local hand = Vector3.new(x, FLOOR + 2.4, Rules.STEP_Z - 0.5)
	for i = 1, #Rules.Laundry do
		if st.cloths[i] then
			poseCloth(st.cloths[i], shown[i], hand, now)
		end
	end
end

local function stepSailor(st, now, dt)
	onBalcony(st, 1.6, 0.25 * sin(now * 0.13), false, { up = -10, look = 30 * sin(now * 0.31) }, now, dt)
	for _, c in ipairs(st.cloths) do
		poseCloth(c, 1, Vector3.zero, now)
	end
end

------------------------------------------------------------------
-- Кошка и собака
------------------------------------------------------------------
local function catPose(f, o, now)
	local lick = now % 11
	local k = clamp(lick / 0.5, 0, 1) * clamp((4.5 - lick) / 0.5, 0, 1)
	if o.met then
		k = 0 -- на игрока смотрит, а не умывается
	end
	return {
		Body = { 0.8 * sin(now * 2.2), 0, 0 },
		RightPaw = { (Rules.Lick[f.name] or 146) * k + 9 * k * sin(now * 7), 0, 0 },
		Head = { o.up * 0.6 - 16 * k + 7 * k * sin(now * 7), o.look - 14 * k, 6 * sin(now * 0.5) },
		Tail = { 0, 5 * sin(now * 1.3) + 9 * bump(now % 4.7, 0, 0.7), 0 },
	}
end

local function dogPose(f, o, now)
	local s = sin(f.phase) * o.swing * o.gait
	local glad = o.met and 1 or 0
	local wag = (12 + 20 * glad) * sin(now * (7 + 7 * glad))
	return {
		Body = { 1.5 * sin(now * 3), 0, 2.5 * glad * sin(now * 14) },
		RightFront = { s, 0, 0, quick = true }, LeftBack = { s, 0, 0, quick = true },
		LeftFront = { -s, 0, 0, quick = true }, RightBack = { -s, 0, 0, quick = true },
		Tail = { 0, wag, 0, quick = true },
		Head = { o.up * 0.7 + 3 * sin(now * 3), o.look * 0.8, 8 * glad * sin(now * 0.9) },
		Jaw = { -(10 + 8 * glad) * (0.6 + 0.4 * sin(now * 9)), 0, 0 },
	}
end

local function stepCat(st, now, dt)
	local x, z, yaw = Rules.stand("cat")
	settle(st, Vector3.new(x, 0, z), yaw, false, {}, now, dt)
end

local HEEL = CFrame.new(-2.3, 0, 0.6) -- место у ноги звонаря
local ROOM = 2.2 -- ближе к хозяину собака не подходит: обходит его по кругу
local function stepDog(st, now, dt)
	local boss = folk.ringer
	if not (boss and boss.pos and boss.fig.yaw) then
		return
	end
	local heel = (CFrame.new(boss.pos) * CFrame.Angles(0, boss.fig.yaw, 0) * HEEL).Position
	st.pos = st.pos or heel
	-- гость рядом: подойти к нему на пару шагов, но от хозяина далеко не убегать
	local hero, d = nearest(st.pos)
	local goal = heel
	if hero and d < GREET and (hero - boss.pos).Magnitude < 16 then
		local away = Vector3.new(st.pos.X - hero.X, 0, st.pos.Z - hero.Z)
		goal = Vector3.new(hero.X, 0, hero.Z) + (away.Magnitude > 0.1 and away.Unit or Vector3.xAxis) * 3.6
		local r = math.sqrt(goal.X ^ 2 + goal.Z ^ 2)
		if r > 66 then
			goal *= 66 / r
		end
	else
		hero = nil
	end
	local way = goal - st.pos
	local far = way.Magnitude
	local want = far < 0.4 and 0 or math.min(7, far * 2.2)
	st.speed = (st.speed or 0) + (want - (st.speed or 0)) * (1 - math.exp(-6 * dt))
	local yaw = st.fig.yaw or 0
	if far > 0.05 and st.speed > 0.1 then
		st.pos += way.Unit * math.min(far, st.speed * dt)
	end
	local gap = st.pos - boss.pos
	if gap.Magnitude < ROOM then
		local out = gap.Magnitude > 0.01 and gap.Unit or Vector3.new(-math.cos(boss.fig.yaw), 0, math.sin(boss.fig.yaw))
		local round = Vector3.new(-out.Z, 0, out.X) -- вбок вокруг хозяина, в сторону цели
		if round:Dot(way) < 0 then
			round = -round
		end
		if far > 0.4 then
			out = (out * ROOM + round * st.speed * dt).Unit
			way = round
		end
		st.pos = boss.pos + out * ROOM
	end
	if st.speed > 0.8 then
		yaw = math.atan2(-way.X, -way.Z)
	elseif hero then
		yaw = math.atan2(st.pos.X - hero.X, st.pos.Z - hero.Z)
	else
		yaw = boss.fig.yaw
	end
	stride(st, st.speed, dt)
	settle(st, st.pos, yaw, st.speed > 0.6, {}, now, dt)
end

------------------------------------------------------------------
-- Кто вышел на площадь
------------------------------------------------------------------
local STEPS = {
	laundress = stepLaundress, sailor = stepSailor, innkeeper = stepStander, smith = stepStander,
	waterer = stepWalker, miller = stepWalker, ringer = stepWalker, cat = stepCat, dog = stepDog,
}
local POSES = { cat = catPose, dog = dogPose }

local function findBalconies()
	for _, m in ipairs(castle:GetChildren()) do
		if m:GetAttribute("Folk") and m:GetAttribute("Side") then
			balconies[m:GetAttribute("Side")] = m:GetAttribute("Folk")
		end
	end
end

local function add(who)
	local role = Rules.Cast[who]
	local base = role.balcony and balconies[role.balcony]
	if role.balcony and not base then
		return
	end
	local fig = newFigure(role.models)
	if not fig then
		return
	end
	local st = { who = who, fig = fig, height = role.height, swing = role.swing or 11, base = base, greet = GREET,
		pose = POSES[who] or humanPose, step = STEPS[who], cloths = {}, waits = 6 }
	if who == "laundress" then
		for i, c in ipairs(Rules.Laundry) do -- место в списке — очередь вещи, даже если какой-то ещё нет
			st.cloths[i] = newCloth(c[1], c[2], base) or false
		end
	elseif who == "sailor" then
		st.greet = 26
		table.insert(st.cloths, newCloth("Prop_LaundryTrousers", -2.6, base))
		table.insert(st.cloths, newCloth("Prop_LaundryShirt", -0.6, base))
	end
	folk[who] = st
end

local function refresh()
	table.clear(folk)
	folder:ClearAllChildren()
	local life = LiteMode.get("LobbyLife") or {}
	if life.Enabled == false then
		return
	end
	findBalconies()
	for i = 1, math.min(tonumber(life.Folk) or 0, #Rules.Order) do
		add(Rules.Order[i])
	end
end

local wanted = true
LiteMode.Changed:Connect(function()
	wanted = true
end)
-- модель, её сетка или балкон могли приехать позже: пересобираем, когда догрузились
models.DescendantAdded:Connect(function()
	wanted = true
end)
castle.ChildAdded:Connect(function(m)
	if m:GetAttribute("Folk") then
		wanted = true
	end
end)

local asleep, crowdAt, builtAt, skipped = false, 0, 0, 0
RunService.Heartbeat:Connect(function(dt)
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	if (cam.CFrame.Position - CENTER).Magnitude > NEAR then
		if not asleep then
			asleep = true
			folder.Parent = nil
		end
		return
	elseif asleep then
		asleep = false
		folder.Parent = workspace
	end
	local now = os.clock()
	if wanted and now - builtAt > 1.5 then -- не чаще: модели приходят пачкой
		wanted, builtAt = false, now
		refresh()
	end
	-- в лёгкой графике считаем через кадр
	skipped += dt
	if LiteMode.isOn() and skipped < 1 / 32 then
		return
	end
	dt, skipped = math.min(skipped, 0.2), 0
	if now >= crowdAt then
		crowdAt = now + 0.1
		crowd = people()
	end
	local time = workspace:GetServerTimeNow()
	for _, who in ipairs(Rules.Order) do
		local st = folk[who]
		if st then
			st.step(st, now, dt, time)
		end
	end
end)
