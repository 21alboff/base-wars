-- ModuleScript "UiFit" -> StarterPlayerScripts.Client
-- Окна на маленьком экране телефона. Экран телефона в ландшафте — около 640×360 или 800×360 логических
-- пикселей, а без верхней полосы Roblox по высоте остаётся ~300. Окна интерфейса рассчитаны на компьютер,
-- поэтому здесь:
--   UiFit.compact(gui)        — маленький ли экран (тогда окна раскладываются по-телефонному);
--   UiFit.onResize(gui, fn)   — вызвать fn сейчас и при каждом изменении размера экрана;
--   UiFit.fit(frame, opts)    — окно целиком помещается на экран: по центру и, если нужно, уменьшено (UIScale).
--                               Под окном нажатия не проходят (Active), чтобы один тап был одним действием.
--   UiFit.scaleTo(frame, s)   — просто уменьшить элемент вокруг его точки привязки.

local UiFit = {}

-- Меньше этого по высоте или по ширине — телефонная раскладка. 900: раскладка компьютера целиком (четыре замка
-- в ряд — 850, нижние кнопки лобби, панели боя) уже этого не помещается — маленький планшет, узкое окно (отчёт dot 110)
UiFit.COMPACT_HEIGHT = 480
UiFit.COMPACT_WIDTH = 900
UiFit.MARGIN = 12

local function areaOf(gui)
	local size = gui and gui.AbsoluteSize
	if typeof(size) ~= "Vector2" or size.X < 1 or size.Y < 1 then
		local cam = workspace.CurrentCamera
		size = cam and cam.ViewportSize
	end
	if typeof(size) ~= "Vector2" or size.X < 1 then
		return Vector2.new(1280, 720)
	end
	return size
end
UiFit.area = areaOf

-- Кнопки героя на сенсорном экране, справа внизу: отступы x, y от правого нижнего угла и сторона квадрата.
-- Прыжок ставит сам Roblox: на экране, у которого меньшая сторона до 500 пикселей, 70 в точке (-95, -90),
-- на большом (планшет) 120 в точке (-170, -140). «Удар» — слева от прыжка, «Зелье» и «В казну» — над ними,
-- умения Q и W — столбиком слева от «Удара» (W напротив «Удара», Q над W). Рог виден, только
-- когда он открыт. Ставят их HeroCombat, SkillsUI и HornUI, проверяет раскладку тест ui.
UiFit.SKILL_GAP = 6
local SMALL = {
	HeroAttack = { x = -170, y = -150, size = 72 },
	-- над «Ударом» три кнопки в ряд; ряд ниже поставить нельзя, а выше на экране высотой 264 места нет, поэтому по 48
	HeroUlt = { x = -172, y = -222, size = 48 },
	HeroPotion = { x = -120, y = -222, size = 48 },
	HeroDeposit = { x = -68, y = -222, size = 48 },
	HeroHorn = { x = -92, y = -160, size = 56 }, -- между «В казну» и прыжком
	jump = { x = -95, y = -90, size = 70 },
	skill = 56,
}
local LARGE = {
	HeroAttack = { x = -262, y = -124, size = 84 },
	HeroUlt = { x = -168, y = -272, size = 60 }, -- над «Зельем»
	HeroPotion = { x = -168, y = -206, size = 60 },
	HeroDeposit = { x = -104, y = -206, size = 60 },
	HeroHorn = { x = -104, y = -304, size = 60 }, -- над полоской опыта
	jump = { x = -170, y = -140, size = 120 },
	skill = 64,
}
function UiFit.smallJump(gui) -- маленькая кнопка прыжка Roblox: телефон, а не планшет
	local a = areaOf(gui)
	return math.min(a.X, a.Y) <= 500
end
function UiFit.touchLayout(gui)
	return UiFit.smallJump(gui) and SMALL or LARGE
end
-- Место ультимейта на телефоне и планшете: x, y от правого нижнего угла экрана и сторона круглой кнопки
function UiFit.ultButton(gui)
	local b = UiFit.touchLayout(gui).HeroUlt
	return b.x, b.y, b.size
