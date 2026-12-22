-- ModuleScript "PiratesLand" -> Visuals.Homes
-- Остров «Вольного Братства»: крепость капитана на террасе, площадь, причал с галеоном, скала-череп у входа в бухту.
-- Где что стоит — Shared.HomeWorlds.PiratesHome, живность, море и прибой на экране игрока — client/HomeLife/PiratesLife.
-- Модели Haven_* слеплены скриптами Blender (/mnt/project-files/blender-proba/gavan, список — tools/hdcloud/haven.json).
-- У моделей нет своих картинок: на все постройки одна общая, на порт с галеоном вторая, на скалы третья, на пальмы четвёртая (assets/materials/Haven*Skin, HarborSkin; надевает LobbyHD).
-- Столкновения дают невидимые коробки; пока HD-модель не загрузилась, коробка постройки видна вместо неё.

local Kit = require(script.Parent.Parent:WaitForChild("Kit"))
local Castle = require(script.Parent.Parent:WaitForChild("Castle"))
local M = Kit.Mat

local PiratesLand = {}

local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end
local FIRE, GLOW = rgb(255, 170, 90), rgb(255, 196, 112)
local WOOD, STONE = rgb(112, 78, 54), rgb(150, 136, 118)

------------------------------------------------------------------
-- Модели: ширина, высота, глубина и середина подошвы от начала координат модели (перед в -Z), в стадах
------------------------------------------------------------------
local SHAPE = {
	Arch = { 57.59, 42.78, 21.91, 0.46, -7.72, 0.77 },
	Battery = { 35.40, 25.60, 27.47, 0.00, -1.60, 0.03 },
	Boat = { 5.00, 3.30, 14.00, 0.00, 0.10, 0.00 },
	Boulder = { 18.53, 8.55, 11.59, -0.18, -2.73, -0.79 },
	Cargo = { 13.31, 6.66, 7.96, -0.35, 0.00, -1.30 },
	Cliff = { 70.32, 51.15, 30.29, 0.63, -7.73, -0.44 },
	Crane = { 7.26, 20.78, 24.00, 0.00, -0.78, -5.08 },
	Hall = { 74.70, 81.00, 52.90, 0.95, 0.00, -1.35 },
	Lamp = { 1.84, 11.00, 3.45, 0.00, 0.00, -1.37 },
	Lighthouse = { 20.69, 58.40, 19.30, -1.74, -0.40, -1.05 },
	Lookout = { 25.70, 62.40, 23.80, 2.15, -1.60, -1.20 },
	Market = { 39.70, 13.75, 25.74, 2.15, -1.60, 0.17 },
	Net = { 15.20, 8.40, 1.94, 0.00, 0.00, -0.67 },
	PalmA = { 21.20, 27.38, 19.27, 5.63, 0.00, -0.16 },
	PalmB = { 25.72, 33.50, 22.56, -2.11, 0.00, -0.21 },
	PalmC = { 16.13, 19.92, 13.95, 6.91, 0.00, -0.37 },
	Pier = { 13.10, 16.85, 12.00, 0.00, -14.00, 0.00 },
	PierHead = { 36.70, 16.85, 24.45, 0.00, -14.00, 0.00 },
	Plot = { 24.00, 7.80, 24.00, 0.00, 0.00, 0.00 },
	ShackA = { 22.60, 23.42, 23.18, 0.00, -1.60, -0.91 },
	ShackB = { 22.95, 32.42, 27.70, 0.00, -1.60, -1.85 },
	Ship = { 31.36, 76.60, 106.95, 0.00, -7.00, -10.46 },
	Shipyard = { 46.70, 35.15, 31.42, 2.05, -1.60, -0.49 },
	Skull = { 71.35, 65.50, 52.30, -0.60, -7.66, 2.05 },
	Stack = { 20.52, 40.38, 18.96, -1.58, -7.73, -0.10 },
	Tavern = { 35.30, 45.30, 31.48, 0.95, -1.60, -0.86 },
	Treasury = { 40.24, 41.80, 31.54, 0.48, -1.60, -1.87 },
}

