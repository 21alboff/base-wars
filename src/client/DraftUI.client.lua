-- LocalScript "DraftUI" -> StarterPlayer > StarterPlayerScripts
-- Экран подготовки армии по трём линиям и счёт матча. Интерфейс создаётся кодом.
-- Панель армии открывается у стола с картой на крыше Цитадели (клавиша E).
-- Камера всегда от персонажа. До подтверждения армии игрок заперт на крыше.
-- Перед матчем игрок выбирает расу: от неё зависит вид его замка и войск, но не сила.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ProximityPromptService = game:GetService("ProximityPromptService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Races = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Races"))
local SoundBank = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SoundBank")) -- звук покупки
local remotes = ReplicatedStorage:WaitForChild("BattleRemotes")
local StateEvent = remotes:WaitForChild("State")
local DraftEvent = remotes:WaitForChild("Draft")
local NewMatchEvent = remotes:WaitForChild("NewMatch")
local ChooseRaceEvent = remotes:WaitForChild("ChooseRace")
local LobbyEvent = remotes:WaitForChild("Lobby")

local TableFigures = require(script.Parent:WaitForChild("TableFigures"))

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
-- Каркас
------------------------------------------------------------------
local gui = make("ScreenGui", { Name = "BattleUI", ResetOnSpawn = false }, player:WaitForChild("PlayerGui"))

local header = make("Frame", {
	Size = UDim2.new(0, 620, 0, 104),
	Position = UDim2.new(0.5, -310, 0, 8),
	BackgroundColor3 = Color3.fromRGB(25, 25, 35),
	BackgroundTransparency = 0.2,
}, gui)
corner(header)
local headerText = label(header, "Выберите расу и вид боя", UDim2.new(1, -16, 0, 26), UDim2.new(0, 8, 0, 4))
local towersText = label(header, "", UDim2.new(1, -16, 0, 20), UDim2.new(0, 8, 0, 28))
towersText.Font = Enum.Font.Gotham
towersText.TextSize = 13
local messageText = label(header, "", UDim2.new(1, -16, 0, 50), UDim2.new(0, 8, 0, 50))
messageText.Font = Enum.Font.Gotham
messageText.TextSize = 14
messageText.TextYAlignment = Enum.TextYAlignment.Top

local panel = make("Frame", {
	Size = UDim2.new(0, 620, 0, 320),
	Position = UDim2.new(0.5, -310, 1, -330),
	BackgroundColor3 = Color3.fromRGB(25, 25, 35),
	BackgroundTransparency = 0.15,
	Visible = false,
}, gui)
corner(panel)

local enemyText = label(panel, "", UDim2.new(1, -16, 0, 40), UDim2.new(0, 8, 0, 4))
enemyText.TextSize = 13
enemyText.Font = Enum.Font.Gotham
enemyText.TextYAlignment = Enum.TextYAlignment.Top

local laneFrame = make("Frame", {
	BackgroundTransparency = 1,
	Size = UDim2.new(1, -16, 0, 28),
	Position = UDim2.new(0, 8, 0, 48),
}, panel)
make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6) }, laneFrame)

local shop = make("Frame", {
	BackgroundTransparency = 1,
	Size = UDim2.new(1, -16, 0, 130),
	Position = UDim2.new(0, 8, 0, 82),
}, panel)
make("UIGridLayout", {
	CellSize = UDim2.fromOffset(146, 28),
	CellPadding = UDim2.fromOffset(6, 5),
	SortOrder = Enum.SortOrder.LayoutOrder,
}, shop)

local armyText = label(panel, "", UDim2.new(1, -16, 0, 20), UDim2.new(0, 8, 0, 216))
armyText.TextSize = 14

local armyList = make("Frame", {
	BackgroundTransparency = 1,
	Size = UDim2.new(1, -16, 0, 30),
	Position = UDim2.new(0, 8, 0, 240),
}, panel)
make("UIListLayout", {
	FillDirection = Enum.FillDirection.Horizontal,
	Padding = UDim.new(0, 4),
	SortOrder = Enum.SortOrder.LayoutOrder,
}, armyList)

