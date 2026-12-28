-- ModuleScript "Castle" -> Visuals
-- Замок базы: крепостная стена с тремя воротами и угловыми башнями, двор с лагерем,
-- Цитадель с крышей-штабом, казарма и башни линий. Постройки нельзя пройти насквозь.

local Kit = require(script.Parent.Kit)
local HDModels = require(script.Parent.HDModels)
local C, Mat = Kit.C, Kit.Mat

local Castle = {}

local WALL_T = 5 -- толщина стены

local function stoneOf(rng)
	local base = ({ C.stone, C.stoneLight, C.stoneWarm })[rng:NextInteger(1, 3)]
	return Kit.vary(base, rng, 0.05)
end

------------------------------------------------------------------
-- Мелкие узлы
------------------------------------------------------------------

-- Огонь со светом: жаровни, факелы, фонари
local function flame(k, x, y, z, size)
	local core = Kit.noShadow(k.ball(0.7 * size, x, y, z, C.fire, Mat.Neon))
	Kit.noShadow(k.ball(0.45 * size, x, y + 0.45 * size, z, C.glow, Mat.Neon))
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 190, 110)
	light.Range = 14 * size
	light.Brightness = 1.2
	light.Parent = core
	local fire = Instance.new("Fire")
	fire.Size = 3 * size
	fire.Heat = 6
	fire.Parent = core
	return core
end
Castle.flame = flame

-- Факел на стене: кованая пластина, кронштейн и корзина с огнём. Кронштейн смотрит в -Z
local function wallTorch(k, x, y, z)
	Kit.noShadow(k.box(0.7, 1.1, 0.12, x, y + 0.1, z - 0.06, C.iron, Mat.Metal))
	k.box(0.2, 0.2, 1.0, x, y, z - 0.5, C.iron, Mat.Metal)
	Kit.noShadow(k.box(0.16, 0.16, 0.9, x, y - 0.35, z - 0.42, C.iron, Mat.Metal, 38, 0, 0)) -- подкос
	k.tube(0.26, 1.5, x, y + 0.55, z - 1.05, C.woodDark, Mat.Wood, -12, 0, 0)
	Kit.noShadow(k.tube(0.34, 0.14, x, y + 0.2, z - 0.98, C.iron, Mat.Metal, -12, 0, 0))
	-- корзина: два обруча и четыре прутка
	Kit.noShadow(k.tube(0.62, 0.1, x, y + 1.25, z - 1.2, C.iron, Mat.Metal))
	Kit.noShadow(k.tube(0.74, 0.1, x, y + 1.6, z - 1.2, C.iron, Mat.Metal))
	for i = 0, 3 do
		local b = k.sub(x, y + 1.42, z - 1.2, 0, i * 90 + 45, 0)
		Kit.noShadow(b.box(0.07, 0.5, 0.07, 0, 0, -0.33, C.iron, Mat.Metal, -10, 0, 0))
	end
	flame(k, x, y + 1.7, z - 1.2, 0.8)
end

-- Живой огонь на углях: языки пламени летят частицами, искры редкие. size — поперечник огня в стадах.
-- Свет дрожит на клиенте (Braziers.client.lua находит его по метке LiveFire)
local function liveFire(k, x, y, z, size)
	local green = Kit.Shape.decorLight ~= nil -- у Полуночи пламя зелёное
	local core = HDModels.lightPoint(k, x, y, z)
	core.Size = Vector3.new(size * 0.6, 0.2, size * 0.6) * k.scale -- пламя рождается по всей чаше, а не в одной точке
	local light = Instance.new("PointLight")
	light.Color = Kit.Shape.decorLight or Color3.fromRGB(255, 170, 90)
	light.Range = 20
	light.Brightness = 1.5
	light.Parent = core
	local s = size * k.scale
	local fire = Instance.new("ParticleEmitter")
	fire.Name = "Flame"
	fire.Texture = "rbxasset://textures/particles/fire_main.dds"
	fire.Color = green and ColorSequence.new(Color3.fromRGB(214, 255, 150), Color3.fromRGB(40, 170, 70))
		or ColorSequence.new(Color3.fromRGB(255, 220, 140), Color3.fromRGB(255, 92, 28))
	fire.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55 * s), NumberSequenceKeypoint.new(0.25, 0.8 * s),
		NumberSequenceKeypoint.new(1, 0.12 * s) })
	fire.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(0.15, 0.2),
		NumberSequenceKeypoint.new(1, 1) })
	fire.LightEmission = 0.9
	fire.LightInfluence = 0
	fire.Rate = 26
	fire.Lifetime = NumberRange.new(0.5, 0.95)
	fire.Speed = NumberRange.new(1.3 * s, 2.1 * s)
	fire.SpreadAngle = Vector2.new(9, 9)
	fire.Rotation = NumberRange.new(-25, 25)
	fire.RotSpeed = NumberRange.new(-50, 50)
	fire.EmissionDirection = Enum.NormalId.Top
	fire.Parent = core
	local sparks = Instance.new("ParticleEmitter")
	sparks.Name = "Sparks"
	sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparks.Color = ColorSequence.new(green and Color3.fromRGB(190, 255, 130) or Color3.fromRGB(255, 190, 90))
	sparks.Size = NumberSequence.new(0.16, 0)
	sparks.LightEmission = 1
	sparks.LightInfluence = 0
	sparks.Rate = 2
	sparks.Lifetime = NumberRange.new(0.9, 1.6)
	sparks.Speed = NumberRange.new(2.5, 4.5)
	sparks.SpreadAngle = Vector2.new(24, 24)
	sparks.EmissionDirection = Enum.NormalId.Top
	sparks.Parent = core
	core:AddTag("LiveFire")
	return core
end

-- Жаровня: у каждой расы своя модель «Раса_Brazier», низом на (x, y, z). Угли нарисованы в модели, огонь живой.
-- scale 1 — у ворот (чаша на высоте груди), на крыше и башнях меньше. Нет модели — тренога из деталей
local EMBERS = 4.2 -- на какой высоте лежат угли у всех четырёх моделей
local function brazier(k, x, y, z, scale)
	scale = scale or 1
	local race = Kit.Shape.decor
	if race and HDModels.decor(k, race .. "_Brazier", x, y, z, 0, scale) then
		local b = k.sub(x, y, z, 0, 0, 0, scale)
		local body = Kit.solid(b.tube(2.7, EMBERS, 0, EMBERS / 2, 0, C.stone, Mat.Stone))
		body.Transparency = 1
		body.CastShadow = false
		body.CanQuery = false
		body.Name = "Body"
		liveFire(b, 0, EMBERS + 0.15, 0, 2.6)
		return
	end
	for i = 0, 2 do
		local s = k.sub(x, y, z, 0, i * 120, 0)
		s.tube(0.18, 2.6, 0, 1.2, -0.45, C.iron, Mat.Metal, 18, 0, 0)
		Kit.noShadow(s.box(0.3, 0.12, 0.4, 0, 0.06, -0.86, C.iron, Mat.Metal)) -- лапа
		Kit.noShadow(s.box(0.1, 0.1, 0.9, 0, 1.3, -0.1, C.iron, Mat.Metal)) -- стяжка
	end
	k.tube(1.1, 0.3, x, y + 2.3, z, C.iron, Mat.Metal)
	k.tube(1.5, 0.35, x, y + 2.55, z, C.iron, Mat.Metal)
	Kit.noShadow(k.tube(1.8, 0.14, x, y + 2.78, z, C.dark, Mat.Metal)) -- обод
	Kit.noShadow(k.tube(1.45, 0.16, x, y + 2.84, z, C.dark, Mat.Slate)) -- угли
	for i = 0, 4 do
		local s = k.sub(x, y + 2.95, z, 0, i * 72 + 20, 0)
		Kit.noShadow(s.box(0.32, 0.22, 0.32, 0, 0, -0.38, C.fire, Mat.Neon, 20, 30, 0))
	end
	flame(k, x, y + 3.25, z, 1.2)
end
Castle.brazier = brazier

-- Знамя на стене: полотнище с каймой и гербом, висит на лицевой стороне (-Z)
local function banner(k, x, yTop, z, w, h, side)
	k.tube(0.25, w + 0.8, x, yTop + 0.2, z - 0.15, C.woodDark, Mat.Wood, 0, 0, 90)
	k.box(w, h, 0.12, x, yTop - h / 2, z - 0.15, Kit.Team[side], Mat.Fabric)
	Kit.noShadow(k.box(w, 0.35, 0.14, x, yTop - h + 0.2, z - 0.16, C.gold, Mat.Fabric))
	Kit.noShadow(k.box(w * 0.42, w * 0.42, 0.14, x, yTop - h * 0.42, z - 0.17, Kit.TeamLight[side], Mat.Fabric, 0, 0, 45))
	Kit.noShadow(k.box(0.18, h, 0.14, x - w / 2 + 0.1, yTop - h / 2, z - 0.16, C.gold, Mat.Fabric))
	Kit.noShadow(k.box(0.18, h, 0.14, x + w / 2 - 0.1, yTop - h / 2, z - 0.16, C.gold, Mat.Fabric))
end
Castle.banner = banner

-- Флаг на шесте: полотнище из четырёх полос идёт волной, на конце два «ласточкиных» хвоста
local function flagPole(k, x, y, z, height, side, big)
	if Kit.Shape.flag then
		return Kit.Shape.flag(k, x, y, z, height, side, big)
	end
	local s = big and 1.6 or 1
	k.tube(0.3 * s, height, x, y + height / 2, z, C.woodDark, Mat.Wood)
	Kit.noShadow(k.tube(0.42 * s, 0.2 * s, x, y + height - 0.1 * s, z, C.gold, Mat.Metal))
	Kit.noShadow(k.ball(0.5 * s, x, y + height + 0.3 * s, z, C.gold, Mat.Metal))
	Kit.noShadow(k.tube(0.12 * s, 0.7 * s, x, y + height + 0.8 * s, z, C.gold, Mat.Metal))
	local fy = y + height - 1.25 * s
	local seg = 0.86 * s
	local yaws = { 16, -18, 20, -14 }
	local zs = { 0.12, 0.2, 0.2, 0.3 }
	for i = 1, 4 do
		local fx = x + (0.15 + (i - 0.5) * 0.8) * s
		local drop = (i - 1) * 0.05 * s
		k.box(seg, 2.0 * s, 0.1, fx, fy - drop, z + zs[i] * s * ((i % 2 == 0) and -1 or 1), Kit.Team[side], Mat.Fabric, 0, yaws[i], 0)
		Kit.noShadow(k.box(seg, 0.2 * s, 0.12, fx, fy - drop + 0.9 * s, z + zs[i] * s * ((i % 2 == 0) and -1 or 1), C.gold, Mat.Fabric, 0, yaws[i], 0))
		Kit.noShadow(k.box(seg, 0.2 * s, 0.12, fx, fy - drop - 0.9 * s, z + zs[i] * s * ((i % 2 == 0) and -1 or 1), C.gold, Mat.Fabric, 0, yaws[i], 0))
	end
	Kit.noShadow(k.box(0.9 * s, 0.9 * s, 0.13, x + 1.35 * s, fy - 0.05 * s, z, Kit.TeamLight[side], Mat.Fabric, 0, 0, 45))
	for _, e in ipairs({ -1, 1 }) do
		Kit.noShadow(k.box(0.9 * s, 0.8 * s, 0.1, x + 3.6 * s, fy - 0.2 * s + e * 0.6 * s, z + 0.1 * s, Kit.Team[side], Mat.Fabric, 0, 12, e * 16))
	end
