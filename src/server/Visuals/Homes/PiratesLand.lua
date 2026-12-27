-- ModuleScript "PiratesLand" -> Visuals.Homes
-- Город «Вольного Братства» на воде внутри скалы: настилы и мосты на сваях вокруг замка игрока, дома, причал с галеоном
-- у входа в пещеру, рощи на берегах и джунгли на макушке скалы.
-- Где что стоит — Shared.HomeWorlds.PiratesHome, живность, море и прибой на экране игрока — client/HomeLife/PiratesLife.
-- Модели Haven_* слеплены скриптами Blender (/mnt/project-files/blender-proba/gavan, список — tools/hdcloud/haven.json).
-- У моделей нет своих картинок: на все постройки одна общая, на порт с галеоном вторая, на скалы третья, на пальмы четвёртая (assets/materials/Haven*Skin, HarborSkin; надевает LobbyHD).
-- Столкновения дают невидимые коробки; пока HD-модель не загрузилась, коробка постройки видна вместо неё.

local Kit = require(script.Parent.Parent:WaitForChild("Kit"))
local HDModels = require(script.Parent.Parent:WaitForChild("HDModels"))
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
	StalA = { 18.05, 26.50, 18.14, 0.03, -24.00, -0.20 },
	StalB = { 15.66, 36.50, 12.44, 1.63, -34.00, -0.76 },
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

-- Чаша с большим огнём: жаровня на настиле или на свае в воде. cf — низ чаши
local function brazier(parent, cf, range, keep)
	local k = Kit.new(parent, cf)
	Kit.noShadow(k.tube(3.4, 1.5, 0, 0.7, 0, rgb(58, 50, 48), M.Metal))
	Kit.noShadow(k.tube(3.9, 0.4, 0, 1.4, 0, rgb(84, 68, 56), M.Metal))
	local ember = light(parent, cf * CFrame.new(0, 2.2, 0), 1.6, range, 2.4, keep)
	local fire = Instance.new("Fire")
	fire.Size, fire.Heat, fire.Color, fire.SecondaryColor = 8, 10, rgb(255, 150, 60), rgb(255, 90, 30)
	fire.Parent = ember
end

