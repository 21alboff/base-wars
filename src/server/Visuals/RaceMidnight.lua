-- ModuleScript "RaceMidnight" -> Visuals
-- Раса «Дети Полуночи» (хэллоуин): замок-лаборатория с громоотводами и колбами,
-- армия из сшитых громил, оборотней и банши, осадная машина — катушка с молниями.
--   RaceMidnight.shapes   — узлы для Kit.Shape (замок, голова сшитого, осадная катушка)
--   RaceMidnight.builders — целые модели классов, которые у этой расы не люди: оборотень и банши

local Kit = require(script.Parent.Kit)
local HDModels = require(script.Parent.HDModels)
local Units = require(script.Parent.Units)
local C, Mat = Kit.C, Kit.Mat

local RaceMidnight = {}

local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local PUMPKIN = rgb(236, 120, 30)
local VOLT = rgb(170, 120, 255) -- фиолетовые разряды

local function glow(part, color, range, brightness)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range
	light.Brightness = brightness or 1.2
	light.Parent = part
	return light
end

-- Тыква-светильник: лицо смотрит в -Z
local function jackLantern(k, x, y, z, s, lit)
	if HDModels.propAt(k, "JackLantern", x, y - 0.55 * s, z, 0, { 1.3, 1.4, 1.3 }, s) then
		if lit then
			glow(HDModels.lightPoint(k, x, y, z - 0.3 * s), rgb(255, 170, 70), 8 * s, 0.9)
		end
		return
	end
	for i = 0, 3 do
		local seg = k.sub(x, y, z, 0, i * 45, 0)
		Kit.noShadow(seg.ball(1.0 * s, 0, 0, 0, PUMPKIN, Mat.Smooth))
	end
	k.ball(1.1 * s, x, y, z, PUMPKIN, Mat.Smooth)
	Kit.noShadow(k.tube(0.2 * s, 0.4 * s, x, y + 0.6 * s, z, rgb(80, 110, 50), Mat.Wood))
	local face = rgb(255, 200, 80)
	for _, e in ipairs({ -1, 1 }) do
		Kit.noShadow(k.box(0.22 * s, 0.22 * s, 0.1 * s, x + e * 0.22 * s, y + 0.12 * s, z - 0.53 * s, face, Mat.Neon, 0, 0, 45))
	end
	local mouth = Kit.noShadow(k.box(0.6 * s, 0.14 * s, 0.1 * s, x, y - 0.2 * s, z - 0.52 * s, face, Mat.Neon))
	if lit then
		glow(mouth, rgb(255, 170, 70), 8 * s, 0.9)
	end
end

-- Молния-зигзаг из трёх отрезков в плоскости XY
local function bolt(k, x, y, z, s, color)
	Kit.noShadow(k.box(0.25 * s, 1.0 * s, 0.1, x + 0.15 * s, y + 0.6 * s, z, color, Mat.Neon, 0, 0, -25))
	Kit.noShadow(k.box(0.7 * s, 0.22 * s, 0.1, x, y + 0.1 * s, z, color, Mat.Neon))
	Kit.noShadow(k.box(0.25 * s, 1.0 * s, 0.1, x - 0.15 * s, y - 0.4 * s, z, color, Mat.Neon, 0, 0, -25))
end

------------------------------------------------------------------
-- Замок-лаборатория
------------------------------------------------------------------
local S = {}

-- Кривая островерхая крыша с громоотводом и катушкой
function S.roof(k, x, y, z, d, h, side)
	local base = C.roof
	local rows = math.max(10, math.ceil(h * 1.3 / 0.45))
	local hh = h * 1.3
	local step = hh / rows
	local lean = (math.floor(x * 3 + z * 5) % 2 == 0) and 1 or -1
	local topX, topY
	for i = 0, rows - 1 do
		local t = i / rows
		local dd = math.max(0.3, d * 0.95 * (1 - t) ^ 1.25 + d * 0.06 * math.exp(-t * 8))
		local off = lean * (t ^ 2.2) * d * 0.35 -- верхушка заваливается вбок
		local color = (i % 5 == 4) and base:Lerp(C.dark, 0.25) or base
		local part = k.tube(dd, step + 0.04, x + off, y + step * (i + 0.5), z, color, Mat.RoofTiles)
		if i > 0 then
			Kit.noShadow(part)
		end
		topX, topY = x + off, y + step * (i + 1)
	end
	Kit.noShadow(k.tube(d * 1.0, 0.4, x, y + 0.2, z, Kit.Team[side]:Lerp(C.dark, 0.3), Mat.Smooth))
	-- громоотвод с медными кольцами и светящимся шаром
	Kit.noShadow(k.tube(0.22, 3.4, topX, topY + 1.5, z, C.iron, Mat.Metal))
	for i = 0, 2 do
		Kit.noShadow(k.tube(0.9 - i * 0.2, 0.18, topX, topY + 0.6 + i * 0.7, z, C.steel, Mat.Metal))
	end
	local orb = Kit.noShadow(k.ball(0.8, topX, topY + 3.4, z, VOLT, Mat.Neon))
	glow(orb, VOLT, 14, 1.1)
	-- слуховое окно со светом
	Kit.noShadow(k.box(0.9, 1.2, 0.2, x, y + hh * 0.3, z - d * 0.32, C.glow, Mat.Neon))
