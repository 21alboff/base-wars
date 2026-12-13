-- ModuleScript "RaceShapes" -> Visuals
-- Узлы замка, которые каждая раса строит по-своему: крыши башен, зубцы, флаги и украшения.
-- Castle вызывает их через Kit.Shape, пока строит постройку этой расы. Цвета и материалы
-- к этому моменту уже подменены палитрой расы, поэтому C.* здесь — цвета расы.
-- Перед модели смотрит в -Z, y считается от земли (см. Kit.new).

local Kit = require(script.Parent.Kit)
local C, Mat = Kit.C, Kit.Mat

local RaceShapes = {}

local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local function glow(part, color, range, brightness)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range
	light.Brightness = brightness or 1.2
	light.Parent = part
	return light
end

-- Конус из колец: d — диаметр основания, h — высота, power > 1 делает бока вогнутыми
local function cone(k, x, y, z, d, h, color, material, power, minD)
	local rows = math.max(6, math.ceil(h / 0.5))
	local step = h / rows
	for i = 0, rows - 1 do
		local t = i / rows
		local dd = math.max(minD or 0.3, d * (1 - t) ^ (power or 1))
		local part = k.tube(dd, step + 0.04, x, y + step * (i + 0.5), z, color, material)
		if i > 0 then
			Kit.noShadow(part)
		end
	end
end

-- Дуга из отрезков в плоскости XY: от угла a0 до a1 (градусы, 0 — вправо), радиус r
local function arc(k, cx, cy, z, r, a0, a1, segs, thick, depth, color, material)
	for i = 0, segs - 1 do
		local a = math.rad(a0 + (a1 - a0) * (i + 0.5) / segs)
		local len = 2 * r * math.sin(math.rad(math.abs(a1 - a0)) / segs / 2) + 0.08
		local x, y = cx + r * math.cos(a), cy + r * math.sin(a)
		Kit.noShadow(k.box(len, thick, depth, x, y, z, color, material, 0, 0, math.deg(a) + 90))
	end
end

-- Череп: шар с глазницами и челюстью. Смотрит в -Z.
local function skull(k, x, y, z, s, eyeColor)
	local bone = C.plaster
	k.ball(1.0 * s, x, y, z, bone, Mat.Smooth)
	Kit.noShadow(k.box(0.7 * s, 0.4 * s, 0.6 * s, x, y - 0.42 * s, z - 0.12 * s, bone, Mat.Smooth))
	local eye = eyeColor or C.dark
	local eyeMat = eyeColor and Mat.Neon or Mat.Smooth
	Kit.noShadow(k.box(0.24 * s, 0.24 * s, 0.1 * s, x - 0.2 * s, y + 0.02 * s, z - 0.47 * s, eye, eyeMat))
	Kit.noShadow(k.box(0.24 * s, 0.24 * s, 0.1 * s, x + 0.2 * s, y + 0.02 * s, z - 0.47 * s, eye, eyeMat))
	Kit.noShadow(k.box(0.1 * s, 0.16 * s, 0.1 * s, x, y - 0.2 * s, z - 0.47 * s, C.dark, Mat.Smooth))
end

-- Изогнутый бивень или рог из отрезков: растёт вперёд (-Z) и загибается вверх
local function tusk(k, x, y, z, len, d, color, yaw)
	local t = k.sub(x, y, z, 0, yaw or 0, 0)
	local segs = 5
	local px, pz = 0, 0
	for i = 0, segs - 1 do
		local a = math.rad(10 + i * 16) -- угол вверх
		local seg = len / segs
		local dd = d * (1 - i / (segs + 1))
		local cx, cz = px, pz - math.cos(a) * seg / 2
		local cy = 0
		for j = 0, i - 1 do
			cy += math.sin(math.rad(10 + j * 16)) * seg
		end
		cy += math.sin(a) * seg / 2
		Kit.noShadow(t.tube(dd, seg + 0.1, cx, cy, cz, color, Mat.Smooth, 90 - math.deg(a), 0, 0))
		pz -= math.cos(a) * seg
	end
end

------------------------------------------------------------------
-- Подгорные кланы: низкие ступенчатые купола из меди, трубы с дымом, суровые каменные лица
------------------------------------------------------------------
local Deepforge = {}

