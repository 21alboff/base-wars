-- Проверки общей темы интерфейса (запуск: python3 tests/theme.py). Склеивается после заглушки Roblox
-- и модуля Theme: здесь доступны Theme, Instance, Color3, UDim2, Vector2, Enum.

local failed, total = 0, 0
local function check(ok, text)
	total += 1
	if not ok then
		failed += 1
		print("ОШИБКА: " .. text)
	end
end

local function make(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do
		o[k] = v
	end
	o.Parent = parent
	return o
end

local LAYOUT = { "Position", "Size", "AnchorPoint", "Visible", "ZIndex" }
local function untouched(list)
	for _, o in ipairs(list) do
		for _, k in ipairs(LAYOUT) do
			if o:writes(k) > 0 then
				return false, o.Name .. "." .. k
			end
		end
		if o:FindFirstChildOfClass("UIScale") then
			return false, o.Name .. ": UIScale"
		end
	end
	return true
end

-- Обходит дерево как UiSkin: родитель раньше детей
local function skinTree(root)
	Theme.skin(root)
	for _, c in ipairs(root:GetChildren()) do
		skinTree(c)
	end
end

local screen = Instance.new("ScreenGui")

-- номера картинок настоящие; дальше проверяем вид без картинок, а стиль «Знаки» ставит свои
for key, id in pairs(Theme.Icons) do
	check(type(id) == "string" and id:match("^rbxassetid://%d+$") ~= nil, "у картинки " .. key .. " есть номер в Roblox")
	Theme.Icons[key] = ""
end

------------------------------------------------------------------
-- Цвета
------------------------------------------------------------------
check(Theme.isDark(Color3.fromRGB(25, 25, 35)), "фон старых панелей считается тёмным")
check(Theme.isDark(Color3.fromRGB(40, 18, 20)), "тёмно-красная подложка здоровья считается тёмной")
check(not Theme.isDark(Color3.fromRGB(60, 170, 80)), "зелёная кнопка не тёмная")
check(not Theme.isDark(Color3.fromRGB(220, 60, 60)), "красное заполнение здоровья не тёмное")
check(Theme.remap(Color3.fromRGB(60, 170, 80)) == Theme.Colors.Primary, "зелёная кнопка -> зелёный темы")
check(Theme.remap(Color3.fromRGB(70, 110, 200)) == Theme.Colors.Blue, "синяя кнопка -> синий темы")
check(Theme.remap(Color3.fromRGB(240, 196, 70)) == Color3.fromRGB(240, 196, 70), "яркие цвета (золото казны) не трогаются")
do
	local _, _, v1 = Theme.remap(Color3.fromRGB(45, 50, 60), "button"):ToHSV()
	local _, _, v2 = Theme.remap(Color3.fromRGB(60, 64, 80), "button"):ToHSV()
	check(v2 > v1, "светлее было — светлее и осталось (различие «выбрано / не выбрано»)")
end

------------------------------------------------------------------
-- Окно с заголовком, полосой казны и кнопкой: оформление есть, раскладка та же
------------------------------------------------------------------
local panel = make("Frame", { Name = "ArmyPanel", Size = UDim2.fromOffset(300, 134), Position = UDim2.new(0, 10, 1, -144),
	BackgroundColor3 = Color3.fromRGB(25, 25, 35), BackgroundTransparency = 0.2 }, screen)
local title = make("TextLabel", { Name = "Title", Size = UDim2.new(1, -16, 0, 22), BackgroundTransparency = 1,
	Font = Enum.Font.GothamBold, TextSize = 16, TextColor3 = Color3.new(1, 1, 1) }, panel)
local track = make("Frame", { Name = "Track", Size = UDim2.new(1, -16, 0, 16), BackgroundColor3 = Color3.fromRGB(55, 50, 40) }, panel)
local fill = make("Frame", { Name = "Fill", Size = UDim2.fromScale(0.4, 1), BackgroundColor3 = Color3.fromRGB(240, 196, 70) }, track)
local note = make("TextLabel", { Name = "Note", Size = UDim2.new(1, -16, 0, 40), BackgroundTransparency = 1,
	Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = Color3.fromRGB(200, 200, 210) }, panel)
local start = make("TextButton", { Name = "Start", Size = UDim2.fromOffset(220, 50), Position = UDim2.new(0.5, -230, 0.5, -25),
	BackgroundColor3 = Color3.fromRGB(60, 170, 80), Font = Enum.Font.GothamBold, TextSize = 20, TextColor3 = Color3.new(1, 1, 1), Text = "Бой с ботом" }, screen)
local overlay = make("Frame", { Name = "Dim", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.5 }, screen)
local all = { panel, title, track, fill, note, start, overlay }
for _, o in ipairs(all) do
	o:resetWrites()
end
skinTree(screen)

local ok, what = untouched(all)
check(ok, "тема не трогает раскладку: " .. tostring(what))
check(panel:GetAttribute("ThemeRole") == "panel", "тёмное окно — панель")
if Theme.STYLE == "sigil" then
	check(panel:FindFirstChildOfClass("UIStroke") and panel:FindFirstChildOfClass("UIStroke").Color == Theme.Colors.Edge, "«Знаки»: у панели тонкая светлая кромка, без золота")
else
	check(panel:FindFirstChildOfClass("UIStroke") and panel:FindFirstChildOfClass("UIStroke").Color == Theme.Colors.Trim, "у панели золотая рамка")
end
check((Theme.GLASS or panel:FindFirstChildOfClass("UIGradient") ~= nil) and panel:FindFirstChildOfClass("UICorner") ~= nil, "у панели градиент и скругление")
check(panel.BackgroundTransparency == 0.2, "прозрачность панели после появления та же")
check(title:GetAttribute("ThemeRole") == "title" and title.TextColor3 == Theme.Colors.Title, "заголовок окна — золотом")
check(title.FontFace == Theme.Fonts.Title, "заголовок окна — шрифтом заголовков")
check(track:GetAttribute("ThemeRole") == "track" and track.BackgroundColor3 == Theme.Colors.Track, "низкая тёмная рамка с заполнением — полоса")
check(fill:GetAttribute("ThemeRole") == "fill" and fill.BackgroundColor3 == Color3.fromRGB(240, 196, 70), "заполнение полосы сохраняет цвет")
check(note.FontFace.Family == Font.fromEnum(Enum.Font.Gotham).Family, "обычный текст остаётся рубленым шрифтом")
check(start.BackgroundColor3 == Theme.Colors.Primary, "зелёная кнопка в цвете темы")
check(Theme.contrast(start.TextColor3, start.BackgroundColor3) >= 4.5 or start.TextStrokeTransparency <= 0.35, "текст кнопки читается на её заливке")
check(start:FindFirstChildOfClass("UIStroke") ~= nil, "у кнопки обводка")
check(overlay:GetAttribute("ThemeRole") == "seen" and overlay:FindFirstChildOfClass("UIStroke") == nil, "чёрное затемнение не оформляется")

-- «Гербы рас»: у окна лента цвета расы сверху и два золотых ромба; раскладка окна от этого не меняется
if Theme.STYLE == "heraldic" then
	local ribbon = panel:FindFirstChild("ThemeRibbon")
	check(ribbon ~= nil and ribbon:GetAttribute("ThemeRole") == "deco", "у окна есть лента расы")
	check(ribbon and ribbon.BackgroundColor3 == Theme.raceColor(), "лента окна — цвета расы игрока")
	local gems = 0
	for _, c in ipairs(panel:GetChildren()) do
		if c.Name == "ThemeGem" then
			gems += 1
		end
	end
	check(gems == 2, "два золотых ромба по верхним углам окна")
	check(track:FindFirstChild("ThemeRibbon") == nil, "у полос ленты нет")
	Theme.skin(ribbon)
	check(ribbon:FindFirstChildOfClass("UIStroke") == nil, "тема не оформляет собственные украшения")
end

-- Скрипт сменил цвет кнопки (выбор сложности) — тема переводит и его, обводка темнее заливки
start.BackgroundColor3 = Color3.fromRGB(45, 50, 60)
local h, s = start.BackgroundColor3:ToHSV()
check(math.abs(h - (Theme.GLASS and 0.57 or 0.64)) < 0.02 and s > 0.3, "новый тёмный цвет кнопки переведён в палитру")
local st = start:FindFirstChildOfClass("UIStroke")
if Theme.STYLE == "heraldic" then
	check(st.Color == Theme.Colors.Gilt, "«Гербы рас»: кнопка в золотой оправе при любом цвете")
elseif Theme.STYLE == "sigil" then
	check(st.Color == Theme.Colors.Edge, "«Знаки»: у кнопки тонкая светлая кромка при любом цвете")
else
	check(st.Color.R < start.BackgroundColor3.R, "обводка кнопки следует за цветом и темнее его")
end
start.BackgroundColor3 = Color3.fromRGB(60, 170, 80)
check(start.BackgroundColor3 == Theme.Colors.Primary, "обратно зелёная — снова зелёный темы")

-- Бледно-жёлтый текст на янтарной кнопке («Учебный матч» в Studio почти не читался) — тема делает его читаемым
local tut = make("TextButton", { Name = "TutorialLobbyButton", Size = UDim2.fromOffset(220, 46), BackgroundColor3 = Color3.fromRGB(200, 150, 40),
	Font = Enum.Font.GothamBold, TextSize = 18, TextColor3 = Color3.fromRGB(255, 240, 200), Text = "Учебный матч" }, screen)
make("UIStroke", { Thickness = 0 }, tut)
Theme.skin(tut)
local mid = Color3.new(tut.BackgroundColor3.R * 0.87, tut.BackgroundColor3.G * 0.87, tut.BackgroundColor3.B * 0.87)
check(Theme.contrast(tut.TextColor3, mid) >= 4.5 or (Theme.contrast(tut.TextColor3, mid) >= 3 and tut.TextStrokeTransparency <= 0.35),
	"«Учебный матч»: текст читается (контраст " .. string.format("%.1f", Theme.contrast(tut.TextColor3, mid)) .. ")")
tut.TextColor3 = Color3.fromRGB(255, 214, 80)
check(Theme.contrast(tut.TextColor3, mid) >= 3, "жёлтый текст, поставленный скриптом позже, тоже исправлен")
-- Метка внутри кнопки (карточки режимов) держит контраст с заливкой кнопки
local modeCard = make("TextButton", { Size = UDim2.fromOffset(160, 90), BackgroundColor3 = Color3.fromRGB(60, 170, 80), Text = "" }, screen)
local modeName = make("TextLabel", { Size = UDim2.new(1, 0, 0, 24), BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextSize = 14, TextColor3 = Color3.fromRGB(225, 230, 240) }, modeCard)
skinTree(modeCard)
check(Theme.contrast(modeName.TextColor3, modeCard.BackgroundColor3) >= 3, "надпись на зелёной карточке режима читается")
-- Цвета кнопок, которые скрипты ставят сами: на средних белый с обводкой, на светлых тёмный.
-- «Взять квест» в Studio была чёрным по зелёному.
for _, v in ipairs({ { 46, 140, 80, true }, { 63, 111, 196, true }, { 70, 160, 80, true }, { 150, 120, 40, true }, { 150, 112, 40, true },
	{ 200, 90, 70, true }, { 220, 60, 60, true }, { 110, 60, 60, true }, { 70, 74, 90, true }, { 200, 150, 40, false }, { 240, 196, 70, false }, { 255, 214, 110, false } }) do
	local fill = Color3.fromRGB(v[1], v[2], v[3])
	for _, before in ipairs({ Color3.new(1, 1, 1), Theme.DARK_TEXT }) do
		local col, outline = Theme.readable(before, fill)
		local name = string.format("заливка %d,%d,%d", v[1], v[2], v[3])
		if v[4] then
			check(col == Color3.new(1, 1, 1) and (outline or Theme.contrast(col, fill) >= 4.5) and Theme.contrast(col, fill) >= 3, name .. ": текст белый и читается")
		else
			local low = Color3.new(fill.R * 0.74, fill.G * 0.74, fill.B * 0.74)
			check(col == Theme.DARK_TEXT and Theme.contrast(col, low) >= 3, name .. ": текст тёмный и читается даже внизу кнопки")
		end
	end
end
local ringed = make("TextButton", { Size = UDim2.fromOffset(220, 46), BackgroundColor3 = Color3.fromRGB(46, 140, 80), TextColor3 = Color3.new(1, 1, 1), Text = "Взять квест" }, screen)
local ringStroke = make("UIStroke", { Thickness = 3 }, ringed)
Theme.skin(ringed)
check(ringed.TextColor3 == Color3.new(1, 1, 1) and (ringed.TextStrokeTransparency <= 0.35 or Theme.contrast(ringed.TextColor3, ringed.BackgroundColor3) >= 4.5), "«Взять квест»: белый текст читается")
check(ringStroke.ApplyStrokeMode == Enum.ApplyStrokeMode.Border, "рамка кнопки обводит кнопку, а не буквы («Обучение» расплывалось)")
-- Скрытая кнопка получила размер позже («Выйти из матча», «В бой»): тема оформляет её, когда размер появился
local late = make("TextButton", { Size = UDim2.fromOffset(-12, 44), BackgroundColor3 = Color3.fromRGB(60, 170, 80), TextColor3 = Color3.new(1, 1, 1), Text = "В бой" }, screen)
late.AbsoluteSize = Vector2.new(-12, 44)
Theme.skin(late)
check(late:GetAttribute("ThemeRole") ~= "button", "кнопка без размера ещё не оформлена")
late.AbsoluteSize = Vector2.new(190, 34)
check(late:GetAttribute("ThemeRole") == "button" and late.BackgroundColor3 == Theme.Colors.Primary, "кнопка оформлена, когда получила размер")
-- Все кнопки темы: белый текст читается на любой из них
for kind, c in pairs({ Primary = Theme.Colors.Primary, Blue = Theme.Colors.Blue, Danger = Theme.Colors.Danger, Gold = Theme.Colors.Gold, Neutral = Theme.Colors.Neutral }) do
	local col = Theme.readable(Color3.new(1, 1, 1), c)
	check(col == Color3.new(1, 1, 1), "кнопка " .. kind .. ": текст белый")
	check(Theme.contrast(col, c) >= 4.5, "кнопка " .. kind .. ": контраст текста не меньше 4,5 даже у светлого верха")
end

------------------------------------------------------------------
-- Чужие рамки, NoTheme, мелкие кнопки, карточки
------------------------------------------------------------------
local card = make("TextButton", { Name = "RaceCard", Size = UDim2.fromOffset(200, 118), BackgroundColor3 = Color3.fromRGB(120, 40, 40), Text = "" }, screen)
card:SetAttribute("OwnColor", true)
local own = make("UIStroke", { Color = Color3.fromRGB(255, 220, 110), Thickness = 3 }, card)
local cardName = make("TextLabel", { Size = UDim2.new(1, -16, 0, 22), BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextSize = 16, TextColor3 = Color3.new(1, 1, 1) }, card)
local slot = make("TextButton", { Name = "Slot_Q", Size = UDim2.fromOffset(96, 96), BackgroundColor3 = Color3.fromRGB(30, 30, 38) }, screen)
local cd = make("TextLabel", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Font = Enum.Font.GothamBlack, TextSize = 26 }, slot)
local map = make("Frame", { Name = "Map", Size = UDim2.fromOffset(150, 79), BackgroundColor3 = Color3.fromRGB(52, 78, 50) }, screen)
map:SetAttribute("NoTheme", true)
local dot = make("Frame", { Name = "Dot", Size = UDim2.fromOffset(6, 6), BackgroundColor3 = Color3.fromRGB(30, 30, 30) }, map)
local tiny = make("Frame", { Name = "Tick", Size = UDim2.fromOffset(2, 40), BackgroundColor3 = Color3.fromRGB(30, 30, 30) }, screen)
for _, o in ipairs({ card, cardName, slot, cd, map, dot, tiny }) do
	o:resetWrites()
