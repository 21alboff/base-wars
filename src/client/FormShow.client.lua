-- LocalScript "FormShow" -> StarterPlayerScripts.Client
-- «Арумагус», ультимейт мага (решение ilias 27.12; сначала звался иначе): герой становится исполином из сгустков маны. Срок, урон и лечение считает
-- сервер (Skills) и пишет в атрибуты FormUntil, FormEnergy, BeamUntil, DrainUntil. Здесь тело героя прячется, а на его
-- месте каждый игрок рисует у себя исполина (модель Ult_Arumagus, UltBody), луч и нити (постановка — SkillShow, "mage.R.B…").
-- Модель не приехала — вместо исполина шар с кольцами.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Sight = require(Shared:WaitForChild("Sight"))
local Fx = require(script.Parent:WaitForChild("StrikeFx"))
local HeroGhost = require(script.Parent:WaitForChild("HeroGhost"))
local Show = require(script.Parent:WaitForChild("SkillShow"))
local UltBody = require(script.Parent:WaitForChild("UltBody"))

local FORM = Config.HeroClasses.mage.R.B
local MELT = 0.22 -- столько тело ещё видно сквозь вспышку превращения
local DISTANCE = 260 -- дальше от камеры сгусток не рисуем
local SCALE = 0.8 -- исполин ростом около 10 студов: выше героя вдвое, но экран не закрывает
local CHEST = 6.9 * SCALE -- высота груди: оттуда бьёт луч
local ZOOM = 24 -- свою камеру на время облика отодвигаем хотя бы на столько: исполин выше героя
local STEPS = { 0.06, 0.39 } -- секунды в беге, когда ступня встала
local NOVA_FROM = 0.32 -- волна бьёт сразу при нажатии, поэтому замах кулаков пропускаем
local AIM_EVERY = 0.05 -- где луч упрётся в стену, проверяем двадцать раз в секунду

local mine = Players.LocalPlayer
local shows = {} -- [игрок] = { character, root, hum, hide, body, start, beam, drain, nova }

local function left(player, name)
	local untilT = player:GetAttribute(name)
	return type(untilT) == "number" and untilT - workspace:GetServerTimeNow() or 0
end

local function stop(player)
	local s = shows[player]
	if s then
		shows[player] = nil
		if s.hide then
			s.hide:stop()
		end
		if s.body then
			s.body:destroy()
		end
		if s.zoom then
			mine.CameraMinZoomDistance = s.zoom
		end
	end
end

local folder = Instance.new("Folder")
folder.Name = "FormBodies"
folder.Parent = workspace
UltBody.keepWarm("Ult_Arumagus", "mage", folder)

