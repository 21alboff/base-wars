-- ModuleScript "SkillDemos" -> ReplicatedStorage.Shared
-- Показы способностей в окне прокачки (просьба ilias 24.12: «картинка в анимации, как видео, как способность
-- выглядит со стороны» — для каждой способности каждого класса). Здесь только сцена: кто где стоит в секунду t,
-- что летит и вспыхивает. Чисто, без Roblox: рисует её src/client/SkillDemo.lua во ViewportFrame, кадры без
-- Studio — tests/preview/skilldemos.py. Лучи и искры Roblox во ViewportFrame не показывает, поэтому всё собрано
-- из простых фигур: шар, диск, брусок, линия, свечение, и подписей.
--
-- Demos.at("mage.Q.A", t) -> { hero, foes, bones, walls, fx, show }
--   hero  = { x, y, z, yaw, pose, blade, alpha } — pose и blade считает SkillPoses; yaw 0 — смотрит вправо (+X)
--   foes  = { { x, y, z, yaw, tilt, roll, hit, fade, tint } } — волки: yaw 0 — смотрят влево, на героя;
--           tilt — приподнял перед, roll — лёг на бок
--   bones = { { x, z, yaw, rise, step, swing } } — скелеты, walls = { { x, z, rise } } — звенья костяной стены
--   fx    = { { kind, ... } }: ball x y z r | disc x y z r h | box x y z sx sy sz rx ry rz | line ax ay az bx by bz w |
--           glow x y z r | text x y z text size; у всех c — цвет { r, g, b } и a — видимость 0..1
-- «strike.<класс>» — серия ударов оружием: показ для усилений самого героя.

local SkillDemos = {}

local sin, cos, pi, abs, min, max, sqrt = math.sin, math.cos, math.pi, math.abs, math.min, math.max, math.sqrt

-- Больше этого разом не рисуем: запас деталей в SkillDemo такого размера, тест следит
SkillDemos.LIMIT = { ball = 26, disc = 4, box = 34, line = 46, glow = 8, text = 4 }

local PAL = {
	mage = { core = { 215, 250, 255 }, main = { 110, 150, 255 }, edge = { 235, 120, 255 }, accent = { 120, 240, 255 } },
	rogue = { core = { 235, 255, 220 }, main = { 70, 225, 105 }, edge = { 170, 255, 90 }, accent = { 255, 196, 70 } },
	necro = { core = { 255, 225, 255 }, main = { 178, 80, 235 }, edge = { 130, 255, 150 }, accent = { 255, 80, 130 } },
}
local WHITE, GOLD, GREEN, RED = { 255, 255, 255 }, { 255, 214, 90 }, { 130, 255, 140 }, { 255, 110, 90 }
local BONE, STONE, SMOKE, VENOM = { 226, 218, 196 }, { 120, 112, 112 }, { 112, 124, 116 }, { 120, 235, 70 }

local function clamp01(x)
	return max(0, min(1, x))
end
-- доля пути от a до b
local function part(t, a, b)
	return clamp01((t - a) / (b - a))
end
local function out(k)
	return 1 - (1 - k) * (1 - k)
end
local function soft(k)
	return k * k * (3 - 2 * k)
end
local function lerp(a, b, k)
	return a + (b - a) * k
end

------------------------------------------------------------------
-- Кисти: каждая добавляет фигуры в s.fx
------------------------------------------------------------------
local function add(s, f)
	if f.a > 0.02 then
		table.insert(s.fx, f)
	end
end
local function ball(s, x, y, z, r, c, a)
	add(s, { kind = "ball", x = x, y = y, z = z, r = r, c = c, a = a or 1 })
end
local function disc(s, x, y, z, r, c, a, h)
	add(s, { kind = "disc", x = x, y = y, z = z, r = r, h = h or 0.08, c = c, a = a or 1 })
end
local function box(s, x, y, z, sx, sy, sz, c, a, rx, ry, rz)
	add(s, { kind = "box", x = x, y = y, z = z, sx = sx, sy = sy, sz = sz, rx = rx or 0, ry = ry or 0, rz = rz or 0, c = c, a = a or 1 })
end
local function line(s, ax, ay, az, bx, by, bz, w, c, a)
	add(s, { kind = "line", ax = ax, ay = ay, az = az, bx = bx, by = by, bz = bz, w = w, c = c, a = a or 1 })
end
local function glow(s, x, y, z, r, c, a)
	add(s, { kind = "glow", x = x, y = y, z = z, r = r, c = c, a = a or 1 })
end

-- Кольцо из отрезков
local function ring(s, x, y, z, r, w, c, a, n, turn)
	n = n or 14
	turn = turn or 0
	for i = 1, n do
		local p, q = turn + (i - 1) / n * 2 * pi, turn + (i - 0.12) / n * 2 * pi
		line(s, x + cos(p) * r, y, z + sin(p) * r, x + cos(q) * r, y, z + sin(q) * r, w, c, a)
	end
end

-- Надпись всплывает и тает
local function say(s, t, at, x, y, z, text, c, size)
	local k = (t - at) / 0.95
	if k >= 0 and k < 1 then
		add(s, { kind = "text", x = x, y = y + 1.6 * out(k), z = z, text = text, size = size or 1, c = c, a = k > 0.6 and (1 - k) / 0.4 or 1 })
	end
end

-- Взрыв: вспышка, волна по земле и осколки
local function burst(s, t, at, x, z, r, pal, n)
	local k = part(t, at, at + 0.6)
	if t < at or k >= 1 then
		return
	end
	local o = out(k)
	glow(s, x, 1.5, z, r * (0.7 + 0.8 * o), pal.main, 0.9 * (1 - k))
	ball(s, x, 0.8, z, r * 0.62 * o, pal.main, 0.5 * (1 - k))
	ball(s, x, 0.8, z, r * 0.36 * o, pal.core, 0.8 * (1 - k))
	ring(s, x, 0.2, z, r * o, 0.4 * (1 - k) + 0.08, pal.edge, 1 - k)
	n = n or 7
	for i = 1, n do
		local a = i / n * 2 * pi + 0.5
		local d = r * 0.95 * o
		box(s, x + cos(a) * d, 0.4 + 9 * k * (1 - k), z + sin(a) * d, 0.35, 0.35, 0.35, i % 2 == 0 and pal.accent or STONE, 1 - k * k, t * 7 + i, a, 0)
	end
end

-- Серп удара: дуга перед бойцом. dir — куда смотрит (1 вправо, -1 влево), up — наклон плоскости
local function slash(s, t, at, x, y, z, r, dir, pal, up, wide)
	local k = part(t, at, at + 0.34)
	if t < at or k >= 1 then
		return
	end
	local n = 8
	local head = out(part(t, at, at + 0.14))
	wide = wide or 2.2
	for i = 1, n do
		local p, q = (i - 1) / n, i / n
		if p < head then
			local a, b = -wide / 2 + wide * p, -wide / 2 + wide * min(q, head)
			local w = 0.75 * sin(pi * (p + 0.06)) * (1 - k * 0.6)
			local ax, az, bx, bz = cos(a) * r * dir, sin(a) * r, cos(b) * r * dir, sin(b) * r
			line(s, x + ax, y + az * (up or 0), z + az, x + bx, y + bz * (up or 0), z + bz, w, i > n / 2 and pal.core or pal.main, (1 - k) * 0.95)
		end
	end
end

------------------------------------------------------------------
-- Актёры
------------------------------------------------------------------
-- keys — { {t, x}, ... }: где боец по X в момент t
local function track(keys, t)
	local a = keys[1]
	for i = 2, #keys do
		local b = keys[i]
		if t < b[1] then
			return lerp(a[2], b[2], soft(part(t, a[1], b[1])))
		end
		a = b
	end
	return a[2]
end

local function foe(s, x, z)
	local f = { x = x, y = 0, z = z, yaw = 0, tilt = 0, roll = 0, hit = 0, fade = 0 }
	table.insert(s.foes, f)
	return f
