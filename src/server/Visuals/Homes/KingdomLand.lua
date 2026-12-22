-- ModuleScript "KingdomLand" -> Visuals.Homes
-- База Королевства: модели острова. Что где стоит, описывает Shared.HomeWorlds.KingdomHome.
-- Замок, дома и фонтан — модели лобби (Lobby_*), здания острова — Home_* (tools/hdcloud/island.json, одна картинка IslandSkin),
-- растения — Green_*, как в LobbyGreen. Каждая модель — заготовка LobbyHD.site, столкновения держат невидимые коробки.
-- Телефон: дальние растения и мелочь лежат в папке FarDetail, лёгкая графика их не рисует.

local Visuals = script.Parent and script.Parent.Parent
local Kit = require(Visuals:WaitForChild("Kit"))
local Castle = require(Visuals:WaitForChild("Castle"))
local LobbySurface = require(Visuals:WaitForChild("LobbySurface"))
local M, C = Kit.Mat, Kit.C

local Land = {}

local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end
local STONE = rgb(206, 184, 144)
local PAVING, CURB = rgb(206, 190, 160), rgb(188, 168, 132)

------------------------------------------------------------------
-- Кисти
------------------------------------------------------------------
-- Невидимая твёрдая коробка: по ней ходят и в неё упираются. y — низ коробки в рамке cf
local function block(parent, cf, w, h, d, x, y, z)
	local p = Kit.solid(Kit.newPart(parent, Vector3.new(w, h, d), cf * CFrame.new(x or 0, (y or 0) + h / 2, z or 0), CURB, M.Limestone))
	p.Name = "Solid"
	p.Transparency = 1
	p.CastShadow = false
	return p
end

local function lamp(part, color, brightness, range, keep)
	local l = Instance.new("PointLight")
	l.Color, l.Brightness, l.Range, l.Shadows = color, brightness, range, false
	if keep then
		l:SetAttribute("KeepInLite", true)
	end
	l.Parent = part
	return l
end
local WARM = rgb(255, 190, 110)

-- Набор для одной постройки: site ставит модели, plant — растения высотой h
local function brush(ctx, parent)
	local b = { near = parent, far = Instance.new("Folder") }
	b.far.Name = "FarDetail"
	b.far.Parent = parent
	function b.model(name, cf, box, opts, where)
		opts = opts or {}
		if opts.exact == nil then
			opts.exact = true
		end
		return ctx.site(where or parent, name, cf, box, opts)
	end
	function b.prop(name, x, z, yaw, w, h, d, where)
		return ctx.site(where or parent, "Prop_" .. name, ctx.at(x, z, yaw), { w, h, d }, {})
	end
	function b.plant(name, x, z, h, turn, where, shadow)
		return ctx.site(where or parent, "Green_" .. name, ctx.at(x, z, turn) * CFrame.new(0, -0.25, 0), { h * 3, h, h * 3 }, shadow and { shadow = true } or {})
	end
	-- ковёр зелени w × h: cf — середина нижнего края, -Z наружу
	function b.climb(name, cf, w, h)
		return ctx.site(parent, "Green_" .. name, cf * CFrame.new(0, 0, -1), { w, h, 2.2 }, { exact = true })
	end
	return b
end

------------------------------------------------------------------
-- Замок: задняя сторона с калиткой, за стенами главная башня
------------------------------------------------------------------
local WALL = { { 31, 0 }, { 84, 2 }, { 128, 34 }, { 138, 92 } } -- вершины кольца от ворот вправо: x, глубина за воротами

