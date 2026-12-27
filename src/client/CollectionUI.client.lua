-- LocalScript "CollectionUI" -> StarterPlayerScripts.Client
-- Окно «Инвентарь» (до 27.12 «Коллекция»): 12 наград пути (Shared.MatchRewards.Collection) и бусты Арены,
-- разложены по разделам. Предмет на карточке — объёмная модель (ItemStage), внизу действие или цена в печатях.
-- «Надеть» и «Снять» просит сервер (CosmeticsRemotes.Equip), жест — CosmeticsRemotes.Emote; сервер проверяет сам.
-- Открыть из другого скрипта: PlayerGui.Collection.Open:Fire(). Окно помещается на телефон 640×360.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local MatchRewards = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("MatchRewards"))
local Economy = require(ReplicatedStorage.Shared:WaitForChild("Economy"))
local TrialRules = require(ReplicatedStorage.Shared:WaitForChild("TrialRules"))
local UiFit = require(script.Parent:WaitForChild("UiFit"))
local OneWindow = require(script.Parent:WaitForChild("OneWindow"))
local Theme = require(script.Parent:WaitForChild("Theme")) -- рисованные иконки (Theme.Icons)
local ItemStage = require(script.Parent:WaitForChild("ItemStage"))
local SealPrice = require(script.Parent:WaitForChild("SealPrice"))
local ProfileClient = require(script.Parent:WaitForChild("ProfileClient"))

local remotes = ReplicatedStorage:WaitForChild("CosmeticsRemotes")
local EquipEvent = remotes:WaitForChild("Equip")
local EmoteEvent = remotes:WaitForChild("Emote")
local profileRemotes = ReplicatedStorage:WaitForChild("ProfileRemotes")
local ClaimEvent = profileRemotes:WaitForChild("ClaimReward")
local RewardEvent = profileRemotes:WaitForChild("MatchReward")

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
local MINT = Color3.fromRGB(124, 245, 196) -- выбранное и заполненное, как у круга уровня
local MUTED = Color3.fromRGB(176, 182, 198)
local GREEN, BLUE, GREY = Color3.fromRGB(46, 140, 80), Color3.fromRGB(63, 111, 196), Color3.fromRGB(52, 56, 70)
local GAP, PAD = 8, 15
local W = 600
local TAB_Y, TAB_H, TAB_GAP = 60, 48, 6
local CARD_Y, CARD_H, STAGE_H = 116, 142, 84
local FOOT_Y = CARD_Y + CARD_H + 5
local H = FOOT_Y + 18 + 5 -- 286: целиком на телефоне 640×300

local gui = make("ScreenGui", { Name = "Collection", ResetOnSpawn = false, DisplayOrder = 7, Enabled = false }, player:WaitForChild("PlayerGui"))
OneWindow.add(gui, "Enabled")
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
UiFit.fit(window, { margin = 6 })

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
		BorderSizePixel = 0,
		TextColor3 = Color3.new(1, 1, 1),
		Font = Enum.Font.GothamBold,
		TextSize = 14,
		TextWrapped = true,
		Text = "",
	}, parent)
	make("UICorner", { CornerRadius = UDim.new(0, 8) }, b)
	return b
end

------------------------------------------------------------------
-- Шапка: название, печати, следующая награда пути, закрытие
------------------------------------------------------------------
text(window, { Name = "Title", Text = "Инвентарь", Size = UDim2.fromOffset(150, 24), Position = UDim2.fromOffset(PAD + 46, 7), TextSize = 18, TextColor3 = GOLD })
Theme.picture(window, "TitleIcon", "chest", 42, UDim2.fromOffset(PAD - 3, 8))
Theme.picture(window, "SealIcon", "seal", 20, UDim2.fromOffset(PAD + 46, 32))
local balanceText = text(window, { Name = "Balance", Size = UDim2.fromOffset(120, 20), Position = UDim2.fromOffset(PAD + 70, 32), TextSize = 15 })
-- Следующая награда пути за печати (берутся строго по очереди): та же покупка, что на карточке итога,
-- но всегда под рукой в лобби и на базе (отчёт dot 72)
local BUY_X = PAD + 200
local buyButton = button(window, "BuyNext", UDim2.fromOffset(W - PAD - 48 - 8 - BUY_X, 48), UDim2.fromOffset(BUY_X, 6), GREEN)
local buyName = text(buyButton, { Name = "NextName", Size = UDim2.new(1, -104, 1, 0), Position = UDim2.fromOffset(12, 0), TextSize = 14 })
local buyPrice = SealPrice.new(make("Frame", { Name = "NextPrice", BackgroundTransparency = 1, Size = UDim2.new(0, 84, 1, 0), Position = UDim2.new(1, -88, 0, 0) }, buyButton),
	{ text = 17, icon = 26 })
