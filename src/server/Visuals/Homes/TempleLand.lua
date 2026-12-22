-- ModuleScript "TempleLand" -> Visuals.Homes
-- Монастырь Ордена Нефритового Лотоса в Гималаях (docs/home-worlds.md). Где что стоит — Shared.HomeWorlds.TempleHome.
-- Модели Lotus_* сделаны скриптами Blender (/mnt/project-files/blender-proba/lotos): одна картинка на все постройки
-- (LotusSkin, со свечением окон и фонарей) и одна на горы (LotusRockSkin). Пока они не загрузились, стоят простые
-- детали; невидимыми они же остаются потом твёрдыми стенами.
-- Снег, порывы и ореолы огней рисует клиент: HomeLife/TempleLife.

local Kit = require(script.Parent.Parent:WaitForChild("Kit"))
local Mat = Kit.Mat

local TempleLand = {}

local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end
local JADE, LACQUER, STONE, SNOW = rgb(38, 116, 98), rgb(150, 42, 36), rgb(142, 146, 156), rgb(232, 240, 250)
local PAPER, GOLD, PINE = rgb(255, 186, 96), rgb(214, 164, 62), rgb(30, 72, 62)
local FIRE, FLAME = rgb(255, 170, 90), rgb(255, 146, 52)
local GLOW = rgb(110, 240, 180)

-- Размеры моделей: ширина, высота, глубина и сдвиг середины подошвы от своей точки (tools: shapes.py рядом со скриптами Blender)
local SHAPES = {
	Banner = { 5.00, 20.50, 1.10, 0.00, -5.00, 0.00 },
	BellTower = { 26.57, 45.90, 31.49, 0.00, 0.00, -2.46 },
	Brazier = { 4.50, 5.60, 4.50, 0.00, 0.00, 0.00 },
	Bridge = { 16.91, 10.80, 16.12, 0.01, -5.60, 0.06 },
	Cells = { 39.86, 25.80, 21.63, 0.00, 0.00, -0.88 },
	Shrine = { 23.57, 34.70, 24.99, 0.00, 0.00, -0.71 },
	Store = { 25.03, 34.20, 22.52, 0.00, 0.00, -0.74 },
	Stupa = { 24.40, 33.10, 30.40, 0.00, 0.00, -3.00 },
	Flags = { 39.70, 2.30, 0.04, -0.05, -2.30, 0.00 },
	Flower = { 22.00, 14.21, 22.00, 0.00, 0.00, 0.00 },
	Forge = { 30.57, 34.00, 25.99, 0.00, 0.00, -1.21 },
	Garden = { 30.57, 17.40, 29.29, 0.00, 0.00, -1.36 },
	Gate = { 38.06, 34.60, 10.52, 0.00, 0.00, 0.00 },
	Hall = { 27.57, 37.60, 29.99, 0.00, 0.00, -2.21 },
	Icefall = { 31.28, 58.50, 12.35, 0.00, -58.50, -2.55 },
	Lantern = { 2.38, 3.00, 2.44, 0.06, -3.00, 0.00 },
	Library = { 26.57, 58.30, 30.49, 0.00, 0.00, -1.96 },
	Pagoda = { 21.37, 51.40, 21.37, 0.00, 0.00, 0.00 },
	Pave = { 24.00, 0.00, 24.00, 0.00, 0.00, 0.00 },
	Peak_1 = { 245.14, 188.77, 249.52, -6.06, 1.23, -2.85 },
	Peak_2 = { 270.03, 149.78, 265.67, 6.53, 0.22, -2.35 },
	Peak_3 = { 203.95, 218.68, 204.42, -2.68, 1.32, -6.46 },
	Pier = { 13.20, 48.20, 8.20, 0.00, -53.60, 0.00 },
	Pine_1 = { 21.68, 30.34, 21.68, -0.05, 0.00, -0.04 },
	Pine_2 = { 16.41, 23.03, 16.64, 0.03, 0.00, -0.26 },
	Pine_3 = { 23.01, 37.57, 22.88, -0.27, 0.00, -0.27 },
	Rail = { 16.12, 5.20, 1.07, -0.06, 0.00, 0.00 },
	Rock_1 = { 13.16, 6.58, 9.71, -0.08, -1.81, 0.11 },
	Rock_2 = { 8.45, 8.33, 10.82, -0.18, -2.24, -0.36 },
	Spire_1 = { 27.64, 92.00, 29.55, -0.20, -90.68, -0.36 },
	Spire_2 = { 17.87, 71.45, 19.07, -0.14, -70.42, 0.06 },
	Stable = { 34.37, 26.70, 24.08, 0.00, 0.00, -0.36 },
	TeaHouse = { 30.71, 28.00, 27.85, 0.00, 0.00, -1.07 },
	MoonCheek = { 3.70, 12.70, 12.55, 0.00, -3.40, -6.28 },
	MoonLantern = { 4.60, 8.80, 3.98, 0.00, 0.00, 0.00 },
	MoonStairs = { 36.00, 6.00, 12.00, 0.00, 0.00, -6.00 },
	MoonTower = { 70.40, 125.80, 71.66, 0.00, 0.00, -3.37 },
	Frost_1 = { 52.09, 46.34, 46.63, 2.46, -0.98, -0.55 },
	Frost_2 = { 46.44, 38.65, 43.86, -1.55, -1.04, 7.33 },
	Wall = { 16.00, 6.20, 2.20, 0.00, 0.00, 1.10 },
	Wheels = { 14.20, 6.20, 2.60, 0.00, 0.00, 0.00 },
}

