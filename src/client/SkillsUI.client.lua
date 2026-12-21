-- LocalScript "SkillsUI" -> StarterPlayerScripts.Client
-- Уровень героя и умения класса.
--  * Полоска уровня: уровень, опыт до следующего, какой меч в руке.
--  * Панель способностей: первая (клавиша Q), вторая (F) и пассивная. На телефоне по способности
--    можно просто нажать. Пока способность перезаряжается, видны секунды.
--  * Когда открывается способность, всплывает выбор варианта (один раз до конца матча).
--  * На 2, 4, 6–10 уровне — три карточки усилений, берётся одна. Бой при выборе не останавливается.
--  * Вне матча — кнопка «Класс»: выбор из трёх классов.
-- Всё проверяет и применяет сервер (Server.Heroes, Server.Heroes.Skills); здесь только показ и нажатия.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Levels = require(Shared:WaitForChild("HeroLevels")).new(Config)
local Upgrades = require(Shared:WaitForChild("HeroUpgrades")).new(Config)
local HC = Config.HeroClasses

local remotes = ReplicatedStorage:WaitForChild("HeroRemotes")
local SkillEvent = remotes:WaitForChild("Skill")
local ClassEvent = remotes:WaitForChild("ChooseClass")

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

local SLOTS = { "Q", "W", "E" }
local KEYS = {
	[Enum.KeyCode.Q] = "Q",
	[Enum.KeyCode.F] = "W",
	[Enum.KeyCode.ButtonL1] = "Q",
	[Enum.KeyCode.ButtonR1] = "W",
}
-- Подпись под кнопкой: какая это способность. Клавиша уже видна в углу кнопки.
local SLOT_TITLE = { Q = "способность 1", W = "способность 2", E = "пассивная" }
local PICK_TITLE = { Q = "Первая способность", W = "Вторая способность", E = "Пассивная способность" }

local function make(className, props, parent)
	local inst = Instance.new(className)
	for k, v in pairs(props) do
		inst[k] = v
	end
	inst.Parent = parent
	return inst
end

local function rgb(t)
	return Color3.fromRGB(t[1], t[2], t[3])
end

local function className()
	local c = player:GetAttribute("HeroClass")
	return HC[c] and c ~= "order" and c or HC.order[1]
end

local function level()
	return player:GetAttribute("HeroLevel") or 1
end

local gui = make("ScreenGui", { Name = "SkillsUI", ResetOnSpawn = false }, player:WaitForChild("PlayerGui"))

------------------------------------------------------------------
-- Полоска уровня
------------------------------------------------------------------
local SLOT_W, SLOT_GAP = 96, 6
local BAR_W = #SLOTS * SLOT_W + (#SLOTS - 1) * SLOT_GAP
-- На телефоне низ экрана по центру и справа заняты кнопками боя, поэтому панель стоит справа над ними:
-- до умений тянется тот же большой палец, что жмёт «Удар».
local TOUCH = UserInputService.TouchEnabled and not UserInputService.MouseEnabled
local function at(y)
	if TOUCH then
		return UDim2.new(1, -BAR_W - 12, 1, y - 180)
	end
	return UDim2.new(0.5, -BAR_W / 2, 1, y)
end

local levelFrame = make("Frame", {
	Size = UDim2.fromOffset(BAR_W, 22),
	Position = at(-128),
	BackgroundColor3 = Color3.fromRGB(25, 25, 30),
	BackgroundTransparency = 0.25,
}, gui)
make("UICorner", { CornerRadius = UDim.new(0, 6) }, levelFrame)
local levelFill = make("Frame", {
	Size = UDim2.fromScale(0, 1),
	BackgroundColor3 = Color3.fromRGB(120, 200, 255),
	BackgroundTransparency = 0.35,
	BorderSizePixel = 0,
}, levelFrame)
make("UICorner", { CornerRadius = UDim.new(0, 6) }, levelFill)
local levelText = make("TextLabel", {
	BackgroundTransparency = 1,
	Size = UDim2.fromScale(1, 1),
	Font = Enum.Font.GothamBold,
	TextSize = 13,
	TextColor3 = Color3.new(1, 1, 1),
	TextStrokeTransparency = 0.5,
	Text = "",
}, levelFrame)

