-- ModuleScript "SkillShow" -> StarterPlayerScripts.Client
-- Постановка каждой способности и каждого удара: что вспыхивает, что летит, что остаётся (рисует StrikeFx).
-- Просьба ilias по ролику 22.12. Общий приём: замах — вспышка — купол или серп — осколки и ленты — затухание.
-- У каждого класса своя палитра: у мага голубое с розовым, у Лиходея зелёное с золотом, у Повелителя мёртвых
-- лиловое с могильной зеленью. Только картинка: урон, зоны и время считает сервер.
--
-- Show.play("mage.W.A", c). c: cf — рамка героя (взгляд по горизонтали), center — точка на земле, r — радиус зоны,
-- from, to — концы луча или рывка, dur — сколько длится, follow() — где герой или цель сейчас, alive() — жив ли эффект.
-- Show.strike(класс, удар, cf): удар 1, 2, 3 серии.

local Fx = require(script.Parent:WaitForChild("StrikeFx"))

local rgb = Color3.fromRGB
local Show = {}

-- leaf и leaves — чем рассыпается эффект (второй ролик 22.12): у мага и Повелителя лепестки, у Лиходея листья
local PAL = {
	mage = { core = rgb(205, 250, 255), main = rgb(110, 150, 255), edge = rgb(235, 120, 255), accent = rgb(120, 240, 255), dark = rgb(28, 20, 84), dome = rgb(120, 225, 255),
		leaf = "petal", leaves = { rgb(120, 240, 255), rgb(235, 130, 255), rgb(140, 165, 255) } },
	rogue = { core = rgb(230, 255, 215), main = rgb(70, 225, 105), edge = rgb(170, 255, 90), accent = rgb(255, 196, 70), dark = rgb(8, 48, 30), dome = rgb(140, 255, 150),
		leaf = "leaf", leaves = { rgb(80, 225, 110), rgb(190, 255, 100), rgb(255, 200, 75) } },
	necro = { core = rgb(255, 225, 255), main = rgb(178, 80, 235), edge = rgb(130, 255, 150), accent = rgb(255, 80, 130), dark = rgb(42, 10, 58), dome = rgb(200, 120, 255),
		leaf = "petal", leaves = { rgb(185, 90, 240), rgb(130, 255, 150), rgb(110, 60, 150) } },
}
Show.PAL = PAL
local STONE = rgb(104, 98, 104)
local BONE = rgb(226, 218, 196)
local UP = Vector3.yAxis

local function up(p, y)
	return p + Vector3.new(0, y, 0)
end

local function around(center, a, r, y)
	return center + Vector3.new(math.cos(a) * r, y or 0, math.sin(a) * r)
end

------------------------------------------------------------------
-- Общие приёмы
------------------------------------------------------------------
-- Вихрь вокруг героя: три рисованных серпа друг за другом на разной высоте и золотая нить
local function whirl(cf, r, y, pal, delay, thick)
	delay, thick = delay or 0, thick or 1
	for i = 0, 2 do
		local a = 150 - i * 120
		Fx.slash({ cf = cf, r = r * (0.72 - i * 0.05), r1 = r * (1.02 - i * 0.06), y = y + i * 0.45, from = a, to = a - 150, tilt = 7 - i * 7, width = (2.3 - i * 0.3) * thick, color = i == 1 and pal.edge or pal.slash, core = pal.core,
			dust = pal.dust, colors = i == 0 and pal.chips or false, chip = 0.4 * thick, life = 0.56, delay = delay + i * 0.05, spots = 4 })
	end
	Fx.arc({ cf = cf, r = r * 0.95, r1 = r * 1.25, y = y - 0.2, from = -60, to = -250, tilt = -5, width = 0.5 * thick, color = pal.accent, life = 0.7, delay = delay + 0.08, spin = -50 })
end

-- Большой разрез от a до b: прямой рисованный мазок, золотая нить рядом
local function cleave(a, b, width, pal, delay, life)
	delay, life = delay or 0, life or 0.6
	local side = (b - a):Cross(UP)
	side = side.Magnitude > 0.1 and side.Unit or Vector3.xAxis
	Fx.slash({ a = a, b = b, width = width * 1.5, color = pal.slash, core = pal.core, dust = pal.dust, colors = pal.chips, chip = 0.4, life = life, delay = delay })
	Fx.blade({ a = a:Lerp(b, 0.2) - side * width * 0.6, b = a:Lerp(b, 1.05) - side * width * 0.5, width = width * 0.28, color = pal.accent, thin = true, life = life * 0.9, delay = delay + 0.06 })
end

local function flash(pos, pal, r, delay)
	Fx.ball({ center = pos, r = r * 0.3, r1 = r, color = pal.core, life = 0.3, delay = delay, alpha = 0.55 })
end

-- Столб света из земли: внизу шире, вверху жало
local function column(pos, h, width, color, delay, life)
	Fx.blade({ a = up(pos, -h * 0.3), b = up(pos, h), width = width * 0.8, color = color, life = life or 0.6, delay = delay, draw = 0.25 })
end

-- Удар о землю: кольцо, обломки, трещины из света
local function impact(center, r, pal, delay)
	delay = delay or 0
	Fx.ring({ center = center, r = r * 0.2, r1 = r, width = 0.7, color = pal.main, life = 0.55, delay = delay })
	Fx.debris({ center = center, r = r * 0.7, count = 8, color = STONE, delay = delay })
	local turn = Fx.rand(0, 6)
	for i = 1, Fx.n(5) do
		local a = turn + i * 1.26 + Fx.rand(-0.3, 0.3)
		Fx.blade({ a = up(Fx.ground(around(center, a, 0.4)), 0.35), b = up(Fx.ground(around(center, a, r * Fx.rand(0.7, 1.05))), 0.35), width = 0.7, color = pal.edge, life = 0.8, delay = delay, thin = true })
	end
end

-- Рассыпание: лепестки или листья цвета класса разлетаются и опадают
local function scatter(center, r, count, pal, delay, speed)
	Fx.after(delay or 0, function()
		Fx.leaves({ center = up(center, 0.8), pal = pal, count = count, spread = r * 0.6, high = 1.5, speed = speed or 13, rise = -3 })
	end)
end

-- Взрыв с куполом — главный приём ролика
local function burst(center, r, pal, delay, life)
	delay, life = delay or 0, life or 1
	Fx.dome({ center = center, r = r, pal = pal, delay = delay, life = life })
	scatter(center, r, 16, pal, delay + life * 0.8)
	Fx.fountain({ center = up(center, 0.4), r = r * 1.25, count = 9, width = 0.75, colors = { pal.accent, pal.edge, pal.main }, life = 0.85, delay = delay + 0.04 })
	Fx.debris({ center = center, r = r * 0.9, count = 9, color = STONE, delay = delay })
	Fx.debris({ center = center, r = r, count = 6, color = pal.accent, material = Enum.Material.Neon, long = true, delay = delay, up = 1.2 })
	Fx.ring({ center = center, r = r * 0.4, r1 = r * 1.3, width = 0.9, color = pal.main, core = pal.core, life = 0.6, delay = delay })
	Fx.ring({ center = center, r = r * 0.9, r1 = r * 1.05, width = 0.45, color = pal.edge, life = life, delay = delay + 0.08 })
	Fx.after(delay, function()
		Fx.light(up(center, 3), pal.main, math.min(40, r * 3.2), life)
		Fx.sparks(up(center, 1.5), pal.accent, 18, r * 2.6)
	end)
end

------------------------------------------------------------------
-- Способности
------------------------------------------------------------------
local cast = {}

-- МАГ. Скачок: герой рассыпается светом, за ним тянутся две ленты, на месте приземления купол
cast["mage.Q.A"] = function(c)
	local p = PAL.mage
	if c.from then
		local a, b = up(c.from, 0.5), up(c.center, 2.5)
		local d = b - a
		local side = d:Cross(UP)
		side = side.Magnitude > 0.1 and side.Unit or Vector3.xAxis
		column(up(c.from, -3), 9, 1.6, p.accent, 0, 0.5)
		Fx.sparks(c.from, p.edge, 12, 10)
		for i = -1, 1, 2 do
			Fx.ribbon({ p0 = a, p1 = a + d * 0.3 + side * (4 * i) + UP * 5, p2 = a + d * 0.7 + side * (3 * i) + UP * 5, p3 = b, width = 0.8, color = i > 0 and p.accent or p.edge, life = 0.5, draw = 0.45 })
		end
	end
	burst(c.center, c.r * 0.8, p, 0.18, 0.7)
end

-- Магический щит: кокон из трёх орбит и плёнка вокруг героя, в конце осколки
cast["mage.Q.B"] = function(c)
	local p = PAL.mage
	local at = function()
		return CFrame.new(c.follow())
	end
	local ground = Fx.ground(c.follow())
	Fx.ring({ center = ground, r1 = 7, width = 0.8, color = p.accent, life = 0.5 })
	column(ground, 11, 2.2, p.accent, 0, 0.5)
	Fx.fountain({ center = ground, r = 4.5, count = 6, high = 1.6, colors = { p.accent, p.edge }, life = 0.6 })
	Fx.solid({ shape = Enum.PartType.Ball, material = Enum.Material.ForceField, color = p.main, life = c.dur, alive = c.alive, step = function(k, t)
		local s = 8 * Fx.out(t / 0.25) * (1 + 0.02 * math.sin(t * 5))
		return at(), Vector3.one * math.max(0.1, s), k > 0.9 and 0.1 + (k - 0.9) * 9 or 0.1
	end })
	Fx.swirl({ at = function()
		local pos = c.follow()
		return CFrame.new(pos.X, pos.Y - 2.6, pos.Z)
	end, r = 4.6, color = p.accent, life = c.dur, speed = 120, alpha = 0.7, alive = c.alive })
	-- лепестки бегут по плёнке щита
	for i = 0, math.floor(c.dur / 0.45) - 1 do
		Fx.after(0.15 + i * 0.45, function()
			if not c.alive or c.alive() then
				local a, h = Fx.rand(0, 6.28), Fx.rand(-0.3, 0.9)
				local side = math.sqrt(1 - h * h) * 4
				Fx.leaves({ center = c.follow() + Vector3.new(math.cos(a) * side, h * 4, math.sin(a) * side), pal = p, count = 4, points = 1, speed = 2, rise = -1, size = 0.55, spread = 1 })
			end
		end)
	end
	for i = 0, 1 do
		Fx.arc({ at = at, r = 4.1, from = 0, to = 230, tilt = i * 60 + 20, pitch = i * 25, spin = (i % 2 == 0 and 1 or -1) * 200 * c.dur, width = 0.42,
			color = i == 1 and p.edge or p.accent, life = c.dur, hold = true, thin = i > 0, alive = c.alive })
	end
	Fx.after(math.max(0, c.dur - 0.05), function()
		if not c.alive or c.alive() then
			Fx.debris({ center = c.follow(), r = 4, count = 8, color = p.accent, material = Enum.Material.Neon, long = true, up = 0.7 })
			scatter(c.follow(), 4, 16, p, 0, 9)
		end
	end)
