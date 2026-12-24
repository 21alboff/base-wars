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
local UiFit = require(script.Parent:WaitForChild("UiFit"))
local Theme = require(script.Parent:WaitForChild("Theme")) -- рисованные иконки (Theme.Icons)
local HealthJuice = require(script.Parent:WaitForChild("HealthJuice")) -- плавный спад, белый кусок, дрожь, искры лечения
local XpShow = require(script.Parent:WaitForChild("XpShow")) -- опыт с задержкой: ждёт шарики и праздник уровня
-- Окна выбора (умение A/B, класс героя) — в отдельном слое поверх всего интерфейса, в том числе
-- кнопок боя в лобби (BattleUI с DisplayOrder 2): иначе кнопки ложились поверх карточек
local modal = make("ScreenGui", { Name = "SkillsModal", ResetOnSpawn = false, DisplayOrder = 3 }, player:WaitForChild("PlayerGui"))

------------------------------------------------------------------
-- Полоска уровня
------------------------------------------------------------------
local SLOT_W, SLOT_GAP = 96, 6
local BAR_W = #SLOTS * SLOT_W + (#SLOTS - 1) * SLOT_GAP
-- На телефоне низ экрана по центру и справа заняты кнопками боя, поэтому панель стоит справа над ними:
-- до умений тянется тот же большой палец, что жмёт «Удар».
local function isTouch()
	return UiFit.isTouch() -- одно решение «телефон или компьютер» на все окна (UiFit)
end
local function at(y)
	if isTouch() then
		return UDim2.new(1, -BAR_W - 12, 1, y - 180)
	end
	return UDim2.new(0.5, -BAR_W / 2, 1, y)
end

local levelFrame = make("Frame", {
	Name = "Level",
	Size = UDim2.fromOffset(BAR_W, 22),
	Position = at(-128),
	BackgroundColor3 = Color3.fromRGB(25, 25, 30),
	BackgroundTransparency = 0.25,
}, gui)
make("UICorner", { CornerRadius = UDim.new(0, 6) }, levelFrame)
XpShow.frame = levelFrame
-- белый край: опыт уже долетел, цвет его догоняет
local levelLead = make("Frame", {
	Name = "Lead",
	Size = UDim2.fromScale(0, 1),
	BackgroundColor3 = Color3.new(1, 1, 1),
	BackgroundTransparency = 0.1,
	BorderSizePixel = 0,
}, levelFrame)
make("UICorner", { CornerRadius = UDim.new(0, 6) }, levelLead)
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
local healthTrail = make("Frame", {
	Name = "Chunk",
	Size = UDim2.fromScale(1, 1),
	BorderSizePixel = 0,
}, healthFrame)
healthTrail:SetAttribute("ThemeRole", "deco") -- белый кусок потерянного здоровья тема не перекрашивает
make("UICorner", { CornerRadius = UDim.new(0, 6) }, healthTrail)
local healthFill = make("Frame", {
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = Color3.fromRGB(220, 60, 60),
	BorderSizePixel = 0,
}, healthFrame)
make("UICorner", { CornerRadius = UDim.new(0, 6) }, healthFill)
local healthText = make("TextLabel", {
	BackgroundTransparency = 1,
	Size = UDim2.new(1, -8, 1, -2),
	Position = UDim2.fromOffset(4, 1),
	Font = Enum.Font.GothamBold,
	TextSize = 13,
	TextColor3 = Color3.new(1, 1, 1),
	TextStrokeTransparency = 0.4,
	Text = "",
}, healthFrame)
make("UITextSizeConstraint", { MaxTextSize = 15, MinTextSize = 9 }, healthText)

-- Иконка полосы на её левом краю: чуть выше полосы, края выступают
local function barIcon(frame, key, size)
	return Theme.picture(frame, "BarIcon", key, size, UDim2.new(0, 0, 0.5, 0), { AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 4 })
end
barIcon(healthFrame, "heart", 28)
-- деления полосы здоровья: десять клеток, как на выбранном макете (только на сенсорном экране)
local healthCells = {}
for i = 1, 9 do
	healthCells[i] = make("Frame", {
		Name = "Cell",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(i / 10, 0),
		Size = UDim2.new(0, 2, 1, 0),
		BackgroundColor3 = Color3.fromRGB(18, 20, 28),
		BackgroundTransparency = 0.35,
		BorderSizePixel = 0,
		Visible = false,
	}, healthFrame)
	healthCells[i]:SetAttribute("ThemeRole", "deco")
end
healthText.ZIndex = 3 -- числа поверх делений
local levelIcon = barIcon(levelFrame, "star", 26)
-- свечение полной полоски перед новым уровнем
local levelGlow = make("Frame", { Name = "Glow", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 }, levelFrame)
make("UICorner", { CornerRadius = UDim.new(0, 6) }, levelGlow)
local levelGlowStroke = make("UIStroke", { Color = Color3.fromRGB(255, 205, 90), Thickness = 2, Transparency = 1 }, levelGlow)

local fitPlate = HealthJuice.plate(healthFrame, 2)
-- числа бегут вместе с полоской
local function writeHealth(share)
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if not hum then
		return
	end
	local max = math.max(1, hum.MaxHealth)
	local healing = player:GetAttribute("AtBase") and hum.Health < max
	local text
	if isTouch() then
		-- узкая полоса телефона: только числа, крупно
		text = string.format("%d / %d%s", math.ceil(share * max - 0.01), math.floor(max), healing and " · лечение" or "")
	else
		text = string.format("Здоровье %d / %d%s", math.ceil(share * max - 0.01), math.floor(max), healing and " · лечение на базе" or "")
	end
	if healthText.Text ~= text then
		healthText.Text = text
		fitPlate(text)
	end
