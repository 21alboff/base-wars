-- LocalScript "MatchRewardUI" -> StarterPlayerScripts.Client
-- Карточка после матча (Ж1): сколько печатей получено и за что, что открылось, следующая награда пути
-- и кнопка «Взять» за печати. Награды — только украшения (Shared.MatchRewards), силы в бою они не дают.
-- Сервер присылает итог через ProfileRemotes.MatchReward, берёт награду по ProfileRemotes.ClaimReward.
-- Карточка целиком помещается на телефон 640×360 (UiFit.fit уменьшает её, если не влезает).
-- Под заголовком — цифры этого матча (статистика игрока, Shared.PlayerStats): время, золото в казну, лагеря,
-- башни, уровень армии, побитые рекорды; кнопка «Статистика» открывает окно StatsUI поверх карточки.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UiFit = require(script.Parent:WaitForChild("UiFit"))
local Theme = require(script.Parent:WaitForChild("Theme")) -- рисованные иконки (Theme.Icons)
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local PlayerStats = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("PlayerStats"))

local remotes = ReplicatedStorage:WaitForChild("ProfileRemotes")
local RewardEvent = remotes:WaitForChild("MatchReward")
local ClaimEvent = remotes:WaitForChild("ClaimReward")

local player = Players.LocalPlayer

local function make(className, props, parent)
	local inst = Instance.new(className)
	for k, v in pairs(props) do
		inst[k] = v
	end
	inst.Parent = parent
	return inst
end

local W = 440 -- ширина карточки (телефон 640); высота считается по содержимому
local PAD = 14
local ROW = 20
local GOLD = Color3.fromRGB(255, 214, 110)
local MINT = Color3.fromRGB(124, 245, 196) -- выбранное и заполненное, как у круга уровня
local MUTED = Color3.fromRGB(190, 196, 210)

local gui = make("ScreenGui", { Name = "MatchReward", ResetOnSpawn = false, DisplayOrder = 6, Enabled = false }, player:WaitForChild("PlayerGui"))
require(script.Parent:WaitForChild("CoreCorner")).follow(gui) -- список игроков Roblox не лежит поверх
local card = make("Frame", {
	Name = "Card",
	Size = UDim2.fromOffset(W, 200),
	BackgroundColor3 = Color3.fromRGB(22, 26, 36),
	BackgroundTransparency = 0.05,
	BorderSizePixel = 0,
}, gui)
make("UICorner", { CornerRadius = UDim.new(0, 10) }, card)
make("UIStroke", { Color = GOLD, Thickness = 2, Transparency = 0.3 }, card)
UiFit.fit(card, { margin = 8 })

local function text(props)
	local t = make("TextLabel", {
		BackgroundTransparency = 1,
		TextColor3 = Color3.new(1, 1, 1),
		Font = Enum.Font.GothamBold,
		TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextWrapped = true,
		Text = "",
	}, card)
	for k, v in pairs(props) do
		t[k] = v
	end
	return t
end

local title = text({ Size = UDim2.fromOffset(W - 2 * PAD - 36, 28), Position = UDim2.fromOffset(PAD + 32, 10), TextSize = 17, TextColor3 = GOLD })
Theme.picture(card, "TitleIcon", "seal", 34, UDim2.fromOffset(PAD - 4, 7))