end

function S.merlon(k, w, x, y, z, color)
	local tilt = ((math.floor(x * 10) % 3) - 1) * 6
	k.box(w * 0.9, 1.9, 1.0, x, y + 0.95, z, color, Mat.Stone, 0, 0, tilt)
	Kit.noShadow(k.box(0.16, 1.0, 0.16, x, y + 2.3, z, C.iron, Mat.Metal)) -- железный шип
end

function S.merlonRing(k, x, y, z, radius, count, color)
	for i = 0, count - 1 do
		local s = k.sub(x, y, z, 0, i * 360 / count, 0)
		s.box(1.5, 2.0, 1.0, 0, 1.0, -radius, color, Mat.Stone, 0, 0, ((i % 3) - 1) * 7)
		Kit.noShadow(s.box(0.14, 0.9, 0.14, 0, 2.4, -radius, C.iron, Mat.Metal))
	end
end

function S.flag(k, x, y, z, height, side, big)
	local s = big and 1.6 or 1
	k.tube(0.28 * s, height, x, y + height / 2, z, C.iron, Mat.Metal, 0, 0, 4)
	-- рваное знамя с молнией
	for i = 0, 3 do
		local l = (2.6 - (i % 2) * 0.7) * s
		Kit.noShadow(k.box(0.6 * s, l, 0.08, x + (0.5 + i * 0.62) * s, y + height - 0.4 * s - l / 2, z, Kit.Team[side], Mat.Fabric))
	end
	bolt(k, x + 1.4 * s, y + height - 1.4 * s, z - 0.08, 0.9 * s, C.glow)
	jackLantern(k, x, y + height + 0.6 * s, z, 0.7 * s, false)
end

function S.wallDecor(k, len, height, wallT, side, rng)
	local f = -(wallT / 2 + 0.2)
	-- колба с зелёным варевом на кронштейне и трубы
	if len > 9 and HDModels.propAt(k, "Vat", 0, height * 0.35 - 1.8, f - 1.0, 0, { 1.8, 3.8, 1.8 }) then
		glow(HDModels.lightPoint(k, 0, height * 0.35, f - 1.2), C.glow, 12, 0.9)
		Kit.noShadow(k.tube(0.3, len * 0.4, len * 0.2 + 0.8, height * 0.35 + 1.4, f - 0.5, C.steel, Mat.Metal, 0, 0, 90))
	elseif len > 9 then
		k.tube(1.8, 0.4, 0, height * 0.35 - 1.6, f - 1.0, C.iron, Mat.Metal)
		local vat = k.tube(1.5, 2.6, 0, height * 0.35, f - 1.0, C.glow, Mat.Neon)
		vat.Transparency = 0.25
		Kit.noShadow(k.tube(1.7, 0.3, 0, height * 0.35 + 1.4, f - 1.0, C.steel, Mat.Metal))
		glow(vat, C.glow, 12, 0.9)
		Kit.noShadow(k.tube(0.3, len * 0.4, len * 0.2 + 0.8, height * 0.35 + 1.4, f - 0.5, C.steel, Mat.Metal, 0, 0, 90))
	end
	-- тыквы у подножия и швы-скобы на кладке
	local n = math.max(1, math.floor(len / 8))
	for i = 1, n do
		local x = -len / 2 + (i - 0.5) * len / n
		jackLantern(k, x + 2, 0.55 + Kit.lift(k, x + 2, f - 1.2), f - 1.2, 1.0, i == 1) -- y — середина тыквы
		for j = 0, 3 do
			Kit.noShadow(k.box(0.12, 0.7, 0.1, x - 1 + j * 0.5, height * 0.6, f, C.iron, Mat.Metal))
		end
		Kit.noShadow(k.box(2.0, 0.12, 0.1, x - 0.25, height * 0.6, f - 0.02, C.iron, Mat.Metal))
	end
