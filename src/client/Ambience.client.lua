-- LocalScript "Ambience" -> StarterPlayerScripts
-- Жизнь вокруг поля боя: крутятся колесо водяной мельницы и крылья ветряков, над долиной кружат птицы,
-- с деревьев летят листья. Всё это рисует клиент у себя, сервер и сеть не нагружаются.
-- На бой не влияет.

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Map = Config.Map
local A = (Config.Graphics and Config.Graphics.Ambience) or {}
if A.Enabled == false then
	return
end

local rng = Random.new(31)
local LiteMode = require(script.Parent:WaitForChild("LiteMode")) -- в лёгком режиме листья не падают

------------------------------------------------------------------
-- Вращение мельниц: модели "Spinner" с осью Hub, сервер задаёт скорость атрибутом SpinSpeed
------------------------------------------------------------------
local spinners = {} -- [model] = { base, speed, angle, parts = { [part] = offset }, links }
local SPIN_DISTANCE = A.SpinDistance or 420 -- дальше этого расстояния от камеры мельницы стоят

-- Запоминает, где каждая деталь стоит относительно оси. Детали могут доехать с сервера не сразу,
-- поэтому новые добавляются по мере появления (по своему положению на сервере, до вращения).
-- Выгруженная деталь может вернуться той же самой и уже повёрнутой, поэтому её место записано на ней.
local function addSpinnerPart(s, d)
	if d:IsA("BasePart") and d.Name ~= "Hub" and not s.parts[d] then
		local offset = d:GetAttribute("SpinOffset")
		if not offset then
			offset = s.base:ToObjectSpace(d.CFrame)
			d:SetAttribute("SpinOffset", offset)
		end
		s.parts[d] = offset
	end
end

local function dropSpinner(model)
	local s = spinners[model]
	if s then
		spinners[model] = nil
		for _, link in ipairs(s.links) do
			link:Disconnect()
		end
	end
end

local function trackSpinner(model)
	if spinners[model] or not model:IsA("Model") or model.Name ~= "Spinner" then
		return
	end
	task.spawn(function()
		local hub = model:WaitForChild("Hub", 10)
		-- пока ждали ось, модель могла выгрузиться
		if hub and hub:IsA("BasePart") and not spinners[model] and model:IsDescendantOf(workspace) then
			local s = { base = hub.CFrame, speed = model:GetAttribute("SpinSpeed") or 0.5, angle = 0, parts = {} }
			spinners[model] = s
			for _, d in ipairs(model:GetDescendants()) do
				addSpinnerPart(s, d)
			end
			s.links = {
				model.DescendantAdded:Connect(function(d)
					addSpinnerPart(s, d)
				end),
				model.DescendantRemoving:Connect(function(d)
					s.parts[d] = nil
				end),
			}
		end
	end)
end

local function watchWorld(world)
	for _, d in ipairs(world:GetDescendants()) do
		trackSpinner(d)
	end
	world.DescendantAdded:Connect(trackSpinner)
	world.DescendantRemoving:Connect(dropSpinner)
end

task.spawn(function()
	local world = workspace:WaitForChild("World", 120)
	if world then
		watchWorld(world)
	end
end)

------------------------------------------------------------------
-- Птицы: несколько стай кружат высоко над картой
------------------------------------------------------------------
local folder = Instance.new("Folder")
folder.Name = "Ambience"
folder.Parent = workspace

local function fxPart(size, color, material)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Size = size
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Parent = folder
	return p
end

local birds = {}
local FLOCKS = A.Flocks or 3
local BIRDS_PER_FLOCK = A.BirdsPerFlock or 5

for f = 1, FLOCKS do
	local center = Vector3.new(rng:NextNumber(-Map.HalfX * 0.6, Map.HalfX * 0.6), rng:NextNumber(70, 105), rng:NextNumber(-Map.HalfZ * 0.6, Map.HalfZ * 0.6))
	local radius = rng:NextNumber(40, 75)
	local speed = rng:NextNumber(0.16, 0.26) * (f % 2 == 0 and -1 or 1)
	for i = 1, BIRDS_PER_FLOCK do
		local dark = Color3.fromRGB(46, 44, 50):Lerp(Color3.fromRGB(96, 92, 90), rng:NextNumber())
		table.insert(birds, {
			body = fxPart(Vector3.new(0.5, 0.45, 1.7), dark),
			wingL = fxPart(Vector3.new(2.0, 0.12, 0.8), dark),
			wingR = fxPart(Vector3.new(2.0, 0.12, 0.8), dark),
			center = center + Vector3.new(rng:NextNumber(-8, 8), rng:NextNumber(-5, 5), rng:NextNumber(-8, 8)),
			radius = radius + rng:NextNumber(-7, 7),
			speed = speed,
			angle = (i / BIRDS_PER_FLOCK) * 0.9 + f * 2.1,
			flap = rng:NextNumber(7, 10),
			seed = rng:NextNumber(0, 6),
		})
	end
