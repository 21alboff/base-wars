-- LocalScript "NecroLook" -> StarterPlayerScripts
-- Вид призванных скелетов и костяной стены Повелителя мёртвых. Сервер (Heroes/Skills) ставит в workspace.SkillFx
-- простые детали: скелет из блоков и плиту BoneWall. По ним считаются удары, здоровье и столкновения, поэтому они
-- остаются на месте, а здесь прячутся и накрываются моделями из ReplicatedStorage.WeaponModels (Necro_*).
-- Скелет шагает, замахивается мечом и вылезает из земли; звенья стены вырастают одно за другим.
-- Модели не загрузились — остаётся старый вид. Выключите скрипт — правила не изменятся.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local LiteMode = require(script.Parent:WaitForChild("LiteMode"))
local Punch = require(script.Parent:WaitForChild("HitPunch"))

-- Подробной моделью рисуем ближайших скелетов, остальных — простыми серверными блоками: в 2 на 2 их бывает 36.
-- Числа для лёгкой графики — Config.Graphics.Lite, для обычной — Config.Graphics.
local DISTANCE, DETAIL
local function readGraphics()
	DISTANCE = LiteMode.get("SkeletonDistance", 160)
	DETAIL = LiteMode.get("SkeletonDetail", 16)
end
readGraphics()
local SEGMENT = 3 -- ширина звена стены
local STRIKE = 5 -- замахивается по врагу ближе этого (сервер бьёт с 4,5)
local LOOK = 0.2 -- с, как часто скелет ищет врага рядом: обход лагеря каждый кадр дорог
local RISE = 0.35 -- столько секунд скелет вылезает из земли

local RISE_SERVANT = 0.9 -- скелет могильщика вылезает из могилы дольше: игрок успевает его заметить

local folder = Instance.new("Folder")
folder.Name = "NecroLook"
folder.Parent = workspace

local function template(name)
	local shared = ReplicatedStorage:FindFirstChild("WeaponModels")
	local m = shared and shared:FindFirstChild(name)
	return m and m:FindFirstChildWhichIsA("BasePart", true) and m or nil
end

-- Копия модели: список { деталь, смещение от рамки }
local function copy(name, out, limb)
	for _, p in ipairs(template(name):GetDescendants()) do
		if p:IsA("BasePart") then
			local c = p:Clone()
			c.Anchored = true
			c.CanCollide = false
			c.CanQuery = false
			c.CanTouch = false
			c.CastShadow = false
			table.insert(out, { part = c, offset = p.CFrame, limb = limb })
		end
	end
end

local function ready(names)
	for _, n in ipairs(names) do
		if not template(n) then
			return false
		end
	end
	return true
end

------------------------------------------------------------------
-- Скелеты
------------------------------------------------------------------
-- сустав: точка относительно середины HumanoidRootPart
local LIMBS = {
	{ "Necro_Skull", "head", CFrame.new(0, 0, 0) },
	{ "Necro_Torso", "body", CFrame.new(0, 0, 0) },
	{ "Necro_Arm", "armL", CFrame.new(-0.78, 0.92, 0) },
	{ "Necro_ArmSword", "armR", CFrame.new(0.78, 0.92, 0) },
	{ "Necro_Leg", "legL", CFrame.new(-0.27, -0.86, 0) },
	{ "Necro_Leg", "legR", CFrame.new(0.27, -0.86, 0) },
}
local SKELETON = { "Necro_Skull", "Necro_Torso", "Necro_Arm", "Necro_ArmSword", "Necro_Leg" }

local skeletons = {} -- [Model] = { root, pieces, originals, born, phase, last, swingAt }

local PURPLE, COLD = Color3.fromRGB(200, 110, 255), Color3.fromRGB(130, 205, 255)
local function eyeGlow(part, offset, color)
	-- два огонька в глазницах: точки в осях черепа
	for _, x in ipairs({ -0.24, 0.24 }) do
		local a = Instance.new("Attachment")
		a.Position = offset:PointToObjectSpace(Vector3.new(x, 1.78, -0.6))
		a.Parent = part
		local pe = Instance.new("ParticleEmitter")
		pe.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		pe.Color = ColorSequence.new(color)
		pe.LightEmission = 1
		pe.LightInfluence = 0
		pe.Size = NumberSequence.new(0.42, 0.15)
		pe.Lifetime = NumberRange.new(0.35, 0.5)
		pe.Speed = NumberRange.new(0.1, 0.3)
		pe.LockedToPart = true
		pe.Rate = 5
		pe.Enabled = not LiteMode.isOn()
		pe.Parent = a
	end
end

