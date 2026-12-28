-- ModuleScript "StrikeFx" -> StarterPlayerScripts.Client
-- Кисть для зрелищных ударов (просьба ilias, ролик 22.12: светящиеся серпы, купола, ленты, осколки).
-- Здесь только инструменты: серп, клинок света, лента, купол, молния, осколки, вспышка. Что и когда рисовать
-- для каждой способности и удара — в SkillShow.
--
-- Мазок собран из лучей Beam: каждый Beam — кривая Безье, ширина от куска к куску растёт и сходит на нет,
-- поэтому выходит острый серп. Слои: свечение, тело, белая сердцевина. Мазкам текстуры не нужны.
-- Второй ролик 22.12 (опасные зоны): шипы из земли, вихрь, цветок луча, купол с листьями и рассыпание на листья.
-- Картинки для них (Fx.TEX) рисует и загружает tools/textures/make_fx.py; они серые, цвет даёт игра.
-- Третий ролик 22.12 (набор Geo Petra): рисованный серп, который рвётся на полосы (Fx.slash), каменная волна,
-- клыки из земли, удар с разлётом камней, клубы пыли. Камни и клыки — сетки Fx_* (tools/hdcloud/fx_sculpt.py), их
-- раздаёт клиенту WeaponModels.server.lua; пока не доехали, вместо них простые детали.
-- Все мазки считаются от времени, а не от числа кадров: на 7 кадрах в секунду рисунок тот же, что на 60.
-- Лучи и детали берутся из запаса и возвращаются в него. Больше предела сразу не рисуем (LIMIT).
-- Лучей не хватило — эффект ждёт и появляется, как только они освободятся, если ещё не догорает. Последние лучи
-- (RESERVE) берут только главные сигналы, main = true: куда придёт удар, где лужа и край зоны (отчёт dot 384).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local LiteMode = require(script.Parent:WaitForChild("LiteMode"))

local Fx = {}
local WHITE = Color3.new(1, 1, 1)
local SPARK_TEX = "rbxasset://textures/particles/sparkles_main.dds"
local SMOKE_TEX = "rbxasset://textures/particles/smoke_main.dds"
Fx.TEX = {
	leaf = "rbxassetid://79829857206788",
	petal = "rbxassetid://124056650829132",
	flower = "rbxassetid://84331889398952",
	swirl = "rbxassetid://124576936807169",
	glow = "rbxassetid://89446272746723",
	puff = "rbxassetid://99947365246856",
	-- серп по стадиям: целый, рваный, полосы, обрывки (tools/textures/make_slash.py); slash — тело, edge — лезвие
	slash1 = "rbxassetid://113925396430521",
	slash2 = "rbxassetid://86556449135016",
	slash3 = "rbxassetid://140047855536397",
	slash4 = "rbxassetid://138325453967911",
	edge1 = "rbxassetid://94969903028012",
	edge2 = "rbxassetid://109726755835305",
	edge3 = "rbxassetid://133963233728169",
	edge4 = "rbxassetid://98686671168789",
}
-- С какой стороны от хода ленты ложится правый край картинки. Если в игре белое лезвие серпа смотрит
-- внутрь дуги, к герою, а не наружу, поменяйте знак.
Fx.SLASH_SIDE = 1

local folder = Instance.new("Folder")
folder.Name = "StrikeFx"
folder.Parent = workspace

local rng = Random.new()
local lite, limitBeams, reserveBeams, limitParts, limitPuffs
local LATE = 0.6 -- мазок, прождавший дольше этой доли жизни, уже гаснет: не начинаем
local function readGraphics()
	lite = LiteMode.isOn()
	limitBeams = lite and 90 or 280
	reserveBeams = lite and 16 or 32
	limitParts = lite and 40 or 170
	limitPuffs = lite and 70 or 240 -- вспышки искр, дыма и листьев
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

-- Хватит ли лучей на n штук сразу; main — главный сигнал, ему доступен и запас
local function room(n, main)
	return beamsOut + n <= limitBeams - (main and 0 or reserveBeams)
end

local function takeBeam()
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

-- Картинки (Fx.quad) держим в своём запасе: у них другие настройки луча
local freeQuads = {}
local function takeQuad()
	local b = table.remove(freeQuads)
	if not b then
		b = takeBeam()
		b.quad = true
		b.beam.FaceCamera = false
		b.beam.Segments = 1
		b.beam.TextureMode = Enum.TextureMode.Stretch
		b.beam.TextureLength = 1
		b.beam.TextureSpeed = 0
		b.beam.CurveSize0, b.beam.CurveSize1 = 0, 0
		return b
	end
	beamsOut += 1
	return b
end

local function giveBeam(b)
	beamsOut -= 1
	b.beam.Enabled = false
	table.insert(b.quad and freeQuads or freeBeams, b)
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

-- Сетки камней и клыков: у каждого вида свой запас, размер запоминаем, чтобы не ставить его зря каждый кадр
local Shapes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("FxShapes"))
local freeMeshes = {}
local function takeMesh(kind)
	if partsOut >= limitParts then
		return nil
	end
	local free = freeMeshes[kind]
	if not free then
		free = {}
		freeMeshes[kind] = free
	end
	partsOut += 1
	local m = table.remove(free)
	if m then
		return m
	end
	local shape = Shapes[kind]
	local size = Vector3.new(shape.size[1], shape.size[2], shape.size[3])
	local models = ReplicatedStorage:FindFirstChild("WeaponModels")
	local hd = models and models:FindFirstChild(kind)
	local mesh = hd and hd:FindFirstChildWhichIsA("BasePart", true)
	local p
	if mesh then
		p = mesh:Clone()
		size = mesh.Size
	else
		p = Instance.new("Part")
		p.Shape = string.find(kind, "Rock") and Enum.PartType.Block or Enum.PartType.Wedge
	end
	p.Name = kind
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	return { part = p, size = size, center = Vector3.new(shape.center[1], shape.center[2], shape.center[3]), turn = mesh and mesh.CFrame.Rotation or CFrame.identity, kind = kind, real = mesh ~= nil }
end

local function giveMesh(m)
	partsOut -= 1
	m.part.Parent = nil
	m.shown = nil
	if m.real or not ReplicatedStorage:FindFirstChild("WeaponModels") then -- простую деталь после загрузки сеток не храним
		table.insert(freeMeshes[m.kind], m)
	else
		m.part:Destroy()
	end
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
local puffsOut = 0 -- сколько частиц и шлейфов сейчас в воздухе
function Fx.count()
	return beamsOut, partsOut, #live, puffsOut
end