------------------------------------------------------------------
-- Расстановка
------------------------------------------------------------------
-- Модель name: её начало координат в cf, s — масштаб. Возвращает заготовку: в неё кладут коробки столкновений
local function put(ctx, parent, name, cf, s, opts)
	s = s or 1
	local b = SHAPE[name]
	return ctx.site(parent, "Haven_" .. name, cf * CFrame.new(b[4] * s, b[5] * s, b[6] * s), { b[1] * s, b[2] * s, b[3] * s }, opts or { shadow = true })
end

-- Коробка столкновений w × h × d: низ в y, середина в x, z рамки cf; видна, пока нет модели
local function body(site, cf, w, h, d, x, y, z, color, rx)
	return Kit.solid(Kit.new(site, cf).box(w, h, d, x or 0, (y or 0) + h / 2, z or 0, color or WOOD, M.Planks, rx))
end

-- Огонь фонаря или костра: светящийся уголёк и свет. keep — горит и в лёгкой графике
local function light(parent, at, size, range, bright, keep, shadows)
	local p = Kit.noShadow(Kit.newPart(parent, Vector3.new(size, size, size), at, GLOW, M.Neon, Enum.PartType.Ball))
	p.Transparency = size < 1 and 1 or 0 -- в фонарях светится сама картинка модели
	local l = Instance.new("PointLight")
	l.Color, l.Range, l.Brightness, l.Shadows = FIRE, range, bright, shadows == true
	if keep then
		l:SetAttribute("KeepInLite", true)
	end
	l.Parent = p
	return p
end

local function lamp(ctx, parent, cf, n)
	local s = put(ctx, parent, "Lamp", cf, 1, { shadow = false })
	body(s, cf, 0.9, 10, 0.9)
	-- светят не все: точечный свет дорогой, у остальных горит сам фонарь
	if n % 2 == 1 then
		light(parent, cf * CFrame.new(0, 7.7, -2.3), 0.5, 22, 1.8)
	end
end

local function campfire(ctx, parent, spec)
	local cf = ctx.at(spec[1], spec[2])
	local k = Kit.new(parent, cf)
	for i = 0, 7 do
		local a = math.rad(i * 45)
		k.ball(1.5, math.cos(a) * 2.4, 0.3, math.sin(a) * 2.4, STONE, M.Rock)
	end
	for i = 0, 2 do
		k.tube(0.7, 4, 0, 0.8, 0, Kit.C.barkDark, M.Wood, 70, i * 60, 0)
	end
	local ember = light(parent, cf * CFrame.new(0, 1.2, 0), 1, 28, 2.4, true)
	local fire = Instance.new("Fire")
	fire.Size, fire.Heat, fire.Color, fire.SecondaryColor = 7, 9, rgb(255, 150, 60), rgb(255, 90, 30)
	fire.Parent = ember
	for i = 0, 2 do -- брёвна-скамьи
		local s = k.sub(0, 0, 0, 0, 40 + i * 120, 0)
		Kit.solid(s.tube(1.6, 7, 0, 0.8, -7, Kit.C.bark, M.Wood, 0, 0, 90))
	end
end

