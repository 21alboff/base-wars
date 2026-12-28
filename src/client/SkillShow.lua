-- ModuleScript "SkillShow" -> StarterPlayerScripts.Client
-- Постановка каждой способности и каждого удара: что вспыхивает, что летит, что остаётся (рисует StrikeFx).
-- Просьба ilias по ролику 22.12. Общий приём: замах — вспышка — купол или серп — осколки и ленты — затухание.
-- У каждого класса своя палитра: у мага голубое с розовым, у Лиходея зелёное с золотом, у Повелителя мёртвых
-- лиловое с могильной зеленью. Только картинка: урон, зоны и время считает сервер.
--
-- Show.play("mage.W.A", c). c: cf — рамка героя (взгляд по горизонтали), center — точка на земле, r — радиус зоны,
-- from, to — концы луча или рывка, dur — сколько длится, follow() — где герой или цель сейчас, alive() — жив ли эффект.
-- Show.strike(класс, удар, cf, who): удар 1, 2, 3 серии. who (и c.who) — чей: игрок или фигура бота, нужно звуку.

local Fx = require(script.Parent:WaitForChild("StrikeFx"))
local Blaze = require(script.Parent:WaitForChild("BlazeFx"))

local rgb = Color3.fromRGB
local Show = {}

-- leaf и leaves — чем рассыпается эффект (второй ролик 22.12): у мага и Повелителя лепестки, у Лиходея листья
-- tex — набор картинок «Могильного пламени» (BlazeFx), arc — печати и знаки мага мистики (там же), hot — цвет искр и ядра; dark у Лиходея значит чёрный дым.
-- astral — прежняя палитра мага, на ней облик Арумагуса («Галактика»)
local PAL = {
	mage = { tex = "Mage", arc = true, hot = rgb(238, 205, 255), core = rgb(255, 246, 255), main = rgb(168, 52, 245), edge = rgb(230, 166, 255), accent = rgb(205, 120, 255) },
	rogue = { tex = "Rogue", hot = rgb(232, 196, 255), core = rgb(255, 244, 255), main = rgb(155, 52, 255), edge = rgb(220, 160, 255), accent = rgb(196, 110, 255), dark = rgb(20, 12, 28) },
	necro = { tex = "Necro", hot = rgb(205, 255, 222), core = rgb(242, 255, 244), main = rgb(24, 224, 122), edge = rgb(157, 255, 192), accent = rgb(120, 255, 170) },
	astral = { tex = "Mage", arc = true, hot = rgb(226, 214, 255), core = rgb(240, 232, 255), main = rgb(110, 150, 255), edge = rgb(235, 120, 255), accent = rgb(120, 240, 255), dark = rgb(28, 20, 84), dome = rgb(120, 225, 255),
		leaf = "petal", leaves = { rgb(120, 240, 255), rgb(235, 130, 255), rgb(140, 165, 255) } },
	nebula = { tex = "Mage", arc = true, hot = rgb(250, 205, 255), core = rgb(255, 240, 255), main = rgb(205, 90, 255), edge = rgb(235, 120, 255), accent = rgb(235, 130, 255) }, -- вторая краска Арумагуса
}
Show.PAL = PAL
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
------------------------------------------------------------------
-- Способности. Стиль «Могильное пламя» (выбор ilias 28.12.2026), приёмы — BlazeFx
------------------------------------------------------------------
local cast = {}

-- Кого накрыла зона: точки на земле под врагами рядом. Не накрыла никого — три места по кругу, чтобы зона не была
-- пустой, но не за стеной: c.clear(точка) говорит, видна ли она из середины
local function spots(c, count)
	local list = {}
	for _, p in ipairs(c.foes and c.foes() or {}) do
		if #list < count and Vector3.new(p.X - c.center.X, 0, p.Z - c.center.Z).Magnitude < c.r + 1 then
			table.insert(list, Fx.ground(p))
		end
	end
	if #list > 0 then
		return list
	end
	local turn = Fx.rand(0, 6.28)
	for i = 1, math.min(count, 3) do
		for _, far in ipairs({ 0.6, 0.3 }) do
			local at = Fx.ground(around(c.center, turn + i * 2.1, c.r * far))
			if not c.clear or c.clear(at) then
				table.insert(list, at)
				break
			end
		end
	end
	return list
end

local function sideOf(d)
	local side = d:Cross(UP)
	return side.Magnitude > 0.1 and side.Unit or Vector3.xAxis
end

-- Дуга полёта от a к b: bend — выгиб вбок, high — вверх
local function flight(a, b, bend, high, time)
	local d = b - a
	local m = a:Lerp(b, 0.5) + sideOf(d) * bend + UP * high
	return function(t)
		local k = math.clamp(t / time, 0, 1)
		return a:Lerp(m, k):Lerp(m:Lerp(b, k), k)
	end
end

-- МАГ. Скачок: тело уходит в печать, сгусток магии пролетает дугой и бьёт в землю
cast["mage.Q.A"] = function(c)
	local p = PAL.mage
	local r, hit = c.r, 0.18
	if c.from then
		local a, b = c.from, up(c.center, 2.2)
		local foot = Fx.ground(a)
		Blaze.glint(a, p, 5)
		Blaze.arcs(a, 7, 0.28)
		Blaze.puff(a, p, 4.4, { count = 2, spread = 0.6, life = 0.7, rise = 2 })
		Blaze.sparks(a, p, 16, 14)
		Blaze.scar(foot, 6, p, 1.2)
		local fly = flight(a, b, 0, 3.5, hit)
		Blaze.orb(fly, 4.4, hit, { main = true, open = 0.03 })
		Blaze.trail(fly, hit, p, { size = 2.4, every = 70, tail = 0.45, rise = 0.2 })
		for i = 0, 2 do -- знаки тянутся от места, где он стоял, за сгустком
			Blaze.arc(a, fly, 2.6, 0.2, i * 0.05)
		end
	end
	Blaze.hit(up(c.center, 1), p, 1.5, { delay = hit, count = 46 })
	Blaze.arcs(up(c.center, 1.4), r * 1.9, 0.34, { delay = hit })
	Blaze.slam(c.center, r, p, { delay = hit, rocks = 14 })
	Blaze.edge(c.center, r, p, 0.9, { delay = hit })
	for i = 0, 6 do -- цепочки знаков бегут от середины к краю по земле
		local a = i * 0.9 + Fx.rand(-0.2, 0.2)
		Blaze.arc(up(c.center, 1.2), up(Fx.ground(around(c.center, a, r * Fx.rand(0.75, 1))), 0.25), 2, 0.18, hit + 0.02 + i * 0.035)
	end
	for i = 0, 3 do
		Blaze.puff(up(Fx.ground(around(c.center, i * 1.6, r * 0.45)), 0.9), p, 3.8, { delay = hit + i * 0.02, life = 1, rise = 2.2, alpha = 0.85 })
	end
	Blaze.embers(c.center, r * 0.8, 1.2, p, { delay = hit + 0.1 })
end

-- Магический щит: почти прозрачная оболочка, по ней плывут знаки, под ногами печать. В конце лопается
cast["mage.Q.B"] = function(c)
	local p = PAL.mage
	local ground = Fx.ground(c.follow())
	local function at()
		return c.follow()
	end
	Blaze.glint(c.follow(), p, 6)
	Blaze.arcs(at, 9, 0.35)
	Blaze.wave(ground, 7, p)
	Blaze.dust(ground, 2.4, { count = 6 })
	Blaze.scar(ground, 8.5, p, math.min(1.8, c.dur))
	Blaze.shell(at, 9, c.dur, { alive = c.alive, main = true, open = 0.22, close = 0.12, burst = true })
	-- вторая оболочка идёт с другого кадра и чуть меньше: знаки не повторяют друг друга
	Blaze.shell(at, 8.4, c.dur, { alive = c.alive, open = 0.3, close = 0.12, alpha = 0.55, turn = 120, z = -0.6 })
	Blaze.embers(ground, 3.4, c.dur, p, { alive = c.alive, at = function()
		return c.follow() - UP * 2.6
	end })
	local function crackle(left) -- короткая цепочка знаков по оболочке или с неё в землю
		if left <= 0 or (c.alive and not c.alive()) then
			return
		end
		local a, h = Fx.rand(0, 6.28), Fx.rand(-0.1, 0.8)
		local function on(da, y)
			local q = math.sqrt(1 - y * y) * 4.15
			return function()
				return c.follow() + Vector3.new(math.cos(a + da) * q, y * 4.15, math.sin(a + da) * q)
			end
		end
		if Fx.rand(0, 1) < 0.4 then
			Blaze.arc(on(0, -0.2), Fx.ground(c.follow() + Vector3.new(math.cos(a) * 5.4, 0, math.sin(a) * 5.4)), 1.5, 0.16)
		else
			Blaze.arc(on(0, h), on(Fx.rand(0.6, 1), math.clamp(h + Fx.rand(-0.5, 0.4), -0.6, 0.95)), 1.7, 0.17)
		end
		Fx.after(0.2, function()
			crackle(left - 0.2)
		end)
	end
	crackle(c.dur - 0.2)
	Fx.after(math.max(0, c.dur - 0.08), function()
		if not c.alive or c.alive() then
			Blaze.sparks(c.follow(), p, 40, 20)
			Blaze.arcs(c.follow(), 10, 0.25)
			Blaze.puff(c.follow(), p, 5, { life = 0.6, alpha = 0.6 })
			Blaze.wave(Fx.ground(c.follow()), 6, p)
		end
	end)
end