-- Заготовка под HD-модель Lotus_<name> в её родном размере × scale; frame — своя точка модели
local function put(ctx, parent, name, frame, opts, scale)
	local s = SHAPES[name]
	scale = scale or 1
	local o = { exact = true }
	for key, value in pairs(opts or {}) do
		o[key] = value
	end
	return ctx.site(parent, "Lotus_" .. name, frame * CFrame.new(s[4] * scale, s[5] * scale, s[6] * scale), { s[1] * scale, math.max(s[2] * scale, 0.05), s[3] * scale }, o)
end

local function kit(site, frame)
	return Kit.new(site, frame)
end

-- Наклонная твёрдая плита под ступенями: низ у z = z0 на высоте y0, верх у z = z1 на высоте y1
local function ramp(k, w, z0, y0, z1, y1)
	local dz, dy = z1 - z0, y1 - y0
	local len = math.sqrt(dz * dz + dy * dy)
	local a = math.deg(math.atan2(dy, dz))
	Kit.solid(k.box(w, 1, len, 0, (y0 + y1) / 2 - 0.5 / math.cos(math.rad(a)), (z0 + z1) / 2, STONE, Mat.Slate, -a, 0, 0))
end

-- Простой ярус крыши: снег сверху, нефритовая черепица снизу
local function roof(k, w, d, y, h)
	k.box(w, 1, d, 0, y, 0, JADE, Mat.RoofTiles)
	k.box(w * 0.74, h * 0.5, d * 0.74, 0, y + h * 0.25, 0, JADE, Mat.RoofTiles)
	Kit.noShadow(k.box(w * 0.44, h * 0.5, d * 0.44, 0, y + h * 0.7, 0, SNOW, Mat.Smooth))
end

-- Дом с цоколем, стенами и крыльцом. p: w, d цоколь; h его высота; bw, bd, bh стены; roofs = { { w, d, y, высота }, ... }
local function house(k, p)
	Kit.solid(k.box(p.w, p.h, p.d, 0, p.h / 2, 0, STONE, Mat.Slate))
	ramp(k, p.stairs or 8, -(p.d / 2 + 2 * p.h + 0.2), 0, -p.d / 2, p.h)
	if p.bw then
		Kit.solid(k.box(p.bw, p.bh, p.bd, 0, p.h + p.bh / 2, 0, LACQUER, Mat.Wood))
		Kit.noShadow(k.box(p.bw * 0.7, p.bh * 0.4, 0.2, 0, p.h + p.bh * 0.55, -p.bd / 2 - 0.1, PAPER, Mat.Neon))
	end
	for _, r in ipairs(p.roofs) do
		roof(k, r[1], r[2], r[3], r[4])
	end
end

-- Тёплый свет из окон и дверей: без теней, в лёгкой графике гаснет
local function glow(k, x, y, z, range, brightness, color, keep)
	local p = Kit.noShadow(k.box(0.2, 0.2, 0.2, x, y, z, color or FIRE, Mat.Smooth))
	p.Name = "Glow"
	p.Transparency = 1
	local l = Instance.new("PointLight")
	l.Color = color or FIRE
	l.Range = range
	l.Brightness = brightness
	l.Shadows = false
	if keep then
		l:SetAttribute("KeepInLite", true)
	end
	l.Parent = p
	return l
end

------------------------------------------------------------------
-- Чаша с огнём
------------------------------------------------------------------
local function torch(ctx, parent, t)
	local frame = ctx.at(t[1], t[2], 0, t.y)
	local site = put(ctx, parent, "Brazier", frame, { shadow = true })
	local k = kit(site, frame)
	Kit.solid(k.tube(2.8, 3.4, 0, 1.7, 0, STONE, Mat.Slate))
	k.tube(4.2, 1.6, 0, 4.5, 0, GOLD, Mat.Metal)
	-- пламя стоит отдельно от заготовки: HD-модель его не прячет
	local f = Kit.new(parent, frame)
	local y = ctx.land.FLAME
	for i, s in ipairs({ { 1.7, 0.2, FLAME }, { 1.1, 1.0, rgb(255, 190, 90) }, { 0.6, 1.8, rgb(255, 226, 150) } }) do
		local core = Kit.noShadow(f.ball(s[1], 0, y + s[2], 0, s[3], Mat.Neon))
		core.Name = "Flame" .. i
		core.Transparency = 0.15
	end
	local l = glow(f, 0, y + 1.6, 0, t.low and 18 or 24, t.low and 0.4 or 1.2, FIRE, t.key)
	local fire = Instance.new("ParticleEmitter")
	fire.Name = "Fire"
	fire.Texture = "rbxasset://textures/particles/fire_main.dds"
	fire.Color = ColorSequence.new(rgb(255, 214, 130), rgb(255, 96, 30))
	fire.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2.2), NumberSequenceKeypoint.new(1, 0.3) })
	fire.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) })
	fire.LightEmission = 0.9
	fire.LightInfluence = 0
	fire.Lifetime = NumberRange.new(0.4, 0.8)
	fire.Rate = 16
	fire.Speed = NumberRange.new(4, 7)
	fire.SpreadAngle = Vector2.new(14, 14)
	fire.Acceleration = Vector3.new(7, 2, 0) -- ветер бури сносит пламя
	fire.Rotation = NumberRange.new(0, 360)
	fire.Parent = l.Parent
