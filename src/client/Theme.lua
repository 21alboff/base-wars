-- ModuleScript "Theme" -> StarterPlayerScripts.Client
-- Общий вид интерфейса: палитра, шрифты, рамки панелей, объём кнопок, полосы и плавное появление окон.
-- Скрипт UiSkin сам применяет тему ко всем окнам игры в PlayerGui, поэтому остальные скрипты интерфейса
-- рисуют как раньше. Тема меняет только вид (цвета, шрифт заголовков, рамки, градиенты, скругления),
-- но никогда не трогает Position, Size, AnchorPoint, Visible, ZIndex и UIScale: раскладку на телефоне
-- (UiFit) она не ломает.
--
-- Для своих окон можно и явно:
--   Theme.panel(frame)               — окно: тёмная панель с золотой рамкой
--   Theme.button(btn, kind)          — кнопка: "primary" | "blue" | "danger" | "gold" | "neutral"
--   Theme.title(label)               — заголовок окна
--   Theme.Colors.*, Theme.Fonts.Title / Body / Bold
-- Атрибут NoTheme = true на элементе — тема не трогает его и всё, что внутри.
--
-- Палитру меняет одно слово ниже (PALETTE): "ink" — чернила и золото, "wood" — дерево и пергамент,
-- "stone" — камень и серебро. Превью всех трёх: картинки 6-palettes и 1…5 в папке ui-theme проекта.

local TweenService = game:GetService("TweenService")

local Theme = {}

Theme.PALETTE = "glass"
-- Стиль рамок: "heraldic" — «Гербы рас» (выбор ilias): острые углы, золотые рамки у кнопок, лента окна
-- в цвет расы игрока и золотые ромбы по углам; "soft" — прежний мягкий вид со скруглениями.
Theme.STYLE = "sigil"
-- «Стекло и свет» (выбор ilias, 27.12.2026): те же правила, что у "sigil", но окна и кнопки из тёмного стекла, как панель
-- героя, лавка и Арена (Glass): без цветных плиток под иконками, цвет кнопки виден обводкой и лёгким тоном.
Theme.GLASS = true
-- "sigil" — «Знаки и цвет расы» (выбор ilias, 21.12): тёмные чистые плашки со скруглением, без золота,
-- лёгкий отсвет цвета расы на окнах и рисованные иконки на цветных плитках у кнопок (картинки в Theme.Icons).
-- Оформленные плашки (просьба ilias: «задизайненные плашки, а не блоки разных цветов»): у окон двойная
-- золотая рамка, уголки-скобы, блик сверху и орнамент под заголовком; у кнопок глянцевая шапка.
-- Всё из простых рамок и градиентов, без картинок. false — плоские окна, как раньше.
Theme.ORNATE = Theme.STYLE == "heraldic" -- украшения только у «Гербов рас»
-- Заголовки окон книжной антиквой (Merriweather). false — заголовки той же гарнитурой, что и текст, только жирнее.
Theme.TITLE_SERIF = false -- проверка в Studio: антиква рядом с рубленым текстом смотрелась как два разных стиля

local PALETTES = {
	glass = { hue = 0.57, sat = 0.34, dim = 0.55, trim = Color3.fromRGB(196, 214, 226), title = Color3.new(1, 1, 1) },
	ink = { hue = 0.64, sat = 0.38, trim = Color3.fromRGB(212, 168, 75), title = Color3.fromRGB(246, 217, 140) },
	wood = { hue = 0.075, sat = 0.52, trim = Color3.fromRGB(222, 190, 120), title = Color3.fromRGB(255, 227, 163) },
	stone = { hue = 0.6, sat = 0.12, trim = Color3.fromRGB(200, 208, 220), title = Color3.fromRGB(232, 238, 247) },
}
local P = PALETTES[Theme.PALETTE] or PALETTES.ink

------------------------------------------------------------------
-- Цвета
------------------------------------------------------------------
local function ink(v)
	return Color3.fromHSV(P.hue, P.sat, v * (P.dim or 1))
end

Theme.Colors = {
	Panel = ink(0.25), -- окно (сверху светлее за счёт градиента)
	Chip = ink(0.2), -- строка или карточка внутри окна
	Track = ink(0.09), -- пустая часть полос здоровья, маны, казны
	Trim = P.trim, -- золотая рамка
	Title = P.title, -- заголовки окон
	Text = Color3.fromRGB(239, 232, 214), -- основной текст, тёплый белый
	Muted = Color3.fromRGB(179, 171, 150), -- второстепенный текст
	Outline = Color3.fromRGB(11, 12, 18), -- обводка букв
	-- кнопки
	Primary = Color3.fromRGB(38, 112, 54), -- зелёная: начать, купить, выбрать (белый текст читается)
	Blue = Color3.fromRGB(52, 92, 170), -- синяя: второй выбор, «Моя база»
	Danger = Color3.fromRGB(168, 71, 59), -- красная: выйти, отменить, закрыть
	Gold = Color3.fromRGB(146, 84, 12), -- янтарная: обучение, казна (белый текст 6:1 даже у светлого верха кнопки)
	Neutral = ink(0.34), -- обычная кнопка
	-- полосы
	Us = Color3.fromRGB(74, 144, 226),
	Them = Color3.fromRGB(224, 80, 60),
	Health = Color3.fromRGB(76, 195, 90),
	Mana = Color3.fromRGB(91, 124, 255),
	Xp = Color3.fromRGB(233, 185, 73),
}
local C = Theme.Colors
local EDGE = nil -- обводка кнопки по её цвету
if Theme.GLASS then
	C.Text, C.Muted = Color3.fromRGB(236, 241, 245), Color3.fromRGB(176, 186, 198)
	C.Primary, C.Blue, C.Danger = Color3.fromRGB(20, 66, 54), Color3.fromRGB(18, 50, 78), Color3.fromRGB(74, 30, 32)
	C.Gold = Color3.fromRGB(70, 50, 16)
	C.Xp = Color3.fromRGB(124, 245, 196)
	EDGE = { primary = Color3.fromRGB(124, 245, 196), blue = Color3.fromRGB(76, 201, 255), danger = Color3.fromRGB(255, 120, 104),
		violet = Color3.fromRGB(165, 139, 255), gold = Color3.fromRGB(255, 196, 92) }
end

local HERALDIC = Theme.STYLE == "heraldic"
local SIGIL = Theme.STYLE == "sigil"
local R = HERALDIC and { panel = 3, chip = 3, track = 2, button = 3 }
	or Theme.GLASS and { panel = 18, chip = 12, track = 6, button = 14 }
	or SIGIL and { panel = 12, chip = 10, track = 3, button = 12 }
	or { panel = 8, chip = 6, track = 6, button = 8 }
C.Plate = Theme.GLASS and Color3.fromRGB(17, 23, 28) or Color3.fromRGB(16, 18, 30) -- тёмная плашка кнопки с иконкой (стиль «Знаки»)
C.Edge = Color3.new(1, 1, 1) -- тонкая светлая кромка окон и кнопок (стиль «Знаки»)
if SIGIL then
	C.Title = Color3.new(1, 1, 1) -- заголовки белые: золота в этом стиле нет
end
C.Gilt = Color3.fromRGB(240, 200, 103) -- светлое золото рамок кнопок и ромбов

local KIND = { primary = C.Primary, blue = C.Blue, danger = C.Danger, gold = C.Gold, neutral = C.Neutral, violet = Color3.fromRGB(44, 35, 78) }

-- Старые цвета кнопок из скриптов -> цвета темы. Сравнение по 0..255 с допуском, ключ — "r,g,b".
local REMAP = {
	["60,170,80"] = C.Primary,
	["70,160,80"] = C.Primary,
	["46,110,64"] = C.Primary,
	["70,110,200"] = C.Blue,
	["150,70,60"] = C.Danger,
	["150,70,50"] = C.Danger,
	["90,60,60"] = C.Danger,
	["80,60,70"] = C.Danger,
	["70,50,60"] = C.Danger,
	["90,60,50"] = Color3.fromRGB(150, 82, 52),
	["200,150,40"] = C.Gold,
	["150,120,40"] = C.Gold,
}

local function key(c)
	return string.format("%d,%d,%d", math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5))
end

-- Тёмный «серый» фон старого интерфейса: почти без цвета или очень тёмный
function Theme.isDark(c)
	local _, s, v = c:ToHSV()
	return v < 0.2 or (v < 0.36 and s < 0.36)
end

-- Перевод цвета фона в палитру темы. Светлота сохраняется: «выбрано / не выбрано» остаются различимы.
function Theme.remap(c, role)
	local mapped = REMAP[key(c)]
	if mapped then
		return mapped
	end
	if Theme.isDark(c) then
		local _, _, v = c:ToHSV()
		if role == "track" then
			return C.Track
		elseif role == "button" then
			return ink(math.clamp(v * 1.1 + 0.08, 0.24, 0.45))
		end
		return ink(math.clamp(v * 1.05 + 0.1, 0.16, 0.34))
	end
	if Theme.GLASS and role == "button" then
		-- любой плотный цвет кнопки становится тоном стекла того же оттенка; светлые яркие кнопки (слайды) остаются собой
		local h, s, v = c:ToHSV()
		if v < 0.85 and s >= 0.25 then
			return (h < 0.09 or h >= 0.9) and C.Danger or h < 0.2 and C.Gold or h < 0.47 and C.Primary or h < 0.655 and C.Blue or KIND.violet
		elseif v < 0.6 then
			return ink(0.45)
		end
	end
	return c
