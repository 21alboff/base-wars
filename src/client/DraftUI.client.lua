-- LocalScript "DraftUI" -> StarterPlayer > StarterPlayerScripts
-- Интерфейс режима «Главнокомандующий»: ход и волна, база, казна и уровень армии, карман героя,
-- выбор нового бойца при новом уровне армии. Интерфейс создаётся кодом.
-- Перед матчем игрок выбирает расу: от неё зависит вид его замка и войск, но не сила.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Races = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Races"))
local SoundBank = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SoundBank")) -- звук выбора
local remotes = ReplicatedStorage:WaitForChild("BattleRemotes")
local StateEvent = remotes:WaitForChild("State")
local ArmyChoiceEvent = remotes:WaitForChild("ArmyChoice")
local NewMatchEvent = remotes:WaitForChild("NewMatch")
local ChooseRaceEvent = remotes:WaitForChild("ChooseRace")
local LobbyEvent = remotes:WaitForChild("Lobby")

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

local function rgb(c)
	return Color3.fromRGB(c[1], c[2], c[3])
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
-- Каркас: сверху счёт матча, слева внизу армия и карман, по центру выбор нового бойца
------------------------------------------------------------------
-- DisplayOrder 2: окна выбора этого интерфейса (боец на ход) лежат поверх панели умений и принимают тап первыми
local gui = make("ScreenGui", { Name = "BattleUI", ResetOnSpawn = false, DisplayOrder = 2 }, player:WaitForChild("PlayerGui"))
local UiFit = require(script.Parent:WaitForChild("UiFit"))
local UIS = game:GetService("UserInputService")
local TOUCH = UIS.TouchEnabled and not UIS.KeyboardEnabled

local header = make("Frame", {
	Name = "Header",
	Size = UDim2.new(0, 620, 0, 104),
	Position = UDim2.new(0.5, -310, 0, 8),
	BackgroundColor3 = Color3.fromRGB(25, 25, 35),
	BackgroundTransparency = 0.2,
}, gui)
corner(header)
local headerText = label(header, "Выберите расу и вид боя", UDim2.new(1, -16, 0, 26), UDim2.new(0, 8, 0, 4))
-- длинная строка матча не обрезается, а мельчает (в живом тесте «бот:» оставался без имени — хвост срезало)
headerText.TextScaled = true
make("UITextSizeConstraint", { MaxTextSize = 18, MinTextSize = 10 }, headerText)
local towersText = label(header, "", UDim2.new(1, -16, 0, 20), UDim2.new(0, 8, 0, 28))
towersText.Font = Enum.Font.Gotham
towersText.TextSize = 13
local messageText = label(header, "", UDim2.new(1, -16, 0, 50), UDim2.new(0, 8, 0, 50))
messageText.Font = Enum.Font.Gotham
messageText.TextSize = 14
messageText.TextYAlignment = Enum.TextYAlignment.Top

-- Армия и казна
local armyPanel = make("Frame", {
	Name = "ArmyPanel",
	Size = UDim2.fromOffset(300, 134),
	Position = UDim2.new(0, 10, 1, -144),
	BackgroundColor3 = Color3.fromRGB(25, 25, 35),
	BackgroundTransparency = 0.2,
	Visible = false,
}, gui)
corner(armyPanel)
local armyTitle = label(armyPanel, "", UDim2.new(1, -16, 0, 22), UDim2.fromOffset(8, 4))
local treasuryBack = make("Frame", {
	Size = UDim2.new(1, -16, 0, 16),
	Position = UDim2.fromOffset(8, 30),
	BackgroundColor3 = Color3.fromRGB(55, 50, 40),
	BorderSizePixel = 0,
}, armyPanel)
corner(treasuryBack)
local treasuryFill = make("Frame", {
	Size = UDim2.fromScale(0, 1),
	BackgroundColor3 = Color3.fromRGB(240, 196, 70),
	BorderSizePixel = 0,
}, treasuryBack)
corner(treasuryFill)
local treasuryText = label(treasuryBack, "", UDim2.fromScale(1, 1), UDim2.new())
treasuryText.TextSize = 12
treasuryText.TextXAlignment = Enum.TextXAlignment.Center
treasuryText.TextStrokeTransparency = 0.4
local pocketText = label(armyPanel, "", UDim2.new(1, -16, 0, 22), UDim2.fromOffset(8, 52))
pocketText.TextColor3 = Color3.fromRGB(255, 220, 110)
local heroText = label(armyPanel, "", UDim2.new(1, -16, 0, 20), UDim2.fromOffset(8, 74))
heroText.TextSize = 13
heroText.TextColor3 = Color3.fromRGB(200, 180, 255)
local hintText = label(armyPanel, "", UDim2.new(1, -16, 0, 34), UDim2.fromOffset(8, 96))
hintText.Font = Enum.Font.Gotham
hintText.TextSize = 12
hintText.TextYAlignment = Enum.TextYAlignment.Top
hintText.TextColor3 = Color3.fromRGB(210, 210, 220)