end
-- Удар по волку: вспышка и отдача на back стадов
local function hurt(f, t, at, back)
	if t >= at then
		f.hit = max(f.hit, 1 - part(t, at, at + 0.3))
		f.x += (back or 0.5) * out(part(t, at, at + 0.35))
		f.tilt += 0.22 * sin(pi * part(t, at, at + 0.35))
	end
end
local function die(f, t, at)
	local k = part(t, at, at + 0.55)
	f.roll = 1.5 * out(k)
	f.fade = max(f.fade, part(t, at + 0.35, at + 0.75))
end
-- Волк бросается на героя: прыжок вперёд на reach стадов и обратно. Удар приходит в at.
local function lunge(f, t, at, reach)
	local k = part(t, at - 0.28, at)
	local back = part(t, at + 0.05, at + 0.5)
	if t >= at - 0.6 and t < at + 0.5 then
		local wind = part(t, at - 0.6, at - 0.28)
		f.x += 0.7 * soft(wind) * (1 - k) - reach * (k * k) * (1 - soft(back))
		f.y += 1.5 * sin(pi * k)
		f.tilt += 0.25 * wind * (1 - k)
	end
end

local Poses -- SkillPoses: поза в момент способности

-- Поза способности или удара, начатых в at. Возвращает true, пока она идёт
local function act(s, t, at, skill)
	if t >= at and t < at + Poses.length(skill) then
		s.hero.pose, s.hero.blade = Poses.sample(skill, t - at)
		return true
	end
	return false
end
local function cast(s, t, at, class, slot, v)
	return act(s, t, at, Poses.get(class, slot, v))
end
local HIT = 0.12 -- удар серии попадает через столько
local function strike(s, t, at, class, index)
	return act(s, t, at, Poses.strikeOf(class, index))
end
local function run(s, t, speed)
	local p = t * speed
	s.hero.pose = {
		root = { -10, 0, 0, 0, 0.15 * abs(sin(p)), 0 }, waist = { -6, 0, 0 },
		rs = { -45 * sin(p), 0, 6 }, re = { 60, 0, 0 }, ls = { 45 * sin(p), 0, -6 }, le = { 60, 0, 0 },
		rh = { 48 * sin(p), 0, 0 }, rk = { -35 - 35 * cos(p), 0, 0 }, lh = { -48 * sin(p), 0, 0 }, lk = { -35 + 35 * cos(p), 0, 0 },
	}
	s.hero.blade = 60
end

-- Заряд посоха: летит от навершия к цели
local function bolt(s, t, at, x0, x1, z1, pal, big)
	local k = part(t, at, at + 0.2)
	if t >= at and k < 1 then
		local x, z, r = lerp(x0, x1, k), lerp(0, z1, k), big and 0.75 or 0.5
		glow(s, x, 3, z, r * 3.4, pal.main, 0.8)
		ball(s, x, 3, z, r, pal.core)
		line(s, max(x0, x - 3.4), 3, z * 0.7, x, 3, z, r, pal.accent, 0.6)
	end
end

local function skeleton(s, x, z, t, born)
	local b = { x = x, z = z, yaw = 0, rise = out(part(t, born, born + 0.45)), step = 0, swing = 0 }
	if t >= born then
		table.insert(s.bones, b)
		local k = part(t, born, born + 0.7)
		disc(s, x, 0.06, z, 1.7, PAL.necro.main, 0.6 * (1 - k))
		if k < 1 then
			glow(s, x, 1, z, 3, PAL.necro.edge, 0.7 * (1 - k))
		end
	end
	return b
end
-- Скелет бежит к точке и рубит раз в beat секунд
local function fight(b, t, from, to, x, beat)
	local k = part(t, from, to)
	if k < 1 then
		b.step = k > 0 and t * 11 or 0
	else
		local p = (t - to) % beat
		b.swing = p < 0.18 and 150 * p / 0.18 or p < 0.32 and 150 - 120 * (p - 0.18) / 0.14 or p < 0.55 and 30 * (1 - (p - 0.32) / 0.23) or 0
	end
	b.x = lerp(b.x, x, soft(k))
end

------------------------------------------------------------------
-- Сцены. time — длина круга, wide — сколько стадов видно по ширине
------------------------------------------------------------------
local S = {}
SkillDemos.scenes = S

S["mage.Q.A"] = { time = 3, wide = 24, play = function(t, s)
	local p, go, x0, x1 = PAL.mage, 0.6, -8, 3
	local fly = part(t, go, go + 0.34)
	s.hero.x = lerp(x0, x1, fly)
	s.hero.y = 4 * 4 * fly * (1 - fly)
	if not cast(s, t, go, "mage", "Q", "A") then
		s.hero.alpha = 1
	end
	local fade = 1 - part(t, go + 0.1, go + 0.7)
	if t >= go and fade > 0 then
		glow(s, x0, 2.6, 0, 4, p.accent, fade)
		line(s, x0, 0, 0, x0, 7 * out(part(t, go, go + 0.2)), 0, 1.1 * fade, p.accent, 0.8 * fade)
		-- путь по воздуху
		for i = 0, 6 do
			local a, b = i / 7, (i + 1) / 7
			if b <= fly + 0.01 then
				line(s, lerp(x0, x1, a), 3 + 16 * a * (1 - a), 0, lerp(x0, x1, b), 3 + 16 * b * (1 - b), 0, 0.5 * fade, i % 2 == 0 and p.edge or p.accent, fade)
			end
		end
	end
	burst(s, t, go + 0.34, x1, 0, 6, p)
	for i, z in ipairs({ -3.4, 2.6 }) do
		local f = foe(s, 5.6, z)
		hurt(f, t, go + 0.38, 3.2)
		say(s, t, go + 0.4, 6.5 + i, 3.6, z, "урон", WHITE)
	end
end }

S["mage.Q.B"] = { time = 3.6, wide = 20, play = function(t, s)
	local p, go = PAL.mage, 0.4
	s.hero.x = -2.5
	cast(s, t, go, "mage", "Q", "B")
	local up = out(part(t, go, go + 0.3)) * (1 - part(t, 3.1, 3.35))
	local f, g = foe(s, 5, -1.4), foe(s, 5.4, 2)
	local hits = { { f, 1.45 }, { g, 2.2 } }
	local shock = 0
	for _, h in ipairs(hits) do
		lunge(h[1], t, h[2], 3.2)
		if t >= h[2] then
			shock = max(shock, 1 - part(t, h[2], h[2] + 0.35))
			hurt(h[1], t, h[2], 0.6)
			h[1].hit = 0
		end
		say(s, t, h[2], -2.5, 6.2, 0, "урона нет", p.accent)
	end
	if up > 0 then
		ball(s, -2.5, 3, 0, 4.1 * up, p.main, 0.26 + 0.3 * shock)
		ring(s, -2.5, 3, 0, 4.2 * up, 0.2, p.accent, 0.9 * up, 12, t * 2)
		ring(s, -2.5, 0.2, 0, 4.4 * up, 0.24, p.edge, 0.9 * up, 12, -t)
		if shock > 0 then
			glow(s, 1.4, 3, 0.4, 3.4, p.core, shock)
		end
	end
end }

S["mage.W.A"] = { time = 3.4, wide = 24, play = function(t, s)
	local p, go, x, r = PAL.mage, 0.5, 4.5, 6
	s.hero.x = -8
	cast(s, t, go, "mage", "W", "A")
	local hit = go + 0.2
	burst(s, t, hit, x, 0, r, p)
	local live = (t >= hit and 1 or 0) * (1 - part(t, hit + 1.9, hit + 2.2))
	if live > 0 then
		disc(s, x, 0.06, 0, r, p.main, 0.38 * live)
		ring(s, x, 0.16, 0, r, 0.26, p.edge, live, 14, t * 1.5)
		for i = 1, 8 do
			local a, h = i / 8 * 2 * pi, 2.4 + (i % 3)
			local g = out(part(t, hit, hit + 0.18)) * (1 - part(t, hit + 0.8, hit + 1.2))
			box(s, x + cos(a) * r * 0.8, h * g / 2 - 0.2, sin(a) * r * 0.8, 0.7, h * g + 0.1, 0.7, i % 2 == 0 and p.accent or p.edge, g > 0.02 and 0.9 or 0, 0, -a, 0.3)
		end
	end
	for i, at in ipairs({ { 2, -2.4 }, { 5.6, 0.4 }, { 3.2, 3 } }) do
		local f = foe(s, at[1] + 1.2, at[2])
		hurt(f, t, hit, 0)
		f.x -= 1.4 * part(t, hit + 0.4, 3.2) -- ползут еле-еле
		f.tint = live > 0 and p.main or nil
		say(s, t, hit + 0.05, at[1] + 1, 3.6, at[2], "урон", WHITE)
		if i == 2 then
			say(s, t, hit + 0.9, at[1], 3.8, at[2], "медленнее", p.accent)
		end
	end
end }

