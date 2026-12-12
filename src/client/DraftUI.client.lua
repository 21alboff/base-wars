-- LocalScript "DraftUI" -> StarterPlayer > StarterPlayerScripts
-- Экран подготовки армии и счёт матча. Интерфейс создаётся кодом.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local remotes = ReplicatedStorage:WaitForChild("BattleRemotes")
local StateEvent = remotes:WaitForChild("State")
local DraftEvent = remotes:WaitForChild("Draft")
local NewMatchEvent = remotes:WaitForChild("NewMatch")

local player = Players.LocalPlayer

------------------------------------------------------------------
-- Помощники для интерфейса
------------------------------------------------------------------
local function make(className, props, parent)
	local inst = Instance.new(className)
	for k, v in pairs(props) do
		inst[k] = v
	end
	inst.Parent = parent
	return inst
end

local function corner(parent)
	make("UICorner", { CornerRadius = UDim.new(0, 6) }, parent)
end

local function label(parent, text, size, pos)
	return make("TextLabel", {
		BackgroundTransparency = 1,
		Size = size,
		Position = pos,
		Text = text,
		TextColor3 = Color3.new(1, 1, 1),
		Font = Enum.Font.GothamBold,
		TextSize = 16,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true,
	}, parent)
end

local function button(parent, text, size, pos, color, onClick)
	local b = make("TextButton", {
		Size = size,
		Position = pos or UDim2.new(),
		Text = text,
		BackgroundColor3 = color,
		TextColor3 = Color3.new(1, 1, 1),
		Font = Enum.Font.GothamBold,
		TextSize = 14,
		AutoButtonColor = true,
	}, parent)
	corner(b)
	b.MouseButton1Click:Connect(onClick)
	return b
end

------------------------------------------------------------------
-- Каркас
------------------------------------------------------------------
local gui = make("ScreenGui", { Name = "BattleUI", ResetOnSpawn = false }, player:WaitForChild("PlayerGui"))

local header = make("Frame", {
	Size = UDim2.new(0, 620, 0, 64),
	Position = UDim2.new(0.5, -310, 0, 8),
	BackgroundColor3 = Color3.fromRGB(25, 25, 35),
	BackgroundTransparency = 0.2,
}, gui)
corner(header)
local headerText = label(header, "Нажмите «Начать матч»", UDim2.new(1, -16, 0, 26), UDim2.new(0, 8, 0, 4))
local messageText = label(header, "", UDim2.new(1, -16, 0, 30), UDim2.new(0, 8, 0, 30))
messageText.Font = Enum.Font.Gotham
messageText.TextSize = 14

local panel = make("Frame", {
	Size = UDim2.new(0, 620, 0, 300),
	Position = UDim2.new(0.5, -310, 1, -310),
	BackgroundColor3 = Color3.fromRGB(25, 25, 35),
	BackgroundTransparency = 0.15,
	Visible = false,
}, gui)
corner(panel)

local enemyText = label(panel, "", UDim2.new(1, -16, 0, 22), UDim2.new(0, 8, 0, 4))
enemyText.TextSize = 13
enemyText.Font = Enum.Font.Gotham

local rowFrame = make("Frame", {
	BackgroundTransparency = 1,
	Size = UDim2.new(1, -16, 0, 28),
	Position = UDim2.new(0, 8, 0, 30),
}, panel)
make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6) }, rowFrame)

local shop = make("Frame", {
	BackgroundTransparency = 1,
	Size = UDim2.new(1, -16, 0, 130),
	Position = UDim2.new(0, 8, 0, 64),
}, panel)
make("UIGridLayout", {
	CellSize = UDim2.fromOffset(146, 28),
	CellPadding = UDim2.fromOffset(6, 5),
	SortOrder = Enum.SortOrder.LayoutOrder,
}, shop)

local armyText = label(panel, "", UDim2.new(1, -16, 0, 20), UDim2.new(0, 8, 0, 198))
armyText.TextSize = 14

local armyList = make("Frame", {
	BackgroundTransparency = 1,
	Size = UDim2.new(1, -16, 0, 30),
	Position = UDim2.new(0, 8, 0, 222),
}, panel)
make("UIListLayout", {
	FillDirection = Enum.FillDirection.Horizontal,
	Padding = UDim.new(0, 4),
	SortOrder = Enum.SortOrder.LayoutOrder,
}, armyList)

------------------------------------------------------------------
-- Состояние
------------------------------------------------------------------
local state = nil
local timeLeft = 0
local draft = {}
local selectedRow = 1
local lastPrepTurn = -1
local rowButtons = {}

local ROW_SHORT = { "П", "С", "З" }

local function spentGold()
	local s = 0
	for _, it in ipairs(draft) do
		s += Config.Ranks[it.rank].cost
	end
	return s
end

local function legendsInDraft()
	local n = 0
	for _, it in ipairs(draft) do
		if Config.Ranks[it.rank].maxPerArmy then
			n += 1
		end
	end
	return n
end

local function clearChildren(frame)
	for _, c in ipairs(frame:GetChildren()) do
		if c:IsA("GuiButton") then
			c:Destroy()
		end
	end
end

local refreshAll -- объявлено ниже

