-- ModuleScript "CircusFx" -> StarterPlayerScripts.Client
-- Цирковая труппа у игрока: огонь на факелах, струя и круг факира, бомбы жонглёра, горящий обруч и барабан.
-- Только картинка и звук: зоны и урон считает Server.Trials.Circus, формулы общие (Shared.CircusRules), время — атрибуты
-- артистов (WindupAt, StrikeAt, BurnUntil, RingSpot, BlastAt, Drumming, FinaleAt) и реквизита (CircusBomb, CircusHoop).
-- Зовёт BossStyles (also, choose) в бою и на выходе. На выходе st.cue ставит CircusShow:
--   torch — сила огня на факелах; jet — куда дует огнём; hide — { [бомба] = true }; drum — бьёт ли в барабан.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local R = require(Shared:WaitForChild("CircusRules"))
local Bank = require(Shared:WaitForChild("SoundBank"))
local Clips = require(script.Parent:WaitForChild("BossClips"))
local Fx = require(script.Parent:WaitForChild("StrikeFx"))

local CircusFx = {}
local V, rgb = Vector3.new, Color3.fromRGB
local LANG = string.sub(game:GetService("LocalizationService").RobloxLocaleId, 1, 2)
local HIT = (LANG == "ru" or LANG == "uk" or LANG == "be" or LANG == "kk") and "Ударьте бомбу!" or "Hit the bomb!" -- языки как у имени босса
local FAR = 130 -- дальше этого от камеры мелочь не рисуем
local HOT, FLAME, EMBER = rgb(255, 240, 170), rgb(255, 150, 46), rgb(214, 54, 22)
local GLOW = rgb(255, 196, 138) -- свет огня на песке: бледнее самого огня, иначе вся арена жёлтая
local SOOT = rgb(70, 58, 56)
local PATCHES = { rgb(206, 44, 44), rgb(240, 190, 70), rgb(60, 96, 170), rgb(236, 226, 206) } -- лоскуты шатра: летят из взрыва
CircusFx.HOT, CircusFx.FLAME, CircusFx.EMBER, CircusFx.GLOW = HOT, FLAME, EMBER, GLOW

-- Точки в позе покоя, от пола под артистом: перед −Z, правый бок +X
local TIPS = { TorchR = V(2.264, 4.57, -1.37), TorchL = V(-2.264, 4.57, -1.37) }
local MOUTH = V(0, 8.72, -0.62)
local FUSE = V(0, 0.72, 0) -- фитиль бомбы от её середины
local BOMB, FLY = 1, 1.7 -- размер бомбы в руках и в полёте: летящую должно быть видно
local HOOP = 1

------------------------------------------------------------------
-- Огонь: источники живут вместе с артистом, частицы выпускаем сами
------------------------------------------------------------------
local function seq(...)
	local list = {}
	for i, k in ipairs({ ... }) do
		list[i] = NumberSequenceKeypoint.new(k[1], k[2])
	end
	return NumberSequence.new(list)
end
local FIRE = ColorSequence.new({ ColorSequenceKeypoint.new(0, HOT), ColorSequenceKeypoint.new(0.35, FLAME), ColorSequenceKeypoint.new(1, EMBER) })

local function ghost(name, shape, size, color, parent)
	local p = Instance.new("Part")
	p.Name = name
	if shape then
		p.Shape = shape
	end
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	p.Material = Enum.Material.Neon
	p.Size, p.Color, p.Transparency = size, color, 1
	p.CFrame = CFrame.new(0, -500, 0)
	p.Parent = parent
	return p
end

local function burner(parent, props)
	local pe = Instance.new("ParticleEmitter")
	pe.Texture, pe.Color = Fx.TEX.puff, FIRE
	pe.Rate, pe.LightEmission, pe.LightInfluence = 0, 0.6, 0 -- при 1 клубы складываются в белое пятно
	pe.Rotation, pe.RotSpeed = NumberRange.new(0, 360), NumberRange.new(-90, 90)
	pe.Transparency = seq({ 0, 0.25 }, { 0.6, 0.45 }, { 1, 1 })
	for k, v in pairs(props) do
		pe[k] = v
	end
	pe.Parent = parent
	return pe