function Deepforge.roof(k, x, y, z, d, h, side)
	local team = Kit.Team[side]
	-- три ступени тёмного камня, медный купол, дымоход с жаром
	k.tube(d * 0.98, 1.4, x, y + 0.7, z, C.stoneDark, Mat.Stone)
	Kit.noShadow(k.tube(d * 1.0, 0.45, x, y + 1.25, z, C.steel, Mat.Metal))
	k.tube(d * 0.78, 1.6, x, y + 2.2, z, C.stone, Mat.Stone)
	Kit.noShadow(k.tube(d * 0.8, 0.5, x, y + 2.9, z, team, Mat.Smooth))
	k.tube(d * 0.58, 1.3, x, y + 3.65, z, C.stoneDark, Mat.Stone)
	k.ball(d * 0.52, x, y + 4.1, z, C.steel, Mat.Metal)
	for i = 0, 7 do
		local s = k.sub(x, y + 4.1, z, 0, i * 45, 0)
		Kit.noShadow(s.box(0.3, d * 0.27, 0.3, 0, d * 0.05, -d * 0.24, C.steelDark, Mat.Metal, -40, 0, 0)) -- рёбра купола
	end
	Kit.noShadow(k.tube(0.9, 1.2, x, y + 4.4 + d * 0.24, z, C.gold, Mat.Metal))
	Kit.noShadow(k.ball(0.9, x, y + 5.2 + d * 0.24, z, C.gold, Mat.Metal))
	-- дымоход сбоку
	local cx = x + d * 0.3
	k.box(1.6, 4.8, 1.6, cx, y + 3.4, z + d * 0.12, C.stoneDark, Mat.Brick)
	Kit.noShadow(k.box(2.0, 0.5, 2.0, cx, y + 5.9, z + d * 0.12, C.iron, Mat.Metal))
	local ember = Kit.noShadow(k.box(1.0, 0.2, 1.0, cx, y + 6.1, z + d * 0.12, C.fire, Mat.Neon))
	local smoke = Instance.new("Smoke")
	smoke.Color = rgb(70, 66, 64)
	smoke.Size = 1.2
	smoke.RiseVelocity = 3
	smoke.Opacity = 0.12
	smoke.Parent = ember
end

function Deepforge.merlon(k, w, x, y, z, color)
	k.box(w * 1.1, 2.2, 1.5, x, y + 1.1, z, color, Mat.Stone)
	Kit.noShadow(k.box(w * 1.2, 0.5, 1.7, x, y + 2.4, z, C.stoneDark, Mat.Stone))
	Kit.noShadow(k.box(0.4, 0.4, 0.2, x, y + 1.2, z - 0.8, C.steel, Mat.Metal)) -- медная заклёпка
end

function Deepforge.merlonRing(k, x, y, z, radius, count, color)
	for i = 0, count - 1 do
		local s = k.sub(x, y, z, 0, i * 360 / count, 0)
		s.box(2.1, 2.4, 1.4, 0, 1.2, -radius, color, Mat.Stone)
		Kit.noShadow(s.box(2.3, 0.5, 1.6, 0, 2.6, -radius, C.stoneDark, Mat.Stone))
	end
end

function Deepforge.flag(k, x, y, z, height, side, big)
	local s = big and 1.6 or 1
	local h = height * 0.8
	k.tube(0.45 * s, h, x, y + h / 2, z, C.iron, Mat.Metal)
	Kit.noShadow(k.box(2.8 * s, 0.3 * s, 0.3 * s, x, y + h - 0.2 * s, z, C.steel, Mat.Metal)) -- перекладина
	k.box(2.4 * s, 3.2 * s, 0.12, x, y + h - 2.0 * s, z, Kit.Team[side], Mat.Fabric) -- прямое знамя
	Kit.noShadow(k.box(2.5 * s, 0.3 * s, 0.14, x, y + h - 3.55 * s, z, C.gold, Mat.Fabric))
	Kit.noShadow(k.box(0.9 * s, 0.9 * s, 0.16, x, y + h - 1.9 * s, z, C.gold, Mat.Metal, 0, 0, 45))
	Kit.noShadow(k.ball(0.7 * s, x, y + h + 0.3 * s, z, C.steel, Mat.Metal))
end

function Deepforge.wallDecor(k, len, height, wallT, side, rng)
	local f = -(wallT / 2 + 0.2)
	-- две медные трубы вдоль стены на кронштейнах
	for _, y in ipairs({ height * 0.82, height * 0.82 - 1.1 }) do
		Kit.noShadow(k.tube(0.55, len - 1, 0, y, f - 0.5, C.steel, Mat.Metal, 0, 0, 90))
	end
	for i = 0, math.floor(len / 6) do
		local x = -len / 2 + 0.5 + i * (len - 1) / math.max(1, math.floor(len / 6))
		Kit.noShadow(k.box(0.4, 1.8, 0.8, x, height * 0.82 - 0.55, f - 0.3, C.iron, Mat.Metal))
	end
	-- рунная плита в центре
	if len > 9 then
		k.box(4.2, 4.2, 0.5, 0, height * 0.42, f, C.stoneDark, Mat.Stone)
		Kit.noShadow(k.box(3.4, 3.4, 0.2, 0, height * 0.42, f - 0.3, C.steelDark, Mat.Metal))
		for _, r in ipairs({ { 0, 0.9, 0 }, { -0.5, 0, 35 }, { 0.5, 0, -35 }, { 0, -0.9, 90 } }) do
			Kit.noShadow(k.box(0.22, 1.3, 0.1, r[1], height * 0.42 + r[2], f - 0.42, C.glow, Mat.Neon, 0, 0, r[3]))
		end
	end
end