local function port(ctx, parent)
	local land = ctx.land
	-- причал: семь звеньев от набережной и площадка на конце
	for i = 0, 6 do
		local cf = ctx.origin * CFrame.new(16 - i * 12, land.quay + 0.2, 0) * CFrame.Angles(0, math.rad(90), 0)
		put(ctx, parent, "Pier", cf, 1, { shadow = i % 2 == 0 })
	end
	local head = ctx.origin * CFrame.new(-74, land.quay + 0.2, 10) * CFrame.Angles(0, math.rad(90), 0)
	body(put(ctx, parent, "PierHead", head), head, 36, 1.2, 24, 0, -1.2)
	local long = ctx.origin * CFrame.new(-19, land.quay + 0.2, 0)
	body(put(ctx, parent, "Pier", ctx.origin * CFrame.new(22, land.quay + 0.15, 0) * CFrame.Angles(0, math.rad(90), 0)), long, 86, 1.2, 12, 0, -1.2)
	local crane = head * CFrame.new(-11, 0, 4)
	body(put(ctx, parent, "Crane", crane), crane, 2, 20, 2)
	for _, c in ipairs({ { 9, -7, 100 }, { -6, -7, 75 } }) do
		local cf = head * CFrame.new(c[1], 0, c[2]) * CFrame.Angles(0, math.rad(c[3]), 0)
		body(put(ctx, parent, "Cargo", cf), cf, 9, 5, 4)
	end

	-- галеон: по палубам можно ходить
	local ship = land.ship
	local cf = ctx.origin * CFrame.new(ship.x, 0, ship.z) * CFrame.Angles(0, math.rad(ship.yaw), 0)
	local s = put(ctx, parent, "Ship", cf)
	s:SetAttribute("Bob", 0) -- качают его и лодки на экране игрока (PiratesLife)
	body(s, cf, 21, 12, 46, 0, -4.4, -2)
	body(s, cf, 18, 18, 21, 0, -4, 31.5)
	body(s, cf, 13, 15.4, 12, 0, -4, -30)
	-- борта; слева, у причала, проём под трап и ступень к нему
	body(s, cf, 0.8, 4, 42, 11.3, 7.6, -3)
	body(s, cf, 0.8, 4, 30, -11.3, 7.6, 3)
	body(s, cf, 0.8, 4, 4.5, -11.3, 7.6, -21.8)
	body(parent, cf, 2.4, 2, 5, -9.4, 7.6, -16)
	for _, z in ipairs({ 29, 0, -24.5 }) do
		body(s, cf, 2, 56, 2, 0, 7, z)
	end
	for i = 0, 4 do -- ступени на корму
		body(parent, cf, 4, 1.3 * (i + 1), 1.4, 5.6, 7.6, 14.4 + i * 1.4)
	end
	light(parent, cf * CFrame.new(0, 24.4, 41.8), 1.2, 30, 2, true)
	light(parent, cf * CFrame.new(0, 12, 4), 0.4, 26, 1.4)
	-- трап с площадки причала на палубу, к проёму в борту
	local from, to = ctx.origin * Vector3.new(-66, land.quay + 0.1, 9), ctx.origin * Vector3.new(-66, 11.7, -12)
	local slope = CFrame.lookAt((from + to) / 2, to)
	local plank = Kit.solid(Kit.newPart(parent, Vector3.new(4.4, 0.4, (to - from).Magnitude), slope, rgb(150, 116, 80), M.Planks))
	plank.Name = "Gangway"
	for i = 1, 9 do
		Kit.noShadow(Kit.newPart(parent, Vector3.new(4.4, 0.25, 0.3), slope * CFrame.new(0, 0.3, 10.5 - i * 2.1), WOOD, M.Wood))
	end
	for _, b in ipairs({ { -30, 11, 80 }, { -8, 13, 105 }, { -96, 40, 20 }, { -30, -44, 60 }, { 14, 34, 200 } }) do
		local wet = land.ground(b[1], b[2]) or -16
		local boat = put(ctx, parent, "Boat", ctx.origin * CFrame.new(b[1], math.max(wet, -0.8), b[2]) * CFrame.Angles(0, math.rad(b[3]), 0), 1.1)
		if wet < -1 then
			boat:SetAttribute("Bob", 1)
		end
	end
end

