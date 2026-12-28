-- ModuleScript "PaladinFx" -> StarterPlayerScripts.Client
-- Паладин тьмы у игрока: свет молота, щель шлема, нимб из света, затмение, лиловые факелы, тёмные лучи, круги света, молитва.
-- Только картинка: зоны и урон считает Server.Trials.Paladin, формулы общие (Shared.PaladinRules), время — атрибуты Act, ActAt,
-- ActRate. Зовёт BossStyles.paladin: show — клипы выхода по долям темы, choose — клипы боя, also — молот не улетает за стену,
-- after — всё остальное, leave — показ кончился, gone — босса больше нет.
--
-- У модели две раскраски: в файле боя латы треснувшие, золотую на первую половину выхода берём с карточки Paladin_Light.

local Players = game:GetService("Players")
local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local R = require(Shared:WaitForChild("PaladinRules"))
local Bank = require(Shared:WaitForChild("SoundBank"))
local Fx = require(script.Parent:WaitForChild("StrikeFx"))
local Clips = require(script.Parent:WaitForChild("BossClips"))
local Light = require(script.Parent:WaitForChild("LightDirector"))

local PaladinFx = {}
local rgb, V = Color3.fromRGB, Vector3.new
local GOLD, HOLY, VIOLET, PALE = rgb(255, 196, 92), rgb(255, 232, 176), rgb(158, 70, 255), rgb(232, 200, 255)
local DUST, SAND = rgb(176, 156, 132), { rgb(206, 178, 132), rgb(150, 128, 104), rgb(120, 104, 110) }
local FAR = 130 -- дальше этого от камеры мелочь не рисуем
local HEIGHT = 8 -- середина туловища над полом (Monsters, FRAMES.paladin)
local GLOOM, ECLIPSE = 0.42, 0.72 -- насколько темно в бою и в затмение

-- Места на модели, стоящей в покое, от пола: перед −Z, правый бок +X
local FLAME, SLIT, HALO = V(3.97, 8.94, -6.16), V(0, 14.02, -0.74), V(0, 14.1, 1.35)
local ARC_FROM, ARC_TO, ARC_R = 144, 264, 2.35 -- недостающая часть нимба
local BEAMS = { { 160, 1.5 }, { 184, 2.2 }, { 207, 1.5 }, { 232, 2.3 }, { 252, 1.4 } } -- лучи солнца на ней: угол и длина

-- Доли темы на выходе (те же, что в TrialBosses.score и tools/music/boss_themes.py)
local BREAK, WAKE, FIRE, FIRE_STEP, WALK, RAISE, SLAM = 12, 16.05, 17, 0.3, 20, 24, 26

local round = 0
local function later(delay, fn) -- вышли с Арены или показ пропустили — вспышка уже не нужна
	local own = round
	Fx.after(delay, function()
		if own == round then
			fn()
		end
	end)
end
local function smooth(a, b, x)
	x = math.clamp((x - a) / (b - a), 0, 1)
	return x * x * (3 - 2 * x)
end
local function sound(name, at, pitch, volume, life)
	Bank.at(name, at, { near = 50, life = life or 2.5, fade = 0.4, pitch = pitch, volume = volume, important = true })
end

local function part(shape, size, color, parent)
	local p = Instance.new("Part")
	p.Name = "PaladinLight"
	p.Shape, p.Size, p.Color, p.Material = shape, size, color, Enum.Material.Neon
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Parent = parent
	return p
end
local function glowing(p, size, color)
	local gui = Instance.new("BillboardGui")
	gui.Size, gui.LightInfluence = UDim2.fromScale(size, size), 0
	local image = Instance.new("ImageLabel")
	image.Size, image.BackgroundTransparency = UDim2.fromScale(1, 1), 1
	image.Image, image.ImageColor3, image.ImageTransparency = Fx.TEX.glow, color, 0.4
	image.Parent = gui
	gui.Parent = p
	return image