end

-- Искажение реальности: ленты из посоха ныряют в точку, и там раздувается купол — первая сцена ролика
cast["mage.W.A"] = function(c)
	local p = PAL.mage
	if c.from then
		local a, b = up(c.from, 2.5), up(c.center, 1)
		local d = b - a
		local side = d:Cross(UP)
		side = side.Magnitude > 0.1 and side.Unit or Vector3.xAxis
		for i = 1, 3 do
			local s = (i - 2) * 5
			Fx.ribbon({ p0 = a, p1 = a + d * 0.2 + side * s + UP * 8, p2 = a + d * 0.75 + side * s + UP * 7, p3 = b, width = 0.6, color = i == 2 and p.edge or p.accent, life = 0.32, draw = 0.5 })
		end
	end
	-- смерч стоит, пока враги замедлены, под ним крутится светящееся кольцо
	Fx.swirl({ cf = Fx.plane(c.center, c.r * 1.05), r = c.r * 1.05, color = p.accent, life = 1.9, delay = 0.12, speed = -240, alpha = 0.95 })
	flash(up(c.center, 1), p, c.r * 0.6, 0.12)
	column(c.center, c.r * 2, 2.4, p.accent, 0.14, 0.7)
	Fx.fountain({ center = up(c.center, 0.4), r = c.r, count = 7, width = 0.7, colors = { p.accent, p.edge, p.main }, life = 0.8, delay = 0.14 })
	Fx.vortex({ center = c.center, r = c.r * 0.72, r0 = c.r * 0.24, h = 9, life = 1.75, delay = 0.14, pal = p, bands = 9, width = 1.9, alpha = 0.8 })
	Fx.after(0.14, function()
		Fx.light(up(c.center, 3), p.main, c.r * 3, 0.7)
	end)
	scatter(up(c.center, 3), c.r * 0.7, 26, p, 1.75)
end

-- Астральная стрела: у посоха раскрывается цветок, из него луч на всю длину, вокруг спираль, на конце взрыв.
-- Потом луч рвётся, а цветок облетает лепестками
cast["mage.W.B"] = function(c)
	local p = PAL.mage
	local a, b = c.from, c.to
	local d = b - a
	if d.Magnitude < 1 then
		return
	end
	local cf = CFrame.lookAt(a, b)
	Fx.blade({ a = a, b = b, width = 4, color = p.main, core = p.core, life = 0.95, draw = 0.1, tail = 0.6 })
	-- края удара: луч задевает моба телом, поэтому бьёт шире, чем светится
	for i = -1, 1, 2 do
		local side = cf.RightVector * (3.2 * i)
		Fx.blade({ a = a + d.Unit * 2 + side * 0.5, b = b + side, width = 0.5, color = p.edge, life = 0.8, delay = 0.03, draw = 0.12, tail = 0.6, thin = true })
	end
	Fx.blade({ a = a:Lerp(b, 0.04), b = a:Lerp(b, 0.96), width = 1.7, color = p.accent, core = p.core, life = 0.9, draw = 0.12, tail = 0.6, thin = true })
	Fx.flower({ cf = cf * CFrame.new(0, 0, -2.4), r = 3, life = 0.95, pal = p })
	Fx.blade({ a = a + cf.RightVector * 1.1, b = b + cf.RightVector * 0.6, width = 0.7, color = p.dark, dark = true, life = 0.8, delay = 0.05 })
	Fx.helix({ a = a, b = b, r = 1, r1 = 2, turns = math.clamp(d.Magnitude / 14, 1, 3), width = 0.55, color = p.edge, life = 0.75, draw = 0.35 })
	Fx.helix({ a = a, b = b, r = 1, r1 = 2, turns = math.clamp(d.Magnitude / 14, 1, 3), phase = math.pi, width = 0.4, color = p.accent, life = 0.75, draw = 0.35, thin = true })
	for i = 1, 2 do
		local at = cf * CFrame.new(0, 0, -2 - d.Magnitude * i * 0.3) * CFrame.Angles(math.rad(90), 0, 0)
		Fx.arc({ cf = at, r = 0.8, r1 = 3.6 - i * 0.6, from = 0, to = 350, width = 0.5, color = p.main, life = 0.55, delay = i * 0.06, draw = 0.15, tail = 0.7 })
	end
	flash(a + d.Unit * 2, p, 2.4)
	flash(b, p, 3.4, 0.08)
	Fx.fountain({ center = b, r = 5, count = 7, colors = { p.accent, p.edge }, life = 0.6, delay = 0.08 })
	Fx.after(0.08, function()
		Fx.light(b, p.main, 24, 0.5)
		Fx.sparks(b, p.accent, 14, 20)
	end)
	scatter(b, 3, 16, p, 0.1)
	for i = 1, 3 do
		scatter(a:Lerp(b, i * 0.25), 1, 5, p, 0.55 + i * 0.05, 5)
	end
end

-- Мистическое затмение: над героем чёрное солнце с короной, вокруг три шара со шлейфами
cast["mage.W.C"] = function(c)
	local p = PAL.mage
	local at = function()
		return CFrame.new(c.follow())
	end
	local center = Fx.ground(c.follow())
	Fx.ring({ center = center, r = 2, r1 = c.r, width = 1.1, color = p.main, life = 0.8 })
	Fx.ring({ center = center, r = 1, r1 = 9, width = 0.6, color = p.edge, life = 0.7, delay = 0.1 })
	whirl(CFrame.new(c.follow()), 6, -1.5, p)
	column(center, 14, 2.2, p.edge, 0, 0.7)
	Fx.after(0, function()
		Fx.light(up(center, 5), p.main, 34, 0.8)
	end)
	local function sun(t)
		return at() * CFrame.new(0, 8.5 * Fx.out(t / 0.35) + 0.2 * math.sin(t * 2), 0)
	end
	Fx.solid({ shape = Enum.PartType.Ball, material = Enum.Material.SmoothPlastic, color = rgb(8, 4, 20), life = c.dur, alive = c.alive, step = function(k, t)
		return sun(t), Vector3.one * (3.4 * Fx.out(t / 0.3) * math.min(1, (1 - k) * 12)), 0
	end })
	Fx.solid({ shape = Enum.PartType.Ball, material = Enum.Material.ForceField, color = p.edge, life = c.dur, alive = c.alive, step = function(k, t)
		return sun(t), Vector3.one * (4.6 * Fx.out(t / 0.3) * math.min(1, (1 - k) * 12) * (1 + 0.04 * math.sin(t * 6))), 0
	end })
	local start = os.clock()
	for i = 0, 1 do
		Fx.arc({ at = function()
			return sun(os.clock() - start)
		end, r = 2.4 + i * 0.7, from = 0, to = 250, tilt = 70 + i * 40, pitch = 20 - i * 50, spin = (i == 0 and 160 or -110) * c.dur, width = 0.4, color = i == 0 and p.accent or p.edge, life = c.dur, hold = true, thin = i == 1, alive = c.alive })
	end
	for i = 0, (c.orbs or 3) - 1 do
		local phase = i / (c.orbs or 3) * 360
		local turn = 150 -- градусов в секунду
		Fx.solid({ shape = Enum.PartType.Ball, color = i % 2 == 0 and p.accent or p.edge, life = c.dur, alive = c.alive, step = function(k, t)
			local a = math.rad(phase + turn * t)
			return at() * CFrame.new(-math.sin(a) * 4.5, 3.4, -math.cos(a) * 4.5), Vector3.one * (1.1 * Fx.out(t / 0.3) * math.min(1, (1 - k) * 12)), 0
		end })
		Fx.arc({ at = at, r = 4.5, y = 3.4, from = phase - 75, to = phase + 25, spin = turn * c.dur, width = 0.6, color = i % 2 == 0 and p.accent or p.edge, life = c.dur, hold = true, thin = true, alive = c.alive })
	end
end

-- Выстрел шара затмения: лента по дуге и вспышка на цели
cast["mage.W.C.shot"] = function(c)
	local p = PAL.mage
	local d = c.to - c.from
	local side = d:Cross(UP)
	side = (side.Magnitude > 0.1 and side.Unit or Vector3.xAxis) * Fx.rand(-4, 4)
	Fx.ribbon({ p0 = up(c.from, 1), p1 = c.from + d * 0.2 + side + UP * 5, p2 = c.from + d * 0.7 + side + UP * 3, p3 = c.to, width = 0.8, color = p.accent, life = 0.45, draw = 0.4 })
	flash(c.to, p, 2, 0.12)
	Fx.fountain({ center = c.to, r = 2.6, count = 5, width = 0.35, colors = { p.edge, p.accent }, life = 0.45, delay = 0.12, thin = true })
end

-- Призыв копий: из мага вырываются три ленты, каждая ложится туда, где встанет копия, и там бьёт столб света.
-- c.places — места копий { вправо, назад } (Config.HeroClasses.mage.R.A.places)
cast["mage.R.A"] = function(c)
	local p = PAL.mage
	local center = Fx.ground(c.follow())
	flash(c.follow(), p, 5)
	column(center, 16, 2.6, p.accent, 0, 0.7)
	Fx.ring({ center = center, r = 1, r1 = 12, width = 1, color = p.main, life = 0.7 })
	Fx.ring({ center = center, r = 1, r1 = 8, width = 0.5, color = p.edge, life = 0.6, delay = 0.08 })
	Fx.swirl({ cf = Fx.plane(center, 9), r = 9, color = p.accent, life = 1.1, speed = 200, alpha = 0.8 })
	Fx.after(0, function()
		Fx.light(up(center, 4), p.main, 34, 0.9)
	end)
	for i, place in ipairs(c.places or {}) do
		local a = c.cf.Position
		local b = (c.cf * CFrame.new(place[1], 0, place[2])).Position
		local mid = a:Lerp(b, 0.5) + UP * 5
		local color = i % 2 == 0 and p.edge or p.accent
		Fx.ribbon({ p0 = a, p1 = a:Lerp(mid, 0.7), p2 = b:Lerp(mid, 0.7), p3 = b, width = 0.9, color = color, life = 0.6, draw = 0.5 })
		local foot = Fx.ground(b)
		column(foot, 11, 1.8, color, 0.18, 0.6)
		Fx.ring({ center = foot, r = 0.5, r1 = 3.6, width = 0.6, color = color, life = 0.5, delay = 0.2 })
		scatter(up(foot, 1.5), 2, 7, p, 0.25, 8)
	end
