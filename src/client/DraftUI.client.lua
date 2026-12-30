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
local ArmyRules = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Army"))
local ArmyAdvice = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ArmyAdvice"))
local Army = ArmyRules.new(Config)
local Advice = ArmyAdvice.new(Config, Army) -- шкалы армий и карточки решений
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
local CoreCorner = require(script.Parent:WaitForChild("CoreCorner"))
local UIS = game:GetService("UserInputService")
local Glass = require(script.Parent:WaitForChild("Glass"))
local Theme = require(script.Parent:WaitForChild("Theme")) -- рисованные иконки (Theme.Icons)
-- телефон или компьютер (подсказки клавиш): одно решение на все окна, меняется по последнему вводу
local function isTouch()
	return UiFit.isTouch()
end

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

-- Карта ещё строится, а матч уже начат: плашки хода пока нет, меню лобби спрятано (проверка в Studio, e0536b4)
local buildWait = make("Frame", {
	Name = "BuildWait",
	AnchorPoint = Vector2.new(0.5, 0),
	Size = UDim2.new(1, -24, 0, 52),
	Position = UDim2.new(0.5, 0, 0, 8),
	BackgroundColor3 = Color3.fromRGB(25, 25, 35),
	BackgroundTransparency = 0.2,
	Visible = false,
}, gui)
CoreCorner.follow(buildWait)
corner(buildWait)
make("UISizeConstraint", { MaxSize = Vector2.new(500, 52) }, buildWait)
Theme.picture(buildWait, "WaitIcon", "hourglass", 28, UDim2.fromOffset(8, 12))
local buildWaitText = label(buildWait, "Строится поле боя. Бой скоро начнётся.", UDim2.new(1, -152, 1, -8), UDim2.fromOffset(42, 4))
buildWaitText.TextSize = 16
buildWaitText.TextWrapped = true
-- «Выйти из матча» появляется с первым состоянием боя, а его ещё нет: здесь своя кнопка, номер матча из метки (отчёт dot 344)
button(buildWait, "Выйти", UDim2.fromOffset(100, 44), UDim2.new(1, -104, 0, 4), Color3.fromRGB(120, 60, 60), function()
	LobbyEvent:FireServer("leave", player:GetAttribute("MatchId"))
end).Name = "WaitLeave"
local BUILD_WAIT_DELAY = 0.4 -- заставка снимается чуть раньше ArenaWait: без паузы плашка мелькала перед окном класса
local buildWaitAsk = 0
local function showBuildWait()
	buildWaitAsk += 1
	local ask = buildWaitAsk
	-- в заставке матча ту же роль играет «Ждём остальных игроков»
	local function due()
		return player:GetAttribute("ArenaWait") == true and workspace:GetAttribute("MatchIntro") == nil
	end
	if not due() then
		buildWait.Visible = false
	elseif not buildWait.Visible then
		task.delay(BUILD_WAIT_DELAY, function()
			if ask == buildWaitAsk and due() then
				buildWait.Visible = true
			end
		end)
	end
end
player:GetAttributeChangedSignal("ArenaWait"):Connect(showBuildWait)
workspace:GetAttributeChangedSignal("MatchIntro"):Connect(showBuildWait)
showBuildWait()

-- Кружок с номером хода (ilias, 27.12.2026: большая верхняя плашка с лишними сведениями не нужна). Кольцо цвета своей
-- стороны, в берсерке число красное. На компьютере и планшете стоит сверху по центру, под числом «ход», а в передышку
-- секунды до следующего хода. На телефоне маленький, у мини-карты.
local TURN_D, TURN_Y = 64, 4 -- новость в две строки под ним не доходит до мини-карты и кнопок планшета (116)
local SIDE_RING = { Color3.fromRGB(74, 144, 226), Color3.fromRGB(224, 80, 60) }
local BERSERK_COLOR = Color3.fromRGB(255, 130, 115)
local SMALL_TURN_W = 62 -- телефон: «Ход 12» в одну строку, одно число было непонятно (ilias 27.12.2026)
local function turnCircle(name, parent, size, z)
	local frame = make("Frame", { Name = name, Size = UDim2.fromOffset(size >= 40 and size or SMALL_TURN_W, size), BackgroundColor3 = Color3.fromRGB(11, 15, 18),
		BackgroundTransparency = 0.45, BorderSizePixel = 0, ZIndex = z, Visible = false }, parent)
	frame:SetAttribute("ThemeRole", "deco")
	make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, frame)
	local ring = make("UIStroke", { Thickness = size >= 40 and 2 or 1.5, Color = SIDE_RING[1], ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, frame)
	ring:SetAttribute("ThemeRole", "deco")
	local big = size >= 40
	local number = label(frame, "", big and UDim2.new(1, 0, 0, 34) or UDim2.fromScale(1, 1), UDim2.fromOffset(0, big and 7 or 0))
	number.Name, number.TextSize, number.ZIndex = "Number", big and 30 or 14, z + 1
	number.TextXAlignment, number.TextWrapped = Enum.TextXAlignment.Center, false
	local note = nil
	if big then
		note = label(frame, "ход", UDim2.new(1, 0, 0, 14), UDim2.fromOffset(0, 41))
		note.Name, note.TextSize, note.ZIndex = "Note", 12, z + 1
		note.TextXAlignment, note.TextWrapped = Enum.TextXAlignment.Center, false
	end
	return { frame = frame, set = function(turn, side, berserk, text)
		number.Text = big and tostring(turn) or "Ход " .. turn
		number.TextColor3 = berserk and BERSERK_COLOR or Color3.new(1, 1, 1)
		ring.Color = SIDE_RING[side] or SIDE_RING[1]
		if note then
			note.Text = text
		end
	end }
end
local turnBig = turnCircle("TurnCircle", gui, TURN_D, 2)
turnBig.frame.AnchorPoint, turnBig.frame.Position = Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0, TURN_Y)
local turnSmall = turnCircle("ChipTurn", header, 28, 2)
-- Новость боя на компьютере и планшете: строка под кружком без плашки, сама пропадает
local newsLine = label(gui, "", UDim2.fromOffset(560, 22), UDim2.new(0.5, 0, 0, TURN_Y + TURN_D + 5))
newsLine.Name, newsLine.AnchorPoint, newsLine.TextXAlignment, newsLine.Visible = "NewsLine", Vector2.new(0.5, 0), Enum.TextXAlignment.Center, false
newsLine.TextSize = 15
newsLine.TextStrokeColor3, newsLine.TextStrokeTransparency = Color3.fromRGB(15, 15, 22), 0.2

-- Армия и казна (просьба ilias 27.12.2026: оставить уровень армии, опыт и золото). Герб расы, крупно уровень, рядом золото
-- в кармане, под ними тонкая полоска опыта: сколько золота в казне до следующего уровня. Нажатие (или T) — что даст уровень.
-- На телефоне панели нет: золото у магазина, казна полоской под картой.
local ARMY_W, ARMY_H = 230, 70
local armyPanel = make("Frame", {
	Name = "ArmyPanel",
	AnchorPoint = Vector2.new(0, 1),
	Size = UDim2.fromOffset(ARMY_W, ARMY_H),
	Position = UDim2.new(0, 10, 1, -10),
	BackgroundColor3 = Color3.fromRGB(11, 15, 18),
	BackgroundTransparency = 0.5,
	BorderSizePixel = 0,
	Visible = false,
}, gui)
armyPanel:SetAttribute("ThemeRole", "deco")
make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, armyPanel)
UiFit.onResize(gui, function()
	armyPanel.Position = UDim2.new(0, UiFit.armyLeft(), 1, -10)
end)
local armyGlow = make("UIStroke", { ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Color = Color3.fromRGB(255, 211, 107), Thickness = 2, Transparency = 1 }, armyPanel)
-- уровень только что вырос: панель (на телефоне круг) мигает ARMY_FLASH секунд, отдельной надписи нет (просьба ilias)
local ARMY_FLASH = 3
local armyFlash, flashMatch, flashLevel = 0, nil, nil
local armyCrest = Theme.picture(armyPanel, "ArmyIcon", "army", 54, UDim2.fromOffset(12, 8))
local function showCrest()
	local race = Races.List[player:GetAttribute("Race")]
	Theme.setPicture(armyCrest, race and Theme.RaceEmblems[race.name] or "army")
end
player:GetAttributeChangedSignal("Race"):Connect(showCrest)
showCrest()
local function armyNumber(name, size, x, y, w, h, color)
	local t = label(armyPanel, "", UDim2.fromOffset(w, h), UDim2.fromOffset(x, y))
	t.Name, t.TextSize, t.TextColor3, t.TextWrapped = name, size, color, false
	return t
end
local armyLevel = armyNumber("ArmyLevel", 26, 78, 6, 40, 30, Color3.new(1, 1, 1))
Theme.picture(armyPanel, "PocketIcon", "pouch", 24, UDim2.fromOffset(122, 9))
local armyPocket = armyNumber("PocketValue", 17, 150, 6, 66, 30, Color3.fromRGB(255, 224, 138))
local treasuryBack = make("Frame", { Name = "ArmyXp", Size = UDim2.fromOffset(128, 5), Position = UDim2.fromOffset(78, 39), BackgroundColor3 = Color3.new(1, 1, 1),
	BackgroundTransparency = 0.84, BorderSizePixel = 0 }, armyPanel)
