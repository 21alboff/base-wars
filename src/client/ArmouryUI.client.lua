-- LocalScript "ArmouryUI" -> StarterPlayerScripts.Client
-- Оружейная на Арене: какой вид оружия держать в руке. Выбирать можно из открытых, на урон вид не влияет.
-- Открывается у своей стойки (ProximityPrompt "WeaponRack") и кнопкой «Оружейная» в окне оружия (TrialUI).
-- Выбор уходит серверу (TrialRemotes.Request "look"), он проверяет его и меняет оружие в руке. Помещается на 640×360.

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ArenaWeapons = require(Shared:WaitForChild("ArenaWeapons"))
local Rules = require(Shared:WaitForChild("TrialRules"))
local OneWindow = require(script.Parent:WaitForChild("OneWindow"))
local UiFit = require(script.Parent:WaitForChild("UiFit"))

local remotes = ReplicatedStorage:WaitForChild("TrialRemotes")
local StateEvent = remotes:WaitForChild("State")
local RequestEvent = remotes:WaitForChild("Request")

local player = Players.LocalPlayer

local function make(className, props, parent)
	local o = Instance.new(className)
	for k, v in pairs(props) do
		o[k] = v
	end
	o.Parent = parent
	return o
end

local GOLD = Color3.fromRGB(255, 214, 110)
local MUTED = Color3.fromRGB(196, 184, 164)
local CARD, CHOSEN, CLOSED = Color3.fromRGB(58, 46, 38), Color3.fromRGB(120, 84, 36), Color3.fromRGB(36, 30, 27)
local W, H, PAD, GAP = 600, 324, 14, 7
local COLS = 5
local CARD_W = (W - 2 * PAD - GAP * (COLS - 1)) / COLS
local CARD_H = 122

local gui = make("ScreenGui", { Name = "ArmouryUI", ResetOnSpawn = false, DisplayOrder = 7, Enabled = false }, player:WaitForChild("PlayerGui"))
OneWindow.add(gui, "Enabled")
local window = make("Frame", { Name = "Window", Size = UDim2.fromOffset(W, H), BackgroundColor3 = Color3.fromRGB(26, 21, 18),
	BackgroundTransparency = 0.03, BorderSizePixel = 0 }, gui)
make("UICorner", { CornerRadius = UDim.new(0, 10) }, window)
make("UIStroke", { Color = GOLD, Thickness = 2, Transparency = 0.3 }, window)
UiFit.fit(window, { margin = 8 })

local function label(parent, name, x, y, w, h, size, color, props)
	local t = make("TextLabel", { Name = name, BackgroundTransparency = 1, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h),
		Font = Enum.Font.GothamBold, TextSize = size, TextColor3 = color, TextWrapped = true, Text = "" }, parent)
	for k, v in pairs(props or {}) do
		t[k] = v
	end
	return t
end
local LEFT = { TextXAlignment = Enum.TextXAlignment.Left }
label(window, "Title", PAD, 7, 300, 24, 20, GOLD, LEFT).Text = "Оружейная"
label(window, "Hint", PAD, 32, 330, 18, 13, MUTED, LEFT).Text = "Меняется только вид. Урон зависит от уровня"

local function button(parent, name, x, y, w, h, color, text)
	local b = make("TextButton", { Name = name, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), BackgroundColor3 = color,
		Font = Enum.Font.GothamBold, TextSize = 14, TextColor3 = Color3.fromRGB(255, 240, 220), TextWrapped = true, Text = text }, parent)
	make("UICorner", { CornerRadius = UDim.new(0, 8) }, b)
	return b
end
local newest = button(window, "Newest", W - PAD - 48 - GAP - 172, 6, 172, 46, CARD, "Всегда самое новое")
local close = button(window, "Close", W - PAD - 48, 6, 48, 46, Color3.fromRGB(110, 60, 60), "X")
UiFit.keepCorner(close, window, 44)
close.Activated:Connect(function()
	gui.Enabled = false
end)

local function choose(look)
	RequestEvent:FireServer("look", look)
end
newest.Activated:Connect(function()
	choose(0)
end)

local weapon, look = 1, 0
local cards = {}
for level, def in ipairs(Rules.Weapons) do
	local col, row = (level - 1) % COLS, math.floor((level - 1) / COLS)
	local card = button(window, "Weapon_" .. level, PAD + col * (CARD_W + GAP), 60 + row * (CARD_H + GAP), CARD_W, CARD_H, CARD, "")
	local stroke = make("UIStroke", { Color = GOLD, Thickness = 2, Enabled = false, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, card)
	local cell = ArenaWeapons.ICON_CELL
	local picture = make("ImageLabel", { Name = "Picture", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 2),
		Size = UDim2.fromOffset(84, 84), Image = ArenaWeapons.ICONS, ImageRectSize = Vector2.new(cell, cell),
		ImageRectOffset = Vector2.new(col * cell, row * cell) }, card)
	local name = label(card, "WeaponName", 2, 84, CARD_W - 4, 34, 13, Color3.new(1, 1, 1))
	name.Text = def.name
	card.Activated:Connect(function()
		if level <= weapon then
			choose(level)
		end
	end)
	cards[level] = { card = card, picture = picture, name = name, stroke = stroke }
end

local function refresh()
	local worn = Rules.weaponLook({ weapon = weapon, look = look })
	for level, c in ipairs(cards) do
		local open = level <= weapon
		c.card.BackgroundColor3 = not open and CLOSED or level == worn and CHOSEN or CARD
		c.card.AutoButtonColor = open
		c.stroke.Enabled = level == worn
		c.picture.ImageColor3 = open and Color3.new(1, 1, 1) or Color3.fromRGB(26, 22, 20) -- закрытое видно силуэтом
		c.name.Text = open and Rules.Weapons[level].name or "Откроется на уровне " .. level
		c.name.TextColor3 = open and Color3.new(1, 1, 1) or MUTED
	end
	newest.BackgroundColor3 = look == 0 and CHOSEN or CARD
end
refresh()

StateEvent.OnClientEvent:Connect(function(state)
	if typeof(state) ~= "table" then
		return
	end
	weapon, look = state.weapon or 1, state.look or 0
	refresh()
	if not state.inside or state.run then
		gui.Enabled = false -- ушёл с Арены или начался бой
	end
end)

ProximityPromptService.PromptTriggered:Connect(function(prompt, who)
	if prompt.Name == "WeaponRack" and (who == nil or who == player) then
		gui.Enabled = true
	end
end)
