-- LocalScript "HornUI" -> StarterPlayerScripts.Client
-- Рог последнего рубежа: способность стороны, у которой пали внешние башни всех трёх линий.
-- Кнопка появляется, когда сервер ставит атрибут HornOpen. Нажатие (или R) открывает выбор линии: Верх, Центр, Низ
-- (или 1, 2, 3). Условие и перезарядку проверяет сервер (BattleServer), числа — Config.LaneDefense.horn.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Remotes = ReplicatedStorage:WaitForChild("BattleRemotes")
local StateEvent = Remotes:WaitForChild("State")
local HornEvent = Remotes:WaitForChild("Horn")
local UiFit = require(script.Parent:WaitForChild("UiFit"))
local Theme = require(script.Parent:WaitForChild("Theme"))

local H = Config.LaneDefense.horn
local player = Players.LocalPlayer
local READY, WAITING = Color3.fromRGB(255, 200, 90), Color3.fromRGB(90, 90, 110)
local LANE = Color3.fromRGB(150, 70, 50)
local LANE_KEYS = { [Enum.KeyCode.One] = 1, [Enum.KeyCode.Two] = 2, [Enum.KeyCode.Three] = 3 }

local function make(className, props, parent)
	local inst = Instance.new(className)
	for k, v in pairs(props) do
		inst[k] = v
	end
	inst.Parent = parent
	return inst
end

local gui = make("ScreenGui", { Name = "HornUI", ResetOnSpawn = false, DisplayOrder = 1 }, player:WaitForChild("PlayerGui"))

------------------------------------------------------------------
-- Кнопка
------------------------------------------------------------------
local button = make("TextButton", {
	Name = "Horn",
	BackgroundColor3 = Color3.fromRGB(30, 30, 38),
	BackgroundTransparency = 0.15,
	Text = "",
	Visible = false,
}, gui)
make("UICorner", { CornerRadius = UDim.new(0, 8) }, button)
local stroke = make("UIStroke", { Thickness = 2, Color = READY }, button)
local icon = Theme.picture(button, "HornIcon", "horn", 50)
local keyText = make("TextLabel", {
	BackgroundTransparency = 1,
	Size = UDim2.new(1, -8, 0, 16),
	Position = UDim2.fromOffset(4, 3),
	Font = Enum.Font.GothamBold,
	TextSize = 13,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextColor3 = Color3.fromRGB(255, 220, 120),
	Text = "R",
}, button)
local nameText = make("TextLabel", {
	BackgroundTransparency = 1,
	Size = UDim2.new(1, -6, 0, 18),
	Position = UDim2.new(0, 3, 1, -19),
	Font = Enum.Font.GothamBold,
	TextSize = 13,
	TextColor3 = Color3.new(1, 1, 1),
	Text = "Рог",
}, button)
local shade = make("Frame", {
	Size = UDim2.fromScale(1, 0),
	AnchorPoint = Vector2.new(0, 1),
	Position = UDim2.fromScale(0, 1),
	BackgroundColor3 = Color3.new(0, 0, 0),
	BackgroundTransparency = 0.45,
	BorderSizePixel = 0,
	ZIndex = 2,
}, button)
local cdText = make("TextLabel", {
	BackgroundTransparency = 1,
	Size = UDim2.fromScale(1, 1),
	Font = Enum.Font.GothamBlack,
	TextSize = 20,
	TextColor3 = Color3.new(1, 1, 1),
	TextStrokeTransparency = 0.3,
	Text = "",
	ZIndex = 3,
}, button)

UiFit.onResize(gui, function()
	local touch = UiFit.isTouch()
	local side = 64
	if touch then
		local place = UiFit.touchLayout(gui).HeroHorn
		side = place.size
		button.Position = UDim2.new(1, place.x, 1, place.y)
	else
		button.Position = UDim2.new(0.5, 86, 1, -242) -- над правым краем полосы здоровья (SkillsUI): по бокам карта и армия
	end
	button.Size = UDim2.fromOffset(side, side)
	local s = touch and side - 8 or 40
	icon.Size = UDim2.fromOffset(s, s)
	icon.Position = UDim2.fromOffset((side - s) / 2, touch and 4 or 5)
	keyText.Visible = not touch
	nameText.Visible = not touch or not icon.Visible
end)

