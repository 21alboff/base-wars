-- ModuleScript "BossFx" -> StarterPlayerScripts.Client
-- Свой почерк у каждого босса Арены (просьба ilias 23.12: «у всех существ одинаковые эффекты на арене»).
-- Номер арки -> облик: цвета, рисунок удара о песок и рева в начале боя, след шага, добавка к ударам в бою.
-- Рисует StrikeFx, зовут CreepShow (показ, удары, шаги) и ZoneShow (то, что приходится на опасную зону).
-- Только картинка. Где опасно, по-прежнему показывает красная метка CombatFeel, она у всех одинаковая.
-- В показе перед боем камни не летят: ilias назвал их лишними.
--
-- Облик: slash, core, dust, chips — цвета серпа, лезвия, пыли и крошки; pal — палитра листьев и вихрей;
--   claws — как рвут когти: { наклон, сдвиг } на каждый серп
--   gather(c), slam(c), howl(c) — показ. c: at (точка на песке), cf (рамка на песке, взгляд — вперёд), size, ground, mouth()
--   step(at, power) — добавка к шагу; hit(at, size, cf) — добавка к удару; zone(вид, info) — добавка к удару по зоне

local Fx = require(script.Parent:WaitForChild("StrikeFx"))

local rgb = Color3.fromRGB
local UP = Vector3.yAxis
local BossFx = {}

local function up(p, y)
	return p + Vector3.new(0, y, 0)
end

-- count направлений по кругу: f(направление, номер, угол в градусах)
local function round(count, f, turn)
	for i = 1, count do
		local a = (turn or 0) + i / count * 360
		f(Vector3.new(math.cos(math.rad(a)), 0, math.sin(math.rad(a))), i, a)
	end
end

local function style(o)
	local p = o.pal
	p.leaf = p.leaf or "petal"
	p.leaves = p.leaves or { p.main, p.edge, p.accent }
	o.slash, o.core, o.dust = o.slash or p.main, o.core or p.core, o.dust or p.edge
	return o
end

-- Общие кирпичики -------------------------------------------------------------

-- Пыль цвета босса расходится стеной: шаги от середины к краю
local function dustWall(c, st, steps, size, speed)
	for k = 1, steps do
		Fx.after(0.04 + k * 0.08, function()
			round(Fx.n(5 + 2 * k), function(d)
				Fx.puffs({ at = up(c.ground(c.at + d * 4 * k * c.size), 1), color = st.dust, count = 2, size = (size or 3.2) * c.size, speed = speed or 7, alpha = 0.7, life = 1.1 })
			end, k * 23)
		end)
	end
end

local function flash(c, st, r)
	Fx.light(up(c.at, 3), st.pal.main, 30 * c.size, 0.5)
	Fx.ball({ center = up(c.at, 0.6), r = 0.4, r1 = (r or 1.6) * c.size, color = st.core, life = 0.12, alpha = 0.8 })
end

-- Кольца голоса из пасти
local function rings(c, count, time, color, core, spread)
	for i = 0, count - 1 do
		Fx.after(i / count * time, function()
			local r, turn = (1.5 + 0.35 * i) * c.size, i * 97
			for half = 0, 1 do
				Fx.slash({ cf = c.mouth() * CFrame.new(0, 0, -(0.9 + (spread or 0.95) * i) * c.size), pitch = 90, r = r * 0.4, r1 = r, from = turn + half * 180, to = turn + half * 180 + 150,
					width = 0.6 * c.size, color = color, core = core, colors = false, life = 0.34, grow = 0.09, spots = 1 })
			end
		end)
	end
end

-- Диск за спиной существа, лицом туда же, куда оно смотрит: луна, солнце
local function disc(c, tex, color, r, y, life, spin, alpha, emission)
	local cf = c.cf * CFrame.new(0, y * c.size, 3.2 * c.size) * CFrame.Angles(math.rad(-90), 0, 0)
	Fx.quad({ tex = tex, color = color, life = life, emission = emission or 0.8, z = -1, step = function(k, t)
		return cf * CFrame.Angles(0, math.rad(spin or 0) * t, 0), r * 2 * c.size * (0.5 + 0.5 * Fx.out(t / 0.3)), (alpha or 0.9) * math.min(1, t * 8, (1 - k) * 4)
	end })
end

local function flatQuad(c, tex, color, r, life, spin, alpha)
	local cf = Fx.plane(c.at, r * c.size, c.ground)
	Fx.quad({ tex = tex, color = color, life = life, step = function(k, t)
		return cf * CFrame.Angles(0, math.rad(spin) * t, 0), r * 2 * c.size * (0.25 + 0.75 * Fx.out(t / 0.28)), alpha * math.min(1, (1 - k) * 3)
	end })
end

-- Разряд по земле: ломаная от середины наружу
local function crack(ground, at, dir, from, to, color, core, width, life, delay)
	Fx.lightning({ a = up(ground(at + dir * from), 0.35), b = up(ground(at + dir * to), 0.35), n = 5, width = width, color = color, core = core, life = life, delay = delay, thin = true })
end

------------------------------------------------------------------
-- 1. Серый волк: лунный свет. За воющим волком встаёт луна, от лап по песку бегут борозды когтей
------------------------------------------------------------------
local moon = style({
	pal = { main = rgb(150, 178, 226), edge = rgb(204, 218, 244), accent = rgb(240, 246, 255), core = rgb(250, 252, 255), dark = rgb(34, 44, 78) },
	dust = rgb(196, 200, 214), chips = { rgb(214, 222, 238), rgb(170, 180, 204), rgb(140, 150, 178) },
	claws = { { 56, -1.15 }, { 56, 0 }, { 56, 1.15 } },
})
function moon.gather(c)
	Fx.fountain({ center = c.at, r = 2.2 * c.size, high = 1.6, count = 6, width = 0.28, colors = { moon.pal.edge, moon.pal.main }, life = 0.5, thin = true })
end
function moon.slam(c)
	flash(c, moon)
	for side = -1, 1, 2 do
		for i = -1, 1 do -- по три борозды от каждой лапы
			local a = c.cf * CFrame.Angles(0, math.rad(-side * (20 + 12 * i)), 0)
			local from, to = c.at + a.LookVector * 1.4 * c.size, c.at + a.LookVector * (11 - math.abs(i) * 2) * c.size
			Fx.slash({ a = up(c.ground(from), 0.5), b = up(c.ground(to), 0.5), bow = UP, width = 1.3 * c.size, color = moon.slash, core = moon.core, dust = moon.dust, colors = false, life = 0.7, grow = 0.14, delay = 0.03 * (i + 1), spots = 3 })
		end
	end
	dustWall(c, moon, 2)
