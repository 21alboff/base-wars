-- LocalScript "LaneDefenseUI" -> StarterPlayerScripts.Client
-- Защита линий: прячет кнопки пушек и башен чужой стороны и показывает, что герой сидит за пушкой.
-- Сами пушка и укрепление работают на сервере (Server.LaneDefense).

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

-- Кнопки чужой стороны не видны: у каждой кнопки атрибут Side.
-- Прячем дальностью срабатывания, а не Enabled: Enabled ведёт сервер (перезарядка укрепления),
-- и прятать нужно в обе стороны — башня могла подгрузиться раньше, чем стала известна сторона
-- игрока, или игрок сыграл прошлый матч за другую сторону.
local baseDistance = setmetatable({}, { __mode = "k" })

-- За пушкой сидит герой: сервер пишет всем «Занято», а «Спуститься» видит только сам стрелок
-- (кнопка у обоих напарников одна и та же, GunnerId — UserId того, кто сидит)
local watched = setmetatable({}, { __mode = "k" })
local function watchGunner(prompt)
	if watched[prompt] then
		return
	end
	watched[prompt] = true
	local function name()
		if prompt:GetAttribute("GunnerId") == player.UserId then
			prompt.ActionText = "Спуститься"
		end
	end
	prompt:GetAttributeChangedSignal("GunnerId"):Connect(name)
	prompt:GetPropertyChangedSignal("ActionText"):Connect(name)
	name()
end

local sideWatched = setmetatable({}, { __mode = "k" })
local function apply(prompt)
	if not prompt:IsA("ProximityPrompt") then
		return
	end
	if prompt.Name ~= "Cannon" and prompt.Name ~= "Fortify" and prompt.Name ~= "GoblinShop" then
		return
	end
	-- сторона кнопки могла приехать позже неё самой: до тех пор кнопка спрятана
	if not sideWatched[prompt] then
		sideWatched[prompt] = true
		prompt:GetAttributeChangedSignal("Side"):Connect(function()
			apply(prompt)
		end)
	end
	if prompt.Name == "Cannon" then
		watchGunner(prompt)
	end
	if not baseDistance[prompt] then
		baseDistance[prompt] = prompt.MaxActivationDistance
	end
	local side = player:GetAttribute("MatchSide")
	local mine = side ~= nil and prompt:GetAttribute("Side") == side
	prompt.MaxActivationDistance = mine and baseDistance[prompt] or 0
end

local function scan()
	-- пушки и башни на арене, гоблины-лавочники у алтарей: кнопка «Лавка» чужого гоблина тоже прячется
	for _, d in ipairs(workspace:GetDescendants()) do
		if d:IsA("ProximityPrompt") then
			apply(d)
		end
	end
end

workspace.DescendantAdded:Connect(function(d)
	if d:IsA("ProximityPrompt") then
		task.defer(apply, d)
	end
end)
player:GetAttributeChangedSignal("MatchSide"):Connect(scan)
scan()

-- Надпись, пока герой за пушкой
local gui = Instance.new("ScreenGui")
gui.Name = "LaneDefenseUI"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")
local label = Instance.new("TextLabel")
label.Name = "CannonLabel"
label.Size = UDim2.fromOffset(360, 30)
label.Position = UDim2.new(0.5, -180, 0, 128)
label.BackgroundColor3 = Color3.fromRGB(30, 28, 36)
label.BackgroundTransparency = 0.2
label.Font = Enum.Font.GothamBold
label.TextSize = 15
label.TextColor3 = Color3.fromRGB(255, 220, 140)
label.Visible = false
label.Parent = gui
local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 6)
corner.Parent = label

-- Встать из-за пушки: кнопка на экране (для телефона), E у пушки или прыжок
local leaveRemote = nil
task.spawn(function()
	leaveRemote = ReplicatedStorage:WaitForChild("BattleRemotes"):WaitForChild("LeaveCannon") -- без срока: иначе кнопка молчит всю игру
end)
local function leave()
	if player:GetAttribute("Gunner") ~= nil and leaveRemote then
		leaveRemote:FireServer()
	end
end
local standButton = Instance.new("TextButton")
standButton.Name = "Stand"
standButton.Size = UDim2.fromOffset(120, 34)
standButton.Position = UDim2.new(0.5, -60, 0, 164)
standButton.BackgroundColor3 = Color3.fromRGB(90, 60, 50)
standButton.TextColor3 = Color3.new(1, 1, 1)
standButton.Font = Enum.Font.GothamBold
standButton.TextSize = 15
standButton.Text = "Встать"
standButton.Visible = false
standButton.Parent = gui
local standCorner = Instance.new("UICorner")
standCorner.CornerRadius = UDim.new(0, 6)
standCorner.Parent = standButton
standButton.MouseButton1Click:Connect(leave)
UserInputService.JumpRequest:Connect(leave)

-- Маленький экран телефона: надпись и «Встать» в отдельной панели слева, под армией и кнопкой графики.
-- Там их не закрывают ни выбор бойца по центру, ни умения справа, а «Встать» — 140×48 под палец.
local UiFit = require(script.Parent:WaitForChild("UiFit"))
local function isTouch()
	return UiFit.isTouch() -- одно решение «телефон или компьютер» на все окна
end
UiFit.onResize(gui, function()
	if UiFit.compact(gui) then
		label.Size = UDim2.fromOffset(240, 44)
		local top = UiFit.phoneTop(gui)
		local scores = top.scores -- под очками армий
		local y = math.max(132, scores.y + scores.h + 4)
		label.Position = UDim2.fromOffset(8, y)
		label.TextSize = 13
		label.TextWrapped = true
		standButton.Size = UDim2.fromOffset(140, 48)
		standButton.Position = UDim2.fromOffset(8, y + 48)
		if top.low then
			standButton.Position = UDim2.fromOffset(scores.x, y + 47) -- самый низкий экран: правее джойстика
		elseif y + 96 > UiFit.area(gui).Y - 4 then
			standButton.Position = UDim2.fromOffset(scores.x + scores.w + 8, scores.y + 6) -- низкий экран: справа от очков
		end
	else
		label.Size = UDim2.fromOffset(360, 30)
		label.Position = UDim2.new(0.5, -180, 0, 128)
		label.TextSize = 15
		label.TextWrapped = false
		local touch = isTouch() -- планшет: под палец
		standButton.Size = UDim2.fromOffset(touch and 140 or 120, touch and 44 or 34)
		standButton.Position = UDim2.new(0.5, touch and -70 or -60, 0, 162)
	end
end)

local LANES = { "верхней", "центральной", "нижней" }
local function refresh()
	local lane = player:GetAttribute("Gunner")
	label.Visible = lane ~= nil and not player:GetAttribute("VoteStrip") -- полоска «Ждём напарника» стоит на её месте
	standButton.Visible = lane ~= nil
	if lane then
		label.Text = string.format("За пушкой %s линии · попаданий %d · %s", LANES[Config.lanePlace(lane, player:GetAttribute("MatchSide"))] or "",
			player:GetAttribute("CannonHits") or 0, isTouch() and "«Встать» или прыжок" or "E или прыжок — встать")
	end
end
player:GetAttributeChangedSignal("Gunner"):Connect(refresh)
UiFit.InputModeChanged:Connect(refresh) -- подсказка «Встать» / «E» за последним способом ввода
player:GetAttributeChangedSignal("CannonHits"):Connect(refresh)
player:GetAttributeChangedSignal("VoteStrip"):Connect(refresh)
refresh()