end

------------------------------------------------------------------
-- Шрифты: тело — тот же Gotham (Montserrat, есть кириллица), заголовки — книжная антиква Merriweather
------------------------------------------------------------------
local function font(enum, weight)
	local ok, f = pcall(function()
		return Font.new(Font.fromEnum(enum).Family, weight)
	end)
	return ok and f or nil
end
Theme.Fonts = {
	Title = (Theme.TITLE_SERIF and font(Enum.Font.Merriweather, Enum.FontWeight.Bold)) or font(Enum.Font.GothamBlack, Enum.FontWeight.Heavy),
	Body = font(Enum.Font.Gotham, Enum.FontWeight.Medium),
	Bold = font(Enum.Font.Gotham, Enum.FontWeight.Bold),
}

------------------------------------------------------------------
-- Детали оформления
------------------------------------------------------------------
local function child(inst, class)
	return inst:FindFirstChildOfClass(class)
end

local function ensure(inst, class, props)
	local c = child(inst, class)
	if c then
		return c, false
	end
	c = Instance.new(class)
	for k, v in pairs(props) do
		c[k] = v
	end
	c:SetAttribute("Themed", true)
	c.Parent = inst
	return c, true
end

-- Вертикальный градиент: сверху светлее. Умножает цвет фона, поэтому смена цвета скриптом его не ломает.
local function shade(inst, top, bottom)
	ensure(inst, "UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new(Color3.new(top, top, top), Color3.new(bottom, bottom, bottom)),
	})
end

-- Градиент с бликом: светлая полоса сверху, дальше плавно темнее (окна и строки)
local function sheen(inst, top, mid, bottom)
	ensure(inst, "UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.new(top, top, top)),
			ColorSequenceKeypoint.new(0.12, Color3.new(mid, mid, mid)),
			ColorSequenceKeypoint.new(1, Color3.new(bottom, bottom, bottom)),
		}),
	})
end

local function corner(inst, px)
	ensure(inst, "UICorner", { CornerRadius = UDim.new(0, px) })
end

local function stroke(inst, color, thickness, transparency)
	local s, made = ensure(inst, "UIStroke", {
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Color = color,
		Thickness = thickness,
		Transparency = transparency or 0,
	})
	if made then
		-- скрипт добавил свою рамку позже (например, Chosen у карточки режима): своя важнее, нашу убираем
		inst.ChildAdded:Connect(function(c)
			if c:IsA("UIStroke") and not c:GetAttribute("Themed") and s.Parent then
				s.Parent = nil
			end
		end)
	end
	return s, made
end

-- Свой цвет фона ставим так, чтобы следить и за сменами цвета из других скриптов
-- Сигналы смены свойств в Roblox приходят с задержкой (Deferred), поэтому помним, какой цвет поставили сами,
-- и не переводим его второй раз (иначе тёмная панель светлела бы с каждым кругом).
local applying = setmetatable({}, { __mode = "k" })
local ourColor = setmetatable({}, { __mode = "k" })
local plated = setmetatable({}, { __mode = "k" }) -- кнопка со знаком: тёмная плашка — это наш цвет, его не переводим
local function keepColor(inst, role, after)
	local function apply()
		if applying[inst] then
			return
		end
		if ourColor[inst] and inst.BackgroundColor3 == ourColor[inst] then
			-- скрипт повторил тот же цвет: у кнопки со знаком он уходит на плитку, как и в первый раз
			if plated[inst] and after then
				applying[inst] = true
				after(ourColor[inst])
				applying[inst] = nil
			end
			return
		end
		if plated[inst] and inst.BackgroundColor3 == C.Plate then
			return
		end
		applying[inst] = true
		-- OwnColor ставит скрипт: у цвета свой смысл (карточка расы), палитра его не трогает
		local c = inst:GetAttribute("OwnColor") and inst.BackgroundColor3 or Theme.remap(inst.BackgroundColor3, role)
		if c ~= inst.BackgroundColor3 then
			inst.BackgroundColor3 = c
		end
		ourColor[inst] = c
		if after then
			after(inst.BackgroundColor3)
		end
		applying[inst] = nil
	end
	apply()
	inst:GetPropertyChangedSignal("BackgroundColor3"):Connect(apply)
end

local function darker(c, k)
	return Color3.new(c.R * k, c.G * k, c.B * k)
end

------------------------------------------------------------------
-- Цвет расы игрока: лента окон в стиле «Гербы рас». Берётся из Races (цвет карточки расы).
------------------------------------------------------------------
local DEFAULT_RACE_COLOR = Color3.fromRGB(70, 110, 200)
local raceListeners = {}
function Theme.raceColor()
	local ok, color = pcall(function()
		local Players = game:GetService("Players")
		local ReplicatedStorage = game:GetService("ReplicatedStorage")
		local Races = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Races"))
		local id = Players.LocalPlayer:GetAttribute("Race")
		local race = Races.List[id] or Races.List[Races.Default]
		return Color3.fromRGB(race.color[1], race.color[2], race.color[3])
	end)
	return ok and color or DEFAULT_RACE_COLOR
end
-- fn(color) сейчас и при каждой смене расы
function Theme.onRace(fn)
	fn(Theme.raceColor())
	table.insert(raceListeners, fn)
	if #raceListeners == 1 then
		pcall(function()
			game:GetService("Players").LocalPlayer:GetAttributeChangedSignal("Race"):Connect(function()
				local c = Theme.raceColor()
				for _, f in ipairs(raceListeners) do
					f(c)
				end
			end)
		end)
	end
end

-- Украшение окна: лента сверху в цвет расы и два золотых ромба по верхним углам.
-- Ставим только окнам без автораскладки (UIListLayout двигал бы ленту) и не на мелкие плашки.
local function hasLayout(frame)
	for _, c in ipairs(frame:GetChildren()) do
		if c:IsA("UIGridStyleLayout") or c.ClassName == "UIListLayout" or c.ClassName == "UIGridLayout" then
			return true
		end
	end
	return false
end
local function deco(class, props, parent)
	local d = Instance.new(class)
	d:SetAttribute("ThemeRole", "deco") -- сама тема его не оформляет
	for k, v in pairs(props) do
		d[k] = v
	end
	d.Parent = parent
	return d
