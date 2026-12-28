-- ModuleScript "RaceTemple" -> Visuals
-- Раса «Орден Нефритового Лотоса»: древний горный храм и армия роботов-монахов.
-- Бронзовые тела, нефритовое ядро в груди и нефритовый свет в глазах. Чем выше ранг,
-- тем больше «ауры»: нимб за головой, золото, у легенды парящее кольцо и свет.
--   RaceTemple.shapes   — узлы для Kit.Shape: пагоды, стены, ворота, голова робота, тигр, колокол грома
--   RaceTemple.builders — целые модели: монах ци (стрелки)

local Kit = require(script.Parent.Kit)
local HDModels = require(script.Parent.HDModels)
local Units = require(script.Parent.Units)
local C, Mat = Kit.C, Kit.Mat

local RaceTemple = {}

local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local LACQUER = rgb(168, 40, 34) -- красный лак колонн
local PAPER = rgb(250, 220, 160) -- бумажные фонари

local function glow(part, color, range, brightness)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range
	light.Brightness = brightness or 1.2
	light.Parent = part
	return light
end

-- Бумажный фонарь: красный каркас, тёплый свет
local function lantern(k, x, y, z, s, lit)
	if HDModels.propAt(k, "PaperLantern", x, y - 0.95 * s, z, 0, { 0.9, 2.0, 0.9 }, s) then
		if lit then
			glow(HDModels.lightPoint(k, x, y, z), rgb(255, 190, 110), 10 * s, 0.9)
		end
		return
	end
	Kit.noShadow(k.tube(0.06 * s, 0.6 * s, x, y + 0.75 * s, z, C.dark, Mat.Smooth))
	local body = Kit.noShadow(k.ball(0.9 * s, x, y, z, LACQUER, Mat.Fabric))
	Kit.noShadow(k.tube(0.75 * s, 0.5 * s, x, y, z, PAPER, Mat.Neon))
	Kit.noShadow(k.tube(0.5 * s, 0.14 * s, x, y + 0.45 * s, z, C.gold, Mat.Metal))
	Kit.noShadow(k.tube(0.5 * s, 0.14 * s, x, y - 0.45 * s, z, C.gold, Mat.Metal))
	Kit.noShadow(k.box(0.08 * s, 0.5 * s, 0.08 * s, x, y - 0.75 * s, z, LACQUER, Mat.Fabric)) -- кисточка
	if lit then
		glow(body, rgb(255, 190, 110), 10 * s, 0.9)
	end
end

-- Ярус пагоды: карниз шире основания, углы загнуты вверх
local function eave(k, x, y, z, w, color)
	k.box(w, 0.5, w, x, y, z, color, Mat.RoofTiles)
	Kit.noShadow(k.box(w * 0.86, 0.5, w * 0.86, x, y + 0.45, z, color:Lerp(C.dark, 0.1), Mat.RoofTiles))
	Kit.noShadow(k.box(w + 0.3, 0.18, w + 0.3, x, y - 0.3, z, C.gold, Mat.Metal))
	for i = 0, 3 do
		local s = k.sub(x, y, z, 0, i * 90 + 45, 0)
		Kit.noShadow(s.box(0.6, 0.4, 1.8, 0, 0.35, -w * 0.68, color, Mat.RoofTiles, 28, 0, 0)) -- загнутый угол
		Kit.noShadow(s.ball(0.4, 0, 0.85, -w * 0.74, C.gold, Mat.Metal))
	end
end

------------------------------------------------------------------
-- Храм
------------------------------------------------------------------
local S = {}