-- Цифры матча: пять плиток и кнопка «Статистика» в один ряд
local STRIP_H, TILE_GAP, STATS_W = 44, 6, 72 -- высота как у кнопок карточки: «Статистика» под палец
local STAT_TILES = {
	{ key = "seconds", caption = "Время", icon = "hourglass", record = "fastestWin" },
	{ key = "gold", caption = "В казну", icon = "coins", record = "gold" },
	{ key = "camps", caption = "Лагеря", icon = "battle", record = "camps" },
	{ key = "towers", caption = "Башни", icon = "tower" },
	{ key = "armyLevel", caption = "Армия", icon = "army", record = "armyLevel" },
}
local TILE_W = math.floor((W - 2 * PAD - STATS_W - #STAT_TILES * TILE_GAP) / #STAT_TILES)
local strip = make("Frame", { Name = "MatchStats", BackgroundTransparency = 1, Size = UDim2.fromOffset(W - 2 * PAD, STRIP_H) }, card)
local statTiles = {}
for i, t in ipairs(STAT_TILES) do
	local tile = make("Frame", {
		Name = "Stat_" .. t.key,
		Size = UDim2.fromOffset(TILE_W, STRIP_H),
		Position = UDim2.fromOffset((i - 1) * (TILE_W + TILE_GAP), 0),
		BackgroundColor3 = Color3.fromRGB(36, 42, 56),
		BorderSizePixel = 0,
	}, strip)
	make("UICorner", { CornerRadius = UDim.new(0, 6) }, tile)
	local stroke = make("UIStroke", { Color = MINT, Thickness = 0, Transparency = 1 }, tile)
	local value = make("TextLabel", {
		Size = UDim2.new(1, -4, 0, 22), Position = UDim2.fromOffset(2, 4), BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold, TextSize = 15, TextColor3 = Color3.new(1, 1, 1), Text = "",
	}, tile)
	local caption = make("TextLabel", {
		Size = UDim2.new(1, -4, 0, 14), Position = UDim2.fromOffset(2, 26), BackgroundTransparency = 1,
		Font = Enum.Font.GothamMedium, TextSize = 11, TextColor3 = MUTED, Text = t.caption,
	}, tile)
	Theme.picture(tile, "StatIcon", t.icon, 18, UDim2.fromOffset(-8, -9)) -- выступает над углом плитки, число не закрывает
	statTiles[i] = { def = t, value = value, caption = caption, stroke = stroke }
end
local statsButton = make("TextButton", {
	Name = "Статистика",
	Size = UDim2.fromOffset(STATS_W, STRIP_H),
	Position = UDim2.fromOffset(W - 2 * PAD - STATS_W, 0),
	BackgroundColor3 = Color3.fromRGB(92, 78, 140),
	TextColor3 = Color3.new(1, 1, 1),
	Font = Enum.Font.GothamBold,
	TextSize = 11,
	TextWrapped = true,
	Text = "Статистика",
	AutoButtonColor = true,
}, strip)
make("UICorner", { CornerRadius = UDim.new(0, 6) }, statsButton)

local recordText = text({ Name = "Record", Size = UDim2.fromOffset(130, 28), Position = UDim2.fromOffset(W - PAD - 130, 10), TextSize = 14,
	TextColor3 = GOLD, TextXAlignment = Enum.TextXAlignment.Right, Text = "Новый рекорд!", Visible = false })

local function renderStrip(m)
	local anyRecord = false
	for _, t in ipairs(statTiles) do
		local key = t.def.key
		local v = m[key] or 0
		if key == "seconds" then
			t.value.Text = PlayerStats.clock(v)
		elseif key == "armyLevel" then
			t.value.Text = "ур. " .. tostring(v)
		else
			t.value.Text = PlayerStats.number(v)
		end
		-- побитый рекорд: золотая рамка и золотая подпись плитки, «Новый рекорд!» в строке заголовка
		local record = t.def.record and m.records and m.records[t.def.record] == true
		t.caption.TextColor3 = record and GOLD or MUTED
		t.stroke.Transparency = record and 0.1 or 1
		t.stroke.Thickness = record and 2 or 0
		anyRecord = anyRecord or record
	end
	recordText.Visible = anyRecord and utf8.len(title.Text) <= 26 -- длинный заголовок («Ничья: оба замка пали») занял строку; рекорд виден по рамке плитки
end
local MAX_LINES = 4
local rows = {}
for i = 1, MAX_LINES do
	rows[i] = {
		left = text({ Size = UDim2.fromOffset(W - 2 * PAD - 70, ROW), Font = Enum.Font.GothamMedium, TextColor3 = MUTED }),
		right = text({ Size = UDim2.fromOffset(70, ROW), TextXAlignment = Enum.TextXAlignment.Right }),
	}
end
local unlockedText = text({ Size = UDim2.fromOffset(W - 2 * PAD, ROW), TextColor3 = GOLD, TextSize = 14 })
local divider = make("Frame", { Size = UDim2.fromOffset(W - 2 * PAD, 1), BackgroundColor3 = MUTED, BackgroundTransparency = 0.6, BorderSizePixel = 0 }, card)
local nextText = text({ Size = UDim2.fromOffset(W - 2 * PAD, ROW), TextSize = 14 })
local bar = make("Frame", { Size = UDim2.fromOffset(W - 2 * PAD, 18), BackgroundColor3 = Color3.fromRGB(45, 50, 64), BorderSizePixel = 0 }, card)
make("UICorner", { CornerRadius = UDim.new(0, 6) }, bar)
local barFill = make("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = Color3.fromRGB(30, 128, 108), BorderSizePixel = 0 }, bar)
make("UICorner", { CornerRadius = UDim.new(0, 6) }, barFill)
local barText = make("TextLabel", {
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBold,
	TextSize = 13,
	TextColor3 = Color3.new(1, 1, 1),
	Text = "",
}, bar)
local hintText = text({ Size = UDim2.fromOffset(W - 2 * PAD, 18), Font = Enum.Font.GothamMedium, TextSize = 13, TextColor3 = MUTED })

local BTN_H = 44 -- под палец
local function button(label, color)
	local b = make("TextButton", {
		Name = label,
		Size = UDim2.fromOffset((W - 2 * PAD - 10) / 2, BTN_H),
		BackgroundColor3 = color,
		TextColor3 = Color3.new(1, 1, 1),
		Font = Enum.Font.GothamBold,
		TextSize = 15,
		Text = label,
		AutoButtonColor = true,
	}, card)
	make("UICorner", { CornerRadius = UDim.new(0, 8) }, b)
	return b
end
local claimButton = button("Взять", Color3.fromRGB(46, 140, 80))
local collectionButton = button("Инвентарь", Color3.fromRGB(63, 111, 196))
local closeButton = button("Дальше", Color3.fromRGB(70, 76, 96))
-- «Ещё раз» после боя с ботом: встаёт на место «Инвентаря» (она есть и в лобби), пока действует метка Rematch
local againButton = button("Ещё раз", Color3.fromRGB(196, 112, 40))
againButton.Visible = false
againButton.TextSize = 14

-- Сколько секунд ещё можно нажать «Ещё раз»; nil — не предложено
local function againLeft()
	local untilT = player:GetAttribute("Rematch")
	return untilT and math.max(0, math.ceil(untilT - workspace:GetServerTimeNow())) or nil
end
local function againText()
	-- второй строкой — с кем: после поражений подряд от Среднего сервер предлагает Лёгкого
	local level = Config.Bot.levels[player:GetAttribute("RematchBot") or ""]
	againButton.Text = string.format("Ещё раз · %d", againLeft() or 0) .. (level and "\n" .. level.name .. " бот" or "")
end

local current = nil -- последний итог: { result, lines, seals, unlocked, summary, note }
local claimed = {} -- надписи наград, взятых с этой карточки

local function plural(n)
	local m10, m100 = n % 10, n % 100
	if m10 == 1 and m100 ~= 11 then
		return "печать"
	elseif m10 >= 2 and m10 <= 4 and (m100 < 12 or m100 > 14) then
		return "печати"
	end
	return "печатей"
end

local function matchesWord(n)
	local m10, m100 = n % 10, n % 100
	if m10 == 1 and m100 ~= 11 then
		return "матч"
	elseif m10 >= 2 and m10 <= 4 and (m100 < 12 or m100 > 14) then
		return "матча"
	end
	return "матчей"
end

local lastFingerH = 0
local function render()
	local out = current
	if not out then
		return
	end
	local s = out.summary or {}
	local words = { win = "Победа!", lose = "Поражение", draw = "Ничья" }
	title.Text = string.format("%s  +%d %s", out.drawText or words[out.result] or "Матч окончен", out.seals or 0, plural(out.seals or 0))
	local y = 42
	local m = type(out.match) == "table" and out.match or nil
	strip.Visible = m ~= nil
	recordText.Visible = false
	-- уменьшенная карточка: «Статистика» и кнопки внизу выше, чтобы на экране было не меньше 44
	local fingerH = math.max(STRIP_H, UiFit.fingerSide(card, 44))
	lastFingerH = fingerH
	if m then
		renderStrip(m)
		strip.Position = UDim2.fromOffset(PAD, y)
		strip.Size = UDim2.fromOffset(W - 2 * PAD, fingerH)
		statsButton.Size = UDim2.fromOffset(math.max(STATS_W, fingerH), fingerH)
		statsButton.Position = UDim2.fromOffset(W - 2 * PAD - math.max(STATS_W, fingerH), 0)
		y += fingerH + 5
	end
	local lines = out.lines or {}
	-- три-четыре строки печатей — в две колонки, чтобы карточка с цифрами матча влезла в телефон
	local twoCols = #lines >= 3
	local colW = twoCols and math.floor((W - 2 * PAD - 12) / 2) or (W - 2 * PAD)
	local amountW = twoCols and 42 or 70
	local y0 = y
	for i = 1, MAX_LINES do
		local line = lines[i]
		local r = rows[i]
		r.left.Visible = line ~= nil
		r.right.Visible = line ~= nil
		if line then
			r.left.Text = tostring(line.text)
			r.right.Text = "+" .. tostring(line.amount)
			local col = twoCols and (i - 1) % 2 or 0
			local rowY = twoCols and y0 + math.floor((i - 1) / 2) * ROW or y0 + (i - 1) * ROW
			local x = PAD + col * (colW + 12)
			r.left.TextSize = twoCols and 13 or 15
			r.right.TextSize = twoCols and 14 or 15
			r.left.Size = UDim2.fromOffset(colW - amountW, ROW)
			r.right.Size = UDim2.fromOffset(amountW, ROW)
			r.left.Position = UDim2.fromOffset(x, rowY)
			r.right.Position = UDim2.fromOffset(x + colW - amountW, rowY)
			y = rowY + ROW
		end
	end
	local got = {}
	for _, name in ipairs(out.unlocked or {}) do
		table.insert(got, name)
	end
	for _, name in ipairs(claimed) do
		table.insert(got, name)
	end
	unlockedText.Visible = #got > 0
	if #got > 0 then
		-- одна награда — одна строка, несколько — две (перенос по словам)
		local h = #got > 1 and 2 * ROW or ROW
		unlockedText.Text = "Открыто: " .. table.concat(got, ", ")
		unlockedText.Size = UDim2.fromOffset(W - 2 * PAD, h)
		unlockedText.Position = UDim2.fromOffset(PAD, y + 2)
		y += h + 2
	end
	y += 6
	divider.Position = UDim2.fromOffset(PAD, y)
	y += 8
	local balance = s.balance or 0
	local nextItem = s.next
	if nextItem then
		nextText.Text = string.format("Следующая награда: %s", nextItem.name)
		local have = math.min(balance, nextItem.price)
		barFill.Size = UDim2.fromScale(math.clamp(have / nextItem.price, 0, 1), 1)
		barText.Text = string.format("%d / %d %s", balance, nextItem.price, plural(nextItem.price))
	else
		nextText.Text = "Все награды пути собраны!"
		barFill.Size = UDim2.fromScale(1, 1)
		barText.Text = string.format("У вас %d %s", balance, plural(balance))
	end
	nextText.Position = UDim2.fromOffset(PAD, y)
	y += ROW + 2
	bar.Position = UDim2.fromOffset(PAD, y)
	y += 18 + 4
	local hint
	if out.saving then
		-- «получено» значит «записано»: пока сервер не подтвердил запись, честно пишем, что сохраняем
		hint = "Сохраняем награду…"
		hintText.TextColor3 = MUTED
	elseif out.saveFailed then
		hint = "Награда ещё не записана."
		hintText.TextColor3 = GOLD
	elseif out.note then
		-- полный текст причины игрок видел при входе (ProfileUI), здесь коротко
		hint = out.later and "Прогресс не загружен: начислим, когда загрузится." or "Сохранение не работает: награды не запишутся."
		hintText.TextColor3 = GOLD
	elseif out.claimText then
		hint = out.claimText
		hintText.TextColor3 = MUTED
	elseif s.nextFree then
		local n = s.nextFree.inMatches
		hint = string.format("Бесплатно через %d %s: %s", n, matchesWord(n), s.nextFree.name)
		hintText.TextColor3 = MUTED
	else
		hint = string.format("Собрано наград: %d из %d", s.owned or 0, s.total or 0)
		hintText.TextColor3 = MUTED
	end
	hintText.Text = hint
	local hintH = 18
	hintText.Size = UDim2.fromOffset(W - 2 * PAD, hintH)
	hintText.Position = UDim2.fromOffset(PAD, y)
	y += hintH + 8
	local canClaim = nextItem ~= nil and balance >= nextItem.price
	claimButton.Visible = nextItem ~= nil
	if nextItem then
		claimButton.Text = canClaim and string.format("Взять за %d", nextItem.price) or "Копим"
		claimButton.BackgroundColor3 = canClaim and Color3.fromRGB(46, 140, 80) or Color3.fromRGB(60, 64, 78)
		claimButton.AutoButtonColor = canClaim
	end
	-- кнопки в ряд: [Взять] [Инвентарь] [Дальше]; когда брать нечего — две
	local again = againLeft() ~= nil
	againButton.Visible, collectionButton.Visible = again, not again
	againText()
	local middle = again and againButton or collectionButton
	local row = { claimButton, middle, closeButton }
	if not nextItem then
		row = { middle, closeButton }
	end
	local bw = (W - 2 * PAD - 10 * (#row - 1)) / #row
	-- на уменьшенной карточке кнопки выше, чтобы на экране было не меньше 44 под палец
	local btnH = math.max(BTN_H, fingerH)
	for i, b in ipairs(row) do
		b.Size = UDim2.fromOffset(bw, btnH)
		b.Position = UDim2.fromOffset(PAD + (i - 1) * (bw + 10), y)
	end
	y += btnH + PAD
	card.Size = UDim2.fromOffset(W, y)
end

-- масштаб карточки сменился (она выросла или экран другой): перерисовать, если кнопкам нужна другая высота
do
	local sc = card:FindFirstChildOfClass("UIScale")
	if sc then
		sc:GetPropertyChangedSignal("Scale"):Connect(function()
			if math.max(STRIP_H, UiFit.fingerSide(card, 44)) ~= lastFingerH then
				render()
			end
		end)
	end
end

local function close()
	gui.Enabled = false
	current = nil
	claimed = {}
end

-- На Арене и в своём замке карточка не висит поверх нового места: ждёт возвращения в лобби (отчёт dot 380).
-- Закрытая игроком (current = nil) сама не вернётся.
local function place()
	gui.Enabled = current ~= nil and player:GetAttribute("InTrials") == nil and player:GetAttribute("InHomeBase") == nil
end
player:GetAttributeChangedSignal("InTrials"):Connect(place)
player:GetAttributeChangedSignal("InHomeBase"):Connect(place)

local waiting = false
local waitingFor = nil -- id награды, за которую ждём ответа
-- номер запроса: старый таймер и старая квитанция не путаются с новым запросом (отчёт dot 91).
-- Карточка считает с 1, окно коллекции — с 500000.
local requestSeq = 0
local pendingRequest = nil
claimButton.Activated:Connect(function()
	local s = current and current.summary
	if waiting or not s or not s.next or (s.balance or 0) < s.next.price then
		return
	end
	waiting = true
	waitingFor = s.next.id
	requestSeq = requestSeq % 499999 + 1
	pendingRequest = requestSeq
	local asked = pendingRequest
	ClaimEvent:FireServer(s.next.id, asked)
	task.delay(2, function()
		if pendingRequest == asked then
			waiting = false
		end
	end)
end)
closeButton.Activated:Connect(close)
againButton.Activated:Connect(function()
	local battle = ReplicatedStorage:FindFirstChild("BattleRemotes")
	local lobby = battle and battle:FindFirstChild("Lobby")
	if lobby then
		lobby:FireServer("again") -- сервер сам проверит, что предложение ещё в силе
		close()
	end
end)
-- предложение появилось или кончилось: меняем кнопку и отсчитываем секунды
local function tickAgain(mine)
	if mine and player:GetAttribute("Rematch") == mine then
		againText()
		task.delay(0.5, tickAgain, mine)
	end
end
player:GetAttributeChangedSignal("Rematch"):Connect(function()
	render()
	tickAgain(player:GetAttribute("Rematch"))
end)
-- «Статистика»: окно поверх карточки, карточка остаётся под ним
statsButton.Activated:Connect(function()
	local stats = player.PlayerGui:FindFirstChild("Stats")
	local openEvent = stats and stats:FindFirstChild("Open")
	if openEvent then
		openEvent:Fire()
	end
end)
collectionButton.Activated:Connect(function()
	local collection = player.PlayerGui:FindFirstChild("Collection")
	local openEvent = collection and collection:FindFirstChild("Open")
	if openEvent then
		close()
		openEvent:Fire()
	end
end)

RewardEvent.OnClientEvent:Connect(function(out)
	if type(out) ~= "table" then
		return
	end
	if out.saveResult then
		-- отметка относится только к своей карточке (номер карточки от сервера)
		if current and out.card == current.card then
			current.saving = false
			current.saveFailed = out.saved ~= true
			render()
		end
		return
	end
	if out.claim then
		if not current then
			return
		end
		if type(out.summary) == "table" then
			current.summary = out.summary
		end
		if pendingRequest == nil or out.request ~= pendingRequest or out.item ~= waitingFor then
			render() -- ответ на покупку из окна коллекции: только свежий баланс
			return
		end
		waiting = false
		waitingFor = nil
		pendingRequest = nil
		if type(out.summary) == "table" then
			current.summary = out.summary
		end
		if out.ok and type(out.text) == "string" then
			table.insert(claimed, out.text)
			current.claimText = out.unsaved and "Открыто, но ещё не записано." or nil
		else
			current.claimText = type(out.text) == "string" and out.text or nil
		end
		render()
		return
	end
	if out.result == "left" then
		return -- вышел до конца: карточки нет
	end
	local newest = player:GetAttribute("MatchId")
	if out.matchId and newest and out.matchId ~= newest then
		return -- опоздала: уже идёт следующий матч
	end
	current = out
	claimed = {}
	render()
	place()
end)

-- начался новый матч: карточка прошлого больше не нужна
player:GetAttributeChangedSignal("MatchSide"):Connect(function()
	if player:GetAttribute("MatchSide") ~= nil then
		close()
	end
end)