S["mage.W.B"] = { time = 3, wide = 26, play = function(t, s)
	local p, go, x0 = PAL.mage, 0.6, -9
	s.hero.x = x0
	cast(s, t, go, "mage", "W", "B")
	local fly, live = part(t, go + 0.13, go + 0.43), 1 - part(t, go + 0.4, go + 0.9)
	if t >= go + 0.13 and live > 0 then
		local x = lerp(x0 + 3, 13, fly)
		line(s, x0 + 3, 2.6, 0, x, 2.6, 0, 1 * live, p.main, 0.75 * live)
		line(s, x0 + 3, 2.6, 0, x, 2.6, 0, 0.42 * live, p.core, live)
		glow(s, x, 2.6, 0, 3.6, p.accent, live)
		for i = 1, 5 do
			local rx = lerp(x0 + 4, x, i / 5)
			for q = 0, 3 do
				local a, b = q / 4 * 2 * pi + t * 9, (q + 0.8) / 4 * 2 * pi + t * 9
				line(s, rx, 2.6 + cos(a) * 1.1, sin(a) * 1.1, rx, 2.6 + cos(b) * 1.1, sin(b) * 1.1, 0.16, p.edge, live * 0.9)
			end
		end
	end
	for i, x in ipairs({ -1, 4, 9 }) do
		local f = foe(s, x, i == 2 and 0.7 or -0.5)
		hurt(f, t, go + 0.15 + i * 0.08, 1.2)
		say(s, t, go + 0.15 + i * 0.08, x + 0.6, 3.6, 0, "урон", WHITE)
	end
end }

-- Призыв копий: s.clones = { { x, z, a } } — где копии от мага и насколько видны. Позу мага они повторяют сами
local CLONES = { { -1, 5 }, { -1, -5 }, { -3, -9.5 } }
S["mage.R.A"] = { time = 4.8, wide = 25, play = function(t, s)
	local p, go, x0 = PAL.mage, 0.4, -7
	s.hero.x = x0
	cast(s, t, go, "mage", "R", "A")
	burst(s, t, go + 0.2, x0, 0, 5, p)
	s.clones = {}
	local out_ = out(part(t, go + 0.2, go + 0.65))
	for i, c in ipairs(CLONES) do
		s.clones[i] = { x = c[1] * out_, z = c[2] * out_, a = out_ * (1 - part(t, 4.4, 4.7)) }
		glow(s, x0 + c[1], 2, c[2], 3, p.accent, sin(pi * part(t, go + 0.3, go + 0.8)))
	end
	local f = foe(s, 5, 0)
	local others = { foe(s, 8, 2.6), foe(s, 8.4, -2.8) }
	for n, at in ipairs({ 1.5, 2.1 }) do
		strike(s, t, at, "mage", n)
		bolt(s, t, at + 0.09, x0 + 2, 5, 0, p)
		hurt(f, t, at + 0.25, 0.25)
		for i = 1, 3 do
			hurt(f, t, at + 0.25 + 0.12 * i, 0.12)
		end
	end
	for i = 1, 3 do
		say(s, t, 1.75 + 0.12 * i, 0.6 + 2.6 * i, 3.6, 0, "35%", p.accent, 0.8)
	end
	cast(s, t, 2.9, "mage", "W", "B")
	hurt(f, t, 3.05, 0.6)
	for _, o in ipairs(others) do
		hurt(o, t, 3.15, 0.8)
	end
	for i = 1, 3 do
		hurt(f, t, 3.05 + 0.12 * i, 0.3)
	end
	say(s, t, 3.3, 5, 4.2, 0, "3 × 35%", p.accent, 1.1)
end }

-- Арумагус: маг сжался и стал сгустком (hero.alpha = 0), дальше луч, волна, нити и взрыв
-- Арумагус: маг взлетает и собирается в шар маны, из него вырастает исполин. Бежит к волкам, бьёт лучом из груди,
-- кулаками поднимает волну, выкачивает силу, втягивается обратно в шар и взрывается; на землю падает маг.
-- s.giant — { движение, секунда в нём, вес, x, z } и то же для движения, из которого он переходит
local ARUMAGUS = { x = -9, stand = -1.5, form = 0.55, run = 2.05, beam = 3.2, nova = 5.0, drain = 6.15, boom = 8.1 }
ARUMAGUS.blast = ARUMAGUS.boom + 0.45
SkillDemos.ARUMAGUS = ARUMAGUS
local FLOCK = { { 8.6, 0.2 }, { 9.6, -3.4 }, { 9.2, 3.6 }, { 12, -1.6 }, { 12.2, 2.4 } }
function ARUMAGUS.at(t)
	return lerp(ARUMAGUS.x, ARUMAGUS.stand, part(t, ARUMAGUS.run, ARUMAGUS.beam))
end
S["mage.R.B"] = { time = 9.9, wide = 30, play = function(t, s)
	local G, p = ARUMAGUS, PAL.mage
	local x0 = G.at(t)
	s.hero.x = x0
	cast(s, t, 0.3, "mage", "R", "B")
	local on = t >= G.form and t < G.blast + 0.03
	s.hero.alpha = on and 0 or 1
	-- после взрыва маг падает с высоты на колено
	if t >= G.blast then
		local fall = part(t, G.blast, G.blast + 0.42)
		local k = soft(part(t, G.blast + 0.3, G.blast + 0.45)) * (1 - soft(part(t, G.blast + 0.8, G.blast + 1.15)))
		s.hero.y = (s.hero.y or 0) + 5 * (1 - fall * fall)
		s.hero.pose = { root = { -8 * k, 0, 0, 0, -1.2 * k, 0 }, waist = { -24 * k, 0, 0 }, neck = { 14 * k, 0, 0 }, rs = { 30 + 30 * k, 0, 24 }, ls = { 30 - 10 * k, 0, -40 },
			rh = { 92 * k, 0, 10 * k }, rk = { -100 * k, 0, 0 }, lh = { 12 * k, 0, 0 }, lk = { -100 * k, 0, 0 } }
	end
	local list = { { "Form", G.form }, { "Run", G.run }, { "Beam", G.beam }, { "Idle", G.beam + 1.55 }, { "Nova", G.nova }, { "Drain", G.drain }, { "Idle", G.drain + 1.7 }, { "Boom", G.boom } }
	s.giant = {}
	for i, c in ipairs(list) do
		local after = list[i + 1] and list[i + 1][2] or 99
		local mix = i >= #list - 1 and 0.1 or 0.16
		if on and t >= c[2] and t < after + mix then
			local a = (i == 1 and 1 or part(t, c[2], c[2] + mix)) * (1 - part(t, after, after + mix))
			table.insert(s.giant, { c[1], t - c[2], a, x0, 0 })
		end
	end
	local push = out(part(t, G.nova + 0.4, G.nova + 0.75))
	local pull, gone = soft(part(t, G.boom + 0.02, G.blast)), out(part(t, G.blast, G.blast + 0.45))
	for i, c in ipairs(FLOCK) do
		local f = foe(s, c[1], c[2])
		f.x += 12 * (1 - soft(part(t, 1.6 + i * 0.1, 3.3 + i * 0.1))) - 3 * part(t, 3.9, 4.9) * (i > 1 and 1 or 0.4)
		local dx, dz = f.x - G.stand, f.z
		local far = sqrt(dx * dx + dz * dz)
		local d = lerp(far + 3 * push, 2.6, pull) + 8 * gone
		if t >= G.nova + 0.4 then
			f.x, f.z = G.stand + dx / far * d, dz / far * d
		end
		f.y += 1.6 * sin(pi * part(t, G.nova + 0.4, G.nova + 0.8)) + 1.2 * pull * (1 - gone) + 2.6 * sin(pi * gone)
		if i == 1 or i >= 4 then
			for n = 0, 3 do
				hurt(f, t, G.beam + 0.3 + n * 0.35, 0.16)
			end
		end
		hurt(f, t, G.nova + 0.4, 0)
		for n = 0, 3 do
			hurt(f, t, G.drain + 0.35 + n * 0.35, -0.12)
		end
		if t >= G.drain + 0.2 and t < G.boom then
			f.tint = p.edge
		end
		hurt(f, t, G.blast, 0)
		die(f, t, G.blast + 0.12)
	end
	if on then
		glow(s, x0, 6.5, 0, 5.5, p.main, 0.7)
	end
	burst(s, t, G.blast, G.stand, 0, 11, p, 9)
	say(s, t, G.drain + 0.5, G.stand, 11.5, 0, "+ здоровье", GREEN, 1.2)
end }

