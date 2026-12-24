-- ModuleScript "SkillDemo" -> StarterPlayerScripts.Client
-- Живой показ способности в окне прокачки: маленькая сценка, которая идёт по кругу, как видео (просьба ilias 24.12).
-- Это не видеофайл: во ViewportFrame стоит копия своего героя в его одежде и с оружием класса, волки, скелеты и
-- стена из игры. Так легче для телефона и показ не отстаёт от игры. Что происходит, считает Shared.SkillDemos,
-- движения тела — те же, что в бою (SkillPoses).
-- Детали копии стоят на якоре, суставы считаем сами: во ViewportFrame физики нет, а у новых аватаров вместо
-- Motor6D стоят AnimationConstraint, которые без неё не двигаются.
--
-- local demo = SkillDemo.new(рамка, свойства ViewportFrame); demo.set("mage.Q.A"); demo.step(os.clock()) каждый кадр;
-- demo.clear() — убрать актёров, когда окно закрыли.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Poses = require(Shared:WaitForChild("SkillPoses"))
local Demos = require(Shared:WaitForChild("SkillDemos")).use(Poses)
local Config = require(Shared:WaitForChild("Config"))

local SkillDemo = {}

local rgb = Color3.fromRGB
local WHITE = Color3.new(1, 1, 1)
local HIDDEN = CFrame.new(0, -500, 0)
local GLOW = "rbxassetid://89446272746723" -- мягкое пятно света (StrikeFx.TEX.glow)
local STEP, LITE_STEP = 1 / 40, 1 / 20
local WOLF_LIFT = 2.2 -- середина тела волка над землёй

local function part(world, size, color, shape, material)
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Material = material or Enum.Material.SmoothPlastic
	if shape then
		p.Shape = shape
	end
	p.Size, p.Color, p.CFrame = size, color, HIDDEN
	p.Parent = world
	return p
end

------------------------------------------------------------------
-- Герой: детали и суставы. nodes — по порядку от корня: { part, from, c0, c1, key }
------------------------------------------------------------------
local KEY = {
	LowerTorso = "root", UpperTorso = "waist", Head = "neck", RightUpperArm = "rs", RightLowerArm = "re", RightHand = "rw",
	LeftUpperArm = "ls", LeftLowerArm = "le", RightUpperLeg = "rh", RightLowerLeg = "rk", LeftUpperLeg = "lh", LeftLowerLeg = "lk",
}

-- Связь двух деталей: { деталь 0, деталь 1, C0, C1 }
local function linkOf(d)
	if d:IsA("Motor6D") or d:IsA("Weld") then
		return d.Part0, d.Part1, d.C0, d.C1
	elseif d:IsA("WeldConstraint") then
		local a, b = d.Part0, d.Part1
		if a and b then
			return a, b, a.CFrame:ToObjectSpace(b.CFrame), CFrame.identity
		end
	elseif d:IsA("AnimationConstraint") or d:IsA("RigidConstraint") then
		local a, b = d.Attachment0, d.Attachment1
		if a and b and a.Parent and b.Parent and a.Parent:IsA("BasePart") and b.Parent:IsA("BasePart") then
			return a.Parent, b.Parent, a.CFrame, b.CFrame
		end
	end
	return nil
end