end
Castle.flagPole = flagPole

-- Шатровая крыша. Много тонких рядов черепицы дают плавный силуэт с лёгким выносом у карниза,
-- под карнизом деревянная подшивка и торцы стропил, наверху свинцовый колпак и шпиль.
local function coneRoof(k, x, y, z, d, height, side)
	if Kit.Shape.roof then
		return Kit.Shape.roof(k, x, y, z, d, height, side)
	end
	local base = Kit.Team[side]:Lerp(C.roofDark, 0.35)
	local rows = math.max(10, math.ceil(height / 0.42))
	local step = height / rows
	-- подшивка карниза, обвязка и торцы стропил
	k.tube(d - 0.2, 0.22, x, y - 0.12, z, C.woodDark, Mat.Wood)
	k.tube(d - 2.2, 0.5, x, y - 0.45, z, C.wood, Mat.Wood)
	local rafters = math.floor(d * 1.3)
	for i = 0, rafters - 1 do
		local r = k.sub(x, y, z, 0, (i + 0.5) * 360 / rafters, 0)
		Kit.noShadow(r.box(0.32, 0.3, 1.3, 0, -0.36, -(d / 2 - 0.55), C.woodDark, Mat.Wood))
	end
	-- ряды черепицы: профиль чуть вогнутый, у карниза вынос
	for i = 0, rows - 1 do
		local t = i / rows
		local dd = d * ((1 - t) ^ 1.12) + d * 0.07 * math.exp(-t * 8) + 0.8 * t
		local color = base
		if i % 6 == 5 then
			color = base:Lerp(C.dark, 0.2) -- тёмный поясок
		elseif i % 2 == 1 then
			color = base:Lerp(C.dark, 0.07)
		end
		local row = k.tube(dd, step + 0.04, x, y + step * (i + 0.5), z, color, Mat.RoofTiles)
		if i > 0 then
			Kit.noShadow(row)
		end
	end
	Kit.noShadow(k.tube(d * 1.07 + 0.12, 0.16, x, y + 0.08, z, base:Lerp(C.dark, 0.3), Mat.RoofTiles)) -- кромка карниза
	-- свинцовый колпак, шпиль и шар
	local top = y + height
	Kit.noShadow(k.tube(1.3, 0.5, x, top - 0.1, z, C.iron, Mat.Metal))
	Kit.noShadow(k.tube(0.8, 0.5, x, top + 0.35, z, C.iron, Mat.Metal))
	Kit.noShadow(k.tube(0.3, 1.6, x, top + 1.3, z, C.gold, Mat.Metal))
	Kit.noShadow(k.ball(0.75, x, top + 1.0, z, C.gold, Mat.Metal))
	Kit.noShadow(k.ball(0.4, x, top + 2.2, z, C.gold, Mat.Metal))
end

-- Кольцо зубцов по кругу
local function merlonRing(k, x, y, z, radius, count, color)
	if Kit.Shape.merlonRing then
		return Kit.Shape.merlonRing(k, x, y, z, radius, count, color)
	end
	for i = 0, count - 1 do
		local s = k.sub(x, y, z, 0, i * 360 / count, 0)
		s.box(1.7, 2.2, 1.1, 0, 1.1, -radius, color, Mat.Stone)
	end
end

-- Невидимое твёрдое тело HD-предмета: сами меши ни с чем не сталкиваются, и герой проходил сквозь телеги и стога
local function hull(k, w, h, d, x, y, z, round)
	local p = Kit.solid(round and k.tube(w, h, x, y + h / 2, z, C.white, Mat.Smooth) or k.box(w, h, d, x, y + h / 2, z, C.white, Mat.Smooth))
	p.Transparency = 1
	p.CastShadow = false
	p.CanQuery = false
	p.Name = "Body"
end

-- Где у фонаря двора сам столб: у Королевства он стоит сбоку от середины модели
local LAMP_POST = { Kingdom = 1.3, Midnight = 0.2, Temple = 0, Pirates = 0.5 }

-- Бочка, ящик, мешки
local function barrel(k, x, y, z)
	if HDModels.propAt(k, "Barrel", x, y, z, 0, { 1.8, 2.4, 1.8 }) then
		hull(k, 1.6, 2.3, 1.6, x, y, z, true)
		return
	end
	k.tube(1.7, 2.3, x, y + 1.15, z, C.wood, Mat.Planks)
	Kit.noShadow(k.tube(1.78, 0.18, x, y + 0.5, z, C.iron, Mat.Metal))
	Kit.noShadow(k.tube(1.78, 0.18, x, y + 1.8, z, C.iron, Mat.Metal))
	Kit.noShadow(k.tube(1.5, 0.08, x, y + 2.32, z, C.woodDark, Mat.Wood))
end
Castle.barrel = barrel

local function crate(k, x, y, z, s, yaw)
	if HDModels.propAt(k, "Crate", x, y, z, yaw, { s, s, s }) then
		hull(k.sub(x, y, z, 0, yaw or 0, 0), s * 0.9, s * 0.95, s * 0.9, 0, 0, 0)
		return
	end
	local c = k.sub(x, y, z, 0, yaw or 0, 0)
	c.box(s, s, s, 0, s / 2, 0, C.woodLight, Mat.Planks)
	for _, e in ipairs({ -1, 1 }) do
		Kit.noShadow(c.box(s + 0.08, 0.22, 0.22, 0, s / 2, e * (s / 2), C.woodDark, Mat.Wood))
		Kit.noShadow(c.box(0.22, s + 0.08, 0.22, e * (s / 2 - 0.1), s / 2, -s / 2, C.woodDark, Mat.Wood))
		Kit.noShadow(c.box(s + 0.08, 0.22, 0.22, 0, s - 0.1, e * (s / 2), C.woodDark, Mat.Wood))
	end
end
Castle.crate = crate

------------------------------------------------------------------
-- Крепостная стена
------------------------------------------------------------------

-- Прямой участок стены длиной len. Рамка k: стена идёт вдоль X, наружная сторона смотрит в -Z.
local function wallRun(k, len, height, side, rng, withBanner)
	local stone = stoneOf(rng)
	Kit.solid(k.box(len, 3, WALL_T + 1.4, 0, 0, 0, C.stoneDark, Mat.Stone)) -- фундамент, наполовину в земле
	Kit.solid(k.box(len, height, WALL_T, 0, height / 2, 0, stone, Mat.Stone))
	k.box(len, 3.2, WALL_T + 0.8, 0, 1.6, 0, stone:Lerp(C.stoneDark, 0.5), Mat.Stone)
	k.box(len, 0.6, WALL_T + 0.5, 0, height * 0.6, 0, C.stoneLight, Mat.Brick)
	-- боевой ход
	Kit.solid(k.box(len, 0.9, WALL_T + 1.8, 0, height + 0.45, 0, C.stoneDark, Mat.Pavement))
	local top = height + 0.9
	Kit.solid(k.box(len, 1.2, 1.0, 0, top + 0.6, -(WALL_T / 2 + 0.4), stone, Mat.Stone))
	local n = math.max(1, math.floor(len / 3.4))
	local pitch = len / n
	for i = 1, n do
		local x = -len / 2 + (i - 0.5) * pitch
		if Kit.Shape.merlon then
			Kit.Shape.merlon(k, pitch * 0.55, x, top + 1.2, -(WALL_T / 2 + 0.4), stone)
		else
			k.box(pitch * 0.55, 2.0, 1.0, x, top + 2.2, -(WALL_T / 2 + 0.4), stone, Mat.Stone) -- зубец
		end
		Kit.noShadow(k.box(0.8, 0.8, 0.9, x, height - 0.2, -(WALL_T / 2 + 0.55), C.stoneDark, Mat.Stone)) -- кронштейн
	end
	-- деревянные перила со стороны двора
	k.box(len, 0.3, 0.3, 0, top + 2.6, WALL_T / 2 + 0.6, C.woodDark, Mat.Wood)
	local posts = math.max(2, math.floor(len / 5))
	for i = 0, posts do
		Kit.noShadow(k.box(0.35, 2.7, 0.35, -len / 2 + i * len / posts, top + 1.35, WALL_T / 2 + 0.6, C.woodDark, Mat.Wood))
	end
	-- бойницы. Пятен мха на стенах нет: зелёные плиты торчали из кладки как кусты (ilias, 27.12.2026)
	local slits = math.floor(len / 9)
	for i = 1, slits do
		local x = -len / 2 + (i - 0.5) * len / slits
		Kit.noShadow(k.box(0.5, 2.4, 0.3, x, height * 0.76, -(WALL_T / 2 + 0.02), C.dark, Mat.Slate))
		Kit.noShadow(k.box(1.3, 0.4, 0.4, x, height * 0.76 - 1.4, -(WALL_T / 2 + 0.05), C.stoneLight, Mat.Stone))
	end
	-- отдельные камни другого оттенка, чтобы кладка не была однотонной
	for _ = 1, math.floor(len / 4) do
		local x = rng:NextNumber(-len / 2 + 1, len / 2 - 1)
		Kit.noShadow(k.box(rng:NextNumber(1.2, 2.2), rng:NextNumber(0.7, 1.1), 0.16, x, rng:NextNumber(4, height - 2), -(WALL_T / 2 + 0.04),
			Kit.vary(stone, rng, 0.14), Mat.Stone))
	end
	if withBanner and len > 9 then
		banner(k, 0, height - 1.5, -(WALL_T / 2 + 0.1), 2.6, 7, side)
	end
	if Kit.Shape.wallDecor then
		Kit.Shape.wallDecor(k, len, height, WALL_T, side, rng)
	end
	-- факел со стороны двора
	if len > 12 then
		local inner = k.sub(0, 0, 0, 0, 180, 0)
		wallTorch(inner, 0, height * 0.5, -(WALL_T / 2))
	end
end

-- Круглая угловая башня
local function roundTower(k, d, height, side, rng)
	local stone = stoneOf(rng)
	Kit.solid(k.tube(d + 2.4, 3, 0, 0.5, 0, C.stoneDark, Mat.Stone))
	Kit.solid(k.tube(d, height, 0, height / 2, 0, stone, Mat.Stone))
	k.tube(d + 0.5, 0.6, 0, height * 0.38, 0, C.stoneLight, Mat.Brick)
	k.tube(d + 0.5, 0.6, 0, height * 0.72, 0, C.stoneLight, Mat.Brick)
	Kit.solid(k.tube(d + 2.6, 1.6, 0, height + 0.3, 0, C.stoneDark, Mat.Stone))
	merlonRing(k, 0, height + 1.1, 0, d / 2 + 0.75, math.floor(d * 0.9), stone)
	for i = 0, 5 do
		local s = k.sub(0, 0, 0, 0, i * 60 + 30, 0)
		Kit.noShadow(s.box(0.5, 2.4, 0.3, 0, height * 0.55, -(d / 2 + 0.02), C.dark, Mat.Slate))
		if i % 2 == 0 then
			Kit.noShadow(s.box(0.5, 2.4, 0.3, 0, height * 0.86, -(d / 2 + 0.02), C.dark, Mat.Slate))
		end
	end
	-- шатёр на столбах
	for i = 0, 5 do
		local s = k.sub(0, 0, 0, 0, i * 60, 0)
		s.box(0.5, 4.2, 0.5, 0, height + 3.2, -(d / 2 - 0.6), C.woodDark, Mat.Wood)
	end
	coneRoof(k, 0, height + 5.2, 0, d + 3, d * 0.95, side)
	flagPole(k, 0, height + 5.2 + d * 0.95, 0, 5, side, false)
	if Kit.Shape.towerDecor then
		Kit.Shape.towerDecor(k, d, height, side, rng)
	end