-- Искажение реальности: в точке открывается чёрная дыра, земля рвётся, глыбы висят и ползут к ней по спирали
cast["mage.W.A"] = function(c)
	local p = PAL.mage
	local center, r = c.center, c.r
	if c.from then
		local fly = flight(up(c.from, 2.5), up(center, 5.4), 0, 3, 0.16)
		Blaze.orb(fly, 3.4, 0.16, { open = 0.03 })
		Blaze.trail(fly, 0.16, p, { size = 1.8, every = 70, tail = 0.4 })
	end
	local t0, hold = 0.14, 1.9
	local eye = up(center, 5.4)
	Blaze.glint(eye, p, 9, t0)
	Blaze.arcs(eye, r * 1.1, 0.25, { delay = t0, alpha = 0.7 }) -- печать меньше круга: под ней видны враги и красные метки опасности
	Blaze.scar(center, r * 2.2, p, hold + 0.5, { delay = t0, cool = 0.75 })
	Blaze.border(center, r, p, hold, { delay = t0 })
	Blaze.dust(center, r * 0.6, { delay = t0, count = 9 })
	Blaze.wave(center, r * 1.1, p, { delay = t0 })
	Blaze.slabs(center, r * 0.72, 9, hold - 0.2, { delay = t0 + 0.05, size = r * 0.12 })
	Blaze.hole(function()
		return eye
	end, function(t)
		return r * (1.4 - 0.35 * Fx.out(math.clamp((t - 0.4) / 0.4, 0, 1)))
	end, hold, { delay = t0 + 0.05, main = true, open = 0.3, close = 0.22 })
	-- глыбы поднимаются и медленно сходятся по спирали, в конце падают
	for i = 1, Fx.n(12) do
		local a, far, high, size, spin = i * 2.4, r * Fx.rand(0.35, 0.9), Fx.rand(1.6, 5.6), Fx.rand(0.35, 1), Fx.rand(-2, 2)
		Fx.mesh({ kind = "Fx_Rock" .. (i % 3 + 1), color = Blaze.EARTH[i % 3 + 1], material = Enum.Material.Slate, life = hold + 0.25, delay = t0 + 0.05 + i * 0.015, step = function(_, t)
			local g, drop = Fx.out(t / 0.7), math.clamp((t - hold + 0.15) / 0.4, 0, 1)
			local q = around(center, a + t * 1.1 + 0.4 * t * t, far * (1 - 0.4 * math.clamp(t / hold, 0, 1)))
			return CFrame.new(q.X, center.Y + (high * g + 0.25 * math.sin(t * 3 + i)) * (1 - drop * drop), q.Z) * CFrame.Angles(t * spin, t * 1.3, i), size, 0
		end })
	end
	-- тёмный дым с земли закручивается к дыре
	for i = 0, Fx.n(4) - 1 do
		local phase = i * 1.57
		Blaze.trail(function(t)
			local k = (t * 0.7 + i * 0.25) % 1
			return up(around(center, phase + t * 5, r * (0.95 - 0.75 * k)), 0.6 + 3 * k * k)
		end, hold - 0.1, p, { size = r * 0.42, every = 18, tail = 0.8, delay = t0 + 0.05, alpha = 0.65, emission = 0.1, soft = true })
	end
	for i = 1, Fx.n(13) do -- из дыры в землю тянутся цепочки знаков
		local a = i * 2.4 + Fx.rand(-0.4, 0.4)
		local foot = Fx.ground(around(center, a, r * Fx.rand(0.45, 0.98)))
		local wait = t0 + 0.12 + i * hold / 15
		Blaze.arc(eye, up(foot, 0.2), 2.6, 0.18, wait)
		Blaze.sparks(up(foot, 0.3), p, 5, 9, UP, wait)
	end
	Blaze.embers(center, r * 0.9, hold, p, { delay = t0, count = 3, rise = 6 })
	Fx.after(t0, function()
		Blaze.light(up(center, 3), p.main, r * 3, hold)
	end)
	Blaze.hit(eye, p, 1.4, { delay = t0 + hold, count = 40 })
	Blaze.arcs(eye, r * 1.1, 0.25, { delay = t0 + hold, alpha = 0.7 })
	Blaze.dust(center, r * 0.5, { delay = t0 + hold + 0.1, count = 6 })
end

-- Астральная стрела: луч плазмы пробивает всю линию, рвётся на жгуты, на земле остаётся остывающая борозда
cast["mage.W.B"] = function(c)
	local p = PAL.mage
	local a, b = c.from, c.to
	local d = b - a
	if d.Magnitude < 1 then
		return
	end
	local dir = d.Unit
	local side = sideOf(dir)
	local time = 0.1
	Blaze.glint(a + dir * 1.6, p, 7)
	Blaze.arcs(a + dir * 1.6, 6, 0.25)
	Blaze.puff(a + dir * 1.6, p, 3.6, { count = 2, spread = 0.5, life = 0.6 })
	Blaze.lance(a + dir * 1.2, b, 7, 0.62, { draw = time }) -- сервер бьёт полосу шириной 7 (отчёт dot 423)
	-- знаки бегут рядом с лучом, на них видно ширину удара
	local n = Fx.n(math.clamp(math.floor(d.Magnitude / 5), 2, 6))
	for i = 1, n do
		local s = side * (i % 2 == 0 and 2.8 or -2.8)
		local k0, k1 = (i - 1) / n, math.min(1, (i + 0.4) / n)
		Blaze.arc(a:Lerp(b, k0) + dir * 1.5 + s * 0.5, a:Lerp(b, k1) + s, 2.4, 0.26, k0 * time + 0.02)
	end
	for i = 1, n do -- за лучом остаётся дым, с него сыплются искры
		local at = a:Lerp(b, (i - 0.3) / n)
		Blaze.puff(at, p, 2.8, { delay = 0.1 + i * 0.02, life = 0.9, rise = 1.6, alpha = 0.6, spread = 0.5 })
		Blaze.sparks(at, p, 7, 13, dir + UP * 0.5, i / n * time)
	end
	local ga, gb = Fx.ground(a + dir * 2), Fx.ground(b)
	if (gb - ga).Magnitude < 60 and math.abs(ga.Y - gb.Y) < 4 then
		Blaze.gash(ga, gb, p, 1.6, { width = 4.6 })
	end
	Blaze.hit(b, p, 1.4, { delay = time, dir = dir })
	Blaze.arcs(b, 6.5, 0.28, { delay = time })
	for i = 1, 3 do
		Blaze.dust(Fx.ground(a:Lerp(b, i / 3.4)), 1.6, { count = 3, delay = time * i / 3 })
	end
end

-- Мистическое затмение: над героем встаёт чёрная дыра с раскалённым диском, вокруг неё ходят шары плазмы
cast["mage.W.C"] = function(c)
	local p = PAL.mage
	local center = Fx.ground(c.follow())
	-- раскрывается большой, а через секунду уходит вверх и сжимается: с камерой за спиной она закрывала врагов
	local function away(t)
		return Fx.out(math.clamp((t - 0.75) / 0.6, 0, 1))
	end
	local function sun(t)
		return c.follow() + UP * (6.6 * Fx.out(t / 0.35) + 1.9 * away(t) + 0.2 * math.sin(t * 2))
	end
	Blaze.wave(center, c.r, p, { life = 0.7 })
	Blaze.scar(center, 11, p, 1.8)
	Blaze.dust(center, 4, { count = 9 })
	Blaze.glint(up(center, 8), p, 10, 0.2)
	Blaze.arcs(up(center, 8), 8, 0.3, { delay = 0.2, alpha = 0.7 })
	for i = 0, 4 do -- знаки с земли поднимают её вверх
		Blaze.arc(up(around(center, i * 1.26, 3.6), 0.2), sun, 3.2, 0.2, 0.04 + i * 0.05)
	end
	Blaze.hole(sun, function(t)
		return 10 - 5 * away(t)
	end, c.dur, { alive = c.alive, main = true, open = 0.4, close = 0.2 })
	local function pulse(left) -- с диска срываются знаки
		if left <= 0 or (c.alive and not c.alive()) then
			return
		end
		local a = Fx.rand(0, 6.28)
		Blaze.arc(sun(2), sun(2) + Vector3.new(math.cos(a) * 3, Fx.rand(-1.4, 1), math.sin(a) * 3), 1.5, 0.17)
		Fx.after(0.3, function()
			pulse(left - 0.3)
		end)
	end
	Fx.after(1.4, function()
		pulse(c.dur - 1.7)
	end)
	local count = c.orbs or 3
	for i = 0, count - 1 do
		local phase = i / count * 2 * math.pi
		local function orb(t)
			local a = phase + math.rad(150) * t
			return c.follow() + Vector3.new(-math.sin(a) * 4.5, 3.4 + 0.3 * math.sin(t * 3 + i), -math.cos(a) * 4.5)
		end
		Blaze.orb(orb, 3, c.dur, { alive = c.alive, main = true, open = 0.3 })
		Blaze.trail(orb, c.dur - 0.2, p, { size = 1.2, every = 20, tail = 0.4, alive = c.alive, alpha = 0.55, emission = 0.4 })
	end
	Blaze.embers(center, 8, c.dur, p, { alive = c.alive, at = function()
		return c.follow() - UP * 2.6
	end })
end

-- Выстрел затмения: сгусток плазмы по дуге и попадание
cast["mage.W.C.shot"] = function(c)
	local p = PAL.mage
	local time = 0.16
	local from = up(c.from, 1)
	local fly = flight(from, c.to, Fx.rand(-3, 3), 3, time)
	Blaze.orb(fly, 2.8, time, { open = 0.02 })
	Blaze.trail(fly, time, p, { size = 1.5, every = 60, tail = 0.35, alpha = 0.6 })
	Blaze.arc(from, fly, 1.8, time)
	Blaze.hit(c.to, p, 0.8, { delay = time, count = 14 })
	Blaze.arcs(c.to, 4, 0.2, { delay = time })