------------------------------------------------------------------
-- Настилы и мосты на сваях
------------------------------------------------------------------
local function decks(ctx, parent)
	local land = ctx.land
	-- кусок настила w на d из модели name (её размеры вдоль настила bw и bd); поручни-сваи по краям у самой модели
	local function piece(name, cf, w, d, bw, bd, opts)
		local b = SHAPE[name]
		return ctx.site(parent, "Haven_" .. name, cf * CFrame.new(0, b[5], 0), { b[1] * w / bw, b[2], b[3] * d / bd }, opts)
	end
	for i, s in ipairs(land.decks) do
		local cf = ctx.origin * CFrame.new(s[1], -0.02 - (i % 5) * 0.015, s[2]) * CFrame.Angles(0, math.rad(s[3]), 0)
		local w, d, site = s[4], s[5], nil
		if s[6] == "square" then
			for k = -1, 1 do
				site = piece("PierHead", cf * CFrame.new(k * w / 3, 0, 0), w / 3, d, 36, 24, { exact = true, shadow = true })
			end
		elseif s[6] == "head" or s[6] == "platform" then
			site = piece("PierHead", cf, w, d, 36, 24, { exact = true, shadow = true })
		else
			local n = math.round(d / 12)
			for k = 1, n do
				site = piece("Pier", cf * CFrame.new(0, 0, (k - 0.5) * d / n - d / 2), w, d / n, 12, 12, { exact = true, shadow = k % 2 == 0 })
			end
		end
		body(site, cf, w, 1.2, d, 0, -1.2)
	end
	-- настил замка: шесть сторон, доски вдоль граней, по краю брус, сваи и канат
	local from, edge = 70, land.castleDeck -- от края каменного пола двора: внахлёст доски и камень мерцали
	local k = Kit.new(parent, ctx.origin)
	local tan = math.tan(math.rad(30))
	local tones = { rgb(124, 90, 62), rgb(108, 77, 54), rgb(132, 97, 66), rgb(114, 82, 58) }
	for side = 0, 5 do
		local f = k.sub(0, 0, 0, 0, side * 60, 0)
		local rows = 6
		local step = (edge - from) / rows
		for r = 1, rows do
			local at = from + (r - 0.5) * step
			local board = Kit.solid(f.box(2 * (at + step / 2) * tan, 1, step - 0.12, 0, -0.5 - side % 2 * 0.04, -at, tones[(r + side) % 4 + 1], M.WoodPlanks))
			board.CastShadow = false
		end
		f.box(2 * edge * tan, 2, 1.6, 0, -1.3, -edge + 0.6, rgb(78, 55, 40), M.Wood)
		for r = 0, 3 do -- лаги под досками видны с воды
			Kit.noShadow(f.box(1.4, 1.4, edge - from + 6, (r - 1.5) * 24, -1.7, -(edge + from) / 2 + 4, rgb(70, 50, 38), M.Wood))
		end
		for r = -3, 3 do
			local x = r * 15.4
			f.tube(2.1, 22, x, -9.4, -edge + 1, rgb(86, 62, 46), M.Wood)
			if r ~= 0 then -- у середины грани мост
				Kit.noShadow(f.tube(1.5, 3, x, 1.5, -edge + 1, rgb(98, 72, 52), M.Wood))
				if r ~= -1 and r ~= 3 then
					local gap = r > 0 and 1 or -1
					if math.abs(r) < 3 then
						Kit.noShadow(f.box(15.4, 0.3, 0.3, x + gap * 7.7, 2.3, -edge + 1, Kit.C.rope, M.Fabric))
					end
				end
			end
		end
	end
	-- сходни в воду: упал с моста, подплыл и вышел пешком. TrussPart здесь не годится: плывущий герой в него
	-- упирается лёжа и лезть не начинает. x, z — где настил сходней кончается у моста, поворот — куда они спускаются
	local ramps = { { -5.9, -189.5, 90 }, { -5.9, -256, 90 }, { 5.9, -180, -90 }, { 8.6, -236, 180 } } -- последние вдоль моста: рядом галеон
	for i = 0, 5 do -- в пещере, вдоль внутреннего края кольца
		local x, z = land.polar(i * 60 + 45, 100.6)
		table.insert(ramps, { x, z, 180 - i * 60 - 45 + 90 })
	end
	local LONG, DROP = 14, 9
	local tilt, length = math.atan2(DROP, LONG), math.sqrt(LONG * LONG + DROP * DROP)
	for _, r in ipairs(ramps) do
		local top = ctx.origin * CFrame.new(r[1], 0, r[2]) * CFrame.Angles(0, math.rad(r[3]), 0)
		local landing = Kit.solid(Kit.newPart(parent, Vector3.new(5, 0.6, 3.4), top * CFrame.new(0, -0.3, 1.5), rgb(124, 90, 62), M.WoodPlanks))
		landing.Name = "RampTop"
		local slope = top * CFrame.Angles(-tilt, 0, 0)
		local plank = Kit.solid(Kit.newPart(parent, Vector3.new(5, 0.6, length), slope * CFrame.new(0, -0.3, -length / 2), rgb(132, 97, 66), M.WoodPlanks))
		plank.Name = "Ramp"
		for n = 1, 7 do -- набитые рейки, ходить не мешают
			Kit.noShadow(Kit.newPart(parent, Vector3.new(4.8, 0.2, 0.35), slope * CFrame.new(0, 0.05, -n * 2), WOOD, M.Wood))
		end
		for _, side in ipairs({ -1, 1 }) do
			Kit.noShadow(Kit.newPart(parent, Vector3.new(0.5, 0.9, length), slope * CFrame.new(side * 2.5, -0.4, -length / 2), rgb(86, 62, 46), M.Wood))
		end
	end
end

-- Образцы общих картинок в ReplicatedStorage: клиент Пиратов просит их ещё в лобби (PiratesLife),
-- иначе первые секунды причал и галеон стоят белыми
function PiratesLand.share()
	local storage, replicated = game:GetService("ServerStorage"), game:GetService("ReplicatedStorage")
	local folder = Instance.new("Folder")
	folder.Name = "HavenSkins"
	for _, name in ipairs({ "HarborSkin", "HavenSkin", "HavenRockSkin", "HavenPalmSkin" }) do
		local look = storage:FindFirstChild(name)
		if look then
			look:Clone().Parent = folder
		end
	end
	folder.Parent = replicated
end

