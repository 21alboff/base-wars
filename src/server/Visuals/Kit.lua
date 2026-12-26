-- ModuleScript "Kit" -> Visuals
-- Общие инструменты сборки моделей: палитра, материалы и «кисти» для деталей.
-- Все модели игры собраны из обычных деталей Roblox со встроенными материалами, без внешних ассетов.

local Kit = {}

local M = Enum.Material

-- Новые материалы есть не во всех версиях движка, поэтому берём их с запасным вариантом.
local function mat(name, fallback)
	local ok, value = pcall(function()
		return (Enum.Material :: any)[name]
	end)
	if ok and value then
		return value
	end
	return fallback
end

Kit.Mat = {
	Stone = M.Cobblestone,
	Brick = M.Brick,
	Slate = M.Slate,
	Rock = mat("Rock", M.Slate),
	Basalt = mat("Basalt", M.Slate),
	Limestone = mat("Limestone", M.Concrete),
	Pavement = mat("Pavement", M.Concrete),
	Concrete = M.Concrete,
	Marble = M.Marble,
	Wood = M.Wood,
	Planks = M.WoodPlanks,
	Metal = M.Metal,
	Rust = M.CorrodedMetal,
	Fabric = M.Fabric,
	Leather = mat("Leather", M.Fabric),
	Plaster = mat("Plaster", M.Concrete),
	RoofTiles = mat("ClayRoofTiles", M.Slate),
	Shingles = mat("RoofShingles", M.Slate),
	Leaf = mat("LeafyGrass", M.Grass),
	Grass = M.Grass,
	Sand = M.Sand,
	Ground = mat("Ground", M.Sand),
	Mud = mat("Mud", M.Sand),
	Neon = M.Neon,
	Smooth = M.SmoothPlastic,
	Glass = M.Glass,
}

local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end

Kit.Team = { rgb(44, 86, 178), rgb(176, 44, 40) }
Kit.TeamLight = { rgb(120, 160, 235), rgb(235, 130, 110) }
Kit.TeamDark = { rgb(24, 44, 96), rgb(96, 22, 22) }

Kit.C = {
	stone = rgb(150, 146, 136),
	stoneLight = rgb(176, 171, 158),
	stoneDark = rgb(104, 102, 98),
	stoneWarm = rgb(165, 152, 128),
	mortar = rgb(88, 84, 78),
	moss = rgb(74, 104, 52),
	wood = rgb(124, 88, 54),
	woodLight = rgb(160, 122, 80),
	woodDark = rgb(74, 50, 32),
	bark = rgb(84, 62, 44),
	barkDark = rgb(58, 44, 34),
	birch = rgb(222, 218, 204),
	plaster = rgb(214, 202, 172),
	thatch = rgb(184, 156, 86),
	roof = rgb(120, 62, 44),
	roofDark = rgb(70, 60, 62),
	iron = rgb(70, 72, 78),
	steel = rgb(170, 176, 186),
	steelDark = rgb(112, 116, 126),
	gold = rgb(214, 172, 62),
	brass = rgb(168, 132, 58),
	leather = rgb(108, 72, 44),
	leatherDark = rgb(66, 44, 30),
	cloth = rgb(196, 186, 160),
	clothDark = rgb(90, 84, 76),
	skin = rgb(226, 182, 142),
	hair = rgb(70, 48, 30),
	horse = rgb(118, 80, 48),
	horseDark = rgb(52, 36, 26),
	horseGrey = rgb(150, 146, 140),
	rope = rgb(170, 146, 100),
	hay = rgb(206, 176, 92),
	fire = rgb(255, 170, 60),
	glow = rgb(255, 214, 130),
	dark = rgb(34, 32, 36),
	white = rgb(240, 238, 232),
	water = rgb(50, 136, 146),
}

-- Чуть сдвигает цвет, чтобы одинаковые детали не выглядели штампованными
function Kit.vary(color, rng, amount)
	local t = rng:NextNumber(-amount, amount)
	if t >= 0 then
		return color:Lerp(Color3.new(1, 1, 1), t)
	end
	return color:Lerp(Color3.new(0, 0, 0), -t)
end

-- Отражение по материалу (Part.Reflectance)
Kit.Shine = {
	[M.Metal] = 0.2,
	[M.Glass] = 0.3,
	[M.Marble] = 0.14,
	[M.DiamondPlate] = 0.25,
}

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
	-- Блеск: металл, стекло и мрамор отражают небо и свет, золото и латунь блестят сильнее
	local shine = Kit.Shine[p.Material]
	if shine then
		if p.Material == M.Metal and color.R > 0.6 and color.G > 0.4 * color.R and color.G < color.R and color.B < 0.45 * color.R then
			shine = 0.42
		end
		p.Reflectance = shine
	end
	p.Parent = parent
	return p
end
Kit.newPart = newPart