-- Здоровье героя: красная полоса с числами над маной (решение ilias). На своей базе — пометка «лечение».
local healthFrame = make("Frame", {
	Name = "Health",
	Size = UDim2.fromOffset(BAR_W, 20),
	Position = at(-170),
	BackgroundColor3 = Color3.fromRGB(40, 18, 20),
	BackgroundTransparency = 0.2,
}, gui)
make("UICorner", { CornerRadius = UDim.new(0, 6) }, healthFrame)
local healthFill = make("Frame", {
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = Color3.fromRGB(220, 60, 60),
	BorderSizePixel = 0,
}, healthFrame)
make("UICorner", { CornerRadius = UDim.new(0, 6) }, healthFill)
local healthText = make("TextLabel", {
	BackgroundTransparency = 1,
	Size = UDim2.fromScale(1, 1),
	Font = Enum.Font.GothamBold,
	TextSize = 13,
	TextColor3 = Color3.new(1, 1, 1),
	TextStrokeTransparency = 0.4,
	Text = "",
}, healthFrame)

local healthConn = {}
local function refreshHealth()
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if not hum then
		healthFrame.Visible = false
		return
	end
	healthFrame.Visible = true
	local hp, max = math.max(0, hum.Health), math.max(1, hum.MaxHealth)
	local k = math.clamp(hp / max, 0, 1)
	healthFill.Size = UDim2.fromScale(k, 1)
	healthFill.BackgroundColor3 = k > 0.5 and Color3.fromRGB(80, 200, 90) or k > 0.25 and Color3.fromRGB(230, 180, 60)
		or Color3.fromRGB(220, 60, 60)
	healthText.Text = string.format("Здоровье %d / %d%s", math.ceil(hp), math.floor(max),
		player:GetAttribute("AtBase") and hp < max and " · лечение на базе" or "")
end
local function watchCharacter(character)
	for _, c in ipairs(healthConn) do
		c:Disconnect()
	end
	healthConn = {}
	local hum = character:WaitForChild("Humanoid", 10)
	if hum then
		table.insert(healthConn, hum.HealthChanged:Connect(refreshHealth))
		table.insert(healthConn, hum:GetPropertyChangedSignal("MaxHealth"):Connect(refreshHealth))
	end
	refreshHealth()
end
player.CharacterAdded:Connect(watchCharacter)
if player.Character then
	task.spawn(watchCharacter, player.Character)
end
player:GetAttributeChangedSignal("AtBase"):Connect(refreshHealth)
refreshHealth()

-- Мана: тонкая синяя полоса над полосой уровня. Способности тратят ману, она копится сама.
local MANA = Config.Hero.mana
local manaFrame = make("Frame", {
	Size = UDim2.fromOffset(BAR_W, 14),
	Position = at(-146),
	BackgroundColor3 = Color3.fromRGB(20, 22, 40),
	BackgroundTransparency = 0.25,
}, gui)
make("UICorner", { CornerRadius = UDim.new(0, 5) }, manaFrame)
local manaFill = make("Frame", {
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = Color3.fromRGB(70, 130, 255),
	BorderSizePixel = 0,
}, manaFrame)
make("UICorner", { CornerRadius = UDim.new(0, 5) }, manaFill)
local manaText = make("TextLabel", {
	BackgroundTransparency = 1,
	Size = UDim2.fromScale(1, 1),
	Font = Enum.Font.GothamBold,
	TextSize = 11,
	TextColor3 = Color3.new(1, 1, 1),
	TextStrokeTransparency = 0.5,
	Text = "",
}, manaFrame)

local function manaNow()
	local max = player:GetAttribute("MaxMana") or MANA.base
	return player:GetAttribute("Mana") or max, max
end

local function refreshMana()
	local mana, max = manaNow()
	manaFill.Size = UDim2.fromScale(math.clamp(mana / math.max(max, 1), 0, 1), 1)
	manaText.Text = string.format("Мана %d / %d", math.floor(mana), max)
end
player:GetAttributeChangedSignal("Mana"):Connect(refreshMana)
player:GetAttributeChangedSignal("MaxMana"):Connect(refreshMana)
refreshMana()

local function refreshLevel()
	local xp = player:GetAttribute("XP") or 0
	local lv = level()
	local sword = Levels.sword(lv)
	local cur, need = Levels.progress(xp)
	if cur then
		levelFill.Size = UDim2.fromScale(math.clamp(cur / need, 0, 1), 1)
		levelText.Text = string.format("Уровень %d · опыт %d / %d · %s", lv, cur, need, sword.name)
	else
		levelFill.Size = UDim2.fromScale(1, 1)
		levelText.Text = string.format("Уровень %d (наивысший) · %s", lv, sword.name)
	end
	levelFill.BackgroundColor3 = rgb(HC[className()].color)