end

-- Копия уходит: тело тает, на его месте сноп лепестков. c.center — где она стояла
cast["mage.R.A.end"] = function(c)
	local p = PAL.mage
	flash(up(c.center, 1), p, 2.6)
	Fx.fountain({ center = c.center, r = 3, count = 5, width = 0.4, colors = { p.accent, p.edge }, life = 0.5, thin = true })
	scatter(c.center, 2, 12, p, 0, 9)
end

-- Арумагус: герой сжался, вспышка, и на его месте висит сгусток энергии. c.energy() 0..1 — накопленный запас: с ним
-- сгусток крупнее и искрит чаще. Живёт, пока c.alive()
cast["mage.R.B"] = function(c)
	local p = PAL.mage
	local ground = Fx.ground(c.follow())
	if not c.late then -- увидел облик посреди срока: вспышки превращения уже не было
		if not c.body then
			burst(ground, 6, p, 0.12, 0.7)
		end
		column(ground, 18, 2.8, p.accent, 0.05, 0.7)
		Fx.helix({ a = ground, b = up(ground, 9), r = 3.4, r1 = 0.6, turns = 2, width = 0.7, color = p.edge, life = 0.7, draw = 0.5 })
	end
	local start = os.clock()
	local seen = 0
	local function size() -- растёт плавно, а не ступеньками от каждого удара
		seen += (c.energy() - seen) * 0.08
		return 1 + 0.45 * seen
	end
	local function at()
		local t = os.clock() - start
		return CFrame.new(c.follow() + Vector3.new(0, (c.body and 3.6 or 0.6) + 0.35 * math.sin(t * 2.6), 0))
	end
	local wide = c.body and 1.7 or 1 -- с телом исполина всё вокруг него шире
	local function solid(material, color, d, alpha, wave)
		Fx.solid({ shape = Enum.PartType.Ball, material = material, color = color, life = c.dur, delay = 0.12, alive = c.alive, step = function(_, t)
			return at(), Vector3.one * (d * size() * Fx.out(t / 0.25) * (1 + 0.06 * math.sin(t * wave))), alpha
		end })
	end
	if not c.body then -- модель исполина не приехала: вместо тела шар с кольцами
		solid(Enum.Material.Neon, p.core, 2.3, 0, 9)
		solid(Enum.Material.Neon, p.main, 3.2, 0.72, 7)
		solid(Enum.Material.ForceField, p.edge, 4.6, 0.05, 5)
	end
	-- кольца крутятся в трёх плоскостях
	for i = 0, c.body and -1 or 2 do
		Fx.arc({ at = at, r = 2.7 + i * 0.35, from = 0, to = 250, tilt = 25 + i * 60, pitch = i * 40, spin = (i % 2 == 0 and 1 or -1) * (260 - i * 40) * c.dur, width = 0.5 - i * 0.08,
			color = i == 1 and p.edge or p.accent, life = c.dur, delay = 0.15, hold = true, thin = i > 0, alive = c.alive })
	end
	-- осколки по орбите
	for i = 0, Fx.n(4) - 1 do
		local phase = i * 1.7
		Fx.solid({ shape = Enum.PartType.Block, color = i % 2 == 0 and p.accent or p.edge, life = c.dur, delay = 0.2, alive = c.alive, step = function(_, t)
			local a = phase + t * (2.2 + i * 0.3)
			local r = 3.4 * wide * size()
			return at() * CFrame.new(math.cos(a) * r, math.sin(a * 1.3 + i) * 1.4 * wide, math.sin(a) * r) * CFrame.Angles(t * 4, t * 3, 0), Vector3.one * 0.42 * Fx.out(t / 0.3), 0
		end })
	end
	Fx.swirl({ at = function()
		local pos = c.follow()
		return CFrame.new(pos.X, pos.Y - 2.7, pos.Z)
	end, r = 4.4 * wide, color = p.main, life = c.dur, delay = 0.15, speed = 150, alpha = 0.7, alive = c.alive })
	-- разряды в землю: с полным запасом вдвое чаще
	local function spark()
		if c.alive() then
			local from = at().Position
			local a = Fx.rand(0, 6.28)
			Fx.lightning({ a = from, b = Fx.ground(around(from, a, Fx.rand(2.5, 4.5) * wide)), n = 4, width = 0.4 * wide, color = Fx.rand(0, 1) < 0.5 and p.accent or p.edge, life = 0.22, thin = true })
			Fx.leaves({ center = from, pal = p, count = 3, points = 1, speed = 4, rise = 1, size = 0.5, spread = 1.5 })
			Fx.after(0.55 - 0.3 * c.energy(), spark)
		end
	end
	Fx.after(0.5, spark)
end

-- Мана стекается к магу отовсюду и закручивается вокруг него. c.center на земле, c.at — где соберётся шар
cast["mage.R.B.gather"] = function(c)
	local p = PAL.mage
	Fx.swirl({ cf = Fx.plane(c.center, 7), r = 7, color = p.edge, life = c.dur + 0.5, speed = -320, alpha = 0.4 })
	Fx.ring({ center = c.center, r = 9, r1 = 1.5, width = 0.9, color = p.accent, life = c.dur })
	for i = 1, Fx.n(12) do
		local a = i * 0.524
		local from = up(around(c.center, a, 9), 0.6 + (i % 3) * 1.6)
		Fx.ribbon({ p0 = from, p1 = up(around(c.center, a + 0.9, 7), 2 + i % 3), p2 = up(around(c.center, a + 1.8, 3.6), 4.5), p3 = c.at, width = 0.9, color = i % 3 == 0 and p.core or i % 2 == 0 and p.accent or p.edge, life = c.dur, delay = (i % 4) * 0.05, draw = 0.7, tail = 0.45 })
	end
	flash(c.at, p, 3.4, c.dur * 0.7)
end

-- Шар раскрывается, из него вылетают руки и ноги: вспышка, кольцо стоймя и молнии во все стороны
cast["mage.R.B.grow"] = function(c)
	local p = PAL.mage
	flash(c.at, p, 2.8)
	Fx.ring({ center = Fx.ground(c.at), r = 1, r1 = 9, width = 1.1, color = p.edge, core = p.core, life = 0.6 })
	Fx.fountain({ center = Fx.ground(c.at), r = 7, count = 9, width = 0.7, colors = { p.accent, p.edge, p.main }, life = 0.8 })
	for i = 1, Fx.n(8) do
		local a = i * 0.785 + Fx.rand(-0.2, 0.2)
		Fx.lightning({ a = c.at, b = c.at + Vector3.new(math.sin(i * 2.4) * 2.5, math.sin(a) * 5.5, math.cos(a) * 6.5), n = 6, width = 0.6, color = i % 2 == 0 and p.accent or p.edge, life = 0.34, delay = (i % 3) * 0.07 })
	end
	Fx.leaves({ center = c.at, pal = p, count = 22, spread = 2.5, speed = 15, rise = 2 })
	Fx.light(c.at, p.main, 34, 0.7)
end

-- Исполин встал на землю или ударил по ней кулаками
cast["mage.R.B.land"] = function(c)
	local p = PAL.mage
	impact(c.center, c.r, p)
	Fx.debris({ center = c.center, r = c.r, count = 12, color = rgb(84, 70, 58), up = 1.1 })
	Fx.smoke(up(c.center, 0.6), rgb(168, 152, 124), 7, c.r, 8)
end

-- Шаг: искры маны из-под стопы
cast["mage.R.B.step"] = function(c)
	local p = PAL.mage
	Fx.ring({ center = c.center, r = 0.5, r1 = 3, width = 0.5, color = p.accent, life = 0.45 })
	Fx.leaves({ center = up(c.center, 0.4), pal = p, count = 6, spread = 1, speed = 6, rise = 3 })
	Fx.debris({ center = c.center, r = 1.6, count = 4, color = rgb(84, 70, 58) })
end

-- Луч сгустка: держится, пока герой бьёт, концы едут за ним. c.from(), c.to()
cast["mage.R.B.beam"] = function(c)
	local p = PAL.mage
	local function rod(color, width, alpha, wave)
		Fx.solid({ shape = Enum.PartType.Block, color = color, life = c.dur, alive = c.alive, step = function(_, t)
			local a, b = c.from(), c.to()
			local tip = a:Lerp(b, Fx.out(t / 0.12))
			local w = width * (1 + 0.14 * math.sin(t * wave))
			return CFrame.lookAt(a:Lerp(tip, 0.5), b) * CFrame.Angles(0, 0, t * 5), Vector3.new(w, w, math.max(0.1, (tip - a).Magnitude)), alpha
		end })
	end
	local k = c.size or 1
	rod(p.core, 0.55 * k, 0, 31)
	rod(p.accent, 1.15 * k, 0.45, 23)
	rod(p.main, 1.9 * k, 0.75, 17)
	-- две ленты вьются вокруг луча и бегут вперёд
	for i = 0, 1 do
		Fx.stroke({ f = function(s, k)
			local a, b = c.from(), c.to()
			local d = b - a
			local cf = CFrame.lookAt(a, b)
			local turns = d.Magnitude / 7 * 2 * math.pi
			local w = i * math.pi + turns * s - k * c.dur * 16
			local r = 1.25 * k
			return cf * Vector3.new(math.cos(w) * r, math.sin(w) * r, -d.Magnitude * s),
				cf:VectorToWorldSpace(Vector3.new(-math.sin(w) * r * turns, math.cos(w) * r * turns, -d.Magnitude))
		end, n = 12, hold = true, flat = true, width = 0.32, color = i == 0 and p.edge or p.accent, life = c.dur, thin = true, core = false, alive = c.alive })
	end
	local function tip()
		if c.alive() then
			local b = c.to()
			flash(b, p, 1.7)
			Fx.sparks(b, p.accent, 5, 14)
			if c.size then -- бьёт исполин: у груди своя вспышка
				flash(c.from(), p, 1.7)
			end
			Fx.after(0.16, tip)
		end
	end
	Fx.after(0.1, tip)
end