end

------------------------------------------------------------------
-- Флажки на верёвке между двумя точками мира, с провисанием
------------------------------------------------------------------
local function flags(ctx, parent, a, b, sag)
	local mid = (a + b) / 2 - Vector3.new(0, sag, 0)
	for _, seg in ipairs({ { a, mid }, { mid, b } }) do
		local d = seg[2] - seg[1]
		local frame = CFrame.lookAt((seg[1] + seg[2]) / 2, seg[2]) * CFrame.Angles(0, math.rad(90), 0) -- верёвка вдоль x
		local s = d.Magnitude / 40
		local shape = SHAPES.Flags
		local site = ctx.site(parent, "Lotus_Flags", frame * CFrame.new(0, -shape[2], 0), { 40 * s, shape[2], 0.05 }, { exact = true })
		local rope = Kit.noShadow(Kit.new(parent, frame).box(d.Magnitude, 0.22, 0.22, 0, 0, 0, rgb(120, 96, 70), Mat.Fabric))
		rope.Name = "Rope"
		local k = kit(site, frame)
		for i = -2, 2 do
			Kit.noShadow(k.box(3 * s, 2, 0.1, i * 7 * s, -1.1, 0, ({ rgb(52, 92, 180), SNOW, rgb(196, 48, 42), rgb(52, 140, 84), rgb(236, 180, 52) })[i + 3], Mat.Fabric))
		end
	end
end

------------------------------------------------------------------
-- Части монастыря
------------------------------------------------------------------
local function bridge(ctx, parent)
	for i = 0, 2 do
		local z = -154 - i * 16
		local frame = ctx.at(0, z, 0, 0)
		local site = put(ctx, parent, "Bridge", frame, { shadow = true })
		local k = kit(site, frame)
		Kit.solid(k.box(16, 5, 16, 0, -2.5, 0, STONE, Mat.Slate))
		for _, s in ipairs({ -1, 1 }) do
			Kit.solid(k.box(1, 3.2, 16, s * 7.3, 1.6, 0, STONE, Mat.Slate))
		end
	end
	for _, z in ipairs({ -162, -178 }) do
		local frame = ctx.at(0, z, 0, 0)
		local k = kit(put(ctx, parent, "Pier", frame), frame)
		k.box(12, 48, 7, 0, -29.6, 0, STONE, Mat.Slate)
		for i = 1, 2 do -- опоры уходят в пропасть
			local low = frame * CFrame.new(0, -47.5 * i, 0)
			kit(put(ctx, parent, "Pier", low), low).box(12, 48, 7, 0, -29.6, 0, STONE, Mat.Slate)
		end
	end
end

local function gate(ctx, parent)
	local frame = ctx.at(0, -140, 0)
	local site = put(ctx, parent, "Gate", frame, { shadow = true })
	local k = kit(site, frame)
	for _, x in ipairs({ -15, -7.5, 7.5, 15 }) do
		Kit.solid(k.tube(2.4, math.abs(x) > 10 and 16 or 21, x, math.abs(x) > 10 and 8 or 10.5, 0, LACQUER, Mat.Wood))
	end
	k.box(16, 3, 1.6, 0, 16.5, 0, JADE, Mat.Wood)
	roof(k, 21, 9, 21, 6)
	for _, s in ipairs({ -1, 1 }) do
		roof(k.sub(s * 12.4, 0, 0), 12, 7.5, 15.5, 4)
	end
	glow(Kit.new(parent, frame), 0, 12, 0, 24, 0.3, PAPER)
end

-- Боковые подъёмы на террасы: та же модель, что у парадной лестницы, только уже, со светом под кромками
local function stairs(ctx, parent, x, z, yaw, y, flights)
	for i = 0, flights - 1 do
		-- своя точка марша — верх нижней ступени, подъём уходит назад (+z рамки) на 12, вверх на 6
		local frame = ctx.at(x, z, yaw, y) * CFrame.new(0, 6 * i, 12 * i)
		local site = ctx.site(parent, "Lotus_MoonStairs", frame * CFrame.new(0, 0, 6), { 24, 6, 12 }, { exact = true })
		ramp(kit(site, frame), 24, 0, 0.35, 12, 6.1)
	end
	-- каменные щёки лестницы со снегом сверху: закрывают бок насыпи
	local k = Kit.new(parent, ctx.at(x, z, yaw, y))
	local run, rise = 12 * flights, 6 * flights
	local len, a = math.sqrt(run * run + rise * rise), math.deg(math.atan2(rise, run))
	for _, s in ipairs({ -1, 1 }) do
		local cheek = k.sub(s * 12.7, rise / 2 + 0.6, run / 2, -a, 0, 0)
		Kit.solid(cheek.box(1.6, 9, len, 0, -3, 0, STONE, Mat.Slate))
		Kit.noShadow(cheek.box(1.9, 0.5, len + 0.2, 0, 1.6, 0, SNOW, Mat.Smooth))
	end
