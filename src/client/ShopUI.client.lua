-- LocalScript "ShopUI" -> StarterPlayer > StarterPlayerScripts
-- Лавка гоблина у алтаря: E у прилавка открывает список товаров. Платят кусками реликвии с кэмпов.
-- Гоблин показывает зелья и линейку предметов своего класса героя: от ранних к поздним.
-- Что можно купить и почём, лежит в Config.Goblin; проверяет и списывает сервер (Server.Heroes).
-- Покупает только кнопка с ценой справа: строку можно трогать и читать, случайной покупки не будет.
-- Порядок строк ставится при открытии: сначала то, на что хватает реликвий. Пока лавка открыта, строки не прыгают.
-- Кнопка «Магазин» под мини-картой (просьба ilias) открывает тот же список откуда угодно, рядом число реликвий,
-- ниже слоты купленных вещей.
-- Покупать и продавать можно только у гоблина. Вдали от него, или пока реликвий мало, кнопка справа ставит предмет
-- в список покупок (атрибут Wish, Shared.ShopList): у гоблина сервер купит его сам, как только реликвий хватит (ilias).
-- Купленный предмет можно продать обратно за полцены (Config.Goblin.sellShare): кнопка «Продать» в его строке.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ProximityPromptService = game:GetService("ProximityPromptService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local SoundBank = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SoundBank")) -- звуки лавки: открытие, закрытие (покупку озвучивает Audio по ответу сервера)
local ShopList = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ShopList"))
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
-- Открытая лавка лежит поверх кнопок боя («Удар», зелье, умения, Рог, плашка хода): в Studio на телефоне они стояли
-- на ней и мешали покупать. Только выбор армии (BattleUI 2) выше лавки: у него идёт срок.
local ABOVE_BATTLE, UNDER_CHOICE = 6, 1
local gui = make("ScreenGui", { Name = "ShopUI", ResetOnSpawn = false, DisplayOrder = ABOVE_BATTLE }, player:WaitForChild("PlayerGui"))
local function placeLayer()
	gui.DisplayOrder = player:GetAttribute("ArmyChoosing") and UNDER_CHOICE or ABOVE_BATTLE
end
player:GetAttributeChangedSignal("ArmyChoosing"):Connect(placeLayer)
placeLayer()
local ROW = 46
-- Высота строки по длине описания: оно показывается целиком, в одну-три строки (раньше обрезалось многоточием)
local NOTE_LINE = 15
local function refundOf(item)
	return math.floor(item.price * (GC.sellShare or 0.5))
end
-- одно зелье из двух можно и продать, и докупить: справа две кнопки (сейчас зелье за 1 обратно не берут)
local function twoButtons(item)
	return item.stack ~= nil and refundOf(item) > 0
end
local function noteHeight(item)
	local letters = twoButtons(item) and 24 or 36 -- столько букв точно влезает в строку описания
	return NOTE_LINE * math.max(1, math.ceil(utf8.len(item.note) / letters))
end
-- Касание, которое не покупка: палец серии «Удара» проехал по лавке или строки только что сдвинулись
local lockUntil = 0
local function ignoreTap()
	return UiFit.isGestureInput() or os.clock() < lockUntil