-- Волна энергии: от сгустка расходится вал с молниями
cast["mage.R.B.nova"] = function(c)
	local p = PAL.mage
	flash(up(c.center, 3), p, 5)
	for i = 0, 2 do
		Fx.ring({ center = c.center, r = 1.5, r1 = c.r * (1 - i * 0.12), width = 1.5 - i * 0.4, color = i == 1 and p.edge or p.accent, core = i == 0 and p.core or nil, life = 0.55 + i * 0.08, delay = i * 0.06, y = 0.45 + i * 0.7 })
	end
	Fx.debris({ center = c.center, r = c.r * 0.8, count = 10, color = STONE })
	Fx.fountain({ center = up(c.center, 1), r = c.r * 1.1, count = 10, width = 0.8, colors = { p.accent, p.edge, p.main }, life = 0.6 })
	for i = 1, Fx.n(6) do
		local a = i * 1.05 + Fx.rand(-0.3, 0.3)
		Fx.lightning({ a = up(c.center, 3), b = up(Fx.ground(around(c.center, a, c.r * 0.95)), 1), n = 6, width = 0.6, color = i % 2 == 0 and p.accent or p.edge, life = 0.32, delay = 0.05 })
	end
	Fx.after(0, function()
		Fx.light(up(c.center, 3), p.accent, c.r * 2.4, 0.5)
	end)
	scatter(c.center, c.r * 0.6, 14, p, 0.15, 16)
end

-- Выкачивание: круг на земле крутится внутрь, пока тянутся нити
cast["mage.R.B.field"] = function(c)
	local p = PAL.mage
	local function flatAt()
		local pos = c.follow()
		return CFrame.new(pos.X, pos.Y - 2.6, pos.Z)
	end
	Fx.swirl({ at = flatAt, r = c.r, color = p.edge, life = c.dur, speed = -200, alpha = 0.55, alive = c.alive })
	Fx.arc({ at = flatAt, r = c.r, y = 0.2, from = 0, to = 359, spin = -120, width = 0.6, color = p.edge, life = c.dur, hold = true, thin = true, alive = c.alive })
end

-- Нить: сила бежит от врага к сгустку
cast["mage.R.B.drain"] = function(c)
	local p = PAL.mage
	local d = c.to - c.from
	local side = d:Cross(UP)
	side = (side.Magnitude > 0.1 and side.Unit or Vector3.xAxis) * Fx.rand(-3, 3)
	for i = 0, 1 do
		Fx.ribbon({ p0 = c.from, p1 = c.from + d * 0.25 + side + UP * (4 - i * 2), p2 = c.from + d * 0.7 - side * 0.6 + UP * (3 - i), p3 = c.to, width = 0.9 - i * 0.3, color = i == 0 and p.edge or p.accent, life = 0.6, delay = i * 0.12, draw = 0.5, tail = 0.35 })
	end
	flash(c.from, p, 1.8)
end

-- Коллапс: сперва всё стягивается к сгустку…
cast["mage.R.B.pull"] = function(c)
	local p = PAL.mage
	Fx.ring({ center = c.center, r = c.r, r1 = 1, width = 1.2, color = p.edge, life = c.dur + 0.1 })
	Fx.ring({ center = c.center, r = c.r * 0.8, r1 = 0.5, width = 0.7, color = p.accent, life = c.dur, delay = 0.06, y = 1.6 })
	for i = 1, Fx.n(10) do
		local a = i * 0.63
		local from = up(around(c.center, a, c.r * 0.95), 1)
		local mid = up(around(c.center, a + 0.7, c.r * 0.5), 3)
		Fx.ribbon({ p0 = from, p1 = from:Lerp(mid, 0.6), p2 = mid, p3 = up(c.center, 3), width = 0.8, color = i % 2 == 0 and p.accent or p.edge, life = c.dur + 0.05, draw = 0.8, tail = 0.4 })
	end
end
-- …и взрывается. c.power — накопленная энергия 0..1: чем её больше, тем выше столб и гуще волны
cast["mage.R.B.boom"] = function(c)
	local p, power = PAL.mage, c.power or 0
	burst(c.center, c.r * (0.62 + 0.25 * power), p, 0, 1)
	column(c.center, 20 + 14 * power, 3 + 2 * power, p.accent, 0, 0.8)
	for i = 0, 1 + math.floor(power * 2 + 0.5) do
		Fx.ring({ center = c.center, r = 2, r1 = c.r * (1 + i * 0.08), width = 1.6 - i * 0.3, color = i % 2 == 0 and p.accent or p.edge, core = i == 0 and p.core or nil, life = 0.7, delay = i * 0.09, y = 0.45 + i * 0.5 })
	end
	for i = 1, Fx.n(5 + math.floor(power * 5)) do
		local a = i * 0.9 + Fx.rand(-0.3, 0.3)
		Fx.lightning({ a = up(c.center, 4), b = up(Fx.ground(around(c.center, a, c.r)), 0.5), n = 6, width = 0.7, color = i % 2 == 0 and p.edge or p.accent, life = 0.4, delay = 0.04 })
	end
end

-- Способности копий: те же, что у мага, но проще и бледнее. Их сразу три, а главным на экране остаётся сам герой
cast["mage.W.A.clone"] = function(c)
	local p = PAL.mage
	Fx.swirl({ cf = Fx.plane(c.center, c.r * 0.9), r = c.r * 0.9, color = p.edge, life = 1.1, speed = -260, alpha = 0.55 })
	Fx.ring({ center = c.center, r = c.r * 0.2, r1 = c.r, width = 0.5, color = p.edge, life = 0.5 })
	column(c.center, c.r * 1.3, 1.4, p.edge, 0.04, 0.5)
	flash(up(c.center, 1), p, c.r * 0.35)
	if c.from then
		local a, b = up(c.from, 2), up(c.center, 1)
		Fx.ribbon({ p0 = a, p1 = a:Lerp(b, 0.25) + UP * 7, p2 = a:Lerp(b, 0.75) + UP * 6, p3 = b, width = 0.5, color = p.edge, life = 0.32, draw = 0.5 })
	end
end
cast["mage.W.B.clone"] = function(c)
	local p = PAL.mage
	local a, b = c.from, c.to
	if (b - a).Magnitude < 1 then
		return
	end
	Fx.blade({ a = a, b = b, width = 2, color = p.edge, core = p.core, life = 0.6, draw = 0.1, tail = 0.6 })
	Fx.blade({ a = a:Lerp(b, 0.04), b = a:Lerp(b, 0.96), width = 0.7, color = p.accent, life = 0.6, draw = 0.12, tail = 0.6, thin = true })
	flash(a, p, 1.6)
	flash(b, p, 2.2, 0.08)
end

-- ЛИХОДЕЙ. Рывок клинка: разрез по всему пути, тушь и золото рядом, в конце вихрь
cast["rogue.Q.A"] = function(c)
	local p = PAL.rogue
	local a, b = c.from, c.to
	local d = b - a
	if d.Magnitude < 1 then
		return
	end
	cleave(a - d.Unit, b + d.Unit, 2.8, p, 0, 0.75)
	local cf = CFrame.lookAt(b, b + d)
	for i = -1, 1, 2 do -- края полосы, по которой бьёт рывок: она шириной 5
		local side = cf.RightVector * (2.5 * i)
		Fx.blade({ a = a - d.Unit + side, b = b + d.Unit + side, width = 0.5, color = p.edge, life = 0.65, delay = 0.04, draw = 0.15, tail = 0.6, thin = true })
	end
	whirl(cf, 5, -0.6, p, 0.16)
	for i = 1, 4 do -- разрез рассыпается листьями вдоль всего пути
		scatter(a:Lerp(b, i * 0.25) - UP, 1.5, 6, p, 0.12 + i * 0.05, 7)
	end
	Fx.debris({ center = Fx.ground(b), r = 4, count = 6, color = p.accent, material = Enum.Material.Neon, size = 0.35, delay = 0.18 })
	for i = 1, 3 do
		Fx.after(0.05 * i, function()
			Fx.sparks(a:Lerp(b, i / 3), i % 2 == 0 and p.main or p.accent, 7, 10)
		end)
	end
	Fx.after(0.16, function()
		Fx.light(b, p.main, 20, 0.45)
	end)
end

-- Дымовая шашка: хлопок, чёрные ленты дыма наружу, пока дым стоит — вокруг кружат тёмные и зелёные серпы
cast["rogue.Q.B"] = function(c)
	local p = PAL.rogue
	local center, r = c.center, c.r
	flash(up(center, 1), p, 3)
	Fx.ring({ center = center, r = 1, r1 = r, width = 0.9, color = p.main, life = 0.5 })
	Fx.fountain({ center = up(center, 0.5), r = r, count = 9, width = 1.5, high = 0.6, colors = { p.dark, rgb(40, 44, 52) }, dark = true, life = 0.9 })
	Fx.sparks(up(center, 1), p.accent, 14, 16)
	-- пока дым стоит, по земле идёт зелёный вихрь, листья затягивает внутрь
	Fx.swirl({ cf = Fx.plane(center, r), r = r, color = p.main, life = c.dur, speed = -170, alpha = 0.75 })
	for i = 0, math.floor(c.dur / 0.6) - 1 do
		Fx.after(i * 0.6, function()
			Fx.leaves({ center = up(center, 0.6), pal = p, count = 7, spread = r * 0.85, speed = 4, rise = 4 })
		end)
	end
	local clouds = Fx.n(6)
	local puffs = math.max(1, math.floor(c.dur / 0.8))
	for w = 0, puffs - 1 do
		Fx.after(w * 0.8, function()
			for i = 1, clouds do
				local a = i / clouds * 2 * math.pi + w
				Fx.smoke(up(around(center, a, r * (i % 2 == 0 and 0.35 or 0.75)), 1.5), rgb(74, 80, 84), 3, 6.5, 3)
			end
		end)
	end
	for i = 0, 2 do
		Fx.arc({ cf = CFrame.new(center), r = r * (0.95 - i * 0.2), y = 1 + i * 1.4, from = i * 120, to = i * 120 + 170, tilt = 5 - i * 4, spin = 220 * c.dur, width = i == 1 and 0.4 or 1,
			color = i == 1 and p.main or p.dark, dark = i ~= 1, alpha = 0.75, life = c.dur, hold = true })
	end
end

