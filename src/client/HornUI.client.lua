-- LocalScript "HornUI" -> StarterPlayerScripts.Client
-- Рог последнего рубежа: способность стороны, у которой пали внешние башни всех трёх линий.
-- Круглая иконка появляется, когда сервер ставит атрибут HornOpen. Нажатие (или V: на R ультимейт) сразу усиливает все три линии,
-- выбирать ничего не нужно. Рядом иконка зелья (компьютер). Условие и откат проверяет сервер (BattleServer), числа — Config.LaneDefense.horn.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local HornEvent = ReplicatedStorage:WaitForChild("BattleRemotes"):WaitForChild("Horn")
local ActionEvent = ReplicatedStorage:WaitForChild("HeroRemotes"):WaitForChild("Action")
local UiFit = require(script.Parent:WaitForChild("UiFit"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local CooldownDial = require(script.Parent:WaitForChild("CooldownDial"))

local H = Config.LaneDefense.horn
local player = Players.LocalPlayer
local READY, WAITING = Color3.fromRGB(255, 200, 90), Color3.fromRGB(90, 90, 110)

local function make(className, props, parent)
	local inst = Instance.new(className)
	for k, v in pairs(props) do
		inst[k] = v
	end
	inst.Parent = parent
	return inst
end

local gui = make("ScreenGui", { Name = "HornUI", ResetOnSpawn = false }, player:WaitForChild("PlayerGui"))
-- Круглая иконка с клавишей в углу и подписью снизу; общая для Рога и зелья
local function roundIcon(name, picture, key, title)
	local b = make("TextButton", {
		Name = name,
		BackgroundColor3 = Color3.fromRGB(30, 30, 38),
		BackgroundTransparency = 0.15,
		Text = "",
		Visible = false,
	}, gui)
	b:SetAttribute("NoTheme", true) -- тема рисует прямоугольные кнопки, круглую иконку оформляем сами
	make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, b)
	local ring = make("UIStroke", { ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Thickness = 2, Color = READY }, b)
	local icon = Theme.picture(b, name .. "Icon", picture, 40)
	icon.AnchorPoint, icon.Position, icon.Size = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.78, 0.78)
	local keyLabel = make("TextLabel", {
		Name = "Key",
		Size = UDim2.fromOffset(20, 20),
		Position = UDim2.fromOffset(-4, -4),
		BackgroundColor3 = Color3.fromRGB(18, 18, 24),
		BackgroundTransparency = 0.1,
		Font = Enum.Font.GothamBold,
		TextSize = 13,
		TextColor3 = Color3.fromRGB(255, 220, 120),
		Text = key,
		ZIndex = 5,
	}, b)
	make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, keyLabel)
	local titleLabel = make("TextLabel", {
		Name = "Title",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 14),
		Position = UDim2.new(0, 0, 1, 2),
		Font = Enum.Font.GothamBold,
		TextSize = 12,
		TextColor3 = Color3.new(1, 1, 1),
		TextStrokeTransparency = 0.2,
		Text = title,
	}, b)
	return b, ring, CooldownDial.new(b, 15), keyLabel, titleLabel
end
local button, stroke, dial, keyText, nameText = roundIcon("Horn", "horn", "V", "Рог")
-- Зелье на компьютере (просьба ilias): рядом с Рогом, только пока оно есть. На сенсорном экране своя кнопка (HeroCombat)
local potion, potionRing, potionDial, _, potionText = roundIcon("Potion", "potion", "H", "Зелье")
potionRing.Color = Color3.fromRGB(230, 80, 90)
potion.Activated:Connect(function()
	ActionEvent:FireServer("potion")
end)

local function open()
	return player:GetAttribute("HornOpen") == true and player:GetAttribute("MatchSide") ~= nil
		and workspace:GetAttribute("MatchOver") ~= true
end
local function blow()
	if open() and (player:GetAttribute("CD_Horn") or 0) <= workspace:GetServerTimeNow() then
		HornEvent:FireServer()
	end
end
-- Рог стоит у способностей первым, зелье за ним; пока Рога нет, его место занимает зелье
local function place()
	local touch = UiFit.isTouch()
	if touch then
		local spot = UiFit.touchLayout(gui).HeroHorn
		button.Position, button.Size = UDim2.new(1, spot.x, 1, spot.y), UDim2.fromOffset(spot.size, spot.size)
	else
		local at, size = UiFit.besideSkills(gui, 1)
		button.Position, button.Size = at, UDim2.fromOffset(size, size)
		at, size = UiFit.besideSkills(gui, open() and 2 or 1)
		potion.Position, potion.Size = at, UDim2.fromOffset(size, size)
	end
	keyText.Visible = not touch
	nameText.Visible = not touch
end
local function showPotion()
	local n = player:GetAttribute("Potions") or 0
	potion.Visible = n > 0 and not UiFit.isTouch()
	potionText.Text = n > 1 and "Зелье ×" .. n or "Зелье"
end
UiFit.onResize(gui, function()
	place()
	showPotion()
end)
player:GetAttributeChangedSignal("Potions"):Connect(showPotion)
for _, attr in ipairs({ "HornOpen", "MatchSide" }) do
	player:GetAttributeChangedSignal(attr):Connect(place)
end
workspace:GetAttributeChangedSignal("MatchOver"):Connect(place)
button.Activated:Connect(function(input)
	if not UiFit.isGestureInput(input) then
		blow()
	end
end)
UserInputService.InputBegan:Connect(function(input, processed)
	if not processed and (input.KeyCode == Enum.KeyCode.V or input.KeyCode == Enum.KeyCode.DPadUp) then
		blow()
	end
end)

RunService.RenderStepped:Connect(function()
	local show, now = open(), workspace:GetServerTimeNow()
	button.Visible = show
	if potion.Visible then
		potionDial.wait(player:GetAttribute("PotionReadyAt") or 0, now, Config.Goblin.potionCooldown or 12)
	end
	if not show then
		return
	end
	local readyAt = player:GetAttribute("CD_Horn") or 0
	local waiting = readyAt > now
	dial.wait(readyAt, now, H.cooldown)
	stroke.Color = waiting and WAITING or READY
	-- готовый Рог дышит рамкой: способность новая и редкая, её легко не заметить
	stroke.Thickness = waiting and 2 or 3 + math.sin(os.clock() * 4)
end)