end

local function lotus(ctx, parent)
	local frame = ctx.at(0, -113, 0)
	local site = put(ctx, parent, "Flower", frame, { shadow = true })
	local k = kit(site, frame)
	Kit.solid(k.tube(21, 3.2, 0, 1.6, 0, STONE, Mat.Slate))
	Kit.solid(k.tube(7, 8, 0, 6.5, 0, JADE, Mat.Smooth))
	for i = 0, 7 do
		k.sub(0, 3, 0, 0, i * 45, 0).box(3.4, 7, 0.5, 0, 3, -4.6, GLOW:Lerp(JADE, 0.5), Mat.Smooth, -38, 0, 0)
	end
	glow(Kit.new(parent, frame), 0, 9, 0, 40, 2, GLOW, true).Name = "LotusLight"
end

-- Парадная лестница к храму: под кромками ступеней свет, по бокам наклонные стенки с тумбами под фонари
local function grandStairs(ctx, parent, z, flights)
	for i = 0, flights - 1 do
		-- у моделей начало координат на верхнем краю марша, поэтому сдвиг на 12 вперёд
		local frame = ctx.at(0, z, 0, 6 * i) * CFrame.new(0, 0, 12 * i)
		local top = frame * CFrame.new(0, 0, 12)
		ramp(kit(put(ctx, parent, "MoonStairs", top), frame), 36, 0, 0.35, 12, 6.1)
		for _, s in ipairs({ -1, 1 }) do
			local side = frame * CFrame.new(s * 19.5, 0, 0)
			local k = kit(put(ctx, parent, "MoonCheek", top * CFrame.new(s * 19.5, 0, 0), { shadow = true }), side)
			Kit.solid(k.sub(0, 4, 7.4, -26.6, 0, 0).box(2.6, 7.4, 10.6, 0, -1, 0, STONE, Mat.Slate))
			Kit.solid(k.box(3.4, 9, 3.4, 0, 1.2, 1.3, STONE, Mat.Slate))
		end
	end
end

local function lanterns(ctx, parent)
	for _, t in ipairs(ctx.land.lanterns) do
		local frame = ctx.at(t[1], t[2], 0, t[3])
		local k = kit(put(ctx, parent, "MoonLantern", frame, { shadow = true }), frame)
		Kit.solid(k.tube(1.8, 4.4, 0, 2.2, 0, STONE, Mat.Slate))
		k.tube(4.4, 1.4, 0, 6.8, 0, STONE, Mat.Slate)
		Kit.noShadow(k.tube(1.8, 1.4, 0, 5.4, 0, PAPER, Mat.Neon))
		if t.light then
			glow(Kit.new(parent, frame), 0, 5.4, 0, 22, 1.3, PAPER)
		end
	end
end

-- Храм: красная пагода в пять ярусов на широком цоколе
local TIERS = { { 60, 60, 20.8, 8 }, { 52, 52, 40, 7 }, { 45, 45, 58, 6 }, { 39, 39, 75, 6 }, { 33.5, 33.5, 91, 9 } } -- крыши: ширина, глубина, низ, высота
local function temple(ctx, parent)
	local frame = ctx.at(0, ctx.land.TEMPLE.z, 0, ctx.land.TEMPLE.y)
	local site = put(ctx, parent, "MoonTower", frame, { shadow = true })
	local k = kit(site, frame)
	house(k, { w = 70, d = 54, h = 6, bw = 36, bd = 32, bh = 14, stairs = 20, roofs = TIERS })
	for i = 2, 5 do
		local w, y0, y1 = TIERS[i][1] * 0.55, TIERS[i - 1][3], TIERS[i][3]
		k.box(w, y1 - y0, w, 0, (y0 + y1) / 2, 0, LACQUER, Mat.Wood)
		Kit.noShadow(k.box(w * 0.7, 4, 0.2, 0, y1 - 5, -w / 2 - 0.1, PAPER, Mat.Neon))
	end
	k.tube(1.6, 26, 0, 113, 0, GOLD, Mat.Metal)
	for _, z in ipairs({ -22.5, 22.5 }) do -- колонны галереи: между ними можно пройти, напротив двери колонн нет
		for _, x in ipairs({ -26, -17.5, -9, 9, 17.5, 26 }) do
			Kit.solid(k.tube(1.6, 14, x, 13, z, LACQUER, Mat.Wood))
		end
	end
	local g = Kit.new(parent, frame)
	for _, x in ipairs({ -17, 0, 17 }) do
		glow(g, x, 15, -26, 26, 1.8, PAPER, x == 0)
	end
	-- снизу подсвечены карнизы верхних ярусов
	glow(g, 0, 34, -20, 30, 1.8, PAPER)
	glow(g, 0, 68, -16, 30, 1.8, PAPER)
	glow(g, 0, 122, 0, 40, 2, GLOW)
end

