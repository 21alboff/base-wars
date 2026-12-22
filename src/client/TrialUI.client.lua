-- LocalScript "TrialUI" -> StarterPlayerScripts.Client
-- Интерфейс Коридора испытаний: оружие и полоска прокачки, печати, таймер до ярости с подсказкой, итог боя, кнопка выхода.
-- Всё считает сервер (Server.Trials), сюда приходит только состояние (TrialRemotes.State).

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local TrialBosses = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("TrialBosses"))
local UiFit = require(script.Parent:WaitForChild("UiFit"))

local remotes = ReplicatedStorage:WaitForChild("TrialRemotes")
local StateEvent = remotes:WaitForChild("State")
local RequestEvent = remotes:WaitForChild("Request")

local player = Players.LocalPlayer

local function make(className, props, parent)
	local o = Instance.new(className)
	for k, v in pairs(props) do
		o[k] = v
	end
	o.Parent = parent
	return o
end

local function corner(o, r)
	make("UICorner", { CornerRadius = UDim.new(0, r or 10) }, o)
end

local gui = make("ScreenGui", {
	Name = "TrialUI",
	ResetOnSpawn = false,
	IgnoreGuiInset = false,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	Enabled = false,
}, player:WaitForChild("PlayerGui"))

------------------------------------------------------------------
-- Панель оружия (слева сверху)
------------------------------------------------------------------
-- «Выйти» под палец (44), а низ панели выше зоны джойстика телефона
local PANEL_H = 104
local panel = make("Frame", {
	Name = "Stick",
	AnchorPoint = Vector2.new(0, 0),
	Position = UDim2.new(0, 12, 0, 6),
	Size = UDim2.new(0, 290, 0, PANEL_H),
	BackgroundColor3 = Color3.fromRGB(30, 24, 20),
	BackgroundTransparency = 0.25,
}, gui)
corner(panel)
make("UIStroke", { Color = Color3.fromRGB(235, 190, 90), Thickness = 2, Transparency = 0.3 }, panel)

local title = make("TextLabel", {
	BackgroundTransparency = 1,
	Position = UDim2.new(0, 10, 0, 4),
	Size = UDim2.new(1, -20, 0, 22),
	Font = Enum.Font.GothamBold,
	TextSize = 17,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextColor3 = Color3.fromRGB(255, 225, 150),
	TextTruncate = Enum.TextTruncate.AtEnd,
	Text = "Дубовая палка",
}, panel)

local sub = make("TextLabel", {
	BackgroundTransparency = 1,
	Position = UDim2.new(0, 10, 0, 26),
	Size = UDim2.new(1, -20, 0, 17),
	Font = Enum.Font.Gotham,
	TextSize = 14,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextColor3 = Color3.fromRGB(230, 220, 200),
	TextTruncate = Enum.TextTruncate.AtEnd,
	Text = "",
}, panel)

local barBack = make("Frame", {
	Position = UDim2.new(0, 10, 0, 45),
	Size = UDim2.new(1, -20, 0, 8),
	BackgroundColor3 = Color3.fromRGB(70, 60, 50),
}, panel)
corner(barBack, 5)
local barFill = make("Frame", {
	Size = UDim2.fromScale(0, 1),
	BackgroundColor3 = Color3.fromRGB(255, 200, 90),
}, barBack)
corner(barFill, 5)

local exitButton = make("TextButton", {
	Name = "Exit",
	Position = UDim2.new(0, 10, 0, 56),
	Size = UDim2.new(1, -20, 0, 44),
	BackgroundColor3 = Color3.fromRGB(90, 60, 50),
	Font = Enum.Font.GothamBold,
	TextSize = 14,
	TextColor3 = Color3.fromRGB(255, 240, 220),
	Text = "Выйти из Коридора",
	AutoButtonColor = true,
}, panel)
corner(exitButton, 6)
exitButton.Activated:Connect(function()
	RequestEvent:FireServer("leave")
end)