end
skinTree(screen)
ok, what = untouched({ card, cardName, slot, cd, map, dot, tiny })
check(ok, "тема не трогает раскладку (карточки, умения, карта): " .. tostring(what))
check(card:FindFirstChildOfClass("UIStroke") == own and own.Color == Color3.fromRGB(255, 220, 110) and own.Thickness == 3,
	"своя рамка карточки (выбранная раса) не перезаписана")
check(card.BackgroundColor3 == Color3.fromRGB(120, 40, 40), "цвет расы на карточке остался")
check(cardName.FontFace == Theme.Fonts.Title and Theme.contrast(cardName.TextColor3, card.BackgroundColor3) >= 4.5, "имя расы на карточке — шрифтом заголовков и читается")
check(cd.FontFace.Family == Font.fromEnum(Enum.Font.GothamBlack).Family, "цифры перезарядки на маленькой кнопке — прежним шрифтом")
check(map:GetAttribute("ThemeRole") == nil and map.BackgroundColor3 == Color3.fromRGB(52, 78, 50), "NoTheme: поле карты не перекрашено")
check(dot:GetAttribute("ThemeRole") == nil, "NoTheme действует и на всё внутри")
check(tiny:FindFirstChildOfClass("UIStroke") == nil, "тонкие риски не оформляются")