end

function S.towerDecor(k, d, height, side, rng)
	-- медная обмотка-катушка и светящиеся окна
	for i = 0, 3 do
		Kit.noShadow(k.tube(d + 0.5, 0.3, 0, height * 0.72 + i * 0.6, 0, C.steel, Mat.Metal))
	end
	for i = 0, 2 do
		local s = k.sub(0, 0, 0, 0, i * 120 + 20, 0)
		Kit.noShadow(s.box(1.0, 1.6, 0.12, 0, height * 0.45, -(d / 2 + 0.06), C.glow, Mat.Neon))
	end
end

function S.gateDecor(k, gateW, height, gh, side, rng)
	-- огромная тыква над воротами и знак молнии
	local y = gh + (height + 3 - gh) * 0.55
	jackLantern(k, 0, y + 0.3, -4.6, 3.2, true)
	for _, e in ipairs({ -1, 1 }) do
		bolt(k, e * (gateW / 2 - 0.3), gh - 3.5, -3.5, 2.0, VOLT)
	end
end

------------------------------------------------------------------
-- Сшитый громила (копейщики и ополчение): плоская голова, швы, болты в шее
------------------------------------------------------------------
function S.unitHead(k, dy, o)
	local skin = C.skin
	k.box(0.92, 0.95, 0.9, 0, 4.52 + dy, 0, skin, Mat.Smooth)
	Kit.noShadow(k.box(0.96, 0.2, 0.94, 0, 5.04 + dy, 0, C.hair, Mat.Fabric)) -- плоская чёлка
	Kit.noShadow(k.box(0.94, 0.14, 0.2, 0, 4.78 + dy, -0.42, skin:Lerp(C.dark, 0.25), Mat.Smooth)) -- надбровье
	for _, e in ipairs({ -1, 1 }) do
		Kit.noShadow(k.box(0.14, 0.1, 0.06, e * 0.2, 4.62 + dy, -0.46, C.glow, Mat.Neon))
		Kit.noShadow(k.tube(0.16, 0.36, e * 0.36, 4.0 + dy, 0, C.steel, Mat.Metal, 0, 0, 90)) -- болт в шее
	end
	-- шов через лоб
	Kit.noShadow(k.box(0.6, 0.05, 0.05, 0.05, 4.9 + dy, -0.46, C.dark, Mat.Smooth))
	for i = 0, 3 do
		Kit.noShadow(k.box(0.04, 0.16, 0.06, -0.18 + i * 0.15, 4.9 + dy, -0.47, C.dark, Mat.Smooth))
	end
	Kit.noShadow(k.box(0.4, 0.06, 0.06, 0, 4.3 + dy, -0.46, C.dark, Mat.Smooth)) -- рот
end