-- servant — слуга могильщика на Арене (Server.Trials.Gravedigger, метка BoneServant): бьёт по атрибутам сервера
local function dressSkeleton(model, servant)
	local root = model:WaitForChild("HumanoidRootPart", 5)
	if not root or skeletons[model] or not model.Parent or not ready(SKELETON) then
		return
	end
	local pieces = {}
	for _, l in ipairs(LIMBS) do
		copy(l[1], pieces, l)
	end
	for _, p in ipairs(pieces) do
		p.part.CFrame = root.CFrame * p.limb[3] * p.offset
		p.part.Parent = folder
		if p.limb[2] == "head" then
			eyeGlow(p.part, p.offset, servant and COLD or PURPLE)
		end
	end
	skeletons[model] = { root = root, pieces = pieces, born = os.clock(), shown = true, phase = 0, last = root.Position, speed = 0, swingAt = 0, lookAt = 0, servant = servant }
end

local function dropSkeleton(model)
	local s = skeletons[model]
	if s then
		skeletons[model] = nil
		for _, p in ipairs(s.pieces) do
			p.part:Destroy()
		end
	end
end

-- Рядом живой враг лагеря: скелет замахивается, как бьёт сервер — раз в секунду
local function foeNear(pos)
	local creeps = workspace:FindFirstChild("Creeps")
	for _, c in ipairs(creeps and creeps:GetChildren() or {}) do
		local r = c:IsA("Model") and c.PrimaryPart
		if r and (r.Position - pos).Magnitude < STRIKE then
			return true
		end
	end
	return false
end

-- Подробная модель или серверные блоки
local function setShown(model, s, on)
	if s.popped then
		return
	end
	if s.shown ~= on then
		s.shown = on
		for _, p in ipairs(s.pieces) do
			p.part.LocalTransparencyModifier = on and 0 or 1
			for _, d in ipairs(p.part:GetDescendants()) do
				if d:IsA("ParticleEmitter") then
					d.Enabled = on and not LiteMode.isOn()
				end
			end
		end
	end
	for _, d in ipairs(model:GetChildren()) do
		if d:IsA("BasePart") then
			d.LocalTransparencyModifier = on and 1 or 0
		end
	end
end

-- Кто ближе к камере, тот подробный
local order = {}
local function choose(eye)
	table.clear(order)
	for model, s in pairs(skeletons) do
		if model.Parent and s.root.Parent then
			local d = (s.root.Position - eye).Magnitude
			table.insert(order, { model = model, s = s, d = d })
		end
	end
	table.sort(order, function(a, b)
		return a.d < b.d
	end)
	for i, o in ipairs(order) do
		setShown(o.model, o.s, i <= DETAIL and o.d < DISTANCE)
	end
end

LiteMode.Changed:Connect(function()
	readGraphics()
	for _, s in pairs(skeletons) do
		s.shown = nil -- огоньки в глазах включить или погасить заново
	end
end)

-- Удар слуги, секунда от начала взмаха: замах тянется, сколько тянется на сервере, удар приходится на его миг
local function servantSwing(model, srv)
	local windup, strike = model:GetAttribute("WindupAt"), model:GetAttribute("StrikeAt")
	if windup then
		return 0.18 * math.clamp((srv - windup) / (model:GetAttribute("WindupLen") or 0.7), 0, 0.99)
	end
	return strike and math.max(0, srv - strike) + 0.18 or 9
end

local BONES = { Color3.fromRGB(225, 220, 200), Color3.fromRGB(190, 182, 160) }
local parts, frames = {}, {}
RunService:BindToRenderStep("NecroLook", Enum.RenderPriority.Last.Value, function(dt)
	if next(skeletons) == nil then
		return
	end
	local now = os.clock()
	local cam = workspace.CurrentCamera
	local eye = cam and cam.CFrame.Position or Vector3.zero
	choose(eye)
	table.clear(parts)
	table.clear(frames)
	local srv = workspace:GetServerTimeNow()
	for model, s in pairs(skeletons) do
		local root = s.root
		if s.servant and model:GetAttribute("DieAt") and not s.popped then -- рассыпался
			s.popped = true
			for _, p in ipairs(s.pieces) do
				p.part.LocalTransparencyModifier = 1
			end
			if root.Parent then
				Punch.pop(model, root.Position, 2.4, BONES)
			end
		end
		if model.Parent and root.Parent and s.shown and not s.popped then
			local moved = root.Position - s.last
			s.last = root.Position
			local speed = Vector3.new(moved.X, 0, moved.Z).Magnitude / math.max(dt, 1e-3)
			s.speed += (math.min(speed, 24) - s.speed) * math.min(1, dt * 8)
			local run = math.clamp(s.speed / 12, 0, 1)
			s.phase += dt * (3 + s.speed * 0.55)
			if not s.servant and now - s.swingAt > 1 and now >= s.lookAt then
				s.lookAt = now + LOOK
				if foeNear(root.Position) then
					s.swingAt = now
				end
			end
			local step = math.sin(s.phase)
			-- удар: замах вверх, резко вниз, возврат за 0,5 с
			local t = s.servant and servantSwing(model, srv) or now - s.swingAt
			local swing = 0
			if t < 0.18 then
				swing = 150 * (t / 0.18)
			elseif t < 0.32 then
				swing = 150 - 120 * ((t - 0.18) / 0.14)
			elseif t < 0.55 then
				swing = 30 * (1 - (t - 0.32) / 0.23)
			end
			local up = math.clamp((now - s.born) / (s.servant and RISE_SERVANT or RISE), 0, 1)
			local base = root.CFrame * CFrame.new(0, -5 * (1 - up) * (1 - up) + math.abs(step) * 0.14 * run, 0)
				* CFrame.Angles(math.rad(-9 * run - (t < 0.55 and swing * 0.08 or 0)), math.rad(step * 5), 0)
			local pose = {
				body = CFrame.identity,
				head = CFrame.Angles(0, math.rad(math.sin(now * 2 + s.born) * 7), math.rad(step * 4)),
				armL = CFrame.Angles(math.rad(step * 42 * run + 22), 0, math.rad(-8)),
				armR = CFrame.Angles(math.rad(-step * 25 * run + 18 + swing), 0, math.rad(6)),
				legL = CFrame.Angles(math.rad(-step * 44 * run), 0, 0),
				legR = CFrame.Angles(math.rad(step * 44 * run), 0, 0),
			}
			for _, p in ipairs(s.pieces) do
				table.insert(parts, p.part)
				table.insert(frames, base * p.limb[3] * pose[p.limb[2]] * p.offset)
			end
		end
	end
	if #parts > 0 then
		workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end)

