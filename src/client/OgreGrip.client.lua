-- LocalScript "OgreGrip" -> StarterPlayerScripts.Client
-- Огр схватил игрока (атрибут Held — сколько нажатий нужно, HeldTaps — сколько уже засчитано, ставит Server/OgreFight):
-- посреди экрана бьётся большая кнопка «Вырвись!». Считается любое частое нажатие: палец в любом месте экрана, мышь,
-- пробел, кнопка геймпада — попадать в кнопку не нужно.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local ActionEvent = ReplicatedStorage:WaitForChild("HeroRemotes"):WaitForChild("Action")
local UiFit = require(script.Parent:WaitForChild("UiFit"))
local player = Players.LocalPlayer

local GOLD, PURPLE = Color3.fromRGB(255, 200, 80), Color3.fromRGB(84, 30, 92)

local function make(className, props, parent)
	local inst = Instance.new(className)
	for k, v in pairs(props) do
		inst[k] = v
	end
	inst.Parent = parent
	return inst
end

local gui = make("ScreenGui", { Name = "OgreGrip", ResetOnSpawn = false, DisplayOrder = 40, Enabled = false }, player:WaitForChild("PlayerGui"))
local plate = make("Frame", {
	Name = "Plate", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.66), Size = UDim2.fromOffset(250, 84),
	BackgroundColor3 = PURPLE, BackgroundTransparency = 0.12, Active = false,
}, gui)
make("UICorner", { CornerRadius = UDim.new(0, 18) }, plate)
make("UIStroke", { Thickness = 3, Color = GOLD }, plate)
local scale = make("UIScale", {}, plate)
make("TextLabel", {
	Name = "Title", BackgroundTransparency = 1, Position = UDim2.fromOffset(10, 6), Size = UDim2.new(1, -20, 0, 34),
	Font = Enum.Font.GothamBlack, TextScaled = true, TextColor3 = Color3.new(1, 1, 1), Text = "ВЫРВИСЬ!",
}, plate)
local hint = make("TextLabel", {
	Name = "Hint", BackgroundTransparency = 1, Position = UDim2.fromOffset(10, 40), Size = UDim2.new(1, -20, 0, 16),
	Font = Enum.Font.GothamBold, TextSize = 14, TextColor3 = GOLD, Text = "",
}, plate)
local track = make("Frame", {
	Name = "Track", Position = UDim2.new(0, 14, 1, -22), Size = UDim2.new(1, -28, 0, 12), BackgroundColor3 = Color3.fromRGB(30, 12, 34),
}, plate)
make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, track)
local fill = make("Frame", { Name = "Fill", Size = UDim2.fromScale(0, 1), BackgroundColor3 = GOLD }, track)
make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, fill)

-- полоска поделена на столько частей, сколько нужно нажатий: видно, что каждое засчитано
local function divide(parts)
	for _, d in ipairs(track:GetChildren()) do
		if d.Name == "Split" then
			d:Destroy()
		end
	end
	for i = 1, parts - 1 do
		make("Frame", {
			Name = "Split", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(i / parts, 0), Size = UDim2.new(0, 3, 1, 0),
			BackgroundColor3 = PURPLE, BorderSizePixel = 0, ZIndex = 3,
		}, track)
	end
end

local need, sent, bump = nil, 0, 0

local function refresh()
	local now = player:GetAttribute("Held")
	if now and now ~= need then
		divide(now)
	end
	need = now
	gui.Enabled = need ~= nil
	if not need then
		sent = 0
		return
	end
	sent = math.max(sent, player:GetAttribute("HeldTaps") or 0)
	hint.Text = UiFit.isTouch() and "Часто нажимайте на экран" or "Часто нажимайте мышь или пробел"
	fill.Size = UDim2.fromScale(math.clamp(sent / need, 0, 1), 1)
end
player:GetAttributeChangedSignal("Held"):Connect(refresh)
player:GetAttributeChangedSignal("HeldTaps"):Connect(refresh)
refresh()

local KEYS = { [Enum.KeyCode.Space] = true, [Enum.KeyCode.E] = true, [Enum.KeyCode.ButtonA] = true, [Enum.KeyCode.ButtonX] = true, [Enum.KeyCode.ButtonR2] = true }
UserInputService.InputBegan:Connect(function(input)
	local kind = input.UserInputType
	if need and (kind == Enum.UserInputType.Touch or kind == Enum.UserInputType.MouseButton1 or KEYS[input.KeyCode]) then
		ActionEvent:FireServer("breakFree")
		sent = math.min(sent + 1, need) -- полоска отвечает сразу, не дожидаясь сервера
		bump = 1
		refresh()
	end
end)

RunService.RenderStepped:Connect(function(dt)
	if need then
		bump = math.max(0, bump - dt * 7)
		scale.Scale = 1 + 0.05 * math.sin(os.clock() * 9) + 0.12 * bump
	end
end)