-- все шары бьют ближайшего моба, как на сервере (Skills: eclipse)
local function eclipse(t, s, orbs)
	local p, go = PAL.mage, 0.3
	s.hero.x = -3.5
	cast(s, t, go, "mage", "W", "C")
	local foes = { foe(s, 3, 0.4), foe(s, 5.8, -2.8), foe(s, 5.6, 3.4) }
	local live = out(part(t, go + 0.3, go + 0.7)) * (1 - part(t, 3.9, 4.2))
	for i = 1, orbs do
		local a = t * 2.4 + i / orbs * 2 * pi
		local ox, oy, oz = -3.5 + cos(a) * 3.2, 4.2 + 0.4 * sin(t * 3 + i), sin(a) * 3.2
		if live > 0 then
			glow(s, ox, oy, oz, 2.2 * live, p.edge, 0.9 * live)
			ball(s, ox, oy, oz, 0.55 * live, p.core)
			ring(s, ox, oy, oz, 0.95 * live, 0.12, p.accent, live, 6, a)
		end
		for shot = 0, 1 do
			local at = 1.2 + shot * 1.35 + i * 0.2
			local f = foes[1]
			local k = part(t, at, at + 0.22)
			if t >= at and k < 1 then
				local x, y, z = lerp(ox, f.x, k), lerp(oy, 1.8, k), lerp(oz, f.z, k)
				line(s, lerp(ox, f.x, max(0, k - 0.35)), lerp(oy, 1.8, max(0, k - 0.35)), lerp(oz, f.z, max(0, k - 0.35)), x, y, z, 0.34, p.accent)
				ball(s, x, y, z, 0.35, p.core)
			end
			hurt(f, t, at + 0.22, 0.35)
			if i == 2 then
				say(s, t, at + 0.22, f.x, 3.6, f.z, "урон", WHITE)
			end
		end
	end
	if live > 0 then
		ring(s, -3.5, 0.16, 0, 4, 0.16, p.main, 0.8 * live, 10, -t)
	end
end
S["mage.W.C"] = { time = 4.4, wide = 22, play = function(t, s)
	eclipse(t, s, 3)
end }
-- усиление «Четвёртый шар»
S["mage.W.C.orb"] = { time = 4.4, wide = 22, play = function(t, s)
	eclipse(t, s, 4)
end }

S["mage.E.A"] = { time = 3.2, wide = 24, play = function(t, s)
	local p, go = PAL.mage, 0.5
	s.hero.x = -7
	cast(s, t, go, "mage", "W", "B")
	bolt(s, t, go + 0.13, -4, 5, 0, p, true)
	local hit = go + 0.33
	burst(s, t, hit, 5, 0, 3, p, 4)
	hurt(foe(s, 5, 0), t, hit, 1.2)
	-- от цели к герою возвращаются искры: перезарядка другой способности стала короче
	for i = 0, 5 do
		local k = part(t, hit + 0.1 + i * 0.07, hit + 0.75 + i * 0.07)
		if k > 0 and k < 1 then
			local a = soft(k)
			ball(s, lerp(5, -7, a), 2.4 + 3.5 * sin(pi * a) + i * 0.1, sin(i * 2 + a * 5) * 1.2, 0.3, i % 2 == 0 and p.accent or p.edge)
		end
	end
	local got = part(t, hit + 0.8, hit + 1.5)
	if got > 0 and got < 1 then
		ring(s, -7, 0.2 + 5 * got, 0, 2.2, 0.22, p.accent, 1 - got, 12, t * 3)
		glow(s, -7, 3, 0, 4, p.accent, 0.7 * (1 - got))
	end
	say(s, t, hit + 0.8, -7, 6, 0, "откат −1 с", p.accent, 1.15)
end }

S["mage.E.B"] = { time = 4, wide = 24, play = function(t, s)
	local p = PAL.mage
	s.hero.x = -7
	local f = foe(s, 5, 0)
	for i, at in ipairs({ 0.4, 1.4, 2.4 }) do
		local big = i == 3
		if i == 2 then -- две способности чередуются: стрела, щит, стрела
			cast(s, t, at, "mage", "Q", "B")
		else
			cast(s, t, at, "mage", "W", "B")
			bolt(s, t, at + 0.13, -4, 5, 0, big and { core = WHITE, main = GOLD, accent = GOLD } or p, big)
			burst(s, t, at + 0.33, 5, 0, big and 5 or 2.4, big and { core = WHITE, main = GOLD, edge = p.edge, accent = GOLD } or p, big and 7 or 3)
			hurt(f, t, at + 0.33, big and 2 or 0.4)
			say(s, t, at + 0.33, 5, 3.8, 0, big and "+25%" or "урон", big and GOLD or WHITE, big and 1.5 or 1)
		end
		-- над героем копится счёт: раз, два, три
		if t >= at and t < 3.4 then
			ball(s, -8.2 + (i - 1) * 1.2, 6.6, 0, 0.38, big and GOLD or p.accent)
		end
	end
end }

S["mage.E.C"] = { time = 3.2, wide = 22, play = function(t, s)
	local p = PAL.mage
	s.hero.x = -6
	local mid, side, far = foe(s, 4.4, 0), foe(s, 5.4, -3.4), foe(s, 5, 3.4)
	for i, at in ipairs({ 0.4, 1, 1.6 }) do
		strike(s, t, at, "mage", i)
		bolt(s, t, at + HIT, -3.2, 4.4, 0, p, i == 3)
		hurt(mid, t, at + HIT + 0.2, 0.3)
		if i < 3 then
			say(s, t, at + HIT + 0.2, 4.4, 3.6, 0, "удар", WHITE)
		end
	end
	local at = 1.6 + HIT + 0.2
	burst(s, t, at, 4.8, 0, 5.4, p)
	for _, f in ipairs({ side, far }) do
		hurt(f, t, at + 0.05, 1)
		say(s, t, at + 0.05, f.x, 3.6, f.z, "магия", p.edge)
	end
end }

S["rogue.Q.A"] = { time = 3.4, wide = 26, play = function(t, s)
	local p, a, b = PAL.rogue, 0.5, 1.7
	local first, second = part(t, a, a + 0.24), part(t, b, b + 0.24)
	s.hero.x = lerp(lerp(-9, 1.5, first), 10, second)
	if not cast(s, t, a, "rogue", "Q", "A") then
		cast(s, t, b, "rogue", "Q", "A")
	end
	for i, d in ipairs({ { a, -9, 1.5, first }, { b, 1.5, 10, second } }) do
		local live = 1 - part(t, d[1] + 0.2, d[1] + 0.6)
		if t >= d[1] and live > 0 then
			for j = -1, 1 do
				line(s, d[2], 2.4 + j * 0.9, j * 0.7, lerp(d[2], d[3], d[4]), 2.4 + j * 0.9, j * 0.7, (j == 0 and 0.6 or 0.22) * live, j == 0 and p.core or p.edge, 0.9 * live)
			end
			glow(s, lerp(d[2], d[3], d[4]), 2.6, 0, 3, p.main, 0.8 * live)
		end
		slash(s, t, d[1] + 0.2, d[3], 2.4, 0, 3.4, 1, p, i == 1 and 0.3 or -0.3, 4)
	end
	local f, g = foe(s, -3.6, 0.5), foe(s, 5.6, -0.5)
	hurt(f, t, a + 0.14, 0.4)
	die(f, t, a + 0.2)
	hurt(g, t, b + 0.14, 0.8)
	say(s, t, a + 0.14, -3.6, 3.6, 0, "убит", WHITE)
	say(s, t, a + 0.45, 1.5, 6, 0, "снова готов!", GOLD, 1.15)
	say(s, t, b + 0.14, 5.6, 3.6, 0, "урон", WHITE)
end }