------------------------------------------------------------------
-- Состояние
------------------------------------------------------------------
local state = nil
local timeLeft = 0
local draft = {}
local selectedLane = 2
local lastPrepTurn = -1
local panelOpen = false -- панель открыта у стола
local submitted = false -- армия на этот ход уже отправлена
local submittedAt = 0 -- когда нажали «В бой!»: если сервер так и не подтвердил, панель вернётся
local laneButtons = {}

local function spentGold()
	local s = 0
	for _, it in ipairs(draft) do
		s += Config.Ranks[it.rank].cost
	end
	return s
end

local function legendsInDraft()
	local n = 0
	for _, it in ipairs(draft) do
		if Config.Ranks[it.rank].maxPerArmy then
			n += 1
		end
	end
	return n
end

local function clearChildren(frame)
	for _, c in ipairs(frame:GetChildren()) do
		if c:IsA("GuiButton") then
			c:Destroy()
		end
	end
end

local refreshAll -- объявлено ниже
local applyRoofBarrier -- объявлено ниже, в разделе про барьер крыши

-- Сервер получает черновик при каждой правке: если время выйдет раньше, чем нажата «В бой!»,
-- в бой пойдёт то, что уже собрано.
-- Быстрые правки подряд склеиваются в одну отправку последнего состояния: сервер отбрасывает
-- автосохранения чаще 80 мс, и без склейки последняя покупка могла бы потеряться.
local pendingQueued = false
local function sendPending()
	if pendingQueued then
		return
	end
	pendingQueued = true
	task.delay(0.12, function()
		pendingQueued = false
		if state and state.phase == "prep" and not submitted then
			DraftEvent:FireServer(draft, false, state.turn, state.matchId)
		end
	end)
end

local function canBuy(rankIndex)
	local rk = Config.Ranks[rankIndex]
	if not state or #draft >= Config.ArmySlots then
		return false
	end
	local onLane = 0
	for _, it in ipairs(draft) do
		if it.lane == selectedLane then
			onLane += 1
		end
	end
	if onLane >= Config.LaneSlots then
		return false -- на эту линию больше нельзя
	end
	if spentGold() + rk.cost > (state.gold or 0) then
		return false
	end
	if rk.maxPerArmy and legendsInDraft() >= rk.maxPerArmy then
		return false
	end
	return true
end

local function refreshShop()
	clearChildren(shop)
	local turn = state and state.turn or 1
	local order = 0
	for r, rk in ipairs(Config.Ranks) do
		if rk.unlockTurn <= turn then
			for _, class in ipairs(Config.ClassOrder) do
				local cls = Config.Classes[class]
				order += 1
				local ok = canBuy(r)
				local b = button(
					shop,
					cls.short .. " " .. rk.roman .. "  (" .. rk.cost .. " з.)",
					UDim2.fromOffset(146, 28),
					nil,
					ok and rgb(cls.color):Lerp(Color3.new(0, 0, 0), 0.35) or Color3.fromRGB(70, 70, 70),
					function()
						if canBuy(r) then
							table.insert(draft, { class = class, rank = r, lane = selectedLane })
							SoundBank.ui("Buy")
							sendPending()
							refreshAll()
						end
					end
				)
				b.LayoutOrder = order
			end
		end
	end
end

local function refreshArmy()
	clearChildren(armyList)
	for i, it in ipairs(draft) do
		local cls = Config.Classes[it.class]
		local rk = Config.Ranks[it.rank]
		local b = button(
			armyList,
			cls.short .. " " .. rk.roman .. " " .. Config.LaneShort[it.lane],
			UDim2.fromOffset(70, 28),
			nil,
			rgb(cls.color):Lerp(Color3.new(0, 0, 0), 0.35),
			function()
				table.remove(draft, i)
				sendPending()
				refreshAll()
			end
		)
		b.LayoutOrder = i
		b.TextSize = 12
	end
	local gold = state and state.gold or 0
	armyText.Text = string.format(
		"Армия %d/%d · осталось золота %d из %d · нажмите на юнита, чтобы убрать",
		#draft, Config.ArmySlots, gold - spentGold(), gold
	)
