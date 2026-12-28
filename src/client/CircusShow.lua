-- ModuleScript "CircusShow" -> StarterPlayerScripts.Client
-- Выход цирковой труппы (видео cirk-vyhod-i-boy.mp4, ilias: «Да, ставь»): фальшивый марш в темноте, тощий гоблин
-- кланяется, а луч светит мимо; толстый на моноцикле роняет бомбу, она катится в ворота; взрыв; факир выходит из дыма,
-- втягивает огонь со всего песка и выдыхает в камеру; из огня складывается имя. Только картинка: труппа в это время
-- ждёт на своих местах (TrialBoss прячет её и двигает копии).
--
-- Время t — секунды от выхода из ворот, те же, что в музыке BossCircus и в tripo/skripty/cirk_film.py: музыка и звуки
-- (барабан, взрыв, огонь) записаны одной дорожкой, поэтому здесь звуков почти нет. Место — рамка stage: песок в 20 стадах
-- перед воротами, перёд −Z, к героям.
--
--   CircusShow.stage(at)              — рамка по рамке арены
--   CircusShow.place(look, t)         — место артиста в рамке
--   CircusShow.clip(look, t)          — имя клипа, его секунда, плавность
--   CircusShow.camera(t, calm)        — глаз, точка взгляда, угол
--   CircusShow.dark(t)                — темно ли ещё на арене
--   CircusShow.new(stage, parent), .step(show, t, dt, puppets, feel), .destroy(show)

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Map = require(Shared:WaitForChild("ArenaMap"))
local Circus = require(script.Parent:WaitForChild("CircusFx"))
local Fx = require(script.Parent:WaitForChild("StrikeFx"))

local Show = {}
local V = Vector3.new
local clamp, sin, abs, exp = math.clamp, math.sin, math.abs, math.exp

Show.BOOM, Show.EATER, Show.FIGHT = 8.5, 11.28, 17.5
Show.INHALE, Show.EXHALE = { 12.18, 13.08 }, { 14, 15.35 }
local DEEP = 20 -- ворота стоят в стольких стадах за рамкой

local function smooth(a, b, t)
	local k = clamp((t - a) / (b - a), 0, 1)
	return k * k * (3 - 2 * k)
end

function Show.stage(at)
	return at * CFrame.new(0, 0, Map.GATE.Z - DEEP)
end