-- Окно вложено в окно: внутреннее — «строка», с тонкой рамкой, без появления
local shop = make("Frame", { Name = "Shop", Size = UDim2.fromOffset(520, 400), BackgroundColor3 = Color3.fromRGB(32, 26, 36) }, screen)
local row = make("Frame", { Name = "Row", Size = UDim2.new(1, -24, 0, 52), BackgroundColor3 = Color3.fromRGB(60, 48, 70) }, shop)
local rowName = make("TextLabel", { Size = UDim2.new(1, -120, 0, 22), BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextSize = 16, TextColor3 = Color3.new(1, 1, 1) }, row)
skinTree(screen)
check(shop:GetAttribute("ThemeRole") == "panel" and row:GetAttribute("ThemeRole") == "chip", "строка лавки внутри окна — карточка-строка")
check(row:FindFirstChildOfClass("UIStroke").Thickness < shop:FindFirstChildOfClass("UIStroke").Thickness
	or row:FindFirstChildOfClass("UIStroke").Transparency > shop:FindFirstChildOfClass("UIStroke").Transparency, "у строки рамка тоньше или бледнее, чем у окна")
check(row:FindFirstChild("ThemeRibbon") == nil, "у строки внутри окна ленты нет, она только у самого окна")
check(rowName.TextColor3 == Theme.Colors.Text and rowName.FontFace == Theme.Fonts.Title, "название товара — светлым шрифтом заголовков")