-- Копия своего героя. nil — персонажа нет или тело не R15: позы сделаны для пятнадцати частей
local function copyHero(world)
	local character = Players.LocalPlayer.Character
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	if not hum or not character:FindFirstChild("HumanoidRootPart") or not character:FindFirstChild("UpperTorso") then
		return nil
	end
	local was = character.Archivable
	character.Archivable = true
	local clone = character:Clone()
	character.Archivable = was
	if not clone then
		return nil
	end
	local root = clone:FindFirstChild("HumanoidRootPart")
	-- оружие и всё, что повесила игра, не копируем: остаются тело, одежда и вещи аватара
	for _, d in ipairs(clone:GetChildren()) do
		if d:IsA("Model") or d:IsA("Folder") or d:IsA("Tool") or d:IsA("LuaSourceContainer") then
			d:Destroy()
		end
	end
	local links = {}
	for _, d in ipairs(clone:GetDescendants()) do
		local a, b, c0, c1 = linkOf(d)
		if a and b then
			links[a], links[b] = links[a] or {}, links[b] or {}
			table.insert(links[a], { b, c0, c1 })
			table.insert(links[b], { a, c1, c0 })
		end
	end
	local nodes, index = { { part = root } }, { [root] = 1 }
	local at = 1
	while nodes[at] do
		for _, l in ipairs(links[nodes[at].part] or {}) do
			if not index[l[1]] and l[1]:IsDescendantOf(clone) then
				table.insert(nodes, { part = l[1], from = at, c0 = l[2], c1 = l[3]:Inverse(), key = l[1].Parent == clone and KEY[l[1].Name] or nil })
				index[l[1]] = #nodes
			end
		end
		at += 1
	end
	if #nodes < 10 then
		clone:Destroy() -- тело ещё собирается
		return nil
	end
	for _, d in ipairs(clone:GetDescendants()) do
		if d:IsA("BasePart") then
			if index[d] then
				d.Anchored, d.CanCollide, d.CastShadow = true, false, false
			else
				d:Destroy()
			end
		elseif d:IsA("JointInstance") or d:IsA("Constraint") or d:IsA("WeldConstraint") or d:IsA("ParticleEmitter") or d:IsA("Trail")
			or d:IsA("Beam") or d:IsA("Light") or d:IsA("Sound") or d:IsA("BillboardGui") or d:IsA("Highlight") or d:IsA("LuaSourceContainer") then
			d:Destroy()
		end
	end
	root.Transparency = 1
	local own = clone:FindFirstChildOfClass("Humanoid")
	if own then
		own.RequiresNeck, own.BreakJointsOnDeath, own.EvaluateStateMachine = false, false, false
		own.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	end
	clone.Name = "Hero"
	clone.Parent = world
	return { model = clone, nodes = nodes, height = hum.HipHeight + root.Size.Y / 2, size = hum.HipHeight > 0 and math.clamp(hum.HipHeight / 2, 0.6, 1.8) or 1 }
end

-- Запасной герой из деталей: пока персонажа нет или тело старое, R6
-- деталь: имя, на чём сидит, точка на нём, точка на себе, размер
local BLOCKS = {
	{ "LowerTorso", 1, { 0, -1, 0 }, { 0, -0.2, 0 }, { 2, 0.4, 1 } },
	{ "UpperTorso", 2, { 0, 0.2, 0 }, { 0, -0.8, 0 }, { 2, 1.6, 1 } },
	{ "Head", 3, { 0, 0.8, 0 }, { 0, -0.6, 0 }, { 1.2, 1.2, 1.2 } },
	{ "RightUpperArm", 3, { 1, 0.55, 0 }, { -0.5, 0.4, 0 }, { 0.95, 1.17, 0.95 } },
	{ "RightLowerArm", 5, { 0, -0.33, 0 }, { 0, 0.26, 0 }, { 0.9, 1.05, 0.9 } },
	{ "RightHand", 6, { 0, -0.5, 0 }, { 0, 0.13, 0 }, { 0.9, 0.3, 0.9 } },
	{ "LeftUpperArm", 3, { -1, 0.55, 0 }, { 0.5, 0.4, 0 }, { 0.95, 1.17, 0.95 } },
	{ "LeftLowerArm", 8, { 0, -0.33, 0 }, { 0, 0.26, 0 }, { 0.9, 1.05, 0.9 } },
	{ "LeftHand", 9, { 0, -0.5, 0 }, { 0, 0.13, 0 }, { 0.9, 0.3, 0.9 } },
	{ "RightUpperLeg", 2, { 0.5, -0.2, 0 }, { 0, 0.42, 0 }, { 0.95, 1.22, 0.95 } },
	{ "RightLowerLeg", 11, { 0, -0.4, 0 }, { 0, 0.38, 0 }, { 0.9, 1.19, 0.9 } },
	{ "RightFoot", 12, { 0, -0.55, 0 }, { 0, 0.1, 0 }, { 0.95, 0.3, 1.1 } },
	{ "LeftUpperLeg", 2, { -0.5, -0.2, 0 }, { 0, 0.42, 0 }, { 0.95, 1.22, 0.95 } },
	{ "LeftLowerLeg", 14, { 0, -0.4, 0 }, { 0, 0.38, 0 }, { 0.9, 1.19, 0.9 } },
	{ "LeftFoot", 15, { 0, -0.55, 0 }, { 0, 0.1, 0 }, { 0.95, 0.3, 1.1 } },
}
local SKIN = rgb(234, 192, 150)
local function blockHero(world, class)
	local model = Instance.new("Model")
	model.Name = "Hero"
	model.Parent = world
	local c = Config.HeroClasses[class].color
	local cloth = rgb(c[1], c[2], c[3]):Lerp(Color3.new(0, 0, 0), 0.25)
	local root = part(model, Vector3.new(2, 2, 1), cloth)
	root.Transparency = 1
	local nodes = { { part = root } }
	for _, b in ipairs(BLOCKS) do
		local bare = b[1] == "Head" or string.find(b[1], "Hand") or string.find(b[1], "LowerArm")
		local p = part(model, Vector3.new(b[5][1], b[5][2], b[5][3]), bare and SKIN or string.find(b[1], "Leg") and cloth:Lerp(Color3.new(0, 0, 0), 0.35) or cloth)
		p.Name = b[1]
		table.insert(nodes, { part = p, from = b[2], c0 = CFrame.new(b[3][1], b[3][2], b[3][3]), c1 = CFrame.new(-b[4][1], -b[4][2], -b[4][3]), key = KEY[b[1]] })
	end
	return { model = model, nodes = nodes, height = 3.05, size = 1 }
