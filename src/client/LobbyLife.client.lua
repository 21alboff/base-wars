-- LocalScript "LobbyLife" -> StarterPlayerScripts.Client
-- Живность площади лобби, вся на экране игрока (сервер и сеть не нагружаются):
--   голуби клюют на площади и разлетаются, когда к ним подходит любой игрок, потом садятся в другом месте;
--   чайки кружат над ущельем, изредка над городом пролетает стая;
--   у ворот замка за рекой раз в CYCLE секунд сменяется караул: ворота открываются, выходит новая пара;
--   флаги качаются на ветру.
-- Модели птиц — из ReplicatedStorage.WeaponModels (Bird_*, кладёт WeaponModels.server.lua); пока их нет,
-- птицы собраны из простых деталей. Стражу ставит сервер (LobbyServer), водит этот скрипт.
-- Вдали от площади не считается ничего. Правила — Shared.LobbyLifeRules, числа — Config.Graphics.LobbyLife,
-- в лёгкой графике их заменяет Config.Graphics.Lite.LobbyLife.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Animator = require(Shared:WaitForChild("UnitAnimator"))
local Rules = require(Shared:WaitForChild("LobbyLifeRules"))
local Shapes = require(Shared:WaitForChild("BirdShapes"))
local SoundBank = require(Shared:WaitForChild("SoundBank"))
local LiteMode = require(script.Parent:WaitForChild("LiteMode"))
local Puppet = require(script.Parent:WaitForChild("Puppet"))

local NEAR = 420 -- камера дальше этого от центра площади: живность спит
local HIDDEN = CFrame.new(0, -5000, 0)
local SHOULDER = Vector3.new(0.3, 1.32, -0.35) -- правое плечо птицы при масштабе 1 (tools/hdcloud/bird_sculpt.py)

if workspace:GetAttribute("MatchRoom") then
	return -- в комнате матча площадь пустая, на ней стоят пару секунд до боя
end
local rng = Random.new()
local castle = workspace:WaitForChild("LobbyCastle", 300)
local floor = castle and castle:WaitForChild("Floor", 60)
if not floor then
	return
end
local CENTER = floor.Position + Vector3.new(0, floor.Size.X / 2 + 0.3, 0) -- пол — лежащий цилиндр, поверх него мозаика

local folder = Instance.new("Folder")
folder.Name = "LobbyLife"
folder.Parent = workspace

local function smooth(k)
	k = math.clamp(k, 0, 1)
	return k * k * (3 - 2 * k)
end
local function turn(from, to, k)
	return from + ((to - from + math.pi) % (2 * math.pi) - math.pi) * k
end

------------------------------------------------------------------
-- Птица: тело и два крыла. Все детали двигаются одним вызовом BulkMoveTo в конце кадра
------------------------------------------------------------------
local moveParts, moveFrames = {}, {}
local function move(part, cf)
	table.insert(moveParts, part)
	table.insert(moveFrames, cf)
end

local FALLBACK = {
	Pigeon = { Color3.fromRGB(128, 138, 158), Color3.fromRGB(150, 160, 178) },
	Gull = { Color3.fromRGB(240, 238, 232), Color3.fromRGB(170, 178, 188) },
}

local function birdPart(kind, what)
	local name = "Bird_" .. kind .. "_" .. what
	local shape = Shapes[name]
	local models = ReplicatedStorage:FindFirstChild("WeaponModels")
	local hd = models and models:FindFirstChild(name)
	local mesh = hd and hd:FindFirstChildWhichIsA("BasePart", true)
	local p
	if mesh then
		p = mesh:Clone()
	else
		p = Instance.new("Part")
		p.Material = Enum.Material.SmoothPlastic
		p.Color = FALLBACK[kind][what == "Body" and 1 or 2]
		p.Size = what == "Body" and Vector3.new(0.8, 0.8, 2.6) or Vector3.new(shape.size[1], 0.12, shape.size[3] * 0.8)
		if what == "Body" then
			p.Shape = Enum.PartType.Block
		end
	end
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	return p, Vector3.new(shape.center[1], shape.center[2], shape.center[3]), mesh ~= nil
end