-- Появление окна: прозрачность возвращается к своей
shop.BackgroundTransparency = 0.1
shop.Visible = false
shop.Visible = true
check(math.abs(shop.BackgroundTransparency - 0.1) < 1e-6, "после появления окна прозрачность та же, что задал скрипт")

-- Повторный проход ничего не дублирует
local strokes = 0
for _, c in ipairs(panel:GetChildren()) do
	if c.ClassName == "UIStroke" then
		strokes += 1
	end
end
skinTree(screen)
check(strokes == 1, "одна рамка на панель, повторный проход не добавляет")

-- Скрипт добавил свою рамку после темы (Chosen у карточки режима группы): рамка темы уходит, своя остаётся
local mode = make("TextButton", { Size = UDim2.fromOffset(160, 90), BackgroundColor3 = Color3.fromRGB(45, 50, 60), Text = "" }, screen)
Theme.skin(mode)
local chosen = make("UIStroke", { Name = "Chosen", Color = Color3.fromRGB(255, 220, 110), Thickness = 3 }, mode)
local strokesNow = 0
for _, c in ipairs(mode:GetChildren()) do
	if c.ClassName == "UIStroke" then
		strokesNow += 1
	end
end
check(strokesNow == 1 and mode:FindFirstChildOfClass("UIStroke") == chosen, "своя рамка Chosen, добавленная позже, не перекрыта рамкой темы")

