-- ModuleScript "StrikeFx" -> StarterPlayerScripts.Client
-- Кисть для зрелищных ударов (просьба ilias, ролик 22.12: светящиеся серпы, купола, ленты, осколки).
-- Здесь только инструменты: серп, клинок света, лента, купол, молния, осколки, вспышка. Что и когда рисовать
-- для каждой способности и удара — в SkillShow.
--
-- Мазок собран из лучей Beam: каждый Beam — кривая Безье, ширина от куска к куску растёт и сходит на нет,
-- поэтому выходит острый серп. Слои: свечение, тело, белая сердцевина. Текстуры и загруженные модели не нужны.
-- Все мазки считаются от времени, а не от числа кадров: на 7 кадрах в секунду рисунок тот же, что на 60.
-- Лучи и детали берутся из запаса и возвращаются в него. Больше предела сразу не рисуем (LIMIT).

local RunService = game:GetService("RunService")
local Debris = game:GetService("Debris")

local LiteMode = require(script.Parent:WaitForChild("LiteMode"))

local Fx = {}
local WHITE = Color3.new(1, 1, 1)
local SPARK_TEX = "rbxasset://textures/particles/sparkles_main.dds"
local SMOKE_TEX = "rbxasset://textures/particles/smoke_main.dds"

local folder = Instance.new("Folder")
folder.Name = "StrikeFx"
folder.Parent = workspace

local rng = Random.new()
local lite, limitBeams, limitParts
local function readGraphics()
	lite = LiteMode.isOn()
	limitBeams = lite and 90 or 280
	limitParts = lite and 28 or 110
end
readGraphics()
LiteMode.Changed:Connect(readGraphics)

function Fx.isLite()
	return lite
end

-- Сколько штук рисовать: в лёгкой графике вдвое меньше, но не ноль
function Fx.n(count)
	return lite and math.max(1, math.ceil(count * 0.5)) or count
end

function Fx.rand(a, b)
	return rng:NextNumber(a, b)
end

local groundAt = function(_, _, y)
	return y
end
-- f(x, z, y) — высота земли под точкой, y — где примерно искать
function Fx.setGround(f)
	groundAt = f
end
function Fx.ground(pos)
	return Vector3.new(pos.X, groundAt(pos.X, pos.Z, pos.Y), pos.Z)
end

------------------------------------------------------------------
-- Запас лучей и деталей
------------------------------------------------------------------
local freeBeams, freeParts = {}, {}
local beamsOut, partsOut = 0, 0

local function takeBeam()
	if beamsOut >= limitBeams then
		return nil
	end
	beamsOut += 1
	local b = table.remove(freeBeams)
	if b then
		return b
	end
	local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
	a0.Parent, a1.Parent = workspace.Terrain, workspace.Terrain
	local beam = Instance.new("Beam")
	beam.Attachment0, beam.Attachment1 = a0, a1
	beam.FaceCamera = true
	beam.LightInfluence = 0
	beam.Enabled = false
	beam.Parent = folder
	return { beam = beam, a0 = a0, a1 = a1 }
end

local function giveBeam(b)
	beamsOut -= 1
	b.beam.Enabled = false
	table.insert(freeBeams, b)
end

local function takePart()
	if partsOut >= limitParts then
		return nil
	end
	partsOut += 1
	local p = table.remove(freeParts)
	if not p then
		p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
	end
	return p
end

local function givePart(p)
	partsOut -= 1
	p.Parent = nil
	table.insert(freeParts, p)
end

------------------------------------------------------------------
-- Живые эффекты: { start, life, step(k, t), stop() }
------------------------------------------------------------------
local live = {}

local function add(e, delay, life)
	e.start = os.clock() + (delay or 0)
	e.life = life
	table.insert(live, e)
	return e
end

function Fx.after(delay, f)
	add({ once = f }, delay, 0)
end

-- Стоп-кадр: всё, что нарисовано только что (серп удара), замирает на seconds и потом идёт дальше
function Fx.freeze(seconds)
	local now = os.clock()
	for _, e in ipairs(live) do
		local t = now - e.start
		if not e.once and t >= 0 and t < 0.3 and not e.held then
			e.held = { t, now + seconds }
			e.start += seconds
		end
	end
end

