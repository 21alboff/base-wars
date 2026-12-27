-- LocalScript "SkillsUI" -> StarterPlayerScripts.Client
-- Уровень героя и умения класса.
--  * Шар уровня (LevelOrb): жидкость поднимается с опытом, в центре уровень и опыт дробью.
--  * Панель способностей: первая (клавиша Q), вторая (F) и пассивная. На телефоне по способности
--    можно просто нажать. Пока способность перезаряжается, видны секунды.
--  * Прокачка (просьба ilias 24.12): новый уровень окна не открывает, шар сияет и ждёт. Нажали на шар — светятся
--    способности, которые можно прокачать; нажали на способность — окно с описанием и живым показом
--    (UpgradeWindow), «Прокачать» или «Отменить». Новая способность — выбор варианта до конца матча,
--    на 2, 4, 6–10 уровне — одно из трёх усилений. Опыт копится и без этого, бой не останавливается.
--    Само окно открывается только в начале матча: там выбирают класс и первую способность.
--  * Вне матча — кнопка «Класс»: выбор из трёх классов.
-- Всё проверяет и применяет сервер (Server.Heroes, Server.Heroes.Skills); здесь только показ и нажатия.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local GuiService = game:GetService("GuiService")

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

local SLOTS = { "Q", "W", "R", "E" } -- R — ультимейт: стоит перед пассивной
local KEYS = {
	[Enum.KeyCode.Q] = "Q",
	[Enum.KeyCode.F] = "W",
	[Enum.KeyCode.R] = "R",
	[Enum.KeyCode.ButtonL2] = "R",
	[Enum.KeyCode.ButtonL1] = "Q",
	[Enum.KeyCode.ButtonR1] = "W",
}
local PICK_TITLE = { Q = "Первая способность", W = "Вторая способность", R = "Ультимейт", E = "Пассивная способность" }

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
local CooldownDial = require(script.Parent:WaitForChild("CooldownDial"))
local HealthJuice = require(script.Parent:WaitForChild("HealthJuice")) -- плавный спад, белый кусок, дрожь, искры лечения
local XpShow = require(script.Parent:WaitForChild("XpShow")) -- опыт с задержкой: ждёт шарики и праздник уровня
local LiteMode = require(script.Parent:WaitForChild("LiteMode"))
local ArcBar = require(script.Parent:WaitForChild("ArcBar")) -- полоска дугой
local LevelOrb = require(script.Parent:WaitForChild("LevelOrb")) -- круг уровня с дугой опыта
local UpgradeWindow = require(script.Parent:WaitForChild("UpgradeWindow")) -- окно уточнения прокачки
local SkillFilm = require(script.Parent:WaitForChild("SkillFilm")) -- живой показ способности
-- Окна выбора (умение A/B, класс героя) — в отдельном слое поверх всего интерфейса, в том числе
-- кнопок боя в лобби (BattleUI с DisplayOrder 2): иначе кнопки ложились поверх карточек
local modal = make("ScreenGui", { Name = "SkillsModal", ResetOnSpawn = false, DisplayOrder = 3 }, player:WaitForChild("PlayerGui"))

------------------------------------------------------------------
-- Шар уровня
------------------------------------------------------------------
local HERO = UiFit.HERO -- размеры единой панели героя (компьютер)
local BAR_W = HERO.barW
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

local orb = LevelOrb.new(gui, Theme)
local levelFrame = orb.frame
XpShow.frame, XpShow.tip = levelFrame, orb.tip

-- Подложка единой панели героя (компьютер): круг уровня, здоровье, мана, способности, за чертой Рог и зелье (HornUI)
local panel = make("Frame", { Name = "HeroPanel", BackgroundColor3 = Color3.fromRGB(11, 15, 18), BackgroundTransparency = 0.5, BorderSizePixel = 0, ZIndex = 0, Visible = false }, gui)
panel:SetAttribute("ThemeRole", "deco")
make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, panel)
local divider = make("Frame", { Name = "Divider", BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.8, BorderSizePixel = 0, ZIndex = 0, Visible = false }, gui)
divider:SetAttribute("ThemeRole", "deco")

-- Здоровье героя: тонкая полоса, число справа от неё
local TRACK, TRACK_T = Color3.new(1, 1, 1), 0.84 -- пустая часть полос
local function pill(o)
	make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, o)
	return o
end
local function barFrame(name)
	local f = make("Frame", { Name = name, Size = UDim2.fromOffset(BAR_W, 10), BackgroundTransparency = 1 }, gui)
	f:SetAttribute("ThemeRole", "deco")
	local line = pill(make("Frame", { Name = "Line", Size = UDim2.fromScale(1, 1), BackgroundColor3 = TRACK, BackgroundTransparency = TRACK_T, BorderSizePixel = 0 }, f))
	line:SetAttribute("ThemeRole", "deco")
	return f, line
end
local function part(name, line)
	local f = pill(make("Frame", { Name = name, Size = UDim2.fromScale(1, 1), BorderSizePixel = 0 }, line))
	f:SetAttribute("ThemeRole", "deco") -- тема полосы не перекрашивает
	return f
end
local healthFrame, healthLine = barFrame("Health")
local healthTrail = part("Chunk", healthLine) -- белый кусок потерянного здоровья
local healthFill = part("Now", healthLine)
healthFill.BackgroundColor3 = Color3.fromRGB(95, 216, 132)
-- На сенсорном экране здоровье и мана — дуги вокруг «Удара»: полос на экране нет, палец рядом
local DARK_TRACK = Color3.fromRGB(10, 12, 16)
local healthArc = ArcBar.new(healthFrame, { parts = 40, track = 0.5, trackColor = DARK_TRACK, color = function()
	return healthFill.BackgroundColor3
end })
-- число у полосы: справа, вне её
local function barNumber(parent, size)
	return make("TextLabel", {
		Name = "Value",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(1, 8, 0.5, 0),
		Size = UDim2.fromOffset(46, 16),
		Font = Enum.Font.GothamBold,
		TextSize = size,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Color3.new(1, 1, 1),
		TextStrokeTransparency = 0.6,
		Text = "",
		ZIndex = 3,
	}, parent)
end
local healthText = barNumber(healthFrame, 15)
-- Значков сердца и капли у полос нет: ilias попросил убрать (27.12.2026)
-- число бежит вместе с полоской
local function writeHealth(share)
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if not hum then
		return
	end
	local text = tostring(math.ceil(share * math.max(1, hum.MaxHealth) - 0.01))
	if healthText.Text ~= text then
		healthText.Text = text
	end
end
local arcColor = nil
local healthJuice
healthJuice = HealthJuice.new({ frame = healthFrame, fill = healthFill, trail = healthTrail, sparks = healthLine, shake = 4, onShow = function(share)
	writeHealth(share)
	if healthArc.frame.Visible then
		healthArc.set(share, healthJuice and healthJuice.bar.chunk or share)
		if arcColor ~= healthFill.BackgroundColor3 then -- цвет по остатку и вспышка удара
			arcColor = healthFill.BackgroundColor3
			healthArc.repaint()
		end
	end
end })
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