local function castle(ctx, b)
	local gate = ctx.land.gate
	local y = ctx.land.height(gate.x, gate.z)
	local frame = ctx.origin * CFrame.new(gate.x, y, gate.z + 8)
	local dark = rgb(146, 140, 130)
	local function tower(x, z, d, h)
		b.model("Lobby_CastleTower", frame * CFrame.new(x, 0, z), { d * 1.15, h + d * 1.25, d * 1.15 }, { base = 24, baseColor = dark })
	end
	for _, s in ipairs({ -1, 1 }) do
		tower(s * WALL[1][1], WALL[1][2], 30, 104)
		for i = 1, #WALL - 1 do
			local p, q = Vector3.new(s * WALL[i][1], 0, WALL[i][2]), Vector3.new(s * WALL[i + 1][1], 0, WALL[i + 1][2])
			local mid, along = (p + q) / 2, q - p
			local out = Vector3.new(along.Z, 0, -along.X) * s -- наружу, от главной башни
			b.model("Lobby_CastleWall", frame * CFrame.lookAt(mid, mid + out), { along.Magnitude, 58, 12 }, { base = 24, baseColor = dark })
			tower(q.X, q.Z, i == 2 and 30 or 26, i == 2 and 112 or 88)
		end
		b.model("Lobby_Banner", frame * CFrame.new(s * 31, 12, -17.9), { 11, 35, 1.2 })
	end
	tower(-62, 84, 24, 140)
	tower(66, 108, 26, 150)
	b.model("Lobby_Gatehouse", frame, { 32, 88, 14 }, {})
	b.model("Lobby_Crest", frame * CFrame.new(0, 46, -7.6), { 13, 13, 1.2 })
	-- закрытые створки в проёме
	local k = Kit.new(b.near, frame)
	for _, s in ipairs({ -1, 1 }) do
		k.box(9.6, 33, 1.2, s * 4.8, 16.5, -2, rgb(98, 66, 42), M.Planks)
		for _, h in ipairs({ 4, 14, 24 }) do
			Kit.noShadow(k.box(9.2, 1.3, 1.6, s * 4.8, h, -2, rgb(58, 58, 62), M.Metal))
		end
		Kit.noShadow(k.tube(2, 1.8, s * 1.4, 11, -2, C.gold, M.Metal, 90))
	end
	-- главная башня на холме, к острову она стоит задней стороной
	b.model("Lobby_Keep", frame * CFrame.new(0, 14, 88) * CFrame.Angles(0, math.pi, 0), { 114, 226, 65 }, { base = 24, baseColor = dark })
	-- жаровни у ворот
	for _, s in ipairs({ -1, 1 }) do
		b.prop("Brazier", s * 20, 144, 0, 4.4, 6.6, 4.4)
		local coal = Kit.noShadow(Kit.new(b.near, ctx.at(s * 20, 144)).ball(1.4, 0, 5.2, 0, C.fire, M.Neon))
		local fire = Instance.new("Fire")
		fire.Size, fire.Heat = 6, 8
		fire.Parent = coal
		lamp(coal, WARM, 1.6, 26)
	end
	-- зелень под стенами и плющ на них
	for _, s in ipairs({ -1, 1 }) do
		b.climb("Ivy", frame * CFrame.new(s * 58, 0, -5.4), 30, 27)
		b.climb("Bougain", frame * CFrame.new(s * 72, 14, -5), 16, 14)
		for i, x in ipairs({ 46, 56, 68, 80, 92 }) do
			b.plant(i % 2 == 0 and "Oleander" or "Maquis", s * x, 146 + (i > 3 and (i - 3) * 5 or 0), 6 + i % 3, i * 70)
		end
	end
end

------------------------------------------------------------------
-- Площадь деревни
------------------------------------------------------------------
local HOUSE = { 21.5, 38, 19 }

