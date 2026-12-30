-- ModuleScript "ModeSelect" -> StarterPlayerScripts.Client
-- Панель «Перед боем». Режим выбирают не кнопками, а местом: в замке-лобби стоят зоны старта
-- (светящиеся круги, Visuals/LobbyCastle): «2 на 2» и «2 против 2 ботов» с одной стороны двора,
-- «1 на 1» и «1 против бота» в ряд с другой. Встал в круг — открывается эта панель (рядом с выбором
-- замка, DraftUI) с названием режима, сложностью бота и кнопкой «Найти бой». В группе друзей лидер
-- начинает кнопкой «Начать», остальные жмут «Готов»; вчетвером в «2 на 2» лидер меняет «Стороны».
-- В комнате матча (свой сервер) вместо этого — «ждём игроков» и после матча «В лобби».
-- Собирает и раскладывает панель сам, а когда её показывать, решает DraftUI (он же шлёт заявки серверу).
--
-- ModeSelect.new(parent, opts) -> объект:
--   opts.onPick(modeId, difficulty) — «Найти бой», opts.onCancel(), opts.onLobby(), opts.Config, opts.Modes,
--   opts.onFriends() — открыть «Друзья и группа»; в группе: opts.onPartyMode(modeId, difficulty) — лидер в зоне,
--   opts.onStart(difficulty) — лидер начинает, opts.onReady(bool) — «Готов», opts.onRotate() — «Стороны»
--   obj.frame                  — корневой Frame "ModeSelect"
--   obj:layout(compact)        — телефон: столбик 220 в ширину; компьютер: 420 по центру
--   obj:refresh(lobby, info)   — info.zone (режим зоны, где стоит герой), info.panel (панель открыта),
--                                info.free, info.inMatch, info.away (своя база, Арена), info.offerAgain,
--                                info.easy — по профилю предлагать Лёгкого бота (nil — профиль ещё не пришёл)

local ModeSelect = {}
ModeSelect.__index = ModeSelect

local COLORS = {
	panel = Color3.fromRGB(25, 25, 35),
	bot = Color3.fromRGB(60, 170, 80),
	duel = Color3.fromRGB(70, 110, 200),
	team = Color3.fromRGB(70, 110, 200),
	teambot = Color3.fromRGB(60, 170, 80),
	soon = Color3.fromRGB(45, 50, 60),
	neutral = Color3.fromRGB(45, 50, 60),
	danger = Color3.fromRGB(150, 70, 60),
	title = Color3.new(1, 1, 1),
}

local LEADER_PICKS = "Сложность выбирает лидер группы."
local EASED_OFF = "Лёгкий: потренируйтесь ещё. Сложность можно выбрать."
local SEARCH_W = 400 -- ширина полосы поиска на телефоне

local function make(className, props, parent)
	local inst = Instance.new(className)
	for k, v in pairs(props) do
		inst[k] = v
	end
	inst.Parent = parent
	return inst
end

local function corner(parent)
	make("UICorner", { CornerRadius = UDim.new(0, 6) }, parent)
end

local function text(parent, name, size)
	return make("TextLabel", {
		Name = name,
		BackgroundTransparency = 1,
		TextColor3 = Color3.new(1, 1, 1),
		Font = Enum.Font.GothamBold,
		TextSize = size,
		TextWrapped = true,
		Text = "",
	}, parent)
end

local function button(parent, name, label, color, onClick)
	local b = make("TextButton", {
		Name = name,
		Text = label,
		BackgroundColor3 = color,
		TextColor3 = Color3.new(1, 1, 1),
		Font = Enum.Font.GothamBold,
		TextSize = 14,
		AutoButtonColor = true,
	}, parent)
	corner(b)
	b.Activated:Connect(onClick)
	return b
end

