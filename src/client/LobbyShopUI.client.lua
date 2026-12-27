-- LocalScript "LobbyShopUI" -> StarterPlayerScripts.Client
-- Окно лавки гоблина в лобби: разделы «Арена» и «База», предложение дня. Цены — число и печать.
-- Облики и бусты, которые уже есть у игрока, лежат в «Инвентаре» (CollectionUI).
-- Товары и цены считает Shared.Economy по копии профиля, покупает сервер (LobbyShopServer).
-- Открывается кнопкой у прилавка (ProximityPrompt "MerchantShop", его ставит Visuals/LobbyCastle).
-- Окно помещается на телефон 640×360.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Economy = require(Shared:WaitForChild("Economy"))
local Products = require(Shared:WaitForChild("ShopProducts"))
local UiFit = require(script.Parent:WaitForChild("UiFit"))
local OneWindow = require(script.Parent:WaitForChild("OneWindow"))
local Theme = require(script.Parent:WaitForChild("Theme")) -- рисованные иконки (Theme.Icons)
local SealPrice = require(script.Parent:WaitForChild("SealPrice"))
local ProfileClient = require(script.Parent:WaitForChild("ProfileClient"))
local RequestEvent = ReplicatedStorage:WaitForChild("LobbyShopRemotes"):WaitForChild("Request")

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
local GREEN = Color3.fromRGB(46, 140, 80)
local GREY = Color3.fromRGB(52, 56, 70)
local BLUE = Color3.fromRGB(63, 111, 196)
local W, H, PAD = 600, 324, 15
local LIST_Y = 118
local ROW_H, ROW_GAP = 80, 6 -- название и до трёх строк описания
local BUTTON_W = 104

local gui = make("ScreenGui", { Name = "LobbyShop", ResetOnSpawn = false, DisplayOrder = 7, Enabled = false }, player:WaitForChild("PlayerGui"))
OneWindow.add(gui, "Enabled")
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

local function button(parent, name, size, position, color)
	local b = make("TextButton", {
		Name = name,
		Size = size,
		Position = position,
		BackgroundColor3 = color,
		TextColor3 = Color3.new(1, 1, 1),
		Font = Enum.Font.GothamBold,
		TextSize = 14,
		TextWrapped = true,
		Text = "",
	}, parent)
	make("UICorner", { CornerRadius = UDim.new(0, 8) }, b)
	return b
end

local shopTitle = text(window, { Name = "Title", Text = "Лавка гоблина", Size = UDim2.fromOffset(200, 26), Position = UDim2.fromOffset(PAD + 52, 8), TextSize = 20, TextColor3 = GOLD })
Theme.picture(window, "TitleIcon", "goblin", 46, UDim2.fromOffset(PAD - 2, 9))
local sealIcon = Theme.picture(window, "SealIcon", "seal", 22, UDim2.fromOffset(PAD + 52, 34))
local balanceText = text(window, { Name = "Balance", Size = UDim2.fromOffset(200, 22), Position = UDim2.fromOffset(PAD + 78, 34), TextSize = 16 })
-- ответ сервера и подсказки: вместо остатка печатей
local subtitle = text(window, { Name = "Note", Size = UDim2.fromOffset(W - 2 * PAD - 108, 20), Position = UDim2.fromOffset(PAD + 52, 36), Visible = false,
	Font = Enum.Font.GothamMedium, TextSize = 14, TextColor3 = MUTED })
local closeButton = button(window, "Close", UDim2.fromOffset(48, 48), UDim2.fromOffset(W - PAD - 48, 6), Color3.fromRGB(110, 60, 60))
closeButton.Text = "X"
closeButton.TextSize = 16
UiFit.keepCorner(closeButton, window, 44)