-- Набор «кистей». origin — точка на земле под центром модели, перед модели смотрит в -Z, y считается от земли.
-- Углы поворота задаются в градусах. Если передан root, детали привариваются к нему и двигаются вместе.
-- Карта строится по частям: пока идёт Kit.slowly, каждый новый набор деталей может сделать паузу в один кадр, если
-- с прошлой прошло больше REST секунд. Без пауз слабый сервер не успевал, Roblox обрывал скрипт, и карта оставалась
-- недостроенной (Studio, f615692). Остальные потоки (бойцы, базы) строят как раньше, без пауз.
local REST = 0.04
local builder, rested = nil, 0
local inside = nil -- постройка со своей палитрой (Kit.withStyleSlowly): её паузу держит тот, кто её ведёт
local styled = 0 -- палитра подменена: в этот момент ждать нельзя, другой поток построил бы своё в чужих цветах
local function rest()
	if os.clock() - rested <= REST then
		return
	elseif inside and styled == 1 and coroutine.running() == inside then -- styled 2: внутри своя палитра, её пауза не вернёт
		coroutine.yield()
	elseif builder and styled == 0 and coroutine.running() == builder then
		task.wait()
		rested = os.clock()
	end
end
Kit.rest = rest

function Kit.slowly(fn, ...)
	builder, rested = coroutine.running(), os.clock()
	local result = table.pack(pcall(fn, ...))
	builder = nil
	if not result[1] then
		error(result[2], 0)
	end
	return table.unpack(result, 2, result.n)
end

function Kit.new(parent, origin, scale, root)
	rest()
	scale = scale or 1
	local k = {}
	k.origin = origin
	k.scale = scale
	k.parent = parent
	k.root = root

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

	local function at(x, y, z, rx, ry, rz)
		local cf = origin * CFrame.new(x * scale, y * scale, z * scale)
		if rx or ry or rz then
			cf = cf * CFrame.Angles(math.rad(rx or 0), math.rad(ry or 0), math.rad(rz or 0))
		end
		return cf
	end

	function k.box(sx, sy, sz, x, y, z, color, material, rx, ry, rz)
		return finish(newPart(parent, Vector3.new(sx, sy, sz) * scale, at(x, y, z, rx, ry, rz), color, material))
	end

	-- Цилиндр: диаметр d, длина len. Без поворота стоит вертикально; rx = 90 кладёт его вдоль «вперёд-назад»,
	-- rz = 90 — вдоль «влево-вправо».
	function k.tube(d, len, x, y, z, color, material, rx, ry, rz)
		local cf = at(x, y, z, rx, ry, rz) * CFrame.Angles(0, 0, math.rad(90))
		return finish(newPart(parent, Vector3.new(len, d, d) * scale, cf, color, material, Enum.PartType.Cylinder))
	end

	function k.ball(d, x, y, z, color, material)
		return finish(newPart(parent, Vector3.new(d, d, d) * scale, at(x, y, z), color, material, Enum.PartType.Ball))
	end

	-- Вложенный набор со сдвигом и поворотом: удобно для повторяющихся узлов
	function k.sub(x, y, z, rx, ry, rz, subScale)
		return Kit.new(parent, at(x, y, z, rx, ry, rz), scale * (subScale or 1), root)
	end

	-- Сустав: невидимая ось в точке (x, y, z), приваренная к корню обычным Weld с именем "J_<name>".
	-- Возвращает набор с теми же координатами, но его детали привариваются к оси. Клиент поворачивает
	-- ось (меняет C0 сварки) и так шевелит ногу, руку с оружием или рычаг катапульты.
	-- Суставы вкладываются: сустав, созданный из набора сустава, двигается вместе с ним.
	-- У неподвижных моделей без корня сустав ничего не делает.
	function k.joint(name, x, y, z)
		if not root then
			return k
		end
		local pivot = newPart(parent, Vector3.new(0.2, 0.2, 0.2), at(x, y, z), Color3.new(1, 1, 1))
		pivot.Name = "Joint"
		pivot.Transparency = 1
		pivot.CastShadow = false
		pivot.Anchored = false
		pivot.Massless = true
		local w = Instance.new("Weld")
		w.Name = "J_" .. name
		w.Part0 = root
		w.Part1 = pivot
		w.C0 = root.CFrame:ToObjectSpace(pivot.CFrame)
		w.Parent = pivot
		local j = Kit.new(parent, origin, scale, pivot)
		j.pivot = pivot -- сама ось: к ней можно приварить готовую деталь (HD-модели)
		return j
	end

	-- Мировая точка по локальным координатам
	function k.point(x, y, z)
		return (origin * CFrame.new(x * scale, y * scale, z * scale)).Position
	end

	return k
end

-- На сколько настоящая земля выше расчётной в точке (x, z) набора k. Рельеф заливается клетками по 4 стада и выходит
-- примерно на 2 стада выше Geo.heightAt и Map.BaseHeight: мелочь, поставленная на y = 0, тонула в земле (Studio, c55d350).
-- Смотрим только на рельеф: стены, дома и мосты не мешают. nil — рельефа рядом нет.
local function rise(k, x, z)
	local ok, hit = pcall(function()
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { workspace.Terrain }
		params.IgnoreWater = true
		return workspace:Raycast(k.point(x, 0, z) + Vector3.new(0, 8, 0), Vector3.new(0, -10, 0), params)
	end)
	return ok and hit and hit.Position.Y - k.point(x, 0, z).Y or nil