end

------------------------------------------------------------------
-- Панель умений
------------------------------------------------------------------
local bar = make("Frame", {
	Size = UDim2.fromOffset(BAR_W, 96),
	Position = at(-102),
	BackgroundTransparency = 1,
}, gui)

local slotUi = {}
for i, slot in ipairs(SLOTS) do
	local button = make("TextButton", {
		Size = UDim2.fromOffset(SLOT_W, 96),
		Position = UDim2.fromOffset((i - 1) * (SLOT_W + SLOT_GAP), 0),
		BackgroundColor3 = Color3.fromRGB(30, 30, 38),
		BackgroundTransparency = 0.15,
		AutoButtonColor = slot ~= "E",
		Text = "",
	}, bar)
	make("UICorner", { CornerRadius = UDim.new(0, 8) }, button)
	local stroke = make("UIStroke", { Thickness = 2, Color = Color3.fromRGB(90, 90, 110) }, button)
	local key = make("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -8, 0, 16),
		Position = UDim2.fromOffset(4, 3),
		Font = Enum.Font.GothamBold,
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Color3.fromRGB(255, 220, 120),
		Text = HC.keys[slot] or "",
	}, button)
	local rank = make("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -8, 0, 16),
		Position = UDim2.fromOffset(4, 3),
		Font = Enum.Font.Gotham,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = Color3.fromRGB(200, 200, 210),
		Text = "",
	}, button)
	local name = make("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -8, 0, 54),
		Position = UDim2.fromOffset(4, 20),
		Font = Enum.Font.GothamBold,
		TextSize = 12,
		TextWrapped = true,
		TextColor3 = Color3.new(1, 1, 1),
		Text = "",
	}, button)
	local sub = make("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -8, 0, 16),
		Position = UDim2.new(0, 4, 1, -19),
		Font = Enum.Font.Gotham,
		TextSize = 11,
		TextColor3 = Color3.fromRGB(180, 180, 195),
		Text = SLOT_TITLE[slot],
	}, button)
	local shade = make("Frame", {
		Size = UDim2.fromScale(1, 0),
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.45,
		BorderSizePixel = 0,
		ZIndex = 2,
	}, button)
	local cdText = make("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Font = Enum.Font.GothamBlack,
		TextSize = 26,
		TextColor3 = Color3.new(1, 1, 1),
		TextStrokeTransparency = 0.3,
		Text = "",
		ZIndex = 3,
	}, button)
	slotUi[slot] = { button = button, stroke = stroke, key = key, rank = rank, name = name, sub = sub, shade = shade, cd = cdText }
end

-- Что сейчас в слоте: настройки навыка, ранг, выбранный вариант
local function slotInfo(slot)
	local cls = className()
	local r = Levels.rank(slot, level())
	local v = player:GetAttribute("Skill_" .. slot)
	local sk = v and Levels.skill(cls, slot, v)
	return sk, r, v
end

local function refreshSlots()
	local color = rgb(HC[className()].color)
	for _, slot in ipairs(SLOTS) do
		local ui = slotUi[slot]
		local sk, r, v = slotInfo(slot)
		if r <= 0 then
			ui.name.Text = "закрыта: откроется на " .. HC.unlock[slot] .. " уровне героя"
			ui.name.TextColor3 = Color3.fromRGB(140, 140, 150)
			ui.rank.Text = ""
			ui.stroke.Color = Color3.fromRGB(70, 70, 85)
		elseif not sk then
			ui.name.Text = "выберите вариант"
			ui.name.TextColor3 = Color3.fromRGB(255, 220, 120)
			ui.rank.Text = ""
			ui.stroke.Color = Color3.fromRGB(255, 220, 120)
		else
			ui.name.Text = sk.name
			ui.name.TextColor3 = Color3.new(1, 1, 1)
			local stock = player:GetAttribute("Stock_" .. slot)
			ui.rank.Text = stock and ("×" .. stock) or ""
			ui.stroke.Color = color
		end
		local cost = sk and slot ~= "E" and (sk.mana or MANA.cost[slot]) or nil
		ui.sub.Text = cost and string.format("%s · %d маны", SLOT_TITLE[slot], cost) or SLOT_TITLE[slot]
	end
end