end
function moon.howl(c)
	disc(c, Fx.TEX.glow, moon.pal.edge, 6.4, 4.4, 0.95, 0, 0.95, 1)
	Fx.arc({ cf = c.cf * CFrame.new(0, 4.4 * c.size, 3.1 * c.size), pitch = 90, r = 3.6 * c.size, r1 = 4 * c.size, from = 20, to = 230, width = 1.3 * c.size, color = moon.pal.accent, core = moon.core, life = 0.95, draw = 0.35, tail = 0.8 })
	rings(c, Fx.isLite() and 2 or 4, 0.5, moon.pal.edge, moon.core)
end
function moon.hit(at, s)
	Fx.sparks(up(at, 1), moon.pal.accent, 8, 12 * s)
end

------------------------------------------------------------------
-- 2. Пара волков: туман. Всё по двое: удары крест-накрест, две ленты вокруг голоса, песок заволакивает
------------------------------------------------------------------
local mist = style({
	pal = { main = rgb(70, 190, 176), edge = rgb(160, 232, 218), accent = rgb(214, 255, 244), core = rgb(238, 255, 250), dark = rgb(10, 54, 58) },
	dust = rgb(150, 196, 190), chips = { rgb(188, 220, 210), rgb(120, 170, 164), rgb(92, 134, 134) },
	claws = { { 48, -0.5 }, { 132, 0.5 } },
})
function mist.gather(c)
	round(2, function(d)
		Fx.arc({ cf = c.cf, y = 0.6, r = 4.5 * c.size, r1 = 2 * c.size, from = d.X * 90, to = d.X * 90 + 200, spin = 120, width = 0.8 * c.size, color = mist.pal.edge, core = false, life = 0.5, alpha = 0.7 })
	end)
end
function mist.slam(c)
	flash(c, mist)
	for side = -1, 1, 2 do -- крест перед волком
		Fx.slash({ cf = c.cf * CFrame.new(0, 2.2 * c.size, 1.4 * c.size), r = 3 * c.size, r1 = 4 * c.size, from = -76, to = 76, tilt = 90 + 45 * side, width = 1.35 * c.size, color = side < 0 and mist.pal.main or mist.pal.edge,
			core = mist.core, colors = false, dust = mist.dust, life = 0.62, delay = side < 0 and 0 or 0.09, spots = 5 })
	end
	for k = 1, 3 do -- туман ползёт низко и долго
		Fx.after(k * 0.07, function()
			round(Fx.n(7), function(d)
				Fx.puffs({ at = up(c.ground(c.at + d * 3.4 * k * c.size), 0.5), color = mist.dust, count = 2, size = 5 * c.size, speed = 4, alpha = 0.6, life = 1.5 })
			end, k * 31)
		end)
	end
end
function mist.howl(c)
	local m = c.mouth()
	for i = 0, 1 do
		Fx.helix({ a = m.Position, b = m * Vector3.new(0, 1.5 * c.size, -4.6 * c.size), r = 0.5 * c.size, r1 = 2.1 * c.size, turns = 1.6, phase = i * math.pi, width = 0.5 * c.size, color = i == 0 and mist.pal.main or mist.pal.accent, core = mist.core, life = 0.8, draw = 0.5 })
	end
	Fx.leaves({ center = m.Position, pal = mist.pal, count = 12, spread = 2 * c.size, speed = 11 })
end
function mist.hit(at, s)
	Fx.puffs({ at = up(at, 0.8), color = mist.pal.edge, count = 4, size = 2.6 * s, speed = 4, alpha = 0.55, life = 1.1 })
end

------------------------------------------------------------------
-- 3. Кабан: рыжая пыль. Два серпа-клыка снизу вверх, пыль столбами вперёд, из ноздрей бьёт пар
------------------------------------------------------------------
local earth = style({
	pal = { main = rgb(186, 112, 56), edge = rgb(224, 170, 104), accent = rgb(250, 226, 180), core = rgb(255, 244, 222), dark = rgb(66, 34, 16), leaf = "leaf", leaves = { rgb(186, 112, 56), rgb(224, 170, 104), rgb(140, 120, 60) } },
	dust = rgb(198, 146, 98), chips = { rgb(170, 116, 72), rgb(134, 88, 54), rgb(206, 158, 108) },
})
local STEAM = rgb(244, 240, 236)
local function tusks(cf, size, st, y, z)
	for side = -1, 1, 2 do
		Fx.slash({ cf = cf * CFrame.new(side * 2.9 * size, y * size, z * size), r = 2.4 * size, r1 = 3.2 * size, from = -70, to = 86, tilt = 90 + 24 * side, width = 1.6 * size, color = st.slash, core = st.core, dust = st.dust, colors = false, life = 0.62, grow = 0.13, delay = side < 0 and 0 or 0.05, spots = 5 })
	end
end
function earth.gather(c)
	for side = -1, 1, 2 do
		Fx.puffs({ at = up(c.cf * Vector3.new(side * 0.8, 0, 1.6), 0.6), color = earth.dust, count = 6, size = 2.4 * c.size, speed = 7, alpha = 0.8 })
	end
end
function earth.slam(c)
	flash(c, earth)
	tusks(c.cf, c.size, earth, 2, 0.6)
	for k = 1, 4 do -- столбы пыли клином вперёд и в стороны
		Fx.after(k * 0.06, function()
			for _, a in ipairs({ -96, -52, 52, 96 }) do
				local p = c.ground(c.at + (c.cf * CFrame.Angles(0, math.rad(a), 0)).LookVector * 2.9 * k * c.size)
				for h = 0, 1 do
					Fx.puffs({ at = up(p, 0.8 + h * 1.8 * c.size), color = h == 0 and earth.dust or earth.pal.edge, count = 2, size = (3.8 - h) * c.size, speed = 5, alpha = 0.75, life = 1.1 })
				end
			end
		end)
	end
	Fx.leaves({ center = up(c.at, 1), pal = earth.pal, count = 16, spread = 4 * c.size, speed = 13 })