end
local ribbons = setmetatable({}, { __mode = "k" })
function Theme.crest(frame)
	if frame:FindFirstChild("ThemeRibbon") or hasLayout(frame) then
		return
	end
	local ribbon = deco("Frame", {
		Name = "ThemeRibbon",
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 5),
		BackgroundColor3 = Theme.raceColor(),
		BackgroundTransparency = 0,
		ZIndex = frame.ZIndex,
	}, frame)
	deco("UICorner", { CornerRadius = UDim.new(0, R.panel) }, ribbon)
	deco("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.new(0.62, 0.62, 0.62)) }, ribbon)
	ribbons[ribbon] = true
	if not frame.ClipsDescendants then
		for _, x in ipairs({ 0, 1 }) do
			local d = deco("Frame", {
				Name = "ThemeGem",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(x, 0, 0, 0),
				Size = UDim2.fromOffset(8, 8),
				Rotation = 45,
				BorderSizePixel = 0,
				BackgroundColor3 = C.Gilt,
				ZIndex = frame.ZIndex + 1,
			}, frame)
			deco("UIStroke", { Color = Color3.fromRGB(107, 74, 16), Thickness = 1 }, d)
		end
	end
end
local raceHooked = false
local function hookRace()
	if raceHooked then
		return
	end
	raceHooked = true
	Theme.onRace(function(c)
		for r in pairs(ribbons) do
			if r.Parent then
				r.BackgroundColor3 = c
			end
		end
	end)
end

------------------------------------------------------------------
-- Плашки: декор под содержимым окна. Украшения кладём на слой ниже детей окна (ZIndex на 1 меньше):
-- при раскладке слоёв «Sibling» (по умолчанию у новых окон) они рисуются поверх фона окна, но под текстом.
------------------------------------------------------------------
local function siblingLayers(g)
	local p = g
	while p and not p:IsA("ScreenGui") do
		p = p.Parent
	end
	return not p or p.ZIndexBehavior == nil or p.ZIndexBehavior == Enum.ZIndexBehavior.Sibling
end
local function under(g)
	return siblingLayers(g) and g.ZIndex - 1 or g.ZIndex
end

-- Окно: вторая тонкая рамка внутри, золотые скобы по четырём углам, тонкая золотая линия под лентой
function Theme.ornament(frame)
	if frame:FindFirstChild("ThemeInset") then
		return
	end
	local z = under(frame)
	local inset = deco("Frame", {
		Name = "ThemeInset",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(4, 4),
		Size = UDim2.new(1, -8, 1, -8),
		ZIndex = z,
	}, frame)
	deco("UICorner", { CornerRadius = UDim.new(0, math.max(R.panel - 2, 0)) }, inset)
	deco("UIStroke", { Color = C.Trim, Thickness = 1, Transparency = 0.6 }, inset)
	-- скобы: по две золотые планки 12×2 в каждом углу, прямо по рамке
	local L, T = 12, 2
	for _, ax in ipairs({ 0, 1 }) do
		for _, ay in ipairs({ 0, 1 }) do
			for _, horizontal in ipairs({ true, false }) do
				deco("Frame", {
					Name = "ThemeBracket",
					BorderSizePixel = 0,
					AnchorPoint = Vector2.new(ax, ay),
					Position = UDim2.new(ax, ax == 0 and 2 or -2, ay, ay == 0 and 2 or -2),
					Size = horizontal and UDim2.fromOffset(L, T) or UDim2.fromOffset(T, L),
					BackgroundColor3 = C.Gilt,
					ZIndex = frame.ZIndex,
				}, frame)
			end
		end
	end
end

-- Заголовок окна: золотая черта под текстом, к краям тает, посередине ромбик
function Theme.underline(label)
	if label:FindFirstChild("ThemeUnderline") then
		return
	end
	local line = deco("Frame", {
		Name = "ThemeUnderline",
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0, 0),
		Size = UDim2.fromOffset(60, 1),
		BackgroundColor3 = C.Trim,
		ZIndex = label.ZIndex,
	}, label)
	deco("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.2, 0.1),
			NumberSequenceKeypoint.new(0.8, 0.1),
			NumberSequenceKeypoint.new(1, 1),
		}),
	}, line)
	local gem = deco("Frame", {
		Name = "ThemeUnderlineGem",
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, 0),
		Size = UDim2.fromOffset(5, 5),
		Rotation = 45,
		BackgroundColor3 = C.Gilt,
		ZIndex = label.ZIndex,
	}, line)
	-- черта по ширине текста и под ним; текст меняется — черта следом
	local function place()
		local ok, b = pcall(function()
			return label.TextBounds
		end)
		local w = (ok and b and b.X > 0) and b.X or 80
		local h = (ok and b and b.Y > 0) and b.Y or label.TextSize
		local xa = label.TextXAlignment
		local x = 0
		local box = label.AbsoluteSize.X > 0 and label.AbsoluteSize.X or w
		if xa == Enum.TextXAlignment.Center then
			x = (box - w) / 2
		elseif xa == Enum.TextXAlignment.Right then
			x = box - w
		end
		local top = label.AbsoluteSize.Y > 0 and (label.AbsoluteSize.Y + h) / 2 or h
		line.Position = UDim2.fromOffset(math.floor(x - 6), math.floor(top + 2))
		line.Size = UDim2.fromOffset(math.floor(w + 12), 1)
		line.Visible = label.Text ~= ""
		gem.Visible = w >= 40
	end
	place()
	for _, prop in ipairs({ "TextBounds", "AbsoluteSize", "Text", "TextXAlignment" }) do
		pcall(function()
			label:GetPropertyChangedSignal(prop):Connect(place)
		end)
	end
end

-- Кнопка: глянцевая шапка (верхняя половина чуть светлее) и тёмная кромка снизу — кнопка «выпуклая»
function Theme.gloss(btn)
	if btn:FindFirstChild("ThemeGloss") or not siblingLayers(btn) then
		return
	end
	local h = btn.AbsoluteSize.Y > 0 and btn.AbsoluteSize.Y or btn.Size.Y.Offset
	if h < 22 then
		return
	end
	local cap = deco("Frame", {
		Name = "ThemeGloss",
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(3, 2),
		Size = UDim2.new(1, -6, 0.42, 0),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.88,
		ZIndex = btn.ZIndex,
	}, btn)
	deco("UICorner", { CornerRadius = UDim.new(0, math.max(R.button - 1, 0)) }, cap)
	deco("UIGradient", {
		Rotation = 90,
		Transparency = NumberSequence.new(0, 1),
	}, cap)
	deco("Frame", {
		Name = "ThemeLip",
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 3, 1, -1),
		Size = UDim2.new(1, -6, 0, 2),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.6,
		ZIndex = btn.ZIndex,
	}, btn)
end

local function isButton(g)
	return g:IsA("TextButton") or g:IsA("ImageButton")
end

-- Размер в пикселях. Если Roblox ещё не разложил элемент (AbsoluteSize = 0), считаем по Size и родителю.
local function sizeOf(g)
	local a = g.AbsoluteSize
	if a.X >= 1 or a.Y >= 1 then
		return a
	end
	local parent = g.Parent
	local pw, ph = 1280, 720
	if parent and parent:IsA("GuiObject") then
		local ps = sizeOf(parent)
		pw, ph = ps.X, ps.Y
	end
	return Vector2.new(g.Size.X.Offset + g.Size.X.Scale * pw, g.Size.Y.Offset + g.Size.Y.Scale * ph)
end
-- Размер до уменьшения окна (UIScale у него и у родителей). По нему считаем размеры своих деталей внутри:
-- их окно уменьшит вместе с собой, а от экранного размера они ужались бы дважды.
local function innerSize(g)
	local a = g.AbsoluteSize
	if a.X < 1 and a.Y < 1 then
		return sizeOf(g)
	end
	local k, at = 1, g
	while at and at:IsA("GuiObject") do
		local s = at:FindFirstChildOfClass("UIScale")
		k *= s and s.Scale or 1
		at = at.Parent
	end
	k = math.max(k, 0.1)
	return Vector2.new(math.round(a.X / k), math.round(a.Y / k))
end