-- Перезарядка: сервер пишет в CD_<слот> момент, когда навык снова готов (серверное время)
RunService.RenderStepped:Connect(function()
	local now = workspace:GetServerTimeNow()
	for _, slot in ipairs(SLOTS) do
		local ui = slotUi[slot]
		local readyAt = player:GetAttribute("CD_" .. slot)
		local left = readyAt and readyAt - now or 0
		local stock = player:GetAttribute("Stock_" .. slot)
		if stock and stock > 0 then
			left = 0 -- заряд есть: способность готова, следующий копится
		end
		local skNow = slot ~= "E" and slotInfo(slot)
		local cost = skNow and (skNow.mana or MANA.cost[slot]) or 0
		local short = cost > 0 and manaNow() < cost
		if left <= 0 and short then
			-- перезарядка прошла, но маны не хватает: синяя тень и надпись
			ui.shade.Size = UDim2.fromScale(1, 1)
			ui.shade.BackgroundColor3 = Color3.fromRGB(20, 40, 120)
			ui.cd.Text = "мана"
		elseif left > 0 then
			ui.shade.BackgroundColor3 = Color3.new(0, 0, 0)
			local sk, r = slotInfo(slot)
			local total = sk and sk.cooldown and Levels.byRank(sk.cooldown, r) or left
			ui.shade.Size = UDim2.fromScale(1, math.clamp(left / math.max(total, 0.01), 0, 1))
			ui.cd.Text = left >= 10 and tostring(math.ceil(left)) or string.format("%.1f", left)
		else
			ui.shade.Size = UDim2.fromScale(1, 0)
			ui.cd.Text = ""
		end
	end
end)

------------------------------------------------------------------
-- Применение: прицел — точка под мышкой, на телефоне сервер бьёт вперёд
------------------------------------------------------------------
local function aimPoint()
	if UserInputService.TouchEnabled and not UserInputService.MouseEnabled then
		return nil
	end
	local pos = UserInputService:GetMouseLocation()
	local ray = camera:ViewportPointToRay(pos.X, pos.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character }
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 300, params)
	return hit and hit.Position or nil
end

local function useSlot(slot)
	if slot == "E" then
		return -- пассивное, работает само
	end
	local _, r = slotInfo(slot)
	if r <= 0 then
		return
	end
	SkillEvent:FireServer("use", slot, aimPoint())
end

for _, slot in ipairs(SLOTS) do
	slotUi[slot].button.Activated:Connect(function()
		useSlot(slot)
	end)
end

UserInputService.InputBegan:Connect(function(input, processed)
	if processed then
		return
	end
	local slot = KEYS[input.KeyCode]
	if slot then
		useSlot(slot)
	end
end)

------------------------------------------------------------------
-- Выбор варианта A/B, когда умение открылось
------------------------------------------------------------------
local PICK_W = 3 * 200 + 4 * 8
local pickFrame = make("Frame", {
	Size = UDim2.fromOffset(PICK_W, 150),
	Position = UDim2.new(0.5, -PICK_W / 2, 0.5, -60),
	BackgroundColor3 = Color3.fromRGB(28, 28, 36),
	BackgroundTransparency = 0.08,
	Visible = false,
}, gui)
make("UICorner", { CornerRadius = UDim.new(0, 8) }, pickFrame)
make("UIStroke", { Thickness = 2, Color = Color3.fromRGB(255, 220, 120) }, pickFrame)
local pickTitle = make("TextLabel", {
	BackgroundTransparency = 1,
	Size = UDim2.new(1, -16, 0, 24),
	Position = UDim2.fromOffset(8, 4),
	Font = Enum.Font.GothamBold,
	TextSize = 15,
	TextColor3 = Color3.new(1, 1, 1),
	Text = "",
}, pickFrame)
local pickButtons = {}
for i = 1, 3 do
	local b = make("TextButton", {
		Size = UDim2.fromOffset(200, 110),
		Position = UDim2.fromOffset(8 + (i - 1) * 208, 32),
		BackgroundColor3 = Color3.fromRGB(45, 45, 58),
		Text = "",
	}, pickFrame)
	make("UICorner", { CornerRadius = UDim.new(0, 6) }, b)
	local t = make("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -12, 0, 22),
		Position = UDim2.fromOffset(6, 4),
		Font = Enum.Font.GothamBold,
		TextSize = 14,
		TextColor3 = Color3.fromRGB(255, 220, 120),
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "",
	}, b)
	local n = make("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -12, 1, -30),
		Position = UDim2.fromOffset(6, 28),
		Font = Enum.Font.Gotham,
		TextSize = 13,
		TextWrapped = true,
		TextColor3 = Color3.fromRGB(220, 220, 230),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		Text = "",
	}, b)
	pickButtons[i] = { button = b, title = t, note = n }
