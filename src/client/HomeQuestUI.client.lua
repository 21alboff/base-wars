-- LocalScript "HomeQuestUI" -> StarterPlayerScripts.Client
-- Начальный квест своего замка на экране игрока: «!» над гоблином-управляющим, разговор, договор, карточка задания,
-- светящаяся дорожка до цели, круг и контур у того, с чем взаимодействовать, облёт острова в конце (HomeTour).
-- Ещё окно здания у таблички свободного места, стол управляющего (сбор монет и обмен) и вращение пилы на лесопилке.
-- Правила — Shared.HomeQuest, состояние берётся из копии профиля, всё решает сервер (Server.HomeBase.Quest).

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Economy = require(Shared:WaitForChild("Economy"))
local Rules = require(Shared:WaitForChild("HomeBaseRules"))
local HomeQuest = require(Shared:WaitForChild("HomeQuest"))
local HomeWorlds = require(Shared:WaitForChild("HomeWorlds"))
local Races = require(Shared:WaitForChild("Races"))
local ProfileClient = require(script.Parent:WaitForChild("ProfileClient"))
local HomeTour = require(script.Parent:WaitForChild("HomeTour"))
local UiFit = require(script.Parent:WaitForChild("UiFit"))
local OneWindow = require(script.Parent:WaitForChild("OneWindow"))
local RequestEvent = ReplicatedStorage:WaitForChild("HomeBaseRemotes"):WaitForChild("Request")

local player = Players.LocalPlayer
local GOLD = Color3.fromRGB(255, 214, 110)
local GREEN, BLUE, GREY = Color3.fromRGB(46, 140, 80), Color3.fromRGB(63, 111, 196), Color3.fromRGB(70, 74, 90)

local function make(className, props, parent)
	local o = Instance.new(className)
	for k, v in pairs(props) do
		o[k] = v
	end
	o.Parent = parent
	return o
end

local function text(parent, name, size, position, textSize, color)
	return make("TextLabel", {
		Name = name, Size = size, Position = position, BackgroundTransparency = 1, Text = "",
		TextColor3 = color or Color3.new(1, 1, 1), Font = Enum.Font.GothamBold, TextSize = textSize,
		TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, TextWrapped = true,
	}, parent)
end

local gui = make("ScreenGui", { Name = "HomeQuest", ResetOnSpawn = false, DisplayOrder = 7 }, player:WaitForChild("PlayerGui"))

------------------------------------------------------------------
-- Окно: разговор, договор, стол управляющего
------------------------------------------------------------------
local W, H, PAD = 480, 276, 16
local window = make("Frame", {
	Name = "Window", Size = UDim2.fromOffset(W, H), BackgroundColor3 = Color3.fromRGB(22, 26, 36),
	BackgroundTransparency = 0.03, BorderSizePixel = 0, Visible = false,
}, gui)
make("UICorner", { CornerRadius = UDim.new(0, 10) }, window)
UiFit.fit(window, { margin = 8 })
OneWindow.add(window, "Visible")
local title = text(window, "Title", UDim2.fromOffset(W - 2 * PAD - 56, 26), UDim2.fromOffset(PAD, 12), 20, GOLD)
local body = text(window, "Body", UDim2.fromOffset(W - 2 * PAD, 146), UDim2.fromOffset(PAD, 58), 16)
body.Font = Enum.Font.GothamMedium

local function button(name, color)
	local b = make("TextButton", {
		Name = name, Size = UDim2.fromOffset(210, 48), BackgroundColor3 = color, TextColor3 = Color3.new(1, 1, 1),
		Font = Enum.Font.GothamBold, TextSize = 16, TextWrapped = true, Text = "",
	}, window)
	make("UICorner", { CornerRadius = UDim.new(0, 8) }, b)
	return b
end
local closeButton = button("Close", Color3.fromRGB(110, 60, 60))
closeButton.Text = "X"
closeButton.Size, closeButton.Position = UDim2.fromOffset(48, 48), UDim2.fromOffset(W - PAD - 48, 8)
UiFit.keepCorner(closeButton, window, 44)
local main, second = button("Main", GREEN), button("Second", BLUE)

local shown = nil -- что открыто: функция, которая заполняет окно заново
local onMain, onSecond = nil, nil
local function close()
	shown = nil
	window.Visible = false
end
closeButton.Activated:Connect(close)
player:GetAttributeChangedSignal("MatchSide"):Connect(close) -- матч начался на этом же сервере: разговор окончен
main.Activated:Connect(function()
	if onMain then
		onMain()
	end
end)
second.Activated:Connect(function()
	if onSecond then
		onSecond()
	end
end)

-- page = { title, text, { надпись, действие }, { надпись, действие }? }
local function fill(page)
	title.Text, body.Text = page[1], page[2]
	main.Text, onMain = page[3][1], page[3][2]
	second.Visible = page[4] ~= nil
	if page[4] then
		second.Text, onSecond = page[4][1], page[4][2]
	end
	local y = H - 48 - 14
	main.Size = UDim2.fromOffset(page[4] and 220 or W - 2 * PAD, 48)
	main.Position = UDim2.fromOffset(PAD, y)
	second.Size, second.Position = UDim2.fromOffset(220, 48), UDim2.fromOffset(W - PAD - 220, y)
end

local function open(f)
	shown = f
	fill(f())
	window.Visible = true
end

local function send(action, arg)
	RequestEvent:FireServer(action, arg)
end