-- Пагода вместо шатровой крыши: три яруса и золотой шпиль с кольцами
function S.roof(k, x, y, z, d, h, side)
	local roof = C.roof
	local w = d * 1.05
	local tierH = h * 0.32
	for i = 0, 2 do
		local ty = y + i * tierH
		local tw = w * (1 - i * 0.22)
		if i > 0 then
			-- красная стенка яруса с окном
			k.box(tw * 0.62, tierH - 0.6, tw * 0.62, x, ty - tierH / 2 + 0.2, z, LACQUER, Mat.Wood)
			Kit.noShadow(k.box(tw * 0.25, tierH * 0.4, 0.1, x, ty - tierH / 2, z - tw * 0.31 - 0.02, PAPER, Mat.Neon))
		end
		eave(k, x, ty + 0.4, z, tw, roof)
	end
	local top = y + 2 * tierH + 1.0
	Kit.noShadow(k.tube(1.2, 0.8, x, top + 0.4, z, C.gold, Mat.Metal))
	for i = 0, 4 do
		Kit.noShadow(k.tube(0.9 - i * 0.12, 0.2, x, top + 1.0 + i * 0.45, z, C.gold, Mat.Metal))
	end
	Kit.noShadow(k.tube(0.2, 2.6, x, top + 2.4, z, C.gold, Mat.Metal))
	local pearl = Kit.noShadow(k.ball(0.8, x, top + 3.8, z, C.glow, Mat.Neon))
	glow(pearl, C.glow, 12, 1.0)
	-- лента цвета команды под нижним карнизом
	Kit.noShadow(k.tube(d * 0.98, 0.4, x, y - 0.1, z, Kit.Team[side], Mat.Smooth))
end

-- Вместо зубцов — черепичный конёк по верху стены
function S.merlon(k, w, x, y, z, color)
	k.box(w * 1.8, 0.8, 1.2, x, y + 0.4, z, C.stoneLight, Mat.Stone)
	Kit.noShadow(k.box(w * 1.85, 0.4, 1.7, x, y + 1.0, z, C.roof, Mat.RoofTiles))
	Kit.noShadow(k.box(w * 1.5, 0.3, 1.2, x, y + 1.3, z, C.roof:Lerp(C.dark, 0.15), Mat.RoofTiles))
end

function S.merlonRing(k, x, y, z, radius, count, color)
	for i = 0, count - 1 do
		local s = k.sub(x, y, z, 0, i * 360 / count, 0)
		s.box(2.4, 0.9, 1.0, 0, 0.45, -radius, C.stoneLight, Mat.Stone)
		Kit.noShadow(s.box(2.6, 0.4, 1.5, 0, 1.1, -radius, C.roof, Mat.RoofTiles))
	end
end

function S.flag(k, x, y, z, height, side, big)
	local s = big and 1.6 or 1
	k.tube(0.28 * s, height, x, y + height / 2, z, LACQUER, Mat.Wood)
	Kit.noShadow(k.box(2.4 * s, 0.24 * s, 0.24 * s, x + 0.9 * s, y + height - 0.3 * s, z, C.gold, Mat.Metal))
	-- узкое вертикальное знамя с золотой каймой и знаком лотоса
	k.box(1.3 * s, 4.0 * s, 0.1, x + 1.0 * s, y + height - 2.4 * s, z, Kit.Team[side], Mat.Fabric)
	Kit.noShadow(k.box(1.4 * s, 0.2 * s, 0.12, x + 1.0 * s, y + height - 4.4 * s, z, C.gold, Mat.Fabric))
	for i = -1, 1 do
		Kit.noShadow(k.box(0.3 * s, 0.7 * s, 0.13, x + (1.0 + i * 0.3) * s, y + height - 2.0 * s, z, C.gold, Mat.Fabric, 0, 0, i * 30))
	end
	Kit.noShadow(k.ball(0.6 * s, x, y + height + 0.25 * s, z, C.gold, Mat.Metal))
end

