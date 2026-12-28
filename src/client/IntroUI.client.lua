-- LocalScript "IntroUI" -> StarterPlayerScripts.Client
-- Три слайда во весь экран при самом первом входе: матчи, своя база, Арена (тексты и картинки — Shared.Intro).
-- Каждый слайд игрок листает сам, пропуска нет. Сервер помнит, что слайды показаны (TutorialServer, атрибут IntroSeen:
-- nil — профиль ещё грузится, false — не видел, true — видел). После последнего слайда ставит у себя метку
-- IntroFinished: по ней TutorialUI показывает новичку стрелку к порталу «Учебный матч».

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Intro = require(Shared:WaitForChild("Intro"))
local UiFit = require(script.Parent:WaitForChild("UiFit"))
local TutorialEvent = ReplicatedStorage:WaitForChild("TutorialRemotes"):WaitForChild("Tutorial")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local WHITE, BLACK = Color3.new(1, 1, 1), Color3.new(0, 0, 0)
local YELLOW = Color3.fromRGB(255, 214, 40)
local GREEN = Color3.fromRGB(40, 190, 70)
local GREY = Color3.fromRGB(70, 76, 96)

local function make(className, props, parent)
	local inst = Instance.new(className)
	for k, v in pairs(props) do
		inst[k] = v
	end
	inst.Parent = parent
	return inst
end

-- Толстые белые буквы с чёрной обводкой, как на баннерах игр Roblox
local function words(parent, name, size, stroke)
	local t = make("TextLabel", {
		Name = name,
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBlack,
		TextColor3 = WHITE,
		TextScaled = true,
		TextWrapped = true,
		Text = "",
	}, parent)
	make("UITextSizeConstraint", { MaxTextSize = size, MinTextSize = 11 }, t)
	make("UIStroke", { Color = BLACK, Thickness = stroke, LineJoinMode = Enum.LineJoinMode.Round }, t)
	return t
end

-- Картинка и затемнение идут под вырез экрана, буквы и кнопки остаются в безопасной части
local back = make("ScreenGui", { Name = "IntroBack", ResetOnSpawn = false, DisplayOrder = 60, Enabled = false,
	IgnoreGuiInset = true }, playerGui)
back.ScreenInsets = Enum.ScreenInsets.None -- после IgnoreGuiInset: тот меняет и это свойство, а порядок в make случайный
local front = make("ScreenGui", { Name = "IntroUI", ResetOnSpawn = false, DisplayOrder = 61, Enabled = false,
	IgnoreGuiInset = true, ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets }, playerGui)
require(script.Parent:WaitForChild("CoreCorner")).follow(front) -- список игроков Roblox не лежит поверх

local cover = make("TextButton", { -- кнопка, а не рамка: касания не проходят к игре под слайдом
	Name = "Cover", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(16, 18, 30), BorderSizePixel = 0,
	AutoButtonColor = false, Text = "", Modal = true,
}, back)
local pictures = {}
for i, slide in ipairs(Intro.Slides) do
	pictures[i] = make("ImageLabel", {
		Name = "Picture" .. i, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Image = slide.image, Visible = i == 1, ZIndex = 2,
	}, cover)
end
local function shade(name, top)
	local f = make("Frame", { Name = name, Size = UDim2.fromScale(1, 0.4), AnchorPoint = Vector2.new(0, top and 0 or 1),
		Position = UDim2.fromScale(0, top and 0 or 1), BackgroundColor3 = BLACK, BorderSizePixel = 0, ZIndex = 3 }, cover)
	make("UIGradient", { Rotation = 90, Transparency = NumberSequence.new(top and 0.45 or 1, top and 1 or 0.15) }, f)
end
shade("ShadeTop", true)
shade("ShadeBottom", false)

local title = words(front, "Title", 64, 4)
title.TextColor3 = YELLOW
local steps = {}
for k = 1, 3 do
	local box = make("Frame", { Name = "Step" .. k, BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 1) }, front)
	local dot = make("Frame", { Name = "Dot", BackgroundColor3 = YELLOW, BorderSizePixel = 0 }, box)
	make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, dot)
	make("UIStroke", { Color = BLACK, Thickness = 3 }, dot)
	make("TextLabel", { Name = "Number", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Font = Enum.Font.GothamBlack,
		TextSize = 20, TextColor3 = BLACK, Text = tostring(k) }, dot)
	local t = words(box, "Text", 26, 3)
	t.TextXAlignment = Enum.TextXAlignment.Left
	steps[k] = { box = box, dot = dot, text = t }
end

