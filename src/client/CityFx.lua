-- ModuleScript "CityFx" -> StarterPlayerScripts.Client
-- Ходячий город у игрока: горящие окна, стекло купола, маяк и его луч, трещины, дым труб, ракеты, наводчики и темнота на выходе.
-- Только картинка: зоны и урон считает Server.Trials.City, формулы общие (Shared.CityRules), время — его атрибуты.
-- Зовёт BossStyles.city: choose — клипы полёта, also — всё, что началось с прошлого кадра, after — когда кости уже стоят.
--
-- Окна и купол — отдельные детали поверх модели: Boss_City — одна сетка, светиться в ней нечему. В бою они приварены к ней и
-- едут вместе с телом, на выходе из ворот модель на якоре, и детали ставятся на место каждый кадр.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local R = require(Shared:WaitForChild("CityRules"))
local Bank = require(Shared:WaitForChild("SoundBank"))
local Fx = require(script.Parent:WaitForChild("StrikeFx"))
local Clips = require(script.Parent:WaitForChild("BossClips"))
local Light = require(script.Parent:WaitForChild("LightDirector"))

local CityFx = {}
local rgb = Color3.fromRGB
local V = Vector3.new
local WINDOW, LAMP, ANGRY, SMOKE, STEAM = rgb(255, 196, 96), rgb(110, 205, 255), rgb(255, 70, 50), rgb(96, 90, 98), rgb(236, 232, 224)
local FIRE, HOT, DUST = rgb(255, 150, 60), rgb(255, 236, 190), rgb(190, 170, 150)
local UNLIT = rgb(38, 36, 48)
local FAR = 130 -- дальше этого от камеры мелочь не рисуем
local HEIGHT = 9 -- середина туловища над полом (Monsters, FRAMES.city)
-- Места на модели, стоящей в покое: от пола под городом
local DOME, DOME_R, TOP = V(0, 15.49, 0), 2.49, V(0, 16.66, 0.74)
local CHIMNEYS = { V(3.9, 14.4, -0.55), V(-3.98, 14.4, -0.36), V(3.27, 14.4, 0.81), V(-3.09, 14.4, 0.81) }
local SOLES = { V(-2.3, 0.4, 0), V(2.3, 0.4, 0) }
-- Куски окон: кость и середина, снизу вверх они и загораются. Имена из Blender после загрузки могут пропасть, тогда ищем по месту
local WINDOWS = {
	{ "ShinR", V(2.66, 2.48, 0.17) }, { "ShinL", V(-2.67, 2.5, 0.16) }, { "ThighR", V(2.07, 4.96, 0.15) }, { "ThighL", V(-2.07, 4.94, 0.12) },
	{ "ForeR", V(8.46, 7.55, 0.16) }, { "ForeL", V(-8.45, 7.55, 0.13) }, { "Body", V(-0.97, 10.63, 0.38) }, { "ArmR", V(4.82, 10.8, 0.12) }, { "ArmL", V(-4.83, 10.82, 0.16) },
}
local LAMP_AT, FOUND, CLASH = 0.6, 2.9, 3.7 -- клип Awake: вспыхнул маяк, нашёл игрока, кулак о кулак

-- Отложенная вспышка. Вышли с Арены или показ пропустили — она уже не нужна
local round = 0
local function later(model, delay, fn)
	local own = round
	Fx.after(delay, function()
		if own == round and (not model or model.Parent) then
			fn()
		end
	end)
end

local function smooth(x)
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

local function ghost(p, parent)
	p.Anchored = false
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow, p.Massless = false, false, false, false, true
	p.Parent = parent
	return p
end

local function part(shape, size, color, material, parent)
	local p = Instance.new("Part")
	p.Shape, p.Size, p.Color, p.Material = shape, size, color, material
	return ghost(p, parent)
end