-- Картинки лучей держим в кадре всё время: крошечные, почти прозрачные квадратики рядком у нижнего края экрана.
-- Без этого движок выгружает картинку, которой давно не видно, и первый луч с ней выходит сплошным белым.
-- В запас лучей они не входят.
local WARM_AT, WARM_SIZE, WARM_STEP = 5, 0.08, 0.1 -- студы: расстояние от камеры, сторона квадратика, шаг в ряду
local warmPart
local warmed = {}
function Fx.warm(list)
	if not warmPart then
		warmPart = Instance.new("Part")
		warmPart.Name = "WarmTextures"
		warmPart.Anchored, warmPart.CanCollide, warmPart.CanQuery, warmPart.CanTouch, warmPart.CastShadow = true, false, false, false, false
		warmPart.Transparency = 1
		warmPart.Size = Vector3.new(0.05, 0.05, 0.05)
		warmPart.Parent = folder
	end
	for _, texture in ipairs(list) do
		if not warmed[texture] then
			local a0, a1, beam = Instance.new("Attachment"), Instance.new("Attachment"), Instance.new("Beam")
			a0.Parent, a1.Parent = warmPart, warmPart
			beam.Attachment0, beam.Attachment1 = a0, a1
			beam.FaceCamera, beam.Segments = false, 1
			beam.CurveSize0, beam.CurveSize1 = 0, 0
			beam.TextureMode, beam.TextureLength, beam.TextureSpeed = Enum.TextureMode.Stretch, 1, 0
			beam.Width0, beam.Width1 = WARM_SIZE, WARM_SIZE
			beam.LightInfluence, beam.LightEmission = 0, 0
			beam.Transparency = NumberSequence.new(0.98)
			beam.Texture = texture
			beam.Parent = warmPart
			warmed[texture] = { a0, a1 }
		end
	end
	local count, i = 0, 0
	for _ in pairs(warmed) do
		count += 1
	end
	for _, pair in pairs(warmed) do -- ряд по центру
		local x = (i - (count - 1) / 2) * WARM_STEP
		pair[1].Position, pair[2].Position = Vector3.new(x - WARM_SIZE / 2, 0, 0), Vector3.new(x + WARM_SIZE / 2, 0, 0)
		i += 1
	end
end

local function carryWarm()
	local camera = workspace.CurrentCamera
	if warmPart and camera then
		local low = math.tan(math.rad(camera.FieldOfView / 2)) * WARM_AT * 0.95
		warmPart.CFrame = camera.CFrame * CFrame.new(0, -low, -WARM_AT)
	end
end

