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
	LevelUpFX = true,
	IntroUI = true, -- слайды первого входа: свой вид, как у баннеров Roblox
	IntroBack = true,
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
local SIGIL = Theme.STYLE == "sigil"
-- стиль «Знаки»: тёмная печать с ободком цвета действия и рисованной иконкой (если картинка загружена)
local ACTION_ICONS = { HeroAttack = "sword", HeroPotion = "potion", HeroDeposit = "coins" }
local RING = { HeroAttack = Color3.fromRGB(120, 140, 200) } -- у удара нейтральный цвет тёмный: ободок светлее
local styled = setmetatable({}, { __mode = "k" })
local function styleActionButtons()
	-- «Зелье» привязано только после покупки. Про непривязанную кнопку Roblox на каждый вопрос пишет в Output
	-- «could not find the function passed in», поэтому спрашиваем только привязанные.
	local bound = ContextActionService:GetAllBoundActionInfo()
	for name, color in pairs(ACTIONS) do
		local ok, button = false, nil
		if bound[name] then
			ok, button = pcall(ContextActionService.GetButton, ContextActionService, name)
		end
		if ok and button and not styled[button] then
			styled[button] = true
			button:SetAttribute("ThemeRole", "action")
			-- серый кружок Roblox прячем (при нажатии Roblox меняет картинку, но не её прозрачность)
			button.ImageTransparency = 1
			-- тёмный прозрачный круг без ободка, как у способностей (выбор ilias 27.12.2026): вокруг «Удара» и так дуга здоровья
			button.BackgroundTransparency = SIGIL and 0.55 or 0.12
			button.BackgroundColor3 = SIGIL and Color3.fromRGB(11, 15, 18) or color
			local ringColor = SIGIL and (RING[name] or color) or Theme.Colors.Gilt
			local c = Instance.new("UICorner")
			c.CornerRadius = UDim.new(1, 0)
			c.Parent = button
			local g = Instance.new("UIGradient")
			g.Rotation = 90
			g.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.new(0.72, 0.72, 0.72))
			g.Parent = button
			local s = Instance.new("UIStroke")
			s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			s.Color = ringColor -- печать в ободке: золотом у «Гербов рас», цвета действия у «Знаков»
			s.Thickness = SIGIL and 2 or 3
			s.Transparency = SIGIL and 1 or 0.1
			s.Parent = button
			-- рисованная иконка действия (стиль «Знаки»): над надписью, надпись остаётся снизу
			local iconImage = SIGIL and Theme.icon(ACTION_ICONS[name])
			if iconImage then
				local ic = Instance.new("ImageLabel")
				ic.Name = "ThemeActionIcon"
				ic:SetAttribute("ThemeRole", "deco")
				ic.BackgroundTransparency = 1
				ic.Image = iconImage
				ic.ScaleType = Enum.ScaleType.Fit
				ic.AnchorPoint = Vector2.new(0.5, 0.5)
				-- надпись под иконкой только у «В казну» и числа зелий, у «Удара» её нет
				ic.Position = UDim2.fromScale(0.5, name == "HeroAttack" and 0.5 or 0.42)
				ic.Size = UDim2.fromScale(0.66, 0.66)
				-- кнопки боя Roblox рисует в общем порядке слоёв (ZIndexBehavior.Global): иконка с номером ниже кнопки
				-- пряталась под её плашкой (снимок ilias: «Удар» без меча). Кнопка, выше иконка, ещё выше надпись.
				ic.ZIndex = button.ZIndex + 1
				local caption = button:FindFirstChild("ActionTitle")
				if caption and caption:IsA("GuiObject") then
					caption.ZIndex = button.ZIndex + 2
					if caption:IsA("TextLabel") then -- мелко внизу под иконкой, а не посередине поверх неё
						caption.AnchorPoint = Vector2.zero
						caption.Position, caption.Size = UDim2.fromScale(-0.1, 0.64), UDim2.fromScale(1.2, 0.3)
						caption.TextWrapped, caption.TextScaled = false, false
						local function fitCaption() -- кнопка 48: надпись мельче
							caption.TextSize = button.Size.X.Offset > 0 and button.Size.X.Offset < 52 and 11 or 12
						end
						button:GetPropertyChangedSignal("Size"):Connect(fitCaption)
						fitCaption()
						caption.TextXAlignment, caption.TextYAlignment = Enum.TextXAlignment.Center, Enum.TextYAlignment.Center
					end
				end
				ic.Parent = button
			end
			-- нарисованное золотое кольцо печати (если картинка загружена), иначе ободок кодом
			local ring
			local sealImage = not SIGIL and Theme.asset("seal")
			if sealImage then
				ring = Instance.new("ImageLabel")
				ring.Name = "ThemeSeal"
				ring:SetAttribute("ThemeRole", "deco")
				ring.BackgroundTransparency = 1
				ring.Image = sealImage
				ring.AnchorPoint = Vector2.new(0.5, 0.5)
				ring.Position = UDim2.fromScale(0.5, 0.5)
				ring.Size = UDim2.fromScale(1.22, 1.22)
				ring.ZIndex = button.ZIndex
				ring.Parent = button
				s.Enabled = false
			end
			-- нажатие: ободок ярче, пока палец на кнопке
			button.InputBegan:Connect(function(input)
				if input.UserInputType == Enum.UserInputType.Touch then
					s.Color, s.Transparency = Color3.new(1, 1, 1), 0.2
					if ring then
						ring.ImageColor3 = Color3.fromRGB(255, 240, 200)
					end
				end
			end)
			button.InputEnded:Connect(function(input)
				if input.UserInputType == Enum.UserInputType.Touch then
					s.Color, s.Transparency = ringColor, SIGIL and 1 or 0.1
					if ring then
						ring.ImageColor3 = Color3.new(1, 1, 1)
					end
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
