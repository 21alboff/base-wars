-- LocalScript "TutorialUI" -> StarterPlayerScripts.Client
-- Обучение новичка в режиме «Главнокомандующий» и подсказки над лагерями при первой встрече.
--  * На площади лобби портал «Учебный матч»: бой против слабого бота, в котором карточка слева шаг за шагом
--    показывает одно действие. Игра при этом не останавливается.
--  * Обучение само включается в первом матче, пока игрок его не прошёл (флаг TutorialDone от сервера).
--  * На телефоне текст говорит про кнопки экрана, а нужная кнопка обводится и над ней прыгает стрелка.
--    На компьютере текст говорит про клавиши и мышь. Вид меняется сам, если игрок сменил ввод.
--  * Куда бежать, показывает стрелка «Сюда» над целью в мире: лагерь, казна, гоблин, пушка.
-- Тексты и порядок шагов — Shared.Tutorial, флаг «пройдено» хранит Server.TutorialServer.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local T = require(Shared:WaitForChild("Tutorial"))
local Geo = require(Shared:WaitForChild("MapGeo")).new(Config)
local Sim = require(Shared:WaitForChild("BattleSim")).new(Config) -- только laneZ: где на линии стоит пушка

local battleRemotes = ReplicatedStorage:WaitForChild("BattleRemotes")
local StateEvent = battleRemotes:WaitForChild("State")
local LobbyEvent = battleRemotes:WaitForChild("Lobby")
local TutorialEvent = ReplicatedStorage:WaitForChild("TutorialRemotes"):WaitForChild("Tutorial")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local ProfileClient = require(script.Parent:WaitForChild("ProfileClient"))
local PlayerStats = require(Shared:WaitForChild("PlayerStats"))
local YELLOW = Color3.fromRGB(255, 214, 80)
local CAMP_HINT_RADIUS = 45 -- с такого расстояния до лагеря всплывает подсказка над ним
local CAMP_HINT_TIME = 12
local REACH_CAMP = 30 -- шаг «Бегите в лес» засчитан у лагеря

------------------------------------------------------------------
-- Телефон или компьютер
------------------------------------------------------------------
-- Одно решение «телефон или компьютер» на все окна (UiFit.isTouch): сенсорный экран — телефон, даже
-- с мышью и клавиатурой; дальше по последнему способу ввода (касание или кнопка мыши / клавиша).
local UiFitInput = require(script.Parent:WaitForChild("UiFit"))
local touch = UiFitInput.isTouch()
local refreshCard -- объявлено ниже
UiFitInput.InputModeChanged:Connect(function(now)
	if now ~= touch then
		touch = now
		if refreshCard then
			refreshCard()
		end
	end
end)

-- Геймпад: тот же вид, что у компьютера, но в тексте его кнопки
local pad = false
local function readPad()
	local ok, kind = pcall(UserInputService.GetLastInputType, UserInputService)
	local name = ok and kind and kind.Name or ""
	local now = pad
	if string.find(name, "^Gamepad") then
		now = true
	elseif name == "Keyboard" or name == "Touch" or string.find(name, "^MouseButton") then
		now = false
	end
	if now ~= pad then
		pad = now
		if refreshCard then
			refreshCard()
		end
	end
end
pcall(function()
	UserInputService.LastInputTypeChanged:Connect(readPad)
end)

------------------------------------------------------------------
-- Интерфейс
------------------------------------------------------------------
local function make(className, props, parent)
	local inst = Instance.new(className)
	for k, v in pairs(props) do
		inst[k] = v
	end
	inst.Parent = parent
	return inst
end

local function corner(parent, r)
	make("UICorner", { CornerRadius = UDim.new(0, r or 8) }, parent)
end

local gui = make("ScreenGui", {
	Name = "TutorialUI",
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	DisplayOrder = 20, -- поверх остального интерфейса, чтобы обводка была видна
}, playerGui)

-- Карточка шага. Компьютер: слева под верхней плашкой. Телефон: по центру над героем, узкая и низкая —
-- слева панель армии и мини-карта, внизу джойстик, справа кнопки боя (раскладка ветки «телефон»).
local card = make("Frame", {
	Name = "TutorialCard",
	Size = UDim2.fromOffset(300, 0),
	AutomaticSize = Enum.AutomaticSize.Y,
	Position = UDim2.new(0, 10, 0, 120),
	BackgroundColor3 = Color3.fromRGB(28, 26, 34),
	BackgroundTransparency = 0.08,
	Visible = false,
}, gui)
corner(card)
make("UIStroke", { Color = YELLOW, Thickness = 2 }, card)
make("UIPadding", {
	PaddingLeft = UDim.new(0, 10),
	PaddingRight = UDim.new(0, 10),
	PaddingTop = UDim.new(0, 8),
	PaddingBottom = UDim.new(0, 10),
}, card)
make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, card)

-- Верхняя строка: номер шага и «Пропустить» (крупная, под палец)
local topRow = make("Frame", {
	LayoutOrder = 1,
	BackgroundTransparency = 1,
	Size = UDim2.new(1, 0, 0, 36),
}, card)
local counterText = make("TextLabel", {
	BackgroundTransparency = 1,
	Size = UDim2.new(1, -116, 1, 0),
	Font = Enum.Font.Gotham,
	TextSize = 12,
	TextColor3 = Color3.fromRGB(200, 195, 170),
	TextXAlignment = Enum.TextXAlignment.Left,
	Text = "",
}, topRow)
local skipButton = make("TextButton", {
	ZIndex = 3, -- поверх касания по карточке
	Size = UDim2.fromOffset(110, 36), -- не меньше 36 пикселей: попасть пальцем
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.fromScale(1, 0),
	BackgroundColor3 = Color3.fromRGB(60, 58, 70),
	Font = Enum.Font.Gotham,
	TextSize = 14,
	TextColor3 = Color3.fromRGB(220, 220, 230),
	Text = "Пропустить",
}, topRow)
corner(skipButton, 6)
local titleText = make("TextLabel", {
	LayoutOrder = 2,
	BackgroundTransparency = 1,
	Size = UDim2.new(1, 0, 0, 24),
	Font = Enum.Font.GothamBlack,
	TextSize = 20,
	TextColor3 = YELLOW,
	TextXAlignment = Enum.TextXAlignment.Left,
	Text = "",
}, card)
local bodyText = make("TextLabel", {
	LayoutOrder = 3,
	BackgroundTransparency = 1,
	Size = UDim2.new(1, 0, 0, 0),
	AutomaticSize = Enum.AutomaticSize.Y,
	Font = Enum.Font.GothamMedium,
	TextSize = 16,
	TextWrapped = true,
	TextColor3 = Color3.new(1, 1, 1),
	TextXAlignment = Enum.TextXAlignment.Left,
	TextYAlignment = Enum.TextYAlignment.Top,
	Text = "",
}, card)
-- Кнопка «Понятно» только у шагов без действия: вступление, передышка, финал
local buttonRow = make("Frame", {
	LayoutOrder = 4,
	BackgroundTransparency = 1,
	Size = UDim2.new(1, 0, 0, 40),
}, card)
-- Кнопки крупные: по ним попадает большой палец
local okButton = make("TextButton", {
	Size = UDim2.fromOffset(150, 40),
	BackgroundColor3 = Color3.fromRGB(70, 160, 80),
	Font = Enum.Font.GothamBold,
	TextSize = 17,
	TextColor3 = Color3.new(1, 1, 1),
	Text = "Понятно",
}, buttonRow)
corner(okButton)
-- Телефон: у шагов без действия кнопки «Понятно» нет, вместо неё касание по карточке — так карточка ниже
local tapArea = make("TextButton", {
	Name = "Tap",
	BackgroundTransparency = 1,
	Size = UDim2.fromScale(1, 1),
	Text = "",
	ZIndex = 2,
	Visible = false,
}, card)

local cardPadding = card:FindFirstChildOfClass("UIPadding")

-- Телефон: свободная середина между значком пассивного (до x 220) и столбиком умений (от W−240):
-- ширина min(300, W−460), но не уже 180, по центру промежутка (раскладка ветки «телефон», UiFit)
-- Телефон: карточка ложится на левую часть верхней полосы (мини-карта, панель армии, сила армий —
-- только сведения), левее столбика умений и выше зоны джойстика (UiFit.phoneTop). Этот экран без отступа
-- под полосу Roblox (IgnoreGuiInset), поэтому к координатам раскладки прибавляем её высоту.
local UiFitCard = require(script.Parent:WaitForChild("UiFit"))
local function phoneCard()
	local c = UiFitCard.phoneTop(gui).card
	local inset = GuiService:GetGuiInset()
	return c.x + inset.X, c.y + inset.Y, c.w
end
local function touchWidth()
	local _, _, w = phoneCard()
	return w