end
local healthJuice = HealthJuice.new({ frame = healthFrame, fill = healthFill, trail = healthTrail, sparks = healthFrame, shake = 5, onShow = writeHealth })
local healthMax = nil -- предел здоровья сменился (уровень, вещь): доля другая, но это не удар и не лечение
local healthOf = nil -- чьё здоровье на полоске: у нового героя она полная сразу, без спада и искр

local healthConn = {}
local lobbyHides = false -- телефон: рамка лобби на экране, полосы героя спрятаны (ниже, у раскладки)
local function refreshHealth()
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if not hum then
		healthFrame.Visible = false
		return
	end
	healthFrame.Visible = not lobbyHides
	local hp, max = math.max(0, hum.Health), math.max(1, hum.MaxHealth)
	local k = math.clamp(hp / max, 0, 1)
	if healthOf ~= hum or healthMax ~= max or not healthFrame.Visible then
		healthOf, healthMax = hum, max
		healthJuice:snap(k)
	else
		healthJuice:set(k)
		writeHealth(healthJuice.bar.fill) -- пометка «лечение» меняется и без ударов
	end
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
	Name = "Mana",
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

local manaIcon = barIcon(manaFrame, "mana", 24)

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

-- Тонкая полоска опыта над здоровьем: телефон
local function thinLevel()
	return isTouch() and UiFit.smallJump(gui)
end

local function refreshLevel()
	local lv = XpShow.level()
	local sword = Levels.sword(lv)
	local fill, lead, glow, cur, need = XpShow.bar()
	levelFill.Size = UDim2.fromScale(math.clamp(fill, 0, 1), 1)
	levelLead.Size = UDim2.fromScale(math.max(lead, fill), 1)
	levelLead.Visible = lead > fill
	if thinLevel() then
		levelText.Text = cur and string.format("Ур. %d · %d/%d", lv, cur, need) or string.format("Ур. %d · наивысший", lv)
	elseif cur then
		levelText.Text = string.format("Уровень %d · опыт %d / %d · %s", lv, cur, need, sword.name)
	else
		levelText.Text = string.format("Уровень %d (наивысший) · %s", lv, sword.name)
	end
	-- светится толчками: чем ближе взрыв, тем ярче
	local beat = glow > 0 and glow * (0.75 + 0.25 * math.sin(os.clock() * 22)) or 0
	levelGlowStroke.Transparency = 1 - 0.9 * beat
	levelGlowStroke.Thickness = 2 + 4 * beat
	levelFill.BackgroundColor3 = rgb(HC[className()].color):Lerp(Color3.fromRGB(255, 225, 140), beat)
end

------------------------------------------------------------------
-- Панель умений
------------------------------------------------------------------
local bar = make("Frame", {
	Name = "Skills",
	Size = UDim2.fromOffset(BAR_W, 96),
	Position = at(-102),
	BackgroundTransparency = 1,
}, gui)

