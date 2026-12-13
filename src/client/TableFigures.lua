-- ModuleScript "TableFigures" -> StarterPlayerScripts.Client
-- Фигурки на столе с картой. Каждый юнит, которого игрок добавил в армию, встаёт маленькой фигуркой
-- на свою линию карты, а на вражеской половине стоят полупрозрачные фигурки прошлого хода врага.
-- Фигурки видит только сам игрок: они создаются на его клиенте, соперник чужой план не подсмотрит.
-- Панель на экране остаётся: фигурки её дополняют, а не заменяют.

local TweenService = game:GetService("TweenService")

local TableFigures = {}

local folder = nil
local built = {} -- список фигурок: { parts = {...} }
local lastCount = 0

local GOLD = Color3.fromRGB(226, 184, 70)
local WOOD = Color3.fromRGB(124, 88, 54)
local STEEL = Color3.fromRGB(176, 182, 192)
local SKIN = Color3.fromRGB(226, 182, 142)
local HORSE = Color3.fromRGB(118, 80, 48)
local TEAM = { Color3.fromRGB(44, 86, 178), Color3.fromRGB(176, 44, 40) }

-- Стол стороны: деталь MapTable, на которой висит подсказка DraftTable с атрибутом Side
local tables = {}
local function findTable(side)
	local cached = tables[side]
	if cached and cached.Parent and cached:IsDescendantOf(workspace) then
		return cached
	end
	tables[side] = nil
	for _, d in ipairs(workspace:GetDescendants()) do
		if d.Name == "DraftTable" and d:IsA("ProximityPrompt") and d:GetAttribute("Side") == side then
			local part = d.Parent
			if part and part:IsA("BasePart") then
				tables[side] = part
				return part
			end
		end
	end
	return nil
end

local function ensureFolder()
	if not folder or not folder.Parent then
		folder = Instance.new("Folder")
		folder.Name = "TableFigures"
		folder.Parent = workspace
	end
	return folder
end

-- Кисть: детали в локальных координатах фигурки (origin — точка на карте под её центром, перед смотрит в -Z)
local function brush(origin, scale, alpha, list)
	local b = {}
	local function finish(p, cf, color, material)
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Color = color
		p.Material = material or Enum.Material.SmoothPlastic
		p.Transparency = alpha
		p.CFrame = cf
		p.Parent = ensureFolder()
		table.insert(list, p)
		return p
	end
	local function at(x, y, z, rx, ry, rz)
		local cf = origin * CFrame.new(x * scale, y * scale, z * scale)
		if rx or ry or rz then
			cf = cf * CFrame.Angles(math.rad(rx or 0), math.rad(ry or 0), math.rad(rz or 0))
		end
		return cf
	end
	function b.box(sx, sy, sz, x, y, z, color, material, rx, ry, rz)
		local p = Instance.new("Part")
		p.Size = Vector3.new(sx, sy, sz) * scale
		return finish(p, at(x, y, z, rx, ry, rz), color, material)
	end
	function b.tube(d, len, x, y, z, color, material, rx, ry, rz)
		local p = Instance.new("Part")
		p.Shape = Enum.PartType.Cylinder
		p.Size = Vector3.new(len, d, d) * scale
		return finish(p, at(x, y, z, rx, ry, rz) * CFrame.Angles(0, 0, math.rad(90)), color, material)
	end
	function b.ball(d, x, y, z, color, material)
		local p = Instance.new("Part")
		p.Shape = Enum.PartType.Ball
		p.Size = Vector3.new(d, d, d) * scale
		return finish(p, at(x, y, z), color, material)
	end
	return b
end

-- Размеры ниже в «сантиметрах стола»: фигурка ростом около 0.6 стада при scale = 1
local SHAPES = {}

function SHAPES.Spear(b, team, metal)
	b.box(0.07, 0.2, 0.09, -0.05, 0.16, 0, WOOD)
	b.box(0.07, 0.2, 0.09, 0.05, 0.16, 0, WOOD)
	b.box(0.2, 0.2, 0.12, 0, 0.36, 0, team)
	b.ball(0.13, 0, 0.53, 0, SKIN)
	b.tube(0.16, 0.05, 0, 0.6, 0, metal, Enum.Material.Metal) -- шлем
	b.tube(0.03, 0.72, 0.14, 0.42, -0.02, WOOD) -- копьё
	b.box(0.04, 0.1, 0.02, 0.14, 0.8, -0.02, metal, Enum.Material.Metal)
	b.tube(0.2, 0.03, -0.13, 0.36, -0.07, team, nil, 90, 0, 0) -- щит
	b.ball(0.06, -0.13, 0.36, -0.09, metal, Enum.Material.Metal)