-- Выбор нового бойца
local choicePanel = make("Frame", {
	Name = "ChoicePanel", -- обучение подсвечивает выбор бойца
	Size = UDim2.fromOffset(440, 150),
	Position = UDim2.new(0.5, -220, 0, 122),
	BackgroundColor3 = Color3.fromRGB(30, 28, 22),
	BackgroundTransparency = 0.1,
	Visible = false,
}, gui)
corner(choicePanel)
make("UIStroke", { Color = Color3.fromRGB(240, 196, 70), Thickness = 2 }, choicePanel)
local choiceTitle = label(choicePanel, "", UDim2.new(1, -16, 0, 24), UDim2.fromOffset(8, 6))
choiceTitle.TextXAlignment = Enum.TextXAlignment.Center
local choiceTimer = label(choicePanel, "", UDim2.new(1, -16, 0, 18), UDim2.fromOffset(8, 30))
choiceTimer.Font = Enum.Font.Gotham
choiceTimer.TextSize = 13
choiceTimer.TextXAlignment = Enum.TextXAlignment.Center
local choiceButtons = {}

------------------------------------------------------------------
-- Состояние
------------------------------------------------------------------
local state = nil
local timeLeft = 0
local choiceLeft = 0

local refreshChoice -- объявлено ниже
local function sendChoice(index)
	if state and state.army and state.army.choice then
		ArmyChoiceEvent:FireServer(index, state.matchId, state.army.choice.level)
		SoundBank.ui("Buy")
		state.army.choice.myVote = index
		refreshChoice()
	end
end

for i = 1, 2 do
	local b = button(choicePanel, "", UDim2.fromOffset(204, 84), UDim2.fromOffset(12 + (i - 1) * 212, 54),
		Color3.fromRGB(70, 60, 40), function()
			sendChoice(i)
		end)
	b.TextWrapped = true
	b.TextSize = 15
	choiceButtons[i] = b
end

refreshChoice = function()
	local c = state and state.army and state.army.choice
	choicePanel.Visible = c ~= nil and state.phase ~= "ended"
	if not c then
		return
	end
	choiceTitle.Text = string.format("Армия %d уровня: кого добавить в волну?", c.level)
	for i, b in ipairs(choiceButtons) do
		local o = c.options[i]
		if o then
			b.Text = o.name .. (o.note and ("\n(" .. o.note .. ")") or "") .. "\n[" .. i .. "]"
			local chosen = c.myVote == i
			b.BackgroundColor3 = chosen and Color3.fromRGB(150, 120, 40) or Color3.fromRGB(70, 60, 40)
		end
	end
end

local function towerLine(title, towers)
	if not towers then
		return ""
	end
	local parts = {}
	for lane = 1, 3 do
		local t = towers[lane] or 0
		table.insert(parts, Config.LaneShort[lane] .. " " .. (t <= 0 and "пала" or (math.floor(t * 100) .. "%")))
	end
	return title .. ": " .. table.concat(parts, " ")
end

local function refreshArmy()
	local a = state and state.army
	armyPanel.Visible = a ~= nil and state.phase ~= "ended"
	if not a then
		return
	end
	armyTitle.Text = string.format("Армия: %d уровень · усиление +%d%%", a.level, math.floor((a.power - 1) * 100 + 0.5))
	if state.enemyArmyLevel then
		armyTitle.Text ..= string.format(" · у врага %d", state.enemyArmyLevel)
	end
	if a.nextPrice then
		treasuryFill.Size = UDim2.fromScale(math.clamp(a.treasury / a.nextPrice, 0, 1), 1)
		treasuryText.Text = string.format("Казна %d / %d до %d уровня", a.treasury, a.nextPrice, a.level + 1)
	else
		treasuryFill.Size = UDim2.fromScale(1, 1)
		treasuryText.Text = string.format("Казна %d · армия на потолке", a.treasury)
	end
