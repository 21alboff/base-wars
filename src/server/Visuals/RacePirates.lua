-- ModuleScript "RacePirates" -> Visuals
-- Раса «Вольное Братство»: пираты, живые и яркие. Крепость из корабельного дерева на берегу,
-- башни-мачты с парусами и чёрными флагами, пушки в портах, сундуки с золотом.
-- Армия: абордажники с саблями, мушкетёры, наездники на гигантских крабах, корабельная пушка.
-- Аура старших рангов — богатство: треуголка и кафтан, золото, у легенды попугай и золотое сияние.
--   RacePirates.shapes   — узлы для Kit.Shape: мачты, стены, ворота, голова пирата, пушка
--   RacePirates.builders — целые модели: абордажник, мушкетёр, наездник на крабе

local Kit = require(script.Parent.Kit)
local HDModels = require(script.Parent.HDModels)
local Units = require(script.Parent.Units)
local C, Mat = Kit.C, Kit.Mat

local RacePirates = {}

local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local SAIL = rgb(240, 232, 210)
local JOLLY = rgb(26, 24, 28) -- чёрный флаг
local CRAB = rgb(214, 78, 52)

local function glow(part, color, range, brightness)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range
	light.Brightness = brightness or 1.2
	light.Parent = part
	return light
end

-- Чёрный флаг с белым черепом и скрещёнными саблями; древко в x, полотнище уходит в +X
local function jollyRoger(k, x, y, z, s, side)
	k.box(3.0 * s, 2.0 * s, 0.1, x + 1.6 * s, y, z, JOLLY, Mat.Fabric)
	Kit.noShadow(k.box(3.0 * s, 0.25 * s, 0.12, x + 1.6 * s, y - 1.0 * s, z, Kit.Team[side], Mat.Fabric)) -- кайма цвета команды
	Kit.noShadow(k.ball(0.7 * s, x + 1.6 * s, y + 0.2 * s, z - 0.06, C.white, Mat.Smooth))
	Kit.noShadow(k.box(0.45 * s, 0.25 * s, 0.1, x + 1.6 * s, y - 0.2 * s, z - 0.06, C.white, Mat.Smooth))
	for _, e in ipairs({ -1, 1 }) do
		Kit.noShadow(k.box(0.12 * s, 0.14 * s, 0.1, x + (1.6 + e * 0.14) * s, y + 0.24 * s, z - 0.12, JOLLY, Mat.Smooth))
		Kit.noShadow(k.box(1.6 * s, 0.14 * s, 0.1, x + 1.6 * s, y - 0.45 * s, z - 0.05, C.white, Mat.Smooth, 0, 0, e * 30))
	end
end

local function barrel(k, x, y, z, s, color)
	if HDModels.propAt(k, "Barrel", x, y, z, 0, { 1.06, 1.3, 1.06 }, s) then
		return
	end
	k.tube(1.0 * s, 1.3 * s, x, y + 0.65 * s, z, color or C.wood, Mat.Planks)
	for _, h in ipairs({ 0.2, 0.65, 1.1 }) do
		Kit.noShadow(k.tube(1.06 * s, 0.1 * s, x, y + h * s, z, C.iron, Mat.Metal))
	end
end

local function chest(k, x, y, z, s, yaw)
	if HDModels.propAt(k, "Chest", x, y, z, yaw, { 1.7, 1.3, 1.05 }, s) then
		return HDModels.lightPoint(k, x, y + 1.0 * s, z) -- к ней вешают свет золота
	end
	local c = k.sub(x, y, z, 0, yaw or 0, 0, s)
	c.box(1.6, 0.9, 1.0, 0, 0.45, 0, C.woodDark, Mat.Planks)
	c.box(1.6, 0.4, 1.0, 0, 1.05, 0.15, C.woodDark, Mat.Planks, -25, 0, 0)
	Kit.noShadow(c.box(1.7, 0.12, 1.05, 0, 0.9, 0, C.gold, Mat.Metal))
	local gold = Kit.noShadow(c.box(1.4, 0.3, 0.8, 0, 0.95, -0.05, C.gold, Mat.Neon))
	for i = 0, 3 do
		Kit.noShadow(c.tube(0.3, 0.08, -0.5 + i * 0.33, 1.15, -0.3 + (i % 2) * 0.2, C.gold, Mat.Metal))
	end
	return gold
