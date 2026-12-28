-- LocalScript "BossLife" -> StarterPlayerScripts
-- Ведёт в бою боссов с клипами (BossClips): какой клип и какую его секунду показать, решают атрибуты сервера
-- (Server.Trials.Monsters): Move, WindupAt, WindupLen, StrikeAt, DashUntil, StunUntil, StunLen, RoarAt, Rage, DieAt.
-- Только картинка: урон, зоны и место босса считает сервер. Остальных существ Арены ведёт CreepLife.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Bosses = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("TrialBosses"))
local Clips = require(script.Parent:WaitForChild("BossClips"))
local Feet = require(script.Parent:WaitForChild("BossFeet"))
local Styles = require(script.Parent:WaitForChild("BossStyles"))
local Punch = require(script.Parent:WaitForChild("HitPunch"))
local Creep = require(script.Parent:WaitForChild("CreepShow"))

local TURN = 5 -- предел скорости поворота, рад/с
local STEP_FAR = 80 -- дальше этого от камеры шагов не слышно и не видно
local live = {} -- [модель] = состояние

local function attr(model, name)
	local v = model:GetAttribute(name)
	return type(v) == "number" and v or nil
end

local function wrapped(a)
	return (a + math.pi) % (2 * math.pi) - math.pi
end

-- Модель и её кости приходят на клиент по частям: собираем, как только доехало всё. Кости ждём не дольше WAIT секунд:
-- удары сервера уже идут, и босс, стоящий столбом, хуже босса без одной кости. Остальные подхватываем, когда доедут
local WAIT, AGAIN = 1.5, 0.25
local function ready(st)
	if st.actor then
		if st.lateAt and os.clock() >= st.lateAt then
			local names = Clips.names(st.look)
			local all = Bosses.bones(st.hd, st.look, st.body.CFrame, names)
			st.actor.bones = all or Bosses.bones(st.hd, st.look, st.body.CFrame, names, true)
			st.lateAt = not all and os.clock() + AGAIN or nil
		end
		return true
	end
	local model = st.model
	local root, body, hd = model:FindFirstChild("HumanoidRootPart"), model:FindFirstChild("Body"), model:FindFirstChild("HD")
	local joint = body and body:FindFirstChild("Body")
	if not (root and hd and joint) then
		return false
	end
	local bones = Bosses.bones(hd, st.look, body.CFrame, Clips.names(st.look))
	if not bones then
		st.waitTill = st.waitTill or os.clock() + WAIT
		if os.clock() < st.waitTill then
			return false
		end
		bones = Bosses.bones(hd, st.look, body.CFrame, Clips.names(st.look), true)
		st.lateAt = os.clock() + AGAIN
	end
	st.root, st.body, st.joint, st.hd = root, body, joint, hd
	st.actor = Clips.actor(st.look, bones)
	st.last, st.speed, st.walk = root.Position, 0, 0
	st.colors = st.style.colors
	if st.style.feet then
		local feet, rest = {}, Clips.rest(st.look)
		st.fix = function(pose)
			Feet.plant(feet, st.style.feet, rest, pose, st.view, st.phase)
		end
	end
	return true
end

-- Что показать сейчас: имя клипа, его секунда, плавность перехода
local function choose(st, srv)
	local model, style = st.model, st.style
	local die = attr(model, "DieAt")
	if die then
		return style.death or "Death", (srv - die) * (style.dieRate or 1), 0.08
	end
	if style.choose then -- действия, которые есть только у этого босса
		local name, t, fade = style.choose(st, srv)
		if name then
			return name, t, fade
		end
	end
	local wAt, sAt = attr(model, "WindupAt"), attr(model, "StrikeAt")
	local move = style.moves[model:GetAttribute("Move")]
	if move and wAt then
		-- замах сервера может быть короче клипа (ярость): клип подгоняется, удар всегда приходится на свой кадр
		return move.clip, Clips.windup(srv - wAt, attr(model, "WindupLen") or 1, move.strike), 0.14
	end
	local dash = attr(model, "DashUntil") or 0
	if srv < dash then
		return style.dash, srv % 100, 0.06
	end
	local stun = attr(model, "StunUntil") or 0
	if srv < stun and stun > dash and dash > 0 and srv - dash < 6 then -- застрял после тарана
		local len = Clips.length(st.look, style.stuck)
		return style.stuck, len - (stun - srv) * len / (attr(model, "StunLen") or len), 0.05
	end
	if move and sAt and sAt > dash then
		local t = move.strike + srv - sAt
		if t < Clips.length(st.look, move.clip) - 0.1 then
			return move.clip, t, 0.06
		end
	end
	local roar = attr(model, "RoarAt")
	if roar and srv - roar < Clips.length(st.look, style.roar) then
		return style.roar, srv - roar, 0.12
	end
	if st.speed > 1.2 then
		return style.walk, st.walk, 0.2
	end
	return style.idle, srv % 1000, 0.25
