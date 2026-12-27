-- ModuleScript "Glass" -> StarterPlayerScripts.Client
-- Общий вид окон «тёмное стекло» (выбор ilias, 27.12.2026): как панель героя и лавка. Тонкая светлая обводка,
-- без золотых рамок. Главное действие с мятной обводкой, выбранное с голубой, опасное с красной.
-- Элемент со стеклом общая тема (Theme) не перекрашивает: атрибут NoTheme.

local ArcBar = require(script.Parent:WaitForChild("ArcBar"))

local Glass = {}

local WHITE = Color3.new(1, 1, 1)
Glass.DARK = Color3.fromRGB(11, 15, 18)
Glass.TEXT = WHITE
Glass.MUTED = Color3.fromRGB(190, 197, 208)
Glass.MINT, Glass.BLUE, Glass.VIOLET = ArcBar.COOL[1], ArcBar.COOL[2], ArcBar.COOL[3]
Glass.GOLD = Color3.fromRGB(255, 214, 120) -- только золото и печати
Glass.RED = Color3.fromRGB(255, 120, 104)

local function child(o, class)
	local c = o:FindFirstChildOfClass(class)
	if not c then
		c = Instance.new(class)
		c.Parent = o
	end
	return c
end

local function edge(o, color, thickness, transparency)
	local s = child(o, "UIStroke")
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Color, s.Thickness, s.Transparency = color, thickness, transparency
	return s
end

-- Окно или плашка. clear — прозрачность: 0.18 у окон с текстом, 0.4 у плашек поверх боя
function Glass.panel(o, radius, clear)
	o:SetAttribute("NoTheme", true)
	o.BorderSizePixel = 0
	o.BackgroundColor3, o.BackgroundTransparency = Glass.DARK, clear or 0.18
	child(o, "UICorner").CornerRadius = UDim.new(0, radius or 16)
	return edge(o, WHITE, 1, 0.82)
end

local KINDS = { -- цвет заливки, её прозрачность, обводка, её прозрачность
	plain = { WHITE, 0.92, WHITE, 0.8 },
	go = { Glass.MINT, 0.82, Glass.MINT, 0.15 },
	on = { Glass.BLUE, 0.78, Glass.BLUE, 0.1 },
	stop = { Glass.RED, 0.86, Glass.RED, 0.35 },
	off = { WHITE, 0.97, WHITE, 0.9 },
}
-- Кнопка: kind — plain, go (главное действие), on (выбрано), stop (выйти, отменить), off (закрыто)
function Glass.button(b, kind, radius)
	local k = KINDS[kind or "plain"]
	b:SetAttribute("NoTheme", true)
	b.BorderSizePixel = 0
	b.BackgroundColor3, b.BackgroundTransparency = k[1], k[2]
	child(b, "UICorner").CornerRadius = UDim.new(0, radius or 12)
	return edge(b, k[3], 1.5, k[4])
end

-- Полоска: тёмный жёлоб и заливка от голубого к мятному, как дуга уровня
function Glass.bar(back, fill)
	back:SetAttribute("NoTheme", true)
	back.BorderSizePixel, fill.BorderSizePixel = 0, 0
	back.BackgroundColor3, back.BackgroundTransparency = WHITE, 0.88
	fill.BackgroundColor3 = WHITE
	child(back, "UICorner").CornerRadius = UDim.new(1, 0)
	child(fill, "UICorner").CornerRadius = UDim.new(1, 0)
	child(fill, "UIGradient").Color = ColorSequence.new(Glass.BLUE, Glass.MINT)
end

return Glass
