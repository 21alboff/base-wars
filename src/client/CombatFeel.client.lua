-- LocalScript "CombatFeel" -> StarterPlayerScripts
-- Ощущение удара (замечания ilias после живого теста): бой должен чувствоваться телом, а не только цифрами.
--   1. Камера: при своём попадании мечом экран коротко поворачивается в сторону удара, при выстреле
--      посоха даёт отдачу (зовёт HeroCombat), при применении способности — толчок с расширением обзора.
--   2. Удар по своему герою: красная рамка по краям экрана и рывок камеры; сильный удар (рывок кабана,
--      размах тролля) роняет героя плашмя, камера кружится, над головой звёздочки, пока он оглушён.
--   3. Удары существ: край опасной зоны чётко обведён и над ней поднимаются красные искры, пока существо
--      замахивается; сам удар голема и тролля — ударная волна, пыль и дрожь земли, рёв — красные волны,
--      за разбегом кабана тянется пыль. Лужи тьмы и безопасные круги обвала обведены и дымят или искрятся,
--      летающие сферы оставляют огненный след.
--      Зрелище поверх этого (вихрь и листья в замахе, шипы, огненный тесак и смерч в ударе) — в ZoneShow.
--   4. Посох: отдача камеры. Заряд, полёт и попадание рисует SkillShow (staffCharge, staffShot, staffEmber).
--   5. Ходьба: камера слегка покачивается в такт шагам, при беге заметнее (счёт — Shared.WalkBob).
-- Только картинка у этого игрока: ничего не шлёт на сервер и правила боя не меняет.
-- Камера двигается поверх камеры Roblox и в начале следующего кадра возвращается назад, поэтому
-- повороты не копятся и не сбивают управление. Config.Graphics.CameraShake = 0 выключает движения камеры.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local GuiService = game:GetService("GuiService")

local LiteMode = require(script.Parent:WaitForChild("LiteMode"))
local Zone = require(script.Parent:WaitForChild("ZoneShow"))
local OneWindow = require(script.Parent:WaitForChild("OneWindow"))
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local WalkBob = require(Shared:WaitForChild("WalkBob"))
local Geo = require(Shared:WaitForChild("MapGeo")).new(Config)
local heroRemotes = ReplicatedStorage:WaitForChild("HeroRemotes")
local HitEvent = heroRemotes:WaitForChild("Hit")
local KnockEvent = heroRemotes:WaitForChild("Knock")

local player = Players.LocalPlayer
local rng = Random.new()
local G = Config.Graphics or {}
local SHAKE = G.CameraShake or 1
local DENSITY = math.clamp((G.MaxFxParts or 180) / 180, 0.35, 1)
local FX_DISTANCE = 260

local SPARK_TEX = "rbxasset://textures/particles/sparkles_main.dds"
local SMOKE_TEX = "rbxasset://textures/particles/smoke_main.dds"
local DANGER = Color3.fromRGB(255, 60, 40)
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90))

local function n(count)
	return math.max(1, math.floor(count * DENSITY + 0.5))
end

local function myCharacter()
	return player.Character
end

local function myRoot()
	local c = player.Character
	return c and c:FindFirstChild("HumanoidRootPart")
end

local function nearCamera(pos, reach)
	local cam = workspace.CurrentCamera
	return cam and (cam.CFrame.Position - pos).Magnitude <= (reach or FX_DISTANCE)
end

------------------------------------------------------------------
-- Мелкие детали и частицы
------------------------------------------------------------------
local fxFolder = Instance.new("Folder")
fxFolder.Name = "CombatFeel"
fxFolder.Parent = workspace

local function fxPart(shape, size, cf, color, material)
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
	p.Parent = fxFolder
	return p
end

local function emitAt(pos, props, count)
	local a = Instance.new("Attachment")
	a.WorldPosition = pos
	a.Parent = workspace.Terrain
	local pe = Instance.new("ParticleEmitter")
	pe.Rate = 0
	pe.LightInfluence = 0
	pe.Texture = SPARK_TEX
	pe.LightEmission = 1
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0) })
	pe.Lifetime = NumberRange.new(0.4, 0.65)
	pe.Speed = NumberRange.new(6, 12)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.Drag = 2
	pe.Rotation = NumberRange.new(0, 360)
	for k, v in pairs(props) do
		pe[k] = v
	end
	pe.Parent = a
	pe:Emit(n(count))
	Debris:AddItem(a, 2)
end

local function dustAt(pos, count, color)
	emitAt(pos, {
		Texture = SMOKE_TEX,
		LightEmission = 0,
		Color = ColorSequence.new(color or Color3.fromRGB(176, 160, 132)),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.6), NumberSequenceKeypoint.new(1, 4) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 1) }),
		Lifetime = NumberRange.new(0.7, 1.1),
		Speed = NumberRange.new(2, 6),
		SpreadAngle = Vector2.new(60, 60),
		EmissionDirection = Enum.NormalId.Top,
		RotSpeed = NumberRange.new(-40, 40),
	}, count)
end

local function sparksAt(pos, color, count, speed)
	emitAt(pos, {
		Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.5), color),
		Speed = NumberRange.new(speed or 8, (speed or 8) * 1.8),
		Acceleration = Vector3.new(0, -30, 0),
	}, count)
end

-- Кольцо по земле, бегущее от центра до радиуса
local function wave(center, radius, color, life, thickness)
	local p = fxPart(Enum.PartType.Cylinder, Vector3.new(thickness or 0.5, 2, 2), CFrame.new(center + Vector3.new(0, 0.4, 0)) * UPRIGHT, color)
	p.Transparency = 0.05
	TweenService:Create(p, TweenInfo.new(life or 0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(thickness or 0.5, radius * 2, radius * 2),
		Transparency = 1,
	}):Play()
	Debris:AddItem(p, (life or 0.45) + 0.05)
end

------------------------------------------------------------------
-- 1. Камера: поворот, наклон, обзор. Пружина затухает сама.
------------------------------------------------------------------
local roll, rollVel = 0, 0 -- градусы наклона горизонта
local pitch, pitchVel = 0, 0 -- градусы кивка
local fov, fovVel = 0, 0 -- прибавка к углу обзора
local spin = nil -- { untilT, power } — головокружение после падения
local rumble = { untilT = 0, power = 0 }
local applied = nil -- что добавили к камере в этом кадре, чтобы вычесть в следующем
local appliedFov = 0
local appliedTo = nil -- к какой камере: Roblox может заменить CurrentCamera между кадрами

-- Камеру не трясём: выключено в Config или у игрока в Roblox включено «Уменьшение движения» (укачивает).
-- Красная рамка, метки зон и звёздочки остаются: это предупреждения.
local function steady()
	return SHAKE <= 0 or GuiService.ReducedMotionEnabled == true
end

local function kick(r, p, f)
	if steady() then
		return
	end
	rollVel += (r or 0) * 22 * SHAKE
	pitchVel += (p or 0) * 22 * SHAKE
	fovVel += (f or 0) * 22 * SHAKE
end

local function addRumble(power, time)
	if steady() then
		return
	end
	rumble.power = math.max(rumble.untilT > os.clock() and rumble.power or 0, power * SHAKE)
	rumble.untilT = math.max(rumble.untilT, os.clock() + time)
end

local function spring(x, v, dt)
	-- жёсткость 140, затухание 16: удар возвращается примерно за 0,3 с, без долгой качки
	local a = -140 * x - 16 * v
	v += a * dt
	x += v * dt
	return x, v
