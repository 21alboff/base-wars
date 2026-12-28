-- ModuleScript "BlazeFx" -> StarterPlayerScripts.Client
-- Стиль «Могильное пламя» (выбор ilias 28.12.2026): живой дым и пламя, раскалённый след клинка, вспышка с бликом,
-- искры, трещины, которые остывают в земле. Здесь приёмы, из которых SkillShow собирает удары и способности.
-- Рисует через StrikeFx: его запас лучей, пределы частиц и лёгкая графика действуют и тут.
--
-- Дым и пламя посчитаны заранее (tools/effects/gas.py) и лежат листами 8 × 8 кадров: частица проигрывает их сама (Flipbook).
-- Цвет запечён в картинки, у каждого класса свои (tools/effects/paint.py), номера — BlazeTex. Палитра pal: tex — имя набора
-- ("Necro", "Mage", "Rogue"), hot — цвет искр и вспышки, main — цвет света.

local ContentProvider = game:GetService("ContentProvider")

local Fx = require(script.Parent:WaitForChild("StrikeFx"))
local Tex = require(script.Parent:WaitForChild("BlazeTex"))

local B = {}
local UP = Vector3.yAxis
local WHITE = Color3.new(1, 1, 1)
local rand = Fx.rand
local EARTH = { Color3.fromRGB(91, 81, 72), Color3.fromRGB(70, 61, 55), Color3.fromRGB(107, 96, 86) }
B.EARTH = EARTH
B.TEX = Tex

local function tex(pal, name)
	return Tex["Fx" .. pal.tex .. "_" .. name]
end

local function keys(...)
	local list = {}
	for i, k in ipairs({ ... }) do
		list[i] = NumberSequenceKeypoint.new(k[1], k[2])
	end
	return NumberSequence.new(list)
end

local function up(p, y)
	return p + Vector3.new(0, y, 0)
end

local function around(center, a, r, y)
	return center + Vector3.new(math.cos(a) * r, y or 0, math.sin(a) * r)
end

-- Лист 8 × 8: once — проиграть один раз за жизнь частицы, иначе крутить по кругу с случайного кадра
local function sheet(texture, once)
	return { Texture = texture, FlipbookLayout = Enum.ParticleFlipbookLayout.Grid8x8,
		FlipbookMode = once and Enum.ParticleFlipbookMode.OneShot or Enum.ParticleFlipbookMode.Loop,
		FlipbookFramerate = NumberRange.new(30), FlipbookStartRandom = not once, LightInfluence = 0 }
end

------------------------------------------------------------------
-- Частицы
------------------------------------------------------------------
-- Вспышка с бликом на два-три кадра
function B.glint(at, pal, size, delay)
	Fx.after(delay or 0, function()
		Fx.emit(at, { Texture = Tex.Fx_Star, LightEmission = 1, Brightness = 4, Color = ColorSequence.new(WHITE, pal.hot), Size = keys({ 0, size }, { 1, size * 1.5 }),
			Transparency = keys({ 0, 0 }, { 0.4, 0.1 }, { 1, 1 }), Lifetime = NumberRange.new(0.15), Speed = NumberRange.new(0), Rotation = NumberRange.new(-8, 8) }, 1, 0.15)
		Fx.emit(at, { Texture = Tex.Fx_Glow, LightEmission = 1, Brightness = 2, Color = ColorSequence.new(pal.main), Size = keys({ 0, size * 0.75 }, { 1, size }),
			Transparency = keys({ 0, 0.25 }, { 1, 1 }), Lifetime = NumberRange.new(0.22), Speed = NumberRange.new(0) }, 1, 0.22)
	end)
end

-- Клуб: горит, остывает в дым и тает. o: count, life, speed, rise, alpha, delay, spread (разброс места)
function B.puff(at, pal, size, o)
	o = o or {}
	Fx.after(o.delay or 0, function()
		local life = o.life or 0.75
		local p = sheet(tex(pal, "Blast"), true)
		p.LightEmission, p.Brightness = 0.35, 1.6
		p.Size = keys({ 0, size * 0.7 }, { 0.5, size * 1.12 }, { 1, size * 1.25 })
		p.Transparency = keys({ 0, 1 - (o.alpha or 0.95) }, { 0.45, 1 - (o.alpha or 0.95) }, { 1, 1 })
		p.Lifetime, p.Speed = NumberRange.new(life * 0.85, life), NumberRange.new((o.speed or 0.6) * 0.4, o.speed or 0.6)
		p.Acceleration, p.Drag = Vector3.new(0, o.rise or 1.2, 0), 2
		p.Rotation, p.RotSpeed = NumberRange.new(0, 360), NumberRange.new(-20, 20)
		p.ZOffset = o.z or 0.5
		for _ = 1, Fx.n(o.count or 1) do
			local s = o.spread or 0
			Fx.emit(at + Vector3.new(rand(-s, s), rand(-s, s) * 0.5, rand(-s, s)), p, 1, life)
		end
	end)
