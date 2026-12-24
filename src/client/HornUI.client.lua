-- LocalScript "HornUI" -> StarterPlayerScripts.Client
-- Рог последнего рубежа: способность стороны, у которой пали внешние башни всех трёх линий.
-- Круглая иконка появляется, когда сервер ставит атрибут HornOpen. Нажатие (или R) сразу усиливает все три линии,
-- выбирать ничего не нужно. Условие и откат проверяет сервер (BattleServer), числа — Config.LaneDefense.horn.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local HornEvent = ReplicatedStorage:WaitForChild("BattleRemotes"):WaitForChild("Horn")
local UiFit = require(script.Parent:WaitForChild("UiFit"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local CooldownDial = require(script.Parent:WaitForChild("CooldownDial"))

local H = Config.LaneDefense.horn
local player = Players.LocalPlayer
local READY, WAITING = Color3.fromRGB(255, 200, 90), Color3.fromRGB(90, 90, 110)

local function make(className, props, parent)
	local inst = Instance.new(className)
	for k, v in pairs(props) do
		inst[k] = v
	end
	inst.Parent = parent
	return inst
end

local gui = make("ScreenGui", { Name = "HornUI", ResetOnSpawn = false, DisplayOrder = 1 }, player:WaitForChild("PlayerGui"))
local button = make("TextButton", {
	Name = "Horn",
	BackgroundColor3 = Color3.fromRGB(30, 30, 38),
	BackgroundTransparency = 0.15,
	Text = "",
	Visible = false,
}, gui)
button:SetAttribute("NoTheme", true) -- тема рисует прямоугольные кнопки, круглую иконку оформляем сами
make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, button)
local stroke = make("UIStroke", { ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Thickness = 2, Color = READY }, button)
local icon = Theme.picture(button, "HornIcon", "horn", 40)
icon.AnchorPoint, icon.Position, icon.Size = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.78, 0.78)
local dial = CooldownDial.new(button, 15)
local keyText = make("TextLabel", {
	Name = "Key",
	Size = UDim2.fromOffset(20, 20),
	Position = UDim2.fromOffset(-4, -4),
	BackgroundColor3 = Color3.fromRGB(18, 18, 24),
	BackgroundTransparency = 0.1,
	Font = Enum.Font.GothamBold,
	TextSize = 13,
	TextColor3 = Color3.fromRGB(255, 220, 120),
	Text = "R",
	ZIndex = 5,
}, button)
make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, keyText)
local nameText = make("TextLabel", {
	Name = "Title",
	BackgroundTransparency = 1,
	Size = UDim2.new(1, 0, 0, 14),
	Position = UDim2.new(0, 0, 1, 2),
	Font = Enum.Font.GothamBold,
	TextSize = 12,
	TextColor3 = Color3.new(1, 1, 1),
	TextStrokeTransparency = 0.2,
	Text = "Рог",
}, button)

UiFit.onResize(gui, function()
	local touch = UiFit.isTouch()
	if touch then
		local place = UiFit.touchLayout(gui).HeroHorn
		button.Position = UDim2.new(1, place.x, 1, place.y)
		button.Size = UDim2.fromOffset(place.size, place.size)
	else
		-- над правым краем полосы здоровья (SkillsUI): по бокам карта и армия
		button.Position = UDim2.new(0.5, 94, 1, -248)
		button.Size = UDim2.fromOffset(56, 56)
	end
	keyText.Visible = not touch
	nameText.Visible = not touch
end)

local function open()
	return player:GetAttribute("HornOpen") == true and player:GetAttribute("MatchSide") ~= nil
		and workspace:GetAttribute("MatchOver") ~= true
end
local function blow()
	if open() and (player:GetAttribute("CD_Horn") or 0) <= workspace:GetServerTimeNow() then
		HornEvent:FireServer()
	end
end
button.Activated:Connect(function(input)
	if not UiFit.isGestureInput(input) then
		blow()
	end
end)
UserInputService.InputBegan:Connect(function(input, processed)
	if not processed and (input.KeyCode == Enum.KeyCode.R or input.KeyCode == Enum.KeyCode.DPadUp) then
		blow()
	end
end)

RunService.RenderStepped:Connect(function()
	local show = open()
	button.Visible = show
	if not show then
		return
	end
	local now = workspace:GetServerTimeNow()
	local readyAt = player:GetAttribute("CD_Horn") or 0
	local waiting = readyAt > now
	dial.wait(readyAt, now, H.cooldown)
	stroke.Color = waiting and WAITING or READY
	-- готовый Рог дышит рамкой: способность новая и редкая, её легко не заметить
	stroke.Thickness = waiting and 2 or 3 + math.sin(os.clock() * 4)
end)