end

local function cannon(k, x, y, z, s, yaw)
	if HDModels.propAt(k, "Cannon", x, y, z, yaw, { 1.5, 2.0, 3.0 }, s) then
		return
	end
	local c = k.sub(x, y, z, 0, yaw or 0, 0, s)
	c.box(1.4, 0.6, 2.0, 0, 0.5, 0.2, C.woodDark, Mat.Wood)
	for _, e in ipairs({ -1, 1 }) do
		for _, zz in ipairs({ -0.5, 0.9 }) do
			Kit.noShadow(c.tube(0.7, 0.2, e * 0.75, 0.35, zz, C.wood, Mat.Wood, 0, 0, 90))
		end
	end
	c.tube(0.75, 2.6, 0, 1.05, -0.4, C.iron, Mat.Metal, 90, 0, 0)
	Kit.noShadow(c.tube(0.9, 0.3, 0, 1.05, -1.65, C.iron, Mat.Metal, 90, 0, 0))
	Kit.noShadow(c.tube(0.45, 0.1, 0, 1.05, -1.82, C.dark, Mat.Smooth, 90, 0, 0))
	Kit.noShadow(c.ball(0.5, 0, 1.05, 0.95, C.iron, Mat.Metal))
end

------------------------------------------------------------------
-- Крепость
------------------------------------------------------------------
local S = {}

-- Вместо крыши: смотровая площадка с мачтой, реей, парусом и чёрным флагом
function S.roof(k, x, y, z, d, h, side)
	-- дощатая площадка с фальшбортом
	k.tube(d * 0.95, 0.6, x, y + 0.3, z, C.woodDark, Mat.Planks)
	local n = math.max(8, math.floor(d * 1.4))
	for i = 0, n - 1 do
		local s = k.sub(x, y, z, 0, i * 360 / n, 0)
		Kit.noShadow(s.box(0.3, 1.4, 0.3, 0, 1.3, -d * 0.44, C.wood, Mat.Wood))
	end
	Kit.noShadow(k.tube(d * 0.92, 0.25, x, y + 2.0, z, C.wood, Mat.Wood))
	-- мачта
	local mh = h * 1.7
	k.tube(0.7, mh, x, y + mh / 2, z, C.wood, Mat.Wood)
	-- рея и парус в полоску
	local sy = y + mh * 0.55
	k.tube(0.35, d * 1.1, x, sy + 1.9, z, C.woodDark, Mat.Wood, 0, 0, 90)
	for i = 0, 3 do
		local col = (i % 2 == 0) and SAIL or Kit.Team[side]
		k.box(d * 0.95 - i * 0.2, 0.95, 0.12, x, sy + 1.2 - i * 0.95, z - 0.4 - math.sin(i * 0.8) * 0.4, col, Mat.Fabric, 6, 0, 0)
	end
	-- марсовая площадка и флаг на вершине
	k.tube(1.8, 0.3, x, y + mh * 0.82, z, C.woodDark, Mat.Planks)
	Kit.noShadow(k.tube(1.9, 0.5, x, y + mh * 0.82 + 0.4, z, C.wood, Mat.Wood))
	jollyRoger(k, x, y + mh - 0.3, z, 0.7, side)
	-- канаты-ванты от мачты к краю
	for i = 0, 3 do
		local s = k.sub(x, y + mh * 0.4, z, 0, i * 90 + 45, 0)
		Kit.noShadow(s.box(0.08, mh * 0.75, 0.08, 0, 0.6, -d * 0.22, C.rope, Mat.Fabric, -24, 0, 0))
	end
end

-- Вместо зубцов: бочки, а через одну — пушка, глядящая наружу
function S.merlon(k, w, x, y, z, color)
	if math.floor(x * 10 + 1000) % 2 == 0 then
		cannon(k, x, y, z + 0.3, 0.8, 0)
	else
		barrel(k, x, y, z, 1.1, nil)
	end
end

function S.merlonRing(k, x, y, z, radius, count, color)
	for i = 0, count - 1 do
		local s = k.sub(x, y, z, 0, i * 360 / count, 0)
		if i % 2 == 0 then
			barrel(s, 0, 0, -radius, 1.1, nil)
		else
			cannon(s, 0, 0, -radius + 0.4, 0.75, 0)
		end
	end
