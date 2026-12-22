-- ModuleScript "PiratesLand" -> Visuals.Homes
-- Остров «Вольного Братства» вокруг замка игрока: портовая площадь, причал с галеоном, дома, скала-череп у входа в бухту.
-- Где что стоит — Shared.HomeWorlds.PiratesHome, живность, море и прибой на экране игрока — client/HomeLife/PiratesLife.
-- Модели Haven_* слеплены скриптами Blender (/mnt/project-files/blender-proba/gavan, список — tools/hdcloud/haven.json).
-- У моделей нет своих картинок: на все постройки одна общая, на порт с галеоном вторая, на скалы третья, на пальмы четвёртая (assets/materials/Haven*Skin, HarborSkin; надевает LobbyHD).
-- Столкновения дают невидимые коробки; пока HD-модель не загрузилась, коробка постройки видна вместо неё.

local Kit = require(script.Parent.Parent:WaitForChild("Kit"))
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
	Stilt = { 22.00, 24.27, 30.05, 0.00, -2.00, -4.58 },
	Wreck = { 23.80, 43.10, 29.90, 0.00, -1.60, -0.55 },
	Round = { 22.96, 33.40, 26.33, 0.00, -1.60, -1.69 },
	Fern = { 9.71, 3.10, 10.20, 0.06, -0.03, 0.02 },
	Banana = { 12.13, 6.60, 12.81, -0.70, 0.07, -0.38 },
	Thicket = { 9.41, 4.88, 10.34, -0.50, -0.03, 0.18 },
	Forge = { 32.12, 22.80, 28.70, -0.36, -1.60, -0.25 },
	Store = { 38.90, 21.18, 25.38, 2.15, -1.60, -2.01 },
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
	local pier = land.pier
	-- причал: пять звеньев от набережной и площадка поперёк на конце
	local stem
	for i = 0, 4 do
		stem = put(ctx, parent, "Pier", ctx.origin * CFrame.new(pier.x, pier.y - 0.05, pier.z + 22 + i * 12), 1, { shadow = i % 2 == 0 })
	end
	body(stem, ctx.origin * CFrame.new(pier.x, pier.y, pier.z + 41), 12, 1.2, 62, 0, -1.2)
	local head = ctx.origin * CFrame.new(pier.x, pier.y, pier.z)
	body(put(ctx, parent, "PierHead", head), head, 36, 1.2, 24, 0, -1.2)
	local crane = head * CFrame.new(-15, 0, 5) * CFrame.Angles(0, math.rad(90), 0)
	body(put(ctx, parent, "Crane", crane), crane, 2, 20, 2)
	for _, c in ipairs({ { -10, -7, 75 }, { 14.5, 5, 90 } }) do
		local cf = head * CFrame.new(c[1], 0, c[2]) * CFrame.Angles(0, math.rad(c[3]), 0)
		body(put(ctx, parent, "Cargo", cf), cf, 9, 5, 4)
	end

	-- галеон: по палубам можно ходить
	local ship = land.ship
	local cf = ctx.origin * CFrame.new(ship.x, land.water, ship.z) * CFrame.Angles(0, math.rad(ship.yaw), 0)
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
	light(parent, cf * CFrame.new(0, 24.4, 41.8), 0.9, 30, 2, true)
	light(parent, cf * CFrame.new(0, 12, 4), 0.4, 26, 1.4)
	-- трап с площадки причала на палубу, к проёму в борту
	local from = head * Vector3.new(8, -0.1, 0)
	local to = ctx.origin * Vector3.new(pier.x + 8, land.water + 11.7, ship.z + 11)
	local slope = CFrame.lookAt((from + to) / 2, to)
	local plank = Kit.solid(Kit.newPart(parent, Vector3.new(4.4, 0.4, (to - from).Magnitude), slope, rgb(150, 116, 80), M.Planks))
	plank.Name = "Gangway"
	for i = 1, 9 do
		Kit.noShadow(Kit.newPart(parent, Vector3.new(4.4, 0.25, 0.3), slope * CFrame.new(0, 0.3, 10.5 - i * 2.1), WOOD, M.Wood))
	end
	-- лодки: x, z, поворот; у берега лежат на песке, остальные на воде
	for _, b in ipairs({ { 12, -176, 10 }, { -13, -164, -14 }, { -58, -184, 70 }, { 58, -148, 60 }, { -84, -147, 110 }, { 62, -176, 120 } }) do
		local bed = land.ground(b[1], b[2]) or -20
		local wet = bed < land.water - 1
		local boat = put(ctx, parent, "Boat", ctx.origin * CFrame.new(b[1], wet and land.water - 0.8 or bed, b[2]) * CFrame.Angles(0, math.rad(b[3]), 0), 1.1)
		if wet then
			boat:SetAttribute("Bob", 1)
		end
	end
	-- пушки и низкая стенка вдоль набережной, посередине выход на причал
	for _, side in ipairs({ -1, 1 }) do
		for i = 0, 2 do
			local at = ctx.at(side * (17 + i * 13), -138, 0)
			body(ctx.site(parent, "Prop_Cannon", at, { 3.6, 4, 6.4 }, { shadow = true }), at, 3, 2.4, 5)
			local k = Kit.new(parent, at)
			Kit.solid(k.box(6, 2.2, 1.6, side * 6.5, 1.1, -3.4, STONE, M.Limestone))
			k.box(6.6, 0.6, 2.1, side * 6.5, 2.4, -3.4, rgb(186, 170, 142), M.Limestone)
		end
	end