------------------------------------------------------------------
-- Нарисованные плашки (просьба ilias: «прям задизайненные плашки»). Картинки нарисованы в ChatGPT и
-- разрезаны на «девять частей» (9-slice): углы не тянутся, тянется только середина, поэтому одна картинка
-- подходит окну любого размера. Пока номер картинки пустой, тема рисует плашку кодом, как раньше.
-- Номера (rbxassetid://…) появляются после загрузки картинок в Roblox (Studio → Asset Manager).
------------------------------------------------------------------
Theme.Assets = {
	window = "", -- окно: резная золотая рамка (ui_window.png)
	card = "", -- строка или карточка внутри окна (ui_card.png)
	bar = "", -- оправа полос здоровья, маны, казны; середина прозрачная (ui_bar.png)
	ribbon = "", -- красная лента под заголовком окна (ui_ribbon.png)
	seal = "", -- золотое кольцо кнопок действий героя; середина прозрачная (ui_seal.png)
	button_green = "", -- кнопки (ui_button_*.png)
	button_blue = "",
	button_red = "",
	button_gold = "",
	button_neutral = "",
}
-- Размер картинки, внутренний прямоугольник разреза и прозрачные поля по краям (в пикселях картинки)
local TEX = {
	window = { w = 194, h = 194, slice = { 85, 85, 109, 109 }, pad = 7 },
	card = { w = 96, h = 96, slice = { 36, 36, 60, 60 }, pad = 0 },
	bar = { w = 82, h = 68, slice = { 35, 32, 47, 36 }, open = { 35, 23, 35, 19 } },
	ribbon = { w = 320, h = 145, slice = { 150, 70, 170, 75 }, pad = 22 },
	button_green = { w = 122, h = 127, slice = { 54, 61, 68, 66 }, pad = 1 },
	button_blue = { w = 122, h = 127, slice = { 54, 61, 68, 66 }, pad = 1 },
	button_red = { w = 122, h = 126, slice = { 54, 61, 68, 65 }, pad = 1 },
	button_gold = { w = 122, h = 120, slice = { 54, 58, 68, 62 }, pad = 1 },
	button_neutral = { w = 122, h = 118, slice = { 54, 56, 68, 62 }, pad = 1 },
}
local BUTTON_TEX = { primary = "button_green", blue = "button_blue", danger = "button_red", gold = "button_gold", neutral = "button_neutral" }

function Theme.asset(key)
	local id = Theme.Assets[key]
	if type(id) == "number" then
		return "rbxassetid://" .. id
	end
	if type(id) == "string" and id ~= "" then
		return id:match("^%d+$") and ("rbxassetid://" .. id) or id
	end
	return nil
end

local function sliced(key, parent, z)
	local t = TEX[key]
	local s = t.slice
	return deco("ImageLabel", {
		Name = "ThemePlaque",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Image = Theme.asset(key),
		ScaleType = Enum.ScaleType.Slice,
		SliceCenter = Rect.new(s[1], s[2], s[3], s[4]),
		Size = UDim2.fromScale(1, 1),
		ZIndex = z,
	}, parent)
end

-- Толщина рамки картинки по высоте элемента: на телефоне рамка тоньше, на большом окне толще
local function fitSlice(img, host, key, k, lo, hi)
	local t = TEX[key]
	local function fit()
		local h = sizeOf(host).Y
		local w = sizeOf(host).X
		local ss = math.clamp(math.min(h, w) * k / t.h, lo, hi)
		img.SliceScale = ss
		local pad = (t.pad or 0) * ss
		img.Position = UDim2.fromOffset(-pad, -pad)
		img.Size = UDim2.new(1, pad * 2, 1, pad * 2)
	end
	fit()
	host:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	return fit
end

-- Фон элемента прячем под картинку: прозрачность, которую ставит скрипт (например, «кнопка недоступна»),
-- переносим на картинку, а сам фон остаётся прозрачным. Цвет фона не трогаем — по нему мерится контраст.
local faces = setmetatable({}, { __mode = "k" })
local function hideFace(host, img)
	faces[host] = img
	local function sync()
		if faces[host] ~= img then
			return
		end
		local t = host.BackgroundTransparency
		if t < 1 then
			img.ImageTransparency = t
			host.BackgroundTransparency = 1
		end
	end
	sync()
	host:GetPropertyChangedSignal("BackgroundTransparency"):Connect(sync)
	local s = child(host, "UIStroke")
	if s and s:GetAttribute("Themed") then
		s.Enabled = false -- у картинки своя золотая рамка
	end
end
local function showFace(host)
	local img = faces[host]
	if not img then
		return
	end
	faces[host] = nil
	host.BackgroundTransparency = img.ImageTransparency
	img.Parent = nil
	local s = child(host, "UIStroke")
	if s and s:GetAttribute("Themed") then
		s.Enabled = true
	end
end
function Theme.face(host)
	return faces[host]
end
-- Видимая прозрачность фона: у элемента с картинкой это прозрачность картинки
local function faceTransparency(host)
	local img = faces[host]
	return img and img.ImageTransparency or host.BackgroundTransparency
end

-- Окно или карточка из картинки. Окну с автораскладкой картинка не нужна в списке: тогда её нет.
local function painted(frame, nested)
	local key = nested and "card" or "window"
	if faces[frame] or not Theme.asset(key) or not siblingLayers(frame) or hasLayout(frame) or frame:IsA("ScrollingFrame") then
		return faces[frame] ~= nil
	end
	local img = sliced(key, frame, under(frame) - 1)
	if nested then
		fitSlice(img, frame, key, 0.9, 0.12, 0.35)
	else
		fitSlice(img, frame, key, 0.55, 0.18, 0.5)
	end
	hideFace(frame, img)
	return true
end

-- Ближайший цвет кнопок темы. Своих цветов (карточки рас, клетки карты) картинка не заменяет.
local function buttonKind(c)
	local best, bestD = nil, Theme.GLASS and 0.002 or 0.02 -- у стекла тона тёмные и близкие, запас меньше
	for kind, k in pairs(KIND) do
		local d = (c.R - k.R) ^ 2 + (c.G - k.G) ^ 2 + (c.B - k.B) ^ 2
		if d < bestD then
			best, bestD = kind, d
		end
	end
	return best
end
-- у нарисованной кнопки свой блик на картинке: кодовый глянец прячем
local function glossVisible(btn, on)
	for _, n in ipairs({ "ThemeGloss", "ThemeLip" }) do
		local d = btn:FindFirstChild(n)
		if d then
			d.Visible = on
		end
	end
end
local function paintButton(btn)
	-- картинка — дочерний элемент и рисуется поверх собственного текста кнопки, поэтому только кнопкам без текста
	if not siblingLayers(btn) or hasLayout(btn) or (btn:IsA("TextButton") and btn.Text ~= "") then
		return false
	end
	local kind = buttonKind(btn.BackgroundColor3)
	local key = kind and BUTTON_TEX[kind]
	if not (key and Theme.asset(key)) then
		if faces[btn] then
			showFace(btn) -- цвет сменился на свой: обычная кнопка
			glossVisible(btn, true)
		end
		return false
	end
	local img = faces[btn]
	if img then
		local s = TEX[key].slice
		img.Image = Theme.asset(key)
		img.SliceCenter = Rect.new(s[1], s[2], s[3], s[4])
		return true
	end
	img = sliced(key, btn, under(btn))
	fitSlice(img, btn, key, 1, 0.12, 0.6)
	hideFace(btn, img)
	glossVisible(btn, false)
	return true
end

-- Оправа полосы поверх заливки: середина картинки прозрачная, сквозь неё видно заполнение
local function paintBar(track)
	if track:FindFirstChild("ThemeBarRim") or not Theme.asset("bar") or hasLayout(track) then
		return false
	end
	local t = TEX.bar
	local s = t.slice
	local top = track.ZIndex
	for _, c in ipairs(track:GetChildren()) do
		if c:IsA("GuiObject") and c.ZIndex > top then
			top = c.ZIndex
		end
	end
	local rim = deco("ImageLabel", {
		Name = "ThemeBarRim",
		BackgroundTransparency = 1,
		Image = Theme.asset("bar"),
		ScaleType = Enum.ScaleType.Slice,
		SliceCenter = Rect.new(s[1], s[2], s[3], s[4]),
		ZIndex = top, -- над заливкой, но наравне с числом на полосе (число добавляют позже — оно сверху)
	}, track)
	local function fit()
		local h = sizeOf(track).Y
		local ss = math.clamp(h * 0.9 / (t.h - t.open[2] - t.open[4]), 0.12, 0.45)
		rim.SliceScale = ss
		local o = t.open
		rim.Position = UDim2.fromOffset(-o[1] * ss, -o[2] * ss)
		rim.Size = UDim2.new(1, (o[1] + o[3]) * ss, 1, (o[2] + o[4]) * ss)
	end
	fit()
	track:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	local st = child(track, "UIStroke")
	if st and st:GetAttribute("Themed") then
		st.Enabled = false
	end
	return true
end

-- Лента под заголовком окна: лежит рядом с заголовком (а не внутри, иначе закрыла бы буквы) и ходит за ним
local function paintRibbon(label)
	local panel = label.Parent
	if not (Theme.asset("ribbon") and panel and panel:IsA("GuiObject")) or hasLayout(panel) or not siblingLayers(label) then
		return false
	end
	local t = TEX.ribbon
	local s = t.slice
	local ribbon = deco("ImageLabel", {
		Name = "ThemeRibbonImage",
		BackgroundTransparency = 1,
		Image = Theme.asset("ribbon"),
		ScaleType = Enum.ScaleType.Slice,
		SliceCenter = Rect.new(s[1], s[2], s[3], s[4]),
		AnchorPoint = Vector2.new(0.5, 0.5),
		ZIndex = label.ZIndex - 1,
	}, panel)
	local function place()
		if not ribbon.Parent then
			return
		end
		local ok, b = pcall(function()
			return label.TextBounds
		end)
		local tw = (ok and b and b.X > 0) and b.X or 80
		local box = sizeOf(label)
		local h = math.max(box.Y, label.TextSize) * 1.9
		local ss = math.clamp(h / t.h, 0.1, 0.6)
		ribbon.SliceScale = ss
		local cx = box.X / 2
		if label.TextXAlignment == Enum.TextXAlignment.Left then
			cx = tw / 2
		elseif label.TextXAlignment == Enum.TextXAlignment.Right then
			cx = box.X - tw / 2
		end
		local lp, pp = label.AbsolutePosition, panel.AbsolutePosition
		local ox = (lp and pp) and (lp.X - pp.X) or 0
		local oy = (lp and pp) and (lp.Y - pp.Y) or 0
		ribbon.Position = UDim2.fromOffset(ox + cx, oy + box.Y / 2)
		-- концы ленты (ласточкин хвост) по бокам текста, сам текст на средней части
		ribbon.Size = UDim2.fromOffset(math.max(tw + 2 * 95 * ss, 2 * 150 * ss), h)
		ribbon.Visible = label.Visible and label.Text ~= ""
	end
	place()
	for _, prop in ipairs({ "TextBounds", "AbsoluteSize", "AbsolutePosition", "Text", "TextXAlignment", "Visible" }) do
		pcall(function()
			label:GetPropertyChangedSignal(prop):Connect(place)
		end)
	end
	pcall(function()
		label.AncestryChanged:Connect(function()
			if label.Parent ~= panel then
				ribbon.Parent = nil
			end
		end)
	end)
	return true
end

------------------------------------------------------------------
-- Знаки (стиль «Знаки и цвет расы»): рисованные иконки на цветной плитке слева у широких кнопок,
-- гербы рас на карточках выбора расы и иконки на кнопках действий героя.
-- Иконки «стекло и свет» (выбор ilias 27.12.2026) нарисованы в ChatGPT (папка assets/icons). Номер картинки пустой — знака нет, кнопка обычная.
------------------------------------------------------------------
Theme.Icons = {
	battle = "rbxassetid://129788561869986", -- скрещённые мечи: бой с ботом, бой
	sword = "rbxassetid://118152944781361", -- меч: бой с игроком, удар
	potion = "rbxassetid://89280357876475", -- зелье
	coins = "rbxassetid://102501805183187", -- монеты: магазин, покупка, «в казну»
	castle = "rbxassetid://130557224159972", -- замок: моя база
	book = "rbxassetid://112810602904963", -- книга: обучение
	hat = "rbxassetid://138290150770493", -- шляпа мага: класс
	boot = "rbxassetid://139440629825046", -- крылатый сапог: скачок
	heart = "rbxassetid://116540068975885", -- сердце: здоровье
	mana = "rbxassetid://81297737140260", -- кристалл маны
	hourglass = "rbxassetid://87316277629419", -- песочные часы: таймер
	friends = "rbxassetid://121410213769664", -- два рыцаря: друзья
	trophy = "rbxassetid://130545927903661", -- кубок: коллекция
	stats = "rbxassetid://122110945825934", -- свиток с графиком: статистика
	pouch = "rbxassetid://138287949038890", -- кошель: золото в кармане
	army = "rbxassetid://109065559795112", -- шлем: армия
	exit = "rbxassetid://87086109058624", -- дверь: выйти
	gear = "rbxassetid://82703778277362", -- шестерня: графика
	bell = "rbxassetid://112972542732982", -- колокол: сообщение боя
	chest = "rbxassetid://140109631384981", -- сундук: казна
	race_kingdom = "rbxassetid://94868663395866", -- гербы рас
	race_midnight = "rbxassetid://127605442367238",
	race_lotus = "rbxassetid://102195086530022",
	race_brotherhood = "rbxassetid://124765768716522",
	-- способности: Тайная магия (8) и Лиходей (начало)
	sk_blink = "rbxassetid://89298881079516",
	sk_shield = "rbxassetid://73383411498041",
	sk_warp = "rbxassetid://123292695636031",
	sk_arrow = "rbxassetid://114836464943111",
	sk_eclipse = "rbxassetid://71968600102615",
	sk_refund = "rbxassetid://109756906798684",
	sk_resonance = "rbxassetid://94165720514121",
	sk_spellblade = "rbxassetid://140452955878862",
	sk_clones = "rbxassetid://90584256820035",
	sk_anigmus = "rbxassetid://97129687885788",
	sk_dance = "rbxassetid://124634802323511",
	sk_giant = "rbxassetid://99331404646850",
	sk_nova = "rbxassetid://80252153128142",
	sk_drain = "rbxassetid://79352560981718",
	sk_collapse = "rbxassetid://118143658134829",
	sk_dash = "rbxassetid://94316648719690",
	sk_smoke = "rbxassetid://103647318229373",
	sk_poison = "rbxassetid://89020432208837",
	sk_kick = "rbxassetid://90155986787086",
	-- способности: Лиходей (конец) и Повелитель мёртвых
	sk_mark = "rbxassetid://72268400457983",
	sk_backstab = "rbxassetid://138244240097030",
	sk_luck = "rbxassetid://137790384923599",
	sk_lightfeet = "rbxassetid://78459440100703",
	sk_bonewall = "rbxassetid://112047776687704",
	sk_deadgrip = "rbxassetid://130803092174022",
	sk_skeletons = "rbxassetid://103215041519078",
	sk_lifesteal = "rbxassetid://115868741411504",
	sk_fallen = "rbxassetid://116103368475643",
	sk_decay = "rbxassetid://110068905532054",
	sk_undying = "rbxassetid://103477825560083",
	sk_heavystep = "rbxassetid://139904967120474",
	-- классы, замок, реликвия, башня, уровень, бойцы, рог, печать
	class_rogue = "rbxassetid://100215625592819",
	class_necro = "rbxassetid://71659859917111",
	lock = "rbxassetid://112189835410031",
	relic = "rbxassetid://88228884299401",
	tower = "rbxassetid://132788345637479",
	star = "rbxassetid://87452850064717",
	unit_archer = "rbxassetid://137632831918000",
	unit_spear = "rbxassetid://94630594970391",
	unit_cavalry = "rbxassetid://133144945527686",
	unit_siege = "rbxassetid://71408947894524",
	horn = "rbxassetid://95030793821253",
	seal = "rbxassetid://101576768295791",
	-- товары лавки гоблина (item_ + номер товара из Config), ветераны, карта
	item_sparkRing = "rbxassetid://134670848517088",
	item_apprentice = "rbxassetid://89198594575017",
	item_starMantle = "rbxassetid://107385161058559",
	item_stormStaff = "rbxassetid://73410742974996",
	item_stormEye = "rbxassetid://79880233289993",
	item_eclipseCrown = "rbxassetid://135468875756897",
	item_shadowDagger = "rbxassetid://96173963490541",
	item_lightBoots = "rbxassetid://120467819593255",
	item_windCloak = "rbxassetid://121807910946379",
	item_twinBlades = "rbxassetid://88823466362199",
	item_poisonBelt = "rbxassetid://97866134638223",
	item_hunterMask = "rbxassetid://72663233350017",
	item_boneAmulet = "rbxassetid://134948458422180",
	item_heavyBracer = "rbxassetid://91809835362101",
	item_skullLantern = "rbxassetid://125618128691190",
	item_ribArmor = "rbxassetid://71058391274990",
	item_decayShroud = "rbxassetid://101727124270329",
	item_boneCrown = "rbxassetid://107291774126881",
	veterans = "rbxassetid://71593083210477",
	map = "rbxassetid://91303537889971",
	goblin = "rbxassetid://113830272542576", -- лицо гоблина: заголовок лавки
	list = "rbxassetid://91734030023053", -- список покупок
}
-- Иконка способности: класс, слот, вариант
Theme.SkillIcons = {
	mage = { Q = { A = "sk_blink", B = "sk_shield" }, W = { A = "sk_warp", B = "sk_arrow", C = "sk_eclipse" }, E = { A = "sk_refund", B = "sk_resonance", C = "sk_spellblade" }, R = { A = "sk_clones", B = "sk_anigmus" },
		form = { Q = "sk_nova", W = "sk_drain", R = "sk_collapse" } }, -- «Арумагус»: кнопки в облике
	rogue = { Q = { A = "sk_dash", B = "sk_smoke" }, W = { A = "sk_poison", B = "sk_kick", C = "sk_mark" }, E = { A = "sk_backstab", B = "sk_luck", C = "sk_lightfeet" }, R = { A = "sk_dance" } },
	necro = { Q = { A = "sk_bonewall", B = "sk_deadgrip" }, W = { A = "sk_skeletons", B = "sk_lifesteal", C = "sk_fallen" }, E = { A = "sk_decay", B = "sk_undying", C = "sk_heavystep" }, R = { A = "sk_giant" } },
}
Theme.ClassIcons = { mage = "hat", rogue = "class_rogue", necro = "class_necro" }
Theme.UnitIcons = { Archer = "unit_archer", Spear = "unit_spear", Cavalry = "unit_cavalry", Siege = "unit_siege" }
-- Какая иконка у кнопки: ищем кусок слова в тексте кнопки (без учёта больших букв), первое совпадение
Theme.IconRules = {
	{ "закрыть", "" }, -- крестики и «Закрыть» без иконки
	{ "отмен", "" },
	{ "позвать", "friends" },
	{ "жител", "friends" },
	{ "с бот", "battle" },
	{ "с игрок", "sword" },
	{ "обучен", "book" },
	{ "учебн", "book" },
	{ "урок", "book" },
	{ "баз", "castle" },
	{ "замок", "castle" },
	{ "класс", "hat" },
	{ "магазин", "coins" },
	{ "лавк", "coins" },
	{ "купить", "coins" },
	{ "казн", "chest" },
	{ "друз", "friends" },
	{ "друг", "friends" },
	{ "инвентар", "chest" },
	{ "статистик", "stats" },
	{ "графика", "gear" },
	{ "выйти", "exit" },
	{ "в лобби", "exit" },
	{ "пригла", "friends" },
	{ "групп", "friends" },
	{ "башн", "tower" },
	{ "готов", "battle" },
	{ "начать", "battle" },
	{ "подготов", "battle" },
	{ "бой", "battle" },
	{ "в бой", "battle" },
}
Theme.RaceEmblems = {
	["Королевство"] = "race_kingdom",
	["Дети Полуночи"] = "race_midnight",
	["Орден Нефритового Лотоса"] = "race_lotus",
	["Вольное Братство"] = "race_brotherhood",
}

function Theme.icon(key)
	local id = key and Theme.Icons[key]
	if type(id) == "number" then
		return "rbxassetid://" .. id
	end
	if type(id) == "string" and id ~= "" then
		return id:match("^%d+$") and ("rbxassetid://" .. id) or id
	end
	return nil
end

-- Маленькие буквы и для кириллицы (string.lower меняет только латиницу)
local function lowerRu(text)
	local out = {}
	for _, cp in utf8.codes(text) do
		if cp >= 0x410 and cp <= 0x42F then
			cp += 0x20
		elseif cp == 0x401 then
			cp = 0x451
		elseif cp >= 65 and cp <= 90 then
			cp += 32
		end
		table.insert(out, utf8.char(cp))
	end
	return table.concat(out)
end
function Theme.iconFor(text)
	if type(text) ~= "string" or text == "" then
		return nil
	end
	local t = lowerRu(text:gsub("<[^>]*>", ""))
	for _, rule in ipairs(Theme.IconRules) do
		if t:find(rule[1], 1, true) then
			return Theme.icon(rule[2]) and rule[2] or nil
		end
	end
	return nil
end

-- Картинка в окне, которую ставит скрипт этого окна (умение, товар, карман…): тема её не оформляет.
-- key можно сменить потом через Theme.setPicture; нет картинки — элемент спрятан.
function Theme.setPicture(img, key)
	local id = Theme.icon(key)
	img.Image = id or ""
	img.Visible = id ~= nil
	return id ~= nil
end
function Theme.picture(parent, name, key, size, position, props)
	local img = Instance.new("ImageLabel")
	img:SetAttribute("ThemeRole", "deco")
	img.Name = name
	img.BackgroundTransparency = 1
	img.ScaleType = Enum.ScaleType.Fit
	img.Size = UDim2.fromOffset(size, size)
	img.Position = position or UDim2.new()
	for k, v in pairs(props or {}) do
		img[k] = v
	end
	Theme.setPicture(img, key)
	img.Parent = parent
	return img
end

local accent = setmetatable({}, { __mode = "k" }) -- цвет плитки знака = цвет кнопки, который ставит скрипт
local function iconImage(key, parent, props)
	local img = deco("ImageLabel", {
		Name = "ThemeSignIcon",
		BackgroundTransparency = 1,
		Image = Theme.icon(key),
		ScaleType = Enum.ScaleType.Fit,
	}, parent)
	for k, v in pairs(props) do
		img[k] = v
	end
	return img
end

-- Хватит ли надписи места рядом с плиткой. Ширину жирных букв берём с запасом (0,62 от высоты):
-- настоящую Roblox знает только после раскладки, а она зависит от нашего же отступа.
local LETTER = 0.62
local function signFits(btn, w, t)
	local longest = 0
	for line in string.gmatch((string.gsub(btn.Text, "<[^>]*>", "")), "[^\n]+") do
		longest = math.max(longest, utf8.len(line) or #line)
	end
	local letters = btn.TextScaled and 12 or btn.TextSize -- сжимаемой надписи оставляем хотя бы 12
	local room = w - t - 12
	if btn.TextWrapped and btn.AbsoluteSize.Y >= letters * 2.6 then -- две строки, самое длинное слово в одну
		for word in string.gmatch(btn.Text, "%S+") do
			if (utf8.len(word) or #word) * letters * LETTER > room then
				return false
			end
		end
		return longest * letters * LETTER <= room * 1.8
	end
	return longest * letters * LETTER <= room
end

-- Плитка знака: на низких кнопках (28–34) поля меньше, иначе иконку не разглядеть
local function tileSide(h)
	return math.floor(h - (h < 34 and 6 or 10))
end
-- Знак на широкой кнопке: плитка цвета кнопки слева, иконка чуть выступает над плиткой,
-- сама кнопка — тёмная плашка, текст сдвинут вправо отступом (UIPadding внутри кнопки, кнопка не двигается)
function Theme.sign(btn)
	-- порядок слоёв окна (ZIndexBehavior) не важен: плитка стоит сбоку от надписи и не закрывает её
	if not (SIGIL and btn:IsA("TextButton")) or hasLayout(btn) then
		return
	end
	local ownPad = btn:FindFirstChildOfClass("UIPadding")
	if ownPad and not ownPad:GetAttribute("Themed") then
		return -- у кнопки свои отступы: не трогаем
	end
	local function stack(key, size)
		-- телефон: главная иконка, короткая надпись мелко под ней (её вид и место ставит скрипт кнопки)
		local img = btn:FindFirstChild("ThemeStackIcon")
		if not img then
			img = iconImage(key, btn, { Name = "ThemeStackIcon", AnchorPoint = Vector2.new(0.5, 0), ZIndex = btn.ZIndex })
		end
		-- как на выбранном ilias макете: под иконкой плитка цвета кнопки, иконка крупнее плитки на 3 с каждой стороны.
		-- Между плиткой и верхним краем столько же места, сколько между надписью и нижним.
		local tileH = math.floor(size.Y - 23) -- снизу надпись 12 и поля
		local tile = btn:FindFirstChild("ThemeStackTile")
		if not tile then
			tile = deco("Frame", { Name = "ThemeStackTile", BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0), ZIndex = btn.ZIndex }, btn)
			tile.BackgroundTransparency = Theme.GLASS and 1 or 0
			deco("UICorner", { CornerRadius = UDim.new(0, 9) }, tile)
			deco("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.new(0.6, 0.6, 0.6)) }, tile)
			img.Parent = nil -- иконка должна лечь поверх плитки: при равном ZIndex выше тот, кто добавлен позже
			img.Parent = btn
		end
		tile.Position = UDim2.new(0.5, 0, 0, 5)
		tile.Size = UDim2.fromOffset(math.floor(math.min(size.X - 16, tileH * 1.5)), tileH)
		tile.Visible = true
		img.Image = Theme.icon(key)
		img.Position = UDim2.new(0.5, 0, 0, 2)
		img.Size = UDim2.fromOffset(tileH + 6, tileH + 6)
		img.Visible = true
		local pad = btn:FindFirstChild("ThemeSignPad")
		if not pad then
			pad = Instance.new("UIPadding")
			pad.Name = "ThemeSignPad"
			pad:SetAttribute("Themed", true)
			pad.Parent = btn
		end
		pad.PaddingBottom = UDim.new(0, 3) -- надпись не прилипает к нижнему краю
		if not plated[btn] then
			accent[btn] = btn.BackgroundColor3
			plated[btn] = true
		end
		tile.BackgroundColor3 = accent[btn]
		local plate = btn:GetAttribute("Selected") and accent[btn] or C.Plate
		if btn.BackgroundColor3 ~= plate then
			btn.BackgroundColor3 = plate
		end
	end
	local function apply()
		local wanted = btn:GetAttribute("StackIcon") -- скрипт просит «иконка сверху»: имя картинки из Theme.Icons
		local stackKey = wanted and Theme.icon(wanted) and wanted or nil
		local stacked = btn:FindFirstChild("ThemeStackIcon")
		if stackKey then
			stack(stackKey, innerSize(btn))
		elseif stacked then
			stacked.Visible = false
			btn:FindFirstChild("ThemeStackTile").Visible = false
			btn:FindFirstChild("ThemeSignPad").PaddingBottom = UDim.new(0, 0)
		end
		local own = btn:GetAttribute("SignIcon") -- скрипт сам назвал иконку (например, класс героя)
		local key = not stackKey and (Theme.icon(own) and own or Theme.iconFor(btn.Text)) or nil
		local size = innerSize(btn)
		local h, w = size.Y, size.X
		local tile = btn:FindFirstChild("ThemeSign")
		local pad = btn:FindFirstChild("ThemeSignPad")
		if not key or h < 28 or w < h * 2.4 or not signFits(btn, w, tileSide(h)) then
			if tile then
				tile.Visible = false
			end
			if pad then
				pad.PaddingLeft = UDim.new(0, 0)
			end
			if plated[btn] and not stackKey then
				plated[btn] = nil
				btn.BackgroundColor3 = accent[btn] or btn.BackgroundColor3 -- знака нет: кнопке её цвет
			end
			return
		end
		local t = tileSide(h)
		if not tile then
			tile = deco("Frame", {
				Name = "ThemeSign",
				BorderSizePixel = 0,
				AnchorPoint = Vector2.new(0, 0.5),
				Position = UDim2.new(0, 5, 0.5, 0),
				ZIndex = btn.ZIndex,
			}, btn)
			tile.BackgroundTransparency = Theme.GLASS and 1 or 0
			deco("UICorner", { CornerRadius = UDim.new(0, 9) }, tile)
			deco("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.new(0.72, 0.72, 0.72)) }, tile)
			iconImage(key, tile, {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, Theme.GLASS and 0.5 or 0.4),
				Size = UDim2.fromScale(Theme.GLASS and 1 or 1.2, Theme.GLASS and 1 or 1.2),
				ZIndex = btn.ZIndex,
			})
		end
		if not pad then
			pad = Instance.new("UIPadding")
			pad.Name = "ThemeSignPad"
			pad:SetAttribute("Themed", true)
			pad.Parent = btn
		end
		tile.Visible = true
		tile.Size = UDim2.fromOffset(t, t)
		tile:FindFirstChild("ThemeSignIcon").Image = Theme.icon(key)
		pad.PaddingLeft = UDim.new(0, t + 8)
		-- отступ двигает и плитку, она тоже внутри кнопки: возвращаем её к левому краю
		tile.Position = UDim2.new(0, 5 - (t + 8), 0.5, 0)
		if Theme.GLASS then
			return -- стекло: плитки под иконкой нет, тон остаётся у самой кнопки
		end
		if not plated[btn] then
			accent[btn] = btn.BackgroundColor3
			plated[btn] = true
		end
		tile.BackgroundColor3 = accent[btn]
		local plate = btn:GetAttribute("Selected") and accent[btn] or C.Plate
		if btn.BackgroundColor3 ~= plate then
			btn.BackgroundColor3 = plate
		end
	end
	apply()
	btn:GetPropertyChangedSignal("Text"):Connect(apply)
	btn:GetPropertyChangedSignal("TextSize"):Connect(apply)
	btn:GetAttributeChangedSignal("StackIcon"):Connect(apply)
	btn:GetAttributeChangedSignal("SignIcon"):Connect(apply)
	btn:GetPropertyChangedSignal("AbsoluteSize"):Connect(apply)
	return apply
end
-- Скрипт перекрасил кнопку со знаком (выбрано, недоступно): цвет уходит на плитку, плашка остаётся тёмной
-- Выбранной вкладке (атрибут Selected, ставить до цвета) цвет достаётся целиком: одной плитки мало, выбор не виден
local function signRecolor(btn, c)
	if not plated[btn] or c == C.Plate then
		return
	end
	accent[btn] = c
	local tile = btn:FindFirstChild("ThemeSign")
	if tile then
		tile.BackgroundColor3 = c
	end
	local stackTile = btn:FindFirstChild("ThemeStackTile")
	if stackTile then
		stackTile.BackgroundColor3 = c
	end
	btn.BackgroundColor3 = btn:GetAttribute("Selected") and c or C.Plate
end

-- Герб расы на карточке выбора: надпись с именем расы, а её родитель — карточка. Герб стоит у правого края
-- и занимает почти всю высоту. Сколько места он взял, карточка узнаёт из атрибута EmblemWidth:
-- по нему DraftUI сам сужает свои надписи и ставит короткое описание, тема их не трогает.
function Theme.emblem(label)
	local key = Theme.RaceEmblems[label.Text]
	local card = label.Parent
	if not (SIGIL and key and Theme.icon(key) and card and isButton(card)) or hasLayout(card) then
		return
	end
	if card:FindFirstChild("ThemeEmblem") or innerSize(card).Y < 80 then
		return
	end
	local img = iconImage(key, card, {
		Name = "ThemeEmblem",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -2, 0.5, 0),
		ZIndex = label.ZIndex,
	})
	local function fit()
		local side = math.floor(math.min(innerSize(card).Y - 6, 88))
		img.Size = UDim2.fromOffset(side, side)
		card:SetAttribute("EmblemWidth", math.floor(side * 0.8)) -- по бокам у картинки пустые поля
	end
	fit()
	card:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
end

-- Отсвет цвета расы слева на окне (стиль «Знаки»): полупрозрачная заливка, к правому краю тает
local function raceGlow(frame)
	if frame:FindFirstChild("ThemeGlow") or hasLayout(frame) or frame:IsA("ScrollingFrame") then
		return
	end
	local g = deco("Frame", {
		Name = "ThemeGlow",
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Theme.raceColor(),
		BackgroundTransparency = 0.8, -- ярче нельзя: на зелёном отсвете приглушённый текст станет хуже 4,5:1
		ZIndex = under(frame),
	}, frame)
	deco("UICorner", { CornerRadius = UDim.new(0, R.panel) }, g)
	deco("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.4, 0.85),
			NumberSequenceKeypoint.new(1, 1),
		}),
	}, g)
	ribbons[g] = true -- цвет следом за расой, как у ленты «Гербов»
	hookRace()