-- Разделы. «Предложение дня» стоит первой строкой в своём разделе и помечено на его кнопке.
local section = Economy.Sections[1].id
local TAB_ICON = { weapon = "sword", base = "castle" }
local tabs = {}
local TAB_GAP = 6
local TAB_W = (W - 2 * PAD - TAB_GAP * (#Economy.Sections - 1)) / #Economy.Sections
local refresh
for i, s in ipairs(Economy.Sections) do
	local b = button(window, "Tab_" .. s.id, UDim2.fromOffset(TAB_W, 53), UDim2.fromOffset(PAD + (i - 1) * (TAB_W + TAB_GAP), 60), GREY)
	b.Text = s.name
	b:SetAttribute("SignIcon", TAB_ICON[s.id])
	b.Activated:Connect(function()
		section = s.id
		refresh()
	end)
	tabs[s.id] = { button = b, name = s.name }
end

local list = make("ScrollingFrame", {
	Name = "List",
	Size = UDim2.fromOffset(W - 2 * PAD, H - LIST_Y - 10),
	Position = UDim2.fromOffset(PAD, LIST_Y),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 6,
	CanvasSize = UDim2.new(),
}, window)

------------------------------------------------------------------
-- Покупка
------------------------------------------------------------------
local note = nil -- ответ сервера, показывается вместо остатка печатей
local pending = nil -- номер запроса, на который ждём ответ
local requestSeq = 0

-- Без id это обмен монет замков на печати, price — сколько печатей показывает кнопка
local function buy(id, key, price)
	if pending then
		return
	end
	requestSeq = requestSeq % 999999 + 1
	pending = requestSeq
	local asked = pending
	note = "Сохраняем…"
	refresh()
	RequestEvent:FireServer(id and "buy" or "exchange", id, key, asked, price)
	task.delay(6, function()
		if pending == asked then
			pending = nil
			note = "Ответ задерживается."
			refresh()
		end
	end)
end

-- гоблин в кассе радуется покупке и качает головой на отказ (только на своём экране, движения в GoblinLife)
local function goblin(what)
	local castle = workspace:FindFirstChild("LobbyCastle")
	local shop = castle and castle:FindFirstChild("GoblinBank")
	if shop then
		shop:SetAttribute(what, workspace:GetServerTimeNow())
	end
end

RequestEvent.OnClientEvent:Connect(function(out)
	if type(out) ~= "table" or (not out.paid and out.request ~= pending) then
		return
	end
	if not out.paid then
		pending = nil
	end
	goblin(out.ok and "SaleAt" or "RefuseAt")
	note = out.ok and ("Получено: " .. tostring(out.text) .. (out.unsaved and " · ещё не записано" or "")) or tostring(out.text)
	refresh()
end)

-- Настоящая цена в Robux: у Roblox она своя в разных странах, поэтому спрашиваем, а не пишем из настроек
local robuxPrice = {} -- номер товара -> цена или false, пока не знаем
local function priceOf(productId)
	if robuxPrice[productId] == nil then
		robuxPrice[productId] = false
		task.spawn(function()
			local ok, info = pcall(function()
				return MarketplaceService:GetProductInfo(productId, Enum.InfoType.Product)
			end)
			if ok and type(info) == "table" and type(info.PriceInRobux) == "number" then
				robuxPrice[productId] = info.PriceInRobux
				refresh()
			end
		end)
	end
	return robuxPrice[productId]
end

------------------------------------------------------------------
-- Строки товаров
------------------------------------------------------------------
-- картинка товара: по номеру товара, иначе по разделу
local ITEM_ICON = { power2 = "star", storage = "chest", stone = "relic", looks = "trophy", elixir = "potion" }
local function itemIcon(it)
	return ITEM_ICON[it.id] or string.match(it.id, "^dummy") and "unit_spear" or (it.race and "castle") or (it.section == "base" and "coins") or TAB_ICON[it.section]
end
local TEXT_X = 54 -- надписи строки правее картинки
local TEXT_W = 320 - (TEXT_X - 10)
local rows = {} -- id -> { frame, name, note, buy, robux, view }
for _, it in ipairs(Economy.Items) do
	local frame = make("Frame", {
		Name = "Item_" .. it.id,
		Size = UDim2.fromOffset(W - 2 * PAD - 10, ROW_H),
		BackgroundColor3 = Color3.fromRGB(36, 42, 56),
		BorderSizePixel = 0,
		Visible = false,
	}, list)
	make("UICorner", { CornerRadius = UDim.new(0, 8) }, frame)
	local row = { frame = frame }
	row.name = text(frame, { Name = "ItemName", Size = UDim2.fromOffset(TEXT_W, 22), Position = UDim2.fromOffset(TEXT_X, 5), TextSize = 15 })
	Theme.picture(frame, "ItemIcon", itemIcon(it), 42, UDim2.fromOffset(6, 19))
	row.note = text(frame, { Name = "ItemNote", Size = UDim2.fromOffset(TEXT_W, 48), Position = UDim2.fromOffset(TEXT_X, 28), Font = Enum.Font.GothamMedium,
		TextSize = 13, TextColor3 = MUTED, TextYAlignment = Enum.TextYAlignment.Top })
	local right = W - 2 * PAD - 10 - 8
	row.buy = button(frame, "Buy", UDim2.fromOffset(BUTTON_W, 50), UDim2.fromOffset(right - BUTTON_W, 15), GREEN)
	row.robux = button(frame, "Robux", UDim2.fromOffset(BUTTON_W, 50), UDim2.fromOffset(right - 2 * BUTTON_W - 6, 15), BLUE)
	row.price = SealPrice.new(row.buy, { text = 18, icon = 26 })
	row.buy.Activated:Connect(function()
		local v, profile = row.view, ProfileClient.profile
		if not v or not profile or v.owned or v.locked then
			return
		end
		if profile.currencies.seals < v.price then
			note = string.format("Не хватает печатей: ещё %d. Их дают за матчи, Арену и обмен монет.", v.price - profile.currencies.seals)
			refresh()
			return
		end
		buy(it.id, v.key, v.price)
	end)
	row.robux.Activated:Connect(function()
		local v = row.view
		local productId = v and v.key and Products[v.key] or 0
		if productId ~= 0 and not ProfileClient.test and not v.owned and not v.locked then
			MarketplaceService:PromptProductPurchase(player, productId)
		end
	end)
	rows[it.id] = row
end
-- В «Базе» последней строкой обмен монет всех замков
local exchangeButton = button(list, "Exchange", UDim2.fromOffset(W - 2 * PAD - 10, 48), UDim2.new(), GREY)
exchangeButton.Visible = false
local exchangePrice = SealPrice.new(exchangeButton, { text = 14, icon = 24 })
local exchangeSeals = 0
exchangeButton.Activated:Connect(function()
	if exchangeSeals > 0 then
		buy(nil, nil, exchangeSeals)
	end
end)

-- В «Арене» последней строкой тестовый режим: он нужен для проверки боссов. Его видит только тот, кому он разрешён (TestModeServer)
local testRow = make("Frame", { Name = "TestMode", Size = UDim2.fromOffset(W - 2 * PAD - 10, ROW_H), BackgroundColor3 = Color3.fromRGB(58, 44, 74),
	BorderSizePixel = 0, Visible = false }, list)
make("UICorner", { CornerRadius = UDim.new(0, 8) }, testRow)
text(testRow, { Name = "ItemName", Text = "Тестовый режим", Size = UDim2.fromOffset(320, 22), Position = UDim2.fromOffset(10, 5), TextSize = 15 })
text(testRow, { Name = "ItemNote", Text = "Валюта без конца, на Арене высший уровень. «С нуля»: уровень 1. Настоящий прогресс не меняется", Size = UDim2.fromOffset(320, 48),
	Position = UDim2.fromOffset(10, 28), Font = Enum.Font.GothamMedium, TextSize = 13, TextColor3 = MUTED, TextYAlignment = Enum.TextYAlignment.Top })
local testSwitch = button(testRow, "Switch", UDim2.fromOffset(BUTTON_W, 50), UDim2.fromOffset(W - 2 * PAD - 18 - BUTTON_W, 15), GREEN)
local testNew = button(testRow, "StartOver", UDim2.fromOffset(BUTTON_W, 50), UDim2.fromOffset(W - 2 * PAD - 24 - 2 * BUTTON_W, 15), BLUE)
testNew.Text = "С нуля"
local function askTest(action)
	local event = ReplicatedStorage:FindFirstChild("TestModeRequest")
	if event and not pending then
		event:FireServer(action)
	end
end
testSwitch.Activated:Connect(function()
	askTest(ProfileClient.test and "off" or "on")
end)
testNew.Activated:Connect(function()
	askTest("new")
end)
task.spawn(function()
	local event = ReplicatedStorage:WaitForChild("TestModeRequest", 60)
	if event then
		event.OnClientEvent:Connect(function(answer)
			note = tostring(answer)
			refresh()
		end)
	end
end)

refresh = function()
	local profile = ProfileClient.profile
	if not profile then
		subtitle.Text, subtitle.Visible = "Профиль ещё загружается…", true
		sealIcon.Visible, balanceText.Visible = false, false
		return
	end
	local now = math.floor(workspace:GetServerTimeNow())
	local seals = profile.currencies.seals
	subtitle.Text, subtitle.Visible = note or "", note ~= nil
	sealIcon.Visible, balanceText.Visible = note == nil, note == nil
	balanceText.Text = seals .. (ProfileClient.test and " · тестовый режим" or "")
	local dealSection = nil
	local shown = {}
	for _, it in ipairs(Economy.Items) do
		local row = rows[it.id]
		local v = Economy.view(profile, it.id, now)
		row.view = v
		row.frame.Visible = it.section == section
		if v.full then
			dealSection = it.section
		end
		if it.section == section then
			table.insert(shown, v.full and 1 or #shown + 1, row) -- предложение дня первым
			row.name.Text = v.full and ("Предложение дня: " .. v.name) or v.name
			row.name.TextColor3 = v.full and GOLD or Color3.new(1, 1, 1)
			row.note.Text = v.locked or v.note
			local can = not v.owned and not v.locked
			row.price.set(v.owned and "Есть" or tostring(v.price), not v.owned and v.full and "было " .. v.full or nil, v.owned)
			row.price.dim(not v.owned and not (can and seals >= v.price))
			row.buy.BackgroundColor3 = can and seals >= v.price and GREEN or GREY
			row.buy.AutoButtonColor = can
			-- в тестовом режиме Robux не берём: оплата ушла бы настоящему прогрессу, а здесь её не видно
			local productId = can and not ProfileClient.test and Products[v.key] or 0
			row.robux.Visible = productId ~= 0
			local width = productId ~= 0 and TEXT_W or TEXT_W + BUTTON_W + 6
			row.name.Size = UDim2.fromOffset(width, 22)
			row.note.Size = UDim2.fromOffset(width, 34)
			if productId ~= 0 then
				local price = priceOf(productId)
				row.robux.Text = price and string.format("%d\nRobux", price) or "За Robux"
			end
		end
	end
	for i, row in ipairs(shown) do
		row.frame.Position = UDim2.fromOffset(0, (i - 1) * (ROW_H + ROW_GAP))
	end
	exchangeButton.Visible = section == "base"
	if section == "base" then
		local offer = Economy.exchangeOffer(profile, now)
		exchangeSeals = offer.seals
		exchangeButton.Position = UDim2.fromOffset(0, #shown * (ROW_H + ROW_GAP))
		exchangeButton.BackgroundColor3 = offer.seals > 0 and GREEN or GREY
		local free = not offer.locked and offer.left > 0
		exchangePrice.set(offer.locked and Economy.EXCHANGE_LOCKED or offer.left == 0 and "Обмен монет: на сегодня всё"
			or offer.seals > 0 and string.format("Обменять %d монет замков на %d", offer.seals * Economy.COINS_PER_SEAL, offer.seals)
			or string.format("Обмен: %d монет замков за 1", Economy.COINS_PER_SEAL), nil, not free)
	end
	testRow.Visible = section == "weapon" and player:GetAttribute("TestAllowed") == true
	testRow.Position = UDim2.fromOffset(0, #shown * (ROW_H + ROW_GAP))
	testSwitch.Text = ProfileClient.test and "Выключить" or "Включить"
	testSwitch.BackgroundColor3 = ProfileClient.test and Color3.fromRGB(110, 60, 60) or GREEN
	list.CanvasSize = UDim2.fromOffset(0, (#shown + (testRow.Visible and 1 or 0)) * (ROW_H + ROW_GAP) + (section == "base" and 48 or 0))
	for id, tab in pairs(tabs) do
		tab.button:SetAttribute("Selected", id == section or nil) -- тема красит выбранную вкладку целиком
		tab.button.BackgroundColor3 = id == section and Color3.fromRGB(150, 112, 40) or GREY
		tab.button.Text = tab.name .. (id == dealSection and "\nскидка" or "")
	end
end

------------------------------------------------------------------
-- Открыть и закрыть
------------------------------------------------------------------
local function close()
	gui.Enabled = false
end

local function open()
	note = nil
	RequestEvent:FireServer("open") -- сервер выберет предложение дня, если день сменился
	refresh()
	gui.Enabled = true
end

ProximityPromptService.PromptTriggered:Connect(function(prompt, who)
	if prompt.Name == "MerchantShop" and (who == nil or who == player) then
		shopTitle.Text = player:GetAttribute("InTrials") and "Лавка огра" or "Лавка гоблина" -- товары у них одни
		open()
	end
end)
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
-- начался матч или игрок встал в круг боя: лавка не закрывает выбор замка.
-- На Арене — встал на платформу или начался бой: «Начать бой» остаётся на виду
for _, name in ipairs({ "MatchSide", "LobbyPanel", "TrialBusy" }) do
	player:GetAttributeChangedSignal(name):Connect(function()
		if player:GetAttribute(name) ~= nil then
			close()
		end
	end)
end
player:GetAttributeChangedSignal("InTrials"):Connect(close) -- вошёл на Арену или вышел: прилавок остался там
