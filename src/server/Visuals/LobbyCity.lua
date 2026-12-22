-- ModuleScript "LobbyCity" -> Visuals
-- Всё, что видно вокруг площади лобби, но куда нельзя дойти: город террасами с собором и колокольней,
-- ущелье с рекой, замок с закрытыми воротами на том берегу, море и дальний город в дымке.
-- Координаты — от центра площади (LobbyCastle.CENTER): +X в сторону города, -X к ущелью и замку.
-- Детали не сталкиваются и не ловят лучи. Дальнее нарочно простое: телефон рисует его большими кусками.

local Kit = require(script.Parent:WaitForChild("Kit"))
local site = require(script.Parent:WaitForChild("LobbyHD")).site -- постройку из деталей потом сменит HD-модель
local M = Kit.Mat

local City = {}

local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local PLASTER = { rgb(232, 208, 164), rgb(218, 186, 138), rgb(240, 222, 188), rgb(208, 172, 126), rgb(226, 196, 156) }
local ROOF = { rgb(176, 92, 58), rgb(156, 76, 48), rgb(190, 108, 68) }
local SAND = rgb(204, 180, 138)
local SAND_DARK = rgb(168, 144, 106)
local WINDOW = rgb(255, 190, 104) -- тёплый свет в окнах: Neon без PointLight, телефону это бесплатно
local WINDOW_DARK = rgb(70, 54, 46)
local WOOD = rgb(98, 66, 42)
local GOLD = rgb(222, 178, 70)
local CASTLE = rgb(186, 180, 168)
local CASTLE_DARK = rgb(146, 140, 130)
local SLATE = rgb(70, 88, 120)
local LEAF = { rgb(74, 108, 50), rgb(92, 124, 54), rgb(62, 92, 46) }

City.WATER_Y = -72 -- уровень реки от пола площади
City.CASTLE_X = -178 -- лицо замка на том берегу
City.CASTLE_Y = 16 -- порог ворот: замок выше площади
local BED = -82
local BOTTOM = -88
local STEP = 4 -- сетка вокселей Roblox

local function smooth(t)
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end
local function mix(a, b, t)
	return a + (b - a) * t
end

-- Точка по углу и радиусу: угол 0 — середина стены города, плюс — в сторону +Z
function City.polar(deg, r)
	local a = math.rad(deg)
	return math.cos(a) * r, math.sin(a) * r
end

------------------------------------------------------------------
-- Форма земли
------------------------------------------------------------------
-- Высота земли от пола площади. Вторым значением — true в русле реки.
function City.height(x, z)
	local r = math.sqrt(x * x + z * z)
	local n = math.noise(x / 31 + 3.3, z / 31 - 8.1)
	local gx = -116 - 10 * math.sin(z / 55)
	local half = 47 + 5 * n
	local h
	if x > gx then
		-- берег города: четыре террасы, к обрыву сходят на нет
		local ang = math.abs(math.deg(math.atan2(z, x)))
		local rise = 9 * smooth((r - 80) / 10) + 18 * smooth((r - 116) / 10) + 20 * smooth((r - 160) / 12) + 22 * smooth((r - 208) / 14)
		h = -1.5 + rise * (1 - smooth((ang - 66) / 44)) + n * 2
		if r < 80 then
			h = math.min(h, -1.5) -- под полом площади
		end
	else
		-- берег замка: ровная площадка, по сторонам скалистые холмы
		local side = smooth((math.abs(z) - 84) / 40)
		h = mix(City.CASTLE_Y - 0.5, 14 + 20 * n + 0.08 * math.abs(x + 170), side)
	end
	-- край земли: дальше море
	local e = math.max(math.abs(z) - 214, x - 284, -x - 268) + n * 18
	h = mix(h, BOTTOM, smooth(e / 34))
	local d = math.abs(x - gx)
	if d < half then
		h = mix(h, BED, smooth((half - d) / 15))
	end
	return h, d < half and h < City.WATER_Y