------------------------------------------------------------------
-- Таймер боя (сверху по центру) и подсказка
------------------------------------------------------------------
local timerFrame = make("Frame", {
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 10),
	Size = UDim2.new(0, 260, 0, 70),
	BackgroundColor3 = Color3.fromRGB(30, 24, 20),
	BackgroundTransparency = 0.25,
	Visible = false,
}, gui)
corner(timerFrame)
local timerText = make("TextLabel", {
	BackgroundTransparency = 1,
	Size = UDim2.new(1, 0, 0, 44),
	Font = Enum.Font.GothamBlack,
	TextSize = 40,
	TextColor3 = Color3.fromRGB(255, 255, 255),
	Text = "0:45",
}, timerFrame)
local levelText = make("TextLabel", {
	BackgroundTransparency = 1,
	Position = UDim2.new(0, 0, 0, 44),
	Size = UDim2.new(1, 0, 0, 22),
	Font = Enum.Font.GothamBold,
	TextSize = 16,
	TextColor3 = Color3.fromRGB(255, 225, 150),
	Text = "",
}, timerFrame)

local tipText = make("TextLabel", {
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -24), -- внизу, под героем: вверху стоит босс, и подсказка ложилась прямо на него
	TextYAlignment = Enum.TextYAlignment.Bottom,
	Size = UDim2.new(0.6, 0, 0, 50),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBold,
	TextSize = 18,
	TextWrapped = true,
	TextColor3 = Color3.fromRGB(255, 255, 255),
	TextStrokeTransparency = 0.3,
	Text = "",
	Visible = false,
}, gui)

------------------------------------------------------------------
-- Итог боя (по центру экрана)
------------------------------------------------------------------
local resultFrame = make("Frame", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.38),
	Size = UDim2.new(0, 420, 0, 150),
	BackgroundColor3 = Color3.fromRGB(30, 24, 20),
	BackgroundTransparency = 0.15,
	Visible = false,
}, gui)
corner(resultFrame, 14)
local resultStroke = make("UIStroke", { Thickness = 3 }, resultFrame)
make("UISizeConstraint", { MaxSize = Vector2.new(420, 220) }, resultFrame)
local resultText = make("TextLabel", {
	BackgroundTransparency = 1,
	Position = UDim2.new(0, 12, 0, 8),
	Size = UDim2.new(1, -24, 1, -16),
	Font = Enum.Font.GothamBold,
	TextSize = 20,
	TextWrapped = true,
	TextColor3 = Color3.fromRGB(255, 245, 225),
	Text = "",
}, resultFrame)

-- На узком экране телефона окна поуже, а панель оружия в бою не заходит под таймер
local fighting = false
local function fitToScreen()
	local camera = workspace.CurrentCamera
	local w = camera and camera.ViewportSize.X or 1000
	local low = TrialBosses.phoneTop(camera and camera.ViewportSize, GuiService:GetGuiInset().Y)
	if low then -- телефон боком: время и название зала в одну строку
		timerFrame.Position = UDim2.new(0.5, 0, 0, low.timer)
		timerFrame.Size = UDim2.new(0, low.width, 0, 28)
		timerText.Size, timerText.TextSize = UDim2.new(0, 70, 1, 0), 22
		levelText.Position, levelText.Size, levelText.TextSize = UDim2.new(0, 70, 0, 0), UDim2.new(1, -80, 1, 0), 14
	else
		timerFrame.Position = UDim2.new(0.5, 0, 0, 10)
		timerFrame.Size = UDim2.new(0, 260, 0, 70)
		timerText.Size, timerText.TextSize = UDim2.new(1, 0, 0, 44), 40
		levelText.Position, levelText.Size, levelText.TextSize = UDim2.new(0, 0, 0, 44), UDim2.new(1, 0, 0, 22), 16
	end
	tipText.TextSize = low and 15 or 18
	resultFrame.Size = UDim2.new(0, math.min(420, w - 40), 0, 150)
	tipText.Size = UDim2.new(0, low and math.min(600, w * 0.5) or math.min(600, w - 40), 0, 60) -- по бокам джойстик и прыжок
	-- по ширине окна, а не экрана: на телефоне с вырезом окно уже, и панель заходила бы под полосу босса
	panel.Size = UDim2.new(0, fighting and math.clamp(UiFit.area(gui).X / 2 - (low and low.width / 2 or 130) - 24, 150, 290) or 290, 0, PANEL_H)
