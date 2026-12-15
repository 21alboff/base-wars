-- ModuleScript "Furnish" -> Visuals
-- Мебель комнат в домах двора (HDModels.house). Каждая функция получает набор Kit в системе комнаты:
-- (0, 0, 0) — середина пола, дверь в -Z, ширина W по X, высота H, глубина D по Z (размеры внутри по стенам).
-- У двери (первые 3,5 стада от передней стены) ничего не ставим, чтобы игрок мог войти.
-- Крупные вещи твёрдые (о стол можно споткнуться, сквозь стойку не пройти), мелочь — нет.

local Kit = require(script.Parent.Kit)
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
	-- кружки и свеча
	for i = 1, 2 do
		local a = rng:NextNumber(0, math.pi * 2)
		Kit.noShadow(k.tube(0.45, 0.6, x + math.cos(a) * 0.9, 3.25, z + math.sin(a) * 0.9, C.woodLight, Mat.Wood))
	end
	Kit.noShadow(k.tube(0.3, 0.6, x, 3.25, z, C.white, Mat.Smooth))
	flameAt(k, x, 3.7, z, nil)
end

local function barrel(k, x, y, z, s, yawLying)
	if yawLying then
		k.tube(1.5 * s, 2.1 * s, x, y + 0.75 * s, z, C.wood, Mat.Planks, 0, 0, 90)
		for _, dx in ipairs({ -0.7, 0.7 }) do
			Kit.noShadow(k.tube(1.58 * s, 0.14 * s, x + dx * s, y + 0.75 * s, z, C.iron, Mat.Metal, 0, 0, 90))
		end
		Kit.noShadow(k.tube(0.2, 0.4, x - 1.15 * s, y + 0.5 * s, z, C.brass, Mat.Metal, 0, 0, 90)) -- кран
	else
		k.tube(1.7 * s, 2.3 * s, x, y + 1.15 * s, z, C.wood, Mat.Planks)
		Kit.noShadow(k.tube(1.78 * s, 0.16 * s, x, y + 0.45 * s, z, C.iron, Mat.Metal))
		Kit.noShadow(k.tube(1.78 * s, 0.16 * s, x, y + 1.85 * s, z, C.iron, Mat.Metal))
	end
end

local function crate(k, x, y, z, s, color)
	k.box(s, s, s, x, y + s / 2, z, color or C.woodLight, Mat.Planks)
	Kit.noShadow(k.box(s + 0.06, 0.18, s + 0.06, x, y + s * 0.85, z, C.woodDark, Mat.Wood))
	Kit.noShadow(k.box(s + 0.06, 0.18, s + 0.06, x, y + s * 0.15, z, C.woodDark, Mat.Wood))
end

local function shelf(k, x, z, w, h, along, rng, items)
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
	-- на полках бутылки, книги или банки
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
				Kit.noShadow(k.box(0.45, hgt, 0.45, px, y + hgt / 2, pz, c, (c == C.glow or c.G > 0.9) and Mat.Neon or Mat.Glass))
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
-- Таверна: стойка у задней стены, бочки за ней, полка с бутылками, столы с табуретами, очаг
------------------------------------------------------------------
function Furnish.tavern(k, W, H, D, side, rng)
	local back = D / 2 - T
	-- стойка
	local cw = math.min(W - 3, 8)
	Kit.solid(k.box(cw, 3.4, 1.4, 0, 1.7, back - 3.2, C.wood, Mat.Planks))
	k.box(cw + 0.4, 0.3, 1.8, 0, 3.55, back - 3.2, C.woodDark, Mat.Wood)
	for i = 1, 3 do
		Kit.noShadow(k.tube(0.45, 0.6, -cw / 2 + i * cw / 4, 4.0, back - 3.2, C.woodLight, Mat.Wood))
	end
	-- бочки с кранами на козлах за стойкой
	for i, x in ipairs({ -cw / 2 + 1.2, cw / 2 - 1.2 }) do
		k.box(2.4, 1.2, 1.2, x, 0.6, back - 1, C.woodDark, Mat.Wood)
		barrel(k, x, 1.2, back - 1, 1, true)
		if i == 2 then
			barrel(k, x, 2.7, back - 1, 0.8, true)
		end
	end
	shelf(k, 0, back - 0.7, math.min(cw - 4, 4), math.min(H - 1, 6), "X", rng, { rgb(90, 140, 70), rgb(120, 60, 40), C.glow, rgb(70, 90, 120) })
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

return Furnish