end

local function halo(part, size)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromScale(size, size)
	gui.LightInfluence = 0
	gui.Enabled = false
	local image = Instance.new("ImageLabel")
	image.Size = UDim2.fromScale(1, 1)
	image.BackgroundTransparency = 1
	image.Image, image.ImageColor3, image.ImageTransparency = Fx.TEX.glow, FLAME, 0.4
	image.Parent = gui
	gui.Parent = part
	return gui
end

-- Надпись над бомбой, пока её можно отбить (отчёт dot 435: «Отбил!» появляется уже после)
local function hint(part)
	local gui = Instance.new("BillboardGui")
	gui.Name = "BombHint"
	gui.Size, gui.StudsOffsetWorldSpace = UDim2.fromOffset(190, 30), V(0, 3.4, 0)
	gui.AlwaysOnTop, gui.LightInfluence, gui.Enabled = true, 0, false
	local label = Instance.new("TextLabel")
	label.Size, label.BackgroundTransparency = UDim2.fromScale(1, 1), 1
	label.Font, label.TextSize, label.TextColor3, label.Text = Enum.Font.GothamBlack, 20, rgb(255, 244, 200), HIT
	label:SetAttribute("NoTheme", true)
	local line = Instance.new("UIStroke")
	line.Color, line.Thickness = rgb(40, 14, 8), 2.5
	line.Parent = label
	label.Parent = gui
	gui.Parent = part
	return gui
end

-- Язык огня: ядро, сияние и частицы
local function flame(parent, size)
	local f = { size = size, core = ghost("CircusFlame", Enum.PartType.Ball, Vector3.one * 0.3 * size, HOT, parent), owed = 0 }
	f.halo = halo(f.core, 4 * size)
	f.pe = burner(f.core, { Size = seq({ 0, 0.75 * size }, { 0.4, 0.6 * size }, { 1, 0.05 }), Lifetime = NumberRange.new(0.25, 0.45),
		Speed = NumberRange.new(2.5 * size, 4.5 * size), SpreadAngle = Vector2.new(14, 14), EmissionDirection = Enum.NormalId.Top })
	return f
end

-- Сколько частиц выпустить за этот кадр
local function pour(f, rate, dt)
	f.owed = math.min((f.owed or 0) + Fx.n(rate) * dt, 12)
	local n = math.floor(f.owed)
	if n > 0 then
		f.owed -= n
		f.pe:Emit(n)
	end
end

local function burnAt(f, at, level, srv, dt)
	local on = level > 0.03
	f.core.CFrame = CFrame.new(at)
	f.core.Transparency = on and 0.1 or 1
	f.core.Size = V(0.3, 0.42 + 0.12 * math.sin(srv * 23 % 6.283), 0.3) * f.size * math.min(1.5, 0.5 + level / 2)
	f.halo.Enabled = on
	if on then
		pour(f, 26 * math.min(level, 3), dt)
	end
end

local function sound(name, p, pitch, volume, life)
	Bank.at(name, p, { near = 34, life = life or 2, fade = 0.3, pitch = pitch, volume = volume, important = true })
end

------------------------------------------------------------------
-- Реквизит из WeaponModels
------------------------------------------------------------------
local function prop(name, parent, scale)
	local folder = ReplicatedStorage:FindFirstChild("WeaponModels")
	local list = {}
	for _, p in ipairs(folder and folder:FindFirstChild(name) and folder[name]:GetDescendants() or {}) do
		if p:IsA("BasePart") then
			local c = p:Clone()
			c.Name = name
			c.Anchored = true
			c.CanCollide, c.CanQuery, c.CanTouch, c.CastShadow = false, false, false, false
			c.Size = p.Size * scale
			c.Parent = parent
			table.insert(list, { c, CFrame.new(p.CFrame.Position * scale) * p.CFrame.Rotation })
		end
	end
	return #list > 0 and list or nil -- nil: ещё не скачалась