end
local function rowHeight(item)
	return math.max(ROW, 24 + noteHeight(item) + 6)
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
local BUY, WAIT, WISH, LISTED = Color3.fromRGB(46, 140, 80), Color3.fromRGB(60, 56, 68), Color3.fromRGB(92, 66, 128), Color3.fromRGB(140, 96, 28)
for i, item in ipairs(GC.items) do
	local b = make("Frame", {
		Name = "Row_" .. item.id,
		Size = UDim2.new(1, -24, 0, rowHeight(item)),
		Position = UDim2.fromOffset(12, (i - 1) * (ROW + 6)),
		BackgroundColor3 = Color3.fromRGB(60, 48, 70),
		BorderSizePixel = 0,
	}, list)
	make("UICorner", { CornerRadius = UDim.new(0, 6) }, b)
	-- картинка товара слева; нет картинки — надписи от края, как раньше
	local pic = Theme.picture(b, "ItemIcon", item.id == "potion" and "potion" or "item_" .. item.id, 42, UDim2.fromOffset(4, 2))
	local tx = pic.Visible and 50 or 10
	local name = make("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -(twoButtons(item) and 180 or 92) - tx, 0, 22),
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
		Size = UDim2.new(1, -(twoButtons(item) and 180 or 92) - tx, 0, noteHeight(item)),
		Position = UDim2.fromOffset(tx, 24),
		Font = Enum.Font.Gotham,
		TextSize = 12,
		TextColor3 = Color3.fromRGB(210, 210, 220),
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = item.note,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
	}, b)
	-- кнопка с ценой, 84×44 под палец
	local buy = make("TextButton", {
		Name = "Buy",
		Size = UDim2.fromOffset(84, 44),
		Position = UDim2.new(1, -88, 0, 1),
		BackgroundColor3 = BUY,
		Font = Enum.Font.GothamBold,
		TextSize = 13,
		TextColor3 = Color3.new(1, 1, 1),
		Text = "",
		ZIndex = 3,
	}, b)
	make("UICorner", { CornerRadius = UDim.new(0, 4) }, buy)
	buy.MouseButton1Click:Connect(function()
		if ignoreTap() then
			return
		end
		local r = rows[i]
		if r.act then
			ShopEvent:FireServer(r.act == "wish" and "wish:" .. item.id or item.id)
		end
	end)
	-- Продажа за полцены: кнопка на месте цены, 84×44 под палец
	local refund = refundOf(item)
	local sell = nil
	if refund > 0 then
		sell = make("TextButton", {
			Name = "Sell",
			Size = UDim2.fromOffset(84, 44),
			Position = UDim2.new(1, -88, 0, 1),
			BackgroundColor3 = Color3.fromRGB(120, 80, 40),
			Font = Enum.Font.GothamBold,
			TextSize = 13,
			TextColor3 = Color3.new(1, 1, 1),
			Text = "Продать\n+" .. refund,
			Visible = false,
			ZIndex = 3,
		}, b)
		make("UICorner", { CornerRadius = UDim.new(0, 4) }, sell)
		sell.MouseButton1Click:Connect(function()
			if ignoreTap() then
				return
			end
			ShopEvent:FireServer("sell:" .. item.id)
			SoundBank.ui("Buy")
		end)
	end
	rows[i] = { index = i, frame = b, name = name, buy = buy, item = item, sell = sell }
end

local function owned(item)
	if item.stack then
		return (player:GetAttribute("Potions") or 0) >= item.stack
	end
	return player:GetAttribute("Item_" .. item.id) == true
end

-- Порядок строк: хватает реликвий, ещё не хватает, уже куплено. Внутри группы от ранних к поздним.
local order = {}
local function sortRows()
	local shards = player:GetAttribute("Shards") or 0
	local function group(r)
		if not r.item.stack and owned(r.item) then
			return 3
		elseif shards < r.item.price then
			return 2
		end
		return 1
	end
	order = table.clone(rows)
	table.sort(order, function(a, b)
		local ga, gb = group(a), group(b)
		if ga ~= gb then
			return ga < gb
		end
		return a.index < b.index
	end)
end

-- Рядом ли прилавок своей стороны: только там сервер продаёт (Heroes.buy)
local function counterOf(side)
	local altars = workspace:FindFirstChild("HeroAltars")
	local goblin = altars and altars:FindFirstChild("Goblin" .. tostring(side))
	local counter = goblin and goblin:FindFirstChild("Counter")
	return counter and counter:IsA("BasePart") and counter or nil
end
local function rootPart()
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart")
end
local far = false -- открыли кнопкой вдали от гоблина: смотреть и отмечать в списке
local function wishes()
	return ShopList.parse(player:GetAttribute("Wish"))
