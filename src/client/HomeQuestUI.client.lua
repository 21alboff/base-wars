-- LocalScript "HomeQuestUI" -> StarterPlayerScripts.Client
-- Начальный квест своего замка на экране игрока: «!» над гоблином-управляющим, разговор, договор, карточка задания,
-- стрелка «Сюда» и дорожка на земле. Ещё стол управляющего (сбор монет и обмен) и вращение пилы на лесопилке.
-- Правила — Shared.HomeQuest, состояние берётся из копии профиля, всё решает сервер (Server.HomeBase.Quest).

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Economy = require(Shared:WaitForChild("Economy"))
local HomeQuest = require(Shared:WaitForChild("HomeQuest"))
local HomeWorlds = require(Shared:WaitForChild("HomeWorlds"))
local Races = require(Shared:WaitForChild("Races"))
local ProfileClient = require(script.Parent:WaitForChild("ProfileClient"))
local UiFit = require(script.Parent:WaitForChild("UiFit"))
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

local function send(action)
	RequestEvent:FireServer(action)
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

local function talkPage()
	local data = ProfileClient.profile
	local step = data and HomeQuest.step(data, myRace())
	local function sail()
		local g = goblin()
		if g then
			g:SetAttribute("SaleAt", workspace:GetServerTimeNow()) -- гоблин радуется (GoblinLife), только у себя
		end
		send("questStart")
		close()
	end
	if not data then
		return { "Гоблин-управляющий", "Секунду, ищу ваши бумаги. Прогресс ещё загружается.", { "Подождать", close } }
	elseif step == nil then
		return { "Гоблин-управляющий", "Замок работает, лесопилка и рудник копят монеты. Заходите почаще и собирайте доход.",
			{ "Отплыть к замку", sail } }
	elseif step ~= "talk" then
		return { "Гоблин-управляющий", "Мы ещё не закончили. " .. HomeQuest.Steps[step].text .. ".", { "Отплыть к замку", sail } }
	elseif data.base.open then
		return { "Гоблин-управляющий", "Замок у вас уже открыт. Но договор мы так и не подписали! Покажу пристань, башню "
			.. "и как лесопилка с рудником приносят монеты.", { "Отплыть к замку", sail }, { "Позже", close } }
	end
	return { "Гоблин-управляющий", "У меня есть свободный замок. Подпишете договор, и он ваш!\n\nЛодка довезёт до пристани. "
		.. "Идите к главной башне, на столе лежит договор. Потом поставите лесопилку и рудник, они сами приносят монеты.",
		{ "Отплыть к замку", sail }, { "Позже", close } }
end

ProximityPromptService.PromptTriggered:Connect(function(prompt, who)
	if prompt.Name == "QuestTalk" and (who == nil or who == player) then
		open(talkPage)
	end
end)

------------------------------------------------------------------
-- Окна в замке
------------------------------------------------------------------
local function contractPage()
	return { "Договор на замок", "Управляющий передаёт замок и остров вокруг него игроку " .. player.DisplayName .. ".\n\n"
		.. "Хозяин ставит лесопилку и рудник. Монеты замка идут на его постройки, лишние можно менять на печати.",
		{ "Подписать", function()
			send("sign")
			close()
		end }, { "Позже", close } }
end

local function keysPage()
	return { "Ключи от замка ваши", "Договор подписан. Осталось поставить лесопилку и рудник, это бесплатно.\n\n"
		.. "Идите по стрелкам на земле.", { "Понятно", close } }
end

local function donePage()
	local land = HomeWorlds.get(myRace())
	local first = land.plots[1]
	local data = ProfileClient.profile
	local offer = first and data and Economy.plotOffer(data, myRace(), land.plots, first.id)
	return { "Замок работает", string.format("Лесопилка и рудник приносят по %d монеты в час, даже когда вас нет. Склад держит доход за %d часов. "
		.. "Собирайте монеты у зданий или у стола в башне.%s", Economy.Producers.sawmill.rate, Economy.StorageHours[1],
		offer and string.format("\n\nПервая постройка: %s, %d монет.", first.name, offer.price) or ""), { "Отлично", close } }
end

local function deskPage()
	local data, race = ProfileClient.profile, myRace()
	if not data then
		return { "Стол управляющего", "Прогресс ещё загружается.", { "Закрыть", close } }
	end
	local now = math.floor(workspace:GetServerTimeNow())
	local c = Economy.castle(data, race, now)
	local offer = Economy.exchangeOffer(data, now, race)
	return { "Стол управляющего", string.format("В казне замка: %d монет\nНакоплено в зданиях: %d из %d\nДоход: %d в час\n\n"
		.. "%d монет меняются на 1 печать. Сегодня можно получить ещё %d.", c.coins, c.stored, c.cap, c.rate, Economy.COINS_PER_SEAL, offer.left),
		{ "Собрать: " .. c.stored, function()
			send("collect")
		end }, { "Обменять на " .. offer.seals .. " печатей", function()
			if offer.seals > 0 then
				send("exchange")
			end
		end } }
end

local wantGoblin = false -- игрок пробовал войти в закрытый замок: ведём к гоблину
local PAGES = { contract = contractPage, keys = keysPage, questDone = donePage, desk = deskPage }
RequestEvent.OnClientEvent:Connect(function(s)
	local kind = type(s) == "table" and s.popup and s.popup.kind
	if kind == "needQuest" then
		wantGoblin = true
	elseif PAGES[kind] then
		open(PAGES[kind])
	end
end)