end

-- Толчки камеры для движений способностей (SkillAction): Kick(наклон, кивок, обзор), Rumble(сила, секунды)
local kickEvent = Instance.new("BindableEvent")
kickEvent.Name = "Kick"
kickEvent.Event:Connect(kick)
kickEvent.Parent = fxFolder
local rumbleEvent = Instance.new("BindableEvent")
rumbleEvent.Name = "Rumble"
rumbleEvent.Event:Connect(addRumble)
rumbleEvent.Parent = fxFolder

------------------------------------------------------------------
-- 5. Покачивание при ходьбе
------------------------------------------------------------------
local bobRules = WalkBob.new(G.WalkBob)
local bob = bobRules.state()

local function shown(guiName, frameName)
	local pg = player:FindFirstChild("PlayerGui")
	local g = pg and pg:FindFirstChild(guiName)
	local f = g and g:FindFirstChild(frameName)
	return f ~= nil and g.Enabled and f.Visible
end

-- Открыто окно, которое игрок читает: лобби и замок, прокачка армии, выбор умения, меню Roblox
local function reading()
	return GuiService.MenuIsOpen or OneWindow.any() or shown("BattleUI", "ChoicePanel") or shown("SkillsModal", "Pick") or shown("SkillsModal", "Upgrade")
end

-- Сдвиг камеры от шагов в этом кадре или nil. Заставка, показ босса и облёт замка ведут камеру сами
-- (CameraType не Custom): там покачивания нет сразу, без затухания.
local function walkBob(dt, shaking)
	local cam = workspace.CurrentCamera
	local character = myCharacter()
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	local root = myRoot()
	if steady() or not cam or not hum or not root
		or cam.CameraType ~= Enum.CameraType.Custom or cam.CameraSubject ~= hum then
		bob.weight = 0
		return nil
	end
	local v = root.AssemblyLinearVelocity
	local push = hum.CameraOffset -- дрожь от обвала башни (BattleFX); подъём камеры в бою с боссом — это Y
	local side, up, tilt = bobRules.step(bob, dt, {
		-- по скорости, а не только по кнопке: герой, упёршийся в стену, не шагает
		moving = hum.Health > 0 and hum.MoveDirection.Magnitude > 0.1 and hum.FloorMaterial ~= Enum.Material.Air
			and v.X * v.X + v.Z * v.Z > 9,
		run = player:GetAttribute("Sprinting") == true,
		quiet = shaking or math.abs(push.X) + math.abs(push.Z) > 0.03 or reading(),
		zoom = (cam.CFrame.Position - cam.Focus.Position).Magnitude,
	})
	return side and CFrame.new(side, up, 0) * CFrame.Angles(0, 0, math.rad(tilt))
end

-- до камеры Roblox: убираем прошлое добавление
RunService:BindToRenderStep("CombatFeelUndo", Enum.RenderPriority.First.Value, function()
	local cam = appliedTo
	if cam and applied then
		cam.CFrame = cam.CFrame * applied:Inverse()
		cam.FieldOfView -= appliedFov
	end
	applied = nil
	appliedFov = 0
	appliedTo = nil
end)

-- после всех скриптов камеры: добавляем текущий наклон
RunService:BindToRenderStep("CombatFeelApply", Enum.RenderPriority.Last.Value, function(dt)
	-- на 6–9 кадрах в секунду пружину считаем мелкими шагами: так она затухает за то же время, что и на 60
	dt = math.min(dt, 0.25)
	if steady() then
		-- «Уменьшение движения» могли включить посреди толчка: он не доигрывает
		roll, rollVel, pitch, pitchVel, fov, fovVel = 0, 0, 0, 0, 0, 0
		spin, rumble.untilT = nil, 0
	end
	local steps = math.max(1, math.ceil(dt / 0.02))
	local frame = dt / steps
	for _ = 1, steps do
		roll, rollVel = spring(roll, rollVel, frame)
		pitch, pitchVel = spring(pitch, pitchVel, frame)
		fov, fovVel = spring(fov, fovVel, frame)
	end
	local now = os.clock()
	local r, p = roll, pitch
	if spin and now < spin.untilT then
		local left = (spin.untilT - now) / spin.length
		r += math.sin(now * 7) * spin.power * left
		p += math.cos(now * 5) * spin.power * 0.35 * left
	end
	local offset = CFrame.new()
	if now < rumble.untilT then
		local k = rumble.power * math.min(1, (rumble.untilT - now) * 3)
		offset = CFrame.new(rng:NextNumber(-1, 1) * k, rng:NextNumber(-1, 1) * k, 0)
	end
	-- пока экран трясёт от удара, шаги затихают: два движения сразу не складываются
	local shaking = now < rumble.untilT or math.abs(r) > 0.4 or math.abs(p) > 0.4
	local step = walkBob(dt, shaking)
	if not step and math.abs(r) < 0.01 and math.abs(p) < 0.01 and math.abs(fov) < 0.01 and now >= rumble.untilT then
		return
	end
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	applied = offset * CFrame.Angles(math.rad(p), 0, math.rad(r))
	if step then
		applied *= step
	end
	appliedTo = cam
	cam.CFrame = cam.CFrame * applied
	appliedFov = math.clamp(fov, -12, 12)
	cam.FieldOfView += appliedFov
end)

------------------------------------------------------------------
-- 2. Удар по своему герою: красная рамка, рывок камеры, падение
------------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "CombatFeel"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 4
gui.Parent = player:WaitForChild("PlayerGui")

-- рамка из четырёх полос с градиентом от края к центру
local edges = {}
for _, e in ipairs({
	{ UDim2.new(1, 0, 0.22, 0), UDim2.fromScale(0, 0), 90 },
	{ UDim2.new(1, 0, 0.22, 0), UDim2.fromScale(0, 0.78), -90 },
	{ UDim2.new(0.16, 0, 1, 0), UDim2.fromScale(0, 0), 0 },
	{ UDim2.new(0.16, 0, 1, 0), UDim2.fromScale(0.84, 0), 180 },
}) do
	local f = Instance.new("Frame")
	f.Size = e[1]
	f.Position = e[2]
	f.BorderSizePixel = 0
	f.BackgroundColor3 = Color3.fromRGB(200, 20, 20)
	f.BackgroundTransparency = 1
	f.Parent = gui
	local g = Instance.new("UIGradient")
	g.Rotation = e[3]
	g.Transparency = NumberSequence.new(0, 1)
	g.Parent = f
	table.insert(edges, f)
end

local function hurtFlash(strength, color)
	for _, f in ipairs(edges) do
		f.BackgroundColor3 = color or Color3.fromRGB(200, 20, 20)
		f.BackgroundTransparency = 1 - math.clamp(strength, 0.15, 0.85)
		TweenService:Create(f, TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 1 }):Play()
	end
end

-- Падение плашмя: само движение тела делает SkillAction (событие Down), здесь звёздочки, пыль и камера
local downUntil = 0