end

local function rocks(ctx, parent)
	local land = ctx.land
	local function sea(x, z, yaw)
		return ctx.origin * CFrame.new(x, land.water, z) * CFrame.Angles(0, math.rad(yaw), 0)
	end
	local skull = sea(land.skull.x, land.skull.z, land.skull.yaw)
	body(put(ctx, parent, "Skull", skull), skull, 40, 40, 36, 0, 18, 4, STONE)
	for _, side in ipairs({ -1, 1 }) do -- угли в глазницах видны от замка сквозь дымку
		local eye = light(parent, skull * CFrame.new(side * 9.2, 28, -5), 3.2, 34, 3, true)
		eye.Color, eye.Name = rgb(255, 128, 48), "Eye"
	end
	-- скалы в море у выхода из бухты: x, z, поворот, масштаб
	local far = Instance.new("Folder")
	far.Name = "FarDetail"
	far.Parent = parent
	put(ctx, parent, "Arch", sea(-268, -146, -82), 1.2)
	put(ctx, parent, "Stack", sea(-236, -176, 30), 1.1)
	put(ctx, parent, "Stack", sea(-222, -106, 80), 0.9)
	put(ctx, far, "Stack", sea(-286, -250, 160), 1.5)
	put(ctx, far, "Stack", sea(-120, -326, 20), 1.1)
	-- утёсы по внешнему краю, лицом внутрь острова: x, z, высота подошвы, масштаб
	for _, r in ipairs({ { 178, -96, 6, 0.75 }, { 180, 6, 6, 0.7 }, { 152, 120, 4, 0.75 }, { 24, 168, 4, 0.7 }, { -148, 118, 3, 0.65 }, { 150, -262, 4, 0.75 }, { 20, -290, 6, 0.8 }, { -90, -284, 2, 0.6 } }) do
		local yaw = math.deg(math.atan2(r[1], r[2] + (r[2] < -240 and 200 or 0)))
		put(ctx, parent, "Cliff", ctx.origin * CFrame.new(r[1], r[3], r[2]) * CFrame.Angles(0, math.rad(yaw), 0), r[4])
	end
	local rng = Random.new(17)
	local n = 0
	for _ = 1, 700 do
		local x, z = rng:NextNumber(-190, 110), rng:NextNumber(-290, -130)
		local bay, sea_ = land.shores(x, z)
		if n < 24 and bay > -7 and bay < 4 and sea_ > 0 and not (math.abs(x) < 58 and z > -160) and land.pathDistance(x, z) > 9 and land.flatDistance(x, z) > 5 then
			n += 1
			put(ctx, parent, "Boulder", ctx.origin * CFrame.new(x, (land.ground(x, z) or 0) - 0.4, z) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0), rng:NextNumber(0.35, 0.85), { shadow = false })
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
		if land.flatDistance(x, z) < gap or x * x + z * z < (101 + gap) ^ 2 then
			return false -- постройки и замок
		end
		if math.abs(x) < 54 + gap and z > -150 and z < -92 then
			return false -- портовая площадь
		end
		for _, s in ipairs(spots) do
			if (x - s[1]) ^ 2 + (z - s[2]) ^ 2 < (gap + s[3]) ^ 2 then
				return false
			end
		end
		return land.pathDistance(x, z) > 5 + gap / 2
	end
	local function plant(folder, name, x, z, h)
		ctx.site(folder, "Green_" .. name, ctx.at(x, z, rng:NextNumber(0, 360)), { h * 3, h, h * 3 }, {})
	end
	local function palm(folder, x, z, s)
		local name = ({ "PalmA", "PalmB", "PalmC" })[rng:NextInteger(1, 3)]
		-- клонится к воде: +X модели смотрит на бухту
		local yaw = math.deg(math.atan2(z - land.bay, -40 - x)) + rng:NextNumber(-45, 45)
		local cf = ctx.at(x, z, yaw)
		local site = put(ctx, folder, name, cf * CFrame.new(0, -0.6, 0), s, { shadow = folder ~= far })
		if folder ~= far then
			Kit.solid(Kit.new(site, cf).tube(1.6 * s, 9, 0, 4.5, 0, Kit.C.bark, M.Wood))
		end
		table.insert(spots, { x, z, 5 })
	end
	-- пальмы вокруг площади и у дороги ставим руками, остальное россыпью
	for _, p in ipairs({ { -50, -112, 0.95 }, { 52, -141, 1 }, { -52, -141, 1.1 }, { 100, -116, 1.05 }, { -100, -108, 1 }, { 116, -76, 1.1 }, { -116, -70, 1 }, { 116, 24, 1.1 }, { -112, 32, 1.05 },
		{ 82, 104, 1 }, { -80, 106, 1.1 }, { 28, 134, 0.95 }, { -26, 134, 1.05 }, { 116, 88, 0.9 }, { -118, 84, 1 } }) do
		palm(parent, p[1], p[2], p[3])
	end
	-- тропический куст: папоротник, банан или заросль из обоих
	local function bush(folder, name, x, z, s)
		put(ctx, folder, name, ctx.at(x, z, rng:NextNumber(0, 360)) * CFrame.new(0, -0.15, 0), s, {})
	end
	-- клумбы портовой площади: у таверны, у рынка и вдоль набережной
	for _, side in ipairs({ -1, 1 }) do
		for _, b in ipairs({ { "Banana", 53, -110, 1 }, { "Fern", 49, -112, 0.8 }, { "Thicket", 52, -120, 0.9 }, { "Fern", 53, -128, 0.9 }, { "Banana", 52, -135, 0.9 }, { "Thicket", 47, -142, 0.9 },
			{ "Fern", 37, -142, 0.8 }, { "Fern", 24, -143, 0.7 }, { "Fern", 11, -141, 0.7 }, { "Banana", 19, -99.5, 0.8 }, { "Fern", 15, -101, 0.7 } }) do
			bush(parent, b[1], side * b[2], b[3], b[4])
		end
		plant(parent, "Oleander", side * 54, -115, 4.6)
		plant(parent, "Oleander", side * 42, -141, 4)
	end
	local function slope(x, z)
		local h = land.ground(x, z) or -20
		return math.abs((land.ground(x + 4, z) or -20) - h) + math.abs((land.ground(x, z + 4) or -20) - h)
	end
	local near, hills = 0, 0
	for _ = 1, 4000 do
		local x, z = rng:NextNumber(-205, 205), rng:NextNumber(-305, 178)
		local bay, sea = land.shores(x, z)
		local h = land.ground(x, z) or -20
		if h > -1 and sea > 10 and free(x, z, 5) then
			if h < 5 and bay > 7 and near < 26 then
				near += 1
				palm(parent, x, z, rng:NextNumber(0.8, 1.15))
			elseif h > 5 and hills < 54 then
				hills += 1
				palm(hills % 2 == 0 and far or parent, x, z, rng:NextNumber(0.85, 1.3))
			end
		end
	end
	-- подлесок у каждой пальмы
	for i = 1, #spots do
		local s = spots[i]
		for _ = 1, 2 do
			local a = rng:NextNumber(0, 6.28)
			local x, z = s[1] + math.cos(a) * 4, s[2] + math.sin(a) * 4
			if land.pathDistance(x, z) > 7.5 and land.flatDistance(x, z) > 2 and not (math.abs(x) < 50 and z > -150 and z < -92) and slope(x, z) < 6 then
				bush(i % 2 == 0 and far or parent, i % 3 == 0 and "Thicket" or "Fern", x, z, rng:NextNumber(0.6, 1))
			end
		end
	end
	-- живая изгородь вдоль построек: сбоку и сзади, вход и дорога остаются открыты
	for i, f in ipairs(land.flats) do
		local x0, z0 = f[1], f[2]
		for side = 0, 3 do
			local a = side * math.pi / 2
			local nx, nz = math.round(math.cos(a)), math.round(math.sin(a))
			local out, along = nx ~= 0 and f[3] or f[4], nx ~= 0 and f[4] or f[3]
			for t = -1, 1 do
				local k = t * (along - 2)
				local x, z = x0 + nx * (out + 2.6) - nz * k, z0 + nz * (out + 2.6) + nx * k
				-- перед постройки смотрит на замок или бухту, там не сажаем
				local facing = -(nx * x0 + nz * z0) / math.sqrt(x0 * x0 + z0 * z0)
				local bay, sea = land.shores(x, z)
				if facing < 0.6 and bay > 5 and sea > 5 and land.pathDistance(x, z) > 7 and slope(x, z) < 6 and land.flatDistance(x, z) > 1.5 then
					local kind = (i + side + t) % 4
					if kind == 0 then
						plant(parent, "Oleander", x, z, 4.6)
					elseif kind == 1 then
						bush(parent, "Banana", x, z, rng:NextNumber(0.8, 1.05))
					else
						bush(parent, kind == 2 and "Thicket" or "Fern", x, z, rng:NextNumber(0.7, 0.95))
					end
					table.insert(spots, { x, z, 2 })
				end
			end
		end
	end
	-- россыпь по лугам и холмам
	local n = 0
	for _ = 1, 6000 do
		local x, z = rng:NextNumber(-195, 195), rng:NextNumber(-300, 172)
		local bay, sea = land.shores(x, z)
		local h = land.ground(x, z) or -20
		if n < 260 and bay > 9 and sea > 9 and h > -0.5 and slope(x, z) < 5 and free(x, z, 1.8) then
			n += 1
			local folder, kind = n % 2 == 0 and far or parent, n % 8
			if kind == 0 then
				plant(folder, "Oleander", x, z, 5)
			elseif kind == 1 then
				plant(folder, "Maquis", x, z, 4.5)
			elseif kind == 2 then
				plant(folder, "Flowers", x, z, 2.4)
			elseif kind == 3 then
				bush(folder, "Banana", x, z, rng:NextNumber(0.8, 1.2))
			elseif kind < 6 then
				bush(folder, "Fern", x, z, rng:NextNumber(0.6, 1.1))
			elseif kind == 6 then
				bush(folder, "Thicket", x, z, rng:NextNumber(0.8, 1.2))
			else
				plant(folder, "Grass", x, z, 2.6)
			end
			table.insert(spots, { x, z, 1.8 })
		end
	end