-- Танец теней: герой пропадает в чёрном дыму, по земле расходится тень с зелёным краем. c.center, c.r, c.dur
cast["rogue.R.A"] = function(c)
	local p = PAL.rogue
	flash(up(c.center, 2), p, 3.6)
	Fx.swirl({ cf = Fx.plane(c.center, c.r), r = c.r, color = p.dark, life = c.dur, speed = 200, alpha = 0.85 })
	Fx.ring({ center = c.center, r = 1, r1 = c.r, width = 1.1, color = p.main, core = p.core, life = 0.5 })
	Fx.ring({ center = c.center, r = c.r, r1 = c.r, width = 0.5, color = p.edge, life = c.dur, hold = true, thin = true })
	Fx.fountain({ center = up(c.center, 0.6), r = 5, count = 9, width = 1.4, high = 1, colors = { p.dark, rgb(40, 44, 52) }, dark = true, life = 0.8 })
	for i = 1, Fx.n(6) do
		Fx.smoke(up(around(c.center, i * 1.05, 1.6), 1.6), rgb(52, 60, 60), 3, 5, 5)
	end
	scatter(c.center, 3, 14, p, 0.05, 15)
end

-- Удар танца: чёрная тень несётся от прошлого места к новому, на жертве рвётся рисованный серп.
-- c.from, c.to — откуда и куда мелькнул герой, c.at — жертва, c.n — номер удара
cast["rogue.R.A.hit"] = function(c)
	local p = PAL.rogue
	local d = c.to - c.from
	if d.Magnitude > 1 then
		Fx.blade({ a = c.from, b = c.to, width = 2.6, color = p.dark, dark = true, life = 0.42, draw = 0.12, tail = 0.7 })
		Fx.blade({ a = up(c.from, 0.7), b = up(c.to, 0.7), width = 0.6, color = p.edge, life = 0.5, draw = 0.12, tail = 0.7, thin = true })
		Fx.blade({ a = up(c.from, -0.9), b = up(c.to, -0.9), width = 0.4, color = p.accent, life = 0.55, delay = 0.03, draw = 0.12, tail = 0.7, thin = true })
	end
	Fx.smoke(up(c.from, -0.6), rgb(52, 60, 60), 3, 3.6, 3)
	local cf = CFrame.lookAt(c.to, Vector3.new(c.at.X, c.to.Y, c.at.Z))
	local tilt = ({ 28, -32, 8, -14 })[(c.n - 1) % 4 + 1]
	local way = c.n % 2 == 0 and -1 or 1
	Fx.slash({ cf = cf, r = 2.6, r1 = 4, y = 0.1, from = 80 * way, to = -80 * way, tilt = tilt, width = 2.3, color = p.slash, core = p.core, dust = p.dust, colors = p.chips, chip = 0.35, life = 0.4, grow = 0.07, spots = 4 })
	Fx.sparks(c.at, c.n % 2 == 0 and p.accent or p.edge, 12, 18)
	Fx.leaves({ center = c.at, pal = p, count = 5, spread = 1.2, speed = 9, rise = 1 })
end

-- Конец танца: на каждом задетом разом раскрываются две раны крестом. c.points — где враги, c.center — где герой вышел
cast["rogue.R.A.end"] = function(c)
	local p = PAL.rogue
	Fx.ring({ center = c.center, r = 1, r1 = 6, width = 0.9, color = p.edge, core = p.core, life = 0.55 })
	Fx.fountain({ center = up(c.center, 0.5), r = 4, count = 7, width = 1.2, high = 0.8, colors = { p.dark, rgb(40, 44, 52) }, dark = true, life = 0.7 })
	for i, at in ipairs(c.points) do
		local late = 0.22 + 0.03 * i
		for side = -1, 1, 2 do
			local v = Vector3.new(2.6 * side, 2.4, 0.8)
			Fx.slash({ a = at - v, b = at + v, width = 1.9, color = side > 0 and p.slash or p.accent, core = p.core, dust = p.dust, colors = p.chips, chip = 0.35, life = 0.6, delay = late, grow = 0.07 })
		end
		flash(at, p, 3, late)
		Fx.ring({ center = Fx.ground(at), r = 0.6, r1 = 4, width = 0.7, color = p.main, life = 0.5, delay = late })
		scatter(Fx.ground(at), 1.5, 8, p, late, 12)
		Fx.after(late, function()
			Fx.sparks(at, p.accent, 16, 22)
		end)
	end
	Fx.after(0.25, function()
		Fx.light(up(c.center, 3), p.main, 34, 0.5)
	end)
end

-- Отравленный клинок: яд спиралью поднимается по телу к лезвию, затем взмах с каплями
cast["rogue.W.A"] = function(c)
	local p = PAL.rogue
	local feet = Fx.ground(c.follow())
	Fx.ring({ center = feet, r1 = 4, width = 0.6, color = p.edge, life = 0.5 })
	for i = 0, 1 do
		Fx.helix({ a = feet, b = up(feet, 7), r = 3, r1 = 0.7, turns = 1.6, phase = i * math.pi, width = 0.6, color = i == 0 and p.main or p.edge, life = 0.6, draw = 0.6 })
	end
	Fx.after(0.34, function()
		local cf = c.frame and c.frame() or c.cf
		-- яд обвивает клинок. Серпа нет: это усиление оружия, а не удар по зоне
		local hilt, tip = cf * Vector3.new(1.4, -0.4, -1), cf * Vector3.new(1.2, 1, -5)
		for i = 0, 1 do
			Fx.helix({ a = hilt, b = tip, r = 0.9, r1 = 0.3, turns = 2, phase = i * math.pi, width = 0.5, color = i == 0 and p.main or p.edge, life = 0.7, draw = 0.5 })
		end
		Fx.sparks(tip, p.edge, 14, 14)
		scatter(tip - UP, 2, 10, p, 0.05, 9)
		Fx.debris({ center = tip, r = 3, count = 7, color = p.edge, material = Enum.Material.Neon, size = 0.4, up = 0.5 })
	end)
end

-- Подсечка: низкий вихрь у ног, впереди, куда и приходится удар, широкий серп на всю дальность и трещины
cast["rogue.W.B"] = function(c)
	local p = PAL.rogue
	local cf = c.cf
	whirl(cf, c.r * 0.35, -2, p, 0, 0.8)
	Fx.slash({ cf = cf, r = c.r * 0.6, r1 = c.r, y = -1.6, from = 66, to = -66, width = 2.6, color = p.slash, core = p.core, dust = p.dust, colors = p.chips, chip = 0.5, life = 0.6, delay = 0.06, spots = 9 })
	impact(Fx.ground(cf * Vector3.new(0, 0, -c.r * 0.5)), c.r * 0.55, p, 0.08)
	scatter(Fx.ground(cf * Vector3.new(0, 0, -c.r * 0.7)), c.r * 0.7, 18, p, 0.12)
	Fx.after(0.06, function()
		Fx.smoke(cf * Vector3.new(0, -2.2, -c.r * 0.5), rgb(168, 152, 124), 5, 4, 9)
		Fx.sparks(cf * Vector3.new(0, -1.5, -c.r * 0.7), p.accent, 14, 18)
		Fx.light(cf * Vector3.new(0, 0, -3), p.main, 20, 0.45)
	end)
end

-- Чёрная метка: три когтя рвут воздух на жертве, над ней кружит золотой прицел, пока метка держится
cast["rogue.W.C"] = function(c)
	local p = PAL.rogue
	local pos = c.follow()
	local face = c.cf and c.cf.RightVector or Vector3.xAxis
	for i = 0, 2 do
		local s = (i - 1) * 1.7
		cleave(pos + face * (3.4 + s) + UP * 4, pos + face * (-3.4 + s) - UP * 2.6, 0.95, p, i * 0.07, 0.6)
	end
	Fx.after(0.14, function()
		Fx.sparks(pos, p.accent, 16, 18)
		Fx.light(pos, p.accent, 18, 0.5)
	end)
	column(Fx.ground(pos), 12, 1.5, p.main, 0.1, 0.7)
	local start = os.clock()
	local at = function()
		local t = os.clock() - start
		return CFrame.new(c.follow() + Vector3.new(0, 5.5 + 5 * (1 - Fx.out(t / 0.4)), 0))
	end
	Fx.arc({ at = at, r = 2, from = 0, to = 340, spin = 90 * c.dur, width = 0.35, color = p.accent, life = c.dur, hold = true, thin = true, alive = c.alive })
	for i = 0, 1 do
		Fx.arc({ at = at, r = 1.3, from = i * 180, to = i * 180 + 110, spin = -160 * c.dur, width = 0.6, color = p.dark, dark = true, life = c.dur, hold = true, alive = c.alive })
	end
end

-- ПОВЕЛИТЕЛЬ МЁРТВЫХ. Костяная стена: трещина света бежит вдоль, за ней столбы, обломки и души
cast["necro.Q.A"] = function(c)
	local p = PAL.necro
	local a, b = c.from, c.to
	local d = b - a
	local mid = a:Lerp(b, 0.5)
	for i = -1, 1, 2 do
		Fx.blade({ a = up(mid, 0.4), b = up(mid + d * 0.5 * i, 0.4), width = 1.6, color = p.main, core = p.core, life = 0.9, draw = 0.25, tail = 0.5 })
	end
	-- кости вырастают от середины к краям одна за другой и рассыпаются
	for i = -1, 1, 2 do
		Fx.thorns({ a = mid, b = mid + d * 0.5 * i, time = 0.25, width = 1.6, gap = 1.3, h = 5, w = 1.1, colors = { BONE, rgb(196, 176, 214) }, material = Enum.Material.SmoothPlastic, pal = p, life = 1, ground = Fx.ground })
	end
	local count = Fx.n(math.clamp(math.floor(d.Magnitude / 3), 3, 6))
	for i = 1, count do
		local at = a:Lerp(b, (i - 0.5) / count)
		local late = math.abs(i - (count + 1) / 2) * 0.03
		column(at, Fx.rand(8, 12), 1.1, i % 2 == 0 and p.edge or p.main, late, 0.7)
		if i % 2 == 1 then
			Fx.debris({ center = at, r = 2.4, count = 3, color = BONE, delay = late })
		end
	end
	for i = 1, Fx.n(4) do
		local at = a:Lerp(b, Fx.rand(0.1, 0.9))
		Fx.ribbon({ p0 = at, p1 = at + Vector3.new(Fx.rand(-3, 3), 4, Fx.rand(-3, 3)), p2 = at + Vector3.new(Fx.rand(-3, 3), 8, Fx.rand(-3, 3)), p3 = at + Vector3.new(Fx.rand(-2, 2), 12, Fx.rand(-2, 2)), width = 0.6, color = p.edge, life = 1, delay = 0.1 * i })
	end
	Fx.after(0, function()
		Fx.light(up(mid, 3), p.main, 28, 0.6)
		Fx.smoke(up(mid, 0.5), rgb(120, 104, 128), 6, 5, 10)
	end)