function Fx.step(now)
	for i = #live, 1, -1 do
		local e = live[i]
		local t = now - e.start
		if e.held then
			if now < e.held[2] then
				t = e.held[1]
			else
				e.held = nil
			end
		end
		if t >= 0 then
			if e.once then
				table.remove(live, i)
				e.once()
			elseif t >= e.life or (e.alive and not e.alive()) then
				table.remove(live, i)
				e.stop()
			else
				e.step(t / e.life, t)
			end
		end
	end
end

-- Что сейчас рисуется: для проверки без Studio
function Fx.count()
	return beamsOut, partsOut, #live
end

if RunService:IsClient() then
	RunService:BindToRenderStep("StrikeFx", Enum.RenderPriority.Last.Value + 1, function()
		if #live > 0 then
			Fx.step(os.clock())
		end
	end)
end

------------------------------------------------------------------
-- Мазок. f(s, k) -> точка и производная по s: форма кривой на отрезке 0..1.
------------------------------------------------------------------
local function out(k) -- быстро в начале, мягко в конце
	k = math.clamp(k, 0, 1)
	return 1 - (1 - k) * (1 - k) * (1 - k)
end
Fx.out = out

local function frameOf(pos, dir)
	local x = dir.Magnitude > 1e-4 and dir.Unit or Vector3.xAxis
	local up = math.abs(x.Y) > 0.95 and Vector3.xAxis or Vector3.yAxis
	local z = x:Cross(up).Unit
	return CFrame.fromMatrix(pos, x, z:Cross(x), z)
end

-- o: f, n (кусков), width, color, core (цвет сердцевины; false — без неё), life, delay,
--    draw — за какую долю жизни мазок проходит путь, tail — с какой доли хвост догоняет голову,
--    flat — ширина ровная (кольцо), dark — тёмная тушь без свечения, alpha — непрозрачность, alive
function Fx.stroke(o)
	local n = math.max(o.flat and 1 or 2, o.n or 2)
	local draw, tail = o.draw or 0.3, o.tail or 0.35
	local alpha = o.alpha or 1
	local layers
	if o.dark then
		layers = { { 1, 0.1, o.color, 0, 0 } }
	else
		-- множитель ширины, прозрачность, цвет, LightEmission, ZOffset
		layers = { { 1, 0.08, o.color, 0.3, 0 } }
		if o.core ~= false then
			table.insert(layers, { 0.34, 0.05, o.core or WHITE, 0.8, 0.15 })
		end
		if not lite and not o.thin then
			table.insert(layers, { 1.7, 0.84, o.color, 1, -0.15 })
		end
	end
	local set = nil
	local e = { alive = o.alive }
	function e.stop()
		for _, l in ipairs(set or {}) do
			for _, b in ipairs(l) do
				giveBeam(b)
			end
		end
		set = nil
	end
	function e.step(k)
		if not set then
			set = {}
			for i, l in ipairs(layers) do
				set[i] = {}
				for j = 1, n do
					local b = takeBeam()
					if not b then
						break
					end
					b.beam.Color = ColorSequence.new(l[3])
					b.beam.LightEmission = l[4]
					b.beam.ZOffset = l[5]
					b.beam.Brightness = l[4] > 0 and 1.6 or 1
					b.beam.Segments = lite and 6 or 9
					set[i][j] = b
				end
			end
		end
		local s1 = o.hold and 1 or out(k / draw)
		local s0 = o.hold and 0 or (k > tail and out((k - tail) / (1 - tail)) * (o.chase or 0.7) or 0)
		local fade = o.hold and math.min(1, k * 12, (1 - k) * 8) or 1 - math.clamp((k - 0.45) / 0.55, 0, 1) ^ 2
		local joints = {}
		for j = 0, n do
			local u = j / n
			local pos, d = o.f(s0 + (s1 - s0) * u, k)
			joints[j] = { pos, d, o.flat and 1 or o.spear and math.sin(math.pi * u ^ 0.75) ^ 1.7 or math.sin(math.pi * u ^ 0.8) ^ 1.1 }
		end
		local ds = (s1 - s0) / n
		for i, l in ipairs(layers) do
			for j, b in ipairs(set[i]) do
				local p, q = joints[j - 1], joints[j]
				b.a0.WorldCFrame = frameOf(p[1], p[2])
				b.a1.WorldCFrame = frameOf(q[1], q[2])
				b.beam.CurveSize0 = p[2].Magnitude * ds / 3
				b.beam.CurveSize1 = q[2].Magnitude * ds / 3
				local w = o.width * l[1] * (0.35 + 0.65 * fade)
				b.beam.Width0, b.beam.Width1 = p[3] * w, q[3] * w
				b.beam.Transparency = NumberSequence.new(1 - (1 - l[2]) * fade * alpha)
				b.beam.Enabled = true
			end
		end
	end
	return add(e, o.delay, o.life or 0.5)