end

function SHAPES.Archer(b, team, metal)
	b.box(0.07, 0.2, 0.09, -0.05, 0.16, 0, Color3.fromRGB(64, 78, 48))
	b.box(0.07, 0.2, 0.09, 0.05, 0.16, 0, Color3.fromRGB(64, 78, 48))
	b.box(0.2, 0.2, 0.12, 0, 0.36, 0, Color3.fromRGB(108, 72, 44))
	b.box(0.05, 0.26, 0.02, 0, 0.36, -0.07, team, nil, 0, 0, 38) -- перевязь
	b.ball(0.15, 0, 0.53, 0.01, team) -- капюшон
	b.ball(0.09, 0, 0.52, -0.05, SKIN)
	-- лук из трёх отрезков и тетива
	b.box(0.03, 0.2, 0.03, -0.15, 0.4, -0.12, metal == GOLD and GOLD or WOOD)
	b.box(0.03, 0.18, 0.03, -0.15, 0.56, -0.09, metal == GOLD and GOLD or WOOD, nil, 30, 0, 0)
	b.box(0.03, 0.18, 0.03, -0.15, 0.24, -0.09, metal == GOLD and GOLD or WOOD, nil, -30, 0, 0)
	b.box(0.01, 0.46, 0.01, -0.15, 0.4, -0.05, Color3.fromRGB(240, 238, 232))
	b.tube(0.1, 0.22, 0.08, 0.4, 0.1, Color3.fromRGB(66, 44, 30), nil, 0, 0, -20) -- колчан
end

function SHAPES.Cavalry(b, team, metal)
	b.box(0.16, 0.17, 0.42, 0, 0.3, 0, HORSE)
	b.box(0.1, 0.24, 0.12, 0, 0.44, -0.22, HORSE, nil, -34, 0, 0) -- шея
	b.box(0.09, 0.1, 0.2, 0, 0.56, -0.33, HORSE, nil, -20, 0, 0) -- голова
	for _, e in ipairs({ -1, 1 }) do
		b.box(0.05, 0.2, 0.06, e * 0.05, 0.15, -0.15, HORSE)
		b.box(0.05, 0.2, 0.06, e * 0.05, 0.15, 0.15, HORSE)
	end
	b.box(0.04, 0.2, 0.05, 0, 0.26, 0.24, Color3.fromRGB(52, 36, 26), nil, 24, 0, 0) -- хвост
	b.box(0.18, 0.03, 0.26, 0, 0.4, 0.02, team) -- попона
	b.box(0.16, 0.18, 0.11, 0, 0.5, 0.02, metal, Enum.Material.Metal) -- всадник
	b.ball(0.12, 0, 0.66, 0.02, metal, Enum.Material.Metal)
	b.box(0.03, 0.1, 0.12, 0, 0.76, 0.05, team) -- плюмаж
	b.tube(0.03, 0.8, 0.12, 0.5, -0.2, WOOD, nil, -82, 0, 0) -- пика
	b.box(0.02, 0.07, 0.14, 0.12, 0.55, -0.45, team) -- флажок
end

function SHAPES.Siege(b, team, metal)
	b.box(0.32, 0.06, 0.5, 0, 0.16, 0, WOOD)
	for _, e in ipairs({ -1, 1 }) do
		for _, z in ipairs({ -0.16, 0.16 }) do
			b.tube(0.2, 0.05, e * 0.19, 0.11, z, Color3.fromRGB(74, 50, 32), nil, 0, 0, 90)
		end
		b.box(0.04, 0.3, 0.04, e * 0.1, 0.33, -0.04, WOOD)
	end
	b.tube(0.05, 0.26, 0, 0.46, -0.04, Color3.fromRGB(74, 50, 32), nil, 0, 0, 90)
	b.box(0.04, 0.5, 0.04, 0, 0.36, 0.12, WOOD, nil, 60, 0, 0) -- рычаг
	b.ball(0.11, 0, 0.5, 0.36, metal == GOLD and Color3.fromRGB(255, 170, 60) or Color3.fromRGB(104, 102, 98),
		metal == GOLD and Enum.Material.Neon or Enum.Material.Slate)
	b.tube(0.16, 0.03, 0.17, 0.26, 0, team, nil, 0, 0, 90) -- щит команды на борту
	b.tube(0.16, 0.03, -0.17, 0.26, 0, team, nil, 0, 0, 90)