local function rocks(ctx, parent)
	local land = ctx.land
	local skull = ctx.origin * CFrame.new(land.skull.x, 0, land.skull.z) * CFrame.Angles(0, math.rad(land.skull.yaw), 0)
	body(put(ctx, parent, "Skull", skull), skull, 40, 40, 36, 0, 18, 4, STONE)
	for _, side in ipairs({ -1, 1 }) do -- угли в глазницах видны с террасы сквозь дымку
		local at = skull * CFrame.new(side * 9.2, 28, -5)
		local eye = light(parent, at, 3.2, 34, 3, true)
		eye.Color, eye.Name = rgb(255, 128, 48), "Eye"
	end
	-- скалы у моря: x, z, поворот, масштаб
	local far = Instance.new("Folder")
	far.Name = "FarDetail"
	far.Parent = parent
	for _, r in ipairs({ { "Stack", -214, 52, 30, 1.1 }, { "Stack", -204, -62, 160, 0.8 }, { "Arch", -236, 112, -69, 1.2 }, { "Stack", -258, -96, 80, 1.5 }, { "Arch", -262, -30, -85, 0.8 } }) do
		put(ctx, r[1] == "Arch" and r[2] == -262 and far or parent, r[1], ctx.origin * CFrame.new(r[2], 0, r[3]) * CFrame.Angles(0, math.rad(r[4]), 0), r[5])
	end
	-- утёсы прячут склоны холмов за крепостью и на косах
	for _, r in ipairs({ { 180, -50, 60, 14, 0.8 }, { 182, 42, 110, 14, 0.85 }, { 116, -106, 30, 6, 0.8 }, { 112, 116, 145, 6, 0.75 }, { 0, -132, 0, 4, 0.8 }, { 24, 140, 180, 4, 0.75 }, { -110, -128, -14, 0, 0.6 } }) do
		put(ctx, parent, "Cliff", ctx.origin * CFrame.new(r[1], r[4], r[2]) * CFrame.Angles(0, math.rad(r[3] + 180), 0), r[5])
	end
	local rng = Random.new(17)
	local n = 0
	for _ = 1, 400 do
		local x, z = rng:NextNumber(-170, 70), rng:NextNumber(-120, 120)
		local bay, sea = land.shores(x, z)
		if n < 22 and bay > -7 and bay < 4 and sea > 0 and not (x > 0 and math.abs(z) < 26) and land.pathDistance(x, z) > 9 then
			n += 1
			put(ctx, parent, "Boulder", ctx.origin * CFrame.new(x, (land.ground(x, z) or 0) - 0.4, z) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0), rng:NextNumber(0.35, 0.85), { shadow = false })
		end
	end
end

local function hall(ctx, parent)
	local cf = ctx.at(143, 0, 90, 14)
	local s = put(ctx, parent, "Hall", cf)
	body(s, cf, 53, 36, 42, 0, 0, 0, STONE)
	for _, side in ipairs({ -1, 1 }) do
		body(s, cf, 14, 34, 14, side * 29, 0, -17, STONE)
		light(parent, cf * CFrame.new(side * 6.6, 14.6, -23.6), 0.6, 26, 2.2, side == 1, side == 1)
	end
	light(parent, cf * CFrame.new(0, 30, -30), 0.3, 40, 1.4) -- тёплый отсвет окон на балконах
	-- по краю террасы пушки и бочки, посередине спуск
	for _, side in ipairs({ -1, 1 }) do
		for i = 1, 3 do
			local at = ctx.at(92, side * (14 + i * 11), 90, 14)
			body(ctx.site(parent, "Prop_Cannon", at, { 3.6, 4, 6.4 }, { shadow = true }), at, 3, 2.4, 5)
			local k = Kit.new(parent, at)
			-- парапет между пушками
			Kit.solid(k.box(6, 2.2, 1.6, 5.5, 1.1, -3.4, STONE, M.Limestone))
			k.box(6.6, 0.6, 2.1, 5.5, 2.4, -3.4, rgb(186, 170, 142), M.Limestone)
		end
	end
end