end

-- Язык пламени на земле, стоит life секунд. tall — во сколько раз выше своей ширины
function B.flame(at, pal, size, life, o)
	o = o or {}
	Fx.after(o.delay or 0, function()
		local p = sheet(tex(pal, "Flame"))
		p.LightEmission, p.Brightness, p.ZOffset = 0.7, 1.6, 0.3
		p.Size = keys({ 0, size * 0.5 }, { math.min(0.3, 0.12 / life), size }, { 0.7, size * 0.95 }, { 1, size * 0.6 })
		p.Transparency = keys({ 0, 0.15 }, { 0.65, 0.2 }, { 1, 1 })
		p.Lifetime, p.Speed = NumberRange.new(life), NumberRange.new(0)
		p.Orientation = Enum.ParticleOrientation.FacingCameraWorldUp
		p.Squash = keys({ 0, o.tall or 0.35 }, { 1, o.tall or 0.35 })
		Fx.emit(up(at, size * 0.52), p, 1, life)
	end)
end

-- Пыль, которая расходится по земле кольцом
function B.dust(center, r, o)
	o = o or {}
	Fx.after(o.delay or 0, function()
		local life = o.life or 1.4
		local count = Fx.n(o.count or 7)
		for i = 1, count do
			local a = i / count * 6.283 + rand(-0.4, 0.4)
			local size = r * rand(0.9, 1.3) * (o.size or 1)
			local p = sheet(Tex.Fx_Dust, true)
			p.LightEmission, p.LightInfluence = 0, 0.5
			p.Color = ColorSequence.new(o.color or Color3.fromRGB(150, 138, 120))
			p.Size = keys({ 0, size * 0.7 }, { 1, size * 1.35 })
			p.Transparency = keys({ 0, 0.6 }, { 0.08, 1 - (o.alpha or 0.55) }, { 0.5, 1 - (o.alpha or 0.55) * 0.8 }, { 1, 1 })
			p.Lifetime, p.Speed, p.Drag = NumberRange.new(life * 0.75, life), NumberRange.new(r * 1.3, r * 1.9), 3.5
			p.SpreadAngle = Vector2.new(4, 4)
			p.Orientation = Enum.ParticleOrientation.FacingCameraWorldUp
			local out = Vector3.new(math.cos(a), 0.02, math.sin(a)).Unit
			local at = around(center, a, r * 0.3, size * 0.4)
			Fx.emit(CFrame.fromMatrix(at, out:Cross(UP).Unit, out), p, 1, life)
		end
	end)
end

-- Туман, который ползёт по кругу, пока стоит способность
function B.mist(center, r, life, o)
	o = o or {}
	local every = 0.35
	for i = 0, math.floor(life / every) - 1 do
		Fx.after((o.delay or 0) + i * every, function()
			if o.alive and not o.alive() then
				return
			end
			for _ = 1, Fx.n(o.count or 2) do
				local size = o.size or r * 0.75
				local p = o.pal and sheet(tex(o.pal, "Blast"), true) or sheet(Tex.Fx_Dust, true)
				p.LightEmission, p.LightInfluence, p.Brightness = o.pal and 0.2 or 0, 0.4, o.pal and 1.3 or 1
				p.Color = ColorSequence.new(o.color or WHITE)
				p.Size = keys({ 0, size * 0.8 }, { 1, size * 1.3 })
				p.Transparency = keys({ 0, 1 }, { 0.25, 1 - (o.alpha or 0.35) }, { 0.6, 1 - (o.alpha or 0.35) }, { 1, 1 })
				p.Lifetime, p.Speed, p.Drag = NumberRange.new(1.3, 1.7), NumberRange.new(0.5, 1.5), 1
				if o.pal then
					p.Rotation = NumberRange.new(0, 360)
				else
					p.Orientation = Enum.ParticleOrientation.FacingCameraWorldUp
				end
				Fx.emit(up(around(center, rand(0, 6.28), r * math.sqrt(rand(0.05, 1))), size * (o.high or 0.38)), p, 1, 1.7)
			end
		end)
	end
end