-- Куски готовой модели из WeaponModels; пусто — ещё не скачалась
local function pieces(name)
	local folder = ReplicatedStorage:FindFirstChild("WeaponModels")
	local list = {}
	for _, p in ipairs(folder and folder:FindFirstChild(name) and folder[name]:GetDescendants() or {}) do
		if p:IsA("BasePart") then
			table.insert(list, p)
		end
	end
	return list
end

------------------------------------------------------------------
-- Одежда: окна, купол, маяк, трещины
------------------------------------------------------------------
-- Трещина ломаной по стеклу: углы в градусах { вправо от взгляда, вверх }
local CRACKS = {
	{ { 12, 18 }, { -4, 34 }, { 10, 48 }, { -8, 62 } },
	{ { -4, 34 }, { -26, 40 }, { -38, 28 }, { -60, 36 } },
	{ { 10, 48 }, { 34, 42 }, { 48, 54 }, { 74, 44 } },
	{ { 12, 18 }, { 30, 14 }, { 44, 24 } },
}
local function onGlass(a)
	local yaw, pitch = math.rad(a[1]), math.rad(a[2])
	return DOME + V(math.sin(yaw) * math.cos(pitch), math.sin(pitch), -math.cos(yaw) * math.cos(pitch)) * (DOME_R + 0.03)
end

local function wear(st, p, bone, at)
	local w = nil
	if st.model then -- в бою деталь приварена к сетке босса
		w = Instance.new("Weld")
		w.Part0, w.Part1 = st.mesh, p
		w.Parent = p
	else
		p.Anchored = true
	end
	table.insert(st.worn, { part = p, bone = bone, at = at, weld = w })
	return p
end

local function dress(st)
	local mesh = st.hd and st.hd:FindFirstChildWhichIsA("BasePart", true)
	if not mesh then
		return false
	end
	st.mesh, st.worn, st.windows = mesh, {}, {}
	-- место сетки от пола под городом: в бою она приварена к туловищу, на выходе ещё стоит в покое
	local body = st.model and st.body.CFrame
	st.rel = body and (body * CFrame.new(0, -HEIGHT, 0)):ToObjectSpace(mesh.CFrame) or CFrame.identity
	local hold = Instance.new("Folder")
	hold.Name = "CityWear"
	hold.Parent = st.hd
	st.wearing = hold
	local glass = wear(st, part(Enum.PartType.Ball, Vector3.one * DOME_R * 2, rgb(150, 214, 230), Enum.Material.Glass, hold), "Dome", CFrame.new(DOME))
	glass.Transparency, glass.Reflectance = 0.72, 0.08
	st.glass = glass
	st.lamp = wear(st, part(Enum.PartType.Ball, Vector3.one * 0.8, UNLIT, Enum.Material.Neon, hold), "Dome", CFrame.new(TOP))
	local glow = wear(st, part(Enum.PartType.Ball, Vector3.one * 0.2, WINDOW, Enum.Material.Neon, hold), "Dome", CFrame.new(DOME - V(0, 0.6, 0)))
	glow.Transparency = 1
	st.town = Instance.new("PointLight") -- свет городка под куполом виден и в темноте
	st.town.Color, st.town.Range, st.town.Brightness, st.town.Shadows = WINDOW, 13, 1.6, false
	st.town.Parent = glow
	return true
end

-- Окна приезжают отдельной моделью и могут отстать: надеваем, когда доехали
local function glaze(st)
	local list = pieces("City_Windows")
	if #list == 0 then
		return
	end
	st.glazed = true
	for _, source in ipairs(list) do
		local best, far = nil, math.huge
		for i, w in ipairs(WINDOWS) do
			local d = source.Name == "Win_" .. w[1] and -1 or (source.Position - w[2]).Magnitude
			if d < far then
				best, far = i, d
			end
		end
		local p = ghost(source:Clone(), st.wearing)
		p.Material, p.Color = Enum.Material.SmoothPlastic, UNLIT
		wear(st, p, WINDOWS[best][1], source.CFrame)
		table.insert(st.windows, { part = p, order = best, level = 0 })
	end
