-- LocalScript "HealShow" -> StarterPlayerScripts.Client
-- Лечение своего героя видно (ролик ilias 23.12, «heal juice»): зелёная цифра «+N», зелёный отсвет на герое и кольцо
-- у ног. Полоску наполняет SkillsUI. Мелкие капли (руны, нить) копятся и показываются одной цифрой.
-- Лечение на базе идёт непрерывно и подписано на полоске, поэтому цифр там нет.

local Players = game:GetService("Players")

local Numbers = require(script.Parent:WaitForChild("DamageNumbers"))
local Punch = require(script.Parent:WaitForChild("HitPunch"))
local Fx = require(script.Parent:WaitForChild("StrikeFx"))

local player = Players.LocalPlayer
local GATHER = 0.25 -- столько ждём следующую каплю
local MOVED = 60 -- героя перенесли (вход на Арену, в лобби): старое лечение на новом месте не показываем
local SHOW, BIG = 0.03, 0.12 -- доли полного здоровья: с какой есть цифра и с какой кольцо

local function watch(character)
	local hum = character:WaitForChild("Humanoid", 10)
	local root = character:WaitForChild("HumanoidRootPart", 10)
	if not hum or not root then
		return
	end
	local last, grew = hum.Health, os.clock()
	local sum, turn = 0, 0
	local from = root.Position -- где началось лечение
	local function show()
		local amount, share = sum, sum / math.max(hum.MaxHealth, 1)
		sum = 0
		if (root.Position - from).Magnitude > MOVED or share < SHOW or hum.Health <= 0 or not character.Parent then
			return
		end
		Numbers.show({ position = root.Position + Vector3.new(0, 1.5, 0), text = "+" .. math.floor(amount + 0.5), color = Numbers.COLORS.heal,
			own = true, target = character, size = math.clamp(0.85 + share * 1.4, 0.85, 1.6) })
		if share >= BIG then
			Punch.white(character, false, Color3.fromRGB(120, 255, 140))
			Fx.ring({ center = root.Position - Vector3.new(0, 3, 0), r = 1.5, r1 = 5, width = 0.5, color = Color3.fromRGB(90, 255, 120), life = 0.55, thin = true })
		end
	end
	hum:GetPropertyChangedSignal("MaxHealth"):Connect(function()
		grew = os.clock() -- новый уровень или вещь поднимают здоровье вместе с пределом: это не лечение
	end)
	hum.HealthChanged:Connect(function(now)
		local gain = now - last
		last = now
		if gain <= 0 or player:GetAttribute("AtBase") then
			return
		end
		if sum <= 0 then
			from = root.Position
		end
		sum += gain
		turn += 1
		local mine = turn
		task.delay(GATHER, function()
			if os.clock() - grew < GATHER * 2 then
				sum = 0
			elseif mine == turn or sum >= hum.MaxHealth * 0.1 then
				show()
			end
		end)
	end)
end

player.CharacterAdded:Connect(watch)
if player.Character then
	task.spawn(watch, player.Character)
end
