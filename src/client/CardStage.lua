-- ModuleScript "CardStage" -> StarterPlayerScripts.Client
-- Сценка на карточке прокачки: настоящие модели бойцов в ViewportFrame. Кто где стоит и что делает, считает
-- Shared.CardScenes, позы — те же модули, что и в бою (Puppet). Модели кладёт сервер в ReplicatedStorage.CardModels:
-- «1_Spear» — копейщик синих, «2_Tower» — башня красных. Пока моделей нет, карточка показывает крупную иконку.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Animator = require(Shared:WaitForChild("UnitAnimator"))
local Skeleton = require(Shared:WaitForChild("UnitSkeleton"))
local Scenes = require(Shared:WaitForChild("CardScenes"))
local Puppet = require(script.Parent:WaitForChild("Puppet"))

local CardStage = {}

local FACING = { us = CFrame.Angles(0, -math.pi / 2, 0), foe = CFrame.Angles(0, math.pi / 2, 0) } -- перед модели — это -Z
local TONES = { fire = Color3.fromRGB(255, 176, 70), steel = Color3.fromRGB(190, 225, 255) }
-- Чем стреляют: стрелы у Королевства, у остальных рас светящийся шарик — { размер, цвет, светится }
CardStage.SHOTS = {
	Kingdom_Archer = { { 2, 0.16, 0.16 }, { 150, 108, 66 }, false },
	Midnight_Archer = { { 0.8, 0.8, 0.8 }, { 130, 255, 190 }, true },
	Temple_Archer = { { 0.9, 0.9, 0.9 }, { 255, 214, 110 }, true },
	Pirates_Archer = { { 0.45, 0.45, 0.45 }, { 255, 190, 90 }, true },
}
local LIMIT = { arrow = 4, ball = 2, chunk = 12, flash = 4, shield = 1 } -- столько деталей каждого вида хватает любой сцене
local HIDDEN = CFrame.new(0, -500, 0)
local STONE, WOOD = Color3.fromRGB(150, 146, 138), Color3.fromRGB(150, 108, 66)

local function part(parent, size, color, shape)
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CastShadow = true, false, false
	p.Material = Enum.Material.SmoothPlastic
	if shape then
		p.Shape = shape
	end
	p.Size, p.Color, p.CFrame = size, color, HIDDEN
	p.Parent = parent
	return p
end

local MAKE = {
	arrow = function(world)
		return part(world, Vector3.new(2, 0.16, 0.16), WOOD) -- вид ставит dressShot
	end,
	ball = function(world)
		return part(world, Vector3.new(1.3, 1.3, 1.3), Color3.fromRGB(96, 92, 90), Enum.PartType.Ball)
	end,
	chunk = function(world)
		return part(world, Vector3.new(0.6, 0.6, 0.6), STONE)
	end,
	flash = function(world)
		local p = part(world, Vector3.new(1, 1, 1), TONES.fire, Enum.PartType.Ball)
		p.Material = Enum.Material.Neon
		return p
	end,
	shield = function(world)
		return part(world, Vector3.new(0.12, 5, 5), Color3.fromRGB(110, 180, 255), Enum.PartType.Cylinder)
	end,
}

local function dressShot(p, kind)
	local look = CardStage.SHOTS[kind] or CardStage.SHOTS.Kingdom_Archer
	p.Size, p.Color = Vector3.new(table.unpack(look[1])), Color3.fromRGB(table.unpack(look[2]))
	p.Shape = look[3] and Enum.PartType.Ball or Enum.PartType.Block
	p.Material = look[3] and Enum.Material.Neon or Enum.Material.SmoothPlastic
end

-- Призрак не падает, а улетает и тает
function CardStage.ghost(kind, die)
	return kind == "Midnight_Archer" and die and math.clamp(die / Animator.DeathTime, 0, 1) or 0
end

-- Башня из деталей, если HD-модель не загрузилась
local function plainTower(world)
	local m = Instance.new("Model")
	for _, b in ipairs({ { 8, 4, 0 }, { 1.4, 5, 8 } }) do
		part(m, Vector3.new(b[2], b[1], b[2]), STONE).CFrame = CFrame.new(0, b[3] + b[1] / 2, 0)
	end
	m.WorldPivot = CFrame.new()
	m.Parent = world
	return m
