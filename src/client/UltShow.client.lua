-- LocalScript "UltShow" -> StarterPlayerScripts.Client
-- Ультимейты, где рядом с героем кто-то ещё (решения ilias 27.12): «Костяной исполин» и «Танец теней».
-- Считает всё сервер (Heroes/Skills): где исполин и что делает (деталь BoneGiant), кого ударила тень (детали с подписью
-- rogue.R.A.hit и .cut). Здесь тела: исполин из модели Ult_BoneGiant и тени, слепки тела Лиходея (HeroGhost).
-- Сами удары и пламя — SkillShow.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local HeroGhost = require(script.Parent:WaitForChild("HeroGhost"))
local LiteMode = require(script.Parent:WaitForChild("LiteMode"))
local Show = require(script.Parent:WaitForChild("SkillShow"))
local Fx = require(script.Parent:WaitForChild("StrikeFx"))
local UltBody = require(script.Parent:WaitForChild("UltBody"))

local GIANT = Config.HeroClasses.necro.R.A
local DANCE = Config.HeroClasses.rogue.R.A
local DISTANCE = 260 -- дальше от камеры не рисуем
local LATE = 0.5 -- событие движения старше этого не показываем: подошли посреди удара
local FELT = 45 -- на таком расстоянии от камеры земля ещё дрожит

local folder = Instance.new("Folder")
folder.Name = "UltBodies"
folder.Parent = workspace
UltBody.keepWarm("Ult_BoneGiant", "necro", folder)

local function far(pos)
	local cam = workspace.CurrentCamera
	return not cam or (cam.CFrame.Position - pos).Magnitude > DISTANCE
end

local function shake(pos, power, time)
	local cam = workspace.CurrentCamera
	local d = cam and (cam.CFrame.Position - pos).Magnitude or FELT
	local feel = workspace:FindFirstChild("CombatFeel")
	local rumble = feel and feel:FindFirstChild("Rumble")
	if rumble and d < FELT then
		rumble:Fire(power * (1 - d / FELT * 0.6), time)
	end
end

------------------------------------------------------------------
-- Костяной исполин
------------------------------------------------------------------
local giants = {} -- [деталь BoneGiant] = { body, cf, act, at, seen }

-- Точка на земле: столько вперёд и вправо от исполина
local function spot(g, ahead, side)
	return Fx.ground(g.cf * Vector3.new(side, 2, -ahead))
end
local function crack(ahead, side, r, n, power)
	return function(g)
		local at = spot(g, ahead, side)
		Show.play("necro.R.A.crack", { who = g.who, center = at, r = r, n = n })
		shake(at, power, 0.15)
	end
end
-- Что происходит посреди движения: { секунда, что }. Секунды сняты с клипов в BossClipData/bonegiant
local MOMENTS = {
	Rise = {
		{ 0.16, crack(1.5, 1.7, 1.8, 7, 0.15) }, { 0.34, crack(1.5, -1.7, 1.8, 7, 0.15) }, -- кулаки пробили землю
		{ 0.62, crack(2.6, 3.8, 2, 5, 0.12) }, { 0.78, crack(2.6, -3.8, 2, 5, 0.12) }, { 0.95, crack(0, 0, 4.2, 10, 0.3) },
		{ 2.02, function(g)
			Show.play("necro.R.A.roar", { who = g.who, at = g.cf * Vector3.new(0, 8.4, -0.6) })
			shake(g.cf.Position, 0.4, 0.5)
		end },
	},
	Walk = { { 0.05, crack(2.2, -2, 1.5, 2, 0.1) }, { 0.55, crack(2.2, 2, 1.5, 2, 0.1) } },
	Slam = { { GIANT.slam.at, function(g)
		local at = spot(g, GIANT.slam.ahead, 0)
		Show.play("necro.R.A.slam", { who = g.who, center = at, r = GIANT.slam.radius })
		shake(at, 0.6, 0.35)
	end } },
	Sweep = { { GIANT.sweep.at - 0.08, function(g)
		Show.play("necro.R.A.sweep", { who = g.who, cf = g.cf * CFrame.new(0, 4, 0), r = GIANT.sweep.radius })
		shake(g.cf.Position, 0.25, 0.2)
	end } },
	Sink = {
		{ 0.6, function(g)
			Show.play("necro.R.A.end", { who = g.who, center = spot(g, 0, 0), r = 6 })
		end },
		{ 1.15, crack(1.5, 0, 3.6, 8, 0.25) },
	},
}
local LOOP = { Walk = true, Idle = true }