-- Искры-штрихи: летят, вытянутые по ходу, и падают. dir — куда бьёт удар (nil — во все стороны)
function B.sparks(at, pal, count, speed, dir, delay)
	Fx.after(delay or 0, function()
		local cf = at
		if dir and dir.Magnitude > 0.01 then
			local y = dir.Unit
			local x = y:Cross(math.abs(y.Y) > 0.9 and Vector3.xAxis or UP).Unit
			cf = CFrame.fromMatrix(at, x, y)
		end
		Fx.emit(cf, { Texture = Tex.Fx_Glow, LightEmission = 1, Brightness = 4, Color = ColorSequence.new(WHITE, pal.main), Size = pal.arc and keys({ 0, 0.42 }, { 0.6, 0.3 }, { 1, 0 }) or keys({ 0, 0.5 }, { 0.6, 0.34 }, { 1, 0 }),
			Squash = pal.arc and keys({ 0, 3.6 }, { 1, 2 }) or keys({ 0, 2.2 }, { 1, 1.4 }), Orientation = Enum.ParticleOrientation.VelocityParallel, Lifetime = NumberRange.new(0.3, 0.75),
			Speed = NumberRange.new((speed or 16) * 0.35, (speed or 16) * 1.25), Drag = 2.4, Acceleration = Vector3.new(0, -24, 0),
			SpreadAngle = dir and Vector2.new(48, 48) or Vector2.new(180, 180) }, Fx.n(count), 0.75)
	end)
end

-- Угли, которые поднимаются с земли, пока стоит способность
function B.embers(center, r, life, pal, o)
	o = o or {}
	local every = 0.25
	for i = 0, math.max(1, math.floor(life / every)) - 1 do
		Fx.after((o.delay or 0) + i * every, function()
			if o.alive and not o.alive() then
				return
			end
			for _ = 1, Fx.n(o.count or 2) do
				Fx.emit(up(around(o.at and o.at() or center, rand(0, 6.28), r * math.sqrt(rand(0, 1))), 0.3), { Texture = Tex.Fx_Glow, LightEmission = 1, Brightness = 3, Color = ColorSequence.new(pal.hot, pal.main),
					Size = pal.arc and keys({ 0, 0.17 }, { 0.7, 0.12 }, { 1, 0 }) or keys({ 0, 0.28 }, { 0.7, 0.2 }, { 1, 0 }), Lifetime = NumberRange.new(0.9, 1.5), Speed = NumberRange.new(0.5, 2), SpreadAngle = Vector2.new(60, 60),
					Acceleration = Vector3.new(0, o.rise or 3.2, 0), Drag = 0.8 }, 2, 1.5)
			end
		end)
	end
end

-- Шлейф клубов за летящей точкой at(t). o: size, every, tail, delay, alpha, alive, flame, soft (клуб проступает, а не вспыхивает)
function B.trail(at, life, pal, o)
	o = o or {}
	local size, tail = o.size or 2, o.tail or 0.5
	local p = sheet(tex(pal, o.flame and "Flame" or "Blast"), true)
	p.LightEmission, p.Brightness, p.ZOffset = o.emission or 0.45, 1.6, 0.4
	p.Size = keys({ 0, size }, { 0.4, size * 0.95 }, { 1, size * (o.grow or 1.3) })
	p.Transparency = keys({ 0, (o.soft or pal.arc) and 0.9 or 1 - (o.alpha or 0.85) }, { 0.35, 1 - (o.alpha or 0.85) * 0.75 }, { 1, 1 })
	p.Lifetime, p.Speed, p.Rotation = NumberRange.new(tail * 0.7, tail), NumberRange.new(0.2, 0.8), NumberRange.new(0, 360)
	p.Acceleration = Vector3.new(0, o.rise or 0.8, 0)
	Fx.stream({ at = at, props = p, every = o.every or 40, life = life, tail = tail, delay = o.delay, alive = o.alive })
end

-- Набор стадий следа клинка и сияние: для тех, кто рисует прямо через StrikeFx
function B.slashSet(pal)
	local set = {}
	for i = 1, 4 do
		set[i] = tex(pal, "Slash" .. i)
	end
	return set
end
function B.glow(pal, size)
	return { Texture = Tex.Fx_Glow, LightEmission = 1, Brightness = 3, Color = ColorSequence.new(pal.hot), Size = keys({ 0, size }, { 1, size * 0.6 }), Transparency = keys({ 0, 0.1 }, { 1, 0.8 }),
		Lifetime = NumberRange.new(0.08), Speed = NumberRange.new(0) }
end

-- Светящееся ядро, которое едет за at(t)
function B.core(at, life, pal, size, o)
	o = o or {}
	local tail = 0.07
	Fx.stream({ at = at, life = life, tail = tail, every = 40, delay = o.delay, alive = o.alive, props = { Texture = Tex.Fx_Glow, LightEmission = 1, Brightness = o.bright or 3,
		Color = ColorSequence.new(o.color or pal.hot), Size = keys({ 0, size }, { 1, size * 0.6 }), Transparency = keys({ 0, 0.1 }, { 1, 0.8 }), Lifetime = NumberRange.new(tail), Speed = NumberRange.new(0) } })
end