end
function earth.howl(c)
	for i = 0, 5 do -- пар из ноздрей двумя струями
		Fx.after(i * 0.08, function()
			for side = -1, 1, 2 do
				local m = c.mouth() * CFrame.Angles(math.rad(-18), math.rad(-side * 26), 0)
				Fx.puffs({ at = m * Vector3.new(side * 0.4, 0, -(0.6 + 0.75 * i)) , color = STEAM, count = 2, size = (0.9 + 0.36 * i) * c.size, speed = 3, alpha = 0.85, life = 0.8 })
			end
		end)
	end
end
function earth.zone(kind, info)
	if kind == "charge" then -- за бегущим кабаном встаёт рыжая стена пыли
		local cf, l = info.cf, info.size.Z
		for i = 0, 5 do
			Fx.after(0.08 + i * 0.07, function()
				Fx.puffs({ at = up(info.ground(cf * Vector3.new(0, 0, l * (0.45 - i * 0.17))), 1.4), color = earth.dust, count = 4, size = 5, speed = 6, alpha = 0.8, life = 1.3 })
			end)
		end
	end
end

------------------------------------------------------------------
-- 4. Вожак и стая: багровая луна. Огромный след трёх когтей в воздухе, стая откликается с флангов
------------------------------------------------------------------
local blood = style({
	pal = { main = rgb(206, 32, 44), edge = rgb(255, 104, 92), accent = rgb(255, 176, 150), core = rgb(255, 236, 226), dark = rgb(52, 4, 12) },
	dust = rgb(172, 104, 96), chips = { rgb(150, 70, 66), rgb(110, 44, 46), rgb(214, 128, 112) },
	claws = { { 50, -1.6 }, { 56, -0.5 }, { 56, 0.6 }, { 62, 1.7 } },
})
local function claw(cf, size, color, core, delay)
	for i = -1, 1 do
		Fx.slash({ cf = cf * CFrame.new(i * 1.7 * size, 0, math.abs(i) * 0.4), r = 3.2 * size, r1 = 4.4 * size, from = 80, to = -74, tilt = 58, width = 1.5 * size, color = color, core = core, colors = false, life = 0.7, grow = 0.1, delay = (delay or 0) + (i + 1) * 0.045, spots = 3 })
	end
end
function blood.gather(c)
	Fx.swirl({ cf = Fx.plane(c.at, 4 * c.size, c.ground), r = 4 * c.size, color = blood.pal.main, life = 0.5, open = 0.2, speed = -260, alpha = 0.7 })
end
function blood.slam(c)
	flash(c, blood)
	for side = -1, 1, 2 do -- по три когтя справа и слева от вожака
		claw(c.cf * CFrame.new(side * 4.4 * c.size, 2.4 * c.size, 1.6 * c.size), 0.8 * c.size, blood.slash, blood.core, side < 0 and 0 or 0.08)
	end
	for side = -1, 1, 2 do -- отклик стаи
		claw(c.cf * CFrame.new(side * 9.5 * c.size, 1.8 * c.size, 4 * c.size), 0.6 * c.size, blood.pal.dark, blood.pal.edge, 0.22)
	end
	Fx.leaves({ center = up(c.at, 1), pal = blood.pal, count = 26, spread = 4 * c.size, high = 2, speed = 17 })
	dustWall(c, blood, 2)
end
function blood.howl(c)
	disc(c, Fx.TEX.glow, blood.pal.main, 7, 4.6, 0.95, 0, 1, 0.5)
	Fx.arc({ cf = c.cf * CFrame.new(0, 4.6 * c.size, 3.1 * c.size), pitch = 90, r = 4.4 * c.size, from = 0, to = 350, width = 0.6 * c.size, color = blood.pal.edge, core = blood.core, life = 0.95, draw = 0.4, tail = 0.85 })
	rings(c, Fx.isLite() and 2 or 3, 0.5, blood.pal.main, blood.core, 1.3)
end
function blood.hit(at, s)
	Fx.leaves({ center = up(at, 1.2), pal = blood.pal, count = 9, spread = 1.2 * s, speed = 10 })
end

------------------------------------------------------------------
-- 5. Каменный голем: руны. По песку трескаются голубые разряды, вокруг крутится рунный круг, вверх бьют столбы света
------------------------------------------------------------------
local rune = style({
	pal = { main = rgb(40, 170, 255), edge = rgb(120, 226, 255), accent = rgb(200, 250, 255), core = rgb(240, 254, 255), dark = rgb(6, 34, 74) },
	dust = rgb(170, 184, 196), chips = { rgb(176, 184, 194), rgb(140, 150, 162), rgb(110, 214, 255) },
})
local function runeCircle(c, r, life)
	for k = 0, 1 do -- два кольца из отрезков крутятся навстречу
		for i = 0, 3 do
			Fx.arc({ cf = CFrame.new(c.at), y = 0.5, r = (r - 1.4 * k) * c.size, from = i * 90, to = i * 90 + 62, spin = k == 0 and 70 or -110, width = (0.7 - 0.25 * k) * c.size, color = k == 0 and rune.pal.main or rune.pal.edge, core = rune.core, life = life, draw = 0.2, tail = 0.7, thin = true })
		end
	end
end
function rune.gather(c)
	round(Fx.n(5), function(d, i)
		crack(c.ground, c.at, d, 7 * c.size, 1.5 * c.size, rune.pal.edge, rune.core, 0.4, 0.4, i * 0.02)
	end)
end
function rune.slam(c)
	flash(c, rune, 2)
	round(Fx.n(8), function(d, i)
		crack(c.ground, c.at, d, 0.5, (8 + 3 * (i % 2)) * c.size, rune.pal.main, rune.core, 0.85 * c.size, 0.75, 0.02)
	end, 11)
	runeCircle(c, 6.4, 0.95)
	round(Fx.n(6), function(d, i)
		local p = c.ground(c.at + d * 6.4 * c.size)
		Fx.blade({ a = p, b = up(p, (7 + 2 * (i % 2)) * c.size), width = 0.9 * c.size, color = rune.pal.main, core = rune.core, life = 0.6, delay = 0.08 + i * 0.03, thin = true })
	end, 30)
	dustWall(c, rune, 2)