end

local function turn(r)
	return CFrame.Angles(0, math.rad(r[2]), 0) * CFrame.Angles(math.rad(r[1]), 0, 0) * CFrame.Angles(0, 0, math.rad(r[3]))
end

------------------------------------------------------------------
-- Модели из ReplicatedStorage.WeaponModels: рамка модели — нуль, ось оружия +Y
------------------------------------------------------------------
local function template(name)
	local shared = ReplicatedStorage:FindFirstChild("WeaponModels")
	return shared and shared:FindFirstChild(name)
end
-- Копии деталей модели в out: { part, offset }. false — модели нет
local function copy(world, name, out, dress)
	local m = template(name)
	local found = false
	for _, p in ipairs(m and m:GetDescendants() or {}) do
		if p:IsA("BasePart") then
			found = true
			local c = p:Clone()
			c.Anchored, c.CanCollide, c.CastShadow = true, false, false
			if dress then
				dress(c)
			end
			c.Parent = world
			table.insert(out, { part = c, offset = p.CFrame })
		end
	end
	return found
end

local WEAPON = {
	mage = { "Weapon_Staff" },
	rogue = { "Weapon_Dagger_Guard", "Weapon_Dagger_Grip", "Weapon_Dagger_Edge", "Weapon_Dagger_Core" },
	necro = { "Weapon_Longsword_Guard", "Weapon_Longsword_Grip", "Weapon_Longsword_Edge", "Weapon_Longsword_Core" },
}
local VEIN = { rogue = rgb(90, 255, 130), necro = rgb(200, 90, 255) }
local function weaponOf(world, class)
	local out, whole = {}, true
	for _, name in ipairs(WEAPON[class]) do
		whole = copy(world, name, out, function(p)
			if string.find(name, "Edge") then
				p.Color = rgb(222, 230, 240)
			elseif string.find(name, "Core") then
				p.Color, p.Material = VEIN[class], Enum.Material.Neon
			end
		end) and whole
	end
	if not whole then
		for _, w in ipairs(out) do
			w.part:Destroy()
		end
		out = {}
		local function add(size, y, color)
			table.insert(out, { part = part(world, size, color), offset = CFrame.new(0, y, 0) })
		end
		if class == "mage" then
			add(Vector3.new(0.28, 6.4, 0.28), 1.2, rgb(104, 72, 46))
		else
			local len = class == "rogue" and 1.9 or 4.2
			add(Vector3.new(0.28, 1.1, 0.28), 0, rgb(92, 60, 36))
			add(Vector3.new(class == "rogue" and 0.9 or 1.8, 0.22, 0.34), 0.6, rgb(170, 138, 70))
			add(Vector3.new(0.4, len, 0.1), 0.7 + len / 2, rgb(222, 230, 240))
		end
	end
	if class == "mage" then
		local orb = part(world, Vector3.new(0.95, 0.95, 0.95), rgb(150, 215, 255), Enum.PartType.Ball, Enum.Material.Neon)
		table.insert(out, { part = orb, offset = CFrame.new(0, 4.4, 0) })
	end
	return out
end

