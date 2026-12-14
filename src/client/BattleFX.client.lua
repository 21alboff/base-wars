-- LocalScript "BattleFX" -> StarterPlayerScripts
-- Всё, что оживляет бой на экране игрока: шаг и удары юнитов, полёт стрел и ядер по дуге, искры,
-- обвал башен с обломками и пылью, пыль у поднимающихся ворот, тряска камеры и звуки.
-- Сервер шлёт только короткие события (кто ударил, что рухнуло), а рисует каждый клиент у себя.
-- На правила боя этот скрипт не влияет: если его выключить, бой пройдёт так же, просто без движения.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Debris = game:GetService("Debris")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Animator = require(Shared:WaitForChild("UnitAnimator"))
local remotes = ReplicatedStorage:WaitForChild("BattleRemotes")
local FxEvent = remotes:WaitForChild("Fx")
local StateEvent = remotes:WaitForChild("State")

local G = Config.Graphics or {}
local ANIM_DISTANCE = G.AnimDistance or 240
local MAX_FX = G.MaxFxParts or 180
local SHAKE = G.CameraShake or 1
local SOUNDS = Config.Sounds or {}

local player = Players.LocalPlayer
local rng = Random.new()

------------------------------------------------------------------
-- Звук
------------------------------------------------------------------
local lastPlayed = {}

-- Какой из вариантов звука есть в этом клиенте: пробуем загрузить все и берём первый удачный.
-- Пока проверка идёт (до нескольких секунд после входа), звук молчит.
local soundId = {}
local SoundService = game:GetService("SoundService")
for name, list in pairs(SOUNDS) do
	if type(list) == "string" then
		list = { list }
	end
	if type(list) == "table" and #list > 0 then
		task.spawn(function()
			local probes = {}
			for i, id in ipairs(list) do
				local s = Instance.new("Sound")
				s.Name = "Probe_" .. name .. i
				s.SoundId = id
				s.Volume = 0
				s.Parent = SoundService
				probes[i] = s
			end
			local deadline = os.clock() + 8
			while not soundId[name] and os.clock() < deadline do
				for i, s in ipairs(probes) do
					if s.IsLoaded and s.TimeLength > 0 then
						soundId[name] = list[i]
						break
					end
				end
				if not soundId[name] then
					task.wait(0.25)
				end
			end
			for _, s in ipairs(probes) do
				s:Destroy()
			end
		end)
	end
end

-- Играет звук в точке мира. Одинаковые звуки не чаще, чем раз в gap секунд, чтобы залп не сливался в шум.
local function playSound(name, pos, volume, pitch, gap)
	local id = soundId[name]
	if not SOUNDS.Enabled or not id then
		return
	end
	local now = os.clock()
	if lastPlayed[name] and now - lastPlayed[name] < (gap or 0.08) then
		return
	end
	lastPlayed[name] = now
	local holder = Instance.new("Attachment")
	holder.WorldPosition = pos
	holder.Parent = workspace.Terrain
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = (volume or 1) * (SOUNDS.Volume or 0.5)
	s.PlaybackSpeed = (pitch or 1) * rng:NextNumber(0.92, 1.08)
	s.RollOffMode = Enum.RollOffMode.InverseTapered
	s.RollOffMinDistance = 18
	s.RollOffMaxDistance = 260
	s.Parent = holder
	s:Play()
	Debris:AddItem(holder, 4)
end

------------------------------------------------------------------
-- Частицы из деталей: обломки, искры, клубы пыли
------------------------------------------------------------------
local fxFolder = Instance.new("Folder")
fxFolder.Name = "BattleFX"
fxFolder.Parent = workspace

local motes = {} -- { part, vel, gravity, life, age, floorY, spin, grow, t0 (начальная прозрачность) }
local shots = {} -- летящие снаряды

local function fxPart(size, pos, color, material, shape)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if shape then
		p.Shape = shape
	end
	p.Size = size
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.CFrame = CFrame.new(pos)
	p.Parent = fxFolder
	return p
end