end
-- Место столбика умений (Q над W) слева от «Удара»: правый нижний угол столбика от правого нижнего угла экрана
function UiFit.skillColumn(gui)
	local t = UiFit.touchLayout(gui)
	local attack = t.HeroAttack
	local gap = UiFit.SKILL_GAP
	-- на низком экране иконки мельче (не меньше 48), чтобы Q не заходила под плашку хода (до y 32)
	local h = areaOf(gui).Y
	local side = math.clamp(math.floor((h + attack.y + attack.size / 2 - gap - 38) / 1.5), 48, t.skill)
	-- низ W так, чтобы середина W была на середине «Удара»
	return {
		right = attack.x - gap,
		bottom = attack.y + attack.size / 2 + side / 2,
		side = side,
		height = 2 * side + gap,
	}
end
-- Нижний ряд лобби на телефоне (рамка лобби оставляет снизу место по lobbyRowHeight): кнопки-иконки «Замок», «Коллекция»
-- и «Друзья» (просьба ilias: иконки, а не полосы с надписями) правее зоны джойстика: Roblox рисует его там, куда
-- лёг палец, в левых 40% ширины, и он вставал на «Замок» (снимок из Studio). «Класс» слева: он виден, только пока
-- открыта панель «Перед боем», тогда не ходят. Широкий экран — nil.
-- На сенсорном экране ряд кончается у кнопки прыжка.
local JOYSTICK_SHARE = 0.4 -- доля ширины слева, где Roblox ставит джойстик
-- Высота ряда кнопок лобби на телефоне; на совсем низком экране ряд ниже, чтобы рамка лобби осталась крупной
function UiFit.lobbyRowHeight(gui)
	return areaOf(gui).Y < 300 and 52 or 60
end
function UiFit.lobbyRow(gui)
	if not UiFit.compact(gui) then
		return nil
	end
	local a = areaOf(gui)
	local m, gap, h = 8, 8, UiFit.lobbyRowHeight(gui)
	local w, y = h == 60 and 72 or 68, h == 60 and -66 or -60
	local left = math.ceil(a.X * JOYSTICK_SHARE) + gap
	local classW = math.min(260, left - gap - m)
	local function rect(x, width)
		return { position = UDim2.new(0, x, 1, y), size = UDim2.fromOffset(width, h) }
	end
	return {
		home = rect(left, w),
		collection = rect(left + w + gap, w),
		friends = rect(left + 2 * (w + gap), w),
		class = rect(m, classW),
	}
end
-- Кнопка-иконка телефона: key — картинка из Theme.Icons, под ней мелкая надпись. Картинку ставит тема
-- (атрибут StackIcon). key = nil — обычная кнопка с надписью размера textSize.
function UiFit.iconButton(btn, key, textSize)
	btn.TextSize = key and 12 or textSize
	btn.TextYAlignment = key and Enum.TextYAlignment.Bottom or Enum.TextYAlignment.Center
	btn:SetAttribute("StackIcon", key)
end

-- Сколько строк займёт надпись с переносом по словам при ширине w и размере букв size (оценка с запасом)
function UiFit.textLines(text, w, size)
	local perLine, lines = math.max(1, w / (size * 0.62)), 0
	for part in string.gmatch(text, "[^\n]+") do
		local used = math.huge
		for word in string.gmatch(part, "%S+") do
			local n = utf8.len(word) or #word
			if used + 1 + n > perLine then
				lines, used = lines + 1, n
			else
				used += 1 + n
			end
		end
	end
	return lines
end