------------------------------------------------------------------
-- Выбор линии
------------------------------------------------------------------
local LANE_W, LANE_H, GAP = 108, 56, 8
local panel = make("Frame", {
	Name = "Lanes",
	Size = UDim2.fromOffset(3 * LANE_W + 4 * GAP, 32 + LANE_H + GAP),
	BackgroundColor3 = Color3.fromRGB(28, 28, 36),
	BackgroundTransparency = 0.08,
	Visible = false,
}, gui)
make("UICorner", { CornerRadius = UDim.new(0, 8) }, panel)
make("UIStroke", { Thickness = 2, Color = READY }, panel)
make("TextLabel", {
	Name = "Title",
	BackgroundTransparency = 1,
	Size = UDim2.new(1, -16, 0, 24),
	Position = UDim2.fromOffset(8, 4),
	Font = Enum.Font.GothamBold,
	TextSize = 15,
	TextColor3 = Color3.new(1, 1, 1),
	Text = "Какую линию защитить?",
}, panel)
UiFit.fit(panel)

local towers = nil -- прочность башен своих линий из состояния матча, 0..1 от всех четырёх
local laneButtons = {}

local function readyIn()
	return (player:GetAttribute("CD_Horn") or 0) - workspace:GetServerTimeNow()
end
local function open()
	return player:GetAttribute("HornOpen") == true and player:GetAttribute("MatchSide") ~= nil
		and workspace:GetAttribute("MatchOver") ~= true
end
-- Выбор решения армии важнее: у него срок и те же клавиши 1, 2, 3
local function armyChoosing()
	return player:GetAttribute("ArmyChoosing") == true
end
local function closeLanes()
	panel.Visible = false
	if GuiService.SelectedObject and GuiService.SelectedObject:IsDescendantOf(panel) then
		GuiService.SelectedObject = nil
	end
end
local function blow(place)
	if open() and readyIn() <= 0 then
		HornEvent:FireServer(Config.lanePlace(place, player:GetAttribute("MatchSide")))
	end
	closeLanes()
end

for place, text in ipairs(Config.LaneNames) do
	local b = make("TextButton", {
		Name = "Lane" .. place,
		Size = UDim2.fromOffset(LANE_W, LANE_H),
		Position = UDim2.fromOffset(GAP + (place - 1) * (LANE_W + GAP), 32),
		BackgroundColor3 = LANE,
		Font = Enum.Font.GothamBold,
		TextSize = 14,
		TextColor3 = Color3.new(1, 1, 1),
		Text = text,
	}, panel)
	make("UICorner", { CornerRadius = UDim.new(0, 6) }, b)
	laneButtons[place] = b
	b.Activated:Connect(function(input)
		if not UiFit.isGestureInput(input) then
			blow(place)
		end
	end)
end

-- На кнопке линии видно, сколько прочности осталось у башен её ворот: их Рог и усилит
local function refreshLanes()
	for place, b in ipairs(laneButtons) do
		local share = towers and towers[Config.lanePlace(place, player:GetAttribute("MatchSide"))]
		local title = UiFit.isTouch() and Config.LaneNames[place] or place .. " · " .. Config.LaneNames[place]
		-- внешние башни уже пали, это половина прочности линии
		local left = share and math.ceil(math.min(1, share * 2) * 100)
		b.Text = not left and title or title .. "\n" .. (left > 0 and "башни " .. left .. "%" or "башен нет")
	end
end

local function toggle(input)
	if panel.Visible then
		closeLanes()
	elseif open() and readyIn() <= 0 and not armyChoosing() then
		refreshLanes()
		panel.Visible = true
		if input and input.UserInputType == Enum.UserInputType.Gamepad1 then
			GuiService.SelectedObject = laneButtons[2]
		end
	end
end
button.Activated:Connect(function(input)
	if not UiFit.isGestureInput(input) then
		toggle(input)
	end
end)
UserInputService.InputBegan:Connect(function(input, processed)
	if processed then
		return
	end
	if input.KeyCode == Enum.KeyCode.R or input.KeyCode == Enum.KeyCode.DPadUp then
		toggle(input)
	elseif panel.Visible and LANE_KEYS[input.KeyCode] then
		blow(LANE_KEYS[input.KeyCode])
	end
end)

StateEvent.OnClientEvent:Connect(function(state)
	towers = state.myTowers or towers
	if panel.Visible then
		refreshLanes()
	end
end)

player:GetAttributeChangedSignal("ArmyChoosing"):Connect(function()
	if armyChoosing() then
		closeLanes()
	end
end)

RunService.RenderStepped:Connect(function()
	local show = open()
	button.Visible = show
	if not show then
		if panel.Visible then
			closeLanes()
		end
		return
	end
	local left = readyIn()
	stroke.Color = left > 0 and WAITING or READY
	-- готовый Рог дышит рамкой: способность новая и редкая, её легко не заметить
	stroke.Thickness = left > 0 and 2 or 3 + math.sin(os.clock() * 4)
	shade.Size = UDim2.fromScale(1, math.clamp(left / H.cooldown, 0, 1))
	local s = math.ceil(left)
	cdText.Text = left > 0 and string.format("%d:%02d", s // 60, s % 60) or ""
end)