local function stars(character, seconds)
	local head = character:FindFirstChild("Head")
	if not head then
		return
	end
	local a = Instance.new("Attachment")
	a.Position = Vector3.new(0, 1.1, 0)
	a.Parent = head
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = SPARK_TEX
	pe.Color = ColorSequence.new(Color3.fromRGB(255, 236, 120))
	pe.LightEmission = 1
	pe.LightInfluence = 0
	pe.Size = NumberSequence.new(0.6, 0.2)
	pe.Lifetime = NumberRange.new(0.5, 0.7)
	pe.Speed = NumberRange.new(1, 2)
	pe.SpreadAngle = Vector2.new(180, 20)
	pe.Rate = 14
	pe.Parent = a
	Debris:AddItem(a, seconds)
end

local function knockDown(seconds, fromDir)
	local character = myCharacter()
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return
	end
	local now = os.clock()
	local first = now >= downUntil
	downUntil = math.max(downUntil, now + seconds)
	stars(character, seconds)
	spin = not steady() and { untilT = now + seconds + 0.3, length = seconds + 0.3, power = 9 * SHAKE } or nil
	kick(rng:NextNumber() < 0.5 and -6 or 6, 3, 8)
	-- на спину, если удар спереди, иначе ничком
	local root = character:FindFirstChild("HumanoidRootPart")
	local back = true
	if root and fromDir then
		back = root.CFrame.LookVector:Dot(fromDir) < 0
	end
	local action = workspace:FindFirstChild("SkillAction")
	local down = action and action:FindFirstChild("Down")
	if down then
		down:Fire(seconds, back)
	end
	if not first then
		return
	end
	-- пыль от падения
	if root then
		dustAt(root.Position - Vector3.new(0, 2.5, 0), 5)
	end
end

KnockEvent.OnClientEvent:Connect(function(data)
	if typeof(data) ~= "table" or typeof(data.velocity) ~= "Vector3" then
		return
	end
	local v = data.velocity
	local horizontal = Vector3.new(v.X, 0, v.Z)
	local stun = tonumber(data.stun) or 0
	-- сильный удар (рывок кабана, размах тролля, тяжёлый удар): падение плашмя
	if horizontal.Magnitude >= 26 or stun >= 0.9 then
		local dir = horizontal.Magnitude > 0.1 and -horizontal.Unit or nil -- откуда пришёл удар
		knockDown(math.max(stun, 0.7), dir)
	else
		-- толчок: камеру дёргает по направлению удара
		local cam = workspace.CurrentCamera
		local side = cam and cam.CFrame.RightVector:Dot(horizontal) or 0
		kick(side > 0 and -2.5 or 2.5, 1.2, 2)
	end
end)

------------------------------------------------------------------
-- Попадания: свои удары и удары по себе
------------------------------------------------------------------
local creepStrike -- раздел 3, ниже
HitEvent.OnClientEvent:Connect(function(data)
	if typeof(data) ~= "table" or typeof(data.position) ~= "Vector3" then
		return
	end
	if data.gold or data.xp or data.shards or data.note then
		return
	end
	local label = data.label or "light"
	local heavy = label == "heavy" or label == "crit" or label == "exposed"
	local character = myCharacter()
	-- свой попавший удар качает камеру сразу, не дожидаясь сервера: HeroCombat зовёт Kick и Rumble
	if character and data.attacker ~= player and data.target == character and label ~= "dodge" then
		local hum = character:FindFirstChildOfClass("Humanoid")
		local part = hum and hum.MaxHealth > 0 and (tonumber(data.amount) or 0) / hum.MaxHealth or 0.1
		if label == "block" then
			hurtFlash(0.2, Color3.fromRGB(120, 170, 255))
			kick(1.2, 0.6, 0)
		else
			hurtFlash(0.25 + part * 3 + (heavy and 0.2 or 0))
			kick(rng:NextNumber() < 0.5 and -2.2 or 2.2, 1, heavy and 3 or 1)
		end
	end
	-- удары существ по земле (slam — голем, тролль, бросок; roar — рёв): см. раздел 3
	if data.attacker == nil and (label == "slam" or label == "roar") then
		task.defer(creepStrike, label, data.position)
	end
end)

------------------------------------------------------------------
-- 3. Удары существ
------------------------------------------------------------------
-- Высота того, что игрок видит под ногами: луч по настоящему рельефу (расчётная высота отличается от него
-- до полустада, и метка тонула), на мосту и съездах — настоящий настил, у воды — её поверхность.
-- Настил съезда местами выше расчётного: его ставят по измеренному берегу (Roads). Сервер мерит так же (Ground.y).
local terrainOnly = RaycastParams.new()
terrainOnly.FilterType = Enum.RaycastFilterType.Include
terrainOnly.FilterDescendantsInstances = { workspace.Terrain }
terrainOnly.IgnoreWater = true
local roads

local function onMap(x, z)
	return math.abs(x) <= Config.Map.HalfX and math.abs(z) <= Config.Map.HalfZ
end

-- Рельеф не меняется, а углы соседних плиток и край зоны спрашивают одни и те же точки: высоту помним
local heights, known = {}, 0
local function surface(x, z)
	if not (roads and roads.Parent) then
		local world = workspace:FindFirstChild("World")
		roads = world and world:FindFirstChild("Roads")
		if roads then -- дороги построены или перестроены: прежние высоты без настила забываем
			terrainOnly.FilterDescendantsInstances = { workspace.Terrain, roads }
			table.clear(heights)
			known = 0
		end
	end
	local key = math.round(x * 20) * 100000 + math.round(z * 20)
	if heights[key] then
		return heights[key]
	end
	local walk = Geo.walkHeight(x, z)
	local hit = workspace:Raycast(Vector3.new(x, walk + 12, z), Vector3.new(0, -30, 0), terrainOnly)
	local y = walk
	if hit and hit.Position.Y > walk - 1.5 then
		y = math.min(hit.Position.Y, walk + 8)
	end
	if walk > Geo.heightAt(x, z) + 0.05 then
		y = math.max(y, walk) -- настил моста: рельеф под ним ниже
	end
	if Geo.isWet(x, z) then
		y = math.max(y, Config.Map.WaterLevel)
	end
	if hit then -- земля ещё не догрузилась: спросим в другой раз
		if known >= 3000 then
			table.clear(heights)
			known = 0
		end
		heights[key] = y
		known += 1
	end
	return y
end

-- Граница опасной зоны из отрезков по земле: видна и на 6 кадрах в секунду, пока существо замахивается
-- disc — CFrame цилиндра, его ось X смотрит вверх от земли. Урон считается по горизонтальному радиусу, поэтому
-- точки края стоят ровно на нём, а высоту каждая берёт у рельефа: наклонённый диск на склоне выглядит меньше зоны.
-- На склоне сервер растягивает опасные диски, чтобы сверху они накрывали всю зону удара (Creeps, disc).
-- Урон идёт по горизонтальному радиусу: берём его из атрибута Radius, а без него — из размера и наклона.
-- Зелёный круг сервер не растягивает.
local function strikeRadius(part, safe)
	local r = part:GetAttribute("Radius")
	if type(r) == "number" and r > 0 then
		return r
	end
	return part.Size.Y / 2 * (safe and 1 or part.CFrame.RightVector.Y)
end

-- Светлая полоска по верху красного края: кто путает красный с зелёным, видит её на любой траве, а красное по бокам
-- для него тёмное (отчёт dot 489). Только у меток удара: у луж и безопасных кругов свои знаки.
-- ilias её ещё не видел: чтобы убрать, поставьте DANGER_RIM = false.
local DANGER_RIM = true
local RIM = Color3.fromRGB(255, 238, 218)
local function dangerRim(edge, holder)
	if not DANGER_RIM then
		return
	end
	local p = fxPart(Enum.PartType.Block, Vector3.new(0.26, edge.Size.Y, edge.Size.Z), edge.CFrame * CFrame.new(0, 0.12, 0), RIM)
	p.Name = "DangerRim"
	p.Parent = holder