-- Танец теней: восемь мельканий между врагами, на каждом месте остаётся тень (s.clones: a — видимость, ago — сколько
-- секунд назад герой стоял там). DANCE.at(i) — где герой бьёт i-й раз и кого
local DANCE = { start = -7.6, go = 0.4, beat = 0.26, foes = { { -3.6, -3 }, { -0.6, 4.4 }, { 3.6, -4.6 }, { 6.6, 2.4 }, { 1, -0.4 } }, order = { 1, 2, 3, 4, 5, 2, 3, 4 }, turn = { 200, 40, 320, 100, 250, 150, 20, 210 } }
SkillDemos.DANCE = DANCE
function DANCE.time(i)
	return DANCE.go + 0.3 + (i - 1) * DANCE.beat
end
function DANCE.at(i)
	local f, a = DANCE.foes[DANCE.order[i]], math.rad(DANCE.turn[i])
	return f[1] + cos(a) * 2.7, f[2] + sin(a) * 2.7, f
end
S["rogue.R.A"] = { time = 4.4, wide = 22.5, play = function(t, s)
	local p, n = PAL.rogue, #DANCE.order
	local finish = DANCE.time(n) + DANCE.beat
	s.hero.x = DANCE.start
	cast(s, t, DANCE.go, "rogue", "R", "A")
	s.clones = {}
	for i = 1, n do
		local at = DANCE.time(i)
		if t >= at and t < at + DANCE.beat then
			local x, z, f = DANCE.at(i)
			s.hero.x, s.hero.z, s.hero.yaw = x, z, math.atan2(z - f[2], f[1] - x)
			local pose = Poses.strikeOf("rogue", (i - 1) % 3 + 1)
			s.hero.pose, s.hero.blade = Poses.sample(pose, 0.05 + (t - at) * 0.85)
		end
		local ago = t - (at + 0.22) -- тень бьёт вместе с невидимым героем, потом замирает и тает
		if t >= at and ago < 0.55 then
			table.insert(s.clones, { x = 0, z = 0, ago = math.max(0, ago), a = part(t, at, at + 0.06) * (1 - part(ago, 0.08, 0.55)) })
		end
	end
	s.hero.alpha = t >= DANCE.time(1) and t < finish and 0 or 1 -- сам герой в тени
	if t >= finish then
		s.hero.x, s.hero.z = -1.2, 2
		act(s, t, finish, Poses.get("rogue", "R", "B"))
	end
	for i, c in ipairs(DANCE.foes) do
		local f = foe(s, c[1], c[2])
		for k, who in ipairs(DANCE.order) do
			if who == i then
				hurt(f, t, DANCE.time(k) + 0.08, 0.15)
			end
		end
		hurt(f, t, finish + 0.27, 0.3)
		die(f, t, finish + 0.32)
	end
	say(s, t, finish + 0.27, 1.6, 5.4, 0, "8 ударов", GOLD, 1.2)
end }

S["rogue.Q.B"] = { time = 4, wide = 20, play = function(t, s)
	local p, go = PAL.rogue, 0.4
	s.hero.x = -2
	cast(s, t, go, "rogue", "Q", "B")
	local k = out(part(t, go + 0.14, go + 0.7))
	local live = (t >= go + 0.14 and 1 or 0) * (1 - part(t, 3.4, 3.8))
	if live > 0 then
		for i = 1, 16 do
			local a, r = i * 2.4, 5.6 * math.sqrt(i / 16) * k
			ball(s, -2 + cos(a + t * 0.3) * r, 0.8 + (i % 4) * 0.75 + 0.25 * sin(t * 2 + i), sin(a + t * 0.3) * r, (1.5 + (i % 3) * 0.45) * k, i % 4 == 0 and p.main or SMOKE, 0.3 * live)
		end
		ring(s, -2, 0.16, 0, 6 * k, 0.2, p.edge, 0.9 * live, 12, t)
	end
	local f, g = foe(s, 5, -1.6), foe(s, 5.4, 1.8)
	lunge(f, t, 1.6, 3.6)
	lunge(g, t, 2.5, 3.6)
	say(s, t, 1.6, 1, 4.4, -1, "мимо!", p.edge, 1.15)
	say(s, t, 2.5, 1, 4.4, 1, "мимо!", p.edge, 1.15)
	if t > 1.35 and t < 2 or t > 2.25 and t < 2.9 then
		s.hero.z = (t < 2.1 and 1.2 or -1.2) * sin(pi * part(t, t < 2.1 and 1.35 or 2.25, t < 2.1 and 2 or 2.9)) -- уходит от укуса
	end
end }

local function venomous(t, s, blows)
	local p = PAL.rogue
	s.hero.x = -2.6
	cast(s, t, 0.2, "rogue", "W", "A")
	local venom = { core = p.core, main = VENOM, edge = p.edge, accent = VENOM }
	if t > 0.3 and t < 0.94 + blows * 0.42 then
		glow(s, -1.2, 3.4, 0, 2, VENOM, 0.55 + 0.2 * sin(t * 9))
	end
	local f = foe(s, 2.4, 0)
	for i = 1, blows do
		local at = 1.05 + (i - 1) * 0.42
		strike(s, t, at, "rogue", (i - 1) % 3 + 1)
		slash(s, t, at + HIT - 0.04, -1.8, 2.6, 0, 3.6, 1, venom, i % 2 == 0 and -0.45 or 0.45)
		hurt(f, t, at + HIT, 0.25)
	end
	if t > 1.2 then
		local live = 1 - part(t, 2.34 + blows * 0.42, 2.64 + blows * 0.42)
		f.tint = live > 0 and VENOM or nil
		for i = 1, 7 do
			local k = (t * 0.9 + i / 7) % 1
			ball(s, f.x + cos(i * 2.2) * 1.3, 1 + 3.2 * k, sin(i * 2.2) * 1.2, 0.34 * (1 - k * 0.5), VENOM, live * (1 - k) * 0.95)
		end
	end
	for i = 0, blows do
		say(s, t, 1.5 + i * 0.6, 3.4, 3.4, (i % 2) * 1.6 - 0.8, "яд", VENOM)
	end
end
S["rogue.W.A"] = { time = 4, wide = 18, play = function(t, s)
	venomous(t, s, 3)
end }
-- усиление «Крепкий яд»
S["rogue.W.A.five"] = { time = 4.8, wide = 18, play = function(t, s)
	venomous(t, s, 5)
end }

S["rogue.W.B"] = { time = 3.2, wide = 18, play = function(t, s)
	local p, go = PAL.rogue, 0.6
	s.hero.x = -3
	cast(s, t, go, "rogue", "W", "B")
	slash(s, t, go + 0.05, -2.6, 0.9, 0, 5, 1, p, 0, 2.7)
	slash(s, t, go + 0.12, -2.6, 0.6, 0, 6.2, 1, { core = p.edge, main = p.accent }, 0, 2.4)
	for i, z in ipairs({ -2.2, 0.4, 2.8 }) do
		local f = foe(s, i == 2 and 2.6 or 1.8, z)
		local hit = go + 0.12
		hurt(f, t, hit, 1.8)
		local dizzy = part(t, hit, hit + 0.1) * (1 - part(t, 2.6, 2.8))
		if dizzy > 0 then
			f.tilt += 0.12 * sin(t * 7 + i) * dizzy
			for q = 1, 3 do
				local a = t * 5 + q / 3 * 2 * pi
				ball(s, f.x - 1.4 + cos(a) * 0.9, 4, z + sin(a) * 0.9, 0.24, GOLD, dizzy)
			end
		end
	end
	say(s, t, go + 0.2, 4, 4.6, 0, "оглушены", GOLD, 1.15)
end }