local function newBird(kind, scale)
	local b = { kind = kind, scale = scale, parts = {}, wings = true, hd = true }
	for _, what in ipairs({ "Body", "WingR", "WingL" }) do
		local p, center, hd = birdPart(kind, what)
		b.hd = b.hd and hd
		-- поворот меша внутри его ассета сохраняем, центр ставим сами
		b.parts[what] = { part = p, offset = CFrame.new(center * scale) * p.CFrame.Rotation }
		p.Size *= scale
		p.CFrame = HIDDEN
		p.Parent = folder
	end
	return b
end

local function removeBird(b)
	for _, e in pairs(b.parts) do
		e.part:Destroy()
	end
end

-- cf — рамка между лап, flap — угол крыльев или nil, когда крылья сложены
local function poseBird(b, cf, flap)
	move(b.parts.Body.part, cf * b.parts.Body.offset)
	if flap then
		local s = SHOULDER * b.scale
		move(b.parts.WingR.part, cf * CFrame.new(s.X, s.Y, s.Z) * CFrame.Angles(0, 0, flap) * b.parts.WingR.offset)
		move(b.parts.WingL.part, cf * CFrame.new(-s.X, s.Y, s.Z) * CFrame.Angles(0, 0, -flap) * b.parts.WingL.offset)
	elseif b.wings then
		move(b.parts.WingR.part, HIDDEN)
		move(b.parts.WingL.part, HIDDEN)
	end
	b.wings = flap ~= nil
end

------------------------------------------------------------------
-- Голуби. Координаты от центра площади; стая: { spot = место кормёжки или nil, state, untilT, birds }
------------------------------------------------------------------
local PIGEON = 0.62 -- голубь чуть крупнее настоящего, чтобы его было видно с высоты камеры
local flocks = {}

local function people()
	local list = {}
	for _, player in ipairs(Players:GetPlayers()) do
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root then
			local p = root.Position - CENTER
			if math.abs(p.Y) < 30 and p.X * p.X + p.Z * p.Z < 100 * 100 then
				table.insert(list, { x = p.X, z = p.Z })
			end
		end
	end
	return list
end

local function around(spot)
	local a, r = rng:NextNumber(0, 2 * math.pi), math.sqrt(rng:NextNumber()) * Rules.FEED_R
	return Vector3.new(spot.x + math.cos(a) * r, 0, spot.z + math.sin(a) * r)
end

local function land(b, now)
	b.state = "feed"
	b.act, b.actT0, b.actT1 = "look", now, now + rng:NextNumber(0.3, 1.2)
end

local function fly(b, to, now, delay, after)
	b.state = "fly"
	b.from, b.to = b.pos, to
	b.t0 = now + delay
	local d = (to - b.pos).Magnitude
	b.time = math.max(1.4, d / rng:NextNumber(24, 29))
	b.lift = math.clamp(d * 0.12, 3, 11)
	b.side = rng:NextNumber(-7, 7) -- летят не по одной линии
	b.after = after
end

local function takenSpots(except)
	local taken = {}
	for _, f in ipairs(flocks) do
		if f ~= except and f.spot then
			taken[f.spot] = true
		end
	end
	return taken
end