end

------------------------------------------------------------------
-- Роли
------------------------------------------------------------------
function Theme.panel(frame, nested)
	frame:SetAttribute("ThemeRole", nested and "chip" or "panel")
	keepColor(frame, nested and "chip" or "panel")
	if Theme.ORNATE then
		sheen(frame, nested and 1.25 or 1.35, 1, 0.66)
	elseif not Theme.GLASS then
		shade(frame, 1, 0.68)
	elseif not nested and frame.BackgroundTransparency < 0.12 then
		frame.BackgroundTransparency = 0.12
	end
	corner(frame, nested and R.chip or R.panel)
	if SIGIL then
		local own = Theme.GLASS and not nested and child(frame, "UIStroke")
		if own and not own:GetAttribute("Themed") and own.Transparency < 1 and own.Color.R > own.Color.B + 0.3 then
			own.Color, own.Thickness, own.Transparency = C.Edge, 1, 0.82 -- золотая рамка окна из скрипта
		end
		-- чистая тёмная плашка: тонкая светлая кромка и отсвет цвета расы у окон
		stroke(frame, C.Edge, 1, nested and 0.92 or 0.86)
		local size = sizeOf(frame)
		if not Theme.GLASS and not nested and size.Y >= 60 and size.X >= 120 then
			raceGlow(frame)
		end
		return
	end
	if painted(frame, nested) then
		return -- окно из нарисованной картинки: рамка, скобы и лента уже на ней
	end
	if HERALDIC then
		stroke(frame, C.Trim, nested and 1 or 2, nested and 0.45 or 0.05)
		local size = frame.AbsoluteSize
		if not nested and (size.Y >= 24 or frame.Size.Y.Offset >= 24 or frame.Size.Y.Scale > 0) then
			hookRace()
			Theme.crest(frame)
			local big = (size.Y >= 60 or frame.Size.Y.Offset >= 60 or frame.Size.Y.Scale > 0)
				and (size.X >= 120 or frame.Size.X.Offset >= 120 or frame.Size.X.Scale > 0)
			if Theme.ORNATE and big and not hasLayout(frame) then
				Theme.ornament(frame)
			end
		end
	else
		stroke(frame, C.Trim, nested and 1 or 1.5, nested and 0.5 or 0.15)
	end