S["rogue.W.C"] = { time = 4, wide = 20, play = function(t, s)
	local p, go = PAL.rogue, 0.4
	s.hero.x = track({ { 0, -7 }, { 1.1, -7 }, { 1.6, -2.2 } }, t)
	if not cast(s, t, go, "rogue", "W", "C") and t > 1.1 and t < 1.6 then
		run(s, t, 13)
	end
	local f = foe(s, 3, 0)
	local mark = out(part(t, go + 0.15, go + 0.45)) * (1 - part(t, 3.6, 3.9))
	if mark > 0 then
		local y = 5.4 + 0.2 * sin(t * 3) + 4 * (1 - mark)
		ring(s, f.x, 0.16, 0, 2.6, 0.24, { 30, 20, 40 }, mark, 10, t * 2)
		-- метка: тёмный ромб с красным кольцом
		box(s, f.x, y, 0, 1.1, 1.1, 0.3, { 34, 22, 46 }, mark, 0, 0, pi / 4)
		box(s, f.x, y, 0.2, 0.55, 0.55, 0.3, RED, mark, 0, 0, pi / 4)
		glow(s, f.x, y, 0, 2, RED, 0.7 * mark)
	end
	for i = 1, 3 do
		local at = 1.7 + (i - 1) * 0.5
		strike(s, t, at, "rogue", i)
		slash(s, t, at + HIT - 0.04, -1.4, 2.6, 0, 3.6, 1, p, i == 2 and -0.45 or 0.45)
		hurt(f, t, at + HIT, 0.2)
		say(s, t, at + HIT, 3.6, 3.2, (i - 2) * 1.2, "+25%", GOLD)
	end
	for i = 0, 2 do
		say(s, t, 1.9 + i * 0.5, -2.6, 5.6, 0, "+ здоровье", GREEN)
	end
end }

S["rogue.E.A"] = { time = 3.4, wide = 18, play = function(t, s)
	local p = PAL.rogue
	-- обходит волка по дуге и бьёт со спины
	local k = soft(part(t, 0.4, 1.3))
	local a = pi - k * pi
	s.hero.x, s.hero.z = 1 + cos(a) * 4.8, sin(a) * 4.4
	if k > 0 and k < 1 then
		s.hero.yaw = k * pi - pi / 2 -- смотрит, куда бежит
		run(s, t, 14)
	elseif k >= 1 then
		s.hero.yaw = pi
	end
	local f = foe(s, 1, 0)
	local at = 1.5
	strike(s, t, at, "rogue", 1)
	strike(s, t, at + 0.7, "rogue", 3)
	for i, h in ipairs({ at, at + 0.7 }) do
		slash(s, t, h + HIT - 0.04, 5, 2.6, 0, 3.8, -1, { core = WHITE, main = GOLD }, i == 1 and 0.45 or -0.45)
		hurt(f, t, h + HIT, -0.5)
		say(s, t, h + HIT, 0.4, 3.8, 0, "+40%", GOLD, 1.4)
		if t >= h + HIT then
			glow(s, 2.4, 2, 0, 2.8, GOLD, 1 - part(t, h + HIT, h + HIT + 0.3))
		end
	end
end }

S["rogue.E.B"] = { time = 3.6, wide = 18, play = function(t, s)
	local p = PAL.rogue
	s.hero.x = -2.4
	local f = foe(s, 2.6, 0)
	for i, at in ipairs({ 0.3, 0.8, 1.3, 2 }) do
		local lucky = i == 4
		strike(s, t, at, "rogue", lucky and 3 or (i - 1) % 2 + 1)
		slash(s, t, at + HIT - 0.04, -1.6, 2.6, 0, lucky and 4.4 or 3.6, 1, lucky and { core = WHITE, main = GOLD } or p, i % 2 == 0 and -0.45 or 0.45)
		hurt(f, t, at + HIT, lucky and 2.4 or 0.2)
		say(s, t, at + HIT, 3, 3.4, 0, lucky and "×1,8" or "удар", lucky and GOLD or WHITE, lucky and 1.7 or 0.9)
	end
	burst(s, t, 2 + HIT, 2.8, 0, 3.6, { core = WHITE, main = GOLD, edge = GOLD, accent = GOLD })
end }

S["rogue.E.C"] = { time = 3, wide = 18, play = function(t, s)
	local p = PAL.rogue
	run(s, t, 15)
	s.hero.x = -0.5 + 0.8 * sin(t * 2 * pi / 3)
	-- земля и ветер бегут навстречу: сцена замкнута, круг без скачка
	for i = 1, 9 do
		local k = (t / 3 * 4 + i / 9) % 1
		local x, z = 11 - 22 * k, ((i * 5) % 9 - 4) * 0.9
		line(s, x, 0.1, z, x + 1.8, 0.1, z, 0.16, STONE, 0.7)
	end
	for i = 1, 7 do
		local k = (t / 3 * 6 + i / 7) % 1
		local y = 1 + (i * 3 % 7) * 0.65
		line(s, 2 - 9 * k, y, (i % 3 - 1) * 1.4, -1 - 9 * k, y, (i % 3 - 1) * 1.4, 0.16, i % 2 == 0 and p.edge or p.core, 0.8 * sin(pi * k))
	end
	for i = 1, 4 do
		local k = (t / 3 * 8 + i / 4) % 1
		ball(s, s.hero.x - 1 - 3 * k, 0.4 + k, (i % 2) - 0.5, 0.3 + 0.5 * k, { 200, 200, 190 }, 0.5 * (1 - k))
	end
	say(s, t, 0.3, 0, 6, 0, "спринт дольше", p.edge, 1.15)
	say(s, t, 1.8, 0, 6, 0, "+50%", GOLD, 1.4)
end }

S["necro.Q.A"] = { time = 3.8, wide = 22, play = function(t, s)
	local p, go = PAL.necro, 0.5
	s.hero.x = -6
	cast(s, t, go, "necro", "Q", "A")
	local down = part(t, 3.2, 3.5)
	for i = -1, 1 do
		local at = go + 0.18 + abs(i) * 0.08
		if t >= at then
			table.insert(s.walls, { x = 0, z = i * 3, rise = out(part(t, at, at + 0.22)) * (1 - down) })
			local k = part(t, at, at + 0.7)
			for q = -1, 1 do
				box(s, q * 1.6 * (1 + k), 0.3 + 6 * k * (1 - k), i * 3 + q * 0.6, 0.5, 0.5, 0.5, STONE, 1 - k, t * 6 + q, i, 0)
			end
		end
	end
	if t >= go + 0.18 then
		glow(s, 0.6, 1, 0, 5, p.edge, 0.6 * (1 - part(t, go + 0.2, go + 0.9)))
	end
	-- волки разбегаются и бьются о стену
	for i, z in ipairs({ -1.6, 1.8 }) do
		local f = foe(s, 9, z)
		local hit = 1.5 + i * 0.35
		f.x = track({ { 0, 9 }, { 0.8, 9 }, { hit, 3.4 } }, t)
		f.y = t > 0.8 and t < hit and 0.5 * abs(sin(t * 12)) or 0
		if t >= hit then
			f.x += 1.4 * out(part(t, hit, hit + 0.35))
			f.tilt = 0.35 * sin(pi * part(t, hit, hit + 0.4))
			glow(s, 1.6, 2, z, 2.4, WHITE, 0.9 * (1 - part(t, hit, hit + 0.25)))
		end
	end
	say(s, t, 1.9, 1.5, 7, 0, "не пройти", BONE, 1.15)
end }

-- Костяная рука из земли держит лапу
local function claw(s, x, z, k, n)
	for i = 1, n do
		local a = i / n * 2 * pi
		box(s, x + cos(a) * 1.1, 1.1 * k - 0.2, z + sin(a) * 1.1, 0.32, 2.2 * k + 0.05, 0.32, BONE, k > 0.03 and 1 or 0, 0, -a, 0.45)
	end