------------------------------------------------------------------
-- Осадная машина: катушка молний на телеге
------------------------------------------------------------------
function S.siegeMachine(k, team, teamLight, teamDark, rank)
	local metal = (rank >= 4) and C.gold or C.steel
	k.box(3.2, 0.6, 5.4, 0, 1.5, 0, C.woodDark, Mat.Planks)
	for _, e in ipairs({ -1, 1 }) do
		for _, z in ipairs({ -1.8, 1.8 }) do
			k.tube(2.1, 0.4, e * 1.75, 1.05, z, C.iron, Mat.Metal, 0, 0, 90)
			for i = 0, 2 do
				Kit.noShadow(k.box(0.3, 1.9, 0.16, e * 1.75, 1.05, z, C.iron, Mat.Metal, i * 60, 0, 0))
			end
		end
	end
	-- катушка: кольца медной обмотки, сверху шар с разрядом
	k.tube(1.8, 0.6, 0, 2.1, -0.6, C.iron, Mat.Metal)
	for i = 0, 8 do
		Kit.noShadow(k.tube(1.3 - i * 0.05, 0.28, 0, 2.6 + i * 0.42, -0.6, (i % 2 == 0) and metal or C.steelDark, Mat.Metal))
	end
	k.tube(0.5, 4.0, 0, 4.4, -0.6, C.iron, Mat.Metal)
	Kit.noShadow(k.tube(2.4, 0.4, 0, 6.4, -0.6, metal, Mat.Metal)) -- тороид
	local orb = k.ball(1.4, 0, 7.2, -0.6, VOLT, Mat.Neon)
	glow(orb, VOLT, 16, 1.4)
	for i = 0, 2 do
		local a = k.sub(0, 7.2, -0.6, 0, i * 120, 0)
		Kit.noShadow(a.box(0.14, 0.14, 1.8, 0, 0.3, -1.1, VOLT, Mat.Neon, -20 + i * 15, 0, 0)) -- разряды
	end
	-- генератор с рубильником, кабели, щит команды
	k.box(2.0, 1.8, 1.6, 0, 2.7, 1.7, C.iron, Mat.Metal)
	Kit.noShadow(k.box(1.4, 0.8, 0.1, 0, 2.9, 2.52, C.glow, Mat.Neon))
	Kit.noShadow(k.box(0.15, 1.0, 0.15, 0.7, 3.9, 1.7, C.steel, Mat.Metal, 0, 0, 30))
	Kit.noShadow(k.ball(0.35, 0.95, 4.35, 1.7, C.dark, Mat.Smooth))
	Kit.noShadow(k.box(0.2, 0.2, 2.0, -0.5, 2.3, 0.6, C.dark, Mat.Smooth))
	k.tube(1.4, 0.16, 1.7, 2.4, 0.4, team, Mat.Smooth, 0, 0, 90)
	bolt(k, 1.8, 2.3, 0.4, 0.6, C.glow)
	if rank >= 3 then
		jackLantern(k, -1.1, 2.3, -2.3, 0.8, true)
	end
end