local function pagoda(ctx, parent, frame, scale, solid)
	local site = put(ctx, parent, "Pagoda", frame, { shadow = solid }, scale)
	local k = Kit.new(site, frame, scale)
	local body = k.box(16, 5, 16, 0, 2.5, 0, STONE, Mat.Slate)
	local walls = k.box(11, 34, 11, 0, 22, 0, LACQUER, Mat.Wood)
	if solid then
		Kit.solid(body)
		Kit.solid(walls)
	end
	for i = 0, 2 do
		Kit.noShadow(k.box(9, 3, 11.2, 0, 10 + i * 11, 0, PAPER, Mat.Neon))
		roof(k, 19 - i, 19 - i, 14 + i * 11.2, i == 2 and 8 or 4)
	end
end

-- Точка на круге вокруг замка: угол a в градусах от передних ворот, радиус r. Третье число — поворот лицом к замку
local function around(a, r)
	local x, z = r * math.sin(math.rad(a)), -r * math.cos(math.rad(a))
	return x, z, math.deg(math.atan2(x, z))
end

local function yard(ctx, parent)
	-- плиты у врат и лотоса, у подъёмов, на верхней террасе и на уступе; под снегом по краям земля
	local spots = { { 0, 163 }, { -24, 163 }, { 24, 163 }, { 0, -206 }, { 0, -230 } }
	for ix = -1.5, 1.5 do
		table.insert(spots, { ix * 24, -134 })
		table.insert(spots, { ix * 24, -110 })
	end
	for _, s in ipairs({ -1, 1 }) do
		table.insert(spots, { s * 82, -88 })
		table.insert(spots, { s * 123, 34 })
	end
	for i, s in ipairs(spots) do
		local frame = ctx.at(s[1], s[2], (i % 4) * 90) * CFrame.new(0, 0.12 + (i % 3) * 0.03, 0) -- соседние плиты не в одной плоскости
		local site = put(ctx, parent, "Pave", frame)
		Kit.noShadow(kit(site, frame).box(24, 0.2, 24, 0, -0.12, 0, rgb(128, 134, 148), Mat.Slate))
	end

	local function wall(frame, rows)
		for i = 0, rows - 1 do
			local f = frame * CFrame.new(0, i * 6, 0)
			Kit.solid(kit(put(ctx, parent, "Wall", f), f).box(16, 6, 1.6, 0, 3, 0.8, STONE, Mat.Slate))
		end
	end
	local function rail(frame)
		Kit.solid(kit(put(ctx, parent, "Rail", frame), frame).box(16, 3.2, 0.9, 0, 1.6, 0, STONE, Mat.Slate))
	end
	for _, s in ipairs({ -1, 1 }) do
		-- подпорная стенка террас: кладка стоит на полпути между площадками, ближе к верхней её закрыл бы склон
		for _, a in ipairs({ 82, 90.5, 98, 120.5, 129, 137.5, 146, 154.5, 163, 168.5 }) do
			local x, z, yaw = around(s * a, 106.4)
			wall(ctx.at(x, z, yaw, 0), 1)
		end
		for _, a in ipairs({ 82, 90, 98, 121, 129, 137, 145, 153, 161 }) do
			local x, z, yaw = around(s * a, 115.6)
			rail(ctx.at(x, z, yaw, 6))
		end
		for _, x in ipairs({ 28, 44, 60, 68 }) do
			wall(ctx.at(s * x, 148.2, 0, 6), 3)
		end
		for x = 16, 96, 16 do
			wall(ctx.at(s * x, -146.4, 0, -6), 1)
			rail(ctx.at(s * x, -144.6, 0, 0))
		end
		-- край закругляется за углом уступа
		for _, a in ipairs({ -6, 30, 66, 102 }) do
			local dx, dz = math.sin(math.rad(s * a)), -math.cos(math.rad(a))
			wall(ctx.at(s * 114 + dx * 28.2, -118 + dz * 28.2, -s * a, -6), 1)
			rail(ctx.at(s * 114 + dx * 26, -118 + dz * 26, -s * a, 0))
		end
		for _, x in ipairs({ 32, 48, 62 }) do
			rail(ctx.at(s * x, 151.6, 0, 24))
		end
		local f = ctx.at(s * 66, 160, s * 90)
		local k = kit(put(ctx, parent, "Wheels", f, { shadow = true }), f)
		Kit.solid(k.box(14, 6, 2, 0, 3, 0, GOLD, Mat.Metal))
		-- знамёна у лестницы, на уступе и у подъёмов
		for _, b in ipairs({ { 33, 104, 0, 6 }, { 20, -207, 0 }, { 117, 17, s * 90 } }) do
			local g = ctx.at(s * b[1], b[2], b[3]) * CFrame.new(0, 5, 0)
			local bk = kit(put(ctx, parent, "Banner", g, { shadow = true }), g)
			bk.tube(0.5, 20, 0, 5, 0, LACQUER, Mat.Wood)
			bk.box(4, 14, 0.2, 0, 7.5, -0.2, JADE, Mat.Fabric)
		end
	end
end

