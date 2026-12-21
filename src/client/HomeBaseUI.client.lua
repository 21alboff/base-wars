-- LocalScript "HomeBaseUI" -> StarterPlayerScripts.Client
-- Кнопки своей базы (этап В2). В лобби: «Моя база» и «В гости» к тем, чья база сейчас открыта.
-- На базе: «Жители и замок» (кто живёт во дворе, какой расы замок, кого пускать в гости) и «В лобби».
-- Всё решает сервер (Server.HomeBase), этот скрипт только показывает и просит.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Races = require(Shared:WaitForChild("Races"))
local Rules = require(Shared:WaitForChild("HomeBaseRules"))
local RequestEvent = ReplicatedStorage:WaitForChild("HomeBaseRemotes"):WaitForChild("Request")

local player = Players.LocalPlayer
local state = nil
local openEditor, refreshEditor -- окно «Жители и замок», описано ниже

------------------------------------------------------------------
-- Элементы
------------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "HomeBaseUI"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")

local function make(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do
		o[k] = v
	end
	o.Parent = parent
	return o
end

local function corner(o)
	make("UICorner", { CornerRadius = UDim.new(0, 8) }, o)
	return o
end

local function button(parent, text, size, pos, color, onClick)
	local b = corner(make("TextButton", {
		Size = size,
		Position = pos,
		BackgroundColor3 = color,
		Text = text,
		TextColor3 = Color3.new(1, 1, 1),
		Font = Enum.Font.GothamBold,
		TextSize = 16,
		AutoButtonColor = true,
	}, parent))
	b.MouseButton1Click:Connect(onClick)
	return b
end

local function label(parent, text, size, pos, textSize)
	return make("TextLabel", {
		Size = size,
		Position = pos,
		BackgroundTransparency = 1,
		Text = text,
		TextColor3 = Color3.new(1, 1, 1),
		TextStrokeTransparency = 0.5,
		Font = Enum.Font.GothamBold,
		TextSize = textSize or 15,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true,
	}, parent)
end

local function send(action, arg)
	RequestEvent:FireServer(action, arg)
end

-- Лобби: «Моя база» внизу слева, над ней список баз, куда можно зайти в гости
-- «Мой замок»: первое нажатие открывает выбор замка (карточки рас в DraftUI, своя метка LobbyPanel = "home"),
-- второе — «Войти в замок» — переносит в свой замок выбранной расы
local enterButton = button(gui, "Мой замок", UDim2.fromOffset(170, 44), UDim2.new(0, 12, 1, -60),
	Color3.fromRGB(60, 100, 190), function()
		if player:GetAttribute("LobbyPanel") == "home" then
			player:SetAttribute("LobbyPanel", nil)
			send("enter")
		else
			player:SetAttribute("LobbyPanel", "home")
		end
	end)
enterButton.Name = "HomeButton"
local function refreshEnterText()
	enterButton.Text = player:GetAttribute("LobbyPanel") == "home" and "Войти в замок ▶" or "Мой замок"
end
player:GetAttributeChangedSignal("LobbyPanel"):Connect(refreshEnterText)
refreshEnterText()
-- телефон: в нижнем ряду лобби слева (рядом «Класс» и «Учебный матч», UiFit.lobbyRow)
do
	local UiFit = require(script.Parent:WaitForChild("UiFit"))
	UiFit.onResize(gui, function()
		local row = UiFit.lobbyRow(gui)
		enterButton.Position = row and row.home.position or UDim2.new(0, 12, 1, -60)
		enterButton.Size = row and row.home.size or UDim2.fromOffset(170, 44)
	end)
end
local visitList = make("Frame", {
	Size = UDim2.fromOffset(220, 0),
	Position = UDim2.new(0, 12, 1, -70),
	AnchorPoint = Vector2.new(0, 1),
	BackgroundTransparency = 1,
	AutomaticSize = Enum.AutomaticSize.Y,
}, gui)
make("UIListLayout", { Padding = UDim.new(0, 4), VerticalAlignment = Enum.VerticalAlignment.Bottom }, visitList)

-- На базе: плашка вверху слева
local bar = corner(make("Frame", {
	Size = UDim2.fromOffset(300, 92),
	Position = UDim2.fromOffset(12, 12),
	BackgroundColor3 = Color3.fromRGB(24, 28, 40),
	BackgroundTransparency = 0.25,
	Visible = false,
}, gui))
local barTitle = label(bar, "", UDim2.new(1, -16, 0, 40), UDim2.fromOffset(8, 4), 16)
local editButton = button(bar, "Жители и замок", UDim2.fromOffset(150, 34), UDim2.fromOffset(8, 50), Color3.fromRGB(70, 130, 90), function()
	openEditor()
end)
local lobbyButton = button(bar, "В лобби", UDim2.fromOffset(126, 34), UDim2.fromOffset(166, 50), Color3.fromRGB(110, 80, 70), function()
	send("leave")
end)
-- «Коллекция» (награды между матчами, окно CollectionUI): на базе — третьей кнопкой плашки,
-- в лобби — всегда рядом с «Моя база» (на телефоне в нижнем ряду, UiFit.lobbyRow)
local function openCollection()
	local collection = player.PlayerGui:FindFirstChild("Collection")
	local openEvent = collection and collection:FindFirstChild("Open")
	if openEvent then
		openEvent:Fire()
	end
end
bar.Size = UDim2.fromOffset(300, 132)
local barCollection = button(bar, "Коллекция", UDim2.fromOffset(150, 34), UDim2.fromOffset(8, 90), Color3.fromRGB(63, 111, 196), openCollection)
barCollection.Name = "CollectionButton"
-- «Статистика» игрока (окно StatsUI) — рядом с «Коллекцией» на плашке своей базы
local barStats = button(bar, "Статистика", UDim2.fromOffset(126, 34), UDim2.fromOffset(166, 90), Color3.fromRGB(92, 78, 140), function()
	local stats = player.PlayerGui:FindFirstChild("Stats")
	local openEvent = stats and stats:FindFirstChild("Open")
	if openEvent then
		openEvent:Fire()
	end
end)
barStats.Name = "StatsButton"
local lobbyCollection = button(gui, "Коллекция", UDim2.fromOffset(150, 44), UDim2.new(0, 190, 1, -60), Color3.fromRGB(63, 111, 196), openCollection)
lobbyCollection.Name = "LobbyCollectionButton"
do
	local UiFit = require(script.Parent:WaitForChild("UiFit"))
	UiFit.onResize(gui, function()
		-- телефон: в нижнем ряду лобби рядом с «Моя база»; компьютер: справа от неё
		local row = UiFit.lobbyRow(gui)
		lobbyCollection.Position = row and row.collection.position or UDim2.new(0, 190, 1, -60)
		lobbyCollection.Size = row and row.collection.size or UDim2.fromOffset(150, 44)
		lobbyCollection.Visible = enterButton.Visible
	end)
end

-- Короткие сообщения сервера («во время матча на базу не попасть»)
local noteText = label(gui, "", UDim2.fromOffset(520, 40), UDim2.new(0.5, -260, 0, 110), 16)
noteText.TextXAlignment = Enum.TextXAlignment.Center
noteText.Visible = false
local noteSeq = 0
local function showNote(text)
	noteSeq += 1
	local seq = noteSeq
	noteText.Text = text
	noteText.Visible = true
	task.delay(5, function()
		if noteSeq == seq then
			noteText.Visible = false
		end
	end)
end

------------------------------------------------------------------
-- Окно «Жители и замок»
------------------------------------------------------------------
local editor = corner(make("Frame", {
	Size = UDim2.fromOffset(460, 400),
	Position = UDim2.new(0.5, -230, 0.5, -200),
	BackgroundColor3 = Color3.fromRGB(24, 28, 40),
	BackgroundTransparency = 0.08,
	Visible = false,
}, gui))
label(editor, "Жители и замок", UDim2.new(1, -60, 0, 28), UDim2.fromOffset(14, 8), 20)
button(editor, "X", UDim2.fromOffset(34, 28), UDim2.new(1, -44, 0, 8), Color3.fromRGB(110, 60, 60), function()
	editor.Visible = false
end)

label(editor, "Замок какой расы стоит на базе:", UDim2.new(1, -28, 0, 20), UDim2.fromOffset(14, 42), 14)
local raceButtons = {}
for i, id in ipairs(Races.Order) do
	local info = Races.List[id]
	local b = button(editor, info.name, UDim2.fromOffset(104, 40), UDim2.fromOffset(14 + (i - 1) * 109, 64),
		Color3.fromRGB(60, 64, 80), function()
			if state and state.race ~= id then
				send("setRace", id)
				showNote("Замок перестраивается...")
			end
		end)
	b.TextSize = 12
	b.TextWrapped = true
	raceButtons[id] = b
end

local countLabel = label(editor, "", UDim2.new(1, -28, 0, 36), UDim2.fromOffset(14, 112), 14)
local counts = {} -- класс -> число жителей в окне (ещё не сохранено)
local rows = {}
for i, class in ipairs(Rules.Classes) do
	local y = 152 + (i - 1) * 40
	local name = label(editor, class, UDim2.fromOffset(250, 34), UDim2.fromOffset(14, y), 15)
	local num = label(editor, "0", UDim2.fromOffset(40, 34), UDim2.fromOffset(330, y), 18)
	num.TextXAlignment = Enum.TextXAlignment.Center
	local function change(d)
		local total = 0
		for _, n in pairs(counts) do
			total += n
		end
		local now = counts[class] or 0
		if d > 0 and total >= Rules.MAX_RESIDENTS then
			return
		end
		counts[class] = math.max(0, now + d)
		refreshEditor()
	end
	button(editor, "-", UDim2.fromOffset(36, 32), UDim2.fromOffset(290, y + 1), Color3.fromRGB(90, 70, 70), function()
		change(-1)
	end)
	button(editor, "+", UDim2.fromOffset(36, 32), UDim2.fromOffset(374, y + 1), Color3.fromRGB(70, 110, 80), function()
		change(1)
	end)
	rows[class] = { name = name, num = num }
end

label(editor, "Кто может зайти в гости:", UDim2.new(1, -28, 0, 20), UDim2.fromOffset(14, 314), 14)
local visitorButtons = {}
for i, v in ipairs({ { "friends", "Друзья" }, { "all", "Все" }, { "nobody", "Никто" } }) do
	visitorButtons[v[1]] = button(editor, v[2], UDim2.fromOffset(90, 30), UDim2.fromOffset(14 + (i - 1) * 96, 336),
		Color3.fromRGB(60, 64, 80), function()
			send("setVisitors", v[1])
		end)
end
local saveButton = button(editor, "Сохранить", UDim2.fromOffset(120, 34), UDim2.new(1, -134, 1, -46),
	Color3.fromRGB(60, 150, 80), function()
		local list = {}
		local race = state and state.myRace or Races.Default
		for _, class in ipairs(Rules.Classes) do
			for _ = 1, counts[class] or 0 do
				table.insert(list, Rules.residentId(race, class))
			end
		end
		if #list == 0 then
			showNote("Поселите хотя бы одного бойца.")
			return
		end
		send("setResidents", list)
		editor.Visible = false
	end)

refreshEditor = function()
	if not state then
		return
	end
	local race = state.myRace
	local names = Races.List[race] and Races.List[race].units or {}
	local total = 0
	for _, class in ipairs(Rules.Classes) do
		local n = counts[class] or 0
		total += n
		rows[class].name.Text = names[class] or class
		rows[class].num.Text = tostring(n)
	end
	countLabel.Text = string.format("Жителей во дворе: %d из %d. На слабом компьютере лучше не больше 6.",
		total, Rules.MAX_RESIDENTS)
	for id, b in pairs(raceButtons) do
		b.BackgroundColor3 = (id == race) and Color3.fromRGB(70, 110, 200) or Color3.fromRGB(60, 64, 80)
	end
	for id, b in pairs(visitorButtons) do
		b.BackgroundColor3 = (id == state.visitors) and Color3.fromRGB(70, 110, 200) or Color3.fromRGB(60, 64, 80)
	end
	saveButton.Visible = total > 0
end

openEditor = function()
	table.clear(counts)
	if state then
		for _, id in ipairs(state.residents or {}) do
			local _, class = Rules.parseResident(id)
			if class then
				counts[class] = (counts[class] or 0) + 1
			end
		end
	end
	editor.Visible = true
	refreshEditor()
end

------------------------------------------------------------------
-- Обновление
------------------------------------------------------------------
local function refresh()
	local inMatch = player:GetAttribute("MatchSide") ~= nil
	local inside = state and state.inside
	-- в комнате матча (отдельный сервер одного боя) своей базы нет: на базу ходят из лобби
	enterButton.Visible = not inside and not inMatch and player:GetAttribute("InTrials") == nil
		and workspace:GetAttribute("MatchRoom") ~= true
	lobbyCollection.Visible = enterButton.Visible
	bar.Visible = inside == true
	if not inside then
		editor.Visible = false
	end
	if inside then
		local mine = state.owner == player.UserId
		local raceName = Races.List[state.race] and Races.List[state.race].name or ""
		if mine then
			barTitle.Text = "Ваша база · " .. raceName
		else
			barTitle.Text = "В гостях у " .. tostring(state.ownerName) .. " · " .. raceName
		end
		editButton.Visible = mine -- «Жители и замок» только у хозяина
		lobbyButton.Position = mine and UDim2.fromOffset(166, 50) or UDim2.fromOffset(8, 50)
	end
	-- в гости: только базы других игроков
	for _, c in ipairs(visitList:GetChildren()) do
		if c:IsA("TextButton") then
			c:Destroy()
		end
	end
	if state and not inMatch then
		for _, b in ipairs(state.open or {}) do
			if b.userId ~= player.UserId and b.userId ~= state.owner then
				local btn = button(visitList, "В гости: " .. b.name, UDim2.fromOffset(220, 32), UDim2.new(), Color3.fromRGB(80, 80, 120),
					function()
						send("visit", b.userId)
					end)
				btn.TextSize = 13
			end
		end
	end
	visitList.Position = enterButton.Visible and UDim2.new(0, 12, 1, -70) or UDim2.new(0, 12, 1, -12)
	if editor.Visible then
		refreshEditor()
	end
end

RequestEvent.OnClientEvent:Connect(function(s)
	if type(s) ~= "table" then
		return
	end
	state = s
	if s.note then
		showNote(s.note)
	end
	refresh()
end)
player:GetAttributeChangedSignal("MatchSide"):Connect(refresh)
player:GetAttributeChangedSignal("InTrials"):Connect(refresh)
refresh()
send("hello")