end

-- Хватка мёртвых: печать на земле, с её края руки-ленты тянутся к середине и сжимаются
cast["necro.Q.B"] = function(c)
	local p = PAL.necro
	local center, r = c.center, c.r
	Fx.swirl({ cf = Fx.plane(center, r), r = r, color = p.edge, life = 1.5, speed = -200, alpha = 0.9 })
	scatter(center, r, 18, p, 0.9, 8)
	Fx.ring({ center = center, r = 1, r1 = r, width = 1, color = p.edge, core = p.core, life = 1.1 })
	Fx.ring({ center = center, r = r, r1 = r * 0.35, width = 0.6, color = p.main, life = 0.7, delay = 0.12 })
	impact(center, r * 0.6, p)
	local count = Fx.n(10)
	for i = 1, count do
		local a = i / count * 2 * math.pi
		local rim = Fx.ground(around(center, a, r * 0.95))
		Fx.ribbon({ p0 = rim, p1 = up(around(rim, a, 1.5), 5.5), p2 = up(around(center, a + 0.5, r * 0.5), 6), p3 = up(around(center, a + 0.8, r * 0.2), 0.5), width = 0.95,
			color = i % 2 == 0 and p.edge or p.main, core = i % 2 == 0 and p.core or nil, life = 0.95, delay = 0.05 + (i % 3) * 0.05, draw = 0.55, tail = 0.5, chase = 0.8 })
	end
	Fx.after(0, function()
		Fx.light(up(center, 2), p.edge, 26, 0.8)
	end)
end

-- Поднять скелетов: из могилы бьёт столб, вокруг него спираль душ
cast["necro.W.A"] = function(c)
	local p = PAL.necro
	local at = c.center
	column(at, 10, 1.9, p.main, 0, 0.8)
	Fx.helix({ a = at, b = up(at, 8), r = 2.2, r1 = 0.5, turns = 1.5, phase = Fx.rand(0, 6), width = 0.6, color = p.edge, life = 0.9, draw = 0.5 })
	Fx.ring({ center = at, r1 = 3.4, width = 0.6, color = p.edge, life = 0.6 })
	Fx.debris({ center = at, r = 2, count = 5, color = rgb(84, 70, 58), up = 0.8 })
end

-- Хозяин скелетов: взмах руками вверх поднимает серпы от земли
cast["necro.W.A.self"] = function(c)
	local p = PAL.necro
	local cf = c.cf
	for i = -1, 1, 2 do
		Fx.arc({ cf = cf * CFrame.new(0, -1, 0), r = 3.6, r1 = 5.2, from = 90 - 100 * i, to = 90 + 60 * i, pitch = 90, tilt = 0, width = 1.1, color = i > 0 and p.main or p.edge, life = 0.7, delay = 0.12, draw = 0.45 })
	end
	Fx.ring({ center = Fx.ground(cf.Position), r1 = 7, width = 0.7, color = p.main, life = 0.7, delay = 0.1 })
end

-- Похищение жизни: каждый рывок тянет из жертвы три красные ленты к герою
cast["necro.W.B"] = function(c)
	local p = PAL.necro
	local d = c.from - c.to
	local side = d:Cross(UP)
	side = side.Magnitude > 0.1 and side.Unit or Vector3.xAxis
	for i = -1, 1 do
		local s = side * (i * Fx.rand(2.5, 4.5)) + UP * (i == 0 and 4 or Fx.rand(0, 2))
		Fx.ribbon({ p0 = c.to, p1 = c.to + d * 0.25 + s, p2 = c.to + d * 0.7 + s, p3 = c.from, width = i == 0 and 1 or 0.65, color = i == 0 and p.accent or p.main, core = p.core,
			life = 0.65, draw = 0.6, delay = (i + 1) * 0.05 })
	end
	Fx.fountain({ center = c.to, r = 2.2, count = 4, width = 0.35, colors = { p.accent }, life = 0.45, thin = true })
	Fx.arc({ cf = CFrame.new(c.from), r = 3, r1 = 1.2, y = -0.5, from = 0, to = 300, width = 0.45, color = p.edge, life = 0.5, delay = 0.3, thin = true })
end

cast["necro.W.B.self"] = function(c)
	local p = PAL.necro
	Fx.arc({ cf = c.cf, r = 3.5, r1 = 5, y = 0.6, from = -70, to = 80, tilt = 25, width = 1.3, color = p.accent, life = 0.6 })
	Fx.arc({ cf = c.cf, r = 3.8, r1 = 5.4, y = 0.2, from = -50, to = 100, tilt = 25, width = 0.45, color = p.dark, dark = true, life = 0.7, delay = 0.03 })
end

-- Армия павших: меч в землю, волна на всю округу, печать из двух треугольников, столбы душ.
-- Край круга светится тонкой линией все секунды, пока убитые в нём мобы встают скелетами
cast["necro.W.C"] = function(c)
	local p = PAL.necro
	local center = c.center
	Fx.swirl({ cf = Fx.plane(center, 14), r = 14, color = p.main, life = 1.8, delay = 0.1, speed = -170, alpha = 0.9 })
	burst(center, 6, p, 0.12, 1.1)
	scatter(center, 12, 24, p, 0.4, 16)
	Fx.ring({ center = center, r = 3, r1 = c.r, width = 1.5, color = p.main, core = p.core, life = 1.1, delay = 0.12 })
	Fx.ring({ center = center, r = 2, r1 = c.r * 0.7, width = 0.8, color = p.edge, life = 1.2, delay = 0.25 })
	for i = 0, 5 do
		local a, b = i / 6 * 2 * math.pi, (i + 2) / 6 * 2 * math.pi
		Fx.blade({ a = up(Fx.ground(around(center, a, 9.5)), 0.4), b = up(Fx.ground(around(center, b, 9.5)), 0.4), width = 0.7, color = p.edge, life = 1.3, delay = 0.2 + i * 0.03, thin = true, draw = 0.25, tail = 0.7 })
	end
	Fx.ring({ center = center, r = c.r, r1 = c.r, width = 0.6, color = p.edge, core = false, thin = true, hold = true, alpha = 0.75, life = c.dur, alive = c.alive })
	column(center, 22, 3.4, p.main, 0.12, 1)
	for i = 1, Fx.n(8) do
		local a = i / Fx.n(8) * 2 * math.pi
		local at = Fx.ground(around(center, a, Fx.rand(8, 14)))
		column(at, Fx.rand(7, 12), 1, i % 2 == 0 and p.edge or p.main, 0.25 + i * 0.05, 0.8)
		Fx.ribbon({ p0 = at, p1 = up(around(center, a + 0.4, 9), 6), p2 = up(around(center, a + 1, 6), 10), p3 = up(around(center, a + 1.8, 2), 15), width = 0.6, color = p.edge, life = 1.1, delay = 0.3 + i * 0.05 })
	end
end

-- Костяной исполин: печать на земле, в ней бьют столбы душ. c.center — где он встаёт, c.r — печать, c.dur — сколько вылезает
cast["necro.R.A"] = function(c)
	local p = PAL.necro
	local center, r = c.center, c.r
	Fx.swirl({ cf = Fx.plane(center, r), r = r, color = p.main, life = c.dur, speed = -150, alpha = 0.95 })
	Fx.ring({ center = center, r = 1, r1 = r, width = 1.3, color = p.main, core = p.core, life = 0.6 })
	Fx.ring({ center = center, r = r, r1 = r, width = 0.6, color = p.edge, life = c.dur, hold = true })
	for i = 0, 5 do
		local a, b = i / 6 * 2 * math.pi, (i + 2) / 6 * 2 * math.pi
		Fx.blade({ a = up(Fx.ground(around(center, a, r * 0.92)), 0.3), b = up(Fx.ground(around(center, b, r * 0.92)), 0.3), width = 0.6, color = p.edge, life = c.dur, delay = i * 0.04, thin = true, draw = 0.12, tail = 0.85 })
	end
	column(center, 18, 3.2, p.main, 0.1, 1)
	for i = 1, Fx.n(6) do
		local at = Fx.ground(around(center, i * 1.05, r * 0.85))
		column(at, Fx.rand(6, 10), 0.9, i % 2 == 0 and p.edge or p.main, 0.2 + i * 0.12, 0.9)
		Fx.ribbon({ p0 = at, p1 = up(around(center, i * 1.05 + 0.5, r), 4), p2 = up(around(center, i * 1.05 + 1.2, r * 0.6), 9), p3 = up(center, 11), width = 0.6, color = p.edge, life = 1.2, delay = 0.3 + i * 0.12, draw = 0.5 })
	end
end

-- Земля лопается, когда из неё лезет кулак или нога бьёт в пол
cast["necro.R.A.crack"] = function(c)
	local at = Fx.ground(c.center)
	Fx.debris({ center = at, r = c.r, count = c.n or 8, color = rgb(84, 70, 58), up = 1 })
	Fx.smoke(up(at, 0.6), rgb(150, 136, 112), c.n or 5, c.r * 1.5, 6)
	Fx.ring({ center = at, r = 0.6, r1 = c.r * 1.6, width = 0.6, color = rgb(190, 176, 150), life = 0.5 })
end

-- Рёв: волна от груди исполина, души разлетаются
cast["necro.R.A.roar"] = function(c)
	local p = PAL.necro
	flash(c.at, p, 2.6)
	Fx.ring({ center = Fx.ground(c.at), r = 2, r1 = 13, width = 1.2, color = p.main, core = p.core, life = 0.8 })
	Fx.ring({ center = Fx.ground(c.at), r = 2, r1 = 9, width = 0.6, color = p.edge, life = 0.9, delay = 0.12 })
	Fx.fountain({ center = c.at, r = 6, count = 9, width = 0.6, colors = { p.edge, p.main, p.core }, life = 0.8 })
	Fx.after(0, function()
		Fx.light(c.at, p.main, 36, 0.9)
	end)
end