end

-- Призыв копий: из мага вырываются сгустки плазмы, каждый бьёт туда, где встанет копия.
-- c.places — места копий { вправо, назад } (Config.HeroClasses.mage.R.A.places)
cast["mage.R.A"] = function(c)
	local p = PAL.mage
	local center = Fx.ground(c.follow())
	Blaze.hit(c.follow(), p, 1.5, { count = 34 })
	Blaze.arcs(c.follow(), 11, 0.35)
	Blaze.slam(center, 7, p)
	Blaze.embers(center, 8, 1.4, p, { count = 3 })
	for _, place in ipairs(c.places or {}) do
		local a = c.cf.Position
		local b = (c.cf * CFrame.new(place[1], 0, place[2])).Position
		local foot = Fx.ground(b)
		local fly = flight(a, b, 0, 5, 0.22)
		Blaze.orb(fly, 4, 0.22, { open = 0.03 })
		Blaze.trail(fly, 0.22, p, { size = 2, every = 60, tail = 0.45, alpha = 0.7 })
		Blaze.arc(a, fly, 2.6, 0.22)
		Blaze.glint(b, p, 5, 0.22)
		Blaze.scar(foot, 6, p, 1.4, { delay = 0.22 })
		Blaze.dust(foot, 1.7, { delay = 0.22, count = 5 })
		Blaze.arcs(up(foot, 2.6), 6.5, 0.3, { delay = 0.22 }) -- печать раскрывается, из неё выходит копия
		for i = 0, 2 do
			Blaze.puff(up(foot, 0.8 + i * 1.6), p, 3, { delay = 0.22 + i * 0.06, life = 0.8, rise = 1.6, alpha = 0.75 })
		end
		Blaze.sparks(up(foot, 2.5), p, 14, 13, nil, 0.3)
	end
end

-- Копия уходит: тело гаснет в печати. c.center — где она стояла
cast["mage.R.A.end"] = function(c)
	local p = PAL.mage
	Blaze.glint(up(c.center, 2.6), p, 4)
	Blaze.arcs(up(c.center, 2.6), 6.5, 0.3)
	for i = 0, 2 do
		Blaze.puff(up(c.center, 1 + i * 1.5), p, 2.8, { delay = i * 0.04, life = 0.8, rise = 3, alpha = 0.7 })
	end
	Blaze.sparks(up(c.center, 2.5), p, 22, 12)
end

-- Арумагус (облик «Галактика», выбор ilias): маг стягивает ману, и из шара встаёт исполин из сгустков. Тело рисует FormShow
-- из модели Ult_Arumagus, тогда c.body. Модель не приехала — вместо тела шар с кольцами. Голубое пламя вперемешку с фиолетовым.
-- c.energy() 0..1 — накопленный запас: с ним искрит чаще. Живёт, пока c.alive()
cast["mage.R.B"] = function(c)
	local p, q = PAL.astral, PAL.nebula
	local ground = Fx.ground(c.follow())
	if not c.late then -- увидел облик посреди срока: вспышки превращения уже не было
		Blaze.glint(c.follow(), p, 14)
		Blaze.slam(ground, 8, p, { life = 2.2 })
		Blaze.sparks(c.follow(), q, 24, 20)
		for i = 1, Fx.n(8) do
			local a = i / Fx.n(8) * 6.283
			Blaze.puff(up(around(ground, a, 2.4), 1 + i % 4 * 1.8), i % 2 == 0 and p or q, 4.4, { delay = i * 0.03, life = 1, rise = 5 })
		end
		for i = 0, 3 do
			Blaze.trail(function(t)
				return around(ground, i * 1.57 + t * 7, 4.5 - t * 2.5, 0.6 + t * 9)
			end, 0.9, i % 2 == 0 and p or q, { size = 2.6, every = 26, tail = 0.5, alpha = 0.75 })
		end
		if c.body then
			Fx.after(0.95, function() -- ступни встали на землю
				if c.alive() then
					Blaze.slam(Fx.ground(c.follow()), 6.5, p)
				end
			end)
		end
	end
	local start = os.clock()
	local seen = 0
	local function size() -- растёт плавно, а не ступеньками от каждого удара
		seen += (c.energy() - seen) * 0.08
		return 1 + 0.45 * seen
	end
	local high = c.body and 3.4 or 0.6
	local wide = c.body and 1.6 or 1
	local function at()
		local t = os.clock() - start
		return CFrame.new(c.follow() + Vector3.new(0, high + 0.35 * math.sin(t * 2.6), 0))
	end
	if not c.body then
		local function solid(material, color, d, alpha, wave)
			Fx.solid({ shape = Enum.PartType.Ball, material = material, color = color, life = c.dur, delay = 0.12, alive = c.alive, step = function(_, t)
				return at(), Vector3.one * (d * size() * Fx.out(t / 0.25) * (1 + 0.06 * math.sin(t * wave))), alpha
			end })
		end
		solid(Enum.Material.Neon, p.core, 2.3, 0, 9)
		solid(Enum.Material.Neon, p.main, 3.2, 0.72, 7)
		solid(Enum.Material.ForceField, p.edge, 4.6, 0.05, 5)
		for i = 0, 2 do -- кольца крутятся в трёх плоскостях
			Fx.arc({ at = at, r = 2.7 + i * 0.35, from = 0, to = 250, tilt = 25 + i * 60, pitch = i * 40, spin = (i % 2 == 0 and 1 or -1) * (260 - i * 40) * c.dur, width = 0.5 - i * 0.08,
				color = i == 1 and p.edge or p.accent, life = c.dur, delay = 0.15, hold = true, thin = i > 0, alive = c.alive })
		end
	end
	-- два огонька кружат и тянут за собой пламя
	for i = 0, 1 do
		Blaze.trail(function(t)
			local a = i * math.pi + t * 2.4
			return (at() * CFrame.new(math.cos(a) * 2.7 * wide * size(), 1.3 * wide * math.sin(a * 1.3 + i), math.sin(a) * 2.7 * wide * size())).Position
		end, c.dur, i == 0 and p or q, { size = 1.5, every = 9, tail = 0.6, alpha = 0.6, delay = 0.3, alive = c.alive })
	end
	-- пламя у ступней и разряды в землю: с полным запасом вдвое чаще
	local function spark()
		if c.alive() then
			local from = at().Position
			local a = Fx.rand(0, 6.28)
			local foot = Fx.ground(around(from, a, Fx.rand(2.5, 4.5) * wide))
			local pal = Fx.rand(0, 1) < 0.5 and p or q
			Blaze.bolt(from, foot, pal, 0.5 * wide, 0.22)
			Blaze.puff(up(foot, 0.6), pal, 2.2, { life = 0.6, alpha = 0.6, rise = 3 })
			Fx.after(0.6 - 0.32 * c.energy(), spark)
		end
	end
	Fx.after(0.8, spark)
end

-- Шаг исполина. c.center
cast["mage.R.B.step"] = function(c)
	Blaze.dust(c.center, 1.5, { count = 3, alpha = 0.4, life = 0.9 })
	Blaze.puff(up(c.center, 0.5), PAL.astral, 2, { life = 0.45, alpha = 0.5 })
	Blaze.sparks(up(c.center, 0.3), PAL.astral, 5, 8)
end

-- Луч: держится, пока герой бьёт, концы едут за ним. c.from(), c.to(), c.size — толщина (исполин бьёт из груди)
cast["mage.R.B.beam"] = function(c)
	local p, q = PAL.astral, PAL.nebula
	local size = c.size or 1
	local function reach(t)
		local a, b = c.from(), c.to()
		return a, a:Lerp(b, math.max(0.02, Fx.out(t / 0.12)))
	end
	-- поток магии со знаками и рваные пряди вокруг. Кадры не меняются: мельканием он походил бы на молнию
	for i, w in ipairs({ 4.2, 5.4 }) do
		Fx.ray({ tex = { i == 1 and Blaze.TEX.FxMage_Beam1 or Blaze.TEX.FxMage_Beam3 }, life = c.dur, alive = c.alive, emission = 0.45, bright = 2.2, z = 0.1 * i, main = i == 1, step = function(k, t)
			local a, b = reach(t)
			return a, b, w * size * (1 + 0.1 * math.sin(t * 31 + i)), (i == 1 and 1 or 0.7) * math.min(1, (1 - k) * 9)
		end })
	end
	Blaze.arc(c.from, function(t)
		return select(2, reach(t))
	end, 4 * size, c.dur, 0, { alive = c.alive })
	Blaze.orb(c.from, 4.4 * size, c.dur, { alive = c.alive })
	-- два языка пламени вьются вокруг луча и бегут вперёд
	for i = 0, 1 do
		Blaze.trail(function(t)
			local a, b = c.from(), c.to()
			local w = i * math.pi + t * 17
			return CFrame.lookAt(a, b) * Vector3.new(math.cos(w) * 0.9 * size, math.sin(w) * 0.9 * size, -(b - a).Magnitude * ((t * 3.2 + i * 0.5) % 1))
		end, c.dur, i == 0 and p or q, { size = 1.7 * size, every = 40, tail = 0.3, alpha = 0.8, alive = c.alive })
	end
	local n = 0
	local function tip()
		if c.alive() then
			n += 1
			Blaze.hit(c.to(), n % 2 == 0 and q or p, 0.85, { count = 8 })
			Fx.after(0.16, tip)
		end
	end
	Fx.after(0.1, tip)
end