function Deepforge.towerDecor(k, d, height, side, rng)
	Kit.noShadow(k.tube(d + 0.7, 0.8, 0, height * 0.25, 0, C.steel, Mat.Metal))
	Kit.noShadow(k.tube(d + 0.7, 0.8, 0, height * 0.62, 0, C.steel, Mat.Metal))
	for i = 0, 3 do
		local s = k.sub(0, 0, 0, 0, i * 90 + 45, 0)
		Kit.noShadow(s.box(0.25, 1.6, 0.12, 0, height * 0.44, -(d / 2 + 0.08), C.glow, Mat.Neon))
	end
end

function Deepforge.gateDecor(k, gateW, height, gh, side, rng)
	-- суровое каменное лицо предка над проёмом: брови, светящиеся глаза, борода ступенями
	local y = gh + (height + 3 - gh) * 0.55
	local z = -3.6
	k.box(gateW * 0.6, 1.0, 1.0, 0, y + 1.3, z, C.stoneDark, Mat.Stone)
	for _, e in ipairs({ -1, 1 }) do
		local eye = Kit.noShadow(k.box(1.0, 0.5, 0.3, e * 1.4, y + 0.5, z - 0.4, C.glow, Mat.Neon))
		if e == 1 then
			glow(eye, C.glow, 10, 0.8)
		end
	end
	k.box(1.0, 1.8, 1.2, 0, y - 0.2, z - 0.2, C.stone, Mat.Stone) -- нос
	for i = 0, 2 do
		k.box(gateW * (0.5 - i * 0.12), 0.8, 0.9, 0, y - 1.3 - i * 0.8, z, C.stoneLight, Mat.Stone)
	end
	-- медные пластины по краям проёма
	for _, e in ipairs({ -1, 1 }) do
		Kit.noShadow(k.box(0.6, gh - 1, 0.4, e * (gateW / 2 - 0.3), (gh - 1) / 2, -3.4, C.steel, Mat.Metal))
	end
end

------------------------------------------------------------------
-- Лесной народ: кроны из листвы вместо крыш, заострённые колья, лианы и грибы-трутовики
------------------------------------------------------------------
local Sylvan = {}

local function leafColor(rng, base)
	return Kit.vary(base or C.roof, rng, 0.1)
end

function Sylvan.roof(k, x, y, z, d, h, side)
	local rng = Random.new(math.floor(x * 7 + y * 13 + z * 3 + d * 17))
	-- ветви-опоры из-под кроны
	for i = 0, 5 do
		local s = k.sub(x, y, z, 0, i * 60, 0)
		Kit.noShadow(s.tube(0.5, d * 0.5, 0, 0.6, -d * 0.2, C.woodDark, Mat.Wood, 60, 0, 0))
	end
	-- крона: шары листвы куполом, внизу шире
	local layers = { { 0.0, 0.95, 7 }, { 0.32, 0.75, 6 }, { 0.6, 0.5, 4 }, { 0.85, 0.25, 1 } }
	for li, l in ipairs(layers) do
		local ly, lr, n = y + 0.8 + l[1] * h * 0.9, l[2] * d * 0.5, l[3]
		for i = 0, n - 1 do
			local a = math.rad(i * 360 / n + li * 23)
			local bd = d * (0.5 - li * 0.06) + rng:NextNumber(-0.6, 0.6)
			local part = k.ball(bd, x + math.cos(a) * lr * (n > 1 and 1 or 0), ly, z + math.sin(a) * lr * (n > 1 and 1 or 0),
				leafColor(rng), Mat.Leaf)
			if li > 1 then
				Kit.noShadow(part)
			end
		end
	end
	-- цветы и светящиеся плоды
	for i = 0, 5 do
		local a = math.rad(i * 60 + 15)
		local col = (i % 2 == 0) and rgb(240, 200, 220) or rgb(250, 240, 200)
		Kit.noShadow(k.ball(0.6, x + math.cos(a) * d * 0.48, y + 1.6 + (i % 3) * h * 0.18, z + math.sin(a) * d * 0.48, col, Mat.Smooth))
	end
	local fruit = Kit.noShadow(k.ball(0.9, x, y + 0.2, z - d * 0.36, C.glow, Mat.Neon))
	glow(fruit, C.glow, 12, 0.9)
end

function Sylvan.merlon(k, w, x, y, z, color)
	-- заострённый кол из бревна с пучком листьев
	local d = math.min(1.4, w * 0.75)
	k.tube(d, 2.0, x, y + 1.0, z, C.wood, Mat.Wood)
	Kit.noShadow(k.tube(d * 0.6, 0.6, x, y + 2.3, z, C.wood, Mat.Wood))
	Kit.noShadow(k.tube(d * 0.25, 0.5, x, y + 2.8, z, C.woodLight, Mat.Wood))
end