function S.wallDecor(k, len, height, wallT, side, rng)
	local f = -(wallT / 2 + 0.15)
	-- каменный цоколь и красные лаковые панели между колоннами
	Kit.noShadow(k.box(len - 0.2, 3.4, 0.25, 0, 1.7, f, C.stoneDark, Mat.Slate))
	local n = math.max(1, math.floor(len / 6))
	for i = 0, n do
		local x = -len / 2 + 0.4 + i * (len - 0.8) / n
		k.box(0.9, height - 3.4, 0.6, x, 3.4 + (height - 3.4) / 2, f - 0.3, LACQUER, Mat.Wood) -- колонна
		Kit.noShadow(k.box(1.2, 0.4, 0.8, x, height - 0.2, f - 0.3, C.gold, Mat.Metal))
	end
	-- золотые медальоны и фонари под карнизом
	for i = 1, n do
		local x = -len / 2 + 0.4 + (i - 0.5) * (len - 0.8) / n
		Kit.noShadow(k.tube(1.6, 0.16, x, height * 0.6, f - 0.1, C.gold, Mat.Metal, 90, 0, 0))
		Kit.noShadow(k.tube(1.0, 0.18, x, height * 0.6, f - 0.12, C.roof, Mat.RoofTiles, 90, 0, 0))
		lantern(k, x, height - 1.6, f - 1.2, 0.9, i == 1)
	end
end

function S.towerDecor(k, d, height, side, rng)
	-- красные колонны вокруг башни и фонари
	for i = 0, 7 do
		local s = k.sub(0, 0, 0, 0, i * 45, 0)
		Kit.noShadow(s.box(0.7, height * 0.5, 0.5, 0, height * 0.35, -(d / 2 + 0.2), LACQUER, Mat.Wood))
	end
	Kit.noShadow(k.tube(d + 1.0, 0.5, 0, height * 0.6, 0, C.gold, Mat.Metal))
	for i = 0, 1 do
		local s = k.sub(0, 0, 0, 0, i * 180, 0)
		lantern(s, 0, height * 0.55, -(d / 2 + 1.0), 0.8, i == 0)
	end
end

-- Бронзовый лев-страж: робот на постаменте у ворот
local function guardian(k, x, z, s)
	k = k.sub(0, Kit.lift(k, x, z), 0, 0, 0, 0)
	if HDModels.propAt(k, "GuardianLion", x, 0, z, 0, { 2.6, 4.6, 2.6 }, s) then
		return
	end
	k.box(2.4 * s, 1.6 * s, 2.4 * s, x, 0.8 * s, z, C.stoneLight, Mat.Stone)
	local b = k.sub(x, 1.6 * s, z, 0, 0, 0, s)
	b.box(1.4, 1.6, 1.8, 0, 0.9, 0.1, C.steel, Mat.Metal)
	b.box(1.6, 1.3, 1.2, 0, 2.2, -0.4, C.steel, Mat.Metal)
	b.box(1.2, 0.5, 0.6, 0, 1.9, -1.1, C.steelDark, Mat.Metal) -- пасть
	for _, e in ipairs({ -1, 1 }) do
		Kit.noShadow(b.box(0.3, 0.2, 0.1, e * 0.35, 2.45, -1.02, C.glow, Mat.Neon))
		b.box(0.5, 1.2, 0.5, e * 0.5, 0.6, -0.8, C.steel, Mat.Metal)
	end
	for i = 0, 4 do
		Kit.noShadow(b.ball(0.5, -0.6 + i * 0.3, 2.9, -0.3 + (i % 2) * 0.3, C.gold, Mat.Metal)) -- грива-завитки
	end
	Kit.noShadow(b.ball(0.7, 0.5, 0.7, -1.3, C.gold, Mat.Metal)) -- шар под лапой
end

function S.gateDecor(k, gateW, height, gh, side, rng, towers)
	-- арка-пайфан: красная балка, черепичная кровля и золотая доска с надписью
	local y = gh + (height + 3 - gh) * 0.55
	k.box(gateW + 3, 1.2, 1.2, 0, y - 0.6, -4.0, LACQUER, Mat.Wood)
	eave(k, 0, y + 1.0, -4.0, gateW * 0.55, C.roof)
	k.box(gateW * 0.42, 1.6, 0.3, 0, y - 0.1, -4.75, C.gold, Mat.Metal)
	Kit.noShadow(k.box(gateW * 0.32, 1.0, 0.1, 0, y - 0.1, -4.92, C.roof, Mat.RoofTiles))
	for _, e in ipairs({ -1, 1 }) do
		Kit.noShadow(k.box(0.9, gh, 0.9, e * (gateW / 2 + 0.4), gh / 2, -4.0, LACQUER, Mat.Wood))
		lantern(k, e * (gateW / 2 - 1.2), y - 2.4, -4.4, 1.1, e == 1)
		-- лев сбоку от жаровни, иначе закрывает её; в матче перед привратной башней: ближе к стене он внутри неё
		guardian(k, e * (gateW / 2 + (towers and 5.5 or 7.4)), towers and -13.2 or -7.8, 1.0)
	end