local function scare(f, now)
	local roost = Rules.Roosts[Rules.roost(f.center.X, f.center.Z)]
	f.state, f.spot = "away", nil
	f.untilT = now + rng:NextNumber(11, 20)
	local a = math.rad(roost.deg)
	local out = Vector3.new(math.cos(a), 0, math.sin(a))
	for i, b in ipairs(f.birds) do
		-- насест: в ряд вдоль стены
		local seat = out * roost.r + Vector3.new(-out.Z, 0, out.X) * ((i - (#f.birds + 1) / 2) * 1.5) + Vector3.new(0, roost.y, 0)
		fly(b, seat, now, rng:NextNumber(0, 0.35), "perch")
	end
	SoundBank.at("PigeonFlap", CENTER + f.center)
end

-- Что делает голубь на земле: клюёт, осматривается, переходит на пару шагов
local function nextAct(b, f, now)
	local roll = rng:NextNumber()
	b.actT0 = now
	if roll < 0.5 then
		b.act, b.actT1 = "peck", now + rng:NextNumber(0.9, 2.2)
	elseif roll < 0.72 then
		b.act, b.actT1 = "look", now + rng:NextNumber(0.6, 1.8)
	else
		local to = around(Rules.Feeding[f.spot])
		local way = to - b.pos
		if way.Magnitude > 3 then
			to = b.pos + way.Unit * rng:NextNumber(1.5, 3)
		end
		way = to - b.pos
		b.act = "walk"
		b.walkFrom, b.walkTo = b.pos, to
		b.actT1 = now + math.max(0.2, way.Magnitude / 1.6)
		b.want = math.atan2(-way.X, -way.Z)
	end
end

local function stepFeeding(b, f, dt, now)
	if now >= b.actT1 then
		if b.act == "walk" then
			b.pos = b.walkTo
		end
		nextAct(b, f, now)
	end
	local tilt, bob = 0, 0
	if b.act == "peck" then
		-- наклон к земле и частые короткие клевки
		local t = now - b.actT0
		local k = math.min(smooth(t / 0.2), smooth((b.actT1 - now) / 0.2))
		tilt = -k * (0.72 + 0.2 * math.max(0, math.sin(t * 15)))
	elseif b.act == "walk" then
		local k = (now - b.actT0) / (b.actT1 - b.actT0)
		b.pos = b.walkFrom:Lerp(b.walkTo, math.clamp(k, 0, 1))
		bob = math.abs(math.sin(now * 11 + b.seed)) * 0.07
		tilt = math.sin(now * 11 + b.seed) * 0.09 -- кивает на ходу
	else
		b.want = b.want + math.sin(now * 1.3 + b.seed) * dt * 0.8
	end
	b.yaw = turn(b.yaw, b.want, math.min(1, dt * 7))
	poseBird(b, CFrame.new(CENTER + b.pos + Vector3.new(0, bob, 0)) * CFrame.Angles(0, b.yaw, 0) * CFrame.Angles(tilt, 0, 0), nil)
end

local function stepFlying(b, now)
	local k = (now - b.t0) / b.time
	if k <= 0 then
		poseBird(b, CFrame.new(CENTER + b.pos) * CFrame.Angles(0, b.yaw, 0), nil)
		return
	end
	if k >= 1 then
		b.pos = b.to
		if b.after == "feed" then
			land(b, now)
		else
			b.state = "perch"
		end
		b.want = b.yaw
		poseBird(b, CFrame.new(CENTER + b.pos) * CFrame.Angles(0, b.yaw, 0), nil)
		return
	end
	local e = k * (0.55 + 0.45 * k) / (0.55 + 0.45) -- разгон с места
	local across = b.to - b.from
	across = Vector3.new(-across.Z, 0, across.X)
	across = across.Magnitude > 0.1 and across.Unit or Vector3.zero
	local function at(q)
		return Vector3.new(b.from.X + (b.to.X - b.from.X) * q, Rules.arc(b.from.Y, b.to.Y, b.lift, q), b.from.Z + (b.to.Z - b.from.Z) * q)
			+ across * math.sin(q * math.pi) * b.side
	end
	b.pos = at(e)
	local dir = at(math.min(e + 0.03, 1.01)) - at(math.max(e - 0.01, 0))
	b.yaw = turn(b.yaw, math.atan2(-dir.X, -dir.Z), 0.25)
	local pitch = math.clamp(math.atan2(dir.Y, math.sqrt(dir.X ^ 2 + dir.Z ^ 2)), -0.6, 0.9)
	-- у цели тормозит: корпус задран, крылья бьют чаще
	local brake = smooth((k - 0.82) / 0.15)
	local flap = 0.15 + math.sin((now + b.seed) * (24 + 8 * brake)) * (0.95 - 0.25 * smooth(k * 3) + 0.2 * brake)
	poseBird(b, CFrame.new(CENTER + b.pos) * CFrame.Angles(0, b.yaw, 0) * CFrame.Angles(pitch * (1 - brake) + 0.7 * brake, 0, 0), flap)
end

local function stepFlock(f, dt, now, crowd)
	if f.state == "feed" then
		local sum, startled = Vector3.zero, false
		for _, b in ipairs(f.birds) do
			sum += b.pos
			startled = startled or b.state == "feed" and Rules.nearest(b.pos.X, b.pos.Z, crowd) < Rules.SCARE
		end
		f.center = sum / #f.birds
		if startled then
			scare(f, now) -- вспорхнул один — поднимается вся стая
		end
	elseif now >= f.untilT then
		local spot = Rules.feedingSpot(crowd, takenSpots(f), rng)
		if spot then
			f.state, f.spot = "feed", spot
			for _, b in ipairs(f.birds) do
				fly(b, around(Rules.Feeding[spot]), now, rng:NextNumber(0, 1.6), "feed")
			end
		else
			f.untilT = now + 3 -- негде сесть: на площади людно
		end
	end
	for _, b in ipairs(f.birds) do
		if b.state == "fly" then
			stepFlying(b, now)
		elseif b.state == "feed" then
			stepFeeding(b, f, dt, now)
		else
			b.yaw = b.yaw + math.sin(now * 0.7 + b.seed * 5) * dt * 0.5
			poseBird(b, CFrame.new(CENTER + b.pos) * CFrame.Angles(0, b.yaw, 0), nil)
		end
	end
end

------------------------------------------------------------------
-- Чайки над ущельем и пролётная стая
------------------------------------------------------------------
local gulls, flyers = {}, {}
local flyBy = nil -- { t0, time, from, dir }
local nextFlyBy = os.clock() + 12

local function flapOf(b, now)
	local gliding = math.sin(now * 0.45 + b.seed * 3) > -0.1
	b.beat = (b.beat or 0) + ((gliding and 0 or 1) - (b.beat or 0)) * 0.08
	return 0.12 + math.sin(now * 6.5 + b.seed) * (0.06 + 0.55 * b.beat)
end

local function stepGull(b, now)
	local a = b.angle + now * b.speed
	local pos = CENTER + Vector3.new(-112 + math.cos(a) * b.rx, b.y + math.sin(now * 0.37 + b.seed) * 5, b.z + math.sin(a) * b.rz)
	local s = b.speed > 0 and 1 or -1
	local dir = Vector3.new(-math.sin(a) * b.rx, 0, math.cos(a) * b.rz) * s
	poseBird(b, CFrame.lookAt(pos, pos + dir) * CFrame.Angles(0, 0, -s * 0.28), flapOf(b, now))
	b.last = pos
end

local function stepFlyBy(now)
	if not flyBy then
		if now < nextFlyBy or #flyers == 0 then
			return
		end
		-- вдоль ущелья над площадью, каждый раз под другим углом, клином: между собором и башнями замка
		local a = rng:NextNumber(-0.4, 0.4) + (rng:NextNumber() < 0.5 and math.pi / 2 or -math.pi / 2)
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		local from = CENTER - dir * 330 + Vector3.new(rng:NextNumber(-75, 5), rng:NextNumber(85, 125), 0)
		flyBy = { t0 = now, time = 660 / 34, from = from, dir = dir }
	end
	local k = (now - flyBy.t0) / flyBy.time
	if k >= 1 then
		flyBy = nil
		nextFlyBy = now + rng:NextNumber(25, 60)
		for _, b in ipairs(flyers) do
			for _, e in pairs(b.parts) do
				move(e.part, HIDDEN)
			end
		end
		return
	end
	local lead = CFrame.lookAt(flyBy.from, flyBy.from + flyBy.dir) * CFrame.new(0, 0, -660 * k)
	for i, b in ipairs(flyers) do
		local row = math.floor(i / 2)
		local s = i % 2 == 0 and -1 or 1
		poseBird(b, lead * CFrame.new(s * row * 5.5 + math.sin(now * 0.8 + b.seed) * 0.8, math.sin(now * 0.6 + b.seed) * 1.2, row * 5), flapOf(b, now))
	end
end

------------------------------------------------------------------
-- Состав птиц: по настройке графики; пересобирается, когда меняется режим или доехали HD-модели
------------------------------------------------------------------
local function populate()
	for _, f in ipairs(flocks) do
		for _, b in ipairs(f.birds) do
			removeBird(b)
		end
	end
	for _, list in ipairs({ gulls, flyers }) do
		for _, b in ipairs(list) do
			removeBird(b)
		end
		table.clear(list)
	end
	table.clear(flocks)
	flyBy = nil
	local set = LiteMode.get("LobbyLife", {})
	if set.Enabled == false then
		return
	end
	local now = os.clock()
	local left = set.Pigeons or 12
	while left > 0 do
		local n = left > 7 and math.ceil(left * 0.58) or left
		left -= n
		local f = { birds = {}, state = "away", untilT = 0, center = Vector3.zero }
		table.insert(flocks, f)
		local spot = Rules.feedingSpot(people(), takenSpots(f), rng)
		if spot then
			f.state, f.spot = "feed", spot
		else
			f.untilT = now + 4
		end
		local roost = Rules.Roosts[1]
		local a = math.rad(roost.deg)
		for i = 1, n do
			local b = newBird("Pigeon", PIGEON * rng:NextNumber(0.92, 1.08))
			b.seed = rng:NextNumber(0, 6)
			b.yaw = rng:NextNumber(-math.pi, math.pi)
			b.want = b.yaw
			if spot then
				b.pos = around(Rules.Feeding[spot])
				land(b, now)
			else
				b.pos = Vector3.new(math.cos(a) * roost.r, roost.y, math.sin(a) * roost.r + i * 1.5)
				b.state = "perch"
			end
			table.insert(f.birds, b)
		end
	end
	for i = 1, set.Gulls or 5 do
		local b = newBird("Gull", 1.25)
		b.seed, b.angle = i * 1.7, i * 1.9
		b.speed = (i % 2 == 0 and -1 or 1) * rng:NextNumber(0.13, 0.2)
		b.rx, b.rz = rng:NextNumber(20, 33), rng:NextNumber(50, 95)
		b.y, b.z = rng:NextNumber(-22, 34), rng:NextNumber(-40, 40)
		table.insert(gulls, b)
	end
	for i = 1, set.FlyBy or 7 do
		local b = newBird("Gull", 1.5)
		b.seed = i * 0.9
		table.insert(flyers, b)
	end
end

local wantPopulate = true
LiteMode.Changed:Connect(function()
	wantPopulate = true
end)
task.spawn(function()
	local models = ReplicatedStorage:WaitForChild("WeaponModels", 60)
	if models then
		models.ChildAdded:Connect(function(m)
			if string.sub(m.Name, 1, 5) == "Bird_" then
				task.delay(1, function() -- шесть частей приходят почти разом: пересобираем один раз
					wantPopulate = wantPopulate or not (flocks[1] and flocks[1].birds[1].hd and (not gulls[1] or gulls[1].hd))
				end)
			end
		end)
	end
end)

------------------------------------------------------------------
-- Ворота, караул, флаги
------------------------------------------------------------------
local far = castle:WaitForChild("FarCastle", 60)
local gateFrame = far and far:GetAttribute("GateFrame")
local leaves = {} -- { part, offset (в рамке петли), side }
local flags = {} -- { part, hinge (рамка древка), offset, seed }
local guards = {} -- [место] = запись Puppet
local known = setmetatable({}, { __mode = "k" })
local gateShown = 0

local function trackGuard(model)
	local slot = model:GetAttribute("Slot")
	local root = slot and (model.PrimaryPart or model:FindFirstChild("Root"))
	if not root or guards[slot] and guards[slot].model == model then
		return
	end
	local st = { model = model, root = root, half = root.Size.Y / 2, args = {}, phase = slot, seed = slot * 7.3, dirty = true }
	model.DescendantAdded:Connect(function()
		st.dirty = true
	end)
	guards[slot] = st
end

local function addPart(d)
	if d:IsA("Model") then
		if d.Parent and d.Parent.Name == "GateGuards" then
			task.defer(trackGuard, d) -- атрибуты и детали доезжают в том же кадре
		end
		return
	elseif not d:IsA("BasePart") then
		return
	end
	if known[d] then -- площадь пришла по сети снова: ворота могли встать закрытыми
		gateShown = -1
		return
	end
	known[d] = true
	local side = d:GetAttribute("Leaf")
	if side and gateFrame then
		table.insert(leaves, { part = d, side = side, offset = (gateFrame * CFrame.new(side * 8.95, 0, 0.8)):ToObjectSpace(d.CFrame) })
	elseif d.Name == "SwayFlag" then
		local pole = CFrame.new(-d.Size.X / 2, 0, 0)
		table.insert(flags, { part = d, hinge = d.CFrame * pole, offset = pole:Inverse(), seed = #flags * 1.3 })
	end
end
for _, d in ipairs(castle:GetDescendants()) do
	addPart(d)
end
castle.DescendantAdded:Connect(addPart)

local function stepGate(time)
	local open = Rules.gate(time)
	if open == gateShown then
		return
	end
	if (gateShown == 0 or gateShown == 1) and open > 0 and open < 1 then
		SoundBank.at("DoorOpen", gateFrame.Position)
	end
	gateShown = open
	for _, e in ipairs(leaves) do
		local hinge = gateFrame * CFrame.new(e.side * 8.95, 0, 0.8) * CFrame.Angles(0, e.side * math.rad(86) * open, 0)
		move(e.part, hinge * e.offset)
	end
end

local function stepGuard(slot, st, time, dt)
	if st.dirty then
		Puppet.collect(st)
		st.shown = nil
	end
	local x, z, yaw, moving, visible, salute = Rules.guard(slot, time)
	if st.shown ~= visible then
		st.shown = visible
		for _, p in ipairs(st.parts) do
			p.LocalTransparencyModifier = visible and 0 or 1
		end
	end
	if not visible then
		st.yaw = nil
		return
	end
	st.yaw = st.yaw and turn(st.yaw, yaw, math.min(1, dt * 6)) or yaw
	st.root.CFrame = gateFrame * CFrame.new(x, st.half, z) * CFrame.Angles(0, st.yaw, 0)
	local a = st.args
	a.cls, a.kind, a.now, a.seed = "Spear", "Kingdom_Spear", os.clock(), st.seed
	st.move = (st.move or 0) + ((moving and 1 or 0) - (st.move or 0)) * math.min(1, dt * 10)
	st.phase += st.move * Rules.WALK / Rules.SCALE * dt * (Animator.Stride.Spear or 1)
	a.phase, a.move, a.combat, a.draw = st.phase, st.move, 0, 0
	a.cheer = salute -- поднимает копьё, как в день победы
	Puppet.pose(st, a)
end

------------------------------------------------------------------
-- Каждый кадр
------------------------------------------------------------------
local asleep = false
local crowd, crowdAt = {}, 0
local gullAt = os.clock() + 9
RunService.Heartbeat:Connect(function(dt)
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local away = (cam.CFrame.Position - CENTER).Magnitude > NEAR
	if away then
		if not asleep then
			asleep = true
			folder.Parent = nil
		end
		return
	elseif asleep then
		asleep = false
		folder.Parent = workspace
	end
	local now = os.clock()
	dt = math.min(dt, 0.2)
	if wantPopulate then
		wantPopulate = false
		populate()
	end
	if now >= crowdAt then
		crowdAt = now + 0.1
		crowd = people()
	end
	for _, f in ipairs(flocks) do
		stepFlock(f, dt, now, crowd)
	end
	for _, b in ipairs(gulls) do
		stepGull(b, now)
	end
	if now >= gullAt and gulls[1] then
		gullAt = now + rng:NextNumber(14, 35)
		SoundBank.at("Gull", gulls[rng:NextInteger(1, #gulls)].last)
	end
	stepFlyBy(now)
	if gateFrame then
		local time = workspace:GetServerTimeNow()
		stepGate(time)
		for slot, st in pairs(guards) do
			if st.root.Parent then
				stepGuard(slot, st, time, dt)
			end
		end
	end
	if not LiteMode.isOn() then
		for _, f in ipairs(flags) do
			local w = math.sin(now * 1.9 + f.seed) * 0.16 + math.sin(now * 3.7 + f.seed * 2) * 0.07
			move(f.part, f.hinge * CFrame.Angles(0, w, 0) * f.offset)
		end
	end
	if moveParts[1] then
		workspace:BulkMoveTo(moveParts, moveFrames, Enum.BulkMoveMode.FireCFrameChanged)
		table.clear(moveParts)
		table.clear(moveFrames)
	end
end)