end
local function layoutCard(s)
	local hasButton = s ~= nil and s.button ~= nil
	if touch then
		local x, y, w = phoneCard()
		card.AnchorPoint = Vector2.new(0, 0)
		card.Position = UDim2.fromOffset(x, y)
		card.Size = UDim2.fromOffset(w, 0)
		cardPadding.PaddingTop = UDim.new(0, 5)
		cardPadding.PaddingBottom = UDim.new(0, 7)
		topRow.Size = UDim2.new(1, 0, 0, 30)
		counterText.Size = UDim2.new(1, -40, 1, 0)
		counterText.Font = Enum.Font.GothamBlack
		counterText.TextSize = 16
		counterText.TextColor3 = YELLOW
		skipButton.Size = UDim2.fromOffset(32, 30)
		skipButton.Text = "X"
		skipButton.TextSize = 18
		titleText.Visible = false
		bodyText.TextSize = touchWidth() < 240 and 13 or 14
		buttonRow.Visible = false
		tapArea.Visible = hasButton
	else
		card.AnchorPoint = Vector2.new(0, 0)
		card.Position = UDim2.new(0, 10, 0, 120)
		card.Size = UDim2.fromOffset(300, 0)
		cardPadding.PaddingTop = UDim.new(0, 8)
		cardPadding.PaddingBottom = UDim.new(0, 10)
		topRow.Size = UDim2.new(1, 0, 0, 36)
		counterText.Size = UDim2.new(1, -116, 1, 0)
		counterText.Font = Enum.Font.Gotham
		counterText.TextSize = 12
		counterText.TextColor3 = Color3.fromRGB(200, 195, 170)
		skipButton.Size = UDim2.fromOffset(110, 36)
		skipButton.Text = "Пропустить"
		skipButton.TextSize = 14
		titleText.Visible = true
		bodyText.TextSize = 16
		buttonRow.Visible = hasButton
		tapArea.Visible = false
	end
end

-- Телефон: вместо карточки узкая полоса в одну-две строки под плашкой хода, сама уходит, когда её успели прочесть (stripRead, не раньше STRIP_TIME).
-- Касание по полосе убирает её (у шагов «Понятно» — засчитывает шаг), ✕ — пропустить обучение.
-- Остаётся короткая строка «Цель: …»: касание по ней снова открывает полосу.
local STRIP_TIME = 8
local stripRead = 0 -- сколько секунд читают нынешнюю полосу
local GOAL_W, GOAL_H = 190, 44
local STRIP_H = 48 -- под кнопку ✕ 44 px: меньше пальцем не попасть (отчёт dot 75)
-- Длинный урок: полоса выше, а шрифт не мельче 12 (сжимался до 10). Буква жирного шрифта 12 — около 7 точек,
-- строка — 15. text — без разметки, w — ширина полосы, room — сколько места до героя посередине экрана
-- (на самом узком экране его мало, только там шрифт может сжаться).
local function stripHeight(text, w, room)
	local lines = math.ceil(utf8.len(text) / math.max(1, math.floor((w - 56) / 7.2)) + 0.3)
	return math.clamp(lines * 15 + 4, STRIP_H, math.max(STRIP_H, math.min(94, room)))
end
local stripH = STRIP_H
local strip = make("Frame", {
	Name = "TutorialStrip",
	BackgroundColor3 = Color3.fromRGB(28, 26, 34),
	BackgroundTransparency = 0.1,
	Visible = false,
}, gui)
corner(strip, 6)
make("UIStroke", { Color = YELLOW, Thickness = 2 }, strip)
local stripText = make("TextLabel", {
	BackgroundTransparency = 1,
	Position = UDim2.fromOffset(8, 2),
	Size = UDim2.new(1, -56, 1, -4),
	Font = Enum.Font.GothamMedium,
	RichText = true,
	TextScaled = true,
	TextWrapped = true,
	TextColor3 = Color3.new(1, 1, 1),
	TextXAlignment = Enum.TextXAlignment.Left,
	Text = "",
}, strip)
make("UITextSizeConstraint", { MaxTextSize = 14, MinTextSize = 10 }, stripText)
local stripTap = make("TextButton", {
	BackgroundTransparency = 1,
	Size = UDim2.fromScale(1, 1),
	Text = "",
	ZIndex = 2,
}, strip)
local stripClose = make("TextButton", {
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -2, 0.5, 0),
	Size = UDim2.fromOffset(44, 44),
	BackgroundColor3 = Color3.fromRGB(60, 58, 70),
	Font = Enum.Font.GothamBold,
	TextSize = 16,
	TextColor3 = Color3.fromRGB(220, 220, 230),
	Text = "X", -- «✕» в шрифте Roblox нет: на экране был пустой квадрат
	ZIndex = 3,
}, strip)
corner(stripClose, 6)
local stripStep, stripSince, stripDismissed = nil, 0, false
local stripWords, stripGoal, stripW, stripOpen = "", "", 0, true -- полный текст, короткая цель, ширина полосы, развёрнута ли
local function drawStrip(open)
	stripOpen = open
	stripText.Text = open and stripWords or stripGoal
	stripText.Size = open and UDim2.new(1, -56, 1, -4) or UDim2.new(1, -16, 1, -4)
	stripClose.Visible = open
	strip.Size = open and UDim2.fromOffset(stripW, stripH) or UDim2.fromOffset(math.min(GOAL_W, stripW), GOAL_H)
end

-- Место полосы: левый верх, поверх мини-карты и панели армии (только сведения), левее столбика умений
-- и плашки хода (UiFit.phoneTop().card). На низком телефоне свободного места нет нигде: справа под плашкой
-- хода стоят «Зелье» и «В казну», снизу джойстик и «Удар». Поэтому полоса в 40 пикселей и уходит сама
-- через STRIP_TIME, а не висит карточкой. Экран без отступа под полосу Roblox.
local function phoneStrip()
	local inset = GuiService:GetGuiInset()
	local c = UiFitCard.phoneTop(gui).card
	-- на планшете верхняя плашка боя широкая: полоса под ней, а не на ней
	local y = UiFitCard.compact(gui) and c.y or UiFitCard.headerBottom + 6
	-- и правее мини-карты: под новостью в две строки она доставала до карты
	local x = UiFitCard.compact(gui) and c.x or 292
	return x + inset.X, y + inset.Y, c.w
end

-- Обводка кнопки на экране и стрелка над ней
local ring = make("Frame", {
	Name = "TutorialRing",
	BackgroundTransparency = 1,
	Visible = false,
	ZIndex = 5,
}, gui)
corner(ring, 14)
local ringStroke = make("UIStroke", { Color = YELLOW, Thickness = 4 }, ring)
local ringArrow = make("TextLabel", {
	BackgroundTransparency = 1,
	Size = UDim2.fromOffset(40, 40),
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 0, -4),
	Font = Enum.Font.GothamBlack,
	TextSize = 36,
	TextColor3 = YELLOW,
	TextStrokeTransparency = 0.2,
	Text = "▼",
	ZIndex = 5,
}, ring)

local ringCaption = make("TextLabel", {
	BackgroundColor3 = Color3.fromRGB(28, 26, 34),
	BackgroundTransparency = 0.1,
	Size = UDim2.new(1, 0, 0, 30),
	Position = UDim2.new(0, 0, 1, 6),
	Font = Enum.Font.GothamBold,
	TextSize = 16,
	TextColor3 = YELLOW,
	Text = "",
	Visible = false,
	ZIndex = 5,
}, ring)
corner(ringCaption, 6)

-- Подсказка к джойстику: призрачный круг слева внизу и стрелка вверх до края
local stickGhost = make("Frame", {
	Name = "StickGhost",
	Size = UDim2.fromOffset(130, 130),
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.new(0, 120, 1, -110),
	BackgroundColor3 = Color3.new(1, 1, 1),
	BackgroundTransparency = 0.8,
	Visible = false,
}, gui)
corner(stickGhost, 65)
make("UIStroke", { Color = YELLOW, Thickness = 3 }, stickGhost)
local stickArrow = make("TextLabel", {
	BackgroundTransparency = 1,
	Size = UDim2.fromOffset(60, 60),
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 0, 10),
	Font = Enum.Font.GothamBlack,
	TextSize = 48,
	TextColor3 = YELLOW,
	TextStrokeTransparency = 0.2,
	Text = "▲",
}, stickGhost)
make("TextLabel", {
	BackgroundTransparency = 1,
	Size = UDim2.new(1, 0, 0, 20),
	Position = UDim2.new(0, 0, 1, 4),
	Font = Enum.Font.GothamBold,
	TextSize = 14,
	TextColor3 = Color3.new(1, 1, 1),
	TextStrokeTransparency = 0.3,
	Text = "до края — бег",
}, stickGhost)

-- Стрелка «Сюда» над целью в мире
local pointer = make("BillboardGui", {
	Name = "TutorialPointer",
	Size = UDim2.fromOffset(120, 64),
	StudsOffset = Vector3.new(0, 7, 0),
	AlwaysOnTop = true,
	ResetOnSpawn = false,
	Enabled = false,
}, playerGui)
local pointerText = make("TextLabel", {
	BackgroundTransparency = 1,
	Size = UDim2.new(1, 0, 0, 24),
	Font = Enum.Font.GothamBlack,
	TextSize = 18,
	TextColor3 = YELLOW,
	TextStrokeTransparency = 0.1,
	Text = "Сюда",
}, pointer)
make("TextLabel", {
	BackgroundTransparency = 1,
	Size = UDim2.new(1, 0, 0, 36),
	Position = UDim2.fromOffset(0, 24),
	Font = Enum.Font.GothamBlack,
	TextSize = 34,
	TextColor3 = YELLOW,
	TextStrokeTransparency = 0.1,
	Text = "▼",
}, pointer)