end

local function shatter(st)
	st.cracked = true
	for _, line in ipairs(CRACKS) do
		for i = 1, #line - 1 do
			local a, b = onGlass(line[i]), onGlass(line[i + 1])
			wear(st, part(Enum.PartType.Block, V(0.1, 0.1, (b - a).Magnitude + 0.08), HOT, Enum.Material.Neon, st.wearing), "Dome", CFrame.lookAt((a + b) / 2, b))
		end
	end
end

-- Насколько горят окна и маяк: want(номер окна) от 0 до 1
local function shine(st, want, lamp, color)
	for _, w in ipairs(st.windows) do
		local k = want(w.order)
		if math.abs(k - w.level) > 0.02 or k ~= w.level and (k == 0 or k == 1) then
			w.level = k
			w.part.Material = k > 0.05 and Enum.Material.Neon or Enum.Material.SmoothPlastic
			w.part.Color = UNLIT:Lerp(WINDOW, k)
		end
	end
	st.lamp.Color = UNLIT:Lerp(color, lamp)
end

------------------------------------------------------------------
-- Луч маяка
------------------------------------------------------------------
local function drawBeam(st, to, power, color)
	if not st.beam then
		st.beam = {}
		for i = 1, 4 do -- столб света, яркая середина, пятно на песке, начало под куполом
			local p = part(i == 3 and Enum.PartType.Cylinder or Enum.PartType.Block, Vector3.one, color, Enum.Material.Neon, st.wearing)
			p.Anchored = true
			st.beam[i] = p
		end
	end
	local from = st.lamp.Position
	local len = (to - from).Magnitude
	for i, w in ipairs({ 1.5, 0.5 }) do
		local p = st.beam[i]
		p.Size = V(w * (0.4 + 0.6 * power), w * (0.4 + 0.6 * power), len)
		p.CFrame = CFrame.lookAt((from + to) / 2, to)
		p.Color = i == 1 and color or rgb(240, 250, 255)
		p.Transparency = i == 1 and 1 - 0.45 * power or 1 - 0.8 * power
	end
	-- Лампа стоит внутри стеклянного купола, а за материалом Glass движок не рисует прозрачное: начало луча пропадало,
	-- и луч висел отдельно от лампы. Кусок под стеклом поэтому непрозрачный, слабый луч — тоньше
	local dir = (to - from).Unit
	local off = from - st.glass.Position
	local along = off:Dot(dir)
	local out = math.sqrt(math.max(0, DOME_R * DOME_R - off:Dot(off) + along * along)) - along + 0.3
	local neck = st.beam[4]
	neck.Size = V(0.8 * power, 0.8 * power, out)
	neck.CFrame = CFrame.lookAt(from + dir * out / 2, to)
	neck.Color, neck.Transparency = color:Lerp(rgb(240, 250, 255), 0.5), power > 0.03 and 0 or 1
	local spot = st.beam[3]
	spot.Size, spot.CFrame, spot.Color, spot.Transparency = V(0.12, 4, 4), CFrame.new(to) * CFrame.Angles(0, 0, math.rad(90)), color, 1 - 0.6 * power
end

local function hideBeam(st)
	for _, p in ipairs(st.beam or {}) do
		p.Transparency = 1
	end
end

------------------------------------------------------------------
-- Ракеты и наводчики
------------------------------------------------------------------
local CLIMB, FALL, SKY = 0.45, 0.42, 46