end

local function outlineCircle(disc, radius, holder, color, rim)
	local count = math.clamp(math.floor(radius * 1.6), 14, 36)
	local center, up = disc.Position, disc.RightVector
	local function edge(i)
		local a = i / count * math.pi * 2
		local dx, dz = math.cos(a) * radius, math.sin(a) * radius
		local plane = center.Y - (up.X * dx + up.Z * dz) / math.max(up.Y, 0.2)
		local x, z = center.X + dx, center.Z + dz
		local y = plane
		if onMap(x, z) then
			y = surface(x, z)
		end
		return Vector3.new(x, y + 0.45, z)
	end
	local parts = {}
	local from = edge(0)
	for i = 1, count do
		local to = edge(i)
		local p = fxPart(Enum.PartType.Block, Vector3.new(0.6, 0.45, (to - from).Magnitude * 1.06),
			CFrame.lookAt((from + to) / 2, to), color or DANGER)
		p.Parent = holder
		if rim then
			dangerRim(p, holder)
		end
		parts[i] = p
		from = to
	end
	return parts
end

-- Плитка по четырём углам: наклонена по ним и поднята, чтобы ни угол, ни середина не ушли под землю
-- clip(f) — от какого до какого места вправо можно красить на расстоянии f вперёд (обе меры от начала мира, по осям
-- right и forward): за этот край плитка не выходит, даже если на косом склоне она скошена
local COVER_LIFT = 0.22
local function tile(corner, right, forward, w, l, holder, color, transparency, clip)
	local p00, p10 = corner, corner + right * w
	local p01, p11 = corner + forward * l, corner + right * w + forward * l
	local mid = (p00 + p11) / 2
	local h00, h10, h01, h11 = surface(p00.X, p00.Z), surface(p10.X, p10.Z), surface(p01.X, p01.Z), surface(p11.X, p11.Z)
	local dx, dl = (h10 + h11 - h00 - h01) / 2, (h01 + h11 - h00 - h10) / 2 -- подъём плитки вправо и вперёд
	local y = (h00 + h10 + h01 + h11) / 4
	local bump = math.max(0, surface(mid.X, mid.Z) - y, math.abs(h00 + h11 - h10 - h01) / 4)
	local a, b = right * w + Vector3.new(0, dx, 0), forward * l + Vector3.new(0, dl, 0)
	local up = a:Cross(b).Unit
	if up.Y < 0 then
		up = -up
	end
	local cf = CFrame.fromMatrix(Vector3.new(mid.X, y + bump + COVER_LIFT, mid.Z), a.Unit, up)
	-- на косом склоне плитка скашивается в ромб: берём прямоугольник вокруг него, чтобы между плитками не было щелей
	local across, along = b:Dot(cf.RightVector), b:Dot(cf.LookVector)
	local reach = (a.Magnitude + math.abs(across)) / 2 + 0.02
	local from, to = -reach, reach
	if clip then
		local c = w / a.Magnitude -- стад по карте на стад вдоль плитки
		local x0, f0 = mid:Dot(right), mid:Dot(forward)
		for _, s in ipairs({ -1, 1 }) do
			local lo, hi = clip(f0 + s * l / 2)
			local shift = s * across / 2 -- угол плитки на этом конце сдвинут скосом
			from = math.max(from, (lo - x0) / c + shift)
			to = math.min(to, (hi - x0) / c + shift)
		end
		if to - from < 0.05 then
			return nil
		end
	end
	local p = fxPart(Enum.PartType.Block, Vector3.new(to - from, 0.2, math.abs(along) + 0.04), cf + cf.RightVector * ((from + to) / 2), color)
	p.Transparency = transparency
	p.Parent = holder
	return p, mid
end

-- Метка по рельефу вместо плоской детали сервера: та на склоне наполовину уходила под землю.
-- Границы те же, по которым сервер считает удар: прямоугольник или круг в горизонтальных стадах.
-- Возвращает плитки { part, at }, at — доля пути от середины метки до края: так растёт яркая заливка.
local function groundRect(cf, width, length, holder, color, transparency)
	local forward = Vector3.new(cf.LookVector.X, 0, cf.LookVector.Z).Unit
	local right = Vector3.new(-forward.Z, 0, forward.X)
	local cell = LiteMode.isOn() and 6 or 3 -- в лёгкой графике заливка крупнее, граница зоны та же
	local nx, nz = math.max(1, math.ceil(width / cell - 0.01)), math.max(1, math.ceil(length / cell - 0.01))
	local w, l = width / nx, length / nz
	local from = cf.Position - right * (width / 2) - forward * (length / 2)
	local out = {}
	local left = from:Dot(right)
	local function clip()
		return left, left + width
	end
	for i = 0, nx - 1 do
		for j = 0, nz - 1 do
			local p = tile(from + right * (i * w) + forward * (j * l), right, forward, w, l, holder, color, transparency, clip)
			if p then
				table.insert(out, { part = p, at = math.abs((j + 0.5) / nz - 0.5) * 2 })
			end
		end
	end
	return out
end