-- Мана мага или души Повелителя мёртвых: совсем тонкая полоса под здоровьем. У Лиходея запаса нет, полосы тоже.
-- Души считают поштучно, поэтому у них рядом число; у маны хватает полосы.
local manaFrame, manaLine = barFrame("Mana")
local manaFill = part("Now", manaLine)
manaFill.BackgroundColor3 = Color3.fromRGB(76, 201, 255)
local manaArc = ArcBar.new(manaFrame, { parts = 40, track = 0.65, trackColor = DARK_TRACK, color = function()
	return manaFill.BackgroundColor3
end })
local manaText = barNumber(manaFrame, 12)

local function manaNow()
	local class = player:GetAttribute("HeroClass")
	local max = player:GetAttribute("MaxMana") or Levels.maxResource(class, player:GetAttribute("HeroLevel") or 1)
	local start = Levels.resource(class) == "souls" and Config.Hero.souls.start or max
	return player:GetAttribute("Mana") or math.min(start, max), max
end

local RESOURCE = {
	mana = { name = "Мана", short = "мана", color = Color3.fromRGB(76, 201, 255), shade = Color3.fromRGB(20, 40, 120) },
	souls = { name = "Души", short = "души", color = Color3.fromRGB(201, 139, 255), shade = Color3.fromRGB(70, 30, 90) },
}

local placeBars -- места полос: без маны здоровье стоит посередине (ниже, у раскладки)
local function refreshMana()
	local mana, max = manaNow()
	manaFill.Size = UDim2.fromScale(math.clamp(mana / math.max(max, 1), 0, 1), 1)
	local kind = RESOURCE[Levels.resource(player:GetAttribute("HeroClass"))]
	manaFrame.Visible = kind ~= nil and not lobbyHides
	if kind then
		if manaFill.BackgroundColor3 ~= kind.color then
			manaFill.BackgroundColor3 = kind.color
			manaArc.repaint()
		end
		manaText.Visible = kind == RESOURCE.souls
		manaText.TextColor3 = kind.color:Lerp(Color3.new(1, 1, 1), 0.5)
		manaText.Text = tostring(math.floor(mana))
	end
	manaArc.set(math.clamp(mana / math.max(max, 1), 0, 1))
	if placeBars then
		placeBars()
	end
end
player:GetAttributeChangedSignal("HeroClass"):Connect(refreshMana)
player:GetAttributeChangedSignal("Mana"):Connect(refreshMana)
player:GetAttributeChangedSignal("MaxMana"):Connect(refreshMana)
refreshMana()

local pendingCount = 0 -- сколько усилений ждёт игрока (считает refreshPick)
local lit = false -- способности подсвечены: нажатие на них открывает окно прокачки
local function refreshLevel()
	local _, _, _, cur, need = XpShow.bar()
	orb.write(XpShow.level(), cur, need, pendingCount)
end
RunService.RenderStepped:Connect(function()
	if levelFrame.Visible then
		local fill, lead, beat = XpShow.bar()
		orb.step(os.clock(), { fill = fill, lead = lead, beat = beat, color = rgb(HC[className()].color), count = pendingCount, lit = lit, calm = LiteMode.isOn() })
	end
end)

------------------------------------------------------------------
-- Панель умений
------------------------------------------------------------------
local bar = make("Frame", {
	Name = "Skills",
	BackgroundTransparency = 1,
}, gui)

local slotUi = {}
for _, slot in ipairs(SLOTS) do
	local button = make("TextButton", {
		Name = "Slot_" .. slot, -- обучение подсвечивает кнопку способности на телефоне
		Size = UDim2.fromOffset(HERO.icon, HERO.icon), -- место и размер задаёт slotShape
		BackgroundColor3 = Color3.new(1, 1, 1), -- на компьютере круг чуть светлее подложки, на телефоне тёмный (slotShape)
		BackgroundTransparency = 0.91,
		AutoButtonColor = slot ~= "E",
		Text = "",
	}, bar)
	button:SetAttribute("NoTheme", true) -- тема рисует прямоугольные кнопки, круглую иконку оформляем сами
	make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, button)
	local stroke = make("UIStroke", { ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Thickness = 1.5, Color = Color3.new(1, 1, 1), Transparency = 1 }, button)
	-- клавиша и заряды — белые метки на краю иконки: середину занимает откат. Название и цена — под курсором
	local function badge(props)
		local label = make("TextLabel", {
			BackgroundColor3 = Color3.new(1, 1, 1),
			BorderSizePixel = 0,
			Font = Enum.Font.GothamBlack,
			TextSize = 12,
			TextColor3 = Color3.fromRGB(20, 32, 28),
			Text = "",
			ZIndex = 5,
		}, button)
		label:SetAttribute("ThemeRole", "deco")
		make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, label)
		for k, v in pairs(props) do
			label[k] = v
		end
		return label
	end
	local key = badge({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(20, 16),
		Position = UDim2.fromScale(0.5, 1),
		Text = isTouch() and "" or (HC.keys[slot] or ""), -- на телефоне клавиш нет, жмут саму кнопку
	})
	local rank = badge({
		Size = UDim2.fromOffset(24, 18),
		Position = UDim2.new(1, -19, 0, -3),
		Visible = false,
	})
	local name = make("TextLabel", {
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		TextSize = 12,
		TextWrapped = true,
		TextColor3 = Color3.new(1, 1, 1),
		TextStrokeTransparency = 0.3,
		Text = "",
		ZIndex = 2,
	}, button)
	make("UITextSizeConstraint", { MaxTextSize = 13, MinTextSize = 7 }, name) -- для иконки на телефоне
	-- картинка способности: главное на кнопке, название мелко под ней (на телефоне без названия)
	local icon = Theme.picture(button, "SkillIcon", nil, 48)
	local dial = CooldownDial.new(button, 16)
	slotUi[slot] = { button = button, stroke = stroke, key = key, rank = rank, name = name, icon = icon, dial = dial }
end

-- Что сейчас в слоте: настройки навыка, ранг, выбранный вариант
local function slotInfo(slot)
	local cls = className()
	local r = Levels.rank(slot, level())
	local v = player:GetAttribute("Skill_" .. slot)
	local sk = v and Levels.skill(cls, slot, v)
	return sk, r, v
end

-- Телефон и планшет: Q и W — круглые иконки слева от «Удара», пассивное E — значок бафа у мини-карты
local iconMode = false
local refreshBuff -- задаётся ниже, у значка бафа

-- Картинка способности слота: своя у каждого варианта; закрыта — замок
local function skillIcon(cls, slot, v)
	local c = Theme.SkillIcons[cls]
	return c and c[slot] and c[slot][v] or nil
