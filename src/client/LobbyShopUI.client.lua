-- LocalScript "LobbyShopUI" -> StarterPlayerScripts.Client
-- Окно лавки гоблина в лобби: разделы «Арена», «База» и «Наборы», предложение дня. Цены — число и печать.
-- Товар — карточка с объёмной моделью (ItemStage); внутри раздела карточки разложены по группам (GROUPS).
-- Облики и бусты, которые уже есть у игрока, лежат в «Инвентаре» (CollectionUI).
-- Товары и цены считает Shared.Economy по копии профиля, покупает сервер (LobbyShopServer).
-- Открывается кнопкой у прилавка (ProximityPrompt "MerchantShop", его ставит Visuals/LobbyCastle).
-- Окно помещается на телефон 640×360.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Economy = require(Shared:WaitForChild("Economy"))
local MatchRewards = require(Shared:WaitForChild("MatchRewards"))
local Looks = require(Shared:WaitForChild("BuildingLooks"))
local LookRooms = require(Shared:WaitForChild("LookRooms"))
local TrialRules = require(Shared:WaitForChild("TrialRules"))
local Products = require(Shared:WaitForChild("ShopProducts"))
local UiFit = require(script.Parent:WaitForChild("UiFit"))
local OneWindow = require(script.Parent:WaitForChild("OneWindow"))
local Theme = require(script.Parent:WaitForChild("Theme")) -- рисованные иконки (Theme.Icons)
local ItemStage = require(script.Parent:WaitForChild("ItemStage"))
local SetCover = require(script.Parent:WaitForChild("SetCover"))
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
local MINT = Color3.fromRGB(124, 245, 196)
local TAB_H = 53
local LIST_Y = 60 + TAB_H + 6
local CARD_W, CARD_H, GAP, STAGE_H = 181, 169, 8, 62
local HEAD_H, ROW_H, BUTTON_W, BUTTON_H = 22, 80, 104, 51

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
local balanceText = text(window, { Name = "Balance", Size = UDim2.fromOffset(136, 22), Position = UDim2.fromOffset(PAD + 78, 34), TextSize = 16 })
-- ответ сервера, подсказка или полное описание товара, по карточке которого нажали
local subtitle = text(window, { Name = "Note", Size = UDim2.fromOffset(W - 2 * PAD - 48 - 10 - 218, 48), Position = UDim2.fromOffset(PAD + 218, 6),
	Font = Enum.Font.GothamMedium, TextSize = 12, TextColor3 = MUTED })
local closeButton = button(window, "Close", UDim2.fromOffset(48, 48), UDim2.fromOffset(W - PAD - 48, 6), Color3.fromRGB(110, 60, 60))
closeButton.Text = "X"
closeButton.TextSize = 16
UiFit.keepCorner(closeButton, window, 44)

-- Разделы. «Предложение дня» стоит первой строкой в своём разделе и помечено на его кнопке.
-- Печати и наборы на вкладке «Наборы» продаются только за Robux: вкладка есть, если в ShopProducts вписан номер хоть одного.
local sections = table.clone(Economy.Sections)
local function onSale(list)
	local out = {}
	for _, one in ipairs(list) do
		if Products[one.id] ~= 0 then
			table.insert(out, one)
		end
	end
	return out
end
local packs, sets = onSale(Economy.SealPacks), onSale(Economy.Sets)
if #packs + #sets > 0 then
	table.insert(sections, { id = "sets", name = "Наборы" })