end

------------------------------------------------------------------
-- Робот-монах: бронзовая голова-купол, щель визора, нефритовый свет
------------------------------------------------------------------
function S.unitHead(k, dy, o)
	local bronze = C.skin
	k.ball(0.98, 0, 4.55 + dy, 0, bronze, Mat.Metal)
	Kit.noShadow(k.box(0.86, 0.5, 0.2, 0, 4.48 + dy, -0.38, C.dark, Mat.Smooth)) -- лицевая пластина
	Kit.noShadow(k.box(0.7, 0.1, 0.06, 0, 4.58 + dy, -0.49, C.glow, Mat.Neon)) -- визор
	Kit.noShadow(k.box(0.1, 0.1, 0.1, 0, 5.02 + dy, -0.36, C.glow, Mat.Neon)) -- точка на лбу
	for _, e in ipairs({ -1, 1 }) do
		Kit.noShadow(k.tube(0.3, 0.2, e * 0.5, 4.55 + dy, 0, C.gold, Mat.Metal, 0, 0, 90)) -- «уши»-шарниры
	end
end

function S.unitExtra(k, dy, o)
	-- нефритовое ядро в груди
	local core = Kit.noShadow(k.tube(0.42, 0.1, 0, 3.4 + dy, -0.47, C.glow, Mat.Neon, 90, 0, 0))
	Kit.noShadow(k.tube(0.58, 0.08, 0, 3.4 + dy, -0.44, C.gold, Mat.Metal, 90, 0, 0))
	if not o.seated then
		glow(core, C.glow, 5, 0.6)
	end
end

-- Механический тигр под всадником
function S.mount(k, team, teamLight, teamDark, rank)
	local plate = (rank >= 4) and C.gold or C.steel
	local dark = C.steelDark
	k.box(1.5, 1.4, 3.4, 0, 3.0, 0, plate, Mat.Metal)
	for i = 0, 3 do
		Kit.noShadow(k.box(1.56, 0.2, 0.2, 0, 3.0, -1.2 + i * 0.8, C.dark, Mat.Smooth)) -- полосы-стыки
	end
	Kit.noShadow(k.box(0.8, 0.3, 2.0, 0, 3.75, 0, dark, Mat.Metal))
	-- попона цвета команды: матовая ткань с золотой каймой, чтобы метку не путать со свечением ядра и глаз
	for _, e in ipairs({ -1, 1 }) do
		Kit.noShadow(k.box(0.1, 1.5, 1.9, e * 0.81, 2.95, 0.15, team, Mat.Fabric))
		Kit.noShadow(k.box(0.12, 0.16, 1.9, e * 0.82, 2.2, 0.15, C.gold, Mat.Fabric))
		Kit.noShadow(k.box(0.12, 0.6, 0.6, e * 0.83, 3.0, 0.15, teamLight, Mat.Fabric, 45, 0, 0))
	end
	Kit.noShadow(k.box(1.6, 0.1, 1.9, 0, 3.72, 0.15, team, Mat.Fabric))
	for _, e in ipairs({ -1, 1 }) do
		for _, z in ipairs({ -1.3, 1.3 }) do
			local bend = (e == 1 and z < 0) and -22 or 0
			local l = k.sub(e * 0.6, 2.5, z, bend, 0, 0)
			l.box(0.5, 1.1, 0.6, 0, -0.5, 0, plate, Mat.Metal)
			Kit.noShadow(l.ball(0.45, 0, -1.1, 0, C.gold, Mat.Metal)) -- шарнир
			l.box(0.4, 1.0, 0.45, 0, -1.6, 0, dark, Mat.Metal, -bend * 1.2, 0, 0)
			Kit.noShadow(l.box(0.55, 0.3, 0.7, 0, -2.2, -0.1, dark, Mat.Metal))
		end
	end
	local head = k.sub(0, 3.7, -2.1, -8, 0, 0)
	head.box(1.2, 1.0, 1.1, 0, 0, 0, plate, Mat.Metal)
	head.box(0.8, 0.5, 0.6, 0, -0.2, -0.75, plate, Mat.Metal)
	Kit.noShadow(head.box(0.7, 0.18, 0.5, 0, -0.5, -0.7, C.dark, Mat.Smooth))
	for _, e in ipairs({ -1, 1 }) do
		local eye = Kit.noShadow(head.box(0.26, 0.14, 0.06, e * 0.3, 0.18, -0.57, C.glow, Mat.Neon))
		Kit.noShadow(head.box(0.3, 0.35, 0.14, e * 0.42, 0.6, 0.1, plate, Mat.Metal, 0, 0, e * -20))
		if e == 1 and rank >= 3 then
			glow(eye, C.glow, 8)
		end
	end
	-- хвост-сегменты
	for i = 0, 4 do
		Kit.noShadow(k.box(0.28, 0.28, 0.5, 0, 3.3 + i * 0.25, 1.9 + i * 0.4, (i % 2 == 0) and plate or dark, Mat.Metal, -30, 0, 0))
	end
	if rank >= 3 then
		local core = Kit.noShadow(k.ball(0.6, 0, 3.0, -1.75, C.glow, Mat.Neon))
		glow(core, C.glow, 8)
	end