-- Простое тело, пока настоящая модель не приехала: без него видны были бы только трещины и урон
local PLAIN = { -- имя, размер, место над подошвой
	{ "Head", Vector3.new(2, 2.2, 2), CFrame.new(0, 8.6, -0.8) },
	{ "Chest", Vector3.new(4.4, 3.2, 2.6), CFrame.new(0, 6.2, 0) },
	{ "Hips", Vector3.new(2.6, 1.4, 1.8), CFrame.new(0, 3.9, 0) },
	{ "ArmR", Vector3.new(1.3, 5, 1.3), CFrame.new(3, 4.9, -0.4) },
	{ "ArmL", Vector3.new(1.3, 5, 1.3), CFrame.new(-3, 4.9, -0.4) },
	{ "LegR", Vector3.new(1.3, 3.4, 1.4), CFrame.new(1, 1.7, 0) },
	{ "LegL", Vector3.new(1.3, 3.4, 1.4), CFrame.new(-1, 1.7, 0) },
}
local BONE = Color3.fromRGB(214, 206, 184)
local Plain = {}
Plain.__index = Plain
function Plain.new()
	local model = Instance.new("Model")
	model.Name = "PlainGiant"
	local parts = {}
	for i, p in ipairs(PLAIN) do
		local part = Instance.new("Part")
		part.Name, part.Size, part.Color, part.Material = p[1], p[2], BONE, Enum.Material.Slate
		part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = true, false, false, false, false
		part.Parent = model
		parts[i] = part
	end
	model.Parent = folder
	return setmetatable({ model = model, parts = parts, plain = true, tryAt = os.clock() + 1 }, Plain)
end
function Plain:show(at, act, t)
	local deep = act == "Rise" and 1 - math.clamp(t / GIANT.rise, 0, 1) or act == "Sink" and math.clamp(t / GIANT.sink, 0, 1) or 0
	local move = act == "Slam" and GIANT.slam or act == "Sweep" and GIANT.sweep
	local lift = move and (t < move.at and t / move.at or math.max(0, 1 - (t - move.at) / 0.15)) or 0
	for i, p in ipairs(PLAIN) do
		local cf = p[3]
		if string.sub(p[1], 1, 3) == "Arm" then -- руки поднимаются от плеча и падают в миг удара
			cf = CFrame.new(cf.X, 7.2, 0) * CFrame.Angles(lift * 2.6, 0, 0) * CFrame.new(0, -2.3, -0.4)
		elseif act == "Walk" and string.sub(p[1], 1, 3) == "Leg" then
			cf *= CFrame.new(0, 0, math.sin(t * 2 * math.pi) * (cf.X > 0 and 0.8 or -0.8))
		end
		self.parts[i].CFrame = at * CFrame.new(0, -10 * deep, 0) * cf
	end
end
function Plain:length()
	return math.huge
end
function Plain:destroy()
	self.model:Destroy()
end