function Sylvan.merlonRing(k, x, y, z, radius, count, color)
	for i = 0, count - 1 do
		local s = k.sub(x, y, z, 0, i * 360 / count, 0)
		s.tube(1.3, 2.2, 0, 1.1, -radius, C.wood, Mat.Wood)
		Kit.noShadow(s.tube(0.7, 0.6, 0, 2.5, -radius, C.wood, Mat.Wood))
		Kit.noShadow(s.tube(0.3, 0.5, 0, 3.0, -radius, C.woodLight, Mat.Wood))
	end
end

function Sylvan.flag(k, x, y, z, height, side, big)
	local s = big and 1.6 or 1
	-- тонкая жердь с длинной лентой цвета команды
	k.tube(0.25 * s, height, x, y + height / 2, z, C.woodLight, Mat.Wood)
	Kit.noShadow(k.ball(0.6 * s, x, y + height + 0.2 * s, z, C.roof, Mat.Leaf))
	for i = 0, 5 do
		local fx = x + (0.5 + i * 0.75) * s
		local fy = y + height - 0.6 * s - i * 0.18 * s
		Kit.noShadow(k.box(0.8 * s, (1.2 - i * 0.12) * s, 0.08, fx, fy, z + ((i % 2 == 0) and 0.1 or -0.1) * s, Kit.Team[side], Mat.Fabric, 0, (i % 2 == 0) and 14 or -14, 0))
	end
	Kit.noShadow(k.box(0.5 * s, 0.5 * s, 0.1, x + 0.6 * s, y + height - 0.6 * s, z - 0.08, C.gold, Mat.Fabric, 0, 0, 45))
end

function Sylvan.wallDecor(k, len, height, wallT, side, rng)
	local f = -(wallT / 2 + 0.25)
	-- лианы свисают с боевого хода
	for _ = 1, math.max(2, math.floor(len / 4)) do
		local x = rng:NextNumber(-len / 2 + 1, len / 2 - 1)
		local l = rng:NextNumber(height * 0.3, height * 0.75)
		Kit.noShadow(k.box(rng:NextNumber(0.8, 1.6), l, 0.25, x, height - l / 2, f, leafColor(rng, C.moss), Mat.Leaf))
		Kit.noShadow(k.ball(1.1, x, height - l, f - 0.1, leafColor(rng, C.moss), Mat.Leaf))
	end
	-- светящийся фонарь-плод на ветке
	if len > 9 then
		Kit.noShadow(k.box(0.3, 0.3, 1.4, 0, height * 0.62, f - 0.6, C.woodDark, Mat.Wood))
		local fruit = Kit.noShadow(k.ball(0.9, 0, height * 0.62 - 0.7, f - 1.2, C.glow, Mat.Neon))
		glow(fruit, C.glow, 10, 0.8)
	end
end

function Sylvan.towerDecor(k, d, height, side, rng)
	-- спираль лианы и грибы-трутовики
	local turns, n = 1.5, 16
	for i = 0, n - 1 do
		local t = i / n
		local s = k.sub(0, 0, 0, 0, t * turns * 360, 0)
		Kit.noShadow(s.box(1.6, 0.6, 0.4, 0, 2 + t * (height - 4), -(d / 2 + 0.15), leafColor(rng, C.moss), Mat.Leaf, 0, 0, 22))
	end
	for i = 0, 2 do
		local s = k.sub(0, 0, 0, 0, i * 120 + rng:NextNumber(0, 60), 0)
		local y = rng:NextNumber(height * 0.2, height * 0.7)
		Kit.noShadow(s.tube(2.2 - i * 0.4, 0.4, 0, y, -(d / 2 + 0.5), C.plaster, Mat.Smooth))
		Kit.noShadow(s.tube(1.6 - i * 0.3, 0.3, 0, y - 0.9, -(d / 2 + 0.4), C.plaster, Mat.Smooth))
	end
end

function Sylvan.gateDecor(k, gateW, height, gh, side, rng)
	-- арка из ветвей с листвой и парой оленьих рогов
	arc(k, 0, gh - 2, -3.5, gateW / 2 + 0.6, 0, 180, 9, 1.0, 1.0, C.woodDark, Mat.Wood)
	for i = 0, 8 do
		local a = math.rad(i * 22.5)
		Kit.noShadow(k.ball(1.4, math.cos(a) * (gateW / 2 + 0.8), gh - 2 + math.sin(a) * (gateW / 2 + 0.8), -3.7, leafColor(rng, C.moss), Mat.Leaf))
	end
	local y = gh + (height + 3 - gh) * 0.55
	for _, e in ipairs({ -1, 1 }) do
		local a = k.sub(e * 0.8, y, -3.6, 0, 0, e * -30)
		Kit.noShadow(a.box(0.35, 3.0, 0.35, 0, 1.5, 0, C.plaster, Mat.Smooth))
		Kit.noShadow(a.box(0.3, 1.2, 0.3, e * 0.5, 2.2, 0, C.plaster, Mat.Smooth, 0, 0, e * -40))
		Kit.noShadow(a.box(0.3, 1.0, 0.3, e * -0.4, 1.4, 0, C.plaster, Mat.Smooth, 0, 0, e * 40))
	end