end

local function refreshLanes()
	local counts = { 0, 0, 0 }
	for _, it in ipairs(draft) do
		counts[it.lane] += 1
	end
	for i, b in ipairs(laneButtons) do
		b.Text = string.format("Линия: %s (%d/%d)", Config.LaneNames[i], counts[i], Config.LaneSlots)
		b.BackgroundColor3 = (i == selectedLane) and Color3.fromRGB(80, 140, 255) or Color3.fromRGB(60, 60, 75)
	end
end

local function towerLine(title, towers)
	if not towers then
		return ""
	end
	local parts = {}
	for lane = 1, 3 do
		local pct = math.ceil((towers[lane] or 0) * 100)
		table.insert(parts, Config.LaneShort[lane] .. " " .. (pct > 0 and (pct .. "%") or "ворота открыты"))
	end
	return title .. ": " .. table.concat(parts, ", ")
end

local function formatLane(army, lane)
	local counts, order = {}, {}
	for _, it in ipairs(army) do
		if it.lane == lane then
			local key = Config.Classes[it.class].short .. " " .. Config.Ranks[it.rank].roman
			if not counts[key] then
				counts[key] = 0
				table.insert(order, key)
			end
			counts[key] += 1
		end
	end
	local parts = {}
	for _, key in ipairs(order) do
		table.insert(parts, key .. " ×" .. counts[key])
	end
	return #parts > 0 and table.concat(parts, ", ") or "пусто"
end

local function formatArmy(army)
	if not army or #army == 0 then
		return "нет данных"
	end
	local parts = {}
	for lane = 1, 3 do
		table.insert(parts, Config.LaneNames[lane] .. ": " .. formatLane(army, lane))
	end
	return table.concat(parts, "  |  ")
end

function refreshAll()
	refreshShop()
	refreshArmy()
	refreshLanes()
	-- фигурки на столе с картой повторяют собранную армию; ошибка в них не должна ломать панель
	local showFigures = state ~= nil and (state.phase == "prep" or state.phase == "battle")
	local ok, err = pcall(TableFigures.update, state and state.side, draft, state and state.enemyLastArmy, Config.Map.LaneOffset, showFigures)
	if not ok then
		warn("Фигурки на столе: " .. tostring(err))
	end
	if state then
		local prefix = ""
		if state.enemyRace then
			prefix = "Враг: " .. Races.get(state.enemyRace).name .. ". "
		end
		enemyText.Text = prefix .. "Прошлый ход врага — " .. formatArmy(state.enemyLastArmy)
		towersText.Text = towerLine("Ваши башни", state.myTowers) .. "   ·   " .. towerLine("Башни врага", state.enemyTowers)
	end
end

for i, name in ipairs(Config.LaneNames) do
	local b = button(laneFrame, "Линия: " .. name, UDim2.fromOffset(170, 28), nil, Color3.fromRGB(60, 60, 75), function()
		selectedLane = i
		refreshAll() -- у каждой линии свой лимит, кнопки покупки зависят от выбранной
	end)
	laneButtons[i] = b
end

button(panel, "В бой!", UDim2.fromOffset(200, 36), UDim2.new(1, -208, 1, -44), Color3.fromRGB(200, 60, 50), function()
	DraftEvent:FireServer(draft, true, state and state.turn, state and state.matchId)
	submitted = true
	submittedAt = os.clock()
	panelOpen = false
	panel.Visible = false
	messageText.Text = "Армия готова. Крыша открыта, можно спускаться. Ждём соперника..."
	applyRoofBarrier()
end)