------------------------------------------------------------------
-- Оборотень (всадники): сутулый волк-великан на задних лапах, без всадника
------------------------------------------------------------------
local function werewolf(k, team, teamLight, teamDark, rank)
	local fur = (rank >= 3) and rgb(150, 146, 140) or rgb(96, 76, 60)
	local furDark = fur:Lerp(C.dark, 0.35)
	local claw = (rank >= 4) and C.gold or rgb(230, 224, 210)
	-- ноги с вывернутым коленом
	for _, e in ipairs({ -1, 1 }) do
		local step = (e == 1) and -20 or 14
		local l = k.joint(e == 1 and "LegR" or "LegL", e * 0.75, 2.9, 0.4).sub(e * 0.75, 2.9, 0.4, step, 0, 0)
		l.box(0.9, 1.6, 1.2, 0, -0.6, 0, fur, Mat.Fabric)
		l.box(0.6, 1.4, 0.7, 0, -1.7, 0.6, furDark, Mat.Fabric, 35, 0, 0)
		Kit.noShadow(l.box(0.7, 0.3, 1.1, 0, -2.6, 0.2, furDark, Mat.Fabric))
		for c = -1, 1 do
			Kit.noShadow(l.box(0.12, 0.12, 0.35, c * 0.22, -2.7, -0.45, claw, Mat.Smooth))
		end
	end
	-- корпус, наклонённый вперёд
	local torso = k.sub(0, 3.0, 0, -32, 0, 0)
	torso.box(1.8, 1.4, 1.3, 0, 0.6, 0, fur, Mat.Fabric)
	torso.box(2.3, 1.5, 1.5, 0, 1.9, -0.05, fur, Mat.Fabric)
	Kit.noShadow(torso.box(1.4, 1.4, 0.3, 0, 1.4, -0.75, furDark:Lerp(C.white, 0.15), Mat.Fabric)) -- грудь
	-- обрывок куртки на спине: крупный знак команды, виден сверху и сзади
	Kit.noShadow(torso.box(1.9, 1.7, 0.14, 0, 1.75, 0.76, team, Mat.Fabric))
	Kit.noShadow(torso.box(0.8, 0.8, 0.16, 0, 1.8, 0.78, teamLight, Mat.Fabric, 0, 0, 45))
	Kit.noShadow(torso.box(2.36, 0.3, 1.56, 0, 2.5, -0.05, team, Mat.Fabric)) -- ремень через плечи
	for i = 0, 3 do
		Kit.noShadow(torso.box(0.5, 0.6, 0.5, 0, 2.6 - i * 0.6, 0.8, furDark, Mat.Fabric, 30, 0, 0)) -- шерсть на загривке
	end
	-- рваные штаны цвета команды
	k.box(1.9, 0.9, 1.4, 0, 2.9, 0.3, team, Mat.Fabric)
	for i = -1, 1 do
		Kit.noShadow(k.box(0.5, 0.5, 0.1, i * 0.6, 2.35, -0.42, team, Mat.Fabric, 0, 0, i * 10))
	end
	-- руки до колен с когтями
	for _, e in ipairs({ -1, 1 }) do
		local a = k.joint(e == 1 and "ArmR" or "ArmL", e * 1.35, 4.6, -0.9).sub(e * 1.35, 4.6, -0.9, -50 + e * 10, 0, e * 12)
		a.box(0.7, 1.5, 0.75, 0, -0.7, 0, fur, Mat.Fabric)
		a.box(0.6, 1.4, 0.6, 0, -2.0, -0.1, fur, Mat.Fabric, -20, 0, 0)
		Kit.noShadow(a.box(0.75, 0.5, 0.7, 0, -2.85, -0.2, furDark, Mat.Fabric))
		for c = -1, 1 do
			Kit.noShadow(a.box(0.12, 0.55, 0.12, c * 0.24, -3.25, -0.35, claw, Mat.Smooth, -25, 0, 0))
		end
	end
	-- голова волка с пастью
	local head = k.sub(0, 5.1, -1.7, 10, 0, 0)
	head.box(1.2, 1.1, 1.1, 0, 0, 0, fur, Mat.Fabric)
	head.box(0.7, 0.5, 1.0, 0, -0.15, -0.9, fur, Mat.Fabric) -- морда
	Kit.noShadow(head.box(0.62, 0.22, 0.9, 0, -0.52, -0.8, furDark, Mat.Fabric, 14, 0, 0)) -- челюсть
	Kit.noShadow(head.box(0.3, 0.22, 0.2, 0, 0.0, -1.42, C.dark, Mat.Smooth)) -- нос
	for _, e in ipairs({ -1, 1 }) do
		Kit.noShadow(head.box(0.3, 0.6, 0.2, e * 0.4, 0.75, 0.1, fur, Mat.Fabric, 0, 0, e * -15)) -- уши
		local eye = Kit.noShadow(head.box(0.2, 0.14, 0.06, e * 0.3, 0.2, -0.56, (rank >= 4) and C.glow or rgb(255, 210, 60), Mat.Neon))
		Kit.noShadow(head.box(0.08, 0.2, 0.08, e * 0.22, -0.38, -1.25, C.white, Mat.Smooth)) -- клыки
		if rank >= 4 and e == 1 then
			glow(eye, C.glow, 10)
		end
	end
	if rank >= 2 then
		Kit.noShadow(k.tube(1.5, 0.35, 0, 4.4, -1.25, C.leatherDark, Mat.Leather, -30, 0, 0)) -- ошейник с шипами
		for i = 0, 3 do
			local s = k.sub(0, 4.4, -1.25, -30, i * 90, 0)
			Kit.noShadow(s.box(0.14, 0.14, 0.4, 0, 0, -0.8, C.steel, Mat.Metal))
		end
	end
	if rank >= 3 then
		-- рваный плащ команды на плечах
		k.box(2.2, 2.6, 0.12, 0, 3.6, 1.15, teamDark, Mat.Fabric, 20, 0, 0)
		Kit.noShadow(k.box(0.6, 0.6, 0.14, 0, 4.3, 0.92, teamLight, Mat.Fabric, 20, 0, 45))
	end
	if rank >= 4 then
		for i = 0, 4 do
			Kit.noShadow(k.box(0.3, 0.2, 0.12, -0.8 + i * 0.4, 3.9 - math.abs(i - 2) * 0.15, -1.45, C.gold, Mat.Metal))
		end
	end
	-- хвост
	local tail = k.sub(0, 2.9, 0.9, 50, 0, 0)
	tail.box(0.5, 1.6, 0.5, 0, -0.7, 0, fur, Mat.Fabric)
	Kit.noShadow(tail.box(0.6, 0.8, 0.6, 0, -1.6, 0, furDark, Mat.Fabric))
end