local function myRace()
	local data = ProfileClient.profile
	return player:GetAttribute("HomeRace") or (data and data.base.race) or Races.Default
end

------------------------------------------------------------------
-- Гоблин-управляющий в лобби
------------------------------------------------------------------
local function goblin()
	local castle = workspace:FindFirstChild("LobbyCastle")
	return castle and castle:FindFirstChild("QuestGoblin")
end

-- База, чей квест сейчас у гоблина: купили новую в лавке — у него появляется её квест. nil, если все сданы
local wantRace = nil -- на закрытую базу этой расы игрок пробовал войти: ведём к гоблину за её квестом
local function lobbyRace(data)
	return HomeQuest.pending(data, Races.Order, function(race)
		return Economy.ownsBase(data, race)
	end, wantRace)
end
local ISLANDS = { Kingdom = "Остров Королевства", Midnight = "Пещера Полуночи", Temple = "Горы Лотоса", Pirates = "Остров пиратов" }

local function goalOf(data, race, land)
	return HomeQuest.goal(land.plots, Rules.builtOf(data.base, race, land), Economy.castle(data, race, math.floor(workspace:GetServerTimeNow())), function(id)
		return Economy.plotOffer(data, race, land.plots, id).price
	end)
end

-- Куда звать из лобби, когда квесты сданы: раса базы и её цель (HomeQuest.goal) или nil. Полный склад дохода больше не
-- копит, поэтому он первый: у базы, что стоит сейчас, потом у любой другой. Дальше сбор и стройка на той, что стоит.
local function lobbyCall(data)
	local function owns(r)
		return Races.isValid(r) and Economy.ownsBase(data, r)
	end
	local function look(r)
		local land = HomeQuest.state(data, r) == "done" and HomeWorlds.get(r)
		return land and goalOf(data, r, land) or nil
	end
	-- пустая запись в профиле значит последнюю выбранную расу
	local race = Rules.baseRace(data.base, data.lastRace or player:GetAttribute("Race"), owns, Races.Default)
	local g = look(race)
	if g and g.full then
		return race, g
	end
	for _, r in ipairs(Races.Order) do
		local other = r ~= race and owns(r) and look(r)
		if other and other.full then
			return r, other
		end
	end
	if g and g.kind ~= "wait" then
		return race, g
	end
	return nil
end

local function talkPage()
	local data = ProfileClient.profile
	local race = data and lobbyRace(data) or nil
	local state = race and HomeQuest.state(data, race)
	local call, goal = nil, nil -- квесты сданы: база, куда зовёт карточка, туда гоблин и везёт
	if data and not race and ProfileClient.status ~= "readonly" then
		call, goal = lobbyCall(data)
	end
	local function sail()
		local g = goblin()
		if g then
			g:SetAttribute("SaleAt", workspace:GetServerTimeNow()) -- гоблин радуется (GoblinLife), только у себя
		end
		send("questStart", race or call)
		close()
	end
	if not data then
		return { "Гоблин-управляющий", "Секунду, ищу ваши бумаги. Прогресс ещё загружается.", { "Подождать", close } }
	elseif goal and goal.full then
		return { "Гоблин-управляющий", string.format("%s: склад полон, доход больше не копится. Соберите %d монет.", ISLANDS[call] or Races.get(call).name, goal.stored),
			{ "Отплыть к замку", sail }, { "Позже", close } }
	elseif not race then
		return { "Гоблин-управляющий", "Замок работает, лесопилка и каменоломня копят монеты. Заходите почаще и собирайте доход.\n\n"
			.. "Купите в лавке новую базу, и у меня появится квест на неё.", { "Отплыть к замку", sail }, { "Позже", close } }
	end
	local name = ISLANDS[race] or Races.get(race).name
	local step = HomeQuest.step(data, race)
	if step ~= "talk" then
		return { name, "Мы ещё не закончили. " .. HomeQuest.text(data, race, step) .. ".", { "Отплыть к замку", sail }, { "Позже", close } }
	elseif state == "free" then
		return { name, "Эта база у вас уже открыта. Но договор мы так и не подписали! Покажу пристань, башню "
			.. "и как лесопилка с каменоломней приносят монеты.", { "Отплыть к замку", sail }, { "Позже", close } }
	elseif race ~= Races.Default then
		return { name, "Вижу, вы купили новую базу! Подпишете договор, и остров ваш.\n\nЛодка довезёт до пристани. "
			.. "Подпишите договор в главной башне, поставьте лесопилку и каменоломню и вернитесь ко мне.",
			{ "Взять квест", sail }, { "Позже", close } }
	end
	return { name, "У меня есть свободный замок. Подпишете договор, и он ваш!\n\nЛодка довезёт до пристани. "
		.. "Идите к главной башне, на столе лежит договор. Потом поставите лесопилку и каменоломню, они сами приносят монеты.",
		{ "Взять квест", sail }, { "Позже", close } }
end

ProximityPromptService.PromptTriggered:Connect(function(prompt, who)
	if prompt.Name == "QuestTalk" and (who == nil or who == player) then
		open(talkPage)
	end
end)

-- Своя база, на которой игрок сейчас стоит
local function myBase()
	local origin = player:GetAttribute("HomeOrigin")
	local bases = origin and workspace:FindFirstChild("HomeBases")
	local base = bases and bases:FindFirstChild("HomeBase_" .. player.UserId)
	local at = base and base:GetAttribute("Origin")
	return at and (at.Position - origin.Position).Magnitude < 1 and base or nil