end

------------------------------------------------------------------
-- Костяной легион: узкие чёрные шпили с шипами, черепа вместо зубцов, зелёные огни
------------------------------------------------------------------
local Bone = {}

function Bone.roof(k, x, y, z, d, h, side)
	local dark = C.roofDark
	cone(k, x, y, z, d * 0.86, h * 1.5, dark, Mat.RoofTiles, 1.4, 0.25)
	Kit.noShadow(k.tube(d * 0.9, 0.5, x, y + 0.25, z, Kit.Team[side]:Lerp(dark, 0.4), Mat.Smooth))
	-- кольцо костяных шипов у основания
	local n = math.max(6, math.floor(d * 0.9))
	for i = 0, n - 1 do
		local s = k.sub(x, y + 0.8, z, 0, i * 360 / n, 0)
		Kit.noShadow(s.box(0.3, 2.4, 0.3, 0, 0.6, -d * 0.45, C.plaster, Mat.Smooth, -38, 0, 0))
	end
	-- второй ярус шипов
	for i = 0, 3 do
		local s = k.sub(x, y + h * 0.6, z, 0, i * 90 + 45, 0)
		Kit.noShadow(s.box(0.25, 1.8, 0.25, 0, 0.4, -d * 0.2, C.plaster, Mat.Smooth, -45, 0, 0))
	end
	local orb = Kit.noShadow(k.ball(1.1, x, y + h * 1.5 + 0.4, z, C.glow, Mat.Neon))
	glow(orb, C.glow, 16, 1.0)
end

function Bone.merlon(k, w, x, y, z, color)
	local i = math.floor(x * 10 + 1000) % 3
	if i == 0 then
		skull(k, x, y + 1.0, z, 1.3, nil)
	else
		k.box(w * 0.7, 1.6, 0.9, x, y + 0.8, z, color, Mat.Stone)
		Kit.noShadow(k.box(w * 0.35, 1.4, 0.5, x, y + 2.2, z, color, Mat.Stone))
		Kit.noShadow(k.box(0.2, 0.9, 0.2, x, y + 3.2, z, C.plaster, Mat.Smooth))
	end
end

function Bone.merlonRing(k, x, y, z, radius, count, color)
	for i = 0, count - 1 do
		local s = k.sub(x, y, z, 0, i * 360 / count, 0)
		if i % 2 == 0 then
			s.box(1.2, 1.8, 0.9, 0, 0.9, -radius, color, Mat.Stone)
			Kit.noShadow(s.box(0.25, 1.6, 0.25, 0, 2.4, -radius, C.plaster, Mat.Smooth))
		else
			skull(s, 0, 1.0, -radius, 1.2, nil)
		end
	end
end

function Bone.flag(k, x, y, z, height, side, big)
	local s = big and 1.6 or 1
	k.tube(0.3 * s, height, x, y + height / 2, z, C.dark, Mat.Metal)
	Kit.noShadow(k.box(2.6 * s, 0.22 * s, 0.22 * s, x + 1.2 * s, y + height - 0.3 * s, z, C.dark, Mat.Metal))
	-- рваное знамя: полосы разной длины
	for i = 0, 3 do
		local l = (2.8 - (i % 2) * 0.9 - i * 0.2) * s
		Kit.noShadow(k.box(0.55 * s, l, 0.08, x + (0.45 + i * 0.6) * s, y + height - 0.4 * s - l / 2, z, Kit.Team[side]:Lerp(C.dark, 0.25), Mat.Fabric))
	end
	skull(k, x, y + height + 0.5 * s, z, 0.8 * s, C.glow)
end

function Bone.wallDecor(k, len, height, wallT, side, rng)
	local f = -(wallT / 2 + 0.3)
	-- ряд черепов под боевым ходом и зелёные бойницы-огни
	local n = math.max(2, math.floor(len / 4))
	for i = 1, n do
		local x = -len / 2 + (i - 0.5) * len / n
		skull(k, x, height - 1.2, f, 0.9, nil)
	end
	if len > 9 then
		local lamp = Kit.noShadow(k.box(1.0, 2.2, 0.3, 0, height * 0.45, f + 0.1, C.glow, Mat.Neon))
		glow(lamp, C.glow, 12, 0.8)
		-- цепи по бокам
		for _, e in ipairs({ -1, 1 }) do
			for j = 0, 4 do
				Kit.noShadow(k.box(0.3, 0.6, 0.12, e * 2.2, height - 1.8 - j * 0.65, f - 0.1, C.iron, Mat.Metal, 0, (j % 2) * 90, 0))
			end
		end
	end
end