end
function rune.howl(c)
	Fx.helix({ a = c.cf.Position, b = up(c.cf.Position, 9 * c.size), r = 3.6 * c.size, r1 = 2 * c.size, turns = 1.5, width = 0.8 * c.size, color = rune.pal.edge, core = rune.core, life = 0.75, draw = 0.6 })
	Fx.sparks(c.mouth().Position, rune.pal.edge, 14, 18)
end
function rune.step(at, power, ground)
	round(Fx.n(4), function(d)
		crack(ground, at, d, 0.4, 3.2 * power + 0.6, rune.pal.main, rune.core, 0.35, 0.28)
	end, Fx.rand(0, 90))
end
function rune.zone(_, info)
	round(Fx.n(8), function(d)
		crack(info.ground, info.center, d, 0.4, info.radius * 0.95, rune.pal.main, rune.core, 0.8, 0.6)
	end)
end

------------------------------------------------------------------
-- 6. Мостовой тролль: болотная вода. Удар поднимает водяную корону, из тины всплывают пузыри
------------------------------------------------------------------
local swamp = style({
	pal = { main = rgb(70, 146, 74), edge = rgb(134, 206, 112), accent = rgb(206, 240, 160), core = rgb(236, 255, 214), dark = rgb(18, 50, 30), leaf = "leaf" },
	dust = rgb(134, 156, 108), chips = { rgb(110, 126, 78), rgb(80, 100, 64), rgb(150, 170, 110) },
})
local WATER = { rgb(96, 180, 130), rgb(150, 222, 170), rgb(214, 250, 214) }
local function splash(at, r, count, delay)
	Fx.fountain({ center = at, r = r, high = 1.35, count = count, width = r * 0.075, colors = WATER, core = swamp.core, life = 0.75, delay = delay, thin = true })
	Fx.sparks(up(at, 0.6), WATER[2], 10, 9 + r * 1.6)
end
local function bubbles(at, r, count, s)
	for _ = 1, Fx.n(count) do
		local a, d, size, rise = Fx.rand(0, 6.28), Fx.rand(0.2, 1) * r, Fx.rand(0.4, 1) * s, Fx.rand(3, 7)
		Fx.solid({ shape = Enum.PartType.Ball, material = Enum.Material.Glass, color = WATER[2], life = Fx.rand(0.6, 0.95), delay = Fx.rand(0, 0.3), step = function(k, t)
			return CFrame.new(at + Vector3.new(math.cos(a) * d + math.sin(t * 6 + a) * 0.3, 0.3 + rise * t, math.sin(a) * d)), Vector3.one * math.max(0.05, size * 2 * math.min(1, t * 6) * (k > 0.92 and 1.5 or 1)), k > 0.92 and 0.85 or 0.45
		end })
	end
end
function swamp.gather(c)
	bubbles(c.at, 4 * c.size, 8, 0.6 * c.size)
end
function swamp.slam(c)
	flash(c, swamp, 1.8)
	flatQuad(c, Fx.TEX.swirl, swamp.pal.edge, 9, 1, -200, 0.85)
	splash(c.at, 5.4 * c.size, 16)
	splash(c.at, 9 * c.size, 14, 0.12)
	Fx.leaves({ center = up(c.at, 1), pal = swamp.pal, count = 18, spread = 5 * c.size, high = 3, speed = 14 })
	dustWall(c, swamp, 2, 3.6, 5)
end
function swamp.howl(c)
	for i = 0, 4 do -- зелёная муть из пасти
		Fx.after(i * 0.09, function()
			local m = c.mouth()
			Fx.puffs({ at = m * Vector3.new(0, -0.15 * i, -(0.8 + 1.1 * i) * c.size), color = i % 2 == 0 and swamp.pal.edge or swamp.pal.main, count = 4, size = (1.2 + 0.6 * i) * c.size, speed = 5, alpha = 0.65, life = 0.9 })
		end)
	end
	bubbles(c.at, 7 * c.size, 14, 0.7 * c.size)
end
function swamp.step(at, power)
	splash(at, 1.6 + 1.6 * power, 5)
end
function swamp.hit(at, s)
	splash(at, 3.6 * s, 7)
end
function swamp.zone(kind, info)
	if kind == "roar" then
		bubbles(info.center, info.radius * 0.8, 14, 1)
	else
		splash(info.center, 4.5, 8)
	end
end

------------------------------------------------------------------
-- 10. Два секача: огонь. Два огненных следа расходятся по песку, клыки высекают искры, из пасти жар
------------------------------------------------------------------
local fire = style({
	pal = { main = rgb(255, 106, 22), edge = rgb(255, 180, 50), accent = rgb(255, 232, 130), core = rgb(255, 250, 214), dark = rgb(90, 20, 6)},
	dust = rgb(112, 92, 86), chips = { rgb(120, 74, 56), rgb(84, 56, 50), rgb(255, 150, 60) },
})
local function flame(at, size, delay)
	-- тело огня — мягкие клубы, желтые у земли и рыжие выше; над ними изогнутый язык
	Fx.after(delay or 0, function()
		Fx.puffs({ at = up(at, 0.4 * size), color = fire.pal.edge, count = 3, size = 1.1 * size, speed = 1.6, alpha = 0.95, life = 0.4 })
		Fx.puffs({ at = up(at, 1.1 * size), color = fire.pal.main, count = 3, size = 1.3 * size, speed = 3, alpha = 0.85, life = 0.55 })
		Fx.sparks(up(at, 0.6 * size), fire.pal.edge, 3, 10)
	end)
	Fx.slash({ cf = CFrame.new(up(at, 0.9 * size)) * CFrame.Angles(0, Fx.rand(0, 6.28), 0) * CFrame.new(0, 0, 0.9 * size), r = 1.1 * size, r1 = 1.5 * size, from = -35, to = 75, tilt = 90, width = 0.6 * size, color = fire.pal.main, core = fire.pal.accent,
		colors = false, life = 0.42, grow = 0.12, delay = delay, spots = 1 })
end
function fire.gather(c)
	Fx.sparks(up(c.at, 0.5), fire.pal.edge, 12, 11)
	Fx.puffs({ at = up(c.at, 0.5), color = fire.dust, count = 4, size = 2 * c.size, speed = 4, alpha = 0.7 })
