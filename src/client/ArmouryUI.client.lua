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
local Glass = require(script.Parent:WaitForChild("Glass"))

local MUTED = Glass.MUTED
local W, H, PAD, GAP = 600, 324, 14, 7
local COLS = 5
local CARD_W = (W - 2 * PAD - GAP * (COLS - 1)) / COLS
local CARD_H = 122

local gui = make("ScreenGui", { Name = "ArmouryUI", ResetOnSpawn = false, DisplayOrder = 7, Enabled = false }, player:WaitForChild("PlayerGui"))
OneWindow.add(gui, "Enabled")
local window = make("Frame", { Name = "Window", Size = UDim2.fromOffset(W, H) }, gui)
Glass.panel(window, 18, 0.12)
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
label(window, "Title", PAD, 7, 300, 24, 20, Glass.TEXT, LEFT).Text = "Оружейная"
label(window, "Hint", PAD, 32, 330, 18, 13, MUTED, LEFT).Text = "Меняется только вид. Урон зависит от уровня"

local function button(parent, name, x, y, w, h, kind, text)
	local b = make("TextButton", { Name = name, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h),
		Font = Enum.Font.GothamBold, TextSize = 14, TextColor3 = Glass.TEXT, TextWrapped = true, Text = text }, parent)
	Glass.button(b, kind)
	return b
end
local newest = button(window, "Newest", W - PAD - 48 - GAP - 172, 6, 172, 46, "plain", "Всегда самое новое")
local close = button(window, "Close", W - PAD - 48, 6, 48, 46, "plain", "X")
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
	local card = button(window, "Weapon_" .. level, PAD + col * (CARD_W + GAP), 60 + row * (CARD_H + GAP), CARD_W, CARD_H, "plain", "")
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
	cards[level] = { card = card, picture = picture, name = name }
end

local function refresh()
	local worn = Rules.weaponLook({ weapon = weapon, look = look })
	for level, c in ipairs(cards) do
		local open = level <= weapon
		Glass.button(c.card, not open and "off" or level == worn and "on" or "plain")
		c.card.AutoButtonColor = open
		c.picture.ImageColor3 = open and Color3.new(1, 1, 1) or Color3.fromRGB(4, 6, 8) -- закрытое видно силуэтом
		c.name.Text = open and Rules.Weapons[level].name or "Откроется на уровне " .. level
		c.name.TextColor3 = open and Color3.new(1, 1, 1) or MUTED
	end
	Glass.button(newest, look == 0 and "on" or "plain")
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
