-- LocalScript "ShopUI" -> StarterPlayer > StarterPlayerScripts
-- Лавка гоблина у алтаря: E у прилавка открывает список товаров. Платят кусками реликвии с кэмпов.
-- Гоблин показывает зелья и линейку предметов своего класса героя: от ранних к поздним.
-- Что можно купить и почём, лежит в Config.Goblin; проверяет и списывает сервер (Server.Heroes).
-- Купленный предмет можно продать обратно за полцены (Config.Goblin.sellShare): кнопка «Продать» в его строке.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ProximityPromptService = game:GetService("ProximityPromptService")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local SoundBank = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SoundBank")) -- звуки лавки: открытие, закрытие (покупку озвучивает Audio по ответу сервера)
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

local UiFit = require(script.Parent:WaitForChild("UiFit"))
local Theme = require(script.Parent:WaitForChild("Theme")) -- рисованные иконки (Theme.Icons)
local gui = make("ScreenGui", { Name = "ShopUI", ResetOnSpawn = false }, player:WaitForChild("PlayerGui"))
local ROW = 46
local HORN_LANES = 54 -- у Рога под описанием ряд кнопок линий высотой 48, под палец
-- Высота строки по длине описания: оно показывается целиком, в одну-три строки (раньше обрезалось многоточием)
local NOTE_LINE = 15
local function noteHeight(item)
	return NOTE_LINE * math.max(1, math.ceil(utf8.len(item.note) / 36)) -- 36 букв точно влезают в строку описания
end
local function rowHeight(item)
	return math.max(ROW, 24 + noteHeight(item) + 6) + (item.horn and HORN_LANES or 0)
end
local HEAD = 60 -- заголовок, валюта и закрытие стоят на месте, список под ними прокручивается
-- Выше окно не растёт, дальше список прокручивается. На низком экране предел — сама высота экрана
-- (с учётом уменьшения окна по ширине), чтобы закрытие и валюта всегда оставались видны.
local function maxHeight()
	local a = UiFit.area(gui)
	local m = UiFit.MARGIN
	local s = math.min(1, (a.X - 2 * m) / 440)
	return math.max(HEAD + ROW + 16, math.min(440, (a.Y - 2 * m) / s))
end
local function classOf()
	local c = player:GetAttribute("HeroClass")
	return Config.HeroClasses[c] and c or Config.HeroClasses.order[1]
end
local function visibleItems()
	local list = {}
	for _, item in ipairs(GC.items) do
		if not item.class or item.class == classOf() then
			table.insert(list, item)
		end
	end
	return list