end

local function updateBirds(dt, now)
	for _, b in ipairs(birds) do
		b.angle += b.speed * dt
		local a = b.angle
		local pos = b.center + Vector3.new(math.cos(a) * b.radius, math.sin(now * 0.5 + b.seed) * 3, math.sin(a) * b.radius)
		local dir = Vector3.new(-math.sin(a), 0, math.cos(a)) * (b.speed > 0 and 1 or -1)
		local cf = CFrame.lookAt(pos, pos + dir) * CFrame.Angles(0, 0, (b.speed > 0 and -1 or 1) * 0.3) -- крен в повороте
		-- машут несколько секунд, потом планируют
		local gliding = math.sin(now * 0.4 + b.seed * 3) > 0.35
		local flap = gliding and 0.12 or math.sin(now * b.flap + b.seed) * 0.75
		b.body.CFrame = cf
		b.wingL.CFrame = cf * CFrame.new(-0.2, 0.1, 0) * CFrame.Angles(0, 0, -flap) * CFrame.new(-1.0, 0, 0)
		b.wingR.CFrame = cf * CFrame.new(0.2, 0.1, 0) * CFrame.Angles(0, 0, flap) * CFrame.new(1.0, 0, 0)
	end
end

------------------------------------------------------------------
-- Листья: кружатся и падают рядом с игроком, когда он среди деревьев
------------------------------------------------------------------
local leaves = {}
local MAX_LEAVES = A.Leaves or 14
local LEAF_COLORS = { Color3.fromRGB(196, 150, 60), Color3.fromRGB(150, 168, 70), Color3.fromRGB(190, 110, 50), Color3.fromRGB(120, 150, 64) }
local leafTimer = 0

local function updateLeaves(dt, now)
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	leafTimer -= dt
	if leafTimer <= 0 and #leaves < MAX_LEAVES then
		leafTimer = rng:NextNumber(0.4, 1.1)
		local origin = cam.CFrame.Position + cam.CFrame.LookVector * rng:NextNumber(14, 44)
		local pos = origin + Vector3.new(rng:NextNumber(-24, 24), rng:NextNumber(10, 22), rng:NextNumber(-24, 24))
		-- над водой и над двором замка листьям взяться неоткуда
		if math.abs(pos.X) < Map.WallX - 20 and math.abs(pos.X) > Map.RiverHalf + 14 then
			local p = fxPart(Vector3.new(0.5, 0.05, 0.36), LEAF_COLORS[rng:NextInteger(1, #LEAF_COLORS)], Enum.Material.Grass)
			table.insert(leaves, { part = p, pos = pos, age = 0, life = rng:NextNumber(5, 8), seed = rng:NextNumber(0, 6), drift = rng:NextNumber(1.5, 3.5) })
		end
	end
	for i = #leaves, 1, -1 do
		local l = leaves[i]
		l.age += dt
		if l.age >= l.life then
			l.part:Destroy()
			table.remove(leaves, i)
		else
			local t = l.age
			l.pos += Vector3.new(l.drift + math.sin(t * 1.7 + l.seed) * 1.6, -2.4 + math.sin(t * 3 + l.seed) * 0.8, math.cos(t * 1.3 + l.seed) * 1.6) * dt
			l.part.CFrame = CFrame.new(l.pos) * CFrame.Angles(math.sin(t * 2.2 + l.seed) * 0.9, t * 1.4, math.cos(t * 1.9 + l.seed) * 0.9)
			l.part.Transparency = math.clamp((l.age - (l.life - 1)) / 1, 0, 1)
		end
	end
end

RunService.RenderStepped:Connect(function(dt)
	local now = os.clock()
	local cam = workspace.CurrentCamera
	local camPos = cam and cam.CFrame.Position or Vector3.zero
	for _, s in pairs(spinners) do
		s.angle += s.speed * dt
		if (s.base.Position - camPos).Magnitude < SPIN_DISTANCE then
			local turn = s.base * CFrame.Angles(0, 0, s.angle)
			for part, offset in pairs(s.parts) do
				part.CFrame = turn * offset
			end
		end
	end
	updateBirds(dt, now)
	if LiteMode.get("Leaves", true) ~= false then
		updateLeaves(dt, now)
	end
end)