end

local function put(list, cf)
	for _, p in ipairs(list or {}) do
		p[1].CFrame = cf * p[2]
	end
end

local function shown(list, on)
	for _, p in ipairs(list or {}) do
		p[1].Transparency = on and 0 or 1
	end
end

-- Взрыв: огонь, копоть и лоскуты шатра
-- quiet: взрыв уже записан в музыке выхода
function CircusFx.blast(p, floor, size, quiet)
	Fx.light(p + V(0, 2, 0), GLOW, 26 * size, 0.5, 4)
	Fx.ball({ center = p + V(0, 1, 0), r = 1.2 * size, r1 = 2.6 * size, color = HOT, life = 0.18, alpha = 0.7 })
	Fx.emit(p + V(0, 0.8, 0), { Texture = Fx.TEX.puff, Color = FIRE, LightEmission = 0.6, Size = seq({ 0, 1.5 * size }, { 0.3, 4.4 * size }, { 1, 1 }),
		Transparency = seq({ 0, 0.1 }, { 0.5, 0.4 }, { 1, 1 }), Lifetime = NumberRange.new(0.3, 0.6), Speed = NumberRange.new(6 * size, 17 * size), Drag = 4 }, Fx.n(22), 0.7)
	Fx.puffs({ at = p + V(0, 1.4, 0), color = SOOT, count = 8, size = 4 * size, speed = 9 * size, alpha = 0.75, life = 1.5, rise = 4 })
	Fx.ring({ center = V(p.X, floor + 0.2, p.Z), r = 1, r1 = R.BOMB_R * 1.25 * size, width = 1, color = FLAME, core = HOT, life = 0.4 })
	Fx.chunks({ center = V(p.X, floor, p.Z), floor = floor, count = 9, size = 0.42 * size, speed = 13, up = 16, colors = PATCHES })
	Fx.sparks(p + V(0, 1, 0), FLAME, 18, 26)
	if not quiet then
		sound("CityBlast", p, 1.15)
	end
end

-- Бомба с горящим фитилём сама по себе: катится на выходе
function CircusFx.bomb(parent, scale)
	return { parent = parent, scale = scale, fuse = flame(parent, 0.35 * scale) }
end
function CircusFx.roll(b, cf, t, dt)
	b.mesh = b.mesh or prop("Circus_Bomb", b.parent, b.scale)
	put(b.mesh, cf)
	burnAt(b.fuse, cf * (FUSE * b.scale), 1.4, t, dt)
end
function CircusFx.unbomb(b)
	b.fuse.core:Destroy()
	for _, p in ipairs(b.mesh or {}) do
		p[1]:Destroy()
	end
end