function ModeSelect.new(parent, opts)
	local self = setmetatable({}, ModeSelect)
	local Config, Modes = opts.Config, opts.Modes
	self.Modes = Modes
	self.Config = Config
	self.difficulty = Config.Bot.default
	self.compact = false
	self.note = nil
	self.noteUntil = 0
	self.zone = nil

	self.frame = make("Frame", { Name = "ModeSelect", BackgroundTransparency = 1, Size = UDim2.fromOffset(220, 200) }, parent)
	-- заголовок: режим зоны крупно, под ним одна строка о режиме
	self.title = text(self.frame, "Title", 20)
	self.title.TextColor3 = COLORS.title
	self.hint = text(self.frame, "Hint", 12)
	self.hint.TextColor3 = Color3.fromRGB(215, 220, 230)

	-- сложность бота: только в зонах против ботов
	self.difficultyRow = make("Frame", { Name = "Difficulty", BackgroundTransparency = 1, Size = UDim2.fromOffset(220, 46) }, self.frame)
	self.difficultyButtons = {}
	for i, id in ipairs(Config.Bot.order) do
		local b = button(self.difficultyRow, "Difficulty_" .. id, Config.Bot.levels[id].name, COLORS.neutral, function()
			local party = self.lastLobby and self.lastLobby.party
			if party and not party.isLeader then
				self:flash(LEADER_PICKS)
				return
			end
			self.difficulty, self.picked, self.inherited = id, id, nil
			self:refreshDifficulty()
			if party and party.isLeader and self.zone then
				opts.onPartyMode(self.zone, self.difficulty) -- группа соглашается и на сложность
			end
		end)
		b.TextSize = 13
		b.Size = UDim2.fromOffset(70, 46)
		b.Position = UDim2.fromOffset((i - 1) * 75, 0)
		self.difficultyButtons[id] = b
	end

	self.status = text(self.frame, "Status", 14)
	self.status.TextStrokeTransparency = 0.4

	-- главная кнопка: «Найти бой» в одиночку, «Начать» у лидера группы, «Готов» у остальных
	self.searchButton = button(self.frame, "SearchButton", "Найти бой", COLORS.bot, function()
		if self.zone then
			opts.onPick(self.zone, self.difficulty)
		end
	end)
	self.searchButton.TextSize = 18
	self.startButton = button(self.frame, "PartyStart", "Начать", COLORS.bot, function()
		local party = self.lastLobby and self.lastLobby.party
		if party and party.isLeader then
			if not party.mode or party.mode ~= self.zone then
				self:flash(party.mode and "Меняем режим группы, секунду…" or "Встаньте в круг режима, чтобы выбрать его для группы.")
			elseif not party.allReady then
				self:flash("Ждём, пока все в группе нажмут «Готов».")
			else
				opts.onStart(self.difficulty)
			end
		end
	end)
	self.startButton.TextSize = 18
	self.readyButton = button(self.frame, "PartyReady", "Готов", COLORS.bot, function()
		local party = self.lastLobby and self.lastLobby.party
		if party then
			local me = nil
			for _, m in ipairs(party.members) do
				if m.me then
					me = m
				end
			end
			opts.onReady(not (me and me.ready))
		end
	end)
	self.readyButton.TextSize = 16
	-- позвать друзей: против друга в «1 на 1», вчетвером или вдвоём вместе в «2 на 2»
	self.friendsButton = button(self.frame, "FriendsButton", "С друзьями", COLORS.neutral, function()
		opts.onFriends()
	end)
	self.sidesButton = button(self.frame, "SidesButton", "Стороны", COLORS.neutral, function()
		if opts.onRotate then
			opts.onRotate()
		end
	end)
	self.cancel = button(self.frame, "Cancel", "Отменить поиск", COLORS.danger, function()
		opts.onCancel()
	end)
	-- никто не находится: бой с ботами прямо отсюда, без похода в другой круг (отчёт dot 279)
	self.botsButton = button(self.frame, "PlayBots", "Играть с ботом", COLORS.bot, function()
		if self.botsMode then
			opts.onBots(self.botsMode, self.difficulty)
		end
	end)
	self.botsButton.TextSize = 14
	self.botsButton.TextWrapped = true
	self.lobbyButton = button(self.frame, "ToLobby", "В лобби", COLORS.duel, function()
		opts.onLobby()
	end)
	self.againButton = button(self.frame, "Again", "Ещё раз", COLORS.bot, function()
		opts.onAgain()
	end)
	self:refreshDifficulty()
	self:layout(false)
	return self