end

------------------------------------------------------------------
-- Окна в замке
------------------------------------------------------------------
local function contractPage()
	return { "Договор на замок", "Управляющий передаёт замок и остров вокруг него игроку " .. player.DisplayName .. ".\n\n"
		.. "Хозяин ставит лесопилку и каменоломню. Монеты замка идут на его постройки, лишние можно менять на печати.",
		{ "Подписать", function()
			send("sign")
			close()
		end }, { "Позже", close } }
end

local function keysPage()
	local data = ProfileClient.profile
	local castle = data and data.base.castles[myRace()]
	if castle and castle.sawmill then
		return { "Ключи от замка ваши", "Договор подписан. Лесопилка и каменоломня у вас уже стоят, загляните к ним и соберите монеты.\n\n"
			.. "Идите по светящейся дорожке.", { "Понятно", close } }
	end
	return { "Ключи от замка ваши", "Договор подписан. Осталось поставить лесопилку и каменоломню, это бесплатно.\n\n"
		.. "Идите по светящейся дорожке.", { "Понятно", close } }
end

-- Управляющий на пристани
local function reportPage()
	local data = ProfileClient.profile
	local step = data and HomeQuest.step(data, myRace())
	if not data or not myBase() then
		return { "Гоблин-управляющий", "Работу мне сдаёт хозяин замка. А вы пока погуляйте, вид тут отличный.", { "Понятно", close } }
	elseif step == "report" then
		return { "Гоблин-управляющий", "Лесопилка стучит, каменоломня работает. Отлично!\n\nПринимаю работу, остров теперь ваш целиком. "
			.. "Давайте я вам его покажу.", { "Сдать работу", function()
				send("report")
				close()
			end } }
	elseif step then
		return { "Гоблин-управляющий", HomeQuest.text(data, myRace(), step) .. ". Дорожка на земле покажет путь, потом возвращайтесь ко мне.",
			{ "Понятно", close } }
	end
	return { "Гоблин-управляющий", "Замок в порядке! Свободные места отмечены табличками: подойдите к любой, и увидите, что там можно построить.",
		{ "Понятно", close } }
end

-- Окно свободного места: описание, доход, цена, покупка
local plotId = nil
local function plotPage()
	local race = myRace()
	local land = HomeWorlds.get(race)
	local plot, data = HomeWorlds.plot(land, plotId), ProfileClient.profile
	local about = plot.about or "Новое здание вашего замка."
	local offer = data and Economy.plotOffer(data, race, land.plots, plotId)
	if not offer or not myBase() then
		return { plot.name, about .. "\n\nСтроить здесь может хозяин замка.", { "Закрыть", close } }
	end
	local coins = Economy.castle(data, race, math.floor(workspace:GetServerTimeNow())).coins
	local lines = { about, "", string.format("Доход: +%d монет в час", offer.rate) }
	if plot.work then
		table.insert(lines, "Работник: " .. plot.work.who .. ", наём входит в цену")
		table.insert(lines, "Занятие: " .. plot.work.action)
	end
	table.insert(lines, string.format("Цена: %d монет, в казне замка %d", offer.price, coins))
	local text = table.concat(lines, "\n")
	if coins < offer.price then
		return { plot.name, text, { "Не хватает " .. offer.price - coins .. " монет", close } }
	end
	return { plot.name, text, { "Построить за " .. offer.price, function()
		send("buildPlot", plotId)
		close()
	end }, { "Позже", close } }
end

ProximityPromptService.PromptTriggered:Connect(function(prompt, who)
	if who ~= nil and who ~= player then
		return
	end
	if prompt.Name == "QuestReport" then
		open(reportPage)
	elseif prompt.Name == "PlotPrompt" and HomeWorlds.plot(HomeWorlds.get(myRace()), prompt:GetAttribute("Plot")) then
		plotId = prompt:GetAttribute("Plot")
		open(plotPage)
	end
end)