end

-- Ворота линии: проём высотой gh с башенками по бокам. Возвращает ничего; сама створка строится отдельно на каждый матч.
-- towers — матч: перед воротами встанут привратные башни (Map.GateTowerOut, BattleSim), и предметы у ворот отходят от них наружу
local function gatehouse(k, gateW, height, side, rng, gh, towers)
	local stone = stoneOf(rng)
	for _, e in ipairs({ -1, 1 }) do
		local x = e * (gateW / 2 + 3.5)
		Kit.solid(k.box(7.6, 3.1, 9.6, x, 0, 0, C.stoneDark, Mat.Stone)) -- чуть выше фундамента стены: на одной высоте их грани мерцали
		Kit.solid(k.box(7, height + 6, 9, x, (height + 6) / 2, 0, stone, Mat.Stone))
		k.box(7.4, 0.6, 9.4, x, height * 0.6, 0, C.stoneLight, Mat.Brick)
		Kit.solid(k.box(8.2, 1.2, 10.2, x, height + 6.6, 0, C.stoneDark, Mat.Stone))
		for _, mx in ipairs({ -3, 0, 3 }) do
			k.box(1.8, 2.0, 1.0, x + mx, height + 8.2, -4.6, stone, Mat.Stone)
			k.box(1.8, 2.0, 1.0, x + mx, height + 8.2, 4.6, stone, Mat.Stone)
		end
		for _, mz in ipairs({ -2.2, 2.2 }) do
			k.box(1.0, 2.0, 1.8, x + e * 3.6, height + 8.2, mz, stone, Mat.Stone)
		end
		Kit.noShadow(k.box(0.5, 2.6, 0.3, x, height * 0.55, -4.52, C.dark, Mat.Slate))
		Kit.noShadow(k.box(0.5, 2.6, 0.3, x, height + 2, -4.52, C.dark, Mat.Slate))
		-- жаровня на настоящей земле: у башенки, а в матче у наружного переднего угла привратной башни
		local bx, bz = x, -7.2
		if towers then
			bx, bz = e * (gateW / 2 + 10), -13.2
		end
		brazier(k, bx, Kit.lift(k, bx, bz), bz)
		banner(k, x, height + 4.5, -4.55, 2.4, 8, side)
	end
	-- перемычка над проёмом и «арка» из ступенчатых камней
	local top = height + 6 -- вровень с башенками: за перемычкой целиком прячется поднятая створка
	local lintelH = top - gh
	Kit.solid(k.box(gateW, lintelH, 6.5, 0, gh + lintelH / 2, 0, stone, Mat.Stone))
	for _, e in ipairs({ -1, 1 }) do
		k.box(1.6, 1.6, 6.7, e * (gateW / 2 - 0.8), gh - 0.8, 0, C.stoneDark, Mat.Stone)
		k.box(1.4, 1.2, 6.7, e * (gateW / 2 - 2.2), gh - 0.3, 0, C.stoneDark, Mat.Stone)
	end
	k.box(1.6, 1.8, 6.9, 0, gh + 0.5, 0, C.stoneLight, Mat.Stone) -- замковый камень
	Kit.solid(k.box(gateW, 0.9, 7.8, 0, top + 0.45, 0, C.stoneDark, Mat.Pavement))
	local n = math.floor(gateW / 3.2)
	for i = 1, n do
		local x = -gateW / 2 + (i - 0.5) * gateW / n
		k.box(1.8, 2.0, 1.0, x, top + 1.9, -3.4, stone, Mat.Stone)
	end
	-- герб над воротами
	k.tube(3.4, 0.4, 0, gh + lintelH * 0.55, -3.35, C.gold, Mat.Metal, 90, 0, 0)
	k.tube(2.9, 0.5, 0, gh + lintelH * 0.55, -3.4, Kit.Team[side], Mat.Smooth, 90, 0, 0)
	Kit.noShadow(k.box(1.3, 1.3, 0.2, 0, gh + lintelH * 0.55, -3.7, Kit.TeamLight[side], Mat.Smooth, 0, 0, 45))
	-- мощёный порог
	k.box(gateW, 0.3, 12, 0, 0.1, 0, C.stoneDark, Mat.Pavement)
	if Kit.Shape.gateDecor then
		Kit.Shape.gateDecor(k, gateW, top - 3, gh, side, rng, towers) -- украшения считают верх перемычки как height + 3
	end
end

-- Створка ворот (опускная решётка из дуба с железом). Создаётся закрытой; сервер поднимает её, когда пали все башни линии.
-- Три секции внахлёст, каждая чуть выше трети проёма gh: нижняя (Root) снаружи, за ней Middle и Upper.
-- При подъёме все прячутся за перемычкой (GateLift, Visuals.buildGates).
function Castle.buildGate(parent, cf, gateW, side, gh)
	local model = Instance.new("Model")
	model.Name = "Gate"
	local h = gh / 3 + 0.3 -- высота секции
	local planks = 8
	local pw = gateW / planks
	local function section(name, y0, z)
		local at = cf * CFrame.new(0, y0, z)
		local root = Kit.newPart(model, Vector3.new(gateW, h, 1), at * CFrame.new(0, h / 2, 0), C.white)
		root.Name = name
		root.Transparency = 1
		Kit.solid(root)
		local k = Kit.new(model, at, 1, root)
		for i = 1, planks do
			local shade = (i % 2 == 0) and C.wood or C.woodDark:Lerp(C.wood, 0.5)
			k.box(pw - 0.08, h, 0.7, -gateW / 2 + (i - 0.5) * pw, h / 2, 0, shade, Mat.Planks)
		end
		for _, y in ipairs({ 1.2, h / 2, h - 1.2 }) do
			k.box(gateW, 0.6, 0.95, 0, y, 0, C.iron, Mat.Metal)
			for i = 1, planks do
				Kit.noShadow(k.ball(0.32, -gateW / 2 + (i - 0.5) * pw, y, -0.52, C.steelDark, Mat.Metal))
			end
		end
		return root, k
	end
	local root, k = section("Root", 0, 0)
	model.PrimaryPart = root
	section("Middle", (gh - h) / 2, 1.1)
	section("Upper", gh - h, 2.2)
	for i = 1, planks do
		Kit.noShadow(k.box(0.3, 0.9, 0.3, -gateW / 2 + (i - 0.5) * pw, -0.2, 0, C.iron, Mat.Metal, 0, 45, 0))
	end
	k.tube(1.6, 0.25, 0, h * 0.68, -0.5, C.gold, Mat.Metal, 90, 0, 0)
	k.tube(1.2, 0.3, 0, h * 0.68, -0.55, Kit.Team[side], Mat.Smooth, 90, 0, 0)
	model.Parent = parent
	return root, model
end

------------------------------------------------------------------
-- Двор: лагерь и хозяйство
------------------------------------------------------------------
-- Модель двора в стиле расы: «Kingdom_Dummy» и другие (HDModels.Decor). Нет своей — nil, строим из деталей
local function raceDecor(k, what, x, y, z, yaw, s, solid)
	local race = Kit.Shape.decor
	return race and HDModels.decor(k, race .. "_" .. what, x, y, z, yaw, s, solid)
end

local function decorLight(k, x, y, z, range)
	local light = Instance.new("PointLight")
	light.Color = Kit.Shape.decorLight or Color3.fromRGB(255, 190, 110)
	light.Range = range
	light.Brightness = 1.2
	light.Parent = HDModels.lightPoint(k, x, y, z)
	return light
end

local function tent(k, side, rng)
	if side == 2 and raceDecor(k, "TentRed", 0, 0, 0, 0, 0.8, true) or raceDecor(k, "Tent", 0, 0, 0, 0, 0.8, true) then
		return
	end
	local cloth = (rng:NextNumber() < 0.5) and C.cloth or Kit.Team[side]:Lerp(C.cloth, 0.55)
	k.box(0.3, 6, 0.3, 0, 3, -3.4, C.woodDark, Mat.Wood)
	k.box(0.3, 6, 0.3, 0, 3, 3.4, C.woodDark, Mat.Wood)
	k.box(0.3, 0.3, 7.4, 0, 6, 0, C.woodDark, Mat.Wood)
	k.box(5.4, 0.15, 7.2, -1.9, 3.3, 0, cloth, Mat.Fabric, 0, 0, 54)
	k.box(5.4, 0.15, 7.2, 1.9, 3.3, 0, cloth, Mat.Fabric, 0, 0, -54)
	k.box(3.4, 4.6, 0.12, 0, 2.3, 3.5, cloth:Lerp(C.dark, 0.15), Mat.Fabric)
	Kit.noShadow(k.box(0.5, 0.5, 7.3, 0, 6.2, 0, Kit.Team[side], Mat.Fabric))
	for _, e in ipairs({ -1, 1 }) do
		for _, z in ipairs({ -3, 3 }) do -- колышки: каждый в своей точке склона
			Kit.noShadow(k.tube(0.2, 0.9, e * 4.2, 0.3 + Kit.rise(k, e * 4.2, z), z, C.woodDark, Mat.Wood, 0, 0, e * 20))
		end
	end
	k.box(2.2, 0.5, 5, 0, 0.25, 0, C.hay, Mat.Fabric) -- лежанка
end

local function well(k)
	if HDModels.prop(k, "Well", nil) then
		local body = Kit.solid(k.tube(5, 2.4, 0, 1.2, 0, C.stone, Mat.Stone)) -- HD-модель без столкновений: сквозь неё проходили
		body.Transparency = 1
		body.CastShadow = false
		return
	end
	Kit.solid(k.tube(5, 2.4, 0, 1.2, 0, C.stone, Mat.Stone))
	k.tube(3.8, 0.3, 0, 2.3, 0, C.dark, Mat.Slate)
	k.tube(3.6, 0.1, 0, 1.9, 0, C.water, Mat.Glass)
	k.box(0.5, 5.5, 0.5, -2.4, 3.5, 0, C.woodDark, Mat.Wood)
	k.box(0.5, 5.5, 0.5, 2.4, 3.5, 0, C.woodDark, Mat.Wood)
	k.tube(0.5, 5.2, 0, 5.4, 0, C.wood, Mat.Wood, 0, 0, 90)
	k.box(4.4, 0.2, 5.6, -1.5, 6.9, 0, C.roof, Mat.Shingles, 0, 0, 35)
	k.box(4.4, 0.2, 5.6, 1.5, 6.9, 0, C.roof, Mat.Shingles, 0, 0, -35)
	Kit.noShadow(k.tube(0.1, 2.2, 0, 4.2, 0, C.rope, Mat.Fabric))
	k.tube(1.0, 1.0, 0, 2.9, 0, C.wood, Mat.Planks)
end