end

-- Колокол грома: огромный бронзовый колокол на телеге, бьёт ударной волной
function S.siegeMachine(k, team, teamLight, teamDark, rank)
	local bronze = (rank >= 4) and C.gold or C.steel
	k.box(3.2, 0.6, 5.2, 0, 1.4, 0, LACQUER, Mat.Wood)
	for _, e in ipairs({ -1, 1 }) do
		for _, z in ipairs({ -1.7, 1.7 }) do
			k.tube(2.0, 0.45, e * 1.75, 1.0, z, C.woodDark, Mat.Wood, 0, 0, 90)
			Kit.noShadow(k.tube(0.7, 0.5, e * 1.75, 1.0, z, C.gold, Mat.Metal, 0, 0, 90))
		end
		k.box(0.5, 4.6, 0.5, e * 1.4, 4.0, -0.4, LACQUER, Mat.Wood) -- стойки
	end
	k.box(3.6, 0.5, 0.7, 0, 6.4, -0.4, LACQUER, Mat.Wood)
	eave(k, 0, 7.0, -0.4, 3.0, C.roof)
	-- колокол
	Kit.noShadow(k.tube(0.3, 0.6, 0, 6.0, -0.4, C.iron, Mat.Metal))
	k.tube(1.4, 0.6, 0, 5.4, -0.4, bronze, Mat.Metal)
	k.tube(1.9, 1.2, 0, 4.6, -0.4, bronze, Mat.Metal)
	k.tube(2.4, 1.0, 0, 3.6, -0.4, bronze, Mat.Metal)
	Kit.noShadow(k.tube(2.7, 0.3, 0, 3.0, -0.4, bronze, Mat.Metal))
	local rune = Kit.noShadow(k.tube(2.45, 0.16, 0, 4.0, -0.4, C.glow, Mat.Neon))
	glow(rune, C.glow, (rank >= 3) and 14 or 8, 1.0)
	-- подвесное бревно-било и щит команды
	Kit.noShadow(k.box(0.1, 1.6, 0.1, 0, 5.4, 1.3, C.rope, Mat.Fabric))
	k.tube(0.6, 2.2, 0, 4.4, 1.6, C.woodLight, Mat.Wood, 90, 0, 0)
	k.tube(1.4, 0.16, 1.7, 2.3, 1.2, team, Mat.Smooth, 0, 0, 90)
	Kit.noShadow(k.tube(0.5, 0.2, 1.75, 2.3, 1.2, C.gold, Mat.Metal, 0, 0, 90))
	if rank >= 3 then
		-- волна звука перед колоколом
		local wave = Kit.noShadow(k.tube(3.6, 0.1, 0, 3.6, -2.6, C.glow, Mat.Neon, 90, 0, 0))
		wave.Transparency = 0.5
	end