treasuryBack:SetAttribute("ThemeRole", "deco")
make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, treasuryBack)
local treasuryFill = make("Frame", { Name = "Now", Size = UDim2.fromScale(0, 1), BackgroundColor3 = Color3.fromRGB(255, 211, 107), BorderSizePixel = 0 }, treasuryBack)
treasuryFill:SetAttribute("ThemeRole", "deco")
make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, treasuryFill)
local treasuryText = armyNumber("TreasuryValue", 12, 78, 46, 128, 16, Color3.fromRGB(214, 218, 224))

-- Что даст следующий уровень: открыть окно прокачки заранее, пока копится золото
local nextButton = nil

------------------------------------------------------------------
-- Состояние
------------------------------------------------------------------
local state = nil
local timeLeft = 0
local choiceLeft = 0

local placeChoice -- место окна выбора бойца, описано ниже
local refreshChoice -- объявлено ниже
local foldHeader = function() end -- телефон: открыли окно прокачки — раскрытая плашка хода сворачивается
local AUTO_CARD = { "левую", "среднюю", "правую" } -- какая карточка возьмётся сама (Army.weakest)
local previewOpen = false -- окно открыто заранее, без выбора
local unfolded = nil -- 2 на 2: уровень, на котором игрок после своего голоса снова открыл окно выбора
local waitInfo = nil -- 2 на 2: свой голос отдан, ждём напарника — вместо окна полоска (ArmyChoice.wait)
local sent = nil -- { level, index, at }: голос ушёл, а состояние с ним ещё не вернулось
local function sendChoice(index)
	if state and state.army and state.army.choice then
		ArmyChoiceEvent:FireServer(index, state.matchId, state.army.choice.level)
		SoundBank.ui("Buy")
		state.army.choice.myVote = index
		sent = { level = state.army.choice.level, index = index, at = os.clock() }
		unfolded = nil
		refreshChoice()
	end
end

-- Выбор решения и просмотр следующего уровня: окно рисует ArmyChoice, числа считает ArmyAdvice
local ArmyChoice = require(script.Parent:WaitForChild("ArmyChoice"))
local LiteMode = require(script.Parent:WaitForChild("LiteMode"))
local LevelOrb = require(script.Parent:WaitForChild("LevelOrb"))
local HintTip = require(script.Parent:WaitForChild("HintTip"))
local NewsQueue = require(script.Parent:WaitForChild("NewsQueue"))
-- Очки трёх шкал армии, свои и врага, на экране боя всё время
local score = require(script.Parent:WaitForChild("ArmyScore")).new(gui, Theme, Advice.scales(Army.newState(1)))
local function refreshScore()
	local a = state and state.army
	if a then
		score.set(Advice.scales(Advice.stateOf(a.level, a.pickLine), Advice.stateOf(state.enemyArmyLevel or 1, state.enemyPickLine)))
	end
end
-- Описания очков армий: наведение на компьютере, касание на телефоне
local ABOUT_SCALE = {
	damage = "Чем больше, тем сильнее наши войска бьют бойцов врага.",
	building = "Чем больше, тем быстрее наши войска ломают башни и ворота.",
	armor = "Гасит усиленный урон врага по нашим войскам.",
}
score.hints(HintTip, function(i)
	local a = state and state.army
	if not a then
		return nil
	end
	local s = Advice.scales(Advice.stateOf(a.level, a.pickLine), Advice.stateOf(state.enemyArmyLevel or 1, state.enemyPickLine))[i]
	return s.name, string.format("%s\nУ нас %d, у врага %d. Растёт с уровнем армии.", ABOUT_SCALE[s.key], s.mine, s.theirs)
end)
HintTip.attach(armyPanel, function()
	local a = state and state.army
	if not a then
		return nil
	end
	return "Армия, уровень " .. a.level, string.format("Золото в кармане: %d. Вернитесь на базу: золото само уйдёт в казну.\n%s", player:GetAttribute("Pocket") or 0,
		a.nextPrice and string.format("%s %d из %d. Нажмите, чтобы увидеть, что даст %d уровень.", state.allies and "В общей казне" or "В казне", a.treasury, a.nextPrice, a.level + 1) or "Это высший уровень армии.")
end, { mouse = true })
local choiceWindow = ArmyChoice.new(gui, {
	Theme = Theme,
	Stage = require(script.Parent:WaitForChild("CardStage")), -- живые сценки на карточках
	light = LiteMode.isOn,
	onPick = sendChoice,
	onClose = function()
		previewOpen = false
		refreshChoice()
	end,
	onUnfold = function()
		unfolded = state and state.army and state.army.choice and state.army.choice.level
		refreshChoice()
	end,
})
local choicePanel = choiceWindow.panel
CoreCorner.follow(choicePanel) -- и сам выбор, и просмотр, когда золота ещё не хватает

-- Полоска ожидания стоит строкой под плашкой хода; место и секунды обновляются каждый кадр
local function placeWait()
	choiceWindow.strip.Visible = waitInfo ~= nil
	if (player:GetAttribute("VoteStrip") == true) ~= (waitInfo ~= nil) then
		player:SetAttribute("VoteStrip", waitInfo ~= nil or nil) -- полоска ложится на надпись пушки (LaneDefenseUI)
	end
	UiFit.setSlot("vote", waitInfo and choiceWindow.STRIP_H or nil)
	if waitInfo then
		local y, x, w = UiFit.slotPlace(gui, "vote")
		waitInfo.left = math.ceil(choiceLeft)
		choiceWindow.wait(waitInfo, w or 620, x ~= nil or w ~= nil and w < 620) -- на планшете рядом с картой коротко, как на телефоне
		choiceWindow.strip.AnchorPoint = Vector2.new(x and 0 or 0.5, 0)
		choiceWindow.strip.Position = x and UDim2.fromOffset(x, y) or UDim2.new(0.5, 0, 0, y)
	end
end

-- Матч решён: идёт празднование (MatchOver) или он уже кончился. Карточки усиления его не закрывают (отчёт dot 366)
local function matchDone()
	return state.phase == "ended" or workspace:GetAttribute("MatchOver") == true
end

refreshChoice = function()
	local a = state and not matchDone() and state.army or nil
	local c = a and a.choice
	if not a or c or not a.nextPrice then
		previewOpen = false -- настоящий выбор важнее просмотра; на потолке смотреть нечего
	end
	-- у выбора армии идёт срок, а умение подождёт: пока выбор открыт, окно умений не появляется (SkillsUI).
	-- В 2 на 2 выбор открыт и после своего голоса, пока решает напарник: голос ещё можно сменить.
	player:SetAttribute("ArmyChoosing", c ~= nil or nil)
	if c and not c.myVote and sent and sent.level == c.level and os.clock() - sent.at < 1 then
		c.myVote = sent.index -- состояние вышло с сервера раньше, чем туда дошёл голос: окно не мигает
	end
	local mate = c and c.mate
	local option = c and c.myVote and Config.Army.levels[c.level].options[c.myVote]
	local short, long = nil, nil
	if mate then
		short, long = ArmyAdvice.contest(c.myGiven or 0, mate.given or 0)
	end
	waitInfo = option and mate and not mate.vote and unfolded ~= c.level and { icon = option.icon, name = option.name, short = short, long = long } or nil
	placeWait()
	local open = (c ~= nil or previewOpen) and not waitInfo
	-- карточки решения на экране, срок идёт: большая карта закрывается и ждёт (BattleMap)
	player:SetAttribute("ArmyCards", c ~= nil and open or nil)
	if not open then
		if waitInfo then
			gui.Enabled = true
		end
		choicePanel.Visible = false
		if not a then
			choiceWindow.clear()
		end
		return
	end
	if c and not gui.Enabled then
		-- выбор бойца важнее всего: если окно боя выключил другой скрипт (например, остался признак
		-- «на своей базе» после переноса в матч), включаем его обратно — иначе армия выбирает сама
		gui.Enabled = true
	end
	local level = c and c.level or a.level + 1
	local enemy = state.enemyArmyLevel and state.enemyPickLine and Advice.stateOf(state.enemyArmyLevel, state.enemyPickLine) or nil
	local view = Advice.view(level, Advice.stateOf(a.level, a.pickLine), enemy, state.enemyTowers)
	choiceWindow.show({
		preview = c == nil,
		level = level,
		ask = Config.Army.levels[level].ask,
		scales = view.scales, options = view.options,
		-- с напарником важнее, чьё решение возьмут, и знать это надо до выбора (отчёт dot 368); очки врага видны на шкалах
		focus = long or view.focus,
		mateVote = mate and mate.vote,
		side = state.side,
		myVote = c and c.myVote,
		foot = c and ((mate and "Не выберете — решит напарник, без него усилим слабое место." or "Не выберете — усилим ваше слабое место.") .. (isTouch() and "" or " Клавиши 1, 2 и 3."))
			or "Выбор откроется, когда казна наберёт нужное золото.",
	})
	if c == nil then
		choiceWindow.setClock(string.format("%s %d из %d", state.allies and "В общей казне" or "В казне", a.treasury, a.nextPrice))
	end
	placeChoice()
	choicePanel.Visible = true
end

local function togglePreview()
	local a = state and state.army
	if a and a.choice and a.choice.mate and a.choice.myVote and not matchDone() then
		unfolded = waitInfo and a.choice.level or nil -- 2 на 2: развернуть полоску ожидания или свернуть обратно
		refreshChoice()
		return
	end
	if not a or a.choice or not a.nextPrice or matchDone() then
		return
	end
	previewOpen = not previewOpen
	refreshChoice()
	foldHeader()
