-- ModuleScript "GravediggerFx" -> StarterPlayerScripts.Client
-- Могильщик у игрока: холодный свет фонаря, горящие глаза, свеча на цилиндре, комья земли, край ямы, мерная лента на выходе.
-- Только картинка: зоны и урон считает Server.Trials.Gravedigger, формулы общие (Shared.GravediggerRules), время — его
-- атрибуты WindupAt, StrikeAt, PitAt, FellAt, RoarAt. Зовёт BossStyles.gravedigger (also) в бою и на выходе (BossPuppet).
--
-- Свет держится за кости. Где кость в мире, считаем сами по той же позе, что ставит BossClips: место костей в мире
-- Roblox обновляет только у тех, кого видно, а фонарь светит и из-за края кадра.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local R = require(Shared:WaitForChild("GravediggerRules"))
local Bank = require(Shared:WaitForChild("SoundBank"))
local Clips = require(script.Parent:WaitForChild("BossClips"))
local Fx = require(script.Parent:WaitForChild("StrikeFx"))

local GravediggerFx = {}
local rgb = Color3.fromRGB
local COLD, WARM, EYE = rgb(150, 205, 255), rgb(255, 214, 150), rgb(255, 206, 90)
local DIRT, SOIL = rgb(74, 58, 46), { rgb(58, 42, 32), rgb(40, 29, 23), rgb(82, 60, 44) }
local FAR = 110 -- дальше этого от камеры мелочь не рисуем
local RANGE, BRIGHT = 30, 3.2 -- свет фонаря

-- Точки в позе покоя, от пола под боссом: перед −Z, правый бок +X
local LAMP, FLAME = Vector3.new(-1.28, 1.75, -0.1), Vector3.new(0.3, 9.6, -1.02)
local EYES = { Vector3.new(-0.21, 8.76, -1.2), Vector3.new(0.27, 8.76, -1.2) }
local FISTS = { HandR = Vector3.new(1.3, 3.1, -0.35), HandL = Vector3.new(-1.3, 3.1, -0.35) }
local BLADE = Vector3.new(1.3, 3.4, -4.2)

------------------------------------------------------------------
-- Свет и мелочь на костях
------------------------------------------------------------------
local function piece(parent, shape, size, color, glow)
	local p = Instance.new("Part")
	p.Name = "GraveLight"
	p.Shape = shape
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	p.Material = glow and Enum.Material.Neon or Enum.Material.Fabric
	p.Size, p.Color, p.Transparency = size, color, 1
	p.CFrame = CFrame.new(0, -500, 0)
	p.Parent = parent
	return p
end

-- Мягкое сияние вокруг огонька
local function halo(part, size, color)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromScale(size, size)
	gui.LightInfluence = 0
	gui.Enabled = false
	local image = Instance.new("ImageLabel")
	image.Size = UDim2.fromScale(1, 1)
	image.BackgroundTransparency = 1
	image.Image, image.ImageColor3, image.ImageTransparency = Fx.TEX.glow, color, 0.45
	image.Parent = gui
	gui.Parent = part
	return gui
end

local function build(holder)
	local kit = { folder = Instance.new("Model") }
	kit.folder.Name = "GraveLights"
	local ball, block = Enum.PartType.Ball, Enum.PartType.Block
	kit.lamp = piece(kit.folder, ball, Vector3.one * 0.62, COLD, true)
	kit.lampHalo = halo(kit.lamp, 5.5, COLD)
	kit.light = Instance.new("PointLight")
	kit.light.Color, kit.light.Range, kit.light.Brightness, kit.light.Shadows = COLD, RANGE, 0, false
	kit.light:SetAttribute("KeepInLite", true) -- лёгкая графика гасит факелы, а этот фонарь ведёт весь бой
	kit.light.Parent = kit.lamp
	kit.flame = piece(kit.folder, ball, Vector3.one * 0.26, WARM, true)
	kit.flameHalo = halo(kit.flame, 1.5, WARM)
	kit.eyes = { piece(kit.folder, ball, Vector3.one * 0.2, EYE, true), piece(kit.folder, ball, Vector3.one * 0.2, EYE, true) }
	kit.tape = piece(kit.folder, block, Vector3.one * 0.1, rgb(236, 196, 74))
	kit.folder.Parent = holder
	return kit