end

-- Окно выбора показывает либо варианты способности, либо карточки усилений
local pickSlot, pickIds = nil, {}
local VARIANTS = { "A", "B", "C" }
local function refreshPick()
	pickSlot, pickIds = nil, {}
	for _, slot in ipairs(SLOTS) do
		if Levels.rank(slot, level()) > 0 and not player:GetAttribute("Skill_" .. slot) then
			pickSlot = slot
			break
		end
	end
	local cls = HC[className()]
	if pickSlot then
		local keyText = HC.keys[pickSlot] and (" (клавиша " .. HC.keys[pickSlot] .. ")") or ""
		pickTitle.Text = PICK_TITLE[pickSlot] .. keyText .. ": выберите одну до конца матча"
		for i, v in ipairs(VARIANTS) do
			local sk = cls[pickSlot][v]
			pickIds[i] = sk and v or nil
			pickButtons[i].button.Visible = sk ~= nil
			if sk then
				pickButtons[i].title.Text = sk.name
				pickButtons[i].note.Text = sk.note or ""
			end
		end
	else
		local cards = Upgrades.split(player:GetAttribute("Cards"))
		if #cards > 0 then
			pickTitle.Text = string.format("Уровень %d: возьмите одно усиление", level())
			for i = 1, 3 do
				local card = cards[i] and Upgrades.card(cards[i])
				pickIds[i] = cards[i]
				pickButtons[i].button.Visible = card ~= nil
				if card then
					pickButtons[i].title.Text = card.name
					pickButtons[i].note.Text = card.note
				end
			end
		end
	end
	pickFrame.Visible = next(pickIds) ~= nil
end

for i, ui in ipairs(pickButtons) do
	ui.button.Activated:Connect(function()
		local id = pickIds[i]
		if not id then
			return
		end
		if pickSlot then
			SkillEvent:FireServer("pick", pickSlot, id)
		else
			SkillEvent:FireServer("card", id)
		end
	end)
end

------------------------------------------------------------------
-- Выбор класса (только между матчами)
------------------------------------------------------------------
local classButton = make("TextButton", {
	Size = UDim2.fromOffset(BAR_W, 26),
	Position = at(-160),
	BackgroundColor3 = Color3.fromRGB(45, 40, 60),
	BackgroundTransparency = 0.1,
	Font = Enum.Font.GothamBold,
	TextSize = 13,
	TextColor3 = Color3.new(1, 1, 1),
	Text = "",
}, gui)
make("UICorner", { CornerRadius = UDim.new(0, 6) }, classButton)