-- Середина круга из крупных плиток, край из узких полос: крупные торчали углами за границу на несколько стадов
-- (проверка сборки b6f8a7a). inner — заливка не шире круга: безопасное место не должно обещать лишнего.
local function groundDisc(center, radius, holder, color, transparency, inner)
	local lite = LiteMode.isOn()
	local rows = math.clamp(math.ceil(radius * 2 / (lite and 5 or 3)), 3, lite and 5 or 9)
	local l = radius * 2 / rows
	local thin = math.ceil(l / (lite and 1 or 0.75)) -- на сколько полос делим ряд у края
	local right, forward = Vector3.new(1, 0, 0), Vector3.new(0, 0, 1)
	local out = {}
	local limit = radius + (inner and 0.1 or 0.25) -- остаток прячется под линией края
	local function clip(f)
		local half = math.sqrt(math.max(0, limit * limit - (f - center.Z) ^ 2))
		return center.X - half, center.X + half
	end
	local function put(x, z, w, h)
		local from = center + Vector3.new(x, 0, z)
		local p = tile(from, right, forward, w, h, holder, color, transparency, clip)
		if p then
			local mx, mz = x + w / 2, z + h / 2
			table.insert(out, { part = p, at = math.min(1, math.sqrt(mx * mx + mz * mz) / radius), from = from, w = w, l = h, clip = clip })
		end
	end
	-- насколько косой склон скашивает плитку: крайнюю такую делим поперёк, иначе у края круга останется щель
	local function skew(x, z, w, h)
		local x0, z0 = center.X + x, center.Z + z
		local h00, h10 = surface(x0, z0), surface(x0 + w, z0)
		local h01, h11 = surface(x0, z0 + h), surface(x0 + w, z0 + h)
		return math.abs((h10 + h11 - h00 - h01) * (h01 + h11 - h00 - h10)) / 4 / w
	end
	-- полоса от x0 до x1 шириной h; режем по общей сетке: у соседних рядов углы совпадают, и высоту узнаём один раз
	local function strip(x0, x1, z, h)
		local cuts = { x0 }
		for k = -rows, rows do
			local x = (k + 0.5) * l
			if x > x0 + l * 0.2 and x < x1 - l * 0.2 then
				table.insert(cuts, x)
			end
		end
		table.insert(cuts, x1)
		for i = 1, #cuts - 1 do
			local x, w = cuts[i], cuts[i + 1] - cuts[i]
			local n = 1
			if h > l * 0.9 and (i == 1 or i == #cuts - 1) then
				n = math.clamp(math.ceil(skew(x, z, w, h) / 0.3), 1, thin)
			end
			for k = 0, n - 1 do
				put(x, z + k * h / n, w, h / n)
			end
		end
	end
	local function halfAt(z)
		return math.sqrt(math.max(0, radius * radius - z * z))
	end
	for j = 0, rows - 1 do
		local z = -radius + l * j
		local core = halfAt(math.max(math.abs(z), math.abs(z + l))) -- прямоугольник ряда, целиком лежащий в круге
		if core < 0.5 then
			core = 0
		else
			strip(-core, core, z, l)
		end
		local h = l / thin
		for i = 0, thin - 1 do
			local z0 = z + i * h
			local reach = math.abs(z0 + h / 2)
			if inner then
				reach = math.min(reach + h / 2, radius - h * 0.15) -- по внешнему краю; крайняя полоса короткая, но есть
			end
			local half = halfAt(reach)
			if core == 0 then
				strip(-half, half, z0, h)
			elseif half - core > 0.05 then
				strip(-half, -core, z0, h)
				strip(core, half, z0, h)
			end
		end
	end
	return out
end

-- Вырезает в красной заливке безопасный круг: от плиток, которые его задевают, остаются полосы ровно до его края.
-- Внутри круга красного быть не должно: игрок стоит там в безопасности.
local function carve(tiles, holder, center, radius)
	local right, forward = Vector3.new(1, 0, 0), Vector3.new(0, 0, 1)
	local cell = LiteMode.isOn() and 1 or 0.75
	local function halfAt(z)
		return math.sqrt(math.max(0, radius * radius - (z - center.Z) ^ 2))
	end
	for i = #tiles, 1, -1 do
		local g = tiles[i]
		local x0, x1, z0, z1 = g.from.X, g.from.X + g.w, g.from.Z, g.from.Z + g.l
		local dx, dz = center.X - math.clamp(center.X, x0, x1), center.Z - math.clamp(center.Z, z0, z1)
		-- на косом склоне плитка шире своего места: такая соседка тоже накрывает край круга
		local wider = (g.part.Size.X * math.sqrt(1 - g.part.CFrame.RightVector.Y ^ 2) - g.w) / 2
		dx = math.max(0, math.abs(dx) - math.max(0, wider))
		if dx * dx + dz * dz < radius * radius then
			table.remove(tiles, i)
			-- side: с какой стороны от круга лежит кусок (-1 слева, 1 справа, 0 выше или ниже круга), edge — где начинается круг
			local function piece(xa, xb, za, zb, side, edge)
				if xb - xa < 0.05 or zb - za < 0.05 then
					return
				end
				local function clip(f)
					local lo, hi = g.clip(f)
					if side < 0 then
						hi = math.min(hi, edge)
					elseif side > 0 then
						lo = math.max(lo, edge)
					end
					return lo, hi
				end
				local from = Vector3.new(xa, g.from.Y, za)
				local p = tile(from, right, forward, xb - xa, zb - za, holder, g.part.Color, g.part.Transparency, clip)
				if p then
					table.insert(tiles, { part = p, at = g.at, lit = g.lit, from = from, w = xb - xa, l = zb - za, clip = clip })
				end
			end
			local top, bottom = math.max(z0, center.Z - radius), math.min(z1, center.Z + radius)
			piece(x0, x1, z0, top, 0)
			piece(x0, x1, bottom, z1, 0)
			local rows = math.max(1, math.ceil((bottom - top) / cell - 0.01))
			local h = (bottom - top) / rows
			for k = 0, rows - 1 do
				local za = top + k * h
				local half = halfAt(math.clamp(center.Z, za, za + h)) -- самое широкое место круга в этой полосе
				piece(x0, math.min(x1, center.X - half), za, za + h, -1, center.X - half)
				piece(math.max(x0, center.X + half), x1, za, za + h, 1, center.X + half)
			end
			g.part:Destroy()
		end
	end
end

-- Белая галочка на безопасном круге: его узнают и те, кто плохо различает красный и зелёный (отчёт dot 345).
-- ilias её ещё не видел: чтобы убрать, поставьте SAFE_MARK = false, больше ничего менять не нужно.
local SAFE_MARK = true
local MARK_LINES = { { -0.46, 0.02, -0.14, -0.32 }, { -0.14, -0.32, 0.48, 0.4 } } -- откуда и куда, в долях радиуса
local function safeMark(center, radius, holder)
	if not SAFE_MARK then
		return
	end
	-- лежит на земле и повёрнута к камере, поэтому с любой стороны выглядит галочкой
	local cam = workspace.CurrentCamera
	local ahead = cam and cam.CFrame.LookVector or Vector3.new(0, 0, -1)
	ahead = Vector3.new(ahead.X, 0, ahead.Z)
	ahead = ahead.Magnitude > 0.05 and ahead.Unit or Vector3.new(0, 0, -1)
	local side = Vector3.new(-ahead.Z, 0, ahead.X)
	local wide = radius * 0.2
	for _, m in ipairs(MARK_LINES) do
		local a = center + (side * m[1] + ahead * m[2]) * radius
		local b = center + (side * m[3] + ahead * m[4]) * radius
		local forward = (b - a).Unit
		local right = Vector3.new(-forward.Z, 0, forward.X)
		a -= forward * (wide / 2) -- концы заходят друг на друга, угол галочки без щели
		local length = (b - a).Magnitude
		local n = math.ceil(length / 1.2) -- короткими кусками, чтобы линия шла по буграм
		for i = 0, n - 1 do
			local p = tile(a + forward * (i * length / n) - right * (wide / 2), right, forward, wide, length / n, holder,
				Color3.fromRGB(245, 255, 248), 0.05)
			p.Name = "SafeMark"
			p.CFrame += Vector3.new(0, 0.3, 0) -- поверх зелёных плиток: на буграх те подняты выше
		end
	end
end

-- Плоскую деталь сервера прячем только у себя: её размеры ещё нужны заливке
local function hideLocal(part)
	part.LocalTransparencyModifier = 1
	for _, c in ipairs(part:GetChildren()) do
		if c:IsA("BasePart") then
			c.LocalTransparencyModifier = 1
		end
	end
end

-- Горизонтальная длина полосы: деталь сервера наклонена по склону и поэтому длиннее
local function flatLength(cf, size)
	local look = cf.LookVector
	return size.Z * math.sqrt(look.X * look.X + look.Z * look.Z)
end

local function outlineRect(cf, size, holder, color)
	local forward = Vector3.new(cf.LookVector.X, 0, cf.LookVector.Z).Unit
	local right = Vector3.new(-forward.Z, 0, forward.X)
	local w, l = size.X / 2, flatLength(cf, size) / 2
	local c = cf.Position
	local hug = onMap(c.X, c.Z)
	local corners = { c - right * w - forward * l, c + right * w - forward * l, c + right * w + forward * l, c - right * w + forward * l }
	for i, from in ipairs(corners) do
		local to = corners[i % 4 + 1]
		local steps = hug and math.max(1, math.ceil((to - from).Magnitude / 3)) or 1
		local function point(k)
			local p = from:Lerp(to, k / steps)
			return Vector3.new(p.X, (hug and surface(p.X, p.Z) or c.Y) + 0.4, p.Z)
		end
		local last = point(0)
		for k = 1, steps do
			local at = point(k)
			local p = fxPart(Enum.PartType.Block, Vector3.new(0.6, 0.45, (at - last).Magnitude * 1.06), CFrame.lookAt((last + at) / 2, at), color or DANGER)
			p.Parent = holder
			dangerRim(p, holder)
			last = at
		end
	end
end

-- Описание зоны для ZoneShow: у полосы длина горизонтальная, точки на землю ставим так же, как плитки
local function zoneOf(info, cf, size)
	local flatY = info.center.Y
	return { kind = info.kind, center = info.center, radius = info.radius, puddle = info.puddle, cf = cf,
		size = size and Vector3.new(size.X, size.Y, flatLength(cf, size)),
		ground = function(p)
			return Vector3.new(p.X, onMap(p.X, p.Z) and surface(p.X, p.Z) or flatY, p.Z)
		end }
end

-- Кабан побежал: шипы вырастают за ним. Замах, который сбили, бега не даёт, и шипов тогда нет.
local DASH_SPEED = Config.Creeps and Config.Creeps.Boar and Config.Creeps.Boar.dashSpeed or 55
local function dashThorns(zone)
	if nearCamera(zone.center) then
		Zone.strike("charge", zone, zone.size.Z / DASH_SPEED)
	end
end

local greens = {} -- [деталь сервера] = радиус: безопасные круги, что лежат сейчас
local marks = {} -- метки ударов: и лежащие, и недавно исчезнувшие (t — когда). { kind, center, radius, cf, size, t }

-- Удар приходит ровно в ту точку, от которой сервер рисовал метку: у круга это середина, у размаха —
-- ноги великана у заднего края. Метка соседа рядом, даже отменённая, поэтому не подойдёт.
local function forgetMarks()
	local now = os.clock()
	for i = #marks, 1, -1 do
		local m = marks[i]
		if m.t and now - m.t > 0.5 then
			table.remove(marks, i)
		end
	end
end
local function takeMark(pos)
	forgetMarks()
	for i = #marks, 1, -1 do -- с новых: на том же месте могла остаться старая отменённая
		local m = marks[i]
		local hit
		if m.kind == "circle" then
			hit = Vector3.new(m.center.X - pos.X, 0, m.center.Z - pos.Z).Magnitude < 1
		else
			local p = m.cf:PointToObjectSpace(Vector3.new(pos.X, m.center.Y, pos.Z))
			local back = m.size.Z / 2 - p.Z
			hit = math.abs(p.X) < 1 and back > 0 and back < 2.5
		end
		if hit then
			return table.remove(marks, i)
		end
	end
	return nil
end

-- Плитки обвала (HazardTile) сервер кладёт для тех, кто далеко. Вблизи ту же зону рисуем по рельефу и с ровным
-- краем, а их прячем: они торчали из-под границы и просвечивали в безопасных кругах.
local function coversTile(m, part)
	local p = part.Position
	return m.tiles and not m.t and Vector3.new(m.center.X - p.X, 0, m.center.Z - p.Z).Magnitude <= m.radius
end
local function hideTiles(m)
	local folder = workspace:FindFirstChild("CampHazards")
	for _, c in ipairs(folder and folder:GetChildren() or {}) do
		if c.Name == "HazardTile" and coversTile(m, c) then
			hideLocal(c)
		end
	end
end

-- Круг Стива на Арене едет за героем: сервер двигает саму метку. Обводка, искры и место будущего удара едут вместе
-- с ней, иначе у ног остаётся ложная граница (отчёт dot 498). Пол Арены ровный, высоту заново не меряем.
local function follow(t, info, holder)
	task.spawn(function()
		local last = t.Position
		while t.Parent and holder.Parent do
			local d = t.Position - last
			if d.Magnitude > 0.01 then
				last = t.Position
				for _, p in ipairs(holder:GetChildren()) do
					if p:IsA("BasePart") then
						p.CFrame += d
					end
				end
				for _, i in ipairs({ info, info.zone }) do
					i.center += d
					if i.cf then
						i.cf += d
					end
				end
			end
			task.wait()
		end
	end)
end

local function onTelegraph(t)
	if t.Name ~= "Telegraph" or not t:IsA("BasePart") then
		return
	end
	task.defer(function()
		if not t.Parent then
			return
		end
		local isCircle = t.Shape == Enum.PartType.Cylinder
		local size, cf = t.Size, t.CFrame
		local center = t.Position
		local info
		if isCircle then
			info = { kind = "circle", center = center, radius = strikeRadius(t) }
			-- фиолетовая метка — будущая лужа: ударом она не кончается, с ударами существ её не путаем
			info.puddle = t.Color.B > t.Color.R
		else
			-- полоса длиннее своей ширины — разбег кабана, шире длины — размах тролля
			info = { kind = size.X < size.Z and "charge" or "sweep", center = center, cf = cf, size = size }
		end
		local zone = zoneOf(info, cf, size)
		info.zone = zone
		if not info.puddle and info.kind ~= "charge" then -- разбег ударом о землю не кончается
			forgetMarks()
			table.insert(marks, info)
		end
		local home = t.Parent
		local holder = Instance.new("Folder")
		holder.Name = "Danger"
		holder.Parent = fxFolder
		-- цвет метки задаёт сервер: красный удар, фиолетовая лужа тьмы
		local color = t.Color:Lerp(Color3.new(1, 1, 1), 0.15)
		if nearCamera(center) then
			Zone.warn(zone, function()
				return t.Parent ~= nil
			end)
			if onMap(center.X, center.Z) then
				local tiles
				if isCircle then
					tiles = groundDisc(center, info.radius, holder, t.Color, t.Transparency)
				else
					tiles = groundRect(cf, size.X, flatLength(cf, size), holder, t.Color, t.Transparency)
				end
				hideLocal(t)
				if t:GetAttribute("Warn") == "WarnCollapse" then -- у обычных ударов ничего не вырезаем: они бьют и в зелёном круге
					info.tiles, info.holder = tiles, holder
					hideTiles(info)
					for g, r in pairs(greens) do -- зелёный круг мог прийти раньше красной зоны
						carve(tiles, holder, g.Position, r)
					end
				end
				-- яркая заливка сервера растёт от середины: плитки загораются вслед за ней, к удару горят все
				task.spawn(function()
					while t.Parent and holder.Parent do
						hideLocal(t)
						local fill = t:FindFirstChild("Fill")
						if fill then
							local grown = fill.Size.Z / t.Size.Z
							for _, g in ipairs(tiles) do
								if not g.lit and g.at <= grown then
									g.lit = true
									g.part.Color = fill.Color
									g.part.Transparency = fill.Transparency
								end
							end
						end
						task.wait(0.05)
					end
				end)
			end
			if isCircle then
				outlineCircle(cf, info.radius, holder, color, not info.puddle)
			else
				outlineRect(cf, size, holder, color)
			end
			-- красные искры поднимаются над зоной, пока идёт замах
			local p = fxPart(Enum.PartType.Block, Vector3.new(isCircle and size.Y or size.X, 0.2, isCircle and size.Z or size.Z), cf, DANGER)
			if isCircle then
				p.Size = Vector3.new(0.2, size.Y * 0.9, size.Z * 0.9) -- в плоскости метки, ось X вверх
			end
			p.Transparency = 1
			p.Parent = holder
			local pe = Instance.new("ParticleEmitter")
			pe.Texture = SPARK_TEX
			pe.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.35), color)
			pe.LightEmission = 1
			pe.LightInfluence = 0
			pe.Size = NumberSequence.new(0.5, 0)
			pe.Lifetime = NumberRange.new(0.5, 0.8)
			pe.Speed = NumberRange.new(3, 6)
			pe.EmissionDirection = isCircle and Enum.NormalId.Right or Enum.NormalId.Top
			pe.SpreadAngle = Vector2.new(10, 10)
			pe.Rate = math.floor(18 * DENSITY)
			pe.Parent = p
		end
		if not onMap(center.X, center.Z) then -- в лагерях метки стоят на месте
			follow(t, info, holder)
		end
		t.AncestryChanged:Connect(function()
			if t.Parent then
				return
			end
			holder:Destroy()
			info.t = os.clock()
			if info.kind == "charge" then
				-- разбег: ищем кабана у начала полосы и ведём пыль за ним
				local look = cf.LookVector
				local start = center - look * (size.Z / 2)
				local creeps = workspace:FindFirstChild("Creeps")
				if home and home ~= creeps then
					-- Арена гладиаторов: полосы бега сервер не рисует, смотрим, побежал ли зверь на самом деле
					task.delay(0.12, function()
						for _, m in ipairs(home:GetChildren()) do
							local r = m:IsA("Model") and m:FindFirstChild("HumanoidRootPart")
							if r and (r.Position - start).Magnitude < 14 and r.AssemblyLinearVelocity:Dot(look) > 25 then
								dashThorns(zone)
								return
							end
						end
					end)
				end
				local best, bestD = nil, 6
				if creeps then
					for _, m in ipairs(creeps:GetDescendants()) do
						if m:IsA("Model") and m:GetAttribute("Creep") then
							local r = m:FindFirstChild("HumanoidRootPart") or m.PrimaryPart
							if r then
								local d = (Vector3.new(r.Position.X, start.Y, r.Position.Z) - start).Magnitude
								if d < bestD then
									best, bestD = r, d
								end
							end
						end
					end
				end
				if best and nearCamera(best.Position) then
					task.spawn(function()
						local untilT = os.clock() + 0.6
						while os.clock() < untilT and best.Parent do
							if best.AssemblyLinearVelocity.Magnitude > 15 then
								dustAt(best.Position - Vector3.new(0, 1.5, 0), 2)
							end
							task.wait(0.1)
						end
					end)
					local root = myRoot()
					if root and (root.Position - start).Magnitude < 30 then
						addRumble(0.25, 0.5)
					end
				end
			end
		end)
	end)