end

function S.flag(k, x, y, z, height, side, big)
	local s = big and 1.6 or 1
	k.tube(0.3 * s, height, x, y + height / 2, z, C.woodDark, Mat.Wood)
	jollyRoger(k, x, y + height - 1.1 * s, z, s, side)
	Kit.noShadow(k.ball(0.45 * s, x, y + height + 0.2 * s, z, C.gold, Mat.Metal))
end

function S.wallDecor(k, len, height, wallT, side, rng)
	local f = -(wallT / 2 + 0.15)
	-- обшивка досками и пушечные порты
	Kit.noShadow(k.box(len - 0.2, 0.5, 0.2, 0, height * 0.32, f, C.woodDark, Mat.Planks))
	Kit.noShadow(k.box(len - 0.2, 0.5, 0.2, 0, height * 0.72, f, C.woodDark, Mat.Planks))
	local n = math.max(1, math.floor(len / 6))
	for i = 1, n do
		local x = -len / 2 + (i - 0.5) * len / n
		k.box(2.0, 1.8, 0.3, x, height * 0.52, f - 0.05, C.dark, Mat.Smooth)
		Kit.noShadow(k.box(2.3, 0.3, 0.4, x, height * 0.52 + 1.05, f - 0.1, Kit.Team[side], Mat.Wood))
		Kit.noShadow(k.tube(0.7, 1.4, x, height * 0.52, f - 0.6, C.iron, Mat.Metal, 90, 0, 0))
	end
	-- спасательный круг, сеть и якорь в центре
	if len > 9 then
		Kit.noShadow(k.tube(1.8, 0.4, len * 0.3, height * 0.85, f - 0.1, rgb(230, 230, 220), Mat.Smooth, 90, 0, 0))
		for i = 0, 3 do
			local r = k.sub(len * 0.3, height * 0.85, f - 0.15, 0, 0, i * 90 + 45)
			Kit.noShadow(r.box(0.4, 0.5, 0.42, 0, 0.75, 0, rgb(210, 60, 50), Mat.Smooth))
		end
		local a = k.sub(-len * 0.28, height * 0.4, f - 0.3, 0, 0, 0)
		if not HDModels.propAt(a, "Anchor", 0, -1.2, -0.1, 0, { 2.2, 4.0, 0.5 }) then
			a.box(0.4, 3.0, 0.3, 0, 0.6, 0, C.iron, Mat.Metal)
			a.box(1.6, 0.3, 0.3, 0, 1.6, 0, C.iron, Mat.Metal)
			Kit.noShadow(a.tube(0.9, 0.2, 0, 2.4, 0, C.iron, Mat.Metal, 90, 0, 0))
			for _, e in ipairs({ -1, 1 }) do
				Kit.noShadow(a.box(0.3, 1.2, 0.3, e * 0.55, -0.7, 0, C.iron, Mat.Metal, 0, 0, e * 45))
			end
		end
	end
	-- у подножия бочки с порохом и сундук
	if rng:NextNumber() < 0.6 then
		local x = rng:NextNumber(-len / 3, len / 3)
		barrel(k, x, Kit.lift(k, x, f - 1.6), f - 1.6, 1.0, rgb(70, 50, 36))
	end
end

function S.towerDecor(k, d, height, side, rng)
	-- иллюминаторы и бухта каната
	for i = 0, 5 do
		local s = k.sub(0, 0, 0, 0, i * 60 + 30, 0)
		Kit.noShadow(s.tube(1.1, 0.2, 0, height * 0.6, -(d / 2 + 0.05), C.brass, Mat.Metal, 90, 0, 0))
		Kit.noShadow(s.tube(0.8, 0.22, 0, height * 0.6, -(d / 2 + 0.07), C.glow, Mat.Neon, 90, 0, 0))
	end
	Kit.noShadow(k.tube(d + 0.6, 0.5, 0, height * 0.3, 0, C.rope, Mat.Fabric))
	Kit.noShadow(k.tube(d + 0.6, 0.5, 0, height * 0.3 + 0.5, 0, C.rope:Lerp(C.dark, 0.15), Mat.Fabric))
end