local CARD_W = 230
-- Окно класса — в своём слое поверх окон лобби (выбор расы, кнопки боя): иначе карточки классов
-- оказывались под ними и мышью было не выбрать.
local classGui = make("ScreenGui", { Name = "ClassPicker", ResetOnSpawn = false, DisplayOrder = 20 }, player:WaitForChild("PlayerGui"))
local classFrame = make("Frame", {
	Size = UDim2.fromOffset(#HC.order * (CARD_W + 10) + 10, 330),
	Position = UDim2.new(0.5, -(#HC.order * (CARD_W + 10) + 10) / 2, 0.5, -190),
	BackgroundColor3 = Color3.fromRGB(26, 24, 34),
	BackgroundTransparency = 0.05,
	Visible = false,
}, classGui)
make("UICorner", { CornerRadius = UDim.new(0, 8) }, classFrame)
make("UIStroke", { Thickness = 2, Color = Color3.fromRGB(190, 160, 255) }, classFrame)
make("TextLabel", {
	BackgroundTransparency = 1,
	Size = UDim2.new(1, -60, 0, 28),
	Position = UDim2.fromOffset(12, 6),
	Font = Enum.Font.GothamBold,
	TextSize = 17,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextColor3 = Color3.new(1, 1, 1),
	Text = "Класс героя: умения работают против мобов в лесу",
}, classFrame)
local closeButton = make("TextButton", {
	Size = UDim2.fromOffset(32, 28),
	Position = UDim2.new(1, -40, 0, 6),
	BackgroundColor3 = Color3.fromRGB(70, 50, 60),
	Font = Enum.Font.GothamBold,
	TextSize = 16,
	TextColor3 = Color3.new(1, 1, 1),
	Text = "X",
}, classFrame)
make("UICorner", { CornerRadius = UDim.new(0, 6) }, closeButton)
closeButton.Activated:Connect(function()
	classFrame.Visible = false
end)

local classCards = {}
for i, id in ipairs(HC.order) do
	local c = HC[id]
	local card = make("TextButton", {
		Size = UDim2.fromOffset(CARD_W, 284),
		Position = UDim2.fromOffset(10 + (i - 1) * (CARD_W + 10), 38),
		BackgroundColor3 = Color3.fromRGB(40, 38, 52),
		Text = "",
	}, classFrame)
	make("UICorner", { CornerRadius = UDim.new(0, 6) }, card)
	local stroke = make("UIStroke", { Thickness = 2, Color = rgb(c.color) }, card)
	make("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -12, 0, 22),
		Position = UDim2.fromOffset(6, 4),
		Font = Enum.Font.GothamBold,
		TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = rgb(c.color),
		Text = c.name,
	}, card)
	local w = c.weapon
	local lines = {
		c.stat .. ": " .. c.bonus,
		w and w.ranged and ("Оружие: " .. string.lower(w.name) .. ", бьёт издалека (до " .. w.reach .. " стадов)") or "Оружие: меч, бьёт вблизи",
		"",
	}
	for _, slot in ipairs(SLOTS) do
		local s = c[slot]
		local names = {}
		for _, v in ipairs({ "A", "B", "C" }) do
			if s[v] then
				table.insert(names, s[v].name)
			end
		end
		table.insert(lines, (HC.keys[slot] and ("Клавиша " .. HC.keys[slot]) or "Пассивная") .. ": " .. table.concat(names, " / "))
	end
	make("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -12, 1, -32),
		Position = UDim2.fromOffset(6, 28),
		Font = Enum.Font.Gotham,
		TextSize = 13,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextColor3 = Color3.fromRGB(225, 225, 235),
		Text = table.concat(lines, "\n"),
	}, card)
	card.Activated:Connect(function()
		ClassEvent:FireServer(id)
		classFrame.Visible = false
	end)
	classCards[id] = stroke
end

local function refreshClass()
	local inMatch = player:GetAttribute("MatchSide") ~= nil
	local c = HC[className()]
	classButton.Visible = not inMatch
	classButton.Text = "Класс: " .. c.name .. " (сменить)"
	classButton.TextColor3 = rgb(c.color)
	if inMatch then
		classFrame.Visible = false
	end
	for id, stroke in pairs(classCards) do
		stroke.Thickness = id == className() and 4 or 2
	end
end

classButton.Activated:Connect(function()
	classFrame.Visible = not classFrame.Visible
end)

------------------------------------------------------------------
-- Метки кэмпов: жёлтые, если герой на 1 уровень ниже рекомендуемого, красные — если на 2 и больше
------------------------------------------------------------------
local markerBase = setmetatable({}, { __mode = "k" }) -- [TextLabel] = исходный цвет
local function paintMarkers()
	local folder = workspace:FindFirstChild("Creeps")
	if not folder then
		return
	end
	local lv = level()
	for _, m in ipairs(folder:GetChildren()) do
		local rec = m.Name == "CampMarker" and m:GetAttribute("RecLevel")
		local gui = rec and m:FindFirstChildOfClass("BillboardGui")
		if gui then
			for _, label in ipairs(gui:GetChildren()) do
				if label:IsA("TextLabel") then
					markerBase[label] = markerBase[label] or label.TextColor3
					if lv <= rec - 2 then
						label.TextColor3 = Color3.fromRGB(255, 70, 60)
					elseif lv == rec - 1 then
						label.TextColor3 = Color3.fromRGB(255, 220, 60)
					else
						label.TextColor3 = markerBase[label]
					end
				end
			end
		end
	end
end
task.spawn(function()
	while true do
		paintMarkers()
		task.wait(1)
	end
end)

------------------------------------------------------------------
local function refreshAll()
	refreshLevel()
	refreshSlots()
	refreshPick()
	refreshClass()
end

for _, attr in ipairs({ "XP", "HeroLevel", "HeroClass", "MatchSide", "Skill_Q", "Skill_W", "Skill_E", "Cards", "Stock_Q", "Stock_W" }) do
	player:GetAttributeChangedSignal(attr):Connect(refreshAll)
end
refreshAll()