------------------------------------------------------------------
-- Банши (стрелки): парящий призрак в рваном саване, бьёт криком издалека
------------------------------------------------------------------
local function banshee(k, team, teamLight, teamDark, rank)
	local shroud = rgb(200, 230, 220)
	local aura = (rank >= 4) and C.glow or rgb(150, 230, 210)
	-- саван расширяется книзу и не касается земли
	for i = 0, 7 do
		local t = i / 7
		local part = k.tube(1.9 - t * 0.9, 0.42, 0, 1.0 + i * 0.4, 0, shroud, Mat.Neon)
		part.Transparency = 0.35 + t * 0.1
		Kit.noShadow(part)
	end
	-- рваный подол
	for i = 0, 7 do
		local s = k.sub(0, 0, 0, 0, i * 45 + 20, 0)
		local p = Kit.noShadow(s.box(0.5, 0.9 + (i % 3) * 0.3, 0.12, 0, 0.6 - (i % 3) * 0.15, -0.85, shroud, Mat.Neon, -12, 0, 0))
		p.Transparency = 0.45
	end
	-- пояс цвета команды
	Kit.noShadow(k.tube(1.25, 0.25, 0, 3.0, 0, team, Mat.Fabric))
	-- руки, раскинутые вперёд
	for _, e in ipairs({ -1, 1 }) do
		local a = k.joint(e == 1 and "ArmR" or "ArmL", e * 0.7, 3.95, 0).sub(e * 0.7, 3.95, 0, -70, 0, e * 25)
		local sl = a.box(0.4, 1.4, 0.4, 0, -0.6, 0, shroud, Mat.Neon)
		sl.Transparency = 0.35
		Kit.noShadow(a.box(0.22, 0.6, 0.22, 0, -1.5, 0, C.skin, Mat.Smooth))
	end
	-- голова с длинными волосами и раскрытым в крике ртом
	k.ball(0.9, 0, 4.55, 0, C.skin, Mat.Smooth)
	local eyeColor = aura
	for _, e in ipairs({ -1, 1 }) do
		Kit.noShadow(k.box(0.14, 0.18, 0.06, e * 0.18, 4.65, -0.43, eyeColor, Mat.Neon))
	end
	Kit.noShadow(k.box(0.24, 0.34, 0.06, 0, 4.3, -0.42, C.dark, Mat.Smooth))
	local hair = Kit.noShadow(k.box(1.0, 2.2, 0.5, 0, 4.0, 0.3, rgb(230, 236, 240), Mat.Neon))
	hair.Transparency = 0.25
	Kit.noShadow(k.box(1.0, 0.3, 0.95, 0, 5.0, 0.05, rgb(230, 236, 240), Mat.Fabric))
	-- волна крика перед лицом
	for i = 1, 2 do
		local ring = Kit.noShadow(k.tube(0.6 + i * 0.4, 0.08, 0, 4.35, -0.6 - i * 0.45, aura, Mat.Neon, 90, 0, 0))
		ring.Transparency = 0.3 + i * 0.15
	end
	local core = Kit.noShadow(k.ball(0.5, 0, 3.4, 0, aura, Mat.Neon))
	core.Transparency = 0.5
	glow(core, aura, (rank >= 3) and 12 or 8, (rank >= 4) and 1.6 or 1.0)
	if rank >= 2 then
		Kit.noShadow(k.tube(1.1, 0.12, 0, 4.95, 0, C.iron, Mat.Metal)) -- венец
	end
	if rank >= 3 then
		for i = 0, 4 do
			local s = k.sub(0, 4.95, 0, 0, i * 72, 0)
			Kit.noShadow(s.box(0.1, 0.5, 0.1, 0, 0.25, -0.5, C.iron, Mat.Metal))
		end
		local veil = k.box(1.2, 2.0, 0.1, 0, 3.8, 0.6, teamDark, Mat.Fabric, 8, 0, 0)
		veil.Transparency = 0.3
	end
end