local DECK, BOARD = 7.6, 11.9 -- палуба галеона и край трапа над бортом, от воды
local function port(ctx, parent)
	local land = ctx.land
	local head = ctx.origin * CFrame.new(land.pier.x, 0, land.pier.z)
	local crane = head * CFrame.new(-15, 0, 5) * CFrame.Angles(0, math.rad(90), 0)
	body(put(ctx, parent, "Crane", crane), crane, 2, 20, 2)
	for _, c in ipairs({ { -12, -8, 75 }, { 12, 9, 4 } }) do
		local cf = head * CFrame.new(c[1], 0, c[2]) * CFrame.Angles(0, math.rad(c[3]), 0)
		body(put(ctx, parent, "Cargo", cf), cf, 9, 5, 4)
	end

	-- галеон: по палубам можно ходить
	local ship = land.ship
	local cf = ctx.origin * CFrame.new(ship.x, land.water, ship.z) * CFrame.Angles(0, math.rad(ship.yaw), 0)
	local s = put(ctx, parent, "Ship", cf)
	s:SetAttribute("Bob", 0) -- качают его и лодки на экране игрока (PiratesLife)
	body(s, cf, 21, 12, 46, 0, -4.4, -2)
	body(s, cf, 18, 18, 22, 0, -4, 31)
	body(s, cf, 13, 15.4, 12, 0, -4, -30)
	for _, side in ipairs({ -1, 1 }) do -- борта; площадка трапа лежит на левом сверху
		body(s, cf, 0.8, 4, 42, side * 11.3, 7.6, -3)
	end
	-- с трапа на палубу и с палубы на корму ведут дощатые сходни: на ступенях герой с короткими ногами застревал
	local planks = { rgb(132, 97, 66), M.WoodPlanks }
	-- площадка выступает за борт: иначе борт торчал бы порогом сквозь верх трапа
	body(parent, cf, 5.6, 0.4, 5, -9.2, BOARD - 0.4, -16)
	HDModels.ramp(Kit.new(parent, cf * CFrame.Angles(0, math.rad(180), 0)), 3.2, 8, 0.4, DECK, 13.6, BOARD, planks)
	HDModels.ramp(Kit.new(parent, cf), 4, 5.6, 0.8, DECK, 20, 14, planks)
	for _, z in ipairs({ 29, 0, -24.5 }) do
		body(s, cf, 2, 56, 2, 0, 7, z)
	end
	light(parent, cf * CFrame.new(0, 24.4, 41.8), 0.9, 30, 2, true)
	light(parent, cf * CFrame.new(0, 12, 4), 0.4, 26, 1.4)
	-- трап с площадки причала на палубу, к проёму в борту
	local from = head * Vector3.new(4, -0.1, 0)
	local to = cf * Vector3.new(-11.9, BOARD - 0.2, -16)
	from = Vector3.new(from.X, from.Y, to.Z)
	local slope = CFrame.lookAt((from + to) / 2, to)
	local length = (to - from).Magnitude
	local plank = Kit.solid(Kit.newPart(parent, Vector3.new(4.4, 0.4, length), slope, rgb(150, 116, 80), M.Planks))
	plank.Name = "Gangway"
	for i = 1, math.floor(length / 2.1) do
		Kit.noShadow(Kit.newPart(parent, Vector3.new(4.4, 0.25, 0.3), slope * CFrame.new(0, 0.3, length / 2 - i * 2.1), WOOD, M.Wood))
	end
	-- лодки: x, z, поворот; у берега лежат на песке, остальные на воде
	local boats = { { -14, -240, 8 }, { 13, -160, -12 }, { -44, -186, 70 }, { -56, -240, 110 }, { 52, -226, 60 }, { -32, -264, 160 } }
	for i = 1, 11 do -- и в пещере, в просветах между настилами
		local x, z = land.polar(i * 30 + (i % 3 - 1) * 3, 130 + i % 2 * 9)
		table.insert(boats, { x, z, i * 47 })
	end
	for _, b in ipairs(boats) do
		local bed = land.ground(b[1], b[2])
		local wet = bed < land.water - 1
		local boat = put(ctx, parent, "Boat", ctx.origin * CFrame.new(b[1], wet and land.water - 0.8 or bed, b[2]) * CFrame.Angles(0, math.rad(b[3]), 0), 1.1)
		if wet then
			boat:SetAttribute("Bob", 1)
		end
	end
	-- пушки на площади смотрят на вход
	for _, x in ipairs({ -44, -24, 24, 44 }) do
		local at = ctx.at(x, -141, 0)
		body(ctx.site(parent, "Prop_Cannon", at, { 3.6, 4, 6.4 }, { shadow = true }), at, 3, 2.4, 5)
	end