function S.gateDecor(k, gateW, height, gh, side, rng)
	-- над воротами огромный штурвал, по краям скрещённые сабли, у входа сундуки с золотом
	local y = gh + (height + 3 - gh) * 0.55
	if HDModels.propAt(k, "ShipWheel", 0, y - 4.2, -4.2, 0, { 8.4, 8.4, 0.6 }) then
		-- штурвал из облака; ниже сабли и сундуки как обычно
	else
		k.tube(4.2, 0.4, 0, y, -4.0, C.woodDark, Mat.Wood, 90, 0, 0)
		Kit.noShadow(k.tube(3.2, 0.5, 0, y, -4.05, C.dark, Mat.Smooth, 90, 0, 0))
		Kit.noShadow(k.tube(1.0, 0.6, 0, y, -4.1, C.gold, Mat.Metal, 90, 0, 0))
		for i = 0, 7 do
			local r = k.sub(0, y, -4.15, 0, 0, i * 45)
			Kit.noShadow(r.box(0.3, 2.6, 0.3, 0, 1.3, 0, C.wood, Mat.Wood))
			Kit.noShadow(r.ball(0.45, 0, 2.7, 0, C.gold, Mat.Metal))
		end
	end
	for _, e in ipairs({ -1, 1 }) do
		local sw = k.sub(e * (gateW / 2 - 0.6), gh - 2.5, -4.0, 0, 0, e * 35)
		Kit.noShadow(sw.box(0.5, 4.0, 0.12, 0, 0, 0, C.steel, Mat.Metal))
		Kit.noShadow(sw.box(1.2, 0.3, 0.3, 0, -2.0, 0, C.gold, Mat.Metal))
		-- сундук с золотом и бочка перед башней ворот: она (Map.GateTowerOut) занимает место до z = -11.3
		local z = -12.6
		local lift = Kit.lift(k, e * (gateW / 2 + 5.9), z)
		local gold = chest(k, e * (gateW / 2 + 5), lift, z, 1.2, e * 20)
		if e == 1 then
			glow(gold, rgb(255, 210, 90), 8, 0.8)
		end
		barrel(k, e * (gateW / 2 + 6.9), lift, z, 1.2, nil)
	end
end

------------------------------------------------------------------
-- Голова пирата (для расчёта пушки): бандана, борода, серьга
------------------------------------------------------------------
local function pirateHead(k, dy, o, hat)
	k.ball(0.96, 0, 4.5 + dy, 0, C.skin, Mat.Smooth)
	Kit.noShadow(k.box(0.1, 0.12, 0.06, 0.19, 4.58 + dy, -0.45, C.dark, Mat.Smooth))
	Kit.noShadow(k.box(0.26, 0.24, 0.08, -0.19, 4.58 + dy, -0.46, JOLLY, Mat.Smooth)) -- повязка на глазу
	Kit.noShadow(k.box(0.95, 0.06, 0.06, 0, 4.66 + dy, -0.43, JOLLY, Mat.Smooth, 0, 0, -15))
	Kit.noShadow(k.box(0.8, 0.5, 0.4, 0, 4.18 + dy, -0.3, C.hair, Mat.Fabric)) -- борода
	Kit.noShadow(k.tube(0.16, 0.06, 0.48, 4.35 + dy, 0, C.gold, Mat.Metal, 0, 0, 90)) -- серьга
	if hat == "tricorn" then
		k.tube(1.6, 0.16, 0, 4.92 + dy, 0, JOLLY, Mat.Fabric)
		k.tube(1.0, 0.5, 0, 5.15 + dy, 0, JOLLY, Mat.Fabric)
		for i = 0, 2 do
			local s = k.sub(0, 5.0 + dy, 0, 0, i * 120, 0)
			Kit.noShadow(s.box(1.0, 0.4, 0.12, 0, 0.1, -0.72, JOLLY, Mat.Fabric, -15, 0, 0))
		end
		Kit.noShadow(k.tube(1.62, 0.06, 0, 5.0 + dy, 0, C.gold, Mat.Fabric))
	else
		k.ball(1.02, 0, 4.72 + dy, 0.05, (o and o.bandana) or rgb(200, 40, 40), Mat.Fabric) -- бандана
		Kit.noShadow(k.box(0.2, 0.5, 0.2, 0.15, 4.5 + dy, 0.55, (o and o.bandana) or rgb(200, 40, 40), Mat.Fabric, 20, 0, 0))
	end