local function canBuy(rankIndex)
	local rk = Config.Ranks[rankIndex]
	if not state or #draft >= Config.ArmySlots then
		return false
	end
	if spentGold() + rk.cost > (state.gold or 0) then
		return false
	end
	if rk.maxPerArmy and legendsInDraft() >= rk.maxPerArmy then
		return false
	end
	return true
end

local function refreshShop()
	clearChildren(shop)
	local turn = state and state.turn or 1
	local order = 0
	for r, rk in ipairs(Config.Ranks) do
		if rk.unlockTurn <= turn then
			for _, class in ipairs(Config.ClassOrder) do
				local cls = Config.Classes[class]
				order += 1
				local ok = canBuy(r)
				local b = button(
					shop,
					cls.short .. " " .. rk.roman .. "  (" .. rk.cost .. " з.)",
					UDim2.fromOffset(146, 28),
					nil,
					ok and cls.color:Lerp(Color3.new(0, 0, 0), 0.35) or Color3.fromRGB(70, 70, 70),
					function()
						if canBuy(r) then
							table.insert(draft, { class = class, rank = r, row = selectedRow })
							refreshAll()
						end
					end
				)
				b.LayoutOrder = order
			end
		end
	end
end

local function refreshArmy()
	clearChildren(armyList)
	for i, it in ipairs(draft) do
		local cls = Config.Classes[it.class]
		local rk = Config.Ranks[it.rank]
		local b = button(
			armyList,
			cls.short .. " " .. rk.roman .. " " .. ROW_SHORT[it.row],
			UDim2.fromOffset(70, 28),
			nil,
			cls.color:Lerp(Color3.new(0, 0, 0), 0.35),
			function()
				table.remove(draft, i)
				refreshAll()
			end
		)
		b.LayoutOrder = i
		b.TextSize = 12
	end
	local gold = state and state.gold or 0
	armyText.Text = string.format(
		"Армия %d/%d · осталось золота %d из %d · нажмите на юнита, чтобы убрать",
		#draft, Config.ArmySlots, gold - spentGold(), gold
	)
end

local function refreshRows()
	for i, b in ipairs(rowButtons) do
		b.BackgroundColor3 = (i == selectedRow) and Color3.fromRGB(80, 140, 255) or Color3.fromRGB(60, 60, 75)
	end
end

local function formatArmy(army)
	if not army or #army == 0 then
		return "нет данных"
	end
	local counts, order = {}, {}
	for _, it in ipairs(army) do
		local key = Config.Classes[it.class].short .. " " .. Config.Ranks[it.rank].roman
		if not counts[key] then
			counts[key] = 0
			table.insert(order, key)
		end
		counts[key] += 1
	end
	local parts = {}
	for _, key in ipairs(order) do
		table.insert(parts, key .. " ×" .. counts[key])
	end
	return table.concat(parts, ", ")
end

function refreshAll()
	refreshShop()
	refreshArmy()
	refreshRows()
	if state then
		enemyText.Text = "Прошлая армия врага: " .. formatArmy(state.enemyLastArmy)
	end
end

for i, name in ipairs(Config.RowNames) do
	local b = button(rowFrame, "Ряд: " .. name, UDim2.fromOffset(150, 28), nil, Color3.fromRGB(60, 60, 75), function()
		selectedRow = i
		refreshRows()
	end)
	rowButtons[i] = b
end

button(panel, "В бой!", UDim2.fromOffset(200, 36), UDim2.new(1, -208, 1, -44), Color3.fromRGB(200, 60, 50), function()
	DraftEvent:FireServer(draft)
	panel.Visible = false
	messageText.Text = "Ждём бой..."
end)

local startButton = button(gui, "Начать матч", UDim2.fromOffset(220, 50), UDim2.new(0.5, -110, 0.5, -25), Color3.fromRGB(60, 170, 80), function()
	NewMatchEvent:FireServer()
end)
startButton.TextSize = 20

------------------------------------------------------------------
-- События сервера
------------------------------------------------------------------
StateEvent.OnClientEvent:Connect(function(s)
	state = s
	timeLeft = s.timeLeft or 0

	if s.phase == "prep" and s.turn ~= lastPrepTurn then
		lastPrepTurn = s.turn
		draft = {}
	end
	if s.phase == "ended" then
		lastPrepTurn = -1
	end

	panel.Visible = (s.phase == "prep")
	startButton.Visible = (s.phase == "ended")
	startButton.Text = "Новый матч"
	messageText.Text = s.message or ""
	refreshAll()
end)

RunService.Heartbeat:Connect(function(dt)
	if not state or not state.turn then
		return
	end
	timeLeft = math.max(0, timeLeft - dt)
	local my = state.myMaxHp and state.myMaxHp > 0 and math.floor(state.myHp / state.myMaxHp * 100) or 0
	local en = state.enemyMaxHp and state.enemyMaxHp > 0 and math.floor(state.enemyHp / state.enemyMaxHp * 100) or 0
	local text = string.format(
		"Ход %d/%d · Золото %d · Ваша база %d%% · База врага %d%%",
		state.turn, state.maxTurns or Config.MaxTurns, state.gold or 0, my, en
	)
	if state.phase == "prep" then
		text ..= string.format(" · %d с", math.ceil(timeLeft))
	end
	headerText.Text = text
end)