------------------------------------------------------------------
-- Земля
------------------------------------------------------------------
-- Трещины: гарь и жар в расколах. Раскрываются от середины, остывают к концу life. o: delay, rot, heat, alive, fade
function B.scar(center, size, pal, life, o)
	o = o or {}
	if pal.arc then
		return B.burn(center, size, pal, life, o)
	end
	local cf = Fx.plane(center, size * 0.4) * CFrame.new(0, 0.12, 0) * CFrame.Angles(0, o.rot or rand(0, 6.28), 0)
	local cool = o.cool or 0.55
	local function layer(texture, alpha, emission, bright, z)
		Fx.quad({ tex = texture, color = WHITE, life = life, delay = o.delay, emission = emission, bright = bright, z = z, alive = o.alive, main = o.main, step = function(k, t)
			return cf, size * (0.35 + 0.65 * Fx.out(t / 0.28)), alpha(k, t)
		end })
	end
	layer(Tex.Fx_SootCrack, function(k)
		return 1 - math.clamp((k - 0.8) / 0.2, 0, 1)
	end, 0, 1, 0)
	layer(tex(pal, "Crack"), function(k, t)
		local flash = math.exp(-t * 5) * 0.3
		return (math.clamp((1 - k) / (1 - cool), 0, 1) ^ 1.3 * (0.72 + 0.1 * math.sin(t * 5)) + flash) * (o.heat or 1)
	end, 0.85, 1.8, 0.05)
end

-- Борозда: прямой раскалённый разрез по земле от a до b
function B.gash(a, b, pal, life, o)
	o = o or {}
	local d = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
	if d.Magnitude < 0.5 then
		return
	end
	local len, dir = d.Magnitude, d.Unit
	local mid = Fx.ground(a:Lerp(b, 0.5))
	local tilt = Fx.plane(mid, len * 0.4)
	local n = tilt.UpVector
	local x = (dir - n * dir:Dot(n)).Unit
	local wide = (o.width or 3) / len
	local function layer(texture, alpha, emission, bright, z)
		Fx.quad({ tex = texture, color = WHITE, life = life, delay = o.delay, emission = emission, bright = bright, wide = wide / 0.98, z = z, alive = o.alive, step = function(k, t)
			local s = 0.2 + 0.8 * Fx.out(t / 0.14)
			-- разрез бежит от a к b
			return CFrame.fromMatrix(mid + n * 0.14 - x * (len * (1 - s) / 2), x, n), len * s, alpha(k, t)
		end })
	end
	layer(Tex.Fx_SootGroove, function(k)
		return 1 - math.clamp((k - 0.75) / 0.25, 0, 1)
	end, 0, 1, 0)
	layer(tex(pal, "Groove"), function(k, t)
		return math.min(1, (1 - k) ^ 1.6 + 0.3 * math.exp(-t * 6))
	end, 0.85, 1.8, 0.05)
end

-- Кольца красим плотно: при сильном свечении цвет складывается с освещённой землёй, и в игре любое кольцо выходило белым
local RING_GLOW, RING_BRIGHT = 0.3, 1.3

-- Ударная волна: светлое кольцо бежит по земле до радиуса r
function B.wave(center, r, pal, o)
	o = o or {}
	if pal.arc and not o.color then
		return B.front(center, r, pal, o)
	end
	local cf = Fx.plane(center, r) * CFrame.new(0, o.y or 0.3, 0)
	Fx.quad({ tex = Tex.Fx_Ring, color = o.color or pal.main, life = o.life or 0.45, delay = o.delay, emission = RING_GLOW, bright = o.bright or RING_BRIGHT, main = o.main, step = function(k)
		local s = o.inward and 1 - Fx.out(k) * 0.9 or 0.12 + 0.88 * Fx.out(k)
		return cf, r * 2.33 * s, (1 - k) ^ 1.2 * (o.alpha or 0.95)
	end })
end

-- Граница зоны, пока та стоит: тонкое живое кольцо
function B.border(center, r, pal, life, o)
	o = o or {}
	if pal.arc and not o.at then
		return B.edge(center, r, pal, life, o)
	elseif pal.arc then -- граница едет за героем: рваное кольцо плазмы одной картинкой
		return Fx.quad({ tex = Tex.FxMage_Wave, color = WHITE, life = life, delay = o.delay, emission = 0.4, bright = 1.8, main = true, alive = o.alive, step = function(k, t)
			return o.at() * CFrame.Angles(0, t * 0.7, 0), r * 2.5 * Fx.out(t / 0.3), math.min(1, (1 - k) * 8) * (0.72 + 0.12 * math.sin(t * 9))
		end })
	end
	local cf = Fx.plane(center, r) * CFrame.new(0, 0.2, 0)
	Fx.quad({ tex = Tex.Fx_Ring, color = pal.main, life = life, delay = o.delay, emission = RING_GLOW, bright = RING_BRIGHT, main = true, alive = o.alive, step = function(k, t)
		return (o.at and o.at() or cf) * CFrame.Angles(0, t * 0.5, 0), r * 2.33 * Fx.out(t / 0.3), math.min(1, (1 - k) * 8) * (0.62 + 0.12 * math.sin(t * 4))
	end })