end

function S.unitHead(k, dy, o)
	pirateHead(k, dy, o, o and o.hat)
end

-- Корабельная пушка на лафете с бочками пороха
function S.siegeMachine(k, team, teamLight, teamDark, rank)
	local metal = (rank >= 4) and C.gold or C.iron
	k.box(3.0, 0.9, 4.8, 0, 1.4, 0.3, C.woodDark, Mat.Planks)
	k.box(2.4, 0.8, 3.0, 0, 2.2, 0.8, C.wood, Mat.Planks)
	for _, e in ipairs({ -1, 1 }) do
		for _, z in ipairs({ -1.6, 2.0 }) do
			k.tube(1.6, 0.5, e * 1.6, 0.8, z, C.wood, Mat.Wood, 0, 0, 90)
			Kit.noShadow(k.tube(0.6, 0.55, e * 1.6, 0.8, z, metal, Mat.Metal, 0, 0, 90))
		end
	end
	local b = k.sub(0, 3.1, -0.2, -8, 0, 0)
	b.tube(1.4, 5.0, 0, 0, -0.8, metal, Mat.Metal, 90, 0, 0)
	Kit.noShadow(b.tube(1.75, 0.5, 0, 0, -3.2, metal, Mat.Metal, 90, 0, 0))
	Kit.noShadow(b.tube(1.65, 0.3, 0, 0, -1.2, metal, Mat.Metal, 90, 0, 0))
	Kit.noShadow(b.tube(1.65, 0.3, 0, 0, 0.8, metal, Mat.Metal, 90, 0, 0))
	Kit.noShadow(b.tube(0.8, 0.1, 0, 0, -3.48, C.dark, Mat.Smooth, 90, 0, 0))
	Kit.noShadow(b.ball(0.9, 0, 0, 1.8, metal, Mat.Metal))
	-- ядра и бочки пороха, тлеющий фитиль
	for i = 0, 2 do
		Kit.noShadow(k.ball(0.7, -0.9 + i * 0.6, 2.2, 2.6, C.iron, Mat.Metal))
	end
	barrel(k, 1.2, 1.85, 2.4, 0.9, rgb(70, 50, 36))
	local fuse = Kit.noShadow(k.ball(0.3, 0, 3.9, 1.5, C.fire, Mat.Neon))
	glow(fuse, C.fire, 6, 0.8)
	-- чёрный флаг на шесте
	k.tube(0.16, 3.4, -1.3, 4.1, 2.6, C.woodDark, Mat.Wood)
	Kit.noShadow(k.box(1.4, 1.0, 0.08, -0.6, 5.3, 2.6, JOLLY, Mat.Fabric))
	Kit.noShadow(k.box(1.4, 0.18, 0.1, -0.6, 4.8, 2.6, team, Mat.Fabric))
	Kit.noShadow(k.ball(0.4, -0.6, 5.4, 2.55, C.white, Mat.Smooth))
	if rank >= 3 then
		local gold = chest(k, -1.0, 1.85, 2.2, 0.6, 0)
		glow(gold, rgb(255, 210, 90), 6, 0.6)
	end
end

------------------------------------------------------------------
-- Общие детали бойцов: тельняшка, кафтан, попугай, золото
------------------------------------------------------------------
local function stripes(k, dy, color)
	for i = 0, 3 do
		Kit.noShadow(k.box(1.58, 0.14, 0.88, 0, 2.55 + i * 0.32 + dy, 0, color, Mat.Fabric))
	end
end

local function coat(k, dy, color, long)
	local len = long and 2.8 or 2.0
	k.box(1.7, len, 0.25, 0, 3.75 + dy - len / 2, 0.45, color, Mat.Fabric)
	for _, e in ipairs({ -1, 1 }) do
		k.box(0.45, len, 0.95, e * 0.65, 3.75 + dy - len / 2, 0, color, Mat.Fabric)
		for i = 0, 2 do
			Kit.noShadow(k.ball(0.16, e * 0.45, 3.4 - i * 0.4 + dy, -0.5, C.gold, Mat.Metal))
		end
		Kit.noShadow(k.box(0.55, 0.3, 1.0, e * 0.65, 3.75 + dy - len, 0, C.gold, Mat.Fabric))
	end
end