-- Число на золотой полосе (коллекция, казна): плотная тёмная обводка
local bar2 = make("Frame", { Size = UDim2.fromOffset(200, 16), BackgroundColor3 = Color3.fromRGB(30, 30, 38) }, panel)
make("Frame", { Size = UDim2.fromScale(0.5, 1), BackgroundColor3 = Color3.fromRGB(240, 196, 70) }, bar2)
local num = make("TextLabel", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.GothamBold, TextSize = 12 }, bar2)
skinTree(bar2)
check(num.TextStrokeTransparency <= 0.1, "число на яркой полосе — с плотной тёмной обводкой")

-- Оформленные плашки: двойная рамка, скобы по углам, орнамент под заголовком, глянец кнопок.
-- Всё это украшения поверх окна: раскладка окна и детей не меняется, украшения тема сама не оформляет.
if Theme.ORNATE then
	local inset = panel:FindFirstChild("ThemeInset")
	check(inset ~= nil and inset:FindFirstChildOfClass("UIStroke") ~= nil, "у окна вторая тонкая рамка внутри")
	check(inset and inset.ZIndex < panel.ZIndex, "внутренняя рамка под содержимым окна")
	local brackets = 0
	for _, c in ipairs(panel:GetChildren()) do
		if c.Name == "ThemeBracket" then
			brackets += 1
		end
	end
	check(brackets == 8, "золотые скобы во всех четырёх углах окна")
	check(title:FindFirstChild("ThemeUnderline") ~= nil, "под заголовком окна золотая черта")
	check(note:FindFirstChild("ThemeUnderline") == nil, "под обычным текстом черты нет")
	check(start:FindFirstChild("ThemeGloss") ~= nil and start:FindFirstChild("ThemeLip") ~= nil, "у кнопки глянцевая шапка и тёмная кромка")
	check(row:FindFirstChild("ThemeInset") == nil, "у строк внутри окна двойной рамки нет")
	local smallBtn = make("TextButton", { Size = UDim2.fromOffset(70, 18), BackgroundColor3 = Color3.fromRGB(45, 50, 60) }, screen)
	Theme.skin(smallBtn)
	check(smallBtn:FindFirstChild("ThemeGloss") == nil, "у совсем низких кнопок глянца нет")
	local listPanel = make("Frame", { Size = UDim2.fromOffset(300, 200), BackgroundColor3 = Color3.fromRGB(25, 25, 35) }, screen)
	make("UIListLayout", {}, listPanel)
	Theme.skin(listPanel)
	check(listPanel:FindFirstChild("ThemeInset") == nil and listPanel:FindFirstChild("ThemeBracket") == nil, "окно с автораскладкой не получает украшений (они встали бы в список)")
	local ok2, what2 = untouched({ panel, title, track, fill, note, start })
	check(ok2, "после украшений раскладка та же: " .. tostring(what2))
	for _, d in ipairs({ inset, title:FindFirstChild("ThemeUnderline"), start:FindFirstChild("ThemeGloss") }) do
		Theme.skin(d)
		check(d:FindFirstChildOfClass("UIStroke") == nil or d == inset, "украшение " .. d.Name .. " тема не оформляет")
	end
end