end
local function refresh()
	local shards = player:GetAttribute("Shards") or 0
	local carried = 0
	local wish, places = wishes(), 0 -- places — столько мест на герое займёт список
	for _, item in ipairs(GC.items) do
		if not item.stack and player:GetAttribute("Item_" .. item.id) then
			carried += 1
		elseif not item.stack and table.find(wish, item.id) then
			places += 1
		end
	end
	shardsText.Text = far and string.format("Реликвий: %d · список купится сам у гоблина", shards)
		or string.format("Реликвий: %d · предметов: %d из %d", shards, carried, GC.maxItems)
	-- только зелья и предметы своего класса, по порядку от ранних к поздним
	local y, moved = 0, false
	for _, r in ipairs(order) do
		local show = not r.item.class or r.item.class == classOf()
		r.frame.Visible = show
		if show then
			moved = moved or r.frame.Position.Y.Offset ~= y
			r.frame.Position = UDim2.fromOffset(12, y)
			r.frame.Size = UDim2.new(1, -24, 0, rowHeight(r.item))
			y += rowHeight(r.item) + 6
		end
	end
	if moved and panel.Visible then
		lockUntil = os.clock() + 0.5
	end
	list.CanvasSize = UDim2.fromOffset(0, y + 4)
	panel.Size = UDim2.fromOffset(440, math.min(maxHeight(), HEAD + y + 10))
	for _, r in ipairs(rows) do
		local have = owned(r.item)
		local afford = shards >= r.item.price
		local full = not r.item.stack and not have and carried >= GC.maxItems
		local listed = table.find(wish, r.item.id) ~= nil
		-- что сделает кнопка: купить, отметить в списке (или снять отметку) или ничего
		local noRoom = not r.item.stack and not listed and carried + places >= GC.maxItems
		r.act = not have and (not far and afford and not full and "buy" or (listed or not noRoom) and "wish") or nil
		r.frame.BackgroundColor3 = have and Color3.fromRGB(45, 70, 50) or listed and Color3.fromRGB(78, 58, 30)
			or (afford and Color3.fromRGB(70, 52, 84) or Color3.fromRGB(48, 42, 52))
		r.buy.Visible = not have or r.item.stack ~= nil
		if r.item.stack then
			r.name.Text = string.format("%s · %d из %d", r.item.name, player:GetAttribute("Potions") or 0, r.item.stack)
		elseif listed then
			r.name.Text = string.format("%s · %d реликв.", r.item.name, r.item.price) -- цена с кнопки ушла: там «Убрать»
		else
			r.name.Text = r.item.phase and (r.item.name .. " · " .. r.item.phase) or r.item.name
		end
		r.buy.Text = have and "Полно"
			or r.act == "buy" and "Купить\nза " .. r.item.price
			or listed and "Убрать\nиз списка"
			or noRoom and "Мест нет\nцена " .. r.item.price
			or "В список\nза " .. r.item.price
		r.buy.BackgroundColor3 = r.act == "buy" and BUY or listed and LISTED or r.act and WISH or WAIT
		r.buy.AutoButtonColor = r.act ~= nil
		if r.sell then
			-- продать можно то, что есть: предмет или хотя бы одно зелье
			r.sell.Visible = not far and (r.item.stack and (player:GetAttribute("Potions") or 0) > 0 or (not r.item.stack and have))
			r.sell.Position = UDim2.new(1, r.buy.Visible and -176 or -88, 0, 1)
		end
		r.name.TextColor3 = (afford or have or listed) and Color3.new(1, 1, 1) or Color3.fromRGB(150, 150, 160)
	end
end