local function village(ctx, b)
	local land, P = ctx.land, ctx.land.plaza
	local mid = ctx.at(P.x, P.z)
	local k = Kit.new(b.near, mid)
	Kit.noShadow(Kit.solid(k.tube(92, 1.2, 0, -0.42, 0, PAVING, M.Pavement)))
	Kit.noShadow(Kit.solid(k.tube(95, 1, 0, -0.45, 0, CURB, M.Limestone)))
	b.model("Lobby_Floor", mid * CFrame.new(0, 0.19, 0), { 91, 0.2, 91 }) -- та же брусчатка, что на площади лобби
	b.model("Lobby_Fountain", mid * CFrame.new(0, 0.15, 0), { 33, 10.4, 33 }, { shadow = true })
	-- вода в чаше, струи и рыцарь на постаменте
	local pool = Kit.noShadow(k.tube(30, 0.3, 0, 1.75, 0, rgb(72, 160, 170), M.Glass))
	pool.Transparency = 0.25
	for i = 0, 5 do
		local a = math.rad(i * 60 + 30)
		local jet = Instance.new("ParticleEmitter")
		jet.Rate, jet.Lifetime, jet.Speed = 9, NumberRange.new(0.9, 1.1), NumberRange.new(9, 10)
		jet.Acceleration, jet.SpreadAngle = Vector3.new(0, -20, 0), Vector2.new(3, 3)
		jet.Size, jet.Transparency = NumberSequence.new(0.5, 1), NumberSequence.new(0.35, 1)
		jet.Color = ColorSequence.new(rgb(225, 244, 250))
		jet.Parent = Kit.noShadow(k.box(0.4, 0.2, 0.4, math.sin(a) * 12.8, 1.9, math.cos(a) * 12.8, STONE, M.Limestone))
	end
	local K = 0.44 -- статуя лобби в уменьшенном виде, лицом ко входу
	b.model("Lobby_Knight", mid * CFrame.new(0.33 * K, 10.4 - 0.08 * K, -1.67 * K), { 22.57 * K, 46.1 * K, 13.77 * K }, { shadow = true })
	for _, t in ipairs({ { 33, 2 }, { 14, 10 } }) do
		local p = Kit.noShadow(Kit.solid(k.tube(t[1], t[2], 0, t[2] / 2, 0, CURB, M.Limestone)))
		p.Transparency = 1
	end
	for i = 0, 7 do
		local a = math.rad(i * 45 + 22.5)
		local x, z = P.x + math.sin(a) * 43.5, P.z + math.cos(a) * 43.5
		local cf = ctx.at(x, z, i * 45 + 22.5)
		b.model("Lobby_Lamp", cf, { 3.2, 12.8, 2.8 }, { shadow = true })
		local post = Kit.solid(Kit.new(b.near, cf).tube(1, 9, 0, 4.5, 0, C.iron, M.Metal))
		if i % 2 == 0 then
			lamp(post, WARM, 0.9, 24)
		end
	end
	for _, h in ipairs(land.houses) do
		local cf = ctx.at(h.x, h.z, h.yaw)
		b.model(h.n == 1 and "Lobby_House" or "Lobby_House_" .. h.n, cf, HOUSE, { shadow = true, base = 5 })
		block(b.near, cf, 18, 30, 15.5)
		b.climb("Bougain", cf * CFrame.new(-7.4, 0, -7.6), 6.5, 11)
		for _, s in ipairs({ -1, 1 }) do
			local p = cf * CFrame.new(s * 6.5, 0, -10.4)
			local l = ctx.origin:PointToObjectSpace(p.Position)
			b.plant(s > 0 and "Lavender" or "Flowers", l.X, l.Z, s > 0 and 2.8 or 2.2, h.x)
		end
	end
	-- беседка под бугенвиллеей и колодец
	b.model("Home_Pergola", ctx.at(-34, -76, 40), { 15.2, 11.2, 10.4 }, { shadow = true })
	local roof = ctx.at(-34, -76, 40) * CFrame.new(0, 11.2, -5.4) * CFrame.Angles(math.rad(90), 0, 0)
	b.climb("Bougain", roof, 15, 10.6)
	for _, x in ipairs({ -6, 0, 6 }) do
		for _, z in ipairs({ -3.5, 3.5 }) do
			block(b.near, ctx.at(-34, -76, 40), 1.6, 9, 1.6, x, 0, z)
		end
	end
	b.prop("Well", 24, -54, 30, 7, 8, 7)
	block(b.near, ctx.at(24, -54), 5, 3, 5)
	b.prop("Signpost", 9, -58, 200, 3.4, 8, 3.4)
	b.prop("Cart", 66, -14, 60, 8, 5.5, 10)
end

