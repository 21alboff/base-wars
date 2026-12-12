-- ModuleScript "Visuals" -> ServerScriptService.Server
-- Вся графика прототипа: ландшафт, модели построек и юнитов.
-- Модели собраны из обычных деталей Roblox со встроенными материалами (камень, дерево, трава),
-- поэтому не нужны внешние ассеты. Стиль: мультяшное фэнтези, крупные формы, яркие цвета команд.
-- Позже эти сборщики можно заменить на настоящие модели из Blender, не трогая логику боя.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Map = Config.Map

local Visuals = {}

local M = Enum.Material
local TEAM = { Color3.fromRGB(60, 120, 230), Color3.fromRGB(220, 70, 60) }
Visuals.TeamColors = TEAM

local C = {
	stone = Color3.fromRGB(176, 172, 160),
	stoneDark = Color3.fromRGB(120, 118, 112),
	wood = Color3.fromRGB(150, 105, 60),
	woodDark = Color3.fromRGB(95, 62, 38),
	skin = Color3.fromRGB(240, 195, 150),
	metal = Color3.fromRGB(185, 190, 200),
	dark = Color3.fromRGB(55, 50, 60),
	horse = Color3.fromRGB(140, 95, 55),
	horseDark = Color3.fromRGB(70, 45, 30),
	cream = Color3.fromRGB(235, 222, 190),
	gold = Color3.fromRGB(255, 205, 70),
	glow = Color3.fromRGB(255, 225, 130),
	gray = Color3.fromRGB(130, 130, 130),
	grass = Color3.fromRGB(104, 178, 76),
	road = Color3.fromRGB(214, 186, 132),
	water = Color3.fromRGB(70, 160, 230),
	bank = Color3.fromRGB(226, 208, 160),
	white = Color3.fromRGB(245, 245, 245),
}

local LEAVES = {
	Color3.fromRGB(70, 150, 60),
	Color3.fromRGB(90, 170, 70),
	Color3.fromRGB(60, 130, 70),
	Color3.fromRGB(120, 180, 70),
}

local function rgb(c)
	return Color3.fromRGB(c[1], c[2], c[3])
end

local function newPart(parent, size, cf, color, material, shape)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if shape then
		p.Shape = shape
	end
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or M.SmoothPlastic
	p.Parent = parent
	return p
end

-- Набор «кистей» для сборки модели. origin — точка на земле под центром модели, перед модели смотрит в -Z.
-- Координаты y считаются от земли. Если передан root, детали привариваются к нему и двигаются вместе.
local function kit(model, origin, scale, root)
	local k = {}

	local function finish(p)
		if root then
			p.Anchored = false
			p.Massless = true
			local w = Instance.new("WeldConstraint")
			w.Part0 = root
			w.Part1 = p
			w.Parent = p
		end
		return p
	end

	local function at(x, y, z)
		return origin * CFrame.new(x * scale, y * scale, z * scale)
	end

	function k.box(sx, sy, sz, x, y, z, color, material)
		return finish(newPart(model, Vector3.new(sx, sy, sz) * scale, at(x, y, z), color, material))
	end

	-- Вертикальный цилиндр: диаметр d, высота h
	function k.cyl(d, h, x, y, z, color, material)
		local cf = at(x, y, z) * CFrame.Angles(0, 0, math.rad(90))
		return finish(newPart(model, Vector3.new(h, d, d) * scale, cf, color, material, Enum.PartType.Cylinder))
	end

	-- Цилиндр вдоль оси «вперёд-назад» (древко, щит)
	function k.rod(d, len, x, y, z, color, material)
		local cf = at(x, y, z) * CFrame.Angles(0, math.rad(90), 0)
		return finish(newPart(model, Vector3.new(len, d, d) * scale, cf, color, material, Enum.PartType.Cylinder))
	end

	-- Цилиндр вдоль оси «влево-вправо» (колесо)
	function k.wheel(d, thick, x, y, z, color, material)
		return finish(newPart(model, Vector3.new(thick, d, d) * scale, at(x, y, z), color, material, Enum.PartType.Cylinder))
	end

	function k.ball(d, x, y, z, color, material)
		return finish(newPart(model, Vector3.new(d, d, d) * scale, at(x, y, z), color, material, Enum.PartType.Ball))
	end

	return k