------------------------------------------------------------------
-- Костяная стена
------------------------------------------------------------------
local walls = {} -- [Part] = детали
local GROW = 0.2

local function dressWall(wall)
	if walls[wall] or not template("Necro_Wall") then
		return
	end
	local list = {}
	walls[wall] = list
	wall.LocalTransparencyModifier = 0.55 -- преграда стоит сразу: пока звенья растут, её видно плитой
	local size = wall.Size
	local count = math.max(1, math.floor(size.X / SEGMENT + 0.5))
	local width = size.X / count
	for i = 1, count do
		local turn = i % 2 == 0 and math.pi or 0 -- через одно звено разворачиваем: повтор не бросается в глаза
		local at = wall.CFrame * CFrame.new(-size.X / 2 + width * (i - 0.5), -size.Y / 2 - 0.3, 0) * CFrame.Angles(0, turn, 0)
		local pieces = {}
		copy("Necro_Wall", pieces)
		-- вырастает от середины к краям
		local delay = math.abs(i - (count + 1) / 2) * 0.03
		for _, p in ipairs(pieces) do
			p.part.CFrame = at * CFrame.new(0, -7, 0) * p.offset
			p.part.Parent = folder
			table.insert(list, p.part)
			TweenService:Create(p.part, TweenInfo.new(GROW, Enum.EasingStyle.Back, Enum.EasingDirection.Out, 0, false, delay), { CFrame = at * p.offset }):Play()
		end
	end
	task.delay(GROW + count / 2 * 0.03, function()
		if walls[wall] then
			wall.LocalTransparencyModifier = 1
		end
	end)
end

local function dropWall(wall)
	local list = walls[wall]
	if not list then
		return
	end
	walls[wall] = nil
	for _, p in ipairs(list) do
		p:Destroy() -- вместе с преградой: по картинке видно, можно ли пройти
	end
end

------------------------------------------------------------------
-- Слуги могильщика
local SERVANT = "BoneServant"
CollectionService:GetInstanceAddedSignal(SERVANT):Connect(function(model)
	dressSkeleton(model, true)
end)
CollectionService:GetInstanceRemovedSignal(SERVANT):Connect(dropSkeleton)

task.spawn(function()
	local fx = workspace:WaitForChild("SkillFx")
	local function check(obj)
		if obj.Name == "Skeleton" and obj:IsA("Model") then
			task.spawn(dressSkeleton, obj)
		elseif obj.Name == "BoneWall" and obj:IsA("BasePart") then
			dressWall(obj)
		end
	end
	fx.ChildAdded:Connect(check)
	fx.ChildRemoved:Connect(function(obj)
		dropSkeleton(obj)
		dropWall(obj)
	end)
	local function checkAll()
		for _, obj in ipairs(fx:GetChildren()) do
			check(obj)
		end
	end
	checkAll()
	-- модели доехали позже скелетов: переодеваем тех, кто уже стоит
	local shared = ReplicatedStorage:WaitForChild("WeaponModels", 120)
	local pending = false
	if shared then
		shared.DescendantAdded:Connect(function()
			if not pending then
				pending = true
				task.delay(0.5, function()
					pending = false
					checkAll()
				end)
			end
		end)
	end
end)
