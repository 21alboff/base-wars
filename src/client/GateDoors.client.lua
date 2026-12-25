-- LocalScript "GateDoors" -> StarterPlayer > StarterPlayerScripts
-- Ворота своего замка поднимаются, когда к ним подходит свой игрок, и опускаются, когда он отошёл.
-- Так игрок выходит со двора к войскам и возвращается обратно во время боя.
--
-- Всё происходит только на этом клиенте: сервер и соперник видят ворота закрытыми.
-- Бой это не меняет: юниты идут по правилам BattleSim, а не по физике, и сквозь
-- открытую перед игроком створку враг не пройдёт. Чужие ворота перед игроком не открываются.
-- Когда башни линии пали и сервер поднял ворота сам (атрибут Broken), клиент их больше не трогает.
-- В передышку между ходами (атрибут workspace GatesLocked) ворота закрыты: с базы не выйти (правило ilias).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local remotes = ReplicatedStorage:WaitForChild("BattleRemotes")
local GateLift = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GateLift"))
local SoundBank = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SoundBank"))
local StateEvent = remotes:WaitForChild("State")

local player = Players.LocalPlayer

local OPEN_DISTANCE = 16 -- ближе этого (по земле, от центра проёма) ворота поднимаются
local CLOSE_DISTANCE = 22 -- дальше этого опускаются; разница не даёт воротам дёргаться на границе
local MAX_HEIGHT = 9 -- игрок на стене (её боевой ход выше) или на крыше над воротами их не открывает
local TWEEN = TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local mySide = nil
StateEvent.OnClientEvent:Connect(function(s)
	-- после конца матча сервер шлёт состояние без стороны: помним последнюю, чтобы со двора можно было выйти
	if s and not s.notice and s.side ~= nil then
		mySide = s.side
	end
end)

local opened = setmetatable({}, { __mode = "k" }) -- модель ворот -> true, если подняли мы
local tweens = setmetatable({}, { __mode = "k" })

local movedAt = setmetatable({}, { __mode = "k" }) -- когда створка поехала в последний раз

local function moveGate(model, root, open)
	movedAt[model] = os.clock()
	GateLift.stop(tweens[model])
	tweens[model] = GateLift.play(model, open, TWEEN)
	SoundBank.at(open and "DoorOpen" or "GateClose", root.Position)
end

local function update()
	local arena = workspace:FindFirstChild("Arena")
	if not arena then
		return
	end
	local character = player.Character
	local hrp = character and character:FindFirstChild("HumanoidRootPart")
	for _, model in ipairs(arena:GetChildren()) do
		if model:IsA("Model") and model.Name == "Gate" then
			local root = model.PrimaryPart
			local closed = model:GetAttribute("ClosedCFrame")
			local open = model:GetAttribute("OpenCFrame")
			if root and closed and open then
				if model:GetAttribute("Broken") then
					-- ворота подняли по правилам боя: дальше ими управляет сервер
					if tweens[model] then
						GateLift.stop(tweens[model])
						tweens[model] = nil
					end
					opened[model] = nil
					movedAt[model] = nil
				else
					local want = opened[model] == true
					if workspace:GetAttribute("GatesLocked") then
						want = false -- передышка: ворота закрыты до начала хода
					elseif hrp and mySide ~= nil and model:GetAttribute("Side") == mySide then
						local d = hrp.Position - closed.Position
						local flat = Vector2.new(d.X, d.Z).Magnitude
						local near = math.abs(d.Y) < MAX_HEIGHT
						if near and flat < OPEN_DISTANCE then
							want = true
						elseif not near or flat > CLOSE_DISTANCE then
							want = false
						end
					else
						want = false
					end
					if want ~= (opened[model] == true) then
						opened[model] = want or nil
						moveGate(model, root, want)
					elseif movedAt[model] and os.clock() - movedAt[model] > TWEEN.Time + 0.2 then
						GateLift.keep(model, want) -- секция подгрузилась позже остальных: иначе игрок упёрся бы в неё
					end
				end
			end
		end
	end
end

while true do
	update()
	task.wait(0.1)
end