end
local function lamp(p, color, range, bright)
	local l = Instance.new("PointLight")
	l.Color, l.Range, l.Brightness, l.Shadows = color, range, bright, false
	l:SetAttribute("KeepInLite", true) -- лёгкая графика гасит факелы, а его свет виден весь бой
	l.Parent = p
	return l
end

------------------------------------------------------------------
-- Что надето на модель
------------------------------------------------------------------
local BALL, BLOCK, ROD = Enum.PartType.Ball, Enum.PartType.Block, Enum.PartType.Cylinder

local function dress(st)
	if not st.hd then
		return false
	end
	local hold = Instance.new("Folder")
	hold.Name = "PaladinWear"
	hold.Parent = st.hd
	st.wearing = hold
	st.flame = part(BALL, Vector3.one * 1.1, VIOLET, hold)
	st.flameGlow = glowing(st.flame, 7, VIOLET)
	st.lamp = lamp(st.flame, VIOLET, 26, 2.4)
	st.slit = part(BLOCK, V(0.09, 0.95, 0.08), PALE, hold)
	st.slitGlow = glowing(st.slit, 2.4, VIOLET)
	return true
end

-- Нимб целиком: дуга и лучи из света там, где камень отломан
local function sun(st)
	if st.sun then
		return st.sun
	end
	st.sun = {}
	local function add(a, r, long)
		local at = HALO + V(-math.cos(a) * r, math.sin(a) * r, 0)
		local dir = V(-math.cos(a), math.sin(a), 0)
		local along = long and dir or V(math.sin(a), math.cos(a), 0)
		local p = part(BLOCK, V(0.34, 0.34, long or 0.46), GOLD, st.wearing)
		table.insert(st.sun, { part = p, at = CFrame.lookAt(at, at + along, Vector3.zAxis), dir = dir })
	end
	for i = 0, 11 do
		add(math.rad(ARC_FROM + (ARC_TO - ARC_FROM) * i / 11), ARC_R)
	end
	for _, b in ipairs(BEAMS) do
		add(math.rad(b[1]), 2.7 + b[2] / 2, b[2])
	end
	return st.sun
end
local function dropSun(st)
	for _, s in ipairs(st.sun or {}) do
		s.part:Destroy()
	end
	st.sun = nil
end

-- Золотая раскраска: SurfaceAppearance с карточки. Не доехала — первые доли латы будут треснувшими
local function light(st, on)
	local mesh = st.hd and st.hd:FindFirstChildWhichIsA("MeshPart", true)
	local own = mesh and (st.dark or mesh:FindFirstChildOfClass("SurfaceAppearance"))
	if on and own and not st.gold then
		local folder = ReplicatedStorage:FindFirstChild("WeaponModels")
		local cardOf = folder and folder:FindFirstChild("Paladin_Light")
		local skin = cardOf and cardOf:FindFirstChildWhichIsA("SurfaceAppearance", true)
		if skin then
			st.dark, st.gold = own, skin:Clone()
			own.Parent = nil
			st.gold.Parent = mesh
			task.spawn(pcall, ContentProvider.PreloadAsync, ContentProvider, { own, st.gold })
		end
	elseif not on and st.gold then
		st.gold:Destroy()
		st.gold = nil
		st.dark.Parent = mesh
	end
end

local function put(st, ground, place)
	local flame = ground * place.Hammer * FLAME
	st.flame.CFrame = CFrame.new(flame)
	st.slit.CFrame = ground * place.Head * CFrame.new(SLIT)
	return flame
end
-- k — сила огня, eyes — щель шлема, color — цвет: золото до затмения, потом лиловый
local function shine(st, srv, k, eyes, color)
	local flicker = 1 + 0.1 * math.sin(srv * 13 % 6.283) * math.sin(srv * 7.3 % 6.283)
	st.flame.Color, st.lamp.Color, st.flameGlow.ImageColor3 = color:Lerp(Color3.new(1, 1, 1), 0.35), color, color
	st.flame.Size = Vector3.one * (0.5 + 0.6 * math.min(k, 1.6)) * flicker
	st.flame.Transparency = k > 0.02 and 0 or 1
	st.flameGlow.ImageTransparency = 1 - 0.6 * math.min(1, k)
	st.lamp.Brightness = 2.4 * k * flicker
	st.slit.Transparency = 1 - eyes
	st.slitGlow.ImageTransparency = 1 - 0.65 * eyes