------------------------------------------------------------------
-- Тренировочный двор по сторонам аллеи
------------------------------------------------------------------
local function yard(ctx, b)
	local land = ctx.land
	for _, d in ipairs(land.dummies) do
		Castle.trainingDummy(Kit.new(b.near, ctx.at(d[1], d[2], 180)))
	end
	for _, t in ipairs(land.targets) do
		Castle.archeryTarget(Kit.new(b.near, ctx.at(t[1], t[2], 180)))
	end
	for _, r in ipairs({ { 52, 58, 90 }, { 52, 74, 90 }, { -18, 78, 90 } }) do
		b.prop("WeaponRack", r[1], r[2], r[3], 7, 5.5, 3)
	end
	for i, x in ipairs({ -56, -48, -40, -32, -24 }) do
		b.prop(i % 2 == 0 and "HayBale_2" or "HayBale", x, 52 - i % 2, i * 13, 5.4, 3.6, 4)
	end
	-- низкие каменные стенки двора: проход остаётся со стороны аллеи
	for _, w in ipairs({ { 60, 56, 90 }, { 60, 68, 90 }, { 60, 80, 90 }, { 60, 92, 90 }, { 53, 98, 0 }, { 41, 98, 0 }, { 29, 98, 0 },
		{ -62, 62, 90 }, { -62, 74, 90 }, { -62, 86, 90 }, { -55, 92, 0 }, { -43, 92, 0 } }) do
		b.wall(w[1], w[2], w[3])
	end
end

------------------------------------------------------------------
-- Огороды и виноградники
------------------------------------------------------------------
local function gardens(ctx, b)
	-- грядки на западе: ряды между тропинками
	for i = 0, 3 do
		for j = 0, 2 do
			local x, z = -116 + j * 13.4 + (i % 2) * 1.2, -38 + i * 9
			if not (x > -100 and z < -30) then
				b.model((i + j) % 2 == 0 and "Home_Bed" or "Home_Bed_2", ctx.at(x, z, 0), { 10.3, (i + j) % 2 == 0 and 1.95 or 4, 4.6 }, { base = 1.5 })
				block(b.near, ctx.at(x, z), 10.3, 1.4, 4.6, 0, -0.6)
			end
		end
	end
	-- второй огород за тропинкой, ближе к морю
	for i = 0, 3 do
		for j = 0, 1 do
			local x, z = -166 + j * 14, -18 + i * 10
			b.model((i + j) % 2 == 0 and "Home_Bed_2" or "Home_Bed", ctx.at(x, z, 0), { 10.3, (i + j) % 2 == 0 and 4 or 1.95, 4.6 }, { base = 1.5 })
			block(b.near, ctx.at(x, z), 10.3, 1.4, 4.6, 0, -0.6)
		end
	end
	for _, w in ipairs({ { -175, -14, 90 }, { -175, -2, 90 }, { -175, 10, 90 }, { -166, 21, 0 }, { -154, 21, 0 } }) do
		b.wall(w[1], w[2], w[3])
	end
	b.prop("Scarecrow", -159, -26, 200, 5, 8, 3)
	b.prop("Scarecrow", -121, -8, 60, 5, 8, 3)
	b.prop("Pumpkin", -112, 4, 20, 3, 2.4, 3)
	b.prop("Pumpkin_2", -108, 6, 120, 2.4, 2, 2.4)
	b.prop("Haystack", -146, -50, 0, 9, 8, 9)
	b.prop("Cart", -140, -14, 200, 8, 5.5, 10)
	for _, w in ipairs({ { -123, -44, 90 }, { -118, -52, 0 }, { -106, -52, 0 }, { -84, -20, 90 }, { -86, 16, 40 } }) do
		b.wall(w[1], w[2], w[3])
	end
	-- виноградник на склоне за винодельней: ряды поперёк склона
	for i = 0, 4 do
		for j = 0, 3 do
			local x, z = 138 + j * 13, 46 + i * 8
			if ctx.land.inland(x, z) > 24 then
				local a, c = ctx.land.height(x - 5, z), ctx.land.height(x + 5, z)
				local cf = ctx.at(x, z) * CFrame.Angles(0, 0, math.atan2(c - a, 10))
				b.model("Home_Vines", cf * CFrame.new(0, -0.3, 0), { 12, 5.2, 1.9 }, {}, j > 1 and b.far or nil)
				block(b.near, cf, 12, 4, 1)
			end
		end
	end
end