end

-- То же для мелочи на склоне: может быть и ниже набора. Нет рельефа — 0
function Kit.rise(k, x, z)
	return math.clamp(rise(k, x, z) or 0, -2, 6)
end

-- Подъём для предмета во дворе замка: двор ровный. Рельеф ниже — 0, больше 3 стадов не поднимаем
function Kit.lift(k, x, z)
	return math.clamp(rise(k, x, z) or 0, 0, 3)
end

-- Тот же набор, поставленный на настоящую землю на склоне: берём самую низкую точку под подошвой радиуса r,
-- чтобы нижний край не висел. Нет рельефа — набор остаётся на расчётной высоте.
function Kit.seat(k, r)
	local low = nil
	for _, p in ipairs({ { 0, 0 }, { r, 0 }, { -r, 0 }, { 0, r }, { 0, -r } }) do
		local y = rise(k, p[1], p[2])
		low = y and math.min(low or y, y) or low
	end
	return k.sub(0, math.clamp(low or 0, -2, 6), 0, 0, 0, 0)
end

-- Самая низкая и самая высокая точка земли под квадратной подошвой с половиной стороны r. На крутом косогоре настоящий
-- рельеф бывает выше расчётного и на 5 стадов. Нет рельефа — 0, 0
function Kit.slope(k, r)
	local low, high = nil, nil
	for x = -r, r, r do
		for z = -r, r, r do
			local y = rise(k, x, z)
			if y then
				low, high = math.min(low or y, y), math.max(high or y, y)
			end
		end
	end
	return low or 0, high or 0
end

-- Детали, по которым можно ходить и сквозь которые нельзя пройти
function Kit.solid(part)
	part.CanCollide = true
	part.CanQuery = true -- иначе лучи (выстрел посоха, рывок, способности) проходят сквозь стену, хотя пройти нельзя
	return part
end

-- Отключает тени у всех деталей внутри root, которые мельче minSize по самой длинной стороне.
-- Тени мелочи почти не видны, а считать их движку дорого.
function Kit.trimShadows(root, minSize)
	local trimmed = 0
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("BasePart") and d.CastShadow then
			local s = d.Size
			if math.max(s.X, s.Y, s.Z) < minSize then
				d.CastShadow = false
				trimmed += 1
			end
		end
	end
	return trimmed
end

-- Мелочь не отбрасывает тень: так дешевле для движка
function Kit.noShadow(part)
	part.CastShadow = false
	return part
end

-- Стиль расы. Модули моделей берут цвета и материалы из Kit.C и Kit.Mat, поэтому раса подменяет
-- их содержимое только на время сборки своей модели и сразу возвращает обратно.
-- style = { palette = { ключ Kit.C = Color3 }, materials = { ключ Kit.Mat = Enum.Material },
--           shapes = { ключ Kit.Shape = функция } }
-- Kit.Shape — узлы, которые раса строит по-своему (крыши, зубцы, флаги, украшения). Пустой ключ значит общий узел.
Kit.Shape = {}

local function swap(target, overrides, saved)
	for key, value in pairs(overrides) do
		if saved[key] == nil then
			saved[key] = target[key] or false
		end
		target[key] = value
	end
end

local function restore(target, saved)
	for key, value in pairs(saved) do
		target[key] = value or nil
	end
end

function Kit.withStyle(style, fn, ...)
	if not style then
		return fn(...)
	end
	local savedC, savedMat, savedShape = {}, {}, {}
	swap(Kit.C, style.palette or {}, savedC)
	swap(Kit.Mat, style.materials or {}, savedMat)
	swap(Kit.Shape, style.shapes or {}, savedShape)
	styled += 1
	local result = table.pack(pcall(fn, ...))
	styled -= 1
	restore(Kit.C, savedC)
	restore(Kit.Mat, savedMat)
	restore(Kit.Shape, savedShape)
	if not result[1] then
		error(result[2], 0)
	end
	return table.unpack(result, 2, result.n)
end

-- То же для большой постройки внутри Kit.slowly (замок): на время паузы палитра возвращается прежняя
function Kit.withStyleSlowly(style, fn, ...)
	if not builder or coroutine.running() ~= builder then
		return Kit.withStyle(style, fn, ...)
	end
	local outer = builder
	local co = coroutine.create(fn)
	local args = table.pack(...)
	while true do
		builder = nil
		local result = Kit.withStyle(style, function()
			inside = co
			local r = table.pack(coroutine.resume(co, table.unpack(args, 1, args.n)))
			inside = nil
			return r
		end)
		builder = outer
		if not result[1] then
			error(result[2], 0)
		elseif coroutine.status(co) == "dead" then
			return table.unpack(result, 2, result.n)
		end
		task.wait()
		rested = os.clock()
	end
end

return Kit
