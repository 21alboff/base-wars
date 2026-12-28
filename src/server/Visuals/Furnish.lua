-- ModuleScript "Furnish" -> Visuals
-- Мебель комнат в домах двора (HDModels.house). Каждая функция получает набор Kit в системе комнаты:
-- (0, 0, 0) — середина пола, дверь в -Z, ширина W по X, высота H, глубина D по Z (размеры внутри по стенам).
-- У двери (первые 3,5 стада от передней стены) ничего не ставим, чтобы игрок мог войти.
-- Крупные вещи твёрдые (о стол можно споткнуться, сквозь стойку не пройти), мелочь — нет.

local Kit = require(script.Parent.Kit)
local HDModels = require(script.Parent.HDModels)
local LobbyHD = require(script.Parent.LobbyHD)
local C, Mat = Kit.C, Kit.Mat

local Furnish = {}

local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local T = 0.5 -- толщина стен комнаты (как в HDModels.room)

-- Огонёк свечи или фонаря: неоновая капля с тёплым светом
local function flameAt(k, x, y, z, range)
	local f = Kit.noShadow(k.ball(0.35, x, y, z, C.fire, Mat.Neon))
	if range then
		local l = Instance.new("PointLight")
		l.Color = rgb(255, 180, 100)
		l.Range = range
		l.Brightness = 1.2
		l.Parent = f
	end
	return f
end

local function stool(k, x, z)
	Kit.noShadow(k.tube(1.3, 0.25, x, 1.9, z, C.woodLight, Mat.Planks))
	for _, a in ipairs({ 0, 120, 240 }) do
		local r = math.rad(a)
		Kit.noShadow(k.box(0.2, 1.8, 0.2, x + math.cos(r) * 0.4, 0.9, z + math.sin(r) * 0.4, C.woodDark, Mat.Wood))
	end
end

local function roundTable(k, x, z, rng)
	Kit.solid(k.tube(3.2, 0.3, x, 2.8, z, C.wood, Mat.Planks))
	k.tube(0.5, 2.7, x, 1.35, z, C.woodDark, Mat.Wood)
	k.tube(1.6, 0.2, x, 0.1, z, C.woodDark, Mat.Wood)
	for i = 0, 3 do
		local a = math.rad(i * 90 + 45)
		stool(k, x + math.cos(a) * 2.3, z + math.sin(a) * 2.3)
	end
	-- миски и свеча
	for i = 1, 2 do
		local a = rng:NextNumber(0, math.pi * 2)
		Kit.noShadow(k.tube(0.8, 0.3, x + math.cos(a) * 0.9, 3.1, z + math.sin(a) * 0.9, C.woodLight, Mat.Wood))
	end
	Kit.noShadow(k.tube(0.3, 0.6, x, 3.25, z, C.white, Mat.Smooth))
	flameAt(k, x, 3.7, z, nil)
end

local function barrel(k, x, y, z, s)
	k.tube(1.7 * s, 2.3 * s, x, y + 1.15 * s, z, C.wood, Mat.Planks)
	Kit.noShadow(k.tube(1.78 * s, 0.16 * s, x, y + 0.45 * s, z, C.iron, Mat.Metal))
	Kit.noShadow(k.tube(1.78 * s, 0.16 * s, x, y + 1.85 * s, z, C.iron, Mat.Metal))
end

local function crate(k, x, y, z, s, color)
	k.box(s, s, s, x, y + s / 2, z, color or C.woodLight, Mat.Planks)
	Kit.noShadow(k.box(s + 0.06, 0.18, s + 0.06, x, y + s * 0.85, z, C.woodDark, Mat.Wood))
	Kit.noShadow(k.box(s + 0.06, 0.18, s + 0.06, x, y + s * 0.15, z, C.woodDark, Mat.Wood))
end

