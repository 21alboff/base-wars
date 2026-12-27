-- LocalScript "FormShow" -> StarterPlayerScripts.Client
-- «Арумагус», ультимейт мага (решение ilias 27.12; сначала звался иначе): герой становится сгустком энергии. Срок, урон и лечение считает
-- сервер (Skills) и пишет в атрибуты FormUntil, FormEnergy, BeamUntil, DrainUntil. Здесь тело героя прячется, а на его
-- месте каждый игрок рисует у себя сгусток, луч и нити (постановка — SkillShow, "mage.R.B…").

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Sight = require(Shared:WaitForChild("Sight"))
local Show = require(script.Parent:WaitForChild("SkillShow"))

local FORM = Config.HeroClasses.mage.R.B
local MELT = 0.22 -- столько тело ещё видно сквозь вспышку превращения
local DISTANCE = 260 -- дальше от камеры сгусток не рисуем
local AIM_EVERY = 0.05 -- где луч упрётся в стену, проверяем двадцать раз в секунду

local mine = Players.LocalPlayer
local shows = {} -- [игрок] = { character, root, hum, hidden, start, beam, drain }

local function left(player, name)
	local untilT = player:GetAttribute(name)
	return type(untilT) == "number" and untilT - workspace:GetServerTimeNow() or 0
end

local function setHidden(s, on)
	if s.hidden == on then
		return
	end
	s.hidden = on
	s.character:SetAttribute("FormHidden", on or nil) -- оружие прячет WeaponLook
	if not on then
		for _, d in ipairs(s.character:GetDescendants()) do
			if d:IsA("BasePart") or d:IsA("Decal") then
				d.LocalTransparencyModifier = 0
			end
		end
	end
end

local function stop(player)
	local s = shows[player]
	if s then
		shows[player] = nil
		setHidden(s, false)
	end
end

local drain -- ниже
local function begin(player)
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
	local s = { character = character, root = root, hum = hum, hidden = false, start = os.clock(), parts = {}, partsAt = 0 }
	shows[player] = s
	Show.play("mage.R.B", { dur = time, late = time < FORM.duration - 1, follow = function()
		return root.Position
	end, energy = function()
		return player:GetAttribute("FormEnergy") or 0
	end, alive = function()
		return shows[player] == s
	end })
	drain(player)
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
	Show.play("mage.R.B.beam", { dur = math.max(0.1, left(player, "FormUntil")), from = function()
		return s.root.Position + aim().look * 1.6
	end, to = function()
		local b = aim()
		return s.root.Position + b.look * math.max(2, b.length)
	end, alive = function()
		return s.beam == beam and shows[player] == s
	end })
end

RunService:BindToRenderStep("FormShow", Enum.RenderPriority.Last.Value - 1, function() -- после камеры: она сама меняет видимость своего героя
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
			setHidden(s, true)
			if now >= s.partsAt then -- одежда и шляпа могли доехать позже
				s.partsAt = now + 0.5
				table.clear(s.parts)
				for _, d in ipairs(s.character:GetDescendants()) do
					if d:IsA("BasePart") or d:IsA("Decal") then
						table.insert(s.parts, d)
					end
				end
			end
			for _, d in ipairs(s.parts) do
				d.LocalTransparencyModifier = 1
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
	Show.play("mage.R.B.field", { dur = time, r = FORM.form.W.radius, follow = function()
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