end

-- Где в мире точка кости: поза клипа плюс повороты сверх него, от родителя к кости
local function frames(st, at)
	local rest, done = Clips.rest(st.actor.look), {}
	local function frame(bone)
		local r = rest[bone]
		if not r then
			return at
		elseif not done[bone] then
			local cf, also = st.actor.now[bone] or CFrame.identity, st.actor.also[bone]
			local pivot = CFrame.new(r[2], r[3], r[4])
			done[bone] = frame(r[1]) * pivot * (also and cf * also or cf) * pivot:Inverse()
		end
		return done[bone]
	end
	return frame
end

local function set(part, pos, alpha)
	part.CFrame = CFrame.new(pos)
	part.Transparency = 1 - alpha
end

-- lit — огонь в фонаре, candle — свеча, eyes — глаза: 0..1; tape — натянута ли лента
local function glow(kit, frame, srv, floor, o)
	local lamp = frame("Lamp") * LAMP
	local under = lamp.Y < floor
	local lit = under and 0 or o.lit
	local flicker = 1 + 0.08 * math.sin(srv * 13 % 6.283) * math.sin(srv * 7.3 % 6.283)
	set(kit.lamp, lamp, math.min(1, lit) * 0.9)
	kit.lampHalo.Enabled = lit > 0.05
	kit.light.Brightness = BRIGHT * lit * flicker
	set(kit.flame, frame("Head") * FLAME, o.candle)
	kit.flameHalo.Enabled = o.candle > 0.3
	kit.flame.Size = Vector3.new(0.24, 0.32 + 0.08 * math.sin(srv * 21 % 6.283), 0.24)
	for i, eye in ipairs(kit.eyes) do
		local p = frame("Head") * EYES[i]
		set(eye, p, p.Y > floor and o.eyes or 0)
	end
	if o.tape then
		local a, b = frame("HandR") * FISTS.HandR, frame("HandL") * FISTS.HandL
		kit.tape.Size = Vector3.new(0.05, 0.26, math.max(0.1, (a - b).Magnitude))
		kit.tape.CFrame = CFrame.lookAt((a + b) / 2, b)
	end
	kit.tape.Transparency = o.tape and 0 or 1
end

------------------------------------------------------------------
-- Земля
------------------------------------------------------------------
local function dig(p, count, size, dir)
	Fx.puffs({ at = p + Vector3.new(0, 0.4, 0), color = DIRT, count = math.ceil(count / 2), size = 2.2 * size, speed = 5, alpha = 0.7 })
	Fx.chunks({ center = p, floor = p.Y, count = count, size = 0.42 * size, speed = 6, up = 13, dir = dir, colors = SOIL })
end

-- Бросок: комья веером, пыль несётся за ними
local function throw(at)
	for i = -2, 2 do
		local a = math.rad(i * R.THROW_HALF / 2.4)
		local dir = at:VectorToWorldSpace(Vector3.new(math.sin(a), 0, -math.cos(a)))
		local from = at * Vector3.new(0, 3.4, -3)
		Fx.chunks({ center = from, floor = at.Y, count = 5, size = 0.6, speed = 21, up = 7, dir = dir, colors = SOIL })
		for j = 1, 3 do
			Fx.after(j * 0.07, function()
				Fx.puffs({ at = from + dir * (j * 4) - Vector3.new(0, j * 0.6, 0), color = DIRT, count = 2, size = 1.8 + j, speed = 4, alpha = 0.75 })
			end)
		end
	end
end

-- Земля просела: комья встают по краю ямы и лежат, пока она открыта
local function pit(p)
	for i = 1, Fx.n(12) do
		local a = i * 0.5236
		local rim = p + Vector3.new(math.cos(a), 0, math.sin(a)) * R.PIT_R
		Fx.chunks({ center = rim, floor = p.Y - 0.1, count = 2, size = 0.95, speed = 1.5, up = 8, rest = R.PIT_LIFE * 1.6, colors = SOIL })
		if i % 2 == 0 then
			Fx.puffs({ at = rim + Vector3.new(0, 0.6, 0), color = DIRT, count = 1, size = 3, speed = 4, alpha = 0.7 })
		end
	end