local slotUi = {}
for i, slot in ipairs(SLOTS) do
	local button = make("TextButton", {
		Name = "Slot_" .. slot, -- обучение подсвечивает кнопку способности на телефоне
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
		Text = isTouch() and "" or (HC.keys[slot] or ""), -- на телефоне клавиш нет, жмут саму кнопку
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
	make("UITextSizeConstraint", { MaxTextSize = 13, MinTextSize = 7 }, name) -- для иконки на телефоне
	local sub = make("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -8, 0, 16),
		Position = UDim2.new(0, 4, 1, -19),
		Font = Enum.Font.Gotham,
		TextSize = 11,
		TextColor3 = Color3.fromRGB(180, 180, 195),
		Text = SLOT_TITLE[slot],
	}, button)
	-- картинка способности: главное на кнопке, название мелко под ней (на телефоне без названия)
	local icon = Theme.picture(button, "SkillIcon", nil, 48)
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
	slotUi[slot] = { button = button, stroke = stroke, key = key, rank = rank, name = name, sub = sub, icon = icon, shade = shade, cd = cdText }
end

-- Что сейчас в слоте: настройки навыка, ранг, выбранный вариант
local function slotInfo(slot)
	local cls = className()
	local r = Levels.rank(slot, level())
	local v = player:GetAttribute("Skill_" .. slot)
	local sk = v and Levels.skill(cls, slot, v)
	return sk, r, v
end

-- Телефон и планшет: Q и W — квадратные иконки слева от «Удара», пассивное E — значок бафа у мини-карты
local iconMode = false
local refreshBuff -- задаётся ниже, у значка бафа

-- Картинка способности слота: своя у каждого варианта; закрыта — замок
local function skillIcon(cls, slot, v)
	local c = Theme.SkillIcons[cls]
	return c and c[slot] and c[slot][v] or nil
end
-- Место картинки и надписи на кнопке. Без картинки надпись занимает всю кнопку, как раньше.
local function layoutSlotIcon(ui, hasIcon, chosen)
	local side = ui.button.Size.X.Offset
	if iconMode then
		-- телефон: картинка почти во всю кнопку; у закрытой и невыбранной короткая надпись снизу
		local s = chosen and side - 8 or side - 20
		ui.icon.Size = UDim2.fromOffset(s, s)
		ui.icon.Position = UDim2.fromOffset((side - s) / 2, chosen and 4 or 2)
		ui.name.Visible = not (hasIcon and chosen)
		ui.name.Size = hasIcon and UDim2.new(1, -4, 0, 16) or UDim2.new(1, -6, 1, -18)
		ui.name.Position = hasIcon and UDim2.new(0, 2, 1, -18) or UDim2.fromOffset(3, 15)
	else
		ui.icon.Size = UDim2.fromOffset(50, 50)
		ui.icon.Position = UDim2.fromOffset((side - 50) / 2, 4)
		ui.name.Visible = true
		ui.name.Size = hasIcon and UDim2.new(1, -6, 0, 26) or UDim2.new(1, -8, 0, 54)
		ui.name.Position = hasIcon and UDim2.fromOffset(3, 53) or UDim2.fromOffset(4, 20)
	end
	ui.icon.ImageTransparency = chosen and 0 or 0.25
end
-- Пока картинка не загрузилась, название видно: иначе на телефоне пустая кнопка (отчёт dot 162)
local function pictureReady(img, key)
	return Theme.setPicture(img, key) and img.IsLoaded ~= false
end

local function refreshSlots()
	local color = rgb(HC[className()].color)
	for _, slot in ipairs(SLOTS) do
		local ui = slotUi[slot]
		local sk, r, v = slotInfo(slot)
		if r <= 0 then
			local locked = Theme.setPicture(ui.icon, "lock")
			layoutSlotIcon(ui, locked, false)
			ui.name.Text = locked and (iconMode and "с " .. HC.unlock[slot] .. " ур." or "откроется на " .. HC.unlock[slot] .. " уровне")
				or iconMode and ("закрыта\nс " .. HC.unlock[slot] .. " ур.")
				or ("закрыта: откроется на " .. HC.unlock[slot] .. " уровне героя")
			ui.name.TextColor3 = Color3.fromRGB(140, 140, 150)
			ui.rank.Text = ""
			ui.stroke.Color = Color3.fromRGB(70, 70, 85)
		elseif not sk then
			layoutSlotIcon(ui, Theme.setPicture(ui.icon, "book"), false)
			ui.name.Text = iconMode and "выбрать" or "выберите вариант"
			ui.name.TextColor3 = Color3.fromRGB(255, 220, 120)
			ui.rank.Text = ""
			ui.stroke.Color = Color3.fromRGB(255, 220, 120)
		else
			layoutSlotIcon(ui, pictureReady(ui.icon, skillIcon(className(), slot, v)), true)
			ui.name.Text = sk.name
			ui.name.TextColor3 = Color3.new(1, 1, 1)
			local stock = player:GetAttribute("Stock_" .. slot)
			ui.rank.Text = stock and ("×" .. stock) or ""
			ui.stroke.Color = color
		end
		local cost = sk and slot ~= "E" and (sk.mana or MANA.cost[slot]) or nil
		-- номер способности виден по клавише в углу, под картинкой важнее цена
		ui.sub.Text = cost and string.format("%d маны", cost) or SLOT_TITLE[slot]
	end
	if refreshBuff then
		refreshBuff()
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
-- Прицел по тому, чем игрок нажал на самом деле: на гибридном планшете есть и мышь, и касание,
-- а курсор мыши после касания стоит где попало
local TOUCH_INPUT = { [Enum.UserInputType.Touch] = true, [Enum.UserInputType.Gamepad1] = true }
local function aimPoint(input)
	-- ввод, который нажал умение (касание кнопки, клавиша); если его нет — последний ввод вообще
	local kind = input and input.UserInputType or UserInputService:GetLastInputType()
	if TOUCH_INPUT[kind] then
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

local function useSlot(slot, input)
	if slot == "E" then
		return -- пассивное, работает само
	end
	local _, r = slotInfo(slot)
	local waiting = workspace:GetAttribute("ClassPickUntil") ~= nil or workspace:GetAttribute("MatchIntro") ~= nil
	if r <= 0 or (waiting and player:GetAttribute("MatchSide") ~= nil) then
		return -- заставка и фаза выбора класса: способности ждут начала боя
	end
	SkillEvent:FireServer("use", slot, aimPoint(input))
end

for _, slot in ipairs(SLOTS) do
	slotUi[slot].button.Activated:Connect(function(input)
		-- палец автоатаки («Удар» зажат и водит камеру) проезжает по умениям — они не срабатывают
		if UiFit.isGestureInput(input) then
			return
		end
		useSlot(slot, input)
	end)
end

UserInputService.InputBegan:Connect(function(input, processed)
	if processed then
		return
	end
	local slot = KEYS[input.KeyCode]
	if slot then
		useSlot(slot, input)
	end
end)

------------------------------------------------------------------
-- Выбор варианта A/B, когда умение открылось
------------------------------------------------------------------
local PICK_W = 3 * 200 + 4 * 8
local pickFrame = make("Frame", {
	Name = "Pick",
	Size = UDim2.fromOffset(PICK_W, 160),
	Position = UDim2.new(0.5, -PICK_W / 2, 0.5, -65),
	BackgroundColor3 = Color3.fromRGB(28, 28, 36),
	BackgroundTransparency = 0.08,
	Visible = false,
}, modal)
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
		Size = UDim2.fromOffset(200, 120),
		Position = UDim2.fromOffset(8 + (i - 1) * 208, 32),
		BackgroundColor3 = Color3.fromRGB(45, 45, 58),
		Text = "",
	}, pickFrame)
	make("UICorner", { CornerRadius = UDim.new(0, 6) }, b)
	local t = make("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -60, 0, 44),
		Position = UDim2.fromOffset(54, 4),
		Font = Enum.Font.GothamBold,
		TextSize = 14,
		TextWrapped = true,
		TextColor3 = Color3.fromRGB(255, 220, 120),
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "",
	}, b)
	local n = make("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -12, 1, -54),
		Position = UDim2.fromOffset(6, 52),
		Font = Enum.Font.Gotham,
		TextSize = 13,
		TextWrapped = true,
		TextColor3 = Color3.fromRGB(220, 220, 230),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		Text = "",
	}, b)
	pickButtons[i] = { button = b, title = t, note = n, icon = Theme.picture(b, "PickIcon", nil, 44, UDim2.fromOffset(5, 4)) }
