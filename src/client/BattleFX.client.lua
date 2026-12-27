-- LocalScript "BattleFX" -> StarterPlayerScripts
-- Всё, что оживляет бой на экране игрока: шаг и удары юнитов, полёт стрел и ядер по дуге, искры,
-- обвал башен с обломками и пылью, пыль у поднимающихся ворот, тряска камеры и звуки.
-- Сервер шлёт только короткие события (кто ударил, что рухнуло), а рисует каждый клиент у себя.
-- На правила боя этот скрипт не влияет: если его выключить, бой пройдёт так же, просто без движения.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Debris = game:GetService("Debris")
local GuiService = game:GetService("GuiService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Grounding = require(Shared:WaitForChild("Grounding"))
local GroundRigs = require(Shared:WaitForChild("GroundRigs"))
local CanopyRules = require(Shared:WaitForChild("CanopyRules"))
local SoundBank = require(Shared:WaitForChild("SoundBank"))
local SoundLoader = require(Shared:WaitForChild("SoundLoader"))
local Geo = require(Shared:WaitForChild("MapGeo")).new(Config)
local Map = Config.Map
local BRIDGE_SIDE = 7 -- настил моста держит до 8 стадов от оси линии, берём с запасом
local Animator = require(Shared:WaitForChild("UnitAnimator"))
local Skeleton = require(Shared:WaitForChild("UnitSkeleton"))
local remotes = ReplicatedStorage:WaitForChild("BattleRemotes")
local FxEvent = remotes:WaitForChild("Fx")
local StateEvent = remotes:WaitForChild("State")

local G = Config.Graphics or {}
local LiteMode = require(script.Parent:WaitForChild("LiteMode"))
local Punch = require(script.Parent:WaitForChild("HitPunch")) -- белая вспышка, искры по ходу удара, отлёт, хлопок
-- Дальности и пределы зависят от режима «Лёгкая графика» и меняются, когда игрок его переключает
local BONE_DISTANCE, BONE_HALF_RATE, MAX_FX, DETAIL_UNITS, DETAIL_DISTANCE, HEALTH_BARS, HEALTH_BAR_DISTANCE
local function readGraphics()
	BONE_DISTANCE = LiteMode.get("BoneDistance", 170) -- дальше кости обновляются раз в 4 кадра
	BONE_HALF_RATE = LiteMode.get("BoneHalfRateDistance", 90) -- дальше этого кости обновляются через кадр
	MAX_FX = LiteMode.get("MaxFxParts", 180)
	DETAIL_UNITS = LiteMode.get("DetailUnits", 48) -- сколько ближайших бойцов рисуются полной моделью
	DETAIL_DISTANCE = LiteMode.get("DetailDistance", 200)
	HEALTH_BARS = LiteMode.get("HealthBars", 6) -- полосы здоровья у стольких ближайших раненых бойцов
	HEALTH_BAR_DISTANCE = LiteMode.get("HealthBarDistance", 140)
end
readGraphics()
local SHAKE = G.CameraShake or 1
local SOUNDS = Config.Sounds or {}

local player = Players.LocalPlayer
local rng = Random.new()

------------------------------------------------------------------
-- Звук
------------------------------------------------------------------
local lastPlayed = {}

-- Какой из вариантов звука есть в этом клиенте, решает общая очередь (Shared.SoundLoader).
-- Пока проверка идёт, звук молчит; опоздавший зазвучит, когда загрузится.
local soundId = {}
for name, list in pairs(SOUNDS) do
	if type(list) == "string" then
		list = { list }
	end
	if type(list) == "table" then
		SoundLoader.add(name, list, function(found)
			soundId[name] = found
		end, 1)
	end
end

-- Играет звук в точке мира. Одинаковые звуки не чаще, чем раз в gap секунд, чтобы залп не сливался в шум.
local HEAR = 260 -- дальше звук боя не слышен
local function playSound(name, pos, volume, pitch, gap)
	local id = soundId[name]
	if not SOUNDS.Enabled or not id then
		return
	end
	local now = os.clock()
	if lastPlayed[name] and now - lastPlayed[name] < (gap or 0.08) then
		return
	end
	if not SoundBank.audible(pos, HEAR) then
		return
	end
	-- общий микшер с Audio и HeroCombat (Shared.SoundBank): на телефоне не больше 8 коротких звуков сразу
	local slot = SoundBank.claim(1.2, name == "Collapse")
	if not slot then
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
	s.RollOffMaxDistance = HEAR
	s.Parent = holder
	SoundBank.bind(slot, s)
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
local incoming = {} -- [юнит] = когда до него долетит снаряд без летящей детали (волна колокола)
-- Отложенные эффекты (вспышки, пыль, перерисовки молнии) привязаны к бою: когда бой кончается, эпоха
-- меняется, и всё отложенное из прошлого боя молча отменяется
local fxEpoch = 0
local function later(t, fn)
	local ep = fxEpoch
	task.delay(t, function()
		if ep == fxEpoch then
			fn()
		end
	end)
end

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

-- Пыль под лапами гиганта: мягкие клубы частицами. Источников немного, их берут по кругу
local stepClouds, nextCloud = {}, 0
local function stepDust(pos)
	nextCloud = nextCloud % 6 + 1
	local p = stepClouds[nextCloud]
	if not p then
		local a = Instance.new("Attachment")
		a.Name = "StepDust"
		a.Parent = workspace.Terrain
		p = Instance.new("ParticleEmitter")
		p.Texture = "rbxasset://textures/particles/smoke_main.dds"
		p.Rate = 0
		p.Color = ColorSequence.new(Color3.fromRGB(176, 160, 134))
		p.LightInfluence = 1
		p.Lifetime = NumberRange.new(0.6, 1.1)
		p.Speed = NumberRange.new(2, 5)
		p.SpreadAngle = Vector2.new(70, 70)
		p.Rotation = NumberRange.new(0, 360)
		p.Drag = 3
		p.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 4) })
		p.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 1) })
		p.Parent = a
		stepClouds[nextCloud] = p
	end
	p.Parent.WorldPosition = pos
	p:Emit(5)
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
	-- «Уменьшение движения» в настройках Roblox: игрока укачивает, камеру не трясём
	if not cam or SHAKE <= 0 or GuiService.ReducedMotionEnabled == true then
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
		if shake <= 0.01 or GuiService.ReducedMotionEnabled == true then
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