end

------------------------------------------------------------------
-- Факелы арены: после падения горят лиловым
------------------------------------------------------------------
-- Для показа (TrialBoss): сила огня и цвет факела с номером i на доле b
function PaladinFx.torch(b, i)
	local lit = FIRE + FIRE_STEP * i
	if b < lit then
		return 1 - 0.75 * smooth(BREAK - 2.4, BREAK, b), nil
	end
	return 1 + 0.9 * (1 - smooth(lit, lit + 2, b)), VIOLET
end
local function violet(st, folder) -- st.torches: { деталь, её цвет, свет, его цвет }
	if st.torches or not folder then
		return
	end
	local torches = {}
	st.torches = torches
	for _, p in ipairs(folder:GetChildren()) do
		if p.Name == "Torch" and p:IsA("BasePart") then
			local l = p:FindFirstChildOfClass("PointLight")
			table.insert(torches, { p, p.Color, l, l and l.Color })
			p.Color = VIOLET:Lerp(Color3.new(1, 1, 1), 0.2)
			if l then
				l.Color = VIOLET
			end
		end
	end
end
local function restore(st)
	for _, t in ipairs(st.torches or {}) do
		t[1].Color = t[2]
		if t[3] then
			t[3].Color = t[4]
		end
	end
	st.torches = nil
end

------------------------------------------------------------------
-- Удары
------------------------------------------------------------------
local function boom(at, k)
	Fx.light(at + V(0, 3, 0), VIOLET, 40, 0.6)
	Fx.ring({ center = at, r = 1, r1 = 11 * k, width = 1.8, color = VIOLET, core = PALE, life = 0.5, main = true })
	Fx.ring({ center = at, r = 1, r1 = 18 * k, width = 1, color = VIOLET, core = false, life = 0.8, delay = 0.08 })
	Fx.chunks({ center = at, count = math.ceil(12 * k), size = 1.1, speed = 15, up = 17, colors = SAND })
	for i = 1, Fx.n(10) do
		local a = i / Fx.n(10) * 6.283
		Fx.puffs({ at = at + V(math.cos(a) * 4 * k, 0.7, math.sin(a) * 4 * k), color = DUST, count = 2, size = 4, speed = 9, alpha = 0.7 })
	end
	Fx.sparks(at + V(0, 1, 0), VIOLET, 24, 30)
	sound("CityBlast", at, 0.62, 1)
	sound("BossRocks", at, 0.8, 0.9)
end
local function swing(ground, side)
	Fx.arc({ cf = ground * CFrame.new(0, 3.6, 0), r = 9, r1 = 13, from = -80 * side, to = 80 * side, width = 3, color = VIOLET, core = PALE, life = 0.34 })
	sound("BossSnort", ground.Position, side > 0 and 0.7 or 0.62, 1)
end

------------------------------------------------------------------
-- Выход: доля b темы. Идёт героем в золотом свете, на 12-й доле затмение
------------------------------------------------------------------
function PaladinFx.show(st, info)
	local b, beat = info.beat, info.unit
	if not b or not beat then
		return nil
	end
	if b < 8 then
		return "WalkHoly", b * beat % 1.2, 0.2
	elseif b < BREAK then
		return "Salute", (b - 8) * beat, 0.35
	elseif b < WALK then
		return "Fall", (b - BREAK) * beat, 0.05
	elseif b < RAISE then
		return "WalkDark", (b - WALK) * beat % 1.2, 0.3
	elseif b < 27.2 then
		return "Verdict", (b - RAISE) * beat, 0.25
	end
	return "Idle", info.now, 0.45
end