end
if workspace.CurrentCamera then
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fitToScreen)
end
UiFit.onResize(gui, fitToScreen)

------------------------------------------------------------------
-- Состояние
------------------------------------------------------------------
local run = nil -- { level, name, endsAt, tip, limit, intro }
local inside = false
-- Пока камера ведёт выход босса (атрибут BossIntro ставит TrialBoss), окна Коридора спрятаны
local function applyShown()
	gui.Enabled = inside and not player:GetAttribute("BossIntro")
end
player:GetAttributeChangedSignal("BossIntro"):Connect(applyShown)
local resultToken = nil
local tipToken = nil

local function showResult(res)
	resultText.Text = res.text or ""
	resultStroke.Color = res.win and Color3.fromRGB(120, 220, 120) or Color3.fromRGB(230, 110, 90)
	resultFrame.Visible = true
	local token = {}
	resultToken = token
	task.delay(res.win and 6 or 4, function()
		if resultToken == token then
			resultFrame.Visible = false
		end
	end)
end

local function showTip(text)
	tipText.Text = text or ""
	tipText.Visible = text ~= nil
	tipText.TextTransparency = 0
	local token = {}
	tipToken = token
	task.delay(7, function()
		if tipToken == token then
			TweenService:Create(tipText, TweenInfo.new(0.6), { TextTransparency = 1 }):Play()
		end
	end)
end

StateEvent.OnClientEvent:Connect(function(state)
	if typeof(state) ~= "table" then
		return
	end
	inside = state.inside == true
	applyShown()
	title.Text = string.format("%s · ур. %d", state.weaponName or "", state.weapon or 1)
	local left = state.stoneLeft or 0
	sub.Text = string.format("Урон %d · Печати %d", state.damage or 0, state.seals or 0)
		.. (left > 0 and string.format(" · Камень %d мин", math.ceil(left / 60)) or state.tired and " · Манекен устал" or "")
	barFill.Size = UDim2.fromScale(state.maxed and 1 or math.clamp(state.progress or 0, 0, 1), 1)
	local wasRun = run
	run = state.run
	timerFrame.Visible = run ~= nil
	fighting = run ~= nil
	fitToScreen()
	if run then
		levelText.Text = run.enraged and "Ярость!" or string.format("Зал %d · %s", run.level, run.name)
		-- подсказка появляется, когда выход босса закончился и начался бой
		if not run.intro and (not wasRun or wasRun.intro or wasRun.level ~= run.level) then
			showTip(run.tip)
		end
	end
	if state.result then
		tipText.Visible = false
		showResult(state.result)
	end
	if state.left then
		resultFrame.Visible = false
		tipText.Visible = false
	end
end)

-- Таймер тикает сам по серверному времени
local acc = 0
RunService.Heartbeat:Connect(function(dt)
	if not run then
		return
	end
	acc += dt
	if acc < 0.1 then
		return
	end
	acc = 0
	if not run.endsAt then
		return
	end
	-- во время выхода босса таймер стоит на полном времени зала
	local left = math.clamp(run.endsAt - workspace:GetServerTimeNow(), 0, run.limit or math.huge)
	timerText.Text = string.format("%d:%02d", math.floor(left / 60), math.floor(left % 60))
	timerText.TextColor3 = left <= 10 and Color3.fromRGB(255, 110, 90) or Color3.fromRGB(255, 255, 255)
end)

RequestEvent:FireServer("state")