local function parrot(k, x, y, z)
	k.box(0.4, 0.6, 0.5, x, y, z, rgb(40, 180, 70), Mat.Smooth)
	k.ball(0.38, x, y + 0.45, z - 0.1, rgb(40, 180, 70), Mat.Smooth)
	Kit.noShadow(k.box(0.14, 0.18, 0.2, x, y + 0.42, z - 0.36, rgb(250, 200, 40), Mat.Smooth))
	Kit.noShadow(k.box(0.12, 0.6, 0.2, x, y - 0.5, z + 0.25, rgb(220, 40, 40), Mat.Smooth, 30, 0, 0))
	Kit.noShadow(k.box(0.1, 0.4, 0.3, x - 0.22, y + 0.05, z, rgb(40, 90, 220), Mat.Smooth))
	Kit.noShadow(k.box(0.1, 0.4, 0.3, x + 0.22, y + 0.05, z, rgb(40, 90, 220), Mat.Smooth))
end

-- Аура богатства легенды: золотые монеты кольцом у ног и тёплое сияние
local function goldAura(k, radius)
	local n = 10
	local first
	for i = 0, n - 1 do
		local a = math.rad(i * 360 / n)
		local coin = Kit.noShadow(k.tube(0.4, 0.08, math.cos(a) * radius, 0.15 + (i % 3) * 0.12, math.sin(a) * radius, C.gold, Mat.Neon, 90, 0, i * 20))
		first = first or coin
	end
	glow(first, rgb(255, 210, 90), 10, 1.2)
end

local function cutlass(k, x, y, z, rx, rank)
	local s = k.sub(x, y, z, rx, 0, 0)
	Kit.noShadow(s.box(0.16, 0.5, 0.16, 0, 0, 0, C.leatherDark, Mat.Leather))
	Kit.noShadow(s.box(0.5, 0.12, 0.3, 0, 0.3, 0, C.gold, Mat.Metal))
	local blade = s.box(0.12, 2.0, 0.34, 0, 1.35, -0.05, (rank >= 4) and C.gold or C.steel, (rank >= 4) and Mat.Neon or Mat.Metal)
	Kit.noShadow(s.box(0.12, 0.6, 0.3, 0, 2.4, -0.18, (rank >= 4) and C.gold or C.steel, (rank >= 4) and Mat.Neon or Mat.Metal, -20, 0, 0))
	if rank >= 4 then
		glow(blade, rgb(255, 210, 90), 8)
	end
end

------------------------------------------------------------------
-- Абордажник (копейщики): тельняшка, бандана, сабля и баклер
------------------------------------------------------------------
local function boarder(k, team, teamLight, teamDark, rank, militia)
	local hat = (rank >= 2 and not militia) and "tricorn" or nil
	local arms = Units.body(k, { tunic = SAIL, trousers = militia and C.leather or teamDark, sleeve = SAIL, armR = 70, armL = 25, hat = hat, bandana = team })
	stripes(k, 0, team)
	k.box(1.6, 0.36, 0.85, 0, 2.2, 0, rgb(200, 40, 40), Mat.Fabric) -- кушак
	Kit.noShadow(k.box(0.3, 0.8, 0.1, -0.5, 1.8, -0.45, rgb(200, 40, 40), Mat.Fabric))
	if militia then
		-- юнга со шваброй
		local m = arms.R.sub(1.1, 2.3, -0.6, -60, 0, 0)
		m.tube(0.14, 5.0, 0, 1.4, 0, C.wood, Mat.Wood)
		Kit.noShadow(m.box(0.7, 0.8, 0.3, 0, 4.1, 0, C.rope, Mat.Fabric))
		return
	end
	if rank >= 3 then
		coat(k, 0, teamDark, rank >= 4)
	end
	cutlass(arms.R, 1.15, 2.4, -0.9, -60, rank) -- сабля в руке: двигается вместе с ней при ударе
	-- баклер на левой руке
	local sh = arms.L.sub(-1.2, 2.7, -0.6, 0, 15, 0)
	sh.tube(1.3, 0.14, 0, 0, 0, C.wood, Mat.Planks, 90, 0, 0)
	Kit.noShadow(sh.tube(1.4, 0.1, 0, 0, 0.02, C.iron, Mat.Metal, 90, 0, 0))
	Kit.noShadow(sh.tube(0.5, 0.2, 0, 0, -0.1, team, Mat.Smooth, 90, 0, 0))
	-- пистоль за поясом
	Kit.noShadow(k.box(0.2, 0.2, 0.9, 0.5, 2.3, -0.5, C.woodDark, Mat.Wood, 20, 0, 0))
	if rank >= 4 then
		parrot(k, 1.05, 4.35, 0.15)
		goldAura(k, 1.6)
	end