end

-- коробка столкновений жилого дома: ширина, высота, глубина, сдвиг по z
local HOUSE_BOX = {
	ShackA = { 20, 11, 18, 0 }, ShackB = { 18, 21, 20, 0 }, Stilt = { 16, 16, 14, 2.6 }, Wreck = { 21, 20, 25, 0 },
	Round = { 19, 15, 19, 0 }, Forge = { 30, 11, 18, 0 }, Store = { 32, 11, 18, 0 },
}

local function village(ctx, parent)
	local land = ctx.land
	for _, h in ipairs(land.houses) do
		local cf, b = ctx.at(h[2], h[3], h[4]), HOUSE_BOX[h[1]]
		body(put(ctx, parent, h[1], cf * CFrame.new(0, 0.4, 0)), cf, b[1], b[2], b[3], 0, 0, b[4])
	end
	for i, l in ipairs(land.lamps) do
		lamp(ctx, parent, ctx.at(l[1], l[2], l[3]), i)
	end
	for _, f in ipairs(land.fires) do
		campfire(ctx, parent, f)
	end
	for _, n in ipairs({ { -30, -142, 6 }, { 108, -118, 80 }, { -92, -150, 160 }, { 88, -148, 200 } }) do
		local cf = ctx.at(n[1], n[2], n[3])
		body(put(ctx, parent, "Net", cf), cf, 14, 8, 0.6, 0, 0, 0)
	end
	for _, c in ipairs({ { 44, -126, 40 }, { -54, -98, 100 }, { 24, -120, 15 }, { 112, -164, 90 }, { 116, 4, 85 }, { -20, 126, 170 }, { 82, 122, 60 }, { -112, -100, 75 } }) do
		local cf = ctx.at(c[1], c[2], c[3])
		body(put(ctx, parent, "Cargo", cf), cf, 9, 5, 4)
	end
end

function PiratesLand.build(ctx, parent)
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
	tavern = { "Tavern", { { 27, 30, 25.4 } }, { { -1.2, 6.7, -15.8, 24, 2 } } },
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