end

function Theme.track(frame)
	frame:SetAttribute("ThemeRole", "track")
	keepColor(frame, "track")
	corner(frame, R.track)
	if SIGIL then
		stroke(frame, C.Outline, 1, 0.5)
		return
	end
	stroke(frame, C.Trim, HERALDIC and 1.5 or 1, HERALDIC and 0.15 or 0.35)
	paintBar(frame)
end

function Theme.fill(frame)
	frame:SetAttribute("ThemeRole", "fill")
	shade(frame, 1, 0.72)
end

function Theme.button(btn, kind)
	btn:SetAttribute("ThemeRole", "button")
	if Theme.GLASS and btn:IsA("TextButton") and btn.Text == "X" then
		btn.BackgroundColor3 = C.Neutral -- «Закрыть» не спорит с главной кнопкой окна
	end
	if kind and KIND[kind] then
		btn.BackgroundColor3 = KIND[kind]
	end
	corner(btn, R.button)
	if not Theme.GLASS then
		shade(btn, 1, 0.74)
	end
	if Theme.ORNATE then
		Theme.gloss(btn)
	end
	if SIGIL then
		local s, made = stroke(btn, C.Edge, 1, 0.82)
		local function edge()
			if not (Theme.GLASS and made) then
				return
			end
			-- у кнопки-иконки телефона цвет не нужен, её узнают по картинке; выбранная остаётся цветной
			local kind = (not plated[btn] or btn:GetAttribute("Selected")) and buttonKind(btn.BackgroundColor3)
			s.Color = EDGE[kind] or C.Edge
			s.Thickness, s.Transparency = EDGE[kind] and 1.5 or 1, EDGE[kind] and 0.35 or 0.8
		end
		keepColor(btn, "button", function(c)
			signRecolor(btn, c)
			edge()
		end)
		Theme.sign(btn)
		edge()
	elseif HERALDIC then
		-- кнопка в золотой оправе, как печать на грамоте
		stroke(btn, C.Gilt, 1.5, 0.15)
		-- нарисованная кнопка по цвету; скрипт перекрасил кнопку (выбрано, недоступно) — картинка следом
		keepColor(btn, "button", function()
			paintButton(btn)
		end)
	else
		local s, made = stroke(btn, C.Outline, 1.5, 0.1)
		keepColor(btn, "button", made and function(c)
			s.Color = darker(c, 0.45)
		end or nil)
	end
	if btn:IsA("TextButton") then
		-- рамка, которую скрипт дал кнопке, обводит кнопку: без этого режима Roblox обводит ею буквы
		for _, s in ipairs(btn:GetChildren()) do
			if s:IsA("UIStroke") then
				s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			end
		end
		Theme.text(btn, false)
	end