local function donePage()
	local land = HomeWorlds.get(myRace())
	local first = land.plots[1]
	local data = ProfileClient.profile
	local offer = first and data and Economy.plotOffer(data, myRace(), land.plots, first.id)
	local c = data and Economy.castle(data, myRace(), math.floor(workspace:GetServerTimeNow()))
	local paid = offer and c.coins >= offer.price
	-- числа настоящие: доход и склад растут от зданий и покупок в лавке
	return { "Замок работает", "Лесопилка и каменоломня приносят монеты, даже когда вас нет. " .. (c and c.rate > 0
		and string.format("Доход замка: %d в час. Склад держит доход за %d ч, это %d монет.", c.rate, c.cap // c.rate, c.cap) or "Собирайте их почаще.") .. string.format("\n\n"
		.. "На острове появились таблички: это места под здания.%s",
		not offer and "" or paid and string.format(" В казне хватает на первое: %s, %d монет.", first.name, offer.price)
			or string.format(" Самое дешёвое: %s, %d монет.", first.name, offer.price)), { "Отлично", close } }
end

local function deskPage()
	local data, race = ProfileClient.profile, myRace()
	if not data then
		return { "Стол управляющего", "Прогресс ещё загружается.", { "Закрыть", close } }
	end
	local now = math.floor(workspace:GetServerTimeNow())
	local c = Economy.castle(data, race, now)
	local offer = Economy.exchangeOffer(data, now, race)
	return { "Стол управляющего", string.format("В казне замка: %d монет\nНакоплено в зданиях: %d из %d\nДоход: %d в час\n\n", c.coins, c.stored, c.cap, c.rate)
		.. (offer.locked and Economy.EXCHANGE_LOCKED .. "."
			or string.format("%d монет меняются на 1 печать. Сегодня можно получить ещё %d.", Economy.COINS_PER_SEAL, offer.left)),
		{ "Собрать: " .. c.stored, function()
			send("collect")
		end }, { offer.locked and "Обмен пока закрыт" or "Обменять на " .. offer.seals .. " печатей", function()
			if offer.seals > 0 then
				send("exchange", offer.seals)
			end
		end } }
end

-- Стоит ли игрок в замке. Сообщение могло опоздать: игрока уже забрал матч или Арена, там окна замка не нужны
local function inCastle()
	return player:GetAttribute("InHomeBase") == true and player:GetAttribute("HomeOrigin") ~= nil and player:GetAttribute("MatchSide") == nil
		and player:GetAttribute("InTrials") == nil
end

local wantGoblin = false -- игрок пробовал войти в закрытый замок: ведём к гоблину
local PAGES = { contract = contractPage, keys = keysPage, questDone = donePage, desk = deskPage }
RequestEvent.OnClientEvent:Connect(function(s)
	local kind = type(s) == "table" and s.popup and s.popup.kind
	if kind == "arrived" then
		local cam, look = workspace.CurrentCamera, s.popup.look
		if cam and cam.CameraType == Enum.CameraType.Custom and typeof(look) == "Vector3" then
			local eye = cam.CFrame.Position -- место камера займёт сама, важно только направление
			cam.CFrame = CFrame.lookAt(eye, eye + Vector3.new(look.X, -0.25, look.Z))
		end
	elseif kind == "needQuest" then
		wantGoblin, wantRace = true, s.popup.race
	elseif kind == "questDone" and inCastle() then
		close()
		HomeTour.play(HomeWorlds.get(myRace()), player:GetAttribute("HomeOrigin"), function()
			if inCastle() then
				open(donePage)
			end
		end)
	elseif PAGES[kind] and inCastle() then
		open(PAGES[kind])
	end
end)

------------------------------------------------------------------
-- Карточка задания и стрелки
------------------------------------------------------------------
-- своё окно ниже всех остальных: карточка не закрывает ни одного
local cardGui = make("ScreenGui", { Name = "HomeQuestCard", ResetOnSpawn = false, DisplayOrder = -1 }, player.PlayerGui)
local card = make("Frame", {
	Name = "Step", Size = UDim2.fromOffset(300, 70), BackgroundColor3 = Color3.fromRGB(22, 26, 36),
	BackgroundTransparency = 0.12, BorderSizePixel = 0, Visible = false,
}, cardGui)
make("UICorner", { CornerRadius = UDim.new(0, 8) }, card)
local pointer = text(card, "Pointer", UDim2.fromOffset(44, 36), UDim2.fromOffset(6, 5), 28, GOLD)
pointer.TextXAlignment, pointer.TextYAlignment = Enum.TextXAlignment.Center, Enum.TextYAlignment.Center
pointer.Text = "▲"
local distance = text(card, "Distance", UDim2.fromOffset(52, 16), UDim2.fromOffset(2, 42), 13)
distance.TextXAlignment = Enum.TextXAlignment.Center
-- полоска внизу карточки: сколько шагов пройдено, а после квеста сколько монет накоплено на здание
local bar = make("Frame", {
	Name = "Bar", Size = UDim2.new(1, -16, 0, 5), Position = UDim2.new(0, 8, 1, -9), BackgroundColor3 = GREY, BorderSizePixel = 0,
}, card)
make("UICorner", { CornerRadius = UDim.new(0, 3) }, bar)
local barFill = make("Frame", { Name = "Fill", Size = UDim2.fromScale(0, 1), BackgroundColor3 = GOLD, BorderSizePixel = 0 }, bar)
make("UICorner", { CornerRadius = UDim.new(0, 3) }, barFill)
local cardTitle = text(card, "StepTitle", UDim2.new(1, -62, 0, 18), UDim2.fromOffset(56, 5), 14, GOLD)
local cardText = text(card, "StepText", UDim2.new(1, -62, 0, 34), UDim2.fromOffset(56, 24), 14)
for _, label in ipairs({ cardTitle, cardText }) do -- на узком телефоне длинные названия чуть мельче
	label.TextScaled = true
	make("UITextSizeConstraint", { MaxTextSize = 14, MinTextSize = 10 }, label)
end
-- Карточку можно свернуть касанием до стрелки с расстоянием. На телефоне она сворачивается и сама: новое задание
-- видно CARD_TIME секунд, дальше экран свободен (снимок ilias: плашки закрывали полэкрана)
local CARD_TIME = 10
local cardSmall, cardUntil, cardFor = false, nil, nil
local cardSign = text(card, "Sign", UDim2.fromOffset(20, 20), UDim2.new(1, -24, 0, 3), 18, Color3.fromRGB(190, 196, 210))
cardSign.TextXAlignment = Enum.TextXAlignment.Center
local cardTap = make("TextButton", { Name = "Tap", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", ZIndex = 5 }, card)
local function placeCard()
	local w = UiFit.area(cardGui).X
	local small = cardSmall and distance.Visible -- без цели сворачивать не до чего
	cardTitle.Visible, cardText.Visible, bar.Visible = not small, not small, not small
	pointer.Position, pointer.Size = UDim2.fromOffset(small and 2 or 6, small and 4 or 5), UDim2.fromOffset(small and 36 or 44, 36)
	distance.Position = small and UDim2.fromOffset(38, 14) or UDim2.fromOffset(2, 42)
	cardSign.Text = small and "+" or "–"
	if small then
		local home = player:GetAttribute("InHomeBase")
		card.Size = UDim2.fromOffset(116, 44)
		card.Position = home and UDim2.fromOffset(182, 6) or UDim2.fromOffset(8, 8)
		cardSign.Position, cardSign.Visible = UDim2.new(1, -24, 0, 11), true
		return
	end
	cardSign.Position = UDim2.new(1, -24, 0, 3)
	if not player:GetAttribute("InHomeBase") then
		-- в лобби сверху посередине строка поиска боя: карточка у левого края
		card.Size = UDim2.fromOffset(w < 700 and 214 or 300, 70)
		card.Position = UDim2.fromOffset(8, UiFit.compact(cardGui) and 8 or 12)
		cardSign.Visible = card.Size.X.Offset >= 300 -- на узкой карточке место нужно заголовку
		cardTitle.Size = UDim2.new(1, cardSign.Visible and -84 or -62, 0, 18)
		return
	end
	-- слева кнопки «Замок» и «В лобби» (до 174): на компьютере карточка по центру, на телефоне сразу за ними
	card.Size = UDim2.fromOffset(300, 70)
	card.Position = UiFit.compact(cardGui) and UDim2.fromOffset(182, 6) or UDim2.fromOffset(math.max(182, w / 2 - 150), 6)
	cardSign.Visible = true
	cardTitle.Size = UDim2.new(1, -84, 0, 18)
end
cardTap.Activated:Connect(function()
	cardSmall, cardUntil = not cardSmall, nil -- дальше решает игрок, до нового задания
	placeCard()
end)
-- task: какое задание на экране, nil: карточки нет. Новое задание разворачивает карточку
local function foldCard(task)
	if cardUntil and player:GetAttribute("EntryNote") == true then
		cardUntil = os.clock() + CARD_TIME -- под надписью дня карточку не видно: это время не считается
	end
	if task and task ~= cardFor then
		cardFor, cardSmall = task, false
		cardUntil = os.clock() + CARD_TIME
	elseif cardUntil and os.clock() > cardUntil then
		cardUntil = nil
		cardSmall = UiFit.compact(cardGui) or UiFit.isTouch()
	end
	placeCard()
end
UiFit.onResize(cardGui, placeCard)
player:GetAttributeChangedSignal("InHomeBase"):Connect(placeCard)
-- открытое окно говорило о прежней базе: при входе, выходе и смене базы оно закрывается
for _, name in ipairs({ "InHomeBase", "HomeRace", "HomeOrigin" }) do
	player:GetAttributeChangedSignal(name):Connect(close)
end

local world = make("Folder", { Name = "HomeQuestMarks" }, workspace)
local function ghost(size, color)
	return make("Part", {
		Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false,
		Size = size, Color = color, Material = Enum.Material.Neon,
	}, nil)
end

-- «Сюда» над целью
local spot = ghost(Vector3.new(1, 1, 1), GOLD)
spot.Transparency = 1
local spotGui = make("BillboardGui", { Name = "Here", Size = UDim2.fromOffset(150, 62), AlwaysOnTop = true, MaxDistance = 2000 }, spot)
local spotText = make("TextLabel", {
	Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Font = Enum.Font.GothamBlack, TextSize = 20,
	TextColor3 = GOLD, TextStrokeTransparency = 0.1, Text = "",
}, spotGui)

-- «!» над гоблином
local bang = make("BillboardGui", { Name = "Bang", Size = UDim2.fromScale(3.4, 4.6), StudsOffset = Vector3.new(0, 12.4, 0), MaxDistance = 260 }, nil)
make("TextLabel", {
	Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Font = Enum.Font.GothamBlack, TextScaled = true,
	TextColor3 = Color3.fromRGB(255, 208, 60), TextStrokeColor3 = Color3.fromRGB(70, 36, 0), TextStrokeTransparency = 0, Text = "!",
}, bang)

-- Дорожка до цели: светящаяся полоса во всю длину, по ней к цели бегут стрелки из двух планок уголком
local STRIP, STRIPS = 8, 45
local STEP, COUNT, SPEED = 9, 12, 7
local strips, chevrons = {}, {}
for i = 1, STRIPS do
	strips[i] = ghost(Vector3.new(1.1, 0.1, STRIP), GOLD)
	strips[i].Transparency = 0.45
end
for i = 1, COUNT do
	chevrons[i] = { ghost(Vector3.new(0.7, 0.15, 2.6), GOLD), ghost(Vector3.new(0.7, 0.15, 2.6), GOLD) }
end
-- Настоящая земля сглажена и местами выше или ниже расчётной, поэтому высоту берём лучами, а не из описания острова.
-- Рельеф ищем с запасом (уступы могут уйти от расчёта на много стадов), настил и пол только рядом с ожидаемой высотой:
-- выше бывают крыши и ветки. Если остров ещё не подгрузился, остаётся расчётная высота.
local BUMPS = math.ceil(COUNT * STEP / STRIP) + 1 -- бугры ищем только там, где бегут стрелки
local LOOK = 10 -- на сколько стадов вверх и вниз искать рельеф
local terrainRays, partRays = RaycastParams.new(), RaycastParams.new()
terrainRays.FilterType, terrainRays.FilterDescendantsInstances = Enum.RaycastFilterType.Include, { workspace.Terrain }
partRays.FilterType, partRays.RespectCanCollide = Enum.RaycastFilterType.Exclude, true -- трава и огни не мешают
terrainRays.IgnoreWater, partRays.IgnoreWater = true, true
local function groundAt(land, origin, x, z)
	local y = HomeQuest.floor(land, x, z)
	local function cast(top, depth, rays)
		local hit = workspace:Raycast(origin * Vector3.new(x, top, z), Vector3.new(0, -depth, 0), rays)
		return hit and origin:PointToObjectSpace(hit.Position).Y
	end
	local soil = cast(y + LOOK, 2 * LOOK, terrainRays)
	local base = soil and math.max(soil, y) or y
	local top = cast(base + 3, 6, partRays) -- настил, пол, лестница или тот же рельеф
	return top or soil or y
end
-- Точки считаются от цели, поэтому дорожка не ползёт за игроком, когда её перекладывают
local function layStrip(land, origin, path, length)
	local marks = HomeQuest.marks(path, STRIP, STRIPS + 1, length % STRIP)
	partRays.FilterDescendantsInstances = { player.Character }
	local heights = {} -- высота земли через каждые STRIP стадов: по ней же бегут стрелки
	for i, m in ipairs(marks) do
		heights[i] = groundAt(land, origin, m[1], m[2])
	end
	-- бугор между отметками, на самой дорожке и по бокам: поднимаем этот отрезок, чтобы он прошёл над ним
	local between = HomeQuest.marks(path, STRIP, BUMPS, length % STRIP + STRIP / 2)
	for i = 1, math.min(#between, #marks - 1) do
		local m, over = between[i], 0
		for _, s in ipairs({ -1.6, 0, 1.6 }) do
			over = math.max(over, groundAt(land, origin, m[1] - m[4] * s, m[2] + m[3] * s) - (heights[i] + heights[i + 1]) / 2)
		end
		over = math.min(over, 4) -- выше уже стена, а не бугор
		heights[i] += over
		heights[i + 1] += over
	end
	for i, p in ipairs(strips) do
		local a, b = marks[i], marks[i + 1]
		if a and b then
			local from, to = Vector3.new(a[1], heights[i] + 0.35, a[2]), Vector3.new(b[1], heights[i + 1] + 0.35, b[2])
			p.Size = Vector3.new(1.1, 0.1, (to - from).Magnitude)
			p.CFrame = origin * CFrame.lookAt((from + to) / 2, to)
		end
		p.Parent = a and b and world or nil
	end
	return heights
end
local function moveChevrons(origin, path, length, heights)
	local first = (length + os.clock() * SPEED) % STEP
	local marks = HomeQuest.marks(path, STEP, COUNT, first)
	for i, pair in ipairs(chevrons) do
		local m = marks[i]
		local k = (first + (i - 1) * STEP - length % STRIP) / STRIP + 1 -- между какими отметками полосы стрелка
		local low = math.clamp(math.floor(k), 1, math.max(1, #heights))
		local h = heights[low]
		local rise = h and (heights[low + 1] or h) - h -- подъём полосы на этом отрезке: стрелка лежит вдоль него
		for s, p in ipairs(pair) do
			if m and h then
				local at, side = Vector3.new(m[1], h + rise * math.clamp(k - low, 0, 1) + 0.6, m[2]), s == 1 and -1 or 1
				p.CFrame = origin * CFrame.lookAt(at, at + Vector3.new(m[3], rise / STRIP, m[4])) * CFrame.new(side * 0.8, 0, 0)
					* CFrame.Angles(0, math.rad(side * 40), 0)
			end
			p.Parent = m and h and world or nil
		end
	end
end
local function hideTrail()
	for _, p in ipairs(strips) do
		p.Parent = nil
	end
	for _, pair in ipairs(chevrons) do
		pair[1].Parent, pair[2].Parent = nil, nil
	end
end

-- Круг на земле и контур: с чем взаимодействовать
local ring = ghost(Vector3.new(0.12, 8, 8), GOLD)
ring.Name, ring.Shape, ring.Transparency = "Ring", Enum.PartType.Cylinder, 0.6
local glow = make("Highlight", {
	Name = "HomeQuestGlow", FillTransparency = 1, OutlineColor = GOLD, DepthMode = Enum.HighlightDepthMode.Occluded, Enabled = false,
}, gui)

-- Цель шага: атрибут базы с точкой и модель, которую обвести контуром
local TARGETS = { desk = "DeskAt", sawmill = "SawmillAt", quarry = "QuarryAt", report = "ReportAt" }
local MODELS = { desk = "QuestDesk", sawmill = "Work_sawmill", quarry = "Work_quarry", report = "QuestGoblin" }

-- Задание для карточки: { title, text, done = доля полоски, mark, at = точка в рамке локации, model = имя модели, near }.
-- near — отметка для дорожки: к табличке, на которую ещё копят, она ведёт только до первого подхода
local function questTask(data, base, step)
	local info = HomeQuest.Steps[step]
	return {
		title = string.format("Шаг %d из %d · %s", info.n, HomeQuest.COUNT, info.title), text = HomeQuest.text(data, myRace(), step),
		done = (info.n - 1) / HomeQuest.COUNT, mark = info.mark, at = base:GetAttribute(TARGETS[info.target]), model = MODELS[info.target],
	}
end

local function goalText(g)
	if g.full then
		return string.format("Склад полон: соберите %d монет", g.stored)
	elseif g.kind == "collect" then
		return string.format("%s: %d из %d монет. Соберите доход +%d", g.plot.name, g.coins, g.price, g.stored)
	elseif g.kind == "build" then
		return string.format("%s: монет хватает, постройте за %d", g.plot.name, g.price)
	elseif g.fill then
		return string.format("%s: %d из %d. Через %d ч соберите %d, потом ещё %d", g.plot.name, g.coins, g.price, g.hours, g.fill, g.left)
	end
	return string.format("%s: %d из %d монет, хватит через %d ч", g.plot.name, g.coins, g.price, g.hours)
end

local function goalTask(data, base)
	local race = myRace()
	local land = HomeWorlds.get(race)
	local g = goalOf(data, race, land)
	if not g then
		return nil
	end
	local t = { title = string.format("Построено зданий: %d из %d", g.done, g.all), done = g.plot and math.min(1, g.coins / g.price) or 1, text = goalText(g) }
	if g.full or g.kind == "collect" then -- полный склад дохода не копит: сначала к нему, даже если на здание хватает
		t.mark, t.at, t.model = "Соберите доход", base:GetAttribute("SawmillAt"), "Work_sawmill"
		return t
	end
	if g.kind == "wait" then
		t.near = g.plot.id
	end
	local p = g.plot
	local at = CFrame.new(p.x, p.y or land.height(p.x, p.z), p.z) * CFrame.Angles(0, math.rad(p.yaw or 0), 0) * CFrame.new(0, 3.5, -p.d / 2 - 5)
	t.mark, t.at, t.model = p.name, at.Position, "Plot_" .. p.id
	return t
end

-- Карточка в лобби, когда квесты сданы: в замке пора собрать доход или уже хватает на здание (отчёт dot 348).
-- Пока только копится, карточки нет: идти в замок незачем, а место на экране нужно.
local function lobbyGoal(data)
	local race, g = lobbyCall(data)
	if not race then
		return nil
	end
	local collect = g.full or g.kind == "collect"
	local t = { key = race .. (collect and " collect" or " build"), title = collect and "Замок: соберите доход" or "Замок: можно строить", done = g.plot and math.min(1, g.coins / g.price) or 1 }
	if g.full then
		t.text = string.format("%s: склад полон, %d монет", ISLANDS[race] or Races.get(race).name, g.stored)
	elseif g.kind == "collect" then -- карточка в лобби уже, чем в замке, а «соберите доход» сказано в заголовке
		t.text = string.format("%s: %d из %d монет, доход +%d", g.plot.name, g.coins, g.price, g.stored)
	else
		t.text = goalText(g)
	end
	return t
end

-- Карточка в лобби: замок ещё не открыт или задание в нём не закончено
local function lobbyTask(race, step)
	local info = HomeQuest.Steps[step]
	return {
		key = race .. " " .. step, -- на разных островах один и тот же шаг называется одинаково
		title = string.format("Шаг %d из %d · %s", info.n, HomeQuest.COUNT, info.title), done = (info.n - 1) / HomeQuest.COUNT,
		text = (ISLANDS[race] or info.title) .. (step == "talk" and ": возьмите квест у управляющего" or ": вас отвезёт управляющий"),
	}
end

-- Карточка в лобби уступает место панели «Перед боем» и строке поиска боя (ModeSelect)
local searchLine = nil
local function lobbyFree()
	if not searchLine or not searchLine.Parent then
		local battle = player.PlayerGui:FindFirstChild("BattleUI")
		searchLine = battle and battle:FindFirstChild("Status", true) or nil
	end
	return player:GetAttribute("LobbyPanel") == nil and not (searchLine and searchLine.Visible)
end

local visited = nil -- табличка, до которой игрок уже дошёл, а монет ещё не хватает

local function update()
	local data = ProfileClient.profile
	local home = player:GetAttribute("InHomeBase") == true
	local race = home and myRace() or data and lobbyRace(data) or nil
	local step = data and race and HomeQuest.step(data, race) or nil
	local root = player.Character and player.Character.PrimaryPart
	local busy = player:GetAttribute("MatchSide") ~= nil or player:GetAttribute("InTrials") ~= nil or workspace:GetAttribute("MatchRoom") == true
	local g = not busy and not home and goblin() or nil
	local feet = g and g:FindFirstChild("Counter") or nil
	local base = home and myBase() or nil
	-- пустая ссылка в свойстве должна быть именно nil: на false Roblox бросает ошибку, и подсказки пропадают все сразу
	local temporary = ProfileClient.status == "readonly" -- настоящий прогресс ещё не загрузился: замок только осматривают
	local steward = step == "report" and not temporary and base and base:FindFirstChild("QuestGoblin") or nil
	bang.Adornee = feet or steward and steward:FindFirstChild("Counter") or nil
	bang.Parent = bang.Adornee and step and gui or nil

	local job, target, local_ = nil, nil, nil -- задание, точка мира и точка в рамке локации
	if base and not data then
		job = { title = "Свой замок", text = "Загружаем ваш прогресс, это несколько секунд", done = 0 }
	elseif base and temporary then
		job = { title = "Свой замок", text = "Прогресс загружается. Замок пока можно только осмотреть", done = 0 }
	elseif base and root then
		if step and step ~= "talk" then
			job = questTask(data, base, step)
		elseif not step then
			job = goalTask(data, base)
		end
		local_ = job and job.at or nil
		target = local_ and base:GetAttribute("Origin") * local_ or nil
	elseif feet and root and data and (wantGoblin or player:GetAttribute("TutorialDone") == true and player:GetAttribute("LessonNext") ~= "go") then
		if step then
			job = lobbyTask(race, step)
		elseif not temporary then
			job = lobbyGoal(data)
		end
		target = job and feet.Position + Vector3.new(0, 14, 0) or nil
	end
	if job and temporary then
		job.title = "Без сохранения · " .. (string.match(job.title, "%d+ из %d+") or job.title)
	end
	card.Visible = job ~= nil and player:GetAttribute("HomeBusy") == nil and (base ~= nil or lobbyFree())
		and player:GetAttribute("EntryNote") ~= true -- надпись дня (ProfileUI) лежит поверх карточки: сначала она
		and not (UiFit.compact(cardGui) and OneWindow.any()) -- на телефоне из-под окна торчал бы её край
	if job then
		cardTitle.Text, cardText.Text = job.title, job.text
		barFill.Size = UDim2.fromScale(job.done, 1)
	end
	if home then
		wantGoblin, wantRace = false, nil
	end
	if window.Visible and shown == deskPage and not home then
		close()
	end
	local model = local_ and base:FindFirstChild(job.model) or nil
	pointer.Visible, distance.Visible = target ~= nil, target ~= nil
	foldCard(card.Visible and (job.key or job.title) or nil) -- у сбора в разных замках заголовок один
	local away = target and (Vector3.new(target.X, root.Position.Y, target.Z) - root.Position).Magnitude or 0
	distance.Text = string.format("%d м", math.floor(away + 0.5))
	if target and away > 9 then
		spot.CFrame = CFrame.new(target + Vector3.new(0, local_ and 5 or 0, 0))
		spotText.Text = string.format("%s · %d м\n▼", local_ and job.mark or "Сюда", math.floor(away + 0.5))
		spot.Parent = world
		local cam = workspace.CurrentCamera
		if cam then
			local v = cam.CFrame:VectorToObjectSpace(target - root.Position)
			pointer.Rotation = math.deg(math.atan2(v.X, -v.Z))
		end
	else
		spot.Parent = nil
		pointer.Rotation = 180
	end
	if job and job.near and target and away < 16 then
		visited = job.near
	end
	glow.Adornee, glow.Enabled = model, model ~= nil and away < 90
	if local_ then
		ring.CFrame = base:GetAttribute("Origin") * CFrame.new(local_ - Vector3.new(0, 3.2, 0)) * CFrame.Angles(0, 0, math.rad(90))
		ring.Transparency = 0.6 + 0.2 * math.sin(os.clock() * 4)
	end
	ring.Parent = local_ and away < 200 and world or nil
	local lead = local_ and not (job.near and visited == job.near)
	return root, lead and local_ or nil, away
end

------------------------------------------------------------------
-- Пила на лесопилке
------------------------------------------------------------------
local blades = {} -- [деталь] = { рамка, половина высоты, покой }
local function scanBlades()
	table.clear(blades)
	local base = player:GetAttribute("InHomeBase") and workspace:FindFirstChild("HomeBases")
	for _, holder in ipairs(base and base:GetChildren() or {}) do
		local work = holder:FindFirstChild("Work_sawmill")
		for _, m in ipairs(work and work:GetChildren() or {}) do
			if m:GetAttribute("SawBlade") then
				local frame = m:GetAttribute("Frame")
				for _, p in ipairs(m:GetDescendants()) do
					if p:IsA("BasePart") then
						local rest = p:GetAttribute("Rest") or p.CFrame
						p:SetAttribute("Rest", rest)
						blades[p] = { frame * CFrame.new(0, m:GetAttribute("Box").Y / 2, 0), rest }
					end
				end
			end
		end
	end
end

local tick, slow = 0, 0
local laid = nil
RunService.Heartbeat:Connect(function(dt)
	for p, b in pairs(blades) do
		p.CFrame = b[1] * CFrame.Angles(0, 0, -os.clock() * 5) * b[1]:ToObjectSpace(b[2])
	end
	if laid then
		moveChevrons(laid.origin, laid.path, laid.length, laid.heights)
	end
	tick += dt
	slow += dt
	if tick < 0.1 then
		return
	end
	tick = 0
	local root, local_, away = update()
	if slow >= 2 then
		slow = 0
		scanBlades()
		if shown == deskPage and window.Visible then
			fill(deskPage())
		end
	end
	-- дорожка перекладывается, когда игрок прошёл несколько шагов или цель сменилась
	local origin = player:GetAttribute("HomeOrigin")
	if root and local_ and origin and away > 9 then
		local at = origin:PointToObjectSpace(root.Position)
		if not laid or laid.to ~= local_ or (laid.at - at).Magnitude > 4 then
			local land = HomeWorlds.get(player:GetAttribute("HomeRace"))
			local path = HomeQuest.path(land, { at.X, at.Z }, { local_.X, local_.Z })
			laid = { to = local_, at = at, origin = origin, path = path, length = HomeQuest.length(path) }
			laid.heights = layStrip(land, origin, path, laid.length)
		end
	elseif laid then
		laid = nil
		hideTrail()
	end
end)

ProfileClient.onChanged(function()
	if shown and window.Visible then
		fill(shown())
	end
end)