-- Нарисованные плашки: когда в Theme.Assets есть номера картинок, окна, кнопки, полосы и заголовки
-- получают картинку (9-slice), а раскладка по-прежнему не меняется
if Theme.STYLE == "heraldic" then
	for k in pairs(Theme.Assets) do
		Theme.Assets[k] = "rbxassetid://1"
	end
	local scr = Instance.new("ScreenGui")
	local win = make("Frame", { Name = "Win", Size = UDim2.fromOffset(320, 200), BackgroundColor3 = Color3.fromRGB(25, 25, 35), BackgroundTransparency = 0.1 }, scr)
	local head = make("TextLabel", { Name = "Head", Size = UDim2.new(1, 0, 0, 24), BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold, TextSize = 18, TextColor3 = Color3.new(1, 1, 1), Text = "Магазин" }, win)
	local bar = make("Frame", { Name = "Bar", Size = UDim2.new(1, -20, 0, 16), BackgroundColor3 = Color3.fromRGB(30, 30, 38) }, win)
	local barFill = make("Frame", { Name = "BarFill", Size = UDim2.fromScale(0.5, 1), BackgroundColor3 = Color3.fromRGB(240, 196, 70) }, bar)
	local buy = make("TextButton", { Name = "Buy", Size = UDim2.fromOffset(140, 40), BackgroundColor3 = Color3.fromRGB(60, 170, 80),
		Font = Enum.Font.GothamBold, TextSize = 16, TextColor3 = Color3.new(1, 1, 1), Text = "Купить" }, win)
	local race = make("TextButton", { Name = "Race", Size = UDim2.fromOffset(140, 40), BackgroundColor3 = Color3.fromRGB(200, 40, 200), Text = "Эльфы" }, win)
	local items = { win, head, bar, barFill, buy, race }
	for _, o in ipairs(items) do
		o:resetWrites()
	end
	skinTree(scr)
	local plaque = win:FindFirstChild("ThemePlaque")
	check(plaque ~= nil and plaque.ClassName == "ImageLabel" and plaque.ScaleType == Enum.ScaleType.Slice, "окно получает нарисованную рамку (9-slice)")
	check(plaque and plaque.ImageTransparency == 0.1 and win.BackgroundTransparency == 1, "фон окна под картинкой, прозрачность окна перешла на картинку")
	check(plaque and plaque.ZIndex < head.ZIndex, "картинка окна под заголовком и кнопками")
	check(win:FindFirstChild("ThemeRibbon") == nil and win:FindFirstChild("ThemeInset") == nil, "у нарисованного окна нет кодовых ленты и скоб")
	local rib = win:FindFirstChild("ThemeRibbonImage")
	check(rib ~= nil and rib.ZIndex < head.ZIndex, "под заголовком окна нарисованная лента, ниже букв")
	check(head:FindFirstChild("ThemeUnderline") == nil, "с лентой золотая черта не нужна")
	check(bar:FindFirstChild("ThemeBarRim") ~= nil and bar:FindFirstChild("ThemeBarRim").ZIndex >= barFill.ZIndex, "у полосы нарисованная оправа поверх заливки")
	local face = buy:FindFirstChild("ThemePlaque")
	check(face ~= nil and buy.BackgroundTransparency == 1, "зелёная кнопка из картинки")
	check(buy:FindFirstChild("ThemeGloss") == nil or buy:FindFirstChild("ThemeGloss").Visible == false, "у нарисованной кнопки нет кодового глянца")
	check(race:FindFirstChild("ThemePlaque") == nil and race.BackgroundTransparency == 0, "кнопка своего цвета (раса) остаётся кодовой")
	-- скрипт делает кнопку недоступной: прозрачность уходит на картинку
	buy.BackgroundTransparency = 0.5
	check(face and face.ImageTransparency == 0.5 and buy.BackgroundTransparency == 1, "прозрачность кнопки от скрипта переходит на картинку")
	-- скрипт перекрашивает кнопку в красный: картинка тоже красная
	buy.BackgroundColor3 = Color3.fromRGB(150, 70, 60)
	check(face and face.Image == Theme.asset("button_red"), "перекрашенная кнопка меняет картинку")
	buy.BackgroundColor3 = Color3.fromRGB(200, 40, 200)
	check(buy:FindFirstChild("ThemePlaque") == nil and buy.BackgroundTransparency < 1, "кнопка своего цвета снова кодовая, фон вернулся")
	local okp, whatp = untouched(items)
	check(okp, "нарисованные плашки не меняют раскладку: " .. tostring(whatp))
	-- окно со списком (UIListLayout): картинка встала бы в список, поэтому окно остаётся кодовым
	local listWin = make("Frame", { Size = UDim2.fromOffset(300, 200), BackgroundColor3 = Color3.fromRGB(25, 25, 35) }, scr)
	make("UIListLayout", {}, listWin)
	Theme.skin(listWin)
	check(listWin:FindFirstChild("ThemePlaque") == nil and listWin.BackgroundTransparency == 0, "окно со списком без картинки")
	for k in pairs(Theme.Assets) do
		Theme.Assets[k] = ""
	end
end