end

function Theme.title(label, color)
	label:SetAttribute("ThemeRole", "title")
	if Theme.Fonts.Title then
		label.FontFace = Theme.Fonts.Title
	end
	label.TextColor3 = color or C.Title
	if label.TextStrokeTransparency > 0.6 then
		label.TextStrokeColor3 = C.Outline
		label.TextStrokeTransparency = 0.6
	end
	if Theme.ORNATE and not color and not label:GetAttribute("NoRibbon") then
		-- орнамент только у заголовков окон: нарисованная лента, а без картинки — золотая черта
		if not paintRibbon(label) then
			Theme.underline(label)
		end
	end
end

------------------------------------------------------------------
-- Контраст текста на кнопках: 4,5 к 1 (как в правилах доступности WCAG), иначе текст становится белым
-- с тёмной обводкой (белому с обводкой хватает 3 к 1), а на светлой кнопке — тёмным
------------------------------------------------------------------
local function lum(c)
	local function ch(x)
		return x <= 0.03928 and x / 12.92 or ((x + 0.055) / 1.055) ^ 2.4
	end
	return 0.2126 * ch(c.R) + 0.7152 * ch(c.G) + 0.0722 * ch(c.B)
end
function Theme.contrast(a, b)
	local la, lb = lum(a), lum(b)
	if la < lb then
		la, lb = lb, la
	end
	return (la + 0.05) / (lb + 0.05)