end

local function sound(name, p, pitch, volume)
	Bank.at(name, p, { near = 30, life = 2, fade = 0.3, pitch = pitch, volume = volume, important = true })
end

------------------------------------------------------------------
-- Выход: сценка клипа GraveRise
------------------------------------------------------------------
-- { секунда клипа, вбок, вперёд, комьев, размер }: лопата режет песок, рука, лопата ложится, выбирается, встаёт
local DIGS = { { 1.02, 1.4, 2.4, 8, 0.8 }, { 1.12, 1.4, 2.4, 14, 1 }, { 1.45, 1.4, 2.4, 6, 0.8 }, { 1.75, 1.2, 2.3, 6, 0.8 }, { 2.05, -0.8, 2.2, 12, 1 }, { 2.32, 1.2, 2.6, 10, 1 },
	{ 2.75, -1.2, 1.4, 9, 1 }, { 3.6, 0.6, 1.2, 10, 1 }, { 4, -0.4, 1.2, 9, 0.9 }, { 5.2, 0.7, 1, 10, 1 }, { 5.55, -0.7, 1, 10, 1 } }
local LAMP_ON, BLINK, CANDLE = 2.55, 2.95, 8.42
local SHAKE, PLANT, TAPE = { 6.36, 6.85 }, 7.22, { 8.78, 10.14 }

local function ease(a, b, t)
	local k = math.clamp((t - a) / (b - a), 0, 1)
	return k * k * (3 - 2 * k)
end

local function lampOn(t) -- фонарь разгорается под землёй и один раз мигает
	return ease(LAMP_ON, LAMP_ON + 0.35, t) * (t > BLINK and t < BLINK + 0.07 and 0.35 or 1)
end

-- Холодный свет пробивается сквозь песок, пока он роет
local function seep(kit, at, t)
	local k = ease(0.25, 1, t) * (1 - ease(2.6, 3, t))
	if k > 0.01 and not kit.cracks then
		kit.cracks = {}
		for i = 1, 6 do
			local a, len = i * 1.047 + 0.4 * math.sin(i * 5), 1.3 + 0.5 * math.sin(i * 3)
			local p = piece(kit.folder, Enum.PartType.Block, Vector3.new(0.09, 0.05, len), COLD, true)
			p.CFrame = at * CFrame.new(0.2, 0.04, -1.1) * CFrame.Angles(0, a, 0) * CFrame.new(0, 0, -len / 2 - 0.15)
			kit.cracks[i] = p
		end
	end
	for _, p in ipairs(kit.cracks or {}) do
		p.Transparency = 1 - 0.9 * k
	end
	if k > 0.01 then
		kit.lamp.CFrame = at * CFrame.new(0.2, 0.5, -1.1)
		kit.light.Brightness = 1.1 * k * (0.8 + 0.2 * math.sin(t * 9))
	end
end

local function stage(st, srv)
	local at, t, before = st.ground, st.shownAt, st.stageAt or -1
	if st.shown ~= "GraveRise" then
		return 1, 1, false
	end
	st.stageAt = t
	for _, d in ipairs(DIGS) do
		if before < d[1] and t >= d[1] then
			dig(at * Vector3.new(d[2], 0, -d[3]), d[4], d[5])
			sound("BossRocks", at.Position, 1.5, 0.35)
		end
	end
	if t >= SHAKE[1] and t < SHAKE[2] and srv >= (st.puffAt or 0) then -- отряхивает плащ
		st.puffAt = srv + 0.09
		local p = at * Vector3.new(Fx.rand(-1.4, 1.4), Fx.rand(3.5, 7.5), Fx.rand(-0.4, 0.8))
		Fx.puffs({ at = p, color = DIRT, count = 3, size = 1.6, speed = 5, alpha = 0.55 })
		Fx.chunks({ center = p, floor = at.Y, count = 2, size = 0.25, speed = 6, up = 2, colors = SOIL })
	end
	if before < PLANT and t >= PLANT then
		dig(at * Vector3.new(2.05, 0, -2.35), 8, 0.9)
	end
	if srv >= (st.mistAt or 0) then -- туман стелется по песку
		st.mistAt = srv + 0.35
		local a, r = Fx.rand(0, 6.28), Fx.rand(4, 15)
		Fx.puffs({ at = at * Vector3.new(math.cos(a) * r, 0.7, math.sin(a) * r), color = rgb(120, 140, 170), count = 1, size = 7, speed = 1.5, alpha = 0.22, life = 1.6, rise = 0.2 })
	end
	return lampOn(t), ease(CANDLE, CANDLE + 0.15, t), t >= TAPE[1] and t < TAPE[2]