end
local armyTap = make("TextButton", { Name = "ArmyTap", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Text = "", ZIndex = 4 }, armyPanel)
armyTap:SetAttribute("NoTheme", true)
armyTap.MouseButton1Click:Connect(togglePreview)
-- на телефоне — кнопка внутри раскрытых подробностей хода
nextButton = button(header, "", UDim2.new(1, -16, 0, 30), UDim2.new(0, 8, 1, -6), Color3.fromRGB(70, 110, 200), togglePreview)
nextButton.Name = "ArmyNext"
nextButton.AnchorPoint = Vector2.new(0, 1)
local function towerLine(title, towers)
	if not towers then
		return ""
	end
	local parts = {}
	for place = 1, 3 do
		local t = towers[Config.lanePlace(place, state and state.side)] or 0
		table.insert(parts, Config.LaneShort[place] .. " " .. (t <= 0 and "пала" or (math.floor(t * 100) .. "%")))
	end
	return title .. ": " .. table.concat(parts, " ")
end

local headerOpenNow = function() return true end -- на телефоне панели армии нет (армия строкой в плашке)
local compactNow = function() return false end
local headerOpenOnPhone = function() return false end
-- строки башен; на телефоне ещё и армия строкой (панели армии там нет: она ложилась на кнопки боя)
local function refreshTowers()
	local s = state
	if not s or not s.myTowers then
		towersText.Text = ""
		return
	end
	local mine, enemy = towerLine("Ваши башни", s.myTowers), towerLine("Башни врага", s.enemyTowers)
	local a = s.army
	local armyLine = ""
	if a then
		armyLine = string.format("Армия %d ур. · +%d%%", a.level, math.floor((a.power - 1) * 100 + 0.5))
		if s.enemyArmyLevel then
			armyLine ..= string.format(" · у врага %d", s.enemyArmyLevel)
		end
		armyLine ..= a.nextPrice and string.format(" · казна %d/%d", a.treasury, a.nextPrice) or (" · казна " .. a.treasury)
		armyLine ..= "\n"
	end
	towersText.Text = armyLine .. mine .. "\n" .. enemy
end
local function refreshArmy()
	local a = state and state.army
	armyPanel.Visible = a ~= nil and state.phase ~= "ended" and headerOpenNow()
	if not a then
		nextButton.Visible = false
		return
	end
	if state.matchId == flashMatch and flashLevel and a.level > flashLevel then
		armyFlash = os.clock() + ARMY_FLASH
	end
	flashMatch, flashLevel = state.matchId, a.level
	armyLevel.Text = tostring(a.level)
	nextButton.Visible = a.nextPrice ~= nil and compactNow() and headerOpenOnPhone()
	nextButton.Text = string.format("Что даст %d уровень", a.level + 1)
	if a.nextPrice then
		treasuryFill.Size = UDim2.fromScale(math.clamp(a.treasury / a.nextPrice, 0, 1), 1)
		treasuryText.Text = string.format("%d / %d", a.treasury, a.nextPrice)
	else
		treasuryFill.Size = UDim2.fromScale(1, 1)
		treasuryText.Text = "высший уровень"
	end
end

local function refreshPocket()
	armyPocket.Text = tostring(player:GetAttribute("Pocket") or 0)
end
player:GetAttributeChangedSignal("Pocket"):Connect(refreshPocket)
refreshPocket()

-- Клавиши 1, 2 и 3 выбирают решение, пока открыт выбор; T — посмотреть следующий уровень заранее
game:GetService("UserInputService").InputBegan:Connect(function(input, processed)
	if processed then
		return
	end
	if input.KeyCode == Enum.KeyCode.T then
		if not previewOpen and (player:GetAttribute("ShopOpen") or player:GetAttribute("SkillWindow")) then
			return -- открыта лавка или окно способности: просмотр лёг бы поверх (отчёт dot 388)
		end
		togglePreview()
		return
	end
	if not choicePanel.Visible or previewOpen then
		return
	end
	if input.KeyCode == Enum.KeyCode.One then
		sendChoice(1)
	elseif input.KeyCode == Enum.KeyCode.Two then
		sendChoice(2)
	elseif input.KeyCode == Enum.KeyCode.Three then
		sendChoice(3)
	end
end)

------------------------------------------------------------------
-- Выбор расы: карточки над кнопкой «Начать матч», видны только между матчами
------------------------------------------------------------------
-- на компьютере все расы в один ряд: под ними помещается выбор режима до кнопки обучения
local CARD_W, CARD_H, CARD_GAP, CARD_COLS = 200, 118, 10, 4
local RACE_TOP = 54 -- строка заголовка панели рас: «Выберите расу» и кнопка «Статистика» под палец
local cardRows = math.ceil(#Races.Order / CARD_COLS)
local racePanel = make("Frame", {
	Name = "RacePanel",
	Size = UDim2.fromOffset(CARD_COLS * CARD_W + (CARD_COLS - 1) * CARD_GAP + 20, cardRows * (CARD_H + CARD_GAP) + RACE_TOP),
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 0.5, -36),
	BackgroundColor3 = Color3.fromRGB(25, 25, 35),
	BackgroundTransparency = 0.15,
}, gui)
CoreCorner.follow(racePanel)
for _, attribute in ipairs({ "ShopOpen", "SkillWindow" }) do -- окна боя
	CoreCorner.followAttribute(player, attribute)
end
corner(racePanel)
local raceTitle = label(racePanel, "Выберите замок", UDim2.new(1, -20, 0, 26), UDim2.fromOffset(10, 14))
raceTitle.TextSize = 18
raceTitle.TextXAlignment = Enum.TextXAlignment.Center
-- «Статистика» игрока (окно StatsUI) — в углу панели выбора расы: в лобби на телефоне и на компьютере
local statsButton = button(racePanel, "Статистика", UDim2.fromOffset(116, 50), UDim2.new(1, -118, 0, 2), Color3.fromRGB(92, 78, 140), function() end)
statsButton.Name = "StatsButton"
statsButton.Activated:Connect(function()
	local stats = player.PlayerGui:FindFirstChild("Stats")
	local openEvent = stats and stats:FindFirstChild("Open")
	if openEvent then
		openEvent:Fire()
	end
end)
statsButton.TextSize = 14
-- закрыть панель «Перед боем» (выбор замка, класса и режима): лобби снова чистое
local closePanel -- объявлено ниже
local reopenPanel
local closeButton = button(racePanel, "X", UDim2.fromOffset(52, 50), UDim2.fromOffset(2, 2), Color3.fromRGB(110, 70, 64), function()
	if closePanel then
		closePanel()
	end
end)
closeButton.Name = "ClosePanel"
closeButton.TextSize = 18

local selectedRace = player:GetAttribute("Race")
if not Races.isValid(selectedRace) then
	selectedRace = Races.Default
end
local raceChosen = false -- игрок сам нажал карточку: только такой выбор уходит на сервер
local raceCards = {}
local cardList = {} -- карточки по порядку: на телефоне они перекладываются в 2 колонки

local function refreshRaceCards()
	for id, card in pairs(raceCards) do
		local chosen = id == selectedRace
		card.stroke.Thickness = chosen and 2 or 1
		card.stroke.Color = chosen and Glass.MINT or Color3.new(1, 1, 1)
		card.stroke.Transparency = chosen and 0 or 0.85
		card.frame.BackgroundTransparency = chosen and 0.05 or 0.35
	end
end

-- Серверу говорим только то, что игрок выбрал сам. Раса по умолчанию, отправленная до загрузки профиля,
-- затёрла бы сохранённую (отчёт dot 117)
local function sendRace()
	if raceChosen then
		ChooseRaceEvent:FireServer(selectedRace)
	end
end

local function chooseRace(id)
	selectedRace, raceChosen = id, true
	sendRace()
	refreshRaceCards()
end

