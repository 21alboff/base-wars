-- ModuleScript "ModeSelect" -> StarterPlayerScripts.Client
-- Выбор режима в лобби: четыре карточки (1 против бота, 1 на 1, 2 на 2, 2 против 2 ботов),
-- под ними сложность бота, строка поиска и «Отмена». В комнате матча (свой сервер) вместо карточек —
-- «ждём игроков» и после матча «В лобби» с обратным отсчётом.
-- Собирает и раскладывает экран сам, а когда что показывать, решает DraftUI (он же шлёт заявки серверу).
-- Оформление (цвета, шрифт, рамки) потом накладывает общая тема интерфейса, позиции она не трогает.
--
-- ModeSelect.new(parent, opts) -> объект:
--   opts.onPick(modeId, difficulty), opts.onCancel(), opts.onLobby(), opts.Config, opts.Modes,
--   opts.onFriends() — открыть «Друзья и группа»; в группе: opts.onPartyMode(modeId, difficulty) — лидер выбрал режим,
--   opts.onStart(difficulty) — лидер начинает, opts.onReady(bool) — напарник «Готов»
--   obj.frame                  — корневой Frame "ModeSelect"
--   obj:layout(compact)        — телефон: столбик 220 в ширину; компьютер: карточки в ряд по центру
--   obj:refresh(lobby, info)   — info.free (можно выбирать), info.inMatch, info.away (своя база, Коридор)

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
	gold = Color3.fromRGB(255, 220, 110),
}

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

	self.frame = make("Frame", { Name = "ModeSelect", BackgroundTransparency = 1, Size = UDim2.fromOffset(220, 290) }, parent)
	self.title = text(self.frame, "Title", 18)
	self.title.Text = "Выберите режим"

	self.cards = {}
	for _, mode in ipairs(Modes.list) do
		local card = button(self.frame, "ModeCard_" .. mode.id, "", mode.ready and COLORS[mode.id] or COLORS.soon, function()
			if not mode.ready then
				self:flash("Режим «" .. mode.name .. "» скоро появится.")
				return
			end
			local party = self.lastLobby and self.lastLobby.party
			if party then
				-- в группе режим выбирает лидер, а начинает кнопкой «Начать», когда напарник готов
				if party.isLeader then
					opts.onPartyMode(mode.id, self.difficulty)
				else
					self:flash("Режим выбирает лидер группы.")
				end
				return
			end
			opts.onPick(mode.id, mode.vsBots and self.difficulty or nil)
		end)
		local stroke = make("UIStroke", { Name = "Chosen", Thickness = 3, Color = COLORS.gold, Enabled = false,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, card)
		card.TextTransparency = 1 -- надписи — отдельные метки, чтобы имя и подпись были разного размера
		local name = text(card, "Name", 17)
		name.Text = mode.name
		name.Size = UDim2.new(1, -8, 0.6, 0)
		name.Position = UDim2.fromOffset(4, 2)
		local sub = text(card, "Sub", 11)
		sub.Size = UDim2.new(1, -8, 0.4, -4)
		sub.Position = UDim2.new(0, 4, 0.6, 0)
		sub.TextColor3 = Color3.fromRGB(225, 230, 240)
		if not mode.ready then
			name.TextColor3 = Color3.fromRGB(170, 175, 185)
			sub.Text = "скоро"
		end
		self.cards[mode.id] = { button = card, sub = sub, mode = mode, stroke = stroke }
	end

	-- сложность бота: относится к режимам против ботов
	self.difficultyRow = make("Frame", { Name = "Difficulty", BackgroundTransparency = 1, Size = UDim2.fromOffset(220, 28) }, self.frame)
	self.difficultyButtons = {}
	for i, id in ipairs(Config.Bot.order) do
		local b = button(self.difficultyRow, "Difficulty_" .. id, Config.Bot.levels[id].name, COLORS.neutral, function()
			self.difficulty = id
			self:refreshDifficulty()
		end)
		b.TextSize = 13
		b.Size = UDim2.fromOffset(70, 28)
		b.Position = UDim2.fromOffset((i - 1) * 75, 0)
		self.difficultyButtons[id] = b
	end
	self.difficultyLabel = text(self.frame, "DifficultyLabel", 12)
	self.difficultyLabel.Text = "Сложность бота"
	self.difficultyLabel.TextXAlignment = Enum.TextXAlignment.Left

	self.status = text(self.frame, "Status", 14)
	self.status.TextStrokeTransparency = 0.4
	self.status.TextScaled = false

	self.cancel = button(self.frame, "Cancel", "Отменить поиск", COLORS.danger, function()
		opts.onCancel()
	end)
	self.lobbyButton = button(self.frame, "ToLobby", "В лобби", COLORS.duel, function()
		opts.onLobby()
	end)
	-- друзья и группа: «Друзья» открывает окно, «Начать» у лидера, «Готов» у напарника
	self.friendsButton = button(self.frame, "FriendsButton", "Друзья и группа", COLORS.neutral, function()
		opts.onFriends()
	end)
	self.startButton = button(self.frame, "PartyStart", "Начать", COLORS.bot, function()
		local party = self.lastLobby and self.lastLobby.party
		if party and party.isLeader then
			if not party.mode then
				self:flash("Сначала выберите режим для группы.")
			elseif not party.allReady then
				self:flash("Ждём, пока напарник нажмёт «Готов».")
			else
				opts.onStart(self.difficulty)
			end
		end
	end)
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
	self:refreshDifficulty()
	self:layout(false)
	return self
end

function ModeSelect:refreshDifficulty()
	for id, b in pairs(self.difficultyButtons) do
		local on = id == self.difficulty
		b.BackgroundColor3 = on and COLORS.bot or COLORS.neutral
		b.TextColor3 = on and Color3.new(1, 1, 1) or Color3.fromRGB(190, 195, 205)
	end
end

-- Короткая подсказка в строке статуса (например, «скоро появится»)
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

-- Телефон: столбик 220 в ширину справа от рас (карточки 2×2), высотой не больше рамки рас (294),
-- чтобы рамку лобби не пришлось уменьшать сильнее; карточки 68 в высоту — после уменьшения на самом
-- низком телефоне (264) всё ещё от 44 под палец. Компьютер: ряд из четырёх карточек.
-- Когда карточки спрятаны (поиск, комната матча), строка статуса и кнопка поднимаются наверх.
function ModeSelect:layout(compact)
	self.compact = compact
	local list = self.Modes.list
	if compact then
		-- телефон: строка заголовка (в ней же статус), карточки 2×2 по 60, сложность, ряд кнопок 60;
		-- столбик 254 в высоту: после уменьшения рамки лобби на самом низком экране кнопки от 44
		local W, CW, CH, GAP = 220, 107, 60, 6
		self.title.Size = UDim2.fromOffset(W, 30)
		self.title.Position = UDim2.fromOffset(0, 0)
		for i, mode in ipairs(list) do
			local b = self.cards[mode.id].button
			b.Size = UDim2.fromOffset(CW, CH)
			b.Position = UDim2.fromOffset(((i - 1) % 2) * (CW + GAP), 32 + math.floor((i - 1) / 2) * (CH + GAP))
		end
		local y = 32 + 2 * CH + GAP + 4
		self.difficultyLabel.Size = UDim2.fromOffset(0, 0)
		self.difficultyRow.Position = UDim2.fromOffset(0, y)
		y += 28 + 4
		self.status.Size = UDim2.fromOffset(W, 30)
		self.status.TextSize = 12
		self.cancel.Size = UDim2.fromOffset(W, 60)
		self.lobbyButton.Size = UDim2.fromOffset(W, 60)
		self.buttonH = 60
		self.slots = { low = { status = 0, button = y }, high = { status = 0, button = 46 } }
		self.frame.Size = UDim2.fromOffset(W, y + 60)
	else
		local CW, CH, GAP = 150, 72, 10
		local W = 4 * CW + 3 * GAP
		self.title.Size = UDim2.fromOffset(W, 24)
		self.title.Position = UDim2.fromOffset(0, 0)
		for i, mode in ipairs(list) do
			local b = self.cards[mode.id].button
			b.Size = UDim2.fromOffset(CW, CH)
			b.Position = UDim2.fromOffset((i - 1) * (CW + GAP), 26)
		end
		local y = 26 + CH + 6
		self.difficultyLabel.Size = UDim2.fromOffset(120, 28)
		self.difficultyLabel.Position = UDim2.fromOffset(0, y)
		self.difficultyRow.Position = UDim2.fromOffset(120, y)
		y += 28 + 6
		self.status.Size = UDim2.fromOffset(W, 40)
		self.status.TextSize = 14
		self.cancel.Size = UDim2.fromOffset(220, 48)
		self.lobbyButton.Size = UDim2.fromOffset(220, 48)
		self.buttonH = 48
		self.slots = { low = { status = y, button = y + 42 }, high = { status = 0, button = 44 } }
		self.frame.Size = UDim2.fromOffset(W, y + 42 + 48)
	end
	self:place(self.cardsShown ~= false)
end

-- Строка статуса и кнопка: под карточками или, когда карточек нет, наверху
function ModeSelect:place(cardsShown)
	self.cardsShown = cardsShown
	local slot = cardsShown and self.slots.low or self.slots.high
	local W = self.frame.Size.X.Offset
	self.status.Position = UDim2.fromOffset(0, slot.status)
	local bx = (W - self.cancel.Size.X.Offset) / 2
	self.cancel.Position = UDim2.fromOffset(bx, slot.button)
	self.lobbyButton.Position = UDim2.fromOffset(bx, slot.button)
	-- ряд «Друзья» + «Начать»/«Готов»: на телефоне во всю ширину столбика, на компьютере 300 по центру
	local rowW = self.compact and W or 300
	local rx = (W - rowW) / 2
	local paired = self.startButton.Visible or self.readyButton.Visible
	local fw = paired and 96 or rowW
	local bh = self.buttonH or 44
	self.friendsButton.Size = UDim2.fromOffset(fw, bh)
	self.friendsButton.Position = UDim2.fromOffset(rx, slot.button)
	self.friendsButton.Text = paired and "Друзья" or "Друзья и группа"
	for _, b in ipairs({ self.startButton, self.readyButton }) do
		b.Size = UDim2.fromOffset(rowW - fw - 6, bh)
		b.Position = UDim2.fromOffset(rx + fw + 6, slot.button)
	end
end

local function modeName(Modes, id)
	local mode = id and Modes.get(id)
	return mode and mode.name or "бой"
end

-- Что видно и что написано. lobby — последнее состояние лобби с сервера.
-- info.free — игрок в лобби и свободен; info.inMatch — идёт матч; info.away — на своей базе или в Коридоре;
-- info.offerAgain — поиск затянулся, карточки снова видны, чтобы можно было выбрать бота
function ModeSelect:refresh(lobby, info)
	self.lastLobby, self.lastInfo = lobby, info
	local Modes = self.Modes
	local room = lobby.room
	local queued = lobby.status == "queued"
	local movingNow = lobby.status == "moving"
	local showCards = not room and not info.inMatch and not info.away and not movingNow
		and (info.free or info.offerAgain)
	self.frame.Visible = not info.inMatch and not info.away
	self.title.Visible = showCards
	for id, card in pairs(self.cards) do
		card.button.Visible = showCards
		if card.mode.ready then
			local waiting = lobby.waiting and lobby.waiting[id] or 0
			if card.mode.humans > 1 and waiting > 0 then
				card.sub.Text = "ждут: " .. waiting
			else
				card.sub.Text = card.mode.short or ""
			end
		end
	end
	local party = (not room) and lobby.party or nil
	local idle = showCards and not queued
	local me = nil
	for _, m in ipairs(party and party.members or {}) do
		if m.me then
			me = m
		end
	end
	for id, card in pairs(self.cards) do
		card.stroke.Enabled = party ~= nil and party.mode == id
	end
	self.friendsButton.Visible = idle
	self.startButton.Visible = idle and party ~= nil and party.isLeader
	self.readyButton.Visible = idle and party ~= nil and not party.isLeader
	local canStart = party ~= nil and party.mode ~= nil and party.allReady
	self.startButton.BackgroundColor3 = canStart and COLORS.bot or COLORS.neutral
	self.readyButton.Text = (me and me.ready) and "Готов ✓ (отменить)" or "Готов"
	self.readyButton.BackgroundColor3 = (me and me.ready) and COLORS.neutral or COLORS.bot
	self:place(showCards)
	self.difficultyRow.Visible = showCards
	self.difficultyLabel.Visible = showCards
	self.cancel.Visible = queued and not info.inMatch and not room
	self.lobbyButton.Visible = room ~= nil and room.backIn ~= nil

	local line = ""
	if room then
		if room.backIn then
			line = string.format("Матч окончен. Возврат в лобби через %d с.", room.backIn)
		elseif not room.started then
			line = string.format("Комната матча «%s». Ждём игроков: %d из %d.", modeName(Modes, room.mode), room.here or 0, room.need or 0)
		end
	elseif movingNow then
		line = "Бой найден! Открываем комнату матча «" .. modeName(Modes, lobby.mode) .. "», отменить уже нельзя…"
	elseif queued then
		local mode = Modes.get(lobby.mode)
		if lobby.mode == "tutorial" then
			line = "Готовим учебный бой…"
		elseif mode and mode.humans > 1 then
			local waiting = lobby.waiting and lobby.waiting[lobby.mode] or 1
			line = string.format("Ищем игроков для «%s»: %d из %d.", mode.name, waiting, mode.humans)
			if info.offerAgain then
				line = "Соперник пока не найден. Можно сыграть с ботом или продолжить поиск."
			end
		elseif lobby.arena then
			line = string.format("Вы в очереди, место %d. Матч начнётся, когда арена освободится.", lobby.position or 1)
		else
			line = "Готовим матч…"
		end
	elseif party then
		-- группа в лобби: кто выбирает, кого ждём
		local leader, mate = nil, nil
		for _, m in ipairs(party.members) do
			if m.leader then
				leader = m
			elseif not m.me then
				mate = m
			end
		end
		if party.isLeader then
			if not party.mode then
				line = "Вы лидер группы: выберите режим."
			elseif not party.allReady then
				line = string.format("«%s»: ждём, пока %s нажмёт «Готов».", modeName(Modes, party.mode), mate and mate.name or "напарник")
			else
				line = string.format("«%s»: все готовы, жмите «Начать».", modeName(Modes, party.mode))
			end
		else
			local who = leader and leader.name or "лидер"
			if party.mode then
				line = string.format("%s выбрал «%s». %s", who, modeName(Modes, party.mode),
					(me and me.ready) and "Вы готовы, ждём старта." or "Нажмите «Готов».")
			else
				line = "Режим выбирает " .. who .. "."
			end
		end
	elseif lobby.arena then
		line = "Сейчас на арене: " .. lobby.arena .. "."
	end
	if self.note and os.clock() < self.noteUntil then
		line = self.note
	end
	self.status.Text = line
	self.status.Visible = line ~= ""
	if self.compact and line ~= "" then
		self.title.Visible = false -- на телефоне статус стоит в строке заголовка
	end
	self.difficultyLabel.Visible = self.difficultyLabel.Visible and not self.compact
end

return ModeSelect