-- Напоминание про карман: жёлтая полоса под верхней плашкой, видна всем, не только в обучении
local pocketBanner = make("TextLabel", {
	Name = "TutorialPocketBanner",
	Size = UDim2.fromOffset(440, 34),
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 120),
	BackgroundColor3 = Color3.fromRGB(60, 45, 10),
	BackgroundTransparency = 0.1,
	Font = Enum.Font.GothamBold,
	TextSize = 15,
	TextWrapped = true,
	TextColor3 = YELLOW,
	Text = "",
	Visible = false,
}, gui)
corner(pocketBanner)
local pocketStroke = make("UIStroke", { Color = YELLOW, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, pocketBanner)
make("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10) }, pocketBanner)

local UiFitTop = require(script.Parent:WaitForChild("UiFit"))

------------------------------------------------------------------
-- Состояние
------------------------------------------------------------------
local state = nil -- последнее состояние матча с сервера
local lobby = { status = "idle" }
local requested = false -- игрок сам вошёл в портал «Учебный матч»
local portalLeft = 0 -- сколько секунд ещё показывать новичку стрелку к порталу «Учебный матч»; идут, только пока она видна
local portalClock = os.clock()
local portalTurn = 0 -- сколько секунд ещё поворачивать камеру к порталу
local PORTAL_TURN = 0.7
local portalLook = nil -- куда смотрела камера после нашего последнего шага: сдвинулась сама — ею водит игрок
local active = false -- обучение идёт в этом матче
local finishedShown = false
local skipped = false
local done, dropped = {}, {}
local current = nil -- id шага на экране
local shownAt = 0
local finishUntil = 0
local depositSeenAt = -math.huge -- когда карман опустел у сундука
local pocketSince = os.clock() -- с какого момента золото лежит в кармане несданным
local campLootAt = 0 -- когда карман последний раз вырос в лагере, а не за башню или бойцов
local lootAt = os.clock() -- когда в карман последний раз пришла добыча (или начался бой)
local tip, tipLeft, tipsShown = nil, 0, {} -- совет первых боёв на экране, сколько ему осталось, что уже было за матч
local strongTurn, strongLeft = nil, 0 -- урок: сколько секунд этого хода ещё звать в лагерь по силам, потом к пушке
local battleAt = 0 -- когда начался бой этого хода
local moreFor, moreCamp = nil, nil -- после какой добычи звали в следующий лагерь и в какой
local forestAt = -math.huge -- когда в этом матче позвали в лес
local readyAt = 0 -- с какого времени в лесу есть кого бить: ворота открыты, волки или кабаны на месте
local restTurn, campBack = nil, false -- ход, в котором побеждали волков или кабанов; они вернулись с новым ходом
local tipTurn = nil -- ход, к которому относятся советы «к пушке» и «к лагерю по силам»
local lessonMatch = nil -- номер матча, в котором идёт урок
local tipMatch = nil -- номер матча, к которому относится tipsShown
local campHintsShown = {} -- [вид лагеря] = true: подсказка уже была в этой сессии

local function mySide()
	return player:GetAttribute("MatchSide")
end

local function inMatch()
	return mySide() ~= nil and state ~= nil and state.phase ~= "ended"
end

local function tutorialDone()
	return player:GetAttribute("TutorialDone") == true
end

-- Лагерь своей стороны побеждён и ещё не вернулся
local function campCleared(level)
	local folder = workspace:FindFirstChild("Creeps")
	if not folder then
		return false
	end
	for _, m in ipairs(folder:GetChildren()) do
		if m.Name == "CampMarker" and m:GetAttribute("CampSide") == mySide() and m:GetAttribute("CampLevel") == level then
			local bill = m:FindFirstChildOfClass("BillboardGui")
			return bill ~= nil and not bill.Enabled -- метка лагеря гаснет, пока он зачищен
		end
	end
	return false -- метка не подгружена: считаем, что лагерь на месте
end

-- Самый слабый живой лагерь от голема и выше, который герою уже по силам (совет цифры над лагерем). Дальний лагерь
-- телефон мог не подгрузить: тогда неизвестно, жив ли он, и не зовём
local function strongCamp()
	local folder = workspace:FindFirstChild("Creeps")
	local hero, best = player:GetAttribute("HeroLevel") or 1, nil
	for _, m in ipairs(folder and folder:GetChildren() or {}) do
		local level = m.Name == "CampMarker" and m:GetAttribute("CampSide") == mySide() and m:GetAttribute("CampLevel")
		if level and level >= 3 and Config.Creeps.levels[level].rec <= hero and level < (best or math.huge) then
			local bill = m:FindFirstChildOfClass("BillboardGui")
			if bill and bill.Enabled then
				best = level
			end
		end
	end
	return best
end

------------------------------------------------------------------
-- Цели: что обвести на экране и куда указать в мире
------------------------------------------------------------------
-- Пушка этой башни, если её модель уже подгружена: пала башня — пушки нет
local function cannonModel(lane, slot)
	local arena = workspace:FindFirstChild("Arena")
	return arena and arena:FindFirstChild(string.format("Cannon%d_%d_%d", mySide(), lane, slot), true)
end

-- За пушкой уже сидит напарник или бот (Server/LaneDefense подписывает кнопку)
local function cannonTaken(model)
	local prompt = model and model:FindFirstChild("Cannon", true)
	return prompt ~= nil and prompt.ActionText == "Занято" and prompt:GetAttribute("GunnerId") ~= player.UserId
end

-- Свободная целая пушка: линия, где башни просели сильнее всего, и ближняя к герою из двух башен. nil — нет ни одной.
-- Пушка работает, пока цела её внешняя башня. Прочность линии — сумма четырёх башен равной силы,
-- поэтому больше половины значит, что хотя бы одна внешняя башня стоит (T.cannonLaneAlive): это для неподгруженных.
local function freeCannon()
	if not state or not state.myTowers then
		return nil
	end
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local lane, slot, worst = nil, nil, math.huge
	for l = 1, 3 do
		local t = state.myTowers[l]
		local models = { cannonModel(l, 1), cannonModel(l, 2) }
		-- подгруженной пушке верим и на побитой линии: пала башня — её модель сервер убирает вместе с пушкой
		if t and t < worst and (T.cannonLaneAlive(t) or models[1] or models[2]) then
			local near, best = math.huge, nil
			for s = 1, 2 do
				-- подгружена только одна из двух: вторая башня уже пала
				local stands = models[s] ~= nil or models[3 - s] == nil
				if stands and not cannonTaken(models[s]) then
					local _, z = T.place(Config, mySide(), "cannon", l, Sim.laneZ, s)
					local d = root and math.abs(root.Position.Z - z) or s
					if d < near then
						near, best = d, s
					end
				end
			end
			if best then
				lane, slot, worst = l, best, t
			end
		end
	end
	return lane, slot
end

-- Герой в самом лагере этой цифры. Не CAMP_HINT_RADIUS: от волков до голема 42 стада, и герой у пустых волков
-- считался бы бьющимся с големом (отчёт dot 382)
local function atCamp(level)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not level or not root then
		return false
	end
	local x, z = T.place(Config, mySide(), "camp" .. level)
	return x ~= nil and Vector2.new(x - root.Position.X, z - root.Position.Z).Magnitude < REACH_CAMP
end

local CHEAPEST = math.huge -- цена самой дешёвой вещи: с неё урок зовёт в магазин, зелье не в счёт
for _, item in ipairs(Config.Goblin.items) do
	if not item.stack then
		CHEAPEST = math.min(CHEAPEST, item.price)
	end
end

local function snapshot()
	local towerHurt = false
	if state and state.myTowers then
		for lane = 1, 3 do
			local t = state.myTowers[lane]
			if t and t > 0 and t < 0.97 then
				towerHurt = true
			end
		end
	end
	local a = state and state.army
	return {
		phase = state and state.phase,
		-- сдал золото, а новая казна ещё не пришла с сервера: не дёргаем обратно к лагерю
		carry = a ~= nil and (T.pocketNudge(player:GetAttribute("Pocket") or 0, a.treasury, a.nextPrice, 0) == "ready"
			or current == "carry" and os.clock() - depositSeenAt < 2),
		pocket = player:GetAttribute("Pocket") or 0,
		paying = player:GetAttribute("Depositing") ~= nil or os.clock() - depositSeenAt < 2,
		campsEmpty = campCleared(1) and campCleared(2),
		strong = strongLeft > 0 and strongCamp() ~= nil,
		cannon = freeCannon() ~= nil or player:GetAttribute("Gunner") ~= nil,
		choiceOpen = state ~= nil and state.army ~= nil and state.army.choice ~= nil,
		towerHurt = towerHurt,
		level = player:GetAttribute("HeroLevel") or 1,
		shards = player:GetAttribute("Shards") or 0,
		shopPrice = CHEAPEST,
		skillWLevel = Config.HeroClasses.unlock.W,
	}
end

-- Невидимая точка, к которой крепится стрелка «Сюда», когда цель посчитана по карте
local anchor = Instance.new("Part")
anchor.Name = "TutorialAnchor"
anchor.Anchored = true
anchor.CanCollide = false
anchor.CanQuery = false
anchor.CanTouch = false
anchor.Transparency = 1
anchor.Size = Vector3.new(1, 1, 1)
local CAMP_LIFT = (74 / 2 + 64 / 2 + 6) / 64 -- половина надписи лагеря, половина стрелки и зазор, в высотах стрелки
local ANCHOR_HEIGHT = { treasury = 3, cannon = 4 }

local function placedAnchor(name)
	local lane, slot = nil, nil
	if name == "cannon" then
		lane, slot = freeCannon()
		if not lane then
			return nil
		end
	end
	local x, z = T.place(Config, mySide(), name, lane, Sim.laneZ, slot)
	if not x then
		return nil
	end
	local pos = Vector3.new(x, Geo.walkHeight(x, z) + (ANCHOR_HEIGHT[name] or string.sub(name, 1, 4) == "camp" and 16 or 3), z)
	if anchor.Position ~= pos then
		anchor.Position = pos
	end
	if anchor.Parent ~= workspace then
		anchor.Parent = workspace
	end
	return anchor
end

-- Следующий лагерь для шага «Ещё лагерь»: кабаны (2), а если они уже зачищены — снова волки (1)
local function nextCamp()
	return campCleared(2) and 1 or 2
end

-- Первый лагерь новичка и совет «Победите зверей»: волки, а если их уже победили — кабаны
local function easyCamp()
	return campCleared(1) and 2 or 1
end

-- Все цели считаются по карте: на телефоне дальняя часть мира может быть ещё не подгружена
local function worldTarget(name)
	if name == "campNext" then
		name = "camp" .. nextCamp()
	elseif name == "campEasy" then
		name = "camp" .. easyCamp()
	elseif name == "campStrong" then
		name = "camp" .. (strongCamp() or nextCamp())
	elseif name == "cannon" and player:GetAttribute("Gunner") ~= nil then
		return nil -- уже за пушкой
	end
	return placedAnchor(name)
end

-- Круг режима в замке-лобби (Visuals/LobbyCastle). Не подгружен — стрелки нет, остаётся полоса с текстом
local function lobbyZoneAnchor(mode)
	local castle = workspace:FindFirstChild("LobbyCastle")
	local zones = castle and castle:FindFirstChild("Zones")
	for _, z in ipairs(zones and zones:GetChildren() or {}) do
		if z.Name == "LobbyZone" and z:GetAttribute("Mode") == mode then
			local pos = z.Position + Vector3.new(0, 3, 0)
			if anchor.Position ~= pos then
				anchor.Position = pos
			end
			if anchor.Parent ~= workspace then
				anchor.Parent = workspace
			end
			return anchor
		end
	end
	return nil
end

-- Портал «Учебный матч»: стрелка над аркой, чтобы не закрывать вывеску и кнопку «Войти»
local function tutorialPortalAnchor()
	local castle = workspace:FindFirstChild("LobbyCastle")
	for _, d in ipairs(castle and castle:GetChildren() or {}) do
		if d.Name == "PortalVeil" and d:GetAttribute("Portal") == "tutorial" then
			anchor.Position = d.Position
			anchor.Parent = workspace
			return anchor
		end
	end
	return nil
end

-- Портал сбоку от места входа: один раз плавно поворачиваем к нему камеру. share — доля оставшегося поворота.
-- Обычная камера Roblox берёт взгляд из текущего CFrame, поэтому дальше ею снова управляет игрок
local function lookAtPortal(target, from, share)
	local camera = workspace.CurrentCamera
	if not camera or camera.CameraType ~= Enum.CameraType.Custom then
		return
	end
	local look, to = camera.CFrame.LookVector, target - from
	-- игрок пошёл или сам крутит камеру: не спорим с ним, стрелка над порталом остаётся
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if hum and hum.MoveDirection.Magnitude > 0.1 or portalLook and look:Dot(portalLook) < 0.9998 then
		portalTurn = 0
		return
	end
	local angle = T.turnTo(look.X, look.Z, to.X, to.Z)
	if angle ~= 0 then
		local pivot = CFrame.new(from)
		camera.CFrame = pivot * CFrame.Angles(0, math.rad(angle * share), 0) * pivot:Inverse() * camera.CFrame
	end
	portalLook = camera.CFrame.LookVector
end

local function rewardOpen()
	local reward = playerGui:FindFirstChild("MatchReward")
	return reward ~= nil and reward.Enabled
end

-- Выбор сложности на панели «Перед боем» (ModeSelect внутри BattleUI)
local function difficultyRow()
	local battle = playerGui:FindFirstChild("BattleUI")
	return battle and battle:FindFirstChild("Difficulty", true)
end

local function screenTarget(name)
	if name == "attack" then
		return ContextActionService:GetButton("HeroAttack")
	elseif name == "skillQ" or name == "skillW" then
		local skills = playerGui:FindFirstChild("SkillsUI")
		-- способность ещё не выбрана: сначала круг уровня, потом светящаяся кнопка; окно открыто — указывать не на что
		if skills and not player:GetAttribute(name == "skillQ" and "Skill_Q" or "Skill_W") then
			local modal = playerGui:FindFirstChild("SkillsModal")
			local window = modal and modal:FindFirstChild("Upgrade")
			if window and window.Visible then
				return nil
			end
			local slot = skills:FindFirstChild(name == "skillQ" and "Slot_Q" or "Slot_W", true)
			local up = slot and slot:FindFirstChild(name == "skillQ" and "Up_Q" or "Up_W")
			return up and up.Visible and slot or skills:FindFirstChild("Level")
		end
		return skills and skills:FindFirstChild(name == "skillQ" and "Slot_Q" or "Slot_W", true)
	elseif name == "shop" then
		local row = playerGui:FindFirstChild("ShopRow")
		return row and row:FindFirstChild("OpenShop")
	elseif name == "horn" then
		local horn = playerGui:FindFirstChild("HornUI")
		return horn and horn:FindFirstChild("Horn")
	elseif name == "choice" then
		local battle = playerGui:FindFirstChild("BattleUI")
		local panel = battle and battle:FindFirstChild("ChoicePanel")
		return panel and panel.Visible and panel or nil
	end
	return nil
end

local function shownOnScreen(obj)
	if not obj or not obj:IsA("GuiObject") or not obj.Visible or obj.AbsoluteSize.X < 1 then
		return false
	end
	local screen = obj:FindFirstAncestorWhichIsA("LayerCollector")
	if screen and not screen.Enabled then
		return false
	end
	local parent = obj.Parent
	while parent and parent:IsA("GuiObject") do
		if not parent.Visible then
			return false
		end
		parent = parent.Parent
	end
	return true
end

------------------------------------------------------------------
-- Карточка
------------------------------------------------------------------
local function requiredDone()
	local n = 0
	for _, id in ipairs(T.REQUIRED) do
		if done[id] then
			n += 1
		end
	end
	return n
end

local function stepVars()
	local a = state and state.army
	return {
		treasury = a and a.treasury or 0,
		price = a and a.nextPrice or "?",
		camp = current == "strong" and strongCamp() or (current == "move" or current == "fight") and easyCamp() or nextCamp(),
		name = current == "strong" and Config.Creeps.levels[strongCamp() or nextCamp()].name or nil,
		first = T.FIRST[easyCamp()],
		help = freeCannon() and T.HELP.cannon or T.HELP.tower,
		turn = state and state.turn or 1,
		pause = Config.Army.pause,
	}
end

local function skillPicked(id)
	if id == "skill" then
		return player:GetAttribute("Skill_Q") ~= nil
	elseif id == "skillF" then
		return player:GetAttribute("Skill_W") ~= nil
	end
	return nil
end

local wantCard, wantStrip = false, false
local lessonPassed = false -- в этом матче урок пройден или учебный бой доигран
local nextOffer = false -- после урока: в лобби позовём в круг «1 против бота»
local nextOfferUntil = nil -- до какого времени звать; считаем с возвращения в лобби
-- Учебный бой мог идти в отдельной комнате: там этот скрипт другой. Метку переноса Roblox хранит у игрока между
-- местами одной игры, по ней лобби узнаёт, что урок пройден.
local TeleportService = game:GetService("TeleportService")
local LESSON_KEY = "LessonPassed"
if workspace:GetAttribute("MatchRoom") ~= true then
	local ok, passed = pcall(TeleportService.GetTeleportSetting, TeleportService, LESSON_KEY)
	if ok and passed == true then
		nextOffer = true
		pcall(TeleportService.SetTeleportSetting, TeleportService, LESSON_KEY, false)
	end
end
local nudgeSince = nil -- с какого кадра напоминание про карман хочет показаться

-- Текст уже отрисован: шрифт загрузился и строки легли (TextBounds не ноль). Превью без Roblox его не знает.
-- Запасной срок: если движок не считает TextBounds у скрытой подписи, через TEXT_WAIT с после того, как
-- окно захотело показаться, показываем всё равно — худший случай пустая рамка на миг, а не пропавшая подсказка.
local TEXT_WAIT = 1
local function textDrawn(label, since)
	local b = label.TextBounds
	return b == nil or b.Y > 0 or os.clock() - since > TEXT_WAIT
end
refreshCard = function()
	local id = current
	local s = id and T.STEPS[id]
	-- Видимость карточки и полосы решает кадр (RenderStepped): тёмную рамку без текста не показываем,
	-- пока шрифт не загрузился и текст не лёг (на слабой машине это секунды)
	wantCard = s ~= nil and not s.compact and not touch
	wantStrip = s ~= nil and not s.compact and touch
	if id ~= stripStep then
		stripStep, stripSince, stripDismissed = id, os.clock(), false
	end
	local caption = id and T.caption(id, touch, pad)
	ringCaption.Text = caption or ""
	ringCaption.Visible = caption ~= nil
	if not s then
		return
	end
	layoutCard(s)
	titleText.Text = s.title
	bodyText.Text = T.text(id, touch, stepVars(), skillPicked(id), pad)
	local lesson, tail = T.text(id, true, stepVars(), skillPicked(id), pad), s.button and "(нажмите)" or ""
	stripGoal = "<b>Цель:</b> " .. s.title
	stripRead = T.readTime(s.title .. " " .. lesson)
	stripWords = "<b>" .. s.title .. ".</b> " .. lesson .. (s.button and " <i>" .. tail .. "</i>" or "")
	local sx, sy, sw = phoneStrip()
	strip.Position = UDim2.fromOffset(sx, sy)
	stripH = stripHeight(s.title .. ". " .. lesson .. " " .. tail, sw, UiFitCard.area(gui).Y * 0.5 - sy)
	stripW = sw
	drawStrip(stripOpen)
	okButton.Text = s.button or ""
	skipButton.Visible = id ~= "finish"
	if touch then
		-- на телефоне в верхней строке заголовок: номер шага не помещается
		counterText.Text = s.button and (s.title .. " · нажмите") or s.title
	elseif id == "finish" then
		counterText.Text = "Обучение пройдено"
	elseif T.isEvent(id) and id ~= "choice" then
		counterText.Text = "Подсказка"
	else
		counterText.Text = string.format("Обучение · шаг %d из %d", math.min(requiredDone() + 1, #T.REQUIRED), #T.REQUIRED)
	end
end

-- Экран повернули или поменяли размер: карточка пересчитывает ширину
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
	if refreshCard then
		refreshCard()
	end
end)

local function setCurrent(id)
	if id == current then
		return
	end
	current = id
	shownAt = os.clock()
	refreshCard()
end

-- После этого матча лобби позовёт в круг «1 против бота»
local function offerNext()
	if lessonPassed then
		return
	end
	lessonPassed = true
	if workspace:GetAttribute("MatchRoom") == true then
		pcall(TeleportService.SetTeleportSetting, TeleportService, LESSON_KEY, true)
	end
end

local function finishTutorial()
	if finishedShown then
		return
	end
	finishedShown = true
	offerNext()
	finishUntil = os.clock() + T.FINISH_TIME
	TutorialEvent:FireServer("done")
end

local function markDone(id)
	if not active or done[id] then
		return
	end
	done[id] = true
	if not finishedShown and T.finished(done) then
		finishTutorial()
	end
end

local function stop()
	active = false
	anchor.Parent = nil
	setCurrent(nil)
	ring.Visible = false
	stickGhost.Visible = false
	pointer.Enabled = false
	pointer.Adornee = nil
end

local function startCoach()
	active = true
	done, dropped = {}, {}
	finishedShown, skipped = false, false
	campHintsShown = {}
	current = nil
end

local function onOk()
	if current == "finish" then
		finishUntil = 0
	elseif current then
		markDone(current)
	end
end
okButton.MouseButton1Click:Connect(onOk)
tapArea.MouseButton1Click:Connect(onOk)
stripTap.MouseButton1Click:Connect(function()
	local s = current and T.STEPS[current]
	if not stripOpen then
		stripSince, stripDismissed = os.clock(), false -- снова развернуть
	elseif s and s.button then
		onOk()
	else
		stripDismissed = true -- шаг остаётся: стрелка и обводка кнопки ведут дальше
	end
end)

local function skipTutorial()
	skipped = true
	requested = false
	TutorialEvent:FireServer("done") -- пропустил — больше не навязываем; в лобби можно пройти заново
	stop()
end
skipButton.MouseButton1Click:Connect(skipTutorial)
stripClose.MouseButton1Click:Connect(skipTutorial)

------------------------------------------------------------------
-- Что сделал игрок
------------------------------------------------------------------
local lastPocket = player:GetAttribute("Pocket") or 0
player:GetAttributeChangedSignal("Pocket"):Connect(function()
	local pocket = player:GetAttribute("Pocket") or 0
	if pocket > lastPocket then
		lootAt = os.clock()
		for level = 1, #Config.Creeps.levels do
			if atCamp(level) then -- живой он или нет, не смотрим: золото приходит, когда лагерь уже зачищен
				campLootAt = lootAt
			end
		end
		if lastPocket <= 0 then
			pocketSince = os.clock() -- карман начал наполняться: отсюда считаем, как давно не сдавали
		end
	elseif pocket < lastPocket and (player:GetAttribute("Depositing") ~= nil or player:GetAttribute("AtBase")) then
		depositSeenAt = os.clock()
		pocketSince = os.clock()
	end
	lastPocket = pocket
end)
-- Покупают из любого места, а отмеченное покупается само: реликвий стало меньше — покупка была
local lastShards = player:GetAttribute("Shards") or 0
player:GetAttributeChangedSignal("Shards"):Connect(function()
	local shards = player:GetAttribute("Shards") or 0
	if shards < lastShards and done.deposit then
		markDone("shop")
	end
	lastShards = shards
end)
-- «Бейте волков» закрывает не опыт и не золото (их дают и башни), а зачищенный лагерь: его считает сервер (camps)
local lastXp = player:GetAttribute("XP") or 0
player:GetAttributeChangedSignal("XP"):Connect(function()
	local xp = player:GetAttribute("XP") or 0
	if xp > lastXp then
		markDone("move")
	end
	lastXp = xp
end)

player:GetAttributeChangedSignal("CD_Q"):Connect(function()
	if player:GetAttribute("CD_Q") ~= nil then
		markDone("skill")
	end
end)
player:GetAttributeChangedSignal("CD_W"):Connect(function()
	if player:GetAttribute("CD_W") ~= nil then
		markDone("skillF")
	end
end)
for _, attr in ipairs({ "Skill_Q", "Skill_W" }) do
	player:GetAttributeChangedSignal(attr):Connect(function()
		refreshCard()
	end)
end

ProximityPromptService.PromptTriggered:Connect(function(prompt, who)
	if who ~= player then
		return
	end
	-- Портал «Учебный матч» на площади лобби (кнопку на него вешает TutorialServer)
	if prompt.Name == "TutorialPortal" then
		if not inMatch() and lobby.status ~= "queued" and lobby.status ~= "moving" then
			requested = true -- сбрасывается, если заявку отменили (см. LobbyEvent ниже)
			portalLeft = 0
			-- Учебный бот медленнее лёгкого (Config.Bot.levels.tutorial); пока его нет в сборке — лёгкий
			LobbyEvent:FireServer("bot", Config.Bot.levels.tutorial and "tutorial" or "easy")
		end
		return
	end
end)
-- Укрепление засчитано по личному ответу сервера: общую кнопку мог погасить напарник (отчёт dot 393)
player:GetAttributeChangedSignal("Fortified"):Connect(function()
	markDone("defense")
end)
-- Пушка засчитана, когда сервер посадил за неё: место мог на миг раньше занять напарник (отчёт dot 382)
player:GetAttributeChangedSignal("Gunner"):Connect(function()
	if player:GetAttribute("Gunner") ~= nil then
		markDone("defense")
	end
end)

StateEvent.OnClientEvent:Connect(function(s)
	if type(s) ~= "table" or s.notice then
		return
	end
	local wasIn = state ~= nil and state.phase ~= "ended"
	state = s
	local nowIn = s.phase ~= "ended"
	if s.lesson and s.result ~= nil then
		offerNext() -- учебный бой доигран, даже если подсказки пропустили крестиком (отчёт dot 347)
	end
	if nowIn and not wasIn then
		lootAt, tip = os.clock(), nil
		battleAt = os.clock()
		if s.matchId == nil or s.matchId ~= tipMatch then -- вернулся в тот же матч: советы не повторяем
			tipMatch, tipsShown = s.matchId, {}
			strongTurn = nil -- новый матч начинается с того же хода: срок похода в лагерь считаем заново
			readyAt, restTurn, campBack = os.clock(), nil, false
		end
		-- начался матч: обучение, если игрок просил или ещё не проходил
		-- Урок только против бота: в первом бою с живым игроком новичку остаются подсказки над лагерями
		if s.vsBot and (requested or s.lesson or player:GetAttribute("TutorialDone") == false) then
			if s.matchId ~= nil and s.matchId == lessonMatch then
				active = not skipped -- вернулся в тот же бой: урок с того же места, пропущенный молчит (отчёт dot 357)
			else
				startCoach()
				lessonMatch = s.matchId
			end
		end
		requested = false
	elseif not nowIn and wasIn then
		if lessonPassed then -- не active: при выходе из матча сторона снимается раньше, чем приходит «матч окончен»
			lessonPassed = false
			nextOffer, nextOfferUntil = true, nil -- урок пройден: в лобби позовём в бой посложнее
		end
		stop()
	end
	if active then
		if current == "grow" or current == "carry" or current == "move" or current == "fight" or current == "regrow" or current == "strong" then
			refreshCard() -- в тексте живые числа казны и номер лагеря
		end
		-- «Ещё лагерь» сделан, когда казна набрала на уровень: открылся выбор или уровень уже вырос
		if s.army and (s.army.choice or (s.army.level or 1) >= 2) then
			markDone("grow")
		end
		if (s.camps or 0) > 0 then
			markDone("move")
			markDone("fight")
		end
		-- Взнос и решение армии считает сервер (gave, votes): порядок, в котором дошли карман, казна и закрытие окна,
		-- значения не имеет (отчёт dot 265). Решение, принятое за игрока по сроку, не засчитано: подсказка
		-- всплывёт на следующем уровне армии.
		if (s.gave or 0) > 0 then
			markDone("deposit")
		end
		if (s.votes or 0) > 0 then
			markDone("choice")
		end
		if s.phase ~= "pause" and current == "pause" then
			markDone("pause")
		end
	end
end)

LobbyEvent.OnClientEvent:Connect(function(info)
	if type(info) ~= "table" then
		return
	end
	lobby = info
	-- Заявку на учебный матч отменили: следующий матч обычный. Матч мог начаться в ту же секунду,
	-- поэтому проверяем чуть позже.
	if requested and info.status ~= "queued" then
		task.delay(1, function()
			if requested and not inMatch() and lobby.status ~= "queued" then
				requested = false
			end
		end)
	end
end)

------------------------------------------------------------------
-- Подсказки над лагерями при первой встрече
------------------------------------------------------------------
-- Строкой под верхней плашкой боя, а не над лагерем: вблизи надпись над ним уходила под плашку (снимок из Studio)
local hintLabel = make("TextLabel", {
	Name = "CampHint",
	BackgroundColor3 = Color3.fromRGB(28, 26, 34),
	BackgroundTransparency = 0.15,
	Font = Enum.Font.GothamBold,
	TextWrapped = true,
	TextColor3 = Color3.new(1, 1, 1),
	Text = "",
	Visible = false,
}, gui)
corner(hintLabel)
make("UIStroke", { Color = YELLOW, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, hintLabel)
make("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, hintLabel)
local HINT_H = 44 -- две строки текста, на узком телефоне три
local hintUntil = 0
local hintKind, hintSeen, hintAt = nil, 0, 0 -- чей лагерь на экране, сколько секунд его видно, прошлый кадр
local function campHint(kind)
	hintLabel.Text = T.CAMP_HINTS[kind]
	hintKind, hintSeen = kind, 0
	hintUntil = os.clock() + CAMP_HINT_TIME
end
local function hintFrame(now, hidden)
	hintLabel.Visible = now < hintUntil and not hidden
	if hintLabel.Visible and hintKind then
		hintSeen += math.min(now - hintAt, 1)
		if hintSeen >= T.campHintRead(hintKind) then -- сменилась раньше — придёт ещё раз (отчёт dot 382)
			campHintsShown[hintKind] = true
		end
	elseif now >= hintUntil then
		hintKind = nil
	end
	hintAt = now
	UiFitTop.setSlot("hint", hintLabel.Visible and HINT_H or nil)
	if hintLabel.Visible then
		local y, x, w = UiFitTop.slotPlace(gui, "hint")
		hintLabel.AnchorPoint = Vector2.new(x and 0 or 0.5, 0)
		hintLabel.Position = x and UDim2.fromOffset(x, y) or UDim2.new(0.5, 0, 0, y)
		hintLabel.Size = UDim2.fromOffset(math.min(w or 440, 440), HINT_H)
		hintLabel.TextSize = x and 12 or 15
	end
end

-- Телефон: подсказка лагеря встаёт на место полосы урока. Шаг про золото она не закрывает, а у первых зверей
-- ждёт, пока игрок прочтёт, как бить (отчёт dot 419)
local STRIP_FIRST = 5 -- не меньше стольких секунд полосе «Бейте зверей» до подсказки лагеря
local function stripTime() -- «Бейте зверей» сворачивается к приходу подсказки: после неё полный текст уже не нужен
	return math.max(current == "fight" and STRIP_FIRST or STRIP_TIME, stripRead)
end
local function stripFirst(now)
	if not UiFitTop.compact(gui) then
		return false
	end
	return current == "move" or current == "deposit" or current == "carry"
		or current == "fight" and not stripDismissed and now - stripSince < stripTime()
end

local function checkCamps(root)
	local folder = workspace:FindFirstChild("Creeps")
	if not folder then
		return
	end
	-- лагеря стоят ближе двух таких расстояний: говорим про ближайший живой, остальные ждут своей очереди (отчёт dot 367)
	-- пока урок ведёт к первым зверям, про чужой лагерь говорим, только если герой уже в нём: в бою его относит (Studio, 2009a932)
	local own = current == "fight" and easyCamp() or nil
	local best, near = nil, CAMP_HINT_RADIUS
	for _, m in ipairs(folder:GetChildren()) do
		local kind = m.Name == "CampMarker" and m:GetAttribute("CampKind")
		local bill = kind and m:FindFirstChildOfClass("BillboardGui")
		if kind and (not bill or bill.Enabled) then -- лагерь не зачищен: метка видна
			local d = m.Position - root.Position
			local far = Vector3.new(d.X, 0, d.Z).Magnitude
			local level = m:GetAttribute("CampLevel")
			if far < near and (own == nil or level == own or far < REACH_CAMP) then
				best, near = kind, far
			end
		end
	end
	if best and best ~= hintKind and not campHintsShown[best] and T.CAMP_HINTS[best] then
		campHint(best)
	end
end

------------------------------------------------------------------
-- Каждый кадр: шаг, обводка, стрелки
------------------------------------------------------------------
local function placeRing(target)
	if not shownOnScreen(target) then
		ring.Visible = false
		return
	end
	local pos, size = target.AbsolutePosition, target.AbsoluteSize
	local screen = target:FindFirstAncestorWhichIsA("ScreenGui")
	if screen and not screen.IgnoreGuiInset then
		pos += GuiService:GetGuiInset() -- у этого экрана координаты ниже верхней полосы Roblox
	end
	ring.Position = UDim2.fromOffset(pos.X - 6, pos.Y - 6)
	ring.Size = UDim2.fromOffset(size.X + 12, size.Y + 12)
	ringArrow.Visible = pos.Y >= 56 -- выше экрана стрелку не видно, хватит обводки
	ring.Visible = true
end

-- Шаг обучения на этот кадр. Возвращает, на что указать: цель в мире и кнопку на экране.
local function coachFrame(now, root)
	-- Шаг «Бегите в лес» засчитан у лагеря 1 уровня
	if root and not done.move then
		local x, z = T.place(Config, mySide(), "camp" .. easyCamp())
		if x and Vector2.new(x - root.Position.X, z - root.Position.Z).Magnitude < REACH_CAMP then
			markDone("move")
		end
	end
	-- Подсказка-событие ушла по времени, если игрок её не выполнил (выбор бойца закрывается сам)
	if current and T.isEvent(current) and current ~= "choice" and current ~= "pause"
		and now - shownAt > T.EVENT_TIMEOUT then
		dropped[current == "fortify" and "defense" or current] = true
	end
	if current == "intro" and now - shownAt > 20 then
		markDone("intro") -- вступление не держит игрока, если он не заметил кнопку
	end

	-- лагерь по силам: зовём те же секунды, что и совет, раз в ход; пока герой бьётся в нём, время стоит
	if strongTurn ~= (state and state.turn) then
		strongTurn, strongLeft = state and state.turn, T.TIP_WALK_TIME
	end

	local id
	if finishedShown and now < finishUntil then
		id = "finish"
	else
		id = T.pick(snapshot(), done, dropped)
	end
	setCurrent(id)
	if id then
		return T.target(id, touch)
	end
	return nil, nil
end

-- Окно первой способности в учебном бою открывается на своём шаге урока. Пропустил урок или не дошёл до казны
-- за первый ход — открывается сразу, без способности играть не оставляем.
local function letSkill()
	local ready = nil
	if mySide() ~= nil and state ~= nil and state.phase ~= "ended" then
		ready = (not active or done.deposit or current == "skill" or (state.turn or 1) >= 2) or nil
	end
	if player:GetAttribute("LessonSkill") ~= ready then
		player:SetAttribute("LessonSkill", ready)
	end
end

-- Открыто окно способностей: подсказки урока ложились бы поверх него
local function skillWindowOpen()
	local modal = playerGui:FindFirstChild("SkillsModal")
	return modal ~= nil and (shownOnScreen(modal:FindFirstChild("Upgrade")) or shownOnScreen(modal:FindFirstChild("Pick")))
end

-- Раскрыта плашка хода на телефоне (DraftUI)
local function headerOpen()
	local battle = playerGui:FindFirstChild("BattleUI")
	local header = battle and battle:FindFirstChild("Header")
	return header ~= nil and header:GetAttribute("Open") == true
end

-- Открыта лавка гоблина или большая карта: этот слой выше неё, поэтому подсказки ждут и на телефоне, и на компьютере.
-- Выбор армии важнее их, его урок показывает как обычно.
local function shopOpen()
	local map = playerGui:FindFirstChild("BattleMapBig")
	if map and map.Enabled then
		return screenTarget("choice") == nil
	end
	local shop = playerGui:FindFirstChild("ShopUI")
	local window = shop and shop.Enabled and shop:FindFirstChild("Shop")
	return window and window.Visible and screenTarget("choice") == nil or false
end

-- Совет первых боёв на этот кадр (T.tip). Время идёт, только пока совет на экране; закрыло окном — ждёт.
-- busy — место полосы занято напоминанием про карман: важнее него только Рог, остальные советы ждут
-- Срок «в лес не пошёл» идёт, только пока там есть кого бить: в передышке и у пустых лагерей он стоит на нуле.
-- Иначе в начале хода, когда звери вернулись, новичка сразу звали к пушке (отчёт dot 389)
local function watchForest(now)
	if not inMatch() or not state then
		return
	end
	local wolves, boars = campCleared(1), campCleared(2)
	if wolves or boars then
		restTurn = restTurn or state.turn -- номер хода меняется раньше, чем звери возвращаются
	elseif restTurn and restTurn ~= state.turn then -- не по одной метке: дальнюю телефон выгружает и посреди хода
		restTurn, campBack, tipsShown.forest = nil, true, nil
	end
	if state.phase == "pause" or wolves and boars then
		readyAt = now
	end
	if state.phase == "pause" then
		battleAt = now
	end
end

-- Ближайший живой лагерь по силам. Зовём, пока герой цел, не сидит за пушкой и не стоит в живом лагере (тогда nil, true)
local function nearCamp()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	if not root or player:GetAttribute("Gunner") ~= nil then
		return nil
	end
	local hurt = hum and hum.Health < hum.MaxHealth * T.TIP_MORE_HEALTH
	local folder = workspace:FindFirstChild("Creeps")
	local hero, best, near = player:GetAttribute("HeroLevel") or 1, nil, math.huge
	for _, m in ipairs(folder and folder:GetChildren() or {}) do
		local level = m.Name == "CampMarker" and m:GetAttribute("CampSide") == mySide() and m:GetAttribute("CampLevel")
		local bill = level and m:FindFirstChildOfClass("BillboardGui")
		if bill and bill.Enabled then
			local x, z = T.place(Config, mySide(), "camp" .. level)
			local far = x and Vector2.new(x - root.Position.X, z - root.Position.Z).Magnitude or math.huge
			if far < REACH_CAMP then
				return nil, true
			end
			-- волки и кабаны посильны с начала, остальные — по цифре над лагерем
			if not hurt and (level <= 2 or Config.Creeps.levels[level].rec <= hero) and (far < near or level == moreCamp and tip == "more") then
				best, near = level, level == moreCamp and tip == "more" and -1 or far -- начатый поход не меняем на ходу
			end
		end
	end
	return best
end

-- Последняя добыча или сдача этого хода. Начало хода — дело совета про лес
local function workedAt()
	local at = math.max(lootAt, depositSeenAt)
	return at > battleAt and at or nil
end

local function novice()
	local profile = ProfileClient.profile
	-- "readonly": настоящий прогресс не загрузился, нули в копии ничего не значат (отчёт dot 467)
	return profile ~= nil and ProfileClient.status ~= "readonly" and T.novice(PlayerStats.realWins(profile),
		PlayerStats.realMatches(profile), Config.Bot.easyUntilWins, PlayerStats.normalTooHard(profile, Config.Bot),
		-- botLevel — название сложности; с живым соперником его нет
		state ~= nil and state.botLevel == Config.Bot.levels.normal.name and PlayerStats.botWins(profile, "normal") == 0)
end

-- Новичок бьётся в лагере или ему пора в следующий: напоминание про полный карман подождёт, пока он не пропустит совет
local function moreFirst()
	if not novice() or current ~= nil or state.phase == "pause" then
		return false
	end
	local near, inCamp = nearCamp()
	return inCamp or near ~= nil and (tip == "more" or workedAt() ~= nil and moreFor ~= workedAt()), inCamp
end

-- Полный карман: уже позвали домой — зов в лагерь его не перебивает, пока до казны можно добежать (отчёт dot 493: герой
-- встал из-за пушки, и строка тут же сменилась). Всё-таки пошёл в лагерь и добыл там — снова сначала звери; золото
-- за башню по дороге не в счёт (отчёт dot 502)
local heavyUntil, heavyLoot = 0, 0
local function heavyWaits(now)
	local first, inCamp = moreFirst()
	if not first then
		heavyUntil, heavyLoot = now + T.TIP_WALK_TIME, lootAt
		return false
	end
	if campLootAt > heavyLoot then
		heavyUntil = 0
	end
	return inCamp or now >= heavyUntil
end

local tipClock = 0
local function tipFrame(now, free, busy)
	local dt = math.min(now - tipClock, 1)
	tipClock = now
	watchForest(now)
	if not free then
		return nil
	end
	local snap = {
		novice = novice(),
		hornNews = ProfileClient.profile ~= nil and ProfileClient.status ~= "readonly" and T.hornNews(PlayerStats.realWins(ProfileClient.profile)),
		horn = player:GetAttribute("HornOpen") == true and (player:GetAttribute("CD_Horn") or 0) <= workspace:GetServerTimeNow(),
		pocket = player:GetAttribute("Pocket") or 0,
		gave = state.gave,
		pocketIdle = now - pocketSince,
		lootIdle = now - lootAt,
		camp = not (campCleared(1) and campCleared(2)),
		next = player:GetAttribute("Gunner") == nil and strongCamp() or nil,
		cannon = freeCannon() ~= nil and player:GetAttribute("Gunner") == nil
			and not atCamp(strongCamp()) and not atCamp(1) and not atCamp(2), -- уже в лагере: к пушке не отзываем
		refuse = now - math.max(lootAt, forestAt, readyAt),
		back = campBack and lootAt < readyAt and now - readyAt or nil,
		pause = state.phase == "pause",
	}
	local worked = workedAt()
	if tip == "more" then
		moreFor = worked -- сдал по дороге: тот же зов заново не начинаем
	end
	snap.more, snap.inCamp = nearCamp()
	snap.moreIdle = worked and now - worked
	if tip == "more" and snap.more then
		moreCamp = snap.more -- выбранный лагерь зачистил напарник: ведём к другому живому (отчёт dot 462)
	end
	tipsShown.more = worked ~= nil and moreFor == worked or nil
	if tipTurn ~= state.turn then
		tipTurn, tipsShown.next, tipsShown.cannon, tipsShown.help = state.turn, nil, nil, nil -- звери отдыхают каждый ход: и советы раз в ход
	end
	if tip then
		if tip == "horn" or not busy and not (snap.pause and T.TIP_WALK[tip]) then
			tipLeft -= dt
		end
		if tipLeft <= 0 or not T.tipHolds(tip, snap) then
			tip = nil
		end
	end
	local new = T.tip(snap, tipsShown)
	if new == "horn" or new and not tip and not busy then -- Рог важнее: он открывается, когда пали внешние башни
		tip, tipLeft = new, (new == "cannon" or new == "next" or new == "help" or new == "more") and T.TIP_WALK_TIME or T.TIP_TIME
		tipsShown[new] = true
		if new == "forest" then
			forestAt = now
		elseif new == "more" then
			moreFor, moreCamp = worked, snap.more
			tipsShown.next = tipsShown.next or snap.more >= 3 or nil -- к сильному лагерю уже позвали
		end
	end
	if busy and tip ~= "horn" or snap.pause and T.TIP_WALK[tip] then
		return nil
	end
	return tip
end

local campCheckAt = 0
local frameAt = os.clock() -- время прошлого кадра
RunService.RenderStepped:Connect(function()
	local now = os.clock()
	local bounce = math.abs(math.sin(now * 4)) * 8
	ringArrow.Position = UDim2.new(0.5, 0, 0, -4 - bounce)
	stickArrow.Position = UDim2.new(0.5, 0, 0, 10 - bounce)
	ringStroke.Transparency = 0.15 + 0.35 * math.abs(math.sin(now * 3))

	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")

	-- окно решения по армии на телефоне во весь экран, раскрытая плашка хода — на пол-экрана: карточка, полосы и
	-- обводки ждут, пока их закроют
	local shopping = shopOpen()
	local choosing = shopping or touch and (screenTarget("choice") ~= nil or headerOpen())
	-- строка лагеря под окном не видна: её время стоит, а новый лагерь не отмечаем показанным
	local hintHidden = not inMatch() or choosing or skillWindowOpen() or state ~= nil and state.army ~= nil and state.army.choice ~= nil
	local dt = now - frameAt
	if hintHidden and hintUntil > frameAt then
		hintUntil += dt
	end
	frameAt = now

	-- Подсказки над лагерями: пока идёт обучение или игрок его ещё не прошёл
	if root and not hintHidden and (active or not tutorialDone()) and not skipped and now >= campCheckAt and not stripFirst(now) then
		campCheckAt = now + 0.5
		checkCamps(root)
	end

	local worldName, screenName = nil, nil
	if active and inMatch() then
		worldName, screenName = coachFrame(now, root)
	elseif current then
		stop()
	end
	letSkill()
	local covered = current ~= nil and (shopping or skillWindowOpen() or headerOpen()
		or (choosing or screenTarget("choice") ~= nil) and current ~= "choice") -- и на компьютере карточка ждёт выбор армии
	if current == "strong" and not covered and not atCamp(strongCamp()) then
		strongLeft -= dt
	end
	if covered then
		screenName, shownAt = nil, now
		if current == "finish" then
			finishUntil += dt
		end
		if not stripDismissed then
			stripSince = now -- время полосы пойдёт, когда окно закроют
		end
	end

	-- Карточка (компьютер) и полоса (телефон): только когда текст уже отрисован — иначе на слабой машине
	-- секунды висит пустая тёмная рамка, пока грузится шрифт (живой тест: 6–9 кадров в секунду)
	card.Visible = wantCard and current ~= nil and not covered and textDrawn(bodyText, shownAt)
	local s = current and T.STEPS[current]
	local stripLife = (s and s.button) and 20 or stripTime()
	-- на телефоне подсказка лагеря встаёт на место полосы: срок полосы в это время стоит
	if (current == "deposit" or current == "carry") and stripFirst(now) then
		hintUntil = 0 -- лагерь уже побеждён, а его подсказка ещё висит
	end
	local yields = UiFitTop.compact(gui) and now < hintUntil and not hintHidden
	if yields and not stripDismissed then
		stripSince = math.min(stripSince + dt, now)
	end
	local open = not stripDismissed and now - stripSince < stripLife
	if open ~= stripOpen then
		drawStrip(open)
	end
	strip.Visible = wantStrip and current ~= nil and not covered and textDrawn(stripText, stripSince) and not yields
	if strip.Visible then
		local sx, sy = phoneStrip()
		strip.Position = UDim2.fromOffset(sx, sy)
	end

	-- Напоминание про карман: в любом матче. Пока карточка обучения сама зовёт в казну, молчим.
	local nudge = nil
	local body = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	local dead = body ~= nil and body.Health <= 0 -- погиб: никуда не зовём до возрождения
	-- Пока открыт выбор бойца, полоса не нужна: окно выбора стоит на том же месте.
	-- Подсказка-событие (вторая способность, магазин) тоже важнее: две просьбы разом новичок не разберёт (отчёт dot 419).
	if inMatch() and not dead and not choosing and not skillWindowOpen() and not (current and T.isEvent(current)) and current ~= "deposit" and current ~= "carry" and state and state.army and not state.army.choice
		and player:GetAttribute("Depositing") == nil and not player:GetAttribute("AtBase") then -- на базе золото уходит само
		local a = state.army
		nudge = T.pocketNudge(player:GetAttribute("Pocket") or 0, a.treasury, a.nextPrice, now - pocketSince)
		if nudge == "heavy" and heavyWaits(now) then
			nudge = nil
		end
	end
	-- Советы первых боёв: уроку нечего показать (закончен или ждёт следующего решения армии), окон поверх нет, строка вожака не занимает место полосы
	local advice = tipFrame(now, inMatch() and current == nil and not choosing and not skillWindowOpen() and state ~= nil
		and state.phase ~= "ended" and state.army ~= nil and not state.army.choice and player:GetAttribute("Depositing") == nil
		and not (player:GetAttribute("AtBase") and (player:GetAttribute("Pocket") or 0) > 0)
		and not (UiFitTop.compact(gui) and UiFitTop.slotShown("boss")), dead or nudge ~= nil)
	nudge = advice or nudge
	if nudge and not nudgeSince then
		nudgeSince = now
	elseif not nudge and not nextOffer then
		nudgeSince = nil
	end
	-- После учебного матча, уже в лобби: зовём в круг «1 против бота», а в круге обводим выбор сложности
	local nextHint = nil
	if nextOffer then
		if inMatch() or lobby.status == "queued" or lobby.status == "moving" then
			nextOffer = false
		elseif mySide() == nil and not rewardOpen() then -- сначала игрок закрывает окно награды
			nextOfferUntil = nextOfferUntil or (now + T.NEXT_TIME)
			if now >= nextOfferUntil then
				nextOffer = false
			else
				local panel = player:GetAttribute("LobbyPanel")
				nextHint = T.nextHint({
					zone = panel == "zone",
					panel = panel ~= nil,
					difficulty = shownOnScreen(difficultyRow()),
					guest = lobby.party ~= nil and not lobby.party.isLeader,
					away = player:GetAttribute("InHomeBase") ~= nil or player:GetAttribute("InTrials") ~= nil,
				})
			end
		end
	end
	-- Пока зовём в бой, квест замка в лобби молчит (HomeQuestUI); после приглашения для первого боя остаётся
	-- лёгкий бот (ModeSelect), до начала любого матча
	local step = player:GetAttribute("LessonNext")
	local want = nextOffer and "go" or (step ~= nil and not inMatch() and lobby.status ~= "moving") and "easy" or nil
	if step ~= want then
		player:SetAttribute("LessonNext", want)
	end
	local goNext = nextHint == "go"
	-- в чужом круге открыта панель: полоса легла бы на неё, остаётся только стрелка
	local nextBanner = goNext and player:GetAttribute("LobbyPanel") == nil
	if nextBanner and not nudgeSince then
		nudgeSince = now
	end
	local cardH = touch and card.Visible and UiFitTop.compact(gui) and card.AbsoluteSize.Y or nil -- короткая карточка телефона стоит там же
	local stripNow = stripOpen and stripH or GOAL_H
	UiFitTop.setSlot("strip", strip.Visible and stripNow or cardH)
	-- телефон: рядом вожак, его строка важнее напоминания про карман
	pocketBanner.Visible = (nudge ~= nil or nextBanner) and textDrawn(pocketBanner, nudgeSince or now)
		and not (UiFitTop.compact(gui) and UiFitTop.slotShown("boss"))
	UiFitTop.setSlot("pocket", pocketBanner.Visible and inMatch() and (touch and STRIP_H or 34) or nil)
	hintFrame(now, hintHidden)
	pocketBanner.Size = touch and UDim2.fromOffset(touchWidth(), touchWidth() < 240 and 54 or 44) or UDim2.fromOffset(460, 34)
	pocketBanner.TextSize = touch and 13 or 15
	if touch then
		-- телефон: полоса в той же свободной середине, под карточкой обучения
		local x, y, w = phoneStrip()
		local below = strip.Visible and (y + stripNow + 4) or y
		pocketBanner.AnchorPoint = Vector2.zero
		pocketBanner.Position = UDim2.fromOffset(x, below)
		pocketBanner.Size = UDim2.fromOffset(w, STRIP_H)
	else
		pocketBanner.AnchorPoint = Vector2.new(0.5, 0)
		pocketBanner.Position = UDim2.new(0.5, 0, 0, (UiFitTop.slotPlace(gui, "pocket"))) -- под верхней плашкой боя, а не на ней
		-- карточка обучения слева уходит ниже полосы, чтобы они не наложились
		card.Position = UDim2.new(0, 10, 0, nudge and 162 or 120)
	end
	if nextBanner then
		pocketBanner.Text = touch and T.NEXT.touch or T.NEXT.pc
		pocketStroke.Transparency = 0.4
	end
	if nudge then
		local strong = nudge == "next" and strongCamp() or nudge == "more" and moreCamp or nil
		pocketBanner.Text = T.pocketText(nudge, touch, {
			camp = strong,
			name = strong and Config.Creeps.levels[strong].name,
			gold = player:GetAttribute("Pocket") or 0,
			level = (state.army.level or 1) + 1,
		}, pad)
		pocketStroke.Transparency = nudge == "ready" and (0.1 + 0.5 * math.abs(math.sin(now * 3))) or 0.4
		if nudge == "forest" then
			worldName = worldName or "campEasy"
		elseif nudge == "next" or nudge == "more" then
			worldName = worldName or "camp" .. (strong or 3)
		elseif nudge == "cannon" or nudge == "help" then
			worldName = worldName or "cannon"
		elseif nudge == "horn" then
			screenName = screenName or "horn"
		elseif nudge == "small" then
			worldName = worldName or "treasury"
		end
		-- хватает на уровень: стрелка на базу, если обучение сейчас ни на что не указывает
		if nudge == "ready" and not worldName and not screenName then
			worldName = "treasury"
		end
	end

	-- Стрелка в мире и обводка на экране
	local part = nil
	local overCamp = false
	if goNext then
		part = lobbyZoneAnchor(T.NEXT_MODE)
	elseif worldName and inMatch() then
		part = worldTarget(worldName)
		overCamp = string.sub(worldName, 1, 4) == "camp"
	elseif portalLeft > 0 and not tutorialDone() and mySide() == nil and lobby.status ~= "queued" and lobby.status ~= "moving"
		and player:GetAttribute("LobbyPanel") == nil and player:GetAttribute("InHomeBase") == nil and player:GetAttribute("InTrials") == nil then
		part = tutorialPortalAnchor()
		if part then
			local dt = math.min(now - portalClock, 1)
			portalLeft -= dt
			if portalTurn > 0 and root then
				local step = math.min(dt, 0.1) -- после подвисания не поворачиваем рывком
				lookAtPortal(part.Position, root.Position, math.clamp(step / portalTurn, 0, 1))
				portalTurn -= step
			end
		end
	end
	portalClock = now
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	if hum and hum.Health <= 0 then
		part = nil -- герой погиб: до возрождения вести некого
	end
	pointer.Adornee = part
	pointer.Enabled = part ~= nil
	-- над лагерем висит его цифра с названием (150×74 точки, Heroes/Creeps): стрелка встаёт над надписью, а не на ней
	pointer.StudsOffset = Vector3.new(0, overCamp and 0 or 7, 0)
	pointer.SizeOffset = Vector2.new(0, overCamp and CAMP_LIFT or 0)
	if part and root then
		local dist = (part.Position - root.Position).Magnitude
		pointerText.Text = dist > 25 and string.format("Сюда · %d", math.floor(dist)) or "Сюда"
	end
	if not part and anchor.Parent then
		anchor.Parent = nil
	end
	stickGhost.Visible = screenName == "stick"
	if nextHint == "pick" then
		ringCaption.Visible = false -- под рядом сложности сразу кнопка «В бой»: подпись закрыла бы её
		placeRing(difficultyRow())
	elseif screenName and screenName ~= "stick" then
		ringCaption.Visible = current ~= nil and T.caption(current, touch) ~= nil
		ringCaption.AnchorPoint = Vector2.zero
		ringCaption.Position = UDim2.new(0, 0, 1, 6)
		ringCaption.Size = UDim2.new(1, 0, 0, 30)
		ringCaption.TextSize = 16
		local target = screenTarget(screenName)
		placeRing(target)
		if ring.Visible and ringCaption.Visible and ring.Position.Y.Offset + ring.Size.Y.Offset + 40 > gui.AbsoluteSize.Y then
			-- маленький телефон: под окном места нет, подпись встаёт в нём на строку совета (отчёт dot 397)
			local line = target:FindFirstChild("Focus")
			if line then
				ringCaption.Position = UDim2.fromOffset(6, line.AbsolutePosition.Y - target.AbsolutePosition.Y + 6)
				ringCaption.Size = UDim2.new(1, -12, 0, math.max(18, line.AbsoluteSize.Y))
				ringCaption.TextSize = 14
			end
		end
	else
		ring.Visible = false
	end
end)

-- Новичок долистал слайды первого входа (IntroUI): минуту ведём его к учебному порталу
local function leadToPortal()
	if player:GetAttribute("IntroFinished") and not tutorialDone() then
		portalLeft, portalTurn, portalLook = T.PORTAL_TIME, PORTAL_TURN, nil
	end
end
player:GetAttributeChangedSignal("IntroFinished"):Connect(leadToPortal)
leadToPortal() -- слайды могли долистать раньше, чем загрузился этот скрипт

-- Профиль пришёл позже начала матча и говорит «не пройдено»: обучение начинается сейчас
player:GetAttributeChangedSignal("TutorialDone"):Connect(function()
	if player:GetAttribute("TutorialDone") == false and inMatch() and not active and not skipped then
		startCoach()
	end
end)

player:GetAttributeChangedSignal("MatchSide"):Connect(function()
	if mySide() == nil then
		stop()
		hintUntil = 0
	end
end)