end

-- Полоса разбега, пока кабан бежит (сервер зовёт её DashLane): тоже по рельефу
local function onLane(t)
	if t.Name ~= "DashLane" or not t:IsA("BasePart") then
		return
	end
	task.defer(function()
		if not t.Parent or not nearCamera(t.Position) or not onMap(t.Position.X, t.Position.Z) then
			return
		end
		local holder = Instance.new("Folder")
		holder.Name = "Danger"
		holder.Parent = fxFolder
		groundRect(t.CFrame, t.Size.X, flatLength(t.CFrame, t.Size), holder, t.Color, t.Transparency)
		dashThorns(zoneOf({ kind = "charge", center = t.Position }, t.CFrame, t.Size))
		hideLocal(t)
		t.AncestryChanged:Connect(function()
			if not t.Parent then
				holder:Destroy()
			end
		end)
		Debris:AddItem(holder, 3)
	end)
end

task.spawn(function()
	local creeps = workspace:WaitForChild("Creeps")
	creeps.ChildAdded:Connect(onTelegraph)
	creeps.ChildAdded:Connect(onLane)
	for _, c in ipairs(creeps:GetChildren()) do
		onTelegraph(c) -- метки, которые появились раньше, чем скрипт начал слушать
	end
end)

-- На Арене метки лежат внутри зала
task.spawn(function()
	workspace:WaitForChild("TrialCorridors").DescendantAdded:Connect(onTelegraph)
end)