local claimNote = nil -- ответ сервера на последнюю покупку: показывается в нижней строке
local closeButton = button(window, "Close", UDim2.fromOffset(48, 48), UDim2.fromOffset(W - PAD - 48, 6), Color3.fromRGB(110, 60, 60)) -- 48: под палец и после уменьшения окна
closeButton.TextSize = 16
closeButton.Text = "X"
UiFit.keepCorner(closeButton, window, 44) -- закрытие под палец, как бы ни уменьшилось окно
local foot = text(window, { Name = "Foot", Size = UDim2.fromOffset(W - 2 * PAD, 18), Position = UDim2.fromOffset(PAD, FOOT_Y), Font = Enum.Font.GothamMedium,
	TextSize = 13, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Center })

------------------------------------------------------------------
-- Разделы по видам предметов (просьба ilias, 27.12)
------------------------------------------------------------------
local GROUPS = {
	{ id = "badges", name = "Нашивки", icon = "star", slots = { badge = true, frame = true }, about = "Табличка над вашим героем, её видят все" },
	{ id = "swords", name = "Мечи", icon = "sword", slots = { sword = true }, about = "Рукоять и гарда меча героя. На силу не влияет" },
	{ id = "army", name = "Бойцы", icon = "army", slots = { parade = true }, about = "Флажки на спинах вашей армии. На силу не влияют" },
	{ id = "emotes", name = "Жесты", icon = "friends", slots = { emote = true }, about = "Жест покажет ваш герой, его увидят все рядом" },
	{ id = "banners", name = "Знамёна", icon = "tower", slots = { banner = true }, about = "Стоит у алтаря в бою и у входа в ваш замок" },
	{ id = "boosts", name = "Бусты", icon = "potion", slots = { boost = true }, about = "Работают только на Арене. Продаёт гоблин в лавке" },
}
-- Бусты Арены: лежат в профиле в trials, покупаются в лавке (Economy)
local BOOSTS = {
	{ slot = "boost", id = "stone", name = "Точильный камень", note = string.format("Манекен качает вдвое быстрее, %d мин", TrialRules.STONE_SECONDS / 60),
		icon = "relic", stage = "Reward_Stone", count = function(trials) return trials.stones end },
	{ slot = "boost", id = "elixir", name = "Эликсир спокойствия", note = string.format("Ярость босса на %d с позже", TrialRules.ELIXIR_SECONDS),
		icon = "potion", stage = "Reward_Elixir", count = function(trials) return trials.elixirs end },
	{ slot = "boost", id = "power2", name = "Сила ×2", note = "Урон на Арене вдвое, навсегда",
		icon = "star", stage = "Reward_Power", forever = true, count = function(trials) return trials.power2 and 1 or 0 end },
}
local RACE_ICON = { Kingdom = "race_kingdom", Midnight = "race_midnight", Temple = "race_lotus", Pirates = "race_brotherhood" }
local STAGE = { badge_rookie = "Reward_Badge", frame_guard = "Reward_FrameGuard", frame_veteran = "Reward_FrameVeteran", parade = "Parade" }
local function stageKey(c)
	return c.stage or c.slot == "banner" and "Reward_Banner_" .. c.id or c.slot == "sword" and "Sword_" .. c.id
		or c.slot == "emote" and c.id or STAGE[c.track]
end