end
function fire.slam(c)
	flash(c, fire)
	tusks(c.cf, 0.9 * c.size, fire, 2, 0.6)
	local count = Fx.isLite() and 3 or 6
	for side = -1, 1, 2 do -- след изгибается, как рога
		for i = 1, count do
			local u = i / count
			local p = c.ground(c.at + (c.cf * CFrame.Angles(0, math.rad(-side * (12 + 62 * u)), 0)).LookVector * (1.5 + 10 * u) * c.size)
			Fx.after(0.04 + 0.3 * u, function()
				flame(p, (1.9 - 0.7 * u) * c.size)
				Fx.puffs({ at = up(p, 1.2), color = fire.dust, count = 1, size = 2.8 * c.size, speed = 4, alpha = 0.6 })
			end)
		end
	end
	for i = 0, 2 do
		Fx.after(i * 0.08, function()
			Fx.sparks(up(c.at, 1), fire.pal.edge, 14, 24)
		end)
	end
end
function fire.howl(c)
	for i = 0, 5 do
		Fx.after(i * 0.07, function()
			local p = c.mouth() * Vector3.new(0, 0, -(0.6 + 1.1 * i) * c.size)
			Fx.puffs({ at = p, color = i < 3 and fire.pal.edge or fire.pal.main, count = 3, size = (0.8 + 0.4 * i) * c.size, speed = 3, alpha = 0.8, life = 0.45 })
			Fx.sparks(p, fire.pal.main, 5, 9)
		end)
	end
	rings(c, 2, 0.3, fire.pal.main, fire.core, 1.6)
end
function fire.hit(at, s)
	Fx.sparks(up(at, 1), fire.pal.edge, 14, 20)
	flame(at, 1.2 * s)
end
function fire.zone(kind, info)
	if kind == "charge" then
		local count = Fx.isLite() and 4 or 8
		for i = 1, count do
			Fx.after(0.07 + 0.42 * i / count, function()
				flame(info.ground(info.cf * Vector3.new((i % 2 * 2 - 1) * info.size.X * 0.22, 0, info.size.Z * (0.5 - i / count))), 1.7)
			end)
		end
	end
end

------------------------------------------------------------------
-- 11. Совет вожаков: гроза. С неба бьют фиолетовые молнии, между ними бежит разряд
------------------------------------------------------------------
local storm = style({
	pal = { main = rgb(138, 70, 255), edge = rgb(192, 142, 255), accent = rgb(236, 214, 255), core = rgb(250, 244, 255), dark = rgb(26, 12, 62) },
	dust = rgb(118, 106, 148), chips = { rgb(122, 112, 150), rgb(90, 80, 118), rgb(190, 150, 255) },
	claws = { { 40, -1 }, { 56, 0 }, { 72, 1 } },
})
local function bolt(p, h, width, delay)
	local lean = Vector3.new(Fx.rand(-2, 2), h, Fx.rand(-2, 2))
	Fx.lightning({ a = p + lean, b = p, n = 6, width = width, color = storm.pal.main, core = storm.core, life = 0.32, delay = delay })
	Fx.after(delay or 0, function()
		Fx.sparks(up(p, 0.4), storm.pal.edge, 8, 15)
		Fx.puffs({ at = up(p, 0.8), color = storm.dust, count = 3, size = 2.6, speed = 6, alpha = 0.7 })
	end)
end
function storm.gather(c)
	for i = 0, 2 do
		Fx.puffs({ at = up(c.at, (7 + i) * c.size), color = storm.pal.dark, count = 3, size = 5 * c.size, speed = 5, alpha = 0.7, life = 1.2 })
	end
	bolt(c.at + c.cf.RightVector * 4 * c.size, 14, 0.5, 0.15)
end
function storm.slam(c)
	flash(c, storm)
	local spots = {}
	local count = Fx.n(6)
	for i = 1, count do -- дугой с боков и за спиной: перед мордой стоит камера
		local a = math.rad(-125 + 250 * (i - 1) / (count - 1))
		spots[i] = c.ground(c.cf * (Vector3.new(math.sin(a), 0, math.cos(a)) * (6 + 2 * (i % 2)) * c.size))
		bolt(spots[i], 17, 0.75 * c.size, 0.02 + i * 0.07)
	end
	for i = 1, #spots - 1 do
		local p, q = spots[i], spots[i + 1]
		Fx.lightning({ a = up(p, 0.6), b = up(q, 0.6), n = 5, width = 0.5, color = storm.pal.edge, core = storm.core, life = 0.35, delay = 0.12 + i * 0.07, thin = true })
	end
	claw(c.cf * CFrame.new(-4.6 * c.size, 2.2 * c.size, 1.6 * c.size), 0.75 * c.size, storm.pal.dark, storm.pal.edge, 0.05)
	dustWall(c, storm, 2)
end
function storm.howl(c)
	for i = 0, 3 do -- разряды веером из пасти
		Fx.after(i * 0.12, function()
			local m = c.mouth()
			for side = -1, 1, 2 do
				Fx.lightning({ a = m.Position, b = m * Vector3.new(side * (1.6 + 1.3 * i) * c.size, (2.4 - 0.6 * i) * c.size, -(3 + 0.4 * i) * c.size), n = 5, width = 0.35 * c.size, color = storm.pal.main, core = storm.core, life = 0.26, thin = true })
			end
		end)
	end
	rings(c, 2, 0.4, storm.pal.edge, storm.core, 1.7)
end
function storm.hit(at, s)
	bolt(at, 9, 0.45 * s, 0.04)
end

------------------------------------------------------------------
-- 12. Голем и его стая: мороз. По песку распускается ледяной узор, вокруг метель, голос несёт снег
------------------------------------------------------------------
local frost = style({
	pal = { main = rgb(150, 214, 255), edge = rgb(212, 240, 255), accent = rgb(255, 255, 255), core = rgb(255, 255, 255), dark = rgb(60, 104, 170) },
	slash = rgb(128, 196, 250), dust = rgb(232, 242, 252), chips = { rgb(220, 240, 255), rgb(170, 214, 246), rgb(240, 250, 255) },
	claws = { { 60, -1.15 }, { 56, 0 }, { 52, 1.15 } },
})
function frost.gather(c)
	round(Fx.n(5), function(d)
		Fx.puffs({ at = up(c.at + d * 4 * c.size, 0.6), color = frost.dust, count = 2, size = 2.6 * c.size, speed = 3, alpha = 0.7 })
	end)
	Fx.leaves({ center = up(c.at, 2), pal = frost.pal, count = 10, spread = 5 * c.size, high = 6, speed = 3, rise = -2, size = 0.5 })