------------------------------------------------------------------
-- Бухта рыбака
------------------------------------------------------------------
local function harbor(ctx, b)
	local land = ctx.land
	local function sea(x, z, yaw, y)
		return ctx.at(x, z, yaw, land.water + (y or 0))
	end
	-- причал: пять звеньев от берега и площадка поперёк в конце. Настил на 3 стада выше воды
	local X, DECK = -84, land.water + 3
	local function deck(x, z, yaw)
		local cf = ctx.at(x, z, yaw, DECK - 10.2)
		b.model("Home_Pier", cf, { 12, 11.9, 8.8 }, { shadow = true })
		block(b.near, cf, 12, 1, 8, 0, 9.05)
	end
	for i = 0, 4 do
		deck(X, -128 - i * 12, 90)
	end
	deck(X - 10, -178, 0)
	deck(X + 10, -178, 0)
	-- сход с берега на настил
	local ramp = Kit.new(b.near, ctx.at(X, -118.5, 0))
	local rise = land.height(X, -116) - DECK
	Kit.solid(ramp.box(7.6, 0.8, 9, 0, DECK - land.height(X, -118.5) + rise / 2 - 0.4, 0, rgb(150, 106, 66), M.Planks, -math.deg(math.atan2(rise, 9))))
	-- дом рыбака, лодки, снасти
	local hut = ctx.at(-124, -114, -30)
	b.model("Home_FisherHut", hut, { 18.4, 16.7, 14.5 }, { shadow = true, base = 4 })
	block(b.near, hut, 14.5, 12, 11, 1, 0)
	for i, s in ipairs({ { -70, -166, 200 }, { -102, -152, 14 }, { -50, -178, 120 } }) do
		local cf = sea(s[1], s[2], s[3], -0.75)
		local boat = b.model("Home_Boat", cf, { 5.4, 16.65, 17.5 }, { shadow = true })
		boat:SetAttribute("Bob", i) -- качает клиент: HomeLife.KingdomLife
	end
	b.prop("Rowboat", -56, -128, 40, 5.4, 3, 11)
	b.prop("Anchor", -72, -116, 20, 4, 5, 2)
	for i, p in ipairs({ { -96, -118 }, { -98.6, -117 }, { -97, -114.6 }, { -106, -122 } }) do
		b.prop(i % 2 == 0 and "Crate" or "Barrel", p[1], p[2], i * 40, 2.8, 3, 2.8)
	end
	for i, p in ipairs({ { X - 13, -176, "Barrel" }, { X + 13.5, -180, "Crate" }, { X + 11.4, -181, "Crate_2" } }) do
		ctx.site(b.near, "Prop_" .. p[3], ctx.at(p[1], p[2], i * 25, DECK), { 2.4, 2.6, 2.4 }, {})
	end
	for _, z in ipairs({ -134, -172 }) do -- фонари на причале
		local cf = ctx.at(X + 3.6, z, 90, DECK)
		b.model("Lobby_Lamp", cf, { 2.2, 9, 1.9 })
		local bulb = Kit.new(b.near, cf).ball(0.5, 0, 7.4, 0, C.glow, M.Neon)
		lamp(Kit.noShadow(bulb), WARM, 1.1, 22, z == -172)
	end
	-- камни и тростник у берега, скалы в море
	for i, p in ipairs({ { -134, -160, 9 }, { -28, -172, 8 }, { -140, -176, 13 }, { 92, -178, 9 }, { 128, -156, 11 }, { -20, -190, 12 } }) do
		b.prop("Rocks_" .. (i % 2 + 2), p[1], p[2], i * 67, p[3], p[3] * 0.7, p[3])
	end
	for i, p in ipairs({ { -46, -146 }, { -40, -154 }, { -122, -150 }, { -128, -156 }, { -44, -138 } }) do
		b.prop(i % 2 == 0 and "Reeds" or "Reeds_2", p[1], p[2], i * 50, 5, 5.5, 5)
	end
end