local function shelf(k, x, z, w, h, along, rng, items, pots)
	-- полка у стены: along = "X" (стоит вдоль X) или "Z"
	local sx, sz = w, 1.2
	if along == "Z" then
		sx, sz = 1.2, w
	end
	for i = 0, 3 do
		local y = 0.3 + i * (h - 0.4) / 3
		k.box(sx, 0.2, sz, x, y, z, C.woodDark, Mat.Planks)
	end
	for _, e in ipairs({ -1, 1 }) do
		if along == "Z" then
			k.box(1.2, h, 0.25, x, h / 2, z + e * w / 2, C.woodDark, Mat.Wood)
		else
			k.box(0.25, h, 1.2, x + e * w / 2, h / 2, z, C.woodDark, Mat.Wood)
		end
	end
	-- на полках книги и банки, а при pots — глиняные горшки (в харчевне не должно быть ничего похожего на бутылки)
	for i = 1, 3 do
		local y = 0.4 + i * (h - 0.4) / 3
		for j = 1, math.floor(w / 0.9) do
			if rng:NextNumber() < 0.7 then
				local u = -w / 2 + (j - 0.5) * (w / math.floor(w / 0.9))
				local c = items[rng:NextInteger(1, #items)]
				local hgt = rng:NextNumber(0.6, 1.1)
				local px, pz = x + u, z
				if along == "Z" then
					px, pz = x, z + u
				end
				if pots then
					Kit.noShadow(k.tube(0.65, hgt * 0.6, px, y + hgt * 0.3, pz, c, Mat.Smooth))
				else
					Kit.noShadow(k.box(0.45, hgt, 0.45, px, y + hgt / 2, pz, c, (c == C.glow or c.G > 0.9) and Mat.Neon or Mat.Glass))
				end
			end
		end
	end
end

local function rug(k, w, d, x, z, color, border)
	Kit.noShadow(k.box(w + 0.4, 0.06, d + 0.4, x, 0.33, z, border, Mat.Fabric))
	Kit.noShadow(k.box(w, 0.08, d, x, 0.34, z, color, Mat.Fabric))
end

local function fireplace(k, x, z, along)
	-- очаг у боковой стены (along = 1 — правая стена, -1 — левая)
	local s = k.sub(x, 0, z, 0, along == 1 and -90 or 90, 0)
	Kit.solid(s.box(5, 5.5, 1.6, 0, 2.75, 0.4, C.stone, Mat.Stone))
	s.box(5.6, 0.6, 2.2, 0, 5.2, 0.1, C.stoneDark, Mat.Stone)
	s.box(3, 2.6, 0.4, 0, 1.6, -0.45, C.dark, Mat.Slate)
	for i = -1, 1 do
		Kit.noShadow(s.tube(0.4, 2.2, i * 0.5, 0.6, -0.6, C.bark, Mat.Wood, 0, 0, 90))
	end
	local f = Kit.noShadow(s.ball(1.3, 0, 1.1, -0.7, C.fire, Mat.Neon))
	local l = Instance.new("PointLight")
	l.Color = rgb(255, 150, 70)
	l.Range = 16
	l.Brightness = 1.6
	l.Parent = f
end

------------------------------------------------------------------
-- Таверна (для игрока «Харчевня», без алкоголя): стойка у задней стены, ящики с припасами, полка с горшками, столы, очаг
------------------------------------------------------------------
function Furnish.tavern(k, W, H, D, side, rng)
	local back = D / 2 - T
	-- стойка
	local cw = math.min(W - 3, 8)
	Kit.solid(k.box(cw, 3.4, 1.4, 0, 1.7, back - 3.2, C.wood, Mat.Planks))
	k.box(cw + 0.4, 0.3, 1.8, 0, 3.55, back - 3.2, C.woodDark, Mat.Wood)
	for i = 1, 3 do
		Kit.noShadow(k.tube(0.9, 0.3, -cw / 2 + i * cw / 4, 3.85, back - 3.2, C.woodLight, Mat.Wood))
	end
	-- ящики с припасами за стойкой
	for i, x in ipairs({ -cw / 2 + 1.2, cw / 2 - 1.2 }) do
		crate(k, x, 0.3, back - 1, 1.9)
		if i == 2 then
			crate(k, x, 2.2, back - 1, 1.4)
		end
	end
	shelf(k, 0, back - 0.7, math.min(cw - 4, 4), math.min(H - 1, 6), "X", rng, { rgb(176, 98, 62), rgb(120, 60, 40), rgb(214, 190, 150), rgb(70, 90, 120) }, true)
	-- столы: два или четыре, по месту
	local free = D - 4.5 - 5 -- от двери до стойки
	local rows = free >= 9 and 2 or 1
	local cols = W >= 14 and 2 or 1
	for r = 1, rows do
		for c = 1, cols do
			local x = (cols == 1) and (r == 1 and -W / 4 or W / 4) or (c == 1 and -W / 4 - 0.5 or W / 4 + 0.5)
			local z = -D / 2 + 4.5 + free * (r - 0.5) / rows
			if cols == 1 and rows == 1 then
				x = -W / 4
			end
			roundTable(k, x, z, rng)
		end
	end
	if W >= 10 then
		fireplace(k, W / 2 - T - 0.8, -D / 2 + 4.5 + free * 0.5, 1)
	end
	rug(k, 3, D * 0.4, 0, -D / 2 + 3 + D * 0.2, rgb(140, 50, 40), rgb(200, 160, 70))
end

------------------------------------------------------------------
-- Часовня: проход с ковром, скамьи в два ряда, алтарь со свечами у задней стены
------------------------------------------------------------------
function Furnish.chapel(k, W, H, D, side, rng)
	local back = D / 2 - T
	-- алтарь на ступени
	Kit.solid(k.box(W - 1, 0.6, 3.4, 0, 0.6, back - 1.7, C.stoneLight, Mat.Marble))
	Kit.solid(k.box(math.min(W - 3, 4.5), 2.6, 1.6, 0, 2.2, back - 1.5, C.white, Mat.Marble))
	Kit.noShadow(k.box(math.min(W - 2.6, 4.9), 0.3, 1.8, 0, 3.55, back - 1.5, Kit.Team[side], Mat.Fabric))
	-- золотой знак над алтарём
	Kit.noShadow(k.box(0.35, 3.2, 0.3, 0, math.min(H - 2.2, 6.4), back - 0.4, C.gold, Mat.Metal))
	Kit.noShadow(k.box(2, 0.35, 0.3, 0, math.min(H - 2.2, 6.4) + 0.6, back - 0.4, C.gold, Mat.Metal))
	for _, x in ipairs({ -1.6, -0.8, 0.8, 1.6 }) do
		Kit.noShadow(k.tube(0.25, 0.8, x, 4.1, back - 1.3, C.white, Mat.Smooth))
		flameAt(k, x, 4.65, back - 1.3, nil)
	end
	-- подсвечники по углам
	for _, x in ipairs({ -W / 2 + 1.2, W / 2 - 1.2 }) do
		k.tube(0.3, 4.4, x, 2.2, back - 3.4, C.brass, Mat.Metal)
		flameAt(k, x, 4.6, back - 3.4, 10)
	end
	-- скамьи
	local aisle = 2.2
	local bw = (W - aisle) / 2 - 0.6
	if bw > 1.6 then
		local z = back - 5
		while z > -D / 2 + 4 do
			for _, e in ipairs({ -1, 1 }) do
				local x = e * (aisle / 2 + bw / 2)
				Kit.solid(k.box(bw, 0.3, 1.2, x, 1.6, z, C.wood, Mat.Planks))
				k.box(bw, 1.6, 0.25, x, 2.3, z + 0.6, C.wood, Mat.Planks)
				for _, ex in ipairs({ -1, 1 }) do
					k.box(0.25, 1.6, 1.2, x + ex * (bw / 2 - 0.15), 0.8, z, C.woodDark, Mat.Wood)
				end
			end
			z -= 2.8
		end
	end
	rug(k, aisle - 0.4, D - 4, 0, -0.2, rgb(150, 40, 46), C.gold)
end

------------------------------------------------------------------
-- Сокровищница: горы золота, сундуки, оружие и знамя на стенах
------------------------------------------------------------------
local GOLD = rgb(236, 186, 58)
function Furnish.treasury(k, W, H, D, side, rng)
	local back = D / 2 - T
	-- горы монет: приплюснутые шары и россыпь
	for i, p in ipairs({ { 0, back - 2.2, 4.2 }, { -W / 2 + 2.4, back - 1.8, 3 }, { W / 2 - 2.4, back - 2, 3.4 } }) do
		local hill = Kit.noShadow(k.ball(p[3], p[1], 0.2, p[2], GOLD, Mat.Metal))
		hill.Size = Vector3.new(p[3] * 1.3, p[3] * 0.7, p[3])
		if i == 1 then
			Kit.solid(hill)
		end
		for _ = 1, 6 do
			local a = rng:NextNumber(0, math.pi * 2)
			local r = p[3] * rng:NextNumber(0.6, 0.9)
			Kit.noShadow(k.tube(0.6, 0.12, p[1] + math.cos(a) * r, 0.36, p[2] + math.sin(a) * r * 0.7, GOLD, Mat.Metal))
		end
	end
	local glowPart = Kit.noShadow(k.ball(0.3, 0, 2.2, back - 2.4, GOLD, Mat.Neon))
	glowPart.Transparency = 1
	local l = Instance.new("PointLight")
	l.Color = rgb(255, 200, 90)
	l.Range = 12
	l.Brightness = 1.4
	l.Parent = glowPart
	-- сундуки по бокам
	for _, e in ipairs({ -1, 1 }) do
		local s = k.sub(e * (W / 2 - T - 1.2), 0.3, -0.5, 0, e * 90, 0)
		Kit.solid(s.box(2.4, 1.4, 1.5, 0, 0.7, 0, C.woodDark, Mat.Planks))
		s.box(2.4, 0.5, 1.5, 0, 1.6, 0, C.woodDark, Mat.Planks)
		for _, dx in ipairs({ -0.8, 0.8 }) do
			Kit.noShadow(s.box(0.2, 1.95, 1.56, dx, 0.98, 0, C.iron, Mat.Metal))
		end
		Kit.noShadow(s.box(0.4, 0.5, 0.1, 0, 1.2, -0.78, C.gold, Mat.Metal))
	end
	-- знамя Братства на задней стене
	Kit.noShadow(k.box(3, 4, 0.1, 0, math.min(H - 2.8, 5.6), back - 0.1, rgb(26, 24, 28), Mat.Fabric))
	Kit.noShadow(k.ball(1.1, 0, math.min(H - 2.8, 5.6) + 0.5, back - 0.2, C.white, Mat.Smooth))
	-- сабли крест-накрест
	for _, r in ipairs({ 35, -35 }) do
		Kit.noShadow(k.box(0.15, 3.2, 0.1, 0, math.min(H - 2.8, 5.6) - 1.1, back - 0.25, C.steel, Mat.Metal, 0, 0, r))
	end
	barrel(k, -W / 2 + 1.4, 0.3, -D / 2 + 3.4, 0.8)
end

------------------------------------------------------------------
-- Чайный дом: низкие столики, подушки, чайники, ширма и фонари
------------------------------------------------------------------
local JADE = rgb(36, 112, 96)
local LACQUER = rgb(150, 50, 40)
function Furnish.teahouse(k, W, H, D, side, rng)
	local back = D / 2 - T
	rug(k, W - 2, D - 4.5, 0, 0.8, rgb(206, 190, 140), rgb(120, 98, 64)) -- татами
	local n = W >= 13 and 2 or 1
	for i = 1, n do
		for j = 1, 2 do
			local x = (n == 1) and 0 or ((i == 1) and -W / 4 or W / 4)
			local z = -D / 2 + 5 + (D - 8) * (j - 0.5) / 2
			Kit.solid(k.box(3, 0.25, 2, x, 1.25, z, LACQUER, Mat.Wood))
			for _, ex in ipairs({ -1, 1 }) do
				for _, ez in ipairs({ -1, 1 }) do
					k.box(0.25, 1.1, 0.25, x + ex * 1.3, 0.65, z + ez * 0.8, C.woodDark, Mat.Wood)
				end
			end
			Kit.noShadow(k.ball(0.8, x, 1.75, z, rgb(226, 220, 200), Mat.Smooth)) -- чайник
			Kit.noShadow(k.tube(0.15, 0.5, x + 0.5, 1.8, z, rgb(226, 220, 200), Mat.Smooth, 0, 0, 60))
			for _, ex in ipairs({ -1, 1 }) do
				Kit.noShadow(k.box(1.6, 0.4, 1.6, x + ex * 2.4, 0.5, z, (ex == 1) and JADE or LACQUER, Mat.Fabric))
				Kit.noShadow(k.tube(0.35, 0.3, x + ex * 0.7, 1.5, z + 0.5, C.white, Mat.Smooth))
			end
		end
	end
	-- ширма у задней стены
	for i = -1, 1 do
		k.box(2.2, 4.4, 0.15, i * 2.25, 2.5, back - 1, rgb(240, 230, 200), Mat.Fabric, 0, i * 12, 0)
		k.box(2.3, 0.2, 0.2, i * 2.25, 4.75, back - 1, LACQUER, Mat.Wood, 0, i * 12, 0)
	end
	-- бумажные фонари под потолком
	for _, x in ipairs({ -W / 4, W / 4 }) do
		local y = math.min(H - 2, 6.5)
		k.tube(0.06, H - y, x, (H + y) / 2, 0, C.dark, Mat.Smooth)
		local b = Kit.noShadow(k.ball(1.2, x, y, 0, rgb(255, 190, 110), Mat.Neon))
		local l = Instance.new("PointLight")
		l.Color = rgb(255, 190, 120)
		l.Range = 12
		l.Brightness = 1
		l.Parent = b
	end
	-- бонсай в углу
	k.box(1.4, 1, 1.4, W / 2 - T - 1.2, 0.8, back - 1.2, LACQUER, Mat.Wood)
	Kit.noShadow(k.ball(2, W / 2 - T - 1.2, 2.4, back - 1.2, rgb(70, 120, 60), Mat.Leaf))
end

------------------------------------------------------------------
-- Лаборатория Полуночи: верстак с колбами, медная катушка, котёл, книжный шкаф
------------------------------------------------------------------
local MINT = rgb(140, 255, 120)
local COPPER = rgb(190, 120, 70)
function Furnish.lab(k, W, H, D, side, rng)
	local back = D / 2 - T
	-- верстак у задней стены с колбами
	local bw = math.min(W - 4, 8)
	Kit.solid(k.box(bw, 0.35, 2, -1, 3, back - 1.3, rgb(84, 64, 56), Mat.Planks))
	for _, ex in ipairs({ -1, 1 }) do
		k.box(0.35, 2.8, 1.8, -1 + ex * (bw / 2 - 0.3), 1.4, back - 1.3, rgb(60, 46, 40), Mat.Wood)
	end
	for i = 1, 5 do
		local x = -1 - bw / 2 + i * bw / 6
		local f = Kit.noShadow(k.ball(rng:NextNumber(0.6, 1), x, 3.7, back - 1.3, MINT, Mat.Neon))
		f.Transparency = 0.2
		Kit.noShadow(k.tube(0.2, 0.7, x, 4.3, back - 1.3, rgb(200, 230, 220), Mat.Glass))
	end
	local g = Kit.noShadow(k.ball(0.3, -1, 4.2, back - 1.3, MINT, Mat.Neon))
	local l = Instance.new("PointLight")
	l.Color = MINT
	l.Range = 14
	l.Brightness = 1.2
	l.Parent = g
	-- медная катушка в углу
	local cx, cz = W / 2 - T - 1.8, back - 1.8
	k.tube(2.2, 0.6, cx, 0.6, cz, C.iron, Mat.Metal)
	k.tube(0.8, math.min(H - 2, 6), cx, 0.9 + math.min(H - 2, 6) / 2, cz, COPPER, Mat.Metal)
	for i = 1, 6 do
		Kit.noShadow(k.tube(1.4, 0.2, cx, 1.4 + i * 0.7, cz, COPPER, Mat.Metal))
	end
	Kit.noShadow(k.ball(1.2, cx, math.min(H - 1, 7.3), cz, COPPER, Mat.Metal))
	-- котёл посередине
	local kz = -0.5
	Kit.solid(k.ball(2.8, -W / 4, 1.5, kz, C.dark, Mat.Metal))
	local brew = Kit.noShadow(k.tube(2.3, 0.1, -W / 4, 2.6, kz, MINT, Mat.Neon))
	brew.Transparency = 0.1
	for i = 0, 2 do
		local a = math.rad(i * 120)
		Kit.noShadow(k.ball(0.6, -W / 4 + math.cos(a) * 0.9, 0.3, kz + math.sin(a) * 0.9, C.fire, Mat.Neon))
	end
	-- книжный шкаф у левой стены
	shelf(k, -W / 2 + T + 0.7, back - 4.5, math.min(D - 8, 5), math.min(H - 1, 6.5), "Z", rng,
		{ rgb(90, 40, 60), rgb(60, 50, 90), rgb(110, 80, 50), MINT })
	-- тыквы
	for _, p in ipairs({ { W / 2 - T - 1.2, -D / 2 + 3.6 }, { -W / 2 + T + 1.2, -D / 2 + 3.6 } }) do
		Kit.noShadow(k.ball(1.3, p[1], 0.9, p[2], rgb(236, 120, 30), Mat.Smooth))
	end
	rug(k, 4, 3, W / 6, -D / 2 + 4.6, rgb(76, 50, 104), COPPER)
end

------------------------------------------------------------------
-- Замок Королевства: мебель из Tripo (HDModels.Decor). Пока модели не загрузились, комнату обставляет старая мебель.
-- Места (x вправо, z назад) подобраны под размеры новых домов: см. HOUSES в RaceBuildings
------------------------------------------------------------------
local FLOOR = 0.3 -- верх пола комнаты
local PURPLE = rgb(92, 48, 128) -- у обеих сторон одинаковый: синий и красный остаются флагам
local FIRELIGHT = rgb(255, 150, 70)
local CANDLE = rgb(255, 190, 110)

local function lightAt(k, x, y, z, color, range, brightness)
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = brightness
	l.Parent = HDModels.lightPoint(k, x, y, z)
	l.Parent:SetAttribute("Furn", true)
end

-- Старая простая мебель, пока модели из облака не приехали. Тоже помечена как мебель, иначе купленная комната
-- вставала поверх неё (отчёт dot 427)
local function plain(fill, k, ...)
	local before = {}
	for _, c in ipairs(k.parent:GetChildren()) do
		before[c] = true
	end
	fill(k, ...)
	for _, c in ipairs(k.parent:GetChildren()) do
		if not before[c] then
			c:SetAttribute("Furn", true)
		end
	end
end

local function put(k, name, x, z, yaw, s, solid, y)
	return HDModels.decor(k, name, x, y or FLOOR, z, yaw, s, solid)
end

-- Помост у задней стены: от z0 до back, верх на высоте y. Перед ним невидимый пологий въезд от from (верх нижней ступени):
-- герой с короткими ногами на ступеньку не поднимается. Под въездом видимые ступеньки по 0,3, чтобы ступни не висели
local function dais(k, w, z0, back, y, from, color, material)
	Kit.solid(k.box(w, 0.6, back - z0, 0, y - 0.3, (back + z0) / 2, color, material))
	HDModels.ramp(k, w, 0, z0 - (y - from) * 3, from, z0, y)
	for i = 1, math.floor((y - from) / 0.3 + 0.5) - 1 do
		local h = 0.3 * i
		Kit.noShadow(k.box(w, h, 0.9, 0, from + h / 2, z0 - (y - from - h) * 3 + 0.45, color, material))
	end
end

-- табуреты по диагонали: ни в стене, ни в проходе. Сторону к двери не занимаем, там распахивается створка
local function tableWithStools(k, x, z, angles)
	put(k, "Kingdom_RoundTable", x, z, 0, 0.74, true)
	for _, a in ipairs(angles) do
		local r = math.rad(a)
		put(k, "Kingdom_Stool", x + 2.22 * math.sin(r), z + 2.22 * math.cos(r), a * 1.3, 0.85)
	end
end

function Furnish.kingdomTavern(k, W, H, D, side, rng)
	if not HDModels.hasDecor({ "Kingdom_Shelf", "Kingdom_Counter", "Kingdom_Fireplace", "Kingdom_RoundTable", "Kingdom_Stool" }) then
		return plain(Furnish.tavern, k, W, H, D, side, rng)
	end
	put(k, "Kingdom_Shelf", -2.6, 4.7, 0, 0.95, true)
	put(k, "Kingdom_Counter", -2.5, 1.7, 0, 0.82, true)
	put(k, "Kingdom_Fireplace", 4.75, 2.6, 90, 0.92, true)
	lightAt(k, 3, 1.9, 2.6, FIRELIGHT, 14, 1.4)
	tableWithStools(k, -4.0, -3.4, { 45, 225, 315 })
	tableWithStools(k, 4.0, -3.4, { 45, 135, 315 })
	rug(k, 3, 4.6, 0, -3.2, rgb(140, 50, 40), rgb(200, 160, 70))
end

function Furnish.kingdomChapel(k, W, H, D, side, rng)
	if not HDModels.hasDecor({ "Kingdom_Altar", "Kingdom_Candelabrum", "Kingdom_Pew" }) then
		return plain(Furnish.chapel, k, W, H, D, side, rng)
	end
	local back = D / 2 - T
	dais(k, W - 2 * T, 4.3, back, FLOOR + 0.6, FLOOR, C.stoneLight, Mat.Marble) -- ступень алтаря
	rug(k, 1.9, 13, 0, -2.3, PURPLE, C.gold)
	put(k, "Kingdom_Altar", 0, 6.2, 0, 1, true, FLOOR + 0.6)
	for _, x in ipairs({ -4.1, 4.1 }) do
		put(k, "Kingdom_Candelabrum", x, 6.6, 0, 1, true, FLOOR + 0.6)
		lightAt(k, x, 7, 6, CANDLE, 11, 1)
	end
	for _, z in ipairs({ 2.2, -0.7, -3.6 }) do
		for _, x in ipairs({ -3.25, 3.25 }) do
			put(k, "Kingdom_Pew", x, z, 180, 0.86, true) -- проход между рядами 3,2
		end
	end
end

-- Казарма: койки у боковых стен, очаг напротив двери, стол с картой посередине
local function kingdomBarracks(k, W, H, D, side)
	put(k, "Kingdom_Fireplace", 0, 6.3, 0, 1.05, true)
	lightAt(k, 0, 2.1, 4.4, FIRELIGHT, 18, 1.5)
	for _, z in ipairs({ -0.95, 5.1 }) do
		put(k, "Kingdom_Bunk", -8.9, z, 270, 0.9, true)
		put(k, "Kingdom_Bunk", 8.9, z, 90, 0.9, true)
	end
	put(k, "Kingdom_WarTable", 0, -0.4, 0, 0.82, true)
	for _, p in ipairs({ { -2.2, 2.4, 10 }, { 2.0, 2.5, 50 }, { 4.6, -0.2, 80 }, { -4.6, -0.9, 20 } }) do
		put(k, "Kingdom_Stool", p[1], p[2], p[3], 1)
	end
	put(k, "Prop_WeaponRack", -5.02, 7.6, 0, 0.78)
	put(k, "Prop_Chest", 5.0, 7.0, 0, 1, true)
	put(k, "Kingdom_Dummy", -8.7, -6.3, 200, 0.9)
	put(k, "Kingdom_Supplies", 9.0, -6.1, 0, 0.62, true)
end

-- Стол архитектора: наклонная доска с чертежом замка, свитки, линейка и макет дома. Перед (где стоит герой) в -Z.
-- Кнопку на Handle вешает Server.HomeBase.Architect
function Furnish.architectDesk(k)
	local desk = Instance.new("Model")
	desk.Name = "ArchitectDesk"
	desk.Parent = k.parent
	-- пока модель Desk_Architect не приехала, виден стол из простых деталей
	local site = LobbyHD.site(desk, "Desk_Architect", k.origin, { 5.3 * k.scale, 5.03 * k.scale, 3.25 * k.scale })
	local d = Kit.new(site, k.origin, k.scale, nil)
	local wood, dark = rgb(122, 78, 44), rgb(78, 48, 28)
	for _, x in ipairs({ -2.2, 2.2 }) do
		for _, z in ipairs({ -1.1, 1.1 }) do
			d.box(0.34, 2.5, 0.34, x, 1.25, z, dark, Mat.Wood)
		end
		d.box(0.24, 0.24, 2.2, x, 0.6, 0, dark, Mat.Wood)
	end
	Kit.solid(d.box(5.2, 0.28, 2.9, 0, 2.6, 0, wood, Mat.Planks))
	-- чертёжная доска: ближний край ниже, дальний выше
	local b = d.sub(-0.75, 3.15, 0.1, -24, 0, 0)
	d.box(3.2, 0.7, 0.3, -0.75, 2.95, 0.9, dark, Mat.Wood)
	b.box(3.5, 0.14, 2.4, 0, 0, 0, wood, Mat.Wood)
	Kit.noShadow(b.box(3.1, 0.04, 2.0, 0, 0.09, 0, rgb(36, 84, 140), Mat.Smooth))
	local line = rgb(214, 232, 246)
	for _, l in ipairs({ { 1.5, 0.05, 0, -0.62 }, { 0.05, 1.0, -0.75, -0.14 }, { 0.05, 1.0, 0.75, -0.14 }, { 1.5, 0.05, 0, 0.34 },
		{ 0.05, 0.5, -0.18, -0.38 }, { 0.05, 0.5, 0.18, -0.38 }, { 0.4, 0.05, 0, -0.14 }, { 2.6, 0.03, 0, -0.82 } }) do
		Kit.noShadow(b.box(l[1], 0.03, l[2], l[3], 0.12, l[4], line, Mat.Smooth))
	end
	for _, e in ipairs({ -1, 1 }) do -- скаты крыши на чертеже
		Kit.noShadow(b.box(1.02, 0.03, 0.05, e * 0.42, 0.12, 0.6, line, Mat.Smooth, 0, e * 32, 0))
	end
	Kit.noShadow(b.box(1.7, 0.06, 0.16, 0.7, 0.15, -0.72, rgb(222, 184, 104), Mat.Wood, 0, 12, 0)) -- линейка
	-- макет дома на правом краю
	d.box(1.1, 0.1, 1.1, 1.9, 2.79, -0.5, rgb(96, 128, 66), Mat.Fabric)
	d.box(0.7, 0.55, 0.7, 1.9, 3.1, -0.5, rgb(236, 226, 204), Mat.Plaster)
	for _, e in ipairs({ -1, 1 }) do
		d.box(0.62, 0.08, 0.86, 1.9 + e * 0.21, 3.54, -0.5, rgb(178, 74, 50), Mat.Wood, 0, 0, -e * 40)
	end
	for i, c in ipairs({ rgb(236, 224, 190), rgb(222, 206, 164), rgb(240, 230, 204) }) do -- свитки
		Kit.noShadow(d.tube(0.26, 1.5, 1.85, 2.88 + (i == 3 and 0.22 or 0), i == 3 and 0.75 or 0.4 + i * 0.28, c, Mat.Smooth, 0, 8 * i, 0))
	end
	local lamp = Kit.noShadow(d.ball(0.34, -2.25, 3.25, 1.0, CANDLE, Mat.Neon))
	d.tube(0.24, 0.5, -2.25, 2.95, 1.0, C.gold, Mat.Metal, 0, 0, 90)
	local light = Instance.new("PointLight")
	light.Color, light.Range, light.Brightness = CANDLE, 9, 0.9
	light.Parent = lamp
	local handle = HDModels.lightPoint(Kit.new(desk, k.origin, k.scale, nil), 0, 3.6, -0.9) -- не в site: оттуда детали убирают
	handle.Name = "Handle"
	return desk
end

-- На своей базе вместо стола с картой боя стоит стол архитектора: воевать отсюда не с кем
local atHome = false
local function mapTable(k, name, x, z, yaw, s, solid, deskX, deskZ)
	if atHome then
		return Furnish.architectDesk(k.sub(deskX or x, FLOOR, deskZ or z, 0, x < 0 and 270 or 90, 0, 0.9)) -- герой стоит со стороны зала
	end
	return put(k, name, x, z, yaw, s, solid)
end

-- Тронный зал Цитадели: трон на помосте, светильники, колонны, стол с картой у стены
local function kingdomThrone(k, W, H, D, side)
	local back = D / 2 - T
	dais(k, 10, 4.2, back, FLOOR + 0.6, FLOOR, C.stoneLight, Mat.Stone)
	dais(k, 7.2, 5.2, back, FLOOR + 1.2, FLOOR, C.stoneLight, Mat.Stone) -- въезд сразу на вторую ступень: первая узкая
	rug(k, 3, 13, 0, -2.6, PURPLE, C.gold)
	put(k, "Kingdom_Throne", 0, 7.0, 0, 1.05, true, FLOOR + 1.2)
	for _, e in ipairs({ -1, 1 }) do
		put(k, "Kingdom_Candelabrum", e * 3.55, 6.0, 0, 1.15, true, FLOOR + 0.6)
		lightAt(k, e * 3.55, 7.8, 5.4, CANDLE, 14, 1.1)
		for _, z in ipairs({ -4, 3 }) do
			Kit.solid(k.box(1.6, H - FLOOR, 1.6, e * 7.8, (H + FLOOR) / 2, z, C.stone, Mat.Stone))
			k.box(2.2, 0.9, 2.2, e * 7.8, FLOOR + 0.45, z, C.stoneLight, Mat.Stone)
			k.box(2.2, 0.8, 2.2, e * 7.8, H - 0.4, z, C.stoneLight, Mat.Stone)
		end
		put(k, "Prop_Chest", e * 9.6, back - 1.6, 0, 0.9, true)
		-- полотнища цвета команды на задней стене, над сундуками: ближе к трону окна
		Kit.noShadow(k.box(2.4, 6.4, 0.1, e * 9.8, H - 4.4, back - 0.1, Kit.Team[side], Mat.Fabric))
		Kit.noShadow(k.box(2.6, 0.2, 0.2, e * 9.8, H - 1.2, back - 0.15, C.gold, Mat.Metal))
	end
	mapTable(k, "Kingdom_WarTable", -9.4, -0.5, 90, 0.75, true, -10) -- стол архитектора глубже, между колоннами
end

------------------------------------------------------------------
-- Замок Детей Полуночи: колбы, катушка, зелёный огонь
------------------------------------------------------------------
local GREENFIRE = rgb(140, 255, 120)

function Furnish.midnightLab(k, W, H, D, side, rng)
	if not HDModels.hasDecor({ "Midnight_Alchemy", "Midnight_Shelf", "Midnight_Coil", "Midnight_Fireplace", "Midnight_Candelabrum" }) then
		return plain(Furnish.lab, k, W, H, D, side, rng)
	end
	put(k, "Midnight_Alchemy", -0.9, 5.0, 0, 0.85, true)
	lightAt(k, -2.1, 4.4, 4.4, GREENFIRE, 12, 1.1)
	put(k, "Midnight_Coil", 4.9, 4.6, 0, 0.74, true)
	put(k, "Midnight_Shelf", -5.6, -3.4, 270, 0.85, true)
	put(k, "Midnight_Fireplace", 5.3, -4.3, 90, 0.75, true) -- ближе к двери: посередине стены окно
	lightAt(k, 3.4, 1.8, -4.3, GREENFIRE, 14, 1.3)
	put(k, "Midnight_Candelabrum", -5.6, 5.2, 0, 0.74, true) -- стол, катушка и канделябр одним рядом: кармана за ними нет
	rug(k, 3.4, 5, 0, -2.4, rgb(76, 50, 104), COPPER)
end

-- Казарма: шесть кроватей у боковых стен, камин напротив двери, стол с картой посередине
local function midnightBarracks(k, W, H, D, side)
	put(k, "Midnight_Fireplace", 0, 6.4, 0, 0.95, true)
	lightAt(k, 0, 2.1, 4, GREENFIRE, 18, 1.5)
	for _, e in ipairs({ -1, 1 }) do
		for _, z in ipairs({ -1.2, 2.9, 7.0 }) do
			put(k, "Midnight_Cot", e * 8.7, z, e * 90, 0.85, true)
		end
		put(k, "Midnight_Candelabrum", e * 4.5, 7.7, 0, 0.6)
	end
	put(k, "Midnight_WarTable", 0, -0.4, 0, 0.85, true)
	put(k, "Midnight_Dummy", -8.7, -6.3, 200, 0.9)
	put(k, "Midnight_Supplies", 9.0, -6.1, 0, 0.7, true)
end

-- Тронный зал (16,8 на 16, ворота шириной 8,8): трон с крыльями на помосте, горгульи у ворот, столы у боковых стен
local function midnightThrone(k, W, H, D, side)
	local back = D / 2 - T
	dais(k, W - 2 * T, 2.6, back, FLOOR + 0.6, FLOOR, C.stoneLight, Mat.Stone)
	rug(k, 3, 9.4, 0, -2.4, PURPLE, COPPER)
	put(k, "Midnight_Throne", 0, 5.0, 0, 0.95, true, FLOOR + 0.6)
	for _, e in ipairs({ -1, 1 }) do
		put(k, "Midnight_Candelabrum", e * 4.9, 5.4, 0, 0.9, true, FLOOR + 0.6)
		lightAt(k, e * 4.9, 7, 4.6, GREENFIRE, 14, 1.1)
		put(k, "Midnight_Gargoyle", e * 6.2, -5.2, 0, 0.6, true)
		-- полотнища цвета команды на задней стене
		Kit.noShadow(k.box(2, 5.4, 0.1, e * 5.6, H - 4, back - 0.1, Kit.Team[side], Mat.Fabric))
		Kit.noShadow(k.box(2.2, 0.2, 0.2, e * 5.6, H - 1.3, back - 0.15, COPPER, Mat.Metal))
	end
	mapTable(k, "Midnight_WarTable", -6.0, -0.7, 270, 0.6, true, -6.4, -1.9) -- стол архитектора дальше от стола управляющего
	put(k, "Midnight_Alchemy", 6.4, -0.7, 90, 0.65, true)
	lightAt(k, 5.4, 3.6, -0.7, GREENFIRE, 9, 0.8)
end

------------------------------------------------------------------
-- Орден Нефритового Лотоса: чайный дом, казарма, тронный зал с мебелью из Tripo
------------------------------------------------------------------
local LANTERN = rgb(255, 196, 120)

-- Чайный дом (15,4 на 14,4): прилавок и шкаф у задней стены, чайный стол посередине, бонсай и курильница у входа
function Furnish.templeTea(k, W, H, D, side, rng)
	if not HDModels.hasDecor({ "Temple_TeaTable", "Temple_Counter", "Temple_Shelf", "Temple_Bonsai", "Temple_Censer" }) then
		return plain(Furnish.teahouse, k, W, H, D, side, rng)
	end
	rug(k, W - 2.4, D - 3.4, 0, 0.4, rgb(206, 190, 140), JADE) -- татами
	put(k, "Temple_Counter", 3.2, 4.4, 0, 0.8, true)
	put(k, "Temple_Shelf", -4.0, 5.3, 0, 0.8, true)
	put(k, "Temple_TeaTable", 0, -0.2, 180, 0.62) -- низкий стол с подушками вокруг, через подушки можно пройти
	for _, e in ipairs({ -1, 1 }) do
		lightAt(k, e * 4.4, 6.5, -0.6, LANTERN, 13, 1)
	end
	put(k, "Temple_Bonsai", -6.0, -4.6, 270, 0.8, true)
	put(k, "Temple_Censer", 5.5, -5.3, 0, 0.55, true)
end

-- Казарма: зал воинов. Гонг напротив двери, стол с картой посередине, кровати у боковых стен, манекен и припасы у входа
local function templeBarracks(k, W, H, D, side)
	rug(k, 5, 13, 0, -1.6, JADE, rgb(196, 158, 70))
	put(k, "Temple_Gong", 0, 7.4, 0, 0.9, true)
	for _, e in ipairs({ -1, 1 }) do
		for _, z in ipairs({ 1.6, 6.8 }) do
			put(k, "Temple_Bed", e * 9.1, z, e * 90, 1, true)
		end
		put(k, "Temple_Candelabrum", e * 5.4, 7.4, 0, 0.9)
		lightAt(k, e * 5.4, 5.6, 6.6, LANTERN, 14, 1.1)
	end
	put(k, "Temple_WarTable", 0, 0.6, 0, 0.9, true)
	put(k, "Temple_Dummy", -9.4, -5.4, 210, 0.9)
	put(k, "Temple_Supplies", 9.0, -5.6, 0, 0.7, true)
end

-- Тронный зал (19,2 на 18,9, ворота шириной 10,6): трон на помосте, курильницы у ворот, гонг и стол у боковых стен
local function templeThrone(k, W, H, D, side)
	local back = D / 2 - T
	dais(k, W - 2 * T, 2.6, back, FLOOR + 0.6, FLOOR, C.stoneLight, Mat.Stone)
	rug(k, 3, 9.4, 0, -2.4, JADE, rgb(196, 158, 70))
	put(k, "Temple_Throne", 0, 5.3, 0, 0.95, true, FLOOR + 0.6)
	for _, e in ipairs({ -1, 1 }) do
		put(k, "Temple_Candelabrum", e * 5.8, 5.6, 0, 1, true, FLOOR + 0.6)
		lightAt(k, e * 5.8, 7, 4.8, LANTERN, 14, 1.1)
		put(k, "Temple_Censer", e * 7.4, -6.6, 0, 0.6, true)
		-- полотнища цвета команды на задней стене
		Kit.noShadow(k.box(2, 5.4, 0.1, e * 6.9, H - 4, back - 0.1, Kit.Team[side], Mat.Fabric))
		Kit.noShadow(k.box(2.2, 0.2, 0.2, e * 6.9, H - 1.3, back - 0.15, rgb(196, 158, 70), Mat.Metal))
	end
	mapTable(k, "Temple_WarTable", -7.0, -0.6, 270, 0.8, true, -7.6, -1.4)
	put(k, "Temple_Gong", 7.6, -0.6, 90, 0.75, true)
end

------------------------------------------------------------------
-- Вольное Братство: харчевня, сокровищница, казарма-кубрик, тронный зал с мебелью из Tripo
------------------------------------------------------------------
local SEA = rgb(40, 116, 120)
local BRASS = rgb(204, 158, 76)

-- Стол-катушка и бочонки вокруг: углы по диагонали, чтобы не закрыть проход от двери и её створки
local function spoolTable(k, x, z, angles)
	put(k, "Pirates_Table", x, z, 15, 0.75, true)
	for _, a in ipairs(angles) do
		local r = math.rad(a)
		put(k, "Pirates_Stool", x + 2.4 * math.sin(r), z + 2.4 * math.cos(r), a, 0.7)
	end
end

-- Харчевня (15,4 на 14,4): прилавок-лодка и полка у задней стены, печь в углу, два стола у входа
function Furnish.pirateTavern(k, W, H, D, side, rng)
	if not HDModels.hasDecor({ "Pirates_Shelf", "Pirates_Counter", "Pirates_Stove", "Pirates_Table", "Pirates_Stool" }) then
		return plain(Furnish.tavern, k, W, H, D, side, rng)
	end
	put(k, "Pirates_Shelf", -4.2, 6.0, 0, 0.9, true)
	put(k, "Pirates_Counter", -2.2, 2.5, 0, 0.8, true)
	put(k, "Pirates_Stove", 5.0, 4.2, 90, 0.62, true)
	lightAt(k, 2.6, 1.9, 4.2, FIRELIGHT, 14, 1.4)
	spoolTable(k, -4.3, -3.0, { 45, 225, 315 })
	spoolTable(k, 4.4, -4.3, { 135 })
	rug(k, 3, 4.6, 0, -3.4, SEA, BRASS)
end

-- Сокровищница (16 на 13,4): горы золота у задней стены, сундуки по бокам, морской конёк на страже
function Furnish.pirateTreasury(k, W, H, D, side, rng)
	if not HDModels.hasDecor({ "Plaza_Treasure", "Prop_Chest", "Pirates_Candelabrum", "Pirates_Figurehead" }) then
		return plain(Furnish.treasury, k, W, H, D, side, rng)
	end
	put(k, "Plaza_Treasure", 0, 3.6, 0, 0.85, true)
	lightAt(k, 0, 3.6, 0.4, rgb(255, 200, 90), 14, 1.4)
	for _, e in ipairs({ -1, 1 }) do
		put(k, "Pirates_Candelabrum", e * 5.6, 4.6, 0, 0.8, true)
		put(k, "Prop_Chest", e * 6.6, 1.0, e * 90, 0.9, true)
		put(k, "Prop_Chest", e * 6.6, -1.8, e * 90, 0.8, true)
	end
	put(k, "Pirates_Figurehead", -5.0, -4.6, 0, 0.55, true)
	rug(k, 3, 6, 0, -2.6, SEA, BRASS)
end

-- Казарма: кубрик под корпусом корабля. Гамаки у боковых стен, печь напротив двери, стол с картой посередине
local function pirateBarracks(k, W, H, D, side)
	put(k, "Pirates_Stove", 0, 5.7, 0, 0.9, true)
	lightAt(k, 0, 2.3, 2.2, FIRELIGHT, 18, 1.5)
	for _, e in ipairs({ -1, 1 }) do
		for _, z in ipairs({ -1.7, 5.4 }) do
			put(k, "Pirates_Bunk", e * 10.2, z, e * 90, 0.84, true)
		end
		put(k, "Pirates_Candelabrum", e * 5.9, 7.4, 0, 0.9)
		lightAt(k, e * 5.9, 5.6, 6.6, CANDLE, 13, 1)
		put(k, "Pirates_Stool", e * 4.4, -0.8, e * 40, 0.8)
	end
	put(k, "Pirates_WarTable", 0, -0.8, 0, 0.75, true)
	put(k, "Pirates_Dummy", -9.6, -7.1, 180, 0.78)
	put(k, "Pirates_Supplies", 9.6, -7.1, 0, 0.53, true)
end

-- Тронный зал (20,8 на 18,4, ворота шириной 8,6): трон со штурвалом на помосте, морские коньки у ворот
local function pirateThrone(k, W, H, D, side)
	local back = D / 2 - T
	dais(k, W - 2 * T, 2.4, back, FLOOR + 0.6, FLOOR, C.wood, Mat.Planks)
	rug(k, 3, 9.4, 0, -2.6, SEA, BRASS)
	put(k, "Pirates_Throne", 0, 5.0, 0, 0.95, true, FLOOR + 0.6)
	for _, e in ipairs({ -1, 1 }) do
		put(k, "Pirates_Candelabrum", e * 6.2, 5.8, 0, 1, true, FLOOR + 0.6)
		lightAt(k, e * 6.2, 7, 5, CANDLE, 14, 1.1)
		put(k, "Pirates_Figurehead", e * 7.4, -6.4, 0, 0.7, true)
		-- полотнища цвета команды на задней стене
		Kit.noShadow(k.box(2, 5.4, 0.1, e * 7.6, H - 4, back - 0.1, Kit.Team[side], Mat.Fabric))
		Kit.noShadow(k.box(2.2, 0.2, 0.2, e * 7.6, H - 1.3, back - 0.15, BRASS, Mat.Metal))
	end
	mapTable(k, "Pirates_WarTable", -7.4, -0.8, 270, 0.7, true, -8.3, -1.6)
	put(k, "Plaza_Treasure", 8.0, -0.6, 90, 0.75, true)
end

-- Комнаты построек боя («Раса_Постройка»): что нужно загрузить и чем обставить. Нет моделей — работает шаблон из Studio
local HALLS = {
	Kingdom_Barracks = { fill = kingdomBarracks, need = { "Kingdom_Fireplace", "Kingdom_Bunk", "Kingdom_WarTable", "Kingdom_Stool",
		"Kingdom_Dummy", "Kingdom_Supplies" } },
	Kingdom_Citadel = { fill = kingdomThrone, need = { "Kingdom_Throne", "Kingdom_Candelabrum", "Kingdom_WarTable" } },
	Midnight_Barracks = { fill = midnightBarracks, need = { "Midnight_Fireplace", "Midnight_Cot", "Midnight_WarTable",
		"Midnight_Candelabrum", "Midnight_Dummy", "Midnight_Supplies" } },
	Midnight_Citadel = { fill = midnightThrone, need = { "Midnight_Throne", "Midnight_Candelabrum", "Midnight_Gargoyle",
		"Midnight_WarTable", "Midnight_Alchemy" } },
	Temple_Barracks = { fill = templeBarracks, need = { "Temple_Gong", "Temple_Bed", "Temple_WarTable", "Temple_Candelabrum",
		"Temple_Dummy", "Temple_Supplies" } },
	Temple_Citadel = { fill = templeThrone, need = { "Temple_Throne", "Temple_Candelabrum", "Temple_WarTable", "Temple_Gong",
		"Temple_Censer" } },
	Pirates_Barracks = { fill = pirateBarracks, need = { "Pirates_Stove", "Pirates_Bunk", "Pirates_WarTable", "Pirates_Candelabrum",
		"Pirates_Stool", "Pirates_Dummy", "Pirates_Supplies" } },
	Pirates_Citadel = { fill = pirateThrone, need = { "Pirates_Throne", "Pirates_Candelabrum", "Pirates_WarTable",
		"Pirates_Figurehead", "Plaza_Treasure" } },
}
-- home — замок на своей базе: в главной башне стоит стол архитектора
function Furnish.hall(race, btype, side, home)
	local hall = HALLS[tostring(race) .. "_" .. btype]
	if not hall or not HDModels.hasDecor(hall.need) then
		return nil
	end
	return function(k, W, H, D)
		atHome = home == true
		local ok, err = pcall(hall.fill, k, W, H, D, side)
		atHome = false
		if not ok then
			error(err, 0)
		end
	end
end

return Furnish