end

-- Рельеф и вода. Идёт отдельным потоком с паузами: пол площади — деталь, игроку рельеф не нужен, чтобы стоять.
function City.terrain(c)
	local terrain = workspace.Terrain
	local count = 0
	for x = -302, 314, STEP do
		for z = -246, 246, STEP do
			if x * x + z * z > 70 * 70 then -- под площадью стоит каменный бастион
				local h, river = City.height(x, z)
				if h > BOTTOM + 2 then
					local slope = math.max(math.abs(h - City.height(x + STEP, z)), math.abs(h - City.height(x, z + STEP))) / STEP
					local patch = math.noise(x / 19 - 4.4, z / 19 + 1.7)
					local material = Enum.Material.Grass
					if h < City.WATER_Y + 2 then
						material = Enum.Material.Slate
					elseif slope > 0.9 then
						material = patch > 0.05 and Enum.Material.Sandstone or Enum.Material.Rock
					elseif patch > 0.2 then
						material = Enum.Material.LeafyGrass
					end
					if river then
						terrain:FillBlock(CFrame.new(c + Vector3.new(x, (City.WATER_Y + BOTTOM) / 2, z)),
							Vector3.new(STEP, City.WATER_Y - BOTTOM, STEP), Enum.Material.Water)
					end
					terrain:FillBlock(CFrame.new(c + Vector3.new(x, (h + BOTTOM) / 2, z)), Vector3.new(STEP, h - BOTTOM, STEP), material)
					count += 1
					if count % 1200 == 0 then
						task.wait()
					end
				end
			end
		end
	end
end

------------------------------------------------------------------
-- Узлы
------------------------------------------------------------------
-- Двускатная крыша из двух клиньев: конёк вдоль X рамки, скаты вперёд и назад. y — низ крыши.
local function gable(k, w, h, d, x, y, z, color, material)
	for _, s in ipairs({ -1, 1 }) do
		local p = Instance.new("WedgePart")
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Size = Vector3.new(w, h, d / 2)
		-- у клина высокая сторона сзади (+Z), поэтому задний скат развёрнут
		p.CFrame = k.origin * CFrame.new(x, y + h / 2, z + s * d / 4) * CFrame.Angles(0, s > 0 and math.pi or 0, 0)
		p.Color = color
		p.Material = material or M.RoofTiles
		p.Parent = k.parent
	end
end
City.gable = gable

-- Коническая крыша ступенями: черепица рядами
local function cone(k, d, h, x, y, z, color, steps, material)
	steps = steps or 5
	for i = 0, steps - 1 do
		local t = i / steps
		k.tube(d * (1 - t * 0.92), h / steps + 0.05, x, y + h * (i + 0.5) / steps, z, color, material or M.RoofTiles)
	end
end
City.cone = cone

local function crenels(k, x0, x1, y, z, step, size, color)
	local n = math.floor((x1 - x0) / step)
	for i = 0, n do
		Kit.noShadow(k.box(size, size, size, x0 + (x1 - x0) * i / n, y + size / 2, z, color, M.Limestone))
	end
end