end

-- Одна фигурка: подставка цвета команды, модель класса и золотые точки по числу ранга
local function figure(origin, class, rank, side, ghost)
	local list = {}
	local alpha = ghost and 0.5 or 0
	local scale = 0.8 * (1 + 0.07 * (rank - 1))
	local b = brush(origin, scale, alpha, list)
	local team = TEAM[side]
	local metal = (rank >= 4) and GOLD or STEEL
	b.tube(0.5, 0.05, 0, 0.025, 0, (rank >= 4) and GOLD or team:Lerp(Color3.new(0, 0, 0), 0.25), (rank >= 4) and Enum.Material.Metal or nil)
	b.tube(0.42, 0.03, 0, 0.06, 0, team)
	for i = 1, rank do
		local a = math.rad((i - (rank + 1) / 2) * 34)
		b.ball(0.06, math.sin(a) * 0.2, 0.08, -math.cos(a) * 0.2, GOLD, Enum.Material.Neon) -- ранг: точки на переднем краю
	end
	local shape = SHAPES[class] or SHAPES.Spear
	local inner = brush(origin * CFrame.new(0, 0.05 * scale, 0), scale * 0.9, alpha, list)
	shape(inner, team, metal)
	return list
end

local function clear()
	for _, f in ipairs(built) do
		for _, p in ipairs(f) do
			p:Destroy()
		end
	end
	built = {}
end

-- Фигурка «садится» на стол сверху
local DROP = TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local function dropIn(parts)
	for _, p in ipairs(parts) do
		local target = p.CFrame
		p.CFrame = target + Vector3.new(0, 0.7, 0)
		TweenService:Create(p, DROP, { CFrame = target }):Play()
	end
end

-- Обновляет фигурки. side — сторона игрока, draft — его армия на этот ход ({ class, rank, lane }),
-- enemyArmy — прошлый ход врага или nil, laneOffsets — Config.Map.LaneOffset. visible = false убирает всё.
function TableFigures.update(side, draft, enemyArmy, laneOffsets, visible)
	clear()
	if not visible or not side then
		lastCount = 0
		return
	end
	local top = findTable(side)
	if not top then
		return
	end
	local cf = top.CFrame
	local y = top.Size.Y / 2 + 0.1 -- поверх карты и дорог на ней
	-- у какой кромки стола какая линия: смотрим, куда в координатах стола уходит линия на карте мира
	local function laneX(lane)
		local probe = cf:PointToObjectSpace(cf.Position + Vector3.new(0, 0, laneOffsets[lane] or 0))
		if math.abs(probe.X) < 1 then
			return 0
		end
		return (probe.X > 0) and 2.2 or -2.2
	end

	local function placeArmy(army, own, armySide, ghost)
		local perLane = { 0, 0, 0 }
		local made = 0
		for _, it in ipairs(army) do
			local lane = it.lane
			if perLane[lane] and perLane[lane] < 6 then
				local n = perLane[lane]
				perLane[lane] = n + 1
				local col, row = n % 2, math.floor(n / 2)
				local x = laneX(lane) - 0.36 - col * 0.44
				local z = (own and 1 or -1) * (0.42 + row * 0.44)
				local origin = cf * CFrame.new(x, y, z)
				if not own then
					origin = origin * CFrame.Angles(0, math.rad(180), 0) -- враг смотрит на нас
				end
				local parts = figure(origin, it.class, it.rank or 1, armySide, ghost)
				table.insert(built, parts)
				made += 1
				if own and made > lastCount then
					dropIn(parts)
				end
			end
		end
		return made
	end

	if enemyArmy then
		placeArmy(enemyArmy, false, 3 - side, true)
	end
	lastCount = placeArmy(draft or {}, true, side, false)
end

return TableFigures
