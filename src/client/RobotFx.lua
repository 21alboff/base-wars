-- ModuleScript "RobotFx" -> StarterPlayerScripts.Client
-- Медный робот у игрока: лицо, вращение пилы, струя пара, волна молота, брызги металла, пар перегрева.
-- Только картинка: зоны и урон считает Server.Trials.Robot, формулы общие (Shared.RobotRules), время — его атрибуты
-- WindupAt, StrikeAt, WaveAt, LavaAt, OverheatAt, LandAt, MissAt, RoarAt. Зовёт BossStyles.robot (face, also).

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local R = require(Shared:WaitForChild("RobotRules"))
local Bank = require(Shared:WaitForChild("SoundBank"))
local Fx = require(script.Parent:WaitForChild("StrikeFx"))
local Players = game:GetService("Players")

local RobotFx = {}
local rgb = Color3.fromRGB
local STEAM, HOT, LAVA, SPARK = rgb(236, 232, 224), rgb(255, 236, 190), rgb(255, 104, 20), rgb(255, 190, 90)
local FAR = 110 -- дальше этого от камеры мелочь не рисуем
-- Сценка выхода, клип Unpack: { секунда, откуда вылетают искры } — ноги, пила, молот, шланг, ковш
local POPS = { { 1.0, Vector3.new(0, 1.6, -1.5) }, { 1.5, Vector3.new(4.2, 7.6, 0) }, { 1.75, Vector3.new(-4.2, 7.6, 0) }, { 2.0, Vector3.new(4.2, 4.8, 0) }, { 2.25, Vector3.new(-4.2, 4.8, 0) } }
local BUILD, WAKE = 2.6, 3.5 -- копит пар и просыпается
local PIPES = { Vector3.new(-2.6, 10.8, 1.9), Vector3.new(2.6, 10.8, 1.9) }

------------------------------------------------------------------
-- Лицо: второй слой клипов поверх тела
------------------------------------------------------------------
local SMIRK, SURPRISE = 1.35, 1.05
local BLINK, BLINK_EVERY, WINK, WINK_EVERY = 0.29, 3.7, 0.83, 4 -- каждый четвёртый раз вместо моргания подмигивает, глаза чередуются

function RobotFx.face(st, srv, name, t)
	local model = st.model
	local function since(key, len) -- сколько секунд назад это было; nil — давно или не было
		local at = model and model:GetAttribute(key)
		local ago = type(at) == "number" and srv - at
		return ago and ago >= 0 and ago < len and ago or nil
	end
	if name == "Roll" or name == "Unpack" then
		return nil -- на выходе лицо в самом клипе
	elseif name == "Death" then
		return "FaceDeath", t, 0.05
	elseif name == "Rage" then
		return "FaceRage", t, 0.1
	end
	local hot = since("OverheatAt", R.OVERHEAT)
	if hot then
		return "FaceSurprise", hot < R.OVERHEAT - 0.55 and math.min(hot, 0.5) or hot - R.OVERHEAT + 1.05, 0.1
	end
	local landed, missed = since("LandAt", SMIRK), since("MissAt", SURPRISE)
	if landed and not (missed and missed < landed) then
		return "FaceSmirk", landed, 0.1
	elseif missed then
		return "FaceSurprise", missed, 0.08
	end
	if model and model:GetAttribute("RoarAt") then
		return "FaceAngry", srv % 100, 0.25
	end
	local windup = since("WindupAt", 3)
	if windup then
		return "FaceNarrow", math.min(windup, 0.6), 0.12
	end
	local beat = srv % (BLINK_EVERY * WINK_EVERY * 2)
	local n, at = math.floor(beat / BLINK_EVERY), beat % BLINK_EVERY
	if n % WINK_EVERY == WINK_EVERY - 1 then
		if at < WINK then
			return n < WINK_EVERY and "FaceWinkL" or "FaceWinkR", at, 0.06
		end
	elseif at < BLINK then
		return "FaceBlink", at, 0.03
	end
	return nil
end