local function stage(st, srv, place)
	local b, ground = st.beat, st.ground
	if not b then -- короткий показ: сразу тёмный
		shine(st, srv, 1, 1, VIOLET)
		put(st, ground, place)
		return
	end
	local holy = b < BREAK + 0.1
	light(st, holy)
	local flame = put(st, ground, place)
	local lit = holy and 1 - smooth(11.9, 12.05, b) or smooth(12.2, 13.2, b)
	local eyes = b < WAKE and 0 or b < WAKE + 0.45 and (math.sin(srv * 60 % 6.283) > -0.2 and 1 or 0) or 1
	shine(st, srv, lit * (1 + 0.8 * math.exp(-math.abs(b - SLAM) * 2)), eyes, holy and GOLD or VIOLET)
	Light.dusk(0.5 * smooth(9.6, BREAK, b) + 0.4 * smooth(BREAK, 12.5, b) - 0.42 * smooth(17, 24, b))

	local was = st.beatWas or b
	st.beatWas = b
	local function at(x) -- один раз, когда доля пройдена
		return was < x and b >= x and b - x < 1
	end
	if b < 14 and b >= -1 then
		local burst = math.clamp((b - BREAK) / 1.7, 0, 1)
		local halo = ground * place.Halo
		for i, s in ipairs(sun(st)) do
			local fly = s.dir * burst * (3 + i % 3 * 2) + V(math.sin(i * 7) * 2, -7 * burst * burst, -4 * burst) * burst
			s.part.CFrame = halo * (s.at + fly) * CFrame.Angles(burst * i, burst * 4, 0)
			s.part.Transparency = burst
			s.part.Color = GOLD:Lerp(HOLY, 0.5 + 0.5 * math.sin(srv * 4 % 6.283))
		end
	elseif st.sun then
		dropSun(st)
	end
	if b >= 0 and b < BREAK and srv >= (st.moteAt or 0) then -- золотые пылинки вокруг героя света
		st.moteAt = srv + 0.12
		local a, r = Fx.rand(0, 6.28), Fx.rand(2, 9)
		Fx.sparks(ground * V(math.cos(a) * r, Fx.rand(2, 14), math.sin(a) * r), GOLD, 1, 3)
	elseif b >= WALK and b < RAISE and srv >= (st.moteAt or 0) then -- молот волочится: искры и борозда
		st.moteAt = srv + 0.05
		Fx.sparks(V(flame.X, ground.Y + 0.4, flame.Z), VIOLET, 2, 12)
		Fx.puffs({ at = V(flame.X, ground.Y + 0.5, flame.Z), color = DUST, count = 1, size = 2.4, speed = 3, alpha = 0.6 })
	end
	if at(9.6) then
		sound("CityBell", ground.Position, 0.55, 0.9, 5)
	end
	if at(BREAK) then
		local chest = ground * V(0, 11, -1.4)
		Fx.light(chest, HOLY, 60, 0.35)
		Fx.sparks(chest, GOLD, 30, 34)
		Fx.sparks(ground * V(0, 14.4, 1.4), HOLY, 26, 26)
		Fx.ring({ center = ground.Position, r = 1, r1 = 20, width = 1.4, color = VIOLET, core = PALE, life = 0.7 })
		sound("BossCrack", chest, 0.5, 1.2)
		sound("BossRumble", ground.Position, 0.8, 1, 3)
	end
	if at(13.4) then
		sound("BossCrack", ground.Position, 0.8, 0.8)
	end
	if at(WAKE) then
		sound("BossGroan", ground.Position, 0.5, 1.1, 4)
	end
	for i = 0, 3 do
		if at(FIRE + i * 0.6) then
			sound("BossSnort", ground.Position, 0.5 + 0.05 * i, 0.5)
		end
	end
	if at(SLAM) then
		boom(ground * V(R.SLAM_X, 0.2, R.SLAM_Z), 1.3)
	end
end

------------------------------------------------------------------
-- Бой
------------------------------------------------------------------
local function attr(model, name)
	local v = model:GetAttribute(name)
	return type(v) == "number" and v or nil