function Bone.towerDecor(k, d, height, side, rng)
	-- костяные рёбра обхватывают башню
	for i = 0, 5 do
		local s = k.sub(0, 0, 0, 0, i * 60, 0)
		Kit.noShadow(s.box(0.5, height * 0.4, 0.5, 0, height * 0.55, -(d / 2 + 0.35), C.plaster, Mat.Smooth))
		Kit.noShadow(s.box(0.5, 1.6, 0.5, 0, height * 0.77, -(d / 2 + 0.9), C.plaster, Mat.Smooth, -40, 0, 0))
	end
	Kit.noShadow(k.tube(d + 0.4, 0.3, 0, height * 0.35, 0, C.glow, Mat.Neon))
end

function Bone.gateDecor(k, gateW, height, gh, side, rng)
	-- огромный череп над проёмом с горящими глазами и зубами над створкой
	local y = gh + (height + 3 - gh) * 0.5
	local z = -3.9
	k.ball(5.4, 0, y + 0.6, z + 1.2, C.plaster, Mat.Smooth)
	for _, e in ipairs({ -1, 1 }) do
		k.box(1.6, 1.4, 0.4, e * 1.2, y + 0.9, z - 1.25, C.dark, Mat.Smooth)
		local eye = Kit.noShadow(k.ball(0.8, e * 1.2, y + 0.9, z - 1.3, C.glow, Mat.Neon))
		if e == 1 then
			glow(eye, C.glow, 14, 1.0)
		end
	end
	Kit.noShadow(k.box(0.6, 0.8, 0.3, 0, y - 0.3, z - 1.4, C.dark, Mat.Smooth))
	for i = -3, 3 do
		Kit.noShadow(k.box(0.7, 1.4, 0.5, i * (gateW / 8), gh - 0.5, -3.5, C.plaster, Mat.Smooth))
	end
end

------------------------------------------------------------------
-- Клыкастая орда: шатры из шкур на кольях, частокол, черепа на пиках, огромные бивни
------------------------------------------------------------------
local Tusk = {}

function Tusk.roof(k, x, y, z, d, h, side)
	local hide = C.roof
	cone(k, x, y, z, d * 0.95, h * 0.85, hide, Mat.RoofTiles, 1.0, 0.8)
	-- швы и полоса боевой раскраски
	Kit.noShadow(k.tube(d * 0.75, 0.35, x, y + h * 0.2, z, C.brass, Mat.Fabric))
	Kit.noShadow(k.tube(d * 0.42, 0.3, x, y + h * 0.5, z, C.leatherDark, Mat.Leather))
	-- жерди, торчащие из верхушки
	for i = 0, 2 do
		local s = k.sub(x, y + h * 0.85, z, 0, i * 120, 0)
		Kit.noShadow(s.tube(0.35, 3.4, 0, 0.9, -0.5, C.woodDark, Mat.Wood, 22, 0, 0))
	end
	-- клыкастый череп кабана на верхушке
	skull(k, x, y + h * 0.85 + 0.6, z - 0.4, 1.1, nil)
	for _, e in ipairs({ -1, 1 }) do
		tusk(k, x + e * 0.4, y + h * 0.85 + 0.2, z - 0.8, 1.6, 0.25, C.plaster, e * 20)
	end
	-- края шкуры свисают лоскутами
	local n = math.max(6, math.floor(d))
	for i = 0, n - 1 do
		local s = k.sub(x, y, z, 0, i * 360 / n, 0)
		Kit.noShadow(s.box(d * 0.3, 0.9, 0.12, 0, -0.3, -d * 0.48, hide:Lerp(C.dark, 0.15), Mat.Leather, -8, 0, 0))
	end
end

function Tusk.merlon(k, w, x, y, z, color)
	-- заострённое бревно частокола
	local d = math.min(1.6, w * 0.9)
	k.tube(d, 2.6, x, y + 1.3, z, C.wood, Mat.Wood)
	Kit.noShadow(k.tube(d * 0.55, 0.7, x, y + 2.9, z, C.woodLight, Mat.Wood))
	Kit.noShadow(k.tube(d * 0.2, 0.5, x, y + 3.4, z, C.woodLight, Mat.Wood))
end

function Tusk.merlonRing(k, x, y, z, radius, count, color)
	for i = 0, count - 1 do
		local s = k.sub(x, y, z, 0, i * 360 / count, 0)
		s.tube(1.4, 2.8, 0, 1.4, -radius, C.wood, Mat.Wood)
		Kit.noShadow(s.tube(0.7, 0.7, 0, 3.1, -radius, C.woodLight, Mat.Wood))
	end
end

function Tusk.flag(k, x, y, z, height, side, big)
	local s = big and 1.6 or 1
	k.tube(0.4 * s, height, x, y + height / 2, z, C.woodDark, Mat.Wood)
	Kit.noShadow(k.box(2.4 * s, 0.3 * s, 0.3 * s, x + 0.9 * s, y + height - 0.5 * s, z, C.woodDark, Mat.Wood, 0, 0, -8))
	-- лоскут цвета команды с отпечатком ладони охрой
	Kit.noShadow(k.box(2.0 * s, 2.4 * s, 0.1, x + 1.1 * s, y + height - 1.9 * s, z, Kit.Team[side], Mat.Fabric, 0, 0, 4))
	Kit.noShadow(k.box(0.8 * s, 0.9 * s, 0.12, x + 1.1 * s, y + height - 1.8 * s, z - 0.02, C.brass, Mat.Fabric))
	skull(k, x, y + height + 0.5 * s, z, 0.9 * s, nil)
	for _, e in ipairs({ -1, 1 }) do
		Kit.noShadow(k.box(0.15 * s, 0.9 * s, 0.4 * s, x + e * 0.35 * s, y + height - 0.6 * s, z, C.white, Mat.Fabric, 0, 0, e * 30)) -- перья
	end