end

local function refreshPocket()
	local pocket = player:GetAttribute("Pocket") or 0
	local where = player:GetAttribute("Depositing")
	pocketText.Text = string.format("В кармане: %d золота", pocket)
	heroText.Text = string.format("Герой %d ур. · реликвии %d · зелья %d" .. (TOUCH and "" or " (H)"),
		player:GetAttribute("HeroLevel") or 1, player:GetAttribute("Shards") or 0, player:GetAttribute("Potions") or 0)
	if where == "near" then
		hintText.Text = "Сдаёте в казну: 40 золота в секунду."
	elseif where == "far" then
		hintText.Text = "Сдаёте издалека: 10 в секунду. У сундука казны быстрее."
	elseif pocket > 0 then
		hintText.Text = (TOUCH and "Зажмите кнопку «В казну»" or "Зажмите G")
			.. ", чтобы сдать золото. На чужой половине карты нельзя."
	else
		hintText.Text = "Золото, опыт и реликвии дают кэмпы (цифра над ними — уровень). Реликвии меняйте у гоблина возле алтаря."
	end
end
player:GetAttributeChangedSignal("Pocket"):Connect(refreshPocket)
player:GetAttributeChangedSignal("Depositing"):Connect(refreshPocket)
for _, attr in ipairs({ "HeroLevel", "Shards", "Potions" }) do
	player:GetAttributeChangedSignal(attr):Connect(refreshPocket)
end
refreshPocket()

-- Клавиши 1 и 2 выбирают вариант, пока открыт выбор
game:GetService("UserInputService").InputBegan:Connect(function(input, processed)
	if processed or not choicePanel.Visible then
		return
	end
	if input.KeyCode == Enum.KeyCode.One then
		sendChoice(1)
	elseif input.KeyCode == Enum.KeyCode.Two then
		sendChoice(2)
	end
end)

------------------------------------------------------------------
-- Выбор расы: карточки над кнопкой «Начать матч», видны только между матчами
------------------------------------------------------------------
local CARD_W, CARD_H, CARD_GAP, CARD_COLS = 200, 118, 10, 3
local cardRows = math.ceil(#Races.Order / CARD_COLS)
local racePanel = make("Frame", {
	Name = "RacePanel",
	Size = UDim2.fromOffset(CARD_COLS * CARD_W + (CARD_COLS - 1) * CARD_GAP + 20, cardRows * (CARD_H + CARD_GAP) + 38),
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 0.5, -36),
	BackgroundColor3 = Color3.fromRGB(25, 25, 35),
	BackgroundTransparency = 0.15,
}, gui)
corner(racePanel)
local raceTitle = label(racePanel, "Выберите расу", UDim2.new(1, -20, 0, 26), UDim2.fromOffset(10, 6))
raceTitle.TextSize = 18
raceTitle.TextXAlignment = Enum.TextXAlignment.Center

local selectedRace = player:GetAttribute("Race")
if not Races.isValid(selectedRace) then
	selectedRace = Races.Default
end
local raceCards = {}
local cardList = {} -- карточки по порядку: на телефоне они перекладываются в 2 колонки

local function refreshRaceCards()
	for id, card in pairs(raceCards) do
		local chosen = id == selectedRace
		card.stroke.Thickness = chosen and 3 or 1
		card.stroke.Color = chosen and Color3.fromRGB(255, 220, 110) or Color3.fromRGB(80, 80, 95)
		card.frame.BackgroundTransparency = chosen and 0.05 or 0.35
	end
end

local function chooseRace(id)
	selectedRace = id
	ChooseRaceEvent:FireServer(id)
	refreshRaceCards()
end