------------------------------------------------------------------
-- Факир
------------------------------------------------------------------
local EDGE = 12 -- столько горелок по краю круга
local function fakirKit(holder)
	local kit = { folder = Instance.new("Model") }
	kit.folder.Name = "CircusFire"
	kit.torches = { TorchR = flame(kit.folder, 1), TorchL = flame(kit.folder, 1) }
	kit.light = Instance.new("PointLight")
	kit.light.Color, kit.light.Range, kit.light.Brightness, kit.light.Shadows = GLOW, 18, 0, false
	kit.light:SetAttribute("KeepInLite", true)
	kit.light.Parent = kit.torches.TorchR.core
	-- струя изо рта: летит вдоль −Z детали
	kit.mouth = ghost("CircusMouth", nil, Vector3.one * 0.3, HOT, kit.folder)
	kit.jet = { pe = burner(kit.mouth, { Size = seq({ 0, 0.5 }, { 0.25, 2 }, { 0.8, 4.6 }, { 1, 5 }), Lifetime = NumberRange.new(0.45, 0.6),
		Speed = NumberRange.new(38, 46), SpreadAngle = Vector2.new(R.STREAM_HALF * 0.8, R.STREAM_HALF * 0.8), EmissionDirection = Enum.NormalId.Front }) }
	kit.jetLight = Instance.new("PointLight")
	kit.jetLight.Color, kit.jetLight.Range, kit.jetLight.Brightness, kit.jetLight.Shadows = GLOW, 26, 0, false
	kit.jetLight:SetAttribute("KeepInLite", true)
	kit.jetLight.Parent = kit.mouth
	-- круг: пол и горелки по краю
	kit.ring = ghost("CircusRing", nil, V(R.RING_R * 1.7, 0.2, R.RING_R * 1.7), FLAME, kit.folder)
	kit.floor = { pe = burner(kit.ring, { Size = seq({ 0, 2.4 }, { 0.4, 2 }, { 1, 0.2 }), Lifetime = NumberRange.new(0.35, 0.6),
		Speed = NumberRange.new(5, 11), SpreadAngle = Vector2.new(10, 10), EmissionDirection = Enum.NormalId.Top }) }
	kit.ringLight = Instance.new("PointLight")
	kit.ringLight.Color, kit.ringLight.Range, kit.ringLight.Brightness, kit.ringLight.Shadows = GLOW, 20, 0, false
	kit.ringLight.Parent = kit.ring
	kit.edge = {}
	for i = 1, EDGE do
		local a = Instance.new("Attachment")
		a.Position = V(math.cos(i / EDGE * 6.283), 0, math.sin(i / EDGE * 6.283)) * R.RING_R
		a.Parent = kit.ring
		kit.edge[i] = { pe = burner(a, { Size = seq({ 0, 1.5 }, { 0.4, 1.3 }, { 1, 0.1 }), Lifetime = NumberRange.new(0.3, 0.55),
			Speed = NumberRange.new(6, 10), SpreadAngle = Vector2.new(12, 12), EmissionDirection = Enum.NormalId.Top }) }
	end
	kit.folder.Parent = holder
	return kit
end

local function jet(kit, from, dir, power, dt)
	local on = power > 0
	if on then
		kit.mouth.CFrame = CFrame.lookAt(from, from + dir)
		pour(kit.jet, 110 * power, dt)
	end
	kit.jetLight.Brightness = on and 2.2 * power or 0
end