end

------------------------------------------------------------------
-- Юниты
------------------------------------------------------------------
local UNIT = {}

local function legs(k, color)
	k.box(0.45, 0.9, 0.5, -0.3, 0.45, 0, color)
	k.box(0.45, 0.9, 0.5, 0.3, 0.45, 0, color)
end

function UNIT.Spear(k, team, accent)
	legs(k, C.dark)
	k.box(1.3, 1.2, 0.8, 0, 1.5, 0, team) -- туловище
	k.box(1.36, 0.25, 0.86, 0, 1.05, 0, C.woodDark) -- пояс
	k.box(0.35, 1.0, 0.4, -0.85, 1.5, 0, team)
	k.box(0.35, 1.0, 0.4, 0.85, 1.5, 0, team)
	k.ball(0.95, 0, 2.5, 0, C.skin)
	k.cyl(1.05, 0.4, 0, 2.85, 0, C.metal, M.Metal) -- шлем
	k.box(0.2, 0.5, 0.7, 0, 3.25, 0, accent) -- гребень
	k.rod(1.3, 0.2, -0.95, 1.5, -0.45, accent) -- щит
	k.ball(0.35, -0.95, 1.5, -0.58, C.metal, M.Metal)
	k.rod(0.14, 3.8, 0.95, 1.9, -0.9, C.wood, M.Wood) -- копьё
	k.box(0.25, 0.25, 0.6, 0.95, 1.9, -3.0, C.metal, M.Metal)
end

function UNIT.Archer(k, team, accent)
	legs(k, C.woodDark)
	k.box(1.0, 1.2, 0.7, 0, 1.5, 0, team)
	k.box(0.3, 1.0, 0.35, -0.68, 1.5, 0, team)
	k.box(0.3, 1.0, 0.35, 0.68, 1.5, -0.2, team)
	k.ball(0.9, 0, 2.5, 0, C.skin)
	k.ball(1.08, 0, 2.6, 0.12, accent) -- капюшон
	k.box(1.0, 1.5, 0.15, 0, 1.6, 0.45, accent) -- плащ
	k.box(0.12, 2.0, 0.12, 0.75, 1.7, -0.6, C.wood, M.Wood) -- лук
	k.box(0.04, 1.9, 0.04, 0.75, 1.7, -0.42, C.white)
	k.cyl(0.35, 0.9, -0.3, 1.9, 0.6, C.woodDark, M.Wood) -- колчан
end

function UNIT.Cavalry(k, team, accent)
	k.box(1.2, 1.2, 2.8, 0, 1.6, 0, C.horse) -- конь
	for _, x in ipairs({ -0.4, 0.4 }) do
		for _, z in ipairs({ -1.05, 1.05 }) do
			k.box(0.35, 1.1, 0.35, x, 0.55, z, C.horseDark)
		end
	end
	k.box(0.6, 1.3, 0.7, 0, 2.5, -1.4, C.horse) -- шея
	k.box(0.55, 0.6, 1.1, 0, 3.0, -1.85, C.horse) -- голова
	k.box(0.2, 1.2, 0.3, 0, 2.7, -1.0, C.horseDark) -- грива
	k.box(0.25, 1.0, 0.25, 0, 1.6, 1.5, C.horseDark) -- хвост
	k.box(1.3, 0.5, 1.2, 0, 2.05, 0.1, accent) -- попона
	k.box(0.95, 1.0, 0.65, 0, 2.9, 0.1, team) -- всадник
	k.ball(0.8, 0, 3.75, 0.1, C.skin)
	k.cyl(0.9, 0.35, 0, 4.05, 0.1, C.metal, M.Metal)
	k.rod(0.14, 3.6, 0.75, 2.9, -1.0, C.wood, M.Wood) -- пика
	k.box(0.22, 0.22, 0.5, 0.75, 2.9, -3.0, C.metal, M.Metal)
	k.box(0.05, 0.4, 0.6, 0.75, 3.2, -2.3, team) -- флажок