player:GetAttributeChangedSignal("Shards"):Connect(refresh)
player:GetAttributeChangedSignal("Wish"):Connect(refresh)
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(refresh) -- повернули телефон: окно заново по высоте экрана
player:GetAttributeChangedSignal("Potions"):Connect(refresh)
player:GetAttributeChangedSignal("HeroClass"):Connect(refresh)
for _, item in ipairs(GC.items) do
	player:GetAttributeChangedSignal("Item_" .. item.id):Connect(refresh)
end

local openSide = nil
local openPrompt = nil -- кнопка прилавка, у которого открыли лавку: от неё меряем расстояние
local function close()
	if panel.Visible then
		SoundBank.ui("ShopClose")
	end
	panel.Visible = false
	openSide, openPrompt, far = nil, nil, false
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
	player:SetAttribute("ShopOpen", panel.Visible or nil) -- окно способности ждёт, пока лавка открыта (SkillsUI)
end)

-- prompt — кнопка прилавка; без неё лавку открыли кнопкой «Магазин»
local function open(prompt)
	if panel.Visible then
		close()
		return
	end
	if workspace:GetAttribute("MatchOver") then
		return -- итог решён: лавка уже закрыта (отчёт dot 366)
	end
	-- открыт выбор способности: сначала он, лавка легла бы поверх карточек (отчёт dot 303)
	local modal = gui.Parent and gui.Parent:FindFirstChild("SkillsModal")
	local pick = modal and modal:FindFirstChild("Upgrade")
	if pick and pick.Visible then
		return
	end
	openSide, openPrompt = player:GetAttribute("MatchSide"), prompt
	local root, counter = rootPart(), counterOf(openSide)
	far = not prompt and not (root and counter and (root.Position - counter.Position).Magnitude <= GC.radius)
	title.Text = "Лавка гоблина"
	lockUntil = 0
	sortRows()
	refresh()
	list.CanvasPosition = Vector2.zero -- каждый раз с начала списка
	panel.Visible = true
	SoundBank.ui("ShopOpen")
end
ProximityPromptService.PromptTriggered:Connect(function(prompt, who)
	if who ~= player or prompt.Name ~= "GoblinShop" then
		return
	end
	if prompt:GetAttribute("Side") ~= player:GetAttribute("MatchSide") then
		return -- чужой гоблин не торгует
	end
	open(prompt)
end)

-- Ряд под мини-картой: «Магазин» и рядом число реликвий. Слой ниже плашки хода (BattleUI 2):
-- раскрытая на телефоне плашка закрывает его вместе с картой
local rowGui = make("ScreenGui", { Name = "ShopRow", ResetOnSpawn = false, DisplayOrder = 1, Enabled = false }, player.PlayerGui)
local openButton = make("TextButton", {
	Name = "OpenShop",
	BackgroundColor3 = Color3.fromRGB(11, 15, 18), -- тёмное прозрачное стекло, как у панели героя
	BackgroundTransparency = 0.5,
	BorderSizePixel = 0,
	Font = Enum.Font.GothamBold,
	TextColor3 = Color3.new(1, 1, 1),
	Text = "",
}, rowGui)
openButton:SetAttribute("NoTheme", true)
make("UICorner", { CornerRadius = UDim.new(0, 10) }, openButton)
local openIcon = Theme.picture(openButton, "ShopPicture", "coins", 28)
local openText = make("TextLabel", {
	Name = "ShopWord",
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBold,
	TextColor3 = Color3.new(1, 1, 1),
	Text = "Магазин",
}, openButton)
local purse = make("Frame", { Name = "RelicPurse", BackgroundColor3 = Color3.fromRGB(11, 15, 18), BackgroundTransparency = 0.5, BorderSizePixel = 0 }, rowGui)
purse:SetAttribute("NoTheme", true)
make("UICorner", { CornerRadius = UDim.new(0, 10) }, purse)
local relicIcon = Theme.picture(purse, "RelicIcon", "relic", 28)
relicIcon.AnchorPoint = Vector2.new(0, 0.5)
local relicCount = make("TextLabel", {
	Name = "RelicCount",
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBold,
	TextColor3 = Color3.new(1, 1, 1),
	Text = "0",
}, purse)
-- телефон: под реликвиями золото в кармане (на компьютере оно в панели армии)
local goldIcon = Theme.picture(purse, "GoldIcon", "pouch", 18)
goldIcon.AnchorPoint = Vector2.new(0, 0.5)
local goldCount = make("TextLabel", { Name = "GoldCount", BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextColor3 = Color3.fromRGB(255, 224, 138), TextSize = 13, Text = "0" }, purse)
-- тонкая черта между реликвиями и золотом (просьба ilias 27.12.2026)
local purseLine = make("Frame", { Name = "PurseLine", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, -14, 0, 1),
	BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.7, BorderSizePixel = 0 }, purse)