------------------------------------------------------------------
-- Рисунок ударов
------------------------------------------------------------------
-- Кольцо волны: идёт по песку с той же скоростью, что и на сервере
local function wave(center, delay)
	local life = (R.WAVE_R - R.HIT_R) / R.WAVE_SPEED
	for i, ring in ipairs({ { 1.7, HOT, 0.5 }, { 0.8, LAVA, 1.1 } }) do
		Fx.stroke({ n = Fx.isLite() and 10 or 18, flat = true, draw = 0.001, tail = 2, width = ring[1], color = ring[2], core = i == 1 and rgb(255, 250, 235) or nil, life = life, delay = delay, main = i == 1,
			f = function(s, k)
				local a, r = s * 2 * math.pi, R.wave(k * life)
				return center + Vector3.new(math.cos(a) * r, ring[3], math.sin(a) * r), Vector3.new(-math.sin(a), 0, math.cos(a)) * (r * 2 * math.pi)
			end })
	end
	for i = 0, 5 do -- пыль бежит за волной
		Fx.after(delay + i / 6 * life, function()
			local r = R.wave(i / 6 * life)
			for j = 1, Fx.n(8) do
				local a = (j + i * 0.4) / Fx.n(8) * 6.283
				Fx.puffs({ at = center + Vector3.new(math.cos(a) * r, 0.5, math.sin(a) * r), color = STEAM, count = 1, size = 2.2, speed = 3, alpha = 0.6, life = 0.6 })
			end
		end)
	end
	Fx.after(delay, function()
		Fx.light(center + Vector3.new(0, 3, 0), SPARK, 26, 0.4)
		Fx.sparks(center + Vector3.new(0, 0.6, 0), SPARK, 22, 26)
	end)
end

-- Струя пара: из сопла туда, где сейчас бьёт сервер
local function jet(at, t)
	local k = t / R.JET_TIME
	local a = math.rad(R.jetAngle(t))
	local from = at * Vector3.new(7.4 - 4.8 * k, 3.9, -2.3 - 3.3 * math.min(1, k * 1.4))
	local to = at * Vector3.new(math.sin(a) * R.JET_R, 1.6, -math.cos(a) * R.JET_R)
	Fx.blade({ a = from, b = to, width = 2.6, color = STEAM, core = rgb(255, 255, 255), life = 0.16, draw = 0.02, tail = 1 })
	-- края у песка: сюда струя достаёт на самом деле
	for _, side in ipairs({ -1, 1 }) do
		local e = a + side * math.rad(R.JET_HALF)
		local dir = Vector3.new(math.sin(e), 0, -math.cos(e))
		Fx.blade({ a = at * (dir * 5 + Vector3.new(0, 0.5, 0)), b = at * (dir * R.JET_R + Vector3.new(0, 0.5, 0)), width = 0.9, color = STEAM, life = 0.16, draw = 0.02, tail = 1 })
	end
	local across = at:VectorToWorldSpace(Vector3.new(math.cos(a), 0, math.sin(a)))
	for i = 1, Fx.n(8) do
		local s = (i - 0.5 + Fx.rand(-0.4, 0.4)) / Fx.n(8)
		local wide = s * R.JET_R * math.tan(math.rad(R.JET_HALF)) * 0.8
		Fx.puffs({ at = from:Lerp(to, s) + across * Fx.rand(-wide, wide), color = STEAM, count = 1, size = 1.4 + 4.2 * s, speed = 4, alpha = 0.75, life = 0.55 })
	end
end

local function lava(at, spots)
	local from = at * Vector3.new(R.LADLE_X, R.LADLE_Y, R.LADLE_Z)
	for _, p in ipairs(spots) do
		local top = math.max(from.Y, 5) + 5
		Fx.ribbon({ p0 = from, p1 = Vector3.new(from.X + (p.X - from.X) * 0.3, top, from.Z + (p.Z - from.Z) * 0.3), p2 = Vector3.new(from.X + (p.X - from.X) * 0.8, top, from.Z + (p.Z - from.Z) * 0.8), p3 = p,
			width = 1.5, color = LAVA, core = HOT, life = R.POOL_FLY + 0.12, draw = 0.8, tail = 0.4 })
		Fx.after(R.POOL_FLY, function()
			Fx.sparks(p + Vector3.new(0, 0.4, 0), LAVA, 16, 20)
			Fx.light(p + Vector3.new(0, 2, 0), LAVA, 18, 0.6)
			Fx.puffs({ at = p + Vector3.new(0, 1, 0), color = STEAM, count = 3, size = 3, speed = 5, alpha = 0.6 })
		end)
		for i = 1, math.floor(R.POOL_LIFE / 0.6) do -- лужа булькает
			Fx.after(R.POOL_FLY + i * 0.6, function()
				local a, r = Fx.rand(0, 6.28), Fx.rand(0, R.POOL_R * 0.8)
				Fx.sparks(p + Vector3.new(math.cos(a) * r, 0.3, math.sin(a) * r), LAVA, 3, 9)
			end)
		end
	end
end