end
-- Картинка варианта: слева от названия; нет картинки — название во всю ширину
local function pickIcon(ui, key)
	local has = Theme.setPicture(ui.icon, key)
	ui.title.Position = UDim2.fromOffset(has and 54 or 6, 4)
	ui.title.Size = UDim2.new(1, has and -60 or -12, 0, 44)
end
-- Картинка карточки усиления: у усиления способности — сама способность, у остальных — что растёт
local function cardIcon(card, clsId)
	local slot = card.slot or (card.needs and (card.needs.Q and "Q" or "W"))
	if slot then
		return skillIcon(clsId, slot, player:GetAttribute("Skill_" .. slot))
	end
	return card.sword and "sword" or card.reach and "sk_arrow" or card.mana and "mana" or card.hp and "heart"
		or card.stamina and "boot" or "star"
end

-- Окно выбора показывает либо варианты способности, либо карточки усилений
local pickSlot, pickIds = nil, {}
-- Сколько осталось до начала боя в фазе выбора (атрибут ClassPickUntil — время сервера)
local function pickTimer()
	local untilT = workspace:GetAttribute("ClassPickUntil")
	if not untilT or player:GetAttribute("MatchSide") == nil then
		return ""
	end
	return string.format(" · бой через %d с", math.max(0, math.ceil(untilT - workspace:GetServerTimeNow())))
end
local VARIANTS = { "A", "B", "C" }
local function refreshPick()
	pickSlot, pickIds = nil, {}
	-- В начале матча сначала класс: оставить свой или сменить (раньше класс менялся только маленькой
	-- кнопкой в лобби, и все играли магом по умолчанию). На обучении класс не спрашиваем.
	-- открывает сервер (фаза выбора до первой волны; в учебном матче её нет)
	local classStep = player:GetAttribute("ClassOpen") == true and player:GetAttribute("MatchSide") ~= nil and level() == 1
	if classStep then
		pickSlot = "class"
	else
		for _, slot in ipairs(SLOTS) do
			if Levels.rank(slot, level()) > 0 and not player:GetAttribute("Skill_" .. slot) then
				pickSlot = slot
				break
			end
		end
	end
	local cls = HC[className()]
	if pickSlot == "class" then
		pickTitle.Text = "Класс героя на этот матч (сейчас: " .. cls.name .. ")" .. pickTimer()
		for i = 1, 3 do
			local id = HC.order[i]
			local c = id and HC[id]
			pickIds[i] = id
			pickButtons[i].button.Visible = c ~= nil
			if c then
				local w = c.weapon
				local mine = id == className()
				pickButtons[i].title.Text = c.name .. (mine and " ✓" or "")
				pickButtons[i].title.TextColor3 = rgb(c.color)
				pickIcon(pickButtons[i], Theme.ClassIcons[id])
				pickButtons[i].note.Text = string.format("%s\n%s: %s / %s", c.role or c.bonus,
					w and w.ranged and "посох, бьёт издалека" or (c.blade .. ", бьёт вблизи"), c.Q.A.name, c.Q.B.name)
			end
		end
	elseif pickSlot then
		local keyText = (HC.keys[pickSlot] and not isTouch()) and (" (клавиша " .. HC.keys[pickSlot] .. ")") or ""
		pickTitle.Text = PICK_TITLE[pickSlot] .. keyText .. ": выберите одну до конца матча" .. pickTimer()
		for i, v in ipairs(VARIANTS) do
			local sk = cls[pickSlot][v]
			pickIds[i] = sk and v or nil
			pickButtons[i].button.Visible = sk ~= nil
			if sk then
				pickButtons[i].title.Text = sk.name
				pickIcon(pickButtons[i], skillIcon(className(), pickSlot, v))
				pickButtons[i].title.TextColor3 = Color3.fromRGB(255, 220, 120)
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
					pickIcon(pickButtons[i], cardIcon(card, className()))
					pickButtons[i].title.Text = Upgrades.title(card, cls, function(slot)
						return player:GetAttribute("Skill_" .. slot)
					end)
					pickButtons[i].title.TextColor3 = Color3.fromRGB(255, 220, 120)
					pickButtons[i].note.Text = Upgrades.note(card, cls, function(slot)
						return player:GetAttribute("Skill_" .. slot)
					end)
				end
			end
		end
	end
	-- в лобби окно выбора не всплывает само: оно закрывало выбор режима (замечание тестировщика);
	-- выбор появится в начале матча
	-- и ждёт, пока покажут новый уровень: иначе окно закрывало бы весь праздник
	-- и ждёт, пока игрок выбирает решение армии: у того выбора идёт срок (ArmyChoosing ставит DraftUI)
	pickFrame.Visible = next(pickIds) ~= nil and player:GetAttribute("MatchSide") ~= nil
		and (pickSlot == "class" or not XpShow.busy() and not player:GetAttribute("ArmyChoosing"))