end
-- Место картинки и надписи на кнопке. Без картинки надпись занимает всю кнопку.
local function layoutSlotIcon(ui, hasIcon, chosen)
	local side = ui.button.Size.X.Offset
	-- картинка чуть меньше круга, чтобы её углы не вылезали за край
	local s = math.floor(side * (chosen and 0.76 or 0.5))
	ui.icon.Size = UDim2.fromOffset(s, s)
	-- у закрытой и невыбранной короткая надпись внизу круга, картинка над ней; у выбранной название под курсором
	ui.icon.Position = UDim2.fromOffset((side - s) / 2, chosen and (side - s) / 2 or 4)
	ui.name.Visible = not (hasIcon and chosen)
	ui.name.Size = hasIcon and UDim2.new(0.9, 0, 0, 16) or UDim2.fromScale(0.8, 0.6)
	ui.name.Position = hasIcon and UDim2.new(0.05, 0, 1, -24) or UDim2.fromScale(0.1, 0.2)
	ui.icon.ImageTransparency = chosen and 0 or 0.35
end
-- Пока картинка не загрузилась, название видно: иначе на телефоне пустая кнопка (отчёт dot 162)
local function pictureReady(img, key)
	return Theme.setPicture(img, key) and img.IsLoaded ~= false
end

local function hasSlot(slot)
	return HC[className()][slot] ~= nil -- ультимейт есть пока не у всех классов
end
local slotShape -- места кнопок в ряду, ниже

-- «Арумагус»: пока маг в облике, на кнопках Q, F и R способности сгустка
local function formNow()
	local untilT = player:GetAttribute("FormUntil")
	return untilT and untilT > workspace:GetServerTimeNow() and HC.mage.R.B.form or nil
end

local function refreshSlots()
	local form = formNow()
	slotShape(iconMode)
	for _, slot in ipairs(SLOTS) do
		if not hasSlot(slot) then
			continue
		end
		local ui = slotUi[slot]
		local sk, r, v = slotInfo(slot)
		if form and form[slot] then
			layoutSlotIcon(ui, pictureReady(ui.icon, skillIcon("mage", "form", slot)), true)
			ui.name.Text = form[slot].name
			ui.name.TextColor3 = Color3.new(1, 1, 1)
			ui.rank.Text = ""
			ui.stroke.Color, ui.stroke.Transparency = Color3.fromRGB(235, 130, 255), 0
		elseif r <= 0 then
			local locked = Theme.setPicture(ui.icon, "lock")
			layoutSlotIcon(ui, locked, false)
			ui.name.Text = locked and (HC.unlock[slot] .. " ур.") or ("закрыта\nс " .. HC.unlock[slot] .. " ур.")
			ui.name.TextColor3 = Color3.fromRGB(200, 204, 210)
			ui.rank.Text = ""
			ui.stroke.Transparency = 1
		elseif not sk then
			layoutSlotIcon(ui, Theme.setPicture(ui.icon, "book"), false)
			ui.name.Text = "выбрать"
			ui.name.TextColor3 = Color3.fromRGB(255, 220, 120)
			ui.rank.Text = ""
			ui.stroke.Color, ui.stroke.Transparency = Color3.fromRGB(255, 220, 120), 0
		else
			layoutSlotIcon(ui, pictureReady(ui.icon, skillIcon(className(), slot, v)), true)
			ui.name.Text = sk.name
			ui.name.TextColor3 = Color3.new(1, 1, 1)
			local stock = player:GetAttribute("Stock_" .. slot)
			ui.rank.Text = stock and ("×" .. stock) or ""
			ui.stroke.Transparency = 1 -- обводки нет: круг и так отделён от поля (просьба ilias: меньше лишнего)
		end
		ui.rank.Visible = ui.rank.Text ~= ""
		-- подпись под курсором: название и цена
		local cost = not (form and form[slot]) and sk and slot ~= "E" and Levels.costText(className(), slot) or nil
		ui.tip = r <= 0 and "Откроется на " .. HC.unlock[slot] .. " уровне" or ui.name.Text .. (cost and "  ·  " .. cost or "")
	end
	if refreshBuff then
		refreshBuff()
	end
end