-- Волк: модель из игры и поверх неё светящаяся оболочка для вспышки удара и окраски ядом или тьмой
local function wolfOf(world)
	local out, shell = {}, {}
	if copy(world, "Creep_Wolf", out) then
		copy(world, "Creep_Wolf", shell, function(p)
			p:ClearAllChildren()
			if p:IsA("MeshPart") then
				p.TextureID = ""
			end
			p.Size *= 1.03
			p.Material, p.Transparency = Enum.Material.Neon, 1
		end)
	else
		local fur = rgb(118, 114, 112)
		for _, b in ipairs({ { 1.6, 1.6, 3.4, 0, 0, 0 }, { 1.2, 1.2, 1.4, 0, 0.5, -2.1 }, { 0.6, 0.5, 0.8, 0, 0.3, -3 }, { 0.4, 0.4, 1.6, 0, 0.5, 2.3 },
			{ 0.45, 1.7, 0.45, -0.55, -1.35, -1.2 }, { 0.45, 1.7, 0.45, 0.55, -1.35, -1.2 }, { 0.45, 1.7, 0.45, -0.55, -1.35, 1.2 }, { 0.45, 1.7, 0.45, 0.55, -1.35, 1.2 },
			{ 0.3, 0.5, 0.2, -0.35, 1.3, -1.9 }, { 0.3, 0.5, 0.2, 0.35, 1.3, -1.9 } }) do
			local size, at = Vector3.new(b[1], b[2], b[3]), CFrame.new(b[4], b[5], b[6])
			table.insert(out, { part = part(world, size, fur), offset = at })
			local s = part(world, size * 1.06, WHITE, nil, Enum.Material.Neon)
			s.Transparency = 1
			table.insert(shell, { part = s, offset = at })
		end
	end
	return { parts = out, shell = shell }
end

-- Скелет: те же части и суставы, что в NecroLook
local LIMBS = {
	{ "Necro_Skull", "head", CFrame.new() },
	{ "Necro_Torso", "body", CFrame.new() },
	{ "Necro_Arm", "armL", CFrame.new(-0.78, 0.92, 0) },
	{ "Necro_ArmSword", "armR", CFrame.new(0.78, 0.92, 0) },
	{ "Necro_Leg", "legL", CFrame.new(-0.27, -0.86, 0) },
	{ "Necro_Leg", "legR", CFrame.new(0.27, -0.86, 0) },
}
local BONE = rgb(226, 218, 196)
local PLAIN_LIMB = {
	head = { { 1, 1, 1, 0, 1.6, 0 } }, body = { { 1.3, 1.6, 0.7, 0, 0.3, 0 } },
	armL = { { 0.32, 1.9, 0.32, 0, -0.9, 0 } }, armR = { { 0.32, 1.9, 0.32, 0, -0.9, 0 }, { 0.16, 0.3, 2.6, 0, -1.8, -1.4 } },
	legL = { { 0.38, 2.1, 0.38, 0, -1, 0 } }, legR = { { 0.38, 2.1, 0.38, 0, -1, 0 } },
}
local function skeletonOf(world)
	local limbs = {}
	for _, l in ipairs(LIMBS) do
		local out = {}
		if not copy(world, l[1], out) then
			for _, b in ipairs(PLAIN_LIMB[l[2]]) do
				table.insert(out, { part = part(world, Vector3.new(b[1], b[2], b[3]), BONE), offset = CFrame.new(b[4], b[5], b[6]) })
			end
		end
		table.insert(limbs, { name = l[2], at = l[3], parts = out })
	end
	return limbs
end

local function wallOf(world)
	local out = {}
	if not copy(world, "Necro_Wall", out) then
		for i = -1, 1 do
			table.insert(out, { part = part(world, Vector3.new(0.9, 6 - math.abs(i), 0.9), BONE), offset = CFrame.new(i, 3 - math.abs(i) / 2, 0) })
		end
	end
	return out
end