-- Море за куском рельефа и островки на горизонте. База соседнего игрока стоит в 1200 стадах, поэтому плита уже этого
local function horizon(ctx, b)
	local sea = Kit.newPart(b.near, Vector3.new(1190, 1, 1190), ctx.at(0, 0, 0, ctx.land.water - 1.2), rgb(54, 126, 142), M.Smooth)
	sea.Name = "Sea"
	sea.CastShadow = false
	for i, p in ipairs({ { -430, -260, 120 }, { -340, -420, 84 }, { 130, -470, 110 }, { 420, -330, 130 }, { 470, 120, 100 }, { -480, 160, 110 } }) do
		local cf = ctx.at(p[1], p[2], i * 77, ctx.land.water - 8)
		b.model("Prop_Rocks_" .. (i % 2 + 2), cf, { p[3], p[3] * 0.42, p[3] * 0.8 }, { exact = true })
		for j = 1, 3 do
			local t = cf * CFrame.new((j - 2) * p[3] * 0.17, p[3] * (j == 2 and 0.36 or 0.27), (j % 2) * 6)
			ctx.site(b.far, j == 2 and "Green_PineFar" or "Green_CypressFar", t, { 90, 24, 90 }, {})
		end
	end
end

------------------------------------------------------------------
-- Природа
------------------------------------------------------------------
local TREE = { Olive = 15, Cypress = 27, Pine = 25, Maquis = 7, Oleander = 5.5 }