-- Удар двумя кулаками: волна по земле и костяные клыки кругом
cast["necro.R.A.slam"] = function(c)
	local p = PAL.necro
	local center, r = c.center, c.r
	impact(center, r * 0.7, p)
	burst(center, r * 0.6, p, 0, 0.7)
	Fx.ring({ center = center, r = 1, r1 = r * 1.15, width = 1.6, color = p.main, core = p.core, life = 0.6 })
	Fx.ring({ center = center, r = 1, r1 = r * 1.35, width = 0.8, color = rgb(200, 186, 160), life = 0.75, delay = 0.06 })
	for i = 1, Fx.n(9) do
		local a = i / Fx.n(9) * 2 * math.pi
		local at = Fx.ground(around(center, a, r * (i % 2 == 0 and 0.55 or 0.85)))
		Fx.blade({ a = up(at, -0.4), b = up(around(center, a, r * 1.05), 3.4), width = 1.1, color = BONE, core = p.core, life = 0.6, delay = 0.05 + (i % 3) * 0.04, draw = 0.15, tail = 0.7 })
	end
	Fx.debris({ center = center, r = r, count = 16, color = rgb(84, 70, 58), up = 1.2 })
	Fx.debris({ center = center, r = r, count = 8, color = BONE, up = 1.1 })
	Fx.smoke(up(center, 0.8), rgb(168, 152, 124), 9, 7, 11)
end

-- Взмах кулаком: широкий серп перед исполином. c.cf — его рамка
cast["necro.R.A.sweep"] = function(c)
	local p = PAL.necro
	Fx.slash({ cf = c.cf, r = c.r * 0.72, r1 = c.r, y = 0, from = 85, to = -75, tilt = 7, width = 4.4, color = p.slash, core = p.core, dust = p.dust, colors = p.chips, chip = 0.6, life = 0.55, grow = 0.12, spots = 8 })
	Fx.arc({ cf = c.cf, r = c.r, r1 = c.r + 1.6, y = -0.6, from = 80, to = -80, tilt = 7, width = 0.7, color = p.edge, life = 0.6, delay = 0.04, thin = true })
	Fx.smoke(Fx.ground(c.cf * Vector3.new(0, 0, -c.r * 0.7)), rgb(168, 152, 124), 6, 5, 9)
end

-- Пламя гаснет: души уходят вверх, исполин оседает в землю
cast["necro.R.A.end"] = function(c)
	local p = PAL.necro
	Fx.swirl({ cf = Fx.plane(c.center, c.r), r = c.r, color = p.main, life = 1.7, speed = 160, alpha = 0.85 })
	Fx.ring({ center = c.center, r = c.r, r1 = 1, width = 0.9, color = p.edge, life = 1.2, delay = 0.3 })
	Fx.debris({ center = c.center, r = c.r * 0.7, count = 12, color = BONE, up = 0.5 })
	for i = 1, Fx.n(7) do
		local a = i * 0.9
		Fx.ribbon({ p0 = up(around(c.center, a, 2), 5), p1 = up(around(c.center, a + 0.6, 3.4), 8), p2 = up(around(c.center, a + 1.4, 2.4), 12), p3 = up(around(c.center, a + 2, 1), 17), width = 0.6, color = i % 2 == 0 and p.edge or p.main, core = p.core, life = 1.3, delay = 0.2 + i * 0.07, draw = 0.55 })
	end
end

function Show.has(tag)
	return cast[tag] ~= nil
end

function Show.play(tag, c)
	local f = cast[tag]
	if f then
		f(c)
	end
end

------------------------------------------------------------------
-- Удары: серия из трёх. cf — рамка героя в момент удара.
------------------------------------------------------------------
-- Третий ролик 22.12 (Geo Petra): рисованный серп с белым лезвием, с него срывается пыль и крошка, потом он рвётся
-- на полосы. Быстрые удары — один серп, конец серии поднимает камни, кости или кристаллы.
-- slash — тело серпа, dust — пыль, chips — крошка и камни класса
PAL.mage.slash, PAL.mage.dust = rgb(120, 150, 255), rgb(188, 190, 232)
PAL.mage.chips = { rgb(150, 215, 255), rgb(205, 165, 255), rgb(110, 140, 240), rgb(225, 245, 255) }
PAL.rogue.slash, PAL.rogue.dust = rgb(74, 215, 110), rgb(198, 206, 172)
PAL.rogue.chips = { rgb(206, 212, 190), rgb(168, 178, 150), rgb(126, 138, 116), rgb(170, 225, 130) }
PAL.necro.slash, PAL.necro.dust = rgb(180, 92, 232), rgb(190, 168, 204)
PAL.necro.chips = { BONE, rgb(204, 192, 176), rgb(168, 150, 170), rgb(188, 236, 180) }

local function crescent(cf, r, from, to, tilt, width, pal, y, delay, life)
	Fx.slash({ cf = cf, r = r * 0.86, r1 = r, y = y, from = from, to = to, tilt = tilt, width = width, color = pal.slash, core = pal.core, dust = pal.dust,
		colors = pal.chips, life = life or 0.46, delay = delay, chip = width * 0.16 })
end

local function ahead(cf, dist)
	return Fx.ground(cf * Vector3.new(0, 0, -dist))
end

local strike = {}

strike.rogue = {
	function(cf, p) -- быстрый порез справа налево
		crescent(cf, 5.6, -78, 78, -30, 2, p, 0.2)
	end,
	function(cf, p) -- обратный, снизу вверх
		crescent(cf, 5.8, 80, -80, 36, 2.1, p, 0.3)
	end,
	function(cf, p) -- оборот: двойной крест, камни веером вперёд
		crescent(cf, 6.4, 82, -82, 46, 2.5, p, 0.4)
		crescent(cf, 6.4, -82, 82, -46, 2.5, p, 0.4, 0.08)
		local hit = ahead(cf, 5)
		Fx.chunks({ center = up(hit, 0.6), floor = hit.Y, r = 1.5, count = 10, size = 0.75, speed = 15, up = 13, dir = cf.LookVector, colors = p.chips, delay = 0.08 })
		Fx.puffs({ at = up(hit, 1), color = p.dust, count = 6, size = 2.6, speed = 7 })
		Fx.sparks(cf * Vector3.new(0, 0.4, -5), p.accent, 10, 16)
	end,
}

strike.necro = {
	function(cf, p) -- тяжёлый косой сверху справа
		crescent(cf, 6.8, -80, 78, -30, 2.7, p, 0.8, 0, 0.52)
	end,
	function(cf, p) -- обратный широкий на уровне пояса
		crescent(cf, 7, 84, -84, -8, 2.9, p, 0, 0, 0.52)
	end,
	function(cf, p) -- меч сверху в землю: вертикальный серп, и из земли бьют кости
		crescent(cf, 7.4, 105, -45, 90, 3.1, p, 0.5, 0, 0.55)
		local hit = ahead(cf, 6)
		Fx.boom({ center = hit, r = 3.8, colors = p.chips, dust = p.dust, delay = 0.05, count = 10, chips = 6 })
		for i = -1, 1 do
			local at = Fx.ground(cf * Vector3.new(i * 2.3, 0, -6.6 - (i == 0 and 1.4 or 0)))
			Fx.fang({ at = at, dir = (at - hit).Magnitude > 0.1 and -cf.LookVector or cf.LookVector, h = i == 0 and 5 or 3.8, lean = 8, color = p.chips[1], colors = p.chips, life = 0.85, delay = 0.07 + math.abs(i) * 0.05 })
		end
		Fx.light(up(hit, 2), p.main, 16, 0.4)
	end,
}

-- Маг не рубит, а стреляет: взмах посоха — тонкие дуги, главное здесь заряд и полёт (staffCharge, staffShot)
strike.mage = {
	function(cf, p) -- выпад посохом: кольцо у навершия
		local at = cf * CFrame.new(0, 0.8, -3.6) * CFrame.Angles(math.rad(90), 0, 0)
		Fx.arc({ cf = at, r = 0.6, r1 = 2.2, from = 0, to = 345, width = 0.45, color = p.accent, life = 0.42, draw = 0.2, tail = 0.7 })
	end,
	function(cf, p) -- взмах слева направо
		Fx.arc({ cf = cf, r = 3.9, r1 = 4.6, y = 0.8, from = 75, to = -70, tilt = 16, width = 0.6, color = p.accent, life = 0.4, draw = 0.35, thin = true })
		Fx.sparks(cf * Vector3.new(0, 0.8, -4), p.edge, 6, 10)
	end,
	function(cf, p) -- посох колесом перед собой и залп
		local wheel = cf * CFrame.new(0, 1, -3) * CFrame.Angles(math.rad(90), 0, 0)
		for i = 0, 2 do
			Fx.arc({ cf = wheel, r = 1.6, r1 = 3.8 - i * 0.5, from = i * 120, to = i * 120 + 150, spin = 170, width = 0.7, color = i == 1 and p.edge or p.accent, life = 0.4, draw = 0.3 })
		end
	end,
}

function Show.strike(class, index, cf)
	local set = strike[class]
	if not set then
		return
	end
	local p = PAL[class]
	if set[index] then
		set[index](cf, p)
	end
end

-- АТАКА ПОСОХА (тайная магия): заряд, ядро, след, вспышка, затухание. Урон и темп задаёт HeroCombat.
Show.STAFF_SPEED = 120 -- стадов в секунду: 26 стадов за ~0,2 с, полёт видно, но урон не «опаздывает»
local VIOLET = rgb(150, 95, 255)

-- Кривая без готовой производной: считаем её по соседней точке
local function curve(at)
	return function(s, k)
		local p = at(s, k)
		local q = s < 0.5 and at(s + 0.02, k) or at(s - 0.02, k)
		return p, (q - p) * (s < 0.5 and 50 or -50)
	end
end

-- Руна: звёздчатый многоугольник в плоскости поперёк взгляда. corners — углы, skip — через сколько углов идёт линия.
-- at(k) — рамка руны, r(k) — её радиус
local function rune(o)
	local n = o.corners
	return Fx.stroke({ n = n, flat = true, hold = true, thin = true, core = false, width = o.width or 0.16, color = o.color, life = o.life, delay = o.delay, alive = o.alive,
		f = function(s, k)
			local a = (math.floor(s * n + 0.5) * o.skip / n + (o.phase or 0)) * 2 * math.pi + (o.spin or 0) * k
			local r = o.r(k)
			return o.at(k) * Vector3.new(math.cos(a) * r, math.sin(a) * r, 0), Vector3.zero -- без изгиба: рёбра прямые
		end })
end