end

S["necro.Q.B"] = { time = 3.4, wide = 20, play = function(t, s)
	local p, go = PAL.necro, 0.5
	s.hero.x = -5
	cast(s, t, go, "necro", "Q", "B")
	local hold = out(part(t, go + 0.18, go + 0.4)) * (1 - part(t, 2.7, 2.95))
	if hold > 0 then
		ring(s, -1, 0.16, 0, 7 * out(part(t, go + 0.18, go + 0.5)), 0.3, p.edge, hold, 14, t)
		disc(s, -1, 0.05, 0, 7 * hold, p.main, 0.26 * hold)
	end
	for i, at in ipairs({ { 1.2, -2.6 }, { 2.6, 0.4 }, { 1.4, 3.2 } }) do
		local f = foe(s, at[1] + 3 * (1 - soft(part(t, 0, 0.6))), at[2])
		f.x += hold > 0.5 and 0.12 * sin(t * 26 + i) or 0 -- рвётся, но стоит
		claw(s, at[1], at[2], hold, 6)
	end
	say(s, t, go + 0.4, 2.4, 4.6, 0, "стоят на месте", p.edge, 1.15)
	say(s, t, go + 1.4, 2.4, 4.6, 0, "стоят на месте", p.edge, 1.15)
end }

S["necro.W.A"] = { time = 4.2, wide = 22, play = function(t, s)
	local go = 0.4
	s.hero.x = -6.5
	cast(s, t, go, "necro", "W", "A")
	local f = foe(s, 5.4, 0)
	for i, z in ipairs({ -2.4, 2.4 }) do
		local b = skeleton(s, -3.4, z, t, go + 0.25 + i * 0.12)
		fight(b, t, 1.3, 2.2 + i * 0.1, 2.6, 0.9)
		b.z = lerp(z, z * 0.5, part(t, 1.3, 2.2))
		for hit = 0, 1 do
			local at = 2.2 + i * 0.1 + 0.3 + hit * 0.9
			hurt(f, t, at, 0.15)
			say(s, t, at, 5, 3.6, z * 0.4, "удар", WHITE)
		end
	end
	lunge(f, t, 2.9, 0.9) -- волк занят скелетами, а не героем
end }

S["necro.W.B"] = { time = 3.8, wide = 20, play = function(t, s)
	local p, go = PAL.necro, 0.4
	s.hero.x = -5
	local skill = Poses.get("necro", "W", "B")
	if t >= go and t < 3.1 then
		-- тянет, пока идёт связь: поза держится на втором ключе
		s.hero.pose, s.hero.blade = Poses.sample(skill, min(t - go, 0.5))
	elseif t >= 3.1 then
		act(s, t, 3.1 - 0.7, skill)
	end
	local live = part(t, go + 0.2, go + 0.4) * (1 - part(t, 3, 3.2))
	local f = foe(s, 4.6, 0)
	if live > 0 then
		f.x -= 0.8 * live
		f.tint = p.accent
		f.tilt = 0.1 * sin(t * 9)
		local n = 10
		local function at(k, turn)
			local y = lerp(2, 3.2, k) + 1.4 * sin(pi * k) + 0.35 * sin(k * 9 - t * 8 + turn)
			return lerp(f.x - 1.4, -3.6, k), y, 0.5 * sin(k * 7 - t * 6 + turn) * sin(pi * k)
		end
		for j, turn in ipairs({ 0, pi }) do
			for i = 1, n do
				local ax, ay, az = at((i - 1) / n, turn)
				local bx, by, bz = at(i / n, turn)
				line(s, ax, ay, az, bx, by, bz, j == 1 and 0.42 or 0.22, j == 1 and p.accent or p.edge, 0.9 * live)
			end
		end
		for i = 1, 4 do
			local x, y, z = at((t * 0.9 + i / 4) % 1, 0)
			ball(s, x, y, z, 0.42, p.core, live)
		end
		glow(s, -5, 3, 0, 4, p.edge, 0.45 * live)
	end
	for i = 0, 2 do
		say(s, t, 0.9 + i * 0.75, 4.6, 3.6, 0, "урон", WHITE)
		say(s, t, 1.1 + i * 0.75, -5, 5.8, 0, "+ здоровье", GREEN)
	end
end }

S["necro.W.C"] = { time = 4.6, wide = 24, play = function(t, s)
	local p, go = PAL.necro, 1.1
	s.hero.x = -6.5
	-- два волка гибнут, на их месте встают скелеты и бьют третьего
	local spots = { { 0.4, -2.6 }, { 1, 2.6 } }
	for i, at in ipairs(spots) do
		local f = foe(s, at[1], at[2])
		hurt(f, t, 0.2 + i * 0.15, 0)
		die(f, t, 0.25 + i * 0.15)
	end
	cast(s, t, go, "necro", "W", "C")
	burst(s, t, go + 0.2, -6, 0, 4, p, 5)
	local wave = part(t, go + 0.2, go + 0.7)
	if wave > 0 and wave < 1 then
		ring(s, -6, 0.2, 0, 11 * out(wave), 0.35, p.edge, 1 - wave, 14)
	end
	local last = foe(s, 8, 0)
	for i, at in ipairs(spots) do
		local b = skeleton(s, at[1], at[2], t, go + 0.45 + i * 0.12)
		fight(b, t, 2.3, 2.9 + i * 0.1, 5.2, 0.9)
		b.z = lerp(at[2], at[2] * 0.45, part(t, 2.3, 2.9))
		hurt(last, t, 3.2 + i * 0.1, 0.2)
	end
	say(s, t, go + 0.7, 0.8, 5, 0, "встали за вас", p.edge, 1.15)
	say(s, t, 3.3, 8, 3.6, 0, "удар", WHITE)
end }

-- Костяной исполин: встаёт из земли рядом с героем, идёт к волкам, бьёт кулаками, сметает взмахом и уходит в землю.
-- s.giant — { движение, секунда в нём, вес, x, z } и то же для движения, из которого он переходит
local GIANT = { x = -3.4, z = -1.6, rise = 0.75, walk = 3.55, slam = 5.15, sweep = 6.95, sink = 8.75, speed = 4.6 }
GIANT.stand = GIANT.x + (GIANT.slam - GIANT.walk) * GIANT.speed
SkillDemos.GIANT = GIANT
local HERD = { { 9.4, -3.6 }, { 11.6, -0.8 }, { 9.8, 1.6 }, { 13.2, -3.2 }, { 12.8, 2.2 } }
SkillDemos.HERD = HERD
function GIANT.at(t)
	return lerp(GIANT.x, GIANT.stand, part(t, GIANT.walk, GIANT.slam))
end
S["necro.R.A"] = { time = 10.9, wide = 30, play = function(t, s)
	local G = GIANT
	s.hero.x, s.hero.z = -9.4, 2.6
	cast(s, t, 0.4, "necro", "R", "A")
	local list = { { "Rise", G.rise }, { "Walk", G.walk }, { "Slam", G.slam }, { "Idle", G.slam + 1.7 }, { "Sweep", G.sweep }, { "Idle", G.sweep + 1.6 }, { "Sink", G.sink } }
	s.giant = {}
	for i, c in ipairs(list) do
		local after = list[i + 1] and list[i + 1][2] or 99
		if t >= c[2] and t < after + 0.18 then
			local a = (i == 1 and 1 or part(t, c[2], c[2] + 0.18)) * (1 - part(t, after, after + 0.18))
			table.insert(s.giant, { c[1], t - c[2], a, G.at(t), G.z })
		end
	end
	local smash, swing = G.slam + 0.88, G.sweep + 0.8
	for i, c in ipairs(HERD) do
		-- волки бросаются на исполина, а не на героя
		local f = foe(s, c[1], c[2])
		f.x += 9 * (1 - soft(part(t, 2.6 + i * 0.12, 5 + i * 0.1)))
		f.x -= 1.1 * part(t, 6.4, 7.2)
		if i ~= 1 and i ~= 3 then
			lunge(f, t, 6.75 + i * 0.07, 1.2)
		end
		hurt(f, t, smash, i <= 3 and 1 or 0.4)
		f.y += (i <= 3 and 1.6 or 0.8) * sin(pi * part(t, smash, smash + 0.45))
		if i == 1 then
			die(f, t, smash + 0.25)
		else
			local k = part(t, swing + i * 0.02, swing + 0.6)
			hurt(f, t, swing + i * 0.02, 1.2)
			f.x += 3.4 * out(k)
			f.z += (i - 3.5) * 1.1 * out(k)
			f.y += 2.6 * sin(pi * k)
			die(f, t, swing + 0.15)
		end
	end
end }

