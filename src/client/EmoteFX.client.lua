-- LocalScript "EmoteFX" -> StarterPlayerScripts.Client
-- Жесты героя из коллекции наград: «Приветствие» (машет рукой) и «Поклон». Сервер (CosmeticsServer) проверяет,
-- открыт ли жест, и рассылает его всем; каждый клиент сам двигает суставы этого героя пару секунд.
-- Попросить жест: EmoteFX.play("wave") через событие CosmeticsRemotes.Emote (кнопка в коллекции).
--
-- Суставы бывают двух видов, как у взмахов меча (HeroCombat): Motor6D — поворачиваем C0 и возвращаем;
-- AnimationConstraint у новых аватаров — пишем поворот в Transform каждый кадр поверх анимации.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local EmoteEvent = ReplicatedStorage:WaitForChild("CosmeticsRemotes"):WaitForChild("Emote")

-- Длительность и поза по времени t (секунды от начала): { сустав = CFrame поворота }
local EMOTES = {
	wave = {
		duration = 2.2,
		pose = function(t, dur)
			local up = math.clamp(t / 0.3, 0, 1) * math.clamp((dur - t) / 0.3, 0, 1)
			local sway = math.sin(t * 9) * math.rad(22) * up
			return {
				shoulder = CFrame.Angles(math.rad(165) * up, 0, 0) * CFrame.Angles(0, 0, sway),
			}
		end,
	},
	bow = {
		duration = 2.0,
		pose = function(t, dur)
			local down = math.clamp(t / 0.45, 0, 1) * math.clamp((dur - t) / 0.45, 0, 1)
			return {
				waist = CFrame.Angles(math.rad(-38) * down, 0, 0),
				shoulder = CFrame.Angles(math.rad(35) * down, math.rad(30) * down, 0), -- рука к груди
			}
		end,
	},
}

local function jointOf(character, kind)
	if kind == "shoulder" then
		local upper = character:FindFirstChild("RightUpperArm")
		local s = upper and upper:FindFirstChild("RightShoulder")
		if not s then
			local torso = character:FindFirstChild("Torso")
			s = torso and torso:FindFirstChild("Right Shoulder")
		end
		return s
	end
	local upperTorso = character:FindFirstChild("UpperTorso")
	local w = upperTorso and upperTorso:FindFirstChild("Waist")
	if not w then
		local root = character:FindFirstChild("HumanoidRootPart")
		w = root and root:FindFirstChild("RootJoint")
	end
	return w
end

local playing = {} -- character -> { emote, start, joints = { kind -> { joint, c0 } } }

local function stop(character)
	local p = playing[character]
	if not p then
		return
	end
	playing[character] = nil
	for _, j in pairs(p.joints) do
		if j.joint.Parent and j.joint:IsA("Motor6D") then
			j.joint.C0 = j.c0
		end
	end
end

EmoteEvent.OnClientEvent:Connect(function(who, id)
	local emote = EMOTES[id]
	local character = typeof(who) == "Instance" and who:IsA("Player") and who.Character
	if not emote or not character then
		return
	end
	stop(character)
	local joints = {}
	for _, kind in ipairs({ "shoulder", "waist" }) do
		local j = jointOf(character, kind)
		if j then
			joints[kind] = { joint = j, c0 = j:IsA("Motor6D") and j.C0 or nil }
		end
	end
	playing[character] = { emote = emote, start = os.clock(), joints = joints }
end)

-- PreSimulation идёт после того, как Animator записал позу ходьбы: поворот ложится поверх неё
RunService.PreSimulation:Connect(function()
	local now = os.clock()
	for character, p in pairs(playing) do
		local t = now - p.start
		if t >= p.emote.duration or not character.Parent then
			stop(character)
		else
			local pose = p.emote.pose(t, p.emote.duration)
			for kind, rot in pairs(pose) do
				local j = p.joints[kind]
				if j and j.joint.Parent then
					if j.c0 then
						j.joint.C0 = CFrame.new(j.c0.Position) * rot * (j.c0 - j.c0.Position)
					else
						j.joint.Transform = rot
					end
				end
			end
		end
	end
end)

Players.PlayerRemoving:Connect(function(p)
	if p.Character then
		stop(p.Character)
	end
end)