for i, id in ipairs(Races.Order) do
	local race = Races.List[id]
	local frame = make("TextButton", {
		Size = UDim2.fromOffset(CARD_W, CARD_H),
		Position = UDim2.fromOffset(10 + ((i - 1) % CARD_COLS) * (CARD_W + CARD_GAP), 38 + math.floor((i - 1) / CARD_COLS) * (CARD_H + CARD_GAP)),
		BackgroundColor3 = rgb(race.color):Lerp(Color3.fromRGB(20, 20, 28), 0.45),
		Text = "",
		AutoButtonColor = true,
	}, racePanel)
	corner(frame)
	local stroke = make("UIStroke", { ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, frame)
	make("Frame", {
		Size = UDim2.new(1, -16, 0, 6),
		Position = UDim2.fromOffset(8, 8),
		BackgroundColor3 = rgb(race.color),
		BorderSizePixel = 0,
	}, frame)
	label(frame, race.name, UDim2.new(1, -16, 0, 22), UDim2.fromOffset(8, 18)).TextSize = 16
	local tagline = label(frame, race.tagline, UDim2.new(1, -16, 0, 72), UDim2.fromOffset(8, 42))
	tagline.Font = Enum.Font.Gotham
	tagline.TextSize = 13
	tagline.TextYAlignment = Enum.TextYAlignment.Top
	tagline.TextColor3 = Color3.fromRGB(225, 225, 230)
	frame.MouseButton1Click:Connect(function()
		chooseRace(id)
	end)
	raceCards[id] = { frame = frame, stroke = stroke }
	table.insert(cardList, frame)
end
refreshRaceCards()
ChooseRaceEvent:FireServer(selectedRace) -- сервер узнаёт выбор сразу, даже если игрок ничего не трогал

-- Лобби: бой с ботом или с другим игроком. Арена на сервере одна, поэтому есть очередь.
local lobby = { status = "idle" }
local cancelPosition, layoutHeader -- раскладка под маленький экран, объявлены ниже
local inMatch = false -- идёт ли у этого игрока матч (обновляется по состоянию с сервера)

-- Сложность бота: выбор под кнопкой «Бой с ботом», запоминается до конца сессии
local botDifficulty = Config.Bot.default
local startButton = button(gui, "Бой с ботом", UDim2.fromOffset(220, 50), UDim2.new(0.5, -230, 0.5, -25), Color3.fromRGB(60, 170, 80), function()
	ChooseRaceEvent:FireServer(selectedRace)
	LobbyEvent:FireServer("bot", botDifficulty)
end)
startButton.TextSize = 20
startButton.Name = "BotButton"
local difficultyRow = make("Frame", {
	Name = "Difficulty",
	Size = UDim2.fromOffset(220, 28),
	Position = UDim2.new(0.5, -230, 0.5, 30),
	BackgroundTransparency = 1,
}, gui)
local difficultyButtons = {}
local function refreshDifficulty()
	for id, b in pairs(difficultyButtons) do
		local on = id == botDifficulty
		b.BackgroundColor3 = on and Color3.fromRGB(60, 170, 80) or Color3.fromRGB(45, 50, 60)
		b.TextColor3 = on and Color3.new(1, 1, 1) or Color3.fromRGB(190, 195, 205)
	end
end
for i, id in ipairs(Config.Bot.order) do
	local b = button(difficultyRow, Config.Bot.levels[id].name, UDim2.fromOffset(70, 28), UDim2.fromOffset((i - 1) * 75, 0),
		Color3.fromRGB(45, 50, 60), function()
			botDifficulty = id
			refreshDifficulty()
		end)
	b.TextSize = 13
	difficultyButtons[id] = b
end
refreshDifficulty()
local pvpButton = button(gui, "Бой с игроком", UDim2.fromOffset(220, 50), UDim2.new(0.5, 10, 0.5, -25), Color3.fromRGB(70, 110, 200), function()
	ChooseRaceEvent:FireServer(selectedRace)
	LobbyEvent:FireServer("pvp")
end)
pvpButton.TextSize = 20
pvpButton.Name = "PvpButton"
local cancelButton = button(gui, "Отменить поиск", UDim2.fromOffset(220, 44), UDim2.new(0.5, -110, 0.5, -22), Color3.fromRGB(150, 70, 60), function()
	LobbyEvent:FireServer("cancel")
end)
cancelButton.Visible = false
local lobbyText = label(gui, "", UDim2.fromOffset(520, 44), UDim2.new(0.5, -260, 0.5, 64))
lobbyText.TextXAlignment = Enum.TextXAlignment.Center
lobbyText.Name = "LobbyText"
lobbyText.TextSize = 15
lobbyText.TextStrokeTransparency = 0.4

-- Выход из матча: первое нажатие спрашивает, второе (в течение 6 с) подтверждает.
-- Считаем нажатия, а не время процессора: на медленном компьютере os.clock шёл быстрее и подтверждение гасло за секунду.
local leaveArmed = false
local leaveSeq = 0
local leaveButton
leaveButton = button(gui, "Выйти из матча", UDim2.fromOffset(190, 30), UDim2.new(1, -200, 1, -40), Color3.fromRGB(90, 60, 60), function()
	leaveSeq += 1
	if leaveArmed then
		leaveArmed = false
		leaveButton.Text = "Выйти из матча"
		LobbyEvent:FireServer("leave", state and state.matchId)
	else
		leaveArmed = true
		leaveButton.Text = "Точно выйти? Нажмите ещё раз"
		local my = leaveSeq
		task.delay(6, function()
			if leaveSeq == my then
				leaveArmed = false
				leaveButton.Text = "Выйти из матча"
			end
		end)
	end
end)
leaveButton.TextSize = 13
leaveButton.Name = "Leave"
leaveButton.Visible = false

------------------------------------------------------------------
-- Маленький экран телефона (около 640×300 без полосы Roblox). На компьютере всё стоит как раньше.
--  * Лобби: карточки рас в 2 колонки слева, кнопки боя столбиком справа; всё в одной рамке,
--    которая целиком помещается на экран (уменьшается, если надо). Верхняя плашка в лобби прячется,
--    её заголовок (в том числе «Матч окончен: Победа!») переезжает в заголовок карточек.
--  * В матче: армия слева сверху чуть меньше и без длинной подсказки, плашка хода справа от неё
--    в две строки (касание разворачивает сообщение), выбор бойца по центру поверх всего.
------------------------------------------------------------------
local lobbyBox = make("Frame", { Name = "LobbyBox", BackgroundTransparency = 1, Visible = false }, gui)
local compact = false
local headerOpen = false
local COL_X = 2 * CARD_W + CARD_GAP + 20 + 12 -- правый столбик кнопок в рамке лобби

cancelPosition = function(offerBot)
	if compact then
		return offerBot and UDim2.fromOffset(COL_X, 112) or UDim2.fromOffset(COL_X, 20)
	end
	return offerBot and UDim2.new(0.5, 10, 0.5, -22) or UDim2.new(0.5, -110, 0.5, -22)
end

local headerTap = make("TextButton", {
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	Text = "",
	ZIndex = 5,
	Visible = false,
}, header)
headerTap.Activated:Connect(function()
	headerOpen = not headerOpen
	layoutHeader()
end)

-- «Выйти из матча»: на компьютере над мини-картой и графиком (правый нижний угол, BattleMap), на планшете
-- справа сверху, на телефоне — внутри раскрытой плашки хода (касание по плашке), чтобы не задеть случайно:
-- внизу справа на телефоне прыжок и кнопки боя
-- «Графика» на телефоне тоже здесь (LiteMode прячет свою кнопку на маленьком экране)
local LiteMode = require(script.Parent:WaitForChild("LiteMode"))
local graphicsButton = button(header, "", UDim2.fromOffset(150, 34), UDim2.new(0, 8, 1, -6), Color3.fromRGB(60, 60, 75), function()
	LiteMode.set(not LiteMode.isOn())
end)
graphicsButton.Name = "Graphics"
graphicsButton.AnchorPoint = Vector2.new(0, 1)
graphicsButton.TextSize = 13
graphicsButton.ZIndex = 6
graphicsButton.Visible = false
local function refreshGraphics()
	graphicsButton.Text = LiteMode.isOn() and "Графика: лёгкая" or "Графика: полная"
end
refreshGraphics()
LiteMode.Changed:Connect(refreshGraphics)

local function placeLeave()
	graphicsButton.Visible = compact and inMatch and headerOpen
	if compact then
		leaveButton.Parent = header
		leaveButton.AnchorPoint = Vector2.new(1, 1)
		leaveButton.Position = UDim2.new(1, -8, 1, -6)
		leaveButton.Size = UDim2.fromOffset(170, 34)
		leaveButton.ZIndex = 6 -- над касанием плашки
		leaveButton.Visible = inMatch and headerOpen
		return
	end
	leaveButton.Parent = gui
	leaveButton.ZIndex = 1
	leaveButton.Size = UDim2.fromOffset(190, 30)
	leaveButton.Visible = inMatch
	if UiFit.isTouch() then
		leaveButton.AnchorPoint = Vector2.new(1, 0)
		leaveButton.Position = UDim2.new(1, -10, 0, 116)
	else
		-- BattleMap на компьютере: снизу вверх отступ 10, график 80, карта 300 / ASPECT ≈ 157, полоса 28, зазоры по 6
		leaveButton.AnchorPoint = Vector2.new(1, 1)
		leaveButton.Position = UDim2.new(1, -10, 1, -293)
	end
end

layoutHeader = function()
	placeLeave()
	if not compact then
		header.Visible = true
		header.AnchorPoint = Vector2.zero
		header.Size = UDim2.new(0, 620, 0, 104)
		header.Position = UDim2.new(0.5, -310, 0, 8)
		headerText.Size, headerText.Position = UDim2.new(1, -16, 0, 26), UDim2.new(0, 8, 0, 4)
		towersText.Size, towersText.Position = UDim2.new(1, -16, 0, 20), UDim2.new(0, 8, 0, 28)
		messageText.Visible = true
		towersText.Visible = true
		headerTap.Visible = false
		return
	end
	local a = UiFit.area(gui)
	header.Visible = inMatch
	-- свёрнутая плашка — одна строка хода справа вверху (UiFit.phoneTop), касание раскрывает её шире,
	-- поверх панели армии: башни, сообщение и внизу «Графика» и «Выйти из матча»
	local top = UiFit.phoneTop(gui)
	local open = headerOpen
	local left = open and top.army.x or top.header.x
	header.AnchorPoint = Vector2.zero
	header.Size = UDim2.fromOffset(math.min(620, a.X - left - 8), open and 144 or top.header.h)
	header.Position = UDim2.fromOffset(left, top.header.y)
	headerText.TextScaled = not open -- узкая строка: текст ужимается, а не обрезается
	headerText.Size, headerText.Position = UDim2.new(1, -16, 0, 22), UDim2.new(0, 8, 0, 3)
	towersText.Size, towersText.Position = UDim2.new(1, -16, 0, 18), UDim2.new(0, 8, 0, 26)
	towersText.Visible = open
	messageText.Visible = open
	headerTap.Visible = true
end
-- новое сообщение на телефоне показываем раскрытым 6 секунд (оно заходит на умения справа), потом плашка
-- сворачивается сама; касание раскрывает и сворачивает её
messageText:GetPropertyChangedSignal("Text"):Connect(function()
	local text = messageText.Text
	headerOpen = text ~= ""
	layoutHeader()
	if headerOpen then
		task.delay(6, function()
			if messageText.Text == text and headerOpen then
				headerOpen = false
				layoutHeader()
			end
		end)
	end
end)

local LOBBY_PARTS = { racePanel, startButton, difficultyRow, pvpButton, cancelButton, lobbyText }
local function layoutLobby()
	local cols = compact and 2 or CARD_COLS
	local rowsN = math.ceil(#cardList / cols)
	for i, frame in ipairs(cardList) do
		frame.Position = UDim2.fromOffset(10 + ((i - 1) % cols) * (CARD_W + CARD_GAP), 38 + math.floor((i - 1) / cols) * (CARD_H + CARD_GAP))
	end
	racePanel.Size = UDim2.fromOffset(cols * CARD_W + (cols - 1) * CARD_GAP + 20, rowsN * (CARD_H + CARD_GAP) + 38)
	if compact then
		for _, part in ipairs(LOBBY_PARTS) do
			part.Parent = lobbyBox
		end
		racePanel.AnchorPoint = Vector2.zero
		racePanel.Position = UDim2.fromOffset(0, 0)
		startButton.Position = UDim2.fromOffset(COL_X, 20)
		difficultyRow.Position = UDim2.fromOffset(COL_X, 76)
		pvpButton.Position = UDim2.fromOffset(COL_X, 112)
		lobbyText.Size = UDim2.fromOffset(220, 110)
		lobbyText.Position = UDim2.fromOffset(COL_X, 170)
		lobbyText.TextWrapped = true
		lobbyBox.Size = UDim2.fromOffset(COL_X + 220, racePanel.Size.Y.Offset)
		lobbyBox.Visible = not inMatch
	else
		for _, part in ipairs(LOBBY_PARTS) do
			part.Parent = gui
		end
		lobbyBox.Visible = false
		racePanel.AnchorPoint = Vector2.new(0.5, 1)
		racePanel.Position = UDim2.new(0.5, 0, 0.5, -36)
		startButton.Position = UDim2.new(0.5, -230, 0.5, -25)
		difficultyRow.Position = UDim2.new(0.5, -230, 0.5, 30)
		pvpButton.Position = UDim2.new(0.5, 10, 0.5, -25)
		lobbyText.Size = UDim2.fromOffset(520, 44)
		lobbyText.Position = UDim2.new(0.5, -260, 0.5, 64)
	end
end

-- рамка лобби: на экране целиком, внизу место под кнопку «Класс» (SkillsUI)
UiFit.fit(lobbyBox, { bottom = 48 })

local function layoutAll()
	compact = UiFit.compact(gui)
	layoutLobby()
	layoutHeader()
	-- армия: на телефоне меньше и без длинной подсказки (подсказки ведёт обучение)
	if compact then
		local top = UiFit.phoneTop(gui)
		UiFit.scaleTo(armyPanel, top.army.scale)
		armyPanel.Position = UDim2.fromOffset(top.army.x, top.army.y)
		armyPanel.Size = UDim2.fromOffset(300, 96)
		hintText.Visible = false
	else
		UiFit.scaleTo(armyPanel, 1)
		armyPanel.Position = UDim2.new(0, 10, 1, -144)
		armyPanel.Size = UDim2.fromOffset(300, 134)
		hintText.Visible = true
	end
end

-- выбор бойца: на телефоне по центру экрана, целиком; под ним нажатия не проходят
choicePanel.Active = true
local fitChoice = nil
local function placeChoice()
	if UiFit.compact(gui) then
		if not fitChoice then
			fitChoice = UiFit.fit(choicePanel, { when = function()
				return UiFit.compact(gui)
			end })
		end
		fitChoice()
	else
		UiFit.scaleTo(choicePanel, 1)
		choicePanel.AnchorPoint = Vector2.zero
		choicePanel.Position = UDim2.new(0.5, -220, 0, 122)
	end
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeChoice)

local pvpSince = nil -- с какого момента ищем соперника
local BOT_OFFER_AFTER = 30 -- через сколько секунд поиска предложить бой с ботом

local function refreshLobby()
	local queued = lobby.status == "queued"
	-- на своей базе или в Коридоре испытаний меню лобби не мешает: туда вернутся кнопкой «В лобби»
	local away = player:GetAttribute("InHomeBase") ~= nil or player:GetAttribute("InTrials") ~= nil
	local free = not inMatch and not queued and not away
	local searching = queued and not inMatch and lobby.mode == "pvp" and (lobby.waitingPvp or 0) < 2
	if not searching then
		pvpSince = nil
	elseif not pvpSince then
		pvpSince = os.clock()
	end
	local offerBot = searching and os.clock() - pvpSince >= BOT_OFFER_AFTER
	startButton.Visible = free or offerBot
	difficultyRow.Visible = free or offerBot
	cancelButton.Position = cancelPosition(offerBot)
	pvpButton.Visible = free
	racePanel.Visible = free
	cancelButton.Visible = queued and not inMatch
	-- рамка лобби ловит касания: на своей базе и в испытаниях её нет, иначе центр экрана не нажимается
	lobbyBox.Visible = compact and not inMatch and not away
	placeLeave()
	local text = ""
	if not inMatch then
		if queued then
			if lobby.mode == "pvp" and (lobby.waitingPvp or 0) < 2 then
				text = "Ищем соперника на этом сервере. Как только второй игрок нажмёт «Бой с игроком», матч начнётся."
				if offerBot then
					text = "Соперник пока не найден. Можно сыграть с ботом или продолжить поиск."
				end
			else
				text = string.format("Вы в очереди, место %d. Матч начнётся, когда арена освободится.", lobby.position or 1)
			end
		elseif (lobby.online or 1) > 1 then
			text = string.format("Игроков на сервере: %d. Соперника ждут: %d.", lobby.online, lobby.waitingPvp or 0)
		end
		if lobby.arena then
			text ..= (text ~= "" and "\n" or "") .. "Сейчас на арене: " .. lobby.arena .. "."
		end
	end
	lobbyText.Text = text
	lobbyText.Visible = text ~= ""
end

LobbyEvent.OnClientEvent:Connect(function(info)
	if type(info) == "table" then
		lobby = info
		refreshLobby()
	end
end)
UiFit.onResize(gui, function()
	layoutAll()
	placeChoice()
	refreshLobby()
end)
refreshLobby()
player:GetAttributeChangedSignal("InHomeBase"):Connect(refreshLobby)
player:GetAttributeChangedSignal("InTrials"):Connect(refreshLobby)
LobbyEvent:FireServer("hello") -- просим у сервера состояние лобби

------------------------------------------------------------------
-- Камера всегда обычная, от персонажа. Вида сверху в игре нет.
------------------------------------------------------------------
local function forceCharacterCamera()
	local camera = workspace.CurrentCamera
	if camera and camera.CameraType ~= Enum.CameraType.Custom then
		camera.CameraType = Enum.CameraType.Custom
	end
end
forceCharacterCamera()
workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(forceCharacterCamera)
player.CharacterAdded:Connect(function()
	task.defer(forceCharacterCamera)
end)

------------------------------------------------------------------
-- События сервера
------------------------------------------------------------------
StateEvent.OnClientEvent:Connect(function(s)
	if s.notice then
		-- короткая заметка от сервера (например, «арена занята»): состояние матча не трогаем
		messageText.Text = s.notice
		return
	end
	state = s
	timeLeft = s.timeLeft or 0
	choiceLeft = s.army and s.army.choice and s.army.choice.timeLeft or 0
	forceCharacterCamera()
	inMatch = s.phase ~= "ended"
	refreshLobby()
	layoutHeader()
	messageText.Text = s.message or ""
	towersText.Text = s.myTowers and (towerLine("Ваши башни", s.myTowers) .. "   ·   " .. towerLine("Башни врага", s.enemyTowers)) or ""
	refreshArmy()
	refreshChoice()
	refreshPocket()
end)

local botOffered = false
RunService.Heartbeat:Connect(function(dt)
	-- предложение боя с ботом появляется само, когда поиск затянулся
	local due = pvpSince ~= nil and os.clock() - pvpSince >= BOT_OFFER_AFTER
	if due ~= botOffered then
		botOffered = due
		refreshLobby()
	end
	if not state or not state.turn or state.phase == "ended" then
		-- вне матча верхняя плашка снова про лобби: таймер и ход прошлого матча не висят
		local title = "Выберите расу и вид боя"
		if state and state.result then
			local words = { win = "Победа!", lose = "Поражение.", draw = "Ничья." }
			title = "Матч окончен: " .. (words[state.result] or "") .. " " .. title
		end
		if headerText.Text ~= title then
			headerText.Text = title
		end
		-- на телефоне плашка в лобби спрятана: её заголовок показывает рамка карточек рас
		local raceTitleText = compact and title or "Выберите расу"
		if raceTitle.Text ~= raceTitleText then
			raceTitle.Text = raceTitleText
		end
		return
	end
	timeLeft = math.max(0, timeLeft - dt)
	choiceLeft = math.max(0, choiceLeft - dt)
	if choicePanel.Visible then
		choiceTimer.Text = string.format("Осталось %d с. Не выберете — возьмём первый вариант." .. (TOUCH and "" or " Клавиши 1 и 2."),
			math.ceil(choiceLeft))
	end
	local my = state.myMaxHp and state.myMaxHp > 0 and math.floor(state.myHp / state.myMaxHp * 100) or 0
	local en = state.enemyMaxHp and state.enemyMaxHp > 0 and math.floor(state.enemyHp / state.enemyMaxHp * 100) or 0
	local text = state.maxTurns and string.format("Ход %d/%d", state.turn, state.maxTurns) or string.format("Ход %d", state.turn)
	if state.phase == "battle" and state.wave then
		text ..= string.format(" · волна %d/%d, новая через %d с", state.wave, state.waves or 4, math.ceil(timeLeft))
		if state.wave == state.waves then
			text = (state.maxTurns and string.format("Ход %d/%d", state.turn, state.maxTurns) or string.format("Ход %d", state.turn))
				.. string.format(" · последняя волна хода, %d с", math.ceil(timeLeft))
		end
	elseif state.phase == "pause" then
		text ..= string.format(" · передышка %d с", math.ceil(timeLeft))
	end
	text ..= string.format(" · база %d%% · враг %d%%", my, en)
	if state.side then
		text = (state.side == 1 and "Синие · " or "Красные · ") .. text
	end
	if state.botLevel then
		text ..= " · бот: " .. state.botLevel
	end
	headerText.Text = text
end)