local function nature(ctx, b)
	local land = ctx.land
	local rng = Random.new(1821)
	local taken = {} -- занятые круги: x, z, радиус
	local function take(x, z, r)
		table.insert(taken, { x, z, r })
	end
	take(land.plaza.x, land.plaza.z, 50)
	take(0, -92, 20)
	take(0, 76, 14)
	take(42, 76, 26)
	take(-44, 70, 26)
	take(-122, -114, 15) -- дом рыбака
	take(-34, -76, 11)
	take(-106, -24, 28) -- огороды
	take(-160, -2, 24)
	take(158, 62, 32) -- виноградник
	take(land.trials.x, land.trials.z, 13)
	for _, s in ipairs(land.siege) do
		take(s[1], s[2], 11)
	end
	for _, h in ipairs(land.houses) do
		take(h.x, h.z, 14)
	end
	for _, p in ipairs(land.plots) do
		take(p.x, p.z, math.sqrt(p.w ^ 2 + p.d ^ 2) / 2 + 2)
	end
	for _, n in ipairs(land.nodes) do
		take(n[1], n[2], 5)
	end
	local function free(x, z, r)
		for _, t in ipairs(taken) do
			if (x - t[1]) ^ 2 + (z - t[2]) ^ 2 < (t[3] + r) ^ 2 then
				return false
			end
		end
		return land.pathDistance(x, z) > r
	end
	local function tree(name, x, z, h, where)
		b.plant(name, x, z, h, rng:NextNumber(0, 360), where, not string.find(name, "Far"))
		take(x, z, (name == "Cypress" or name == "CypressFar") and 3.5 or name == "Maquis" and 3 or 6.5)
		if not string.find(name, "Far") and name ~= "Maquis" and name ~= "Oleander" then
			local trunk = Kit.solid(Kit.new(b.near, ctx.at(x, z)).tube(1.6, 9, 0, 4.5, 0, C.bark, M.Wood))
			trunk.Transparency = 1
			trunk.CastShadow = false
		end
	end
	-- аллея кипарисов к воротам замка, лаванда между ними
	for z = 20, 132, 14 do
		for _, s in ipairs({ -1, 1 }) do
			if z < 54 or z > 98 then
				tree("Cypress", s * 10.5, z, 25 * rng:NextNumber(0.92, 1.08))
			end
			b.plant("Lavender", s * 7.2, z + 7, 2.7, z * 9)
		end
	end
	-- оливы у площади
	for _, p in ipairs({ { -24, -64 }, { 34, -66 }, { 44, 22 }, { -30, 30 }, { 30, 32 }, { -76, -28 }, { 74, -30 } }) do
		if free(p[1], p[2], 1) then
			tree("Olive", p[1], p[2], 15 * rng:NextNumber(0.95, 1.2))
		end
	end
	-- рощи: по сетке со сдвигом, у обрывов сосны, в глубине оливы и кипарисы, под стенами замка гуще
	local n = 0
	for gx = -252, 252, 14.5 do
		for gz = -190, 290, 14.5 do
			local x, z = gx + rng:NextNumber(-6, 6), gz + rng:NextNumber(-6, 6)
			local d = land.inland(x, z)
			local q = rng:NextNumber()
			local grove = math.noise(x / 60 + 3.7, z / 60 - 8.1)
			local beach = land.height(x, z) < -3
			local out = z > 138 or math.abs(x) > 226 -- за краем, туда не дойти
			local inCastle = z > 146 and math.abs(x) < 134
			if d > 10 and not beach and not inCastle and q < 0.62 + grove and free(x, z, 6) then
				n += 1
				local kind = d < 34 and (q < 0.3 and "Pine" or "Maquis") or q < 0.3 and "Olive" or q < 0.48 and "Cypress" or q < 0.66 and "Pine" or "Maquis"
				if out then
					tree(kind .. "Far", x, z, TREE[kind] * rng:NextNumber(0.9, 1.3), n % 2 == 0 and b.far or nil)
				else
					tree(kind, x, z, TREE[kind] * rng:NextNumber(0.8, 1.2), kind == "Maquis" and n % 2 == 0 and b.far or nil)
				end
			end
		end
	end
	-- цветы и трава вдоль тропинок
	for _, p in ipairs(land.paths) do
		for i = 2, #p - 1 do
			local a, c = Vector3.new(p[i][1], 0, p[i][2]), Vector3.new(p[i + 1][1], 0, p[i + 1][2])
			local dir, len = (c - a).Unit, (c - a).Magnitude
			for t = 4, len - 3, 7 do
				local s = rng:NextNumber() < 0.5 and -1 or 1
				local at = a + dir * t + Vector3.new(-dir.Z, 0, dir.X) * s * (p[1] / 2 + rng:NextNumber(1.6, 3.4))
				if land.height(at.X, at.Z) > -3 and free(at.X, at.Z, 0.6) then
					local q = rng:NextNumber()
					local name = q < 0.34 and "Lavender" or q < 0.72 and "Flowers" or q < 0.9 and "Grass" or "Oleander"
					b.plant(name, at.X, at.Z, name == "Oleander" and 5 or rng:NextNumber(2, 3), t * 40, q > 0.5 and b.far or nil)
				end
			end
		end
	end
	-- полянки цветов и лаванды на лугах
	for _ = 1, 26 do
		local cx, cz = rng:NextNumber(-190, 190), rng:NextNumber(-150, 130)
		local name = rng:NextNumber() < 0.5 and "Flowers" or "Lavender"
		if land.inland(cx, cz) > 30 then
			for i = 1, 6 do
				local x, z = cx + rng:NextNumber(-7, 7), cz + rng:NextNumber(-7, 7)
				if free(x, z, 0.5) then
					b.plant(name, x, z, rng:NextNumber(2, 2.9), i * 61, i % 2 == 0 and b.far or nil)
				end
			end
		end
	end
	-- валуны на склонах
	for i = 1, 22 do
		local x, z = rng:NextNumber(-220, 220), rng:NextNumber(-170, 140)
		if land.inland(x, z) > 8 and free(x, z, 4) then
			local s = rng:NextNumber(3, 7)
			b.prop(i % 3 == 0 and "Rocks" or "Rocks_" .. (i % 3 + 1), x, z, i * 49, s, s * 0.7, s)
			take(x, z, s / 2)
		end
	end
end

------------------------------------------------------------------
-- Договор: build, building
------------------------------------------------------------------
function Land.build(ctx, parent)
	local b = brush(ctx, parent)
	function b.wall(x, z, yaw) -- звено каменной ограды длиной 12, по склону наклоняется
		local cf = ctx.at(x, z, yaw)
		local p, q = (cf * CFrame.new(-6, 0, 0)).Position, (cf * CFrame.new(6, 0, 0)).Position
		p, q = ctx.origin:PointToObjectSpace(p), ctx.origin:PointToObjectSpace(q)
		cf *= CFrame.Angles(0, 0, math.atan2(ctx.land.height(q.X, q.Z) - ctx.land.height(p.X, p.Z), 12))
		b.model("Home_StoneWall", cf * CFrame.new(0, -0.3, 0), { 12, 3.15, 2.1 }, { shadow = true })
		block(b.near, cf, 12, 2.8, 1.8)
	end
	horizon(ctx, b)
	castle(ctx, b)
	village(ctx, b)
	yard(ctx, b)
	gardens(ctx, b)
	harbor(ctx, b)
	nature(ctx, b)
	LobbySurface.apply(parent)