------------------------------------------------------------------
-- Эффекты: запас деталей, лишние прячем
------------------------------------------------------------------
local FLAT = CFrame.Angles(0, 0, math.rad(90)) -- цилиндр Roblox лежит вдоль X
local MAKE = {
	ball = function(world)
		return part(world, Vector3.one, WHITE, Enum.PartType.Ball, Enum.Material.Neon)
	end,
	disc = function(world)
		return part(world, Vector3.one, WHITE, Enum.PartType.Cylinder, Enum.Material.Neon)
	end,
	box = function(world)
		return part(world, Vector3.one, WHITE)
	end,
	line = function(world)
		return part(world, Vector3.one, WHITE, nil, Enum.Material.Neon)
	end,
	glow = function(world)
		local p = part(world, Vector3.new(1, 1, 0.05), WHITE)
		p.Transparency = 1
		local d = Instance.new("Decal")
		d.Face = Enum.NormalId.Front
		d.Texture = GLOW
		d.Parent = p
		return p
	end,
}
local PUT = {
	ball = function(p, f)
		p.Size = Vector3.one * math.max(0.05, f.r * 2)
		p.CFrame = CFrame.new(f.x, f.y, f.z)
	end,
	disc = function(p, f)
		p.Size = Vector3.new(f.h, math.max(0.05, f.r * 2), math.max(0.05, f.r * 2))
		p.CFrame = CFrame.new(f.x, f.y, f.z) * FLAT
	end,
	box = function(p, f)
		p.Size = Vector3.new(f.sx, math.max(0.05, f.sy), f.sz)
		p.CFrame = CFrame.new(f.x, f.y, f.z) * CFrame.Angles(0, f.ry, 0) * CFrame.Angles(f.rx, 0, 0) * CFrame.Angles(0, 0, f.rz)
	end,
	line = function(p, f)
		local a, b = Vector3.new(f.ax, f.ay, f.az), Vector3.new(f.bx, f.by, f.bz)
		local d = b - a
		local w = math.max(0.05, f.w)
		p.Size = Vector3.new(w, w, math.max(0.05, d.Magnitude))
		if d.Magnitude > 0.01 then
			-- отвесной линии нужен другой верх
			local up = math.abs(d.Y) > 0.98 * d.Magnitude and Vector3.xAxis or Vector3.yAxis
			p.CFrame = CFrame.lookAt((a + b) / 2, b, up)
		else
			p.CFrame = HIDDEN
		end
	end,
	glow = function(p, f, eye)
		p.Size = Vector3.new(f.r * 2, f.r * 2, 0.05)
		p.CFrame = CFrame.lookAt(Vector3.new(f.x, f.y, f.z), eye)
	end,
}