-- Перезарядка: сервер пишет в CD_<слот> момент, когда навык снова готов (серверное время)
RunService.RenderStepped:Connect(function()
	local now = workspace:GetServerTimeNow()
	local form = formNow()
	for _, slot in ipairs(SLOTS) do
		local ui = slotUi[slot]
		if form and form[slot] then
			local ready = player:GetAttribute("CD_Form" .. slot)
			if ready and ready > now then
				ui.dial.wait(ready, now, form[slot].cooldown)
			else
				ui.dial.set(0)
			end
			continue
		end
		local readyAt = player:GetAttribute("CD_" .. slot)
		local left = readyAt and readyAt - now or 0
		local stock = player:GetAttribute("Stock_" .. slot)
		if stock and stock > 0 then
			left = 0 -- заряд есть: способность готова, следующий копится
		end
		local skNow = slot ~= "E" and slotInfo(slot)
		local cost = skNow and Levels.skillCost(className(), slot) or 0
		local short = cost > 0 and manaNow() < cost
		if left <= 0 and short then
			-- перезарядка прошла, но маны или душ не хватает: цветная тень и надпись
			local kind = RESOURCE[Levels.resource(className())]
			ui.dial.set(1, kind.short, kind.shade)
		elseif left > 0 then
			local sk, r = slotInfo(slot)
			ui.dial.wait(readyAt, now, sk and sk.cooldown and Levels.byRank(sk.cooldown, r))
		else
			ui.dial.set(0)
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

local openPick -- открыть окно выбора способности слота (ниже)
local openLit -- пока способности подсвечены, их клавиша открывает окно прокачки (ниже)
local function useSlot(slot, input)
	if player:GetAttribute("MatchSide") == nil then
		return -- вне матча способностей нет (сервер запрос тоже не примет)
	end
	if openLit and openLit(slot) then
		return
	end
	if slot == "E" then
		return -- пассивное, работает само
	end
	local _, r, v = slotInfo(slot)
	if slot == "R" and hasSlot("R") and r > 0 and not v and openPick then
		openPick(slot) -- ультимейт на весь матч: первое нажатие открывает выбор, а не берёт первый попавшийся
		return
	end
	local waiting = player:GetAttribute("ArenaWait") or workspace:GetAttribute("ClassPickUntil") ~= nil or workspace:GetAttribute("MatchIntro") ~= nil
	if r <= 0 or (waiting and player:GetAttribute("MatchSide") ~= nil) then
		return -- поле боя строится, заставка и фаза выбора класса: способности ждут начала боя
	end
	SkillEvent:FireServer("use", slot, aimPoint(input))
end

-- Компьютер: навели на способность — над панелью её название и цена
local slotTip = make("TextLabel", { Name = "SlotTip", AnchorPoint = Vector2.new(0.5, 1), Size = UDim2.fromOffset(200, 26), BackgroundColor3 = Color3.fromRGB(11, 15, 18), BackgroundTransparency = 0.25, BorderSizePixel = 0,
	Font = Enum.Font.GothamBold, TextSize = 13, TextColor3 = Color3.new(1, 1, 1), Text = "", Visible = false, ZIndex = 11 }, gui)
slotTip:SetAttribute("ThemeRole", "deco")
pill(slotTip)
local tipSlot = nil
for _, slot in ipairs(SLOTS) do
	local ui = slotUi[slot]
	ui.button.MouseEnter:Connect(function()
		if iconMode or not ui.tip or not bar.Visible then
			return
		end
		tipSlot = slot
		local p = UiFit.heroPanel(gui)
		slotTip.Text = ui.tip
		slotTip.Size = UDim2.fromOffset((utf8.len(ui.tip) or 20) * 8.4 + 24, 26)
		slotTip.Position = UDim2.new(0.5, bar.Position.X.Offset + ui.button.Position.X.Offset + ui.button.Size.X.Offset / 2, 1, math.floor(p.y - 8))
		slotTip.Visible = true
	end)
	ui.button.MouseLeave:Connect(function()
		if tipSlot == slot then
			tipSlot, slotTip.Visible = nil, false
		end
	end)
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
-- Выбор класса в начале матча: три карточки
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
	return card.sword and "sword" or card.reach and "sk_arrow" or card.mana and "mana" or card.souls and "sk_fallen" or card.hp and "heart"
		or card.stamina and "boot" or "star"
end

-- Окно «Pick» — только класс; способности и усиления показывает UpgradeWindow
local pickIds = {}
-- Сколько осталось до начала боя в фазе выбора (атрибут ClassPickUntil — время сервера)
local function pickLeft()
	local untilT = workspace:GetAttribute("ClassPickUntil")
	return untilT and player:GetAttribute("MatchSide") ~= nil and untilT - workspace:GetServerTimeNow() or nil
end
local function pickTimer()
	local left = pickLeft()
	return left and string.format(" · бой через %d с", math.max(0, math.ceil(left))) or ""
end
-- Первая способность: свой срок, с открытия её окна (SkillPickUntil). Бой за это время может уже начаться
local function skillLeft()
	local untilT = player:GetAttribute("SkillPickUntil")
	return untilT and player:GetAttribute("MatchSide") ~= nil and untilT - workspace:GetServerTimeNow() or nil
end
local function skillTimer()
	local left = skillLeft()
	return left and string.format(" · осталось %d с", math.max(0, math.ceil(left))) or ""
end
local VARIANTS = { "A", "B", "C" }
local function chosen(slot)
	return player:GetAttribute("Skill_" .. slot)
end

local function refreshClassPick()
	-- В начале матча сначала класс: оставить свой или сменить (раньше класс менялся только маленькой
	-- кнопкой в лобби, и все играли магом по умолчанию). На обучении класс не спрашиваем.
	-- открывает сервер (фаза выбора до первой волны; в учебном матче её нет)
	local open = player:GetAttribute("ClassOpen") == true and player:GetAttribute("MatchSide") ~= nil and level() == 1
	pickIds = {}
	if open then
		pickTitle.Text = "Класс героя на этот матч (сейчас: " .. HC[className()].name .. ")" .. pickTimer()
		for i = 1, 3 do
			local id = HC.order[i]
			local c = id and HC[id]
			pickIds[i] = id
			pickButtons[i].button.Visible = c ~= nil
			if c then
				local w = c.weapon
				pickButtons[i].title.Text = c.name .. (id == className() and " ✓" or "")
				pickButtons[i].title.TextColor3 = rgb(c.color)
				pickIcon(pickButtons[i], Theme.ClassIcons[id])
				pickButtons[i].note.Text = string.format("%s\n%s: %s / %s", c.role or c.bonus,
					w and w.ranged and "посох, бьёт издалека" or (c.blade .. ", бьёт вблизи"), c.Q.A.name, c.Q.B.name)
			end
		end
	end
	pickFrame.Visible = open
	return open
end
for i, ui in ipairs(pickButtons) do
	ui.button.Activated:Connect(function()
		if pickIds[i] then
			ClassEvent:FireServer(pickIds[i])
		end
	end)
end

------------------------------------------------------------------
-- Прокачка: шар сияет → светятся способности → окно уточнения
------------------------------------------------------------------
-- Что ждёт игрока: { { key, slot, options } }. key — «Q», «W», «E» или id карточки, которая усиливает самого героя:
-- своей кнопки у неё нет, и она светится отдельным кружком над шаром.
-- показ усиления — та способность, которую оно усиливает; у двух усилений показы свои
local CARD_FILMS = { mageOrb = "mage.W.C.orb", roguePoison = "rogue.W.A.five" }
local function demoOf(slot)
	local v = slot and chosen(slot)
	return v and string.format("%s.%s.%s", className(), slot, v) or "strike." .. className()
end
local function metaOf(slot, sk)
	if slot == "E" then
		return "Работает сама"
	end
	local cost = Levels.costText(className(), slot)
	return string.format("%sперезарядка %d с", cost and cost .. " · " or "", Levels.byRank(sk.cooldown, math.max(1, Levels.rank(slot, level()))))
end
-- Матч для окон прокачки: пока карта строится или идёт заставка (ArenaWait), выбирать рано
local function fighting()
	return player:GetAttribute("MatchSide") ~= nil and not player:GetAttribute("ArenaWait")
end
local function gather()
	local out = {}
	if not fighting() then
		return out
	end
	local clsId = className()
	local cls = HC[clsId]
	local bySlot = {}
	for _, slot in ipairs(SLOTS) do
		if cls[slot] and Levels.rank(slot, level()) > 0 and not chosen(slot) then
			local options = {}
			for _, v in ipairs(VARIANTS) do
				local sk = cls[slot][v]
				if sk then
					table.insert(options, { kind = "pick", slot = slot, id = v, icon = skillIcon(clsId, slot, v), name = sk.name, note = Config.SkillInfo[clsId][slot][v], short = sk.note,
						meta = metaOf(slot, sk), demo = string.format("%s.%s.%s", clsId, slot, v) })
				end
			end
			bySlot[slot] = { key = slot, slot = slot, fresh = true, options = options }
			table.insert(out, bySlot[slot])
		end
	end
	for _, id in ipairs(Upgrades.split(player:GetAttribute("Cards"))) do
		local card = Upgrades.card(id)
		local slot = card and (card.slot or card.needs and (card.needs.Q and "Q" or "W")) or nil
		-- способность ещё не выбрана — сначала она, её усиления появятся следом
		if card and not (slot and bySlot[slot] and bySlot[slot].fresh) then
			local option = { kind = "card", id = id, icon = cardIcon(card, clsId), name = Upgrades.title(card, cls, chosen), tab = string.match(Upgrades.title(card, cls, chosen), "^([^:]+):"), note = Upgrades.note(card, cls, chosen),
				meta = "Одно усиление за уровень", demo = CARD_FILMS[id] or demoOf(card.needs and card.needs.skeletons and "W" or slot) }
			if slot and bySlot[slot] then
				table.insert(bySlot[slot].options, option)
			else
				local target = { key = slot or id, slot = slot, options = { option } }
				table.insert(out, target)
				if slot then
					bySlot[slot] = target
				end
			end
		end
	end
	return out
end

local targets = {}
local opened = nil -- key открытого окна
local sentAt = -math.huge -- выбор отправлен, ждём ответа сервера
local again = false -- взяли одно, а накоплено ещё: после ответа сервера способности загорятся снова
local litUntil = 0
local LIT_TIME = 12 -- столько секунд способности светятся без нажатия, потом снова работают как обычно

-- Светящийся круг поверх кнопки способности: ловит нажатие вместо неё. host — кнопка или экран.
local function beacon(nm, host)
	local b = make("TextButton", { Name = nm, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, 8, 1, 8),
		BackgroundColor3 = Color3.fromRGB(255, 214, 110), BackgroundTransparency = 0.75, AutoButtonColor = false, Text = "", Visible = false, ZIndex = 12 }, nil)
	b:SetAttribute("ThemeRole", "deco")
	make("UICorner", { CornerRadius = UDim.new(1, 0) }, b)
	local s = make("UIStroke", { Color = Color3.fromRGB(255, 214, 110), Thickness = 4, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b)
	local plus = make("TextLabel", { Name = "Plus", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.86, 0.14), Size = UDim2.fromOffset(22, 22), BackgroundColor3 = Color3.fromRGB(56, 160, 80),
		Font = Enum.Font.GothamBlack, TextSize = 18, TextColor3 = Color3.new(1, 1, 1), Text = "+", ZIndex = 13 }, b)
	plus:SetAttribute("ThemeRole", "deco")
	make("UICorner", { CornerRadius = UDim.new(1, 0) }, plus)
	b.Parent = host
	return { button = b, stroke = s }