end
function frost.slam(c)
	flash(c, frost, 1.8)
	flatQuad(c, Fx.TEX.flower, frost.pal.main, 8.4, 1.1, 26, 1)
	flatQuad(c, Fx.TEX.flower, frost.pal.accent, 4.6, 1, -40, 0.9)
	round(6, function(d, i) -- лучи снежинки по песку
		local a, b = c.ground(c.at + d * 1.5), c.ground(c.at + d * 10.5 * c.size)
		Fx.blade({ a = up(a, 0.6), b = up(b, 0.6), width = 1.1 * c.size, color = frost.pal.main, core = frost.core, life = 0.85, draw = 0.2, delay = i * 0.015, thin = true })
	end)
	Fx.vortex({ center = c.at, r = 7 * c.size, r0 = 5.4 * c.size, h = 5 * c.size, life = 0.95, pal = frost.pal, bands = 7, width = 0.8 * c.size, alpha = 0.7 })
	dustWall(c, frost, 2, 3.6)
end
function frost.howl(c)
	for i = 1, Fx.n(9) do -- позёмка вперёд прямыми штрихами
		local m = c.mouth()
		local side, h = Fx.rand(-2.6, 2.6), Fx.rand(-1.6, 1.4)
		Fx.slash({ a = m * (Vector3.new(side * 0.35, h * 0.35, -1) * c.size), b = m * (Vector3.new(side * 1.7, h * 1.5, -9) * c.size), width = 0.5 * c.size, color = frost.slash, core = frost.core, dust = frost.dust, colors = false, life = 0.4, grow = 0.14, delay = i * 0.05, spots = 1 })
	end
	Fx.leaves({ center = c.mouth() * Vector3.new(0, 0, -3), pal = frost.pal, count = 18, spread = 3 * c.size, speed = 16, size = 0.55 })
end
function frost.step(at, power)
	local c = { at = at, size = 1, ground = function(p) return Vector3.new(p.X, at.Y, p.Z) end }
	flatQuad(c, Fx.TEX.flower, frost.pal.main, 1.4 + 1.8 * power, 0.6, 20, 0.8)
end
function frost.hit(at, s)
	Fx.leaves({ center = up(at, 1), pal = frost.pal, count = 9, spread = s, speed = 9, size = 0.5 })
end
function frost.zone(_, info)
	flatQuad({ at = info.center, size = 1, ground = info.ground }, Fx.TEX.flower, frost.pal.main, info.radius * 0.95, 1, 26, 0.95)
	Fx.leaves({ center = up(info.center, 1), pal = frost.pal, count = 16, spread = info.radius * 0.7, speed = 12, size = 0.55 })
end

------------------------------------------------------------------
-- 13. Король троллей: золото. Вокруг встаёт корона из золотых клинков, за спиной лучи, сыплются искры
------------------------------------------------------------------
local gold = style({
	pal = { main = rgb(246, 176, 30), edge = rgb(255, 214, 92), accent = rgb(255, 240, 170), core = rgb(255, 252, 226), dark = rgb(84, 24, 82) },
	dust = rgb(214, 184, 130), chips = { rgb(220, 180, 96), rgb(150, 118, 70), rgb(255, 222, 120) },
})
function gold.gather(c)
	round(Fx.n(6), function(d, i)
		local p = c.ground(c.at + d * 4 * c.size)
		Fx.blade({ a = p, b = up(p, 3.5 * c.size), width = 0.3 * c.size, color = gold.pal.edge, core = gold.core, life = 0.42, delay = i * 0.03, thin = true })
	end)
end
function gold.slam(c)
	flash(c, gold, 2.2)
	local count = Fx.isLite() and 6 or 10
	round(count, function(d, i) -- зубцы короны наклонены наружу, через один выше
		local p = c.ground(c.at + d * 6 * c.size)
		local h = (i % 2 == 0 and 7.4 or 4.6) * c.size
		Fx.blade({ a = p, b = p + d * h * 0.28 + Vector3.new(0, h, 0), width = 1.7 * c.size, color = gold.pal.main, core = gold.core, life = 0.95, draw = 0.16, tail = 0.72, delay = 0.03 + i * 0.012, thin = true })
	end)
	for k = 0, 1 do -- обод короны
		for i = 0, 2 do
			Fx.slash({ cf = CFrame.new(c.at), y = 0.5 + 0.9 * k * c.size, r = 3 * c.size, r1 = (6.1 + 0.2 * k) * c.size, from = i * 120 + k * 60, to = i * 120 + k * 60 + 118, width = (1.7 - 0.6 * k) * c.size, color = k == 0 and gold.slash or gold.pal.dark, core = gold.core, colors = false, life = 0.85, grow = 0.09, spots = 2 })
		end
	end
	for i = 0, 2 do
		Fx.after(i * 0.09, function()
			Fx.sparks(up(c.at, 1 + 2 * i), gold.pal.edge, 16, 26)
		end)
	end
	dustWall(c, gold, 2)
end
function gold.howl(c)
	local cf = c.cf * CFrame.new(0, 5 * c.size, 2.4 * c.size)
	local rays = Fx.isLite() and 5 or 10
	for i = 0, rays - 1 do -- солнце за спиной
		local a = i / rays * 6.283
		local d = cf:VectorToWorldSpace(Vector3.new(math.cos(a), math.sin(a), 0))
		Fx.blade({ a = cf.Position + d * 2.6 * c.size, b = cf.Position + d * (i % 2 == 0 and 8 or 5.6) * c.size, width = 0.9 * c.size, color = gold.pal.main, core = gold.pal.accent, life = 0.7, draw = 0.25, tail = 0.6, thin = true })
	end
	disc(c, Fx.TEX.glow, gold.pal.edge, 5, 5, 0.75, 0, 0.7, 1)
	rings(c, 2, 0.35, gold.pal.edge, gold.core, 1.5)
end
function gold.step(at, power)
	Fx.sparks(up(at, 0.4), gold.pal.edge, 5 + 6 * power, 10 + 6 * power)