-- Верхняя полоса телефона: всё, на что смотрят, — выше зоны джойстика (Roblox ловит палец джойстика
-- в левых 40% ширины ниже трети высоты), справа внизу кнопки боя. Слева направо: мини-карта, панель армии,
-- под ней полоса силы армий и значок пассивного у столбика умений, однострочная плашка хода справа.
-- Полоса обучения стоит под плашкой с числами, рядом с мини-картой.
-- Координаты в ScreenGui с отступом под полосу Roblox (IgnoreGuiInset = false).
UiFit.PHONE_MAP_W = 138
UiFit.SHOP_ROW_H = 44 -- ряд под мини-картой: магазин и реликвии (UiFit.miniMap)
function UiFit.phoneTop(gui)
	local a = areaOf(gui)
	local mapW = UiFit.PHONE_MAP_W
	local mapH = math.floor(mapW / 1.91 + 0.5) -- пропорции карты как в BattleMap (ASPECT)
	local armyX, armyScale = 8 + mapW + 6, 0.7
	local armyW, armyH = 300 * armyScale, 96 * armyScale
	-- поле боя открыто (просьба ilias: строка во весь экран мешала): у карты маленькая плашка с иконками —
	-- время, золото в кармане, казна; всё остальное по касанию
	local headerX = armyX
	local skillLeft = a.X + UiFit.skillColumn(gui).right - UiFit.skillColumn(gui).side
	-- под плашкой с числами слева направо: значок пассивного умения и полоса урока или напоминания про казну
	-- (раньше обе стояли в одной точке, и напоминание закрывало значок — отчёт dot 167)
	local buff = { x = headerX, y = 6 + 30 + 4, size = 32 }
	-- полоса урока: справа от мини-карты под плашкой с числами, карта и числа остаются видны (снимок из Studio);
	-- на самом узком экране места рядом нет, тогда под картой
	local cardX = buff.x + buff.size + 6
	-- под картой ряд магазина и реликвий (ShopUI), под ним очки трёх шкал армии, наши и врага (ArmyScore):
	-- их не нажимают, поэтому они ближе к джойстику
	local shop = { x = 8, y = 6 + mapH + 5, w = mapW, h = UiFit.SHOP_ROW_H }
	local scores = { x = 8, y = shop.y + shop.h + 5, w = mapW, h = 22 }
	local card = { x = cardX, y = buff.y, w = math.min(300, skillLeft - cardX - 8) }
	if card.w < 200 then
		-- очки тогда на освободившемся месте справа от карты, иначе полоса урока спустится к герою, а магазин
		-- (кнопка без надписи) — в правом верхнем углу над «Зельем» и «В казну»
		scores.x, scores.y, scores.w = cardX, buff.y + 5, math.clamp(card.w, 120, mapW)
		shop = { x = a.X - 8 - 100, y = 6, w = 100, h = UiFit.SHOP_ROW_H }
		card = { x = 8, y = 6 + mapH + 6, w = math.clamp(skillLeft - 16, 180, 300) }
	end
	return {
		minimap = { x = 8, y = 6, w = mapW, h = mapH },
		-- панель армии — только пока плашка раскрыта: слева, рядом с картой; раскрытая плашка правее неё
		army = { x = armyX, y = 4, scale = armyScale, w = armyW, h = armyH },
		headerOpenX = armyX + armyW + 8,
		-- раскрытая по касанию плашка хода: от левого края до столбика умений, чтобы не лечь на
		-- «Удар», «В казну», «Зелье» и Q/W справа (карта и полоса под ней на это время закрыты)
		headerOpen = { x = 8, y = 4, w = math.max(200, skillLeft - 8 - 8) },
		buff = buff,
		shop = shop,
		scores = scores,
		header = { x = headerX, y = 6, h = 30 }, -- ширину даёт содержимое (DraftUI)
		-- сообщение боя: пять секунд на месте плашки, до двух строк. На самом узком экране ему нужна вся ширина:
		-- магазин, который стоит там же, на это время прячется (ShopUI, атрибут BattleNotice)
		notice = { w = math.min(440, a.X - headerX - 8) },
		shopYields = shop.y < buff.y,
		card = card,
	}
end

-- Мини-карта, под ней ряд магазина с числом реликвий и ряд слотов для вещей гоблина (просьба ilias): одно место
-- на все устройства. gunner — игрок у пушки: на узком планшете надпись пушки (360 по центру) дошла бы до карты,
-- карта встаёт под «Встать». Возвращает прямоугольники { x, y, w, h } в пикселях от левого верхнего угла;
-- у телефона слотов нет (третий ответ nil): под картой зона джойстика, вещи видны в самой лавке.
function UiFit.miniMap(gui, gunner)
	local a = areaOf(gui)
	local rowH, gap = UiFit.SHOP_ROW_H, 6
	if UiFit.compact(gui) then
		local top = UiFit.phoneTop(gui)
		return top.minimap, top.shop, nil
	end
	local w = UiFit.isTouch() and 240 or 300
	local map = { x = a.X - 10 - w, w = w, h = math.floor(w / 1.91 + 0.5) }
	map.y = a.Y - 10 - 2 * (rowH + gap) - map.h
	if UiFit.isTouch() then
		map.x, map.y = 8, gunner and a.X / 2 - 180 < 8 + 240 + 8 and 208 or 120
	end
	local shop = { x = map.x, y = map.y + map.h + gap, w = w, h = rowH }
	return map, shop, { x = map.x, y = shop.y + rowH + gap, w = w, h = rowH }