end

function UNIT.Siege(k, team, accent)
	k.box(2.6, 0.25, 3.3, 0, 0.75, 0, team) -- кайма в цвет команды
	k.box(2.2, 0.4, 3.0, 0, 1.05, 0, C.wood, M.WoodPlanks)
	for _, x in ipairs({ -1.3, 1.3 }) do
		for _, z in ipairs({ -1.0, 1.0 }) do
			k.wheel(1.3, 0.3, x, 0.65, z, C.woodDark, M.Wood)
		end
	end
	k.box(0.3, 1.6, 0.3, -0.8, 2.0, -0.4, C.wood, M.Wood)
	k.box(0.3, 1.6, 0.3, 0.8, 2.0, -0.4, C.wood, M.Wood)
	k.box(1.9, 0.3, 0.3, 0, 2.7, -0.4, C.woodDark, M.Wood)
	k.box(0.28, 0.28, 3.2, 0, 2.45, 0.3, C.wood, M.Wood) -- рычаг
	k.box(0.9, 0.3, 0.9, 0, 2.5, 1.8, C.woodDark, M.Wood) -- ковш
	k.ball(0.7, 0, 2.9, 1.8, C.stone, M.Slate) -- камень
	k.box(0.7, 0.9, 0.7, 0, 1.95, -1.2, C.stoneDark, M.Slate) -- противовес
	k.cyl(0.1, 1.2, -0.8, 3.4, -0.4, C.woodDark)
	k.box(0.05, 0.5, 0.7, -0.8, 3.7, -0.05, accent) -- флажок класса
end

-- Собирает модель юнита. rootCFrame — центр «коробки» юнита, как её считает сервер.
-- Возвращает невидимую корневую деталь (на ней висит полоска здоровья) и саму модель.
function Visuals.buildUnit(e, rootCFrame, parent)
	local cls = Config.Classes[e.class]
	local scale = e.size[2] / cls.size[2]
	local model = Instance.new("Model")
	model.Name = e.isMilitia and "Militia" or e.class

	local root = newPart(model, Vector3.new(e.size[1], e.size[2], e.size[3]), rootCFrame, C.white)
	root.Name = "Root"
	root.Transparency = 1
	model.PrimaryPart = root

	local team = TEAM[e.side]
	local accent = rgb(cls.color)
	if e.isMilitia then
		team = team:Lerp(C.gray, 0.5)
		accent = C.gray
	end
	local origin = rootCFrame * CFrame.new(0, -e.size[2] / 2, 0)
	UNIT[e.class](kit(model, origin, scale, root), team, accent)

	model.Parent = parent
	return root, model
end

------------------------------------------------------------------
-- Постройки
------------------------------------------------------------------
local BUILDING = {}

local function roundRoof(k, x, y, z, d, team)
	k.cyl(d, 0.9, x, y, z, team)
	k.cyl(d * 0.7, 0.9, x, y + 0.9, z, team)
	k.cyl(d * 0.4, 0.9, x, y + 1.8, z, team)
end

local function flag(k, x, y, z, team)
	k.cyl(0.15, 2.2, x, y + 1.1, z, C.woodDark)
	k.box(1.4, 0.8, 0.08, x + 0.75, y + 1.8, z, team)
end