end
function gold.hit(at, s)
	Fx.sparks(up(at, 0.8), gold.pal.edge, 16, 22)
	round(Fx.n(5), function(d)
		Fx.blade({ a = at + d * 1.4 * s, b = at + d * 3 * s + Vector3.new(0, 3.4 * s, 0), width = 0.6 * s, color = gold.pal.main, core = gold.core, life = 0.45 })
	end)
end
function gold.zone(_, info)
	Fx.sparks(up(info.center, 2), gold.pal.edge, 18, 26)
end

------------------------------------------------------------------
-- Минотавр: лабиринт. По песку от копыт расходятся ходы лабиринта, как узор на его доспехе, голос гудит бронзой
------------------------------------------------------------------
local maze = style({
	pal = { main = rgb(214, 138, 62), edge = rgb(240, 190, 112), accent = rgb(255, 226, 168), core = rgb(255, 244, 214), dark = rgb(74, 34, 28) },
	dust = rgb(206, 176, 132), chips = { rgb(190, 146, 92), rgb(140, 100, 66), rgb(226, 190, 132) },
})
-- завиток меандра: { вбок, вперёд } от угла, длина стороны 1
local KEY = { { 0, 0 }, { 0, 1 }, { 1, 1 }, { 1, 0.25 }, { 0.36, 0.25 }, { 0.36, 0.64 }, { 0.68, 0.64 } }
-- at, right и ahead — угол и стороны завитка на песке; линии рисуются одна за другой
local function meander(ground, at, right, ahead, r, width, life, delay)
	for i = 1, #KEY - 1 do
		local p, q = KEY[i], KEY[i + 1]
		Fx.blade({ a = up(ground(at + (right * p[1] + ahead * p[2]) * r), 0.4), b = up(ground(at + (right * q[1] + ahead * q[2]) * r), 0.4), width = width,
			color = maze.pal.main, core = maze.core, life = life, draw = 0.08, tail = 0.7, delay = delay + (i - 1) * 0.05, thin = true })
	end
end
function maze.gather(c)
	round(Fx.n(5), function(d)
		Fx.puffs({ at = up(c.at + d * 3.4 * c.size, 0.5), color = maze.dust, count = 2, size = 2.4 * c.size, speed = 3, alpha = 0.7 })
	end)
end
function maze.slam(c)
	flash(c, maze, 1.8)
	for i = 0, 3 do -- четыре завитка, каждый повёрнут на четверть
		local cf = c.cf * CFrame.Angles(0, math.rad(45 + i * 90), 0)
		meander(c.ground, c.at + cf.LookVector * 1.6 * c.size, cf.RightVector, cf.LookVector, 6.4 * c.size, 0.9 * c.size, 0.95, 0.02 + i * 0.03)
	end
	dustWall(c, maze, 3)
end
function maze.howl(c)
	rings(c, Fx.isLite() and 2 or 5, 0.5, maze.pal.edge, maze.core, 1.2)
	for side = -1, 1, 2 do -- пар из ноздрей
		Fx.puffs({ at = c.mouth() * Vector3.new(side * 0.5 * c.size, 0, -0.8 * c.size), color = maze.pal.accent, count = 4, size = 1.2 * c.size, speed = 7, alpha = 0.7, life = 0.6 })
	end
end
function maze.step(at, power)
	Fx.sparks(up(at, 0.3), maze.pal.edge, 3 + 4 * power, 8 + 5 * power)
end
function maze.hit(at, s)
	Fx.sparks(up(at, 0.8), maze.pal.edge, 12, 20)
end
function maze.zone(kind, info)
	if kind ~= "charge" then
		meander(info.ground, info.center, Vector3.xAxis, Vector3.zAxis, 3, 0.6, 0.6, 0)
	end
	Fx.sparks(up(info.center, 1), maze.pal.edge, 12, 20)
end

------------------------------------------------------------------
-- Медный робот: котёл. Пар клубами, искры, медные обручи
------------------------------------------------------------------
local boiler = style({
	pal = { main = rgb(224, 120, 58), edge = rgb(255, 176, 96), accent = rgb(255, 224, 160), core = rgb(255, 246, 226), dark = rgb(74, 40, 28) },
	dust = rgb(232, 226, 216), chips = { rgb(184, 104, 58), rgb(112, 74, 54), rgb(232, 160, 96) },
})
function boiler.gather(c)
	round(Fx.n(6), function(d) -- пар выбивается из-под ног
		Fx.puffs({ at = up(c.at + d * 3 * c.size, 0.6), color = boiler.dust, count = 2, size = 2.6 * c.size, speed = 5, alpha = 0.75 })
	end)
end
function boiler.slam(c)
	flash(c, boiler, 1.8)
	for i = 0, 1 do
		Fx.ring({ center = c.ground(c.at), r = 1, r1 = (7 + 4 * i) * c.size, width = 1.1 * c.size, color = boiler.pal.main, core = boiler.core, life = 0.6, delay = i * 0.12 })
	end
	Fx.sparks(up(c.at, 1), boiler.pal.edge, 24, 28)
	dustWall(c, boiler, 3, 3.6, 9)
end
function boiler.howl(c)
	rings(c, Fx.isLite() and 2 or 4, 0.5, boiler.pal.edge, boiler.core, 1.2)
	for side = -1, 1, 2 do -- свистит из труб
		for i = 0, Fx.n(4) do
			Fx.after(i * 0.1, function()
				Fx.puffs({ at = c.cf * Vector3.new(side * 1.9 * c.size, 7.8 * c.size, 1.4 * c.size), color = boiler.dust, count = 2, size = 2 * c.size, speed = 4, rise = 14, alpha = 0.8, life = 1 })
			end)
		end
	end
end
function boiler.step(at, power)
	Fx.puffs({ at = up(at, 0.4), color = boiler.dust, count = 1 + math.floor(2 * power), size = 1.4 + power, speed = 4, alpha = 0.6, life = 0.6 })
end
function boiler.hit(at, s)
	Fx.sparks(up(at, 0.8), boiler.pal.edge, 16, 24)
	Fx.puffs({ at = up(at, 0.8), color = boiler.dust, count = 3, size = 2.2 * s, speed = 6, alpha = 0.7 })
end
function boiler.zone(_, info)
	Fx.sparks(up(info.center, 1), boiler.pal.edge, 14, 22)
end

