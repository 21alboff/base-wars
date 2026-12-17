-- LocalScript "HomeResidents" -> StarterPlayerScripts.Client
-- Жители своей базы (этап В2): тренируются у чучел и мишеней, гуляют по двору и уходят отдыхать в дома.
-- Модели ставит сервер (Server.HomeBase) на их места тренировки, а ходят и машут оружием они только здесь,
-- на экране игрока: сервер и сеть не нагружаются. Позы считают те же модули, что и в бою
-- (UnitAnimator для суставов, UnitSkeleton для костей HD-бойцов), поэтому движения такие же, как в матче.
-- Дальше FAR от базы ничего не считается.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Animator = require(Shared:WaitForChild("UnitAnimator"))
local Skeleton = require(Shared:WaitForChild("UnitSkeleton"))
local Rules = require(Shared:WaitForChild("HomeBaseRules"))

local FAR = 320 -- камера дальше этого от центра базы: жители этой базы не двигаются
local WALK = { Spear = 7, Archer = 7, Cavalry = 10, Siege = 5 } -- стадов в секунду, прогулочным шагом
-- как часто бьют на тренировке (секунды между ударами)
local HIT_EVERY = { Spear = 1.4, Cavalry = 1.8, Archer = 2.4, Siege = 4.0 }

local rng = Random.new()
local bases = {} -- модель базы -> { origin, residents = { st } }
local baseC0 = setmetatable({}, { __mode = "k" })
local boneRest = setmetatable({}, { __mode = "k" })

------------------------------------------------------------------
-- Суставы и кости модели (как в BattleFX)
------------------------------------------------------------------
local function collect(st)
	st.joints, st.bones, st.parts = {}, nil, {}
	local root = st.root
	for _, d in ipairs(st.model:GetDescendants()) do
		if d:IsA("Weld") and string.sub(d.Name, 1, 2) == "J_" then
			if not baseC0[d] then
				baseC0[d] = d.C0
			end
			local name = string.sub(d.Name, 3)
			st.joints[name] = st.joints[name] or {}
			table.insert(st.joints[name], d)
		elseif d:IsA("Bone") then
			if not boneRest[d] then
				d.Transform = CFrame.identity
				local r = root.CFrame:ToObjectSpace(d.WorldCFrame).Rotation
				boneRest[d] = { r, r:Inverse() }
			end
			st.bones = st.bones or {}
			st.bones[d.Name] = d
		elseif d:IsA("BasePart") and d ~= root then
			table.insert(st.parts, d)
		end
	end
	st.dirty = false
end

local function applyPose(st, pose)
	for name, list in pairs(st.joints) do
		local offset = pose[name]
		for _, weld in ipairs(list) do
			local base = baseC0[weld]
			if base then
				weld.C0 = offset and (base * offset) or base
			end
		end
	end
end

local function applyBones(st, pose)
	for name, bone in pairs(st.bones) do
		local r = pose[name]
		local rest = boneRest[bone]
		if r and rest then
			bone.Transform = rest[2] * CFrame.Angles(r[1], r[2], r[3]) * rest[1]
		elseif bone.Transform ~= CFrame.identity then
			bone.Transform = CFrame.identity
		end
	end
end

local function setHidden(st, hidden)
	if st.hidden == hidden then
		return
	end
	st.hidden = hidden
	for _, p in ipairs(st.parts) do
		p.LocalTransparencyModifier = hidden and 1 or 0
	end
end

------------------------------------------------------------------
-- Распорядок жителя: тренировка → прогулка или отдых в доме → обратно на тренировку
------------------------------------------------------------------
local function localXZ(b, worldPos)
	local p = b.origin:PointToObjectSpace(worldPos)
	return p.X, p.Z
end

-- Идти по точкам { x, z } рамки замка; по приходу вызвать done
local function walkTo(st, points, done)
	st.mode = "walk"
	st.path = points
	st.leg = 2
	st.onArrive = done
end

local function startTraining(st)
	if st.station then
		st.mode = "train"
		st.untilT = os.clock() + rng:NextNumber(20, 40)
		st.nextHit = os.clock() + rng:NextNumber(0.3, 1.5)
	else
		st.mode = "idle"
		st.untilT = os.clock() + rng:NextNumber(3, 8)
	end
end

local function backToStation(st)
	local x, z = st.x, st.z
	if st.station then
		local p = st.station.Position
		walkTo(st, Rules.route(x, z, p.X, p.Z), function()
			startTraining(st)
		end)
	else
		startTraining(st)
	end
end