local function greenery(ctx, parent)
	local land = ctx.land
	local far = Instance.new("Folder")
	far.Name = "FarDetail"
	far.Parent = parent
	local rng = Random.new(5)
	local spots = {}
	local function free(x, z, gap)
		for _, p in ipairs(land.plots) do
			if math.abs(x - p.x) < p.w / 2 + gap and math.abs(z - p.z) < p.d / 2 + gap then
				return false
			end
		end
		for _, h in ipairs(land.shacks) do
			if (x - h[2]) ^ 2 + (z - h[3]) ^ 2 < (13 + gap) ^ 2 then
				return false
			end
		end
		for _, s in ipairs(spots) do
			if (x - s[1]) ^ 2 + (z - s[2]) ^ 2 < (gap + s[3]) ^ 2 then
				return false
			end
		end
		if x > 22 and x < 82 and math.abs(z) < 44 or x > 80 and x < 178 and math.abs(z) < 48 then
			return false -- площадь, плац и крепость
		end
		return land.pathDistance(x, z) > 5 + gap / 2
	end
	local function plant(folder, name, x, z, h)
		ctx.site(folder, "Green_" .. name, ctx.at(x, z, rng:NextNumber(0, 360)), { h * 3, h, h * 3 }, {})
	end
	local function palm(folder, x, z, s)
		local name = ({ "PalmA", "PalmB", "PalmC" })[rng:NextInteger(1, 3)]
		-- клонится к воде: +X модели смотрит на бухту
		local yaw = math.deg(math.atan2(z - 5, -70 - x)) + rng:NextNumber(-45, 45)
		local cf = ctx.at(x, z, yaw)
		local site = put(ctx, folder, name, cf * CFrame.new(0, -0.6, 0), s, { shadow = folder ~= far })
		if folder ~= far then
			local trunk = Kit.solid(Kit.new(site, cf).tube(1.6 * s, 9, 0, 4.5, 0, Kit.C.bark, M.Wood))
			trunk.Name = "Trunk"
		end
		table.insert(spots, { x, z, 5 })
	end
	-- пальмы у самого вида с террасы и вдоль набережной ставим руками, остальное россыпью
	for _, p in ipairs({ { 78, -46, 1.1 }, { 79, 47, 1 }, { 24, -48, 0.9 }, { 26, 52, 1 }, { 88, -54, 1.15 }, { 88, 55, 1.1 }, { -30, 70, 0.95 }, { -94, 74, 1 }, { -90, -62, 1.05 } }) do
		palm(parent, p[1], p[2], p[3])
	end
	local near, hills = 0, 0
	for _ = 1, 1500 do
		local x, z = rng:NextNumber(-180, 195), rng:NextNumber(-180, 180)
		local bay, sea = land.shores(x, z)
		local h = land.ground(x, z) or -1
		if h > 1.6 and sea > 14 and free(x, z, 5) then
			if h < 6 and bay > 9 and near < 18 then
				near += 1
				palm(parent, x, z, rng:NextNumber(0.8, 1.15))
			elseif h > 14 and hills < 34 then
				hills += 1
				palm(hills % 2 == 0 and far or parent, x, z, rng:NextNumber(0.85, 1.25))
			end
		end
	end
	local bushes = 0
	for _ = 1, 1500 do
		local x, z = rng:NextNumber(-150, 110), rng:NextNumber(-130, 130)
		local bay = land.shores(x, z)
		local h = land.ground(x, z) or -1
		if bushes < 90 and bay > 15 and h > 2 and h < 22 and free(x, z, 1.5) then
			bushes += 1
			local kind = bushes % 5
			plant(bushes % 3 == 0 and far or parent, kind == 0 and "Oleander" or kind == 1 and "Maquis" or kind == 2 and "Flowers" or "Grass", x, z,
				kind == 0 and 5 or kind == 1 and 4.5 or 2.4)
			table.insert(spots, { x, z, 1 })
		end
	end
end

local function village(ctx, parent)
	local land = ctx.land
	for _, h in ipairs(land.shacks) do
		local cf = ctx.at(h[2], h[3], h[4])
		body(put(ctx, parent, h[1], cf * CFrame.new(0, 0.4, 0)), cf, h[1] == "ShackA" and 20 or 18, h[1] == "ShackA" and 11 or 21, h[1] == "ShackA" and 18 or 20)
	end
	for i, l in ipairs(land.lamps) do
		lamp(ctx, parent, ctx.at(l[1], l[2], l[3]), i)
	end
	for _, f in ipairs(land.fires) do
		campfire(ctx, parent, f)
	end
	for _, n in ipairs({ { 26, -40, 20 }, { -26, 72, 170 }, { -84, -62, 10 }, { -120, 84, 200 } }) do
		local cf = ctx.at(n[1], n[2], n[3])
		body(put(ctx, parent, "Net", cf), cf, 14, 8, 0.6, 0, 0, 0)
	end
	for _, c in ipairs({ { 28, 24, 40 }, { 72, -20, 100 }, { 66, 66, 15 }, { 12, -78, 60 }, { -40, -84, 0 }, { -44, 94, 75 }, { 88, -34, 90, 14 } }) do
		local cf = ctx.at(c[1], c[2], c[3], c[4])
		body(put(ctx, parent, "Cargo", cf), cf, 9, 5, 4)
	end
	for _, d in ipairs(land.dummies) do
		Castle.trainingDummy(Kit.new(parent, ctx.at(d[1], d[2], 180)))
	end
	for _, t in ipairs(land.targets) do
		Castle.archeryTarget(Kit.new(parent, ctx.at(t[1], t[2], 180)))
	end