if RunService:IsClient() then
	RunService:BindToRenderStep("StrikeFx", Enum.RenderPriority.Last.Value + 1, function()
		carryWarm()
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
--    main — главный сигнал: ему доступен запас лучей,
--    flat — ширина ровная (кольцо), shape(u) — своя ширина вдоль мазка 0..1, dark — тёмная тушь без свечения, alpha — непрозрачность, alive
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
	local set = {}
	local e = { alive = o.alive }
	function e.stop()
		for _, l in ipairs(set) do
			for _, b in ipairs(l) do
				giveBeam(b)
			end
		end
		set = {}
	end
	function e.step(k)
		-- слой берём только целиком, тело раньше сердцевины и свечения: обрывок кольца хуже, чем кольцо без сердцевины
		if #set < #layers and k < (o.hold and 0.85 or LATE) then
			for i = #set + 1, #layers do
				if not room(n, o.main) then
					break
				end
				local l = layers[i]
				set[i] = {}
				for j = 1, n do
					local b = takeBeam()
					b.beam.Color = ColorSequence.new(l[3])
					b.beam.LightEmission = l[4]
					b.beam.ZOffset = l[5]
					b.beam.Brightness = l[4] > 0 and 1.6 or 1
					b.beam.Segments = lite and 6 or 9
					b.beam.Texture = ""
					set[i][j] = b
				end
			end
		end
		if #set == 0 then
			return
		end
		local s1 = o.hold and 1 or out(k / draw)
		local s0 = o.hold and 0 or (k > tail and out((k - tail) / (1 - tail)) * (o.chase or 0.7) or 0)
		local fade = o.hold and math.min(1, k * 12, (1 - k) * 8) or 1 - math.clamp((k - 0.45) / 0.55, 0, 1) ^ 2
		local joints = {}
		for j = 0, n do
			local u = j / n
			local pos, d = o.f(s0 + (s1 - s0) * u, k)
			joints[j] = { pos, d, o.flat and 1 or o.shape and o.shape(u) or o.spear and math.sin(math.pi * u ^ 0.75) ^ 1.7 or math.sin(math.pi * u ^ 0.8) ^ 1.1 }
		end
		local ds = (s1 - s0) / n
		for i, beams in ipairs(set) do
			local l = layers[i]
			for j, b in ipairs(beams) do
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
	local c, n = o.center, o.r1 > 20 and o.hold and (lite and 10 or 16) or lite and 5 or 8 -- большое стоячее кольцо точнее ложится на склоны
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

-- Светящаяся картинка в плоскости: вихрь на земле, цветок, сияние.
-- o: tex, color, life, delay, alive, emission, bright (яркость), wide (во сколько раз поперёк шире, чем вдоль);
-- step(k, t) -> CFrame (ось Y — нормаль картинки), сторона, непрозрачность 0..1
function Fx.quad(o)
	local b = nil
	local e = { alive = o.alive }
	function e.stop()
		if b then
			giveBeam(b)
			b = nil
		end
	end
	function e.step(k, t)
		if not b then
			if not room(1, o.main) then
				return
			end
			b = takeQuad()
			b.beam.Texture = o.tex
			b.beam.Color = ColorSequence.new(o.color)
			b.beam.LightEmission = o.emission or 0.6
			b.beam.Brightness = o.bright or 1.8
			b.beam.ZOffset = o.z or 0
		end
		local cf, size, alpha = o.step(k, t)
		local x, across = cf.RightVector, cf.LookVector
		b.a0.WorldCFrame = CFrame.fromMatrix(cf.Position - x * (size / 2), x, across)
		b.a1.WorldCFrame = CFrame.fromMatrix(cf.Position + x * (size / 2), x, across)
		b.beam.Width0, b.beam.Width1 = size * (o.wide or 1), size * (o.wide or 1)
		b.beam.Transparency = NumberSequence.new(1 - math.clamp(alpha, 0, 1))
		b.beam.Enabled = true
	end
	return add(e, o.delay, o.life or 0.5)
end

-- Лента с картинкой, лицом к камере: разряд, луч. tex — одна картинка или список: из списка кадр меняется каждые every секунд.
-- o: tex, life, delay, every, color, emission, bright, z, main, alive, step(k, t) -> конец a, конец b, ширина, непрозрачность
function Fx.ray(o)
	local b = nil
	local frame, shown = -1, 0
	local list = type(o.tex) == "table" and o.tex or { o.tex }
	local e = { alive = o.alive }
	function e.stop()
		if b then
			b.beam.Texture = ""
			giveBeam(b)
			b = nil
		end
	end
	function e.step(k, t)
		if not b then
			if not room(1, o.main) then
				return
			end
			b = takeBeam()
			b.beam.TextureMode, b.beam.TextureLength, b.beam.TextureSpeed = Enum.TextureMode.Stretch, 1, 0
			b.beam.Color = ColorSequence.new(o.color or WHITE)
			b.beam.LightEmission, b.beam.Brightness = o.emission or 0.6, o.bright or 1.8
			b.beam.ZOffset, b.beam.Segments = o.z or 0, 1
			b.beam.CurveSize0, b.beam.CurveSize1 = 0, 0
		end
		local now = math.floor(t / (o.every or 0.045))
		if now ~= frame then
			frame = now
			shown = #list > 1 and (shown + rng:NextInteger(0, #list - 2)) % #list + 1 or 1 -- тот же кадр подряд не идёт
			b.beam.Texture = list[shown]
		end
		local from, to, width, alpha = o.step(k, t)
		local cf = frameOf(from, to - from)
		b.a0.WorldCFrame, b.a1.WorldCFrame = cf, cf + (to - from)
		b.beam.Width0, b.beam.Width1 = width, width
		b.beam.Transparency = NumberSequence.new(1 - math.clamp(alpha, 0, 1))
		b.beam.Enabled = true
	end
	return add(e, o.delay, o.life or 0.2)
end

-- Объёмная картинка лицом к камере с кадрами на листе grid × grid (листы 1024): шар плазмы, щит, чёрная дыра.
-- Частица за героем не едет, а BillboardGui стоит ровно в точке каждый кадр. Место берёт из предела лучей.
-- o: tex, grid, fps (0 — кадр один и тот же), frame (с какого), life, delay, bright, z, main, alive, step(k, t) -> точка, размер, непрозрачность, поворот в градусах
local SHEET = 1024
local freeCards = {}
function Fx.card(o)
	local c = nil
	local grid = o.grid or 4
	local cell, first, shown = SHEET / grid, o.frame or 0, -1
	local e = { alive = o.alive }
	function e.stop()
		if c then
			beamsOut -= 1
			c.gui.Enabled = false
			table.insert(freeCards, c)
			c = nil
		end
	end
	function e.step(k, t)
		if not c then
			if not room(1, o.main) then
				return
			end
			beamsOut += 1
			c = table.remove(freeCards)
			if not c then
				local at, gui, image = Instance.new("Attachment"), Instance.new("BillboardGui"), Instance.new("ImageLabel")
				at.Parent = workspace.Terrain
				gui.Name, gui.Adornee = "FxCard", at
				gui.AlwaysOnTop, gui.LightInfluence, gui.ResetOnSpawn, gui.ClipsDescendants, gui.Active = false, 0, false, false, false
				image.BackgroundTransparency, image.BorderSizePixel, image.Size = 1, 0, UDim2.fromScale(1, 1)
				image.Parent, gui.Parent = gui, folder
				c = { at = at, gui = gui, image = image }
			end
			c.image.Image, c.image.ImageRectSize = o.tex, Vector2.new(cell, cell)
			c.gui.Brightness = o.bright or 1.6
			c.gui.StudsOffset = Vector3.new(0, 0, o.z or 0)
			shown = -1
		end
		local n = (first + math.floor(t * (o.fps or 16))) % (grid * grid)
		if n ~= shown then
			shown = n
			c.image.ImageRectOffset = Vector2.new(n % grid * cell, math.floor(n / grid) * cell)
		end
		local pos, size, alpha, turn = o.step(k, t)
		c.at.WorldPosition = pos
		c.gui.Size = UDim2.fromScale(size, size)
		c.image.ImageTransparency = 1 - math.clamp(alpha, 0, 1)
		c.image.Rotation = turn or 0
		c.gui.Enabled = true
	end
	return add(e, o.delay, o.life or 0.5)
end

-- Граница круга по рельефу: полоса картинок вдоль края. o: center, r, tex, width, life, delay, alive, main, emission, bright, alpha(k, t)
function Fx.edge(o)
	local list = nil
	local e = { alive = o.alive }
	function e.stop()
		for _, b in ipairs(list or {}) do
			giveBeam(b)
		end
		list = nil
	end
	function e.step(k, t)
		if not list then
			local n = math.clamp(math.floor(o.r * (lite and 1.3 or 2.2)), 8, lite and 12 or 22)
			if k > 0.5 or not room(n, o.main) then
				return
			end
			list = {}
			local function at(i)
				local a = i / n * 2 * math.pi
				return Fx.ground(o.center + Vector3.new(math.cos(a) * o.r, 0, math.sin(a) * o.r)) + Vector3.new(0, o.y or 0.55, 0)
			end
			for i = 1, n do
				local b = takeQuad()
				list[i] = b
				local p, q = at(i - 1), at(i)
				local x = (q - p).Unit
				local y = x:Cross(Vector3.yAxis).Unit -- поперёк полосы, лежит в земле
				b.a0.WorldCFrame = CFrame.fromMatrix(p - x * 0.05, x, y)
				b.a1.WorldCFrame = CFrame.fromMatrix(q + x * 0.05, x, y)
				b.beam.Texture, b.beam.Color = o.tex, ColorSequence.new(WHITE)
				b.beam.LightEmission, b.beam.Brightness, b.beam.ZOffset = o.emission or 0.4, o.bright or 1.6, 0.1
				b.beam.Width0, b.beam.Width1 = o.width, o.width
				b.beam.Enabled = true
			end
		end
		for i, b in ipairs(list) do -- жар бежит по кругу
			b.beam.Transparency = NumberSequence.new(1 - math.clamp(o.alpha(k, t) * (0.8 + 0.2 * math.sin(t * 9 - i * 1.7)), 0, 1))
		end
	end
	return add(e, o.delay, o.life or 0.5)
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
	local r0 = o.r or 0.3
	local r1 = o.r1 or r0 -- без r1 шар не растёт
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
-- bright — сила в первый миг, дальше гаснет
function Fx.light(pos, color, range, life, bright)
	bright = bright or 6
	if lite then
		return
	end
	local holder = Instance.new("Attachment")
	holder.WorldPosition = pos
	holder.Parent = workspace.Terrain
	local l = Instance.new("PointLight")
	l.Color, l.Range, l.Brightness = color, range, bright
	l.Parent = holder
	add({ step = function(k)
		l.Brightness = bright * (1 - k)
	end, stop = function()
		holder:Destroy()
	end }, 0, life or 0.5)
end

local function nothing() end
-- pos — точка или рамка (частицы летят вдоль её оси Y); life — сколько живёт самая долгая частица
local function emit(pos, props, count, life)
	if puffsOut >= limitPuffs then
		return
	end
	puffsOut += 1
	local a = Instance.new("Attachment")
	a.Parent = workspace.Terrain
	if typeof(pos) == "CFrame" then
		a.WorldCFrame = pos
	else
		a.WorldPosition = pos
	end
	local pe = Instance.new("ParticleEmitter")
	pe.Rate = 0
	pe.LightInfluence = 0
	pe.SpreadAngle = Vector2.new(180, 180)
	for k, v in pairs(props) do
		pe[k] = v
	end
	pe.Parent = a
	pe:Emit(count)
	add({ step = nothing, stop = function()
		puffsOut -= 1
		a:Destroy()
	end }, 0, life and life + 0.1 or 1.8) -- без life дольше 1,6 с не живёт ни одна искра
end
Fx.emit = emit

-- Шлейф: источник частиц едет за at(t) и сыплет every раз в секунду, потом последние частицы догорают.
-- o: at(t) -> точка, props, every, life, tail (сколько живёт частица), delay, alive
function Fx.stream(o)
	local a, pe = nil, nil
	local done, last = 0, nil
	local e = {}
	local tail = o.tail or 1
	function e.stop()
		if a then
			puffsOut -= 1
			a:Destroy()
			a = nil
		end
	end
	function e.step(_, t)
		if not a then
			if done < 0 or puffsOut >= limitPuffs then
				done = -1 -- места не нашлось: с середины шлейф не начинаем
				return
			end
			puffsOut += 1
			a = Instance.new("Attachment")
			a.Parent = workspace.Terrain
			pe = Instance.new("ParticleEmitter")
			pe.Rate = 0
			pe.LightInfluence = 0
			pe.SpreadAngle = Vector2.new(180, 180)
			for k, v in pairs(o.props) do
				pe[k] = v
			end
			pe.Parent = a
		end
		if t > o.life or (o.alive and not o.alive()) then
			return
		end
		local pos = o.at(t)
		-- на низкой частоте кадров клубы ложатся вдоль всего пройденного пути, а не кучками
		local want = math.floor(t * Fx.n(o.every or 30))
		local n = math.min(want - done, 6)
		for i = 1, n do
			a.WorldPosition = last and last:Lerp(pos, i / n) or pos
			pe:Emit(1)
		end
		done, last = want, pos
	end
	return add(e, o.delay, o.life + tail)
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

------------------------------------------------------------------
-- Третий ролик 22.12: рисованный серп, камни, клыки, пыль
------------------------------------------------------------------
local STONE = { Color3.fromRGB(226, 216, 208), Color3.fromRGB(196, 182, 174), Color3.fromRGB(158, 146, 142), Color3.fromRGB(232, 190, 160) }
local DUST = Color3.fromRGB(212, 178, 156)
Fx.STONE, Fx.DUST = STONE, DUST
local ROCKS = { "Fx_Rock1", "Fx_Rock2", "Fx_Rock3" }

-- Доехали ли сетки камней и клыков
function Fx.hasMeshes()
	local models = ReplicatedStorage:FindFirstChild("WeaponModels")
	return models ~= nil and models:FindFirstChild("Fx_Fang") ~= nil
end

-- Клубы пыли: мягкие комки, которые вспухают и тают
function Fx.puffs(o)
	local size, speed = o.size or 1.6, o.speed or 3
	emit(o.at, {
		Texture = Fx.TEX.puff, LightEmission = 0.05, LightInfluence = 0.6, Color = ColorSequence.new(o.color or DUST),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size * 0.45), NumberSequenceKeypoint.new(0.35, size), NumberSequenceKeypoint.new(1, size * 1.25) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1 - (o.alpha or 0.55)), NumberSequenceKeypoint.new(0.4, 1 - (o.alpha or 0.55) * 0.8), NumberSequenceKeypoint.new(1, 1) }),
		Lifetime = NumberRange.new((o.life or 0.9) * 0.6, o.life or 0.9), Speed = NumberRange.new(speed * 0.3, speed), Drag = 3,
		Acceleration = Vector3.new(0, o.rise or 1.5, 0), Rotation = NumberRange.new(0, 360), RotSpeed = NumberRange.new(-40, 40),
	}, Fx.n(o.count or 4))