end

-- Рог и зелье на компьютере: справа от способностей (SkillsUI: до четырёх иконок 62 с шагом 84 по центру экрана), в одном
-- ряду с ними (просьба ilias). index — 1 ближний к способностям, 2 следующий. Справа стоит мини-карта шириной 300:
-- на узком окне иконки меньше и вплотную, а кому не хватило места, тот встаёт над полосой здоровья.
-- Возвращает место и размер круглой иконки.
UiFit.SKILLS_RIGHT = 126 + 31 -- правый край последней способности от середины экрана; меняется вместе с рядом в SkillsUI
function UiFit.besideSkills(gui, index)
	local room = areaOf(gui).X / 2 - 10 - 300 - 8 -- правый край ряда от середины экрана
	local first = UiFit.SKILLS_RIGHT
	for _, try in ipairs({ { 62, 40 }, { 62, 12 }, { 52, 6 } }) do
		local size, gap = try[1], try[2]
		local step = size + math.max(gap - 28, 8)
		local x = first + gap + (index - 1) * step
		if x + size <= room and (index > 1 or gap < 40 or first + gap + step + size <= room) then
			return UDim2.new(0.5, x, 1, -102 + (62 - size) / 2), size
		end
	end
	return UDim2.new(0.5, 94 - (index - 1) * 64, 1, -248), 56
end

-- Телефон или компьютер — одно решение на все окна. Сенсорный экран считается телефоном, даже если
-- у устройства есть мышь и клавиатура (телефон в эмуляции Studio, планшет с клавиатурой). Дальше
-- раскладка идёт за последним способом ввода: коснулись пальцем — телефонная, нажали кнопку мыши или
-- клавишу — компьютерная. Простое движение мыши не в счёт: эмулятор шлёт его вместе с касаниями.
-- UiFit.isTouch() — текущее решение, UiFit.InputModeChanged — событие при смене (onResize его слушает).
local UserInputService = game:GetService("UserInputService")
local touchMode = UserInputService.TouchEnabled == true
local modeChanged = Instance.new("BindableEvent")
UiFit.InputModeChanged = modeChanged.Event
local function setTouchMode(value)
	if value ~= touchMode then
		touchMode = value
		modeChanged:Fire(value)
	end
end
-- что считается вводом с компьютера: кнопки мыши, колесо и клавиатура
local DESKTOP_INPUT = {
	[Enum.UserInputType.MouseButton1] = true,
	[Enum.UserInputType.MouseButton2] = true,
	[Enum.UserInputType.MouseButton3] = true,
	[Enum.UserInputType.MouseWheel] = true,
	[Enum.UserInputType.Keyboard] = true,
}
-- вызывается и из теста: какой ввод был последним
function UiFit.noteInput(kind)
	if kind == Enum.UserInputType.Touch then
		setTouchMode(true)
	elseif DESKTOP_INPUT[kind] then
		setTouchMode(false)
	end
end
pcall(function()
	UserInputService.LastInputTypeChanged:Connect(UiFit.noteInput)
end)
pcall(function()
	-- сенсорный экран появился или пропал (эмуляцию телефона включили или выключили посреди игры)
	UserInputService:GetPropertyChangedSignal("TouchEnabled"):Connect(function()
		setTouchMode(UserInputService.TouchEnabled == true)
	end)
end)
function UiFit.isTouch()
	return touchMode
end

-- Жест «Удара» на телефоне (зажатый палец автоатаки водит камеру): этот палец не должен нажимать другие
-- кнопки, когда проезжает по ним. HeroCombat отмечает начало и конец жеста, кнопки (умения) спрашивают.
-- После отпускания палец ещё полсекунды считается жестом: кнопка под ним срабатывает именно при отпускании.
local gestureInput, lastGestureInput, gestureEndedAt = nil, nil, -math.huge
function UiFit.startGesture(input)
	gestureInput = input
end
function UiFit.endGesture(input)
	if gestureInput == input then
		gestureInput = nil
	end
	lastGestureInput, gestureEndedAt = input, os.clock()
end
function UiFit.isGestureInput(input)
	if input == nil then
		return gestureInput ~= nil
	end
	return input == gestureInput or (input == lastGestureInput and os.clock() - gestureEndedAt < 0.5)