local function fakir(st, srv, dt, at, bone, attr, first, near)
	local kit, model = st.kit, st.model
	local torch = st.cue and st.cue.torch or 1
	local mouth = bone("Head") * MOUTH
	if not model then
		if st.cue and st.cue.jet then
			jet(kit, mouth, st.cue.jet, 0.45, dt) -- прямо в камеру: полная струя заливает кадр белым
		else
			jet(kit, mouth, nil, 0, dt)
		end
	else
		local move, windup, len = model:GetAttribute("Move"), attr("WindupAt"), attr("WindupLen") or 1.6
		local burning = srv < (attr("BurnUntil") or 0) and not attr("DieAt")
		local spot = model:GetAttribute("RingSpot")
		local k = windup and math.clamp((srv - windup) / len, 0, 1) or 0
		if windup and move == "stream" then -- втягивает огонь: факелы гаснут, искры летят в рот
			torch = 1 - 0.8 * math.clamp((k - 0.5) / 0.3, 0, 1)
			if k > 0.55 and near and srv >= (st.sipAt or 0) then
				st.sipAt = srv + 0.07
				for name, tip in pairs(TIPS) do
					local a = bone(name) * tip
					Fx.ribbon({ p0 = a, p1 = a:Lerp(mouth, 0.4) + V(0, 0.8, 0), p2 = a:Lerp(mouth, 0.8) + V(0, 0.4, 0), p3 = mouth, width = 0.35, color = FLAME, core = HOT, life = 0.22 })
				end
			end
		elseif windup and move == "ring" then
			torch = 1 + 1.6 * k
			if typeof(spot) == "Vector3" then -- край круга тлеет и разгорается к удару
				kit.ring.CFrame = CFrame.new(spot)
				if near then
					for _, e in ipairs(kit.edge) do
						pour(e, 2 + 8 * k * k, dt)
					end
				end
			end
		end
		if burning and move == "stream" then
			torch = 0.2
			local aim = CFrame.new(at.Position) * st.root.CFrame.Rotation * V(0, 0.8, -R.STREAM_R * 0.92)
			jet(kit, mouth, (aim - mouth).Unit, 1, dt)
			if near and srv >= (st.lickAt or 0) then -- песок под струёй горит
				st.lickAt = srv + 0.06
				local d = Fx.rand(R.STREAM_R * 0.35, R.STREAM_R)
				local side = math.tan(math.rad(R.STREAM_HALF)) * d * Fx.rand(-0.9, 0.9)
				Fx.puffs({ at = CFrame.new(at.Position) * st.root.CFrame.Rotation * V(side, 0.8, -d), color = FLAME, count = 2, size = 2.4, speed = 3, alpha = 0.8, life = 0.45, rise = 6 })
			end
		else
			jet(kit, mouth, nil, 0, dt)
		end
		local fire = burning and move == "ring" and typeof(spot) == "Vector3"
		kit.ringLight.Brightness = fire and 2.2 or 0
		if fire then
			kit.ring.CFrame = CFrame.new(spot)
			pour(kit.floor, 60, dt)
			for _, e in ipairs(kit.edge) do
				pour(e, 22, dt)
			end
		end
		if first("StrikeAt") then
			sound("CircusFire", move == "ring" and spot or mouth, move == "ring" and 0.85 or 1)
			if move == "ring" and typeof(spot) == "Vector3" then
				Fx.ring({ center = spot, r = 1, r1 = R.RING_R, width = 1.4, color = FLAME, core = HOT, life = 0.35 })
			end
		end
		if first("FinaleAt") then -- последний номер
			sound("BossGroan", mouth, 0.8)
			Fx.ring({ center = V(at.X, at.Y + 0.2, at.Z), r = 9, r1 = 1.5, width = 1.2, color = FLAME, core = HOT, life = 0.9 })
			Fx.ring({ center = V(at.X, at.Y + 0.2, at.Z), r = 1, r1 = 14, width = 1.4, color = EMBER, core = FLAME, life = 0.7, delay = 1.3 })
		end
		if attr("FinaleAt") then -- до конца боя факелы горят вдвое ярче
			torch *= 1.8
		end
		local die = attr("DieAt")
		torch *= die and math.clamp(1 - (srv - die) / 0.9, 0, 1) or 1
	end
	for name, f in pairs(kit.torches) do
		burnAt(f, bone(name) * TIPS[name], near and torch or math.min(torch, 0.5), srv, near and dt or 0)
	end
	kit.light.Brightness = (model and 0.8 or 1.7) * math.min(torch, 2.2) * (1 + 0.1 * math.sin(srv * 17 % 6.283) * math.sin(srv * 7.1 % 6.283))
end

------------------------------------------------------------------
-- Жонглёр
------------------------------------------------------------------
local BOMBS = { "BombA", "BombB", "BombC" }
local THROW, REGRAB = 1.06, 1.7 -- клип BombThrow: выпустил бомбу; к концу достал новую

local function bombKit(holder)
	local kit = { folder = Instance.new("Model"), flying = {} }
	kit.folder.Name = "CircusBombs"
	kit.folder.Parent = holder
	kit.fuses = {}
	for _, name in ipairs(BOMBS) do
		kit.fuses[name] = flame(kit.folder, 0.32)
	end
	return kit
end