end
local beacons = {}
for _, slot in ipairs(SLOTS) do
	beacons[slot] = beacon("Up_" .. slot, slotUi[slot].button)
end
-- усиления самого героя: до трёх кружков над кругом уровня, на сенсорном экране слева от него
local heroUps = {}
for i = 1, 3 do
	local u = beacon("UpHero" .. i, gui)
	u.button.AnchorPoint = Vector2.new(1, 1)
	u.button.BackgroundColor3, u.button.BackgroundTransparency = Color3.fromRGB(30, 34, 58), 0.05
	u.icon = Theme.picture(u.button, "UpIcon", nil, 0, UDim2.fromScale(0.5, 0.5), { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromScale(0.8, 0.8), ZIndex = 12 })
	heroUps[i] = u
end
-- подсказка над шаром: что сделать или сколько осталось до уровня
local orbTip = make("TextLabel", { Name = "OrbTip", AnchorPoint = Vector2.new(1, 1), BackgroundColor3 = Color3.fromRGB(11, 15, 18), BackgroundTransparency = 0.4, BorderSizePixel = 0, Font = Enum.Font.GothamBold,
	TextSize = 13, TextWrapped = true, TextColor3 = Color3.new(1, 1, 1), Text = "", Visible = false, ZIndex = 12 }, gui)
orbTip:SetAttribute("ThemeRole", "deco")
make("UICorner", { CornerRadius = UDim.new(0, 14) }, orbTip)
local tipLeft, tipClock = 0, 0 -- сколько секунд подсказке ещё быть на экране
local function tell(text, seconds)
	orbTip.Text, orbTip.Visible, tipLeft = text, true, seconds
end
local function hideTip()
	orbTip.Visible, tipLeft = false, 0
end
-- Пока идёт выбор армии или открыта лавка, шар не нажать: подсказка прячется и ждёт (отчёт dot 376)
local function stepTip(now)
	local dt = now - tipClock
	tipClock = now
	if tipLeft <= 0 then
		return
	end
	local blocked = player:GetAttribute("ArmyChoosing") or player:GetAttribute("ShopOpen")
	if not blocked then
		tipLeft -= dt
	end
	orbTip.Visible = not blocked and tipLeft > 0
end

local UP_SIZE = 50
local placeUps -- место кружков и подсказки, задаёт раскладка
local passiveUp -- светящийся круг на значке пассивной способности (телефон), создаётся вместе со значком
local window
local refreshPick

local function targetOf(key)
	for _, t in ipairs(targets) do
		if t.key == key then
			return t
		end
	end
	return nil
end