end

-- Разворот к тому, куда смотрит корень, с разгоном, а не рывком
local function face(st, dt)
	local look = st.root.CFrame.LookVector
	local want = math.atan2(-look.X, -look.Z)
	if not st.yaw or st.fast then
		st.yaw = want
	else
		local most = TURN * dt
		st.yaw += math.clamp(wrapped(want - st.yaw) * math.min(1, dt * 9), -most, most)
	end
	return CFrame.new(st.root.Position) * CFrame.Angles(0, st.yaw, 0)
end

local function shows(st, name, t, view)
	local style, floor = st.style, attr(st.model, "FloorY") or (st.root.Position.Y - st.height)
	local before = st.shown == name and st.shownAt or -1
	st.shown, st.shownAt = name, t
	local cam = workspace.CurrentCamera
	if before < 0 or not cam or (cam.CFrame.Position - view.Position).Magnitude > STEP_FAR then
		return
	end
	Clips.falls(st.look, style.steps, name, before, t, function(s) -- { доля клипа, вбок, вперёд, сила }
		local p = view * Vector3.new(s[2], 0, -s[3])
		st.model:SetAttribute("Footfall", os.clock()) -- звук и дрожь камеры — в TrialBoss
		Creep.stomp(Vector3.new(p.X, floor, p.Z), s[4], floor)
	end)
end

local function step(dt)
	local srv = workspace:GetServerTimeNow()
	for model, st in pairs(live) do
		if not model.Parent then
			live[model] = nil
			if st.style.gone then
				st.style.gone(st)
			end
			continue
		end
		if st.popped or not ready(st) then
			continue
		end
		local pos = st.root.Position
		local d = Vector3.new(pos.X - st.last.X, 0, pos.Z - st.last.Z)
		st.last = pos
		local v = d.Magnitude / math.max(dt, 1 / 240)
		st.speed += ((v > 90 and 0 or v) - st.speed) * math.min(1, dt * 7)
		st.walk += dt * math.clamp(st.speed / st.style.pace, 0.5, st.style.quick or 1.8) -- копыта шагают с той же скоростью, с какой едет корень
		local name, t, fade = choose(st, srv)
		if attr(model, "DieAt") and t > st.style.popAt then
			st.popped = true
			Punch.pop(model, pos - Vector3.new(0, st.height * 0.6, 0), 6, st.colors)
			continue
		end
		st.fast = name == st.style.dash
		local view = face(st, dt)
		local bend = Punch.bend(model, view, st.height, os.clock())
		st.joint.Transform = st.root.CFrame:ToObjectSpace(view).Rotation * (bend or CFrame.identity)
		st.actor:play(1, name, t, fade)
		if st.style.face then -- второй слой: лицо
			st.actor:play(2, st.style.face(st, srv, name, t))
		end
		if st.style.also then
			st.style.also(st, srv, dt)
		end
		if st.style.feet then
			st.view, st.phase = view, name == st.style.walk and t / Clips.length(st.look, name) % 1 or nil
		end
		st.actor:step(dt, st.fix)
		if st.style.after then
			st.style.after(st, srv, dt)
		end
		shows(st, name, t, view)
	end
end

local function track(model)
	local look = model:GetAttribute("Look")
	if not live[model] and Clips.has(look) and Styles[look] then
		live[model] = { model = model, look = look, style = Styles[look], height = model:GetAttribute("RootHeight") or 8 }
	end
end

CollectionService:GetInstanceAddedSignal(Bosses.TAG):Connect(track)
CollectionService:GetInstanceRemovedSignal(Bosses.TAG):Connect(function(model)
	local st = live[model]
	live[model] = nil
	if st and st.style.gone then
		st.style.gone(st)
	end
end)
for _, m in ipairs(CollectionService:GetTagged(Bosses.TAG)) do
	track(m)
end
RunService.PreSimulation:Connect(step)