------------------------------------------------------------------
-- Сшитый громила (копейщики): широкие плечи, одна рука чужая и огромная, тесак, щит из двери склепа.
-- Ополченец — горбатый помощник доктора с фонарём.
------------------------------------------------------------------
local function brute(k, team, teamLight, teamDark, rank, militia)
	local rag = rgb(70, 62, 66)
	if militia then
		local arms = Units.body(k, { tunic = rgb(96, 86, 74), trousers = rgb(60, 52, 48), armR = 55, armL = 20 })
		k.ball(1.2, 0.25, 3.9, 0.45, rgb(96, 86, 74), Mat.Fabric) -- горб
		Kit.noShadow(k.box(1.2, 1.6, 0.1, 0, 2.7, -0.46, rgb(200, 196, 180), Mat.Fabric)) -- фартук в пятнах
		Kit.noShadow(k.box(0.4, 0.3, 0.06, 0.2, 2.6, -0.52, C.glow, Mat.Neon))
		Kit.noShadow(k.box(0.5, 0.16, 0.9, 0, 5.1, 0, team, Mat.Fabric)) -- повязка цвета команды
		local l = arms.R.sub(1.1, 2.5, -1.0, 0, 0, 0)
		Kit.noShadow(l.box(0.08, 0.6, 0.08, 0, 0.6, 0, C.iron, Mat.Metal))
		local lamp = Kit.noShadow(l.box(0.5, 0.6, 0.5, 0, 0, 0, C.glow, Mat.Neon))
		glow(lamp, C.glow, 8, 0.9)
		Kit.noShadow(l.box(0.6, 0.1, 0.6, 0, 0.35, 0, C.iron, Mat.Metal))
		return
	end
	local arms = Units.body(k, { tunic = rag, trousers = rgb(52, 46, 52), sleeve = C.skin, armR = 62, armL = 18 })
	-- плечи и грудь шире обычного, рваная безрукавка, пояс цвета команды
	k.box(2.5, 0.7, 1.05, 0, 3.75, 0, rag, Mat.Fabric)
	k.box(1.75, 1.0, 0.95, 0, 3.2, 0, rag, Mat.Fabric)
	k.box(1.6, 0.4, 0.9, 0, 2.25, 0, team, Mat.Fabric)
	Kit.noShadow(k.box(0.5, 0.9, 0.1, 0.45, 1.75, -0.46, team, Mat.Fabric))
	for i = 0, 3 do -- рваный подол
		Kit.noShadow(k.box(0.3, 0.3 + (i % 2) * 0.25, 0.08, -0.6 + i * 0.4, 2.0, 0.46, rag, Mat.Fabric))
	end
	-- шов через грудь со скобами
	Kit.noShadow(k.box(0.06, 1.3, 0.06, -0.2, 3.3, -0.5, C.dark, Mat.Smooth, 0, 0, 20))
	for i = 0, 4 do
		Kit.noShadow(k.box(0.3, 0.06, 0.08, -0.42 + i * 0.1, 2.8 + i * 0.26, -0.51, C.steel, Mat.Metal, 0, 0, 20))
	end
	-- чужая правая рука: другого цвета, вдвое толще, с железным обручем
	local other = C.skin:Lerp(rgb(96, 120, 150), 0.55)
	local a = arms.R.sub(1.25, 3.8, 0, 62, 0, 4)
	a.box(0.75, 1.1, 0.8, 0, -0.5, 0, other, Mat.Smooth)
	a.box(0.85, 1.1, 0.9, 0, -1.5, 0, other, Mat.Smooth)
	Kit.noShadow(a.box(0.8, 0.14, 0.84, 0, -0.02, 0, C.dark, Mat.Smooth))
	Kit.noShadow(a.box(0.92, 0.22, 0.96, 0, -1.0, 0, C.iron, Mat.Metal))
	a.ball(0.8, 0, -2.2, 0, other, Mat.Smooth)
	-- тесак в большой руке: с рангом длиннее, на IV ранге по лезвию бегут искры
	local len = 2.0 + rank * 0.35
	local w = a.sub(0, -2.2, 0, -70, 0, 0)
	w.box(0.2, 1.0, 0.2, 0, 0.2, 0, C.woodDark, Mat.Wood)
	w.box(0.14, len, 0.9, 0, 0.7 + len / 2, 0.2, C.iron, Mat.Metal)
	Kit.noShadow(w.box(0.16, len, 0.16, 0, 0.7 + len / 2, -0.25, C.cloth, Mat.Metal)) -- заточенная кромка
	Kit.noShadow(w.box(0.18, 0.4, 0.5, 0, 0.7 + len, 0.4, C.iron, Mat.Metal, 30, 0, 0))
	if rank >= 4 then
		local edge = Kit.noShadow(w.box(0.2, len * 0.9, 0.08, 0, 0.7 + len / 2, -0.36, C.glow, Mat.Neon))
		glow(edge, C.glow, 8, 1.2)
	end
	-- щит: дверь склепа с решёткой и полосой цвета команды
	local sh = arms.L.sub(-1.3, 2.9, -0.55, 0, 12, 0)
	local sw, shh = 1.3 + rank * 0.12, 1.9 + rank * 0.2
	sh.box(sw, shh, 0.2, 0, 0, 0, C.woodDark, Mat.Planks)
	Kit.noShadow(sh.box(sw + 0.1, 0.2, 0.26, 0, shh / 2 - 0.2, 0, C.iron, Mat.Metal))
	Kit.noShadow(sh.box(sw + 0.1, 0.2, 0.26, 0, -shh / 2 + 0.2, 0, C.iron, Mat.Metal))
	Kit.noShadow(sh.box(sw * 0.8, 0.36, 0.24, 0, 0, -0.02, team, Mat.Fabric))
	for i = -1, 1 do
		Kit.noShadow(sh.box(0.08, 0.5, 0.26, i * 0.22, shh / 4 + 0.1, -0.02, C.iron, Mat.Metal))
	end
	if rank >= 3 then
		Kit.noShadow(sh.box(0.5, 0.5, 0.26, 0, -shh / 4, -0.04, teamLight, Mat.Smooth, 0, 0, 45))
	end
	-- ранец-аккумулятор: с II ранга, колб и проводов больше с рангом
	if rank >= 2 then
		k.box(1.2, 1.3, 0.5, 0, 3.2, 0.7, C.iron, Mat.Metal)
		for i = 1, math.min(rank - 1, 3) do
			local x = (i - (math.min(rank - 1, 3) + 1) / 2) * 0.42
			local v = Kit.noShadow(k.tube(0.3, 0.9, x, 4.2, 0.7, C.glow, Mat.Neon))
			v.Transparency = 0.15
			Kit.noShadow(k.tube(0.36, 0.1, x, 4.7, 0.7, C.steel, Mat.Metal))
		end
		Kit.noShadow(k.box(0.1, 0.1, 0.8, 0.4, 4.0, 0.25, C.steel, Mat.Metal, 25, 0, 0)) -- провод к шее
	end
	if rank >= 3 then
		-- железный наплечник с шипами на «своём» плече
		k.box(0.9, 0.4, 1.0, -1.1, 4.0, 0, C.iron, Mat.Metal)
		for i = -1, 1 do
			Kit.noShadow(k.box(0.14, 0.4, 0.14, -1.1, 4.35, i * 0.3, C.steel, Mat.Metal))
		end
	end