local cards = {} -- все карточки всех разделов
local group = GROUPS[1]
local refresh
local TAB_W = (W - 2 * PAD - TAB_GAP * (#GROUPS - 1)) / #GROUPS

local function newCard(g, c, i, n)
	-- вся карточка — одна большая кнопка под палец; внизу надпись действия
	local w = n > 3 and (W - 2 * PAD - 3 * GAP) / 4 or (W - 2 * PAD - 2 * GAP) / 3
	local left = (W - n * w - (n - 1) * GAP) / 2
	local frame = button(window, "Tile_" .. c.slot .. "_" .. c.id, UDim2.fromOffset(w, CARD_H), UDim2.fromOffset(left + (i - 1) * (w + GAP), CARD_Y), Color3.fromRGB(36, 42, 56))
	frame.Visible = false
	local t = { c = c, group = g, frame = frame, icon = c.icon or RACE_ICON[c.id] or g.icon, w = w }
	t.stroke = make("UIStroke", { Color = MINT, Thickness = 2, Transparency = 1 }, frame)
	-- в разделе «Мечи» незачем писать «Меч …»: остаётся имя в кавычках
	t.name = text(frame, { Name = "ItemName", Text = string.match(c.name, "«(.-)»") or c.name, Size = UDim2.fromOffset(w - 8, 18), Position = UDim2.fromOffset(4, STAGE_H + 4),
		TextSize = 12, TextXAlignment = Enum.TextXAlignment.Center })
	t.action = make("TextLabel", {
		Name = "Action",
		Size = UDim2.fromOffset(w - 16, 28),
		Position = UDim2.fromOffset(8, CARD_H - 34),
		BackgroundColor3 = GREEN,
		TextColor3 = Color3.new(1, 1, 1),
		Font = Enum.Font.GothamBold,
		TextSize = 13,
		Text = "",
	}, frame)
	make("UICorner", { CornerRadius = UDim.new(0, 8) }, t.action)
	t.note = text(frame, { Name = "ItemNote", Size = UDim2.fromOffset(w - 10, 30), Position = UDim2.fromOffset(5, CARD_H - 35), Font = Enum.Font.GothamMedium,
		TextSize = 12, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Center })
	t.priceBox = make("Frame", { Name = "PriceBox", BackgroundTransparency = 1, Size = UDim2.fromOffset(w - 16, 28), Position = UDim2.fromOffset(8, CARD_H - 34) }, frame)
	t.price = SealPrice.new(t.priceBox, { text = 15, icon = 22 })
	t.lock = Theme.picture(frame, "Lock", "lock", 24, UDim2.fromOffset(w - 30, 6), { ZIndex = 4 })
	t.count = text(frame, { Name = "Count", Size = UDim2.fromOffset(60, 22), Position = UDim2.fromOffset(w - 68, 6), TextSize = 16, TextColor3 = MINT,
		TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 4 })
	table.insert(cards, t)
	return t
end

for i, g in ipairs(GROUPS) do
	local tab = button(window, "Tab_" .. g.id, UDim2.fromOffset(TAB_W, TAB_H), UDim2.fromOffset(PAD + (i - 1) * (TAB_W + TAB_GAP), TAB_Y), GREY)
	tab.Text = g.name
	tab.TextSize = 12
	tab.TextYAlignment = Enum.TextYAlignment.Bottom
	tab:SetAttribute("StackIcon", g.icon)
	g.tab = tab
	tab.Activated:Connect(function()
		group = g
		claimNote = nil
		refresh()
	end)
	local items = {}
	for _, c in ipairs(g.slots.boost and BOOSTS or MatchRewards.Collection) do
		if g.slots[c.slot] then
			table.insert(items, c)
		end
	end
	for k, c in ipairs(items) do
		newCard(g, c, k, #items)
	end
end

------------------------------------------------------------------
-- Объёмные предметы живут, только пока открыто окно и виден их раздел
------------------------------------------------------------------
local moving = nil
local function placeStages()
	for _, t in ipairs(cards) do
		local wanted = gui.Enabled and t.group == group
		if wanted and not t.stage then
			t.stage = ItemStage.new(t.frame, stageKey(t.c), t.icon, { Size = UDim2.fromOffset(t.w - 8, STAGE_H), Position = UDim2.fromOffset(4, 3) })
		elseif t.stage and not wanted then
			t.stage.destroy()
			t.stage = nil
		end
		if t.stage then
			t.stage.dim(t.closed)
		end
	end
	if gui.Enabled and not moving then
		moving = RunService.RenderStepped:Connect(function()
			local now = os.clock()
			for _, t in ipairs(cards) do
				if t.stage then
					t.stage.step(now)
				end
			end
		end)
	elseif not gui.Enabled and moving then
		moving:Disconnect()
		moving = nil
	end
end

local function owned(profile, c)
	if c.slot == "boost" then
		return c.count(profile.trials) > 0
	end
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

refresh = function()
	for _, g in ipairs(GROUPS) do
		g.tab:SetAttribute("Selected", g == group or nil) -- тема красит выбранную вкладку целиком
		g.tab.BackgroundColor3 = g == group and Color3.fromRGB(150, 112, 40) or GREY
	end
	for _, t in ipairs(cards) do
		t.frame.Visible = t.group == group
	end
	local profile = ProfileClient.profile
	if not profile then
		foot.Text = "Профиль ещё загружается…"
		buyButton.Visible = false
		placeStages()
		return
	end
	for _, t in ipairs(cards) do
		local c = t.c
		local got = owned(profile, c)
		local boost = c.slot == "boost"
		local on = got and not boost and c.slot ~= "emote" and isOn(profile, c)
		t.closed = not got
		t.frame.BackgroundColor3 = got and Color3.fromRGB(40, 48, 66) or Color3.fromRGB(30, 32, 40)
		t.frame.AutoButtonColor = got and not boost
		t.name.TextColor3 = got and Color3.new(1, 1, 1) or MUTED
		t.stroke.Transparency = on and 0.1 or 1
		t.stroke.Thickness = on and 2 or 0
		t.lock.Visible = not got and not boost
		t.action.Visible = got and not boost
		t.note.Visible = boost
		t.count.Visible = boost
		t.priceBox.Visible = not got and not boost
		if boost then
			t.note.Text = c.note
			t.count.Text = c.forever and (got and "Есть" or "Нет") or string.format("%d шт.", c.count(profile.trials))
			t.count.TextColor3 = got and MINT or MUTED
		elseif not got then
			local price = MatchRewards.priceOf(c)
			t.price.set(price and tostring(price) or MatchRewards.howToGet(profile, c), nil, not price and c.slot ~= "banner")
		elseif c.slot == "emote" then
			t.action.Text = "Показать"
			t.action.BackgroundColor3 = BLUE
		else
			t.action.Text = on and "Снять" or c.slot == "parade" and "Включить" or c.slot == "banner" and "Поставить" or "Надеть"
			t.action.BackgroundColor3 = on and GREY or GREEN
		end
	end
	foot.Text = claimNote or group.about
	local balance = profile.currencies and profile.currencies.seals or 0
	balanceText.Text = tostring(balance)
	local nextItem = MatchRewards.nextPaid(profile)
	buyButton.Visible = nextItem ~= nil
	if nextItem then
		local can = balance >= nextItem.price
		buyName.Text = (can and "Взять: " or "Дальше: ") .. nextItem.name
		buyPrice.set(tostring(nextItem.price))
		buyButton.BackgroundColor3 = can and GREEN or GREY
		buyButton.AutoButtonColor = can
	end
	placeStages()
end

for _, t in ipairs(cards) do
	t.frame.Activated:Connect(function()
		local profile = ProfileClient.profile
		if not profile or t.c.slot == "boost" or not owned(profile, t.c) then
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

local buying = false -- id награды, за которую ждём ответа (false — не ждём)
-- номер запроса: ответ и таймер узнают «свой» запрос даже при повторе того же предмета (отчёт dot 91).
-- Окно инвентаря считает с 500000, карточка итога — с 1: номера не пересекаются.
local requestSeq = 500000
local pending = nil
buyButton.Activated:Connect(function()
	local profile = ProfileClient.profile
	local nextItem = profile and MatchRewards.nextPaid(profile)
	if buying or not nextItem or (profile.currencies.seals or 0) < nextItem.price then
		return
	end
	buying = nextItem.id
	requestSeq += 1
	if requestSeq >= 1000000 then
		requestSeq = 500001
	end
	pending = requestSeq
	local asked = pending
	claimNote = "Покупаем и сохраняем…"
	refresh()
	ClaimEvent:FireServer(nextItem.id, asked)
	task.delay(5, function()
		if pending == asked then
			buying = false
			pending = nil
			claimNote = "Ответ задерживается."
			refresh()
		end
	end)
end)
-- ответ сервера на «Взять» (тот же, что получает карточка итога)
RewardEvent.OnClientEvent:Connect(function(out)
	-- ответ на чужой или прошлый запрос (например, с карточки итога) не считаем ответом на этот (отчёт dot 84)
	if type(out) ~= "table" or not out.claim or not pending or out.request ~= pending or out.item ~= buying then
		if type(out) == "table" and out.claim and gui.Enabled then
			if not pending then
				claimNote = nil -- поздний ответ дошёл: «задерживается» уже неправда
			end
			refresh() -- баланс и следующая награда могли измениться
		end
		return
	end
	buying = false
	pending = nil
	if out.ok then
		claimNote = "Открыто: " .. tostring(out.text) .. (out.unsaved and " · ещё не записано" or "")
	else
		claimNote = type(out.text) == "string" and out.text or nil
	end
	refresh()
end)

local function open()
	claimNote = nil
	gui.Enabled = true
	refresh()
end
local function close()
	gui.Enabled = false
end
openEvent.Event:Connect(open)
-- встал в круг боя или группа ждёт «Готов» (метка LobbyPanel из DraftUI): окно не должно закрывать выбор замка
player:GetAttributeChangedSignal("LobbyPanel"):Connect(function()
	if player:GetAttribute("LobbyPanel") ~= nil then
		close()
	end
end)
closeButton.Activated:Connect(close)
gui:GetPropertyChangedSignal("Enabled"):Connect(placeStages) -- закрыть окно может и другое окно (OneWindow)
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