end
-- Приём, который идёт сейчас, и секунда его клипа. nil — никакой
local function acting(model, srv)
	local move, at = model:GetAttribute("Act"), attr(model, "ActAt")
	if not move or not R.CLIP[move] or not at or srv < at then
		return nil
	end
	return move, (srv - at) * (attr(model, "ActRate") or 1)
end

function PaladinFx.choose(st, srv)
	local move, t = acting(st.model, srv)
	if not move then
		return nil
	end
	local clip = R.CLIP[move]
	if move ~= "pray" and t >= Clips.length("paladin", clip) - 0.05 or move == "pray" and t > R.PRAY + 0.5 then
		return nil
	end
	return clip, t, move == "burst" and 0.05 or 0.18
end

-- Полёт молота записан в кость на 42 стада; у стены он короче: тянем его к руке
function PaladinFx.also(st)
	local layer = st.actor.layers and st.actor.layers[1]
	local reach = st.model and attr(st.model, "ThrowReach")
	st.actor.also.Hammer = nil
	if layer and layer.name == "Throw" and reach and reach < R.REACH and layer.t >= R.THROW and layer.t <= R.CATCH then
		local cf = Clips.at("paladin", "Throw", "Hammer", layer.t)
		local k = (reach - R.HAND) / (R.REACH - R.HAND)
		st.actor.also.Hammer = cf:Inverse() * CFrame.new(cf.Position * k) * cf.Rotation
	end
end

local function strips(st, count, color)
	st.beams = st.beams or {}
	for i = #st.beams + 1, count do
		st.beams[i] = { part(BLOCK, V(R.BEAM_HALF * 2, 0.25, R.BEAM_LEN), color, st.wearing), part(BLOCK, V(0.7, 1.6, R.BEAM_LEN), PALE, st.wearing) }
	end
	return st.beams
end
local function hide(list)
	for _, b in ipairs(list or {}) do
		b[1].Transparency, b[2].Transparency = 1, 1
	end
end

local function shafts(st, floor, k) -- столбы света над кругами
	local text = st.model:GetAttribute("HolySpots")
	st.shafts = st.shafts or {}
	local n = 0
	for x, z in string.gmatch(type(text) == "string" and text or "", "([^,;]+),([^,;]+)") do
		n += 1
		local s = st.shafts[n]
		if not s then
			s = { part(ROD, V(44, R.HOLY_R * 1.8, R.HOLY_R * 1.8), HOLY, st.wearing), part(BALL, Vector3.one * 0.2, HOLY, st.wearing) }
			s[3] = lamp(s[2], GOLD, 18, 0)
			s[2].Transparency = 1
			st.shafts[n] = s
		end
		local p = V(tonumber(x), floor, tonumber(z))
		s[1].CFrame = CFrame.new(p + V(0, 22, 0)) * CFrame.Angles(0, 0, math.rad(90))
		s[2].Position = p + V(0, 5, 0)
		s[1].Transparency = 1 - 0.22 * k
		s[3].Brightness = 2.6 * k
	end
	for i = n + 1, #st.shafts do
		st.shafts[i][1].Transparency, st.shafts[i][3].Brightness = 1, 0
	end
end