local function juggler(st, srv, dt, at, bone, attr, first, near)
	local kit, model = st.kit, st.model
	kit.held = kit.held or {}
	local gone = attr("StrikeAt") and st.shown == "BombThrow" and st.shownAt >= THROW and st.shownAt < REGRAB
	local die = attr("DieAt")
	for _, name in ipairs(BOMBS) do
		kit.held[name] = kit.held[name] or prop("Circus_Bomb", kit.folder, BOMB)
		local r = Clips.rest("juggler")[name]
		local cf = bone(name) * CFrame.new(r[2], r[3], r[4])
		local on = not (gone and name == "BombA") and not (st.cue and st.cue.hide and st.cue.hide[name])
		put(kit.held[name], cf)
		shown(kit.held[name], on)
		burnAt(kit.fuses[name], cf * FUSE, on and not die and 1 or 0, srv, near and dt or 0)
	end
	if not model then
		return
	end
	if first("BlastAt") then
		local p = model:GetAttribute("BlastSpot")
		if typeof(p) == "Vector3" then
			CircusFx.blast(p, at.Y, 1)
		end
	end
	if first("StrikeAt") then
		sound("CityLaunch", at.Position, 1.5, 0.6)
	end
	-- бомбы в воздухе и на песке
	local alive = {}
	for _, b in ipairs(model.Parent and model.Parent:GetChildren() or {}) do
		local from, to, t0 = b:GetAttribute("From"), b:GetAttribute("To"), b:GetAttribute("At")
		if b.Name == "CircusBomb" and from and to and t0 then
			alive[b] = true
			local f = kit.flying[b]
			if not f then
				f = { fuse = flame(kit.folder, 0.6) }
				f.hint = hint(f.fuse.core)
				kit.flying[b] = f
			end
			f.mesh = f.mesh or prop("Circus_Bomb", kit.folder, FLY)
			local back = b:GetAttribute("BackAt")
			local a, z, k = from, to + V(0, 0.8, 0), (srv - t0) / R.BOMB_FLY
			if back then
				a, z, k = b:GetAttribute("Home"), b:GetAttribute("BackTo"), (srv - back) / R.BOMB_BACK
				if not f.back then -- отбили: звон и искры
					f.back = true
					Fx.sparks(a, HOT, 16, 24)
					Fx.light(a, HOT, 16, 0.3)
					sound("BossCrack", a, 1.6)
				end
			end
			local p = V(R.fly(a.X, a.Y, a.Z, z.X, z.Y, z.Z, k))
			f.hint.Enabled = not back and srv - t0 >= R.BOMB_HIT_FROM
			local spin = CFrame.Angles(-math.min(k, 1.15) * 7, 0, 0)
			if k >= 1 and not back then -- лежит, фитиль догорает: вздувается всё чаще
				local left = math.clamp((srv - t0 - R.BOMB_FLY) / R.BOMB_FUSE, 0, 1)
				local puff = 1 + 0.14 * left * math.abs(math.sin(left * left * 22))
				for i, q in ipairs(f.mesh or {}) do
					f.size = f.size or {}
					f.size[i] = f.size[i] or q[1].Size
					q[1].Size = f.size[i] * puff
				end
				if not f.landed then
					f.landed = true
					Fx.puffs({ at = to + V(0, 0.4, 0), color = Fx.DUST, count = 4, size = 2, speed = 5 })
					sound("BossStep", to, 1.7, 0.5)
				end
			end
			local course = CFrame.lookAt(Vector3.zero, V(z.X - a.X, 0, z.Z - a.Z) + V(0, 0, 1e-3))
			put(f.mesh, CFrame.new(p) * course * spin)
			burnAt(f.fuse, (CFrame.new(p) * course * spin) * (FUSE * FLY), 1.6, srv, near and dt or 0)
		end
	end
	for b, f in pairs(kit.flying) do
		if not alive[b] then
			f.fuse.core:Destroy()
			for _, q in ipairs(f.mesh or {}) do
				q[1]:Destroy()
			end
			kit.flying[b] = nil
		end
	end
end

------------------------------------------------------------------
-- Барабанщик
------------------------------------------------------------------
local TONGUES = 6 -- огней на ободе
local ROLL_AT, ROLL_OUT = 0.34, 1.2 -- клип HoopRoll: обруч в руках от и до
local BEAT = 0.25 -- удары клипа DrumBeat
local SKIN = V(0, 1.7, -2.45) -- верх барабана на песке