-- «Знаки и цвет расы»: рисованные иконки на плитках у широких кнопок, гербы рас на карточках,
-- отсвет цвета расы у окон. Раскладка кнопок и карточек не меняется, текст сдвигается только отступом внутри.
if Theme.STYLE == "sigil" then
	local scr = Instance.new("ScreenGui")
	local plain = make("TextButton", { Name = "Plain", Size = UDim2.fromOffset(220, 50), BackgroundColor3 = Color3.fromRGB(60, 170, 80), Text = "Бой с ботом" }, scr)
	Theme.skin(plain)
	check(plain:FindFirstChild("ThemeSign") == nil and plain.BackgroundColor3 == Theme.Colors.Primary, "без загруженной иконки кнопка обычная, своего цвета")
	for k in pairs(Theme.Icons) do
		Theme.Icons[k] = "rbxassetid://2"
	end
	check(Theme.iconFor("БОЙ С БОТОМ") == "battle" and Theme.iconFor("Класс: Тайная магия") == "hat" and Theme.iconFor("Моя база") == "castle", "иконка по тексту кнопки, большие буквы не мешают")
	check(Theme.iconFor("Сложный") == nil, "у кнопок без подходящего слова иконки нет")
	local bot = make("TextButton", { Name = "Bot", Size = UDim2.fromOffset(220, 50), BackgroundColor3 = Color3.fromRGB(60, 170, 80), Text = "Бой с ботом",
		Font = Enum.Font.GothamBold, TextSize = 18, TextColor3 = Color3.new(1, 1, 1) }, scr)
	local small = make("TextButton", { Name = "Small", Size = UDim2.fromOffset(60, 26), BackgroundColor3 = Color3.fromRGB(60, 170, 80), Text = "Бой" }, scr)
	local win = make("Frame", { Name = "Win", Size = UDim2.fromOffset(320, 200), BackgroundColor3 = Color3.fromRGB(25, 25, 35) }, scr)
	local card = make("TextButton", { Name = "Card", Size = UDim2.fromOffset(200, 120), BackgroundColor3 = Color3.fromRGB(110, 30, 30), Text = "" }, win)
	local cardName = make("TextLabel", { Name = "CardName", Size = UDim2.new(1, -16, 0, 22), BackgroundTransparency = 1, Text = "Королевство",
		Font = Enum.Font.GothamBold, TextSize = 16, TextColor3 = Color3.new(1, 1, 1) }, card)
	local items = { bot, small, win, card, cardName }
	for _, o in ipairs(items) do
		o:resetWrites()
	end
	skinTree(scr)
	-- стекло: тон остаётся у самой кнопки, у «Знаков» он уходит на плитку
	local function face(c)
		return Theme.GLASS and c or Theme.Colors.Plate
	end
	local tile = bot:FindFirstChild("ThemeSign")
	check(tile ~= nil and tile:FindFirstChild("ThemeSignIcon") ~= nil, "широкая кнопка «Бой с ботом» получает плитку с иконкой")
	check(bot.BackgroundColor3 == face(Theme.Colors.Primary) and tile and (Theme.GLASS and tile.BackgroundTransparency == 1 or tile.BackgroundColor3 == Theme.Colors.Primary), "кнопка со знаком: плашка и плитка нужного цвета")
	local pad = bot:FindFirstChild("ThemeSignPad")
	check(pad ~= nil and pad.PaddingLeft.Offset >= 40, "текст сдвинут вправо отступом, чтобы не лёг на иконку")
	check(tile and pad and tile.Position.X.Offset + pad.PaddingLeft.Offset == 5, "отступ не сдвигает саму плитку: она у левого края кнопки")
	check(Theme.contrast(bot.TextColor3, bot.BackgroundColor3) >= 4.5, "текст на тёмной плашке читается")
	check(small:FindFirstChild("ThemeSign") == nil, "у маленькой кнопки знака нет, ей тесно")
	-- скрипт отмечает выбор: красит кнопку — цвет уходит на плитку, плашка остаётся тёмной
	bot.BackgroundColor3 = Color3.fromRGB(70, 110, 200)
	check(bot.BackgroundColor3 == face(Theme.Colors.Blue) and (Theme.GLASS or tile.BackgroundColor3 == Theme.Colors.Blue), "перекрашенная кнопка: цвет сменился")
	-- текст сменился на тот, у которого нет иконки: знак уходит, кнопке возвращается её цвет
	bot.Text = "Отмена"
	check(not tile.Visible and bot.BackgroundColor3 == Theme.Colors.Blue and pad.PaddingLeft.Offset == 0, "без знака кнопка снова своего цвета и без отступа")
	bot.Text = "Бой с ботом и ещё длинные слова"
	check(not tile.Visible and pad.PaddingLeft.Offset == 0, "длинной надписи не хватает места: кнопка без знака, текст не наезжает")
	bot.Text = "Бой с игроком"
	check(tile.Visible and tile:FindFirstChild("ThemeSignIcon").Image == Theme.icon("sword"), "новый текст — новая иконка")
	check(Theme.GLASS and win:FindFirstChild("ThemeGlow") == nil or win:FindFirstChild("ThemeGlow") ~= nil and win:FindFirstChild("ThemeGlow").ZIndex < card.ZIndex, "у окна отсвет цвета расы под содержимым")
	check(card:FindFirstChild("ThemeEmblem") ~= nil, "на карточке расы её герб")
	local emblem = card:FindFirstChild("ThemeEmblem")
	check(emblem and emblem.Size.Y.Offset <= 120 and (card:GetAttribute("EmblemWidth") or 0) > 0, "герб помещается в карточку, и карточка знает его ширину")
	-- окно уменьшено под маленький экран (UIScale 0.6): герб и плитка считаются от полного размера, иначе ужмутся дважды
	local tight = make("Frame", { Name = "Tight", Size = UDim2.fromOffset(320, 200), BackgroundColor3 = Color3.fromRGB(25, 25, 35) }, scr)
	make("UIScale", { Scale = 0.6 }, tight)
	local tCard = make("TextButton", { Size = UDim2.fromOffset(200, 84), BackgroundColor3 = Color3.fromRGB(110, 30, 30), Text = "" }, tight)
	make("TextLabel", { Size = UDim2.fromOffset(180, 22), BackgroundTransparency = 1, Text = "Королевство" }, tCard)
	local tBot = make("TextButton", { Size = UDim2.fromOffset(220, 50), BackgroundColor3 = Color3.fromRGB(60, 170, 80), Text = "Бой с ботом" }, tight)
	tCard.AbsoluteSize = Vector2.new(120, 50)
	tBot.AbsoluteSize = Vector2.new(132, 30)
	skinTree(tight)
	local tEmblem, tTile = tCard:FindFirstChild("ThemeEmblem"), tBot:FindFirstChild("ThemeSign")
	check(tEmblem and tEmblem.Size.Y.Offset >= 76, "в уменьшенном окне герб не ужимается второй раз")
	check(tTile and tTile.Size.Y.Offset == 40, "в уменьшенном окне плитка кнопки не ужимается второй раз")
	local glow = win:FindFirstChild("ThemeGlow")
	local base, jade, a = Theme.Colors.Panel, Color3.fromRGB(60, 160, 120), glow and 1 - glow.BackgroundTransparency or 0
	local lit = Color3.new(base.R + (jade.R - base.R) * a, base.G + (jade.G - base.G) * a, base.B + (jade.B - base.B) * a)
	check(Theme.contrast(Theme.Colors.Muted, lit) >= 4.5, "приглушённый текст читается на самом светлом отсвете расы")
	-- окна, созданные скриптом, рисуются в общем порядке слоёв (Global): знак обязан появиться и там,
	-- а его номер слоя быть не ниже кнопки, иначе его закроет плашка (в игре иконок не было видно)
	local scrG = Instance.new("ScreenGui")
	scrG.ZIndexBehavior = Enum.ZIndexBehavior.Global
	local gBot = make("TextButton", { Size = UDim2.fromOffset(220, 50), BackgroundColor3 = Color3.fromRGB(60, 170, 80), Text = "Бой с ботом", ZIndex = 3 }, scrG)
	local gHome = make("TextButton", { Size = UDim2.fromOffset(68, 52), BackgroundColor3 = Color3.fromRGB(60, 100, 190), Text = "Замок", TextSize = 11, ZIndex = 2 }, scrG)
	gHome:SetAttribute("StackIcon", "castle")
	skinTree(scrG)
	local gTile = gBot:FindFirstChild("ThemeSign")
	check(gTile and gTile.ZIndex >= 3 and gTile:FindFirstChild("ThemeSignIcon").ZIndex >= 3, "знак виден и в окне с общим порядком слоёв")
	local gStack = gHome:FindFirstChild("ThemeStackIcon")
	check(gStack and gStack.Visible and gStack.ZIndex >= 2 and gStack.Size.Y.Offset >= 34, "кнопка-иконка телефона: крупная картинка сверху")
	check(gHome:FindFirstChild("ThemeSign") == nil and gHome.BackgroundColor3 == Theme.Colors.Plate, "у кнопки-иконки одна картинка и тёмная плашка")
	local gPlate = gHome:FindFirstChild("ThemeStackTile")
	check(gPlate and gPlate.Visible and gPlate.BackgroundColor3 == Theme.remap(Color3.fromRGB(60, 100, 190), "button"), "под иконкой плитка цвета кнопки")
	check(gStack.Position.Y.Offset >= 2 and gPlate.Position.Y.Offset + gPlate.Size.Y.Offset <= 52 - 14, "иконка не прижата к верхнему краю, плитка не заходит на надпись")
	gHome.BackgroundColor3 = Color3.fromRGB(60, 170, 80)
	check(gPlate.BackgroundColor3 == Theme.remap(Color3.fromRGB(60, 170, 80), "button") and gHome.BackgroundColor3 == Theme.Colors.Plate, "плитка меняет цвет вместе с кнопкой, плашка остаётся тёмной")
	gHome:SetAttribute("StackIcon", nil)
	check(not gPlate.Visible, "без иконки плитки тоже нет")
	check(not gStack.Visible and gHome.BackgroundColor3 ~= Theme.Colors.Plate, "без просьбы скрипта кнопка снова обычная")
	-- вкладка лавки: выбранная закрашена целиком с первого раза и при повторном обновлении, соседняя тёмная
	local gold, grey = Color3.fromRGB(150, 112, 40), Color3.fromRGB(52, 56, 70)
	local tab = make("TextButton", { Size = UDim2.fromOffset(150, 53), BackgroundColor3 = grey, Text = "База", TextSize = 14 }, scrG)
	tab:SetAttribute("SignIcon", "castle")
	skinTree(scrG)
	local function pick(on)
		tab:SetAttribute("Selected", on or nil)
		tab.BackgroundColor3 = on and gold or grey
		return tab.BackgroundColor3
	end
	check(tab:FindFirstChild("ThemeSign") and pick(false) == face(Theme.remap(grey, "button")), "невыбранная вкладка тёмная")
	check(pick(true) == Theme.remap(gold, "button"), "выбранная вкладка подсвечена с первого переключения")
	check(pick(true) == Theme.remap(gold, "button"), "повторное обновление подсветку не меняет")
	check(pick(false) == face(Theme.remap(grey, "button")), "вкладку покинули: снова тёмная")
	tab.BackgroundColor3 = gold
	tab.BackgroundColor3 = gold
	check(tab.BackgroundColor3 == face(Theme.remap(gold, "button")), "повтор того же цвета не заливает кнопку со знаком")
	local note2 = make("Frame", { Name = "Note", Size = UDim2.fromOffset(200, 120), BackgroundColor3 = Color3.fromRGB(25, 25, 35) }, scr)
	make("TextLabel", { Size = UDim2.fromOffset(180, 22), BackgroundTransparency = 1, Text = "Королевство" }, note2)
	skinTree(note2)
	check(note2:FindFirstChild("ThemeEmblem") == nil, "имя расы в обычном окне (статистика) герба не ставит")
	check(win:FindFirstChildOfClass("UIStroke").Color == Theme.Colors.Edge, "у окна нет золота")
	local okS, whatS = untouched(items)
	check(okS, "знаки не меняют раскладку: " .. tostring(whatS))
	for k in pairs(Theme.Icons) do
		Theme.Icons[k] = ""
	end
end

print(string.format("Тема интерфейса: %d проверок, ошибок %d", total, failed))
if failed > 0 then
	error("есть ошибки")
end