local function openTarget(key)
	local t = targetOf(key)
	if not t then
		return
	end
	opened = key
	local first = key == "Q" and t.fresh
	window.open(t.options, {
		title = (t.fresh and PICK_TITLE[key] .. (#t.options > 1 and ": выберите одну до конца матча" or "") or "Усиление на уровне " .. level()) .. (first and skillTimer() or ""),
		confirm = first and "Выбрать" or "Прокачать",
		must = first,
	})
	hideTip()
end

local function showLit()
	local n = 0
	for _, slot in ipairs(SLOTS) do
		beacons[slot].button.Visible = lit and targetOf(slot) ~= nil
	end
	if passiveUp then
		passiveUp.button.Visible = lit and targetOf("E") ~= nil
	end
	for _, t in ipairs(targets) do
		-- на телефоне значок пассивной прячется, пока герой за пушкой: тогда и она светится кружком над шаром
		local lost = t.slot == "E" and iconMode and passiveUp and not passiveUp.button.Parent.Visible
		if (not t.slot or lost) and n < 3 then
			n += 1
			heroUps[n].key = t.key
			Theme.setPicture(heroUps[n].icon, t.options[1].icon)
			heroUps[n].button.Visible = lit
		end
	end
	for i = n + 1, 3 do
		heroUps[i].button.Visible = false
	end
	if placeUps then
		placeUps(lit and n or 0)
	end
end

local function setLit(on)
	lit = on and #targets > 0
	litUntil = os.clock() + LIT_TIME
	if lit then
		tell("Выберите, что прокачать", LIT_TIME)
		for _, t in ipairs(targets) do
			for _, o in ipairs(t.options) do
				SkillFilm.load(o.demo) -- игрок нажал на шар: показы загружаются до открытия окна, а не весь матч заранее
			end
		end
	else
		hideTip()
	end
	showLit()
end

window = UpgradeWindow.new(modal, {
	Theme = Theme, UiFit = UiFit, Film = SkillFilm,
	onConfirm = function(option)
		if os.clock() - sentAt < 1.5 then
			return
		end
		sentAt = os.clock()
		if option.kind == "pick" then
			SkillEvent:FireServer("pick", option.slot, option.id)
		else
			SkillEvent:FireServer("card", option.id)
		end
		opened = nil
		window.close()
		setLit(false)
		again = true
		refreshPick()
		-- сервер молчит (сбой связи): шар снова зовёт к прокачке
		task.delay(1.6, refreshPick)
	end,
	onCancel = function()
		opened = nil
		window.close()
		setLit(true) -- обратно к подсвеченным способностям
	end,
})

local reminded = 0
refreshPick = function()
	local classStep = refreshClassPick()
	-- ответа сервера ещё нет: то, что только что взяли, второй раз не предлагаем
	-- итог матча решён: прокачивать уже нечего, на экране празднование
	local over = workspace:GetAttribute("MatchOver") == true
	targets = (over or os.clock() - sentAt < 1.5) and {} or gather()
	-- сколько всего накоплено: невыбранные способности и усиления за все прошедшие уровни
	local free = 0
	if #targets > 0 then
		for _, t in ipairs(targets) do
			free += t.fresh and 1 or 0
		end
		if player:GetAttribute("Cards") then
			free += math.max(1, Upgrades.earned(level()) - #Upgrades.split(player:GetAttribute("Upgrades")))
		end
	end
	local before = pendingCount
	-- шар начинает звать после праздника нового уровня
	pendingCount = XpShow.busy() and before or free
	refreshLevel()
	local busy = player:GetAttribute("ArmyChoosing") -- у выбора армии идёт срок: окна прокачки ждут
	local first = targetOf("Q")
	if classStep or busy or over or not fighting() then
		opened = nil
		window.close()
	elseif first and first.fresh then
		-- первую способность выбирают в начале матча, это окно открывается само
		-- В учебном бою ждём шага «Способность» (LessonSkill ставит TutorialUI): сначала лес и казна, а окно
		-- поверх первых подсказок сбивает новичка (отчёт dot 245). Через шар его можно открыть и раньше.
		local wait_ = player:GetAttribute("Lesson") == true and player:GetAttribute("LessonSkill") ~= true
		-- лавка гоблина лежит выше этого окна: откроется, когда её закроют
		if opened ~= "Q" and not XpShow.busy() and not wait_ and not player:GetAttribute("ShopOpen") then
			openTarget("Q")
		end
	elseif opened and not targetOf(opened) then
		opened = nil
		window.close()
	end
	if busy or #targets == 0 then
		if os.clock() - sentAt >= 1.5 then
			again = false -- сервер ответил, брать больше нечего
		end
		if lit then
			setLit(false)
		else
			showLit()
		end
	elseif again then
		again = false
		setLit(not (first and first.fresh))
	else
		showLit()
	end
	if pendingCount > before and not (first and first.fresh) and reminded < 3 and not lit then
		reminded += 1
		tell(isTouch() and "Новый уровень! Коснитесь круга" or "Новый уровень! Нажмите на круг или C", 6)
	end
end

local function pressOrb()
	if window.frame.Visible or not fighting() or player:GetAttribute("ArmyChoosing") or player:GetAttribute("ShopOpen") then
		return
	end
	if pendingCount > 0 and #targets > 0 then
		setLit(not lit)
		return
	end
	local _, _, _, cur, need = XpShow.bar()
	tell(Levels.weaponName(level(), player:GetAttribute("HeroClass")) .. "\n" .. (cur and string.format("До уровня %d: %d опыта", level() + 1, need - cur) or "Наивысший уровень"), 3)
end
openPick = function(slot)
	if targetOf(slot) and not window.frame.Visible and not player:GetAttribute("ArmyChoosing") and not player:GetAttribute("ShopOpen") then
		openTarget(slot)
	end
end
openLit = function(slot)
	if lit and targetOf(slot) and not window.frame.Visible then
		openTarget(slot)
		return true
	end
	return false
end
levelFrame.Activated:Connect(function(input)
	if not UiFit.isGestureInput(input) then
		pressOrb()
	end
end)
local function bindUp(u, keyOf)
	u.button.Activated:Connect(function(input)
		if lit and not UiFit.isGestureInput(input) then
			openTarget(keyOf())
		end
	end)
end
for _, slot in ipairs(SLOTS) do
	bindUp(beacons[slot], function()
		return slot
	end)
end
for _, u in ipairs(heroUps) do
	bindUp(u, function()
		return u.key
	end)
end

-- С клавиатуры: C — шар, потом Q, F или R — светящаяся способность, в окне 1–3 или стрелки — карточка, Enter —
-- «Прокачать», C — «Отменить».
-- С геймпада: крестовина вправо — шар, дальше выбор стиком и A
local DIGITS = { [Enum.KeyCode.One] = 1, [Enum.KeyCode.Two] = 2, [Enum.KeyCode.Three] = 3 }
UserInputService.InputBegan:Connect(function(input, processed)
	if processed then
		return
	end
	local key = input.KeyCode
	if key == Enum.KeyCode.C or key == Enum.KeyCode.DPadRight then
		if window.frame.Visible then
			window.cancel()
		else
			pressOrb()
		end
		if key == Enum.KeyCode.DPadRight and lit then
			local t = targets[1]
			GuiService.SelectedObject = t.slot and (t.slot == "E" and iconMode and passiveUp or beacons[t.slot]).button or heroUps[1].button
		end
	elseif key == Enum.KeyCode.Return and window.frame.Visible then
		window.confirm()
	elseif key == Enum.KeyCode.Right or key == Enum.KeyCode.Left then
		window.move(key == Enum.KeyCode.Right and 1 or -1)
	elseif DIGITS[key] and window.frame.Visible then
		window.select(DIGITS[key])
	end
end)
window.frame:GetPropertyChangedSignal("Visible"):Connect(function()
	player:SetAttribute("SkillWindow", window.frame.Visible or nil) -- на телефоне окно закрывает строку новостей: они ждут (DraftUI)
	if window.frame.Visible and GuiService.SelectedObject then
		GuiService.SelectedObject = window.first
	elseif not window.frame.Visible and GuiService.SelectedObject and GuiService.SelectedObject:IsDescendantOf(window.frame) then
		GuiService.SelectedObject = nil
	end
end)

RunService.RenderStepped:Connect(function()
	local now = os.clock()
	stepTip(now)
	if not lit then
		return
	end
	if window.frame.Visible then
		litUntil = now + LIT_TIME
	elseif now > litUntil then
		setLit(false)
		return
	end
	local pulse = 0.5 + 0.5 * math.sin(now * 5)
	local function shine(u)
		u.stroke.Thickness, u.stroke.Transparency = 3 + 2 * pulse, 0.35 * (1 - pulse)
	end
	for _, slot in ipairs(SLOTS) do
		shine(beacons[slot])
	end
	for _, u in ipairs(heroUps) do
		shine(u)
	end
	if passiveUp then
		shine(passiveUp)
	end
end)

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
	Text = "Класс героя: умения бьют зверей и солдат",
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
			if s and s[v] then
				table.insert(names, s[v].name)
			end
		end
		local slotName = slot == "R" and "Ультимейт" or HC.keys[slot] and (isTouch() and (slot == "Q" and "Первая способность" or "Вторая способность") or ("Клавиша " .. HC.keys[slot])) or "Пассивная"
		if s then
			table.insert(lines, slotName .. ": " .. table.concat(names, " / "))
		end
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
-- Значок пассивного умения (E) на сенсорном экране: маленький круг справа от мини-карты.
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
buff:SetAttribute("NoTheme", true)
make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, buff)
make("UIPadding", { PaddingTop = UDim.new(0, 5), PaddingBottom = UDim.new(0, 5), PaddingLeft = UDim.new(0, 3), PaddingRight = UDim.new(0, 3) }, buff)
local buffStroke = make("UIStroke", { ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Thickness = 2, Color = Color3.fromRGB(90, 90, 110) }, buff)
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

local buffIcon = Theme.picture(buff, "BuffIcon", nil, 0, UDim2.fromScale(0.5, 0.5), { Size = UDim2.fromScale(1.05, 1.24), AnchorPoint = Vector2.new(0.5, 0.5) })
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
	if lit then
		showLit() -- сел за пушку: значок спрятался, светящийся круг переходит к шару (и обратно)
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
passiveUp = beacon("Up_Passive", buff)
passiveUp.button.Size = UDim2.fromOffset(48, 48)
bindUp(passiveUp, function()
	return "E"
end)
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

-- Способности: на сенсорном экране колесом вокруг «Удара» (UiFit.touchLayout), на компьютере в ряд на панели героя
local WHEEL = { Q = "Q", W = "W", R = "HeroUlt" }
slotShape = function(icon)
	local t = icon and UiFit.touchLayout(gui)
	local p = not icon and UiFit.heroPanel(gui)
	local n = 0
	for _, slot in ipairs(SLOTS) do
		local ui = slotUi[slot]
		-- на телефоне место тесное: ультимейт появляется, когда откроется, пассивная — значок у мини-карты
		ui.button.Visible = hasSlot(slot) and not (icon and (slot == "E" or slot == "R" and Levels.rank("R", level()) <= 0))
		if icon then
			local b = t[WHEEL[slot] or "Q"]
			ui.button.Size = UDim2.fromOffset(b.size, b.size)
			ui.button.Position = UDim2.fromOffset(b.x - t.Q.x, b.y - t.HeroUlt.y) -- панель умений — от левого края Q и верха ультимейта
		elseif hasSlot(slot) then
			local side = math.floor(HERO.icon * p.s + 0.5)
			ui.button.Size = UDim2.fromOffset(side, side)
			ui.button.Position = UDim2.fromOffset(math.floor(n * HERO.step * p.s + 0.5), 0)
			n += 1
		end
		ui.button.BackgroundColor3 = icon and Color3.fromRGB(11, 15, 18) or Color3.new(1, 1, 1)
		ui.button.BackgroundTransparency = icon and 0.55 or 0.91
		ui.key.Text = icon and "" or (HC.keys[slot] or "") -- на телефоне клавиш нет, жмут саму кнопку
		ui.key.Visible = ui.key.Text ~= "" -- у пассивного E клавиши нет
		ui.name.TextScaled = true
	end
	if icon then
		bar.AnchorPoint, bar.Position = Vector2.zero, UDim2.new(1, t.Q.x, 1, t.HeroUlt.y)
		bar.Size = UDim2.fromOffset(t.HeroUlt.x + t.HeroUlt.size - t.Q.x, t.Q.y + t.Q.size - t.HeroUlt.y)
	else
		bar.AnchorPoint, bar.Position = Vector2.zero, UiFit.heroPoint(p, HERO.barsX, HERO.skillsY)
		bar.Size = UDim2.fromOffset(HERO.barW * p.s, HERO.icon * p.s)
	end
end

-- Место шара: правый край x (от доли sx ширины), низ y, диаметр. Над ним подсказка и кружки усилений героя.
local function orbPlace(sx, x, y, d)
	levelFrame.AnchorPoint = Vector2.new(1, 1)
	levelFrame.Position = UDim2.new(sx, x, 1, y)
	orb.size(d)
	placeUps = function(count)
		if isTouch() then
			-- над кругом стоят способности: кружки слева от него, в ряд до зоны джойстика, лишние вторым рядом выше
			local step, w = UP_SIZE + 10, UiFit.area(gui).X
			local right = math.min(x - d, UiFit.wheelLeft(gui)) - 10 -- от правого края экрана
			local cols = math.clamp(math.floor((w + right - UiFit.joystickRight(gui) + 10) / step), 1, 3)
			for i, u in ipairs(heroUps) do
				local k = i - 1
				u.button.Size = UDim2.fromOffset(UP_SIZE, UP_SIZE)
				u.button.Position = UDim2.new(sx, right - k % cols * step, 1, y - k // cols * step)
			end
			orbTip.Size = UDim2.fromOffset(170, 38)
			orbTip.Position = UDim2.new(sx, right, 1, count > 0 and y - ((count - 1) // cols + 1) * step or -6)
			return
		end
		local top = y - d - 14
		local step = UP_SIZE + 10
		local left = x - d -- левый край круга: всё над ним, от его левого края вправо
		for i, u in ipairs(heroUps) do
			u.button.Size = UDim2.fromOffset(UP_SIZE, UP_SIZE)
			u.button.Position = UDim2.new(sx, left + UP_SIZE + (i - 1) * step, 1, top)
		end
		orbTip.Size = UDim2.fromOffset(190, 38)
		orbTip.Position = UDim2.new(sx, left + 190, 1, count > 0 and top - UP_SIZE - 8 or top)
	end
	showLit()
end
-- Полосы здоровья и маны: на панели или дугами вокруг «Удара»
placeBars = function()
	local touch = isTouch()
	local mana = RESOURCE[Levels.resource(player:GetAttribute("HeroClass"))] ~= nil
	healthLine.Visible, manaLine.Visible = not touch, not touch
	healthArc.frame.Visible, manaArc.frame.Visible = touch, touch
	if touch then
		local t = UiFit.touchLayout(gui)
		local x, y = t.HeroAttack.x + t.HeroAttack.size / 2, t.HeroAttack.y + t.HeroAttack.size / 2
		for _, o in ipairs({ { healthFrame, healthArc, t.ring, 5 }, { manaFrame, manaArc, t.ring - 12, 3 } }) do
			o[1].AnchorPoint, o[1].Position, o[1].Size = Vector2.new(0.5, 0.5), UDim2.new(1, x, 1, y), UDim2.fromOffset(o[3], o[3])
			if o[2].d ~= o[3] then
				o[2].d = o[3]
				o[2].size(o[3], o[4])
			end
		end
		-- числа в разрыве дуги под «Ударом»
		healthText.AnchorPoint, healthText.Position, healthText.TextXAlignment = Vector2.new(0.5, 0.5), UDim2.new(0.5, 0, 1, -2), Enum.TextXAlignment.Center
		manaText.AnchorPoint, manaText.Position, manaText.TextXAlignment = Vector2.new(0.5, 0.5), UDim2.new(0.5, 0, 1, 18), Enum.TextXAlignment.Center
		healthText.TextSize = 14
		healthArc.set(healthJuice.bar.fill)
		return
	end
	local p = UiFit.heroPanel(gui)
	healthFrame.AnchorPoint, manaFrame.AnchorPoint = Vector2.zero, Vector2.zero
	healthFrame.Position = UiFit.heroPoint(p, HERO.barsX, mana and 13 or 16)
	healthFrame.Size = UDim2.fromOffset(HERO.barW * p.s, 10)
	manaFrame.Position = UiFit.heroPoint(p, HERO.barsX, 28)
	manaFrame.Size = UDim2.fromOffset(HERO.barW * p.s, 4)
	-- души: два числа друг под другом, у остальных одно
	local souls = mana and manaText.Visible
	healthText.AnchorPoint, healthText.Position, healthText.TextXAlignment = Vector2.new(0, 0.5), UDim2.new(1, 8, 0.5, mana and not souls and 3 or 0), Enum.TextXAlignment.Left
	manaText.AnchorPoint, manaText.Position, manaText.TextXAlignment = Vector2.new(0, 0.5), UDim2.new(1, 8, 0.5, 2), Enum.TextXAlignment.Left
	healthText.TextSize = 15
end
-- Подложка панели: в бою, на своей базе и на Арене, пока видны способности; длиннее, когда есть Рог или зелье
local function showPanel()
	local on = not isTouch() and bar.Visible and healthFrame.Visible
	local extras = (player:GetAttribute("Potions") or 0) > 0 and 1 or 0
	if player:GetAttribute("HornOpen") == true and player:GetAttribute("MatchSide") ~= nil and workspace:GetAttribute("MatchOver") ~= true then
		extras += 1
	end
	local p = UiFit.heroPanel(gui, extras)
	local left = levelFrame.Visible and 0 or HERO.barsX - 24 -- вне матча круга уровня нет, подложка короче
	panel.Visible = on
	panel.Position, panel.Size = UiFit.heroPoint(p, left, 0), UDim2.fromOffset(p.w - left * p.s, p.h)
	divider.Visible = on and extras > 0 and not p.second
	divider.Position, divider.Size = UiFit.heroPoint(p, HERO.barsX + HERO.slots * HERO.step - 3, HERO.skillsY + 6), UDim2.fromOffset(1, math.floor(44 * p.s))
end
for _, attr in ipairs({ "Potions", "HornOpen", "MatchSide" }) do
	player:GetAttributeChangedSignal(attr):Connect(showPanel)
end
workspace:GetAttributeChangedSignal("MatchOver"):Connect(showPanel)
for _, o in ipairs({ bar, healthFrame, levelFrame }) do
	o:GetPropertyChangedSignal("Visible"):Connect(showPanel)
end
UiFit.onResize(gui, function()
	local touch = isTouch()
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
	slotTip.Visible = false
	slotShape(touch)
	placeBars()
	if not touch then
		local p = UiFit.heroPanel(gui)
		local d = math.floor(HERO.orb * p.s + 0.5)
		orbPlace(0.5, math.floor(p.x + HERO.pad * p.s) + d, math.floor(p.y + HERO.pad * p.s) + d, d)
		refreshMana()
		refreshSlots()
		showPanel()
		return
	end
	-- Сенсорный экран: всё вокруг «Удара», под тем же большим пальцем, а герой посередине экрана остаётся открытым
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
	local spot = UiFit.touchLayout(gui).Level
	orbPlace(1, spot.x + spot.size, spot.y + spot.size, spot.size)
	refreshMana()
	showPanel()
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
			refreshMana()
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

for _, attr in ipairs({ "LobbyPanel", "XP", "HeroLevel", "HeroClass", "MatchSide", "ArenaWait", "Skill_Q", "Skill_W", "Skill_E", "Skill_R", "Cards", "Upgrades", "Stock_Q", "Stock_W", "ClassOpen", "LessonSkill", "FormUntil" }) do
	player:GetAttributeChangedSignal(attr):Connect(refreshAll)
end
-- сервер ответил на выбор: можно брать следующее
for _, attr in ipairs({ "Skill_Q", "Skill_W", "Skill_E", "Skill_R", "Upgrades" }) do
	player:GetAttributeChangedSignal(attr):Connect(function()
		sentAt = -math.huge
		refreshPick()
	end)
end
refreshAll()
-- опыт есть только в матче: в лобби, на своей базе и на Арене шара нет
local function showLevel()
	levelFrame.Visible = fighting()
	if not levelFrame.Visible then
		reminded, sentAt, again = 0, -math.huge, false
		hideTip()
		setLit(false)
	end
end
player:GetAttributeChangedSignal("MatchSide"):Connect(showLevel)
player:GetAttributeChangedSignal("ArenaWait"):Connect(showLevel)
showLevel()
XpShow.on("bar", refreshLevel)
XpShow.on("free", refreshPick)
XpShow.on("reset", refreshPick)
-- срок способности приходит следом за закрытием окна класса: отсчёт в заголовке сразу верный
player:GetAttributeChangedSignal("SkillPickUntil"):Connect(function()
	if opened == "Q" and window.must then
		window.setTitle(PICK_TITLE.Q .. ": выберите одну до конца матча" .. skillTimer())
	end
end)
-- таймер фазы выбора: заголовок окна обновляется раз в полсекунды, пока фаза идёт
workspace:GetAttributeChangedSignal("ClassPickUntil"):Connect(refreshPick)
player:GetAttributeChangedSignal("ArmyChoosing"):Connect(refreshPick)
player:GetAttributeChangedSignal("ShopOpen"):Connect(refreshPick)
workspace:GetAttributeChangedSignal("MatchOver"):Connect(refreshPick)
-- Герой погиб или начался новый ход: окно сворачивается в шар и не закрывает бой, выбор остаётся за игроком.
-- Первую способность (выбор обязателен, идёт срок) не сворачиваем.
local function shelve()
	if window.frame.Visible and not window.must then
		opened = nil
		window.close()
		setLit(false)
		tell("Выбор ждёт в круге уровня", 5)
	end
end
workspace:GetAttributeChangedSignal("BattleTurn"):Connect(shelve)
local function watchDeath(character)
	local hum = character:WaitForChild("Humanoid", 10)
	if hum then
		hum.HealthChanged:Connect(function(health)
			if health <= 0 then
				shelve()
			end
		end)
	end
end
player.CharacterAdded:Connect(watchDeath)
if player.Character then
	task.spawn(watchDeath, player.Character)
end
task.spawn(function()
	while true do
		task.wait(0.25)
		if workspace:GetAttribute("ClassPickUntil") ~= nil or player:GetAttribute("SkillPickUntil") ~= nil then
			if pickFrame.Visible then
				refreshPick()
			elseif opened == "Q" and window.must then
				window.setTitle(PICK_TITLE.Q .. ": выберите одну до конца матча" .. skillTimer())
				-- время вышло: берём ту способность, на которую игрок нажал. Не нажал ни на одну — первую
				if (skillLeft() or 9) < 0.6 then
					if not window.current() then
						window.select(1)
					end
					window.confirm(true)
				end
			end
		end
	end
end)