purseLine:SetAttribute("ThemeRole", "deco")
local function showGold()
	goldCount.Text = tostring(player:GetAttribute("Pocket") or 0)
end
player:GetAttributeChangedSignal("Pocket"):Connect(showGold)
showGold()
-- Товары списка покупок по порядку
local function wishedItems()
	local out = {}
	for _, id in ipairs(ShopList.parse(player:GetAttribute("Wish"))) do
		for _, item in ipairs(GC.items) do
			if item.id == id then
				table.insert(out, item)
			end
		end
	end
	return out
end
-- Хватает реликвий на что-то из списка: число зеленеет, пора к гоблину
local function showCount()
	local shards, enough = player:GetAttribute("Shards") or 0, false
	for _, item in ipairs(wishedItems()) do
		enough = enough or item.price <= shards
	end
	relicCount.Text = tostring(shards)
	relicCount.TextColor3 = enough and Color3.fromRGB(132, 240, 150) or Color3.new(1, 1, 1)
end
player:GetAttributeChangedSignal("Shards"):Connect(showCount)
player:GetAttributeChangedSignal("Wish"):Connect(showCount)
showCount()
-- Описания валют и вещей: наведение на компьютере, касание на телефоне
local HintTip = require(script.Parent:WaitForChild("HintTip"))
local function half(name, key, about)
	local f = make("Frame", { Name = name, BackgroundTransparency = 1, BorderSizePixel = 0 }, purse)
	f:SetAttribute("ThemeRole", "deco")
	HintTip.attach(f, function()
		local list = key == "Shards" and wishedItems() or {}
		if #list > 0 then
			local names = {}
			for _, item in ipairs(list) do
				table.insert(names, item.name .. " за " .. item.price)
			end
			return "Реликвии: " .. (player:GetAttribute(key) or 0), "Список покупок: " .. table.concat(names, ", ") .. ". Гоблин у алтаря продаст сам, когда реликвий хватит."
		end
		return about .. ": " .. (player:GetAttribute(key) or 0), key == "Shards" and "Куски реликвий падают за зачистку лагерей. Гоблин у алтаря меняет их на зелья и вещи."
			or "Золото в кармане. Его дают звери в лагерях. Вернитесь на базу: золото само уйдёт в казну, от него растёт уровень армии."
	end)
	return f
end
local relicHalf, goldHalf = half("RelicHint", "Shards", "Реликвии"), half("GoldHint", "Pocket", "Золото")
-- Слоты вещей гоблина: сколько герой может носить (Config.Goblin.maxItems); нажатие открывает лавку с описаниями
local itemSlots = {}
for i = 1, GC.maxItems do
	local b = make("TextButton", {
		Name = "Slot" .. i,
		BackgroundColor3 = Color3.fromRGB(11, 15, 18),
		BackgroundTransparency = 0.65,
		Text = "",
	}, rowGui)
	b:SetAttribute("NoTheme", true) -- пустой слот — не кнопка: без плашки и рамки темы
	make("UICorner", { CornerRadius = UDim.new(0, 10) }, b)
	local edge = make("UIStroke", { ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Color = Color3.new(1, 1, 1), Transparency = 0.85, Thickness = 1 }, b)
	local pic = Theme.picture(b, "ItemPicture", nil, 38, UDim2.fromScale(0.5, 0.5), { AnchorPoint = Vector2.new(0.5, 0.5) })
	pic.Visible = false
	itemSlots[i] = { button = b, edge = edge, picture = pic }
	HintTip.attach(b, function()
		local item = itemSlots[i].item
		if item and itemSlots[i].wished then
			return item.name .. ", в списке покупок", "Купится сам у гоблина за " .. item.price .. " реликв. " .. item.note
		elseif item then
			return item.name, item.note
		end
		return "Место для вещи", "Вещи продаёт гоблин у алтаря за куски реликвий."
	end, { mouse = true })