-- Лужа первые мгновения не жжёт (grace в Config.Creeps). Берём самое короткое из значений.
local GRACE = math.huge
for _, lv in pairs(Config.Creeps and Config.Creeps.levels or {}) do
	local void = lv.hazards and lv.hazards.void
	if void then
		GRACE = math.min(GRACE, void.grace or 0)
	end
end
if GRACE == math.huge then
	GRACE = 0
end

-- Опасности кэмпа (ветка режимов, workspace.CampHazards): лужи тьмы и безопасные круги обвала
-- получают чёткий край и частицы, пока лежат; летающие сферы — огненный след и искры
local function hazardCircle(part, age)
	local color = part.Color
	local safe = color.G > color.R and color.G > color.B
	local radius = strikeRadius(part, safe)
	local holder = Instance.new("Folder")
	holder.Name = "Hazard"
	holder.Parent = fxFolder
	local edgeColor = color:Lerp(Color3.new(1, 1, 1), 0.1) -- белее нельзя: Neon и так светится, зелёный край выглядел белым
	-- пока лужа не жжёт, край почти белый и дыма нет; с началом урона край темнеет и поднимается дым.
	-- Деталь дошла до нас с задержкой сети, вычитаем её: показать урон раньше можно, позже нельзя.
	local calm = safe and 0 or math.max(0, GRACE - age - player:GetNetworkPing())
	local edge = outlineCircle(part.CFrame, radius, holder, calm > 0 and color:Lerp(Color3.new(1, 1, 1), 0.8) or edgeColor)
	if onMap(part.Position.X, part.Position.Z) then
		-- плоский круг сервера на склоне уходит под землю: заливаем по рельефу, как красную зону
		groundDisc(part.Position, radius, holder, color, part.Transparency, safe)
		hideLocal(part)
		if safe then
			safeMark(part.Position, radius, holder)
			greens[part] = radius
			for _, m in ipairs(marks) do
				if m.tiles and not m.t then
					carve(m.tiles, m.holder, part.Position, radius)
				end
			end
		end
	end
	local base = fxPart(Enum.PartType.Block, Vector3.new(0.2, radius * 1.6, radius * 1.6), part.CFrame, color)
	base.Transparency = 1
	base.Parent = holder
	local pe = Instance.new("ParticleEmitter")
	pe.LightInfluence = 0
	pe.EmissionDirection = Enum.NormalId.Right -- ось X диска смотрит вверх
	pe.SpreadAngle = Vector2.new(8, 8)
	if safe then
		-- безопасный круг: светлые искры поднимаются столбом, его видно издалека
		pe.Texture = SPARK_TEX
		pe.LightEmission = 1
		pe.Color = ColorSequence.new(Color3.fromRGB(200, 255, 210), color)
		pe.Size = NumberSequence.new(0.6, 0)
		pe.Lifetime = NumberRange.new(0.8, 1.2)
		pe.Speed = NumberRange.new(5, 9)
		pe.Rate = math.floor(20 * DENSITY)
	else
		-- лужа тьмы: тёмный дым клубится над ней
		pe.Texture = SMOKE_TEX
		pe.LightEmission = 0.3
		pe.Color = ColorSequence.new(color, Color3.fromRGB(30, 10, 50))
		pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 2.6) })
		pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 1) })
		pe.Lifetime = NumberRange.new(0.8, 1.3)
		pe.Speed = NumberRange.new(1.5, 3)
		pe.RotSpeed = NumberRange.new(-30, 30)
		pe.Rate = math.floor(12 * DENSITY)
	end
	local zone = zoneOf({ kind = "circle", center = part.Position, radius = radius }, part.CFrame)
	local function alive()
		return part.Parent ~= nil
	end
	local done
	if safe then
		done = Zone.safe(zone, alive, 6)
	else
		Zone.puddle(zone, alive, calm, 8)
		done = function()
			Zone.puddleEnd(zone)
		end
	end
	pe.Enabled = calm <= 0
	pe.Parent = base
	if calm > 0 then
		task.delay(calm, function()
			pe.Enabled = true
			for _, p in ipairs(edge) do
				p.Color = edgeColor
			end
		end)
	end
	part.AncestryChanged:Connect(function()
		if not part.Parent then
			greens[part] = nil
			holder:Destroy()
			done()
		end
	end)