local boneRest = setmetatable({}, { __mode = "k" }) -- поворот кости в покое в осях юнита и обратный к нему
local hideDetail -- объявлена ниже, нужна collectJoints

local function collectJoints(st)
	st.joints = {}
	st.ammo = {}
	st.skins, st.solid = {}, {} -- видимые детали и те из них, внутри которых может оказаться камера (не древко и не полотнище)
	local bones = nil
	local root = st.model.PrimaryPart
	for _, d in ipairs(st.model:GetDescendants()) do
		if d:IsA("BasePart") and d.Transparency < 1 then
			table.insert(st.skins, d)
			if math.min(d.Size.X, d.Size.Y, d.Size.Z) > 0.6 then
				table.insert(st.solid, d)
			end
		end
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
		elseif d:IsA("Bone") and root then
			-- кости HD-бойца со скелетом: запоминаем, как кость повёрнута в покое относительно юнита.
			-- Поворот из UnitSkeleton (в осях юнита) переводится в оси кости: Transform = R⁻¹ · Q · R.
			if not boneRest[d] then
				d.Transform = CFrame.identity
				local r = root.CFrame:ToObjectSpace(d.WorldCFrame).Rotation
				boneRest[d] = { r, r:Inverse() }
			end
			bones = bones or {}
			bones[d.Name] = d
		end
	end
	st.bones = bones
	st.kind = st.model:GetAttribute("Kind")
	st.ground = bones and Grounding.new(GroundRigs, st.kind, st.model:GetAttribute("Look"), st.model:GetAttribute("Top"))
	st.side = st.model:GetAttribute("Side")
	st.lane = st.model:GetAttribute("Lane")
	st.look = st.model:GetAttribute("Look") or 1
	st.size = Config.Army.lookSize[st.look] or 1 -- во сколько раз облик крупнее обычного
	st.dirty = false
	if st.far then
		hideDetail(st, true) -- доехали новые детали, а боец сейчас дальний: прячем и их
	end
end

------------------------------------------------------------------
-- Дальние бойцы: простая фигурка вместо полной модели
------------------------------------------------------------------
-- Полную модель рисуют только DETAIL_UNITS ближайших бойцов в пределах DETAIL_DISTANCE. У остальных
-- детали модели прячутся у этого игрока, эффекты на них гаснут, поза не считается, а на их месте стоит
-- фигурка из двух деталей цвета команды. На сервере и у других игроков модель не меняется.
local lodFolder = Instance.new("Folder")
lodFolder.Name = "UnitLod"
lodFolder.Parent = workspace

local TEAM = {}
for i, c in ipairs(G.TeamColors or { { 44, 86, 178 }, { 176, 44, 40 } }) do
	TEAM[i] = Color3.fromRGB(c[1], c[2], c[3])
end
local SKIN = Color3.fromRGB(214, 176, 140)
local HORSE = Color3.fromRGB(110, 78, 50)
local WOOD = Color3.fromRGB(122, 90, 58)

local function lodPart(shape, color, size, offset)
	local p = Instance.new("Part")
	p.Shape = shape
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.SmoothPlastic
	p.Color = color
	p.Size = size
	return { part = p, offset = offset }
end

-- Фигурка по классу и размеру коробки бойца (root.Size)
local function buildProxy(st, root)
	local s = root.Size * (st.size or 1) -- гигант и вдали крупнее остальных
	local team = TEAM[st.side or 1] or TEAM[1]
	local foot = -root.Size.Y / 2
	local list
	if st.cls == "Cavalry" then
		list = {
			lodPart(Enum.PartType.Block, HORSE, Vector3.new(s.X * 0.45, s.Y * 0.4, s.Z * 0.85), CFrame.new(0, foot + s.Y * 0.35, 0)),
			lodPart(Enum.PartType.Block, team, Vector3.new(s.X * 0.4, s.Y * 0.38, s.Z * 0.28), CFrame.new(0, foot + s.Y * 0.74, 0)),
		}
	elseif st.cls == "Siege" then
		list = {
			lodPart(Enum.PartType.Block, WOOD, Vector3.new(s.X * 0.85, s.Y * 0.4, s.Z * 0.85), CFrame.new(0, foot + s.Y * 0.25, 0)),
			lodPart(Enum.PartType.Block, team, Vector3.new(s.X * 0.5, s.Y * 0.35, s.Z * 0.5), CFrame.new(0, foot + s.Y * 0.62, 0)),
		}
	else
		local d = s.X * 0.4
		list = {
			lodPart(Enum.PartType.Block, team, Vector3.new(s.X * 0.55, s.Y * 0.62, s.Z * 0.42), CFrame.new(0, foot + s.Y * 0.31, 0)),
			lodPart(Enum.PartType.Ball, SKIN, Vector3.new(d, d, d), CFrame.new(0, foot + s.Y * 0.62 + d * 0.45, 0)),
		}
	end
	st.proxy = list
	st.figure = {}
	for i, e in ipairs(list) do
		st.figure[i] = e.part
	end