local function haystack(k, rng)
	if HDModels.prop(k, "Haystack", rng) then
		hull(k, 3.8, 3.6, 3.8, 0, 0, 0, true)
		return
	end
	k.ball(5, 0, 1.6, 0, C.hay, Mat.Grass)
	k.ball(3.6, rng:NextNumber(-0.5, 0.5), 3.4, rng:NextNumber(-0.5, 0.5), Kit.vary(C.hay, rng, 0.08), Mat.Grass)
	Kit.noShadow(k.tube(0.2, 5, 1.4, 3.2, 0.6, C.woodDark, Mat.Wood, 0, 0, -25)) -- вилы
end

local function cart(k)
	if HDModels.prop(k, "Cart", nil) then
		hull(k, 5, 3.4, 3.4, 0, 0, 0)
		return
	end
	k.box(4.6, 0.4, 7.5, 0, 2.2, 0, C.wood, Mat.Planks)
	k.box(0.3, 1.4, 7.5, -2.3, 3.0, 0, C.woodDark, Mat.Planks)
	k.box(0.3, 1.4, 7.5, 2.3, 3.0, 0, C.woodDark, Mat.Planks)
	k.box(4.6, 1.4, 0.3, 0, 3.0, 3.7, C.woodDark, Mat.Planks)
	for _, e in ipairs({ -1, 1 }) do
		k.tube(3.4, 0.4, e * 2.7, 1.7, 1.2, C.woodDark, Mat.Wood, 0, 0, 90)
		Kit.noShadow(k.tube(0.8, 0.6, e * 2.75, 1.7, 1.2, C.iron, Mat.Metal, 0, 0, 90))
		k.box(0.3, 0.3, 5.5, e * 1.4, 1.7, -6.2, C.wood, Mat.Wood, -8, 0, 0)
	end
	k.tube(0.4, 5.6, 0, 1.7, 1.2, C.woodDark, Mat.Wood, 0, 0, 90)
	barrel(k, -0.9, 2.4, 1.6)
	crate(k, 1.0, 2.4, -1.4, 1.8, 12)
	k.box(2.6, 0.9, 1.6, 0.2, 2.9, -2.9, C.cloth, Mat.Fabric, 0, 20, 0) -- мешки
end

local function trainingDummy(k)
	if raceDecor(k, "Dummy", 0, 0, 0, 0, 1, true) then
		return
	end
	k.tube(0.45, 5.4, 0, 2.7, 0, C.woodDark, Mat.Wood)
	k.box(4, 0.4, 0.4, 0, 4.2, 0, C.woodDark, Mat.Wood)
	k.box(1.8, 2.4, 1.2, 0, 3.6, 0, C.hay, Mat.Fabric)
	k.ball(1.3, 0, 5.6, 0, C.hay, Mat.Fabric)
	k.tube(1.6, 0.25, -2.2, 4.2, -0.3, C.wood, Mat.Planks, 90, 0, 0) -- щит
	k.box(2.4, 0.4, 2.4, 0, 0.2, 0, C.woodDark, Mat.Wood)
end

local function archeryTarget(k)
	if raceDecor(k, "Target", 0, 0, 0, 0, 1, true) then
		return
	end
	k.tube(4, 0.8, 0, 3.4, 0, C.hay, Mat.Fabric, 78, 0, 0)
	Kit.noShadow(k.tube(2.8, 0.82, 0, 3.4, -0.02, C.white, Mat.Smooth, 78, 0, 0))
	Kit.noShadow(k.tube(1.7, 0.84, 0, 3.4, -0.04, Color3.fromRGB(60, 80, 160), Mat.Smooth, 78, 0, 0))
	Kit.noShadow(k.tube(0.7, 0.86, 0, 3.4, -0.06, Color3.fromRGB(190, 50, 44), Mat.Smooth, 78, 0, 0))
	k.box(0.3, 4.4, 0.3, -1.3, 2.0, 1.1, C.woodDark, Mat.Wood, -18, 0, 0)
	k.box(0.3, 4.4, 0.3, 1.3, 2.0, 1.1, C.woodDark, Mat.Wood, -18, 0, 0)
	k.box(0.3, 4.2, 0.3, 0, 1.9, -1.0, C.woodDark, Mat.Wood, 20, 0, 0)
	Kit.noShadow(k.tube(0.08, 2.4, 0.3, 3.7, -1.5, C.woodLight, Mat.Wood, 80, 0, 0)) -- стрела в мишени
end

-- Чучело и мишень нужны и своей базе игрока (HomeBase ставит дополнительные)
Castle.trainingDummy = trainingDummy
Castle.archeryTarget = archeryTarget

local function smithy(k)
	-- горн под навесом спиной к стене, наковальня перед ним, лицом во двор
	local yard = k.sub(0, 0, 0, 0, 180, 0)
	if raceDecor(yard, "Forge", 0, 0, 1, 0, 1, true) then
		decorLight(yard, 0, 3.2, -2.4, 14)
		HDModels.decor(yard, "Kingdom_Anvil", 1.6, 0, -4.4, 25, 0.8, true) -- наковальня у всех рас одна
		return
	end
	for _, p in ipairs({ { -4, -3 }, { 4, -3 }, { -4, 3 }, { 4, 3 } }) do
		k.box(0.6, 7, 0.6, p[1], 3.5, p[2], C.woodDark, Mat.Wood)
	end
	k.box(10, 0.3, 8.4, 0, 7.6, 0, C.roofDark, Mat.Shingles, 12, 0, 0)
	Kit.solid(k.box(4, 3, 3.4, -2, 1.5, 2, C.stoneDark, Mat.Stone)) -- горн
	k.box(2.8, 0.6, 2.2, -2, 3.1, 2, C.fire, Mat.Neon)
	k.box(2.2, 5, 2.2, -2, 5.6, 2.6, C.stoneDark, Mat.Brick) -- труба
	flame(k, -2, 3.6, 2, 0.9)
	k.tube(1.4, 1.6, 2, 0.8, -0.5, C.woodDark, Mat.Wood) -- колода
	k.box(2.2, 0.7, 0.9, 2, 2.0, -0.5, C.iron, Mat.Metal) -- наковальня
	k.box(0.9, 0.5, 0.7, 2, 1.45, -0.5, C.iron, Mat.Metal)
	Kit.noShadow(k.box(0.25, 0.25, 1.6, 2.2, 2.5, -0.3, C.woodDark, Mat.Wood, 0, 30, 0))
	Kit.noShadow(k.box(0.6, 0.5, 0.5, 2.6, 2.5, -1.0, C.iron, Mat.Metal, 0, 30, 0))
	barrel(k, 3.4, 0, 2.6)
	k.tube(1.6, 0.1, 3.4, 2.3, 2.6, C.water, Mat.Glass)
	for i = 0, 3 do
		Kit.noShadow(k.box(0.2, 4, 0.5, -4.6 + i * 0.6, 2.2, -2.6, C.steel, Mat.Metal, -12, 0, 0)) -- заготовки клинков
	end
end

local function weaponRack(k, side)
	if HDModels.prop(k, "WeaponRack", nil) then
		hull(k, 5, 4.6, 1.6, 0, 0, 0)
		-- щит цвета команды остаётся у стойки
		k.tube(2.2, 0.3, 3.4, 1.4, 0.2, Kit.Team[side], Mat.Smooth, 80, 0, 0)
		Kit.noShadow(k.tube(0.7, 0.35, 3.4, 1.4, 0.1, C.steel, Mat.Metal, 80, 0, 0))
		return
	end
	k.box(5, 0.3, 0.3, 0, 3.6, 0, C.woodDark, Mat.Wood)
	k.box(5, 0.3, 0.3, 0, 1.0, 0.5, C.woodDark, Mat.Wood)
	k.box(0.3, 4, 0.3, -2.5, 2, 0.2, C.woodDark, Mat.Wood, 8, 0, 0)
	k.box(0.3, 4, 0.3, 2.5, 2, 0.2, C.woodDark, Mat.Wood, 8, 0, 0)
	for i = 0, 3 do
		local x = -1.8 + i * 1.2
		Kit.noShadow(k.tube(0.18, 6, x, 3.1, 0.1, C.wood, Mat.Wood, 8, 0, 0))
		Kit.noShadow(k.box(0.3, 0.9, 0.3, x, 6.3, -0.35, C.steel, Mat.Metal, 8, 45, 0))
	end
	k.tube(2.2, 0.3, 3.4, 1.4, 0.2, Kit.Team[side], Mat.Smooth, 80, 0, 0)
	Kit.noShadow(k.tube(0.7, 0.35, 3.4, 1.4, 0.1, C.steel, Mat.Metal, 80, 0, 0))
end

local function campfire(k)
	if raceDecor(k, "Campfire", 0, 0, 0, 0, 0.85) then
		local fire = Instance.new("Fire")
		fire.Size = 4
		fire.Heat = 6
		if Kit.Shape.decorLight then
			fire.Color, fire.SecondaryColor = Kit.Shape.decorLight, C.dark
		end
		fire.Parent = decorLight(k, 0, 1.4, 0, 18).Parent
		return
	end
	for i = 0, 7 do
		local s = k.sub(0, 0, 0, 0, i * 45, 0)
		Kit.noShadow(s.ball(0.9, 0, 0.3, -1.6, C.stoneDark, Mat.Slate))
	end
	for i = 0, 2 do
		k.tube(0.5, 2.6, 0, 0.7, 0, C.barkDark, Mat.Wood, 70, i * 60, 0)
	end
	flame(k, 0, 1.3, 0, 1.3)
	k.tube(1.4, 5, 3.6, 0.7, 0, C.bark, Mat.Wood, 90, 20, 0) -- бревно-скамья
	k.tube(1.4, 5, -3.2, 0.7, 1.4, C.bark, Mat.Wood, 90, -30, 0)
end
Castle.campfire = campfire
Castle.props = { tent = tent, well = well, haystack = haystack, cart = cart, weaponRack = weaponRack } -- для лагерей и хуторов на карте

------------------------------------------------------------------
-- Статичная часть замка: стены, башни, ворота без створок, двор
------------------------------------------------------------------

-- Строит замок стороны side. Возвращает таблицу gates[lane] = CFrame створки ворот (центр проёма на земле).
-- Угловой бастион: низкий круглый барабан чуть выше стены, с зубцами и жаровней. Соединяет две грани.
local function cornerBastion(k, d, height, side, rng)
	local stone = stoneOf(rng)
	Kit.solid(k.tube(d + 2.4, 3, 0, 0.5, 0, C.stoneDark, Mat.Stone))
	Kit.solid(k.tube(d, height, 0, height / 2, 0, stone, Mat.Stone))
	k.tube(d + 0.5, 0.6, 0, height * 0.5, 0, C.stoneLight, Mat.Brick)
	Kit.solid(k.tube(d + 2.2, 1.2, 0, height + 0.2, 0, C.stoneDark, Mat.Stone))
	merlonRing(k, 0, height + 0.8, 0, d / 2 + 0.6, math.floor(d * 0.9), stone)
	for i = 0, 5 do
		local s = k.sub(0, 0, 0, 0, i * 60 + 30, 0)
		Kit.noShadow(s.box(0.5, 2.4, 0.3, 0, height * 0.68, -(d / 2 + 0.02), C.dark, Mat.Slate))
	end
	if Kit.Shape.towerDecor then
		Kit.Shape.towerDecor(k, d, height, side, rng)
	end
	if Kit.Shape.bastionTop then
		Kit.Shape.bastionTop(k, d, height, side, rng) -- раса ставит на бастион своё: катушку, беседку, батарею
	else
		brazier(k, 0, height + 0.8, 0, 0.75)
	end