end

function Tusk.wallDecor(k, len, height, wallT, side, rng)
	local f = -(wallT / 2 + 0.3)
	-- полосы охры и черепа на пиках у подножия стены
	Kit.noShadow(k.box(len - 0.5, 0.7, 0.12, 0, height * 0.5, f + 0.15, C.brass, Mat.Fabric))
	local n = math.max(1, math.floor(len / 7))
	for i = 1, n do
		local x = -len / 2 + (i - 0.5) * len / n + rng:NextNumber(-1, 1)
		local s = k.sub(x, 0, f - 2.2, rng:NextNumber(-8, 8), 0, rng:NextNumber(-8, 8))
		s.tube(0.3, 6, 0, 3, 0, C.woodDark, Mat.Wood)
		skull(s, 0, 6.3, 0, 1.0, nil)
	end
	-- скрещённые бивни в центре
	if len > 9 then
		for _, e in ipairs({ -1, 1 }) do
			Kit.noShadow(k.box(0.5, 4.5, 0.5, 0, height * 0.7, f - 0.3, C.plaster, Mat.Smooth, 0, 0, e * 35))
		end
	end
end

function Tusk.towerDecor(k, d, height, side, rng)
	Kit.noShadow(k.tube(d + 0.3, 0.8, 0, height * 0.45, 0, C.brass, Mat.Fabric))
	for i = 0, 2 do
		local s = k.sub(0, 0, 0, 0, i * 120 + 60, 0)
		tusk(s, 0, height * 0.82, -(d / 2), 3.2, 0.6, C.plaster, 0)
	end
end

function Tusk.gateDecor(k, gateW, height, gh, side, rng)
	-- два огромных бивня обрамляют проём, сверху череп кабана
	for _, e in ipairs({ -1, 1 }) do
		tusk(k, e * (gateW / 2 + 1.2), 1.0, -4.8, 9, 1.4, C.plaster, e * -18)
	end
	local y = gh + (height + 3 - gh) * 0.55
	skull(k, 0, y, -3.9, 3.2, nil)
	for _, e in ipairs({ -1, 1 }) do
		tusk(k, e * 0.9, y - 1.2, -5.0, 2.6, 0.5, C.plaster, e * 25)
	end
end

------------------------------------------------------------------
-- Чешуйчатые племена: ступенчатые пирамиды, золотые солнца, нефритовые змеиные головы
------------------------------------------------------------------
local Scaled = {}

local function sunDisk(k, x, y, z, s)
	Kit.noShadow(k.tube(1.6 * s, 0.3 * s, x, y, z, C.gold, Mat.Metal, 90, 0, 0))
	for i = 0, 7 do
		local r = k.sub(x, y, z, 0, 0, i * 45)
		Kit.noShadow(r.box(0.3 * s, 0.7 * s, 0.2 * s, 0, 1.1 * s, 0, C.gold, Mat.Metal))
	end
	Kit.noShadow(k.tube(0.8 * s, 0.34 * s, x, y, z - 0.03, C.steel, Mat.Metal, 90, 0, 0))
end

function Scaled.roof(k, x, y, z, d, h, side)
	local tiers = 5
	local th = h * 0.75 / tiers
	for i = 0, tiers - 1 do
		local w = d * (0.92 - i * 0.14)
		local col = (i % 2 == 0) and C.stoneLight or C.roof
		k.box(w, th, w, x, y + th * (i + 0.5), z, col, (i % 2 == 0) and Mat.Stone or Mat.RoofTiles)
		Kit.noShadow(k.box(w + 0.2, 0.25, w + 0.2, x, y + th * (i + 1) - 0.12, z, C.gold, Mat.Metal))
	end
	-- святилище на вершине и солнечный диск
	local top = y + th * tiers
	k.box(d * 0.26, 1.6, d * 0.26, x, top + 0.8, z, C.stoneLight, Mat.Stone)
	Kit.noShadow(k.box(d * 0.16, 1.0, 0.1, x, top + 0.7, z - d * 0.13 - 0.02, C.dark, Mat.Smooth))
	sunDisk(k, x, top + 2.6, z, 0.9)
	Kit.noShadow(k.box(0.3, 1.2, 0.3, x, top + 1.9, z, C.gold, Mat.Metal))
	-- лента цвета команды на нижнем ярусе
	Kit.noShadow(k.box(d * 0.93, 0.4, d * 0.93, x, y + th * 0.5, z, Kit.Team[side], Mat.Smooth))