end

function PiratesLand.build(ctx, parent)
	hall(ctx, parent)
	port(ctx, parent)
	rocks(ctx, parent)
	village(ctx, parent)
	greenery(ctx, parent)
end

------------------------------------------------------------------
-- Здания
------------------------------------------------------------------
-- модель, коробки столкновений { ширина, высота, глубина, x, y, z } и огни { x, y, z, дальность, сила, горит в лёгкой графике }
local HOUSE = {
	tavern = { "Tavern", { { 27, 30, 25.4 } }, { { -1.2, 7.4, -15.8, 24, 2 } } },
	market = { "Market", { { 33, 10, 1, 0, 0, 11.4 }, { 31, 3.2, 4, 0, 0, -8 }, { 34, 1.6, 24, 0, -1.6, 0 } }, { { 0, 8.2, -4.6, 26, 1.8 } } },
	shipyard = { "Shipyard", { { 39, 20, 1, 0, 0, 12.4 }, { 34, 11, 12, 1, 0, 0 }, { 40, 1.6, 26, 0, -1.6, 0 } }, { { -19, 13.2, -15, 26, 1.8 } } },
	lighthouse = { "Lighthouse", { { 15, 40, 15 } }, { { 0, 43, 0, 60, 4, true } } },
	treasury = { "Treasury", { { 30, 23, 26 } }, { { 0, 8, -17, 26, 2 } } },
	lookout = { "Lookout", { { 19, 32, 19 } }, { { -6.2, 7.8, -12.6, 22, 1.8 } } },
	battery = { "Battery", { { 22, 13, 8.6, 0, 0, 8 }, { 34, 7, 3, 0, 0, -11.4 }, { 34, 1.6, 26, 0, -1.6, 0 }, { 3, 6, 12, 15.4, 0, -5 }, { 3, 6, 12, -15.4, 0, -5 } }, { { -1, 8, 0.6, 24, 1.8 } } },
}

function PiratesLand.building(ctx, plot, frame, parent)
	local h = HOUSE[plot.id]
	local cf = frame * CFrame.new(0, 0.5, 0)
	local site = put(ctx, parent, h[1], cf)
	for _, b in ipairs(h[2]) do
		body(site, cf, b[1], b[2], b[3], b[4], b[5], b[6], (plot.id == "treasury" or plot.id == "lighthouse") and STONE or WOOD)
	end
	for _, l in ipairs(h[3]) do
		light(parent, cf * CFrame.new(l[1], l[2], l[3]), 0.5, l[4], l[5], l[6])
	end
	if plot.id == "lighthouse" then -- отсюда PiratesLife пускает луч
		local p = Kit.newPart(parent, Vector3.new(1, 1, 1), cf * CFrame.new(0, 43, 0), GLOW, M.Neon)
		p.Name, p.Transparency, p.CastShadow = "Beacon", 1, false
	end
end

-- Пустое место: дощатый настил, верёвка по краю, вывеска с молотками, доски и ящики
function PiratesLand.emptyPlot(ctx, plot, frame, parent)
	local w, d = plot.w * 0.86, plot.d * 0.86
	local site = ctx.site(parent, "Haven_Plot", frame * CFrame.new(0, 0.1, 0), { w, 7.8, d }, { exact = true })
	body(site, frame, w, 0.6, d)
end

return PiratesLand