------------------------------------------------------------------
-- Карточка задания и стрелки
------------------------------------------------------------------
local card = make("Frame", {
	Name = "Step", Size = UDim2.fromOffset(300, 62), BackgroundColor3 = Color3.fromRGB(22, 26, 36),
	BackgroundTransparency = 0.12, BorderSizePixel = 0, Visible = false,
}, gui)
make("UICorner", { CornerRadius = UDim.new(0, 8) }, card)
local pointer = text(card, "Pointer", UDim2.fromOffset(44, 44), UDim2.fromOffset(6, 9), 30, GOLD)
pointer.TextXAlignment, pointer.TextYAlignment = Enum.TextXAlignment.Center, Enum.TextYAlignment.Center
pointer.Text = "▲"
local cardTitle = text(card, "StepTitle", UDim2.new(1, -62, 0, 18), UDim2.fromOffset(54, 6), 14, GOLD)
local cardText = text(card, "StepText", UDim2.new(1, -62, 0, 34), UDim2.fromOffset(54, 25), 14)
UiFit.onResize(gui, function()
	-- слева плашка замка (до 312), по центру на компьютере, на телефоне сразу за плашкой
	local w = UiFit.area(gui).X
	local size = math.min(300, w - 320 - 10)
	card.Size = UDim2.fromOffset(size, 62)
	card.Position = UiFit.compact(gui) and UDim2.fromOffset(320, 48) or UDim2.fromOffset(math.max(324, w / 2 - size / 2), 12)
end)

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
local bang = make("BillboardGui", { Name = "Bang", Size = UDim2.fromScale(3.4, 4.6), StudsOffset = Vector3.new(0, 11.6, 0), MaxDistance = 260 }, nil)
make("TextLabel", {
	Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Font = Enum.Font.GothamBlack, TextScaled = true,
	TextColor3 = Color3.fromRGB(255, 208, 60), TextStrokeColor3 = Color3.fromRGB(70, 36, 0), TextStrokeTransparency = 0, Text = "!",
}, bang)

-- Стрелки на земле: каждая из двух планок уголком
local STEP, COUNT = 9, 9
local chevrons = {}
for i = 1, COUNT do
	chevrons[i] = { ghost(Vector3.new(0.7, 0.15, 2.6), GOLD), ghost(Vector3.new(0.7, 0.15, 2.6), GOLD) }
end
local function hideChevrons(from)
	for i = from, COUNT do
		chevrons[i][1].Parent, chevrons[i][2].Parent = nil, nil
	end
end
local function layChevrons(land, origin, from, to)
	local marks = HomeQuest.marks(HomeQuest.path(land, from, to), STEP, COUNT)
	for i, m in ipairs(marks) do
		local at = Vector3.new(m[1], land.height(m[1], m[2]) + 0.6, m[2])
		local cf = origin * CFrame.lookAt(at, at + Vector3.new(m[3], 0, m[4]))
		for s = 1, 2 do
			local p, side = chevrons[i][s], s == 1 and -1 or 1
			p.CFrame = cf * CFrame.new(side * 0.8, 0, 0) * CFrame.Angles(0, math.rad(side * 40), 0)
			p.Parent = world
		end
	end
	hideChevrons(#marks + 1)
end

-- Своя база, на которой игрок сейчас стоит
local function myBase()
	local origin = player:GetAttribute("HomeOrigin")
	local bases = origin and workspace:FindFirstChild("HomeBases")
	local base = bases and bases:FindFirstChild("HomeBase_" .. player.UserId)
	local at = base and base:GetAttribute("Origin")
	return at and (at.Position - origin.Position).Magnitude < 1 and base or nil
end

local TARGETS = { desk = "DeskAt", sawmill = "SawmillAt", quarry = "QuarryAt" }

local function update()
	local data = ProfileClient.profile
	local step = data and HomeQuest.step(data, myRace())
	local root = player.Character and player.Character.PrimaryPart
	local busy = player:GetAttribute("MatchSide") ~= nil or player:GetAttribute("InTrials") ~= nil or workspace:GetAttribute("MatchRoom") == true
	local home = player:GetAttribute("InHomeBase") == true
	local g = not busy and not home and goblin() or nil
	local feet = g and g:FindFirstChild("Counter")
	bang.Adornee = feet
	bang.Parent = feet and step and gui or nil

	local target, local_ = nil, nil -- куда показывать: точка мира и точка в рамке локации
	card.Visible = false
	if data and root and home and step and step ~= "talk" then
		local base, info = myBase(), HomeQuest.Steps[step]
		local_ = base and base:GetAttribute(TARGETS[info.target])
		target = local_ and base:GetAttribute("Origin") * local_
		if base then
			card.Visible = true
			cardTitle.Text = string.format("Задание %d из %d · %s", info.n, HomeQuest.COUNT, info.title)
			cardText.Text = info.text
		end
	elseif feet and root and step and (wantGoblin or (not HomeQuest.isOpen(data) and player:GetAttribute("TutorialDone") == true)) then
		target = feet.Position + Vector3.new(0, 14, 0)
	end
	if home then
		wantGoblin = false
	end
	if window.Visible and shown == deskPage and not home then
		close()
	end
	pointer.Visible = target ~= nil
	local away = target and (Vector3.new(target.X, root.Position.Y, target.Z) - root.Position).Magnitude or 0
	if target and away > 9 then
		spot.CFrame = CFrame.new(target + Vector3.new(0, local_ and 5 or 0, 0))
		spotText.Text = string.format("Сюда · %d\n▼", math.floor(away + 0.5))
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
	return root, local_, away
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
			laid = { to = local_, at = at }
			layChevrons(HomeWorlds.get(player:GetAttribute("HomeRace")), origin, { at.X, at.Z }, { local_.X, local_.Z })
		end
	elseif laid then
		laid = nil
		hideChevrons(1)
	end
end)

ProfileClient.onChanged(function()
	if shown and window.Visible then
		fill(shown())
	end
end)