function BUILDING.Tower(k, team)
	k.cyl(4.6, 8, 0, 4, 0, C.stone, M.Cobblestone)
	k.cyl(4.8, 0.5, 0, 7.4, 0, team)
	k.cyl(5.4, 1.2, 0, 8.6, 0, C.stoneDark, M.Cobblestone)
	for i = 0, 7 do
		local a = i * math.pi / 4
		k.box(1, 1, 1, math.cos(a) * 2.3, 9.7, math.sin(a) * 2.3, C.stone, M.Cobblestone)
	end
	k.cyl(3.2, 1.4, 0, 9.9, 0, C.stone, M.Cobblestone)
	roundRoof(k, 0, 11.0, 0, 4.2, team)
	flag(k, 0, 13.2, 0, team)
	k.box(1.4, 2.2, 0.3, 0, 1.1, -2.25, C.woodDark, M.WoodPlanks) -- дверь
	k.box(0.7, 1.1, 0.2, 0, 5.5, -2.28, C.dark) -- бойница
end

function BUILDING.Wall(k, team)
	k.box(26, 5.5, 2.6, 0, 2.75, 0, C.stone, M.Brick)
	k.box(26, 0.5, 3.2, 0, 5.75, 0, C.stoneDark, M.Cobblestone)
	for i = -5, 5 do
		k.box(1.2, 1.2, 0.7, i * 2.4, 6.6, -1.25, C.stone, M.Cobblestone)
		k.box(1.2, 1.2, 0.7, i * 2.4, 6.6, 1.25, C.stone, M.Cobblestone)
	end
	k.box(5, 4, 2.9, 0, 2, 0, C.woodDark, M.WoodPlanks) -- ворота
	k.box(6, 0.6, 3.0, 0, 4.3, 0, C.stoneDark, M.Cobblestone)
	for _, x in ipairs({ -12.4, 12.4 }) do
		k.box(3.2, 7, 3.2, x, 3.5, 0, C.stone, M.Cobblestone)
		k.box(3.6, 0.6, 3.6, x, 7.3, 0, team)
	end
	k.box(1.4, 2.6, 0.1, -8, 3.6, -1.36, team) -- знамёна
	k.box(1.4, 2.6, 0.1, 8, 3.6, -1.36, team)
end

function BUILDING.Barracks(k, team)
	k.box(7.9, 0.6, 7.9, 0, 0.3, 0, C.stoneDark, M.Cobblestone)
	k.box(7.5, 3.8, 7.5, 0, 2.5, 0, C.cream)
	for _, x in ipairs({ -3.6, 3.6 }) do
		for _, z in ipairs({ -3.6, 3.6 }) do
			k.box(0.5, 3.8, 0.5, x, 2.5, z, C.woodDark, M.Wood)
		end
	end
	k.box(8.4, 0.8, 8.4, 0, 4.8, 0, team) -- ступенчатая крыша
	k.box(8.4, 0.8, 6.2, 0, 5.6, 0, team)
	k.box(8.4, 0.8, 4.0, 0, 6.4, 0, team)
	k.box(8.4, 0.8, 1.8, 0, 7.2, 0, team)
	k.box(1.6, 2.6, 0.3, 0, 1.9, -3.8, C.woodDark, M.WoodPlanks)
	k.box(1.0, 1.0, 0.2, -2.2, 2.8, -3.78, C.glow, M.Neon)
	k.box(1.0, 1.0, 0.2, 2.2, 2.8, -3.78, C.glow, M.Neon)
	flag(k, 0, 7.6, 0, team)
end