-- Волна энергии: удар в землю, вал пламени и молнии
cast["mage.R.B.nova"] = function(c)
	local p, q = PAL.astral, PAL.nebula
	Blaze.hit(up(c.center, 2), p, 2.4, { count = 36 })
	Blaze.arcs(up(c.center, 2.5), c.r * 1.2, 0.4)
	Blaze.slam(c.center, c.r * 0.7, p, { life = 2.4, rocks = 14 })
	Blaze.wave(c.center, c.r, p, { life = 0.6 })
	Blaze.wave(c.center, c.r * 0.9, q, { life = 0.65, delay = 0.08, y = 0.8 })
	local n = Fx.n(10)
	for i = 1, n do
		local a = i / n * 6.283
		local pal = i % 2 == 0 and p or q
		local fly = flight(up(c.center, 1), up(Fx.ground(around(c.center, a, c.r * 0.92)), 1), 0, 1, 0.3)
		Blaze.trail(fly, 0.3, pal, { size = 2.8, every = 26, tail = 0.55, alpha = 0.85 })
		if i % 2 == 0 then
			Blaze.bolt(up(c.center, 3), up(Fx.ground(around(c.center, a + 0.3, c.r * 0.95)), 0.6), pal, 0.7, 0.3, 0.05)
		end
	end
	Fx.after(0, function()
		Blaze.light(up(c.center, 3), p.main, c.r * 2.4, 0.5)
	end)
end

-- Выкачивание: земля раскалена, туман ползёт внутрь, пока тянутся нити
cast["mage.R.B.field"] = function(c)
	local q = PAL.nebula
	Blaze.border(c.follow(), c.r, q, c.dur, { alive = c.alive, at = function()
		local pos = c.follow()
		return CFrame.new(pos.X, pos.Y - 2.6, pos.Z)
	end })
	for i = 0, 3 do
		Blaze.trail(function(t)
			local k = (t * 0.9 + i * 0.25) % 1
			return around(c.follow(), i * 1.57 + t * 2.5, c.r * (1 - k * 0.85), -2 + 2.5 * k)
		end, c.dur, i % 2 == 0 and q or PAL.astral, { size = 2.2, every = 14, tail = 0.5, alpha = 0.6, alive = c.alive })
	end
end

-- Нить: сила бежит от врага к сгустку
cast["mage.R.B.drain"] = function(c)
	local q = PAL.nebula
	local fly = flight(c.from, c.to, Fx.rand(-3, 3), 3, 0.45)
	Blaze.trail(fly, 0.45, q, { size = 1.7, every = 34, tail = 0.35, alpha = 0.85 })
	Blaze.orb(fly, 2.6, 0.45, { open = 0.05 })
	Blaze.puff(c.from, q, 2.4, { life = 0.5 })
end

-- Коллапс: сперва всё стягивается к сгустку…
cast["mage.R.B.pull"] = function(c)
	local p, q = PAL.astral, PAL.nebula
	Blaze.wave(c.center, c.r, q, { inward = true, life = c.dur + 0.1 })
	Blaze.hole(function()
		return up(c.center, 4.5)
	end, c.r * 0.9, c.dur + 0.06, { main = true, open = c.dur })
	Blaze.wave(c.center, c.r * 0.8, p, { inward = true, life = c.dur, delay = 0.06, y = 1 })
	for i = 1, Fx.n(10) do
		local a = i * 0.63
		Blaze.trail(function(t)
			local k = math.min(1, t / c.dur) ^ 1.6
			return around(c.center, a + k * 1.6, c.r * 0.95 * (1 - k), 0.8 + 3.4 * k)
		end, c.dur, i % 2 == 0 and p or q, { size = 2.2, every = 26, tail = 0.35, alpha = 0.8 })
	end
end
-- …и взрывается. c.power — накопленная энергия 0..1: чем её больше, тем гуще взрыв
cast["mage.R.B.boom"] = function(c)
	local p, q, power = PAL.astral, PAL.nebula, c.power or 0
	Blaze.glint(up(c.center, 3), p, 18 + 8 * power)
	for i = 0, 2 do
		Blaze.arcs(up(c.center, 3.5), c.r * (1.1 + 0.25 * i), 0.4, { delay = i * 0.07 })
	end
	Blaze.scar(c.center, c.r * 1.9, p, 3)
	Blaze.dust(c.center, c.r * 0.55, { count = 12 })
	Blaze.rocks(c.center, 16, 18, { size = 0.95, r = 2 })
	Blaze.slabs(c.center, c.r * 0.35, 10, 1.1, { size = 1.4 })
	Blaze.sparks(up(c.center, 2), q, 40, 28)
	for i = 0, 1 + math.floor(power * 2 + 0.5) do
		Blaze.wave(c.center, c.r * (1 + i * 0.08), i % 2 == 0 and p or q, { life = 0.7, delay = i * 0.09, y = 0.3 + i * 0.4 })
	end
	local n = Fx.n(10 + math.floor(power * 6))
	for i = 1, n do
		local a = i * 2.4
		local r = c.r * 0.6 * math.sqrt(i / n)
		Blaze.puff(up(around(c.center, a, r), Fx.rand(1, 5)), i % 2 == 0 and p or q, Fx.rand(5, 7.5), { delay = i * 0.012, life = 1.2, rise = 5, speed = 3 })
	end
	for i = 1, Fx.n(4 + math.floor(power * 4)) do
		local a = i * 0.9 + Fx.rand(-0.3, 0.3)
		Blaze.bolt(up(c.center, 4), up(Fx.ground(around(c.center, a, c.r)), 0.5), i % 2 == 0 and q or p, 0.8, 0.4, 0.04)
	end
	Fx.after(0, function()
		Blaze.light(up(c.center, 4), p.main, 40, 0.9)
	end)
end

-- Способности копий: те же, что у мага, но проще и бледнее. Их сразу три, а главным на экране остаётся сам герой
cast["mage.W.A.clone"] = function(c)
	local p = PAL.mage
	Blaze.wave(c.center, c.r, p, { alpha = 0.6 })
	Blaze.scar(c.center, c.r * 1.6, p, 1, { heat = 0.7 })
	Blaze.puff(up(c.center, 1.2), p, c.r * 0.5, { alpha = 0.6 })
	if c.from then
		local fly = flight(up(c.from, 2), up(c.center, 1), 0, 5, 0.14)
		Blaze.trail(fly, 0.14, p, { size = 1.4, every = 50, tail = 0.35, alpha = 0.6 })
	end
end
cast["mage.W.B.clone"] = function(c)
	local p = PAL.mage
	local a, b = c.from, c.to
	if (b - a).Magnitude < 1 then
		return
	end
	Blaze.lance(a, b, 2.8, 0.45)
	for i = 1, Fx.n(5) do
		Blaze.puff(a:Lerp(b, i / 5), p, 1.8, { delay = i * 0.02, life = 0.45, alpha = 0.5 })
	end
	Blaze.hit(b, p, 0.8, { delay = 0.1, count = 8 })
end

-- ЛИХОДЕЙ. Рывок клинка: тень проносится по прямой, за ней чёрный дым, раскалённый разрез в воздухе и на земле
cast["rogue.Q.A"] = function(c)
	local p = PAL.rogue
	local a, b = c.from, c.to
	local d = b - a
	if d.Magnitude < 1 then
		return
	end
	local dir = d.Unit
	local cf = CFrame.lookAt(b, b + Vector3.new(d.X, 0, d.Z))
	Blaze.puff(a, p, 5, { count = 3, spread = 0.9, life = 0.9 })
	Blaze.glint(a, p, 5)
	Fx.slash({ a = a - dir, b = b + dir * 2, width = 4.6, color = Color3.new(1, 1, 1), tex = Blaze.slashSet(p), bright = 2, emission = 0.3, colors = false, spots = 0, life = 0.55, grow = 0.09 })
	Fx.blade({ a = a, b = b + dir * 2, width = 0.7, color = p.edge, core = p.core, life = 0.45, draw = 0.12, tail = 0.4, thin = true })
	local n = Fx.n(math.clamp(math.floor(d.Magnitude / 2), 3, 10))
	for i = 1, n do
		local at = a:Lerp(b, i / n)
		Blaze.puff(at - UP * 0.6, p, 3.6, { delay = i / n * 0.12, life = 0.95, alpha = 0.85, spread = 0.5 })
		if i % 2 == 0 then
			Blaze.sparks(at, p, 5, 13, dir, i / n * 0.12)
		end
	end
	Blaze.gash(Fx.ground(a), Fx.ground(b + dir), p, 1.5, { width = 3.4 })
	-- в конце рывка оборот клинком: удар по всем вокруг
	Blaze.slash(cf, 5.6, 150, -10, p, { y = -0.4, tilt = 6, delay = 0.14 })
	Blaze.slash(cf, 5.2, -30, -190, p, { y = 0.2, tilt = -8, delay = 0.2 })
	Blaze.dust(Fx.ground(b), 2.6, { delay = 0.16 })
	Blaze.hit(b + dir * 2, p, 1.1, { delay = 0.16, dir = dir })
end

-- Дымовая шашка: хлопок, чёрный дым стеной, пока он стоит, внутри мелькают клинки теней
cast["rogue.Q.B"] = function(c)
	local p = PAL.rogue
	local center, r = c.center, c.r
	Blaze.hit(up(center, 1), p, 1.6, { count = 26 })
	Blaze.wave(center, r, p)
	Blaze.dust(center, r * 0.5, { count = 9, color = rgb(70, 62, 80) })
	for i = 0, 8 do
		local a = i * 0.7
		Blaze.puff(up(around(center, a, r * 0.55), 1.6), p, r * 0.75, { delay = i * 0.02, life = 1.3, speed = 3 })
	end
	Blaze.mist(center, r * 0.85, c.dur, { pal = p, count = 4, size = r * 0.72, alpha = 0.72, high = 0.32 })
	Blaze.border(center, r, p, c.dur)
	Blaze.embers(center, r * 0.9, c.dur, p, { count = 2 })
	for i = 1, math.floor((c.dur - 0.5) / 0.42) do
		Fx.after(0.3 + i * 0.42, function()
			local a = Fx.rand(0, 6.28)
			local at = up(around(center, a, r * Fx.rand(0.2, 0.6)), Fx.rand(1.6, 3))
			Blaze.slash(CFrame.new(at) * CFrame.Angles(0, Fx.rand(0, 6.28), 0), 3.4, 70, -70, p, { tilt = Fx.rand(-50, 50), smoke = 2 })
			Blaze.glint(at, p, 2.4)
		end)
	end