local function button(name, color)
	local b = make("TextButton", { Name = name, BackgroundColor3 = color, Font = Enum.Font.GothamBlack, TextSize = 24,
		TextColor3 = WHITE, Text = "", BorderSizePixel = 0 }, front)
	make("UICorner", { CornerRadius = UDim.new(0, 12) }, b)
	make("UIStroke", { Color = BLACK, Thickness = 3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b)
	return b
end
local nextButton, backButton = button("Next", GREEN), button("Back", GREY)
backButton.Text = "Назад"
backButton.TextSize = 18
local marks = {}
for i = 1, #Intro.Slides do
	marks[i] = make("Frame", { Name = "Mark" .. i, BackgroundColor3 = WHITE, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5) }, front)
	make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, marks[i])
	make("UIStroke", { Color = BLACK, Thickness = 2 }, marks[i])
end

local index = 1
local function show(i)
	index = i
	local slide = Intro.Slides[i]
	title.Text = slide.title
	for k, s in ipairs(steps) do
		s.text.Text = slide.steps[k]
	end
	for k, p in ipairs(pictures) do
		p.Visible = k == i
	end
	for k, m in ipairs(marks) do
		m.BackgroundColor3 = k == i and YELLOW or WHITE
		m.Size = UDim2.fromOffset(k == i and 18 or 12, k == i and 18 or 12)
	end
	nextButton.Text = Intro.button(i)
	backButton.Visible = i > 1
end

-- Картинка всегда во всю ширину: на вытянутом телефоне срезаются верх и низ, на планшете остаются тёмные поля
local function layout()
	local a, b = UiFit.area(front), UiFit.area(back)
	for _, p in ipairs(pictures) do
		p.Size = UDim2.fromOffset(b.X, math.ceil(b.X / Intro.ASPECT))
	end
	local small = a.Y < 480
	-- слева сверху меню Roblox: на узком экране заголовок правее него, на широком по центру
	local left = 230
	title.Position = UDim2.fromOffset(left, small and 6 or 14)
	title.Size = UDim2.new(1, -left - (a.X < 1000 and 16 or left), 0, small and 46 or 76)
	local buttonH = small and 50 or 60
	local w = math.min(330, math.floor((a.X - 32) / 3) - 6)
	local dot, h = small and 30 or 40, small and 44 or 60
	for k, s in ipairs(steps) do
		s.box.Size = UDim2.fromOffset(w, h)
		s.box.Position = UDim2.new((2 * k - 1) / 6, 0, 1, -buttonH - (small and 20 or 34))
		s.dot.Size = UDim2.fromOffset(dot, dot)
		s.dot.Position = UDim2.fromOffset(4, (h - dot) / 2)
		s.text.Position = UDim2.fromOffset(dot + 14, 0)
		s.text.Size = UDim2.fromOffset(w - dot - 18, h)
	end
	nextButton.Size = UDim2.fromOffset(small and 170 or 220, buttonH)
	nextButton.Position = UDim2.new(1, (small and -170 or -220) - 16, 1, -buttonH - 10)
	backButton.Size = UDim2.fromOffset(small and 110 or 130, buttonH)
	backButton.Position = UDim2.new(0, 16, 1, -buttonH - 10)
	for i, m in ipairs(marks) do
		m.Position = UDim2.new(0.5, (i - (#marks + 1) / 2) * 30, 1, -buttonH / 2 - 10)
	end
end
UiFit.onResize(front, layout)
show(1)

local opened, finished = false, false
nextButton.MouseButton1Click:Connect(function()
	if index < #Intro.Slides then
		show(index + 1)
	elseif not finished then
		finished = true
		back.Enabled, front.Enabled = false, false
		TutorialEvent:FireServer("intro")
		player:SetAttribute("IntroFinished", true)
	end
end)
backButton.MouseButton1Click:Connect(function()
	if index > 1 then
		show(index - 1)
	end
end)

-- Слайды только в лобби и только тому, кто их ещё не видел. Начался матч (например, группу запустил друг) или игрок
-- ушёл в свой замок — прячем, чтобы не закрывали бой, а в лобби показываем снова с того же слайда.
local PLACES = { "MatchSide", "InHomeBase", "InTrials" }
local function away()
	for _, name in ipairs(PLACES) do
		if player:GetAttribute(name) ~= nil then
			return true
		end
	end
	return workspace:GetAttribute("MatchRoom") == true
end

local loaded = false
local function check()
	if finished or (not opened and player:GetAttribute("IntroSeen") ~= false) then
		return
	end
	if not opened then
		if away() then
			return
		end
		opened = true
		task.spawn(function()
			pcall(ContentProvider.PreloadAsync, ContentProvider, pictures)
			loaded = true
		end)
		local from = os.clock()
		while not loaded and os.clock() - from < Intro.WAIT do
			task.wait(0.1)
		end
		loaded = true
	end
	if not loaded then
		return -- картинки ещё грузятся: покажет тот вызов, который их ждёт
	end
	local visible = not away()
	if visible then
		layout()
	end
	back.Enabled, front.Enabled = visible, visible
end
player:GetAttributeChangedSignal("IntroSeen"):Connect(check)
for _, name in ipairs(PLACES) do
	player:GetAttributeChangedSignal(name):Connect(check)
end
check()
