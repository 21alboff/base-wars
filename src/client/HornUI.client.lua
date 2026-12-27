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
local READY = Color3.fromRGB(255, 200, 90)

local function make(className, props, parent)
	local inst = Instance.new(className)
	for k, v in pairs(props) do
		inst[k] = v
	end
	inst.Parent = parent
	return inst
end

local gui = make("ScreenGui", { Name = "HornUI", ResetOnSpawn = false }, player:WaitForChild("PlayerGui"))
-- Круглая иконка с белой меткой клавиши внизу; общая для Рога и зелья
local function roundIcon(name, picture, key)
	local b = make("TextButton", {
		Name = name,
		BackgroundColor3 = Color3.new(1, 1, 1), -- на панели героя круг чуть светлее подложки, на телефоне тёмный (place)
		BackgroundTransparency = 0.91,
		Text = "",
		Visible = false,
	}, gui)
	b:SetAttribute("NoTheme", true) -- тема рисует прямоугольные кнопки, круглую иконку оформляем сами
	make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, b)
	local ring = make("UIStroke", { ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Thickness = 1.5, Color = READY, Transparency = 1 }, b)
	local icon = Theme.picture(b, name .. "Icon", picture, 40)
	icon.AnchorPoint, icon.Position, icon.Size = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.78, 0.78)
	local keyLabel = make("TextLabel", {
		Name = "Key",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(20, 16),
		Position = UDim2.fromScale(0.5, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		Font = Enum.Font.GothamBlack,
		TextSize = 12,
		TextColor3 = Color3.fromRGB(20, 32, 28),
		Text = key,
		ZIndex = 5,
	}, b)
	keyLabel:SetAttribute("ThemeRole", "deco")
	make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, keyLabel)
	-- сколько штук: белая метка в углу
	local countLabel = make("TextLabel", {
		Name = "Count",
		Size = UDim2.fromOffset(18, 18),
		Position = UDim2.new(1, -14, 0, -3),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		Font = Enum.Font.GothamBlack,
		TextSize = 12,
		TextColor3 = Color3.fromRGB(20, 32, 28),
		Text = "",
		Visible = false,
		ZIndex = 5,
	}, b)
	countLabel:SetAttribute("ThemeRole", "deco")
	make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, countLabel)
	return b, ring, CooldownDial.new(b, 15), keyLabel, countLabel
end
local button, stroke, dial, keyText = roundIcon("Horn", "horn", "V")
-- Зелье на компьютере (просьба ilias): рядом с Рогом, только пока оно есть. На сенсорном экране своя кнопка (HeroCombat)
local potion, _, potionDial, _, potionCount = roundIcon("Potion", "potion", "H")
potion.Activated:Connect(function()
	ActionEvent:FireServer("potion")
end)

-- Описания: наведение на компьютере, на сенсорном экране удержание Рога (зелье там рисует HeroCombat)
local HintTip = require(script.Parent:WaitForChild("HintTip"))
local hornTip = HintTip.attach(button, function()
	return "Рог последнего рубежа", string.format("У ворот на всех линиях встают защитники, башни %d волны бьют в %s раза сильнее. Перезарядка %d мин.",
		H.waves, (string.gsub(tostring(H.towerMult), "%.", ",")), H.cooldown / 60)
end, { hold = true, panel = true })
HintTip.attach(potion, function()
	return "Зелье лечения: " .. (player:GetAttribute("Potions") or 0), string.format("Сразу возвращает %d%% здоровья. Раз в %d с.", Config.Goblin.potionHeal * 100, Config.Goblin.potionCooldown)
end, { mouse = true, panel = true })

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
	button.BackgroundColor3 = touch and Color3.fromRGB(11, 15, 18) or Color3.new(1, 1, 1)
	button.BackgroundTransparency = touch and 0.55 or 0.91
end
local function showPotion()
	local n = player:GetAttribute("Potions") or 0
	potion.Visible = n > 0 and not UiFit.isTouch()
	potionCount.Text, potionCount.Visible = tostring(n), n > 1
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
	if not hornTip.held() and not UiFit.isGestureInput(input) then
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
	-- готовый Рог мягко светит кольцом: способность новая и редкая, её легко не заметить
	stroke.Transparency = waiting and 1 or 0.35 + 0.35 * math.sin(os.clock() * 3)
end)