------------------------------------------------------------------
-- Могильщик: холодный свет фонаря и сырая земля
------------------------------------------------------------------
local grave = style({
	pal = { main = rgb(120, 180, 226), edge = rgb(170, 214, 246), accent = rgb(214, 236, 255), core = rgb(240, 250, 255), dark = rgb(24, 28, 40) },
	dust = rgb(86, 70, 58), chips = { rgb(58, 42, 32), rgb(40, 29, 23), rgb(82, 60, 44) },
})
function grave.gather(c)
	round(Fx.n(6), function(d) -- земля шевелится вокруг
		Fx.puffs({ at = up(c.at + d * 3 * c.size, 0.5), color = grave.dust, count = 2, size = 2.2 * c.size, speed = 3, alpha = 0.7 })
	end)
end
function grave.slam(c)
	flash(c, grave, 1.4)
	for i = 0, 2 do -- волны света расходятся по песку, как от колокола
		Fx.ring({ center = c.ground(c.at), r = 1, r1 = (6 + 4 * i) * c.size, width = (1 - 0.2 * i) * c.size, color = grave.pal.main, core = grave.core, life = 0.75, delay = i * 0.16 })
	end
	dustWall(c, grave, 3)
end
function grave.howl(c)
	rings(c, Fx.isLite() and 2 or 3, 0.5, grave.pal.edge, grave.core, 1)
end
function grave.step(at, power)
	Fx.puffs({ at = up(at, 0.3), color = grave.dust, count = 1 + math.floor(2 * power), size = 1.2 + power, speed = 3, alpha = 0.6, life = 0.6 })
end
function grave.hit(at, s)
	Fx.sparks(up(at, 0.8), grave.pal.edge, 8, 16)
	Fx.puffs({ at = up(at, 0.8), color = grave.dust, count = 4, size = 2 * s, speed = 6, alpha = 0.7 })
end
function grave.zone(_, info)
	Fx.puffs({ at = up(info.center, 0.8), color = grave.dust, count = 6, size = 3, speed = 8, alpha = 0.75 })
	Fx.sparks(up(info.center, 1), grave.pal.edge, 8, 16)
end

------------------------------------------------------------------
-- Ходячий город: пыль улиц, синий огонь маяка и тёплые искры окон
------------------------------------------------------------------
local town = style({
	pal = { main = rgb(86, 176, 255), edge = rgb(255, 206, 110), accent = rgb(255, 236, 190), core = rgb(236, 248, 255), dark = rgb(44, 40, 58) },
	dust = rgb(190, 170, 150), chips = { rgb(150, 120, 100), rgb(96, 84, 90), rgb(200, 160, 120) },
})
function town.gather(c)
	round(Fx.n(6), function(d)
		Fx.puffs({ at = up(c.at + d * 4 * c.size, 0.5), color = town.dust, count = 2, size = 2.8 * c.size, speed = 4, alpha = 0.7 })
	end)
end
function town.slam(c)
	flash(c, town, 2)
	for i = 0, 1 do
		Fx.ring({ center = c.ground(c.at), r = 1, r1 = (9 + 5 * i) * c.size, width = 1.2 * c.size, color = i == 0 and town.pal.main or town.pal.edge, core = town.core, life = 0.7, delay = i * 0.14 })
	end
	dustWall(c, town, 4, 3.8, 9)
end
function town.howl(c)
	rings(c, Fx.isLite() and 2 or 4, 0.5, town.pal.main, town.core, 1.3)
end
function town.step(at, power)
	Fx.puffs({ at = up(at, 0.4), color = town.dust, count = 2 + math.floor(3 * power), size = 1.8 + power, speed = 6, alpha = 0.7, life = 0.8 })
end
function town.hit(at, s)
	Fx.sparks(up(at, 0.8), town.pal.edge, 14, 22)
	Fx.puffs({ at = up(at, 0.8), color = town.dust, count = 3, size = 2.2 * s, speed = 6, alpha = 0.7 })
end
function town.zone(_, info)
	Fx.sparks(up(info.center, 1), town.pal.edge, 12, 20)
end

------------------------------------------------------------------
-- Паладин тьмы: лиловый огонь молота и последнее золото
------------------------------------------------------------------
local fallen = style({
	pal = { main = rgb(158, 70, 255), edge = rgb(255, 206, 120), accent = rgb(232, 200, 255), core = rgb(248, 238, 255), dark = rgb(40, 16, 66) },
	dust = rgb(176, 156, 132), chips = { rgb(206, 178, 132), rgb(150, 128, 104), rgb(110, 84, 140) },
})
function fallen.gather(c)
	round(Fx.n(6), function(d)
		Fx.sparks(up(c.at + d * 4 * c.size, 1), fallen.pal.main, 3, 9)
	end)
end
function fallen.slam(c)
	flash(c, fallen, 2)
	Fx.ring({ center = c.ground(c.at), r = 1, r1 = 14 * c.size, width = 1.3 * c.size, color = fallen.pal.main, core = fallen.core, life = 0.7 })
	dustWall(c, fallen, 4, 3.6, 9)
end
function fallen.howl(c)
	rings(c, Fx.isLite() and 2 or 4, 0.5, fallen.pal.main, fallen.core, 1.2)
end
function fallen.step(at, power)
	Fx.puffs({ at = up(at, 0.4), color = fallen.dust, count = 1 + math.floor(3 * power), size = 1.6 + power, speed = 5, alpha = 0.65, life = 0.7 })
end
function fallen.hit(at, s)
	Fx.sparks(up(at, 0.8), fallen.pal.main, 12, 22)
	Fx.puffs({ at = up(at, 0.8), color = fallen.dust, count = 3, size = 2.2 * s, speed = 6, alpha = 0.7 })
end
function fallen.zone(_, info)
	Fx.sparks(up(info.center, 1), fallen.pal.main, 14, 22)
end

BossFx.List = { moon, grave, mist, blood, rune, swamp, rune, blood, storm, fire, storm, frost, gold }
BossFx.Looks = { minotaur = maze, robot = boiler, city = town, gravedigger = grave, paladin = fallen, yeti = frost, fakir = fire, juggler = fire, drummer = fire } -- кому облик положен по существу, а не по номеру арки

-- Облик босса по номеру арки; у существ лагерей его нет
function BossFx.of(level, look)
	return level and (BossFx.Looks[look] or BossFx.List[level]) or nil
end

return BossFx