------------------------------------------------------------------
-- Где кто стоит и что делает
------------------------------------------------------------------
-- { секунда, x, z, поворот в градусах, ровно ли идёт до следующей точки }
local PATHS = {
	fakir = { { 0, 0, 40, 0 }, { 8.4, 0, 40, 0 }, { 8.5, 0, 22, 0 }, { 9, 0, 17.2, 0, true }, { 11.28, 0, 4.7, 0 } },
	juggler = { { 0, -2.2, 38, 0 }, { 3.2, -2, 33, 0 }, { 4.6, -1.5, 21.5, 0, true }, { 5.9, -1.2, 11, 16, true }, { 7, -4.9, 5.2, 8 }, { 17.5, -5.4, 5, 0 } },
	drummer = { { 0, 1.2, 33.8, 0, true }, { 2, 1.2, 20.6, 0, true }, { 4.45, 4.9, 4.5, 0 }, { 5, 4.9, 4.5, 0 }, { 17.5, 5.4, 4.5, 0 } },
}
local function path(look, t)
	local list = PATHS[look]
	if t <= list[1][1] then
		return list[1][2], list[1][3], list[1][4]
	end
	for i = 1, #list - 1 do
		local a, b = list[i], list[i + 1]
		if t < b[1] then
			local k = (t - a[1]) / (b[1] - a[1])
			k = a[5] and k or k * k * (3 - 2 * k)
			return a[2] + (b[2] - a[2]) * k, a[3] + (b[3] - a[3]) * k, a[4] + (b[4] - a[4]) * k
		end
	end
	local last = list[#list]
	return last[2], last[3], last[4]
end
function Show.place(look, t)
	local x, z, yaw = path(look, t)
	return CFrame.new(x, 0, z) * CFrame.Angles(0, math.rad(yaw), 0)
end

-- { секунда, клип, скорость, с какой секунды клипа }
local CLIPS = {
	fakir = { { 0, "FakirIdle", 1, 0 }, { 9, "FakirWalk", 1.02, 0 }, { 11.28, "FireEater", 1, 0.5 }, { 17.4, "FakirIdle", 1, 0 } },
	juggler = { { 0, "RideJuggle", 1, 0 }, { 7, "BombDrop", 1.15, 0 }, { 9.9, "RockJuggle", 1, 0 } },
	drummer = { { 0, "DrumMarch", 1.9, 0 }, { 4.45, "DrumBow", 1, 0 }, { 6.4, "DrummerIdle", 1, 0 }, { 7, "DrumDuck", 1.15, 0 }, { 9.9, "DrummerIdle", 1, 0 } },
}
function Show.clip(look, t)
	local list = CLIPS[look]
	local now = list[1]
	for _, c in ipairs(list) do
		now = t >= c[1] and c or now
	end
	return now[2], math.max(0, t - now[1]) * now[3] + now[4], 0.28
end

------------------------------------------------------------------
-- Камера
------------------------------------------------------------------
local WIDE = 1.7 -- на экране уже такого отношения сторон угол шире
local function shake(t, since, power, fade)
	return t > since and V(sin(t * 91), sin(t * 103 + 2), sin(t * 77 + 1)) * (power * exp(-(t - since) * fade)) or Vector3.zero
end
local function mix(a, b, k)
	return a:Lerp(b, k)
end
function Show.camera(t, calm)
	local jolt = calm and Vector3.zero or shake(t, Show.BOOM, 0.9, 3)
	local dx, dz = path("drummer", t)
	local _, fz = path("fakir", t)
	if t < 2 then -- закрытые створки, под ними мечется луч
		local k = calm and 1 or smooth(-1, 2.2, t)
		return V(-3.5 + 2 * k, 3.6, -3 + 3.5 * k), V(0, 8.6 - 2.2 * k, DEEP), 44, WIDE
	elseif t < 4.45 then -- тощий марширует, камера пятится
		local k = calm and 1 or smooth(2, 4.45, t)
		return mix(V(1, 2.6, 0.5), V(1.8, 4.2, -10.5), k), V(dx - 0.5 * k, 4.6 - 0.9 * k, dz), 40, WIDE
	elseif t < 7 then -- кланяется, а луч уходит к моноциклу
		local k = calm and (t < 6 and 0 or 1) or smooth(5.4, 6.9, t)
		return mix(V(1.8, 4.2, -10.5), V(0.4, 4.6, -13.5), k), mix(V(4.4, 3.7, 4.5), V(-0.4, 3.7, 5), k), 40, WIDE
	elseif t < Show.BOOM + 1 then -- бомба катится в ворота
		local k = calm and 1 or smooth(7, 8.3, t)
		return mix(V(-2.6, 3, -7.5), V(-0.4, 2.6, -7), k) + jolt, mix(V(-2, 2.9, 5), V(0, 3.4, 14), k) + jolt, 46 - 6 * k, WIDE
	elseif t < Show.EATER then -- из дыма идёт факир
		local k = calm and 1 or smooth(9.4, Show.EATER, t)
		return mix(V(-0.5, 2.2, -6), V(1.8, 3.2, -8.5), k) + jolt, V(0, 5.2 + 1.2 * k, fz) + jolt, 38 - 4 * k, WIDE
	elseif t < Show.EXHALE[1] - 0.75 then -- втягивает огонь
		local k = calm and 1 or smooth(Show.EATER, Show.INHALE[2] + 0.3, t)
		return mix(V(-3.2, 5.2, fz - 10.5), V(-2.2, 6.6, fz - 7.8), k), V(0, 7.2 + 0.8 * k, fz), 38, WIDE
	elseif t < Show.EXHALE[2] + 0.02 then -- выдох прямо в камеру
		local k = calm and 1 or smooth(Show.EXHALE[1] - 0.75, Show.EXHALE[1], t)
		return V(-0.15, 6.7, fz - 10.5 + 0.8 * k), V(0, 7.3, fz), 32, WIDE
	end
	local k = calm and 1 or smooth(Show.EXHALE[2], Show.FIGHT, t) -- вся труппа, над ней имя
	return V(1, 4, -16 - 1.5 * k), V(0, 7.3, 4.5), 46, WIDE
end

function Show.dark(t)
	return t < Show.EXHALE[1]
end

------------------------------------------------------------------
-- Бомба, луч, огни
------------------------------------------------------------------
local BALL = 0.8 -- радиус катящейся бомбы: крупнее, чем в руках, её должно быть видно
local FROM = 7 -- выскользнула
-- Место бомбы и сколько она прокатилась; nil — ещё в руках или уже взорвалась
function Show.bomb(t)
	if t < FROM or t >= Show.BOOM then
		return nil
	end
	local u = t - FROM
	local x = -3.6 + 3 * smooth(0.3, 1.5, u)
	local z = 3.9 + 17.6 * clamp((u - 0.42) / 1.08, 0, 1) ^ 0.9
	local v = u - 0.42
	local y = v < 0 and math.max(BALL, 4 + u - 22 * u * u) or BALL + math.max(0, 1.1 * abs(sin(v * 6.5)) * exp(-v * 3.2))
	return V(x, y, z), (z - 3.9) / BALL
end

-- Куда светит луч и как ярко: всё время мимо того, кто кланяется
local LAMP = V(3, 17, -28)
function Show.beam(t)
	local gate = V(-6 * sin(4), 3, DEEP - 1.2)
	local p
	if t < 2 then
		p = V(-6 * sin(t * 1.7 + 0.6), 5 + 2 * sin(t * 2.3), DEEP - 1.2)
	elseif t < 4.3 then
		local x, z = path("drummer", t)
		p = gate:Lerp(V(x - 1, 1.5, z - 0.5):Lerp(V(-1.2, 0, 3), smooth(3.5, 4.3, t)), smooth(2, 2.5, t))
	elseif t < 6 then
		p = V(-1.2, 0, 3)
	else
		local x, z = path("juggler", t)
		p = V(-1.2, 0, 3):Lerp(V(x, 1.5, z - 0.3), smooth(5.75, 6.5, t))
	end
	local on = smooth(0.15, 0.3, t)
	if t >= Show.BOOM then -- лампа моргает и гаснет
		on = (t > Show.BOOM + 0.35 or math.floor((t - Show.BOOM) * 24) % 2 == 1) and 0 or 0.7
	end
	return p, on
end

local EMBERS = {} -- очаги на песке после взрыва: x, z, размер
do
	local rng = Random.new(28)
	for i = 1, 16 do
		EMBERS[i] = { rng:NextNumber(-9, 9), rng:NextNumber(6.5, 15), rng:NextNumber(0.45, 1) }
	end
end
Show.EMBERS = EMBERS

local function ghost(name, shape, size, color, parent)
	local p = Instance.new("Part")
	p.Name, p.Shape = name, shape
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	p.Material = Enum.Material.Neon
	p.Size, p.Color, p.Transparency = size, color, 1
	p.CFrame = CFrame.new(0, -500, 0)
	p.Parent = parent
	return p
end

function Show.new(stage, parent)
	local folder = Instance.new("Folder")
	folder.Name = "CircusShow"
	local s = { stage = stage, folder = folder, done = {}, embers = {}, last = -1 }
	-- прожектор: сам свет, видимый столб и пятно на песке
	s.lamp = ghost("CircusLamp", Enum.PartType.Ball, Vector3.one, Circus.HOT, folder)
	s.spot = Instance.new("SpotLight")
	s.spot.Color, s.spot.Range, s.spot.Angle, s.spot.Brightness, s.spot.Shadows = Color3.fromRGB(255, 236, 196), 60, 15, 0, true
	s.spot.Face = Enum.NormalId.Front
	s.spot:SetAttribute("KeepInLite", true) -- кроме него на арене темно
	s.spot.Parent = s.lamp
	s.pool = ghost("CircusPool", Enum.PartType.Cylinder, V(0.1, 5.4, 5.4), Color3.fromRGB(255, 236, 196), folder)
	local a, b = Instance.new("Attachment"), Instance.new("Attachment")
	a.Parent, b.Parent = s.lamp, s.pool
	s.shaft = Instance.new("Beam")
	s.shaft.Attachment0, s.shaft.Attachment1 = a, b
	s.shaft.Width0, s.shaft.Width1, s.shaft.FaceCamera, s.shaft.Segments = 0.8, 5, true, 1
	s.shaft.LightEmission, s.shaft.LightInfluence = 1, 0
	s.shaft.Color = ColorSequence.new(Color3.fromRGB(255, 236, 196))
	s.shaft.Transparency = NumberSequence.new(0.86, 0.95)
	s.shaft.Enabled = false
	s.shaft.Parent = s.lamp
	-- общий свет огня на песке
	s.glow = ghost("CircusGlow", Enum.PartType.Ball, Vector3.one, Circus.FLAME, folder)
	s.fire = Instance.new("PointLight")
	s.fire.Color, s.fire.Range, s.fire.Brightness, s.fire.Shadows = Circus.GLOW, 48, 0, false
	s.fire:SetAttribute("KeepInLite", true)
	s.fire.Parent = s.glow
	folder.Parent = parent
	return s
end

local function once(s, key, t, at, fn)
	if s.last < at and t >= at and not s.done[key] then
		s.done[key] = true
		if t - at < 0.4 then
			fn()
		end
	end
end

-- puppets — копии артистов: { [облик] = состояние BossPuppet }; feel(имя, …) — толчки камеры
function Show.step(s, t, dt, puppets, feel)
	local stage = s.stage
	-- прожектор
	local aim, on = Show.beam(t)
	local lamp = stage * LAMP
	local target = stage * aim
	s.lamp.CFrame = CFrame.lookAt(lamp, target)
	s.spot.Brightness = 14 * on
	s.shaft.Enabled = on > 0
	s.pool.CFrame = CFrame.new(target.X, stage.Y + 0.1, target.Z) * CFrame.Angles(0, 0, math.rad(90))
	s.pool.Transparency = on > 0 and aim.Z < DEEP - 1.5 and 1 - 0.28 * on or 1

	-- бомба катится в ворота
	local p, turn = Show.bomb(t)
	if p then
		s.ball = s.ball or Circus.bomb(s.folder, BALL / 0.46)
		Circus.roll(s.ball, stage * CFrame.new(p) * CFrame.Angles(turn, 0, 0), t, dt)
	elseif s.ball then
		Circus.unbomb(s.ball)
		s.ball = nil
	end
	once(s, "boom", t, Show.BOOM, function()
		local at = stage * V(0.6, 0, DEEP + 0.5)
		Circus.blast(at + V(0, 1, 0), stage.Y, 2.2, true)
		feel("Rumble", 1, 0.7)
		feel("Kick", 0, 2, 10)
		for i = 1, Fx.n(10) do -- дым валит из ворот и стелется к героям
			Fx.after(i * 0.14, function()
				Fx.puffs({ at = stage * V(Fx.rand(-6, 6), Fx.rand(1, 6), DEEP - Fx.rand(0, 7)), color = Color3.fromRGB(92, 78, 74), count = 3, size = 7, speed = 5, alpha = 0.6, life = 2.2, rise = 1.2 })
			end)
		end
	end)

	-- огни на песке: горят после взрыва, на вдохе улетают факиру в рот
	local lit = smooth(Show.BOOM + 0.1, Show.BOOM + 0.6, t) * (1 - smooth(Show.INHALE[1], Show.INHALE[2], t))
	local mouth = stage * Show.place("fakir", t) * V(0, 8.7, -0.8)
	if lit > 0 and t >= (s.lickAt or 0) then
		s.lickAt = t + 0.07
		for _ = 1, Fx.n(4) do
			local e = EMBERS[math.floor(Fx.rand(1, #EMBERS + 0.999))]
			Fx.puffs({ at = stage * V(e[1] + Fx.rand(-0.3, 0.3), 0.5, e[2]), color = Circus.FLAME, count = 1, size = 2.2 * e[3], speed = 1.5, alpha = 0.85 * lit, life = 0.5, rise = 7 })
		end
	end
	for i, e in ipairs(EMBERS) do
		once(s, "sip" .. i, t, Show.INHALE[1] + (i - 1) / #EMBERS * 0.7, function()
			local a = stage * V(e[1], 0.5, e[2])
			Fx.ribbon({ p0 = a, p1 = a + V(0, 5, 0), p2 = mouth + stage:VectorToWorldSpace(V(e[1] > 0 and 4 or -4, 1, -2)), p3 = mouth, width = 0.8, color = Circus.FLAME, core = Circus.HOT, life = 0.5 })
		end)
	end
	-- выдох освещает всю арену и оседает
	local heat = smooth(Show.EXHALE[1], Show.EXHALE[1] + 0.12, t) * (1 - smooth(Show.EXHALE[2] - 0.1, Show.EXHALE[2] + 0.5, t))
	s.glow.CFrame = stage * CFrame.new(0, 5, heat > 0 and -1 or 9)
	s.fire.Brightness = 2.2 * lit + 2.5 * heat
	once(s, "exhale", t, Show.EXHALE[1], function()
		feel("Rumble", 0.7, 1.2)
		feel("Kick", 0, 1.5, 8)
	end)

	-- артисты: огонь на факелах и бомбы в руках
	for look, st in pairs(puppets) do
		st.cue = st.cue or {}
		if look == "fakir" then
			local sip = smooth(Show.INHALE[1], Show.INHALE[2], t) * (1 - smooth(Show.EXHALE[2], Show.EXHALE[2] + 0.5, t))
			st.cue.torch = t < Show.BOOM and 0 or 1 - 0.85 * sip
			local blows = t >= Show.EXHALE[1] and t < Show.EXHALE[2]
			local eye = Show.camera(t, true)
			st.cue.jet = blows and (stage * eye - mouth).Unit or nil
		elseif look == "juggler" then
			st.cue.hide = t >= FROM and t < 9.9 and { BombA = true } or nil
		end
	end
	-- имя складывается из огня
	if t >= 15.05 and t < 16.3 and t >= (s.writeAt or 0) then
		s.writeAt = t + 0.05
		local k = (t - 15.05) / 1.25
		for row = 0, 1 do
			Fx.puffs({ at = stage * V(6.5 - 13 * k + Fx.rand(-1, 1), 13.2 - 2.2 * row, 3.6), color = Circus.FLAME, count = 2, size = 2.2, speed = 2, alpha = 0.8, life = 0.5, rise = 6 })
		end
	end
	s.last = t
end

function Show.destroy(s)
	if s.ball then
		Circus.unbomb(s.ball)
	end
	s.folder:Destroy()
end

return Show