end

-- «Аура» старших рангов: зелёные разряды вокруг, на IV ранге светящийся круг и молнии у ног
function S.aura(k, class, rank)
	if rank < 3 or class == "Siege" then
		return
	end
	local dy = (class == "Cavalry") and 0.6 or 0
	local r = (class == "Cavalry") and 2.2 or 1.5
	for i = 0, 3 do
		local s = k.sub(0, 0, 0, 0, i * 90 + 30, 0)
		local arc = Kit.noShadow(s.box(0.07, 1.1, 0.07, 0, 3.2 + dy + (i % 2) * 0.9, -r, C.glow, Mat.Neon, 0, 0, 25))
		arc.Transparency = 0.2
		Kit.noShadow(s.box(0.07, 0.7, 0.07, 0.3, 2.5 + dy + (i % 2) * 0.9, -r, C.glow, Mat.Neon, 0, 0, -35)).Transparency = 0.2
	end
	if rank >= 4 then
		local ring = Kit.noShadow(k.tube(r * 2 + 0.6, 0.1, 0, 0.2, 0, C.glow, Mat.Neon))
		ring.Transparency = 0.35
		glow(ring, C.glow, 10, 1.1)
		for i = 0, 5 do
			local s = k.sub(0, 0, 0, 0, i * 60, 0)
			Kit.noShadow(s.box(0.1, 0.1, 0.9, 0, 0.22, -(r + 0.6), C.glow, Mat.Neon, 0, 20, 0))
		end
	end
end

RaceMidnight.shapes = S
RaceMidnight.builders = { Spear = brute, Cavalry = werewolf, Archer = banshee }

return RaceMidnight