-- Дома монастыря, все разные, по кругу вокруг замка. Появляются вместе с купленными зданиями (Homes.village), последней — пагода на углу над обрывом
local HOUSES = {
	{ "Cells", -122, 142, { w = 34, d = 15, h = 2, bw = 30, bd = 9, bh = 8, roofs = { { 37, 17, 10.6, 7 } } } },
	{ "Stupa", -149, 142, { w = 24, d = 24, h = 3, bw = 13, bd = 13, bh = 13, roofs = {} } },
	{ "Store", 122, 142, { w = 20, d = 18, h = 1.4, stairs = 7, bw = 15, bd = 11, bh = 13, roofs = { { 22, 18, 15, 11 } } } },
	{ "Shrine", 149, 142, { w = 18, d = 18, h = 2, roofs = { { 21, 21, 13, 3.4 }, { 15, 15, 20, 7 } } } },
}
function TempleLand.house(ctx, i, parent)
	local h = HOUSES[i]
	if not h then
		pagoda(ctx, parent, ctx.at(114, -118, 136), 1, true)
		return
	end
	local x, z, yaw = around(h[2], h[3])
	local frame = ctx.at(x, z, yaw)
	local k = kit(put(ctx, parent, h[1], frame, { shadow = true }), frame)
	house(k, h[4])
	if h[1] == "Shrine" then
		for n = 0, 3 do
			Kit.solid(k.tube(1.6, 11, n % 2 == 0 and 6.4 or -6.4, 7.5, n < 2 and 6.4 or -6.4, LACQUER, Mat.Wood))
		end
		Kit.solid(k.box(10, 6, 2, 0, 5, 4.4, GOLD, Mat.Metal))
	end
	local stupa = h[1] == "Stupa"
	glow(Kit.new(parent, frame), 0, stupa and 27 or 8, stupa and 0 or -h[4].d / 2, 24, 1.6, stupa and GLOW or PAPER)
end