end

-- Площадка под будущее здание: каменный фундамент, разметка верёвкой, вывеска и стройматериалы.
-- Рамка k стоит в центре площадки, вывеска смотрит в -Z. w по ширине, d в глубину.
-- Невидимая деталь «BuildPlot» с атрибутами Side и Index отмечает место для кода, который будет ставить здания.
function Castle.buildPlot(k, w, d, side, index, rng)
	local slab = k.box(w, 0.5, d, 0, 0.1, 0, C.stoneDark, Mat.Stone)
	slab.Name = "BuildPlot"
	slab:SetAttribute("Side", side)
	slab:SetAttribute("Index", index)
	Kit.noShadow(k.box(w - 1.6, 0.14, d - 1.6, 0, 0.42, 0, C.stone, Mat.Pavement))
	-- бордюр из тёсаных камней по периметру
	local nx = math.floor(w / 2.2)
	for i = 1, nx do
		local x = -w / 2 + (i - 0.5) * (w / nx)
		for _, e in ipairs({ -1, 1 }) do
			Kit.noShadow(k.box(w / nx - 0.15, 0.5, 0.8, x, 0.45, e * (d / 2 - 0.4), Kit.vary(C.stoneLight, rng, 0.08), Mat.Stone))
		end
	end
	local nz = math.floor(d / 2.2)
	for i = 1, nz do
		local z = -d / 2 + (i - 0.5) * (d / nz)
		for _, e in ipairs({ -1, 1 }) do
			Kit.noShadow(k.box(0.8, 0.5, d / nz - 0.15, e * (w / 2 - 0.4), 0.45, z, Kit.vary(C.stoneLight, rng, 0.08), Mat.Stone))
		end
	end
	-- мостовая двора закрывает плиту: всё, что стоит на плите (y = 0.5), поднимаем до мостовой. Дома встают на неё сами
	k = k.sub(0, math.max(0, Kit.lift(k, 0, 0) - 0.5), 0, 0, 0, 0)
	-- у расы может быть своё здание на этой площадке (вход смотрит в -Z, во двор)
	if Kit.Shape.plotBuilding then
		Kit.Shape.plotBuilding(k, w, d, side, index, rng)
		return
	end
	-- колышки по углам и верёвка с флажками команды
	for _, ex in ipairs({ -1, 1 }) do
		for _, ez in ipairs({ -1, 1 }) do
			k.tube(0.3, 2.6, ex * (w / 2 - 0.4), 1.5, ez * (d / 2 - 0.4), C.woodDark, Mat.Wood)
		end
		Kit.noShadow(k.box(0.08, 0.08, d - 0.8, ex * (w / 2 - 0.4), 2.5, 0, C.cloth, Mat.Fabric))
		for j = -1, 1 do
			Kit.noShadow(k.box(0.06, 0.5, 0.4, ex * (w / 2 - 0.4), 2.2, j * d / 4, Kit.Team[side], Mat.Fabric))
		end
	end
	Kit.noShadow(k.box(w - 0.8, 0.08, 0.08, 0, 2.5, d / 2 - 0.4, C.cloth, Mat.Fabric))
	-- вывеска у входа на площадку
	local sx = -w / 2 + 2.2
	k.tube(0.35, 4.4, sx, 2.2, -d / 2 - 1.2, C.woodDark, Mat.Wood)
	k.box(3.2, 1.8, 0.2, sx, 3.9, -d / 2 - 1.35, C.woodLight, Mat.Planks)
	Kit.noShadow(k.box(3.4, 0.2, 0.26, sx, 4.85, -d / 2 - 1.35, C.woodDark, Mat.Wood))
	Kit.noShadow(k.box(0.22, 1.2, 0.08, sx, 3.9, -d / 2 - 1.47, C.woodDark, Mat.Wood, 0, 0, 40)) -- молот: рукоять
	Kit.noShadow(k.box(0.9, 0.45, 0.1, sx + 0.38, 4.36, -d / 2 - 1.48, C.iron, Mat.Metal, 0, 0, 40)) -- молот: боёк
	-- стройматериалы: штабель досок, тёсаные блоки, брёвна, козлы
	local pile = k.sub(w / 2 - 4.5, 0.5, d / 2 - 4, 0, rng:NextNumber(-12, 12), 0)
	for row = 0, 2 do
		for i = 0, 3 - row do
			Kit.noShadow(pile.box(0.9, 0.28, 6, (i - (3 - row) / 2) * 1.0, 0.16 + row * 0.3, 0, Kit.vary(C.woodLight, rng, 0.08), Mat.Planks,
				0, rng:NextNumber(-3, 3), 0))
		end
	end
	local blocks = k.sub(-w / 2 + 4.5, 0.5, d / 2 - 4, 0, rng:NextNumber(-10, 10), 0)
	for i = 0, 2 do
		blocks.box(2.2, 1.2, 1.4, (i - 1) * 2.4, 0.6, 0, Kit.vary(C.stoneLight, rng, 0.07), Mat.Stone)
	end
	blocks.box(2.2, 1.2, 1.4, -1.2, 1.8, 0.1, Kit.vary(C.stoneLight, rng, 0.07), Mat.Stone, 0, 6, 0)
	blocks.box(2.2, 1.2, 1.4, 1.3, 1.8, -0.1, Kit.vary(C.stoneLight, rng, 0.07), Mat.Stone, 0, -5, 0)
	local logs = k.sub(w / 2 - 5, 0.5, -d / 2 + 4, 0, 90 + rng:NextNumber(-8, 8), 0)
	for i = 0, 2 do
		logs.tube(0.9, 7, 0, 0.45, (i - 1) * 0.95, C.bark, Mat.Wood, 0, 0, 90)
	end
	logs.tube(0.9, 7, 0, 1.25, -0.45, C.bark, Mat.Wood, 0, 0, 90)
	logs.tube(0.9, 7, 0, 1.25, 0.5, C.barkDark, Mat.Wood, 0, 0, 90)
	-- козлы с доской и ящик с инструментом в середине
	local horse = k.sub(-1, 0.5, 0, 0, rng:NextNumber(-25, 25), 0)
	for _, e in ipairs({ -1, 1 }) do
		Kit.noShadow(horse.box(0.25, 2.2, 0.25, e * 1.8, 1.0, -0.5, C.woodDark, Mat.Wood, 16, 0, 0))
		Kit.noShadow(horse.box(0.25, 2.2, 0.25, e * 1.8, 1.0, 0.5, C.woodDark, Mat.Wood, -16, 0, 0))
	end
	horse.box(4.6, 0.25, 1.1, 0, 2.05, 0, C.woodLight, Mat.Planks)
	Kit.noShadow(horse.box(1.4, 0.5, 0.7, 0.6, 2.42, 0, C.wood, Mat.Planks, 0, 20, 0))
	Kit.noShadow(horse.box(0.16, 0.16, 1.3, -1.0, 2.26, 0, C.iron, Mat.Metal, 0, 35, 0))
end

-- originOverride (необязательно) — где поставить замок вместо его места на карте боя: так своя база игрока
-- (HomeBase) ставит тот же замок далеко за краем карты. Перед замка смотрит в -Z этой рамки.
function Castle.buildStatic(parent, side, Geo, Config, originOverride)
	local Map = Config.Map
	local rng = Random.new(100 + side)
	local facing = side == 1 and 1 or -1
	local y0 = Map.BaseHeight
	local center = Vector3.new(-facing * Map.CitadelX, y0, 0)
	local origin = originOverride or CFrame.lookAt(center, center + Vector3.new(facing, 0, 0))
	local model = Instance.new("Model")
	model.Name = "Castle" .. side
	local k = Kit.new(model, origin, 1, nil)

	local H = Map.WallHeight
	local apothem = Map.CastleApothem
	local R = Map.CastleRadius -- расстояние до угла и длина грани
	local gateW = Map.GateWidth

	-- Замок-сота: шесть граней. Рамка грани стоит в её середине, стена идёт вдоль X, наружу смотрит -Z.
	-- phi — угол грани от направления на врага: 0 передняя, ±60 передние боковые, ±120 задние боковые, 180 задняя.
	local function face(phi)
		local r = math.rad(phi)
		return k.sub(apothem * math.sin(r), 0, -apothem * math.cos(r), 0, -phi, 0)
	end
	local runMax = R - 14 -- по 7 с каждого конца занимают угловые башни

	-- Три передние грани: ворота посередине, по участку стены с каждой стороны
	local gates = {}
	for _, phi in ipairs({ -60, 0, 60 }) do
		local f = face(phi)
		local runLen = (runMax - (gateW + 14)) / 2
		for _, e in ipairs({ -1, 1 }) do
			wallRun(f.sub(e * (gateW / 2 + 7 + runLen / 2), 0, 0, 0, 0, 0), runLen, H, side, rng, true)
		end
		gatehouse(f, gateW, H, side, rng, Map.GateHeight, originOverride == nil)
		local worldZ = f.origin.Position.Z
		local lane = (worldZ < -1 and 1) or (worldZ > 1 and 3) or 2
		gates[lane] = f.origin
	end

	-- Три задние грани: сплошная стена без башен
	for _, phi in ipairs({ -120, 120, 180 }) do
		wallRun(face(phi), runMax, H, side, rng, phi ~= 180)
	end

	-- Углы соты: низкие круглые бастионы вровень со стеной, без шатров.
	-- Высокими остаются только привратные башни и Цитадель.
	for i = 0, 5 do
		local r = math.rad(30 + i * 60)
		cornerBastion(k.sub(R * math.sin(r), 0, -R * math.cos(r), 0, -(30 + i * 60), 0), 15, H + 1.5, side, rng)
	end

	-- Двор. Проходы от ворот к Цитадели остаются свободными, вдоль боковых стен четыре площадки
	-- под будущие здания, хозяйственный лагерь стоит за Цитаделью.
	local s = (side == 1) and 1 or -1 -- казарма стоит по разные стороны в локальных координатах
	for i, p in ipairs(Map.BuildPlots) do
		-- вход площадки (-Z рамки) смотрит во двор, к Цитадели: слева от неё поворот -90, справа +90
		local yaw = (p[1] < 0) and -90 or 90
		Castle.buildPlot(k.sub(p[1], 0, p[2], 0, yaw, 0), Map.BuildPlotSize[2], Map.BuildPlotSize[1], side, i, rng)
	end
	-- всё во дворе стоит на настоящей мостовой, а не на расчётной высоте
	local function yard(x, z, yaw)
		return k.sub(x, Kit.lift(k, x, z), z, 0, yaw, 0)
	end
	-- За Цитаделью стоит казарма (Map.BarracksX): большая, с комнатой внутри. Её место (x от -19 до 19,
	-- z от 22 до 60, вместе с площадкой перед дверью) держим пустым.
	if Kit.Shape.decor then
		-- палатки по бокам от Цитадели входом к ней, костёр у левой стены плаца: в задних углах их закрывали бастионы
		tent(yard(-36, 25, -70), side, rng)
		tent(yard(36, 25, 70), side, rng)
		campfire(yard(-40, -47, 0))
	else
		tent(yard(-44, 62, 60), side, rng)
		tent(yard(44, 62, -60), side, rng)
		campfire(yard(-36, 66, 0))
	end
	-- хозяйство у боковых углов
	well(yard(-58, -12, 0))
	smithy(yard(60, -12, -90))
	haystack(yard(60, 26, 0), rng)
	haystack(yard(55, 30, 0), rng)
	cart(yard(-58, 27, 110))
	-- плац перед Цитаделью, со стороны, свободной от казармы
	for i = 0, 2 do
		trainingDummy(yard(-s * 24 + i * 5, -55, 180))
	end
	archeryTarget(yard(-s * 33, -44, 180))
	archeryTarget(yard(-s * 27, -45, 190))
	weaponRack(yard(-s * 12, -60, 0), side)
	weaponRack(yard(s * 30, -58, 0), side)
	local stacks = { { s * 24, -46 }, { 66, 6 }, { -66, 6 }, { 24, 64 }, { -24, 64 }, { 46, 27 }, { -46, 27 },
		{ s * 20, -60 }, { -34, -56 } } -- не там, где через двор идут гиганты: от боковых ворот к Цитадели и у средних ворот
	for _, p in ipairs(stacks) do
		-- у заднего вала новая куча припасов шире старой: ставим её на 4 ближе, чтобы не уходила в стену
		local z = (Kit.Shape.decor and p[2] > 60) and p[2] - 4 or p[2]
		local st = yard(p[1], z, rng:NextNumber(0, 90))
		if not raceDecor(st, "Supplies", 0, 0, 0, 0, 0.7, true) then
			barrel(st, 0, 0, 0)
			barrel(st, 1.9, 0, 0.4)
			crate(st, -2.2, 0, 0.3, 2.2, rng:NextNumber(-20, 20))
			crate(st, -2.0, 2.2, 0.2, 1.6, rng:NextNumber(-30, 30))
			st.box(2.4, 0.9, 1.5, 0.6, 0.45, -1.9, C.cloth, Mat.Fabric, 0, rng:NextNumber(0, 60), 0)
		end
	end
	-- фонарные столбы вдоль проходов
	local lamps = { { -14, -54 }, { 14, -54 }, { -24, -28 }, { 24, -28 }, { -46, -42 }, { 46, -42 }, { -34, -36 }, { 34, -36 },
		{ -27, 4 }, { 27, 4 }, { -24, 26 }, { 24, 26 }, { -13, 24 }, { 13, 24 } }
	if Kit.Shape.decor then -- передняя пара стояла в чучелах: новые шире, отводим её к Цитадели
		lamps[1], lamps[2] = { -11, -46 }, { 11, -46 }
	end
	for _, p in ipairs(lamps) do
		local lamp = yard(p[1], p[2], 0)
		if raceDecor(lamp, "YardLamp", 0, 0, 0, 0, 0.95) then
			local at = Kit.Shape.decorLamp or { -1.1, 4.6 }
			decorLight(lamp, at[1], at[2], 0, 12) -- фонарь висит сбоку от столба
			hull(lamp, 1.1, 8, 1.1, LAMP_POST[Kit.Shape.decor] or 0, 0, 0)
			continue
		end
		lamp.box(1.2, 0.5, 1.2, 0, 0.25, 0, C.stoneDark, Mat.Stone)
		lamp.tube(0.45, 8, 0, 4, 0, C.woodDark, Mat.Wood)
		lamp.box(0.3, 0.3, 1.8, 0, 7.6, -0.8, C.woodDark, Mat.Wood)
		Kit.noShadow(lamp.box(0.2, 0.2, 1.3, 0, 7.1, -0.5, C.woodDark, Mat.Wood, -40, 0, 0))
		lamp.box(0.9, 1.2, 0.9, 0, 6.6, -1.5, C.iron, Mat.Metal)
		Kit.noShadow(lamp.box(1.2, 0.15, 1.2, 0, 7.25, -1.5, C.iron, Mat.Metal))
		flame(lamp, 0, 6.6, -1.5, 0.6)
	end

	model.Parent = parent
	return gates