-- Кольцо вот-вот дойдёт до героя: над ним знак прыжка. Сначала бледный, чтобы успеть заметить, в миг прыжка яркий
local WARN, JUMP = 0.95, 0.42 -- за сколько секунд до кольца появиться и стать ярким
local PALE = 0.55
local function jumpSign(model, hero)
	local cam = workspace.CurrentCamera
	local view = cam and cam.ViewportSize
	local gui = Instance.new("BillboardGui")
	gui.Name = "JumpSign"
	gui.Size = view and math.min(view.X, view.Y) <= 500 and UDim2.fromOffset(105, 52) or UDim2.fromOffset(150, 74) -- на телефоне не закрывает робота
	gui.StudsOffsetWorldSpace = Vector3.new(0, 5, 0)
	gui.AlwaysOnTop = true
	gui.Adornee = hero
	for i, row in ipairs({ { "▲", 0, 0.58 }, { "ПРЫГАЙ!", 0.56, 0.44 } }) do
		local label = Instance.new("TextLabel")
		label.Name = i == 1 and "Arrow" or "Word"
		label.BackgroundTransparency = 1
		label.Position, label.Size = UDim2.fromScale(0, row[2]), UDim2.fromScale(1, row[3])
		label.Font = Enum.Font.GothamBlack
		label.TextScaled = true
		label.Text = row[1]
		label.TextColor3 = HOT
		label.TextStrokeColor3 = rgb(60, 26, 8)
		label.Parent = gui
	end
	gui.Parent = hero
	-- робота убрали (бой кончился, ушли с Арены): дальше его никто не ведёт, знак гаснет вместе с ним
	model.AncestryChanged:Connect(function()
		if not model:IsDescendantOf(workspace) then
			gui:Destroy()
		end
	end)
	return gui
end

local function hideSign(st)
	if st.sign then
		st.sign:Destroy()
		st.sign = nil
	end
end

-- Каждый кадр. center — место удара, from — когда он будет или был по часам сервера, n — сколько волн
local function warn(st, srv, center, from, n)
	local player = Players.LocalPlayer
	local hero = player and player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local soon = nil
	for i = 1, hero and n or 0 do
		local d = hero.Position - center
		local left = R.waveIn(Vector3.new(d.X, 0, d.Z).Magnitude, srv - from - (i - 1) * R.WAVE_NEXT)
		if left and left <= WARN then
			soon = math.min(soon or left, left)
		end
	end
	if not soon or st.sign and st.sign.Parent ~= hero then
		hideSign(st)
	end
	if soon then
		st.sign = st.sign or jumpSign(st.model, hero)
		local pale = soon > JUMP and PALE or 0
		if st.signPale ~= pale or st.signOf ~= st.sign then
			st.signPale, st.signOf = pale, st.sign
			for _, label in ipairs(st.sign:GetChildren()) do
				label.TextTransparency, label.TextStrokeTransparency = pale, pale
			end
		end
	end
end

local function sound(name, p, pitch)
	Bank.at(name, p, { near = 30, life = 1.6, fade = 0.2, pitch = pitch, important = true })
end

-- Выход из ворот: шар катится в пыли и искрах, потом из него с лязгом выскакивают ноги и руки, пар копится и вырывается
local function stage(st, srv)
	local at, t = st.ground, st.shownAt
	if st.shown == "Roll" then
		if srv >= (st.puffAt or 0) then
			st.puffAt = srv + 0.06
			Fx.puffs({ at = at * Vector3.new(Fx.rand(-2, 2), 0.6, 2.5), color = rgb(206, 176, 132), count = 2, size = 3, speed = 5, alpha = 0.7 })
			Fx.sparks(at * Vector3.new(Fx.rand(-1.5, 1.5), 0.3, 1), SPARK, 2, 12)
		end
		return
	elseif st.shown ~= "Unpack" then
		return
	end
	local before = st.stageAt or -1
	st.stageAt = t
	for _, p in ipairs(POPS) do
		if before < p[1] and t >= p[1] then
			Fx.sparks(at * p[2], SPARK, 14, 20)
			Fx.puffs({ at = at * p[2], color = STEAM, count = 3, size = 2, speed = 7, alpha = 0.7, life = 0.6 })
		end
	end
	if before < WAKE and t >= WAKE then
		Fx.light(at * Vector3.new(0, 7, -5), HOT, 30, 0.6)
		for _, p in ipairs(PIPES) do
			for i = 0, 5 do
				Fx.after(i * 0.07, function()
					Fx.puffs({ at = at * p, color = STEAM, count = 3, size = 3.4, speed = 5, rise = 16, alpha = 0.85, life = 1 })
				end)
			end
		end
	end
	if t >= BUILD and srv >= (st.puffAt or 0) then
		st.puffAt = srv + (t < WAKE and 0.09 or 0.35)
		for _, p in ipairs(PIPES) do
			Fx.puffs({ at = at * p, color = STEAM, count = 1, size = t < WAKE and 1 + 1.6 * (t - BUILD) or 1.6, speed = 2.5, rise = 8, alpha = 0.7, life = 0.8 })
		end
	end
end