end

for i, ui in ipairs(pickButtons) do
	ui.button.Activated:Connect(function()
		local id = pickIds[i]
		if not id then
			return
		end
		if pickSlot == "class" then
			ClassEvent:FireServer(id)
		elseif pickSlot then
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
	Name = "ClassButton",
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
	Name = "ClassWindow",
	Size = UDim2.fromOffset(#HC.order * (CARD_W + 10) + 10, 354),
	Position = UDim2.new(0.5, -(#HC.order * (CARD_W + 10) + 10) / 2, 0.5, -190),
	BackgroundColor3 = Color3.fromRGB(26, 24, 34),
	BackgroundTransparency = 0.05,
	Visible = false,
}, classGui)
make("UICorner", { CornerRadius = UDim.new(0, 8) }, classFrame)
make("UIStroke", { Thickness = 1, Color = Color3.new(1, 1, 1), Transparency = 0.85 }, classFrame) -- тонкая светлая рамка общей темы (Theme)
make("TextLabel", {
	BackgroundTransparency = 1,
	Size = UDim2.new(1, -80, 0, 28),
	Position = UDim2.fromOffset(12, 16),
	Font = Enum.Font.GothamBold,
	TextSize = 17,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextColor3 = Color3.new(1, 1, 1),
	Text = "Класс героя: умения работают против мобов в лесу",
}, classFrame)
local closeButton = make("TextButton", {
	Name = "Close",
	Size = UDim2.fromOffset(60, 56), -- под палец, даже когда окно на телефоне уменьшено
	Position = UDim2.new(1, -64, 0, 2),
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
-- Затемнение под окном: касание мимо окна тоже закрывает его (на телефоне так привычнее)
local classShade = make("TextButton", {
	Name = "ClassShade",
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = Color3.new(0, 0, 0),
	BackgroundTransparency = 0.5,
	Text = "",
	AutoButtonColor = false,
	Visible = false,
	ZIndex = 0,
}, classGui) -- в одном слое с окном класса: под окном, но поверх лобби
classShade.Activated:Connect(function()
	classFrame.Visible = false
end)
classFrame:GetPropertyChangedSignal("Visible"):Connect(function()
	classShade.Visible = classFrame.Visible
end)

-- карточки классов: на компьютере три в ряд, на маленьком экране — лента, которую листают вбок
local classList = make("ScrollingFrame", {
	Name = "ClassCards",
	Position = UDim2.fromOffset(0, 60),
	Size = UDim2.new(1, 0, 1, -62),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 6,
	ScrollingDirection = Enum.ScrollingDirection.X,
	CanvasSize = UDim2.new(),
}, classFrame)
local classCards = {}
local classCardFrames, classCardTexts, classBodies = {}, {}, {}
for i, id in ipairs(HC.order) do
	local c = HC[id]
	local card = make("TextButton", {
		Size = UDim2.fromOffset(CARD_W, 284),
		Position = UDim2.fromOffset(10 + (i - 1) * (CARD_W + 10), 2), -- лента ниже кнопки закрытия
		BackgroundColor3 = Color3.fromRGB(40, 38, 52),
		Text = "",
	}, classList)
	make("UICorner", { CornerRadius = UDim.new(0, 6) }, card)
	local stroke = make("UIStroke", { Thickness = 2, Color = rgb(c.color) }, card)
	-- картинка класса слева от названия, описание под ними
	local pictured = Theme.picture(card, "ClassIcon", Theme.ClassIcons[id], 44, UDim2.fromOffset(6, 4)).Visible
	local headH = pictured and 44 or 22
	make("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, pictured and -62 or -12, 0, headH),
		Position = UDim2.fromOffset(pictured and 56 or 6, 4),
		TextWrapped = true,
		Font = Enum.Font.GothamBold,
		TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = rgb(c.color),
		Text = c.name,
	}, card)
	local w = c.weapon
	local lines = {
		c.stat .. ": " .. c.bonus,
		w and w.ranged and ("Оружие: " .. string.lower(w.name) .. ", до " .. w.reach .. " стадов, по " .. w.targets .. " врагам, третий удар по " .. w.finisherTargets) or ("Оружие: " .. c.blade .. ", бьёт вблизи"),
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
		local slotName = HC.keys[slot] and (isTouch() and SLOT_TITLE[slot] or ("Клавиша " .. HC.keys[slot])) or "Пассивная"
		table.insert(lines, slotName .. ": " .. table.concat(names, " / "))
	end
	classCardFrames[i] = card
	classCardTexts[i] = make("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -12, 1, -headH - 10),
		Position = UDim2.fromOffset(6, headH + 6),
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
	-- класс выбирают перед боем: кнопка видна, только пока открыта панель «Перед боем» (DraftUI,
	-- своя метка LobbyPanel: герой в круге режима или группа ждёт «Готов»)
	local panel = player:GetAttribute("LobbyPanel")
	classButton.Visible = not inMatch and (panel == "zone" or panel == "party")
	if not classButton.Visible then
		classFrame.Visible = false
	end
	classButton.Text = "Класс: " .. c.name -- коротко, чтобы рядом поместилась иконка класса
	classButton.TextColor3 = rgb(c.color)
	classButton:SetAttribute("SignIcon", Theme.ClassIcons[className()])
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
-- Маленький экран телефона: окна выбора целиком на экране, панель умений меньше и прижата
-- к правому краю над кнопками боя (полоска опыта под ней), кнопка класса между матчами внизу по центру
------------------------------------------------------------------
-- маленький экран: окно во весь экран без уменьшения, карточки шире и буквы 14, соседняя карточка
-- выглядывает справа — видно, что ленту можно листать (раньше буквы были около 9, отчёт dot 110)
UiFit.onResize(classGui, function()
	local small = UiFit.compact(classGui)
	local a = UiFit.area(classGui)
	local full = #HC.order * (CARD_W + 10) + 10
	local w = small and math.min(full, a.X - 2 * UiFit.MARGIN) or full
	local h = small and math.min(354, a.Y - 2 * UiFit.MARGIN) or 354
	local cw = small and w < full and math.min(380, w - 60) or CARD_W
	classFrame.Size = UDim2.fromOffset(w, h)
	classList.CanvasSize = UDim2.fromOffset(#HC.order * (cw + 10) + 10, 0)
	for i, card in ipairs(classCardFrames) do
		card.Size = UDim2.fromOffset(cw, h - 70)
		card.Position = UDim2.fromOffset(10 + (i - 1) * (cw + 10), 2)
		local body = classCardTexts[i]
		body.TextSize = small and 14 or 13
		classBodies[i] = classBodies[i] or body.Text
		body.Text = small and (string.gsub(classBodies[i], "\n\n", "\n")) or classBodies[i] -- на низком экране без пустой строки
	end
end)
UiFit.fit(classFrame)
-- закрытие окна класса не мельче 46 пикселей на экране, как бы ни уменьшилось окно
do
	local scale = classFrame:FindFirstChildOfClass("UIScale")
	local function keepFinger()
		local k = scale and scale.Scale or 1
		local side = math.max(56, 46 / math.max(k, 0.1))
		closeButton.AnchorPoint = Vector2.new(1, 0)
		closeButton.ZIndex = 3 -- поверх карточек, если заходит на их угол
		closeButton.Position = UDim2.new(1, -4, 0, 2)
		closeButton.Size = UDim2.fromOffset(math.max(60, side), side)
	end
	keepFinger()
	if scale then
		scale:GetPropertyChangedSignal("Scale"):Connect(keepFinger)
	end
end
UiFit.fit(pickFrame, { y = 0.45 })
-- Значок пассивного умения (E) на сенсорном экране: маленький квадрат справа от мини-карты.
-- Тап — подсказка с названием на 3 секунды. Пока умение закрыто или герой за пушкой — значка нет.
local BUFF = 32
local buff = make("TextButton", {
	Name = "PassiveBuff",
	Size = UDim2.fromOffset(BUFF, BUFF),
	BackgroundColor3 = Color3.fromRGB(30, 30, 38),
	BackgroundTransparency = 0.15,
	AutoButtonColor = false,
	Font = Enum.Font.GothamBlack,
	TextScaled = true,
	TextColor3 = Color3.new(1, 1, 1),
	TextStrokeTransparency = 0.5,
	Text = "",
	Visible = false,
}, gui)
make("UICorner", { CornerRadius = UDim.new(0, 6) }, buff)
make("UIPadding", { PaddingTop = UDim.new(0, 5), PaddingBottom = UDim.new(0, 5), PaddingLeft = UDim.new(0, 3), PaddingRight = UDim.new(0, 3) }, buff)
local buffStroke = make("UIStroke", { Thickness = 2, Color = Color3.fromRGB(90, 90, 110) }, buff)
local buffTip = make("TextLabel", {
	Name = "PassiveTip",
	Size = UDim2.fromOffset(190, BUFF),
	Position = UDim2.new(1, 6, 0, 0),
	BackgroundColor3 = Color3.fromRGB(25, 25, 30),
	BackgroundTransparency = 0.2,
	Font = Enum.Font.GothamBold,
	TextSize = 12,
	TextWrapped = true,
	TextColor3 = Color3.new(1, 1, 1),
	Text = "",
	Visible = false,
}, buff)
make("UICorner", { CornerRadius = UDim.new(0, 6) }, buffTip)

-- «Кровавая жажда» → «КЖ», одно слово → две первые буквы
local function initials(text)
	local out = {}
	for word in string.gmatch(text, "[^%s%-]+") do
		local first = utf8.offset(word, 2)
		table.insert(out, first and string.sub(word, 1, first - 1) or word)
		if #out == 2 then
			break
		end
	end
	if #out == 1 then
		local w = string.match(text, "[^%s%-]+") or ""
		local third = utf8.offset(w, 3)
		return third and string.sub(w, 1, third - 1) or w
	end
	return table.concat(out)
end

local buffIcon = Theme.picture(buff, "BuffIcon", nil, 0, UDim2.fromScale(0.5, 0.5), { Size = UDim2.fromScale(1.3, 1.4), AnchorPoint = Vector2.new(0.5, 0.5) })
local tipToken = 0
refreshBuff = function()
	local sk, r, v = slotInfo("E")
	local pictured = pictureReady(buffIcon, sk and skillIcon(className(), "E", v) or nil)
	buff.Visible = iconMode and r > 0 and player:GetAttribute("Gunner") == nil
	if sk then
		buff.Text = pictured and "" or initials(sk.name)
		buff.TextColor3 = Color3.new(1, 1, 1)
		buffStroke.Color = rgb(HC[className()].color)
		buffTip.Text = "Пассивное, ранг " .. r .. ": " .. sk.name
	else
		buff.Text = "?"
		buff.TextColor3 = Color3.fromRGB(255, 220, 120)
		buffStroke.Color = Color3.fromRGB(255, 220, 120)
		buffTip.Text = "Пассивное умение: выберите вариант"
	end
end
-- значок маленький, чтобы не закрывать бой, а палец попадает в прозрачное поле 44×44 вокруг него
local buffTap = make("TextButton", {
	Name = "Tap",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(44, 44),
	BackgroundTransparency = 1,
	Text = "",
	ZIndex = 2,
}, buff)
buffTap.Activated:Connect(function()
	tipToken += 1
	local token = tipToken
	buffTip.Visible = not buffTip.Visible
	task.delay(3, function()
		if tipToken == token then
			buffTip.Visible = false
		end
	end)
end)
player:GetAttributeChangedSignal("Gunner"):Connect(refreshBuff)
buffIcon:GetPropertyChangedSignal("IsLoaded"):Connect(refreshBuff)
for _, ui in pairs(slotUi) do
	ui.icon:GetPropertyChangedSignal("IsLoaded"):Connect(refreshSlots)
end

-- Иконки Q и W столбиком (Q над W) или обычные ячейки 96 с подписью в ряд
local function slotShape(icon)
	local side = icon and UiFit.skillColumn(gui).side or SLOT_W
	local gap = icon and UiFit.SKILL_GAP or SLOT_GAP
	for i, slot in ipairs(SLOTS) do
		local ui = slotUi[slot]
		ui.button.Size = UDim2.fromOffset(side, side)
		ui.button.Position = icon and UDim2.fromOffset(0, (i - 1) * (side + gap)) or UDim2.fromOffset((i - 1) * (side + gap), 0)
		ui.button.Visible = not (icon and slot == "E")
		ui.sub.Visible = not icon
		ui.key.Text = icon and "" or (HC.keys[slot] or "") -- на телефоне клавиш нет, жмут саму кнопку
		ui.name.TextScaled = icon
	end
	bar.Size = icon and UDim2.fromOffset(side, 2 * side + gap) or UDim2.fromOffset(BAR_W, 96)
end

UiFit.onResize(gui, function()
	local touch = isTouch()
	healthText.TextScaled = touch -- на телефоне числа во всю высоту полосы
	-- кнопка класса (между матчами): на телефоне в нижнем ряду лобби (UiFit.lobbyRow), на планшете внизу
	-- по центру 260×44 под палец, на компьютере над панелью умений
	local row = UiFit.lobbyRow(gui)
	classButton.AnchorPoint = Vector2.zero
	classButton.TextWrapped = row ~= nil -- в ряду телефона место уже: «Класс: …» в две строки
	if row then
		classButton.Position, classButton.Size = row.class.position, row.class.size
	elseif touch then
		-- по центру, но правее «Коллекции» (кончается на x 340): на узком планшете они ложились друг на друга
		local left = math.max((UiFit.area(gui).X - 260) / 2, 348)
		classButton.Position, classButton.Size = UDim2.new(0, left, 1, -52), UDim2.fromOffset(260, 44)
	else
		classButton.Position, classButton.Size = at(-160), UDim2.fromOffset(BAR_W, 26)
	end
	iconMode = touch
	manaIcon.Size = touch and UDim2.fromOffset(20, 20) or UDim2.fromOffset(24, 24) -- полоса телефона тонкая
	for _, cell in ipairs(healthCells) do
		cell.Visible = touch
	end
	manaText.Visible = not touch -- на телефоне полоса узкая, без надписи
	slotShape(touch)
	UiFit.scaleTo(bar, 1)
	UiFit.scaleTo(levelFrame, 1)
	if not touch then
		bar.AnchorPoint, levelFrame.AnchorPoint = Vector2.zero, Vector2.zero
		levelFrame.Position, bar.Position = at(-128), at(-102)
		levelFrame.Size, levelText.TextSize = UDim2.fromOffset(BAR_W, 22), 13
		levelIcon.Size = UDim2.fromOffset(26, 26)
		refreshLevel()
		manaFrame.AnchorPoint, manaFrame.Position = Vector2.zero, at(-146)
		manaFrame.Size = UDim2.fromOffset(BAR_W, 14)
		healthFrame.AnchorPoint, healthFrame.Position = Vector2.zero, at(-170)
		healthFrame.Size = UDim2.fromOffset(BAR_W, 20)
		healthText.TextSize = 13
		refreshSlots()
		return
	end
	-- Сенсорный экран: Q над W столбиком слева от «Удара», W напротив него — тот же большой палец,
	-- а герой посередине экрана остаётся открытым
	local col = UiFit.skillColumn(gui)
	bar.AnchorPoint = Vector2.new(1, 1)
	bar.Position = UDim2.new(1, col.right, 1, col.bottom)
	-- значок пассивного: на телефоне в верхней полосе под панелью армии, рядом с мини-картой (UiFit.phoneTop);
	-- на планшете справа от мини-карты (240×126 в точке 8,120) по её нижнему краю
	local compact = UiFit.compact(gui)
	if compact then
		local top = UiFit.phoneTop(gui)
		buff.Position = UDim2.fromOffset(top.buff.x, top.buff.y)
		buff.Size = UDim2.fromOffset(top.buff.size, top.buff.size)
	else
		buff.Position = UDim2.fromOffset(252, 120 + 126 - BUFF)
		buff.Size = UDim2.fromOffset(BUFF, BUFF)
	end
	-- мана на сенсорном экране: тонкая полоса прямо под столбиком умений
	manaFrame.AnchorPoint = Vector2.new(1, 0)
	manaFrame.Size = UDim2.fromOffset(col.side, 10)
	manaFrame.Position = UDim2.new(1, col.right, 1, col.bottom + 4)
	-- здоровье на сенсорном экране: широкая полоса внизу справа, под маной и «Ударом», от левого края
	-- столбика умений до правого края «Удара» (правее — прыжок); на неё смотрят в бою, поэтому крупнее маны
	local attack = UiFit.touchLayout(gui).HeroAttack
	local left = col.right - col.side - 8
	healthFrame.AnchorPoint = Vector2.new(0, 1)
	healthFrame.Size = UDim2.fromOffset(attack.x + attack.size - left, 22)
	healthFrame.Position = UDim2.new(1, left, 1, -10)
	-- полоска опыта: на телефоне тонкая, сразу над здоровьем и той же ширины (только в матче);
	-- на планшете — над «Зельем»
	local thin = thinLevel()
	levelIcon.Size = thin and UDim2.fromOffset(20, 20) or UDim2.fromOffset(26, 26)
	levelText.TextSize = thin and 11 or 13
	if thin then
		levelFrame.AnchorPoint = Vector2.new(0, 1)
		levelFrame.Size = UDim2.fromOffset(healthFrame.Size.X.Offset, 14)
		levelFrame.Position = UDim2.new(1, left, 1, -36)
	else
		levelFrame.AnchorPoint = Vector2.new(1, 1)
		levelFrame.Size = UDim2.fromOffset(BAR_W, 22)
		levelFrame.Position = UDim2.new(1, -12, 1, UiFit.touchLayout(gui).HeroPotion.y - 10)
	end
	refreshLevel()
	refreshSlots()
	refreshHealth()
end)

-- Телефон в лобби: правый столбик рамки лобби (выбор режима и кнопки боя) лежит там же, где умения,
-- мана и здоровье. Пока рамка лобби на экране (DraftUI LobbyBox), они спрятаны; на своей базе,
-- в испытаниях и в матче рамки нет, и они видны.
do
	local function watchLobby(lobbyBox)
		local function apply()
			-- в самом лобби (не в матче, не на своей базе и не на Арене) умения не нужны: экран чистый
			local inLobby = player:GetAttribute("MatchSide") == nil and player:GetAttribute("InHomeBase") == nil
				and player:GetAttribute("InTrials") == nil
			local hide = lobbyBox.Visible or inLobby
			lobbyHides = hide
			bar.Visible = not hide
			manaFrame.Visible = not hide
			refreshHealth()
		end
		lobbyBox:GetPropertyChangedSignal("Visible"):Connect(apply)
		for _, attr in ipairs({ "MatchSide", "InHomeBase", "InTrials" }) do
			player:GetAttributeChangedSignal(attr):Connect(apply)
		end
		apply()
	end
	task.spawn(function()
		local battleUi = player:WaitForChild("PlayerGui"):WaitForChild("BattleUI", 30)
		local lobbyBox = battleUi and battleUi:WaitForChild("LobbyBox", 30)
		if lobbyBox then
			watchLobby(lobbyBox)
		end
	end)
end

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

for _, attr in ipairs({ "LobbyPanel", "XP", "HeroLevel", "HeroClass", "MatchSide", "Skill_Q", "Skill_W", "Skill_E", "Cards", "Stock_Q", "Stock_W", "ClassOpen" }) do
	player:GetAttributeChangedSignal(attr):Connect(refreshAll)
end
refreshAll()
-- опыт есть только в матче: в лобби, на своей базе и на Арене полоски нет
local function showLevel()
	levelFrame.Visible = player:GetAttribute("MatchSide") ~= nil
end
player:GetAttributeChangedSignal("MatchSide"):Connect(showLevel)
showLevel()
XpShow.on("bar", refreshLevel)
XpShow.on("free", refreshPick)
XpShow.on("reset", refreshPick)
-- таймер фазы выбора: заголовок окна обновляется раз в полсекунды, пока фаза идёт
workspace:GetAttributeChangedSignal("ClassPickUntil"):Connect(refreshPick)
player:GetAttributeChangedSignal("ArmyChoosing"):Connect(refreshPick)
task.spawn(function()
	while true do
		task.wait(0.5)
		if workspace:GetAttribute("ClassPickUntil") ~= nil and pickFrame.Visible then
			refreshPick()
		end
	end
end)