end

-- Участник группы видит сложность, которую выбрал лидер: на ней и пойдёт бой (отчёт dot 457)
function ModeSelect:refreshDifficulty()
	local lobby = self.lastLobby
	local party = lobby and not lobby.room and lobby.party or nil
	local shown = self.difficulty
	if party and not party.isLeader then
		shown = party.difficulty
	end
	for id, b in pairs(self.difficultyButtons) do
		local on = id == shown
		b.BackgroundColor3 = on and COLORS.bot or COLORS.neutral
		b.TextColor3 = on and Color3.new(1, 1, 1) or Color3.fromRGB(190, 195, 205)
	end
end

-- Короткая подсказка в строке статуса
function ModeSelect:flash(message)
	self.note = message
	self.noteUntil = os.clock() + 4
	if self.lastLobby then
		self:refresh(self.lastLobby, self.lastInfo)
	end
	task.delay(4.1, function()
		if os.clock() >= self.noteUntil and self.lastLobby then
			self.note = nil
			self:refresh(self.lastLobby, self.lastInfo)
		end
	end)
end

-- Ширина и высота кнопок: телефон — столбик 220, кнопки 56 под палец; компьютер — 420, кнопки 48
function ModeSelect:layout(compact)
	self.compact = compact
	self.W = compact and 220 or 420
	self.buttonH = compact and 56 or 48
	local W = self.W
	self.difficultyRow.Size = UDim2.fromOffset(W, 46)
	local bw = math.floor((W - 2 * 5) / 3)
	for i, id in ipairs(self.Config.Bot.order) do
		local b = self.difficultyButtons[id]
		b.Size = UDim2.fromOffset(bw, 46)
		b.Position = UDim2.fromOffset((i - 1) * (bw + 5), 0)
	end
	self.status.TextSize = 14
	if self.lastLobby then
		self:refresh(self.lastLobby, self.lastInfo)
	else
		self:stack({})
	end
end

-- Кладёт видимое столбиком сверху вниз; rows — список { элемент, высота } или { pair = {левый, правый}, высота, доля левого }
function ModeSelect:stack(rows, width)
	local W, y, gap = width or self.W or 220, 0, 6
	for _, row in ipairs(rows) do
		local item, h, share = row.pair or row[1], row[2], row[3]
		if row.pair then
			local lw = math.floor((W - gap) * (share or 0.5))
			item[1].Size = UDim2.fromOffset(lw, h)
			item[1].Position = UDim2.fromOffset(0, y)
			item[2].Size = UDim2.fromOffset(W - gap - lw, h)
			item[2].Position = UDim2.fromOffset(lw + gap, y)
		else
			item.Size = UDim2.fromOffset(W, h)
			item.Position = UDim2.fromOffset(0, y)
		end
		y += h + gap
	end
	self.frame.Size = UDim2.fromOffset(W, math.max(0, y - gap))
end

local function modeName(Modes, id)
	local mode = id and Modes.get(id)
	return mode and mode.name or "бой"
end

-- Кто ждёт в других кругах: «В круге «2 на 2» ждёт 1 игрок.» или nil
local function waitingElsewhere(Modes, lobby, mine)
	for _, mode in ipairs(Modes.list) do
		local n = lobby.waiting and lobby.waiting[mode.id] or 0
		if mode.id ~= mine and mode.humans > 1 and n > 0 then
			return string.format("В круге «%s» %s.", mode.name, n == 1 and "ждёт 1 игрок" or string.format("ждут %d игрока", n))
		end
	end
	return nil
