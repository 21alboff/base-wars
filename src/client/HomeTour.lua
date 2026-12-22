-- ModuleScript "HomeTour" -> StarterPlayerScripts.Client
-- Облёт своего острова после начального квеста: камера отъезжает от героя и делает круг над берегом.
-- Герой в это время стоит, окна спрятаны, есть кнопка «Пропустить». Радиус и высота — Shared.HomeQuest.tour.

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local HomeQuest = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("HomeQuest"))
local player = Players.LocalPlayer

local HomeTour = {}

local LEAVE = 2.5 -- столько секунд камера отъезжает от героя
local stopNow = nil

local function smooth(t)
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

local gui = nil
local function screen()
	if gui then
		return gui
	end
	gui = Instance.new("ScreenGui")
	gui.Name, gui.ResetOnSpawn, gui.DisplayOrder, gui.Enabled = "HomeTour", false, 30, false
	local caption = Instance.new("TextLabel")
	caption.Name = "Caption"
	caption.AnchorPoint = Vector2.new(0.5, 0)
	caption.Position, caption.Size = UDim2.new(0.5, 0, 0, 14), UDim2.new(1, -24, 0, 34)
	caption.BackgroundTransparency = 1
	caption.Font, caption.TextSize = Enum.Font.GothamBlack, 26
	caption.TextColor3, caption.TextStrokeTransparency = Color3.fromRGB(255, 214, 110), 0.2
	caption.Text = "Ваш остров"
	caption.Parent = gui
	local skip = Instance.new("TextButton")
	skip.Name = "Skip"
	skip.AnchorPoint = Vector2.new(1, 1)
	skip.Position, skip.Size = UDim2.new(1, -14, 1, -14), UDim2.fromOffset(150, 48)
	skip.BackgroundColor3, skip.BackgroundTransparency = Color3.fromRGB(22, 26, 36), 0.2
	skip.Font, skip.TextSize, skip.TextColor3 = Enum.Font.GothamBold, 16, Color3.new(1, 1, 1)
	skip.Text = "Пропустить"
	skip.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = skip
	skip.Activated:Connect(function()
		if stopNow then
			stopNow()
		end
	end)
	gui.Parent = player:WaitForChild("PlayerGui")
	return gui
end

function HomeTour.isOn()
	return stopNow ~= nil
end

-- Запускает облёт локации land, стоящей в origin. done() зовётся один раз в конце, при пропуске тоже.
function HomeTour.play(land, origin, done)
	local root = player.Character and player.Character.PrimaryPart
	local camera = workspace.CurrentCamera
	if stopNow or not root or not camera then
		return done()
	end
	local mine = screen()
	local hidden = {}
	for _, g in ipairs(player.PlayerGui:GetChildren()) do
		if g:IsA("ScreenGui") and g ~= mine and g.Enabled then
			g.Enabled = false
			table.insert(hidden, g)
		end
	end
	mine.Enabled = true
	ProximityPromptService.Enabled = false
	local wasAnchored = root.Anchored
	root.Anchored = true
	camera.CameraType = Enum.CameraType.Scriptable

	local r, h = HomeQuest.tour(land)
	local from = camera.CFrame
	local at = origin:PointToObjectSpace(root.Position)
	local start = math.atan2(at.X, at.Z)
	local t = 0
	local links = {}
	function stopNow()
		stopNow = nil
		for _, c in ipairs(links) do
			c:Disconnect()
		end
		mine.Enabled = false
		for _, g in ipairs(hidden) do
			g.Enabled = true
		end
		ProximityPromptService.Enabled = true
		root.Anchored = wasAnchored
		camera.CameraType = Enum.CameraType.Custom
		done()
	end
	table.insert(links, RunService.RenderStepped:Connect(function(dt)
		t += math.min(dt, 0.2) -- подвисание не съедает облёт
		if t >= HomeQuest.TOUR_SECONDS then
			return stopNow()
		end
		local a = start + 2 * math.pi * smooth(t / HomeQuest.TOUR_SECONDS)
		local x, z = math.sin(a) * r, math.cos(a) * r
		local eye = Vector3.new(x, math.max(h, land.height(x, z) + 16), z)
		local cf = origin * CFrame.lookAt(eye, Vector3.new(0, 10, 0))
		camera.CFrame = t < LEAVE and from:Lerp(cf, smooth(t / LEAVE)) or cf
	end))
	-- матч забрал игрока, вышел из замка или герой переродился: камера возвращается сразу
	for _, name in ipairs({ "MatchSide", "HomeOrigin", "InTrials" }) do
		table.insert(links, player:GetAttributeChangedSignal(name):Connect(function()
			if stopNow then
				stopNow()
			end
		end))
	end
	table.insert(links, player.CharacterAdded:Connect(function()
		if stopNow then
			stopNow()
		end
	end))
end

return HomeTour