end

------------------------------------------------------------------
-- Скалы: череп над входом, сталактиты, камни в воде и в море
------------------------------------------------------------------
local function rocks(ctx, parent)
	local land = ctx.land
	local function sea(x, z, yaw, y)
		return ctx.origin * CFrame.new(x, y or land.water, z) * CFrame.Angles(0, math.rad(yaw), 0)
	end
	local far = Instance.new("Folder")
	far.Name = "FarDetail"
	far.Parent = parent
	local skull = sea(0, land.face + 20, 0, land.mouth.top + 9)
	put(ctx, parent, "Skull", skull, 0.85)
	for _, side in ipairs({ -1, 1 }) do -- угли в глазницах
		local eye = light(parent, skull * CFrame.new(side * 7.8, 23.8, -4.2), 3, 34, 3, true)
		eye.Color, eye.Name = rgb(255, 128, 48), "Eye"
	end
	put(ctx, parent, "Arch", sea(-150, -384, 24), 1.5)
	put(ctx, parent, "Stack", sea(-96, -352, 30), 1.2)
	put(ctx, parent, "Stack", sea(128, -356, 80), 1.4)
	put(ctx, far, "Stack", sea(190, -420, 160), 2)
	put(ctx, far, "Stack", sea(-250, -330, 20), 1.7)
	for i, r in ipairs({ { 200, -168, 0.8 }, { -205, -160, 0.8 }, { -230, -60, 1 }, { 236, -40, 1 }, { 226, 90, 0.9 }, { -214, 110, 1 } }) do
		put(ctx, i > 2 and far or parent, "Cliff", sea(r[1], r[2], math.deg(math.atan2(-r[1], -r[2]))), r[3])
	end
	local rng = Random.new(17)
	-- сталактиты: y ищем по самим клеткам рельефа, свод там неровный
	local function hang(folder, x, z, s, name)
		local from = land.vault(x, z)
		for y = from - 14, from + 16, 2 do
			local m, fill = land.cell(x, y, z)
			if m ~= "Air" and m ~= "Water" and fill > 0.5 then
				put(ctx, folder, name, sea(x, z, rng:NextNumber(0, 360), y + 0.5), s, { shadow = false })
				return
			end
		end
	end
	for i = -6, 6 do -- бахрома над входом: по краям длиннее, посередине не мешает мачтам
		local x = i * 8.2 + rng:NextNumber(-2, 2)
		hang(parent, x, land.face + rng:NextNumber(14, 24), 0.6 + math.abs(i) * 0.07, i % 2 == 0 and "StalB" or "StalA")
		hang(parent, x * 0.92 + 4, land.face + rng:NextNumber(32, 46), rng:NextNumber(0.7, 1), i % 2 == 0 and "StalA" or "StalB")
	end
	local hung = {}
	for _ = 1, 400 do
		local x, z = land.polar(rng:NextNumber(0, 360), rng:NextNumber(24, 160))
		local r, ok = math.sqrt(x * x + z * z), #hung < 46 and land.vault(x, z) < 130
		for _, h in ipairs(hung) do
			ok = ok and (h[1] - x) ^ 2 + (h[2] - z) ^ 2 > 21 ^ 2
		end
		if ok then
			table.insert(hung, { x, z })
			-- над кольцом мостов пролетает камера облёта: там короче
			hang(#hung % 3 == 0 and far or parent, x, z, r < 124 and rng:NextNumber(0.55, 0.85) or rng:NextNumber(0.9, 1.5), #hung % 2 == 0 and "StalA" or "StalB")
		end
	end
	-- каменные зубы из воды у стен пещеры
	for i = 0, 11 do
		local x, z = land.polar(i * 30 + rng:NextNumber(-7, 7), rng:NextNumber(166, 172))
		if z > -110 then
			put(ctx, parent, "Stack", sea(x, z, i * 77), rng:NextNumber(0.45, 0.75), { shadow = false })
		end
	end
	local n = 0
	for _ = 1, 900 do
		local x, z = rng:NextNumber(-206, 206), rng:NextNumber(-296, -186)
		local e = land.shore(x, z)
		if n < 26 and e > -7 and e < 4 and math.abs(z + 208) > 10 and land.pathDistance(x, z) > 9 and land.flatDistance(x, z) > 5 then
			n += 1
			put(ctx, parent, "Boulder", ctx.origin * CFrame.new(x, land.ground(x, z) - 0.4 - ctx.sink(x, z, 2), z) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0), rng:NextNumber(0.35, 0.85), { shadow = false })
		end
	end