end

local function hazardOrb(part)
	local color = part.Color
	local s = part.Size.X
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, s * 0.35, 0)
	a0.Parent = part
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -s * 0.35, 0)
	a1.Parent = part
	local trail = Instance.new("Trail")
	trail.Attachment0, trail.Attachment1 = a0, a1
	trail.Color = ColorSequence.new(Color3.fromRGB(255, 230, 150), color)
	trail.Transparency = NumberSequence.new(0.2, 1)
	trail.Lifetime = 0.45
	trail.LightEmission = 1
	trail.FaceCamera = true
	trail.Parent = part
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = SPARK_TEX
	pe.LightEmission = 1
	pe.LightInfluence = 0
	pe.Color = ColorSequence.new(Color3.fromRGB(255, 220, 120), color)
	pe.Size = NumberSequence.new(s * 0.3, 0)
	pe.Lifetime = NumberRange.new(0.3, 0.5)
	pe.Speed = NumberRange.new(1, 3)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.Rate = math.floor(16 * DENSITY)
	pe.Parent = a0
	-- бледная сфера ещё безвредна: след и искры зажигаются, когда сервер делает её яркой и она начинает бить
	local function refresh()
		local live = part.Transparency < 0.4
		trail.Enabled = live
		pe.Enabled = live
	end
	refresh()
	part:GetPropertyChangedSignal("Transparency"):Connect(refresh)
end

local function onHazard(part)
	if not part:IsA("BasePart") then
		return
	end
	task.defer(function()
		if not part.Parent then
			return
		end
		-- сфера живёт весь бой, к ней могут подойти издалека, поэтому украшаем её на любом расстоянии
		if part.Name == "Hazard" and part.Shape == Enum.PartType.Cylinder then
			-- круг мог появиться далеко: пока он лежит, ждём, не подойдёт ли игрок
			local born = os.clock()
			while not nearCamera(part.Position) do
				task.wait(0.5)
				if not part.Parent then
					return
				end
			end
			hazardCircle(part, os.clock() - born) -- age: сколько лужа уже лежит, столько и прошло от её отсрочки
		elseif part.Name == "HazardTile" then
			for _, m in ipairs(marks) do
				if m.kind == "circle" and coversTile(m, part) then
					hideLocal(part)
				end
			end
		elseif part.Name == "Orb" then
			hazardOrb(part)
		end
	end)
end

task.spawn(function()
	-- папку сервер создаёт с первой опасностью, поэтому ждём её появления в мире
	local function bind(folder)
		for _, c in ipairs(folder:GetChildren()) do
			onHazard(c)
		end
		folder.ChildAdded:Connect(onHazard)
	end
	local existing = workspace:FindFirstChild("CampHazards")
	if existing then
		bind(existing)
	end
	workspace.ChildAdded:Connect(function(c)
		if c.Name == "CampHazards" and c:IsA("Folder") then
			bind(c)
		end
	end)
end)

-- Удар по земле или рёв: берём только что исчезнувшую метку рядом, чтобы знать размер зоны
creepStrike = function(label, pos, again)
	if not nearCamera(pos) then
		return
	end
	-- метка может ещё лежать: весть об ударе иногда приходит раньше, чем она исчезнет
	local info = takeMark(pos)
	if not info and not again then
		-- метка пришла в этот же миг и ещё не разобрана: чуть ждём, иначе размер зоны неизвестен
		task.delay(0.08, creepStrike, label, pos, true)
		return
	end
	if info then
		Zone.strike(label == "roar" and "roar" or info.kind == "sweep" and "sweep" or "slam", info.zone)
	end
	local root = myRoot()
	local dist = root and (root.Position - pos).Magnitude or math.huge
	if label == "roar" then
		local radius = info and info.radius or 14
		local ground = info and info.center or pos
		if info then -- метка не догрузилась — размер неизвестен, волну наугад не рисуем
			wave(ground, radius, DANGER, 0.5, 0.6)
			task.delay(0.15, wave, ground, radius * 0.7, Color3.fromRGB(255, 150, 90), 0.45, 0.4)
		end
		sparksAt(pos + Vector3.new(0, 2, 0), DANGER, 14, 12)
		if dist < radius * 2 then
			addRumble(0.35, 0.6)
			kick(rng:NextNumber() < 0.5 and -2 or 2, 0, 4)
		end
		return
	end
	-- удар о землю: волна до края зоны, пыль кольцом, каменная крошка
	local radius = info and (info.radius or math.max(info.size.X, info.size.Z) / 2) or 8
	local ground = info and info.center or pos
	if info and info.kind == "sweep" then
		-- размах дубиной: пыль и искры вдоль полосы перед троллем
		local look = info.cf.LookVector
		local right = info.cf.RightVector
		for i = -2, 2 do
			dustAt(info.center + right * (info.size.X / 5 * i) + look * rng:NextNumber(-1, 1), 2)
		end
		sparksAt(info.center + Vector3.new(0, 1.5, 0), Color3.fromRGB(255, 220, 170), 10, 12)
	else
		if info then -- размер зоны известен только по метке, наугад волну не рисуем
			wave(ground, radius, Color3.fromRGB(235, 220, 190), 0.4, 0.6)
			for i = 1, 8 do
				local a = i / 8 * math.pi * 2
				dustAt(ground + Vector3.new(math.cos(a) * radius * 0.7, 0.3, math.sin(a) * radius * 0.7), 1)
			end
		else
			dustAt(ground, 4)
		end
		emitAt(ground + Vector3.new(0, 0.5, 0), {
			Texture = SMOKE_TEX,
			LightEmission = 0,
			Color = ColorSequence.new(Color3.fromRGB(110, 100, 90)),
			Size = NumberSequence.new(0.5, 0.3),
			Lifetime = NumberRange.new(0.6, 0.9),
			Speed = NumberRange.new(14, 22),
			SpreadAngle = Vector2.new(50, 50),
			EmissionDirection = Enum.NormalId.Top,
			Acceleration = Vector3.new(0, -60, 0),
		}, 14)
	end
	if dist < radius * 2.5 then
		addRumble(dist < radius and 0.6 or 0.3, 0.5)
	end
end