end

-- Что видно и что написано. lobby — последнее состояние лобби с сервера.
function ModeSelect:refresh(lobby, info)
	self.lastLobby, self.lastInfo = lobby, info
	info = info or {}
	local Modes = self.Modes
	local room = lobby.room
	local queued = lobby.status == "queued"
	local movingNow = lobby.status == "moving"
	local party = (not room) and lobby.party or nil
	local me = nil
	for _, m in ipairs(party and party.members or {}) do
		if m.me then
			me = m
		end
	end
	-- режим панели: зона, где стоит герой; у не-лидера группы — режим, выбранный лидером
	local zone = info.zone
	if party and not party.isLeader then
		zone = party.mode
	end
	self.zone = zone
	local follows = party ~= nil and not party.isLeader
	if self.note == LEADER_PICKS and not follows then
		self.note = nil -- вышел из группы или сам стал лидером
	end
	-- лидер ушёл, теперь лидер я: остаётся сложность, на которую группа соглашалась (отчёт dot 466)
	if not party or (party.green and not self.greenBefore) then
		self.inherited = nil -- группы нет или в неё пришёл новичок: предлагаем заново
	end
	if party and self.followed and not follows then
		self.inherited = party.difficulty
	end
	self.followed, self.greenBefore = follows, party ~= nil and party.green == true
	-- лёгкий бот, пока побед мало или после поражений подряд от Среднего (PlayerStats.wantsEasy), — если игрок сам не
	-- выбрал другого. Урок можно обойти или пропустить (отчёт dot 335); пока профиль не пришёл — судим по уроку
	local user = game:GetService("Players").LocalPlayer
	local green = user:GetAttribute("TutorialDone") ~= true
	if info.easy ~= nil then
		green = info.easy
	end
	if party and party.green then
		green = true -- в группе есть новичок: первый бой и для опытного лидера с Лёгким
	end
	local first = (green or user:GetAttribute("LessonNext") ~= nil) and self.Config.Bot.levels.easy ~= nil
	self.difficulty = self.inherited or self.picked or (first and "easy" or self.Config.Bot.default)
	self:refreshDifficulty()
	local mode = zone and Modes.get(zone)
	-- группа больше, чем помещается в режим («1 против бота» группе сервер меняет на «2 против 2 ботов»)
	local fits = zone == "bot" and Modes.get("teambot") or mode
	local tooMany = party ~= nil and fits ~= nil and #party.members > fits.humans
	self.botsMode = nil
	local open = info.panel and info.free and not room and not movingNow and not queued and mode ~= nil
	self.frame.Visible = not info.inMatch and not info.away

	for _, el in ipairs({ self.title, self.hint, self.difficultyRow, self.searchButton, self.startButton, self.readyButton,
		self.friendsButton, self.sidesButton, self.cancel, self.botsButton, self.lobbyButton, self.againButton }) do
		el.Visible = false
	end
	local rows = {}
	local bh = self.buttonH or 56
	local line = ""
	if open then
		self.title.Text = mode.name
		self.hint.Text = mode.hint or ""
		self.title.Visible, self.hint.Visible = true, not self.compact -- на телефоне хватает строки состояния
		table.insert(rows, { self.title, 26 })
		if not self.compact then
			table.insert(rows, { self.hint, 20 })
		end
		if mode.vsBots then
			self.difficultyRow.Visible = true
			table.insert(rows, { self.difficultyRow, 46 })
		end
	end

	if room then
		if room.again then
			line = "Начинаем новый бой…"
		elseif room.backIn then
			line = string.format("Матч окончен. Возврат в лобби через %d с.", room.backIn)
		elseif not room.started then
			line = string.format("Комната матча «%s». Ждём игроков: %d из %d.", modeName(Modes, room.mode), room.here or 0, room.need or 0)
		end
	elseif movingNow then
		line = "Бой найден! Открываем комнату матча «" .. modeName(Modes, lobby.mode) .. "», отменить уже нельзя…"
	elseif queued then
		local qmode = Modes.get(lobby.mode)
		if lobby.mode == "tutorial" then
			line = "Готовим учебный бой…"
			if lobby.lessonPlace then
				line = string.format("Учебная арена занята. Вы в очереди, место %d.", lobby.lessonPlace)
			end
		elseif qmode and qmode.humans > 1 then
			local waiting = lobby.waiting and lobby.waiting[lobby.mode] or 1
			local who = qmode.vsBots and "напарника" or (qmode.humans > 2 and "игроков" or "соперника")
			line = string.format("Ищем %s: %d из %d.", who, waiting, qmode.humans)
			local people = party and #party.members or 1
			local lead = party == nil or party.isLeader
			if people == 3 and waiting <= 3 then
				line = "Вас трое, нужен четвёртый: позовите друга."
			elseif info.offerAgain then
				line = qmode.vsBots and "Напарник пока не нашёлся." or (qmode.humans > 2 and "Игроков пока не хватает." or "Соперник пока не нашёлся.")
				if not lead then
					line ..= " Лидер может выбрать бой вдвоём против ботов."
				elseif people <= 2 then
					self.botsMode = people == 2 and "teambot" or "bot"
				end
			end
			-- выход из круга снимает поиск: говорим заранее, а не после
			if lead then
				line ..= " Не выходите из круга."
			end
			local elsewhere = party == nil and waitingElsewhere(Modes, lobby, lobby.mode)
			if elsewhere then
				line ..= " " .. elsewhere
			end
		elseif lobby.arena then
			line = string.format("Вы в очереди, место %d. Матч начнётся, когда арена освободится.", lobby.position or 1)
		else
			line = "Готовим матч…"
		end
	elseif party then
		-- группа: кто выбирает, кого ждём, кто с кем на одной стороне
		local leader, waitingFor = nil, {}
		for _, m in ipairs(party.members) do
			if m.leader then
				leader = m
			elseif not m.ready then
				table.insert(waitingFor, m.name)
			end
		end
		local sidesLine = ""
		if party.sides then
			sidesLine = string.format(" Синие: %s. Красные: %s.", table.concat(party.sides[1], ", "), table.concat(party.sides[2], ", "))
		elseif party.mode == "duel" and #party.members == 2 then
			sidesLine = " Вы играете друг против друга."
		end
		if party.isLeader then
			if tooMany and zone then
				line = string.format("Вас %d, а в этом круге место для %d. Вам в круг «2 на 2».", #party.members, fits.humans)
			elseif not party.mode or (zone and party.mode ~= zone) then
				line = "Вы лидер группы: встаньте в круг режима."
			elseif #waitingFor > 0 then
				line = string.format("Готовы %d из %d. Ждём: %s.%s", #party.members - #waitingFor, #party.members, table.concat(waitingFor, ", "), sidesLine)
			else
				line = "Все готовы, жмите «Начать»." .. sidesLine
			end
		else
			local who = leader and leader.name or "лидер"
			if party.mode then
				line = string.format("%s выбрал «%s». %s%s", who, modeName(Modes, party.mode),
					(me and me.ready) and "Вы готовы, ждём старта." or "Выберите замок и класс и нажмите «Готов».", sidesLine)
			else
				line = who .. " выбирает режим: ждите в лобби."
			end
		end
	elseif open then
		-- Лёгкий вернулся после поражений от Среднего: говорим почему, пока игрок не выбрал сам (отчёт dot 495)
		local easedOff = info.tooHard and not self.picked and not self.inherited and self.difficulty == "easy"
		line = mode.vsBots and easedOff and EASED_OFF or ""
		if mode.humans > 1 then
			line = waitingElsewhere(Modes, lobby, zone)
				or (mode.vsBots and easedOff and EASED_OFF)
				or (mode.vsBots and "Напарника подберём сами или позовите друга." or "Против случайных игроков или позовите друзей.")
		end
		local waiting = lobby.waiting and lobby.waiting[zone] or 0
		if mode.humans > 1 and waiting > 0 then
			line = string.format("Уже ждут: %d из %d.", waiting, mode.humans)
		end
	end
	if self.trouble and not queued and not movingNow and not (room and room.again) then
		-- матч сорвался по нашей вине (например, не построилась карта): причина стоит, пока не начнётся новый
		line = self.trouble .. (room and room.backIn and string.format(" Возврат в лобби через %d с.", room.backIn) or "")
	end
	if self.note and os.clock() < self.noteUntil and not (room and (room.again or self.trouble)) then
		line = self.note
	end
	self.status.Text = line
	self.status.Visible = line ~= ""
	if line ~= "" then
		-- в поиске строка длиннее: сколько ждём, про круг и кто ждёт в других кругах
		local searching = queued and not room
		table.insert(rows, { self.status, searching and (self.compact and 40 or 58) or (self.compact and (self.trouble and 82 or 62) or 40) })
	end

	if open then
		if party and party.isLeader then
			self.startButton.Visible = true
			local canStart = party.mode == zone and party.allReady and not tooMany
			self.startButton.BackgroundColor3 = canStart and COLORS.bot or COLORS.neutral
			self.friendsButton.Visible = true
			self.friendsButton.Text = "Друзья"
			table.insert(rows, { pair = { self.friendsButton, self.startButton }, nil, bh, 0.4 })
			if party.sides then
				self.sidesButton.Visible = true
				table.insert(rows, { self.sidesButton, self.compact and 48 or 40 })
			end
		elseif party then
			self.readyButton.Visible = true
			self.readyButton.Text = (me and me.ready) and "Готов ✓ (отменить)" or "Готов"
			self.readyButton.BackgroundColor3 = (me and me.ready) and COLORS.neutral or COLORS.bot
			table.insert(rows, { self.readyButton, bh })
		else
			self.searchButton.Visible = true
			self.searchButton.Text = mode.humans > 1 and "Найти бой" or "В бой"
			table.insert(rows, { self.searchButton, bh })
			if mode.humans > 1 then
				self.friendsButton.Visible = true
				self.friendsButton.Text = mode.id == "duel" and "Позвать друга" or "Позвать друзей"
				table.insert(rows, { self.friendsButton, self.compact and 48 or 40 })
			end
		end
	elseif queued and not info.inMatch and not room then
		self.cancel.Visible = true
		if self.botsMode then
			self.botsButton.Visible = true
			self.botsButton.Text = self.botsMode == "teambot" and "Вдвоём против ботов" or "Играть с ботом"
			table.insert(rows, { pair = { self.cancel, self.botsButton }, nil, bh, 0.42 })
		else
			table.insert(rows, { self.cancel, bh })
		end
	elseif room and room.backIn then
		self.lobbyButton.Visible = true
		if room.canAgain then -- после боя с ботом: сразу новый такой же, без возврата в лобби
			self.againButton.Visible = true
			local level = self.Config.Bot.levels[room.againBot or ""]
			self.againButton.Text = "Ещё раз" .. (level and "\n" .. level.name .. " бот" or "")
			table.insert(rows, { pair = { self.lobbyButton, self.againButton }, nil, bh, 0.5 })
		else
			table.insert(rows, { self.lobbyButton, bh })
		end
	end
	-- поиск на телефоне — низкая широкая полоса сверху: столбик посередине закрывал бы самого героя
	local strip = self.compact and queued and not room
	self:stack(rows, strip and SEARCH_W or nil)
	if strip and self.cancel.Visible and not self.botsMode then
		self.cancel.Size = UDim2.fromOffset(220, bh)
		self.cancel.Position = UDim2.fromOffset((SEARCH_W - 220) / 2, self.cancel.Position.Y.Offset)
	end
end

return ModeSelect