end

-- Камни и комья земли разлетаются. o: up, size, dir, delay, r
function B.rocks(center, count, speed, o)
	o = o or {}
	Fx.chunks({ center = up(center, 0.5), floor = center.Y, r = o.r or 0.8, count = count, size = o.size or 0.65, speed = speed, up = o.up or speed * 1.25, dir = o.dir, colors = o.colors or EARTH, material = Enum.Material.Slate, delay = o.delay, rest = o.rest })
end

-- Вздыбленные плиты кольцом вокруг места: стоят hold секунд и уходят в землю
function B.slabs(center, r, count, hold, o)
	o = o or {}
	local n = Fx.n(count)
	local turn = rand(0, 6.28)
	for i = 1, n do
		local a = turn + i / n * 6.283 + rand(-0.25, 0.25)
		local s = (o.size or 1) * rand(0.7, 1.3)
		local out = Vector3.new(math.cos(a), 0, math.sin(a))
		local at = nil
		local twist = CFrame.Angles(0, rand(-0.5, 0.5), rand(-0.3, 0.3))
		Fx.mesh({ kind = "Fx_Rock" .. (i % 3 + 1), color = EARTH[i % 3 + 1], material = Enum.Material.Slate, life = hold + 0.5, delay = (o.delay or 0) + rand(0, 0.05), alive = o.alive, step = function(_, t)
			at = at or Fx.ground(center + out * (r * rand(0.88, 1.15)))
			local g = Fx.out(t / 0.16) * (1 - math.clamp((t - hold) / 0.5, 0, 1) ^ 2)
			return CFrame.lookAt(up(at, s * (-0.55 + 0.75 * g)), up(at, s * (-0.55 + 0.75 * g)) + out) * CFrame.Angles(0.55 * g, 0, 0) * twist, s * 1.25, 0
		end })
	end
end

------------------------------------------------------------------
-- Клинок и попадание
------------------------------------------------------------------
-- След клинка радиуса r: углы как у Fx.arc (плюс — слева). o: y, tilt, pitch, life, delay, smoke (сколько клубов срывается со следа)
function B.slash(cf, r, from, to, pal, o)
	o = o or {}
	local delay, life = o.delay or 0, o.life or 0.38
	Fx.slash({ cf = cf, r = r * 0.66, y = o.y, from = from, to = to, tilt = o.tilt, pitch = o.pitch, width = r * 0.72 * (o.width or 1), color = WHITE, colors = false, spots = 0,
		tex = B.slashSet(pal), bright = 2, emission = pal.dark and 0.15 or 0.55, life = life, delay = delay, grow = 0.085, main = o.main })
	local frame = cf * CFrame.new(0, o.y or 0, 0) * CFrame.Angles(math.rad(o.pitch or 0), 0, math.rad(o.tilt or 0))
	local n = Fx.n(o.smoke or 6)
	for i = 1, n do
		local s = (i - 0.3) / n
		local a = math.rad(from + (to - from) * s)
		local at = frame * Vector3.new(-math.sin(a) * r * 0.86, 0, -math.cos(a) * r * 0.86)
		B.puff(at, pal, r * 0.42, { delay = delay + 0.05 + s * 0.05, life = 0.5, alpha = pal.dark and 0.7 or 0.55, rise = 5, z = -0.3 })
	end
end

-- Свет способности. Все вспышки делят один запас яркости: в толпе хватка давала семь ламп разом, и вся земля
-- становилась зелёной (проверка в Studio 28.12.2026). Когда запас занят, новая вспышка слабее или её нет
local GLOW, GLOW_EACH, GLOW_FAR = 3, 2, 22
local glows = {}
function B.light(at, color, range, life, bright)
	local now, used = os.clock(), 0
	for i = #glows, 1, -1 do
		local g = glows[i]
		if now >= g.till then
			table.remove(glows, i)
		else
			used += g.bright * (g.till - now) / g.life
		end
	end
	bright = math.min(bright or GLOW_EACH, GLOW - used)
	if bright < 0.3 then
		return
	end
	table.insert(glows, { till = now + life, life = life, bright = bright })
	Fx.light(at, color, math.min(range, GLOW_FAR), life, bright)
end