local function stepGiant(part, g, dt, now)
	local act = part:GetAttribute("Act")
	if not act then
		return
	end
	local t = math.max(0, now - (part:GetAttribute("ActAt") or now))
	g.cf = g.cf and g.cf:Lerp(part.CFrame, 1 - math.exp(-12 * dt)) or part.CFrame -- сервер двигает его десять раз в секунду
	if g.act ~= act or g.actAt ~= part:GetAttribute("ActAt") then
		g.act, g.actAt, g.seen = act, part:GetAttribute("ActAt"), math.max(0, t - LATE)
	end
	local shown = not far(g.cf.Position)
	if shown and not g.body then
		g.body = UltBody.new("Ult_BoneGiant", "bonegiant", folder, 1) or Plain.new()
	elseif not shown and g.body then
		g.body:destroy()
		g.body = nil
	end
	if g.body and g.body.plain and os.clock() >= g.body.tryAt then -- настоящая приехала: меняем
		g.body.tryAt = os.clock() + 1
		local real = UltBody.new("Ult_BoneGiant", "bonegiant", folder, 1)
		if real then
			g.body:destroy()
			g.body = real
		end
	end
	for _, m in ipairs(MOMENTS[act] or {}) do
		local before, after = g.seen, t
		local at = m[1]
		if LOOP[act] then -- шаги повторяются: ближайший прошедший
			at += math.floor(after - at)
		end
		if shown and at > before and at <= after then
			m[2](g)
		end
	end
	g.seen = t
	if g.body then
		local clip = act
		if not LOOP[act] and act ~= "Sink" and t >= g.body:length(act) then
			clip = "Idle" -- удар доигран, сервер ещё держит передышку
		end
		g.body:show(g.cf, clip, t, 0.2, dt)
	end
end

local function dropGiant(part)
	local g = giants[part]
	if g then
		giants[part] = nil
		if g.body then
			g.body:destroy()
		end
	end
end

------------------------------------------------------------------
-- Танец теней
------------------------------------------------------------------
local HIDE = DANCE.wait -- столько герой ещё виден: закручивается и пропадает в дыму
local BODIES = 4 -- теней сразу на экране, на слабых телефонах 2
local HOLD, FADE = 0.3, 0.45 -- столько тень бьёт и столько тает
local STAND = 2.9 -- на таком расстоянии от жертвы тень
local TURNS = { 0, 2.3, -1.9, 1.1, -2.8, 0.5, 3, -0.9 } -- откуда бьёт: каждый раз с другой стороны
local GHOST = 0.12

local dances = {} -- [игрок] = { character, root, parts, bodies, hide, next }

local function left(player)
	local untilT = player:GetAttribute("DanceUntil")
	return type(untilT) == "number" and untilT - workspace:GetServerTimeNow() or 0
end

local function stopDance(player)
	local s = dances[player]
	if not s then
		return
	end
	dances[player] = nil
	if s.hide then
		s.hide:stop()
	end
	for _, b in ipairs(s.bodies) do
		b.model:Destroy()
	end
end