end

------------------------------------------------------------------
-- Каждый кадр
------------------------------------------------------------------
function GravediggerFx.also(st, srv)
	local model = st.model
	if model and (model:GetAttribute("Waking") or not st.root) or next(st.actor.now) == nil then
		return -- на выходе вместо него показывают копию; в самый первый кадр позы ещё нет
	end
	local at
	if model then
		local pos = st.root.Position
		at = CFrame.new(pos.X, model:GetAttribute("FloorY") or pos.Y - st.height, pos.Z) * CFrame.Angles(0, st.yaw or 0, 0)
	else
		at = st.ground
	end
	if not st.kit or not st.kit.folder.Parent then
		st.kit = build(model or st.holder)
	end
	local frame = frames(st, at)
	if not model then
		local lit, candle, tape = stage(st, srv)
		glow(st.kit, frame, srv, at.Y, { lit = lit, candle = candle, eyes = 1, tape = tape })
		if st.shown == "GraveRise" then
			seep(st.kit, at, st.shownAt)
		end
		return
	end

	local function attr(key)
		local v = model:GetAttribute(key)
		return type(v) == "number" and v or nil
	end
	local move, windup, strike, die = model:GetAttribute("Move"), attr("WindupAt"), attr("StrikeAt"), attr("DieAt")
	local lit = 1
	if windup and move ~= "pit" then -- на замахе фонарь ярче: руки и лопату видно
		lit = 1 + 0.6 * math.clamp((srv - windup) / 0.4, 0, 1)
	elseif strike and srv - strike < 0.4 then
		lit = 1.6 - 1.5 * math.max(0, srv - strike)
	end
	local out = die and math.clamp((srv - die - 0.5) / 0.8, 0, 1) or 0 -- гаснет вместе с ним
	glow(st.kit, frame, srv, at.Y, { lit = lit * (1 - out), candle = die and srv - die > 0.7 and 0 or 1, eyes = 1 - out })

	local cam = workspace.CurrentCamera
	local near = not cam or (cam.CFrame.Position - at.Position).Magnitude < FAR
	st.did = st.did or {}
	local function first(key) -- один раз на каждое новое значение атрибута; опоздавшее пропускаем
		local v = attr(key)
		if v and v ~= st.did[key] and srv >= v then
			st.did[key] = v
			return near and srv - v < 0.5
		end
		return false
	end
	if first("WindupAt") then
		sound("BossGroan", at.Position, move == "slap" and 0.7 or 0.85, 0.7)
	end
	if first("StrikeAt") and move == "throw" then
		throw(at)
		sound("BossRocks", at.Position, 1.4)
	end
	if first("PitAt") then
		local p = model:GetAttribute("PitSpot")
		if typeof(p) == "Vector3" then
			pit(p)
			sound("BossRocks", p, 0.9)
		end
	end
	if windup and move == "pit" and near and srv >= (st.digAt or 0) then -- роет: земля шевелится там, где будет яма
		st.digAt = srv + 0.16
		local p, a = model:GetAttribute("PitSpot"), Fx.rand(0, 6.28)
		if typeof(p) == "Vector3" then
			local r = Fx.rand(0, R.PIT_R)
			dig(p + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r), 2, 0.7)
		end
		local blade = frame("Shovel") * BLADE
		if blade.Y < at.Y + 1.2 then
			dig(Vector3.new(blade.X, at.Y, blade.Z), 2, 0.6)
		end
	end
	if first("RoarAt") then -- стучит черенком, фонарь вспыхивает
		Fx.light(frame("Lamp") * LAMP, COLD, 34, 0.9)
		sound("BossCrack", at.Position, 0.6)
	end
end

return GravediggerFx