end

local EFFECT_CLASSES = { "ParticleEmitter", "Light", "Fire", "Smoke", "Sparkles", "Trail", "Beam" }
local function isEffect(d)
	for _, c in ipairs(EFFECT_CLASSES) do
		if d:IsA(c) then
			return true
		end
	end
	return false
end

-- Прячет (hidden = true) или возвращает полную модель бойца у этого игрока
hideDetail = function(st, hidden)
	st.effects = st.effects or {}
	for _, d in ipairs(st.model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.LocalTransparencyModifier = hidden and 1 or 0
		elseif isEffect(d) then
			if hidden then
				if st.effects[d] == nil then
					st.effects[d] = d.Enabled
				end
				d.Enabled = false
			elseif st.effects[d] ~= nil then
				d.Enabled = st.effects[d]
				st.effects[d] = nil
			end
		end
	end
	st.ammoHidden = nil -- стрела и ядро выставятся заново по ходу перезарядки
end

local function setFar(st, far)
	if st.far == far then
		return
	end
	st.far = far
	local root = st.model.PrimaryPart
	if far and root then
		if not st.proxy then
			buildProxy(st, root)
		end
		for _, e in ipairs(st.proxy) do
			e.part.Transparency = 0
			e.part.LocalTransparencyModifier = st.view or 0 -- камера могла быть внутри ещё полной модели
			e.part.Parent = lodFolder
		end
		st.proxyPlaced = false
	elseif st.proxy then
		for _, e in ipairs(st.proxy) do
			e.part.Parent = nil
		end
	end
	hideDetail(st, far)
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
		skel = {},
		args = {},
		atkN = 0,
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
		if st.proxy then
			for _, e in ipairs(st.proxy) do
				e.part:Destroy()
			end
			st.proxy = nil
		end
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

-- Попала ли камера в самого бойца: в коробку модели (она идёт за телом) или в руку, которая из коробки вышла
local function cameraInside(st, eye, margin)
	for _, p in ipairs(st.far and st.figure or st.solid) do
		if CanopyRules.inBox(p.Size, p.CFrame:PointToObjectSpace(eye), margin) then
			return true
		end
	end
	local height = st.model:GetAttribute("Top")
	for name, bone in pairs(height and not st.far and st.bones or {}) do
		if (bone.TransformedWorldCFrame.Position - eye).Magnitude < CanopyRules.limb(st.kind, name, height) + margin then
			return true
		end
	end
	return false
end

-- Боец, внутри которого камера, тает только у этого игрока: изнутри модель закрывала экран рваными кусками.
-- ghost — на сколько он уже растаял сам (гибель призрака).
local function clearView(st, eye, pos, dt, ghost)
	local height = st.model:GetAttribute("Top") or st.model.PrimaryPart.Size.Magnitude
	local gap = eye - pos
	local function within(margin)
		return gap.Magnitude < 1.2 * height + 5 and cameraInside(st, eye, margin)
	end
	st.viewState = st.viewState or {}
	local hidden = CanopyRules.hideUnit(st.viewState, within, CanopyRules.away(gap, st.model.PrimaryPart.Size.Y), height, dt)
	local was = st.view or 0
	if was == 0 and not hidden then
		return
	end
	local step = CanopyRules.UnitFade * dt
	st.view = was + math.clamp((hidden and 1 or 0) - was, -step, step)
	for _, p in ipairs(st.far and st.figure or st.skins) do
		p.LocalTransparencyModifier = math.max(st.view, ghost)
	end
	if st.ammoHidden and not st.far then
		for _, p in ipairs(st.ammo) do
			p.LocalTransparencyModifier = 1
		end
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

-- Насколько юнит ранен: полоска здоровья над ним (её ширину выставляет сервер)
local function woundOf(st)
	local root = st.model.PrimaryPart
	local gui = root and root:FindFirstChildOfClass("BillboardGui")
	local bg = gui and gui:FindFirstChildOfClass("Frame")
	local fill = bg and bg:FindFirstChildOfClass("Frame")
	if not fill then
		return 0
	end
	return math.clamp((0.45 - fill.Size.X.Scale) / 0.35, 0, 1)
end

------------------------------------------------------------------
-- Движение бойцов: сервер 10 раз в секунду шлёт, где стоит каждый, клиент плавно ведёт модель
------------------------------------------------------------------
local MOVE_RECORD = 10
local MOVE_TIME = 0.1 * 1.15 -- шаг сервера и небольшой запас: пачки приходят неровно, модель не должна замирать
local motion = {} -- [номер бойца] = { from, to, t0 }

local function motionCF(m, now)
	local a = math.clamp((now - m.t0) / MOVE_TIME, 0, 1)
	if a >= 1 then
		return m.to
	end
	return m.from:Lerp(m.to, a)
end

-- ждём без срока: опоздай событие, армия стояла бы на месте до конца игры
task.spawn(function()
	local MoveEvent = remotes:WaitForChild("Move")
	MoveEvent.OnClientEvent:Connect(function(b)
		if typeof(b) ~= "buffer" then
			return
		end
		local now = os.clock()
		local n = buffer.len(b) // MOVE_RECORD
		for j = 0, n - 1 do
			local o = j * MOVE_RECORD
			local id = buffer.readu16(b, o)
			local x = buffer.readi16(b, o + 2) / 16
			local y = buffer.readi16(b, o + 4) / 16
			local z = buffer.readi16(b, o + 6) / 16
			local yaw = buffer.readi16(b, o + 8) / 32767 * math.pi
			local to = CFrame.new(x, y, z) * CFrame.Angles(0, yaw, 0)
			local m = motion[id]
			if m then
				m.from = motionCF(m, now)
				m.to = to
				m.t0 = now
			else
				motion[id] = { from = to, to = to, t0 = now, fresh = true }
			end
		end
	end)
end)

local RELOAD = { Archer = 0.45, Siege = 1.2 }

-- Кто из бойцов рисуется полной моделью: пересчёт 4 раза в секунду, ближайшие DETAIL_UNITS в пределах DETAIL_DISTANCE.
-- Уже показанным полной моделью даём запас 15%, чтобы боец на границе не мигал туда-сюда.
local lodTimer = 0
local lodList = {}
-- Полоса здоровья бойца (её вешает сервер на коробку бойца, BattleServer makeHealthBar)
local function healthBarOf(st)
	local bar = st.healthBar
	if not (bar and bar.Parent) then
		-- полоса может доехать с сервера позже модели: ищем, пока не найдём
		local root = st.model.PrimaryPart
		bar = root and root:FindFirstChildOfClass("BillboardGui")
		st.healthBar = bar
	end
	return bar
end

local function updateLod(dt, camPos)
	lodTimer -= dt
	if lodTimer > 0 then
		return
	end
	lodTimer = 0.25
	table.clear(lodList)
	-- Падающие с полной моделью тоже занимают место в пределе. Иначе после гибели целого ряда живые сразу
	-- встали бы на их места, и полных моделей на пару секунд стало бы больше предела (отчёт dot 267).
	local detail = DETAIL_UNITS
	for model, st in pairs(units) do
		if st.dieT and not st.far then
			detail -= 1
		end
		local root = model.PrimaryPart
		if root and st.id and st.cls and not st.dieT then
			local d = (root.Position - camPos).Magnitude
			if not st.far then
				d *= 0.85
			end
			st.lodDist = d
			table.insert(lodList, st)
		end
	end
	table.sort(lodList, function(a, b)
		return a.lodDist < b.lodDist
	end)
	local bars = 0
	for i, st in ipairs(lodList) do
		setFar(st, i > detail or st.lodDist > DETAIL_DISTANCE)
		-- полоса здоровья: только у ближайших раненых
		local bar = healthBarOf(st)
		if bar then
			local back = bar:FindFirstChildOfClass("Frame")
			local fill = back and back:FindFirstChildOfClass("Frame")
			local wounded = fill ~= nil and fill.Size.X.Scale < 0.999
			st.barShown = wounded and bars < HEALTH_BARS and st.lodDist <= HEALTH_BAR_DISTANCE
			if st.barShown then
				bars += 1
			end
			if bar.Enabled ~= st.barShown then
				bar.Enabled = st.barShown
			end
		end
	end
	-- падающим и ещё не опознанным бойцам полоса не нужна
	for _, st in pairs(units) do
		if st.lodDist == nil or st.dieT or not st.id then
			local bar = healthBarOf(st)
			if bar and bar.Enabled then
				bar.Enabled = false
			end
		end
	end
end

local moveParts, moveCFs = {}, {}

local function updateUnits(dt, now)
	local cam = workspace.CurrentCamera
	local camPos = cam and cam.CFrame.Position or Vector3.zero
	updateLod(dt, camPos)
	table.clear(moveParts)
	table.clear(moveCFs)
	for model, st in pairs(units) do
		local root = model.PrimaryPart
		local cls = st.cls or model:GetAttribute("Cls")
		st.cls = cls
		if not st.id then
			st.id = model:GetAttribute("UnitId")
		end
		if root and cls then
			if st.dirty then
				collectJoints(st)
			end
			-- место бойца: из пачек сервера (если они есть), иначе там, где модель стоит
			local cf = nil
			local moved = false
			local m = st.id and motion[st.id]
			if m then
				cf = motionCF(m, now)
				-- стоящего бойца не двигаем каждый кадр: только пока он в пути и один раз, когда дошёл
				if st.placedCF ~= cf then
					moved = true
					st.placedCF = (now - m.t0 >= MOVE_TIME) and cf or nil
					table.insert(moveParts, root)
					table.insert(moveCFs, cf)
				end
				-- боец отлетает от удара и возвращается: только на экране, на сервере он стоит где стоял
				local bend = not st.far and Punch.bend(model, cf, root.Size.Y / 2, now)
				st.bend = bend or nil
				if bend or st.bent then
					st.bent = bend ~= nil and bend ~= false
					if not moved then
						table.insert(moveParts, root)
						table.insert(moveCFs, cf)
					end
					if bend then
						moveCFs[#moveCFs] = cf * bend
					end
				end
			else
				cf = root.CFrame
			end
			-- дальний боец: фигурка идёт за ним, при гибели заваливается и тает
			if st.far and st.proxy and (moved or st.dieT or not st.proxyPlaced) then
				st.proxyPlaced = true
				local base = cf
				local fade = 0
				if st.dieT then
					local k = math.clamp((now - st.dieT) / Animator.DeathTime, 0, 1)
					local h = root.Size.Y / 2
					base = cf * CFrame.new(0, -h, 0) * CFrame.Angles(-k * math.pi / 2, 0, 0) * CFrame.new(0, h, 0)
					fade = k * k
				end
				for _, e in ipairs(st.proxy) do
					table.insert(moveParts, e.part)
					table.insert(moveCFs, base * e.offset)
					if fade > 0 then
						e.part.Transparency = fade
					end
				end
			end
			local pos = cf.Position
			local last = st.lastPos or pos
			st.lastPos = pos
			local v = Vector3.new(pos.X - last.X, 0, pos.Z - last.Z).Magnitude / math.max(dt, 1 / 240)
			st.speed += (math.min(v, 40) - st.speed) * math.min(1, dt * 10)
			local dying = st.dieT ~= nil
			local dist = (pos - camPos).Magnitude
			-- полную модель анимируем на любом расстоянии: их число ограничено DETAIL_UNITS, а застывший всадник
			-- вдали заметен. Дальше DETAIL_DISTANCE боец становится фигуркой, и поза ему уже не нужна.
			if not st.far then
				local move = dying and 0 or math.clamp(st.speed / 2.5, 0, 1)
				local before = st.phase
				st.phase += st.speed * dt * (Animator.Stride[cls] or 1) / (st.size or 1) -- длинные ноги шагают реже
				if st.look == 3 and move > 0.5 and dist < DETAIL_DISTANCE and math.floor(st.phase / math.pi) > math.floor(before / math.pi) then
					stepDust(pos - Vector3.new(0, root.Size.Y / 2 - 0.3, 0)) -- под ногами гиганта на каждом шаге поднимается пыль
				end
				local a = st.args
				a.cls, a.phase, a.move, a.now, a.seed, a.kind = cls, st.phase, move, now, st.seed, st.kind
				a.atk = st.atkT and (now - st.atkT) or nil
				a.hit = st.hitT and (now - st.hitT) or nil
				a.die = st.dieT and (now - st.dieT) or nil
				a.dieKind = st.dieKind
				a.cheer = st.cheerT and (now - st.cheerT) or nil
				if a.cheer and st.cheerUntil and now > st.cheerUntil then
					a.cheer = nil
				end
				a.defeat = st.defeatT and (now - st.defeatT) or nil
				-- подготовка к следующему удару: за DrawTime до конца перезарядки (сервер бьёт ровно по ней)
				local drawTime = Animator.DrawTime[cls] or 0
				local draw = 0
				if drawTime > 0 and st.atkT and not dying then
					local cd = Config.Classes[cls] and Config.Classes[cls].cooldown or 1
					local since = now - st.atkT
					if since < cd then
						draw = math.clamp((since - (cd - drawTime)) / drawTime, 0, 1)
					else
						draw = math.clamp(1 - (since - cd) / 0.5, 0, 1) -- выстрела не было: опускает оружие
					end
				end
				a.draw = draw
				st.draw = draw
				-- бой рядом (свой удар или попадание за последние секунды): бойцы двигаются, а не стоят столбом
				local fight = math.max(st.atkT or -99, st.hitT or -99)
				a.combat = math.clamp(1 - (now - fight - 2) / 1.5, 0, 1)
				-- на мосту настил только у оси линии: кружить и отскакивать вбок можно лишь до края настила,
				-- иначе боец на экране повиснет над рекой (мосты линий идут вдоль X, вбок — это Z)
				a.sideMax = nil
				if a.combat > 0 then
					local laneD, lane = Geo.laneDist(pos.X, pos.Z)
					if laneD < Map.RoadWidth and math.abs(pos.X - Geo.riverX(Map.LaneOffset[lane])) < Map.RiverHalf + 16 then
						a.sideMax = math.max(0, BRIDGE_SIDE - laneD)
						-- поперечная ось моста (мировой Z) в осях юнита: зажим идёт по ней, как бы боец ни был повёрнут
						local rp = st.model.PrimaryPart
						a.sideAxis = rp and rp.CFrame:VectorToObjectSpace(Vector3.zAxis) or nil
					end
				end
				a.drawHeld = st.drawHeld
				local pose = Animator.pose(a, st.pose)
				-- сначала кости: от спины зависят место туши и наклон флага, иначе флаг отстаёт на кадр
				-- руки и ноги со скелетом: вблизи каждый кадр, подальше через кадр, ещё дальше раз в 4 кадра
				-- (грубее, но боец не застывает; совсем дальние — уже фигурки без костей)
				if st.bones then
					st.boneTick = (st.boneTick or 0) + 1
					local every = (dying or dist < BONE_HALF_RATE) and 1 or (dist < BONE_DISTANCE and 2 or 4)
					if st.boneTick % every == 0 then
						a.atkN = st.atkN
						a.atkTime = Animator.AttackTime[cls]
						a.mourn = st.mournT and (now - st.mournT) or nil
						a.mournYaw = st.mournYaw
						if st.boneTick % 15 == 1 then
							st.wounded = woundOf(st)
						end
						a.wounded = st.wounded or 0
						local skel = Skeleton.pose(a, st.skel)
						applyBones(st, skel)
						if st.ground then
							Grounding.bend(st.ground, skel)
						end
						st.bonesPosed = true
					end
				elseif st.bonesPosed then
					applyBones(st, {})
					if st.ground then
						Grounding.bend(st.ground, {})
					end
					st.bonesPosed = false
				end
				if st.ground and pose.Body then
					-- зверь или всадник откинулся, прыгнул или упал: лапы и туша остаются над землёй, флаг держится у спины
					pose.Body = Grounding.fix(st.ground, pose.Body, st.bend, root.Size.Y / 2,
						a.die and math.clamp(a.die / Animator.DeathTime, 0, 1) or nil)
					local flag = st.joints.Flag and baseC0[st.joints.Flag[1]]
					pose.Flag = flag and Grounding.flag(st.ground, flag) or nil
				end
				applyPose(st, pose)
				st.posed = true
				-- призрак при гибели тает
				local ghost = 0
				if dying and not st.popped and st.kind == "Midnight_Archer" then
					local k = math.clamp(a.die / Animator.DeathTime, 0, 1)
					ghost = k
					for _, p in ipairs(st.model:GetDescendants()) do
						if p:IsA("BasePart") then
							p.LocalTransparencyModifier = k
						end
					end
				end
				-- стрела на тетиве и ядро в ковше пропадают на время перезарядки
				if RELOAD[cls] and not st.popped then
					setAmmoHidden(st, a.atk ~= nil and a.atk < RELOAD[cls])
				end
				if not st.popped then
					clearView(st, camPos, pos, dt, ghost)
				end
			else
				-- фигурка бывает и вблизи: на лёгкой графике места подробных моделей занимают падающие
				clearView(st, camPos, pos, dt, 0)
			end
			if st.far and st.posed then
				-- далеко от камеры: возвращаем позу покоя и больше не трогаем
				applyPose(st, {})
				st.posed = false
				if st.bonesPosed then
					applyBones(st, {})
					st.bonesPosed = false
				end
			end
		end
	end
	if #moveParts > 0 then
		workspace:BulkMoveTo(moveParts, moveCFs, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

------------------------------------------------------------------
-- Снаряды
------------------------------------------------------------------
-- Снаряд с хвостом-следом: светящийся шар (ци, призрачный огонёк) или пуля
local function glowBall(pos, size, color, trailColor, life)
	local part = fxPart(Vector3.new(size, size, size), pos, color, Enum.Material.Neon, Enum.PartType.Ball)
	part.Transparency = 0.1
	local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
	a0.Position = Vector3.new(0, size * 0.4, 0)
	a1.Position = Vector3.new(0, -size * 0.4, 0)
	a0.Parent, a1.Parent = part, part
	local trail = Instance.new("Trail")
	trail.Attachment0, trail.Attachment1 = a0, a1
	trail.Lifetime = life or 0.25
	trail.LightEmission = 1
	trail.Color = ColorSequence.new(trailColor or color)
	trail.Transparency = NumberSequence.new(0.2, 1)
	trail.Parent = part
	return part
end

-- Вспышка: светящийся шар, который за миг раздувается и тает
local function flash(pos, size, color, life)
	return mote({
		size = Vector3.new(size, size, size),
		pos = pos,
		color = color,
		material = Enum.Material.Neon,
		shape = Enum.PartType.Ball,
		life = life or 0.15,
		grow = 2.4,
		alpha = 0.2,
	})
end

-- Звуковая волна колокола грома: кольца одно за другим летят к цели и растут, у цели — волна по земле
local function soundWaves(p1, p2, target)
	local dir = p2 - p1
	if dir.Magnitude < 0.5 then
		return
	end
	local face = CFrame.lookAt(p1, p2) * CFrame.Angles(0, math.rad(90), 0) -- ось цилиндра вдоль полёта
	local gold, jade = Color3.fromRGB(255, 226, 140), Color3.fromRGB(120, 255, 200)
	for i = 0, 4 do
		later(i * 0.06, function()
			local p = mote({
				size = Vector3.new(0.3, 2, 2),
				pos = p1,
				color = (i % 2 == 0) and gold or jade,
				material = Enum.Material.Neon,
				shape = Enum.PartType.Cylinder,
				vel = dir.Unit * dir.Magnitude / 0.3,
				life = 0.3,
				alpha = 0.3,
			})
			if p then
				p.CFrame = face.Rotation + p1
				motes[#motes].ringTo = 7 + i * 0.6
			end
		end)
	end
	if target then
		incoming[target] = math.max(incoming[target] or 0, os.clock() + 0.3)
	end
	later(0.3, function()
		ring(p2 - Vector3.new(0, 1.5, 0), 9, jade, 0.55)
		ring(p2 - Vector3.new(0, 1.5, 0), 5, gold, 0.4)
		dust(p2 - Vector3.new(0, 1.5, 0), 3, 2, nil, 2, 0.8)
		local st = target and units[target]
		if st then
			st.hitT = os.clock()
			st.lastHitBy = "heavy"
		end
	end)
	playSound("Gate", p1, 0.9, 1.6, 0.15)
	playSound("Impact", p2, 0.6, 0.6, 0.15)
end

-- Молния катушки: ломаная из светящихся отрезков, трижды перескакивает, у цели искры
local function lightning(p1, p2, target)
	-- восемь отрезков создаются один раз и при каждом перескоке только переставляются
	if #motes + 8 > MAX_FX then
		return
	end
	local bolt = {}
	local n = 8
	for i = 1, n do
		local part = fxPart(Vector3.new(0.28, 0.28, 1), p1, Color3.fromRGB(190, 140, 255), Enum.Material.Neon)
		part.Transparency = 0.05
		bolt[i] = part
	end
	local function draw()
		local prev = p1
		for i = 1, n do
			local t = i / n
			local nextP = p1:Lerp(p2, t)
			if i < n then
				nextP += Vector3.new(rng:NextNumber(-1.4, 1.4), rng:NextNumber(-1, 1.6), rng:NextNumber(-1.4, 1.4)) * math.sin(t * math.pi)
			end
			local part = bolt[i]
			if part.Parent then
				part.Size = Vector3.new(0.28, 0.28, math.max((nextP - prev).Magnitude, 0.05))
				part.CFrame = CFrame.lookAt((prev + nextP) / 2, nextP)
			end
			prev = nextP
		end
	end
	draw()
	local glow = flash(p2, 1.2, Color3.fromRGB(200, 170, 255), 0.25)
	if glow then
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(170, 140, 255)
		light.Range = 18
		light.Brightness = 3
		light.Parent = glow
	end
	later(0.07, draw)
	later(0.14, draw)
	task.delay(0.24, function() -- убирается всегда, даже если бой уже кончился
		for _, part in ipairs(bolt) do
			part:Destroy()
		end
	end)
	sparks(p2, 7, Color3.fromRGB(180, 160, 255))
	flash(p1, 1.6, Color3.fromRGB(150, 255, 170), 0.2)
	local st = target and units[target]
	if st then
		st.hitT = os.clock()
		st.lastHitBy = "shot"
	end
	playSound("Impact", p2, 0.7, 1.8, 0.1)
end

-- Выстрел. kind — модель стрелка («Раса_Класс»): у каждой расы свой снаряд.
local function launch(e, kind)
	local p1, p2 = e.from, e.to
	if kind == "Temple_Siege" then
		soundWaves(p1 + Vector3.new(0, 1.5, 0), p2, e.target)
		return
	elseif kind == "Midnight_Siege" then
		lightning(p1 + Vector3.new(0, 3, 0), p2, e.target)
		return
	end
	if kind == "Pirates_Siege" then
		-- пушка: вспышка и густой дым у жерла
		local dir = (p2 - p1).Unit
		flash(p1 + dir * 3, 2.2, Color3.fromRGB(255, 200, 110), 0.14)
		dust(p1 + dir * 3.5, 5, 1.2, Color3.fromRGB(205, 205, 200), 2.6, 1.3)
		addShake(p1, 0.25, 70)
	elseif kind == "Kingdom_Siege" then
		p1 += Vector3.new(0, 3, 0) -- камень срывается с верха рычага
	end
	local dist = (p2 - p1).Magnitude
	local part
	local speed = nil
	if kind == "Pirates_Archer" then
		-- мушкет: вспышка и клуб дыма у ствола, пуля летит почти прямо и быстро
		local dir = (p2 - p1).Unit
		flash(p1 + dir * 1.8, 0.9, Color3.fromRGB(255, 214, 120), 0.1)
		dust(p1 + dir * 2, 2, 0.4, Color3.fromRGB(215, 215, 210), 1.4, 0.9)
		part = glowBall(p1, 0.3, Color3.fromRGB(60, 60, 64), Color3.fromRGB(240, 230, 200), 0.08)
		part.Material = Enum.Material.Metal
		speed = 400
	elseif kind == "Temple_Archer" then
		-- шар ци
		part = glowBall(p1, 1.0, Color3.fromRGB(110, 255, 190), Color3.fromRGB(80, 230, 170), 0.3)
		speed = 120
	elseif kind == "Midnight_Archer" then
		-- крик баньши: призрачный огонёк и кольцо крика у рта
		part = glowBall(p1, 0.9, Color3.fromRGB(170, 255, 210), Color3.fromRGB(120, 220, 190), 0.35)
		ring(p1, 2.5, Color3.fromRGB(170, 255, 220), 0.3)
		speed = 110
	end
	if part then
		table.insert(shots, {
			part = part,
			p1 = p1,
			p2 = p2,
			t = 0,
			dur = math.clamp(dist / speed, 0.06, 0.3),
			arc = kind == "Pirates_Archer" and 0 or dist * 0.03,
			heavy = false,
			target = e.target,
			glow = kind,
		})
		return
	end
	dist = (p2 - p1).Magnitude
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

-- Удар бойца, башни или снаряда дошёл до цели. from — откуда били
local function punch(st, pos, from, power, colors)
	if st.far or st.dieT then
		return -- фигурке вдали эти эффекты ни к чему
	end
	Punch.hit(st.model, pos, { dir = pos - from, power = power, colors = colors, army = true, stiff = (st.cls == "Siege" or st.look == 3) and 0.3 or 1 })
end

local function shotPoint(s, u)
	return s.p1:Lerp(s.p2, u) + Vector3.new(0, s.arc * 4 * u * (1 - u), 0)
end

local function land(s, now)
	local st = s.target and units[s.target]
	if st then
		st.hitT = now
		st.lastHitBy = s.heavy and "heavy" or "shot"
		punch(st, s.p2, s.p1, s.heavy and 1.6 or 0.7)
	end
	if s.glow == "Temple_Archer" or s.glow == "Midnight_Archer" then
		local c = s.glow == "Temple_Archer" and Color3.fromRGB(120, 255, 200) or Color3.fromRGB(170, 255, 220)
		flash(s.p2, 1.2, c, 0.18)
		sparks(s.p2, 3, c)
	elseif s.heavy then
		dust(s.p2, 4, 1.5, nil, 2.0, 0.8)
		chunks(s.p2 - Vector3.new(0, 1.5, 0), 5, 1, 1.5, 16, STONE, 0.3, 0.7)
		playSound("Impact", s.p2, 0.9, 0.8, 0.1)
	elseif not st then
		sparks(s.p2, 2) -- стрела в стену или ворота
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
	local st = e.unit and units[e.unit]
	if st then
		st.drawHeld = st.draw or 0
		st.atkT = now
		st.atkN += 1
	end
	local kind = st and st.kind
	launch(e, kind)
	if kind == "Temple_Siege" or kind == "Midnight_Siege" then
		return -- свой звук у волны и молнии
	elseif kind == "Pirates_Archer" then
		playSound("Impact", e.from, 0.5, 2.2, 0.06) -- хлопок выстрела
	elseif kind == "Temple_Archer" or kind == "Midnight_Archer" then
		playSound("Bow", e.from, 0.5, 0.6, 0.06)
	elseif e.heavy and e.src == "tower" then
		return -- выстрел башни озвучивает Audio (TowerShot): один звук на выстрел
	elseif e.heavy then
		playSound("Catapult", e.from, 0.7, 0.7, 0.12) -- осадная машина или балконная пушка
	else
		playSound("Bow", e.from, 0.6, 1.1, 0.06)
	end
end

function handlers.hit(e, now)
	local st = e.unit and units[e.unit]
	if st then
		st.drawHeld = st.draw or 0
		st.atkT = now
		st.atkN += 1
	end
	local pos = e.pos
	if typeof(pos) ~= "Vector3" then
		return
	end
	-- удар доходит до цели в середине выпада
	local cavalry = e.cls == "Cavalry"
	later(cavalry and 0.2 or 0.18, function()
		local target = e.target and units[e.target]
		if target then
			target.hitT = os.clock()
			target.lastHitBy = cavalry and "heavy" or "melee"
		end
		local proot = st and st.model.PrimaryPart
		if target and proot then
			punch(target, pos, proot.Position, cavalry and 1.4 or 0.8)
		else
			sparks(pos + Vector3.new(rng:NextNumber(-0.6, 0.6), rng:NextNumber(0, 1.2), rng:NextNumber(-0.6, 0.6)), 3)
		end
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
	if incoming[e.unit] then
		wait = math.max(wait, incoming[e.unit] - now)
		incoming[e.unit] = nil
	end
	-- бойца добил герой: ждём заряд посоха, показываем белую вспышку, потом боец лопается (ролик ilias)
	local popped = Punch.byHero(st.model) and not st.far and e.cls ~= "Siege"
	if popped then
		wait = math.max(wait, Punch.timeLeft(st.model, now) + 0.1)
	end
	if wait > 0.03 and not e.delayed then
		e.delayed = true
		later(wait, function()
			handlers.die(e, os.clock())
		end)
		return
	end
	st.dieT = now
	st.dieKind = st.lastHitBy or "melee"
	local root = st.model.PrimaryPart
	if popped and root then
		st.popped = true
		local team = TEAM[st.side] or HORSE
		Punch.pop(st.model, root.Position, root.Size.Y / 2, { team, SKIN, team:Lerp(Color3.new(1, 1, 1), 0.3) })
	end
	if root then
		-- соседи по отряду оглядываются на павшего
		for _, o in pairs(units) do
			local oroot = o.model.PrimaryPart
			if o ~= st and not o.dieT and oroot and o.side == st.side then
				local rel = oroot.CFrame:PointToObjectSpace(root.Position)
				local d = rel.Magnitude
				if d < 14 and d > 0.5 and (not o.mournT or now - o.mournT > 3) then
					o.mournT = now + rng:NextNumber(0, 0.25)
					o.mournYaw = math.atan2(-rel.X, -rel.Z)
				end
			end
		end
		if st.kind and string.sub(st.kind, 1, 6) == "Temple" and e.cls ~= "Siege" then
			-- механизм ломается: искры из корпуса
			sparks(root.Position + Vector3.new(0, 1, 0), 6, Color3.fromRGB(120, 255, 210))
		end
		local ground = root.Position - Vector3.new(0, root.Size.Y / 2, 0)
		later(popped and 0.3 or Animator.DeathTime * 0.8, function()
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
		later(wave * 0.22, function()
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
	-- звук ворот (цепь) играет скрипт Audio, здесь только тряска и пыль
	addShake(pos, 0.3, 110)
	-- пока створка идёт вверх, из-под неё сыплется пыль и мелкий щебень
	local steps = math.floor(duration / 0.35)
	for i = 0, steps do
		later(i * 0.35, function()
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
	-- звук: залп Цитадели играет Audio (Volley), у пушки — только выстрел и попадание ядра; обвала здесь нет
	addShake(e.pos, 0.5, 140)
end

-- Конец боя или линия очищена: победители радуются, проигравшие сникают.
-- lane = номер линии (только её бойцы, коротко), иначе весь матч.
function handlers.cheer(e, now)
	for _, st in pairs(units) do
		if not st.dieT and st.side then
			if e.lane == nil or st.lane == e.lane then
				if st.side == e.side then
					st.cheerT = now + rng:NextNumber(0, 0.3)
					st.cheerUntil = e.lane and (now + 2.2) or nil
				elseif e.lane == nil then
					st.defeatT = now
				end
			end
		end
	end
end

LiteMode.Changed:Connect(function()
	readGraphics()
	lodTimer = 0 -- сразу пересчитать, кто рисуется полной моделью
end)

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

-- Конец боя (победу и поражение озвучивает Audio)
local lastPhase = nil
StateEvent.OnClientEvent:Connect(function(s)
	if type(s) ~= "table" then
		return
	end
	if s.phase ~= lastPhase then
		if lastPhase == "battle" then
			fxEpoch += 1 -- бой кончился: отложенные эффекты прошлого боя отменяются
			table.clear(incoming)
			table.clear(motion)
		end
		lastPhase = s.phase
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