local function beginDance(player)
	stopDance(player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	if left(player) <= 0 or not root or not hum or hum.Health <= 0 or not character:FindFirstChild("Head") or far(root.Position) then
		return
	end
	local s = { character = character, root = root, hum = hum, parts = HeroGhost.parts(character), bodies = {}, next = 0 }
	for i = 1, LiteMode.isOn() and BODIES / 2 or BODIES do
		local model, own = HeroGhost.copy(character, s.parts, folder, { name = "RogueShade", owner = player.UserId, color = Show.PAL.rogue.main, dark = Show.PAL.rogue.dark, ghost = GHOST })
		if model then
			s.bodies[i] = { model = model, own = own, start = -9 }
			for _, o in pairs(own) do
				o.part.Transparency = 1
			end
		end
	end
	dances[player] = s
end

-- Тень встаёт у жертвы at и бьёт: позу каждый кадр берёт у самого героя, он бьёт ту же серию невидимым (SkillAction)
local function strike(player, at, n)
	local s = dances[player]
	if not s or #s.bodies == 0 then
		return
	end
	s.next = s.next % #s.bodies + 1
	local b = s.bodies[s.next]
	local a = TURNS[n % #TURNS + 1] + n
	local rise = s.root.Position.Y - Fx.ground(s.root.Position).Y -- насколько середина тела выше земли
	local stand = Fx.ground(at + Vector3.new(math.cos(a) * STAND, 0, math.sin(a) * STAND)) + Vector3.new(0, math.clamp(rise, 2, 6), 0)
	b.cf = CFrame.lookAt(stand, Vector3.new(at.X, stand.Y, at.Z))
	b.start = os.clock()
end

local movePart, moveCf = {}, {}
local function stepDance(player, s, now)
	local time = left(player)
	if time <= -(HOLD + FADE) or not s.root.Parent or s.hum.Health <= 0 or player.Character ~= s.character then
		stopDance(player)
		return
	end
	local inside = time > 0 and time < DANCE.strikes * DANCE.beat + DANCE.wait - HIDE
	if inside then
		s.hide = s.hide or HeroGhost.hide(s.character)
		s.hide:step(now)
	elseif s.hide then
		s.hide:stop()
		s.hide = nil
	end
	local frame = s.root.CFrame
	for _, b in ipairs(s.bodies) do
		local t = now - b.start
		local seen = b.cf and math.clamp(t / 0.06, 0, 1) * (1 - math.clamp((t - HOLD) / FADE, 0, 1)) or 0
		if seen > 0 and t < HOLD then
			for i, o in pairs(b.own) do
				local p = s.parts[i]
				if p.Parent then
					table.insert(movePart, o.part)
					table.insert(moveCf, b.cf * frame:ToObjectSpace(p.CFrame))
				end
			end
		end
		if b.shade ~= seen then
			b.shade = seen
			for _, o in pairs(b.own) do
				o.part.Transparency = 1 - (1 - o.seen) * (1 - GHOST) * seen
			end
			if b.model:FindFirstChildOfClass("Highlight") then
				b.model:FindFirstChildOfClass("Highlight").Enabled = seen > 0.25
			end
		end
	end
end

------------------------------------------------------------------
-- Кадр и события
------------------------------------------------------------------
RunService:BindToRenderStep("UltShow", Enum.RenderPriority.Last.Value - 1, function(dt) -- после камеры: она сама меняет видимость своего героя
	if next(giants) == nil and next(dances) == nil then
		return
	end
	local serverNow, now = workspace:GetServerTimeNow(), os.clock()
	for part, g in pairs(giants) do
		stepGiant(part, g, dt, serverNow)
	end
	table.clear(movePart)
	table.clear(moveCf)
	for player, s in pairs(dances) do
		stepDance(player, s, now)
	end
	if #movePart > 0 then
		workspace:BulkMoveTo(movePart, moveCf, Enum.BulkMoveMode.FireCFrameChanged)
	end
end)

task.spawn(function()
	local fx = workspace:WaitForChild("SkillFx")
	local function added(obj)
		if obj.Name == "BoneGiant" then
			giants[obj] = { who = Players:GetPlayerByUserId(obj:GetAttribute("Owner") or 0) }
			return
		end
		local tag = obj:GetAttribute("Fx")
		if tag ~= "rogue.R.A.hit" and tag ~= "rogue.R.A.cut" then
			return
		end
		local player = Players:GetPlayerByUserId(obj:GetAttribute("FxOwner") or 0)
		local at = tag == "rogue.R.A.hit" and obj.Position + obj.CFrame.LookVector * (obj.Size.Z / 2) or obj.Position
		if player then
			strike(player, at, obj:GetAttribute("FxCount") or 1)
		end
	end
	fx.ChildAdded:Connect(function(obj)
		task.defer(added, obj) -- подписи приезжают вместе с деталью, но читаем после них
	end)
	fx.ChildRemoved:Connect(dropGiant)
	for _, obj in ipairs(fx:GetChildren()) do
		if obj.Name == "BoneGiant" then
			giants[obj] = { who = Players:GetPlayerByUserId(obj:GetAttribute("Owner") or 0) }
		end
	end
end)

local function watch(player)
	player:GetAttributeChangedSignal("DanceUntil"):Connect(function()
		if left(player) > 0 then
			beginDance(player)
		end
	end)
	beginDance(player)
end
for _, p in ipairs(Players:GetPlayers()) do
	watch(p)
end
Players.PlayerAdded:Connect(watch)
-- кто подошёл или чьё тело доехало посреди танца, тоже видит теней
task.spawn(function()
	while true do
		task.wait(0.3)
		for _, p in ipairs(Players:GetPlayers()) do
			if not dances[p] and left(p) > 0 then
				beginDance(p)
			end
		end
	end
end)
Players.PlayerRemoving:Connect(stopDance)