end

-- props — место и слой рамки
function CardStage.new(parent, props)
	local view = Instance.new("ViewportFrame")
	view.Name = "Stage"
	view.BackgroundTransparency = 1
	view.BorderSizePixel = 0
	view.Ambient = Color3.fromRGB(150, 150, 160)
	view.LightColor = Color3.fromRGB(255, 244, 224)
	view.LightDirection = Vector3.new(0.6, -1, -0.9)
	for k, v in pairs(props) do
		view[k] = v
	end
	view.Parent = parent
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = view
	local camera = Instance.new("Camera")
	camera.Parent = view
	view.CurrentCamera = camera
	local world = Instance.new("WorldModel") -- в ней работают суставы и кости моделей
	world.Parent = view
	local floor = part(world, Vector3.new(600, 1, 600), Color3.fromRGB(104, 128, 84))
	floor.CFrame = CFrame.new(0, -0.5, 0)

	local stage = { view = view, ready = false }
	local cast, side, source, key = nil, 1, nil, nil
	local actors, pool, warned = {}, {}, false

	local function clear()
		for _, a in ipairs(actors) do
			a.model:Destroy()
		end
		actors, stage.ready = {}, false
		for _, parts in pairs(pool) do
			for _, p in ipairs(parts) do
				p.CFrame = HIDDEN -- снаряд прошлой сценки в воздухе не висит
			end
		end
	end
	stage.clear = clear -- матч кончился: модели больше не нужны; следующий stage.set соберёт сценку заново

	local function sideOf(who)
		return who == "us" and side or 3 - side
	end

	-- Набор приходит с сервера не мгновенно: сервер пишет, сколько в нём моделей (Models) и сколько всего внутри
	-- каждой (Pieces). Пока доехало не всё, копию не снимаем, иначе боец остался бы без руки до конца матча.
	-- Числа ещё нет — значит, тоже не доехало.
	local function arrived(object, attribute, count)
		local need = object:GetAttribute(attribute)
		return need ~= nil and count >= need
	end

	local function build()
		clear()
		local folder = ReplicatedStorage:FindFirstChild("CardModels")
		source = folder
		if not folder or not cast or not arrived(folder, "Models", #folder:GetChildren()) then
			return
		end
		for _, need in ipairs(Scenes.models(cast)) do
			local name = sideOf(need.side) .. "_" .. need.cls
			local template = (need.look or 1) > 1 and folder:FindFirstChild(name .. "_" .. need.look) or folder:FindFirstChild(name)
			local model = nil
			if template and arrived(template, "Pieces", #template:GetDescendants()) then
				model = template:Clone()
			elseif not template and need.cls == "Tower" then
				model = plainTower(world)
			end
			if not model then
				clear()
				return
			end
			model.Parent = world
			local a = { model = model, need = need }
			table.insert(actors, a) -- сразу в список: clear уберёт и недособранную сценку
			if need.cls ~= "Tower" and not model.PrimaryPart then
				clear()
				return
			end
			if need.cls ~= "Tower" then
				a.root = model.PrimaryPart
				a.lift = a.root.Size.Y / 2
				a.st = { model = model, root = a.root }
				a.kind = model:GetAttribute("Kind")
				a.seed = (#actors - 1) * 1.3
				a.args = {}
				a.root.CFrame = CFrame.new(0, a.lift, 0)
				Puppet.collect(a.st)
				for i, name in ipairs(Skeleton.style(a.kind).attacks) do
					if name == "bash" then
						a.bash = i - 1 -- приём щитом: им боец встречает удар
					end
				end
			end
		end
		stage.ready = true
	end

	-- option — решение из Config.Army.levels, mySide — сторона игрока, light — лёгкая графика, level — уровень армии
	function stage.set(option, mySide, light, level)
		local folder = ReplicatedStorage:FindFirstChild("CardModels")
		local want = option.name .. "|" .. mySide .. "|" .. tostring(light) .. "|" .. tostring(level)
		if want == key and source == folder and stage.ready then
			return
		end
		key, side, cast = want, mySide, Scenes.cast(option, light, level, Config.Army.looks)
		local ok, err = pcall(build) -- выбор армии важнее картинки: без сценки на карточке будет иконка
		if not ok then
			clear()
			if not warned then
				warned = true
				warn("Сценка на карточке: " .. tostring(err))
			end
		end
	end

	local function shooter(who)
		for _, a in ipairs(actors) do
			if a.need.side == who and a.need.cls == "Archer" then
				return a.kind
			end
		end
		return nil
	end

	local function placeFx(list)
		local used = {}
		for _, f in ipairs(list) do
			local n = (used[f.kind] or 0) + 1
			if n <= LIMIT[f.kind] then
				used[f.kind] = n
				pool[f.kind] = pool[f.kind] or {}
				local p = pool[f.kind][n]
				if not p then
					p = MAKE[f.kind](world)
					pool[f.kind][n] = p
				end
				p.CFrame = CFrame.new(f.x, f.y, f.z) * CFrame.Angles(0, 0, f.tilt or 0)
				if f.kind == "arrow" then
					dressShot(p, shooter(f.side))
				elseif f.kind == "flash" then
					p.Size = Vector3.new(f.size, f.size, f.size)
					p.Color, p.Transparency = TONES[f.tone], 1 - f.alpha
				elseif f.kind == "shield" then
					p.Size = Vector3.new(0.12, f.size, f.size)
					p.Transparency = 1 - f.alpha
				elseif f.kind == "chunk" then
					p.Size = Vector3.new(f.size, f.size, f.size)
				end
			end
		end
		for kind, parts in pairs(pool) do
			for i = (used[kind] or 0) + 1, #parts do
				parts[i].CFrame = HIDDEN
			end
		end
	end

	-- Кадр в секунду time
	function stage.step(time)
		if not stage.ready then
			return
		end
		local frame = Scenes.at(cast, time)
		view.ImageTransparency = 1 - frame.show
		local eye, look, fov = Scenes.camera(cast, time)
		camera.FieldOfView = fov
		camera.CFrame = CFrame.lookAt(Vector3.new(eye[1], eye[2], eye[3]), Vector3.new(look[1], look[2], look[3]))
		for i, s in ipairs(frame.actors) do
			local a = actors[i]
			local at = CFrame.new(s.x, a.lift or 0, s.z)
			if a.root then
				a.root.CFrame = at * FACING[s.side]
				local p = CardStage.args(s, a.kind, a.seed, a.bash, time, a.args)
				Puppet.pose(a.st, p)
				local fade = CardStage.ghost(a.kind, s.die)
				if fade ~= (a.fade or 0) then
					a.fade = fade
					for _, piece in ipairs(a.st.parts) do
						if piece.Name ~= "Joint" then -- оси суставов невидимы всегда
							piece.Transparency = fade
						end
					end
				end
			else
				a.model:PivotTo(at * CFrame.Angles(0, 0, -s.tilt) * FACING[s.side])
			end
		end
		placeFx(frame.fx)
	end

	function stage.destroy()
		clear()
		view:Destroy()
	end

	return stage
end

-- Состояние бойца для UnitAnimator и UnitSkeleton из строки CardScenes. bash — номер приёма щитом или nil.
function CardStage.args(s, kind, seed, bash, time, out)
	out.cls, out.kind, out.seed, out.now = s.cls, kind, seed, time
	out.move, out.phase = s.move, s.x * (Animator.Stride[s.cls] or 1)
	out.atk, out.atkN, out.hit, out.die, out.dieKind, out.draw = s.atk, s.atkN or 0, s.hit, s.die, s.dieKind, s.draw or 0
	if s.block then
		if bash then
			out.atk, out.atkN = s.block, bash
		else
			out.hit = s.block > 0.2 and s.block - 0.2 or nil -- без щита боец просто выдерживает удар
		end
	end
	return out
end

return CardStage