local drain, stepBody -- ниже
local function begin(player, again)
	stop(player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	local time = left(player, "FormUntil")
	local cam = workspace.CurrentCamera
	-- далеко или тело ещё не приехало: пробуем снова раз в полсекунды (внизу)
	if time <= 0 or not root or not hum or hum.Health <= 0 or cam and (cam.CFrame.Position - root.Position).Magnitude > DISTANCE then
		return
	end
	local s = { character = character, root = root, hum = hum, start = os.clock(), zoom = player == mine and mine.CameraMinZoomDistance or nil }
	s.late = time < FORM.duration - 1
	s.tryAt = again and math.huge or s.start + 1 -- второй раз заново не начинаем
	s.body = UltBody.new("Ult_Arumagus", "arumagus", folder, SCALE)
	if s.body and player == mine then
		mine.CameraMinZoomDistance = math.min(ZOOM, mine.CameraMaxZoomDistance)
	end
	shows[player] = s
	Show.play("mage.R.B", { who = player, dur = time, late = s.late, body = s.body ~= nil, follow = function()
		return root.Position
	end, energy = function()
		return player:GetAttribute("FormEnergy") or 0
	end, alive = function()
		return shows[player] == s
	end })
	drain(player)
end

-- Насколько середина тела героя выше его подошв
local function footOf(s)
	return s.hum.HipHeight + s.root.Size.Y / 2
end

-- Свой луч виден сразу при ударе (BeamLocal ставит HeroCombat), чужой — по слову сервера
local function beamOn(player)
	if left(player, "FormUntil") <= FORM.form.R.delay then
		return false -- сжимается перед взрывом
	end
	return left(player, "BeamUntil") > 0 or player == mine and (player:GetAttribute("BeamLocal") or 0) > os.clock()
end

local function startBeam(player, s)
	local beam = { at = 0 }
	s.beam = beam
	local function aim()
		local now = os.clock()
		if now >= beam.at then
			beam.at = now + AIM_EVERY
			local look = s.root.CFrame.LookVector
			look = Vector3.new(look.X, 0, look.Z).Unit
			local from = s.root.Position
			beam.look = look
			beam.length = (Sight.shotEnd(from, from + look * FORM.form.beam.length, { s.character }, player:GetAttribute("MatchSide")) - from).Magnitude
		end
		return beam
	end
	Show.play("mage.R.B.beam", { who = player, dur = math.max(0.1, left(player, "FormUntil")), size = s.body and 1.4 or nil, from = function()
		if s.body then
			return s.root.Position + aim().look * 1.4 + Vector3.new(0, CHEST - footOf(s), 0)
		end
		return s.root.Position + aim().look * 1.6
	end, to = function()
		local b = aim()
		return s.root.Position + b.look * math.max(2, b.length)
	end, alive = function()
		return s.beam == beam and shows[player] == s
	end })
end

-- Что делает исполин в этот миг: превращение, взрыв в конце, волна, выкачивание, луч, бег
local function clipOf(player, s, now)
	local since = now - s.start
	if not s.late and since < s.body:length("Form") then
		return "Form", since
	end
	if s.boom or left(player, "FormUntil") <= FORM.form.R.delay then
		s.boom = s.boom or now
		return "Boom", now - s.boom
	elseif s.nova and now - s.nova < s.body:length("Nova") - NOVA_FROM then
		return "Nova", now - s.nova + NOVA_FROM
	elseif left(player, "DrainUntil") > 0 then
		return "Drain", since
	elseif s.beam then
		return "Beam", since
	end
	local v = s.root.AssemblyLinearVelocity
	return Vector3.new(v.X, 0, v.Z).Magnitude > 3 and "Run" or "Idle", since
end

function stepBody(player, s, now, dt)
	local clip, t = clipOf(player, s, now)
	local look = s.root.CFrame.LookVector
	look = Vector3.new(look.X, 0, look.Z)
	local foot = s.root.Position - Vector3.new(0, footOf(s), 0)
	local want = look.Magnitude > 0.05 and CFrame.lookAt(foot, foot + look) or CFrame.new(foot)
	s.cf = s.cf and s.cf.Rotation:Lerp(want.Rotation, 1 - math.exp(-14 * dt)) + foot or want
	s.body.spin.Ring = CFrame.Angles(0, 0, (now - s.start) * 1.4) -- кольцо за спиной вращается
	s.body:show(s.cf, clip, t, clip == "Boom" and 0.08 or 0.16, dt)
	if clip == "Run" then
		local len = s.body:length("Run")
		for i, at in ipairs(STEPS) do
			if s.ran and math.floor((t - at) / len) > math.floor((s.ran - at) / len) then
				Show.play("mage.R.B.step", { who = player, center = Fx.ground(s.cf * Vector3.new(i == 1 and 1.4 or -1.4, 1, -1)) })
			end
		end
	end
	s.ran = clip == "Run" and t or nil
end

RunService:BindToRenderStep("FormShow", Enum.RenderPriority.Last.Value - 1, function(dt) -- после камеры: она сама меняет видимость своего героя
	if next(shows) == nil then
		return
	end
	local now = os.clock()
	for player, s in pairs(shows) do
		if left(player, "FormUntil") <= -0.3 or not s.root.Parent or s.hum.Health <= 0 or player.Character ~= s.character then
			stop(player)
			continue
		end
		if now - s.start >= MELT then
			s.hide = s.hide or HeroGhost.hide(s.character)
			s.hide:step(now)
		end
		if s.body then
			stepBody(player, s, now, dt)
		elseif now >= s.tryAt then -- тело приехало посреди облика: показываем облик заново, уже с ним (отчёт dot 424)
			s.tryAt = now + 1
			if UltBody.ready("Ult_Arumagus") then
				begin(player, true)
				continue
			end
		end
		local on = beamOn(player)
		if on and not s.beam then
			startBeam(player, s)
		elseif not on then
			s.beam = nil
		end
	end
end)

function drain(player)
	local s, time = shows[player], left(player, "DrainUntil")
	if not s or time <= 0 then
		if s then
			s.drain = nil
		end
		return
	end
	local id = {}
	s.drain = id
	Show.play("mage.R.B.field", { who = player, dur = time, r = FORM.form.W.radius, follow = function()
		return s.root.Position
	end, alive = function()
		return shows[player] == s and s.drain == id
	end })
end

local function watch(player)
	player:GetAttributeChangedSignal("FormUntil"):Connect(function()
		begin(player)
	end)
	player:GetAttributeChangedSignal("DrainUntil"):Connect(function()
		drain(player)
	end)
	begin(player)
end
for _, p in ipairs(Players:GetPlayers()) do
	watch(p)
end
Players.PlayerAdded:Connect(watch)
task.spawn(function()
	while true do
		task.wait(0.5)
		for _, p in ipairs(Players:GetPlayers()) do
			if not shows[p] and p:GetAttribute("FormUntil") then
				begin(p) -- вошли посреди облика или подошли издалека
			end
		end
	end
end)
Players.PlayerRemoving:Connect(stop)
task.spawn(function()
	workspace:WaitForChild("SkillFx").ChildAdded:Connect(function(obj)
		task.defer(function()
			local tag = obj:GetAttribute("Fx")
			local player = (tag == "mage.R.B.nova" or tag == "mage.R.B.pull") and Players:GetPlayerByUserId(obj:GetAttribute("FxOwner") or 0)
			local s = player and shows[player]
			if s then
				s[tag == "mage.R.B.nova" and "nova" or "boom"] = os.clock()
			end
		end)
	end)
end)