end
local function showSlots()
	local n = 0
	for _, item in ipairs(GC.items) do
		if not item.stack and player:GetAttribute("Item_" .. item.id) and n < #itemSlots then
			n += 1
			Theme.setPicture(itemSlots[n].picture, "item_" .. item.id)
			itemSlots[n].item = item
		end
	end
	-- отмеченное в списке покупок стоит в свободных местах бледной картинкой
	local own = n
	for _, item in ipairs(wishedItems()) do
		if not item.stack and n < #itemSlots then
			n += 1
			Theme.setPicture(itemSlots[n].picture, "item_" .. item.id)
			itemSlots[n].item = item
		end
	end
	for i, s in ipairs(itemSlots) do
		s.wished = i > own and i <= n
		s.picture.Visible = i <= n
		s.picture.ImageTransparency = s.wished and 0.6 or 0
		s.item = i <= n and s.item or nil
		s.button.BackgroundTransparency = i <= own and 0.45 or 0.65
		s.edge.Transparency = i <= own and 0.6 or 0.85
	end
end
for _, item in ipairs(GC.items) do
	player:GetAttributeChangedSignal("Item_" .. item.id):Connect(showSlots)
end
player:GetAttributeChangedSignal("Wish"):Connect(showSlots)
showSlots()
local function placeRow()
	local _, row, slots = UiFit.miniMap(rowGui, player:GetAttribute("Gunner") ~= nil)
	local phone, gap = UiFit.compact(rowGui), 6
	local w = phone and 50 or 84
	local bw = row.w - w - gap
	openButton.Position, openButton.Size = UDim2.fromOffset(row.x, row.y), UDim2.fromOffset(bw, row.h)
	-- телефон: картинка и мелкая надпись под ней, на самом узком только картинка; иначе картинка слева
	openText.Visible = bw >= 70
	openText.TextSize = phone and 11 or 15
	openText.Text = UiFit.isTouch() and "Магазин" or "Магазин (B)"
	if phone then
		local side = openText.Visible and 28 or 36
		openIcon.AnchorPoint, openIcon.Position = Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0, openText.Visible and 1 or 4)
		openIcon.Size = UDim2.fromOffset(side, side)
		openText.Position, openText.Size = UDim2.new(0, 0, 1, -15), UDim2.new(1, 0, 0, 13)
	else
		openIcon.AnchorPoint, openIcon.Position, openIcon.Size = Vector2.new(0, 0.5), UDim2.new(0, 8, 0.5, 0), UDim2.fromOffset(34, 34)
		openText.Position, openText.Size = UDim2.fromOffset(44, 0), UDim2.new(1, -48, 1, 0)
	end
	purse.Position, purse.Size = UDim2.fromOffset(row.x + row.w - w, row.y), UDim2.fromOffset(w, row.h)
	local side = phone and 16 or 30 -- на телефоне две строки: реликвии и золото, у черты по 5 пикселей воздуха
	goldIcon.Visible, goldCount.Visible, purseLine.Visible, goldHalf.Visible = phone, phone, phone, phone
	relicHalf.Size = UDim2.fromScale(1, phone and 0.5 or 1)
	goldHalf.Position, goldHalf.Size = UDim2.fromScale(0, 0.5), UDim2.fromScale(1, 0.5)
	goldIcon.Position, goldIcon.Size = UDim2.new(0, 6, 1, -12), UDim2.fromOffset(side, side)
	goldCount.Position, goldCount.Size = UDim2.new(0, 23, 1, -20), UDim2.new(1, -25, 0, 16)
	relicIcon.Position, relicIcon.Size = phone and UDim2.fromOffset(6, 12) or UDim2.new(0, 8, 0.5, 0), UDim2.fromOffset(side, side)
	local left = relicIcon.Position.X.Offset + side + (phone and 1 or 0)
	relicCount.Position, relicCount.Size = UDim2.fromOffset(left, phone and 4 or 0), phone and UDim2.new(1, -left - 2, 0, 16) or UDim2.new(1, -left - 2, 1, 0)
	relicCount.TextSize = phone and 13 or 18
	for i, s in ipairs(itemSlots) do
		s.button.Visible = slots ~= nil
		if slots then
			local sw = (slots.w - (#itemSlots - 1) * gap) / #itemSlots
			s.button.Position, s.button.Size = UDim2.fromOffset(slots.x + (i - 1) * (sw + gap), slots.y), UDim2.fromOffset(sw, slots.h)
		end
	end
end
local function rowOn()
	rowGui.Enabled = player:GetAttribute("MatchSide") ~= nil and player:GetAttribute("InHomeBase") == nil
		and player:GetAttribute("InTrials") == nil and not workspace:GetAttribute("MatchOver")
		and not (player:GetAttribute("BattleNotice") and UiFit.compact(rowGui) and UiFit.phoneTop(rowGui).shopYields)
end
for _, attr in ipairs({ "MatchSide", "InHomeBase", "InTrials", "BattleNotice" }) do
	player:GetAttributeChangedSignal(attr):Connect(rowOn)
end
workspace:GetAttributeChangedSignal("MatchOver"):Connect(rowOn)
player:GetAttributeChangedSignal("Gunner"):Connect(placeRow)
UiFit.onResize(rowGui, placeRow)
rowOn()
local function tapped(input)
	if not UiFit.isGestureInput(input) then
		open()
	end
end
openButton.Activated:Connect(tapped)
for _, s in ipairs(itemSlots) do
	s.button.Activated:Connect(tapped)
end
UserInputService.InputBegan:Connect(function(input, processed)
	if not processed and input.KeyCode == Enum.KeyCode.B and rowGui.Enabled then
		open()
	end
end)

-- Отошёл от прилавка или матч кончился: лавка закрывается сама
RunService.Heartbeat:Connect(function()
	if not panel.Visible then
		return
	end
	local reward = gui.Parent and gui.Parent:FindFirstChild("MatchReward")
	if reward and reward.Enabled or workspace:GetAttribute("MatchOver") then
		close() -- итог матча уже на экране или идёт празднование, лавка его не закрывает
		return
	end
	if not openPrompt then
		-- открыли кнопкой: лавка не закрывается сама, а цены оживают, когда герой подошёл к гоблину
		if player:GetAttribute("MatchSide") ~= openSide then
			close()
			return
		end
		local root, counter = rootPart(), counterOf(openSide)
		local away = not (root and counter and (root.Position - counter.Position).Magnitude <= GC.radius)
		if away ~= far then
			far = away
			refresh()
		end
		return
	end
	local root = rootPart()
	-- по самой кнопке, а не по модели гоблина: её основная деталь могла ещё не доехать, и лавка сразу закрывалась
	local counter = openPrompt and openPrompt:IsDescendantOf(workspace) and openPrompt.Parent
	if not root or not counter or not counter:IsA("BasePart") or player:GetAttribute("MatchSide") ~= openSide
		or (root.Position - counter.Position).Magnitude > GC.radius + 6 then
		close()
	end
end)