local function launch(st, spots, at, from)
	st.rockets = st.rockets or {}
	local source = pieces("City_Rocket")[1]
	for i, p in ipairs(spots) do
		local body
		if source then
			body = ghost(source:Clone(), st.wearing)
		else
			body = part(Enum.PartType.Cylinder, V(2.6, 1.1, 1.1), rgb(180, 70, 56), Enum.Material.Metal, st.wearing)
		end
		body.Anchored, body.Transparency = true, 1
		local pipe = (i - 1) % #CHIMNEYS + 1
		table.insert(st.rockets, { part = body, mesh = source ~= nil, pipe = pipe, to = p, from = from(pipe),
			up = at + R.SHOTS[pipe] + (i - 1) // #CHIMNEYS * 0.07, down = at + R.ROCKET_WARN - 0.03 * (i % 3), loud = i <= 4 })
	end
end

local function nose(p, pos, dir, mesh) -- у ракеты нос вверх, у запасной трубки ось X
	p.CFrame = CFrame.lookAt(pos, pos + dir, Vector3.xAxis) * (mesh and CFrame.Angles(math.rad(-90), 0, 0) or CFrame.Angles(0, math.rad(90), 0))
end

local function blast(p, loud)
	Fx.sparks(p + V(0, 0.6, 0), FIRE, 14, 24)
	Fx.puffs({ at = p + V(0, 1, 0), color = SMOKE, count = 3, size = 4.5, speed = 9, alpha = 0.7, life = 0.9 })
	Fx.ring({ center = p, r = 1, r1 = R.ROCKET_R, width = 1, color = FIRE, core = HOT, life = 0.35 })
	if loud then
		Fx.light(p + V(0, 2, 0), FIRE, 22, 0.35)
		Bank.at("CityBlast", p, { near = 40, life = 2, fade = 0.4, important = true })
	end
end

local function flyRockets(st, srv, near)
	for i = #(st.rockets or {}), 1, -1 do
		local r = st.rockets[i]
		local rise, fall = (srv - r.up) / CLIMB, (srv - r.down + FALL) / FALL
		local pos, dir = nil, nil
		if fall >= 1 then
			r.part:Destroy()
			table.remove(st.rockets, i)
			if near and fall < 1.8 then
				blast(r.to, r.loud)
			end
			continue
		elseif fall >= 0 then
			local top = r.to + V(4, SKY, -3)
			pos, dir = top:Lerp(r.to, fall), r.to - top
		elseif rise >= 0 and rise < 1 then
			local top = r.from + (r.to - r.from) * V(0.25, 0, 0.25) + V(0, SKY, 0)
			pos, dir = r.from:Lerp(top, rise * rise), top - r.from
			if not r.fired then
				r.fired = true
				Fx.puffs({ at = r.from, color = STEAM, count = 2, size = 2.2, speed = 6, alpha = 0.8, life = 0.6 })
				if r.loud then
					Bank.at("CityLaunch", r.from, { near = 40, life = 1.5, fade = 0.3, pitch = 0.85 + 0.08 * r.pipe })
				end
			end
		end
		r.part.Transparency = pos and 0 or 1
		if pos then
			nose(r.part, pos, dir, r.mesh)
			if near and not Fx.isLite() and srv >= (r.puffAt or 0) then
				r.puffAt = srv + 0.07
				Fx.puffs({ at = pos - dir.Unit * 1.6, color = SMOKE, count = 1, size = 1.5, speed = 1, alpha = 0.6, life = 0.4 })
			end
		end
	end
end

local function flyDrones(st, srv, near)
	st.drones = st.drones or {}
	local folder = st.model.Parent
	if folder and srv >= (st.lookAt or 0) then
		st.lookAt = srv + 0.3
		for _, m in ipairs(folder:GetChildren()) do
			if m.Name == "CityDrone" and not st.drones[m] and typeof(m:GetAttribute("Center")) == "Vector3" then
				local source = pieces("City_Drone")[1]
				local body = source and ghost(source:Clone(), st.wearing) or part(Enum.PartType.Ball, Vector3.one * 2.6, rgb(150, 110, 70), Enum.Material.Metal, st.wearing)
				local eye = part(Enum.PartType.Cylinder, V(0.1, 3.4, 3.4), LAMP, Enum.Material.Neon, st.wearing) -- круг света под ним: видно, куда бежать
				body.Anchored, eye.Anchored, eye.Transparency = true, true, 0.45
				st.drones[m] = { body = body, eye = eye, center = m:GetAttribute("Center"), from = m:GetAttribute("From") or srv, i = m:GetAttribute("Index") or 1 }
			end
		end
	end
	for m, d in pairs(st.drones) do
		if not m.Parent then
			st.drones[m] = nil
			if near then
				Fx.sparks(d.body.Position, FIRE, 20, 24)
				Fx.puffs({ at = d.body.Position, color = SMOKE, count = 4, size = 3, speed = 7, alpha = 0.8 })
				Bank.at("BossCrack", d.body.Position, { near = 30, life = 1.5, pitch = 1.3, important = true })
			end
			d.body:Destroy()
			d.eye:Destroy()
			continue
		end
		local t = srv - d.from
		local x, y, z = R.drone(d.i, t)
		local x1, _, z1 = R.drone(d.i, t + 0.1)
		local pos = d.center + V(x, y, z)
		local hit = m:GetAttribute("HitAt")
		local shake = type(hit) == "number" and srv - hit < 0.35 and math.sin(srv * 60) * 0.35 or 0
		d.body.CFrame = CFrame.lookAt(pos, pos + V(x1 - x, 0, z1 - z)) * CFrame.Angles(0, 0, shake)
		d.eye.CFrame = CFrame.new(d.center + V(x, 0.12, z)) * CFrame.Angles(0, 0, math.rad(90))
	end
end

------------------------------------------------------------------
-- Кольцо топота: три разрыва, через них проходят
------------------------------------------------------------------
local function wave(model, center, turn)
	local life = (R.WAVE_R - R.FOOT_R) / R.WAVE_SPEED
	local step = 2 * math.pi / R.GAPS
	local open = math.rad(R.GAP_HALF)
	for g = 0, R.GAPS - 1 do
		local a0, span = math.rad(turn) + g * step + open, step - 2 * open
		for i, line in ipairs({ { 1.8, HOT, 0.5 }, { 0.8, FIRE, 1.1 } }) do
			Fx.stroke({ n = Fx.isLite() and 5 or 9, flat = true, draw = 0.001, tail = 2, width = line[1], color = line[2], core = i == 1 and rgb(255, 250, 235) or nil, life = life, main = i == 1,
				f = function(s, k)
					local a, r = a0 + s * span, R.wave(k * life)
					return center + V(math.sin(a) * r, line[3], -math.cos(a) * r), V(math.cos(a), 0, math.sin(a)) * (r * span)
				end })
		end
		for i = 0, 5 do
			later(model, i / 6 * life, function()
				local r = R.wave(i / 6 * life)
				for j = 1, Fx.n(3) do
					local a = a0 + span * (j - 0.5) / Fx.n(3)
					Fx.puffs({ at = center + V(math.sin(a) * r, 0.5, -math.cos(a) * r), color = DUST, count = 1, size = 2.4, speed = 3, alpha = 0.65, life = 0.6 })
				end
			end)
		end
	end
	Fx.light(center + V(0, 3, 0), HOT, 26, 0.4)
end

------------------------------------------------------------------
-- Что показать: полёт, посадка, перегрев и ярость
------------------------------------------------------------------
local ROAR = 2.6
local FADE = { TakeOff = 0.15, FlyVolley = 0.15, Land = 0.12, Overheat = 0.1, GetUp = 0.1 }

local function ago(model, name, srv) -- сколько секунд назад; nil — не было
	local v = model and model:GetAttribute(name)
	return type(v) == "number" and srv - v or nil
end

local function flying(model, srv) -- клип полёта и его секунда
	local up, down = ago(model, "TakeOffAt", srv), ago(model, "DownAt", srv)
	return R.flight(up and up >= 0 and up or nil, down)
end

function CityFx.choose(st, srv)
	local roar = ago(st.model, "RoarAt", srv)
	if roar and roar >= 0 and roar < ROAR then
		return "RageCrack", roar, 0.12
	end
	local name, t = flying(st.model, srv)
	if name then
		return name, t, FADE[name]
	end
	return nil
end

------------------------------------------------------------------
-- Каждый кадр
------------------------------------------------------------------
local function steam(at, count, size, rise)
	Fx.puffs({ at = at, color = STEAM, count = count, size = size, speed = 5, rise = rise or 8, alpha = 0.8, life = 1 })
end

-- Выход из ворот (модели сервера ещё нет): темнота, огни под куполом, окна загораются от шага к шагу, потом маяк и удар
local WALK = 46 -- TrialBosses.WALK
local function stage(st, srv, place)
	local share = 1 - math.clamp((st.away or 0) / WALK, 0, 1)
	local name, t = st.shown, st.shownAt or 0
	st.dark = st.dark or 0
	local awake = name == "Awake"
	st.woke = st.woke or awake and t >= LAMP_AT
	st.clashed = st.clashed or awake and t >= CLASH or share >= 1 and not awake and st.woke
	local want = st.clashed and 0 or share > 0.005 and 1 or 0
	st.dark += math.clamp(want - st.dark, -(st.dt or 0.016) * 3, (st.dt or 0.016) * 1.4)
	Light.dusk(smooth(st.dark))
	shine(st, function(order)
		return st.clashed and 1 or smooth((share * 11 - 1 - order) / 0.6)
	end, st.woke and 1 or 0, LAMP)
	local floor = st.ground.Position.Y
	if awake and t >= LAMP_AT and t < CLASH + 0.5 then
		local look = place.Dome * CFrame.new(TOP)
		local dir = (look.LookVector * V(1, 0, 1)).Unit
		local from = st.lamp.Position
		local to = V(from.X, floor + 0.1, from.Z) + dir * (t < FOUND - 0.4 and 30 or 26)
		drawBeam(st, to, smooth((t - LAMP_AT) / 0.25) * (1 - smooth((t - CLASH - 0.1) / 0.4)), LAMP)
	else
		hideBeam(st)
	end
	local before = st.stageAt or -1
	st.stageAt = awake and t or before
	if awake and before < LAMP_AT and t >= LAMP_AT then
		Bank.at("CityBell", st.lamp.Position, { near = 60, life = 3, pitch = 0.8, important = true })
		Fx.light(st.lamp.Position, LAMP, 40, 0.6)
	end
	if awake and before < CLASH and t >= CLASH then
		local hit = st.ground * V(0, 10.4, -6.8)
		Fx.sparks(hit, HOT, 30, 34)
		Fx.light(hit, HOT, 50, 0.6)
		for i, p in ipairs(CHIMNEYS) do
			for k = 0, Fx.n(4) do
				later(nil, i * 0.03 + k * 0.08, function()
					steam(st.ground * place.Body * p, 2, 3.4, 15)
				end)
			end
		end
		Bank.at("CitySteam", hit, { near = 50, life = 2, pitch = 0.6, important = true })
	end
end

function CityFx.also(st, _, dt)
	st.dt = dt
	-- клипы поднимают выше, чем нужно: на такой высоте город не помещается в кадр
	local root = st.actor.now and st.actor.now.Root
	st.actor.also.Root = root and root.Position.Y > 0.01 and CFrame.new(0, -root.Position.Y * (1 - R.UP / R.CLIP_UP), 0) or nil
end

function CityFx.after(st, srv, _)
	local model = st.model
	if model and model:GetAttribute("Waking") then
		return -- ещё показ выхода: настоящая модель спрятана
	end
	if not st.worn and not dress(st) then
		return
	elseif not st.glazed then
		glaze(st)
	end
	local place = Clips.places(st.actor)
	if model and ago(model, "RoarAt", srv) and ago(model, "RoarAt", srv) >= 0.6 and not st.cracked then
		shatter(st)
	end
	local back = st.rel:Inverse()
	for _, w in ipairs(st.worn) do
		if w.weld then
			w.weld.C0 = back * place[w.bone] * w.at
		else
			w.part.CFrame = st.ground * place[w.bone] * w.at
		end
	end
	if not model then
		return stage(st, srv, place)
	end

	local pos = st.root.Position
	local floor = model:GetAttribute("FloorY") or pos.Y - HEIGHT
	local cam = workspace.CurrentCamera
	local near = not cam or (cam.CFrame.Position - pos).Magnitude < FAR
	local base = st.mesh.CFrame * back -- пол под городом, как его видно
	local function pipe(i)
		return base * place.Body * CHIMNEYS[i]
	end
	local fury = ago(model, "RoarAt", srv) ~= nil
	local color = fury and ANGRY or LAMP
	local dead = ago(model, "DieAt", srv)
	local name, since = flying(model, srv)
	local move, windup, strike = model:GetAttribute("Move"), ago(model, "WindupAt", srv), ago(model, "StrikeAt", srv)

	-- свет: в перегреве окна мигают, на гибели гаснут сверху вниз, в ярости мигает маяк
	local blink = name == "Overheat" and 0.35 + 0.45 * math.abs(math.sin(srv * 7)) or 1
	local beaming = move == "beam" and (windup or strike and strike >= 0 and strike < R.BEAM_TIME)
	shine(st, function(order)
		return dead and math.clamp(1 - (dead * 11 - (#WINDOWS - order)), 0, 1) or blink
	end, dead and 0 or beaming and 1 or fury and 0.55 + 0.45 * math.sin(srv * 9) or name == "Overheat" and 0.2 or 0.8, color)
	st.town.Enabled = not dead

	st.did = st.did or {}
	local function first(key, late) -- один раз на каждое новое значение атрибута; опоздавшее пропускаем
		local v = model:GetAttribute(key)
		if type(v) == "number" and v ~= st.did[key] and srv >= v then
			st.did[key] = v
			return srv - v < (late or 0.5)
		end
		return false
	end

	-- луч: на замахе тонкий, стоит там, где начнёт; потом ведёт дугу вместе с сервером
	if beaming and not dead then
		local look = st.root.CFrame.LookVector
		local at = CFrame.lookAt(V(pos.X, floor + 0.2, pos.Z), V(pos.X, floor + 0.2, pos.Z) + V(look.X, 0, look.Z))
		local a = math.rad(windup and R.BEAM_FROM or R.beamAngle(strike))
		local len = model:GetAttribute("WindupLen") or 1.3
		local tip = at * V(math.sin(a) * R.BEAM_R, 0, -math.cos(a) * R.BEAM_R)
		local trail = st.beam and st.beam[5]
		if st.beam and not trail then -- полоса на песке под лучом: ровно она и жжёт
			trail = part(Enum.PartType.Block, Vector3.one, color, Enum.Material.Neon, st.wearing)
			trail.Anchored = true
			st.beam[5] = trail
		end
		if trail then
			trail.Size, trail.CFrame = V(R.BEAM_W, 0.12, R.BEAM_R), CFrame.lookAt((at.Position + tip) / 2, tip)
			trail.Color, trail.Transparency = color, windup and 1 or 0.45
		end
		drawBeam(st, tip, windup and 0.12 + 0.25 * math.clamp(windup / len, 0, 1) or 1, color)
		if not windup and near and srv >= (st.burnAt or 0) then
			st.burnAt = srv + 0.05
			for i = 1, Fx.n(3) do
				local r = R.BEAM_R * (i - Fx.rand(0.1, 0.9)) / Fx.n(3)
				Fx.sparks(at * V(math.sin(a) * r, 0.3, -math.cos(a) * r), color, 2, 10)
			end
		end
	else
		hideBeam(st)
	end
	if first("WindupAt") and near and move == "beam" then
		Bank.at("CityBeam", st.lamp.Position, { near = 50, life = 1.6, fade = 0.4, pitch = 1.3, important = true })
	end
	if first("StrikeAt") and near then
		if move == "beam" then
			Bank.at("CityBeam", st.lamp.Position, { near = 60, life = R.BEAM_TIME, fade = 0.4, pitch = 0.8, important = true })
		else
			Bank.at("BossRocks", pos, { near = 40, life = 2, fade = 0.5, pitch = move == "punch" and 0.9 or 0.7, important = true })
		end
	end
	if first("WaveAt") then
		local center = model:GetAttribute("WaveSpot")
		if typeof(center) == "Vector3" then
			wave(model, center, model:GetAttribute("WaveGap") or 0)
		end
	end
	if first("VolleyAt", 1) then
		local spots = {}
		for x, z in string.gmatch(model:GetAttribute("VolleySpots") or "", "([^,;]+),([^,;]+)") do
			table.insert(spots, V(tonumber(x), floor + 0.2, tonumber(z)))
		end
		launch(st, spots, model:GetAttribute("VolleyAt"), pipe)
	end
	flyRockets(st, srv, near)
	if name or next(st.drones or {}) then
		flyDrones(st, srv, near)
	end
	if first("RoarAt", 1) then -- купол треснул
		later(model, 0.6, function()
			Fx.sparks(st.lamp.Position, HOT, 26, 30)
			Bank.at("BossCrack", st.lamp.Position, { near = 60, life = 2, pitch = 0.7, important = true })
			Bank.at("BossRoar", pos, { near = 60, life = 4, pitch = 0.5, important = true })
		end)
	end
	if first("TakeOffAt") then
		Bank.at("CitySteam", pos, { near = 60, life = 2.5, pitch = 0.5, important = true })
	end
	if first("DownAt") then
		later(model, R.LAND_HIT, function()
			local at = V(pos.X, floor + 0.2, pos.Z)
			Fx.ring({ center = at, r = 2, r1 = R.LAND_R + 3, width = 1.6, color = FIRE, core = HOT, life = 0.5 })
			Bank.at("CityBlast", at, { near = 60, life = 2, pitch = 0.7, important = true })
			for i = 1, Fx.n(10) do
				local a = i / Fx.n(10) * 6.283
				Fx.puffs({ at = at + V(math.cos(a) * 7, 0.6, math.sin(a) * 7), color = DUST, count = 2, size = 4, speed = 9, alpha = 0.75 })
			end
		end)
	end
	if not near or dead or srv < (st.puffAt or 0) then
		return
	end
	-- дым и пар: из подошв в воздухе, клубами в перегреве, понемногу всё остальное время
	if name == "TakeOff" or name == "FlyVolley" then
		st.puffAt = srv + (Fx.isLite() and 0.2 or 0.09)
		if name == "FlyVolley" or since > 0.5 then
			for i, side in ipairs({ "FootL", "FootR" }) do
				Fx.puffs({ at = base * place[side] * SOLES[i], color = STEAM, count = 1, size = 2.8, speed = 5, rise = -14, alpha = 0.75, life = 0.7 })
			end
		end
	elseif name == "Overheat" or name == "Land" then
		st.puffAt = srv + 0.12
		for i = 1, Fx.isLite() and 2 or 4 do
			steam(pipe(i), 1, 3, 12)
		end
	else
		st.puffAt = srv + (fury and 0.3 or 0.6)
		st.puffed = (st.puffed or 0) % #CHIMNEYS + 1
		Fx.puffs({ at = pipe(st.puffed), color = SMOKE, count = 1, size = 2, speed = 1.5, rise = 6, alpha = 0.55, life = 1.4 })
	end
end

-- Показ выхода кончился или его пропустили: свет арены возвращается
function CityFx.leave()
	round += 1
	Light.dusk(0)
end

return CityFx