S["necro.E.A"] = { time = 3.6, wide = 20, play = function(t, s)
	local p = PAL.necro
	s.hero.x = -2.4
	disc(s, -2.4, 0.05, 0, 7.2, p.main, 0.3)
	ring(s, -2.4, 0.16, 0, 7.2, 0.26, p.edge, 0.9, 14, t * 2 * pi / 3.6)
	for i = 1, 9 do
		local k = (t / 3.6 * 3 + i / 9) % 1
		local a = i * 2.4
		ball(s, -2.4 + cos(a) * (3 + i % 4), 0.3 + 2.6 * k, sin(a) * (3 + i % 4), 0.26, i % 2 == 0 and p.edge or p.main, 0.8 * sin(pi * k))
	end
	local f, g = foe(s, 2.8, -0.6), foe(s, 3.4, 3)
	f.tint, g.tint = p.main, p.main
	for i = 1, 3 do
		local at = 0.6 + (i - 1) * 0.8
		strike(s, t, at, "necro", i)
		slash(s, t, at + HIT - 0.04, -1.4, 2.8, 0, 4.4, 1, p, i == 2 and 0 or 0.5)
		hurt(f, t, at + HIT, 0.15)
		say(s, t, at + HIT, 3.2, 3.6, -0.6, "+15%", GOLD, 1.15)
	end
end }

S["necro.E.B"] = { time = 4, wide = 20, play = function(t, s)
	local p, hit, up = PAL.necro, 0.9, 1.5
	s.hero.x = -2.6
	local f = foe(s, 4.6, 0)
	lunge(f, t, hit, 4)
	-- смертельный удар: герой падает на колено, вспышка — и встаёт
	local fall = out(part(t, hit, hit + 0.25)) * (1 - soft(part(t, up, up + 0.4)))
	if fall > 0 then
		s.hero.pose = { root = { 20 * fall, 0, 0, 0, -1.2 * fall, 0.5 * fall }, waist = { -30 * fall, 0, 0 }, neck = { -20 * fall, 0, 0 },
			rs = { 40 * fall, 0, 20 }, ls = { 20 * fall, 0, -30 }, rh = { 80 * fall, 0, 0 }, rk = { -95 * fall, 0, 0 }, lh = { 0, 0, 0 }, lk = { -95 * fall, 0, 0 } }
		s.hero.blade = 100
	end
	say(s, t, hit, -2.6, 5.4, 0, "смертельный удар", RED)
	if t >= up then
		local k = part(t, up, up + 0.7)
		local shield = 1 - part(t, 3.5, 3.8)
		line(s, -2.6, 0, 0, -2.6, 10 * out(k), 0, 2.6 * (1 - k), p.edge, 0.7 * (1 - k))
		glow(s, -2.6, 3, 0, 6, p.edge, 1 - k)
		ring(s, -2.6, 0.2, 0, 3 + 4 * out(k), 0.3, p.edge, 1 - k, 14)
		ball(s, -2.6, 3, 0, 3.6, p.edge, 0.2 * shield)
		ring(s, -2.6, 0.2 + 2.6 * (1 + sin(t * 3)), 0, 3.6, 0.16, p.core, 0.8 * shield, 12, t * 2)
	end
	say(s, t, up + 0.2, -2.6, 6.6, 0, "вы живы!", GREEN, 1.4)
end }

S["necro.E.C"] = { time = 3.6, wide = 20, play = function(t, s)
	local p = PAL.necro
	s.hero.x = -2.6
	local f = foe(s, 5, 0)
	for i, hit in ipairs({ 1, 2.3 }) do
		lunge(f, t, hit, 4)
		if t >= hit and t < hit + 0.6 then
			local k = part(t, hit, hit + 0.6)
			s.hero.x -= 0.5 * sin(pi * k) -- только качнулся
			s.hero.pose = { root = { -10 * sin(pi * k), 0, 0, 0, -0.35, 0 }, waist = { -10 * sin(pi * k), 0, 0 }, rs = { 60, 40, 0 }, re = { 60, 0, 0 }, ls = { 60, -40, 0 }, le = { 60, 0, 0 },
				rh = { 40, 0, 6 }, rk = { -45, 0, 0 }, lh = { -20, 0, -6 }, lk = { -20, 0, 0 } }
			s.hero.blade = 20
			glow(s, -0.6, 2.8, 0, 2.6, p.core, 1 - k)
			ring(s, -2.6, 0.16, 0, 1.4 + 2.2 * out(k), 0.26, STONE, 1 - k, 10)
		end
		say(s, t, hit, -2.6, 5.8, 0, i == 1 and "устоял" or "тычок −30%", BONE, 1.15)
	end
	-- тяжёлые каменные сапоги: вес держит на земле
	for i = -1, 1, 2 do
		box(s, s.hero.x + 0.1, 0.3, i * 0.55, 1.5, 0.6, 0.95, STONE, 0.95)
	end
end }

for _, class in ipairs({ "mage", "rogue", "necro" }) do
	local far = class == "mage"
	S["strike." .. class] = { time = 2.8, wide = far and 22 or 17, play = function(t, s)
		local p = PAL[class]
		s.hero.x = far and -6 or class == "rogue" and -2.4 or -2.8
		local f = foe(s, far and 4.6 or 2.6, 0)
		for i = 1, 3 do
			local at = 0.4 + (i - 1) * 0.62
			strike(s, t, at, class, i)
			local hit = at + HIT
			if far then
				bolt(s, t, hit, -3.2, 4.6, 0, p, i == 3)
				hit += 0.2
			else
				slash(s, t, hit - 0.04, s.hero.x + 1, 2.6, 0, class == "rogue" and 3.6 or 4.6, 1, p, i == 2 and -0.4 or 0.4)
			end
			burst(s, t, hit, f.x, 0, i == 3 and 3 or 1.6, p, i == 3 and 5 or 2)
			hurt(f, t, hit, i == 3 and 1 or 0.2)
			say(s, t, hit, 3.4, 3.6, 0, "урон", WHITE)
		end
	end }
end

------------------------------------------------------------------
-- Кадр
------------------------------------------------------------------
function SkillDemos.use(poses)
	Poses = poses
	return SkillDemos
end

function SkillDemos.length(id)
	return S[id] and S[id].time or 0
end

local FADE = 0.18 -- в начале и в конце круга сцена гаснет, чтобы повтор не дёргался
function SkillDemos.at(id, time)
	local scene = S[id]
	local t = time % scene.time
	local s = { hero = { x = -4, y = 0, z = 0, yaw = 0, pose = {}, blade = nil, alpha = 1 }, foes = {}, bones = {}, walls = {}, fx = {} }
	s.show = min(1, t / FADE, (scene.time - t) / FADE)
	scene.play(t, s)
	return s
end

-- Камера: откуда смотрит, куда и угол обзора по высоте для кадра шириной aspect высот
local FOV = 34
function SkillDemos.camera(id, aspect)
	local wide = S[id].wide * 0.93
	local high = max(wide / aspect, 9.5) -- низкому окну нужен весь рост героя с подписью над ним
	local d = high / 2 / math.tan(math.rad(FOV / 2))
	local y = string.sub(id, 1, 8) == "mage.W.C" and 4 or 2.6 -- чёрная дыра затмения висит над героем
	return { 0, y + d * 0.21, d * 0.978 }, { 0, y, 0 }, FOV
end

return SkillDemos