local function drumKit(holder)
	local kit = { folder = Instance.new("Model"), rolling = {} }
	kit.folder.Name = "CircusDrum"
	kit.folder.Parent = holder
	return kit
end

local function hoopOf(kit)
	local h = { tongues = {} }
	for i = 1, TONGUES do
		h.tongues[i] = flame(kit.folder, 0.8)
	end
	h.light = Instance.new("PointLight")
	h.light.Color, h.light.Range, h.light.Brightness, h.light.Shadows = GLOW, 12, 0, false
	h.light.Parent = h.tongues[1].core
	return h
end

local function hoopAt(kit, h, cf, level, srv, dt)
	h.mesh = h.mesh or prop("Circus_Hoop", kit.folder, HOOP)
	put(h.mesh, cf)
	shown(h.mesh, level > 0)
	for i, f in ipairs(h.tongues) do
		local a = i / TONGUES * 6.283
		burnAt(f, cf * V(0, math.sin(a) * R.HOOP_R, math.cos(a) * R.HOOP_R), level, srv, dt)
	end
	h.light.Brightness = 1.2 * level
end

local function drummer(st, srv, dt, at, bone, attr, first, near)
	local kit, model = st.kit, st.model
	if not model then
		return
	end
	kit.hoop = kit.hoop or hoopOf(kit)
	local r = Clips.rest("drummer").Hoop
	local cf = bone("Hoop") * CFrame.new(r[2], r[3], r[4])
	local held = st.shown == "HoopRoll" and st.shownAt >= ROLL_AT and st.shownAt < ROLL_OUT and not attr("DieAt")
	hoopAt(kit, kit.hoop, cf, held and math.clamp((st.shownAt - ROLL_AT) / 0.4, 0.1, 1) or 0, srv, near and dt or 0)

	-- барабан: каждый второй удар волной по песку, под ногами товарищей то же кольцо — видно, кого он торопит
	if st.shown == "DrumBeat" and model:GetAttribute("Drumming") then
		local n = math.floor(st.shownAt / BEAT)
		if n ~= st.beatN then
			st.beatN = n
			local p = CFrame.new(at.Position) * CFrame.Angles(0, st.yaw or 0, 0) * SKIN
			if near then
				sound("CircusDrum", p, n % 4 == 0 and 0.85 or 1, n % 2 == 0 and 1 or 0.6, 0.6)
			end
			if near and n % 2 == 0 then
				Fx.ring({ center = V(p.X, at.Y + 0.15, p.Z), r = 1.2, r1 = 6, width = 0.7, color = PATCHES[2], core = HOT, life = 0.45 })
				for _, m in ipairs(model.Parent and model.Parent:GetChildren() or {}) do
					local look = m:GetAttribute("Look")
					local root = (look == "fakir" or look == "juggler") and not m:GetAttribute("DieAt") and m:FindFirstChild("HumanoidRootPart")
					if root then
						Fx.ring({ center = V(root.Position.X, at.Y + 0.15, root.Position.Z), r = 2.8, r1 = 1.6, width = 0.45, color = PATCHES[2], core = HOT, life = 0.4 })
					end
				end
			end
		end
	end
	if first("StrikeAt") then
		sound("CityLaunch", at.Position, 1.2, 0.5)
	end

	-- обручи на песке: сервер шлёт место десять раз в секунду, между ними катим сами
	local alive = {}
	for _, w in ipairs(model.Parent and model.Parent:GetChildren() or {}) do
		local pos, course, t0 = w:GetAttribute("Pos"), w:GetAttribute("Course"), w:GetAttribute("At")
		if w.Name == "CircusHoop" and pos and course and t0 then
			alive[w] = true
			local h = kit.rolling[w]
			if not h then
				h = hoopOf(kit)
				h.pos, h.course, h.roll = pos, course, 0
				kit.rolling[w] = h
			end
			local ahead = V(math.sin(course), 0, -math.cos(course)) * R.HOOP_SPEED * math.clamp(srv - t0, 0, 0.3)
			local own = V(math.sin(h.course), 0, -math.cos(h.course)) * R.HOOP_SPEED * dt
			h.pos = (h.pos + own):Lerp(pos + ahead, math.min(1, dt * 10))
			local off = (course - h.course + math.pi) % (2 * math.pi) - math.pi
			h.course += off * math.min(1, dt * 10)
			h.roll += R.HOOP_SPEED / R.HOOP_R * dt
			hoopAt(kit, h, CFrame.new(h.pos.X, at.Y + R.HOOP_R, h.pos.Z) * CFrame.Angles(0, -h.course, math.clamp(-off * 0.8, -0.35, 0.35)) * CFrame.Angles(-h.roll, 0, 0), 1, srv, near and dt or 0)
			if near and srv >= (h.dustAt or 0) then
				h.dustAt = srv + 0.12
				Fx.puffs({ at = V(h.pos.X, at.Y + 0.3, h.pos.Z), color = Fx.DUST, count = 1, size = 1.4, speed = 2, alpha = 0.6 })
			end
		end
	end
	for w, h in pairs(kit.rolling) do
		if not alive[w] then
			Fx.puffs({ at = h.pos + V(0, 1.5, 0), color = SOOT, count = 3, size = 2, speed = 4 })
			for _, f in ipairs(h.tongues) do
				f.core:Destroy()
			end
			for _, q in ipairs(h.mesh or {}) do
				q[1]:Destroy()
			end
			kit.rolling[w] = nil
		end
	end