end
local section = sections[1].id
local TAB_ICON = { weapon = "sword", base = "castle", sets = "chest" }
local tabs = {}
local TAB_GAP = 6
local TAB_W = (W - 2 * PAD - TAB_GAP * (#sections - 1)) / #sections
local note = nil -- ответ сервера или описание товара
local list
local refresh
for i, s in ipairs(sections) do
	local b = button(window, "Tab_" .. s.id, UDim2.fromOffset(TAB_W, TAB_H), UDim2.fromOffset(PAD + (i - 1) * (TAB_W + TAB_GAP), 60), GREY)
	b.Text = s.name
	b:SetAttribute("SignIcon", TAB_ICON[s.id])
	b.Activated:Connect(function()
		section = s.id
		note = nil
		list.CanvasPosition = Vector2.zero
		refresh()
	end)
	tabs[s.id] = { button = b, name = s.name }
end

list = make("ScrollingFrame", {
	Name = "List",
	Size = UDim2.fromOffset(W - 2 * PAD, H - LIST_Y - 10),
	Position = UDim2.fromOffset(PAD, LIST_Y),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 6,
	CanvasSize = UDim2.new(),
	CanvasPosition = Vector2.zero,
}, window)

------------------------------------------------------------------
-- Покупка
------------------------------------------------------------------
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
-- Карточки товаров по группам
------------------------------------------------------------------
-- stage — модель (ItemStage), icon — картинка, пока модель не доехала, short — коротко, что даёт. Полное описание — по нажатию
local GOODS = {
	power2 = { stage = "Reward_Power", icon = "star", short = "Удвоенный урон на Арене" },
	stone = { stage = "Reward_Stone", icon = "relic", short = string.format("Манекен качает вдвое быстрее, %d мин", TrialRules.STONE_SECONDS / 60) },
	elixir = { stage = "Reward_Elixir", icon = "potion", short = string.format("Ярость босса на %d с позже", TrialRules.ELIXIR_SECONDS) },
	sawmill2 = { stage = "Work_Sawmill", icon = "coins", short = "Вдвое больше монет в час" },
	quarry2 = { stage = "Work_Quarry", icon = "coins", short = "Вдвое больше монет в час" },
	storage = { stage = "Plaza_Treasure", icon = "chest", short = "Монеты дольше копятся без вас" },
	base_Midnight = { stage = "Midnight_Garrison", icon = "race_midnight", short = "Новый остров со своим квестом" },
	base_Temple = { stage = "Temple_Garrison", icon = "race_lotus", short = "Новый остров со своим квестом" },
	base_Pirates = { stage = "Pirates_Garrison", icon = "race_brotherhood", short = "Новый остров со своим квестом" },
	frame_conqueror = { stage = "Reward_FrameConqueror", icon = "star", short = "Видна всем, есть только в наборе" },
	looks = { icon = "trophy", short = "Следующий облик, только вид" },
}
local GROUPS = {
	weapon = { { name = "Усиления", items = { "power2", "stone", "elixir" } }, { name = "Манекены для прокачки оружия", items = {} } },
	base = { { name = "Доход замков", items = { "sawmill2", "quarry2", "storage" } }, { name = "Новые базы", items = {} },
		{ name = "Фасады зданий", items = {} }, { name = "Интерьеры", items = {} }, { name = "Облики", items = { "looks" } } },
}
for _, it in ipairs(Economy.Items) do
	local mult = string.match(it.id, "^dummy(%d+)$")
	if mult then
		GOODS[it.id] = { stage = "Dummy", icon = "unit_spear", short = "Оружие качается в " .. mult .. (tonumber(mult) < 5 and " раза" or " раз") .. " быстрее", mark = "×" .. mult }
		table.insert(GROUPS.weapon[2].items, it.id)
	elseif it.kind == "facade" or it.kind == "interior" then -- облики зданий своей базы, меняют их у стола архитектора
		-- на карточке имя облика, а здание названо в пояснении: «Часовня: Монастырская библиотека» в строку не влезает
		local house = Looks.building(it.race, it.building).name
		GOODS[it.id] = { stage = LookRooms.showpiece(it.kind, it.race, it.building), icon = "castle", name = Looks.Extra[it.id].name,
			short = house .. ": " .. (it.kind == "facade" and "вид снаружи" or "убранство внутри") }
		table.insert(GROUPS.base[it.kind == "facade" and 3 or 4].items, it.id)
	elseif it.race then
		table.insert(GROUPS.base[2].items, it.id)
	end
end
local function heading(name)
	return text(list, { Name = "Group", Text = name, Size = UDim2.fromOffset(W - 2 * PAD - 10, HEAD_H), TextSize = 14, TextColor3 = GOLD, Visible = false })
end
for _, groups in pairs(GROUPS) do
	for _, g in ipairs(groups) do
		g.head = heading(g.name)
	end
end

local rows = {} -- id -> { frame, name, note, buy, robux, view }
for _, it in ipairs(Economy.Items) do
	local good = GOODS[it.id] or { icon = TAB_ICON[it.section], short = "" }
	local frame = button(list, "Item_" .. it.id, UDim2.fromOffset(CARD_W, CARD_H), UDim2.new(), Color3.fromRGB(36, 42, 56))
	frame.Visible = false
	local row = { frame = frame, good = good }
	row.name = text(frame, { Name = "ItemName", Size = UDim2.fromOffset(CARD_W - 8, 17), Position = UDim2.fromOffset(4, STAGE_H + 3), TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Center })
	row.note = text(frame, { Name = "ItemNote", Size = UDim2.fromOffset(CARD_W - 10, 28), Position = UDim2.fromOffset(5, STAGE_H + 20), Font = Enum.Font.GothamMedium,
		TextSize = 12, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Center })
	row.deal = text(frame, { Name = "Deal", Text = "Скидка дня", Size = UDim2.fromOffset(90, 16), Position = UDim2.fromOffset(7, 4), TextSize = 12, TextColor3 = GOLD, ZIndex = 4 })
	-- сколько в запасе или во сколько раз сильнее
	row.mark = text(frame, { Name = "Mark", Text = good.mark or "", Size = UDim2.fromOffset(70, 22), Position = UDim2.fromOffset(CARD_W - 78, 4), TextSize = 16, TextColor3 = MINT,
		TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 4 })
	row.buy = button(frame, "Buy", UDim2.fromOffset(CARD_W - 12, BUTTON_H), UDim2.fromOffset(6, CARD_H - BUTTON_H - 6), GREEN)
	row.robux = button(frame, "Robux", UDim2.fromOffset(CARD_W / 2 - 9, BUTTON_H), UDim2.fromOffset(CARD_W / 2 + 3, CARD_H - BUTTON_H - 6), BLUE)
	row.robux.TextSize = 13
	row.price = SealPrice.new(row.buy, { text = 17, icon = 24 })
	frame.Activated:Connect(function()
		if row.view then
			note = (row.view.locked and row.view.locked .. ". " or "") .. row.view.note
			refresh()
		end
	end)
	row.buy.Activated:Connect(function()
		local v, profile = row.view, ProfileClient.profile
		if not v or not profile or v.owned or v.locked then
			return
		end
		if profile.currencies.seals < v.price then
			note = string.format("Не хватает печатей: ещё %d. Их дают за матчи, Арену и обмен монет%s.", v.price - profile.currencies.seals, #packs > 0 and ", они есть и в «Наборах»" or "")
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

-- Набор — широкая карточка: слева живая обложка (SetCover) с объёмными предметами, справа состав, цена и кнопка.
-- Состав виден целиком до оплаты. Чем дороже набор, тем эпичнее обложка.
local SET_W, SET_H, COVER_W = W - 2 * PAD - 10, 173, 238
local setRows = {}
local function sold(name, w, h)
	local frame = make("Frame", { Name = name, Size = UDim2.fromOffset(w, h), BackgroundColor3 = Color3.fromRGB(36, 42, 56), BorderSizePixel = 0, Visible = false }, list)
	make("UICorner", { CornerRadius = UDim.new(0, 8) }, frame)
	return frame
end
local function robuxButton(frame, id, size, position, ready)
	local b = button(frame, "Robux", size, position, BLUE)
	b.TextSize = 16
	b.Activated:Connect(function()
		if ready() and not ProfileClient.test then
			MarketplaceService:PromptProductPurchase(player, Products[id])
		end
	end)
	return b
end
-- Печати: карточки как у товаров, вместо цены в печатях цена в Robux
if #packs > 0 then
	local group = { head = heading("Печати"), rows = {}, packs = true }
	for i, pack in ipairs(packs) do
		local frame = sold("Pack_" .. pack.id, CARD_W, CARD_H)
		local row = { frame = frame, set = pack, cover = { kind = pack.cover, size = UDim2.fromOffset(CARD_W - 8, STAGE_H + 2), parts = { { stage = pack.stage, icon = "seal" } } } }
		text(frame, { Name = "PackName", Text = pack.name, Size = UDim2.fromOffset(CARD_W - 8, 17), Position = UDim2.fromOffset(4, STAGE_H + 6), TextSize = 13,
			TextXAlignment = Enum.TextXAlignment.Center })
		local amount = make("Frame", { Name = "Amount", Size = UDim2.fromOffset(CARD_W - 10, 26), Position = UDim2.fromOffset(5, STAGE_H + 22), BackgroundTransparency = 1 }, frame)
		SealPrice.new(amount, { text = 17, icon = 22 }).set(tostring(pack.seals))
		row.buy = robuxButton(frame, pack.id, UDim2.fromOffset(CARD_W - 12, BUTTON_H), UDim2.fromOffset(6, CARD_H - BUTTON_H - 6), function()
			return row.view ~= nil
		end)
		group.rows[i] = row
	end
	table.insert(setRows, group)
end
for _, mode in ipairs(#sets > 0 and Economy.SetModes or {}) do
	local group = { head = heading(mode.name), rows = {} }
	for _, set in ipairs(sets) do
		if set.mode == mode.id then
			local frame = sold("Set_" .. set.id, SET_W, SET_H)
			local row = { frame = frame, set = set, labels = {}, cover = { kind = set.cover, size = UDim2.fromOffset(COVER_W, SET_H - 8), parts = {} } }
			local x, w = COVER_W + 16, SET_W - COVER_W - 24
			text(frame, { Name = "SetName", Text = set.name, Size = UDim2.fromOffset(w, 22), Position = UDim2.fromOffset(x, 5), TextSize = 17, TextColor3 = GOLD })
			for i, part in ipairs(set.parts) do
				local good = GOODS[part.key] or GOODS[string.match(part.key, "^%a+")]
				row.cover.parts[i] = { stage = good.stage, icon = good.icon }
				row.labels[i] = text(frame, { Name = "PartName", Size = UDim2.fromOffset(w, 15), Position = UDim2.fromOffset(x, 1 + i * 28), TextSize = 13 })
				text(frame, { Name = "PartNote", Text = good.short, Size = UDim2.fromOffset(w, 13), Position = UDim2.fromOffset(x, 15 + i * 28), TextSize = 11,
					Font = Enum.Font.GothamMedium, TextColor3 = MUTED })
			end
			row.buy = robuxButton(frame, set.id, UDim2.fromOffset(w - 112, BUTTON_H), UDim2.fromOffset(x + 112, SET_H - BUTTON_H - 6), function()
				return row.view and not row.view.owned and not row.view.locked
			end)
			row.full = text(frame, { Name = "Apart", Size = UDim2.fromOffset(106, 34), Position = UDim2.fromOffset(x, SET_H - BUTTON_H + 3), TextSize = 12,
				Font = Enum.Font.GothamMedium, TextColor3 = MUTED })
			table.insert(group.rows, row)
		end
	end
	table.insert(setRows, group)
end

-- Модели живут, только пока лавка открыта и карточка видна в списке (прокрутка их не копит)
local moving = nil
local function placeStages(now)
	local top = list.CanvasPosition.Y
	local bottom = top + list.Size.Y.Offset
	for _, row in pairs(rows) do
		local y = row.frame.Position.Y.Offset
		local seen = gui.Enabled and row.frame.Visible and y < bottom and y + STAGE_H > top
		if row.stage and (not seen or row.stageKey ~= row.key) then
			row.stage.destroy()
			row.stage = nil
		end
		if seen and row.key and not row.stage then
			row.stageKey = row.key
			row.stage = ItemStage.new(row.frame, row.key, row.good.icon, { Size = UDim2.fromOffset(CARD_W - 8, STAGE_H - 2), Position = UDim2.fromOffset(4, 3) })
		end
		if row.stage and now then
			row.stage.step(now)
		end
	end
	for _, group in ipairs(setRows) do
		for _, row in ipairs(group.rows) do
			local y = row.frame.Position.Y.Offset
			local seen = gui.Enabled and row.frame.Visible and y < bottom and y + row.frame.Size.Y.Offset > top
			local c = row.cover
			if c.live and not seen then
				c.live.destroy()
				c.live = nil
			elseif seen and not c.live then
				c.live = SetCover.new(row.frame, c.kind, { Size = c.size, Position = UDim2.fromOffset(4, 4) }, c.parts)
			end
			if c.live and now then
				c.live.step(now or os.clock())
			end
		end
	end
	if gui.Enabled and not moving then
		moving = RunService.RenderStepped:Connect(function()
			placeStages(os.clock())
		end)
	elseif not gui.Enabled and moving then
		moving:Disconnect()
		moving = nil
	end
end

-- В «Базе» последней строкой обмен монет всех замков
local exchangeHead = heading("Обмен монет")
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
local testHead = heading("Проверка боссов")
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
		subtitle.Text = "Профиль ещё загружается…"
		placeStages()
		return
	end
	local now = math.floor(workspace:GetServerTimeNow())
	local seals = profile.currencies.seals
	subtitle.Text = note or ""
	balanceText.Text = seals .. (ProfileClient.test and " · тест" or "")
	local dealSection = nil
	for _, it in ipairs(Economy.Items) do
		local row = rows[it.id]
		local v = Economy.view(profile, it.id, now)
		row.view = v
		row.frame.Visible = it.section == section
		if v.full then
			dealSection = it.section
		end
		if it.section == section then
			row.name.Text = row.good.name or string.match(v.name, "«(.-)»") or v.name
			row.name.TextSize = utf8.len(row.name.Text) > 20 and 12 or 13 -- «Монастырская библиотека» в одну строку
			row.note.Text = v.locked or row.good.short
			row.deal.Visible = v.full ~= nil
			local count = it.id == "stone" and profile.trials.stones or it.id == "elixir" and profile.trials.elixirs or nil
			if count then
				row.mark.Text = count > 0 and count .. " шт." or ""
			end
			local nextLook = it.id == "looks" and MatchRewards.nextCard(profile, player:GetAttribute("Race") or profile.lastRace)
			row.key = row.good.stage or nextLook and ItemStage.keyOf(nextLook) or "Reward_Badge"
			local can = not v.owned and not v.locked
			row.price.set(v.owned and "Есть" or tostring(v.price), not v.owned and v.full and "было " .. v.full or nil, v.owned)
			row.price.dim(not v.owned and not (can and seals >= v.price))
			row.buy.BackgroundColor3 = can and seals >= v.price and GREEN or GREY
			row.buy.AutoButtonColor = can
			-- в тестовом режиме Robux не берём: оплата ушла бы настоящему прогрессу, а здесь её не видно
			local productId = can and not ProfileClient.test and Products[v.key] or 0
			row.robux.Visible = productId ~= 0
			row.buy.Size = UDim2.fromOffset(productId ~= 0 and CARD_W / 2 - 9 or CARD_W - 12, BUTTON_H)
			if productId ~= 0 then
				local price = priceOf(productId)
				row.robux.Text = price and string.format("%d\nRobux", price) or "За Robux"
			end
		end
	end
	-- раскладка: группа с предложением дня первой, в группе оно тоже первое
	local y = 0
	for id, groups in pairs(GROUPS) do
		for _, g in ipairs(groups) do
			g.head.Visible = id == section and #g.items > 0
		end
	end
	local order = {}
	for _, g in ipairs(GROUPS[section] or {}) do
		local ids, deal = {}, false
		for _, id in ipairs(g.items) do
			local first = rows[id].view.full ~= nil
			deal = deal or first
			table.insert(ids, first and 1 or #ids + 1, id)
		end
		table.insert(order, deal and 1 or #order + 1, { g = g, ids = ids })
	end
	for _, o in ipairs(order) do
		o.g.head.Position = UDim2.fromOffset(2, y)
		y += #o.ids > 0 and HEAD_H or 0
		for i, id in ipairs(o.ids) do
			rows[id].frame.Position = UDim2.fromOffset((i - 1) % 3 * (CARD_W + GAP), y + (i - 1) // 3 * (CARD_H + GAP))
		end
		y += math.ceil(#o.ids / 3) * (CARD_H + GAP)
	end
	for _, group in ipairs(setRows) do
		group.head.Visible = section == "sets" and #group.rows > 0
		group.head.Position = UDim2.fromOffset(2, y)
		y += group.head.Visible and HEAD_H or 0
		for i, row in ipairs(group.packs and group.rows or {}) do
			row.view = row.set
			row.frame.Visible = section == "sets"
			row.frame.Position = UDim2.fromOffset((i - 1) % 3 * (CARD_W + GAP), y + (i - 1) // 3 * (CARD_H + GAP))
			local price = not ProfileClient.test and priceOf(Products[row.set.id])
			row.buy.Text = ProfileClient.test and "Недоступно" or price and price .. " Robux" or "За Robux"
			row.buy.BackgroundColor3 = ProfileClient.test and GREY or BLUE
		end
		if group.packs and section == "sets" then
			y += math.ceil(#group.rows / 3) * (CARD_H + GAP)
		end
		for _, row in ipairs(group.packs and {} or group.rows) do
			local v = Economy.setView(profile, row.set)
			row.view = v
			row.frame.Visible = section == "sets"
			row.frame.Position = UDim2.fromOffset(0, y)
			y += row.frame.Visible and SET_H + GAP or 0
			for i, label in ipairs(row.labels) do
				label.Text = v.parts[i].n > 1 and v.parts[i].name .. " ×" .. v.parts[i].n or v.parts[i].name
			end
			local open = not v.owned and not v.locked and not ProfileClient.test
			local price = open and priceOf(Products[row.set.id])
			row.buy.Text = v.owned and "Есть" or open and (price and price .. " Robux" or "За Robux") or "Недоступно"
			row.buy.BackgroundColor3 = open and BLUE or GREY
			row.full.Text = v.locked or open and price and price < v.full and "По отдельности " .. v.full or ""
		end
	end
	exchangeButton.Visible, exchangeHead.Visible = section == "base", section == "base"
	if section == "base" then
		local offer = Economy.exchangeOffer(profile, now)
		exchangeSeals = offer.seals
		exchangeHead.Position, exchangeButton.Position = UDim2.fromOffset(2, y), UDim2.fromOffset(0, y + HEAD_H)
		y += HEAD_H + 48 + GAP
		exchangeButton.BackgroundColor3 = offer.seals > 0 and GREEN or GREY
		local free = not offer.locked and offer.left > 0
		exchangePrice.set(offer.locked and Economy.EXCHANGE_LOCKED or offer.left == 0 and "Обмен монет: на сегодня всё"
			or offer.seals > 0 and string.format("Обменять %d монет замков на %d", offer.seals * Economy.COINS_PER_SEAL, offer.seals)
			or string.format("Обмен: %d монет замков за 1", Economy.COINS_PER_SEAL), nil, not free)
	end
	testRow.Visible = section == "weapon" and player:GetAttribute("TestAllowed") == true
	testHead.Visible = testRow.Visible
	if testRow.Visible then
		testHead.Position, testRow.Position = UDim2.fromOffset(2, y), UDim2.fromOffset(0, y + HEAD_H)
		y += HEAD_H + ROW_H + GAP
	end
	testSwitch.Text = ProfileClient.test and "Выключить" or "Включить"
	testSwitch.BackgroundColor3 = ProfileClient.test and Color3.fromRGB(110, 60, 60) or GREEN
	list.CanvasSize = UDim2.fromOffset(0, y)
	for id, tab in pairs(tabs) do
		tab.button:SetAttribute("Selected", id == section or nil) -- тема красит выбранную вкладку целиком
		tab.button.BackgroundColor3 = id == section and Color3.fromRGB(150, 112, 40) or GREY
		tab.button.Text = tab.name .. (id == dealSection and " · скидка" or "")
	end
	placeStages()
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
	gui.Enabled = true
	refresh()
end

ProximityPromptService.PromptTriggered:Connect(function(prompt, who)
	if prompt.Name == "MerchantShop" and (who == nil or who == player) then
		shopTitle.Text = player:GetAttribute("InTrials") and "Лавка огра" or "Лавка гоблина" -- товары у них одни
		open()
	end
end)
closeButton.Activated:Connect(close)
gui:GetPropertyChangedSignal("Enabled"):Connect(function() placeStages() end) -- закрыть окно может и другое окно (OneWindow)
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