-- Попадание. size 1 — обычный удар, 1.5 — тяжёлый. o: dir, delay, count (искры), smoke (false — без клуба)
function B.hit(at, pal, size, o)
	o = o or {}
	local delay = o.delay or 0
	B.glint(at, pal, 6.2 * size, delay)
	if o.smoke ~= false then
		B.puff(at, pal, 3.6 * size, { delay = delay, life = 0.75, rise = 2 })
	end
	B.sparks(at, pal, o.count or math.floor(20 * size), 15 * math.sqrt(size), o.dir, delay)
	Fx.after(delay, function()
		B.light(at, pal.main, 13 * math.sqrt(size), 0.35)
	end)
end

-- Удар в землю: трещины, пыль, камни, волна. r — радиус
function B.slam(center, r, pal, o)
	o = o or {}
	local delay = o.delay or 0
	B.scar(center, r * 2.2, pal, o.life or 1.8, { delay = delay })
	B.wave(center, r * 1.15, pal, { delay = delay })
	B.dust(center, r * 0.62, { delay = delay, count = 8 })
	B.rocks(center, o.rocks or 9, r * 1.7 + 3, { delay = delay, r = r * 0.35, size = math.min(0.95, 0.3 + r * 0.07) })
end

-- Ветвистая молния: главный разряд и одна-две ветки
function B.bolt(a, b, pal, width, life, delay)
	if pal.arc then
		return B.arc(a, b, width * 6, life, delay)
	end
	Fx.lightning({ a = a, b = b, n = 6, width = width, color = pal.main, core = pal.core, life = life or 0.2, delay = delay })
	if not Fx.isLite() then
		local d = b - a
		local from = a:Lerp(b, rand(0.3, 0.6))
		Fx.lightning({ a = from, b = from + d * 0.3 + Vector3.new(rand(-1, 1), rand(-0.6, 0.6), rand(-1, 1)) * (d.Magnitude * 0.22), n = 3, width = width * 0.6, color = pal.main, core = pal.core, life = (life or 0.2) * 0.8, delay = delay, thin = true })
	end
end

------------------------------------------------------------------
-- Маг мистики: магические печати (выбор ilias 28.12.2026, молнии отклонены). Картинки — tools/effects/mystic.py, вид runes.
-- Палитры с arc = true берут отсюда печать вместо трещин, волну со знаками вместо кольца и цепочку знаков вместо ломаной
------------------------------------------------------------------
local ARCS = { Tex.FxMage_Arc1, Tex.FxMage_Arc2, Tex.FxMage_Arc3 }

-- Струя магии проступает и тает плавно: мерцание делало из неё молнию, а маг у нас мистик (ilias 28.12.2026)
local function swell(k, t)
	return math.min(1, t / 0.05) * (1 - k ^ 2.2)
end

-- Цепочка знаков от a к b. a и b — точки или функции от времени
function B.arc(a, b, width, life, delay, o)
	o = o or {}
	life = life or 0.2
	life = life < 0.5 and life * 1.7 or life -- короткой вспышки мало, чтобы разглядеть знаки
	Fx.ray({ tex = { ARCS[math.random(1, 3)] }, life = life, delay = delay, emission = 0.6, bright = o.bright or 2.2, z = o.z or 0.2, alive = o.alive, main = o.main, step = function(k, t)
		local p = type(a) == "function" and a(t) or a
		local q = type(b) == "function" and b(t) or b
		return p, q, math.min(width, (q - p).Magnitude * 0.6) * (1 + 0.25 * k), swell(k, t)
	end })
end

-- Печать раскрывается в точке at(t) лицом к камере
function B.arcs(at, size, life, o)
	o = o or {}
	local turn, way = rand(0, 360), rand(0, 1) < 0.5 and -1 or 1
	life *= 1.8
	-- кадр один на всю жизнь: вихрь раскрывается и медленно поворачивается, а не скачет
	Fx.card({ tex = Tex.FxMage_Arcs, grid = 2, fps = 0, frame = math.floor(rand(0, 3.99)), life = life, delay = o.delay, bright = 2, z = o.z or 0.6, alive = o.alive, step = function(k, t)
		local p = type(at) == "function" and at(t) or at
		return p, size * (0.45 + 0.55 * Fx.out(t / 0.22) + 0.12 * k), swell(k, t) * (o.alpha or 1), turn + way * 70 * Fx.out(k)
	end })
end

local function body(name, bright, fps)
	return function(at, size, life, o)
		o = o or {}
		local open = o.open or 0.12
		Fx.card({ tex = Tex[name], life = life, delay = o.delay, fps = fps, frame = math.floor(rand(0, 15.9)), bright = o.bright or bright, z = o.z or 0, alive = o.alive, main = o.main, step = function(k, t)
			local s = Fx.out(t / open) * (1 + 0.03 * math.sin(t * 23))
			local gone = math.clamp((life - t) / (o.close or math.min(0.08, life * 0.15)), 0, 1)
			return at(t), (type(size) == "function" and size(t) or size) * math.max(0.02, s) * (o.burst and 1 + (1 - gone) * 0.35 or 0.3 + 0.7 * gone), (o.alpha or 1) * gone, o.turn or 0
		end })
	end