end

------------------------------------------------------------------
-- Цитадель с крышей-штабом
------------------------------------------------------------------
Castle.RoofY = 36 -- высота пола крыши над основанием Цитадели

-- Верхний ярус между зубцами HD-корпуса и крышей-штабом: у Цитадели Полуночи зубцы кончаются на 29, а крыша лежит
-- с 34 на одних шпилях, и под ней была сквозная щель. Начинается заметно ниже зубцов (21), внутри них, и расширяется к крыше
function Castle.neck(k)
	local top = Castle.RoofY - 2
	local wall, dark = Color3.fromRGB(112, 114, 126), Color3.fromRGB(84, 85, 97)
	Kit.solid(k.box(17.6, top - 21, 17.6, 0, (top + 21) / 2, 0, wall, Mat.Brick)).Name = "RoofNeck"
	k.box(19.6, 1, 19.6, 0, top - 2.1, 0, dark, Mat.Stone)
	k.box(22, 0.9, 22, 0, top - 1.2, 0, wall, Mat.Stone)
	k.box(24.6, 0.8, 24.6, 0, top - 0.4, 0, dark, Mat.Stone)
	for f = 0, 3 do
		local s = k.sub(0, 0, 0, 0, f * 90, 0)
		for _, x in ipairs({ -5, 0, 5 }) do -- узкие светящиеся окна над зубцами
			Kit.noShadow(s.box(2, 2.9, 0.3, x, top - 4.3, -8.85, dark, Mat.Stone))
			Kit.noShadow(s.box(1.2, 2.1, 0.3, x, top - 4.3, -8.95, C.glow, Mat.Neon))
		end
	end
end

