-- LocalScript "UiSkin" -> StarterPlayerScripts.Client
-- Применяет общую тему (модуль Theme) ко всем окнам игры: тем, что уже есть, и тем, что появятся позже.
-- Оформление ставится на следующем шаге после создания элемента (task.defer), когда скрипт-создатель
-- уже задал ему цвет и текст. Раскладку тема не трогает.
-- Кнопки героя на сенсорном экране («Удар», «Зелье», «В казну») рисует сам Roblox: им тема даёт круглую
-- заливку с золотым ободком вместо серого кружка.

local Players = game:GetService("Players")
local ContextActionService = game:GetService("ContextActionService")

local Theme = require(script.Parent:WaitForChild("Theme"))
local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- Слои, которые тема не трогает: летящие монеты и вспышки (GameFX) и стандартные окна Roblox
local SKIP = {
	GameFX = true,
	BubbleChat = true,
	Chat = true,
	Freecam = true,
	TouchGui = true, -- джойстик и прыжок Roblox
}

local pending = {}
local scheduled = false
local function flush()
	scheduled = false
	local list = pending
	pending = {}
	for _, g in ipairs(list) do
		if g.Parent then
			local ok, err = pcall(Theme.skin, g)
			if not ok then
				warn("UiSkin:", err)
			end
		end
	end
end
local function queue(g)
	if g:IsA("GuiObject") then
		table.insert(pending, g)
		if not scheduled then
			scheduled = true
			task.defer(flush)
		end
	end
end

------------------------------------------------------------------
-- Кнопки действий героя (ContextActionService)
------------------------------------------------------------------
local ACTIONS = {
	HeroAttack = Theme.Colors.Neutral,
	HeroPotion = Theme.Colors.Danger,
	HeroDeposit = Theme.Colors.Gold,
}
local styled = setmetatable({}, { __mode = "k" })
local function styleActionButtons()
	for name, color in pairs(ACTIONS) do
		local ok, button = pcall(ContextActionService.GetButton, ContextActionService, name)
		if ok and button and not styled[button] then
			styled[button] = true
			button:SetAttribute("ThemeRole", "action")
			-- серый кружок Roblox прячем (при нажатии Roblox меняет картинку, но не её прозрачность)
			button.ImageTransparency = 1
			button.BackgroundTransparency = 0.12
			button.BackgroundColor3 = color
			local c = Instance.new("UICorner")
			c.CornerRadius = UDim.new(1, 0)
			c.Parent = button
			local g = Instance.new("UIGradient")
			g.Rotation = 90
			g.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.new(0.72, 0.72, 0.72))
			g.Parent = button
			local s = Instance.new("UIStroke")
			s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			s.Color = Theme.Colors.Gilt -- печать в золотом ободке (стиль «Гербы рас»)
			s.Thickness = 3
			s.Transparency = 0.1
			s.Parent = button
			-- нажатие: ободок ярче, пока палец на кнопке
			button.InputBegan:Connect(function(input)
				if input.UserInputType == Enum.UserInputType.Touch then
					s.Color = Color3.new(1, 1, 1)
				end
			end)
			button.InputEnded:Connect(function(input)
				if input.UserInputType == Enum.UserInputType.Touch then
					s.Color = Theme.Colors.Gilt
				end
			end)
			local title = button:FindFirstChild("ActionTitle")
			if title and title:IsA("TextLabel") then
				if Theme.Fonts.Bold then
					title.FontFace = Theme.Fonts.Bold
				end
				title.TextColor3 = Color3.new(1, 1, 1)
				title.TextStrokeColor3 = Theme.Colors.Outline
				title.TextStrokeTransparency = 0.4
			end
		end
	end
end

------------------------------------------------------------------
local function watch(screen)
	if not screen:IsA("ScreenGui") or SKIP[screen.Name] or screen:GetAttribute("NoTheme") then
		return
	end
	if screen.Name == "ContextActionGui" then
		local function later()
			task.defer(styleActionButtons)
		end
		later()
		screen.DescendantAdded:Connect(later)
		return
	end
	for _, g in ipairs(screen:GetDescendants()) do
		queue(g)
	end
	screen.DescendantAdded:Connect(queue)
end

for _, screen in ipairs(playerGui:GetChildren()) do
	watch(screen)
end
playerGui.ChildAdded:Connect(watch)