end
-- Шар магии, щит и чёрная дыра: at(t) — середина, size — поперечник картинки (само тело у шара 0,6 от него, у щита 0,93)
B.orb = body("FxMage_Orb", 1.9, 20)
B.shell = body("FxMage_Shell", 1.8, 14)
B.hole = body("FxMage_Hole", 1.8, 18)

-- Печать на земле: знаки горят, дрожат и гаснут
function B.burn(center, size, pal, life, o)
	o = o or {}
	local cf = Fx.plane(center, size * 0.4) * CFrame.new(0, 0.12, 0) * CFrame.Angles(0, o.rot or rand(0, 6.28), 0)
	local cool = o.cool or 0.4
	Fx.quad({ tex = Tex.Fx_SootBurn, color = WHITE, life = life, delay = o.delay, emission = 0, bright = 1, alive = o.alive, main = o.main, step = function(k, t)
		return cf, size * (0.5 + 0.5 * Fx.out(t / 0.12)), 1 - math.clamp((k - 0.75) / 0.25, 0, 1)
	end })
	Fx.quad({ tex = Tex.FxMage_Burn, color = WHITE, life = life, delay = o.delay, emission = 0.7, bright = 2.2, z = 0.05, alive = o.alive, step = function(k, t)
		local heat = math.clamp((1 - k) / (1 - cool), 0, 1) ^ 1.6 * (0.62 + 0.2 * math.sin(t * 31) * math.sin(t * 13))
		return cf, size * (0.5 + 0.5 * Fx.out(t / 0.12)), (heat + math.exp(-t * 7) * 0.5) * (o.heat or 1)
	end })
end

-- Волна: светлый гребень бежит по земле, в нём пояс знаков
function B.front(center, r, _, o)
	o = o or {}
	local cf = Fx.plane(center, r) * CFrame.new(0, o.y or 0.3, 0) * CFrame.Angles(0, rand(0, 6.28), 0)
	Fx.quad({ tex = Tex.FxMage_Wave, color = WHITE, life = o.life or 0.42, delay = o.delay, emission = 0.45, bright = 2, z = 0.1, main = o.main, step = function(k, t)
		local s = o.inward and 1 - Fx.out(k) * 0.9 or 0.1 + 0.9 * Fx.out(k)
		return cf * CFrame.Angles(0, t * 0.8, 0), r * 2.38 * s, (1 - k) ^ 1.1 * (o.alpha or 1)
	end })
end

-- Граница зоны: по земле вдоль края идёт пояс знаков. Она показывает, где бьёт, поэтому рисуется и в лёгкой графике
function B.edge(center, r, _, life, o)
	o = o or {}
	Fx.edge({ center = center, r = r, tex = Tex.FxMage_Edge, width = math.clamp(r * 0.42, 1.8, 3.6), life = life, delay = o.delay, alive = o.alive, main = true, bright = 2, alpha = function(k, t)
		return math.min(1, t * 9, (1 - k) * 7)
	end })
end

-- Луч магии от a к b: бьёт, рвётся на жгуты и рассыпается нитями
function B.lance(a, b, width, life, o)
	o = o or {}
	local draw = o.draw or 0.1
	for i = 1, 3 do
		local from, to = ({ 0, 0.2, 0.45 })[i], ({ 0.34, 0.66, 1 })[i]
		Fx.ray({ tex = Tex["FxMage_Beam" .. i], life = life * (to - from), delay = (o.delay or 0) + life * from, emission = 0.45, bright = i == 1 and 2.4 or 2, z = 0.1 * i, main = i == 1, step = function(k, t)
			local head = i == 1 and a:Lerp(b, math.clamp(t / draw, 0.02, 1)) or b
			return a, head, width * (i == 1 and 1 - 0.25 * k or 0.95 + 0.25 * i * k), i == 1 and 1 - k ^ 3 or math.min(1, k * 5) * (1 - k) ^ 0.8
		end })
	end
end