-- body (необязательно) — функция, которая сама строит корпус под крышей (HD-модель из Studio) и возвращает true
function Castle.citadel(k, side, rng, body)
	local stone = stoneOf(rng)
	local team = Kit.Team[side]

	-- Корпус под крышей раса может строить своей формы; крыша-штаб со столом, парапетом и лестницей общая.
	-- Корпус должен держать пол крыши (29 на 29 на высоте RoofY - 2) и оставлять место для лестницы сзади (z около 15.6).
	if body and body() then
		-- корпус уже построен
	elseif Kit.Shape.citadelBody then
		Kit.Shape.citadelBody(k, side, rng, Castle.RoofY)
	else
		Kit.solid(k.box(31, 4, 31, 0, 1, 0, C.stoneDark, Mat.Stone))
		for i = 0, 2 do
			Kit.solid(k.box(12 - i * 0.6, 1, 2, 0, 0.5 + i, -16.5 - (2 - i) * 1.6, C.stoneLight, Mat.Pavement)) -- крыльцо
		end
		Kit.solid(k.box(26, 31, 26, 0, 18.5, 0, stone, Mat.Stone))
		k.box(26.8, 0.7, 26.8, 0, 12, 0, C.stoneLight, Mat.Brick)
		k.box(26.8, 0.7, 26.8, 0, 23, 0, C.stoneLight, Mat.Brick)
		k.box(27.2, 3.4, 27.2, 0, 4.6, 0, stone:Lerp(C.stoneDark, 0.5), Mat.Stone)

		-- Четыре грани: пилястры, окна, пятна кладки
		for f = 0, 3 do
			local s = k.sub(0, 0, 0, 0, f * 90, 0)
			for _, x in ipairs({ -8.5, 8.5 }) do
				s.box(2, 31, 0.9, x, 18.5, -13.2, stone:Lerp(C.stoneLight, 0.4), Mat.Stone)
			end
			for row, y in ipairs({ 16, 27 }) do
				for _, x in ipairs({ -4.4, 0, 4.4 }) do
					if not (f == 0 and row == 1) then
						s.box(2.2, 4, 0.4, x, y, -13.05, C.stoneDark, Mat.Stone)
						Kit.noShadow(s.box(1.5, 3.2, 0.3, x, y, -13.2, C.glow, Mat.Neon))
						Kit.noShadow(s.box(0.2, 3.2, 0.34, x, y, -13.22, C.dark, Mat.Metal))
						Kit.noShadow(s.box(1.5, 0.2, 0.34, x, y + 0.3, -13.22, C.dark, Mat.Metal))
						s.box(2.6, 0.5, 0.9, x, y - 2.2, -13.3, C.stoneLight, Mat.Stone)
						s.box(2.6, 0.6, 0.7, x, y + 2.3, -13.2, C.stoneLight, Mat.Stone)
					end
				end
			end
			for _ = 1, 9 do
				Kit.noShadow(s.box(rng:NextNumber(1.4, 2.8), rng:NextNumber(0.8, 1.3), 0.16, rng:NextNumber(-11, 11), rng:NextNumber(6, 32), -13.04,
					Kit.vary(stone, rng, 0.14), Mat.Stone))
			end
			-- машикули под крышей
			for i = -4, 4 do
				Kit.noShadow(s.box(1.2, 1.4, 1.4, i * 3.1, 33.4, -13.7, C.stoneDark, Mat.Stone))
			end
		end

		-- Парадный вход
		k.box(8.4, 11, 1.2, 0, 8.5, -13.4, C.stoneLight, Mat.Stone)
		k.box(9.6, 1.2, 1.6, 0, 14.4, -13.5, C.stoneDark, Mat.Stone)
		k.box(2.2, 1.6, 1.7, 0, 14.6, -13.6, C.stoneLight, Mat.Stone)
		for i = 0, 5 do
			k.box(1.02, 9.4, 0.5, -2.75 + i * 1.1, 7.7, -13.9, (i % 2 == 0) and C.wood or C.woodDark, Mat.Planks)
		end
		for _, y in ipairs({ 5, 8, 11 }) do
			Kit.noShadow(k.box(6.7, 0.45, 0.6, 0, y, -14.0, C.iron, Mat.Metal))
		end
		Kit.noShadow(k.tube(0.9, 0.3, -0.7, 7.6, -14.25, C.brass, Mat.Metal, 90, 0, 0))
		Kit.noShadow(k.tube(0.9, 0.3, 0.7, 7.6, -14.25, C.brass, Mat.Metal, 90, 0, 0))
		wallTorch(k, -5.6, 8, -13.6)
		wallTorch(k, 5.6, 8, -13.6)
		banner(k, -8.5, 31, -13.7, 3.4, 13, side)
		banner(k, 8.5, 31, -13.7, 3.4, 13, side)
		-- большой герб над входом
		k.tube(5.4, 0.5, 0, 20, -13.2, C.gold, Mat.Metal, 90, 0, 0)
		k.tube(4.7, 0.6, 0, 20, -13.25, team, Mat.Smooth, 90, 0, 0)
		Kit.noShadow(k.box(2.2, 2.2, 0.25, 0, 20, -13.6, Kit.TeamLight[side], Mat.Smooth, 0, 0, 45))

		-- Угловые башенки
		for _, ex in ipairs({ -1, 1 }) do
			for _, ez in ipairs({ -1, 1 }) do
				local t = k.sub(ex * 13, 0, ez * 13, 0, 0, 0)
				Kit.solid(t.tube(9.6, 4, 0, 1, 0, C.stoneDark, Mat.Stone))
				Kit.solid(t.tube(8, 41, 0, 21.5, 0, stone, Mat.Stone))
				t.tube(8.5, 0.7, 0, 12, 0, C.stoneLight, Mat.Brick)
				t.tube(8.5, 0.7, 0, 23, 0, C.stoneLight, Mat.Brick)
				t.tube(9.8, 1.4, 0, 42.2, 0, C.stoneDark, Mat.Stone)
				merlonRing(t, 0, 42.9, 0, 4.4, 8, stone)
				coneRoof(t, 0, 45.4, 0, 10.5, 11, side)
				if Kit.Shape.towerDecor then
					Kit.Shape.towerDecor(t, 8, 41, side, rng)
				end
				for i = 0, 3 do
					local w = t.sub(0, 0, 0, 0, i * 90 + 45, 0)
					Kit.noShadow(w.box(0.5, 2.4, 0.3, 0, 30, -4.02, C.dark, Mat.Slate))
					Kit.noShadow(w.box(0.5, 2.4, 0.3, 0, 18, -4.02, C.dark, Mat.Slate))
				end
				if ez == -1 then
					flagPole(t, 0, 56.4, 0, 6, side, false)
				end
			end
		end
	end

	-- Крыша-штаб: пол, парапет с зубцами
	local R = Castle.RoofY
	local floor = Kit.solid(k.box(29, 2, 29, 0, R - 1, 0, C.stoneDark, Mat.Stone))
	floor.Name = "RoofFloor"
	Kit.noShadow(k.box(24, 0.12, 24, 0, R + 0.06, 0, C.stoneLight, Mat.Pavement))
	for f = 0, 3 do
		local s = k.sub(0, 0, 0, 0, f * 90, 0)
		Kit.solid(s.box(20, 1.5, 1.2, 0, R + 0.75, -13.9, stone, Mat.Stone))
		for i = -3, 3 do
			if not (f == 2 and i == 0) then -- сзади проход к лестнице
				s.box(1.8, 1.8, 1.2, i * 3, R + 2.4, -13.9, stone, Mat.Stone)
			end
		end
	end

	-- Ковёр, стол с картой боя
	Kit.noShadow(k.box(13, 0.1, 10, 0, R + 0.16, -5, team:Lerp(C.dark, 0.25), Mat.Fabric))
	Kit.noShadow(k.box(12, 0.11, 9, 0, R + 0.2, -5, team, Mat.Fabric))
	Kit.noShadow(k.box(13, 0.12, 0.5, 0, R + 0.18, -9.8, C.gold, Mat.Fabric))
	Kit.noShadow(k.box(13, 0.12, 0.5, 0, R + 0.18, -0.2, C.gold, Mat.Fabric))
	for _, x in ipairs({ -3.2, 3.2 }) do
		for _, z in ipairs({ -7.4, -3.2 }) do
			k.box(0.6, 2.6, 0.6, x, R + 1.3, z, C.woodDark, Mat.Wood)
			Kit.noShadow(k.box(0.8, 0.3, 0.8, x, R + 0.3, z, C.woodDark, Mat.Wood))
		end
	end
	k.box(7.0, 0.3, 0.3, 0, R + 0.9, -7.4, C.woodDark, Mat.Wood)
	k.box(7.0, 0.3, 0.3, 0, R + 0.9, -3.2, C.woodDark, Mat.Wood)
	local tableTop = Kit.solid(k.box(8, 0.4, 5.6, 0, R + 2.8, -5.3, C.wood, Mat.Planks))
	tableTop.Name = "MapTable"
	Kit.noShadow(k.box(8.2, 0.2, 5.8, 0, R + 2.55, -5.3, C.woodDark, Mat.Wood))

	-- Карта на столе, как её видит игрок: своя база ближе, вражеская дальше
	local my = R + 3.02
	Kit.noShadow(k.box(7.2, 0.05, 4.9, 0, my, -5.3, Color3.fromRGB(196, 178, 132), Mat.Fabric)) -- пергамент
	Kit.noShadow(k.box(6.6, 0.06, 4.3, 0, my + 0.01, -5.3, Color3.fromRGB(96, 128, 66), Mat.Fabric))
	Kit.noShadow(k.box(6.6, 0.07, 0.34, 0, my + 0.02, -5.3, Color3.fromRGB(70, 120, 150), Mat.Fabric, 0, 6, 0)) -- река
	for _, dx in ipairs({ -2.2, 0, 2.2 }) do
		Kit.noShadow(k.box(0.26, 0.07, 3.7, dx, my + 0.03, -5.3, Color3.fromRGB(170, 146, 100), Mat.Fabric))
		for _, dz in ipairs({ -1.25, -0.75, 0.75, 1.25 }) do
			local col = (dz > 0) and team or Kit.Team[3 - side]
			Kit.noShadow(k.tube(0.22, 0.4, dx + 0.3, my + 0.22, -5.3 + dz, col, Mat.Smooth)) -- фишки башен
		end
	end
	Kit.noShadow(k.box(0.9, 0.5, 0.6, 0, my + 0.27, -3.4, team, Mat.Smooth))
	Kit.noShadow(k.box(0.9, 0.5, 0.6, 0, my + 0.27, -7.2, Kit.Team[3 - side], Mat.Smooth))
	Kit.noShadow(k.tube(0.25, 0.7, 0, my + 0.8, -3.4, team, Mat.Smooth))
	Kit.noShadow(k.tube(0.25, 0.7, 0, my + 0.8, -7.2, Kit.Team[3 - side], Mat.Smooth))
	-- мелочи на столе: свитки, чернильница, свечи, кинжал
	Kit.noShadow(k.tube(0.3, 1.8, 3.3, my + 0.15, -4.2, C.cloth, Mat.Fabric, 90, 20, 0))
	Kit.noShadow(k.tube(0.3, 1.6, 3.4, my + 0.15, -4.8, C.cloth, Mat.Fabric, 90, -15, 0))
	Kit.noShadow(k.tube(0.35, 0.4, -3.4, my + 0.2, -3.7, C.dark, Mat.Glass))
	Kit.noShadow(k.box(0.06, 0.9, 0.2, -3.3, my + 0.7, -3.7, C.white, Mat.Fabric, 0, 0, -20)) -- перо
	for _, x in ipairs({ -3.5, 3.5 }) do
		Kit.noShadow(k.tube(0.5, 0.15, x, my + 0.08, -7.3, C.brass, Mat.Metal))
		Kit.noShadow(k.tube(0.22, 0.9, x, my + 0.55, -7.3, C.white, Mat.Smooth))
		local wick = Kit.noShadow(k.ball(0.26, x, my + 1.12, -7.3, C.fire, Mat.Neon))
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 200, 130)
		light.Range = 10
		light.Brightness = 0.8
		light.Parent = wick
	end
	Kit.noShadow(k.box(0.12, 0.08, 1.4, -3.0, my + 0.06, -6.4, C.steel, Mat.Metal, 0, 35, 0))
	Kit.noShadow(k.box(0.5, 0.1, 0.12, -2.65, my + 0.06, -5.9, C.brass, Mat.Metal, 0, 35, 0))

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "DraftTable"
	prompt.ActionText = "Собрать армию"
	prompt.ObjectText = "Карта боя"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 14
	prompt.Enabled = false -- в «Главнокомандующем» армию не собирают за столом: стол остаётся украшением
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute("Side", side)
	prompt.Parent = tableTop

	-- Шатёр над столом
	for _, x in ipairs({ -6.2, 6.2 }) do
		for _, z in ipairs({ -10.2, -0.6 }) do
			k.tube(0.45, 8.4, x, R + 4.2, z, C.woodDark, Mat.Wood)
		end
	end
	k.box(0.4, 0.4, 10.6, 0, R + 11.2, -5.4, C.woodDark, Mat.Wood)
	k.box(7.6, 0.18, 10.8, -3.2, R + 9.75, -5.4, team, Mat.Fabric, 0, 0, 26)
	k.box(7.6, 0.18, 10.8, 3.2, R + 9.75, -5.4, team, Mat.Fabric, 0, 0, -26)
	for _, x in ipairs({ -6.6, 6.6 }) do
		Kit.noShadow(k.box(0.14, 0.9, 10.8, x, R + 7.9, -5.4, C.gold, Mat.Fabric))
	end

	-- Остальное убранство крыши
	brazier(k, -10.5, R, -10.5, 0.75)
	brazier(k, 10.5, R, -10.5, 0.75)
	flagPole(k, 0, R, 9.5, 20, side, true)
	for _, x in ipairs({ -9.5, 9.5 }) do -- знамёна на стойках
		k.tube(0.35, 9, x, R + 4.5, 4, C.woodDark, Mat.Wood)
		k.box(2.6, 0.3, 0.3, x, R + 8.6, 4, C.woodDark, Mat.Wood)
		k.box(2.4, 5.5, 0.12, x, R + 5.7, 4, team, Mat.Fabric)
		Kit.noShadow(k.box(1.1, 1.1, 0.14, x, R + 6.2, 4, Kit.TeamLight[side], Mat.Fabric, 0, 0, 45))
		Kit.noShadow(k.box(2.4, 0.3, 0.14, x, R + 3.1, 4, C.gold, Mat.Fabric))
		k.box(1.6, 0.4, 1.6, x, R + 0.2, 4, C.stoneDark, Mat.Stone)
	end
	-- подзорная труба на треноге
	local scope = k.sub(8.5, R, -3, 0, -25, 0)
	for i = 0, 2 do
		scope.sub(0, 0, 0, 0, i * 120, 0).tube(0.16, 4.4, 0, 2.0, -0.7, C.woodDark, Mat.Wood, 18, 0, 0)
	end
	scope.tube(0.5, 2.6, 0, 4.3, -0.4, C.brass, Mat.Metal, 80, 0, 0)
	Kit.noShadow(scope.tube(0.66, 0.5, 0, 4.52, -1.6, C.brass, Mat.Metal, 80, 0, 0))
	-- сундук, скамьи, стойка с оружием
	k.box(3, 1.6, 1.8, -9.5, R + 0.8, -2, C.wood, Mat.Planks)
	Kit.noShadow(k.box(3.1, 0.3, 1.9, -9.5, R + 1.7, -2, C.woodDark, Mat.Wood))
	Kit.noShadow(k.box(0.5, 0.6, 0.2, -9.5, R + 1.1, -2.95, C.brass, Mat.Metal))
	for _, x in ipairs({ -9.6, -9.6 + 3.2 }) do
		Kit.noShadow(k.box(0.25, 1.7, 1.9, x + 0.0, R + 0.85, -2, C.iron, Mat.Metal))
	end
	k.box(5, 0.35, 1.4, 0, R + 1.3, -0.9, C.wood, Mat.Planks) -- скамья за спиной игрока
	k.box(0.4, 1.2, 1.2, -2, R + 0.6, -0.9, C.woodDark, Mat.Wood)
	k.box(0.4, 1.2, 1.2, 2, R + 0.6, -0.9, C.woodDark, Mat.Wood)
	weaponRack(k.sub(9.8, R, 8.5, 0, -90, 0), side)
	barrel(k, -10.4, R, 8.6)
	crate(k, -8.2, R, 10, 2, 14)

	-- Приставная лестница сзади: по ней можно вернуться на крышу
	local ladder = Instance.new("TrussPart")
	ladder.Name = "Ladder"
	ladder.Anchored = true
	ladder.Size = Vector3.new(2, R + 2, 2)
	ladder.CFrame = k.origin * CFrame.new(0, (R + 2) / 2, 15.6)
	ladder.Color = C.woodDark
	ladder.Material = Mat.Wood
	ladder.Parent = k.parent