end

-- Отравленный клинок: тёмный яд закручивается от ног к лезвию, клинок вспыхивает и чадит
cast["rogue.W.A"] = function(c)
	local p = PAL.rogue
	local feet = Fx.ground(c.follow())
	Blaze.wave(feet, 4.5, p)
	Blaze.scar(feet, 5.5, p, 1.1)
	for i = 0, 1 do
		Blaze.trail(function(t)
			local k = math.min(1, t / 0.36)
			local base = c.follow() - UP * 2.6
			return around(base, i * math.pi + k * 8, 2.7 * (1 - 0.6 * k), 0.4 + 5 * k)
		end, 0.36, p, { size = 1.8, every = 45, tail = 0.6 })
	end
	local function blade(k)
		local cf = c.frame and c.frame() or c.cf
		return (cf * Vector3.new(1.4, -0.4, -1)):Lerp(cf * Vector3.new(1.2, 1, -4), k)
	end
	Fx.after(0.34, function()
		Blaze.hit(blade(1), p, 0.9, { count = 16 })
		for i = 0, 3 do
			Blaze.puff(blade(i / 3), p, 1.8, { delay = i * 0.04, life = 0.6 })
		end
	end)
	for i = 0, 1 do -- капли яда тают на клинке ещё секунду
		Blaze.trail(function(t)
			return blade(0.3 + 0.7 * ((t * 1.7 + i * 0.5) % 1))
		end, 1, p, { size = 0.9, every = 14, tail = 0.6, delay = 0.4, alpha = 0.7, rise = -2 })
	end
end

-- Подсечка: низкий раскалённый серп на всю дальность вспарывает землю, камни летят от героя
cast["rogue.W.B"] = function(c)
	local p = PAL.rogue
	local cf = c.cf
	Blaze.slash(cf, c.r * 1.05, 72, -72, p, { y = -1.9, tilt = 3, delay = 0.05, life = 0.5, smoke = 9 })
	Blaze.slash(cf, c.r * 0.72, -70, 80, p, { y = -1.3, tilt = -4, delay = 0.12, life = 0.42 })
	local hit = Fx.ground(cf * Vector3.new(0, 0, -c.r * 0.55))
	Blaze.scar(hit, c.r * 1.5, p, 1.9, { delay = 0.08 })
	Blaze.wave(hit, c.r * 0.7, p, { delay = 0.08 })
	Blaze.dust(hit, c.r * 0.45, { delay = 0.08, count = 8 })
	Blaze.rocks(hit, 12, 13, { dir = cf.LookVector, delay = 0.08, size = 0.75, r = c.r * 0.35 })
	Blaze.sparks(cf * Vector3.new(0, -1.5, -c.r * 0.6), p, 30, 22, cf.LookVector + UP * 0.35, 0.08)
	Blaze.glint(cf * Vector3.new(0, -1.4, -c.r * 0.6), p, 8, 0.07)
	Fx.after(0.06, function()
		Blaze.light(cf * Vector3.new(0, 0, -3), p.main, 20, 0.45)
	end)
end

-- Чёрная метка: тени рвут жертву тремя когтями, над ней висит чёрное пламя, пока метка держится
cast["rogue.W.C"] = function(c)
	local p = PAL.rogue
	local pos = c.follow()
	local face = c.cf and c.cf.RightVector or Vector3.xAxis
	for i = 0, 2 do
		local s = (i - 1) * 1.5
		Fx.slash({ a = pos + face * (3.2 + s) + UP * 3.8, b = pos + face * (-3.2 + s) - UP * 2.4, width = 2.6, color = Color3.new(1, 1, 1), tex = Blaze.slashSet(p), bright = 2, emission = 0.3, colors = false, spots = 0,
			life = 0.5, delay = i * 0.07, grow = 0.08 })
		Blaze.sparks(pos, p, 8, 15, -face - UP * 0.6, i * 0.07 + 0.05)
	end
	Blaze.hit(pos, p, 1.4, { delay = 0.12 })
	Blaze.puff(pos, p, 4.2, { delay = 0.12, count = 3, spread = 1, life = 1 })
	local start = os.clock()
	local at = function()
		local t = os.clock() - start
		return c.follow() + Vector3.new(0, 5.2 + 5 * (1 - Fx.out(t / 0.4)) + 0.15 * math.sin(t * 3), 0)
	end
	-- метка: тёмное ядро в пламени и кольцо вокруг
	Fx.solid({ shape = Enum.PartType.Ball, material = Enum.Material.SmoothPlastic, color = rgb(8, 4, 14), life = c.dur, alive = c.alive, step = function(k, t)
		return CFrame.new(at()), Vector3.one * math.max(0.05, 0.95 * Fx.out(t / 0.3) * math.min(1, (1 - k) * 12)), 0
	end })
	Blaze.core(at, c.dur - 0.1, p, 3, { alive = c.alive, color = p.main, bright = 2 })
	Blaze.trail(at, c.dur - 0.2, p, { size = 1.8, every = 14, tail = 0.7, alive = c.alive, rise = 6, emission = 0.6 })
	Fx.arc({ at = function()
		return CFrame.new(at())
	end, r = 1.7, from = 0, to = 340, spin = 90 * c.dur, tilt = 12, width = 0.18, color = p.edge, core = false, life = c.dur, hold = true, thin = true, alive = c.alive })
end

-- ПОВЕЛИТЕЛЬ МЁРТВЫХ. Костяная стена: земля трескается вдоль линии, из разлома бьёт зелёное пламя, летят комья
cast["necro.Q.A"] = function(c)
	local p = PAL.necro
	local a, b = c.from, c.to
	local d = b - a
	local mid = a:Lerp(b, 0.5)
	local side = sideOf(d)
	Blaze.gash(a - d * 0.08, b + d * 0.08, p, 2.4, { width = 5 })
	Blaze.glint(up(mid, 1.5), p, 9)
	local n = Fx.n(math.clamp(math.floor(d.Magnitude / 2), 4, 7))
	for i = 1, n do
		local at = Fx.ground(a:Lerp(b, (i - 0.5) / n))
		local late = math.abs(i - (n + 1) / 2) * 0.04
		Blaze.dust(at, 1.5, { count = 3, delay = late })
		Blaze.rocks(at, 3, 7, { delay = late, size = 0.6 })
		Blaze.puff(up(at, 1.2), p, 3, { delay = late, life = 0.8, rise = 5 })
		for s = -1, 1, 2 do
			Blaze.flame(at + side * (s * 0.9), p, Fx.rand(2.2, 3), Fx.rand(1.2, 1.9), { delay = late + 0.05 })
		end
	end
	Blaze.sparks(up(mid, 1), p, 26, 17, UP)
	Blaze.embers(mid, d.Magnitude * 0.5, 2, p)
	Fx.after(0, function()
		Blaze.light(up(mid, 3), p.main, 28, 0.8)
	end)
end