-- Горы, скальные столбы, ледопады, сосны и валуны
local PEAKS = {
	-- над храмом и по бокам уступа; прямо за храмом перевал, над ним висит луна
	{ "Peak_2", 12, 500, 30, 1.1, -40 }, { "Peak_1", -235, 400, 80, 2.1, -34 }, { "Peak_2", 262, 395, 200, 2.1, -30 },
	{ "Peak_1", 376, 70, 250, 1.9, -50 }, { "Peak_3", -362, 60, 140, 2.0, -50 },
	-- по ту сторону пропасти, подножия глубоко внизу
	{ "Peak_2", -450, -270, 20, 2.0, -160 }, { "Peak_3", 440, -290, 300, 2.0, -160 },
	{ "Peak_2", 110, -640, 110, 2.1, -160 }, { "Peak_1", -240, -600, 330, 2.0, -160 },
}
-- скальные столбы встают из пропасти
local SPIRES = {
	{ "Spire_1", 66, -200, 0, 1.75, 0 }, { "Spire_2", 44, -176, 70, 1.8, -34 }, { "Spire_2", -58, -192, 200, 2.1, -14 },
	{ "Spire_1", 152, -196, 130, 1.6, 12 }, { "Spire_1", -140, -204, 20, 1.7, 4 }, { "Spire_2", -88, -178, 300, 1.7, -42 },
	-- выступы самой стены под уступом: наполовину утоплены в скалу
	{ "Spire_1", -124, -152, 40, 1.8, -9 }, { "Spire_1", -78, -155, 160, 1.7, -16 }, { "Spire_2", -30, -154, 250, 2.2, -11 }, { "Spire_1", 10, -156, 300, 1.7, -24 },
	{ "Spire_2", 56, -154, 100, 2.2, -8 }, { "Spire_1", 104, -154, 220, 1.8, -13 }, { "Spire_1", 146, -132, 80, 1.7, -10 }, { "Spire_1", -148, -128, 190, 1.7, -14 },
}
-- ледопады: на склонах за храмом и на стене обрыва под уступом
local ICEFALLS = { { 96, 248, 0, 74, 1.3 }, { -98, 248, 0, 76, 1.3 }, { 32, -156, 0, -4, 1.3 }, { -54, -156, 0, -5, 1.6 }, { 80, -156, 0, -4, 1.6 }, { -101, -156, 0, -4, 1.4 } }
local function mountains(ctx, parent)
	for _, p in ipairs(PEAKS) do
		local s = SHAPES[p[1]]
		local frame = ctx.at(p[2], p[3], p[4], p[6])
		local site = put(ctx, parent, p[1], frame, nil, p[5])
		-- пока гора не загрузилась, силуэт из двух глыб
		local k = Kit.new(site, frame, p[5])
		Kit.noShadow(k.box(s[1] * 0.5, s[2] * 0.6, s[3] * 0.5, 0, s[2] * 0.3, 0, rgb(120, 130, 150), Mat.Rock, 0, 45, 0))
		Kit.noShadow(k.box(s[1] * 0.25, s[2] * 0.9, s[3] * 0.25, 0, s[2] * 0.45, 0, SNOW, Mat.Rock))
	end
	for _, p in ipairs(SPIRES) do
		local s = SHAPES[p[1]]
		local frame = ctx.at(p[2], p[3], p[4], p[6])
		Kit.new(put(ctx, parent, p[1], frame, { shadow = true }, p[5]), frame, p[5]).tube(s[1] * 0.75, s[2], 0, -s[2] / 2, 0, rgb(82, 88, 104), Mat.Rock)
	end
	for _, f in ipairs(ICEFALLS) do
		local frame = ctx.at(f[1], f[2], f[3], f[4])
		Kit.noShadow(Kit.new(put(ctx, parent, "Icefall", frame, nil, f[5]), frame, f[5]).box(26, 58, 6, 0, -29, 0, rgb(150, 200, 236), Mat.Smooth))
	end
	-- дно пропасти за краем рельефа
	for _, x in ipairs({ -500, 500 }) do
		Kit.noShadow(Kit.new(parent, ctx.at(x, -500, 0, -152)).box(1000, 4, 1000, 0, 0, 0, SNOW, Mat.Smooth))
	end
	-- дальняя башня с горящими окнами на склоне
	pagoda(ctx, parent, ctx.at(-196, 96, -60) * CFrame.new(0, -4, 0), 1, false)

	local land, rng = ctx.land, Random.new(41)
	local far = Instance.new("Model") -- лёгкая графика их не рисует
	far.Name = "FarDetail"
	far.Parent = parent
	local pines, rocks, tries = 0, 0, 0
	local placed = {}
	local function free(x, z, r)
		for _, q in ipairs(placed) do
			if (q[1] - x) ^ 2 + (q[2] - z) ^ 2 < (q[3] + r) ^ 2 then
				return false
			end
		end
		for _, plot in ipairs(land.plots) do
			if math.abs(plot.x - x) < 24 and math.abs(plot.z - z) < 24 then
				return false
			end
		end
		return true
	end
	local function grow(name, x, z, y, yaw, s, holder)
		local frame = ctx.at(x, z, yaw, y)
		local k = Kit.new(put(ctx, holder, name, frame, { shadow = holder == parent }, s), frame, s)
		if string.sub(name, 1, 4) == "Rock" then
			k.ball(9, 0, 1, 0, rgb(92, 98, 114), Mat.Rock)
			return
		end
		k.tube(1.4, 8, 0, 4, 0, rgb(84, 62, 50), Mat.Wood)
		for i = 0, 2 do
			k.tube(14 - i * 4, 4, 0, 8 + i * 6, 0, i == 2 and SNOW or PINE, Mat.Leaf)
		end
	end
	-- сосны на самих террасах, между домами
	for i, p in ipairs({ { -152, 40 }, { 150, 44 }, { -147, -26 }, { 148, -27 }, { -88, -134 }, { 88, -132 } }) do
		grow("Pine_" .. (i % 3 + 1), p[1], p[2], land.ground(p[1], p[2]) - 0.6, i * 77, 0.8, parent)
	end
	-- деревья в инее: рамкой вокруг парадной лестницы и пагоды, как сакуры, только зимой
	for i, p in ipairs({ { -43, 123, 0.8 }, { 43, 122, 0.85 }, { -37, 158, 0.62 }, { 37, 159, 0.58 }, { -44, 221, 0.9 }, { 44, 222, 0.95 }, { -107, 107, 0.8 }, { 107, 106, 0.8 } }) do
		local frame = ctx.at(p[1], p[2], i * 67)
		local k = Kit.new(put(ctx, parent, "Frost_" .. (i % 2 + 1), frame, { shadow = true }, p[3]), frame, p[3])
		k.tube(2.4, 16, 0, 8, 0, rgb(64, 50, 58), Mat.Wood)
		k.ball(26, 0, 25, 0, rgb(214, 224, 246), Mat.Leaf)
	end
	while tries < 900 and (pines < 60 or rocks < 18) do
		tries += 1
		local x, z = rng:NextNumber(-236, 236), rng:NextNumber(-246, 240)
		local view = math.abs(x) < 40 and z < -140 -- вид с тропы на ворота, мост и замок
		local h = land.ground(x, z)
		local gx, gz = land.ground(x + 3, z) - land.ground(x - 3, z), land.ground(x, z + 3) - land.ground(x, z - 3)
		if not view and h > -20 and h < 110 and land.away(x, z) > 8 and gx * gx + gz * gz < 70 and free(x, z, 6) then
			local rock = rocks < 18 and tries % 4 == 0
			local name = rock and rng:NextInteger(1, 2) == 1 and "Rock_1" or rock and "Rock_2" or ({ "Pine_1", "Pine_2", "Pine_3" })[rng:NextInteger(1, 3)]
			local away = math.abs(x) > 205 or z > 236 -- дальние склоны
			grow(name, x, z, h - 1.2, rng:NextNumber(0, 360), rng:NextNumber(0.75, 1.15), away and far or parent)
			if rock then
				rocks += 1
			else
				pines += 1
			end
			table.insert(placed, { x, z, 6 })
		end
	end
end