end

-- Невидимый барьер по краю крыши. На сервере он проходим; клиент делает его твёрдым,
-- пока игрок не подтвердил армию на этот ход.
function Castle.roofBarrier(parent, cf, side)
	local R = Castle.RoofY
	local folder = Instance.new("Folder")
	folder.Name = "RoofBarrier" .. side
	for f = 0, 3 do
		local c = cf * CFrame.Angles(0, math.rad(f * 90), 0) * CFrame.new(0, R + 20, -13.0)
		local p = Kit.newPart(folder, Vector3.new(28, 40, 1), c, C.white)
		p.Name = "RoofBarrier"
		p.CanCollide = false -- драфта больше нет, с крыши можно уйти всегда
		p.Transparency = 1
		p.CastShadow = false
		p:SetAttribute("Side", side)
	end
	local lid = Kit.newPart(folder, Vector3.new(28, 1, 28), cf * CFrame.new(0, R + 40, 0), C.white)
	lid.Name = "RoofBarrier"
	lid.CanCollide = false
	lid.Transparency = 1
	lid.CastShadow = false
	lid:SetAttribute("Side", side)
	folder.Parent = parent
	return folder
end

------------------------------------------------------------------
-- Башня линии
------------------------------------------------------------------
function Castle.tower(k, side, rng)
	local stone = stoneOf(rng)
	for i = 0, 4 do
		local s = k.sub(0, 0, 0, 0, i * 72 + rng:NextNumber(-15, 15), 0)
		local d = rng:NextNumber(2.2, 3.6)
		s.box(d, d * 0.7, d, 0, 0.3, -6.2, Kit.vary(C.stoneDark, rng, 0.1), Mat.Slate, rng:NextNumber(-15, 15), rng:NextNumber(0, 90), 0)
	end
	Kit.solid(k.tube(11.5, 4, 0, 1, 0, C.stoneDark, Mat.Stone))
	Kit.solid(k.tube(9, 20, 0, 10, 0, stone, Mat.Stone))
	k.tube(9.5, 0.6, 0, 7, 0, C.stoneLight, Mat.Brick)
	k.tube(9.5, 0.6, 0, 14, 0, C.stoneLight, Mat.Brick)
	Kit.solid(k.tube(11.6, 1.6, 0, 20.4, 0, C.stoneDark, Mat.Stone))
	for i = 0, 11 do
		local s = k.sub(0, 0, 0, 0, i * 30, 0)
		Kit.noShadow(s.box(0.9, 1.1, 1.1, 0, 19.2, -5.0, C.stoneDark, Mat.Stone)) -- кронштейны
	end
	merlonRing(k, 0, 21.2, 0, 5.2, 10, stone)
	for i = 0, 5 do
		local s = k.sub(0, 0, 0, 0, i * 60, 0)
		Kit.noShadow(s.box(0.5, 2.4, 0.3, 0, (i % 2 == 0) and 10.5 or 16.5, -4.52, C.dark, Mat.Slate))
		Kit.noShadow(s.box(rng:NextNumber(1.4, 2.8), rng:NextNumber(0.8, 1.2), 0.2, rng:NextNumber(-1.5, 1.5), rng:NextNumber(4, 18), -4.5,
			Kit.vary(stone, rng, 0.14), Mat.Stone))
	end
	-- дверь со стороны своей базы и крыльцо
	k.box(2.6, 4.2, 0.5, 0, 4.1, 4.4, C.woodDark, Mat.Planks)
	Kit.noShadow(k.box(2.8, 0.4, 0.6, 0, 3.2, 4.45, C.iron, Mat.Metal))
	Kit.noShadow(k.box(2.8, 0.4, 0.6, 0, 5.2, 4.45, C.iron, Mat.Metal))
	k.box(3.4, 0.6, 0.8, 0, 6.5, 4.4, C.stoneLight, Mat.Stone)
	Kit.solid(k.box(4, 2, 3, 0, 1, 6, C.stoneDark, Mat.Stone))
	-- шатёр на столбах и сигнальная жаровня
	for i = 0, 5 do
		local s = k.sub(0, 0, 0, 0, i * 60 + 30, 0)
		s.box(0.5, 4.4, 0.5, 0, 23.4, -4.2, C.woodDark, Mat.Wood)
	end
	coneRoof(k, 0, 25.6, 0, 12.5, 11, side)
	flagPole(k, 0, 36.6, 0, 5, side, false)
	brazier(k, 0, 21.2, 0, 0.75)
	banner(k, 0, 18.5, -4.6, 2.6, 8, side)
	if Kit.Shape.towerDecor then
		Kit.Shape.towerDecor(k, 9, 20, side, rng)
	end
end

-- Руины на месте разрушенной башни или казармы
function Castle.rubble(k, size, rng)
	local r = math.max(size[1], size[3]) / 2
	k.tube(r * 1.9, 2.5, 0, 1.2, 0, C.stoneDark, Mat.Stone, rng:NextNumber(-4, 4), 0, rng:NextNumber(-4, 4))
	k.tube(r * 1.5, 3, 0.5, 3.6, 0.3, C.stone, Mat.Stone, rng:NextNumber(-8, 8), 0, rng:NextNumber(-8, 8))
	for _ = 1, 14 do
		local a, d = rng:NextNumber(0, 6.28), rng:NextNumber(0.4, 1.7) * r
		local s = rng:NextNumber(1, 3)
		k.box(s, s * 0.7, s * 1.2, math.cos(a) * d, s * 0.3, math.sin(a) * d, Kit.vary(C.stone, rng, 0.15), Mat.Stone,
			rng:NextNumber(-30, 30), rng:NextNumber(0, 180), rng:NextNumber(-30, 30))
	end
	for _ = 1, 4 do
		local a, d = rng:NextNumber(0, 6.28), rng:NextNumber(0.5, 1.4) * r
		k.box(0.5, 0.5, rng:NextNumber(4, 7), math.cos(a) * d, 1.2, math.sin(a) * d, C.barkDark, Mat.Wood,
			rng:NextNumber(-35, 35), rng:NextNumber(0, 180), 0)
	end
	local ember = Kit.noShadow(k.ball(0.8, 0, 4.6, 0, C.fire, Mat.Neon))
	local smoke = Instance.new("Smoke")
	smoke.Color = Color3.fromRGB(70, 70, 70)
	smoke.Size = 6
	smoke.RiseVelocity = 6
	smoke.Opacity = 0.35
	smoke.Parent = ember
end

------------------------------------------------------------------
-- Казарма
------------------------------------------------------------------
function Castle.barracks(k, side, rng)
	if Kit.Shape.barracks then
		return Kit.Shape.barracks(k, side, rng)
	end
	local team = Kit.Team[side]
	Kit.solid(k.box(12.4, 2, 12.4, 0, 0.6, 0, C.stoneDark, Mat.Stone))
	Kit.solid(k.box(11.4, 6, 11.4, 0, 4.6, 0, C.plaster, Mat.Plaster))
	-- фахверк: стойки, ригели, раскосы
	for f = 0, 3 do
		local s = k.sub(0, 0, 0, 0, f * 90, 0)
		for _, x in ipairs({ -5.6, -1.9, 1.9, 5.6 }) do
			s.box(0.5, 6, 0.3, x, 4.6, -5.75, C.woodDark, Mat.Wood)
		end
		s.box(11.6, 0.5, 0.3, 0, 7.4, -5.75, C.woodDark, Mat.Wood)
		s.box(11.6, 0.5, 0.3, 0, 1.85, -5.75, C.woodDark, Mat.Wood)
		s.box(0.4, 6.6, 0.28, -3.75, 4.6, -5.76, C.woodDark, Mat.Wood, 0, 0, 32)
		s.box(0.4, 6.6, 0.28, 3.75, 4.6, -5.76, C.woodDark, Mat.Wood, 0, 0, -32)
		if f ~= 0 then
			s.box(1.8, 2.2, 0.3, 0, 5.2, -5.76, C.dark, Mat.Glass)
			Kit.noShadow(s.box(1.4, 1.8, 0.32, 0, 5.2, -5.78, C.glow, Mat.Neon))
			Kit.noShadow(s.box(0.14, 1.9, 0.36, 0, 5.2, -5.8, C.woodDark, Mat.Wood))
			Kit.noShadow(s.box(2.2, 0.3, 0.6, 0, 3.95, -5.85, C.woodDark, Mat.Wood))
		end
	end
	-- дверь, навес и щиты у входа
	k.box(2.8, 4.6, 0.4, 0, 3.9, -5.8, C.wood, Mat.Planks)
	Kit.noShadow(k.box(3.0, 0.35, 0.5, 0, 2.6, -5.85, C.iron, Mat.Metal))
	Kit.noShadow(k.box(3.0, 0.35, 0.5, 0, 5.2, -5.85, C.iron, Mat.Metal))
	k.box(5, 0.25, 2.6, 0, 6.9, -7.0, C.roofDark, Mat.Shingles, -18, 0, 0)
	k.box(0.3, 5.2, 0.3, -2.3, 3.6, -8.0, C.woodDark, Mat.Wood)
	k.box(0.3, 5.2, 0.3, 2.3, 3.6, -8.0, C.woodDark, Mat.Wood)
	for _, x in ipairs({ -4, 4 }) do
		k.tube(1.9, 0.3, x, 4.6, -5.95, team, Mat.Smooth, 90, 0, 0)
		Kit.noShadow(k.tube(0.6, 0.36, x, 4.6, -6.0, C.steel, Mat.Metal, 90, 0, 0))
	end
	-- двускатная крыша: ступенчатый фронтон под скатами
	for i = 0, 3 do
		k.box(11.4 - i * 2.9, 1.0, 11.2, 0, 8.1 + i * 1.0, 0, C.plaster:Lerp(C.woodDark, 0.25), Mat.Plaster)
	end
	local roofColor = team:Lerp(C.roofDark, 0.45)
	k.box(8.6, 0.5, 13.2, -3.4, 9.9, 0, roofColor, Mat.Shingles, 0, 0, 36)
	k.box(8.6, 0.5, 13.2, 3.4, 9.9, 0, roofColor, Mat.Shingles, 0, 0, -36)
	k.box(0.7, 0.7, 13.4, 0, 12.5, 0, C.woodDark, Mat.Wood)
	Kit.solid(k.box(1.8, 5, 1.8, 3.2, 11.6, 3, C.stoneDark, Mat.Brick)) -- труба
	k.box(2.2, 0.5, 2.2, 3.2, 14.2, 3, C.stoneDark, Mat.Stone)
	local chimney = Kit.noShadow(k.ball(0.5, 3.2, 14.6, 3, C.dark, Mat.Slate))
	local smoke = Instance.new("Smoke")
	smoke.Color = Color3.fromRGB(190, 190, 190)
	smoke.Size = 3
	smoke.RiseVelocity = 4
	smoke.Opacity = 0.2
	smoke.Parent = chimney
	weaponRack(k.sub(7.6, 0, 0, 0, 90, 0), side)
	barrel(k, -7.2, 0, 3.4)
	barrel(k, -7.4, 0, 1.2)
	crate(k, -7.2, 0, -2, 2, 10)
	flagPole(k, -4.4, 11.2, -4, 5, side, false)
end

return Castle