end

-- Сетка из запаса. o: kind, color, material, life, delay, alive, step(k, t) -> CFrame основания, масштаб, прозрачность
function Fx.mesh(o)
	local m = nil
	local e = { alive = o.alive }
	function e.stop()
		if m then
			giveMesh(m)
			m = nil
		end
	end
	function e.step(k, t)
		if not m then
			m = takeMesh(o.kind)
			if not m then
				return
			end
			m.part.Material = o.material or Enum.Material.SmoothPlastic
			m.part.Color = o.color
		end
		local cf, scale, transparency = o.step(k, t)
		local p = m.part
		scale = math.max(0.03, scale)
		if not m.shown or math.abs(scale - m.shown) > 0.02 * m.shown then
			m.shown = scale
			p.Size = m.size * scale
		end
		p.CFrame = cf * CFrame.new(m.center * scale) * m.turn
		p.Transparency = transparency or 0
		if p.Parent ~= folder then
			p.Parent = folder
		end
	end
	return add(e, o.delay, o.life or 0.8)
end

local function anyRock()
	return ROCKS[rng:NextInteger(1, 3)]
end
local function spun()
	return CFrame.Angles(Fx.rand(0, 6.28), Fx.rand(0, 6.28), Fx.rand(0, 6.28))
end

-- Камни разлетаются, падают, катятся по земле и усыхают.
-- o: center, count, size, speed, up, dir (в какую сторону летят, без неё во все), colors, material, life, delay, kind
function Fx.chunks(o)
	local colors = o.colors or STONE
	local floor = o.floor or Fx.ground(o.center).Y
	for i = 1, Fx.n(o.count or 8) do
		local a, speed = Fx.rand(0, 6.28), (o.speed or 14) * Fx.rand(0.35, 1)
		local v = Vector3.new(math.cos(a), 0, math.sin(a)) * speed * (o.dir and 0.45 or 1) + (o.dir and o.dir * speed or Vector3.zero)
		local vy, size = (o.up or 16) * Fx.rand(0.5, 1.1), (o.size or 0.8) * Fx.rand(0.35, 1)
		local p0 = o.center + Vector3.new(math.cos(a), 0, math.sin(a)) * ((o.r or 0.6) * Fx.rand(0.2, 1))
		local rot, wx, wz = spun(), Fx.rand(-9, 9), Fx.rand(-9, 9)
		local h = math.max(0, p0.Y - floor)
		local land = (vy + math.sqrt(vy * vy + 2 * 46 * h)) / 46 -- когда коснётся земли
		local life = land + Fx.rand(0.35, 0.75) * (o.rest or 1)
		Fx.mesh({ kind = o.kind or anyRock(), color = colors[i % #colors + 1], material = o.material, life = life, delay = (o.delay or 0) + Fx.rand(0, 0.03), step = function(k, t)
			local air = math.min(t, land)
			local roll = 1 - math.exp(-(t - air) * 5) -- после касания катится и встаёт
			local pos = p0 + v * (air + roll * 0.16)
			local y = t < land and p0.Y + vy * t - 23 * t * t or floor
			local spin = air + roll * 0.2
			return CFrame.new(pos.X, y + size * 0.3, pos.Z) * CFrame.Angles(wx * spin, 0, wz * spin) * rot, size * math.min(1, t * 14, (1 - k) * 4), 0
		end })
	end
end

-- Каменная волна: гряда глыб встаёт из земли, едет вперёд и осыпается. За ней пыль и мелочь.
-- o: cf (откуда и куда, взгляд по земле), length, width, h, time, colors, dust, delay, ground
function Fx.wave(o)
	local ground, colors = o.ground or Fx.ground, o.colors or STONE
	local width, h, time, delay = o.width or 6, o.h or 2.6, o.time or 0.55, o.delay or 0
	local fall = 0.35
	local n = Fx.n(o.count or 26)
	-- высоту земли щупаем один раз сеткой 3 × 5 точек: лучи на каждый камень каждый кадр дороги
	local grid = nil
	local function at(side, dist)
		if not grid then
			grid = {}
			for i = 0, 2 do
				grid[i] = {}
				for j = 0, 4 do
					grid[i][j] = ground(o.cf * Vector3.new((i - 1) * width / 2, 0, -o.length * j / 4)).Y
				end
			end
		end
		local x, z = math.clamp(side / width * 2 + 1, 0, 2), math.clamp(dist / o.length * 4, 0, 4)
		local i, j = math.min(1, math.floor(x)), math.min(3, math.floor(z))
		local low = grid[i][j] + (grid[i][j + 1] - grid[i][j]) * (z - j)
		local high = grid[i + 1][j] + (grid[i + 1][j + 1] - grid[i + 1][j]) * (z - j)
		local p = o.cf * Vector3.new(side, 0, -dist)
		return Vector3.new(p.X, low + (high - low) * (x - i), p.Z)
	end
	for i = 1, n do
		-- гряда выгнута вперёд, в середине выше; глыбы лежат в два-три слоя
		local u = (i - 0.5) / n * 2 - 1
		local layer = i % 3
		local side, back = u * width / 2, u * u * width * 0.22 + layer * 0.5 + Fx.rand(-0.2, 0.2)
		local tall = h * (1 - 0.55 * u * u)
		local size = tall * Fx.rand(0.42, 0.62) * (layer == 2 and 0.75 or 1)
		local lift = ({ 0.22, 0.6, 0.88 })[layer + 1] * tall
		local rot, wx, late = spun(), Fx.rand(2, 5), Fx.rand(0, 0.05) + math.abs(u) * 0.04
		Fx.mesh({ kind = anyRock(), color = colors[(layer + i) % #colors + 1], material = o.material, life = time + fall, delay = delay + late, step = function(_, t)
			local go = math.min(1, t / time)
			local rise = math.min(1, t / 0.13)
			rise = rise + 0.3 * math.sin(rise * math.pi)
			local down = math.clamp((t - time) / fall, 0, 1)
			local p = at(side * (0.55 + 0.45 * go), o.length * (go * (1.35 - 0.35 * go)) - back)
			local bob = 0.12 * tall * math.sin(t * 26 + i * 2)
			return CFrame.new(p.X, p.Y - size * 0.4 + (lift + size * 0.3 + bob) * rise * (1 - down * down), p.Z) * CFrame.Angles(-wx * t, 0, 0) * rot, size * (1 - 0.8 * down * down), 0
		end })
	end
	for i = 0, 3 do
		Fx.after(delay + time * i / 3.5, function()
			local p = at(0, o.length * i / 3.2)
			for s = -1, 1, 2 do
				Fx.puffs({ at = at(s * width * 0.3, o.length * i / 3.2) + Vector3.new(0, 0.7, 0), color = o.dust, count = 4, size = h * 1.25, speed = 5, alpha = 0.8, life = 1.1 })
			end
			Fx.chunks({ center = p, floor = p.Y, r = width * 0.45, count = 4, size = 0.5, speed = 7, up = 13, colors = colors, material = o.material })
		end)
	end
end

-- Удар о землю: камни взлетают и расходятся кольцом, посередине клуб пыли
-- o: center, r, colors, dust, delay, ground, size, material
function Fx.boom(o)
	local ground, colors = o.ground or Fx.ground, o.colors or STONE
	local r, delay = o.r or 5, o.delay or 0
	local n = Fx.n(o.count or 18)
	local turn = Fx.rand(0, 6.28)
	for i = 1, n do
		local a = turn + i / n * 6.283 + Fx.rand(-0.12, 0.12)
		local size, rot, far = (o.size or r * 0.3) * Fx.rand(0.6, 1.15), spun(), r * Fx.rand(0.82, 1.02)
		local dir, rim = Vector3.new(math.cos(a), 0, math.sin(a)), nil
		Fx.mesh({ kind = anyRock(), color = colors[i % #colors + 1], material = o.material, life = Fx.rand(0.8, 1.05), delay = delay, step = function(k, t)
			local go = Fx.out(t / 0.32)
			rim = rim or ground(o.center + dir * far).Y -- земля у края: один луч на камень, дальше прямая
			local p = o.center + dir * (far * (0.25 + 0.75 * go))
			p = Vector3.new(p.X, o.center.Y + (rim - o.center.Y) * (0.25 + 0.75 * go), p.Z)
			local hop = math.sin(math.min(1, t / 0.3) * math.pi) * r * 0.16
			return CFrame.new(p.X, p.Y + size * 0.22 + hop, p.Z) * CFrame.Angles(-math.sin(a) * go * 3, 0, math.cos(a) * -go * 3) * rot, size * math.min(1, t * 12 + 0.3, (1 - k) * 3.5), 0
		end })
	end
	Fx.after(delay, function()
		Fx.chunks({ center = o.center + Vector3.new(0, 0.6, 0), floor = o.center.Y, r = r * 0.35, count = o.chips or 10, size = r * 0.19, speed = r * 1.5, up = 13 + r * 1.3, colors = colors, material = o.material })
		Fx.puffs({ at = o.center + Vector3.new(0, 0.9, 0), color = o.dust, count = 9, size = r * 1.05, speed = r * 1.3, life = 1.25, alpha = 0.85 })
		for i = 1, 5 do
			local a = turn + i * 1.257
			Fx.puffs({ at = o.center + Vector3.new(math.cos(a) * r * 0.6, 0.6, math.sin(a) * r * 0.6), color = o.dust, count = 3, size = r * 0.65, speed = 5, alpha = 0.75 })
		end
	end)
end

-- Клык из земли: у основания раздвигает камни, встаёт с перелётом; close — на какой секунде смыкается к dir.
-- o: at, dir (куда загнут), lean (наклон назад до смыкания), shut (наклон вперёд после), h, color, colors, life, delay, kind
function Fx.fang(o)
	local dir = o.dir or Vector3.zAxis
	local h, life, close = o.h or 4, o.life or 0.9, o.close
	local base = CFrame.lookAt(o.at, o.at + dir)
	local lean, shut = math.rad(o.lean or 10), math.rad(o.shut or 22)
	local twist = CFrame.Angles(0, Fx.rand(-0.25, 0.25), 0)
	Fx.mesh({ kind = o.kind or "Fx_Fang", color = o.color or STONE[2], material = o.material, life = life, delay = o.delay, alive = o.alive, step = function(k, t)
		local g = math.min(1, t / 0.14)
		local up = g + 0.24 * math.sin(g * math.pi)
		local c = close and math.clamp((t - close) / 0.09, 0, 1) or 0
		local down = k > 0.86 and (k - 0.86) / 0.14 or 0
		local angle = lean * (1 - c * c) - shut * c * c
		return base * CFrame.new(0, -h * (0.95 * (1 - up) + 0.08 + 0.6 * down), 0) * CFrame.Angles(angle, 0, 0) * twist, h * (1 - 0.2 * down), 0
	end })
	if o.crumble ~= false then
		Fx.chunks({ center = o.at, floor = o.at.Y, r = h * 0.2, count = lite and 1 or 2, size = h * 0.17, speed = 5, up = 9, colors = o.colors, material = o.material, delay = o.delay, rest = 1.4 })
	end
end

-- Камни поднимаются с земли и висят вокруг великана, пока он замахивается. o: at() -> точка, r, h, life, colors, alive
function Fx.lift(o)
	local colors = o.colors or STONE
	for i = 1, Fx.n(o.count or 9) do
		local a, r = i * 2.4, o.r * Fx.rand(0.7, 1.15)
		local size, rot, h = o.r * Fx.rand(0.1, 0.24), spun(), o.h * Fx.rand(0.35, 1)
		Fx.mesh({ kind = anyRock(), color = colors[i % #colors + 1], life = o.life, delay = i * 0.02, alive = o.alive, step = function(_, t)
			local g = Fx.out(t / (o.life * 0.75))
			local turn = a + t * 1.4
			local c = o.at()
			return CFrame.new(c.X + math.cos(turn) * r, c.Y + h * g + 0.15 * math.sin(t * 9 + i), c.Z + math.sin(turn) * r) * CFrame.Angles(t * 2, t, 0) * rot, size * math.min(1, t * 6), 0
		end })
	end
end

-- Валун: глыбы слетаются в ком над from(), висят, потом ком летит в to() и бьёт в землю в конце life.
-- o: from() -> точка, to() -> точка, r, life, fly (сколько летит), colors, dust, alive
function Fx.boulder(o)
	local colors, r = o.colors or STONE, o.r or 1.6
	local fly = o.fly or 0.38
	local hold = o.life - fly
	local start = nil
	local function center(t)
		if t < hold then
			return o.from()
		end
		start = start or o.from()
		local k, b = (t - hold) / fly, o.to()
		local p = start:Lerp(b, k)
		return p + Vector3.new(0, 4 * k * (1 - k) * 4, 0)
	end
	local n = Fx.n(22)
	for i = 1, n do
		-- точки шара по золотому углу
		local y = 1 - (i - 0.5) / n * 2
		local ring, a = math.sqrt(1 - y * y), i * 2.4
		local dir = Vector3.new(math.cos(a) * ring, y, math.sin(a) * ring)
		local rot, size, late = spun(), r * Fx.rand(0.75, 0.95), (i % 7) * 0.035
		local far = Vector3.new(dir.X * r * 4, -o.high, dir.Z * r * 4)
		Fx.mesh({ kind = anyRock(), color = colors[i % #colors + 1], life = o.life, alive = o.alive, step = function(_, t)
			local g = math.clamp((t - late) / (hold * 0.6), 0, 1)
			g = g * g * (3 - 2 * g)
			local spin = CFrame.Angles(t * 3, t * 1.7, 0)
			local c = center(t)
			return CFrame.new(c + far * (1 - g) + spin * (dir * r * 0.62) * g) * spin * rot, size * (0.35 + 0.65 * g), 0
		end })
	end
	for i = 0, 3 do
		Fx.after(hold + fly * i / 4, function()
			if not o.alive or o.alive() then
				local p = center(hold + fly * i / 4)
				Fx.puffs({ at = p, color = o.dust, count = 3, size = r * 1.1, speed = 2 })
				Fx.chunks({ center = p, floor = p.Y - o.high, count = 2, size = r * 0.3, speed = 4, up = 2, colors = colors })
			end
		end)
	end
end

-- Пасть: клыки кольцом встают вокруг точки и смыкаются над ней, потом рассыпаются камнями
-- o: center, r, h, count, colors, dust, close, life, delay, ground, material
function Fx.maw(o)
	local ground, colors = o.ground or Fx.ground, o.colors or STONE
	local r, delay = o.r or 5, o.delay or 0
	local close, life = o.close or 0.32, o.life or 1.1
	local n = math.max(5, Fx.n(o.count or 9))
	local turn = Fx.rand(0, 6.28)
	for i = 1, n do
		local a = turn + i / n * 6.283
		local out = Vector3.new(math.cos(a), 0, math.sin(a))
		local at = ground(o.center + out * r)
		Fx.fang({ at = at, dir = -out, lean = 16, shut = 20, h = (o.h or r * 1.05) * Fx.rand(0.88, 1.12), color = colors[i % 2 + 1], colors = colors, material = o.material, close = close, life = life, delay = delay + (i % 3) * 0.025 })
		if i % 2 == 0 then
			Fx.after(delay, function()
				Fx.puffs({ at = at + Vector3.new(0, 0.5, 0), color = o.dust, count = 2, size = r * 0.5, speed = 3 })
			end)
		end
	end
	Fx.after(delay + close + 0.07, function()
		Fx.ball({ center = o.center + Vector3.new(0, (o.h or r) * 0.8, 0), r = 0.4, r1 = r * 0.5, color = o.flash or WHITE, life = 0.18, alpha = 0.5 })
	end)
	Fx.after(delay + life * 0.88, function()
		Fx.chunks({ center = o.center + Vector3.new(0, r * 0.45, 0), floor = o.center.Y, r = r * 0.7, count = 18, size = r * 0.26, speed = 7, up = 7, colors = colors, material = o.material })
		Fx.puffs({ at = o.center + Vector3.new(0, r * 0.35, 0), color = o.dust, count = 9, size = r * 0.95, speed = 6, alpha = 0.8 })
	end)
end

-- Рисованный серп: вырастает за grow секунд, держится и истончается, рвётся на полосы и пропадает.
-- Лента одна на всю дугу, поэтому картинка ложится без стыков; дуга не больше 170 градусов.
-- o: как у Fx.arc (cf, r, r1, y, from, to, tilt, pitch) или a и b (прямой разрез); width, color, core, dust, colors
--    (цвета крошки, false — без неё), life, delay, grow; tex — четыре свои готовые картинки по стадиям (тогда слой один),
--    bright — яркость, emission
function Fx.slash(o)
	local life, grow = o.life or 0.46, o.grow or 0.1
	local path
	local layers = o.tex and 1 or 2
	if o.a then
		local d = o.b - o.a
		path = function(s)
			return o.a + d * s, d, o.bow or Vector3.yAxis
		end
	else
		local from, span = math.rad(o.from), math.rad(math.clamp(o.to - o.from, -170, 170))
		local cf = o.cf * CFrame.new(0, o.y or 0, 0) * CFrame.Angles(math.rad(o.pitch or 0), 0, math.rad(o.tilt or 0))
		local r0, r1 = o.r, o.r1 or o.r
		path = function(s, k)
			local a, r = from + span * s, r0 + (r1 - r0) * out(k * 1.4)
			local away = cf:VectorToWorldSpace(Vector3.new(-math.sin(a), 0, -math.cos(a)))
			return cf.Position + away * r, cf:VectorToWorldSpace(Vector3.new(-math.cos(a), 0, math.sin(a))) * (r * span), away
		end
	end
	local set = {}
	local e = {}
	function e.stop()
		for _, b in ipairs(set) do
			b.beam.Texture = ""
			b.beam.TextureLength = 1
			giveBeam(b)
		end
		set = {}
	end
	function e.step(k, t)
		if #set < layers and k < 0.56 then -- дальше серп уже рвётся
			for i = #set + 1, layers do
				if not room(1, o.main) then
					break
				end
				local b = takeBeam()
				b.beam.Color = ColorSequence.new(i == 1 and o.color or o.core or WHITE)
				b.beam.LightEmission = o.emission or i == 1 and 0.05 or 0.3
				b.beam.Brightness = o.bright or i == 1 and 1.3 or 1.7
				b.beam.ZOffset = (i - 1) * 0.08
				b.beam.Segments = lite and 12 or 24
				b.beam.TextureMode = Enum.TextureMode.Stretch
				b.beam.TextureLength = 1
				b.beam.TextureSpeed = 0
				set[i] = b
			end
		end
		if #set == 0 then
			return
		end
		local s1 = out(t / grow)
		s1 = math.max(0.12, s1)
		local p, dp = path(0, k)
		local q, dq = path(s1, k)
		local mid, dm, away = path(s1 / 2, k)
		-- правый край картинки должен смотреть наружу дуги, откуда бы ни глядела камера
		local camera = workspace.CurrentCamera
		local toCam = camera and camera.CFrame.Position - mid or Vector3.yAxis
		local flip = dm:Cross(toCam):Dot(away) * Fx.SLASH_SIDE < 0
		-- точная кривая Безье для дуги: рычаг 4/3·tan(угол/4)·радиус, для прямой — треть длины
		local lever = s1 / 3
		if not o.a then
			local ang = math.abs(math.rad(math.clamp(o.to - o.from, -170, 170))) * s1
			lever = ang > 0.01 and 4 / 3 * math.tan(ang / 4) / ang * s1 or s1 / 3
		end
		local stage = k < 0.56 and 1 or k < 0.7 and 2 or k < 0.85 and 3 or 4
		local width = o.width * (o.tex and 1 + 0.06 * k or 1.12 - 0.5 * k)
		for i, b in ipairs(set) do
			if flip then
				b.a0.WorldCFrame, b.a1.WorldCFrame = frameOf(q, -dq), frameOf(p, -dp)
				b.beam.CurveSize0, b.beam.CurveSize1 = dq.Magnitude * lever, dp.Magnitude * lever
			else
				b.a0.WorldCFrame, b.a1.WorldCFrame = frameOf(p, dp), frameOf(q, dq)
				b.beam.CurveSize0, b.beam.CurveSize1 = dp.Magnitude * lever, dq.Magnitude * lever
			end
			if b.stage ~= stage or b.beam.Texture == "" then
				b.stage = stage
				b.beam.Texture = o.tex and o.tex[stage] or Fx.TEX[(i == 1 and "slash" or "edge") .. stage]
			end
			b.beam.Width0, b.beam.Width1 = width, width
			b.beam.Transparency = NumberSequence.new(k > 0.85 and 0.35 or 0)
			b.beam.Enabled = true
		end
	end
	-- пыль и крошка срываются с внешнего края вслед за клинком
	local spots = o.spots == 0 and 0 or Fx.n(o.spots or 7)
	for i = 1, spots do
		local s = (i - 0.5) / spots
		Fx.after((o.delay or 0) + grow * s * 0.8, function()
			local p, d, away = path(s, 0.6)
			local at = p + away * (o.width * 0.35)
			if o.dust then
				Fx.puffs({ at = at, color = o.dust, count = 2, size = o.width * 0.8, speed = 2.6, life = 0.85, alpha = 0.7 })
			end
			if o.colors ~= false and i % 2 == 0 then
				Fx.chunks({ center = at, r = 0.3, count = 2, size = o.chip or 0.3, speed = 6, up = 6, dir = d.Unit * 0.8, colors = o.colors, material = o.material, rest = 0.5 })
			end
		end)
	end
	return add(e, o.delay, life)
end

------------------------------------------------------------------
-- Листья и четыре приёма из ролика про зоны. У палитры есть leaf (картинка) и leaves (цвета листьев).
------------------------------------------------------------------
-- Рассыпание: листья вылетают, кувыркаются и медленно падают. spread — разброс точек вылета
function Fx.leaves(o)
	local pal = o.pal
	local colors = pal.leaves
	local count = Fx.n(o.count)
	local points = o.points or math.min(#colors * (lite and 1 or 2), count)
	local first = rng:NextInteger(1, #colors)
	for i = 1, points do
		local a, d = Fx.rand(0, 6.28), math.sqrt(Fx.rand(0, 1)) * (o.spread or 0)
		local size, speed = o.size or 0.75, o.speed or 9
		emit(o.center + Vector3.new(math.cos(a) * d, Fx.rand(0, o.high or 0), math.sin(a) * d), {
			Texture = Fx.TEX[pal.leaf], LightEmission = 0.35, Color = ColorSequence.new(colors[(first + i) % #colors + 1]),
			Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size), NumberSequenceKeypoint.new(0.7, size * 0.8), NumberSequenceKeypoint.new(1, 0) }),
			-- сплющивается и распрямляется: лист кувыркается
			Squash = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.25, 1.2), NumberSequenceKeypoint.new(0.5, 0), NumberSequenceKeypoint.new(0.75, 1.2), NumberSequenceKeypoint.new(1, 0) }),
			Lifetime = NumberRange.new(0.8, 1.6), Speed = NumberRange.new(speed * 0.4, speed), Drag = 2.5,
			Acceleration = Vector3.new(0, o.rise or -5, 0), Rotation = NumberRange.new(0, 360), RotSpeed = NumberRange.new(-220, 220),
		}, math.max(1, math.floor(count / points + 0.5)))
	end
end

-- Шип-кристалл из земли: выскочил с перелётом, стоит, потом тает и рассыпается листьями.
-- o: at (точка на земле), h, w, dir (куда наклонён), lean (градусы), color, core, pal, life, delay
function Fx.spike(o)
	local dir = o.dir or Vector3.zAxis
	if Fx.hasMeshes() then -- гранёный клык вместо клиньев; загнут туда же, куда клонился шип
		Fx.fang({ at = o.at, dir = dir, lean = -(o.lean or 20) * 0.45, h = (o.h or 4) * 1.05, color = o.color, colors = o.chips, material = o.material == Enum.Material.Neon and Enum.Material.SmoothPlastic or o.material,
			life = o.life or 0.9, delay = o.delay, alive = o.alive, crumble = o.chips ~= nil and o.crumble ~= false })
		if o.pal and o.crumble ~= false then
			Fx.after((o.delay or 0) + (o.life or 0.9) * 0.75, function()
				if not o.alive or o.alive() then
					Fx.leaves({ center = o.at + Vector3.new(0, (o.h or 4) * 0.5, 0), pal = o.pal, count = 3, points = 1, spread = o.w or 1.2, high = 1, speed = 6, rise = -2 })
				end
			end)
		end
		return
	end
	local h, w, life = o.h or 4, o.w or 1.2, o.life or 0.9
	local base = CFrame.lookAt(o.at, o.at + dir) * CFrame.Angles(math.rad(-(o.lean or 20)), Fx.rand(-0.5, 0.5), 0)
	local function height(k, t)
		local g = math.min(1, t / 0.13)
		return h * (g + 0.22 * math.sin(g * math.pi)) * (k > 0.72 and 1 - (k - 0.72) / 0.28 * 0.45 or 1)
	end
	for side = -1, 1, 2 do
		-- два клина спина к спине: остриё наверху
		local half = CFrame.Angles(0, side > 0 and math.pi or 0, 0)
		Fx.solid({ shape = Enum.PartType.Wedge, material = o.material, color = side > 0 and o.color or o.color:Lerp(o.core, 0.25), life = life, delay = o.delay, alive = o.alive, step = function(k, t)
			local y = math.max(0.05, height(k, t))
			return base * CFrame.new(0, y / 2 - 0.3, side * w / 4) * half, Vector3.new(w * 0.55, y, w / 2), k > 0.72 and (k - 0.72) / 0.28 or 0
		end })
	end
	if not lite then -- горящая грань
		local tip = base * Vector3.new(0, h * 1.05, 0)
		Fx.stroke({ f = function(s)
			return o.at:Lerp(tip, s), tip - o.at
		end, n = 2, spear = true, width = w * 0.42, color = o.core, core = false, thin = true, life = life * 0.85, delay = (o.delay or 0) + 0.05, draw = 0.15, tail = 0.8 })
	end
	if o.pal and o.crumble ~= false then
		Fx.after((o.delay or 0) + life * 0.75, function()
			if not o.alive or o.alive() then
				Fx.leaves({ center = o.at + Vector3.new(0, h * 0.5, 0), pal = o.pal, count = 5, points = 1, spread = w, high = h * 0.3, speed = 6, rise = -2 })
			end
		end)
	end
end

-- Венец шипов: наклонены от середины наружу, к краю ниже. skip(точка) -> true: здесь не ставить
function Fx.crown(o)
	local count = Fx.n(o.count or 10)
	local turn = Fx.rand(0, 6.28)
	for i = 1, count do
		local a = turn + i * 2.4 -- золотой угол: ровно ложатся без рядов
		local k = math.sqrt((i - 0.5) / count)
		local r = (o.inner or 0) + (o.r - (o.inner or 0)) * k
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		local at = o.ground(o.center + dir * r)
		if at and not (o.skip and o.skip(at)) then
			Fx.spike({ at = at, dir = dir, lean = 12 + 26 * k, h = (o.h or 5) * (1.1 - 0.5 * k) * Fx.rand(0.8, 1.15), w = (o.w or 1.5) * Fx.rand(0.8, 1.2),
				color = o.colors[i % #o.colors + 1], core = o.pal.accent, pal = o.pal, chips = o.chips, crumble = i % 2 == 1, life = (o.life or 0.9) * Fx.rand(0.9, 1.1), delay = (o.delay or 0) + k * (o.spread or 0.08) })
		end
	end
end

-- Ряд шипов вдоль пути a -> b: растут один за другим, как бежит удар. time — за сколько проходят путь
function Fx.thorns(o)
	local d = o.b - o.a
	local flat = Vector3.new(d.X, 0, d.Z)
	if flat.Magnitude < 1 then
		return
	end
	local dir = flat.Unit
	local side = Vector3.new(-dir.Z, 0, dir.X)
	local count = Fx.n(math.clamp(math.floor(flat.Magnitude / (o.gap or 1.7)), 3, 18))
	for i = 1, count do
		local k = (i - 0.5) / count
		local at = o.ground(o.a:Lerp(o.b, k) + side * ((i % 2 * 2 - 1) * (o.width or 1.5) * Fx.rand(0.4, 1)))
		if at then
			Fx.spike({ at = at, dir = dir + side * ((i % 2 * 2 - 1) * 0.4), lean = Fx.rand(22, 36), h = (o.h or 4) * Fx.rand(0.75, 1.2), w = o.w or 1.2, color = o.colors[i % #o.colors + 1], material = o.material,
				core = o.pal.accent, pal = o.pal, chips = o.chips, crumble = i % 2 == 1, life = o.life or 0.8, delay = (o.delay or 0) + k * (o.time or 0.3) })
		end
	end
end

-- Плоскость картинки по земле под кругом: на склоне лежит вместе с ним и не уходит под бугор
function Fx.plane(center, r, ground)
	ground = ground or Fx.ground
	local function h(x, z)
		local y = ground(center + Vector3.new(x * r * 0.7, 0, z * r * 0.7)).Y
		return math.abs(y - center.Y) < r * 0.7 + 1 and y or center.Y -- край моста или стены: там не склон
	end
	local e, w, n, s = h(1, 0), h(-1, 0), h(0, 1), h(0, -1)
	local span = r * 1.4
	local sx, sz = (e - w) / span, (n - s) / span
	local mid = (e + w + n + s) / 4
	local up = Vector3.new(-sx, 1, -sz).Unit
	local x = up:Cross(Vector3.zAxis).Unit
	local bump = math.clamp(ground(center).Y - mid, 0, 1.5)
	return CFrame.fromMatrix(Vector3.new(center.X, mid + bump + 0.5, center.Z), x, up)
end

-- Вихрь на земле: крутится, раскрывается за 0,3 с. cf — плоскость (ось Y вверх от земли), r — радиус
function Fx.swirl(o)
	local speed = o.speed or 160
	return Fx.quad({ tex = Fx.TEX.swirl, color = o.color, life = o.life, delay = o.delay, alive = o.alive, main = o.main, emission = o.emission, step = function(k, t)
		local grow = Fx.out(t / (o.open or 0.3))
		local fade = math.min(1, t * 6, (1 - k) * o.life * 3.5)
		return (o.at and o.at() or o.cf) * CFrame.Angles(0, math.rad(speed) * t, 0), o.r * 2 * (0.35 + 0.65 * grow), (o.alpha or 0.8) * fade
	end })
end

-- Смерч: внизу узкий, вверху широкий, ленты бегут вверх по спирали. o: center, r, r0, h, life, pal, bands
function Fx.vortex(o)
	local r1, r0, h, life, pal = o.r, o.r0 or o.r * 0.4, o.h or o.r, o.life or 1.5, o.pal
	local bands = Fx.n(o.bands or 7)
	local colors = o.colors or { pal.main, pal.accent, pal.edge }
	for i = 1, bands do
		local y0 = (i - 1) / bands * 0.92
		local ph, span, turn = i * 2.4, Fx.rand(3.4, 4.6), Fx.rand(6, 8)
		local function point(s, t, grow)
			local y = math.min(1, y0 + s * 0.16)
			local a = ph + span * s + turn * t
			local r = (r0 + (r1 - r0) * y ^ 1.3) * (0.4 + 0.6 * grow) * (1 + 0.05 * math.sin(t * 7 + i))
			return Vector3.new(math.cos(a) * r, y * h * grow + 0.3, math.sin(a) * r)
		end
		Fx.stroke({ f = function(s, k)
			local t = k * life
			local grow = Fx.out(t / 0.4)
			local c = o.follow and o.follow() or o.center
			local p = point(s, t, grow)
			return c + p, (point(s + 0.02, t, grow) - p) * 50
		end, n = lite and 3 or 4, hold = true, width = (o.width or r1 * 0.24) * (0.7 + 0.6 * y0), color = colors[i % 3 + 1], core = i % 3 == 0 and pal.core or false, thin = true,
			alpha = o.alpha or 0.85, life = life, delay = o.delay, alive = o.alive, main = o.main })
	end
	-- листья затягивает в смерч, пока он стоит
	for i = 0, math.max(0, math.floor(life / 0.35) - 1) do
		Fx.after((o.delay or 0) + i * 0.35, function()
			if not o.alive or o.alive() then
				Fx.leaves({ center = (o.follow and o.follow() or o.center) + Vector3.new(0, h * 0.2, 0), pal = pal, count = 6, spread = r1 * 0.8, high = h * 0.7, speed = 5, rise = 7 })
			end
		end)
	end
end

-- Цветок луча: раскрылся у руки, крутится, в конце облетает. cf смотрит вдоль луча
function Fx.flower(o)
	local life, r = o.life or 0.8, o.r or 3
	local face = CFrame.Angles(math.rad(90), 0, 0) -- нормаль картинки вдоль луча
	local function layer(tex, color, size, spin, z, alpha, emission)
		Fx.quad({ tex = tex, color = color, life = life, delay = o.delay, alive = o.alive, emission = emission, step = function(k, t)
			local open = Fx.out(t / 0.22)
			open = open + 0.15 * math.sin(math.min(1, t / 0.22) * math.pi)
			local close = k > 0.8 and 1 - (k - 0.8) / 0.2 or 1
			return (o.at and o.at() or o.cf) * CFrame.new(0, 0, z) * face * CFrame.Angles(0, math.rad(spin) * t, 0), size * 2 * open * (0.7 + 0.3 * close), alpha * close
		end })
	end
	layer(Fx.TEX.flower, o.pal.main, r, 70, 0, 1, 0.35)
	layer(Fx.TEX.flower, o.pal.edge, r * 0.62, -110, -0.35, 1, 0.5)
	layer(Fx.TEX.glow, o.pal.core, r * 0.75, 0, -0.6, 1, 1)
	Fx.after((o.delay or 0) + life * 0.85, function()
		if not o.alive or o.alive() then
			Fx.leaves({ center = (o.at and o.at() or o.cf).Position, pal = o.pal, count = 16, spread = r * 0.6, speed = 9 })
		end
	end)
end

-- Купол, по которому бегут листья: защита или безопасное место. follow() или center; r
function Fx.aegis(o)
	local r, life, pal = o.r, o.life or 2, o.pal
	local function at()
		return o.follow and o.follow() or o.center
	end
	Fx.solid({ shape = Enum.PartType.Ball, material = Enum.Material.ForceField, color = pal.main, life = life, delay = o.delay, alive = o.alive, step = function(k, t)
		local g = Fx.out(t / 0.25)
		local left = (1 - k) * life
		return CFrame.new(at()), Vector3.one * math.max(0.1, r * 2 * g * (1 + 0.02 * math.sin(t * 5))), left < 0.25 and 1 - left * 3.6 or 0.1
	end })
	for i = 0, math.max(0, math.floor(life / 0.5) - 1) do
		Fx.after((o.delay or 0) + 0.1 + i * 0.5, function()
			if o.alive and not o.alive() then
				return
			end
			for _ = 1, Fx.n(2) do
				local a, b = Fx.rand(0, 6.28), Fx.rand(0, 1)
				local p = Vector3.new(math.cos(a) * math.sqrt(1 - b * b), b, math.sin(a) * math.sqrt(1 - b * b)) * r
				Fx.leaves({ center = at() + p, pal = pal, count = 3, points = 1, speed = 1.5, rise = -1.5, size = 0.6, spread = 0.8 })
			end
		end)
	end
end

return Fx