end


function UiFit.compact(gui)
	local a = areaOf(gui)
	return a.Y < UiFit.COMPACT_HEIGHT or a.X < UiFit.COMPACT_WIDTH
end

function UiFit.onResize(gui, fn)
	fn()
	local ok, sig = pcall(function()
		return gui:GetPropertyChangedSignal("AbsoluteSize")
	end)
	if ok and sig then
		sig:Connect(fn)
	end
	-- телефон и компьютер меняются местами и без смены размера: по последнему способу ввода
	-- (эмуляция телефона в Studio посреди игры, планшет с клавиатурой)
	UiFit.InputModeChanged:Connect(fn)
end

local function scaleOf(frame)
	local s = frame:FindFirstChildOfClass("UIScale")
	if not s then
		s = Instance.new("UIScale")
		s.Parent = frame
	end
	return s
end

-- Сторона кнопки внутри окна, уменьшенного UiFit.fit, чтобы на экране было не меньше minSide пикселей
-- (под палец): 44 при масштабе 0,6 → 74 внутри окна
function UiFit.fingerSide(frame, minSide)
	local s = frame:FindFirstChildOfClass("UIScale")
	local k = s and s.Scale or 1
	return math.ceil(minSide / math.max(k, 0.1))
end

-- Квадратная кнопка в правом верхнем углу окна (закрытие): на экране не меньше minSide при любом масштабе
function UiFit.keepCorner(button, frame, minSide, inset)
	inset = inset or 6
	local function apply()
		local side = math.max(minSide, UiFit.fingerSide(frame, minSide))
		button.AnchorPoint = Vector2.new(1, 0)
		button.Position = UDim2.new(1, -inset, 0, inset)
		button.Size = UDim2.fromOffset(side, side)
		button.ZIndex = math.max(button.ZIndex or 1, 3)
	end
	apply()
	local s = frame:FindFirstChildOfClass("UIScale")
	if s then
		s:GetPropertyChangedSignal("Scale"):Connect(apply)
	end
end

-- Нижний край верхней плашки боя (DraftUI, без полосы Roblox). Надпись нового уровня и подсказки встают под ней.
UiFit.headerBottom = 62
function UiFit.underHeader(gui)
	local inset = gui.IgnoreGuiInset and game:GetService("GuiService"):GetGuiInset().Y or 0
	return UiFit.headerBottom + inset
end

-- Строки под верхней плашкой боя, сверху вниз: полоса урока, ожидание напарника (выбор армии), подсказка про казну, вожак рядом, подсказка лагеря.
-- Каждый скрипт говорит высоту своей строки (nil — спрятана) и спрашивает её место: строки не ложатся друг на друга.
local SLOTS = { "strip", "vote", "pocket", "boss", "hint" }
local SLOT_GAP = 5
local slotHeight = {}
function UiFit.setSlot(name, height)
	slotHeight[name] = height or nil
end
function UiFit.slotShown(name)
	return slotHeight[name] ~= nil
end
-- Место строки: верх, левый край и ширина (на компьютере x = nil — по центру экрана).
-- Без имени — низ всех строк.
function UiFit.slotPlace(gui, name)
	local inset = gui.IgnoreGuiInset and game:GetService("GuiService"):GetGuiInset() or Vector2.new(0, 0)
	local card = UiFit.compact(gui) and UiFit.phoneTop(gui).card or nil
	local y = (card and card.y or UiFit.headerBottom + 6) + inset.Y
	for _, s in ipairs(SLOTS) do
		if s == name then
			break
		end
		y += slotHeight[s] and slotHeight[s] + SLOT_GAP or 0
	end
	-- планшет: мини-карта слева (до 248), строка по центру не шире свободного места
	local w = not card and UiFit.isTouch() and math.min(620, areaOf(gui).X - 2 * 256) or nil
	return y, card and card.x + inset.X or nil, card and card.w or w
end

-- Счётчик «+N в казну» (GameFX): на телефоне справа от плашки с числами (headerW — её ширина сейчас), иначе над
-- панелью армии. Возвращает левый край, середину по высоте и ширину без отступа Roblox; места нет — nil.
UiFit.armyH = 172 -- высота панели армии, ставит DraftUI
function UiFit.depositPlace(gui, headerW)
	local a = areaOf(gui)
	if not UiFit.compact(gui) then
		return 14, a.Y - 10 - UiFit.armyH - 18, 150
	end
	local top = UiFit.phoneTop(gui)
	local x = top.header.x + headerW + 6
	local w = math.min(150, (top.shop.y < top.buff.y and top.shop.x - 6 or a.X - 8) - x)
	if w < 90 then
		return nil
	end
	return x, top.header.y + top.header.h / 2, w