-- Заряд: пока посох идёт вперёд, сила стягивается из воздуха к навершию и ядро набухает.
-- o: tip() — навершие, look() — взгляд героя, power — номер удара серии, time — сколько до выстрела, alive
function Show.staffCharge(o)
	local p = PAL.mage
	local big, time = o.power == 3, o.time
	for i = 1, Fx.n(big and 6 or 4) do
		local a0 = i / Fx.n(big and 6 or 4) * 2 * math.pi + Fx.rand(-0.4, 0.4)
		local far, high = Fx.rand(1.8, 2.6) * (big and 1.4 or 1), Fx.rand(-1, 1)
		Fx.stroke({ n = 3, width = big and 0.42 or 0.32, color = i % 2 == 0 and p.edge or p.accent, core = false, thin = true, life = time * 1.5, draw = 0.55, tail = 0.3, chase = 1, alive = o.alive,
			f = curve(function(s)
				local a, r = a0 + s * 2.4, far * (1 - s)
				local look = o.look()
				local side = look:Cross(UP).Unit
				return o.tip() + (side * math.cos(a) + UP * math.sin(a)) * r + look * (high * (1 - s))
			end) })
	end
	local r1 = big and 1.05 or 0.75
	Fx.solid({ shape = Enum.PartType.Ball, color = p.core, life = time + 0.07, alive = o.alive, step = function(_, t)
		local k = math.min(1, t / time)
		return CFrame.new(o.tip()), Vector3.one * (2 * r1 * (0.35 + 0.65 * k * k)), t > time and (t - time) / 0.07 or 0.15
	end })
	rune({ corners = 3, skip = 1, phase = o.power == 2 and 0.25 or 0.75, spin = 1.6, color = p.edge, life = time + 0.12, alive = o.alive, r = function(k)
		return (big and 2.1 or 1.5) * (1 - 0.35 * k)
	end, at = function()
		local tip = o.tip()
		return CFrame.lookAt(tip, tip + o.look())
	end })
end

-- Попадание: вспышка, лучи звездой, осколки проходят сквозь врага, руна раскрывается и рвётся
local function staffBurst(at, dir, big, miss)
	local p = PAL.mage
	local cf = CFrame.lookAt(at, at + dir, math.abs(dir.Y) > 0.95 and Vector3.xAxis or UP)
	flash(at, p, big and 2.3 or miss and 1.1 or 1.7)
	local function open(k)
		return 0.5 + (big and 3.4 or miss and 1 or 2.5) * Fx.out(k)
	end
	Fx.arc({ cf = cf * CFrame.Angles(math.rad(90), 0, 0), r = 0.4, r1 = open(1), from = 0, to = 350, width = big and 0.55 or 0.4, color = p.main, core = p.core, life = 0.4, draw = 0.01, tail = 0.5, thin = true })
	if miss then
		return
	end
	local count = Fx.n(big and 8 or 5)
	local turn = Fx.rand(0, 6.28)
	for i = 1, count do
		local a = turn + i / count * 2 * math.pi
		local out = cf:VectorToWorldSpace(Vector3.new(math.cos(a), math.sin(a), -0.35))
		Fx.blade({ a = at + out * 0.3, b = at + out * (big and 5 or 3.6) * Fx.rand(0.75, 1.1), width = big and 0.75 or 0.55, color = i % 2 == 0 and p.edge or p.accent, life = 0.32, draw = 0.25, tail = 0.3, thin = true })
	end
	for i = 0, big and 1 or 0 do
		rune({ corners = 3, skip = 1, phase = 0.25 + i * 0.5, spin = 0.9, width = 0.2, color = i == 0 and p.edge or p.accent, life = big and 0.5 or 0.36, r = open, at = function()
			return cf
		end })
	end
	-- осколки кристалла летят дальше по ходу выстрела
	for i = 1, Fx.n(big and 8 or 4) do
		local v = cf:VectorToWorldSpace(Vector3.new(Fx.rand(-0.55, 0.55), Fx.rand(-0.2, 0.6), -1)) * Fx.rand(4, big and 9 or 7)
		local size, spin = Fx.rand(0.2, 0.38), Fx.rand(-9, 9)
		Fx.solid({ color = i % 2 == 0 and p.accent or VIOLET, life = Fx.rand(0.35, 0.55), step = function(k, t)
			local pos = at + v * Fx.out(k) - UP * (9 * t * t)
			return CFrame.lookAt(pos, pos + v) * CFrame.Angles(spin * t, 0, math.pi / 4), Vector3.new(size, size, size * 2.6) * (1 - k * 0.8), k * 0.5
		end })
	end
	Fx.sparks(at, p.accent, big and 14 or 7, big and 18 or 13)
	if big then
		Fx.light(at, p.main, 18, 0.35)
		scatter(at, 1.5, 9, p, 0.05, 9)
	end
end

-- Выстрел: гранёное ядро и три нити, которые вьются за ним. power — 1, 2 обычные, 3 крупнее; miss — улетел в пустоту
function Show.staffShot(from, to, power, miss)
	local d = to - from
	if d.Magnitude < 0.5 then
		return
	end
	local p = PAL.mage
	local big, len, dir = power == 3, d.Magnitude, d.Unit
	local flight = len / Show.STAFF_SPEED
	local size = big and 1.6 or 1.15
	local cf = CFrame.lookAt(from, to, math.abs(dir.Y) > 0.95 and Vector3.xAxis or UP)
	local function head(t)
		return cf * CFrame.new(0, 0, -math.min(len, t * Show.STAFF_SPEED))
	end
	flash(from, p, big and 1.6 or 1.1)
	Fx.sparks(from, p.edge, big and 8 or 4, 6)
	Fx.solid({ shape = Enum.PartType.Ball, color = p.core, life = flight, step = function(_, t)
		return head(t), Vector3.one * size, 0
	end })
	Fx.solid({ color = VIOLET, life = flight, step = function(_, t) -- грани вращаются вокруг ядра
		return head(t) * CFrame.Angles(t * 14, 0.6, t * 22), Vector3.one * (size * 0.9), 0.55
	end })
	-- хвост: нити расходятся от ядра назад, после попадания догоняют его
	local long, life = big and 10 or 7, flight + 0.09
	local function comet(u) -- шире всего у ядра, назад сходит на нет
		return u ^ 0.8 * math.min(1, (1 - u) * 6 + 0.35)
	end
	local function strand(width, color, core, wide, phase)
		Fx.stroke({ n = Fx.isLite() and 3 or 5, shape = comet, hold = true, thin = true, width = width, color = color, core = core, life = life,
			f = curve(function(s, k)
				local run = k * life * Show.STAFF_SPEED
				local front, back = math.min(len, run), math.clamp(run - long, 0, len)
				local z = back + (front - back) * s
				local r, a = wide * (1 - s) ^ 0.7, phase + z * 0.75
				return cf * Vector3.new(math.cos(a) * r, math.sin(a) * r, -z)
			end) })
	end
	strand(big and 2.2 or 1.6, p.main, p.core, 0, 0)
	local count = Fx.n(3)
	for i = 1, count do
		strand(big and 0.75 or 0.55, i % 3 == 0 and VIOLET or i % 2 == 0 and p.accent or p.edge, false, big and 1.3 or 0.85, i / count * 2 * math.pi)
	end
	Fx.after(flight, function()
		staffBurst(to, dir, big, miss)
	end)
end

-- Нить от заряда ко второму и третьему задетому: выходит вместе с зарядом и отгибается к своей цели.
-- main — куда летит сам заряд
function Show.staffFork(from, main, to)
	local d = to - from
	if d.Magnitude < 0.5 then
		return
	end
	local p = PAL.mage
	local ahead = main - from
	-- сначала идёт рядом с зарядом, потом сворачивает к своей цели
	local bend = from + (ahead.Magnitude > 0.1 and ahead.Unit or d.Unit) * (d.Magnitude * 0.45)
	local flight, long = d.Magnitude / Show.STAFF_SPEED, 6 / d.Magnitude
	local life = flight + 0.09
	Fx.stroke({ n = Fx.isLite() and 3 or 4, hold = true, thin = true, width = 0.6, color = p.accent, core = p.core, life = life, shape = function(u)
		return u ^ 0.8 * math.min(1, (1 - u) * 6 + 0.35)
	end, f = curve(function(s, k)
		local run = k * life / flight
		local front, back = math.min(1, run), math.clamp(run - long, 0, 1)
		local u = back + (front - back) * s
		return from:Lerp(bend, u):Lerp(bend:Lerp(to, u), u)
	end) })
	Fx.after(flight, function()
		flash(to, p, 1.1)
		if not Fx.isLite() then
			Fx.fountain({ center = to, r = 1.6, count = 4, width = 0.35, colors = { p.edge, p.accent }, life = 0.35, thin = true })
			Fx.sparks(to, p.accent, 5, 11)
		end
	end)
end

-- Враг ещё искрит тайной силой: вокруг него гаснут две петли, вверх уходят искры. Новое попадание начинает заново.
-- Погиб, пока искрил, — рассыпается в светлую пыль. follow() — где он (nil — исчез), dead() — погиб ли
local embers = setmetatable({}, { __mode = "k" })
function Show.staffEmber(target, o)
	local p = PAL.mage
	local id = {}
	embers[target] = id
	local r, life = o.r or 2, o.power >= 1.5 and 1.6 or 1.1
	local last = o.follow()
	local function alive()
		return embers[target] == id and o.follow() ~= nil and not o.dead()
	end
	local function at()
		last = o.follow() or last
		return CFrame.new(last)
	end
	for i = 0, Fx.isLite() and 0 or 1 do
		Fx.arc({ at = at, r = r, r1 = r * 0.9, from = i * 180, to = i * 180 + 200, tilt = i == 0 and 28 or -34, spin = i == 0 and 420 or -360, width = 0.5, color = i == 0 and p.edge or p.accent, thin = true, life = life, hold = true, alive = alive })
	end
	local function tick(t, wait)
		Fx.after(wait, function()
			if embers[target] ~= id then
				return
			elseif o.dead() or not o.follow() then
				embers[target] = nil
				Fx.ring({ center = Fx.ground(last), r = r * 1.4, r1 = r * 0.3, width = 0.5, color = p.edge, life = 0.45 })
				Fx.leaves({ center = last, pal = p, count = 14, spread = r * 0.6, high = 1.5, speed = 5, rise = 5, size = 0.6 })
				Fx.sparks(last, p.accent, 10, 8)
			elseif t < life then
				at()
				Fx.leaves({ center = last - UP, pal = p, count = 4, points = 2, spread = r, high = 2, speed = 2, rise = 5, size = 0.4 * (1 - t / life) + 0.2 })
				tick(t + 0.22, 0.22)
			else
				embers[target] = nil
			end
		end)
	end
	tick(0.12, 0.12)
end

return Show