end

-- Серп вокруг cf: углы в градусах от взгляда, плюс — влево; r1 — радиус в конце; tilt — наклон плоскости
-- вокруг взгляда (90 — сверху вниз), pitch — вокруг правой руки. at — функция, если центр движется.
function Fx.arc(o)
	local from, span = math.rad(o.from), math.rad(o.to - o.from)
	local r0, r1 = o.r, o.r1 or o.r
	local tilt = CFrame.new(0, o.y or 0, 0) * CFrame.Angles(math.rad(o.pitch or 0), 0, math.rad(o.tilt or 0))
	local base = o.cf and o.cf * tilt
	local spin = math.rad(o.spin or 0)
	o.n = o.n or math.max(2, math.ceil(math.abs(o.to - o.from) / (lite and 85 or 60)))
	o.f = function(s, k)
		local cf = base or o.at() * tilt
		local a = from + span * s + spin * k
		local r = r0 + (r1 - r0) * out(k)
		local p = cf * Vector3.new(-math.sin(a) * r, 0, -math.cos(a) * r)
		local d = cf:VectorToWorldSpace(Vector3.new(-math.cos(a), 0, math.sin(a))) * (r * span)
		return p, d
	end
	return Fx.stroke(o)
end

-- Кольцо по земле, бежит от r до r1. Высоту земли под кольцом берём один раз, у последнего радиуса.
function Fx.ring(o)
	local c, n = o.center, lite and 5 or 8
	local r0, r1 = o.r or 0.5, o.r1
	local lift = {}
	for j = 0, n do
		local a = j / n * 2 * math.pi
		lift[j] = groundAt(c.X + math.cos(a) * r1, c.Z + math.sin(a) * r1, c.Y) - c.Y
	end
	o.n, o.flat, o.draw, o.tail = n, true, 0.001, 2
	o.f = function(s, k)
		local a = s * 2 * math.pi
		local r = r0 + (r1 - r0) * out(k)
		local h = lift[math.floor(s * n + 0.5)] * r / r1
		return c + Vector3.new(math.cos(a) * r, h + (o.y or 0.45), math.sin(a) * r),
			Vector3.new(-math.sin(a), 0, math.cos(a)) * (r * 2 * math.pi)
	end
	return Fx.stroke(o)
end

-- Прямой клинок света от a до b
function Fx.blade(o)
	local d = o.b - o.a
	o.f = function(s)
		return o.a + d * s, d
	end
	o.n, o.spear = lite and 3 or 5, true -- длинное тонкое жало, а не ромб
	o.draw, o.tail, o.chase = o.draw or 0.2, o.tail or 0.3, o.chase or 0.45
	return Fx.stroke(o)
end

-- Лента по кривой Безье p0..p3; на пути видна часть длиной с хвост
function Fx.ribbon(o)
	local p0, p1, p2, p3 = o.p0, o.p1, o.p2, o.p3
	o.f = function(s)
		local u = 1 - s
		return p0 * (u * u * u) + p1 * (3 * u * u * s) + p2 * (3 * u * s * s) + p3 * (s * s * s),
			(p1 - p0) * (3 * u * u) + (p2 - p1) * (6 * u * s) + (p3 - p2) * (3 * s * s)
	end
	o.n = o.n or (lite and 2 or 3)
	o.draw, o.tail, o.chase = o.draw or 0.6, o.tail or 0.25, o.chase or 0.95
	return Fx.stroke(o)
end

-- Спираль вокруг оси a -> b
function Fx.helix(o)
	local d = o.b - o.a
	local cf = CFrame.lookAt(o.a, o.b, math.abs(d.Unit.Y) > 0.95 and Vector3.xAxis or Vector3.yAxis)
	local turns, ph = (o.turns or 2) * 2 * math.pi, o.phase or 0
	local len, r0, r1 = d.Magnitude, o.r, o.r1 or o.r
	o.n = math.max(3, math.ceil((o.turns or 2) * (lite and 4 or 6)))
	o.f = function(s)
		local a, r = ph + turns * s, r0 + (r1 - r0) * s
		return cf * Vector3.new(math.cos(a) * r, math.sin(a) * r, -len * s),
			cf:VectorToWorldSpace(Vector3.new(-math.sin(a) * r * turns, math.cos(a) * r * turns, -len))
	end
	return Fx.stroke(o)
