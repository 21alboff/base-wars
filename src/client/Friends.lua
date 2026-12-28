-- ModuleScript "Friends" -> StarterPlayerScripts.Client
-- Друзья и группа в лобби: окно «Друзья и группа» со списком игроков сервера, кнопками «В друзья»
-- (штатный запрос дружбы Roblox) и «Позвать» (в свою группу), «Позвать друга в игру» (штатное окно
-- приглашений Roblox) и составом своей группы; всплывающее «X зовёт вас в группу» с «Принять» и «Нет».
-- Своей системы друзей нет: дружба — это друзья Roblox, а группа живёт на сервере лобби (Shared.Parties).
--
-- Friends.new(opts) -> объект; opts.fire(action, ...) — отправить действие на сервер (LobbyEvent)
--   obj:open() / obj:close() / obj:refresh(lobby)

local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")
local SocialService = game:GetService("SocialService")

local UiFit = require(script.Parent:WaitForChild("UiFit"))
local OneWindow = require(script.Parent:WaitForChild("OneWindow"))

local Friends = {}
Friends.__index = Friends

local player = Players.LocalPlayer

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

local function text(parent, name, size, value)
	return make("TextLabel", {
		Name = name,
		BackgroundTransparency = 1,
		TextColor3 = Color3.new(1, 1, 1),
		Font = Enum.Font.GothamBold,
		TextSize = size,
		TextWrapped = true,
		Text = value or "",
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

local GREEN, BLUE, RED, GREY = Color3.fromRGB(60, 170, 80), Color3.fromRGB(70, 110, 200), Color3.fromRGB(150, 70, 60), Color3.fromRGB(45, 50, 60)
local W, ROW = 380, 48

-- Дружба в Roblox: спрашиваем один раз на игрока (запрос ждёт ответа сервиса, поэтому в фоне). Сам Roblox
-- ответ тоже запоминает, поэтому о новой дружбе узнаём из его событий, а не повторным вопросом (отчёт dot 214)
local friendCache = {}
Players.PlayerRemoving:Connect(function(other) -- вышедших не помним: список не растёт на долгом сервере
	friendCache[other.UserId] = nil
end)
local ASK_AGAIN = 10 -- сервис не ответил: через столько секунд можно спросить снова
local function watchFriends(onChange)
	for name, friends in pairs({ PlayerFriendedEvent = true, PlayerUnfriendedEvent = false }) do
		task.spawn(function()
			for _ = 1, 10 do -- события появляются не сразу после входа
				local ok, event = pcall(function()
					return StarterGui:GetCore(name)
				end)
				if ok and event then
					event.Event:Connect(function(other)
						if other then
							friendCache[other.UserId] = friends
							onChange()
						end
					end)
					return
				end
				task.wait(1)
			end
		end)
	end
end
local function isFriend(userId, onKnown)
	local known = friendCache[userId]
	if known ~= nil then
		return known
	end
	friendCache[userId] = false
	task.spawn(function()
		local ok, yes = pcall(function()
			return player:IsFriendsWith(userId)
		end)
		if ok and yes then
			friendCache[userId] = true
			onKnown()
		elseif not ok then
			task.wait(ASK_AGAIN)
			friendCache[userId] = nil -- это сбой, а не «нет»
		end
	end)
	return false
end

-- Штатный запрос дружбы Roblox
local function askFriend(other)
	pcall(function()
		StarterGui:SetCore("PromptSendFriendRequest", other)
	end)
end

-- Штатное окно Roblox «Пригласить друзей в игру»: придут прямо на этот сервер.
-- onFail — Roblox не разрешил или не ответил: иначе кнопка молчит (отчёт dot 279)
local function inviteToGame(onFail)
	task.spawn(function()
		local ok, can = pcall(function()
			return SocialService:CanSendGameInviteAsync(player)
		end)
		if ok and can then
			ok = pcall(function()
				SocialService:PromptGameInvite(player)
			end)
		end
		if not (ok and can) then
			onFail()
		end
	end)
end

local INVITE_GAME = "Позвать друга в игру"

function Friends.new(opts)
	local self = setmetatable({}, Friends)
	self.fire = opts.fire
	self.lobby = {}
	self.rows = {}
	-- поверх всего лобби (кнопка обучения живёт в окне с порядком 20)
	self.gui = make("ScreenGui", { Name = "FriendsUI", ResetOnSpawn = false, DisplayOrder = 21 }, player:WaitForChild("PlayerGui"))

	-- окно «Друзья и группа»
	local panel = make("Frame", {
		Name = "FriendsPanel",
		Size = UDim2.fromOffset(W, 300),
		BackgroundColor3 = Color3.fromRGB(25, 25, 35),
		BackgroundTransparency = 0.05,
		Visible = false,
	}, self.gui)
	corner(panel)
	panel.Active = true -- под окном нажатия не проходят
	self.panel = panel
	OneWindow.add(panel, "Visible") -- открыли «Мой замок» или лавку: «Друзья» закрываются, и наоборот
	local title = text(panel, "Title", 18, "Друзья и группа")
	title.Size = UDim2.fromOffset(W - 120, 30)
	title.Position = UDim2.fromOffset(12, 8)
	title.TextXAlignment = Enum.TextXAlignment.Left
	local close = button(panel, "Close", "Закрыть", GREY, function()
		self:close()
	end)
	close.Size = UDim2.fromOffset(96, 44)
	close.Position = UDim2.fromOffset(W - 104, 6)

	self.partyLine = text(panel, "PartyLine", 14)
	self.partyLine.Size = UDim2.fromOffset(W - 24, 36)
	self.partyLine.Position = UDim2.fromOffset(12, 54)
	self.partyLine.TextXAlignment = Enum.TextXAlignment.Left
	self.leaveParty = button(panel, "LeaveParty", "Выйти из группы", RED, function()
		self.fire("leaveParty")
	end)
	self.inviteGame = button(panel, "InviteGame", INVITE_GAME, BLUE, function()
		inviteToGame(function()
			self.inviteGame.Text = "Сейчас позвать нельзя"
			task.delay(4, function()
				self.inviteGame.Text = INVITE_GAME
			end)
		end)
	end)
	self.list = make("ScrollingFrame", {
		Name = "People",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 6,
		CanvasSize = UDim2.new(),
	}, panel)
	self.empty = text(panel, "Empty", 14, "На сервере пока никого, кроме вас. Позовите друга в игру кнопкой выше.")
	self.empty.TextColor3 = Color3.fromRGB(200, 205, 215)

	self.fitPanel = UiFit.fit(panel, { when = function()
		return panel.Visible
	end, maxScale = 1 })

	-- «X зовёт вас в группу»
	local popup = make("Frame", {
		Name = "InvitePopup",
		Size = UDim2.fromOffset(360, 104),
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 8),
		BackgroundColor3 = Color3.fromRGB(25, 25, 35),
		BackgroundTransparency = 0.05,
		Visible = false,
	}, self.gui)
	corner(popup)
	make("UIStroke", { Thickness = 2, Color = Color3.fromRGB(255, 220, 110) }, popup)
	self.popup = popup
	self.popupText = text(popup, "Text", 16)
	self.popupText.Size = UDim2.fromOffset(340, 40)
	self.popupText.Position = UDim2.fromOffset(10, 4)
	local accept = button(popup, "Accept", "Принять", GREEN, function()
		if self.popupFrom then
			self.fire("accept", self.popupFrom)
		end
		popup.Visible = false
	end)
	accept.Size = UDim2.fromOffset(165, 46)
	accept.Position = UDim2.fromOffset(10, 50)
	local decline = button(popup, "Decline", "Нет", GREY, function()
		if self.popupFrom then
			self.fire("decline", self.popupFrom)
		end
		popup.Visible = false
	end)
	decline.Size = UDim2.fromOffset(165, 46)
	decline.Position = UDim2.fromOffset(185, 50)
	watchFriends(function()
		self:refresh(self.lobby)
	end)
	player:GetAttributeChangedSignal("MatchSide"):Connect(function()
		self:refresh(self.lobby)
	end)
	return self
end

function Friends:open()
	self.panel.Visible = true
	self:refresh(self.lobby)
	self.fitPanel()
end

function Friends:close()
	self.panel.Visible = false
end

function Friends:isOpen()
	return self.panel.Visible
end

-- Строка игрока: имя, «В друзья», «Позвать»
function Friends:row(i)
	local r = self.rows[i]
	if r then
		return r
	end
	local frame = make("Frame", { Name = "Person" .. i, BackgroundTransparency = 1, Size = UDim2.fromOffset(W - 30, ROW) }, self.list)
	local name = text(frame, "Name", 14)
	name.TextXAlignment = Enum.TextXAlignment.Left
	name.Size = UDim2.fromOffset(W - 30 - 196, ROW)
	local friend = button(frame, "Friend", "В друзья", BLUE, function()
		if r.data then
			askFriend(r.data.player)
		end
	end)
	friend.Size = UDim2.fromOffset(92, 44)
	friend.Position = UDim2.fromOffset(W - 30 - 192, 2)
	local invite = button(frame, "Invite", "Позвать", GREEN, function()
		if r.data then
			self.fire("invite", r.data.player)
		end
	end)
	invite.Size = UDim2.fromOffset(92, 44)
	invite.Position = UDim2.fromOffset(W - 30 - 94, 2)
	r = { frame = frame, name = name, friend = friend, invite = invite }
	self.rows[i] = r
	return r
end

function Friends:refresh(lobby)
	self.lobby = lobby or {}
	lobby = self.lobby
	-- в матче, в том числе на этом же сервере, окна и приглашения нет
	local inRoom = lobby.room ~= nil or workspace:GetAttribute("MatchRoom") == true or player:GetAttribute("MatchSide") ~= nil

	-- приглашение в группу: первое из пришедших
	local inv = (not inRoom) and lobby.invites and lobby.invites[1] or nil
	self.popupFrom = inv and inv.player or nil
	self.popup.Visible = inv ~= nil
	if inv then
		self.popupText.Text = inv.name .. " зовёт вас в группу"
	end
	if inRoom then
		self.panel.Visible = false
		return
	end

	-- группа
	local party = lobby.party
	local y = 54
	if party then
		local parts = {}
		for _, m in ipairs(party.members) do
			local who = m.me and "вы" or m.name
			if m.leader then
				who ..= " (лидер)"
			elseif m.ready then
				who ..= " — готов"
			else
				who ..= " — не готов"
			end
			table.insert(parts, who)
		end
		self.partyLine.Text = "Ваша группа: " .. table.concat(parts, ", ")
		self.partyLine.Visible = true
		self.leaveParty.Visible = true
		self.leaveParty.Size = UDim2.fromOffset(170, 44)
		self.leaveParty.Position = UDim2.fromOffset(12, y + 38)
		self.inviteGame.Size = UDim2.fromOffset(W - 24 - 180, 44)
		self.inviteGame.Position = UDim2.fromOffset(12 + 180, y + 38)
		y += 38 + 50
	else
		self.partyLine.Text = "Позовите игрока в группу: играйте вместе против ботов, 2 на 2 или друг против друга."
		self.partyLine.Visible = true
		self.leaveParty.Visible = false
		self.inviteGame.Size = UDim2.fromOffset(W - 24, 44)
		self.inviteGame.Position = UDim2.fromOffset(12, y + 38)
		y += 38 + 50
	end

	-- игроки сервера
	local people = lobby.people or {}
	local listH = 2 * ROW + 4 -- две строки видно сразу, остальные прокруткой: окно влезает на низкий телефон
	self.list.Position = UDim2.fromOffset(12, y)
	self.list.Size = UDim2.fromOffset(W - 18, listH)
	self.list.CanvasSize = UDim2.fromOffset(0, #people * ROW)
	self.empty.Size = UDim2.fromOffset(W - 24, 60)
	self.empty.Position = UDim2.fromOffset(12, y)
	self.empty.Visible = #people == 0
	for i, data in ipairs(people) do
		local r = self:row(i)
		r.data = data
		r.frame.Visible = true
		r.frame.Position = UDim2.fromOffset(0, (i - 1) * ROW)
		local note = (data.together and " · в вашей группе") or (data.busy and " · в матче") or (data.inParty and " · в другой группе") or ""
		r.name.Text = data.name .. note
		local friend = isFriend(data.userId, function()
			self:refresh(self.lobby)
		end)
		r.friend.Visible = not friend
		r.invite.Visible = not data.together and not data.busy and not (party and not party.isLeader)
	end
	for i = #people + 1, #self.rows do
		self.rows[i].frame.Visible = false
		self.rows[i].data = nil
	end
	local h = y + listH + 10
	if self.panel.Size.Y.Offset ~= h then
		self.panel.Size = UDim2.fromOffset(W, h)
	end
end

return Friends