function PaladinFx.after(st, srv, dt)
	local model = st.model
	if model and model:GetAttribute("Waking") then
		return -- ещё показ выхода: настоящая модель спрятана
	end
	if not st.wearing and not dress(st) then
		return
	end
	local place = Clips.places(st.actor)
	if not model then
		return stage(st, srv, place)
	end
	local pos = st.root.Position
	local floor = attr(model, "FloorY") or pos.Y - HEIGHT
	local ground = CFrame.new(pos.X, floor, pos.Z) * CFrame.Angles(0, st.yaw or 0, 0)
	local cam = workspace.CurrentCamera
	local near = not cam or (cam.CFrame.Position - pos).Magnitude < FAR
	local flame = put(st, ground, place)
	local dead = attr(model, "DieAt")
	local fury = model:GetAttribute("Fury") == true
	local move, t = acting(model, srv)
	if dead then
		move, t = nil, nil
	end
	violet(st, model.Parent)

	-- один раз, когда секунда клипа пройдена
	if move ~= st.actMove or t and t < (st.actWas or 0) then
		st.actMove, st.actWas = move, 0
	end
	local was = st.actWas or 0
	st.actWas = t or 0
	local function passed(at)
		return t ~= nil and was < at and t >= at and t - at < 0.5 and near
	end
	local anger = fury and 1.35 or 1
	local power, dark = anger, GLOOM
	local slam = ground * V(R.SLAM_X, 0.2, R.SLAM_Z)

	if move == "combo" then
		for i, at in ipairs(R.SWINGS) do
			if passed(at - 0.12) then
				swing(ground, i == 1 and 1 or -1)
			end
		end
		if passed(R.SLAM) then
			boom(slam, 1)
		end
	elseif move == "throw" then
		if passed(R.THROW) then
			sound("BossSnort", pos, 0.8, 1.2)
		elseif passed(R.CATCH) then
			Fx.sparks(flame, VIOLET, 14, 20)
			sound("BossCrack", pos, 0.9, 0.8)
		end
		if t >= R.THROW and t <= R.CATCH then
			power = 1.8
			if near and srv >= (st.trailAt or 0) then -- след летящего молота
				st.trailAt = srv + 0.04
				Fx.sparks(flame, VIOLET, 2, 8)
				Fx.puffs({ at = flame, color = VIOLET, count = 1, size = 2.2, speed = 2, alpha = 0.35, life = 0.4 })
			end
		end
	elseif move == "eclipse" and t < R.ECLIPSE + 1 then
		local k = smooth(0.2, 1, t) * (1 - smooth(R.ECLIPSE + 0.2, R.ECLIPSE + 1, t))
		dark = GLOOM + (ECLIPSE - GLOOM) * k
		power = 1 + 1.4 * smooth(1, R.ECLIPSE, t) * (1 - smooth(R.ECLIPSE, R.ECLIPSE + 0.5, t))
		shafts(st, floor, k)
		st.shafted = true
		if passed(0.1) then
			sound("CityBell", pos, 0.6, 1.1, 4)
		elseif passed(R.ECLIPSE) then
			boom(slam, 1.5)
			Fx.ring({ center = slam, r = 4, r1 = 48, width = 2.4, color = VIOLET, core = PALE, life = 0.9, main = true })
		end
	elseif move == "rays" then
		local on = smooth(R.RAYS_FROM - 0.1, R.RAYS_FROM + 0.1, t) * (1 - smooth(R.RAYS_TO, R.RAYS_TO + 0.25, t))
		local a, way = 0, attr(model, "RaysWay") or 1
		a = R.rays(math.min(t, R.RAYS_TO), way)
		local root = CFrame.lookAt(V(pos.X, floor, pos.Z), V(pos.X, floor, pos.Z) + st.root.CFrame.LookVector * V(1, 0, 1))
		for i, b in ipairs(strips(st, R.BEAMS, VIOLET)) do
			local cf = root * CFrame.Angles(0, -a - (i - 1) * 2 * math.pi / R.BEAMS, 0) * CFrame.new(0, 0, -R.BEAM_LEN / 2)
			b[1].CFrame, b[2].CFrame = cf * CFrame.new(0, 0.2, 0), cf * CFrame.new(0, 1, 0)
			b[1].Transparency, b[2].Transparency = 1 - 0.6 * on, 1 - (0.45 + 0.15 * math.sin(srv * 11 % 6.283 + i)) * on
		end
		power = 1 + on
		if passed(1.1) then
			Fx.chunks({ center = ground * V(0, 0.2, -3.3), count = 8, size = 0.8, speed = 9, up = 13, colors = SAND })
			Fx.light(ground * V(0, 3, -3.3), VIOLET, 34, 0.4)
			sound("BossRocks", pos, 1, 1)
		elseif passed(R.RAYS_FROM) then
			sound("CityBeam", pos, 0.6, 1, R.RAYS_TO - R.RAYS_FROM)
		end
		if on > 0.5 and near and srv >= (st.trailAt or 0) then
			st.trailAt = srv + 0.09
			local i, r = math.floor(Fx.rand(0, 3.99)), Fx.rand(4, 40)
			local b = a + i * 2 * math.pi / R.BEAMS
			Fx.sparks(root * V(math.sin(b) * r, 0.6, -math.cos(b) * r), VIOLET, 2, 9)
		end
	elseif move == "kneel" or move == "pray" then
		local k = move == "kneel" and 0 or math.clamp(t / R.PRAY, 0, 1)
		power = 1 + 1.6 * k
		if move == "kneel" and passed(0.1) then
			sound("BossGroan", pos, 0.45, 1.2, 4)
		end
		if near and srv >= (st.trailAt or 0) then -- тьма слетается к молоту
			st.trailAt = srv + 0.06
			local a, r = Fx.rand(0, 6.28), Fx.rand(8, 14)
			local from = ground * V(math.cos(a) * r, Fx.rand(1, 8), math.sin(a) * r)
			Fx.blade({ a = from, b = from:Lerp(flame, 0.8), width = 0.35, color = VIOLET, core = PALE, life = 0.35 })
		end
	elseif move == "broken" then
		power = 0.35
		if passed(0.02) then
			Fx.sparks(flame, HOLY, 40, 34)
			Fx.light(flame, HOLY, 40, 0.5)
			sound("BossCrack", pos, 0.6, 1.3)
		end
	elseif move == "burst" then
		if passed(R.BURST) then
			boom(ground * V(0, 0.2, 0), 1.35)
			sound("BossRoar", pos, 0.7, 1.1, 4)
		end
	end
	if move ~= "rays" then
		hide(st.beams)
	end
	if st.shafted and move ~= "eclipse" then
		st.shafted = nil
		shafts(st, floor, 0)
	end
	if fury and near and not dead and srv >= (st.auraAt or 0) then
		st.auraAt = srv + 0.12
		Fx.sparks(ground * V(Fx.rand(-3, 3), Fx.rand(2, 12), Fx.rand(-2, 2)), VIOLET, 1, 6)
	end

	local color = VIOLET
	if dead then -- повержен: тьма гаснет, свет возвращается к нему
		local back = smooth(0.35, 0.8, srv - dead)
		dark = GLOOM * (1 - back)
		power, color = (1 - smooth(0, 0.3, srv - dead)) + back, back > 0 and GOLD or VIOLET
		if back > 0 then
			local halo = ground * place.Halo
			for _, s in ipairs(sun(st)) do
				s.part.CFrame, s.part.Transparency = halo * s.at, 1 - back
			end
			if not st.saved then
				st.saved = true
				Fx.light(ground * V(0, 9, 0), HOLY, 50, 1)
				sound("CityBell", pos, 1, 0.9, 4)
			end
		end
	end
	-- небо одно на всех боссов: темнит только тот, с кем игрок бьётся сам. Погиб или вышел — светлеет, чужой бой неба не трогает
	local arena = Players.LocalPlayer and Players.LocalPlayer:GetAttribute("ArenaFight")
	local own = arena ~= nil and model.Parent ~= nil and model.Parent.Name == arena
	if own or st.gloom then
		dark = own and dark or 0
		local gloom = st.gloom or dark
		gloom += (dark - gloom) * math.min(1, (dt or 0.016) * 6)
		if not own and gloom < 0.01 then
			gloom = nil
		end
		st.gloom = gloom
		Light.dusk(gloom or 0)
	end
	shine(st, srv, power, dead and 0 or 1, color)
end

-- Показ выхода кончился или его пропустили
function PaladinFx.leave()
	round += 1
	Light.dusk(0)
end

-- Босса больше нет: свет арены и факелы прежние
function PaladinFx.gone(st)
	restore(st)
	if st.gloom then
		st.gloom = nil
		Light.dusk(0)
	end
end

return PaladinFx