end

-- Молния: ломаная, меняется каждые 0,08 с
function Fx.lightning(o)
	local d = o.b - o.a
	local n = o.n or 5
	local jag, slot = {}, -1
	o.n, o.hold = n, true
	o.f = function(s, k)
		local now = math.floor(k * o.life / 0.08)
		if now ~= slot then
			slot = now
			for j = 1, n - 1 do
				jag[j] = Vector3.new(Fx.rand(-1, 1), Fx.rand(-1, 1), Fx.rand(-1, 1)) * (d.Magnitude * 0.13)
			end
		end
		return o.a + d * s + (jag[math.floor(s * n + 0.5)] or Vector3.zero), d
	end
	return Fx.stroke(o)
end

------------------------------------------------------------------
-- Детали: купол, осколки, шары
------------------------------------------------------------------
-- o: shape, material, color, life, delay, step(k, t) -> CFrame, размер (Vector3), прозрачность
function Fx.solid(o)
	local p = nil
	local e = { alive = o.alive }
	function e.stop()
		if p then
			givePart(p)
			p = nil
		end
	end
	function e.step(k, t)
		if not p then
			p = takePart()
			if not p then
				return
			end
			p.Shape = o.shape or Enum.PartType.Block
			p.Material = o.material or Enum.Material.Neon
			p.Color = o.color
		end
		local cf, size, transparency = o.step(k, t)
		p.CFrame, p.Size, p.Transparency = cf, size, transparency
		if p.Parent ~= folder then
			p.Parent = folder
		end
	end
	return add(e, o.delay, o.life or 0.5)
end

function Fx.ball(o)
	local r0, r1 = o.r or 0.3, o.r1
	local a = o.alpha or 1
	return Fx.solid({ shape = Enum.PartType.Ball, material = o.material, color = o.color, life = o.life, delay = o.delay, alive = o.alive, step = function(k)
		local r = r0 + (r1 - r0) * out(k * 1.6)
		return CFrame.new(o.at and o.at() or o.center), Vector3.one * (r * 2), 1 - a * (1 - k * k)
	end })
end

-- Купол, как в ролике: раздулся за два кадра, держится и дрожит, в конце схлопнулся в точку.
-- Внутри яркий шар, снаружи плёнка ForceField цвета края, по поверхности бегут дуги.
function Fx.dome(o)
	local c, R, life, pal = o.center, o.r, o.life or 0.9, o.pal
	local delay = o.delay or 0
	local function size(k, t)
		local grow = math.min(1, t / 0.12)
		grow = grow + 0.12 * math.sin(grow * math.pi)
		local shrink = k > 0.72 and 1 - ((k - 0.72) / 0.28) ^ 1.5 or 1
		return R * grow * shrink * (1 + 0.035 * math.sin(t * 41))
	end
	Fx.solid({ shape = Enum.PartType.Ball, color = pal.dome or pal.core, life = life, delay = delay, step = function(k, t)
		return CFrame.new(c), Vector3.one * (math.max(0.05, size(k, t)) * 1.35), 0.42 + 0.3 * k
	end })
	Fx.solid({ shape = Enum.PartType.Ball, color = pal.edge, material = Enum.Material.ForceField, life = life, delay = delay, step = function(k, t)
		return CFrame.new(c), Vector3.one * (math.max(0.05, size(k, t)) * 2), 0.1
	end })
	for i = 1, Fx.n(5) do
		-- дуги по поверхности: верхняя половина большого круга в случайной плоскости
		Fx.arc({ cf = CFrame.new(c) * CFrame.Angles(0, Fx.rand(0, 6.28), 0), pitch = 90 + Fx.rand(-35, 35), from = -80, to = 80, r = R * 0.55, r1 = R * 1.06,
			spin = Fx.rand(-70, 70), width = R * 0.11, color = i % 2 == 0 and pal.edge or pal.main, life = life * Fx.rand(0.6, 0.95), delay = delay + i * 0.05, draw = 0.25, tail = 0.5 })
	end
end