for i, id in ipairs(Races.Order) do
	local race = Races.List[id]
	local frame = make("TextButton", {
		Size = UDim2.fromOffset(CARD_W, CARD_H),
		Position = UDim2.fromOffset(10 + ((i - 1) % CARD_COLS) * (CARD_W + CARD_GAP), RACE_TOP + math.floor((i - 1) / CARD_COLS) * (CARD_H + CARD_GAP)),
		BackgroundColor3 = rgb(race.color):Lerp(Glass.DARK, 0.72),
		Text = "",
		AutoButtonColor = true,
	}, racePanel)
	frame:SetAttribute("OwnColor", true) -- тон карточки = цвет расы
	corner(frame)
	local stroke = make("UIStroke", { ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, frame)
	make("Frame", {
		Size = UDim2.new(1, -24, 0, 3),
		Position = UDim2.fromOffset(12, 8),
		BackgroundColor3 = rgb(race.color),
		BorderSizePixel = 0,
	}, frame)
	local nameLabel = label(frame, race.name, UDim2.new(1, -16, 0, 22), UDim2.fromOffset(8, 18))
	nameLabel.TextSize = 16
	local tagline = label(frame, race.tagline, UDim2.new(1, -16, 0, 72), UDim2.fromOffset(8, 42))
	tagline.Font = Enum.Font.Gotham
	tagline.TextSize = 13
	tagline.TextYAlignment = Enum.TextYAlignment.Top
	tagline.TextColor3 = Color3.fromRGB(225, 225, 230)
	frame.MouseButton1Click:Connect(function()
		chooseRace(id)
	end)
	raceCards[id] = { frame = frame, stroke = stroke, tagline = tagline, name = nameLabel, race = race }
	table.insert(cardList, frame)
end
refreshRaceCards()
-- профиль загрузился позже интерфейса: показываем замок, выбранный в прошлый раз
player:GetAttributeChangedSignal("Race"):Connect(function()
	local race = player:GetAttribute("Race")
	if Races.isValid(race) and race ~= selectedRace then
		selectedRace, raceChosen = race, false
		refreshRaceCards()
	end
end)

-- Лобби: бой с ботом или с другим игроком. Арена на сервере одна, поэтому есть очередь.
local lobby = { status = "idle" }
local layoutHeader -- раскладка под маленький экран, объявлена ниже
local headerOpenedAt = 0 -- когда на телефоне раскрыли плашку хода
local inMatch = false -- идёт ли у этого игрока матч (обновляется по состоянию с сервера)

-- Выбор режима: четыре карточки (1 против бота, 1 на 1, 2 на 2, 2 против 2 ботов), сложность бота,
-- строка поиска и «Отмена». Сам экран собирает модуль ModeSelect, здесь только когда его показывать.
-- Каждый матч идёт в своей комнате (отдельном сервере); в комнате вместо выбора — «ждём игроков» и «В лобби».
local Modes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Modes"))
local ModeSelect = require(script.Parent:WaitForChild("ModeSelect"))
local IN_ROOM = workspace:GetAttribute("MatchRoom") == true
-- Друзья и группа: окно со списком игроков сервера и всплывающие приглашения (модуль Friends)
local Friends = require(script.Parent:WaitForChild("Friends"))
local friends = Friends.new({
	fire = function(...)
		LobbyEvent:FireServer(...)
	end,
})
local playBots -- объявлено ниже
local askedAt = -math.huge -- когда нажали «Найти бой», «Начать» или «Играть с ботом»: ответ сервера ещё в пути
local modeSelect = ModeSelect.new(gui, {
	Config = Config,
	Modes = Modes,
	onPick = function(modeId, difficulty)
		sendRace()
		askedAt = os.clock()
		LobbyEvent:FireServer("mode", modeId, difficulty)
	end,
	onCancel = function()
		LobbyEvent:FireServer("cancel")
	end,
	onLobby = function()
		LobbyEvent:FireServer("toLobby")
	end,
	onBots = function(modeId, difficulty)
		playBots(modeId, difficulty)
	end,
	onAgain = function()
		LobbyEvent:FireServer("again")
	end,
	onFriends = function()
		friends:open()
	end,
	onPartyMode = function(modeId, difficulty)
		LobbyEvent:FireServer("partyMode", modeId, difficulty)
	end,
	onStart = function(difficulty)
		sendRace()
		askedAt = os.clock()
		LobbyEvent:FireServer("start", difficulty)
	end,
	onReady = function(ready)
		sendRace() -- раса напарника тоже должна быть на сервере до старта
		LobbyEvent:FireServer("ready", ready)
	end,
	onRotate = function()
		LobbyEvent:FireServer("partyRotate")
	end,
})

-- «Друзья» в лобби: всегда под рукой (на телефоне в нижнем ряду на месте «Класса», пока панель закрыта)
local friendsLobbyButton = button(gui, "Друзья", UDim2.fromOffset(200, 44), UDim2.new(0.5, -100, 1, -60), Color3.fromRGB(92, 78, 140), function()
	friends:open()
end)
friendsLobbyButton.Name = "LobbyFriendsButton"
friendsLobbyButton.TextSize = 16

-- Панель «Перед боем» закрыли крестиком, а круг или режим группы ещё в силе: кнопка возвращает её (отчёт dot 115)
local prepareButton = button(gui, "Подготовка", UDim2.fromOffset(240, 48), UDim2.new(0.5, -120, 1, -120), Color3.fromRGB(46, 125, 70), function()
	reopenPanel()
end)
prepareButton.Name = "PrepareButton"
prepareButton.TextSize = 16
prepareButton.Visible = false
prepareButton.ZIndex = 0 -- под окном «Друзья и группа»

------------------------------------------------------------------
-- Зоны старта в замке-лобби и панель «Перед боем»
------------------------------------------------------------------
-- Встал в круг режима (Visuals/LobbyCastle, детали LobbyZone) — открывается панель: выбор замка
-- (карточки рас), класса (SkillsUI) и «Найти бой». Вышел из круга — панель закрывается, а начатый
-- там одиночный поиск отменяется. Своя метка у игрока (не уходит на сервер) LobbyPanel:
--   "zone"  — стоит в круге, "party" — лидер группы выбрал режим, нужно нажать «Готов»,
--   "home"  — нажал «Мой замок»: перед входом выбирает, какой замок строить (HomeBaseUI)
-- По ней SkillsUI показывает «Класс», а HomeBaseUI — «Войти в замок».
local zoneParts = {}
local zoneMode = nil -- режим круга, в котором стоит герой
local closedFor = nil -- панель закрыта крестиком: не открываем снова, пока не выйдет из этого круга (или режима группы)
local function findZones()
	local castle = workspace:FindFirstChild("LobbyCastle")
	local folder = castle and castle:FindFirstChild("Zones")
	if not folder then
		return false
	end
	table.clear(zoneParts)
	for _, d in ipairs(folder:GetChildren()) do
		if d.Name == "LobbyZone" and d:GetAttribute("Mode") then
			table.insert(zoneParts, d)
		end
	end
	return #zoneParts > 0
end
local function zoneAt(pos)
	for _, z in ipairs(zoneParts) do
		if z.Parent then
			local d = pos - z.Position
			local r = (z:GetAttribute("Radius") or 6) + 0.5
			if d.X * d.X + d.Z * d.Z <= r * r and d.Y > -2 and d.Y < 8 then
				return z:GetAttribute("Mode")
			end
		end
	end
	return nil
end
local modeFrame = modeSelect.frame

-- Выход из матча: первое нажатие спрашивает, второе (в течение 6 с) подтверждает.
-- Считаем нажатия, а не время процессора: на медленном компьютере os.clock шёл быстрее и подтверждение гасло за секунду.
local leaveArmed = false
local leaveSeq = 0
local leaveButton
-- Вопрос не длиннее обычной надписи: иначе он вылезает за края кнопки. Что нужно нажать ещё раз, видно по красному цвету.
local LEAVE_COLOR = Color3.fromRGB(90, 60, 60)
local function armLeave(on)
	leaveArmed = on
	leaveButton:SetAttribute("Selected", on or nil) -- тема закрасит кнопку целиком, а не одну плитку под иконкой
	leaveButton.BackgroundColor3 = on and Color3.fromRGB(200, 50, 50) or LEAVE_COLOR
	leaveButton.Text = on and "Точно выйти?" or "Выйти из матча"
end
leaveButton = button(gui, "Выйти из матча", UDim2.fromOffset(190, 30), UDim2.new(1, -200, 1, -40), LEAVE_COLOR, function()
	leaveSeq += 1
	if leaveArmed then
		armLeave(false)
		LobbyEvent:FireServer("leave", state and state.matchId)
	else
		armLeave(true)
		headerOpenedAt = os.clock() -- плашка телефона не свернётся, пока игрок решает
		local my = leaveSeq
		task.delay(6, function()
			if leaveSeq == my then
				armLeave(false)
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
local HEADER_OPEN_TIME = 8 -- раскрытая плашка телефона сворачивается сама
local COL_X = 2 * CARD_W + CARD_GAP + 20 + 12 -- правый столбик кнопок в рамке лобби

local headerTap = make("TextButton", {
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	Text = "",
	ZIndex = 5,
	Visible = false,
}, header)
headerTap.Activated:Connect(function()
	headerOpen = not headerOpen
	headerOpenedAt = os.clock()
	layoutHeader()
	refreshArmy()
end)
headerOpenNow = function()
	return not compact
end
compactNow = function()
	return compact
end
headerOpenOnPhone = function()
	return headerOpen
end
foldHeader = function()
	if compact and headerOpen then
		headerOpen = false
		layoutHeader()
	end
end

-- «Выйти из матча»: на компьютере над мини-картой и графиком (правый нижний угол, BattleMap), на планшете
-- справа сверху, на телефоне — внутри раскрытой плашки хода (касание по плашке), чтобы не задеть случайно:
-- внизу справа на телефоне прыжок и кнопки боя
-- «Графика» на телефоне тоже здесь (LiteMode прячет свою кнопку на маленьком экране)
local graphicsButton = button(header, "", UDim2.fromOffset(150, 44), UDim2.new(0, 8, 1, -6), Color3.fromRGB(60, 60, 75), function() end)
graphicsButton.Name = "Graphics"
graphicsButton.AnchorPoint = Vector2.new(0, 1)
graphicsButton.TextSize = 13
graphicsButton.ZIndex = 6
graphicsButton.Visible = false
graphicsButton.TextWrapped = true
LiteMode.bind(graphicsButton, "\n")

local function placeLeave()
	graphicsButton.Visible = compact and inMatch and headerOpen
	if compact then
		leaveButton.Parent = header
		leaveButton.AnchorPoint = Vector2.new(1, 1)
		leaveButton.Position = UDim2.new(1, -8, 1, -6)
		leaveButton.ZIndex = 6 -- над касанием плашки
		leaveButton.Visible = inMatch and headerOpen
		-- кнопка прокачки: строкой над «Графикой» и «Выйти»
		nextButton.Parent = header
		nextButton.ZIndex = 6
		nextButton.Position, nextButton.Size = UDim2.new(0, 8, 1, -56), UDim2.new(1, -16, 0, 44)
		return
	end
	leaveButton.Parent = gui
	leaveButton.ZIndex = 1
	leaveButton.Size = UDim2.fromOffset(190, UiFit.isTouch() and 44 or 34)
	leaveButton.Visible = inMatch
	if UiFit.isTouch() then
		leaveButton.AnchorPoint = Vector2.new(1, 0)
		leaveButton.Position = UDim2.new(1, -10, 0, 116)
	else
		-- снизу вверх отступ 10, ряды слотов и магазина по 44 с зазором 6, карта 157 (UiFit.miniMap), зазор 6
		leaveButton.AnchorPoint = Vector2.new(1, 1)
		leaveButton.Position = UDim2.new(1, -10, 1, -273)
	end
end

-- Телефон: у карты только кружок хода без плашки (ilias 27.12.2026: плашка с числами перекрывала экран), в передышку рядом
-- секунды. Уровень армии — золотым кругом под очками (дуга — казна), золото в кармане — у кнопки магазина (ShopUI).
-- Остальное (башни, армия, «бот вместо игрока», «Графика», «Выйти») — по касанию кружка.
local GOLD_ARC = { Color3.fromRGB(255, 236, 170), Color3.fromRGB(255, 184, 77) }
local armyOrb = LevelOrb.new(gui, Theme, { name = "ArmyOrb", glow = Color3.fromRGB(255, 190, 80), color = function(u)
	return GOLD_ARC[1]:Lerp(GOLD_ARC[2], u)
end })
armyOrb.frame.Visible = false
local function orbWord(name, size, color)
	local t = make("TextLabel", { Name = name, BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextSize = size, TextColor3 = color, TextXAlignment = Enum.TextXAlignment.Left,
		TextStrokeColor3 = Color3.fromRGB(11, 15, 18), TextStrokeTransparency = 0.35, Text = "", Visible = false }, gui)
	t:SetAttribute("ThemeRole", "deco")
	return t
end
local armyWord, armyNeed = orbWord("ArmyWord", 13, Color3.new(1, 1, 1)), orbWord("ArmyNeed", 12, Color3.fromRGB(255, 224, 138))
armyWord.Text = "Армия"
armyOrb.frame.Activated:Connect(function(input)
	if not UiFit.isGestureInput(input) then
		togglePreview()
	end
end)
local function layoutArmyOrb(on)
	local a = state and state.army
	on = on and a ~= nil and not (player:GetAttribute("Gunner") ~= nil and UiFit.phoneTop(gui).army.yields)
	armyOrb.frame.Visible, armyWord.Visible, armyNeed.Visible = on, on, on
	if on then
		local t = UiFit.phoneTop(gui).army
		armyOrb.size(t.size)
		armyOrb.frame.Position = UDim2.fromOffset(t.x + t.size / 2, t.y + t.size / 2)
		armyOrb.write(a.level, nil, nil, 0)
		armyWord.Position, armyWord.Size = UDim2.fromOffset(t.x + t.size + 7, t.y + 6), UDim2.fromOffset(t.w - t.size - 7, 16)
		armyNeed.Position, armyNeed.Size = UDim2.fromOffset(t.x + t.size + 7, t.y + 22), UDim2.fromOffset(t.w - t.size - 7, 15)
		armyNeed.Text = a.nextPrice and string.format("%d / %d", a.treasury, a.nextPrice) or "максимум"
	end
end
-- Пора повышать армию (золота в казне и в кармане хватает или ждёт выбор) или уровень только что вырос: круг и панель мигают
RunService.RenderStepped:Connect(function()
	local a = state and state.army
	if not a then
		return
	end
	local now = os.clock()
	local up = now < armyFlash
	local ready = a.choice ~= nil or a.nextPrice ~= nil and a.treasury + (player:GetAttribute("Pocket") or 0) >= a.nextPrice
	if armyOrb.frame.Visible then
		armyOrb.step(now, { fill = a.nextPrice and math.clamp(a.treasury / a.nextPrice, 0, 1) or 1, lead = 0, beat = up and (armyFlash - now) / ARMY_FLASH or 0,
			count = (ready or up) and 1 or 0, lit = false, calm = LiteMode.isOn() })
	end
	if armyPanel.Visible then
		local pulse = 0.5 + 0.5 * math.sin(now * 5)
		armyGlow.Transparency = (ready or up) and 0.9 - 0.8 * pulse or 1
		armyPanel.BackgroundColor3 = Color3.fromRGB(11, 15, 18):Lerp(Color3.fromRGB(255, 190, 80), (ready or up) and 0.35 * pulse or 0)
	end
end)
local plateShown = nil
local function showPlate(on) -- тёмная плашка только у раскрытых подробностей и под новостью
	local edge = header:FindFirstChildOfClass("UIStroke")
	if plateShown ~= on or edge and edge.Enabled ~= on then
		plateShown = on
		header.BackgroundTransparency = on and 0.2 or 1
		if edge then
			edge.Enabled = on
		end
	end
end
local chips = {}
for i, c in ipairs({ { "Time" } }) do
	local value = label(header, "", UDim2.fromOffset(40, 30), UDim2.fromOffset(0, 0))
	value.Name = "Chip" .. c[1]
	value.TextSize = 14
	value.ZIndex = 2
	value.TextXAlignment = Enum.TextXAlignment.Left
	value.Visible = false
	value.TextStrokeTransparency = 0.4
	chips[i] = { value = value, color = value.TextColor3 }
end
-- соперник вышел, за него играет бот: метка стоит, пока это так, а не только пока идёт новость (отчёт dot 285)
local botChip = label(header, "бот", UDim2.fromOffset(30, 30), UDim2.fromOffset(0, 0))
botChip.Name, botChip.TextSize, botChip.ZIndex, botChip.Visible = "ChipBot", 14, 2, false
botChip.TextXAlignment = Enum.TextXAlignment.Left
botChip.TextColor3 = Color3.fromRGB(255, 130, 115)
local function chipTexts()
	return { state and state.phase == "pause" and timeLeft > 0 and math.ceil(timeLeft) .. " с" or "" }
end
-- Показать или спрятать числа с иконками; возвращает ширину плашки
local function layoutChips(show)
	local texts = chipTexts()
	local x = 6
	turnSmall.frame.Visible = show and state ~= nil and state.turn ~= nil
	turnSmall.frame.Position = UDim2.fromOffset(x - 4, 1)
	if turnSmall.frame.Visible then
		x += SMALL_TURN_W
	end
	for i, c in ipairs(chips) do
		local on = show and texts[i] ~= ""
		c.value.Visible = on
		if on then
			c.value.Text = texts[i]
			local w = math.ceil(utf8.len(c.value.Text) * 9) + 2
			c.value.Position, c.value.Size = UDim2.fromOffset(x, 0), UDim2.fromOffset(w, 30)
			x += w + 6
		end
	end
	-- берсерк: на телефоне слова у хода не видно, пока плашка свёрнута, поэтому время красное
	chips[1].value.TextColor3 = state and state.berserk and BERSERK_COLOR or chips[1].color
	botChip.Visible = show and state ~= nil and state.enemyStandIn == true
	if botChip.Visible then
		botChip.Position = UDim2.fromOffset(x, 0)
		x += 36
	end
	return x
end

-- Сообщения боя идут по очереди (NewsQueue): каждое видно хотя бы несколько секунд, важное вперёд.
-- На телефоне сообщение стоит на месте золота и казны, время хода остаётся видно.
local news = NewsQueue.new()
local NOTICE_TIME = 5 -- телефон; на компьютере MESSAGE_TIME
local noticeText, noticeUntil = "", -math.huge
-- Компьютер: сообщение боя видно 8 с под кружком хода, потом пропадает. Мышь на кружке показывает его снова.
local MESSAGE_TIME = 8
local messageUntil, messageShown = -math.huge, false
-- Часы новостей. На телефоне окна решения по армии и способности закрывают строку сообщений: пока они открыты, часы стоят,
-- и новость дочитывают после него (проверка в Studio, сборка 7c7a508).
local newsPaused, pausedAt = 0, nil
local function newsClock()
	local now = os.clock()
	-- лавка гоблина закрывает сообщения и на телефоне, и на компьютере (отчёт dot 376)
	local hidden = compact and (choicePanel.Visible or player:GetAttribute("SkillWindow") == true) or player:GetAttribute("ShopOpen") == true
	if hidden and not pausedAt then
		pausedAt = now
	elseif not hidden and pausedAt then
		newsPaused += now - pausedAt
		pausedAt = nil
	end
	return (pausedAt or now) - newsPaused
end
local scoresCovered = false
local function placeScores() -- раскрытая плашка закрывает карту и всё под ней
	local scored = inMatch and state ~= nil and state.army ~= nil
	score.layout(scored and not headerOpen and not scoresCovered and "row" or nil, UiFit.phoneTop(gui).scores)
end
local function layoutPhoneLine()
	local notice = newsClock() < noticeUntil
	if (player:GetAttribute("BattleNotice") == true) ~= notice then
		player:SetAttribute("BattleNotice", notice or nil) -- на самом узком экране сообщение ложится на место магазина (ShopUI)
	end
	local w = layoutChips(not headerOpen)
	headerText.Visible = headerOpen or notice
	showPlate(headerOpen or notice)
	layoutArmyOrb(inMatch and not headerOpen)
	-- самый низкий экран: строка вожака и подсказка лагеря вместе достают до очков армий, очки на эти секунды уходят
	local phone = UiFit.phoneTop(gui)
	local covered = phone.low and select(1, UiFit.slotPlace(gui)) > phone.scores.y or false
	if covered ~= scoresCovered then
		scoresCovered = covered
		placeScores()
	end
	if not headerOpen then
		local top = UiFit.phoneTop(gui)
		header.Size = UDim2.fromOffset(notice and top.notice.w or w, top.header.h)
		if notice then
			-- сообщение целиком: в строку крупно, длинное в две строки помельче (снимок с телефона: обрывалось на полуслове)
			local room = top.notice.w - w - 8
			local long = UiFit.textLines(noticeText, room, 14) > 1
			if long and UiFit.textLines(noticeText, room, 11) > 2 then
				layoutChips(false) -- самый узкий экран и длинная новость: ей нужна вся строка
				w, room = 8, top.notice.w - 16
			end
			headerText.TextScaled, headerText.TextWrapped = false, true
			headerText.TextSize = long and 11 or 14
			headerText.Size, headerText.Position = UDim2.new(0, room, 1, -2), UDim2.fromOffset(w, 1)
		end
	end
end

local function messageOpen()
	return messageText.Text ~= "" and newsClock() < messageUntil
end
layoutHeader = function()
	placeLeave()
	header:SetAttribute("Open", compact and headerOpen and inMatch or nil) -- телефон: подсказки урока ждут, пока её свернут
	turnBig.frame.Visible = not compact and inMatch
	messageShown = not compact and inMatch and messageOpen()
	newsLine.Visible = messageShown
	refreshScore()
	local scored = inMatch and state ~= nil and state.army ~= nil
	if compact then
		placeScores()
	else
		score.layout(scored and "wide" or nil, { d = TURN_D, y = TURN_Y })
	end
	if not compact then
		-- компьютер и планшет: плашки нет, только кружок хода, а под ним на несколько секунд новость
		header.Visible = false
		layoutArmyOrb(false)
		UiFit.headerBottom = TURN_Y + TURN_D
		if messageShown then
			local w = math.min(560, UiFit.area(gui).X - 40)
			local h = UiFit.textLines(messageText.Text, w, newsLine.TextSize) * 18 + 2
			newsLine.Text, newsLine.Size = messageText.Text, UDim2.fromOffset(w, h)
			UiFit.headerBottom += 5 + h
		end
		return
	end
	header.Visible = inMatch
	UiFit.headerBottom = UiFit.phoneTop(gui).header.y + UiFit.phoneTop(gui).header.h
	-- свёрнутая плашка — маленькая, с иконками, у мини-карты (UiFit.phoneTop); касание раскрывает её:
	-- ход, армия, башни, сообщение и внизу «Графика» и «Выйти из матча»
	local top = UiFit.phoneTop(gui)
	local open = headerOpen
	header.AnchorPoint = Vector2.zero
	if open then
		-- раскрытая плашка левее столбика умений: кнопки боя справа остаются свободны
		header.Size = UDim2.fromOffset(top.headerOpen.w, 204)
		header.Position = UDim2.fromOffset(top.headerOpen.x, top.headerOpen.y)
	else
		header.Position = UDim2.fromOffset(top.header.x, top.header.y)
	end
	-- строка хода в раскрытой плашке; место и размер сообщения в свёрнутой ставит layoutPhoneLine
	headerText.TextScaled, headerText.TextSize = true, 16
	headerText.Size, headerText.Position = UDim2.new(1, -16, 0, 22), UDim2.new(0, 8, 0, 3)
	layoutPhoneLine()
	-- панели армии на телефоне нет: армия и башни — строками в раскрытой плашке
	towersText.Size, towersText.Position = UDim2.new(1, -16, 0, 48), UDim2.new(0, 8, 0, 26)
	towersText.TextWrapped = true
	towersText.TextYAlignment = Enum.TextYAlignment.Top
	towersText.TextSize = 12
	-- сообщение целиком: две строки, на самом узком экране плашка подрастает под третью
	local mw = header.Size.X.Offset - 16
	messageText.TextSize = UiFit.textLines(messageText.Text, mw, 12) > 2 and 11 or 12
	local more = open and math.max(0, UiFit.textLines(messageText.Text, mw, messageText.TextSize) - 2) * 14 or 0
	messageText.Size, messageText.Position = UDim2.new(1, -16, 0, 30 + more), UDim2.new(0, 8, 0, 74)
	if more > 0 then
		header.Size = UDim2.fromOffset(top.headerOpen.w, 204 + more)
	end
	towersText.Visible = open
	messageText.Visible = open
	headerTap.Visible = true
	-- «Графика» и «Выйти» поровну на ширину плашки
	local bw = math.min(170, math.floor((header.Size.X.Offset - 24) / 2))
	graphicsButton.Size = UDim2.fromOffset(bw, 44)
	leaveButton.Size = UDim2.fromOffset(bw, 44)
	refreshTowers()
	refreshArmy()
end
-- новое сообщение на телефоне показываем раскрытым 6 секунд (оно заходит на умения справа), потом плашка
-- сворачивается сама; касание раскрывает и сворачивает её
-- Новое сообщение боя: на компьютере плашка его показывает как обычно. На телефоне плашка сама не
-- раскрывается: 5 с сообщение идёт на месте чисел, касание открывает подробности.
local function stepNews()
	local now = newsClock()
	local shown, fresh = news.step(now, compact and NOTICE_TIME or MESSAGE_TIME)
	if fresh then
		messageText.Text = shown.text
		noticeText, noticeUntil = shown.text, now + NOTICE_TIME
		messageUntil = now + MESSAGE_TIME
		layoutHeader()
	end
end
-- Сервер шлёт состояние каждую секунду. news — последние сообщения с номерами { n, text, rank }: по номеру виден и повтор
-- того же текста, и два сообщения подряд. Без news — одна строка message, новость в ней только смена текста.
local lastMessage, lastNumber = "", 0
local function takeNews(s)
	local now = newsClock()
	if s.phase == "ended" then
		news.clear()
		lastMessage, lastNumber, noticeUntil = "", 0, -math.huge
		messageText.Text = s.message or ""
		return
	end
	if s.news then
		if #s.news > 0 and s.news[#s.news].n < lastNumber then
			lastNumber = 0 -- начался другой матч, счёт заново
		end
		for _, item in ipairs(s.news) do
			if item.n > lastNumber then
				lastNumber = item.n
				news.push(item.text, item.rank, now)
			end
		end
	elseif (s.message or "") ~= lastMessage then
		lastMessage = s.message or ""
		if lastMessage == "" then -- сообщение снято — в строке снова ход
			news.clear()
			noticeUntil, messageText.Text = -math.huge, ""
			layoutHeader()
		end
		news.push(lastMessage, nil, now)
	end
	stepNews()
end
turnBig.frame.MouseEnter:Connect(function() -- мышь на кружке: последняя новость ещё раз
	if not compact then
		messageUntil = newsClock() + MESSAGE_TIME
		layoutHeader()
	end
end)

local LOBBY_PARTS = { racePanel, modeFrame }
-- на телефоне карточки рас ниже (84): рамка лобби меньше уменьшается, и кнопки режимов и группы
-- остаются под палец даже на самом низком экране
local CARD_H_PHONE = 84
-- Надписи карточки расы. Если тема поставила справа герб (атрибут EmblemWidth), надписи уже на его ширину,
-- а вместо длинного описания короткое: длинное рядом с гербом не помещается.
local function layoutRaceCard(card)
	local ch = compact and CARD_H_PHONE or CARD_H
	local emblem = card.frame:GetAttribute("EmblemWidth") or 0
	local withEmblem = emblem > 0 and card.race.short ~= nil
	local right = withEmblem and emblem + 18 or 16
	local nameH = not withEmblem and 22 or compact and 28 or 52 -- рядом с гербом имя в две-три строки
	card.name.Size = UDim2.new(1, -right, 0, nameH)
	card.name.TextSize = withEmblem and 14 or 16
	card.name.TextYAlignment = withEmblem and Enum.TextYAlignment.Top or Enum.TextYAlignment.Center
	card.tagline.Text = withEmblem and card.race.short or card.race.tagline
	-- рядом с гербом описание прижато к низу карточки: имя сверху, описание снизу
	card.tagline.Position = UDim2.fromOffset(8, withEmblem and 46 or 42)
	card.tagline.Size = UDim2.new(1, -right, 0, ch - (withEmblem and 53 or 46))
	card.tagline.TextYAlignment = withEmblem and Enum.TextYAlignment.Bottom or Enum.TextYAlignment.Top
	card.tagline.TextSize = withEmblem and 12 or 13
	-- на телефоне описание было бы меньше 10 пикселей: там только герб и крупное имя (отчёт dot 110)
	card.tagline.Visible = not compact
	card.name.TextWrapped = true
	if compact then
		card.name.Size = UDim2.new(1, -right, 0, ch - 26)
		card.name.TextSize = 17
		card.name.TextYAlignment = Enum.TextYAlignment.Center
	end
end
for _, card in pairs(raceCards) do
	card.frame:GetAttributeChangedSignal("EmblemWidth"):Connect(function()
		layoutRaceCard(card)
	end)
end
local panelKind = nil -- что открыто: "zone", "party", "home" или nil (лобби чистое)
local function layoutLobby()
	local cols = compact and 2 or CARD_COLS
	local ch = compact and CARD_H_PHONE or CARD_H
	local rowsN = math.ceil(#cardList / cols)
	for i, frame in ipairs(cardList) do
		frame.Size = UDim2.fromOffset(CARD_W, ch)
		frame.Position = UDim2.fromOffset(10 + ((i - 1) % cols) * (CARD_W + CARD_GAP), RACE_TOP + math.floor((i - 1) / cols) * (ch + CARD_GAP))
	end
	for _, card in pairs(raceCards) do
		layoutRaceCard(card)
	end
	racePanel.Size = UDim2.fromOffset(cols * CARD_W + (cols - 1) * CARD_GAP + 20, rowsN * (ch + CARD_GAP) + RACE_TOP)
	modeSelect:layout(compact)
end

-- Где стоят панели. Панель «Перед боем» (зона или «Готов» в группе): замки слева, режим справа (телефон)
-- или замки по центру и режим под ними (компьютер). «Мой замок»: только замки. Панель закрыта: от
-- выбора режима остаётся одна строка состояния (поиск, группа) вверху по центру.
local function placeLobby()
	local withMode = panelKind == "zone" or panelKind == "party"
	local hasStatus = modeFrame.Size.Y.Offset > 0
	if compact then
		if panelKind then
			racePanel.Parent = lobbyBox
			racePanel.AnchorPoint = Vector2.zero
			racePanel.Position = UDim2.fromOffset(0, 0)
			if withMode then
				modeFrame.Parent = lobbyBox
				modeFrame.AnchorPoint = Vector2.zero
				modeFrame.Position = UDim2.fromOffset(COL_X, 0)
				lobbyBox.Size = UDim2.fromOffset(COL_X + 220, math.max(racePanel.Size.Y.Offset, modeFrame.Size.Y.Offset))
			else
				lobbyBox.Size = UDim2.fromOffset(racePanel.Size.X.Offset, racePanel.Size.Y.Offset)
			end
		end
		if not withMode then
			modeFrame.Parent = gui
			modeFrame.AnchorPoint = Vector2.new(0.5, 0)
			modeFrame.Position = UDim2.new(0.5, 0, 0, 6)
		end
	else
		racePanel.Parent = gui
		modeFrame.Parent = gui
		racePanel.AnchorPoint = Vector2.new(0.5, 1)
		racePanel.Position = UDim2.new(0.5, 0, 0.5, withMode and -60 or 60)
		if withMode then
			modeFrame.AnchorPoint = Vector2.new(0.5, 0)
			modeFrame.Position = UDim2.new(0.5, 0, 0.5, -50)
		else
			modeFrame.AnchorPoint = Vector2.new(0.5, 0)
			modeFrame.Position = UDim2.new(0.5, 0, 0, 12)
		end
	end
	modeFrame.Visible = modeFrame.Visible and (withMode or hasStatus)
end

-- рамка лобби: на экране целиком, внизу место под кнопку «Класс» (SkillsUI)
UiFit.fit(lobbyBox, { bottom = function()
	return UiFit.lobbyRowHeight(gui) - 4
end })

local function layoutAll()
	compact = UiFit.compact(gui)
	layoutLobby()
	layoutHeader()
	refreshArmy()
end

-- выбор бойца: на телефоне по центру экрана, целиком; под ним нажатия не проходят
local fitChoice = nil
local function choiceTop()
	return math.max(122, (UiFit.slotPlace(gui)) + 3)
end
placeChoice = function()
	choiceWindow.layout(UiFit.compact(gui))
	if UiFit.compact(gui) then
		if not fitChoice then
			fitChoice = UiFit.fit(choicePanel, { when = function()
				return UiFit.compact(gui)
			end })
		end
		fitChoice()
	else
		UiFit.scaleTo(choicePanel, 1)
		choicePanel.AnchorPoint = Vector2.new(0.5, 0)
		choicePanel.Position = UDim2.new(0.5, 0, 0, choicePanel.Visible and math.max(choicePanel.Position.Y.Offset, choiceTop()) or choiceTop())
	end
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeChoice)

local searchSince = nil -- с какого момента ищем соперников
local BOT_OFFER_AFTER = 30 -- через сколько секунд поиска снова показать режимы (можно выбрать бота)

local lastPanelZone = nil
local function myParty()
	return lobby.party
end

local wantsEasy = nil -- по профилю сначала предлагать Лёгкого бота; nil — профиль ещё не пришёл
local tooHard = false -- Лёгкий предложен из-за поражений подряд от Среднего

local function refreshLobby()
	-- в матч игрок входит с метки стороны, а первое состояние боя приходит через заставку: меню лобби прячем сразу
	-- (снимок из Studio: «Друзья» 14 с лежала на шаре уровня)
	local inMatch = inMatch or player:GetAttribute("MatchSide") ~= nil
	local queued = lobby.status == "queued"
	-- на своей базе или на Арене меню лобби не мешает: туда вернутся кнопкой «В лобби»
	local away = player:GetAttribute("InHomeBase") ~= nil or player:GetAttribute("InTrials") ~= nil
	local inRoom = IN_ROOM or lobby.room ~= nil
	local free = not inMatch and not queued and not away and lobby.status ~= "moving" and not inRoom
	local mode = Modes.get(lobby.mode)
	local searching = queued and not inMatch and mode ~= nil and mode.humans > 1
	if not searching then
		searchSince = nil
	elseif not searchSince then
		searchSince = os.clock()
	end
	local offerBot = searching and os.clock() - searchSince >= BOT_OFFER_AFTER
	-- что открыто: круг режима, «Готов» в группе или выбор замка перед входом в свой замок
	local party = myParty()
	-- закрытая крестиком панель «Готов» снова откроется, когда лидер выберет другой режим
	if closedFor and string.sub(closedFor, 1, 6) == "party:" and not (party and closedFor == "party:" .. tostring(party.mode)) then
		closedFor = nil
	end
	local kind = nil
	if not inMatch and not away and not inRoom then
		if free and zoneMode and closedFor ~= "zone:" .. zoneMode then
			kind = "zone"
		elseif free and party and not party.isLeader and party.mode and closedFor ~= "party:" .. party.mode then
			kind = "party"
		elseif player:GetAttribute("LobbyPanel") == "home" then
			kind = "home"
		end
	end
	panelKind = kind
	if player:GetAttribute("LobbyPanel") ~= kind then
		player:SetAttribute("LobbyPanel", kind) -- своя метка: SkillsUI показывает «Класс», HomeBaseUI — «Войти в замок»
	end
	racePanel.Visible = kind ~= nil
	modeSelect:refresh(lobby, { zone = zoneMode, panel = kind == "zone" or kind == "party", free = free, inMatch = inMatch, away = away, offerAgain = offerBot, easy = wantsEasy, tooHard = tooHard })
	placeLobby()
	-- рамка лобби ловит касания: она есть, только пока панель открыта
	lobbyBox.Visible = compact and kind ~= nil
	-- «Друзья» в лобби: на телефоне и планшете на месте «Класса», пока панель закрыта (в панели своя кнопка друзей)
	local row = UiFit.lobbyRow(gui)
	friendsLobbyButton.Visible = not inMatch and not away and not inRoom and not ((row or UiFit.isTouch()) and kind ~= nil)
	UiFit.iconButton(friendsLobbyButton, row and "friends" or nil, 16)
	if row then
		friendsLobbyButton.Position, friendsLobbyButton.Size = row.friends.position, row.friends.size
	else
		friendsLobbyButton.Position, friendsLobbyButton.Size = UDim2.new(0.5, -100, 1, -60), UDim2.fromOffset(200, 44)
	end
	-- «Подготовка»: панель закрыта крестиком, но бой ещё готовится
	local canReopen = kind == nil and free and closedFor ~= nil
		and (closedFor == "zone:" .. tostring(zoneMode) or (party ~= nil and not party.isLeader and closedFor == "party:" .. tostring(party.mode)))
	prepareButton.Visible = canReopen
	if canReopen then
		local ready = 0
		for _, m in ipairs(party and party.members or {}) do
			if m.leader or m.ready then
				ready += 1
			end
		end
		prepareButton.Text = party and string.format("Подготовка · готовы %d из %d", ready, #party.members) or "Подготовка"
	end
	placeLeave()
end

reopenPanel = function()
	closedFor = nil
	refreshLobby()
end

closePanel = function()
	if panelKind == "zone" and zoneMode then
		closedFor = "zone:" .. zoneMode
	elseif panelKind == "party" and lobby.party and lobby.party.mode then
		closedFor = "party:" .. lobby.party.mode
	end
	if player:GetAttribute("LobbyPanel") == "home" then
		player:SetAttribute("LobbyPanel", nil)
	end
	refreshLobby()
end

local cancelling = false -- вышли из круга во время поиска, ждём ответа сервера

-- Круг, в котором стоит герой: проверяем несколько раз в секунду
local function onZoneChanged(old, new)
	local party = lobby.party
	local lead = party == nil or party.isLeader
	if old then
		if closedFor == "zone:" .. old then
			closedFor = nil
		end
		-- вышел из круга: начатый там поиск отменяется (группу снимает только лидер)
		local q = lobby.status == "queued" and lobby.mode
		-- только что нажал и сразу вышел: ответа ещё нет, о заявке клиент не знает, а на сервере она уже
		-- есть — отменяем и её, иначе игрока вдруг унесёт в матч (отчёт dot 287)
		local justAsked = not inMatch and player:GetAttribute("MatchSide") == nil and os.clock() - askedAt < 5 -- начался матч: отменять уже нечего
		askedAt = -math.huge
		if lead and (justAsked or q and (q == old or (old == "bot" and q == "teambot"))) then
			LobbyEvent:FireServer("cancel")
			cancelling = true -- «остановлен» пишем только после ответа сервера: матч мог уже найтись (отчёт dot 124)
			modeSelect:flash("Вы вышли из круга. Отменяем поиск…")
		end
	end
	if new then
		SoundBank.ui("ShopOpen")
	end
	refreshLobby()
end
-- Лидер группы стоит в круге: режим группы — этот (остальные снова жмут «Готов»). Сверяем постоянно, а не
-- только при входе: группа могла собраться, когда лидер уже в круге, или заявка потерялась (отчёт dot 108)
local partyModeWait = 0
local function syncPartyMode(dt)
	partyModeWait -= dt
	local party = lobby.party
	if partyModeWait > 0 or not zoneMode or not party or not party.isLeader or lobby.status ~= "idle" then
		return
	end
	-- и сложность: новичок зашёл в группу, когда режим уже выбран, — предложенный бот сменился (отчёт dot 461)
	local def = Modes.get(zoneMode)
	if party.mode ~= zoneMode or (def and def.vsBots and party.difficulty ~= modeSelect.difficulty) then
		partyModeWait = 1
		LobbyEvent:FireServer("partyMode", zoneMode, modeSelect.difficulty)
	end
end
-- «Играть с ботом» из затянувшегося поиска: круг, в котором стоит герой, до выхода считается кругом боя
-- с ботами. Одиночка сразу в бою; в группе напарник соглашался на другой режим, поэтому снова жмёт «Готов».
local swapped = nil -- { from = настоящий круг, to = режим вместо него }
playBots = function(modeId, difficulty)
	if lobby.status ~= "queued" then
		return
	end
	if zoneMode then
		swapped = { from = swapped and swapped.from or zoneMode, to = modeId }
		zoneMode = modeId
	end
	closedFor = nil
	askedAt = os.clock()
	if lobby.party then
		LobbyEvent:FireServer("partyMode", modeId, difficulty)
	else
		sendRace()
		LobbyEvent:FireServer("mode", modeId, difficulty)
	end
end
local zoneWait = 0
local zonesAt = 0
local function checkZone()
	-- площадь приходит игроку по частям: на медленном телефоне круги появляются не разом и могут уйти и
	-- вернуться, поэтому список собираем заново раз в секунду (отчёт dot 152)
	if #zoneParts == 0 or os.clock() >= zonesAt then
		zonesAt = os.clock() + 1
		if not findZones() then
			return
		end
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local now = nil
	if root and not inMatch then
		now = zoneAt(root.Position)
	end
	if swapped and now ~= swapped.from then
		swapped = nil
	elseif swapped then
		now = swapped.to
	end
	if now ~= zoneMode then
		local old = zoneMode
		zoneMode = now
		onZoneChanged(old, now)
	end
end
RunService.Heartbeat:Connect(function(dt)
	zoneWait -= dt or 0
	if zoneWait <= 0 then
		zoneWait = 0.2
		checkZone()
		syncPartyMode(0.2)
	end
end)
player:GetAttributeChangedSignal("LobbyPanel"):Connect(function()
	if player:GetAttribute("LobbyPanel") ~= panelKind then
		refreshLobby()
	end
end)

LobbyEvent.OnClientEvent:Connect(function(info)
	if type(info) == "table" then
		lobby = info
		friends:refresh(info)
		if cancelling and info.status ~= "queued" then
			cancelling = false
			if info.status == "idle" then
				modeSelect:flash("Поиск остановлен. Встаньте в круг, чтобы искать снова.")
			else
				modeSelect.note = nil -- бой нашёлся раньше отмены: показываем «Бой найден»
			end
		end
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
player:GetAttributeChangedSignal("TutorialDone"):Connect(refreshLobby) -- от него зависит, какой бот предложен сначала
task.spawn(function() -- отдельно: лобби не ждёт, пока появится профиль
	local PlayerStats = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("PlayerStats"))
	require(script.Parent:WaitForChild("ProfileClient")).onChanged(function(profile, status)
		-- "readonly": настоящий прогресс не загрузился, нули в копии ничего не значат
		local easy, hard = nil, false
		if status ~= "readonly" then
			easy, hard = PlayerStats.wantsEasy(profile, Config.Bot), PlayerStats.normalTooHard(profile, Config.Bot)
		end
		if easy ~= wantsEasy or hard ~= tooHard then
			wantsEasy, tooHard = easy, hard
			refreshLobby()
		end
	end)
end)
player:GetAttributeChangedSignal("MatchSide"):Connect(refreshLobby)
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
		-- короткая заметка от сервера (например, «арена занята»): состояние матча не трогаем.
		-- В лобби плашки хода нет: заметка встаёт в строку панели режима
		if inMatch then
			news.push(s.notice, 2, newsClock())
			stepNews()
		else
			messageText.Text = s.notice
			modeSelect:flash(s.notice)
			placeLobby()
		end
		return
	end
	state = s
	timeLeft = s.timeLeft or 0
	choiceLeft = s.army and s.army.choice and s.army.choice.timeLeft or 0
	forceCharacterCamera()
	inMatch = s.phase ~= "ended"
	modeSelect.trouble = s.trouble and s.message or nil -- плашка хода после матча скрыта: об ошибке говорит строка панели
	if not inMatch then
		sent, unfolded = nil, nil
	end
	refreshLobby()
	layoutHeader()
	takeNews(s)
	refreshTowers()
	refreshArmy()
	refreshChoice()
	refreshPocket()
end)

workspace:GetAttributeChangedSignal("MatchOver"):Connect(function()
	if workspace:GetAttribute("MatchOver") then
		refreshChoice() -- метку снимают уже после «матч окончен»: новый матч пришлёт своё состояние
	end
end)

local botOffered = false
RunService.Heartbeat:Connect(function(dt)
	-- предложение боя с ботом появляется само, когда поиск затянулся
	local due = searchSince ~= nil and os.clock() - searchSince >= BOT_OFFER_AFTER
	if due ~= botOffered then
		botOffered = due
		refreshLobby()
	end
	if not state or not state.turn or state.phase == "ended" then
		-- вне матча верхняя плашка снова про лобби: таймер и ход прошлого матча не висят
		local title = IN_ROOM and "Комната матча" or "Выберите замок"
		if state and state.result then
			local words = { win = "Победа!", lose = "Поражение.", draw = "Ничья." }
			title = "Матч окончен: " .. (words[state.result] or "") .. " " .. title
		end
		if headerText.Text ~= title then
			headerText.Text = title
		end
		-- на телефоне плашка в лобби спрятана: её заголовок показывает рамка карточек рас
		-- (на компьютере тоже: плашка в лобби спрятана, рамка рас стоит выше неё)
		local raceTitleText = title
		if raceTitle.Text ~= raceTitleText then
			raceTitle.Text = raceTitleText
		end
		return
	end
	timeLeft = math.max(0, timeLeft - dt)
	for _, c in ipairs({ turnBig, turnSmall }) do
		c.set(state.turn, state.side, state.berserk, state.phase == "pause" and string.format("%d с", math.ceil(timeLeft)) or "ход")
	end
	choiceLeft = math.max(0, choiceLeft - dt)
	if waitInfo then
		placeWait()
	end
	if choicePanel.Visible and not previewOpen then
		-- на телефоне подвала у окна нет: что выберется само, говорит строка срока (пока игрок не решил)
		local c = state.army and state.army.choice
		local undecided = compact and c and not c.myVote
		local mates = undecided and c.mate and c.mate.vote -- в паре за молчащего решает голос напарника, но только когда он уже отдан (отчёт dot 381)
		local own = undecided and not mates and AUTO_CARD[Army.weakest(Advice.stateOf(state.army.level, state.army.pickLine), c.level)]
		choiceWindow.setClock(string.format(mates and "%d с, и решит напарник" or own and "Через %d с берём " .. own or "Осталось %d с", math.ceil(choiceLeft)))
	end
	local my = state.myMaxHp and state.myMaxHp > 0 and math.floor(state.myHp / state.myMaxHp * 100) or 0
	local en = state.enemyMaxHp and state.enemyMaxHp > 0 and math.floor(state.enemyHp / state.enemyMaxHp * 100) or 0
	local turnText = state.maxTurns and string.format("Ход %d/%d", state.turn, state.maxTurns) or string.format("Ход %d", state.turn)
	if state.berserk then
		turnText ..= " · берсерк"
	end
	local text = turnText
	if state.phase == "battle" and state.wave then
		text ..= string.format(" · волна %d/%d, новая через %d с", state.wave, state.waves or 4, math.ceil(timeLeft))
		if state.wave == state.waves then
			text = turnText .. string.format(" · последняя волна хода, %d с", math.ceil(timeLeft))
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
	if state.allies then
		text ..= " · напарник: " .. table.concat(state.allies, ", ")
	end
	if state.enemyStandIn then
		text ..= " · у соперников бот вместо игрока"
	end
	if compact then
		if headerOpen and os.clock() - headerOpenedAt > HEADER_OPEN_TIME then
			headerOpen = false
			layoutHeader()
			refreshArmy()
		end
		stepNews()
		if not headerOpen then
			text = noticeText
			layoutPhoneLine()
		end
	end
	headerText.Text = text
	-- окно выбора бойца не ложится на строки под плашкой (вожак рядом, подсказки); вверх под рукой не прыгает
	if not compact and choicePanel.Visible then
		local y = choiceTop()
		if y > choicePanel.Position.Y.Offset then
			choicePanel.Position = UDim2.new(0.5, 0, 0, y)
		end
	end
	if not compact then
		stepNews()
	end
	if not compact and messageShown ~= messageOpen() then
		layoutHeader() -- время сообщения вышло
	end
end)