------------------------------------------------------------------
-- Кости и призраки (модели Fx_*, раздаёт WeaponModels.server.lua; не доехали — встанет простой клин)
------------------------------------------------------------------
-- Костяная рука рвётся из земли в at и сжимается к точке to. hold — сколько держит, h — рост
function B.hand(at, to, h, hold, o)
	o = o or {}
	local dir = Vector3.new(to.X - at.X, 0, to.Z - at.Z)
	dir = dir.Magnitude > 0.05 and dir.Unit or Vector3.zAxis
	local base = CFrame.lookAt(at, at + dir) * CFrame.Angles(0, rand(-0.2, 0.2), 0)
	local rise, close, sink = 0.2, 0.2, 0.45
	local life = rise + close + hold + sink
	local seed = rand(0, 6)
	local from = { 0, rise + close * 0.35, rise + close * 0.7 } -- когда какая поза
	for pose = 1, 3 do
		Fx.mesh({ kind = "Fx_Hand" .. pose, color = WHITE, delay = (o.delay or 0) + from[pose], life = pose < 3 and from[pose + 1] - from[pose] or life - from[pose], alive = o.alive, step = function(_, t0)
			local t = t0 + from[pose]
			local g = Fx.out(t / rise) * (1 - math.clamp((t - life + sink) / sink, 0, 1) ^ 2)
			local lean = -0.22 + 0.5 * math.clamp((t - rise * 0.6) / close, 0, 1) + 0.04 * math.sin(t * 19 + seed)
			return base * CFrame.new(0, h * (g - 1.08), 0) * CFrame.Angles(-lean, 0.05 * math.sin(t * 13 + seed), 0), h, 0
		end })
	end
end

-- Призрак летит по at(t) лицом вперёд, за ним шлейф холодного пламени
function B.wraith(at, life, pal, size, o)
	o = o or {}
	local last = nil
	Fx.mesh({ kind = "Fx_Wraith", color = WHITE, life = life, delay = o.delay, alive = o.alive, step = function(k, t)
		local p, q = at(t), at(math.max(0, t - 0.04))
		local d = p - q
		if d.Magnitude > 0.02 then
			last = d.Unit
		end
		local look = last or Vector3.zAxis
		look = Vector3.new(look.X, look.Y * 0.5, look.Z)
		return CFrame.lookAt(p, p + (look.Magnitude > 0.05 and look.Unit or Vector3.zAxis)) * CFrame.Angles(-0.35 + 0.1 * math.sin(t * 9), 0, 0.12 * math.sin(t * 6)),
			size * math.min(1, t * 8), 0.22 + 0.78 * math.clamp((k - 0.8) / 0.2, 0, 1)
	end })
	B.trail(at, life * 0.95, pal, { size = size * 0.8, every = 26, tail = 0.4, delay = o.delay, alive = o.alive, alpha = 0.5, emission = 0.7 })
end

-- Призрачный череп: раздувается, держится и растворяется. look — куда смотрит
function B.skull(at, look, h, life, pal, o)
	o = o or {}
	local rise = o.rise or 0
	Fx.mesh({ kind = "Fx_Skull", color = WHITE, life = life, delay = o.delay, alive = o.alive, step = function(k, t)
		local g = Fx.out(t / 0.35)
		local p = up(at, rise * g)
		return CFrame.lookAt(p, p + look) * CFrame.Angles(0.12 * math.sin(t * 3), 0, 0), h * (0.5 + 0.5 * g) * (1 + 0.12 * k), 0.3 + 0.7 * math.max(1 - g, math.clamp((k - 0.6) / 0.4, 0, 1))
	end })
	local side = look:Cross(UP).Unit
	for i = -1, 1, 2 do -- огни в глазницах
		B.core(function(t)
			return up(at, rise * Fx.out(t / 0.35) + h * 0.13) + side * (i * h * 0.15) + look * (h * 0.42)
		end, life * 0.75, pal, h * 0.32, { delay = (o.delay or 0) + 0.12 })
	end
end

-- Картинки просим заранее: иначе первый удар в бою вышел бы без следа и дыма.
-- Лучам этого мало: пока картинки нет в кадре, движок её выгружает, и луч рисуется сплошным белым. Их держит Fx.warm.
function B.preload()
	local beams = { Tex.Fx_Ring, Tex.Fx_SootCrack, Tex.Fx_SootGroove }
	for _, set in ipairs({ "Rogue", "Necro" }) do -- у мага нет ни следа клинка, ни трещин: его картинки ниже
		for _, name in ipairs({ "Crack", "Groove", "Slash1", "Slash2", "Slash3", "Slash4" }) do
			table.insert(beams, Tex["Fx" .. set .. "_" .. name])
		end
	end
	for _, name in ipairs({ "Groove", "Arc1", "Arc2", "Arc3", "Beam1", "Beam2", "Beam3", "Burn", "Wave", "Edge" }) do
		table.insert(beams, Tex["FxMage_" .. name])
	end
	table.insert(beams, Tex.Fx_SootBurn)
	for i = 1, 4 do -- старый серп: им бьют боссы и существа
		table.insert(beams, Fx.TEX["slash" .. i])
		table.insert(beams, Fx.TEX["edge" .. i])
	end
	Fx.warm(beams)
	local list = {}
	for _, id in pairs(Tex) do
		local image = Instance.new("ImageLabel")
		image.Image = id
		table.insert(list, image)
	end
	pcall(ContentProvider.PreloadAsync, ContentProvider, list)
end

return B