end
Theme.DARK_TEXT = Color3.fromRGB(28, 18, 6)
-- Цвет текста для фона bg: прежний, если читается; иначе белый, а на светлой заливке тёмный.
-- Меряем по верху градиента, где заливка светлее всего. Книзу она темнеет, поэтому тёмный текст
-- там читается хуже, чем по расчёту: на средних цветах (зелёная «Взять квест») всегда берём белый.
function Theme.readable(text, bg)
	local white = Color3.new(1, 1, 1)
	local enough = Theme.contrast(text, bg) >= 4.5
	if enough and lum(text) > lum(bg) then
		return text, false
	end
	if Theme.contrast(white, bg) >= 3 then
		return white, true
	end
	return enough and text or Theme.DARK_TEXT, false
end

-- Следит, чтобы текст читался на заливке host (сама кнопка или кнопка-родитель надписи)
local function keepReadable(label, host)
	local busy = false
	local function apply()
		if busy or faceTransparency(host) > 0.6 then
			return
		end
		busy = true
		local c, outline = Theme.readable(label.TextColor3, host.BackgroundColor3)
		if c ~= label.TextColor3 then
			label.TextColor3 = c
		end
		if outline then
			label.TextStrokeColor3 = C.Outline
			label.TextStrokeTransparency = math.min(label.TextStrokeTransparency, 0.35)
		end
		busy = false
	end
	apply()
	label:GetPropertyChangedSignal("TextColor3"):Connect(apply)
	host:GetPropertyChangedSignal("BackgroundColor3"):Connect(apply)
	host:GetPropertyChangedSignal("BackgroundTransparency"):Connect(apply)
end

-- Текст: тёплый белый вместо чисто белого и лёгкая обводка, чтобы читался поверх карты.
-- Надпись на кнопке (сама кнопка или метка внутри неё) вместо этого держит контраст с заливкой кнопки.
local function buttonHost(label)
	if label:IsA("TextButton") and faceTransparency(label) < 0.9 then
		return label
	end
	local p = label.Parent
	if p and (p:IsA("TextButton") or p:IsA("ImageButton")) and faceTransparency(p) < 0.9 then
		return p
	end
	return nil
end

function Theme.text(label, onWorld)
	-- число на полосе (казна, здоровье) лежит на яркой заливке: всегда плотная тёмная обводка
	local parentRole = label.Parent and label.Parent:GetAttribute("ThemeRole")
	if parentRole == "track" or parentRole == "fill" then
		label.TextStrokeColor3 = C.Outline
		label.TextStrokeTransparency = math.min(label.TextStrokeTransparency, 0.1)
	end
	if label.TextStrokeTransparency >= 1 then
		label.TextStrokeColor3 = C.Outline
		label.TextStrokeTransparency = onWorld and 0.45 or 0.75
	end
	local host = buttonHost(label)
	if host then
		keepReadable(label, host)
		return
	end
	local function warm()
		local c = label.TextColor3
		if c.R > 0.97 and c.G > 0.97 and c.B > 0.97 then
			label.TextColor3 = C.Text
		end
	end
	warm()
	label:GetPropertyChangedSignal("TextColor3"):Connect(warm)
end

-- Плавное появление окна: рамка и фон проявляются за 0,15 с (дёшево, без размытия и без смены размеров)
local FADE = TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
function Theme.fadeIn(frame)
	local img = faces[frame]
	if img then
		local it = img.ImageTransparency
		img.ImageTransparency = math.min(1, it + 0.6)
		TweenService:Create(img, FADE, { ImageTransparency = it }):Play()
		return
	end
	local s = child(frame, "UIStroke")
	local bg = frame.BackgroundTransparency
	frame.BackgroundTransparency = math.min(1, bg + 0.6)
	TweenService:Create(frame, FADE, { BackgroundTransparency = bg }):Play()
	if s then
		local st = s.Transparency
		s.Transparency = 1
		TweenService:Create(s, FADE, { Transparency = st }):Play()
	end
end

------------------------------------------------------------------
-- Автоматическое оформление: что это за элемент
------------------------------------------------------------------
local function blocked(g)
	local p = g
	while p and not p:IsA("ScreenGui") do
		if p:GetAttribute("NoTheme") then
			return true
		end
		p = p.Parent
	end
	return p and p:GetAttribute("NoTheme") == true
end

local function insidePanel(g)
	local p = g.Parent
	while p and p:IsA("GuiObject") do
		local r = p:GetAttribute("ThemeRole")
		if r == "panel" or r == "chip" or r == "button" then
			return true
		end
		p = p.Parent
	end
	return false
end

local function hasChildFrame(g)
	for _, c in ipairs(g:GetChildren()) do
		if c:IsA("Frame") then
			return true
		end
	end
	return false
end

local function isTitle(label)
	local f = label.Font
	local bold = f == Enum.Font.GothamBold or f == Enum.Font.GothamBlack or f == Enum.Font.SourceSansBold
	if not bold then
		return false
	end
	local big = label.TextSize >= 16 or (label.TextScaled and sizeOf(label).Y >= 20)
	if not big then
		return false
	end
	-- надписи на маленьких кнопках (умения, таймеры) остаются рублеными: цифры так читаются лучше
	local p = label.Parent
	if p and isButton(p) and sizeOf(p).X < 150 then
		return false
	end
	return true
end

function Theme.skin(g)
	if not g:IsA("GuiObject") or g:GetAttribute("ThemeRole") or blocked(g) then
		return
	end
	g:SetAttribute("ThemeRole", "seen")
	local size = sizeOf(g)
	local filled = g.BackgroundTransparency < 0.9
	if isButton(g) then
		if filled and size.X >= 16 and size.Y >= 16 then
			Theme.button(g)
			return
		end
		if g:IsA("TextButton") then
			Theme.text(g, true)
		end
		if filled then
			-- скрытая кнопка («Выйти из матча», «В бой») размер получает позже: оформляем, когда он появился,
			-- иначе она навсегда оставалась без иконки и цветов темы
			local waiting
			waiting = g:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
				local now = sizeOf(g)
				if waiting and now.X >= 16 and now.Y >= 16 then
					waiting:Disconnect()
					waiting = nil
					Theme.button(g)
				end
			end)
		end
		return
	end
	if g:IsA("TextLabel") and Theme.RaceEmblems[g.Text] then
		Theme.emblem(g) -- имя расы на карточке выбора: рядом её герб
	end
	if g:IsA("TextLabel") or g:IsA("TextBox") then
		if isTitle(g) and not (g.Parent and g.Parent:GetAttribute("ThemeRole") == "track") then
			local parentRole = g.Parent and g.Parent:GetAttribute("ThemeRole")
			if parentRole == "panel" then
				Theme.title(g) -- заголовок окна — золотом
			elseif parentRole == "chip" then
				Theme.title(g, C.Text)
			else
				g:SetAttribute("ThemeRole", "title")
				if Theme.Fonts.Title then
					g.FontFace = Theme.Fonts.Title
				end
				Theme.text(g, not insidePanel(g))
			end
		else
			Theme.text(g, not insidePanel(g))
		end
		return
	end
	if not (g:IsA("Frame") or g:IsA("ScrollingFrame")) or not filled then
		return
	end
	local c = g.BackgroundColor3
	if c.R + c.G + c.B < 0.05 then
		return -- чёрные затемнения и шторки перезарядки
	end
	local parentRole = g.Parent and g.Parent:GetAttribute("ThemeRole")
	if parentRole == "track" and not Theme.isDark(c) then
		Theme.fill(g) -- заполнение полосы: объём градиентом
		return
	end
	if size.X < 10 or size.Y < 6 then
		return -- точки, риски, маркеры
	end
	if Theme.isDark(c) then
		if size.Y <= 26 and hasChildFrame(g) then
			Theme.track(g)
		else
			Theme.panel(g, insidePanel(g))
			if not insidePanel(g) then
				g:GetPropertyChangedSignal("Visible"):Connect(function()
					if g.Visible then
						Theme.fadeIn(g)
					end
				end)
			end
		end
	end
end

return Theme