end

------------------------------------------------------------------
-- Каждый кадр
------------------------------------------------------------------
local ACTS = { fakir = { fakirKit, fakir }, juggler = { bombKit, juggler }, drummer = { drumKit, drummer } }

function CircusFx.also(st, srv, dt)
	local model = st.model
	if model and (model:GetAttribute("Waking") or not st.root) or next(st.actor.now) == nil then
		return -- на выходе вместо него показывают копию; в самый первый кадр позы ещё нет
	end
	local build, act = table.unpack(ACTS[st.actor.look])
	local at = st.ground
	if model then
		local pos = st.root.Position
		at = CFrame.new(pos.X, model:GetAttribute("FloorY") or pos.Y - st.height, pos.Z) * CFrame.Angles(0, st.yaw or 0, 0)
	end
	if not st.kit or not st.kit.folder.Parent then
		st.kit = build(model or st.holder)
	end
	local places = Clips.places(st.actor)
	local function attr(key)
		local v = model and model:GetAttribute(key)
		return type(v) == "number" and v or nil
	end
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
	act(st, srv, dt or 1 / 60, at, function(name)
		return at * (places[name] or CFrame.identity)
	end, attr, first, near)
end

-- Свои действия труппы, раньше общих
function CircusFx.choose(st, srv)
	local model, look = st.model, st.actor.look
	local function since(key, len)
		local at = model:GetAttribute(key)
		local ago = type(at) == "number" and srv - at
		return ago and ago >= 0 and ago < len and ago or nil
	end
	local stunned = srv < (model:GetAttribute("StunUntil") or 0)
	local bombed = stunned and since("BombedAt", R.BOMB_STUN)
	if bombed then -- своя же бомба прилетела обратно
		if look == "juggler" then
			return "BombDrop", 1.8 + bombed * 0.55, 0.08
		elseif look == "drummer" then
			return "DrumDuck", 1.8 + bombed * 0.55, 0.08
		end
		return "FakirDeath", 0.45 * math.sin(math.min(1, bombed / R.BOMB_STUN) * math.pi), 0.1
	end
	local finale = look == "fakir" and not model:GetAttribute("WindupAt") and since("FinaleAt", R.FINALE_TIME)
	if finale then
		return "FireEater", 0.6 + finale, 0.15
	elseif look == "drummer" and model:GetAttribute("Drumming") and not model:GetAttribute("WindupAt") then
		return "DrumBeat", srv % 1000, 0.18
	end
	return nil
end

return CircusFx