end

------------------------------------------------------------------
-- Мушкетёр (стрелки): длинный мушкет у плеча, треуголка с III ранга
------------------------------------------------------------------
local function musketeer(k, team, teamLight, teamDark, rank)
	local hat = (rank >= 3) and "tricorn" or nil
	local arms = Units.body(k, { tunic = rgb(200, 180, 140), trousers = C.clothDark, sleeve = rgb(200, 180, 140), armR = 80, armL = 85, hat = hat, bandana = team })
	k.box(1.62, 1.3, 0.92, 0, 3.05, 0, teamDark, Mat.Fabric) -- жилет
	Kit.noShadow(k.box(0.3, 2.1, 0.1, 0, 3.0, -0.5, C.leather, Mat.Leather, 0, 0, -35)) -- перевязь
	for i = 0, 3 do
		Kit.noShadow(k.box(0.18, 0.3, 0.14, -0.3 + i * 0.2, 3.3 - i * 0.28, -0.55, C.brass, Mat.Metal)) -- пороховницы
	end
	if rank >= 2 then
		coat(k, 0, team, rank >= 3)
	end
	-- мушкет: приклад у плеча, ствол вперёд
	local m = arms.R.sub(0.35, 4.0, -0.6, 0, 0, 0)
	m.box(0.3, 0.45, 1.3, 0, -0.1, 0.4, C.woodDark, Mat.Wood)
	m.box(0.22, 0.22, 2.2, 0, 0, -1.2, C.wood, Mat.Wood)
	m.tube(0.16, 3.0, 0, 0.1, -1.8, (rank >= 4) and C.gold or C.iron, Mat.Metal, 90, 0, 0)
	Kit.noShadow(m.box(0.12, 0.2, 0.3, 0, 0.25, -0.4, C.iron, Mat.Metal))
	local muzzle = Kit.noShadow(m.tube(0.24, 0.2, 0, 0.1, -3.3, C.dark, Mat.Smooth, 90, 0, 0))
	if rank >= 4 then
		glow(muzzle, rgb(255, 200, 100), 8)
		parrot(k, -1.05, 4.35, 0.15)
		goldAura(k, 1.5)
	end
end