function BUILDING.Citadel(k, team)
	k.box(11, 1, 11, 0, 0.5, 0, C.stoneDark, M.Cobblestone)
	k.box(8, 9, 8, 0, 5.5, 0, C.stone, M.Cobblestone)
	k.box(8.4, 0.6, 8.4, 0, 9.6, 0, team)
	k.box(6, 4, 6, 0, 12, 0, C.stone, M.Brick)
	k.box(7, 1, 7, 0, 14.5, 0, team)
	k.box(5, 1, 5, 0, 15.5, 0, team)
	k.box(3, 1, 3, 0, 16.5, 0, team)
	k.ball(1.2, 0, 17.6, 0, C.gold, M.Metal)
	for _, x in ipairs({ -4.3, 4.3 }) do
		for _, z in ipairs({ -4.3, 4.3 }) do
			k.cyl(3, 11, x, 5.5, z, C.stone, M.Cobblestone)
			k.cyl(3.6, 0.8, x, 11.4, z, C.stoneDark, M.Cobblestone)
			roundRoof(k, x, 12.25, z, 3.2, team)
		end
	end
	k.box(3, 4.5, 0.4, 0, 3.25, -4.1, C.woodDark, M.WoodPlanks) -- ворота
	k.box(0.8, 1.4, 0.2, -2, 7.5, -4.05, C.glow, M.Neon)
	k.box(0.8, 1.4, 0.2, 2, 7.5, -4.05, C.glow, M.Neon)
	flag(k, 0, 18.2, 0, team)
end

-- Собирает постройку лицом к врагу. Возвращает невидимую корневую деталь и модель.
function Visuals.buildBuilding(e, groundY, parent)
	local model = Instance.new("Model")
	model.Name = e.btype

	local center = Vector3.new(e.x, groundY + e.size[2] / 2, e.z)
	local root = newPart(model, Vector3.new(e.size[1], e.size[2], e.size[3]), CFrame.new(center), C.white)
	root.Name = "Root"
	root.Transparency = 1
	model.PrimaryPart = root

	local ground = Vector3.new(e.x, groundY, e.z)
	local facing = e.side == 1 and 1 or -1
	local origin = CFrame.lookAt(ground, ground + Vector3.new(facing, 0, 0))
	BUILDING[e.btype](kit(model, origin, 1, nil), TEAM[e.side])

	model.Parent = parent
	return root, model
end