end

-- Место крупной надписи на экране эффектов (GameFX: уровень своей армии — big, армия врага — нет). Она встаёт под верхней
-- плашкой, её строками и мини-картой телефона, а на телефоне ещё и левее столбика умений: раньше закрывала их
-- (снимок со сборки b559c3d). skillsLeft — левый край умений на этом экране, если известен.
-- Возвращает середину по X, верх, ширину, высоту и во сколько раз крупнее надпись может вылететь.
function UiFit.bannerPlace(gui, big, skillsLeft)
	local a, under = areaOf(gui), (UiFit.slotPlace(gui))
	if not UiFit.compact(gui) then
		-- справа внизу карта шириной 300: в узком окне надпись уже, чтобы не лечь на неё
		local w, h = math.min(big and 560 or 360, math.max(a.X - 640, 240)), big and 96 or 44
		return a.X / 2, math.max(math.floor(a.Y * (big and 0.3 or 0.2) - h / 2), under + 4), w, h, math.min(big and 1.8 or 1.3, a.X / w)
	end
	local scores = UiFit.phoneTop(gui).scores
	local inset = gui.IgnoreGuiInset and game:GetService("GuiService"):GetGuiInset().Y or 0
	local col = UiFit.skillColumn(gui)
	local right = (skillsLeft or a.X + col.right - col.side) - 10
	local w, h = math.min(big and 320 or 240, right - 4), big and 52 or 28
	local x = math.min(a.X / 2, right - w / 2)
	return x, math.max(under, scores.y + scores.h + inset) + 4, w, h, math.clamp(2 * (math.min(x, right - x) - 2) / w, 1, 1.5)
end

function UiFit.scaleTo(frame, value)
	scaleOf(frame).Scale = value
end

-- opts: margin, top (сколько пикселей сверху занято), bottom, maxScale, minScale, x (доля ширины для центра),
--       when (функция: подгонять только когда она вернёт true, иначе окно остаётся как его расставил скрипт)
function UiFit.fit(frame, opts)
	opts = opts or {}
	local gui = frame:FindFirstAncestorOfClass("ScreenGui")
	local uiScale = scaleOf(frame)
	if not opts.when then
		frame.Active = true
	end
	-- как окно стояло до подгонки: вернуть, когда условие when выключится (телефон повернули, окно растянули)
	local before = nil
	local function apply()
		if opts.when and not opts.when() then
			if before then
				uiScale.Scale, frame.AnchorPoint, frame.Position = before.scale, before.anchor, before.position
				before = nil
			end
			return
		end
		before = before or { scale = uiScale.Scale, anchor = frame.AnchorPoint, position = frame.Position }
		local a = areaOf(gui)
		local m = opts.margin or UiFit.MARGIN
		local top, bottom = opts.top or 0, opts.bottom or 0
		if type(bottom) == "function" then -- место снизу зависит от экрана
			bottom = bottom()
		end
		local w = frame.Size.X.Offset + frame.Size.X.Scale * a.X
		local h = frame.Size.Y.Offset + frame.Size.Y.Scale * a.Y
		local availW, availH = a.X - 2 * m, a.Y - 2 * m - top - bottom
		local s = math.min(opts.maxScale or 1, availW / math.max(w, 1), availH / math.max(h, 1))
		s = math.max(s, opts.minScale or 0.5)
		uiScale.Scale = s
		frame.AnchorPoint = Vector2.new(0.5, 0.5)
		-- центр области между занятыми полосами
		local cy = m + top + availH / 2
		frame.Position = UDim2.new(opts.x or 0.5, 0, 0, cy)
	end
	UiFit.onResize(gui, apply)
	frame:GetPropertyChangedSignal("Size"):Connect(apply)
	return apply
end

-- Правый край зоны, где Roblox ловит палец джойстика: кнопки под левый большой палец не ставим
function UiFit.joystickRight(gui)
	return UiFit.area(gui).X * JOYSTICK_SHARE
end

return UiFit