-- o: size, pos, color, material, shape, vel, gravity, life, floorY, spin, grow, alpha
local function mote(o)
	if #motes >= MAX_FX then
		return nil
	end
	local p = fxPart(o.size, o.pos, o.color, o.material, o.shape)
	p.Transparency = o.alpha or 0
	if o.spin then
		p.CFrame = CFrame.new(o.pos) * CFrame.Angles(rng:NextNumber(0, 6), rng:NextNumber(0, 6), rng:NextNumber(0, 6))
	end
	table.insert(motes, {
		part = p,
		vel = o.vel or Vector3.zero,
		gravity = o.gravity or 0,
		life = o.life or 0.5,
		age = 0,
		floorY = o.floorY,
		spin = o.spin,
		grow = o.grow,
		t0 = o.alpha or 0,
		size = o.size,
	})
	return p
end

local function randomDir(up)
	local a = rng:NextNumber(0, math.pi * 2)
	return Vector3.new(math.cos(a), up or 0, math.sin(a))
end

-- Искры от удара стали о сталь
local function sparks(pos, count, color)
	for _ = 1, count do
		mote({
			size = Vector3.new(0.12, 0.12, 0.5),
			pos = pos,
			color = color or Color3.fromRGB(255, 226, 150),
			material = Enum.Material.Neon,
			vel = randomDir(rng:NextNumber(0.2, 1.4)) * rng:NextNumber(7, 15),
			gravity = 46,
			life = rng:NextNumber(0.18, 0.34),
			spin = 14,
		})
	end
	local flash = mote({
		size = Vector3.new(0.7, 0.7, 0.7),
		pos = pos,
		color = Color3.fromRGB(255, 244, 210),
		material = Enum.Material.Neon,
		shape = Enum.PartType.Ball,
		life = 0.12,
		grow = 2.2,
		alpha = 0.25,
	})
	if flash then
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 220, 150)
		light.Range = 9
		light.Brightness = 1.6
		light.Parent = flash
	end
end

-- Клубы пыли: полупрозрачные шары, которые растут, поднимаются и тают
local function dust(pos, count, spread, color, size, life)
	for _ = 1, count do
		local s = (size or 2.4) * rng:NextNumber(0.7, 1.3)
		mote({
			size = Vector3.new(s, s, s),
			pos = pos + randomDir(0) * rng:NextNumber(0, spread) + Vector3.new(0, rng:NextNumber(0, s * 0.5), 0),
			color = color or Color3.fromRGB(186, 172, 150),
			shape = Enum.PartType.Ball,
			vel = randomDir(rng:NextNumber(0.3, 0.9)) * rng:NextNumber(1.5, 5),
			gravity = -1.5,
			life = (life or 1.4) * rng:NextNumber(0.75, 1.25),
			grow = 2.6,
			alpha = 0.6,
		})
	end
end

