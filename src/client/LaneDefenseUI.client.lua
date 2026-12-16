-- LocalScript "LaneDefenseUI" -> StarterPlayerScripts.Client
-- Защита линий: прячет кнопки пушек и башен чужой стороны и показывает, что герой сидит за пушкой.
-- Сами пушка и укрепление работают на сервере (Server.LaneDefense).

local Players = game:GetService("Players")

local player = Players.LocalPlayer

-- Кнопки чужой стороны не видны: у каждой кнопки атрибут Side
local function apply(prompt)
	if not prompt:IsA("ProximityPrompt") or not prompt:GetAttribute("Side") then
		return
	end
	if prompt.Name ~= "Cannon" and prompt.Name ~= "Fortify" then
		return
	end
	local mine = prompt:GetAttribute("Side") == player:GetAttribute("MatchSide")
	if not mine then
		prompt.Enabled = false
	end
end

local function scan()
	local arena = workspace:FindFirstChild("Arena")
	if arena then
		for _, d in ipairs(arena:GetDescendants()) do
			apply(d)
		end
	end
end

workspace.DescendantAdded:Connect(function(d)
	if d:IsA("ProximityPrompt") then
		task.defer(apply, d)
	end
end)
player:GetAttributeChangedSignal("MatchSide"):Connect(scan)
scan()

-- Надпись, пока герой за пушкой
local gui = Instance.new("ScreenGui")
gui.Name = "LaneDefenseUI"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")
local label = Instance.new("TextLabel")
label.Size = UDim2.fromOffset(360, 30)
label.Position = UDim2.new(0.5, -180, 0, 128)
label.BackgroundColor3 = Color3.fromRGB(30, 28, 36)
label.BackgroundTransparency = 0.2
label.Font = Enum.Font.GothamBold
label.TextSize = 15
label.TextColor3 = Color3.fromRGB(255, 220, 140)
label.Visible = false
label.Parent = gui
local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 6)
corner.Parent = label

local LANES = { "верхней", "центральной", "нижней" }
local function refresh()
	local lane = player:GetAttribute("Gunner")
	label.Visible = lane ~= nil
	if lane then
		label.Text = string.format("За пушкой %s линии · попаданий %d · E — встать", LANES[lane] or "", player:GetAttribute("CannonHits") or 0)
	end
end
player:GetAttributeChangedSignal("Gunner"):Connect(refresh)
player:GetAttributeChangedSignal("CannonHits"):Connect(refresh)
refresh()