-- Дом: штукатурка до самой земли, черепица, ряд окон под крышей на сторону площади (-Z рамки).
-- Нижних окон нет: их закрывает стена площади или дома ниже по склону. detail — папка мелочи для дальних рядов.
local function house(parent, cf, w, h, d, rng, detail)
	parent = site(parent, "Lobby_House", cf, { w * 1.1, h * 1.3, d * 1.15 }, { exact = true, base = 12 })
	if detail then
		detail = Instance.new("Folder")
		detail.Name = "FarDetail"
		detail.Parent = parent
	end
	local k = Kit.new(parent, cf)
	k.box(w, h + 12, d, 0, h / 2 - 6, 0, PLASTER[rng:NextInteger(1, #PLASTER)], M.Plaster)
	local roof = ROOF[rng:NextInteger(1, #ROOF)]
	if rng:NextNumber() < 0.55 then
		gable(k, w + 2, h * 0.24 + 2, d + 3, 0, h, 0, roof)
	else -- щипцом к площади
		gable(k.sub(0, 0, 0, 0, 90, 0), d + 3, w * 0.34, w + 2, 0, h, 0, roof)
	end
	-- труба с дымком у части домов первого ряда (в лёгкой графике дым гаснет сам)
	if not detail and rng:NextNumber() < 0.45 then
		local top = k.box(2.6, 9, 2.6, w * 0.28, h + 5, d * 0.2, SAND_DARK, M.Limestone)
		local smoke = Instance.new("ParticleEmitter")
		smoke.Rate = 1.4
		smoke.Lifetime = NumberRange.new(6, 9)
		smoke.Speed = NumberRange.new(2, 3)
		smoke.SpreadAngle = Vector2.new(8, 8)
		smoke.Acceleration = Vector3.new(0.3, 0.1, 0.5)
		smoke.Size = NumberSequence.new(2, 7)
		smoke.Transparency = NumberSequence.new(0.72, 1)
		smoke.Color = ColorSequence.new(rgb(226, 214, 204))
		smoke.Parent = top
	end
	local cols = detail and 2 or 3
	local win = Kit.new(detail or parent, cf)
	for i = 1, cols do
		local lit = rng:NextNumber() < 0.7
		win.box(detail and 3 or 2.2, detail and 4.6 or 3.8, 0.4, (i - (cols + 1) / 2) * w / (cols + 0.4), h - 5, -d / 2 - 0.05,
			lit and WINDOW or WINDOW_DARK, lit and M.Neon or M.Smooth)
	end
end

local function tree(parent, pos, rng, s)
	local cypress = rng:NextNumber() < 0.4
	parent = site(parent, cypress and "Lobby_Cypress" or "Prop_Oak", CFrame.new(pos) * CFrame.Angles(0, pos.X + pos.Z, 0),
		cypress and { 5 * s, 17 * s, 5 * s } or { 12 * s, 14 * s, 12 * s })
	local k = Kit.new(parent, CFrame.new(pos), s)
	if cypress then
		k.tube(4, 16, 0, 7, 0, LEAF[3], M.Leaf)
	else
		k.tube(1.2, 6, 0, 2.5, 0, WOOD, M.Wood)
		k.ball(9, 0, 8, 0, LEAF[rng:NextInteger(1, 3)], M.Leaf)
	end
end

------------------------------------------------------------------
-- Город
------------------------------------------------------------------
-- Собор с расписным куполом: главная примета города
local function cathedral(parent, cf)
	parent = site(parent, "Lobby_Cathedral", cf, { 72, 101, 66 }, { exact = true, base = 32 })
	local k = Kit.new(parent, cf, 1.15)
	k.box(60, 30, 54, 0, -13, 0, SAND_DARK, M.Limestone)
	k.box(54, 34, 46, 0, 17, 0, SAND, M.Limestone)
	k.box(57, 2.4, 49, 0, 34.5, 0, SAND_DARK, M.Limestone)
	-- фасад к площади: портик с колоннами и круглое окно
	k.box(26, 30, 6, 0, 15, -25, SAND, M.Limestone)
	gable(k.sub(0, 0, 0, 0, 90, 0), 7, 8, 28, 25, 30, 0, ROOF[1])
	for i = -2, 2 do
		k.tube(2.6, 24, i * 5.4, 12, -29.5, rgb(236, 222, 192), M.Limestone)
	end
	k.box(29, 2, 5, 0, 24.8, -29.5, SAND_DARK, M.Limestone)
	-- барабан с окнами и купол
	k.tube(47, 13, 0, 42, 0, SAND, M.Limestone)
	k.tube(49.5, 1.6, 0, 49, 0, GOLD, M.Metal)
	for i = 0, 11 do
		local a = math.rad(i * 30)
		Kit.noShadow(k.box(3.4, 8, 0.8, math.sin(a) * 23.4, 42, math.cos(a) * 23.4, WINDOW, M.Neon, 0, i * 30, 0))
	end
	k.ball(46, 0, 49, 0, rgb(46, 138, 140), M.Smooth)
	for i = 0, 3 do -- золотые рёбра: тонкие диски сквозь купол
		k.tube(46.8, 0.9, 0, 49, 0, GOLD, M.Metal, 90, i * 45 + 22.5, 0)
	end
	for i = 0, 7 do -- красные цветы на долях купола
		local a, e = math.rad(i * 45), math.rad(38)
		Kit.noShadow(k.ball(7, math.sin(a) * math.cos(e) * 20.4, 49 + math.sin(e) * 20.4, math.cos(a) * math.cos(e) * 20.4, rgb(206, 60, 48), M.Smooth))
	end
	k.tube(6, 7, 0, 74, 0, SAND, M.Limestone)
	k.ball(6.5, 0, 78, 0, GOLD, M.Metal)
	k.tube(0.8, 9, 0, 84, 0, GOLD, M.Metal)
	-- четыре угловые башенки с малыми куполами
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			k.tube(11, 46, sx * 27, 20, sz * 22, SAND, M.Limestone)
			k.ball(11.5, sx * 27, 43, sz * 22, rgb(120, 116, 92), M.Smooth)
			k.tube(0.6, 5, sx * 27, 50, sz * 22, GOLD, M.Metal)
		end
	end
end

local function bellTower(parent, cf)
	parent = site(parent, "Lobby_BellTower", cf, { 23, 112, 23 }, { exact = true, base = 20 })
	local k = Kit.new(parent, cf)
	k.box(20, 100, 20, 0, 30, 0, SAND, M.Limestone)
	for _, y in ipairs({ 30, 56, 80 }) do
		k.box(22, 2, 22, 0, y, 0, SAND_DARK, M.Limestone)
	end
	for _, y in ipairs({ 43, 68 }) do
		Kit.noShadow(k.box(3, 10, 0.5, 0, y, -10.1, WINDOW, M.Neon))
		Kit.noShadow(k.box(0.5, 10, 3, -10.1, y, 0, WINDOW, M.Neon))
		Kit.noShadow(k.box(0.5, 10, 3, 10.1, y, 0, WINDOW, M.Neon))
	end
	for _, sx in ipairs({ -1, 1 }) do -- открытая звонница
		for _, sz in ipairs({ -1, 1 }) do
			k.box(4, 16, 4, sx * 7.5, 89, sz * 7.5, SAND, M.Limestone)
		end
	end
	k.tube(7, 7, 0, 90, 0, GOLD, M.Metal)
	k.box(22, 2, 22, 0, 98, 0, SAND_DARK, M.Limestone)
	gable(k, 21, 12, 21, 0, 99, 0, ROOF[2])
	gable(k.sub(0, 0, 0, 0, 90, 0), 21, 12, 21, 0, 99, 0, ROOF[2])
end

-- Дворец на верхней террасе: силуэт над крышами
local function palace(parent, cf)
	parent = site(parent, "Lobby_Palace", cf, { 104, 118, 52 }, { exact = true, base = 26 })
	local k = Kit.new(parent, cf)
	k.box(86, 60, 34, 0, 4, 0, SAND, M.Limestone)
	crenels(k, -42, 42, 34, -16, 10.5, 4.6, SAND)
	k.box(44, 34, 26, 8, 50, 4, SAND, M.Limestone)
	gable(k, 46, 14, 28, 8, 67, 4, SLATE, M.Slate)
	for _, t in ipairs({ { -42, 60, 18 }, { 42, 54, 18 }, { -14, 92, 16 }, { 30, 78, 13 } }) do
		k.tube(t[3], t[2] + 24, t[1], t[2] / 2 - 8, -8, SAND, M.Limestone)
		k.tube(t[3] + 2, 2.4, t[1], t[2] + 4, -8, SAND_DARK, M.Limestone)
		cone(k, t[3] + 2, t[3] * 1.5, t[1], t[2] + 5, -8, SLATE, 4, M.Slate)
	end
	for i = -4, 4 do
		Kit.noShadow(k.box(3, 8, 0.6, i * 8.6, 20, -17.1, WINDOW, M.Neon))
	end
end

local function city(parent, c, detail)
	local rng = Random.new(77)
	local function at(deg, r, dy)
		local x, z = City.polar(deg, r)
		local p = c + Vector3.new(x, City.height(x, z) + (dy or 0), z)
		return CFrame.lookAt(p, Vector3.new(c.X, p.Y, c.Z))
	end
	cathedral(parent, at(-8, 156, 9))
	bellTower(parent, at(15, 134))
	palace(parent, at(34, 246))
	-- ряды домов: { радиус, шаг в градусах, крайний угол, ширина, высота }. Чем дальше ряд, тем крупнее и реже дома
	for i, row in ipairs({ { 95, 12, 90, 17, 27 }, { 140, 11, 88, 23, 25 }, { 184, 10, 80, 27, 27 }, { 232, 9.5, 66.5, 32, 29 } }) do
		for deg = -row[3], row[3], row[2] do
			local r = row[1] + rng:NextNumber(-3, 3)
			local nearDome = math.abs(deg + 8) < (i == 2 and 18 or 13) and (i == 2 or i == 3)
			local nearBell = i == 2 and math.abs(deg - 15) < 8
			local nearPalace = i == 4 and math.abs(deg - 34) < 14
			if not (nearDome or nearBell or nearPalace) then
				house(parent, at(deg, r) * CFrame.Angles(0, math.rad(rng:NextNumber(-7, 7)), 0), row[4] * rng:NextNumber(0.86, 1.08),
					row[5] * rng:NextNumber(0.8, 1.35) * ((i == 1 and math.abs(deg + 8) < 16) and 0.72 or 1), row[4] * 0.8, rng, i > 1 and detail or nil)
			end
			if i > 1 then
				tree(detail, at(deg + row[2] / 2, r - 15, -0.5).Position, rng, rng:NextNumber(0.9, 1.4))
			end
		end
	end
	-- деревья на склоне у обрыва
	for _, s in ipairs({ -1, 1 }) do
		for i = 1, 5 do
			tree(detail, at(s * (94 + i * 4), 92 + i * 18, -0.5).Position, rng, rng:NextNumber(1, 1.6))
		end
	end
end

------------------------------------------------------------------
-- Замок за рекой
------------------------------------------------------------------
local function castle(parent, c)
	-- рамка: начало у порога ворот, -Z смотрит на площадь, X — вдоль стены
	local gate = c + Vector3.new(City.CASTLE_X, City.CASTLE_Y, 0)
	local frame = CFrame.lookAt(gate, Vector3.new(c.X, gate.Y, c.Z))
	local k = Kit.new(parent, frame)
	parent:SetAttribute("GateFrame", frame) -- в этой рамке клиент открывает ворота и водит караул
	local L = M.Limestone
	-- скальная подошва под стеной: замок будто растёт из обрыва
	k.box(156, 60, 16, 0, -30, 6, CASTLE_DARK, M.Rock)
	for i = -3, 3 do
		k.box(8, 54, 8, i * 22 + (i == 0 and 60 or 0), -26, -1, CASTLE_DARK, L, -7)
	end
	-- набор кистей в рамке ворот, детали которого уйдут, когда встанет HD-модель name
	local function part(name, x, y, z, w, h, d, base)
		return Kit.new(site(parent, name, frame * CFrame.new(x, y, z), { w, h, d }, { exact = true, base = base, baseColor = CASTLE_DARK }), frame)
	end
	-- стены
	for _, s in ipairs({ -1, 1 }) do
		local all, k = k, part("Lobby_CastleWall", s * 52, 0, 5, 49, 50, 11)
		k.box(48, 46, 9, s * 52, 23, 5, CASTLE, L)
		k.box(48, 2, 11, s * 52, 40, 4.5, CASTLE_DARK, L)
		crenels(k, s * 52 - 22, s * 52 + 22, 46, 1.6, 9, 4.6, CASTLE)
		for i = -1, 1 do
			Kit.noShadow(k.box(1.6, 8, 0.6, s * 52 + i * 14, 28, 0.3, WINDOW, M.Neon))
		end
		-- привратные башни
		k = part("Lobby_CastleTower", s * 24, -20, 4, 31, 141, 31)
		k.tube(27, 100, s * 24, 30, 4, CASTLE, L)
		k.tube(31, 9, s * 24, 82, 4, CASTLE_DARK, L)
		for j = 0, 7 do
			local a = math.rad(j * 45)
			Kit.noShadow(k.box(4, 4, 3, s * 24 + math.sin(a) * 14.2, 88.5, 4 + math.cos(a) * 14.2, CASTLE, L, 0, j * 45, 0))
		end
		cone(k, 27, 34, s * 24, 87, 4, SLATE, 4, M.Slate)
		all.tube(0.8, 14, s * 24, 126, 4, WOOD, M.Wood)
		Kit.noShadow(all.box(11, 6, 0.4, s * 24 + 5.6, 129, 4, rgb(54, 92, 190), M.Fabric)).Name = "SwayFlag"
		for _, y in ipairs({ 36, 62 }) do
			Kit.noShadow(k.box(2.4, 9, 1, s * 24, y, -9.4, WINDOW, M.Neon))
		end
		-- угловые башни
		k = part("Lobby_CastleTower", s * 78, -32, 6, 26, 127, 26)
		k.tube(23, 96, s * 78, 16, 6, CASTLE, L)
		k.tube(26, 6, s * 78, 66, 6, CASTLE_DARK, L)
		cone(k, 25, 26, s * 78, 69, 6, SLATE, 4, M.Slate)
		-- длинные знамёна по сторонам ворот
		Kit.noShadow(all.box(8, 32, 0.4, s * 24, 50 - 32, -11.6, rgb(54, 92, 190), M.Fabric))
		Kit.noShadow(all.box(4, 4, 0.5, s * 24, 22, -11.8, GOLD, M.Metal, 0, 0, 45))
	end
	-- воротная башня с тёмным проходом. Моста к воротам нет (решение ilias): перед ними терраса над обрывом,
	-- на ней стоит караул (Shared.LobbyLifeRules), створки открывает клиент. HD-башня — арка шириной до 18
	local tower = part("Lobby_Gatehouse", 0, 0, 6, 30, 73, 14)
	for _, sx in ipairs({ -1, 1 }) do
		tower.box(4, 68, 12, sx * 11, 34, 6, CASTLE, L)
		tower.box(2.6, 37, 1.6, sx * 10.2, 18.5, -0.6, CASTLE_DARK, L)
	end
	tower.box(18, 34, 12, 0, 51, 6, CASTLE, L)
	tower.box(23, 3.4, 1.6, 0, 35.6, -0.6, CASTLE_DARK, L)
	k.box(18, 34, 1, 0, 17, 12.6, rgb(26, 22, 22), M.Smooth)
	k.box(18, 1, 13, 0, -0.5, 6, CASTLE_DARK, L)
	tower.box(28, 3, 14, 0, 58, 5.5, CASTLE_DARK, L)
	crenels(tower, -11, 11, 68, 1.5, 7.3, 4, CASTLE)
	local gates = Instance.new("Folder")
	gates.Name = "Gates"
	local g = Kit.new(gates, frame)
	for _, sx in ipairs({ -1, 1 }) do
		local leaf = { g.box(8.9, 34, 1.1, sx * 4.5, 17, 0.8, WOOD, M.Planks) }
		for _, y in ipairs({ 4, 14, 24, 32 }) do
			table.insert(leaf, g.box(8.6, 1.3, 1.5, sx * 4.5, y, 0.8, rgb(58, 58, 62), M.Metal))
		end
		table.insert(leaf, g.tube(2, 1.8, sx * 1.4, 12, 0.8, GOLD, M.Metal, 90))
		for _, p in ipairs(leaf) do
			p:SetAttribute("Leaf", sx)
		end
	end
	gates.Parent = parent
	-- терраса: плита на трёх контрфорсах, низкие столбики с цепью, жаровни у постов
	k.box(62, 4, 24, 0, -2, -13, CASTLE_DARK, L)
	k.box(64, 1.4, 25, 0, -0.7, -13, CASTLE, L)
	for _, x in ipairs({ -22, 0, 22 }) do
		k.box(9, 34, 9, x, -17, -9, CASTLE_DARK, L, 24)
	end
	for i = -4, 4 do
		k.box(1.4, 2.6, 1.4, i * 7.5, 1.3, -24.4, CASTLE_DARK, L)
		if i < 4 then
			k.box(6.2, 0.3, 0.3, i * 7.5 + 3.75, 1.7, -24.4, rgb(58, 58, 62), M.Metal)
		end
	end
	for _, s in ipairs({ -1, 1 }) do
		local b = Kit.new(site(parent, "Prop_Brazier", frame * CFrame.new(s * 21, 0, -17), { 4.4, 6.6, 4.4 }), frame)
		b.tube(0.8, 5, s * 21, 2.5, -17, rgb(58, 58, 62), M.Metal)
		b.tube(3.4, 1.4, s * 21, 5.4, -17, rgb(58, 58, 62), M.Metal)
		local coals = b.ball(2.6, s * 21, 6.2, -17, rgb(255, 150, 60), M.Neon)
		local fire = Instance.new("Fire") -- в лёгкой графике гаснет сама
		fire.Size, fire.Heat = 7, 9
		fire.Parent = coals
	end
	k.tube(12, 1, 0, 50, -0.3, GOLD, M.Metal, 90) -- герб над воротами
	k.tube(9, 1.4, 0, 50, -0.3, rgb(54, 92, 190), M.Smooth, 90)
	-- двор и главная башня за стеной
	local keep = part("Lobby_Keep", 0, 0, 62, 92, 190, 62)
	keep.box(74, 74, 46, 0, 37, 62, CASTLE, L)
	keep.box(77, 3, 49, 0, 66, 62, CASTLE_DARK, L)
	crenels(keep, -36, 36, 74, 40, 10, 5, CASTLE)
	keep.box(42, 44, 30, 0, 96, 66, CASTLE, L)
	gable(keep, 45, 20, 33, 0, 118, 66, SLATE, M.Slate)
	for _, t in ipairs({ { -38, 118, 44, 20 }, { 38, 104, 44, 20 }, { -20, 158, 74, 18 }, { 22, 138, 78, 16 } }) do
		keep.tube(t[4], t[2], t[1], t[2] / 2, t[3], CASTLE, L)
		keep.tube(t[4] + 3, 5, t[1], t[2] - 2, t[3], CASTLE_DARK, L)
		cone(keep, t[4] + 2, t[4] * 1.7, t[1], t[2], t[3], SLATE, 4, M.Slate)
		Kit.noShadow(keep.box(2.4, 8, 1, t[1], t[2] - 14, t[3] - t[4] / 2, WINDOW, M.Neon))
	end
	for i = -2, 2 do
		Kit.noShadow(keep.box(4, 12, 0.6, i * 12, 58, 38.8, WINDOW, M.Neon))
	end
	-- водопады из-под замка в реку: каменный желоб выносит воду за край обрыва
	for _, s in ipairs({ -1, 1 }) do
		local z = s > 0 and -29 or -43 -- берег изгибается: с одной стороны край ближе к стене
		k.box(13, 5, -z, s * 43, -3, z / 2, CASTLE_DARK, L)
		Kit.noShadow(k.box(9, 0.6, -z + 1, s * 43, -0.4, z / 2 - 0.6, rgb(150, 200, 220), M.Smooth))
		local fall = Kit.noShadow(k.box(9, 88, 1.6, s * 43, -44, z - 1.2, rgb(190, 224, 236), M.Smooth))
		fall.Transparency = 0.3
		local core = Kit.noShadow(k.box(4, 88, 1.8, s * 43 + 1, -44, z - 1.4, rgb(240, 250, 255), M.Smooth))
		core.Transparency = 0.4
		local foam = Kit.noShadow(k.box(16, 1, 10, s * 43, -87.8, z - 4, rgb(240, 250, 255), M.Smooth))
		foam.Transparency = 1
		local mist = Instance.new("ParticleEmitter") -- водяная пыль; в лёгкой графике гаснет сама
		mist.Rate = 7
		mist.Lifetime = NumberRange.new(3, 4)
		mist.Speed = NumberRange.new(3, 6)
		mist.SpreadAngle = Vector2.new(50, 50)
		mist.Size = NumberSequence.new(9, 18)
		mist.Transparency = NumberSequence.new(0.75, 1)
		mist.Color = ColorSequence.new(rgb(235, 245, 250))
		mist.Parent = foam
	end
end

------------------------------------------------------------------
-- Даль: море и другой город в дымке
------------------------------------------------------------------
local function far(parent, c, detail)
	local k, roofs = Kit.new(parent, CFrame.new(c)), Kit.new(detail, CFrame.new(c))
	Kit.noShadow(k.box(1400, 1, 1400, 0, City.WATER_Y - 1.4, 0, rgb(72, 128, 150), M.Smooth))
	local rng = Random.new(5)
	for _, s in ipairs({ -1, 1 }) do
		Kit.noShadow(k.box(560, 26, 90, s * -60, City.WATER_Y + 8, s * 500, rgb(150, 160, 130), M.Smooth))
		for i = 1, 11 do
			local tall = i % 4 == 0
			local w, h = tall and 13 or rng:NextNumber(34, 58), tall and rng:NextNumber(110, 150) or rng:NextNumber(28, 62)
			local x = -320 + i * 46 + rng:NextNumber(-8, 8)
			Kit.noShadow(k.box(w, h, w * 0.8, x, City.WATER_Y + 18 + h / 2, s * (480 + rng:NextNumber(0, 36)), rgb(206, 196, 182), M.Smooth))
			if not tall then
				Kit.noShadow(roofs.box(w + 3, 5, w * 0.8 + 3, x, City.WATER_Y + 20 + h, s * 494, rgb(172, 118, 94), M.Smooth))
			end
		end
	end
end

-- Теней здесь нет ни у чего: город далеко, а закатное солнце стоит низко за замком, и его тень накрыла бы площадь.
-- Мелочь (дальние окна, деревья, крыши на горизонте) лежит в папках FarDetail: в лёгкой графике клиент её не рисует.
function City.build(parent, c)
	local function group(name, fn)
		local folder = Instance.new("Folder")
		folder.Name = name
		local detail = Instance.new("Folder")
		detail.Name = "FarDetail"
		fn(folder, c, detail)
		detail.Parent = folder
		for _, d in ipairs(folder:GetDescendants()) do
			if d:IsA("BasePart") then
				d.CastShadow = false
			end
		end
		folder.Parent = parent
	end
	group("City", city)
	group("FarCastle", castle)
	group("Horizon", far)
end

return City