-- Каждый кадр: пила, пар и всё, что началось с прошлого кадра. На выходе из ворот (нет st.model) крутится пила и идёт сценка (stage)
function RobotFx.also(st, srv, dt)
	local model = st.model
	local function attr(key)
		local v = model and model:GetAttribute(key)
		return type(v) == "number" and v or nil
	end
	local move = model and model:GetAttribute("Move")
	local windup, strike = attr("WindupAt"), attr("StrikeAt")
	local sawing = move == "saw" and (windup or strike and srv - strike < 0.8)
	local dead, hot = attr("DieAt"), attr("OverheatAt")
	hot = hot and srv >= hot and srv - hot < R.OVERHEAT
	local want = dead and 0 or hot and 1.5 or sawing and 34 or (st.shown == "AttackSaw") and 22 or 5 -- скорость пилы, рад/с
	st.spin = (st.spin or 5) + (want - (st.spin or 5)) * math.min(1, dt * 5)
	st.turn = ((st.turn or 0) + st.spin * dt) % (2 * math.pi)
	st.actor.also.Saw = CFrame.Angles(0, 0, st.turn)
	st.actor.also.Body = hot and CFrame.Angles(math.rad(-7), 0, math.rad(2.5) * math.sin(srv * 9)) or nil -- обмяк и дрожит
	if not model and st.ground then
		return stage(st, srv)
	end
	if not model or not st.root or dead then
		hideSign(st)
		return
	end

	local pos = st.root.Position
	local floor = attr("FloorY") or pos.Y - st.height
	local at = CFrame.new(pos.X, floor, pos.Z) * CFrame.Angles(0, st.yaw or 0, 0)
	local cam = workspace.CurrentCamera
	local near = not cam or (cam.CFrame.Position - pos).Magnitude < FAR
	st.did = st.did or {}
	local function first(key, late) -- один раз на каждое новое значение атрибута; опоздавшее пропускаем
		local v = attr(key)
		if v and v ~= st.did[key] and srv >= v then
			st.did[key] = v
			return srv - v < (late or 0.5)
		end
		return false
	end

	if first("WindupAt") and near then
		if move == "saw" then
			sound("BossGrind", pos, 1.7)
		elseif move == "steam" then
			sound("BossSnort", pos, 0.8)
		end
	end
	if first("StrikeAt") and near then
		if move == "steam" then
			sound("BossSnort", pos, 0.55)
		elseif move == "saw" then
			for i = 0, 3 do
				Fx.after(i * 0.06, function()
					local a = math.rad(70 - i * 26)
					Fx.sparks(at * Vector3.new(math.sin(a) * 8.5, 3.6, -math.cos(a) * 8.5), SPARK, 9, 22)
				end)
			end
		end
	end
	local waveAt, spot = attr("WaveAt"), model:GetAttribute("WaveSpot")
	if move == "hammer" and windup then
		warn(st, srv, at * Vector3.new(R.HIT_X, 0, R.HIT_Z), windup + (attr("WindupLen") or 1), 1)
	elseif waveAt and typeof(spot) == "Vector3" then
		warn(st, srv, spot, waveAt, attr("WaveCount") or 1)
	else
		hideSign(st)
	end
	if first("WaveAt") then
		local center = model:GetAttribute("WaveSpot")
		if typeof(center) == "Vector3" then
			for i = 1, attr("WaveCount") or 1 do
				wave(center, (i - 1) * R.WAVE_NEXT)
			end
		end
	end
	if first("LavaAt") then
		local spots = {}
		for x, y, z in string.gmatch(model:GetAttribute("LavaSpots") or "", "([^,;]+),([^,;]+),([^,;]+)") do
			table.insert(spots, Vector3.new(tonumber(x), tonumber(y), tonumber(z)))
		end
		lava(at, spots)
	end
	if not near then
		return
	end
	if first("OverheatAt") then
		sound("BossGroan", pos, 1.5)
		st.puffAt = srv
	end
	if move == "steam" and not windup and strike and srv >= strike and srv - strike <= R.JET_TIME then
		if srv >= (st.jetAt or 0) then
			st.jetAt = srv + 0.05
			jet(at, srv - strike)
		end
		return
	elseif srv < (st.puffAt or srv) then
		return
	elseif hot or attr("RoarAt") then -- перегрелся: валит из труб; в ярости дымит всё время
		st.puffAt = srv + (hot and 0.09 or 0.3)
		for _, p in ipairs(PIPES) do
			Fx.puffs({ at = at * p, color = STEAM, count = 1, size = hot and 2.6 or 1.8, speed = 3, alpha = 0.7, life = 1, rise = hot and 12 or 7 })
		end
	else
		st.puffAt = srv + 1.1
		Fx.puffs({ at = at * PIPES[1], color = STEAM, count = 1, size = 1.3, speed = 1.5, alpha = 0.5, rise = 5 })
	end
end

return RobotFx