local function goSomewhere(st)
	local x, z = st.x, st.z
	if rng:NextNumber() < 0.5 then
		-- отдохнуть в доме: дошёл до двери, скрылся внутри, через время вышел
		local home = Rules.Homes[rng:NextInteger(1, #Rules.Homes)]
		walkTo(st, Rules.route(x, z, home.door[1], home.door[2]), function()
			st.mode = "rest"
			st.untilT = os.clock() + rng:NextNumber(12, 25)
			setHidden(st, true)
		end)
	else
		-- прогулка до случайного места двора и обратно
		local n = Rules.Nodes[rng:NextInteger(1, #Rules.Nodes)]
		walkTo(st, Rules.route(x, z, n[1] + rng:NextNumber(-3, 3), n[2] + rng:NextNumber(-3, 3)), function()
			st.mode = "pause"
			st.untilT = os.clock() + rng:NextNumber(3, 7)
		end)
	end
end

------------------------------------------------------------------
-- Снаряды на тренировке: стрела в мишень, ядро за стену
------------------------------------------------------------------
local shots = {}

local function shoot(b, st)
	local from = st.root.Position + Vector3.new(0, 1, 0)
	local to = b.origin * Vector3.new(st.target.X, 3.4, st.target.Z)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	if st.cls == "Archer" then
		p.Size = Vector3.new(0.12, 0.12, 2.2)
		p.Color = Color3.fromRGB(110, 80, 50)
		p.Material = Enum.Material.Wood
	else
		p.Shape = Enum.PartType.Ball
		p.Size = Vector3.new(1.4, 1.4, 1.4)
		p.Color = Color3.fromRGB(60, 60, 64)
		p.Material = Enum.Material.Metal
		to = b.origin * Vector3.new(st.target.X, 0, st.target.Z - 60) -- за стену
	end
	p.Parent = workspace
	local time = st.cls == "Archer" and 0.45 or 1.6
	local arc = st.cls == "Archer" and 1.5 or 30
	table.insert(shots, { part = p, from = from, to = to, t0 = os.clock(), time = time, arc = arc })
end

local function updateShots(now)
	for i = #shots, 1, -1 do
		local s = shots[i]
		local k = (now - s.t0) / s.time
		if k >= 1 then
			s.part:Destroy()
			table.remove(shots, i)
		else
			local pos = s.from:Lerp(s.to, k) + Vector3.new(0, math.sin(k * math.pi) * s.arc, 0)
			local ahead = s.from:Lerp(s.to, math.min(k + 0.05, 1)) + Vector3.new(0, math.sin(math.min(k + 0.05, 1) * math.pi) * s.arc, 0)
			s.part.CFrame = (ahead - pos).Magnitude > 1e-3 and CFrame.lookAt(pos, ahead) or CFrame.new(pos)
		end
	end
end

------------------------------------------------------------------
-- Учёт баз и жителей
------------------------------------------------------------------
local function trackResident(b, model)
	if not model:IsA("Model") or not model:GetAttribute("Resident") then
		return
	end
	local root = model.PrimaryPart or model:FindFirstChild("Root")
	if not root then
		return
	end
	local station = model:GetAttribute("Station")
	local target = model:GetAttribute("Target")
	local x, z = localXZ(b, root.Position)
	local st = {
		model = model,
		root = root,
		cls = model:GetAttribute("Cls") or "Spear",
		kind = model:GetAttribute("Kind"),
		station = typeof(station) == "CFrame" and station or nil,
		target = typeof(target) == "Vector3" and target or nil,
		x = x,
		z = z,
		yaw = 0,
		half = root.Size.Y / 2,
		phase = rng:NextNumber(0, 6),
		seed = rng:NextNumber(0, 100),
		speed = 0,
		atkN = 0,
		pose = {},
		skel = {},
		args = {},
		dirty = true,
	}
	local look = b.origin:VectorToObjectSpace(root.CFrame.LookVector)
	st.yaw = math.atan2(-look.X, -look.Z)
	model.DescendantAdded:Connect(function()
		st.dirty = true
	end)
	b.residents[model] = st
	startTraining(st)
end

local function trackBase(model)
	if bases[model] then
		return
	end
	local origin = model:GetAttribute("Origin")
	if typeof(origin) ~= "CFrame" then
		return
	end
	local b = { origin = origin, residents = {} }
	bases[model] = b
	local function watchHolder(holder)
		if holder.Name ~= "Residents" then
			return
		end
		for _, m in ipairs(holder:GetChildren()) do
			trackResident(b, m)
		end
		holder.ChildAdded:Connect(function(m)
			task.defer(trackResident, b, m) -- атрибуты и детали доезжают в том же кадре
		end)
		holder.ChildRemoved:Connect(function(m)
			b.residents[m] = nil
		end)
	end
	for _, c in ipairs(model:GetChildren()) do
		watchHolder(c)
	end
	model.ChildAdded:Connect(watchHolder)
	model.ChildRemoved:Connect(function(c)
		if c.Name == "Residents" then
			for m in pairs(b.residents) do
				if m.Parent == c or m.Parent == nil then
					b.residents[m] = nil
				end
			end
		end
	end)
end

local holder = workspace:WaitForChild("HomeBases")
for _, m in ipairs(holder:GetChildren()) do
	task.defer(trackBase, m)
end
holder.ChildAdded:Connect(function(m)
	task.defer(trackBase, m)
end)
holder.ChildRemoved:Connect(function(m)
	bases[m] = nil
end)

------------------------------------------------------------------
-- Каждый кадр
------------------------------------------------------------------
local function step(b, st, dt, now)
	if st.dirty then
		collect(st)
	end
	-- распорядок
	if st.mode == "train" then
		if now >= st.untilT then
			goSomewhere(st)
		elseif st.target and now >= st.nextHit then
			st.atkT = now
			st.atkN += 1
			st.nextHit = now + (HIT_EVERY[st.cls] or 1.5) * rng:NextNumber(0.85, 1.2)
			if st.cls == "Archer" or st.cls == "Siege" then
				task.delay(st.cls == "Archer" and 0.25 or 0.6, shoot, b, st)
			end
		end
	elseif st.mode == "rest" then
		if now >= st.untilT then
			setHidden(st, false)
			backToStation(st)
		end
	elseif st.mode == "pause" or st.mode == "idle" then
		if now >= st.untilT then
			if st.mode == "idle" then
				goSomewhere(st)
			else
				backToStation(st)
			end
		end
	end
	-- движение по дорожке
	local moved = 0
	if st.mode == "walk" then
		local p = st.path[st.leg]
		if not p then
			local done = st.onArrive
			st.onArrive = nil
			if done then
				done()
			end
		else
			local dx, dz = p[1] - st.x, p[2] - st.z
			local dist = math.sqrt(dx * dx + dz * dz)
			local stepLen = (WALK[st.cls] or 7) * dt
			if dist <= stepLen then
				st.x, st.z = p[1], p[2]
				st.leg += 1
				moved = dist
			else
				st.x += dx / dist * stepLen
				st.z += dz / dist * stepLen
				moved = stepLen
			end
			if dist > 0.05 then
				-- плавный поворот по ходу движения
				local want = math.atan2(-dx, -dz)
				local diff = (want - st.yaw + math.pi) % (2 * math.pi) - math.pi
				st.yaw += diff * math.min(1, dt * 8)
			end
		end
	elseif st.mode == "train" and st.station then
		-- на месте тренировки стоит лицом к цели
		local look = st.station.LookVector
		local want = math.atan2(-look.X, -look.Z)
		local diff = (want - st.yaw + math.pi) % (2 * math.pi) - math.pi
		st.yaw += diff * math.min(1, dt * 6)
	end
	st.speed += (moved / math.max(dt, 1 / 240) - st.speed) * math.min(1, dt * 10)
	if st.hidden then
		return
	end
	st.root.CFrame = b.origin * CFrame.new(st.x, st.half, st.z) * CFrame.Angles(0, st.yaw, 0)
	-- поза
	local cls = st.cls
	st.phase += st.speed * dt * (Animator.Stride[cls] or 1)
	local a = st.args
	a.cls, a.phase, a.now, a.seed, a.kind = cls, st.phase, now, st.seed, st.kind
	a.move = math.clamp(st.speed / 2.5, 0, 1)
	a.atk = st.atkT and (now - st.atkT) or nil
	a.combat = st.mode == "train" and 0.5 or 0
	a.draw = 0
	applyPose(st, Animator.pose(a, st.pose))
	if st.bones then
		a.atkN = st.atkN
		a.atkTime = Animator.AttackTime[cls]
		a.wounded = 0
		applyBones(st, Skeleton.pose(a, st.skel))
	end
end

RunService.Heartbeat:Connect(function(dt)
	local now = os.clock()
	updateShots(now)
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local camPos = cam.CFrame.Position
	dt = math.min(dt, 0.25) -- при 6 кадрах в секунду шаг не должен перескакивать повороты дорожки
	for model, b in pairs(bases) do
		if model.Parent and (camPos - b.origin.Position).Magnitude < FAR then
			for m, st in pairs(b.residents) do
				if m.Parent and st.root.Parent then
					step(b, st, dt, now)
				end
			end
		end
	end
end)