------------------------------------------------------------------
-- Наездник на гигантском крабе (всадники): гарпун вместо пики
------------------------------------------------------------------
local function crabRider(k, team, teamLight, teamDark, rank)
	local shell = (rank >= 4) and C.gold or CRAB
	local shellDark = shell:Lerp(C.dark, 0.3)
	-- панцирь
	k.box(3.0, 1.2, 2.8, 0, 2.6, 0, shell, Mat.Smooth)
	k.box(2.4, 0.6, 2.2, 0, 3.4, 0, shell, Mat.Smooth)
	Kit.noShadow(k.box(3.1, 0.2, 2.9, 0, 2.1, 0, shellDark, Mat.Smooth))
	for i = 0, 4 do
		Kit.noShadow(k.ball(0.4, -1.0 + i * 0.5, 3.75, -0.6 + (i % 2) * 0.8, shellDark, Mat.Smooth)) -- бугры
	end
	-- восемь ног
	for _, e in ipairs({ -1, 1 }) do
		for i = 0, 3 do
			local z = -0.9 + i * 0.65
			-- ноги через одну ходят в противофазе
			local hip = k.joint(((i + (e == 1 and 1 or 0)) % 2 == 0) and "LegL" or "LegR", e * 1.4, 2.5, z)
			local l = hip.sub(e * 1.4, 2.5, z, 0, 0, e * -40)
			l.box(0.35, 1.6, 0.35, 0, -0.7, 0, shell, Mat.Smooth)
			local lower = hip.sub(e * 2.4, 1.6, z, 0, 0, e * 20)
			lower.box(0.28, 1.8, 0.28, 0, -0.75, 0, shellDark, Mat.Smooth)
		end
		-- клешни
		local cl = k.sub(e * 1.2, 2.8, -1.4, -30, e * -20, 0)
		cl.box(0.5, 0.5, 1.6, 0, 0, -0.7, shell, Mat.Smooth)
		cl.box(0.9, 0.8, 1.1, 0, 0.1, -1.9, shell, Mat.Smooth)
		Kit.noShadow(cl.box(0.3, 0.3, 1.0, e * 0.25, 0.35, -2.8, shell, Mat.Smooth, 15, 0, 0))
		Kit.noShadow(cl.box(0.3, 0.3, 0.9, e * 0.25, -0.2, -2.7, shellDark, Mat.Smooth, -15, 0, 0))
		-- глаза на стебельках
		Kit.noShadow(k.box(0.15, 0.7, 0.15, e * 0.4, 3.7, -1.2, shell, Mat.Smooth))
		Kit.noShadow(k.ball(0.32, e * 0.4, 4.1, -1.2, C.dark, Mat.Smooth))
	end
	-- седло с попоной цвета команды
	k.box(1.4, 0.3, 1.4, 0, 3.8, 0.2, C.leatherDark, Mat.Leather)
	for _, e in ipairs({ -1, 1 }) do
		Kit.noShadow(k.box(0.1, 1.0, 1.6, e * 1.21, 3.2, 0.2, team, Mat.Fabric))
		-- широкая попона по бокам панциря: красный краб не должен читаться как красная команда
		Kit.noShadow(k.box(0.12, 1.1, 2.5, e * 1.53, 2.65, 0, team, Mat.Fabric))
		Kit.noShadow(k.box(0.14, 0.16, 2.5, e * 1.54, 2.15, 0, C.white, Mat.Fabric))
		Kit.noShadow(k.box(0.14, 0.6, 0.6, e * 1.55, 2.7, 0, teamLight, Mat.Fabric, 45, 0, 0))
	end
	Kit.noShadow(k.box(2.6, 1.0, 0.12, 0, 2.7, 1.43, team, Mat.Fabric)) -- и сзади
	-- вымпел команды на шесте за седлом
	k.tube(0.12, 3.2, 0.9, 5.2, 1.1, C.woodDark, Mat.Wood)
	Kit.noShadow(k.box(0.08, 0.8, 1.3, 0.9, 6.3, 1.8, team, Mat.Fabric))
	Kit.noShadow(k.box(0.1, 0.3, 0.3, 0.9, 6.3, 1.7, teamLight, Mat.Fabric, 45, 0, 0))
	if rank >= 3 then
		chest(k, 0, 3.7, 1.25, 0.5, 180) -- сундук с добычей за седлом
	end
	-- наездник
	local dy = 1.65
	local hat = (rank >= 2) and "tricorn" or nil
	local arms = Units.body(k, { tunic = SAIL, trousers = teamDark, sleeve = SAIL, dy = dy, seated = true, armR = 55, armL = 30, hat = hat, bandana = team })
	stripes(k, dy, team)
	if rank >= 3 then
		coat(k, dy, teamDark, true)
	end
	-- гарпун с канатом
	local h = arms.R.sub(1.15, 2.4 + dy, -0.9, -78, 0, 0)
	h.tube(0.16, 6.5, 0, 1.6, 0, C.wood, Mat.Wood)
	local tip = Kit.noShadow(h.box(0.35, 0.9, 0.12, 0, 5.0, 0, (rank >= 4) and C.gold or C.steel, (rank >= 4) and Mat.Neon or Mat.Metal))
	for _, e in ipairs({ -1, 1 }) do
		Kit.noShadow(h.box(0.12, 0.5, 0.1, e * 0.25, 4.5, 0, C.steel, Mat.Metal, 0, 0, e * 30))
	end
	Kit.noShadow(h.tube(0.4, 0.6, 0, 0.6, 0, C.rope, Mat.Fabric))
	if rank >= 4 then
		glow(tip, rgb(255, 210, 90), 10)
		parrot(k, -1.05, 4.35 + dy, 0.15)
		goldAura(k, 2.6)
	end
end

RacePirates.shapes = S
RacePirates.builders = { Spear = boarder, Archer = musketeer, Cavalry = crabRider }

return RacePirates
