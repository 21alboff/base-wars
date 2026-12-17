-- LocalScript "CollectionUI" -> StarterPlayerScripts.Client
-- Окно «Коллекция»: все 12 наград пути (Shared.MatchRewards.Collection) — что открыто, что надето, как получить.
-- «Надеть» и «Снять» просит сервер (CosmeticsRemotes.Equip), жест — CosmeticsRemotes.Emote; сервер проверяет сам.
-- Открыть из другого скрипта: PlayerGui.Collection.Open:Fire(). Окно помещается на телефон 640×360.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local MatchRewards = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("MatchRewards"))
local UiFit = require(script.Parent:WaitForChild("UiFit"))
local ProfileClient = require(script.Parent:WaitForChild("ProfileClient"))

local remotes = ReplicatedStorage:WaitForChild("CosmeticsRemotes")
local EquipEvent = remotes:WaitForChild("Equip")
local EmoteEvent = remotes:WaitForChild("Emote")

local player = Players.LocalPlayer

local function make(className, props, parent)
	local inst = Instance.new(className)
	for k, v in pairs(props) do
		inst[k] = v
	end
	inst.Parent = parent
	return inst
end

local GOLD = Color3.fromRGB(255, 214, 110)
local MUTED = Color3.fromRGB(176, 182, 198)
local COLS, TILE_W, TILE_H, GAP, PAD = 4, 138, 66, 6, 15
local W = PAD * 2 + COLS * TILE_W + (COLS - 1) * GAP -- 600
local ROWS = math.ceil(#MatchRewards.Collection / COLS)
local GRID_Y = 62
local H = GRID_Y + ROWS * TILE_H + (ROWS - 1) * GAP + 12

local gui = make("ScreenGui", { Name = "Collection", ResetOnSpawn = false, DisplayOrder = 7, Enabled = false }, player:WaitForChild("PlayerGui"))
local openEvent = make("BindableEvent", { Name = "Open" }, gui)

local window = make("Frame", {
	Name = "Window",
	Size = UDim2.fromOffset(W, H),
	BackgroundColor3 = Color3.fromRGB(22, 26, 36),
	BackgroundTransparency = 0.03,
	BorderSizePixel = 0,
}, gui)
make("UICorner", { CornerRadius = UDim.new(0, 10) }, window)
make("UIStroke", { Color = GOLD, Thickness = 2, Transparency = 0.3 }, window)
UiFit.fit(window, { margin = 8 })

local function text(parent, props)
	local t = make("TextLabel", {
		BackgroundTransparency = 1,
		TextColor3 = Color3.new(1, 1, 1),
		Font = Enum.Font.GothamBold,
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true,
		Text = "",
	}, parent)
	for k, v in pairs(props) do
		t[k] = v
	end
	return t
end

text(window, { Name = "Title", Text = "Коллекция", Size = UDim2.fromOffset(300, 28), Position = UDim2.fromOffset(PAD, 8), TextSize = 20, TextColor3 = GOLD })
local subtitle = text(window, { Size = UDim2.fromOffset(W - 2 * PAD - 50, 18), Position = UDim2.fromOffset(PAD, 38), Font = Enum.Font.GothamMedium, TextSize = 13, TextColor3 = MUTED })
local closeButton = make("TextButton", {
	Name = "Close",
	Size = UDim2.fromOffset(48, 48), -- под палец и после уменьшения окна на телефоне (масштаб до 0.87)
	Position = UDim2.fromOffset(W - PAD - 48, 6),
	BackgroundColor3 = Color3.fromRGB(110, 60, 60),
	TextColor3 = Color3.new(1, 1, 1),
	Font = Enum.Font.GothamBold,
	TextSize = 16,
	Text = "X",
}, window)
make("UICorner", { CornerRadius = UDim.new(0, 8) }, closeButton)
UiFit.keepCorner(closeButton, window, 44) -- закрытие под палец, как бы ни уменьшилось окно

local tiles = {}
for i, c in ipairs(MatchRewards.Collection) do
	local col, row = (i - 1) % COLS, math.floor((i - 1) / COLS)
	-- вся плитка — одна большая кнопка под палец; внизу надпись действия
	local tile = make("TextButton", {
		Name = "Tile_" .. c.slot .. "_" .. c.id,
		Size = UDim2.fromOffset(TILE_W, TILE_H),
		Position = UDim2.fromOffset(PAD + col * (TILE_W + GAP), GRID_Y + row * (TILE_H + GAP)),
		BackgroundColor3 = Color3.fromRGB(36, 42, 56),
		BorderSizePixel = 0,
		AutoButtonColor = true,
		Text = "",
	}, window)
	make("UICorner", { CornerRadius = UDim.new(0, 8) }, tile)
	local stroke = make("UIStroke", { Color = GOLD, Thickness = 2, Transparency = 1 }, tile)
	local name = text(tile, { Text = c.name, Size = UDim2.fromOffset(TILE_W - 12, 32), Position = UDim2.fromOffset(6, 3), TextSize = 13,
		TextYAlignment = Enum.TextYAlignment.Center })
	local hint = text(tile, { Size = UDim2.fromOffset(TILE_W - 12, 26), Position = UDim2.fromOffset(6, 36), Font = Enum.Font.GothamMedium,
		TextSize = 13, TextColor3 = MUTED })
	local action = make("TextLabel", {
		Size = UDim2.fromOffset(TILE_W - 12, 26),
		Position = UDim2.fromOffset(6, 36),
		BackgroundColor3 = Color3.fromRGB(46, 140, 80),
		TextColor3 = Color3.new(1, 1, 1),
		Font = Enum.Font.GothamBold,
		TextSize = 13,
		Text = "",
	}, tile)
	make("UICorner", { CornerRadius = UDim.new(0, 6) }, action)
	tiles[i] = { c = c, frame = tile, stroke = stroke, name = name, hint = hint, action = action }
end

local function owned(profile, c)
	local set = profile.unlocks and profile.unlocks[c.kind]
	return set ~= nil and set[c.id] == true
end

local function isOn(profile, c)
	local e = profile.equipped or {}
	if c.slot == "parade" then
		return e.parade == true
	end
	return e[c.slot] == c.id
end

local function refresh()
	local profile = ProfileClient.profile
	if not profile then
		subtitle.Text = "Профиль ещё загружается..."
		return
	end
	local have = 0
	for _, t in ipairs(tiles) do
		local c = t.c
		local got = owned(profile, c)
		local on = got and c.slot ~= "emote" and isOn(profile, c)
		have += got and 1 or 0
		t.frame.BackgroundColor3 = got and Color3.fromRGB(40, 48, 66) or Color3.fromRGB(30, 32, 40)
		t.name.TextColor3 = got and Color3.new(1, 1, 1) or MUTED
		t.stroke.Transparency = on and 0.1 or 1
		t.stroke.Thickness = on and 2 or 0
		t.hint.Visible = not got
		t.action.Visible = got
		if not got then
			t.hint.Text = MatchRewards.howToGet(profile, c)
		elseif c.slot == "emote" then
			t.action.Text = "Показать"
			t.action.BackgroundColor3 = Color3.fromRGB(63, 111, 196)
		elseif on then
			t.action.Text = c.slot == "parade" and "Включён · снять" or "Надето · снять"
			t.action.BackgroundColor3 = Color3.fromRGB(150, 112, 40)
		else
			t.action.Text = c.slot == "parade" and "Включить" or "Надеть"
			t.action.BackgroundColor3 = Color3.fromRGB(46, 140, 80)
		end
	end
	subtitle.Text = string.format("Печати: %d · Собрано %d из %d · только внешний вид",
		profile.currencies and profile.currencies.seals or 0, have, #tiles)
end

for _, t in ipairs(tiles) do
	t.frame.Activated:Connect(function()
		local profile = ProfileClient.profile
		if not profile or not owned(profile, t.c) then
			return
		end
		if t.c.slot == "emote" then
			EmoteEvent:FireServer(t.c.id)
			gui.Enabled = false -- закрываем, чтобы было видно героя
			return
		end
		EquipEvent:FireServer(t.c.slot, isOn(profile, t.c) and "" or t.c.id)
	end)
end

local function open()
	refresh()
	gui.Enabled = true
end
local function close()
	gui.Enabled = false
end
openEvent.Event:Connect(open)
closeButton.Activated:Connect(close)
ProfileClient.onChanged(function()
	if gui.Enabled then
		refresh()
	end
end)
UserInputService.InputBegan:Connect(function(input, processed)
	if not processed and gui.Enabled and input.KeyCode == Enum.KeyCode.Escape then
		close()
	end
end)
-- в бою окно не нужно: начался матч — закрываем
player:GetAttributeChangedSignal("MatchSide"):Connect(function()
	if player:GetAttribute("MatchSide") ~= nil then
		close()
	end
end)