end
local panel = make("Frame", {
	Name = "Shop",
	Size = UDim2.fromOffset(440, HEAD + 10 + #visibleItems() * (ROW + 6)),
	Position = UDim2.new(0.5, -220, 0.5, -230),
	BackgroundColor3 = Color3.fromRGB(32, 26, 36),
	BackgroundTransparency = 0.08,
	Visible = false,
}, gui)
make("UICorner", { CornerRadius = UDim.new(0, 8) }, panel)
make("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 1, Transparency = 0.85 }, panel) -- тонкая светлая рамка общей темы (Theme)
local title = make("TextLabel", {
	BackgroundTransparency = 1,
	Size = UDim2.new(1, -120, 0, 26),
	Position = UDim2.fromOffset(60, 8),
	Font = Enum.Font.GothamBold,
	TextSize = 17,
	TextColor3 = Color3.new(1, 1, 1),
	TextXAlignment = Enum.TextXAlignment.Left,
	Text = "Лавка гоблина",
}, panel)
local shardsText = make("TextLabel", {
	BackgroundTransparency = 1,
	Size = UDim2.new(1, -120, 0, 20),
	Position = UDim2.fromOffset(60, 34),
	Font = Enum.Font.Gotham,
	TextSize = 14,
	TextColor3 = Color3.fromRGB(200, 160, 255),
	TextXAlignment = Enum.TextXAlignment.Left,
	Text = "",
}, panel)
Theme.picture(panel, "ShopIcon", "relic", 46, UDim2.fromOffset(9, 8))
local closeButton = make("TextButton", {
	Name = "Close",
	Size = UDim2.fromOffset(48, 44), -- под палец
	Position = UDim2.new(1, -54, 0, 6),
	BackgroundColor3 = Color3.fromRGB(80, 60, 70),
	TextColor3 = Color3.new(1, 1, 1),
	Font = Enum.Font.GothamBold,
	TextSize = 16,
	Text = "X", -- «✕» в шрифте Roblox нет: на экране был пустой квадрат
}, panel)
make("UICorner", { CornerRadius = UDim.new(0, 6) }, closeButton)
closeButton.ZIndex = 3

-- Список товаров прокручивается, если не влезает (на телефоне влезает 3–4 строки)
local list = make("ScrollingFrame", {
	Name = "List",
	Size = UDim2.new(1, 0, 1, -HEAD),
	Position = UDim2.fromOffset(0, HEAD),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 6,
	ScrollingDirection = Enum.ScrollingDirection.Y,
	CanvasSize = UDim2.fromOffset(0, 0),
}, panel)
-- Окно целиком на экране: по центру и, если надо, уменьшено
UiFit.fit(panel)

local rows = {}
for i, item in ipairs(GC.items) do
	local b = make("TextButton", {
		Size = UDim2.new(1, -24, 0, rowHeight(item)),
		Position = UDim2.fromOffset(12, (i - 1) * (ROW + 6)),
		BackgroundColor3 = Color3.fromRGB(60, 48, 70),
		AutoButtonColor = not item.horn,
		Text = "",
	}, list)
	make("UICorner", { CornerRadius = UDim.new(0, 6) }, b)
	-- картинка товара слева; нет картинки — надписи от края, как раньше
	local pic = Theme.picture(b, "ItemIcon", item.id == "potion" and "potion" or item.horn and "horn" or "item_" .. item.id, 42, UDim2.fromOffset(4, 2))
	local tx = pic.Visible and 50 or 10
	local name = make("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -80 - tx, 0, 22),
		Position = UDim2.fromOffset(tx, 3),
		Font = Enum.Font.GothamBold,
		TextSize = 15,
		TextColor3 = Color3.new(1, 1, 1),
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = item.phase and (item.name .. " · " .. item.phase) or item.name,
	}, b)
	make("TextLabel", {
		BackgroundTransparency = 1,
		Name = "Note",
		Size = UDim2.new(1, -92 - tx, 0, noteHeight(item)),
		Position = UDim2.fromOffset(tx, 24),
		Font = Enum.Font.Gotham,
		TextSize = 12,
		TextColor3 = Color3.fromRGB(210, 210, 220),
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = item.note,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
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
	if item.horn then
		-- Рог: сначала выбрать линию. Кнопки линий отдельным рядом под описанием, высотой 48 и с зазором 8:
		-- на телефоне в них попадает палец
		for place, text in ipairs(Config.LaneNames) do
			local lb = make("TextButton", {
				Size = UDim2.new(1 / 3, -12, 0, 48),
				Position = UDim2.new((place - 1) / 3, place == 1 and 8 or 4, 1, -HORN_LANES),
				BackgroundColor3 = Color3.fromRGB(150, 70, 50),
				Font = Enum.Font.GothamBold,
				TextSize = 15,
				TextColor3 = Color3.new(1, 1, 1),
				Text = text,
			}, b)
			make("UICorner", { CornerRadius = UDim.new(0, 4) }, lb)
			lb.MouseButton1Click:Connect(function()
				if UiFit.isGestureInput() then
					return -- палец серии «Удара» проехал по лавке — не покупка
				end
				ShopEvent:FireServer(item.id, Config.lanePlace(place, player:GetAttribute("MatchSide")))
			end)
		end
	else
		b.MouseButton1Click:Connect(function()
			if UiFit.isGestureInput() then
				return -- палец серии «Удара» проехал по лавке — не покупка
			end
			ShopEvent:FireServer(item.id)
		end)
	end
	-- Продажа за полцены: кнопка справа в строке купленного предмета, 84×44 — под палец
	local refund = math.floor(item.price * (GC.sellShare or 0.5))
	local sell = nil
	if not item.horn and refund > 0 then
		sell = make("TextButton", {
			Name = "Sell",
			Size = UDim2.fromOffset(84, 44),
			Position = UDim2.new(1, -88, 0, 1),
			BackgroundColor3 = Color3.fromRGB(120, 80, 40),
			Font = Enum.Font.GothamBold,
			TextSize = 13,
			TextColor3 = Color3.new(1, 1, 1),
			Text = "Продать +" .. refund,
			Visible = false,
			ZIndex = 3,
		}, b)
		make("UICorner", { CornerRadius = UDim.new(0, 4) }, sell)
		sell.MouseButton1Click:Connect(function()
			if UiFit.isGestureInput() then
				return
			end
			ShopEvent:FireServer("sell:" .. item.id)
			SoundBank.ui("Buy")
		end)
	end
	rows[i] = { button = b, name = name, price = price, item = item, sell = sell }
end

local function owned(item)
	if item.stack then
		return (player:GetAttribute("Potions") or 0) >= item.stack
	end
	return player:GetAttribute("Item_" .. item.id) == true
end

local function refresh()
	local shards = player:GetAttribute("Shards") or 0
	local carried = 0
	for _, item in ipairs(GC.items) do
		if not item.stack and player:GetAttribute("Item_" .. item.id) then
			carried += 1
		end
	end
	shardsText.Text = string.format("Кусков реликвии: %d. Зелий: %d из 2. Предметов: %d из %d.", shards,
		player:GetAttribute("Potions") or 0, carried, GC.maxItems)
	-- только зелья и предметы своего класса, по порядку от ранних к поздним
	local y = 0
	for _, r in ipairs(rows) do
		local show = (not r.item.class or r.item.class == classOf()) and (not r.item.horn or player:GetAttribute("HornReady") == true)
		r.button.Visible = show
		if show then
			r.button.Position = UDim2.fromOffset(12, y)
			y += rowHeight(r.item) + 6
		end
	end
	list.CanvasSize = UDim2.fromOffset(0, y + 4)
	panel.Size = UDim2.fromOffset(440, math.min(maxHeight(), HEAD + y + 10))
	for _, r in ipairs(rows) do
		local have = owned(r.item)
		local afford = shards >= r.item.price
		r.button.BackgroundColor3 = have and Color3.fromRGB(45, 70, 50)
			or (afford and Color3.fromRGB(70, 52, 84) or Color3.fromRGB(48, 42, 52))
		r.price.Text = have and (r.item.stack and "полно" or "есть") or (r.item.price .. " реликв.")
		if r.sell then
			-- продать можно то, что есть: предмет или хотя бы одно зелье
			local canSell = r.item.stack and (player:GetAttribute("Potions") or 0) > 0 or (not r.item.stack and have)
			r.sell.Visible = canSell
			r.price.Visible = not canSell
		end
		r.name.TextColor3 = (afford or have) and Color3.new(1, 1, 1) or Color3.fromRGB(150, 150, 160)
	end
end

player:GetAttributeChangedSignal("Shards"):Connect(refresh)
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(refresh) -- повернули телефон: окно заново по высоте экрана
player:GetAttributeChangedSignal("Potions"):Connect(refresh)
player:GetAttributeChangedSignal("HeroClass"):Connect(refresh)
player:GetAttributeChangedSignal("HornReady"):Connect(refresh)
for _, item in ipairs(GC.items) do
	player:GetAttributeChangedSignal("Item_" .. item.id):Connect(refresh)
end

local openSide = nil
local function close()
	if panel.Visible then
		SoundBank.ui("ShopClose")
	end
	panel.Visible = false
	openSide = nil
end
closeButton.MouseButton1Click:Connect(close)
-- Затемнение под лавкой: касание мимо окна тоже закрывает её
local shade = make("TextButton", {
	Name = "Shade",
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = Color3.new(0, 0, 0),
	BackgroundTransparency = 0.5,
	Text = "",
	AutoButtonColor = false,
	Visible = false,
	ZIndex = 0,
}, gui)
shade.MouseButton1Click:Connect(close)
panel:GetPropertyChangedSignal("Visible"):Connect(function()
	shade.Visible = panel.Visible
end)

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
	SoundBank.ui("ShopOpen")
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