-- Обломки: куски камня и дерева, которые разлетаются, падают на землю и остаются лежать, пока не растают
local function chunks(pos, count, spread, height, power, palette, sizeMin, sizeMax)
	for _ = 1, count do
		local s = rng:NextNumber(sizeMin, sizeMax)
		local c = palette[rng:NextInteger(1, #palette)]
		mote({
			size = Vector3.new(s, s * rng:NextNumber(0.5, 1), s * rng:NextNumber(0.6, 1.2)),
			pos = pos + randomDir(0) * rng:NextNumber(0, spread) + Vector3.new(0, rng:NextNumber(height * 0.15, height), 0),
			color = c[1],
			material = c[2],
			vel = randomDir(rng:NextNumber(0.1, 1.1)) * rng:NextNumber(power * 0.4, power),
			gravity = 62,
			life = rng:NextNumber(2.2, 3.6),
			floorY = pos.Y + s * 0.3,
			spin = rng:NextNumber(3, 9),
		})
	end
end

local STONE = {
	{ Color3.fromRGB(150, 146, 138), Enum.Material.Slate },
	{ Color3.fromRGB(120, 116, 110), Enum.Material.Rock },
	{ Color3.fromRGB(98, 94, 90), Enum.Material.Slate },
	{ Color3.fromRGB(110, 78, 50), Enum.Material.Wood },
}
local SPLINTERS = {
	{ Color3.fromRGB(124, 90, 58), Enum.Material.Wood },
	{ Color3.fromRGB(88, 62, 40), Enum.Material.Wood },
	{ Color3.fromRGB(90, 90, 96), Enum.Material.Metal },
}

-- Расходящееся кольцо по земле (ударная волна)
local function ring(pos, radius, color, life)
	local p = mote({
		size = Vector3.new(0.4, 2, 2),
		pos = pos + Vector3.new(0, 0.4, 0),
		color = color,
		material = Enum.Material.Neon,
		shape = Enum.PartType.Cylinder,
		life = life or 0.5,
		alpha = 0.35,
	})
	if p then
		p.CFrame = CFrame.new(pos + Vector3.new(0, 0.4, 0)) * CFrame.Angles(0, 0, math.rad(90))
		motes[#motes].ringTo = radius * 2
	end
end

------------------------------------------------------------------
-- Тряска камеры
------------------------------------------------------------------
local shake = 0

local function addShake(pos, power, reach)
	local cam = workspace.CurrentCamera
	if not cam or SHAKE <= 0 then
		return
	end
	local d = (cam.CFrame.Position - pos).Magnitude
	if d < reach then
		shake = math.max(shake, power * (1 - d / reach) * SHAKE)
	end
end

local function updateShake(dt)
	local character = player.Character
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	if not hum then
		return
	end
	if shake > 0.01 then
		hum.CameraOffset = Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(-1, 1), rng:NextNumber(-1, 1)) * shake
		shake *= math.max(0, 1 - dt * 5)
		if shake <= 0.01 then
			shake = 0
			hum.CameraOffset = Vector3.zero
		end
	end
end

------------------------------------------------------------------
-- Юниты: учёт моделей и суставов
------------------------------------------------------------------
local units = {} -- [model] = состояние
local baseC0 = setmetatable({}, { __mode = "k" }) -- исходное положение каждого сустава

local function collectJoints(st)
	st.joints = {}
	st.ammo = {}
	for _, d in ipairs(st.model:GetDescendants()) do
		if d:IsA("Weld") and string.sub(d.Name, 1, 2) == "J_" then
			if not baseC0[d] then
				baseC0[d] = d.C0
			end
			local name = string.sub(d.Name, 3)
			local list = st.joints[name]
			if not list then
				list = {}
				st.joints[name] = list
			end
			table.insert(list, d)
		elseif d:IsA("BasePart") and d.Name == "Ammo" then
			table.insert(st.ammo, d)
		end
	end
	st.dirty = false
end

local function trackUnit(model)
	if units[model] or not model:IsA("Model") then
		return
	end
	local st = {
		model = model,
		phase = rng:NextNumber(0, 6),
		seed = rng:NextNumber(0, 100),
		speed = 0,
		dirty = true,
		pose = {},
		args = {},
	}
	units[model] = st
	-- детали модели могут доехать с сервера не сразу: пересобираем список суставов, когда что-то добавилось
	st.conn = model.DescendantAdded:Connect(function()
		st.dirty = true
	end)
end

local function untrackUnit(model)
	local st = units[model]
	if st then
		st.conn:Disconnect()
		units[model] = nil
	end
end

local arenaConns = {}

local function watchArena(arena)
	for _, c in ipairs(arenaConns) do
		c:Disconnect()
	end
	arenaConns = {}
	for model in pairs(units) do
		untrackUnit(model)
	end
	for _, child in ipairs(arena:GetChildren()) do
		trackUnit(child)
	end
	table.insert(arenaConns, arena.ChildAdded:Connect(trackUnit))
	table.insert(arenaConns, arena.ChildRemoved:Connect(untrackUnit))
end

workspace.ChildAdded:Connect(function(child)
	if child.Name == "Arena" then
		watchArena(child)
	end
end)
do
	local arena = workspace:FindFirstChild("Arena")
	if arena then
		watchArena(arena)
	end
end

local function setAmmoHidden(st, hidden)
	if st.ammoHidden == hidden then
		return
	end
	st.ammoHidden = hidden
	for _, p in ipairs(st.ammo) do
		p.LocalTransparencyModifier = hidden and 1 or 0
	end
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

local RELOAD = { Archer = 0.45, Siege = 1.2 }

local function updateUnits(dt, now)
	local cam = workspace.CurrentCamera
	local camPos = cam and cam.CFrame.Position or Vector3.zero
	for model, st in pairs(units) do
		local root = model.PrimaryPart
		local cls = st.cls or model:GetAttribute("Cls")
		st.cls = cls
		if root and cls then
			if st.dirty then
				collectJoints(st)
			end
			local pos = root.Position
			local last = st.lastPos or pos
			st.lastPos = pos
			local v = Vector3.new(pos.X - last.X, 0, pos.Z - last.Z).Magnitude / math.max(dt, 1 / 240)
			st.speed += (math.min(v, 40) - st.speed) * math.min(1, dt * 10)
			local dying = st.dieT ~= nil
			if dying or (pos - camPos).Magnitude < ANIM_DISTANCE then
				local move = dying and 0 or math.clamp(st.speed / 2.5, 0, 1)
				st.phase += st.speed * dt * (Animator.Stride[cls] or 1)
				local a = st.args
				a.cls, a.phase, a.move, a.now, a.seed = cls, st.phase, move, now, st.seed
				a.atk = st.atkT and (now - st.atkT) or nil
				a.hit = st.hitT and (now - st.hitT) or nil
				a.die = st.dieT and (now - st.dieT) or nil
				applyPose(st, Animator.pose(a, st.pose))
				st.posed = true
				-- стрела на тетиве и ядро в ковше пропадают на время перезарядки
				if RELOAD[cls] then
					setAmmoHidden(st, a.atk ~= nil and a.atk < RELOAD[cls])
				end
			elseif st.posed then
				-- далеко от камеры: возвращаем позу покоя и больше не трогаем
				applyPose(st, {})
				st.posed = false
			end
		end
	end
end

------------------------------------------------------------------
-- Снаряды
------------------------------------------------------------------
local function launch(e)
	local p1, p2 = e.from, e.to
	local dist = (p2 - p1).Magnitude
	local part
	if e.heavy then
		part = fxPart(Vector3.new(1.4, 1.4, 1.4), p1, Color3.fromRGB(72, 72, 78), Enum.Material.Slate, Enum.PartType.Ball)
		local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
		a0.Position = Vector3.new(0, 0.5, 0)
		a1.Position = Vector3.new(0, -0.5, 0)
		a0.Parent, a1.Parent = part, part
		local trail = Instance.new("Trail")
		trail.Attachment0, trail.Attachment1 = a0, a1
		trail.Lifetime = 0.3
		trail.Color = ColorSequence.new(Color3.fromRGB(200, 190, 170))
		trail.Transparency = NumberSequence.new(0.55, 1)
		trail.Parent = part
	else
		part = fxPart(Vector3.new(0.14, 0.14, 2.8), p1, Color3.fromRGB(150, 120, 80), Enum.Material.Wood)
	end
	table.insert(shots, {
		part = part,
		p1 = p1,
		p2 = p2,
		t = 0,
		-- урон на сервере наносится в момент выстрела, поэтому полёт короткий: иначе цель падает раньше прилёта
		dur = e.heavy and math.clamp(dist / 160, 0.2, 0.35) or math.clamp(dist / 220, 0.1, 0.28),
		arc = dist * (e.heavy and 0.2 or 0.07),
		heavy = e.heavy,
		target = e.target,
	})
end

local function shotPoint(s, u)
	return s.p1:Lerp(s.p2, u) + Vector3.new(0, s.arc * 4 * u * (1 - u), 0)
end

local function land(s, now)
	local st = s.target and units[s.target]
	if st then
		st.hitT = now
	end
	if s.heavy then
		dust(s.p2, 4, 1.5, nil, 2.0, 0.8)
		chunks(s.p2 - Vector3.new(0, 1.5, 0), 5, 1, 1.5, 16, STONE, 0.3, 0.7)
		playSound("Impact", s.p2, 0.9, 0.8, 0.1)
	else
		sparks(s.p2, 2)
	end
end

local function updateShots(dt, now)
	for i = #shots, 1, -1 do
		local s = shots[i]
		s.t += dt
		local u = s.t / s.dur
		if u >= 1 then
			land(s, now)
			s.part:Destroy()
			table.remove(shots, i)
		else
			local pos = shotPoint(s, u)
			local ahead = shotPoint(s, math.min(1, u + 0.04))
			if (ahead - pos).Magnitude > 0.001 then
				s.part.CFrame = CFrame.lookAt(pos, ahead)
			end
		end
	end
end

local function updateMotes(dt)
	for i = #motes, 1, -1 do
		local m = motes[i]
		m.age += dt
		local k = m.age / m.life
		if k >= 1 or not m.part.Parent then
			m.part:Destroy()
			table.remove(motes, i)
		else
			local p = m.part
			local pos = p.Position
			if not m.rest then
				m.vel -= Vector3.new(0, m.gravity * dt, 0)
				pos += m.vel * dt
				if m.floorY and pos.Y <= m.floorY and m.vel.Y < 0 then
					-- упал на землю: один слабый отскок, потом лежит
					pos = Vector3.new(pos.X, m.floorY, pos.Z)
					if m.vel.Y < -9 then
						m.vel = Vector3.new(m.vel.X * 0.45, -m.vel.Y * 0.28, m.vel.Z * 0.45)
					else
						m.rest = true
					end
				end
				if m.spin and not m.rest then
					p.CFrame = CFrame.new(pos) * (p.CFrame - p.Position) * CFrame.Angles(m.spin * dt, m.spin * 0.7 * dt, 0)
				else
					p.CFrame = (p.CFrame - p.Position) + pos
				end
			end
			if m.ringTo then
				local d = 2 + (m.ringTo - 2) * (1 - (1 - k) * (1 - k))
				p.Size = Vector3.new(0.4, d, d)
			elseif m.grow then
				p.Size = m.size * (1 + (m.grow - 1) * k)
			end
			-- тает в последней трети жизни (пыль и вспышки тают всё время)
			local fade = (m.grow or m.ringTo) and k or math.clamp((k - 0.66) / 0.34, 0, 1)
			p.Transparency = m.t0 + (1 - m.t0) * fade
		end
	end
end

------------------------------------------------------------------
-- События с сервера
------------------------------------------------------------------
local handlers = {}

function handlers.shot(e, now)
	if typeof(e.from) ~= "Vector3" or typeof(e.to) ~= "Vector3" then
		return
	end
	launch(e)
	local st = e.unit and units[e.unit]
	if st then
		st.atkT = now
	end
	if e.heavy then
		playSound("Catapult", e.from, 0.7, 0.7, 0.12)
	else
		playSound("Bow", e.from, 0.6, 1.1, 0.06)
	end
end

function handlers.hit(e, now)
	local st = e.unit and units[e.unit]
	if st then
		st.atkT = now
	end
	local pos = e.pos
	if typeof(pos) ~= "Vector3" then
		return
	end
	-- удар доходит до цели в середине выпада
	local cavalry = e.cls == "Cavalry"
	task.delay(cavalry and 0.2 or 0.18, function()
		local target = e.target and units[e.target]
		if target then
			target.hitT = os.clock()
		end
		sparks(pos + Vector3.new(rng:NextNumber(-0.6, 0.6), rng:NextNumber(0, 1.2), rng:NextNumber(-0.6, 0.6)), 3)
		playSound(cavalry and "Charge" or "Melee", pos, 0.55, cavalry and 0.9 or 1, 0.09)
	end)
end

function handlers.die(e, now)
	local st = e.unit and units[e.unit]
	if not st or st.dieT then
		return
	end
	-- если в юнита ещё летит снаряд, падение начинается с его прилётом
	local wait = 0
	for _, s in ipairs(shots) do
		if s.target == e.unit then
			wait = math.max(wait, s.dur - s.t)
		end
	end
	if wait > 0.03 and not e.delayed then
		e.delayed = true
		task.delay(wait, function()
			handlers.die(e, os.clock())
		end)
		return
	end
	st.dieT = now
	local root = st.model.PrimaryPart
	if root then
		local ground = root.Position - Vector3.new(0, root.Size.Y / 2, 0)
		task.delay(Animator.DeathTime * 0.8, function()
			dust(ground, 3, 1.2, nil, 1.8, 0.9)
		end)
		if e.cls == "Siege" then
			chunks(ground, 9, 2, 3, 18, SPLINTERS, 0.3, 1.0)
			playSound("Impact", ground, 1, 0.7, 0.1)
		else
			playSound("Death", ground, 0.45, 1, 0.12)
		end
	end
end

function handlers.boom(e)
	if typeof(e.pos) ~= "Vector3" or typeof(e.size) ~= "Vector3" then
		return
	end
	local pos, size = e.pos, e.size
	local spread = math.max(size.X, size.Z) * 0.5
	local big = e.big and 2 or 1
	-- обвал идёт тремя волнами сверху вниз
	for wave = 0, 2 do
		task.delay(wave * 0.22, function()
			local top = size.Y * (1 - wave * 0.3)
			chunks(pos, 12 * big, spread, top, 26 + wave * 4, STONE, 0.6, 2.2)
			dust(pos + Vector3.new(0, top * 0.3, 0), 6 * big, spread * 1.3, nil, 4.5, 2.2)
		end)
	end
	ring(pos, spread * 3.2, Color3.fromRGB(214, 200, 176), 0.7)
	playSound("Collapse", pos, 1.3 * big, e.big and 0.6 or 0.85, 0.2)
	addShake(pos, 0.9 * big, 190 * big)
end

-- Постройка сильно повреждена: со стены срывается несколько камней и облако пыли
function handlers.crumble(e)
	if typeof(e.pos) ~= "Vector3" or typeof(e.size) ~= "Vector3" then
		return
	end
	local ground = e.pos - Vector3.new(0, e.size.Y / 2, 0)
	local spread = math.max(e.size.X, e.size.Z) * 0.5
	chunks(ground, 8, spread, e.size.Y * 0.8, 14, STONE, 0.4, 1.2)
	dust(e.pos, 4, spread, nil, 3, 1.4)
	playSound("Impact", e.pos, 1, 0.6, 0.2)
	addShake(e.pos, 0.25, 90)
end

function handlers.gate(e)
	if typeof(e.pos) ~= "Vector3" then
		return
	end
	local pos = e.pos
	local duration = tonumber(e.time) or 3.5
	playSound("Gate", pos, 0.9, 0.45, 0.3)
	addShake(pos, 0.3, 110)
	-- пока створка идёт вверх, из-под неё сыплется пыль и мелкий щебень
	local steps = math.floor(duration / 0.35)
	for i = 0, steps do
		task.delay(i * 0.35, function()
			local ground = pos - Vector3.new(0, 6, 0)
			dust(ground, 2, 5, nil, 2.2, 1.3)
			chunks(ground + Vector3.new(0, 3 + i, 0), 2, 4.5, 2, 6, STONE, 0.2, 0.45)
		end)
	end
end

function handlers.stand(e)
	if typeof(e.pos) ~= "Vector3" then
		return
	end
	local radius = tonumber(e.radius) or 20
	ring(e.pos, radius, Color3.fromRGB(255, 220, 90), 0.55)
	ring(e.pos, radius * 0.6, Color3.fromRGB(255, 244, 190), 0.4)
	sparks(e.pos + Vector3.new(0, 4, 0), 10, Color3.fromRGB(255, 220, 110))
	playSound("Collapse", e.pos, 1, 1.4, 0.2)
	addShake(e.pos, 0.5, 140)
end

FxEvent.OnClientEvent:Connect(function(list)
	if type(list) ~= "table" then
		return
	end
	local now = os.clock()
	for _, e in ipairs(list) do
		local handler = type(e) == "table" and handlers[e.k]
		if handler then
			handler(e, now)
		end
	end
end)

-- Победная фанфара
local lastResult = nil
StateEvent.OnClientEvent:Connect(function(s)
	if type(s) ~= "table" then
		return
	end
	if s.result ~= lastResult then
		lastResult = s.result
		if s.result == "win" then
			local cam = workspace.CurrentCamera
			playSound("Victory", cam and cam.CFrame.Position or Vector3.zero, 1.2, 1, 1)
		end
	end
end)

------------------------------------------------------------------
-- Кадр
------------------------------------------------------------------
RunService.RenderStepped:Connect(function(dt)
	local now = os.clock()
	updateUnits(dt, now)
	updateShots(dt, now)
	updateMotes(dt)
	updateShake(dt)
end)
