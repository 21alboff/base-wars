-- LocalScript "HomeBaseUI" -> StarterPlayerScripts.Client
-- Кнопки своей базы (этап В2). В лобби одна кнопка «Мой замок»: окно выбора расы замка, «Войти в свой замок»
-- и список замков других игроков сервера («Зайти» или «Попросить пустить»).
-- В замке: «Жители и замок» (кто живёт во дворе, раса, кого пускать), «Позвать в замок» и «В лобби».
-- Всплывающие окна: «X зовёт вас в свой замок» (Пойти / Нет) и «X хочет зайти в ваш замок» (Пустить / Нет).
-- Всё решает сервер (Server.HomeBase), этот скрипт только показывает и просит.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Races = require(Shared:WaitForChild("Races"))
local Rules = require(Shared:WaitForChild("HomeBaseRules"))
local OneWindow = require(script.Parent:WaitForChild("OneWindow"))
local Theme = require(script.Parent:WaitForChild("Theme")) -- рисованные иконки (Theme.Icons)
local RequestEvent = ReplicatedStorage:WaitForChild("HomeBaseRemotes"):WaitForChild("Request")

local player = Players.LocalPlayer
local state = nil
local openEditor, refreshEditor -- окно «Жители и замок», описано ниже
local openPicker, openInvite -- окна «Мой замок» и «Позвать в замок», описаны ниже

------------------------------------------------------------------
-- Элементы
------------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "HomeBaseUI"
gui.ResetOnSpawn = false
gui.DisplayOrder = 4 -- окна замка поверх кнопок лобби (BattleUI 2): «Друзья» лежали на «Моём замке»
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

-- Окна замка на телефоне: широкие и низкие, в две колонки. Высокое окно компьютера сжималось почти вдвое,
-- и текст с крестиком становились мелкими (снимок из Studio).
local UiFitWin = require(script.Parent:WaitForChild("UiFit"))
local PHONE_W, PHONE_H = 620, 290
local COL = 290 -- ширина колонки
local COL2 = PHONE_W - 14 - COL -- левый край правой колонки
-- планшет получает ту же раскладку: в ней все кнопки под палец
local function fingers()
	return UiFitWin.compact(gui) or UiFitWin.isTouch()
end
local function phoneWindow(w, close, wide)
	local refit = UiFitWin.fit(w, { margin = 8 })
	UiFitWin.onResize(gui, function()
		local phone = fingers()
		w.Size = phone and UDim2.fromOffset(PHONE_W, PHONE_H) or wide.size
		refit()
		for o, place in pairs(wide.parts) do
			local p = phone and place.phone or place.pc
			o.Position, o.Size = p[1], p[2]
			if p[3] then
				o.TextSize = p[3]
			end
		end
		-- крестик под палец: на экране не меньше 44 на телефоне и планшете
		local s = w:FindFirstChildOfClass("UIScale")
		local side = phone and math.ceil(44 / math.max(s and s.Scale or 1, 0.1)) or nil
		close.Size = side and UDim2.fromOffset(side, side) or UDim2.fromOffset(34, 28)
		close.Position = side and UDim2.new(1, -side - 6, 0, 6) or UDim2.new(1, -44, 0, 8)
	end)
end
-- место элемента: как на компьютере (сейчас) и на телефоне
local function at(o, x, y, w, h, textSize)
	return { pc = { o.Position, o.Size, not o:IsA("ScrollingFrame") and o.TextSize or nil }, phone = { UDim2.fromOffset(x, y), UDim2.fromOffset(w, h), textSize } }
end

local function send(action, arg)
	RequestEvent:FireServer(action, arg)
end

-- Лобби: «Мой замок» внизу слева — открывает окно выбора (сразу в замок не переносит)
local enterButton = button(gui, "Мой замок", UDim2.fromOffset(170, 44), UDim2.new(0, 12, 1, -60),
	Color3.fromRGB(60, 100, 190), function()
		openPicker()
	end)
enterButton.Name = "HomeButton"
-- телефон: в нижнем ряду лобби слева (рядом «Класс» и «Учебный матч», UiFit.lobbyRow)
do
	local UiFit = require(script.Parent:WaitForChild("UiFit"))
	UiFit.onResize(gui, function()
		local row = UiFit.lobbyRow(gui)
		enterButton.Position = row and row.home.position or UDim2.new(0, 12, 1, -60)
		enterButton.Size = row and row.home.size or UDim2.fromOffset(170, 44)
		enterButton.Text = row and "Замок" or "Мой замок"
		UiFit.iconButton(enterButton, row and "castle" or nil, 16)
	end)