end

-- Здания на продажу: модель, габарит, твёрдые коробки { w, h, d, x, y, z } и своё дополнение
local BUILDINGS = {
	market = { "Home_Market", { 27.2, 9.3, 8.5 }, { { 26.6, 3.4, 4, 0, 0, -1.6 }, { 26.6, 0.4, 6, 0, 8, -1 } } },
	forge = { "Home_Forge", { 24.8, 20.2, 18.9 }, { { 21, 9, 1.4, 0, 0, 7 }, { 1.4, 9, 14, -10.6, 0, 0 }, { 1.4, 9, 14, 10.6, 0, 0 }, { 6.4, 9, 5.2, -5.6, 0, 4 } }, function(k)
		-- изнанку крыши движок не рисует: изнутри видно дощатый потолок
		k.box(21, 0.3, 14, 0, 9.3, 0, rgb(104, 72, 46), M.Planks)
		local fire = Kit.noShadow(k.box(3.6, 0.3, 2.6, -5.6, 3.7, 4, C.fire, M.Neon))
		lamp(fire, rgb(255, 140, 60), 2.4, 24, true)
		local smoke = Instance.new("ParticleEmitter")
		smoke.Rate, smoke.Lifetime, smoke.Speed = 1.6, NumberRange.new(5, 8), NumberRange.new(2, 3)
		smoke.Size, smoke.Transparency = NumberSequence.new(2, 8), NumberSequence.new(0.5, 1)
		smoke.Color, smoke.Acceleration = ColorSequence.new(rgb(150, 142, 136)), Vector3.new(0.5, 0.1, 0.3)
		smoke.Parent = Kit.noShadow(k.box(1, 0.2, 1, -5.6, 20, 4.2, C.dark, M.Slate))
	end },
	stable = { "Home_Stable", { 33, 15.7, 22.2 }, { { 30, 10, 15, 0, 0, 1.4 } } },
	winery = { "Home_Winery", { 26.8, 20.25, 22.75 }, { { 24, 13, 16, 0, 0, 1.4 }, { 8, 5, 4, -6, 0, -9.6 } } },
	chapel = { "Home_Chapel", { 16.8, 28.8, 23.5 }, { { 15.2, 1.2, 21.2, 0, 0, 0.85 }, { 14, 14, 20, 0, 1.2, 0.85 } } },
	mill = { "Home_Mill", { 18, 35, 19.9 }, { { 15, 24, 15, 0, 0, 0.95 } }, function(_, frame, ctx, holder)
		-- крылья отдельной моделью: крутит клиент (HomeLife.KingdomLife)
		local sails = ctx.site(holder, "Home_Sails", frame * CFrame.new(0, 24.6 - 13, -9.5), { 26, 26, 2.1 }, { exact = true })
		sails:SetAttribute("Spin", true)
	end },
	lighthouse = { "Home_Lighthouse", { 16.8, 49.6, 19.6 }, { { 13, 40, 13, 0, 0, 1.4 }, { 16, 3, 16, 0, 0, 1.4 } }, function(k)
		local fire = Kit.noShadow(k.ball(3, 0, 40, 1.4, rgb(255, 226, 150), M.Neon))
		fire.Name = "Beacon"
		lamp(fire, rgb(255, 214, 140), 3, 48, true)
	end },
}
Land.BUILDINGS = BUILDINGS

function Land.building(ctx, plot, frame, parent)
	local e = BUILDINGS[plot.id]
	ctx.site(parent, e[1], frame, e[2], { exact = true, shadow = true, base = 3 })
	for _, s in ipairs(e[3]) do
		block(parent, frame, s[1], s[2], s[3], s[4], s[5], s[6])
	end
	if e[4] then
		e[4](Kit.new(parent, frame), frame, ctx, parent)
	end
end

return Land