end

------------------------------------------------------------------
-- Монах ци (стрелки): шафрановая ряса, бьёт сгустком нефритовой энергии из ладоней
------------------------------------------------------------------
local function qiMonk(k, team, teamLight, teamDark, rank)
	local robe = (rank >= 4) and C.gold or C.cloth
	Units.body(k, { tunic = robe, trousers = C.clothDark, sleeve = robe, armL = 75, armR = 75 })
	-- ряса через плечо и пояс цвета команды
	k.box(1.7, 2.2, 0.95, 0, 2.6, 0, robe, Mat.Fabric)
	Kit.noShadow(k.box(0.5, 2.6, 0.1, 0.2, 3.0, -0.5, C.clothDark, Mat.Fabric, 0, 0, 30))
	Kit.noShadow(k.box(1.75, 0.3, 1.0, 0, 2.3, 0, team, Mat.Fabric))
	Kit.noShadow(k.box(0.3, 0.9, 0.1, -0.4, 1.8, -0.52, team, Mat.Fabric))
	-- сгусток ци между ладонями
	local orb = Kit.noShadow(k.ball((rank >= 3) and 1.1 or 0.8, 0, 3.6, -1.9, C.glow, Mat.Neon))
	orb.Transparency = 0.15
	glow(orb, C.glow, (rank >= 3) and 12 or 7, (rank >= 4) and 1.6 or 1.0)
	if rank >= 2 then
		-- чётки
		for i = 0, 7 do
			local a = math.rad(i * 45)
			Kit.noShadow(k.ball(0.2, math.cos(a) * 0.55, 3.75 + math.sin(a) * 0.25 - 0.3, -0.45, C.woodDark, Mat.Wood))
		end
	end
	if rank >= 3 then
		-- нимб за головой
		local halo = Kit.noShadow(k.tube(1.8, 0.1, 0, 4.6, 0.65, C.gold, Mat.Neon, 90, 0, 0))
		halo.Transparency = 0.2
		Units.cape(k, 0, teamDark, rank >= 4, true)
	end
	if rank >= 4 then
		-- парящее кольцо под ногами
		local ring = Kit.noShadow(k.tube(2.6, 0.12, 0, 0.3, 0, C.glow, Mat.Neon))
		ring.Transparency = 0.3
	end
end

-- «Аура» старших рангов у копейщиков и всадников: нимб за головой, у легенды кольцо света под ногами
function S.aura(k, class, rank)
	if rank < 3 or (class ~= "Spear" and class ~= "Cavalry") then
		return
	end
	local dy = (class == "Cavalry") and 1.95 or 0
	local halo = Kit.noShadow(k.tube(1.9, 0.1, 0, 4.7 + dy, 0.75, C.gold, Mat.Neon, 90, 0, 0))
	halo.Transparency = 0.2
	for i = 0, 7 do
		local r = k.sub(0, 4.7 + dy, 0.78, 0, 0, i * 45)
		Kit.noShadow(r.box(0.12, 0.5, 0.08, 0, 1.15, 0, C.gold, Mat.Neon))
	end
	if rank >= 4 then
		local ring = Kit.noShadow(k.tube((class == "Cavalry") and 5 or 2.8, 0.12, 0, 0.25, 0, C.glow, Mat.Neon))
		ring.Transparency = 0.3
		glow(ring, C.glow, 10, 1.0)
	end
end

RaceTemple.shapes = S
RaceTemple.builders = { Archer = qiMonk }

return RaceTemple