------------------------------------------------------------------
function SkillDemo.new(parent, props)
	local view = Instance.new("ViewportFrame")
	view.Name = "Demo"
	view.BackgroundTransparency = 1
	view.BorderSizePixel = 0
	view.Ambient = rgb(165, 165, 178)
	view.LightColor = rgb(255, 244, 224)
	view.LightDirection = Vector3.new(0.5, -1, -0.8)
	for k, v in pairs(props) do
		view[k] = v
	end
	view.Parent = parent
	local camera = Instance.new("Camera")
	camera.Parent = view
	view.CurrentCamera = camera
	local world = Instance.new("WorldModel")
	world.Parent = view
	local ground = part(world, Vector3.new(400, 1, 400), rgb(96, 132, 82))
	ground.CFrame = CFrame.new(0, -0.5, 0)

	local demo = { view = view, id = nil }
	local hero, weapon, heroClass = nil, nil, nil
	local wolves, bones, walls, pool = {}, {}, {}, { ball = {}, disc = {}, box = {}, line = {}, glow = {}, text = {} }
	local started, last, light = 0, -1, false

	local function dropHero()
		if hero then
			hero.model:Destroy()
			for _, w in ipairs(weapon) do
				w.part:Destroy()
			end
		end
		hero, weapon = nil, nil
	end

	local function dropAll(list, each)
		for _, a in ipairs(list) do
			each(a)
		end
		table.clear(list)
	end
	local function dropParts(list)
		for _, p in ipairs(list) do
			p.part:Destroy()
		end
	end

	function demo.clear()
		demo.id = nil
		dropHero()
		dropAll(wolves, function(w)
			dropParts(w.parts)
			dropParts(w.shell)
		end)
		dropAll(bones, function(limbs)
			for _, l in ipairs(limbs) do
				dropParts(l.parts)
			end
		end)
		dropAll(walls, dropParts)
		for kind, list in pairs(pool) do
			dropAll(list, function(p)
				p:Destroy()
			end)
			pool[kind] = list
		end
	end

	-- id — «класс.слот.вариант» или «strike.класс»; lite — лёгкая графика: кадров вдвое меньше
	function demo.set(id, lite)
		light = lite
		if demo.id == id then
			return
		end
		local class = string.match(id, "^strike%.(%w+)") or string.match(id, "^(%w+)%.")
		if not hero or heroClass ~= class then
			dropHero()
			local ok, made = pcall(copyHero, world) -- чужая вещь аватара может не скопироваться: показ важнее
			hero = ok and made or blockHero(world, class)
			weapon, heroClass = weaponOf(world, class), class
		end
		demo.id, started, last = id, nil, -1
	end

	local function placeHero(h, now)
		local base = CFrame.new(h.x, h.y + hero.height, h.z) * CFrame.Angles(0, h.yaw - math.pi / 2, 0)
		local pose, blade = h.pose, h.blade
		local calm = next(pose) == nil
		if calm then
			-- стоит в стойке и дышит
			local b = math.sin(now * 2.4) * 2
			pose = { waist = { -3 + b, 0, 0 }, rs = { 28 + b, 0, 8 }, re = { 34, 0, 0 }, ls = { 6 - b, 0, -10 }, le = { 18, 0, 0 }, rh = { 6, 0, 5 }, rk = { -10, 0, 0 }, lh = { -4, 0, -5 }, lk = { -6, 0, 0 } }
		end
		blade = blade or (heroClass == "mage" and 6 or 62)
		local frames = {}
		for i, n in ipairs(hero.nodes) do
			if i == 1 then
				frames[1] = base
			else
				local r = n.key and pose[n.key]
				local t = CFrame.identity
				if n.key == "rw" then
					t = Poses.wrist(CFrame, pose, blade, heroClass == "mage")
				elseif r then
					t = turn(r)
					if n.key == "root" then
						t = CFrame.new((r[4] or 0) * hero.size, (r[5] or 0) * hero.size, (r[6] or 0) * hero.size) * t
					end
				end
				frames[i] = frames[n.from] * n.c0 * t * n.c1
			end
			n.part.CFrame = frames[i]
			if n.key == "rw" then
				local fist = frames[i] * CFrame.new(0, -0.05, 0)
				if heroClass ~= "mage" then
					fist *= CFrame.Angles(math.rad(-90), 0, 0)
				end
				for _, w in ipairs(weapon) do
					w.part.CFrame = fist * w.offset
				end
			end
		end
	end

	local function placeWolf(a, f)
		local at = CFrame.new(f.x, f.y + WOLF_LIFT * (1 - 0.45 * math.min(1, f.roll)), f.z) * CFrame.Angles(0, math.pi / 2 + f.yaw, 0) * CFrame.Angles(0, 0, f.roll) * CFrame.Angles(f.tilt, 0, 0)
		local flash = math.max(f.hit * 0.75, f.tint and 0.35 or 0) * (1 - f.fade)
		local c = f.hit > 0.35 and WHITE or f.tint and rgb(f.tint[1], f.tint[2], f.tint[3]) or WHITE
		for _, p in ipairs(a.parts) do
			p.part.CFrame, p.part.Transparency = at * p.offset, f.fade
		end
		for _, p in ipairs(a.shell) do
			p.part.CFrame, p.part.Transparency, p.part.Color = at * p.offset, 1 - flash, c
		end
	end

	local function placeSkeleton(limbs, b, now)
		local step, run = math.sin(b.step), b.step ~= 0 and 1 or 0
		local base = CFrame.new(b.x, 2.95 - 5 * (1 - b.rise) + math.abs(step) * 0.14 * run, b.z) * CFrame.Angles(0, b.yaw - math.pi / 2, 0)
			* CFrame.Angles(math.rad(-9 * run - b.swing * 0.08), math.rad(step * 5), 0)
		local pose = {
			body = CFrame.identity,
			head = CFrame.Angles(0, math.rad(math.sin(now * 2 + b.z) * 7), math.rad(step * 4)),
			armL = CFrame.Angles(math.rad(step * 42 * run + 22), 0, math.rad(-8)),
			armR = CFrame.Angles(math.rad(-step * 25 * run + 18 + b.swing), 0, math.rad(6)),
			legL = CFrame.Angles(math.rad(-step * 44 * run), 0, 0),
			legR = CFrame.Angles(math.rad(step * 44 * run), 0, 0),
		}
		for _, l in ipairs(limbs) do
			for _, p in ipairs(l.parts) do
				p.part.CFrame = base * l.at * pose[l.name] * p.offset
			end
		end
	end

	-- Актёров столько, сколько просит кадр: недостающих строим, лишних прячем
	local function cast(list, wanted, make, put, hide)
		for i, w in ipairs(wanted) do
			list[i] = list[i] or make(world)
			put(list[i], w)
		end
		for i = #wanted + 1, #list do
			hide(list[i])
		end
	end
	local function hideParts(list)
		for _, p in ipairs(list) do
			p.part.CFrame = HIDDEN
		end
	end

	local function label(i)
		local l = pool.text[i]
		if not l then
			l = Instance.new("TextLabel")
			l.Name = "DemoText"
			l:SetAttribute("ThemeRole", "deco")
			l.BackgroundTransparency = 1
			l.AnchorPoint = Vector2.new(0.5, 0.5)
			l.Font = Enum.Font.GothamBlack
			l.TextStrokeColor3 = Color3.new(0, 0, 0)
			l.ZIndex = view.ZIndex + 1
			l.Parent = view
			pool.text[i] = l
		end
		return l
	end

	-- now — os.clock(). Сцена начинается с нуля, когда её поставили
	function demo.step(now)
		if not demo.id or now - last < (light and LITE_STEP or STEP) - 0.002 then
			return
		end
		last = now
		started = started or now
		local frame = Demos.at(demo.id, now - started)
		local size = view.AbsoluteSize
		local aspect = size.Y > 0 and size.X / size.Y or 1.6
		local eye, look, fov = Demos.camera(demo.id, aspect)
		local from = Vector3.new(eye[1], eye[2], eye[3])
		camera.FieldOfView = fov
		camera.CFrame = CFrame.lookAt(from, Vector3.new(look[1], look[2], look[3]))
		view.ImageTransparency = 1 - frame.show
		placeHero(frame.hero, now)
		cast(wolves, frame.foes, wolfOf, placeWolf, function(a)
			hideParts(a.parts)
			hideParts(a.shell)
		end)
		cast(bones, frame.bones, skeletonOf, function(limbs, b)
			placeSkeleton(limbs, b, now)
		end, function(limbs)
			for _, l in ipairs(limbs) do
				hideParts(l.parts)
			end
		end)
		cast(walls, frame.walls, wallOf, function(list, w)
			for _, p in ipairs(list) do
				p.part.CFrame = CFrame.new(w.x, -7.2 * (1 - w.rise), w.z) * CFrame.Angles(0, math.pi / 2, 0) * p.offset
			end
		end, hideParts)

		local used = {}
		for _, f in ipairs(frame.fx) do
			local n = (used[f.kind] or 0) + 1
			if n <= Demos.LIMIT[f.kind] then
				used[f.kind] = n
				if f.kind == "text" then
					local l = label(n)
					-- проекция на кадр: подписи лежат поверх сценки обычным текстом и не мельчают
					local p = camera.CFrame:PointToObjectSpace(Vector3.new(f.x, f.y, f.z))
					local k = 1 / (math.tan(math.rad(fov / 2)) * -p.Z)
					l.Text = f.text
					l.TextSize = math.clamp(math.floor(size.Y / 13 * f.size + 0.5), 11, 34)
					l.Size = UDim2.fromOffset(200, l.TextSize + 4)
					l.Position = UDim2.fromScale(0.5 + p.X * k / aspect / 2, math.clamp(0.5 - p.Y * k / 2, 0.07, 0.93))
					l.TextColor3 = rgb(f.c[1], f.c[2], f.c[3])
					l.TextTransparency = 1 - f.a * frame.show
					l.TextStrokeTransparency = 1 - 0.75 * f.a * frame.show
					l.Visible = true
				else
					local p = pool[f.kind][n]
					if not p then
						p = MAKE[f.kind](world)
						pool[f.kind][n] = p
					end
					PUT[f.kind](p, f, from)
					local c = rgb(f.c[1], f.c[2], f.c[3])
					if f.kind == "glow" then
						local d = p:FindFirstChildOfClass("Decal")
						d.Color3, d.Transparency = c, 1 - f.a
					else
						p.Color, p.Transparency = c, 1 - f.a
					end
				end
			end
		end
		for kind, list in pairs(pool) do
			for i = (used[kind] or 0) + 1, #list do
				if kind == "text" then
					list[i].Visible = false
				else
					list[i].CFrame = HIDDEN
				end
			end
		end
	end

	return demo
end

return SkillDemo