end

function Scaled.merlon(k, w, x, y, z, color)
	k.box(w * 1.0, 1.4, 1.2, x, y + 0.7, z, color, Mat.Stone)
	k.box(w * 0.6, 1.0, 1.0, x, y + 1.9, z, color, Mat.Stone)
	Kit.noShadow(k.box(w * 0.6 + 0.1, 0.3, 1.1, x, y + 2.5, z, C.roof, Mat.RoofTiles))
end

function Scaled.merlonRing(k, x, y, z, radius, count, color)
	for i = 0, count - 1 do
		local s = k.sub(x, y, z, 0, i * 360 / count, 0)
		s.box(1.7, 1.4, 1.1, 0, 0.7, -radius, color, Mat.Stone)
		s.box(1.0, 1.0, 1.0, 0, 1.9, -radius, color, Mat.Stone)
		Kit.noShadow(s.box(1.1, 0.3, 1.1, 0, 2.5, -radius, C.roof, Mat.RoofTiles))
	end
end

function Scaled.flag(k, x, y, z, height, side, big)
	local s = big and 1.6 or 1
	k.tube(0.3 * s, height, x, y + height / 2, z, C.gold, Mat.Metal)
	-- вертикальное знамя из перьев
	for i = 0, 4 do
		local fy = y + height - 0.8 * s - i * 0.6 * s
		local col = (i % 2 == 0) and Kit.Team[side] or C.roof
		Kit.noShadow(k.box((1.6 - i * 0.12) * s, 0.55 * s, 0.1, x + 1.0 * s, fy, z, col, Mat.Fabric))
	end
	sunDisk(k, x, y + height + 0.6 * s, z, 0.5 * s)
end

function Scaled.wallDecor(k, len, height, wallT, side, rng)
	local f = -(wallT / 2 + 0.15)
	-- нефритовый пояс с золотыми глифами
	Kit.noShadow(k.box(len - 0.4, 1.3, 0.2, 0, height * 0.66, f, C.roof, Mat.RoofTiles))
	local n = math.max(2, math.floor(len / 3))
	for i = 1, n do
		local x = -len / 2 + (i - 0.5) * len / n
		Kit.noShadow(k.box(0.7, 0.7, 0.12, x, height * 0.66, f - 0.12, C.gold, Mat.Metal, 0, 0, 45))
	end
	-- змеиная голова в центре
	if len > 9 then
		local y = height * 0.38
		k.box(2.4, 1.8, 2.2, 0, y, f - 1.0, C.roof, Mat.RoofTiles)
		k.box(2.2, 0.6, 1.4, 0, y - 1.0, f - 1.4, C.roof, Mat.RoofTiles)
		for _, e in ipairs({ -1, 1 }) do
			Kit.noShadow(k.ball(0.5, e * 0.7, y + 0.5, f - 2.1, C.gold, Mat.Metal))
			Kit.noShadow(k.box(0.2, 0.5, 0.2, e * 0.6, y - 0.55, f - 2.0, C.white, Mat.Smooth))
		end
	end
end

function Scaled.towerDecor(k, d, height, side, rng)
	Kit.noShadow(k.tube(d + 0.5, 1.0, 0, height * 0.3, 0, C.roof, Mat.RoofTiles))
	Kit.noShadow(k.tube(d + 0.6, 0.3, 0, height * 0.3 + 0.6, 0, C.gold, Mat.Metal))
	Kit.noShadow(k.tube(d + 0.6, 0.3, 0, height * 0.3 - 0.6, 0, C.gold, Mat.Metal))
	local s = k.sub(0, 0, 0, 0, 0, 0)
	sunDisk(s, 0, height * 0.62, -(d / 2 + 0.2), 0.8)
end

function Scaled.gateDecor(k, gateW, height, gh, side, rng)
	-- проём — пасть змея: голова над воротами, клыки по краям
	local y = gh + (height + 3 - gh) * 0.55
	k.box(gateW + 1.5, 2.6, 2.0, 0, y, -4.1, C.roof, Mat.RoofTiles)
	Kit.noShadow(k.box(gateW + 1.7, 0.4, 2.1, 0, y + 1.3, -4.1, C.gold, Mat.Metal))
	for _, e in ipairs({ -1, 1 }) do
		Kit.noShadow(k.ball(1.0, e * (gateW / 2 - 0.5), y + 0.4, -5.15, C.gold, Mat.Metal))
		Kit.noShadow(k.box(0.6, 2.2, 0.6, e * (gateW / 2 - 0.9), gh - 0.9, -3.6, C.white, Mat.Smooth))
	end
	sunDisk(k, 0, y + 0.2, -5.15, 1.0)
end

RaceShapes.Deepforge = Deepforge
RaceShapes.Sylvan = Sylvan
RaceShapes.Bone = Bone
RaceShapes.Tusk = Tusk
RaceShapes.Scaled = Scaled

return RaceShapes