------------------------------------------------------------------
-- Выбор расы: карточки над кнопкой «Начать матч», видны только между матчами
------------------------------------------------------------------
local CARD_W, CARD_H, CARD_GAP, CARD_COLS = 200, 118, 10, 3
local cardRows = math.ceil(#Races.Order / CARD_COLS)
local racePanel = make("Frame", {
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
end
refreshRaceCards()
ChooseRaceEvent:FireServer(selectedRace) -- сервер узнаёт выбор сразу, даже если игрок ничего не трогал

-- Лобби: бой с ботом или с другим игроком. Арена на сервере одна, поэтому есть очередь.
local lobby = { status = "idle" }
local inMatch = false -- идёт ли у этого игрока матч (обновляется по состоянию с сервера)

local startButton = button(gui, "Бой с ботом", UDim2.fromOffset(220, 50), UDim2.new(0.5, -230, 0.5, -25), Color3.fromRGB(60, 170, 80), function()
	ChooseRaceEvent:FireServer(selectedRace)
	LobbyEvent:FireServer("bot")
end)
startButton.TextSize = 20
local pvpButton = button(gui, "Бой с игроком", UDim2.fromOffset(220, 50), UDim2.new(0.5, 10, 0.5, -25), Color3.fromRGB(70, 110, 200), function()
	ChooseRaceEvent:FireServer(selectedRace)
	LobbyEvent:FireServer("pvp")
end)
pvpButton.TextSize = 20
local cancelButton = button(gui, "Отменить поиск", UDim2.fromOffset(220, 44), UDim2.new(0.5, -110, 0.5, -22), Color3.fromRGB(150, 70, 60), function()
	LobbyEvent:FireServer("cancel")
end)
cancelButton.Visible = false
local lobbyText = label(gui, "", UDim2.fromOffset(520, 44), UDim2.new(0.5, -260, 0.5, 34))
lobbyText.TextXAlignment = Enum.TextXAlignment.Center
lobbyText.TextSize = 15
lobbyText.TextStrokeTransparency = 0.4

-- Выход из матча: первое нажатие спрашивает, второе подтверждает
local leaveArmed = 0
local leaveButton
leaveButton = button(gui, "Выйти из матча", UDim2.fromOffset(150, 30), UDim2.new(1, -160, 1, -40), Color3.fromRGB(90, 60, 60), function()
	if os.clock() - leaveArmed < 4 then
		leaveArmed = 0
		leaveButton.Text = "Выйти из матча"
		LobbyEvent:FireServer("leave", state and state.matchId)
	else
		leaveArmed = os.clock()
		leaveButton.Text = "Точно выйти?"
		task.delay(4, function()
			if os.clock() - leaveArmed >= 4 then
				leaveButton.Text = "Выйти из матча"
			end
		end)
	end
end)
leaveButton.TextSize = 13
leaveButton.Visible = false

local pvpSince = nil -- с какого момента ищем соперника
local BOT_OFFER_AFTER = 30 -- через сколько секунд поиска предложить бой с ботом

local function refreshLobby()
	local queued = lobby.status == "queued"
	local free = not inMatch and not queued
	local searching = queued and not inMatch and lobby.mode == "pvp" and (lobby.waitingPvp or 0) < 2
	if not searching then
		pvpSince = nil
	elseif not pvpSince then
		pvpSince = os.clock()
	end
	local offerBot = searching and os.clock() - pvpSince >= BOT_OFFER_AFTER
	startButton.Visible = free or offerBot
	cancelButton.Position = offerBot and UDim2.new(0.5, 10, 0.5, -22) or UDim2.new(0.5, -110, 0.5, -22)
	pvpButton.Visible = free
	racePanel.Visible = free
	cancelButton.Visible = queued and not inMatch
	leaveButton.Visible = inMatch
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
refreshLobby()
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
-- Барьер крыши: пока идёт подготовка и армия не подтверждена, со своей крыши не уйти.
-- Невидимые стены стоят на карте всегда, а твёрдыми становятся только у этого игрока.
------------------------------------------------------------------
local function roofLocked()
	return state ~= nil and state.phase == "prep" and not submitted and state.side ~= nil
end

function applyRoofBarrier()
	local world = workspace:FindFirstChild("World")
	if not world then
		return
	end
	local locked = roofLocked()
	for side = 1, 2 do
		local folder = world:FindFirstChild("RoofBarrier" .. side)
		if folder then
			local solid = locked and state.side == side
			for _, part in ipairs(folder:GetChildren()) do
				if part:IsA("BasePart") and part.CanCollide ~= solid then
					part.CanCollide = solid
				end
			end
		end
	end
end

task.spawn(function()
	while true do
		applyRoofBarrier() -- повторяем: детали карты могут подгрузиться позже
		task.wait(0.25)
	end
end)

------------------------------------------------------------------
-- Стол с картой: E открывает и закрывает панель армии. Работает только свой стол и только в подготовку.
------------------------------------------------------------------
ProximityPromptService.PromptTriggered:Connect(function(prompt, who)
	if who ~= player or prompt.Name ~= "DraftTable" then
		return
	end
	if not state or state.phase ~= "prep" or submitted then
		return
	end
	if prompt:GetAttribute("Side") ~= state.side then
		return
	end
	panelOpen = not panelOpen
	panel.Visible = panelOpen
	if panelOpen then
		refreshAll()
	end
end)

button(panel, "Закрыть", UDim2.fromOffset(110, 36), UDim2.new(1, -326, 1, -44), Color3.fromRGB(60, 60, 75), function()
	panelOpen = false
	panel.Visible = false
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

	if s.phase == "prep" and s.turn ~= lastPrepTurn then
		lastPrepTurn = s.turn
		panelOpen = false
		submitted = false
		draft = {}
	end
	if s.phase == "ended" then
		lastPrepTurn = -1
	end
	-- Сервер не подтвердил армию (запрос потерялся или отклонён): возвращаем возможность отправить ещё раз
	if s.phase == "prep" and submitted and s.ready == false and os.clock() - submittedAt > 1.5 then
		submitted = false
	end

	forceCharacterCamera()
	applyRoofBarrier()

	if s.phase ~= "prep" then
		panelOpen = false
	end
	panel.Visible = (s.phase == "prep") and panelOpen and not submitted
	inMatch = s.phase ~= "ended"
	refreshLobby()

	local msg = s.message or ""
	if s.phase == "prep" then
		if submitted then
			msg ..= s.vsBot and "\nАрмия готова. Крыша открыта." or "\nАрмия готова. Крыша открыта. Ждём соперника..."
		else
			msg ..= "\nВы на крыше Цитадели. Подойдите к столу с картой (E), соберите армию и нажмите «В бой!». До этого с крыши не уйти."
			if s.enemyReady and not s.vsBot then
				msg ..= " Соперник уже готов!"
			end
		end
	end
	messageText.Text = msg
	refreshAll()
end)

local botOffered = false
RunService.Heartbeat:Connect(function(dt)
	-- предложение боя с ботом появляется само, когда поиск затянулся
	local due = pvpSince ~= nil and os.clock() - pvpSince >= BOT_OFFER_AFTER
	if due ~= botOffered then
		botOffered = due
		refreshLobby()
	end
	if not state or not state.turn then
		return
	end
	timeLeft = math.max(0, timeLeft - dt)
	local my = state.myMaxHp and state.myMaxHp > 0 and math.floor(state.myHp / state.myMaxHp * 100) or 0
	local en = state.enemyMaxHp and state.enemyMaxHp > 0 and math.floor(state.enemyHp / state.enemyMaxHp * 100) or 0
	local text = string.format(
		"Ход %d/%d · Золото %d · Ваша база %d%% · База врага %d%%",
		state.turn, state.maxTurns or Config.MaxTurns, state.gold or 0, my, en
	)
	if state.side then
		local race = state.myRace and (Races.get(state.myRace).name .. ", ") or ""
		text = "Вы: " .. race .. (state.side == 1 and "синие · " or "красные · ") .. text
	end
	if state.phase == "prep" then
		text ..= string.format(" · %d с", math.ceil(timeLeft))
	end
	headerText.Text = text
end)