------------------------------------------------------------------
-- Ландшафт
------------------------------------------------------------------
local function tree(parent, rng, x, groundY, z)
	local s = 0.8 + rng:NextNumber() * 0.6
	local k = kit(parent, CFrame.new(x, groundY, z), s, nil)
	local leaf = LEAVES[rng:NextInteger(1, #LEAVES)]
	if rng:NextNumber() < 0.3 then
		-- ель
		k.cyl(0.8, 2.4, 0, 1.2, 0, C.woodDark, M.Wood)
		k.cyl(4.2, 1.3, 0, 2.9, 0, leaf, M.Grass)
		k.cyl(3.2, 1.3, 0, 4.1, 0, leaf, M.Grass)
		k.cyl(2.2, 1.3, 0, 5.3, 0, leaf, M.Grass)
		k.cyl(1.1, 1.1, 0, 6.4, 0, leaf, M.Grass)
	else
		k.cyl(0.9, 2.8, 0, 1.4, 0, C.wood, M.Wood)
		k.ball(4.4, 0, 4.3, 0, leaf, M.Grass)
		k.ball(3.0, 1.3, 3.6, 0.6, leaf, M.Grass)
		k.ball(2.8, -1.1, 3.9, -0.7, leaf, M.Grass)
	end
end

local function nearLane(laneZ, x, z, margin)
	for lane = 1, 3 do
		if math.abs(z - laneZ(lane, x)) < margin then
			return true
		end
	end
	return false
end

-- Строит площадку, реку с мостами, дороги трёх линий, площадки баз, лес и подписи линий.
-- laneZ(lane, x) — функция дороги из BattleSim.
function Visuals.buildScenery(parent, laneZ, groundY)
	local gs = Map.GroundSize
	local ground = newPart(parent, Vector3.new(gs[1], 1, gs[2]), CFrame.new(0, groundY - 0.5, 0), C.grass, M.Grass)
	ground.Name = "Ground"
	ground.CanCollide = true

	-- Река и берега
	newPart(parent, Vector3.new(11, 0.04, gs[2]), CFrame.new(0, groundY + 0.02, 0), C.bank, M.Sand).Name = "Bank"
	local river = newPart(parent, Vector3.new(7, 0.06, gs[2]), CFrame.new(0, groundY + 0.05, 0), C.water, M.Glass)
	river.Name = "River"
	river.Transparency = 0.15

	-- Дороги: отрезки по точкам изгиба
	local xs = { -Map.CitadelX, -Map.LaneEndX, -Map.FlatHalf, Map.FlatHalf, Map.LaneEndX, Map.CitadelX }
	for lane = 1, 3 do
		for i = 1, #xs - 1 do
			local a = Vector3.new(xs[i], groundY + 0.08, laneZ(lane, xs[i]))
			local b = Vector3.new(xs[i + 1], groundY + 0.08, laneZ(lane, xs[i + 1]))
			local len = (b - a).Magnitude
			newPart(parent, Vector3.new(9, 0.08, len + 4), CFrame.lookAt((a + b) / 2, b), C.road, M.Sand).Name = "Road" .. lane
		end

		-- Мост через реку
		local z = Map.LaneOffset[lane]
		newPart(parent, Vector3.new(11, 0.3, 10), CFrame.new(0, groundY + 0.2, z), C.wood, M.WoodPlanks).Name = "Bridge"
		newPart(parent, Vector3.new(11, 0.9, 0.4), CFrame.new(0, groundY + 0.75, z - 5), C.woodDark, M.Wood)
		newPart(parent, Vector3.new(11, 0.9, 0.4), CFrame.new(0, groundY + 0.75, z + 5), C.woodDark, M.Wood)

		-- Подпись линии
		local sign = newPart(parent, Vector3.new(1, 1, 1), CFrame.new(0, groundY + 5, z), C.white)
		sign.Name = "LaneSign" .. lane
		sign.Transparency = 1
		local gui = Instance.new("BillboardGui")
		gui.Size = UDim2.fromOffset(90, 26)
		gui.AlwaysOnTop = true
		gui.Parent = sign
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(1, 1)
		label.Text = Config.LaneNames[lane]
		label.TextColor3 = Color3.fromRGB(255, 245, 200)
		label.TextStrokeTransparency = 0.2
		label.Font = Enum.Font.GothamBold
		label.TextScaled = true
		label.Parent = gui
	end

	-- Мощёные площадки баз в цвет команды
	for side = 1, 2 do
		local x = (side == 1 and -1 or 1) * (Map.CitadelX - 8)
		local plaza = newPart(parent, Vector3.new(40, 0.06, 46), CFrame.new(x, groundY + 0.04, 0),
			C.stone:Lerp(TEAM[side], 0.25), M.Cobblestone)
		plaza.Name = "Plaza" .. side
	end

	-- Лес между линиями и по краям карты. Зерно постоянное, поэтому карта каждый раз одна и та же.
	local rng = Random.new(42)
	local forest = Instance.new("Folder")
	forest.Name = "Forest"
	forest.Parent = parent
	local placed = 0
	for _ = 1, 600 do
		if placed >= 80 then
			break
		end
		local x = rng:NextNumber(-gs[1] / 2 + 3, gs[1] / 2 - 3)
		local z = rng:NextNumber(-gs[2] / 2 + 3, gs[2] / 2 - 3)
		local inRiver = math.abs(x) < 8
		local inBase = math.abs(x) > 44 and math.abs(z) < 34
		if not inRiver and not inBase and not nearLane(laneZ, x, z, 11) then
			placed += 1
			if rng:NextNumber() < 0.2 then
				local d = rng:NextNumber(1.5, 3.2)
				newPart(forest, Vector3.new(d, d, d), CFrame.new(x, groundY + d * 0.2, z), C.stoneDark, M.Slate, Enum.PartType.Ball)
			else
				tree(forest, rng, x, groundY, z)
			end
		end
	end
end

-- Командная площадка: башня позади Цитадели, наверху стол с картой боя.
-- Игрок появляется здесь в начале каждого хода и собирает армию, нажав E у стола.
-- Возвращает CFrame, куда ставить персонажа (лицом к врагу).
function Visuals.buildCommandPost(parent, side, groundY)
	local team = TEAM[side]
	local facing = side == 1 and 1 or -1
	local ground = Vector3.new(-facing * Map.CommandX, groundY, 0)
	local origin = CFrame.lookAt(ground, ground + Vector3.new(facing, 0, 0))
	local model = Instance.new("Model")
	model.Name = "CommandPost" .. side
	local k = kit(model, origin, 1, nil)
	local h = Map.CommandHeight

	k.box(9, h, 9, 0, h / 2, 0, C.stone, M.Cobblestone).CanCollide = true
	k.box(9.4, 0.6, 9.4, 0, h * 0.6, 0, team)
	local floor = k.box(14, 1, 14, 0, h + 0.5, 0, C.wood, M.WoodPlanks)
	floor.CanCollide = true
	floor.Name = "Floor"
	local top = h + 1

	-- Перила с трёх сторон, спереди открыто: можно спрыгнуть к полю боя
	k.box(14, 1.2, 0.4, 0, top + 0.6, 6.8, C.woodDark, M.Wood)
	k.box(0.4, 1.2, 14, -6.8, top + 0.6, 0, C.woodDark, M.Wood)
	k.box(0.4, 1.2, 14, 6.8, top + 0.6, 0, C.woodDark, M.Wood)
	flag(k, -6.4, top, 6.4, team)
	flag(k, 6.4, top, 6.4, team)

	-- Стол
	for _, x in ipairs({ -2.0, 2.0 }) do
		for _, z in ipairs({ -6.3, -2.1 }) do
			k.box(0.4, 2.4, 0.4, x, top + 1.2, z, C.woodDark, M.Wood)
		end
	end
	local tableTop = k.box(4.8, 0.3, 5.2, 0, top + 2.55, -4.2, C.wood, M.WoodPlanks)
	tableTop.Name = "MapTable"
	tableTop.CanCollide = true

	-- Карта на столе, как её видит игрок: своя база ближе к нему, вражеская дальше,
	-- три линии уходят вперёд, поперёк течёт река.
	local y = top + 2.72
	k.box(4.2, 0.06, 4.6, 0, y, -4.2, C.grass)
	k.box(4.2, 0.07, 0.3, 0, y + 0.01, -4.2, C.water)
	for _, dx in ipairs({ -1.3, 0, 1.3 }) do
		k.box(0.3, 0.07, 4.0, dx, y + 0.02, -4.2, C.road)
	end
	k.box(0.6, 0.4, 0.6, 0, y + 0.2, -2.3, team)
	k.box(0.6, 0.4, 0.6, 0, y + 0.2, -6.1, TEAM[3 - side])

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "DraftTable"
	prompt.ActionText = "Собрать армию"
	prompt.ObjectText = "Карта боя"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute("Side", side)
	prompt.Parent = tableTop

	model.Parent = parent
	return origin * CFrame.new(0, top + 3, 0.5)
end

-- Мягкий «мультяшный» свет: ясный день и чуть более насыщенные цвета.
function Visuals.applyLighting()
	Lighting.ClockTime = 14
	Lighting.Brightness = 2.5
	Lighting.OutdoorAmbient = Color3.fromRGB(150, 150, 160)
	local cc = Lighting:FindFirstChild("BaseWarsColor")
	if not cc then
		cc = Instance.new("ColorCorrectionEffect")
		cc.Name = "BaseWarsColor"
		cc.Parent = Lighting
	end
	cc.Saturation = 0.2
	cc.Contrast = 0.05
end

return Visuals