end

------------------------------------------------------------------
-- Зелень: роща у лесопилки, берега, джунгли на макушке скалы
------------------------------------------------------------------
local function greenery(ctx, parent)
	local land = ctx.land
	local far = Instance.new("Folder")
	far.Name = "FarDetail"
	far.Parent = parent
	local rng = Random.new(5)
	local spots = {}
	local function free(x, z, gap)
		if land.shore(x, z) < 6 or land.flatDistance(x, z) < gap or z > -196 and land.crest(x, z) > -2 or math.abs(z + 208) < 8 and math.abs(x) < 72 then
			return false
		end
		for _, s in ipairs(spots) do
			if (x - s[1]) ^ 2 + (z - s[2]) ^ 2 < (gap + s[3]) ^ 2 then
				return false
			end
		end
		return land.pathDistance(x, z) > 4.5 + gap / 2
	end
	local function ground(x, z)
		return ctx.origin * CFrame.new(x, land.ground(x, z) - 0.15 - ctx.sink(x, z, 1.4), z) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0)
	end
	local function plant(folder, name, cf, h)
		ctx.site(folder, "Green_" .. name, cf, { h * 3, h, h * 3 }, {})
	end
	local function palm(folder, cf, s, trunk)
		local site = put(ctx, folder, ({ "PalmA", "PalmB", "PalmC" })[rng:NextInteger(1, 3)], cf * CFrame.new(0, -0.5, 0), s, { shadow = trunk })
		if trunk then
			Kit.solid(Kit.new(site, cf).tube(1.6 * s, 9, 0, 4.5, 0, Kit.C.bark, M.Wood))
		end
	end
	-- роща: пальмы кольцом вокруг лесопилки, остальные реже по берегам
	local mill, near = land.sawmill, 0
	for i = 1, 2600 do
		local grove = i < 1300
		local x, z
		if grove then
			local a, r = rng:NextNumber(0, 6.28), rng:NextNumber(17, 52)
			x, z = mill.x + math.cos(a) * r, mill.z + math.sin(a) * r
		else
			x, z = rng:NextNumber(48, 208), rng:NextNumber(-296, -190)
			x = i % 3 == 0 and -x or x
		end
		if near < (grove and 30 or 52) and free(x, z, grove and 2.6 or 5) then
			near += 1
			palm(parent, ground(x, z), rng:NextNumber(0.8, 1.2), true)
			table.insert(spots, { x, z, grove and 3 or 5 })
		end
	end
	local n = 0
	for _ = 1, 7000 do
		local x, z = rng:NextNumber(-208, 208), rng:NextNumber(-296, -186)
		if n < 230 and free(x, z, 1.2) then
			n += 1
			local folder, kind, cf = n % 2 == 0 and far or parent, n % 8, ground(x, z)
			if kind == 0 then
				plant(folder, "Oleander", cf, 5)
			elseif kind == 1 then
				plant(folder, "Flowers", cf, 2.4)
			elseif kind < 4 then
				put(ctx, folder, "Banana", cf, rng:NextNumber(0.8, 1.2), {})
			elseif kind < 6 then
				put(ctx, folder, "Fern", cf, rng:NextNumber(0.6, 1.1), {})
			else
				put(ctx, folder, "Thicket", cf, rng:NextNumber(0.8, 1.3), {})
			end
			table.insert(spots, { x, z, 1.8 })
		end
	end
	-- макушка скалы и край пролома в своде
	local top = 0
	for i = 1, 1500 do
		local x, z = land.polar(rng:NextNumber(0, 360), rng:NextNumber(20, 205))
		if i < 90 then -- гуще над входом: эту кромку видно с причала
			x, z = rng:NextNumber(-110, 110), rng:NextNumber(-178, -158)
		end
		local y = land.crest(x, z)
		local steep = math.abs(land.crest(x + 3, z) - y) + math.abs(land.crest(x, z + 3) - y)
		if top < 130 and y > 84 and steep < 6 and land.vault(x, z) < y - 8 then
			top += 1
			local cf = ctx.origin * CFrame.new(x, y - 1.6, z) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0)
			local folder = top % 3 == 0 and parent or far
			if top % 5 < 3 then
				palm(folder, cf, rng:NextNumber(0.9, 1.5), false)
			else
				put(ctx, folder, top % 2 == 0 and "Thicket" or "Banana", cf, rng:NextNumber(1.4, 2.2), {})
			end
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
	for i, l in ipairs(land.lamps) do
		lamp(ctx, parent, ctx.at(l[1], l[2], l[3]), i)
	end
	-- гирлянды огоньков между лампами кольца: провисают над мостами
	local colors = { rgb(255, 196, 112), rgb(255, 120, 72), rgb(120, 214, 190) }
	for i = 1, 10 do
		local a, b = land.lamps[i], land.lamps[i + 1]
		local function at(t)
			return ctx.origin * Vector3.new(a[1] + (b[1] - a[1]) * t, 10.4 - 12 * t * (1 - t), a[2] + (b[2] - a[2]) * t)
		end
		for n = 1, 6 do
			local p, q = at((n - 1) / 6), at(n / 6)
			Kit.noShadow(Kit.newPart(parent, Vector3.new(0.14, 0.14, (q - p).Magnitude), CFrame.lookAt((p + q) / 2, q), rgb(70, 54, 44), M.Fabric))
			if n < 6 then
				Kit.noShadow(Kit.newPart(parent, Vector3.new(0.8, 1, 0.8), CFrame.new(q - Vector3.new(0, 0.5, 0)), colors[(i + n) % 3 + 1], M.Neon, Enum.PartType.Ball))
			end
		end
	end
	for _, f in ipairs(land.fires) do
		brazier(parent, ctx.at(f[1], f[2]) * CFrame.new(0, 0.1, 0), 34, true)
	end
	-- факелы: жаровни на сваях у стен пещеры и по бокам от входа
	local torches = { { -50, -178 }, { 50, -178 }, { -45, -160 }, { 43, -160 } }
	for i = 1, 11 do
		local x, z = land.polar(i * 30, 154)
		table.insert(torches, { x, z })
	end
	for i, t in ipairs(torches) do
		local cf = ctx.origin * CFrame.new(t[1], 9, t[2])
		local k = Kit.new(parent, cf)
		k.tube(1.6, 29, 0, -14.5, 0, rgb(86, 62, 46), M.Wood)
		for r = 0, 2 do
			Kit.noShadow(k.box(0.5, 5, 0.5, math.cos(r * 2.09) * 1.3, -1.6, math.sin(r * 2.09) * 1.3, rgb(58, 50, 48), M.Metal))
		end
		brazier(parent, cf, 46, i % 4 == 0)
	end
	-- сети и груз на краях настилов
	for _, a in ipairs({ 26, 92, 150, -26, -92, -150 }) do
		local x, z = land.polar(a, 116)
		local cf = ctx.origin * CFrame.new(x, 0, z) * CFrame.Angles(0, math.rad(180 - a), 0)
		if land.height(x, z) == 0 then
			body(put(ctx, parent, "Cargo", cf, 0.8), cf, 7, 4, 3)
		end
	end
	for _, c in ipairs({ { 47, -132, 90 }, { -47, -130, 90 }, { 74, -196, 60 }, { -76, -196, 20 }, { 136, -240, 10 } }) do
		local cf = ctx.at(c[1], c[2], c[3])
		body(put(ctx, parent, "Cargo", cf), cf, 9, 5, 4)
	end
	for _, n in ipairs({ { 96, -198, 5 }, { -70, -236, 120 } }) do
		local cf = ctx.at(n[1], n[2], n[3])
		body(put(ctx, parent, "Net", cf), cf, 14, 8, 0.6, 0, 0, 0)
	end
end

-- Дом номер i на своём помосте: появляется вместе с купленными зданиями (Homes.village)
function PiratesLand.house(ctx, i, parent)
	local h = ctx.land.houses[i]
	local cf, b = ctx.at(h[2], h[3], h[4]), HOUSE_BOX[h[1]]
	body(put(ctx, parent, h[1], cf * CFrame.new(0, 0.4, 0)), cf, b[1], b[2], b[3], 0, 0, b[4])
end

function PiratesLand.build(ctx, parent)
	decks(ctx, parent)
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

PiratesLand.share()

return PiratesLand