end
-- На базе: плашка вверху слева
local bar = corner(make("Frame", {
	Size = UDim2.fromOffset(300, 92),
	Position = UDim2.fromOffset(12, 12),
	BackgroundColor3 = Color3.fromRGB(24, 28, 40),
	BackgroundTransparency = 0.25,
	Visible = false,
}, gui))
local barTitle = label(bar, "", UDim2.new(1, -16, 0, 40), UDim2.fromOffset(8, 4), 16)
-- кнопки плашки высотой 44: их нажимают и пальцем
local editButton = button(bar, "Жители и замок", UDim2.fromOffset(150, 44), UDim2.fromOffset(8, 46), Color3.fromRGB(70, 130, 90), function()
	openEditor()
end)
local lobbyButton = button(bar, "В лобби", UDim2.fromOffset(126, 44), UDim2.fromOffset(166, 46), Color3.fromRGB(110, 80, 70), function()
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
bar.Size = UDim2.fromOffset(300, 146)
local barCollection = button(bar, "Коллекция", UDim2.fromOffset(150, 44), UDim2.fromOffset(8, 94), Color3.fromRGB(63, 111, 196), openCollection)
barCollection.Name = "CollectionButton"
-- «Статистика» игрока (окно StatsUI) — рядом с «Коллекцией» на плашке своей базы
local barStats = button(bar, "Статистика", UDim2.fromOffset(126, 44), UDim2.fromOffset(166, 94), Color3.fromRGB(92, 78, 140), function()
	local stats = player.PlayerGui:FindFirstChild("Stats")
	local openEvent = stats and stats:FindFirstChild("Open")
	if openEvent then
		openEvent:Fire()
	end
end)
barStats.Name = "StatsButton"
-- «Позвать в замок»: список игроков сервера, у каждого «Позвать» (только у хозяина)
bar.Size = UDim2.fromOffset(300, 194)
local inviteButton = button(bar, "Позвать в замок", UDim2.fromOffset(284, 44), UDim2.fromOffset(8, 142), Color3.fromRGB(150, 110, 40), function()
	openInvite()
end)
inviteButton.Name = "InviteButton"
local lobbyCollection = button(gui, "Коллекция", UDim2.fromOffset(150, 44), UDim2.new(0, 190, 1, -60), Color3.fromRGB(63, 111, 196), openCollection)
lobbyCollection.Name = "LobbyCollectionButton"
do
	local UiFit = require(script.Parent:WaitForChild("UiFit"))
	UiFit.onResize(gui, function()
		-- телефон: в нижнем ряду лобби рядом с «Моя база»; компьютер: справа от неё
		local row = UiFit.lobbyRow(gui)
		lobbyCollection.Position = row and row.collection.position or UDim2.new(0, 190, 1, -60)
		lobbyCollection.Size = row and row.collection.size or UDim2.fromOffset(150, 44)
		UiFit.iconButton(lobbyCollection, row and "trophy" or nil, 16)
		lobbyCollection.Visible = enterButton.Visible
	end)
end

-- Короткие сообщения сервера («во время матча на базу не попасть»)
local noteText = label(gui, "", UDim2.fromOffset(520, 40), UDim2.new(0.5, -260, 0, 110), 16)
noteText.TextXAlignment = Enum.TextXAlignment.Center
noteText.Visible = false
local noteSeq = 0
local noteOutside = false -- сообщение пришло до входа на базу («Строим вашу базу...»): внутри оно уже неправда
local function showNote(text)
	noteSeq += 1
	noteOutside = not (state and state.inside)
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
OneWindow.add(editor, "Visible")
label(editor, "Жители и замок", UDim2.new(1, -60, 0, 28), UDim2.fromOffset(14, 8), 20)
local editorClose = button(editor, "X", UDim2.fromOffset(34, 28), UDim2.new(1, -44, 0, 8), Color3.fromRGB(110, 60, 60), function()
	editor.Visible = false
end)

local editorRaceNote = label(editor, "Замок какой расы стоит на базе:", UDim2.new(1, -28, 0, 20), UDim2.fromOffset(14, 42), 14)
local raceButtons = {}
for i, id in ipairs(Races.Order) do
	local info = Races.List[id]
	local b = button(editor, info.name, UDim2.fromOffset(104, 40), UDim2.fromOffset(14 + (i - 1) * 109, 64),
		Color3.fromRGB(60, 64, 80), function()
			if state and state.ownedRaces and not state.ownedRaces[id] then
				showNote("Эту базу продаёт гоблин в лавке на площади")
			elseif state and state.race ~= id then
				send("setRace", id)
				showNote("Замок перестраивается...")
			end
		end)
	b.TextSize = 12
	b.TextWrapped = true
	raceButtons[id] = b
end

-- Купленная база пишется названием, закрытая — с пометкой «в лавке»
local function showOwned(buttons)
	for id, b in pairs(buttons) do
		local closed = state and state.ownedRaces and not state.ownedRaces[id]
		b.Text = Races.List[id].name .. (closed and "\nв лавке" or "")
		b.TextTransparency = closed and 0.35 or 0
	end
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
	local minus = button(editor, "-", UDim2.fromOffset(36, 32), UDim2.fromOffset(290, y + 1), Color3.fromRGB(90, 70, 70), function()
		change(-1)
	end)
	local plus = button(editor, "+", UDim2.fromOffset(36, 32), UDim2.fromOffset(374, y + 1), Color3.fromRGB(70, 110, 80), function()
		change(1)
	end)
	rows[class] = { name = name, num = num, minus = minus, plus = plus }
end

local editorGuestNote = label(editor, "Кто может зайти в гости:", UDim2.new(1, -28, 0, 20), UDim2.fromOffset(14, 314), 14)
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

do
	local parts = {
		[editorRaceNote] = at(editorRaceNote, 14, 40, COL, 20, 14),
		[countLabel] = at(countLabel, COL2, 52, COL - 4, 40, 13),
		[editorGuestNote] = at(editorGuestNote, 14, 164, COL, 20, 14),
		[saveButton] = at(saveButton, 14, 238, COL, 44, 16),
	}
	for i, id in ipairs(Races.Order) do
		parts[raceButtons[id]] = at(raceButtons[id], 14 + (i - 1) % 2 * 147, 60 + (i - 1) // 2 * 52, 143, 48, 13)
	end
	for i, id in ipairs({ "friends", "all", "nobody" }) do
		parts[visitorButtons[id]] = at(visitorButtons[id], 14 + (i - 1) * 98, 186, 94, 44, 14)
	end
	for i, class in ipairs(Rules.Classes) do
		local r, y = rows[class], 96 + (i - 1) * 49
		parts[r.name] = at(r.name, COL2, y, COL - 142, 45, 14)
		parts[r.minus] = at(r.minus, COL2 + COL - 138, y, 46, 45, 18)
		parts[r.num] = at(r.num, COL2 + COL - 92, y, 40, 45, 18)
		parts[r.plus] = at(r.plus, COL2 + COL - 50, y, 46, 45, 18)
	end
	phoneWindow(editor, editorClose, { size = editor.Size, parts = parts })
end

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
	showOwned(raceButtons)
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
-- Списки игроков: «Мой замок» (зайти к другим) и «Позвать в замок»
------------------------------------------------------------------
local friendCache = {} -- userId -> true / false (друзья в Roblox), спрашиваем один раз
local onFriendKnown = nil -- перерисовать открытый список, когда ответ пришёл
local function friendOf(userId)
	if friendCache[userId] == nil then
		friendCache[userId] = false
		task.spawn(function()
			local ok, f = pcall(function()
				return player:IsFriendsWith(userId)
			end)
			friendCache[userId] = ok and f == true
			if friendCache[userId] and onFriendKnown then
				onFriendKnown()
			end
		end)
	end
	return friendCache[userId]
end

local function window(title, height)
	local w = corner(make("Frame", {
		Size = UDim2.fromOffset(470, height),
		Position = UDim2.new(0.5, -235, 0.5, -height / 2),
		BackgroundColor3 = Color3.fromRGB(24, 28, 40),
		BackgroundTransparency = 0.05,
		Visible = false,
	}, gui))
	OneWindow.add(w, "Visible")
	label(w, title, UDim2.new(1, -60, 0, 28), UDim2.fromOffset(14, 8), 20)
	local close = button(w, "X", UDim2.fromOffset(34, 28), UDim2.new(1, -44, 0, 8), Color3.fromRGB(110, 60, 60), function()
		w.Visible = false
	end)
	close.Name = "Close"
	return w, close
end

-- Прокручиваемый список строк «Имя · раса» с кнопкой справа
local function listBox(parent, y, height)
	local box = make("ScrollingFrame", {
		Size = UDim2.new(1, -28, 0, height),
		Position = UDim2.fromOffset(14, y),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 6,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
	}, parent)
	make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, box)
	return box
end

local function fillList(box, rows, empty)
	for _, c in ipairs(box:GetChildren()) do
		if c:IsA("Frame") or c:IsA("TextLabel") then
			c:Destroy()
		end
	end
	if #rows == 0 then
		-- с запасом на 4 строки: в узкой колонке телефона подсказка в 40 точек не помещалась, терялся её конец
		local l = label(box, empty, UDim2.new(1, -8, 0, 80), UDim2.new(), 14)
		l.TextYAlignment = Enum.TextYAlignment.Top
		l.TextColor3 = Color3.fromRGB(190, 184, 170)
		return
	end
	for i, r in ipairs(rows) do
		local row = corner(make("Frame", {
			Size = UDim2.new(1, -10, 0, fingers() and 72 or 46),
			BackgroundColor3 = Color3.fromRGB(36, 42, 58),
			LayoutOrder = i,
		}, box))
		local phone = fingers()
		label(row, r.text, UDim2.new(1, r.action and (phone and -124 or -150) or -20, 1, -6), UDim2.fromOffset(10, 3), 14)
		if r.action then
			local b = button(row, r.action, phone and UDim2.fromOffset(108, 46) or UDim2.fromOffset(126, 34),
				UDim2.new(1, phone and -113 or -134, 0, phone and 13 or 6), r.color, r.onClick)
			b.TextSize = 14
		end
	end
end

local function raceName(id)
	return Races.List[id] and Races.List[id].name or ""
end

-- «Мой замок»: выбрать расу замка и войти, или зайти в замок другого игрока
local picker, pickerClose = window("Мой замок", 470)
picker.Name = "CastlePicker"
local pickNote = label(picker, "Какой замок поставить:", UDim2.new(1, -28, 0, 20), UDim2.fromOffset(14, 42), 14)
local pickRace = nil
local pickButtons = {}
for i, id in ipairs(Races.Order) do
	local b = button(picker, raceName(id), UDim2.fromOffset(104, 44), UDim2.fromOffset(14 + (i - 1) * 110, 64),
		Color3.fromRGB(60, 64, 80), function()
			if state and state.ownedRaces and not state.ownedRaces[id] then
				showNote("Эту базу продаёт гоблин в лавке на площади")
				return
			end
			pickRace = id
			for rid, pb in pairs(pickButtons) do
				pb.BackgroundColor3 = (rid == pickRace) and Color3.fromRGB(70, 110, 200) or Color3.fromRGB(60, 64, 80)
			end
		end)
	b.TextSize = 12
	b.TextWrapped = true
	pickButtons[id] = b
	-- герб расы на кнопке: на телефоне места хватает, на компьютере кнопки низкие
	local pad = make("UIPadding", {}, b)
	local crest = Theme.picture(b, "Crest", Theme.RaceEmblems[raceName(id)], 44, UDim2.new(0, -46, 0.5, 0), { AnchorPoint = Vector2.new(0, 0.5) })
	local has = crest.Visible
	UiFitWin.onResize(gui, function()
		local phone = has and fingers()
		crest.Visible = phone
		pad.PaddingLeft = UDim.new(0, phone and 49 or 0)
	end)
end
local enterOwn = button(picker, "Войти в свой замок", UDim2.new(1, -28, 0, 44), UDim2.fromOffset(14, 116), Color3.fromRGB(60, 150, 80), function()
	picker.Visible = false
	send("enter", pickRace)
end)
local othersNote = label(picker, "Замки других игроков на сервере:", UDim2.new(1, -28, 0, 20), UDim2.fromOffset(14, 172), 14)
local pickList = listBox(picker, 196, 260)
enterOwn.Name = "EnterOwn"
do
	local parts = {
		[pickNote] = at(pickNote, 14, 40, COL, 20, 14),
		[enterOwn] = at(enterOwn, 14, 232, COL, 50, 16),
		[othersNote] = at(othersNote, COL2, 8, COL - 60, 40, 14), -- левее крестика
		[pickList] = at(pickList, COL2, 62, COL, 220),
	}
	for i, id in ipairs(Races.Order) do
		parts[pickButtons[id]] = at(pickButtons[id], 14 + (i - 1) % 2 * 147, 64 + (i - 1) // 2 * 82, 143, 76, 13)
	end
	phoneWindow(picker, pickerClose, { size = picker.Size, parts = parts })
end

local function refreshPicker()
	if not state then
		return
	end
	pickRace = pickRace or state.myRace
	showOwned(pickButtons)
	for rid, pb in pairs(pickButtons) do
		pb.BackgroundColor3 = (rid == pickRace) and Color3.fromRGB(70, 110, 200) or Color3.fromRGB(60, 64, 80)
	end
	local rows = {}
	for _, p in ipairs(state.players or {}) do
		local where = p.open and (p.people > 0 and string.format("в замке %d", p.people) or "замок открыт") or "в лобби"
		local text = p.name .. "\n" .. raceName(p.race) .. " · " .. where
		if p.inMatch then
			table.insert(rows, { text = p.name .. "\nсейчас в матче" })
		else
			local go = p.invited or p.rule == "all" or (p.rule == "friends" and friendOf(p.userId))
			table.insert(rows, {
				text = text,
				action = go and "Зайти" or "Попросить",
				color = go and Color3.fromRGB(70, 110, 200) or Color3.fromRGB(110, 90, 140),
				onClick = function()
					picker.Visible = false
					send("visit", p.userId)
				end,
			})
		end
	end
	fillList(pickList, rows, "Кроме вас на сервере никого нет. Позовите друга в игру через окно «Друзья».")
end

openPicker = function()
	pickRace = nil
	picker.Visible = true
	refreshPicker()
end

-- «Позвать в замок»: хозяин зовёт любого игрока сервера
local inviter, inviterClose = window("Позвать в замок", 400)
local inviteNote = label(inviter, "Позванному придёт окно «Пойти» или «Нет». Друзья и те, кого вы позвали, заходят сами.",
	UDim2.new(1, -28, 0, 40), UDim2.fromOffset(14, 40), 13)
local inviteList = listBox(inviter, 86, 300)
phoneWindow(inviter, inviterClose, { size = inviter.Size, parts = {
	[inviteNote] = at(inviteNote, 14, 36, PHONE_W - 90, 36, 13),
	[inviteList] = at(inviteList, 14, 76, PHONE_W - 28, 210),
} })
local invitedAt = {} -- userId -> когда позвали (кнопка на время становится «Позвали»)

local function refreshInvite()
	if not state then
		return
	end
	local rows = {}
	for _, p in ipairs(state.players or {}) do
		if p.inMatch then
			table.insert(rows, { text = p.name .. "\nсейчас в матче" })
		else
			local recently = invitedAt[p.userId] and os.clock() - invitedAt[p.userId] < Rules.INVITE_TTL
			table.insert(rows, {
				text = p.name .. (friendOf(p.userId) and "\nваш друг" or ""),
				action = recently and "Позвали" or "Позвать",
				color = recently and Color3.fromRGB(70, 74, 90) or Color3.fromRGB(150, 110, 40),
				onClick = function()
					invitedAt[p.userId] = os.clock()
					send("invite", p.userId)
					refreshInvite()
				end,
			})
		end
	end
	fillList(inviteList, rows, "Кроме вас на сервере никого нет. Позовите друга в игру через окно «Друзья».")
end

openInvite = function()
	inviter.Visible = true
	refreshInvite()
end

onFriendKnown = function()
	if picker.Visible then
		refreshPicker()
	end
	if inviter.Visible then
		refreshInvite()
	end
end

-- Всплывающее окно: приглашение в чужой замок или просьба пустить в свой
local ask = corner(make("Frame", {
	Size = UDim2.fromOffset(360, 120),
	Position = UDim2.new(0.5, -180, 0, 150),
	BackgroundColor3 = Color3.fromRGB(30, 34, 50),
	BackgroundTransparency = 0.02,
	Visible = false,
}, gui))
local askText = label(ask, "", UDim2.new(1, -24, 0, 54), UDim2.fromOffset(12, 8), 16)
askText.TextXAlignment = Enum.TextXAlignment.Center
local askFrom, askKind = nil, nil
local askSeq = 0
local askYes = button(ask, "Пойти", UDim2.fromOffset(150, 46), UDim2.fromOffset(20, 66), Color3.fromRGB(60, 150, 80), function()
	ask.Visible = false
	if askKind == "invite" then
		send("visit", askFrom)
	else
		send("letIn", askFrom)
	end
end)
button(ask, "Нет", UDim2.fromOffset(150, 46), UDim2.fromOffset(190, 66), Color3.fromRGB(150, 70, 60), function()
	ask.Visible = false
	send("decline", askFrom)
end)

local function showAsk(p)
	askFrom, askKind = p.from, p.kind
	if p.kind == "invite" then
		askText.Text = tostring(p.name) .. " зовёт вас в свой замок"
		askYes.Text = "Пойти"
	else
		askText.Text = tostring(p.name) .. " хочет зайти в ваш замок"
		askYes.Text = "Пустить"
	end
	ask.Visible = true
	askSeq += 1
	local seq = askSeq
	task.delay(Rules.INVITE_TTL, function()
		if askSeq == seq then
			ask.Visible = false
		end
	end)
end

------------------------------------------------------------------
-- Обновление
------------------------------------------------------------------
-- Сообщение: на телефоне у верхнего края, правее плашки базы, чтобы не лечь на героя и его табличку
local UiFitNote = require(script.Parent:WaitForChild("UiFit"))
local function placeNote()
	local w = UiFitNote.area(gui).X
	if UiFitNote.compact(gui) then
		local x = bar.Visible and 320 or 12
		noteText.Position, noteText.Size = UDim2.fromOffset(x, 8), UDim2.fromOffset(w - x - 12, 40)
	else
		noteText.Position, noteText.Size = UDim2.new(0.5, -260, 0, 110), UDim2.fromOffset(520, 40)
	end
end
UiFitNote.onResize(gui, placeNote)

local function refresh()
	local inMatch = player:GetAttribute("MatchSide") ~= nil
	local inside = state and state.inside
	-- в комнате матча (отдельный сервер одного боя) своей базы нет: на базу ходят из лобби
	enterButton.Visible = not inside and not inMatch and player:GetAttribute("InTrials") == nil
		and workspace:GetAttribute("MatchRoom") ~= true
	lobbyCollection.Visible = enterButton.Visible
	bar.Visible = inside == true and player:GetAttribute("HomeBusy") == nil -- занятие у здания (HomePlay)
	placeNote()
	if not inside then
		editor.Visible = false
	end
	if inside then
		local mine = state.owner == player.UserId
		local raceName = Races.List[state.race] and Races.List[state.race].name or ""
		if mine then
			barTitle.Text = "Ваш замок · " .. raceName
		else
			barTitle.Text = "В замке игрока " .. tostring(state.ownerName) .. " · " .. raceName
		end
		editButton.Visible = mine -- «Жители и замок» только у хозяина
		inviteButton.Visible = mine
		bar.Size = UDim2.fromOffset(300, mine and 194 or 146)
		lobbyButton.Position = mine and UDim2.fromOffset(166, 50) or UDim2.fromOffset(8, 50)
	end
	if editor.Visible then
		refreshEditor()
	end
	if not enterButton.Visible then
		picker.Visible = false
	elseif picker.Visible then
		refreshPicker()
	end
	if not inside then
		inviter.Visible = false
	elseif inviter.Visible then
		refreshInvite()
	end
end

RequestEvent.OnClientEvent:Connect(function(s)
	if type(s) ~= "table" then
		return
	end
	if s.popup then
		local p = s.popup
		if p.kind == "picker" then
			if enterButton.Visible then
				openPicker()
			end
		elseif p.kind == "invite" or p.kind == "knock" then
			showAsk(p)
		end
		return
	end
	state = s
	if s.inside and not s.note and noteOutside then
		noteText.Visible = false
	end
	if s.note then
		showNote(s.note)
	end
	refresh()
end)
player:GetAttributeChangedSignal("MatchSide"):Connect(refresh)
player:GetAttributeChangedSignal("InTrials"):Connect(refresh)
player:GetAttributeChangedSignal("HomeBusy"):Connect(refresh)
refresh()
send("hello")
