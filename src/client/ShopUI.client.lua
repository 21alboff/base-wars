-- LocalScript "ShopUI" -> StarterPlayer > StarterPlayerScripts
-- Лавка гоблина у алтаря: E у прилавка открывает список товаров. Платят кусками реликвии с кэмпов.
-- Что можно купить и почём, лежит в Config.Goblin; проверяет и списывает сервер (Server.Heroes).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ProximityPromptService = game:GetService("ProximityPromptService")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local SoundBank = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SoundBank")) -- звук покупки
local ShopEvent = ReplicatedStorage:WaitForChild("HeroRemotes"):WaitForChild("Shop")
local GC = Config.Goblin

local player = Players.LocalPlayer

local function make(className, props, parent)
	local inst = Instance.new(className)
	for k, v in pairs(props) do
		inst[k] = v
	end
	inst.Parent = parent
	return inst
end

local gui = make("ScreenGui", { Name = "ShopUI", ResetOnSpawn = false }, player:WaitForChild("PlayerGui"))
local ROW = 46
local panel = make("Frame", {
	Size = UDim2.fromOffset(380, 70 + #GC.items * (ROW + 6)),
	Position = UDim2.new(0.5, -190, 0.5, -170),
	BackgroundColor3 = Color3.fromRGB(32, 26, 36),
	BackgroundTransparency = 0.08,
	Visible = false,
}, gui)
make("UICorner", { CornerRadius = UDim.new(0, 8) }, panel)
make("UIStroke", { Color = Color3.fromRGB(190, 140, 255), Thickness = 2 }, panel)
local title = make("TextLabel", {
	BackgroundTransparency = 1,
	Size = UDim2.new(1, -60, 0, 26),
	Position = UDim2.fromOffset(12, 8),
	Font = Enum.Font.GothamBold,
	TextSize = 17,
	TextColor3 = Color3.new(1, 1, 1),
	TextXAlignment = Enum.TextXAlignment.Left,
	Text = "Лавка гоблина",
}, panel)
local shardsText = make("TextLabel", {
	BackgroundTransparency = 1,
	Size = UDim2.new(1, -24, 0, 20),
	Position = UDim2.fromOffset(12, 34),
	Font = Enum.Font.Gotham,
	TextSize = 14,
	TextColor3 = Color3.fromRGB(200, 160, 255),
	TextXAlignment = Enum.TextXAlignment.Left,
	Text = "",
}, panel)
local closeButton = make("TextButton", {
	Size = UDim2.fromOffset(36, 28),
	Position = UDim2.new(1, -46, 0, 8),
	BackgroundColor3 = Color3.fromRGB(80, 60, 70),
	TextColor3 = Color3.new(1, 1, 1),
	Font = Enum.Font.GothamBold,
	TextSize = 16,
	Text = "✕",
}, panel)
make("UICorner", { CornerRadius = UDim.new(0, 6) }, closeButton)

local rows = {}
for i, item in ipairs(GC.items) do
	local b = make("TextButton", {
		Size = UDim2.new(1, -24, 0, ROW),
		Position = UDim2.fromOffset(12, 60 + (i - 1) * (ROW + 6)),
		BackgroundColor3 = Color3.fromRGB(60, 48, 70),
		AutoButtonColor = true,
		Text = "",
	}, panel)
	make("UICorner", { CornerRadius = UDim.new(0, 6) }, b)
	local name = make("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -90, 0, 22),
		Position = UDim2.fromOffset(10, 3),
		Font = Enum.Font.GothamBold,
		TextSize = 15,
		TextColor3 = Color3.new(1, 1, 1),
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = item.name,
	}, b)
	make("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -90, 0, 18),
		Position = UDim2.fromOffset(10, 24),
		Font = Enum.Font.Gotham,
		TextSize = 12,
		TextColor3 = Color3.fromRGB(210, 210, 220),
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = item.note,
	}, b)
	local price = make("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(80, ROW),
		Position = UDim2.new(1, -86, 0, 0),
		Font = Enum.Font.GothamBold,
		TextSize = 15,
		TextColor3 = Color3.fromRGB(200, 160, 255),
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = item.price .. " реликв.",
	}, b)
	b.MouseButton1Click:Connect(function()
		ShopEvent:FireServer(item.id)
		SoundBank.ui("Buy")
	end)
	rows[i] = { button = b, name = name, price = price, item = item }
end

local function owned(item)
	if item.stack then
		return (player:GetAttribute("Potions") or 0) >= item.stack
	end
	if item.id == "leather" and player:GetAttribute("Item_runic") then
		return true
	end
	return player:GetAttribute("Item_" .. item.id) == true
end

local function refresh()
	local shards = player:GetAttribute("Shards") or 0
	shardsText.Text = string.format("У вас кусков реликвии: %d. Зелий: %d из 2.", shards, player:GetAttribute("Potions") or 0)
	for _, r in ipairs(rows) do
		local have = owned(r.item)
		local afford = shards >= r.item.price
		r.button.BackgroundColor3 = have and Color3.fromRGB(45, 70, 50)
			or (afford and Color3.fromRGB(70, 52, 84) or Color3.fromRGB(48, 42, 52))
		r.price.Text = have and (r.item.stack and "полно" or "есть") or (r.item.price .. " реликв.")
		r.name.TextColor3 = (afford or have) and Color3.new(1, 1, 1) or Color3.fromRGB(150, 150, 160)
	end
end

for _, attr in ipairs({ "Shards", "Potions", "Item_whetstone", "Item_boots", "Item_leather", "Item_runic" }) do
	player:GetAttributeChangedSignal(attr):Connect(refresh)
end

local openSide = nil
local function close()
	panel.Visible = false
	openSide = nil
end
closeButton.MouseButton1Click:Connect(close)

ProximityPromptService.PromptTriggered:Connect(function(prompt, who)
	if who ~= player or prompt.Name ~= "GoblinShop" then
		return
	end
	if prompt:GetAttribute("Side") ~= player:GetAttribute("MatchSide") then
		return -- чужой гоблин не торгует
	end
	if panel.Visible then
		close()
		return
	end
	openSide = prompt:GetAttribute("Side")
	title.Text = "Лавка гоблина"
	refresh()
	panel.Visible = true
end)

-- Отошёл от прилавка или матч кончился: лавка закрывается сама
RunService.Heartbeat:Connect(function()
	if not panel.Visible then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local altars = workspace:FindFirstChild("HeroAltars")
	local goblin = altars and openSide and altars:FindFirstChild("Goblin" .. openSide)
	if not root or not goblin or not goblin.PrimaryPart or player:GetAttribute("MatchSide") ~= openSide
		or (root.Position - goblin.PrimaryPart.Position).Magnitude > GC.radius + 6 then
		close()
	end
end)