-- Ленты, вылетающие из центра дугами наружу
function Fx.fountain(o)
	local count = Fx.n(o.count or 8)
	local turn = Fx.rand(0, 6.28)
	for i = 1, count do
		local a = turn + i / count * 2 * math.pi + Fx.rand(-0.25, 0.25)
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		local far, high = o.r * Fx.rand(0.8, 1.35), o.r * Fx.rand(0.5, 1.5) * (o.high or 1)
		local side = Vector3.new(-dir.Z, 0, dir.X) * (far * Fx.rand(-0.5, 0.5))
		Fx.ribbon({ p0 = o.center + dir * (o.r * 0.15), p1 = o.center + dir * (far * 0.3) + Vector3.new(0, high, 0),
			p2 = o.center + dir * (far * 0.8) + side + Vector3.new(0, high * 1.1, 0), p3 = o.center + dir * far + side * 1.3 + Vector3.new(0, (o.drop or 0) * high, 0),
			width = (o.width or 0.5) * Fx.rand(0.7, 1.3), color = o.colors[(i - 1) % #o.colors + 1], life = (o.life or 0.7) * Fx.rand(0.8, 1.2),
			delay = (o.delay or 0) + Fx.rand(0, 0.08), thin = o.thin, core = o.core, dark = o.dark })
	end
end

-- Обломки: летят по дуге и падают
function Fx.debris(o)
	for _ = 1, Fx.n(o.count or 8) do
		local a, s = Fx.rand(0, 6.28), Fx.rand(0.35, 1) * (o.size or 1)
		local v = Vector3.new(math.cos(a) * o.r * Fx.rand(0.6, 1.5), Fx.rand(11, 22) * (o.up or 1), math.sin(a) * o.r * Fx.rand(0.6, 1.5))
		local p0 = o.center + Vector3.new(math.cos(a), 0, math.sin(a)) * (o.r * Fx.rand(0.1, 0.5))
		local spin = Fx.rand(4, 11)
		Fx.solid({ color = o.color, material = o.material or Enum.Material.Slate, life = Fx.rand(0.7, 1), delay = o.delay, step = function(k, t)
			local small = k > 0.75 and (1 - k) * 4 or 1
			return CFrame.new(p0 + v * t - Vector3.new(0, 26 * t * t, 0)) * CFrame.Angles(a + t * spin, t * spin, a),
				(o.long and Vector3.new(0.16, 0.16, s * 2.2) or Vector3.new(s, s * 0.8, s)) * math.max(0.05, small), 0
		end })
	end
end

-- Вспышка света на земле вокруг
function Fx.light(pos, color, range, life)
	if lite then
		return
	end
	local holder = Instance.new("Attachment")
	holder.WorldPosition = pos
	holder.Parent = workspace.Terrain
	local l = Instance.new("PointLight")
	l.Color, l.Range, l.Brightness = color, range, 6
	l.Parent = holder
	add({ step = function(k)
		l.Brightness = 6 * (1 - k)
	end, stop = function()
		holder:Destroy()
	end }, 0, life or 0.5)
end

local function emit(pos, props, count)
	local a = Instance.new("Attachment")
	a.WorldPosition = pos
	a.Parent = workspace.Terrain
	local pe = Instance.new("ParticleEmitter")
	pe.Rate = 0
	pe.LightInfluence = 0
	pe.SpreadAngle = Vector2.new(180, 180)
	for k, v in pairs(props) do
		pe[k] = v
	end
	pe.Parent = a
	pe:Emit(count)
	Debris:AddItem(a, 2.5)
end

-- Искры, которые разлетаются и падают
function Fx.sparks(pos, color, count, speed)
	emit(pos, {
		Texture = SPARK_TEX, LightEmission = 1, Color = ColorSequence.new(color:Lerp(WHITE, 0.4), color),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.9), NumberSequenceKeypoint.new(1, 0) }),
		Lifetime = NumberRange.new(0.5, 0.9), Speed = NumberRange.new((speed or 14) * 0.5, speed or 14), Drag = 2,
		Acceleration = Vector3.new(0, -14, 0),
	}, Fx.n(count))
end

-- Клубы дыма
function Fx.smoke(pos, color, count, size, speed)
	emit(pos, {
		Texture = SMOKE_TEX, LightEmission = 0, LightInfluence = 0.6, Color = ColorSequence.new(color),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size * 0.5), NumberSequenceKeypoint.new(1, size) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1) }),
		Lifetime = NumberRange.new(1, 1.6), Speed = NumberRange.new((speed or 5) * 0.4, speed or 5), Drag = 2,
		Rotation = NumberRange.new(0, 360), RotSpeed = NumberRange.new(-50, 50),
	}, Fx.n(count))
end

return Fx