function TempleLand.build(ctx, parent)
	bridge(ctx, parent)
	gate(ctx, parent)
	yard(ctx, parent)
	lotus(ctx, parent)
	grandStairs(ctx, parent, 102, 4)
	lanterns(ctx, parent)
	stairs(ctx, parent, -98, 34, -90, 0, 1)
	stairs(ctx, parent, 98, 34, 90, 0, 1)
	temple(ctx, parent)
	for _, t in ipairs(ctx.land.torches) do
		torch(ctx, parent, t)
	end
	-- флажки: над мостом, от врат к столбам двора, от храма к домам на террасах
	local function top(x, y, z)
		return (ctx.origin * CFrame.new(x, y, z)).Position
	end
	for _, s in ipairs({ -1, 1 }) do
		flags(ctx, parent, top(s * 9, 22, -143), top(s * 13, 12, -206), 8)
		flags(ctx, parent, top(s * 15, 21, -138), top(s * 92, 21, -92), 8)
		flags(ctx, parent, top(s * 34, 47, 178), top(s * 74, 32, 124), 7)
		Kit.new(parent, ctx.at(s * 92, -92, 0)).tube(0.7, 22, 0, 11, 0, LACQUER, Mat.Wood)
	end
	mountains(ctx, parent)
end

------------------------------------------------------------------
-- Здания, которые строит игрок
------------------------------------------------------------------
local BUILDINGS = {
	teahouse = { "TeaHouse", { w = 24, d = 20, h = 2.4, bw = 17, bd = 12, bh = 9, roofs = { { 27, 22, 11.8, 8 } } } },
	forge = { "Forge", { w = 26, d = 20, h = 2, bw = 20, bd = 13, bh = 10, stairs = 10, roofs = { { 28, 21, 12.4, 4 }, { 20, 13, 19.8, 6 } } } },
	bell = { "BellTower", { w = 20, d = 20, h = 4, roofs = { { 24, 24, 20.4, 4 }, { 18, 18, 29, 9 } } } },
	library = { "Library", { w = 22, d = 22, h = 3, bw = 15, bd = 15, bh = 40, roofs = { { 24, 24, 11.4, 3.6 }, { 21.6, 21.6, 22, 3.6 }, { 19, 19, 32, 3.6 }, { 17, 17, 42, 8 } } } },
	garden = { "Garden", { w = 26, d = 22, h = 2.4, bw = 21, bd = 17, bh = 8, roofs = { { 28, 24, 10.8, 3 } } } },
	stable = { "Stable", { w = 28, d = 18, h = 1.6, stairs = 14, roofs = { { 31, 20, 11, 7.5 } } } },
	hall = { "Hall", { w = 24, d = 22, h = 3, bw = 16, bd = 16, bh = 9, stairs = 10, roofs = { { 25, 23, 12.4, 3.8 }, { 19, 18, 20.4, 9 } } } },
}

function TempleLand.building(ctx, plot, frame, parent)
	local b = BUILDINGS[plot.id]
	local site = put(ctx, parent, b[1], frame, { shadow = true })
	local k = kit(site, frame)
	house(k, b[2])
	if plot.id == "bell" then
		for _, x in ipairs({ -7, 7 }) do
			for _, z in ipairs({ -7, 7 }) do
				Kit.solid(k.tube(2, 16, x, 12, z, LACQUER, Mat.Wood))
			end
		end
		k.tube(9, 9, 0, 14, 0, GOLD, Mat.Metal)
	elseif plot.id == "stable" then
		-- стены с трёх сторон, спереди открыто
		Kit.solid(k.box(24, 9, 0.8, 0, 6.1, 6.5, STONE, Mat.Plaster))
		for _, s in ipairs({ -1, 1 }) do
			Kit.solid(k.box(0.8, 9, 13, s * 12, 6.1, 0, STONE, Mat.Plaster))
		end
	elseif plot.id == "forge" then
		Kit.solid(k.box(5, 30, 5, -10.4, 15, 6.5, STONE, Mat.Slate))
	end
	-- свет дома: у входа тёплый, у теплицы нефритовый
	local g = Kit.new(parent, frame)
	glow(g, 0, 7, -b[2].d / 2 + 2, 22, 1.6, PAPER)
	if plot.id == "garden" then
		glow(g, 0, 16, 0, 26, 1.8, GLOW)
	elseif plot.id == "forge" then
		glow(g, -10.4, 34, 6.5, 24, 2, FLAME)
	end
end

-- Пустое место: расчищенная каменная площадка с колышками и лентой цвета Ордена
function TempleLand.emptyPlot(ctx, plot, frame, parent)
	local f = frame * CFrame.new(0, 0.2, 0)
	local site = ctx.site(parent, "Lotus_Pave", f, { plot.w - 4, 0.05, plot.d - 4 }, { exact = true })
	Kit.noShadow(kit(site, f).box(plot.w - 4, 0.2, plot.d - 4, 0, -0.1, 0, rgb(128, 134, 148), Mat.Slate))
	local k = Kit.new(parent, frame)
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			k.box(0.8, 4, 0.8, sx * (plot.w / 2 - 1), 2, sz * (plot.d / 2 - 1), LACQUER, Mat.Wood)
			Kit.noShadow(k.ball(1, sx * (plot.w / 2 - 1), 4.2, sz * (plot.d / 2 - 1), GOLD, Mat.Metal))
		end
		Kit.noShadow(k.box(0.25, 0.5, plot.d - 2, sx * (plot.w / 2 - 1), 3.2, 0, JADE, Mat.Fabric))
	end
	Kit.noShadow(k.box(plot.w - 2, 0.5, 0.25, 0, 3.2, plot.d / 2 - 1, JADE, Mat.Fabric))
end

return TempleLand