-- Хватка мёртвых: земля раскалывается, вокруг каждого врага из разлома рвутся костяные руки и сжимаются
local STILL = 0.08 -- так часто смотрим, остановился ли схваченный зверь
cast["necro.Q.B"] = function(c)
	local p = PAL.necro
	local center, r = c.center, c.r
	local hold = math.max(0.8, (c.root or 1.3) - 0.35)
	Blaze.scar(center, r * 2.2, p, hold + 1.1, { cool = 0.75 })
	Blaze.border(center, r, p, hold + 0.3)
	Blaze.wave(center, r * 1.05, p)
	Blaze.dust(center, r * 0.6, { count = 10 })
	Blaze.glint(up(center, 0.8), p, 8)
	local places = spots(c, Fx.isLite() and 4 or 6)
	local function seize(at, hold, late)
		local hands = (Fx.isLite() or #places > 4) and 2 or 3
		local turn = Fx.rand(0, 6.28)
		Blaze.hit(up(at, 0.8), p, #places > 3 and 0.6 or 0.95, { delay = late, count = 10 }) -- в толпе вспышки сливаются
		Blaze.rocks(at, 6, 9, { delay = late, size = 0.7, r = 1.5 })
		Blaze.slabs(at, 1.9, 6, hold, { delay = late, size = 0.75 })
		for k = 1, hands do
			local from = Fx.ground(around(at, turn + k / hands * 6.283, 2.2))
			Blaze.hand(from, at, Fx.rand(4.4, 5.4), hold, { delay = late + k * 0.045 })
			Blaze.flame(from, p, 1.9, hold + 0.3, { delay = late + 0.1, tall = 0.6 })
		end
	end
	for i, at in ipairs(places) do
		local late = 0.08 + i * 0.05
		local now = c.prey and c.prey(at) -- где этот зверь сейчас на экране
		if not now then
			seize(at, hold, late)
		else
			-- кабана хватка застаёт и в рывке: он ещё едет, и руки ждут, пока он встанет, а не хватают пустое место
			local waited, last = 0, now() or at
			local function look()
				waited += STILL
				local pos = now()
				if not pos then
					return -- зверь погиб или пропал
				end
				local moved = Vector3.new(pos.X - last.X, 0, pos.Z - last.Z).Magnitude
				last = pos
				if moved > STILL * 5 and waited < hold - 0.4 then
					Fx.after(STILL, look)
				else
					seize(Fx.ground(pos), math.max(0.4, hold - waited), math.max(0, late - waited))
				end
			end
			Fx.after(STILL, look)
		end
	end
	Blaze.mist(center, r * 0.8, hold + 0.6, { pal = p, alpha = 0.22, size = r * 0.6, high = 0.2 })
	Blaze.embers(center, r * 0.9, hold + 0.4, p, { count = 3 })
	Fx.after(0, function()
		Blaze.light(up(center, 2), p.main, r * 3.4, hold + 0.4)
	end)
end

-- Поднять скелетов: из могилы вырывается рука, столб пламени, комья земли
cast["necro.W.A"] = function(c)
	local p = PAL.necro
	local at = c.center
	Blaze.scar(at, 6, p, 1.8)
	Blaze.hit(up(at, 0.8), p, 1, { dir = UP, count = 18 })
	Blaze.dust(at, 1.9, { count = 6 })
	Blaze.rocks(at, 8, 6, { up = 13 })
	Blaze.slabs(at, 1.6, 6, 0.8, { size = 0.7 })
	for i = 0, 3 do
		Blaze.puff(up(at, 0.8 + i * 1.5), p, 2.9 - i * 0.3, { delay = i * 0.05, life = 0.75, rise = 5 })
	end
	local a = Fx.rand(0, 6.28)
	Blaze.hand(Fx.ground(around(at, a, 1.7)), at, 3.6, 0.35, { delay = 0.02 })
	Blaze.flame(at, p, 2.6, 1.1, { tall = 0.7 })
	Blaze.embers(at, 2, 1.2, p)
end

-- Хозяин скелетов: пламя рвётся из земли у него под ногами и уходит в клинок
cast["necro.W.A.self"] = function(c)
	local p = PAL.necro
	local cf = c.cf
	local feet = Fx.ground(cf.Position)
	Blaze.wave(feet, 7, p, { delay = 0.1 })
	Blaze.scar(feet, 6, p, 1.2, { delay = 0.05 })
	for i = -1, 1, 2 do
		Blaze.trail(function(t)
			local k = math.min(1, t / 0.35)
			return cf * Vector3.new(i * (3 - 2.2 * k), -2.6 + 6.5 * k, -1.2 * k)
		end, 0.35, p, { size = 2, every = 45, tail = 0.5, delay = 0.08 })
	end
	Blaze.glint(cf * Vector3.new(0.5, 3.4, -1), p, 6, 0.4)
end

-- Похищение жизни: из жертвы вырывается душа и летит в героя, раз за разом
cast["necro.W.B"] = function(c)
	local p = PAL.necro
	local time = 0.42
	local n = c.n or 0
	local side = (Fx.rand(0, 1) < 0.5 and -1 or 1) * Fx.rand(1.6, 3)
	local fly = flight(c.to, c.from, side, Fx.rand(1.5, 3), time)
	Blaze.hit(c.to, p, 0.6, { count = 8 })
	if n % 2 == 0 or not Fx.isLite() then
		Blaze.wraith(fly, time, p, 1.9)
	else
		Blaze.trail(fly, time, p, { size = 1.8, every = 40 })
	end
	local low = flight(c.to, c.from, -side * 0.6, 0.6, time * 0.85)
	Blaze.trail(low, time * 0.85, p, { size = 1.1, every = 40, tail = 0.35, delay = 0.05 })
	Blaze.puff(c.from, p, 2.6, { delay = time, life = 0.45, alpha = 0.6 })
	Blaze.sparks(c.from, p, 7, 8, UP, time)
end

cast["necro.W.B.self"] = function(c)
	local p = PAL.necro
	local cf = c.cf
	Blaze.slash(cf, 5.8, -80, 80, p, { y = 0.4, tilt = 20 })
	Blaze.glint(cf * Vector3.new(0, 0.5, -3), p, 7)
	Blaze.wave(Fx.ground(cf.Position), 5, p)
end

-- Армия павших: меч в землю, раскол на всю округу, над полем встаёт огромный призрачный череп.
-- Край круга светится все секунды, пока убитые в нём мобы встают скелетами
cast["necro.W.C"] = function(c)
	local p = PAL.necro
	local center = c.center
	local near = math.min(12, c.r)
	Blaze.hit(up(center, 1), p, 2.2, { delay = 0.1, count = 44 })
	Blaze.scar(center, near * 2.2, p, 3.2, { delay = 0.1, cool = 0.75 })
	Blaze.wave(center, c.r, p, { delay = 0.12, life = 1 })
	Blaze.wave(center, near, p, { delay = 0.2, life = 0.6, color = p.accent })
	Blaze.dust(center, near * 0.6, { delay = 0.12, count = 12 })
	Blaze.rocks(center, 16, 16, { delay = 0.12, size = 0.95, r = 2.5 })
	Blaze.slabs(center, 3.4, 10, 1.8, { delay = 0.12, size = 1.2 })
	-- кольцо пламени и руки вокруг
	for i = 1, Fx.n(8) do
		local a = i / Fx.n(8) * 6.283
		local at = Fx.ground(around(center, a, near * Fx.rand(0.6, 0.95)))
		local late = 0.2 + i * 0.05
		Blaze.puff(up(at, 1), p, 3.4, { delay = late, rise = 6 })
		Blaze.flame(at, p, Fx.rand(2.6, 3.6), 1.8, { delay = late, tall = 0.7 })
		if i % 2 == 0 then
			Blaze.hand(at, center, 4.4, 0.9, { delay = late })
		end
	end
	-- череп: смотрит туда же, куда герой
	local cam = workspace.CurrentCamera
	local look = c.cf and c.cf.LookVector or cam and (cam.CFrame.Position - center) or Vector3.zAxis
	look = Vector3.new(look.X, 0, look.Z)
	look = look.Magnitude > 0.1 and look.Unit or Vector3.zAxis
	Blaze.skull(up(center, 3), look, 7, 1.9, p, { delay = 0.3, rise = 3.5 })
	for i = 0, 5 do
		Blaze.trail(function(t)
			return around(center, i * 1.05 + t * 3.5, 3.6, 1 + 9 * math.min(1, t / 0.9))
		end, 0.9, p, { size = 2.4, every = 20, tail = 0.5, delay = 0.2, alpha = 0.65 })
	end
	-- души кружат над местом
	for i = 0, Fx.n(3) - 1 do
		Blaze.wraith(function(t)
			local a = i * 2.1 + t * 3.4
			return around(center, a, 6.5 + math.sin(t * 2 + i), 3 + 1.2 * math.sin(t * 3 + i * 2) + 0.8 * t)
		end, 2.4, p, 2.3, { delay = 0.5 + i * 0.12 })
	end
	Blaze.border(center, c.r, p, c.dur, { alive = c.alive })
	Blaze.embers(center, near, math.min(c.dur, 5), p, { count = 4, alive = c.alive })
end

------------------------------------------------------------------
-- Танец теней. Детали сервера: "rogue.R.A" начало, ".hit" тень несётся к жертве, ".cut" второй удар того же взмаха,
-- ".burst" рана вспыхнула, ".end" герой вышел из тени. Сами тени (тела) рисует UltShow
------------------------------------------------------------------
cast["rogue.R.A"] = function(c)
	local p = PAL.rogue
	local at = up(c.center, 2.4)
	Blaze.glint(at, p, 9)
	Blaze.wave(c.center, c.r, p, { life = 0.6 })
	Blaze.wave(c.center, c.r * 0.6, p, { life = 0.4, inward = true, alpha = 0.7 })
	Blaze.dust(c.center, 4, { color = p.dark, alpha = 0.8, count = 8 })
	Blaze.sparks(at, p, 26, 20)
	for i = 0, 3 do -- тело растворяется в дыму снизу вверх
		Blaze.puff(up(c.center, 0.8 + i * 1.3), p, 4.4, { delay = i * 0.04, life = 1, rise = 3, spread = 0.8 })
	end
	Blaze.border(c.center, c.r, p, c.dur)
	Blaze.mist(c.center, c.r * 0.9, c.dur, { pal = p, alpha = 0.3, size = 5.5, high = 0.24, count = 3 })
end

local TILT = { 26, -34, 8, -16 }
local function shadowCut(at, from, n, delay, size)
	local p = PAL.rogue
	local d = Vector3.new(at.X - from.X, 0, at.Z - from.Z)
	d = d.Magnitude > 0.2 and d.Unit or Vector3.zAxis
	local way = n % 2 == 0 and -1 or 1
	Blaze.slash(CFrame.lookAt(at - d * 2.6, at), 4.8 * size, 88 * way, -84 * way, p, { tilt = TILT[n % 4 + 1], delay = delay, life = 0.42, smoke = 4 })
	Blaze.hit(at, p, 0.85 * size, { delay = delay + 0.05, dir = d, count = 12 })
end
cast["rogue.R.A.hit"] = function(c)
	local p = PAL.rogue
	local a, b, n = c.from, c.at or c.to, c.n or 1
	local d = b - a
	if d.Magnitude > 2 then
		local fly = flight(a, b, (n % 2 == 0 and 1 or -1) * 1.6, 0.6, 0.13)
		Blaze.trail(fly, 0.13, p, { size = 3, every = 90, tail = 0.6, alpha = 0.9 })
		Fx.blade({ a = a, b = b, width = 0.7, color = p.main, core = p.core, life = 0.4, draw = 0.12, tail = 0.7 })
	end
	shadowCut(b, a, n, 0.08, 1)
end
cast["rogue.R.A.cut"] = function(c)
	local at = up(c.center, 2.4)
	shadowCut(at, at + Vector3.new(math.cos(c.n or 1), 0, math.sin(c.n or 1)) * 3, c.n or 1, 0.05, 0.85)
end

-- Раны вспыхивают крестом на каждом, кого задели
cast["rogue.R.A.burst"] = function(c)
	local p = PAL.rogue
	local at = up(c.center, 2.4)
	local cam = workspace.CurrentCamera
	local d = cam and at - cam.CFrame.Position or Vector3.zAxis
	d = Vector3.new(d.X, 0, d.Z)
	d = d.Magnitude > 0.5 and d.Unit or Vector3.zAxis
	local side = d:Cross(UP)
	for s = -1, 1, 2 do -- крест повёрнут к камере, иначе с ребра его не видно
		local v = side * (3.4 * s) + UP * 2.8
		Fx.blade({ a = at + v, b = at - v, width = 1.5, color = p.main, core = p.core, life = 0.5, delay = (s + 1) * 0.03, draw = 0.12, tail = 0.8 })
	end
	Blaze.hit(at, p, 1.5, { delay = 0.06, count = 22 })
	Blaze.scar(c.center, 6.5, p, 1.5, { delay = 0.06 })
	Blaze.wave(c.center, 4.5, p, { delay = 0.06 })
	Blaze.puff(up(c.center, 1.2), p, 4, { delay = 0.1, life = 1, rise = 4 })
end

cast["rogue.R.A.end"] = function(c)
	local p = PAL.rogue
	Blaze.glint(up(c.center, 2.6), p, 7)
	Blaze.wave(c.center, 9, p, { life = 0.6 })
	Blaze.dust(c.center, 3, { color = p.dark, alpha = 0.75, count = 7 })
	for i = 0, 2 do
		Blaze.puff(up(c.center, 1 + i * 1.4), p, 3.6, { delay = i * 0.04, life = 0.9, rise = 4 })
	end
	Blaze.embers(c.center, 3, 0.8, p, { count = 3 })
end

------------------------------------------------------------------
-- Костяной исполин: "necro.R.A" могила раскрывается, остальное по движениям исполина зовёт UltShow
------------------------------------------------------------------
cast["necro.R.A"] = function(c)
	local p = PAL.necro
	local center, r = c.center, c.r
	Blaze.glint(up(center, 1.5), p, 13)
	Blaze.scar(center, r * 2.5, p, c.dur + 2.2, { cool = 0.8 })
	Blaze.wave(center, r * 1.7, p, { life = 0.8 })
	Blaze.dust(center, r * 0.7, { count = 9 })
	Blaze.slabs(center, r * 0.62, 11, c.dur + 1, { size = 1.5, delay = 0.12 })
	Blaze.mist(center, r, c.dur, { pal = p, alpha = 0.32, size = 5.5, high = 0.25 })
	Blaze.embers(center, r, c.dur, p, { count = 4, rise = 6 })
	for i = 1, Fx.n(8) do
		local a = i / Fx.n(8) * 6.283
		local at = Fx.ground(around(center, a, r * 0.95))
		Blaze.flame(at, p, Fx.rand(2.8, 4), c.dur - 0.3, { delay = 0.1 + i * 0.05, tall = 0.7 })
		if i % 2 == 0 then
			Blaze.hand(Fx.ground(around(center, a + 0.35, r * 0.8)), center, 3.8, 0.9, { delay = 0.2 + i * 0.05 })
		end
	end
	for i = 0, 3 do -- столб душ, из которого он встаёт
		Blaze.trail(function(t)
			return around(center, i * 1.57 + t * 5, 3.4 - t, 0.5 + 11 * t)
		end, 1, p, { size = 3, every = 20, tail = 0.7, delay = 0.35, alpha = 0.6 })
	end
	Fx.after(0.2, function()
		Blaze.light(up(center, 3), p.main, 17, c.dur, 1.6) -- только у могилы: сильный свет заливал зеленью всю поляну (Studio, 28.12.2026)
	end)
end

-- Земля лопается: лезет кулак, ступила нога. c.r — размер, c.n — камни
cast["necro.R.A.crack"] = function(c)
	local at = Fx.ground(c.center)
	Blaze.scar(at, c.r * 2, PAL.necro, 1.2, { heat = 0.6 })
	Blaze.dust(at, c.r * 0.7, { count = 4, alpha = 0.45 })
	Blaze.rocks(at, c.n or 5, 5 + c.r * 1.5, { size = 0.4 + c.r * 0.08, r = c.r * 0.4 })
end

-- Рёв: пламя в груди, кольцо по земле, души в стороны. c.at — грудь
cast["necro.R.A.roar"] = function(c)
	local p = PAL.necro
	local ground = Fx.ground(c.at)
	Blaze.hit(c.at, p, 2.4, { count = 30 })
	Blaze.wave(ground, 15, p, { life = 0.8 })
	Blaze.wave(ground, 10, p, { life = 0.7, delay = 0.12, color = p.accent })
	Blaze.dust(ground, 5, { count = 8 })
	for i = 0, Fx.n(3) - 1 do
		Blaze.wraith(function(t)
			return around(ground, i * 2.1 + t * 3, 2.5 + t * 4.5, 6 + 1.5 * math.sin(t * 4 + i))
		end, 1.5, p, 2.4, { delay = i * 0.08 })
	end
end

-- Кулаками в землю. c.center, c.r
cast["necro.R.A.slam"] = function(c)
	local p = PAL.necro
	local center, r = c.center, c.r
	Blaze.slam(center, r, p, { life = 2.6, rocks = 16 })
	Blaze.glint(up(center, 1), p, 12)
	Blaze.sparks(up(center, 0.8), p, 34, 24)
	Blaze.slabs(center, r * 0.6, 9, 0.8, { size = 1.5 })
	for i = 1, Fx.n(7) do
		local a = i / Fx.n(7) * 6.283
		local at = Fx.ground(around(center, a, r * Fx.rand(0.5, 0.85)))
		Blaze.puff(up(at, 1.2), p, 4, { delay = 0.02 + i * 0.015, life = 0.9, rise = 7 })
		if i % 2 == 1 then
			Blaze.flame(at, p, 2.6, 1.2, { delay = 0.12, tall = 0.6 })
		end
	end
	Fx.after(0, function()
		Blaze.light(up(center, 3), p.main, 34, 0.7)
	end)
end

-- Широкий взмах. c.cf — рамка исполина на высоте кулака, c.r — докуда достаёт
cast["necro.R.A.sweep"] = function(c)
	local p = PAL.necro
	Blaze.slash(c.cf, c.r * 1.08, 88, -82, p, { tilt = 7, life = 0.55, smoke = 9, width = 1.15 })
	for i = -1, 1 do
		local at = Fx.ground(c.cf * Vector3.new(math.sin(i * 0.8) * c.r * 0.8, 0, -math.cos(i * 0.8) * c.r * 0.8))
		Blaze.dust(at, 2, { delay = 0.08 + i * 0.05, count = 3 })
	end
	Blaze.sparks(c.cf * Vector3.new(0, 0, -c.r * 0.8), p, 20, 20, -c.cf.RightVector + UP * 0.4, 0.06)
end

-- Время вышло: пламя гаснет, души уходят вверх, кости оседают
cast["necro.R.A.end"] = function(c)
	local p = PAL.necro
	local center, r = c.center, c.r
	Blaze.scar(center, r * 2.3, p, 2.4)
	Blaze.wave(center, r * 1.4, p, { inward = true, life = 0.8 })
	Blaze.mist(center, r, 1.6, { pal = p, alpha = 0.35, size = 5, high = 0.3 })
	Blaze.dust(center, r * 0.7, { delay = 0.6, count = 9 })
	Blaze.rocks(center, 10, 8, { delay = 0.7, colors = { rgb(214, 204, 180), rgb(188, 176, 150) }, r = r * 0.4 })
	for i = 0, Fx.n(3) - 1 do
		Blaze.wraith(function(t)
			return around(center, i * 2.1 + t * 2.6, 3 - t * 0.8, 3 + t * 6)
		end, 1.8, p, 2.2, { delay = 0.25 + i * 0.15 })
	end
end

function Show.has(tag)
	return cast[tag] ~= nil
end

function Show.play(tag, c)
	if Show.heard then -- звук способности: ставит HeroAudio. Раньше картинки: ошибка в эффекте не должна его глушить
		Show.heard(tag, c)
	end
	local f = cast[tag]
	if f then
		f(c)
	end
end

------------------------------------------------------------------
-- Удары: серия из трёх. cf — рамка героя в момент удара.
------------------------------------------------------------------
-- Раскалённый след клинка, со следа срываются клубы. Третий удар вспарывает землю.
local function ahead(cf, dist)
	return Fx.ground(cf * Vector3.new(0, 0, -dist))
end

local strike = {}

strike.rogue = {
	function(cf, p) -- быстрый порез справа налево
		Blaze.slash(cf, 5.8, -80, 80, p, { y = 0.2, tilt = -28, life = 0.34 })
	end,
	function(cf, p) -- обратный, снизу вверх
		Blaze.slash(cf, 6, 82, -82, p, { y = 0.3, tilt = 34, life = 0.34 })
	end,
	function(cf, p) -- крест-накрест, земля впереди расходится бороздой
		Blaze.slash(cf, 6.6, 82, -82, p, { y = 0.4, tilt = 46, life = 0.4 })
		Blaze.slash(cf, 6.6, -82, 82, p, { y = 0.4, tilt = -46, life = 0.4, delay = 0.07 })
		local hit = ahead(cf, 5)
		Blaze.gash(ahead(cf, 1.5), ahead(cf, 9), p, 1.3, { width = 3, delay = 0.08 })
		Blaze.dust(hit, 1.6, { delay = 0.08, count = 5 })
		Blaze.rocks(hit, 7, 9, { dir = cf.LookVector, delay = 0.08, size = 0.5 })
		Blaze.sparks(up(hit, 0.6), p, 18, 17, cf.LookVector + UP * 0.6, 0.08)
	end,
}

strike.necro = {
	function(cf, p) -- тяжёлый косой сверху справа
		Blaze.slash(cf, 7, -82, 80, p, { y = 0.8, tilt = -30, life = 0.42 })
	end,
	function(cf, p) -- обратный широкий на уровне пояса
		Blaze.slash(cf, 7.2, 85, -85, p, { tilt = -8, life = 0.42 })
	end,
	function(cf, p) -- меч сверху в землю: разлом впереди, пламя и камни из него
		Blaze.slash(cf, 7.6, 105, -50, p, { y = 0.5, tilt = 90, life = 0.46 })
		local hit = ahead(cf, 6)
		Blaze.gash(ahead(cf, 2), ahead(cf, 11), p, 1.7, { width = 3.8, delay = 0.05 })
		Blaze.hit(up(hit, 0.7), p, 1.3, { delay = 0.05, dir = cf.LookVector * 0.6 + UP })
		Blaze.dust(hit, 2.2, { delay = 0.05 })
		Blaze.rocks(hit, 10, 10, { delay = 0.05, size = 0.7 })
		for i = 0, 3 do
			Blaze.flame(ahead(cf, 3.2 + i * 2), p, 2.1, 0.75, { delay = 0.06 + i * 0.035, tall = 0.5 })
		end
	end,
}

-- Маг не рубит, а стреляет: за посохом нет следа взмаха (дугу ilias отклонил 28.12.2026). Заряд на навершии
-- и выстрел рисуют staffCharge и staffShot, а третий, сильный удар ещё гонит волну по земле.
strike.mage = {
	function() end,
	function() end,
	function(cf, p)
		Blaze.wave(Fx.ground(cf.Position), 3.6, p, { life = 0.35, alpha = 0.7 })
	end,
}

function Show.strike(class, index, cf, who)
	local set = strike[class]
	if not set then
		return
	end
	local p = PAL[class]
	if set[index] then
		set[index](cf, p)
	end
	if Show.struck then -- звук взмаха: ставит HeroAudio
		Show.struck(class, index, cf, who)
	end
end

-- Клинок попал по врагу: вспышка, клуб, искры по ходу удара. from — откуда бьют, power — 1 обычный, 1.5 и больше тяжёлый
function Show.bladeHit(class, at, from, power)
	local p = PAL[class]
	if not p or not strike[class] then
		return
	end
	local dir = from and at - from or UP
	dir = Vector3.new(dir.X, 0, dir.Z)
	dir = dir.Magnitude > 0.1 and dir.Unit or UP
	Blaze.hit(at, p, power >= 1.5 and 1.25 or 0.9, { dir = dir + UP * 0.35 })
end

-- АТАКА ПОСОХА (тайная магия): заряд, ядро, след, вспышка, затухание. Урон и темп задаёт HeroCombat.
Show.STAFF_SPEED = 120 -- стадов в секунду: 26 стадов за ~0,2 с, полёт видно, но урон не «опаздывает»

-- Заряд: пока посох идёт вперёд, пламя стягивается из воздуха к навершию и ядро набухает.
-- o: tip() — навершие, look() — взгляд героя, power — номер удара серии, time — сколько до выстрела, alive
function Show.staffCharge(o)
	local p = PAL.mage
	local big, time = o.power == 3, o.time
	local count = Fx.n(big and 5 or 3)
	for i = 1, count do
		local a0, far, high = i / count * 6.283 + Fx.rand(-0.4, 0.4), Fx.rand(1.9, 2.7) * (big and 1.4 or 1), Fx.rand(-1, 1)
		Blaze.trail(function(t)
			local s = math.min(1, t / time)
			local a, r = a0 + s * 2.4, far * (1 - s)
			local look = o.look()
			local side = sideOf(look)
			return o.tip() + (side * math.cos(a) + UP * math.sin(a)) * r + look * (high * (1 - s))
		end, time, p, { size = big and 1.1 or 0.8, every = 40, tail = 0.22, alive = o.alive, emission = 0.8 })
	end
	local tip = function()
		return o.tip()
	end
	Blaze.orb(tip, big and 3.6 or 2.5, time, { alive = o.alive, open = time })
	Blaze.arcs(tip, big and 4.4 or 3, time, { alive = o.alive })
end

-- Попадание: вспышка, клуб плазмы, искры проходят сквозь врага
local function staffBurst(at, dir, big, miss)
	local p = PAL.mage
	if miss then
		Blaze.puff(at, p, 2, { life = 0.4, alpha = 0.7 })
		return
	end
	Blaze.hit(at, p, big and 1.35 or 0.85, { dir = dir })
	Blaze.arcs(at, big and 7.5 or 4.6, big and 0.3 or 0.22)
	if big then
		Blaze.puff(at, p, 4.4, { count = 2, spread = 1.2, life = 0.9, delay = 0.03 })
		for _ = 1, Fx.n(3) do
			local out = Vector3.new(Fx.rand(-1, 1), 0, Fx.rand(-1, 1))
			Blaze.arc(at, up(Fx.ground(at + (out.Magnitude > 0.1 and out.Unit or UP) * Fx.rand(2.5, 4.5)), 0.2), 1.7, 0.2, 0.03)
		end
	end
end

-- Выстрел: ядро плазмы и рваный хвост пламени. power — 1, 2 обычные, 3 крупнее; miss — улетел в пустоту
function Show.staffShot(from, to, power, miss)
	local d = to - from
	if d.Magnitude < 0.5 then
		return
	end
	local p = PAL.mage
	local big, len, dir = power == 3, d.Magnitude, d.Unit
	local time = len / Show.STAFF_SPEED
	Blaze.glint(from, p, big and 4.4 or 3)
	Blaze.sparks(from, p, big and 12 or 6, 10, dir)
	local head = function(t)
		return from + dir * math.min(len, t * Show.STAFF_SPEED)
	end
	-- сгусток плазмы, за ним рваная струя и тёмный дым
	Blaze.orb(head, big and 4.4 or 3.1, time, { main = true, open = 0.02 })
	Blaze.trail(head, time, p, { size = big and 2 or 1.35, every = 80, tail = 0.36, grow = 1.2, emission = 0.4, rise = 0.5, alpha = 0.7 })
	local long = big and 9 or 6.5
	Fx.ray({ tex = { Blaze.TEX.FxMage_Beam1, Blaze.TEX.FxMage_Beam2 }, life = time + 0.1, emission = 0.45, bright = 2.2, main = true, step = function(k, t)
		local at = math.min(len, t * Show.STAFF_SPEED)
		local back = math.max(0, math.min(at - 0.2, t * Show.STAFF_SPEED - long))
		return from + dir * math.min(back, len - 0.3), from + dir * math.max(0.2, at), big and 1.9 or 1.25, 1 - k ^ 4
	end })
	if big then
		Blaze.arc(from, head, 2.4, time + 0.05)
	end
	Fx.after(time, function()
		staffBurst(to, dir, big, miss)
	end)
end

-- Искра от заряда ко второму и третьему задетому: выходит вместе с зарядом и отгибается к своей цели.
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
	local time = d.Magnitude / Show.STAFF_SPEED
	local fly = function(t)
		local u = math.min(1, t / time)
		return from:Lerp(bend, u):Lerp(bend:Lerp(to, u), u)
	end
	Blaze.orb(fly, 2.1, time, { open = 0.02 })
	Blaze.arc(from, fly, 1.5, time + 0.06)
	Blaze.trail(fly, time, p, { size = 0.9, every = 60, tail = 0.26, emission = 0.4, alpha = 0.6 })
	Blaze.hit(to, p, 0.65, { delay = time, count = 8 })
end

-- Враг ещё горит тайной силой: по нему бегут язычки пламени и разряды. Новое попадание начинает заново.
-- Погиб, пока горел, — рассыпается искрами. follow() — где он (nil — исчез), dead() — погиб ли
local embers = setmetatable({}, { __mode = "k" })
function Show.staffEmber(target, o)
	local p = PAL.mage
	local id = {}
	embers[target] = id
	local r, life = o.r or 2, o.power >= 1.5 and 1.6 or 1.1
	local last = o.follow()
	local function tick(t, wait)
		Fx.after(wait, function()
			if embers[target] ~= id then
				return
			elseif o.dead() or not o.follow() then
				embers[target] = nil
				Blaze.puff(last, p, r * 1.8, { count = 2, spread = r * 0.4, life = 0.8, rise = 4 })
				Blaze.sparks(last, p, 18, 12)
			elseif t < life then
				last = o.follow() or last
				local k = 1 - t / life
				Blaze.puff(around(last, Fx.rand(0, 6.28), r * 0.5, Fx.rand(-0.8, 1.2)), p, (0.4 + 0.6 * k) * math.min(2, r * 0.6) + 0.3, { life = 0.6, rise = 3, alpha = 0.6 })
				if not Fx.isLite() then -- разряды ползут по телу
					Blaze.arcs(around(last, Fx.rand(0, 6.28), r * 0.35, Fx.rand(-0.6, 0.8)), r * (1 + 0.9 * k), 0.16, { alpha = 0.5 + 0.5 * k })
				end
				tick(t + 0.18, 0.18)
			else
				embers[target] = nil
			end
		end)
	end
	tick(0.12, 0.12)
end

return Show
