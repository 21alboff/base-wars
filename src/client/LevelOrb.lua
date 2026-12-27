-- ModuleScript "LevelOrb" -> StarterPlayerScripts.Client
-- Круг уровня героя (выбор ilias 27.12.2026, вариант «Дуга»): тёмный полупрозрачный круг, вокруг него тонкая дуга опыта
-- с разрывом внизу, в центре уровень. В разрыве белая метка «стрелка вверх и число»: столько прокачек ждёт. Есть что
-- прокачать — круг мягко светится и ждёт нажатия. Рисует и создаёт SkillsUI. Опыт считает XpShow: сюда же летят
-- шарики за убитых существ (LevelUpFX, на конец дуги — M.tip). Такой же круг, только золотой, у уровня армии на телефоне
-- (DraftUI). Пора повышать — круг мигает сам, отдельной плашки с приглашением нет (просьба ilias).

local ArcBar = require(script.Parent:WaitForChild("ArcBar"))

local LevelOrb = {}

local DARK = Color3.fromRGB(11, 15, 18)
local WHITE = Color3.new(1, 1, 1)
local GLOW = "rbxassetid://89446272746723" -- мягкое пятно света (StrikeFx.TEX.glow)
local Z = 5 -- у экрана боя общий порядок слоёв: круг поверх подложки

local function make(class, props, parent)
	local o = Instance.new(class)
	if o:IsA("GuiObject") then
		o:SetAttribute("ThemeRole", "deco") -- круг рисуем сами, тема его не перекрашивает
		o.BorderSizePixel = 0
		o.AnchorPoint = Vector2.new(0.5, 0.5)
		o.Position = UDim2.fromScale(0.5, 0.5)
	end
	for k, v in pairs(props) do
		o[k] = v
	end
	o.Parent = parent
	return o
end

local function round(o)
	make("UICorner", { CornerRadius = UDim.new(1, 0) }, o)
	return o
end

-- o: name — имя кнопки, color — цвет вдоль дуги, glow — цвет света
function LevelOrb.new(gui, Theme, o)
	o = o or {}
	local glow = o.glow or ArcBar.COOL[2]
	local M = {}
	local orb = make("TextButton", {
		Name = o.name or "Level", -- это имя знают LevelUpFX, обучение и проверки
		Text = "", AutoButtonColor = false, BackgroundTransparency = 1, ZIndex = Z,
	}, gui)
	round(orb)
	M.frame = orb
	-- мягкий свет за кругом: только когда есть что прокачать или вот-вот новый уровень
	local halo = make("ImageLabel", { Name = "Halo", BackgroundTransparency = 1, Image = GLOW, ImageColor3 = glow, ImageTransparency = 1, Size = UDim2.fromScale(2, 2), ZIndex = Z - 1 }, orb)
	local core = round(make("Frame", { Name = "Core", BackgroundColor3 = DARK, BackgroundTransparency = 0.55, Size = UDim2.fromScale(0.86, 0.86), ZIndex = Z }, orb))
	local arc = ArcBar.new(orb, { name = "Fill", z = Z + 1, parts = 44, color = o.color or ArcBar.cool, track = 0.8, dot = true })
	-- тонкое кольцо расходится от круга, пока он ждёт нажатия
	local wave = round(make("Frame", { Name = "Wave", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = Z - 1 }, orb))
	local waveStroke = make("UIStroke", { Color = WHITE, Thickness = 1.5, Transparency = 1 }, wave)

	local function label(name, props)
		local l = make("TextLabel", { Name = name, BackgroundTransparency = 1, Font = Enum.Font.GothamBlack, TextColor3 = WHITE, TextStrokeColor3 = DARK,
			TextStrokeTransparency = 0.6, Text = "", ZIndex = Z + 3 }, orb)
		for k, v in pairs(props) do
			l[k] = v
		end
		if Theme.Fonts and Theme.Fonts.Bold then
			l.FontFace = Theme.Fonts.Bold
		end
		return l
	end
	local number = label("Number", { Size = UDim2.fromScale(1, 0.6) })
	-- опыт дробью: только под курсором, на экране он виден по дуге
	local xp = label("Xp", { Size = UDim2.new(1, 0, 0, 14), Position = UDim2.fromScale(0.5, 0.76), TextSize = 12, Visible = false })
	-- сколько усилений накопилось: опыт идёт дальше, даже если прокачку отложили
	local badge = round(make("Frame", { Name = "Count", BackgroundColor3 = WHITE, Position = UDim2.new(0.5, 0, 1, -7), Visible = false, ZIndex = Z + 4 }, orb))
	for i, bar in ipairs({ { 0, 1, 2, 9, 0 }, { -2, -1.5, 2, 6, 45 }, { 2, -1.5, 2, 6, -45 } }) do -- стрелка вверх из трёх чёрточек
		make("Frame", { Name = "Arrow" .. i, BackgroundColor3 = DARK, Position = UDim2.new(0, 12 + bar[1], 0.5, bar[2]), Size = UDim2.fromOffset(bar[3], bar[4]), Rotation = bar[5], ZIndex = Z + 5 }, badge)
	end
	local badgeText = make("TextLabel", { Name = "Points", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 18, 0.5, 0), Font = Enum.Font.GothamBlack, TextColor3 = DARK,
		TextSize = 13, TextStrokeTransparency = 1, Text = "", ZIndex = Z + 5 }, badge)
	if Theme.Fonts and Theme.Fonts.Bold then
		badgeText.FontFace = Theme.Fonts.Bold
	end

	local hovered = false
	orb.MouseEnter:Connect(function()
		hovered = true
	end)
	orb.MouseLeave:Connect(function()
		hovered = false
	end)

	function M.size(d)
		orb.Size = UDim2.fromOffset(d, d)
		number.TextSize = math.floor(d * 0.46)
		badge.Position = UDim2.new(0.5, 0, 1, d < 60 and -1 or -7) -- на маленьком круге метка ниже, чтобы не лечь на цифру
		arc.size(d, math.max(3, math.floor(d * 0.04 + 0.5)))
	end

	-- Кадр. fill — опыт долетел и показан, lead — уже прибыл, beat 0..1 — толчки перед новым уровнем,
	-- count — сколько ждёт прокачки, lit — способности уже подсвечены, calm — лёгкая графика: без расходящегося кольца
	function M.step(now, s)
		arc.set(s.fill, s.lead)
		local ready = s.count > 0
		local pulse = 0.5 + 0.5 * math.sin(now * 5)
		halo.ImageTransparency = math.min(ready and 0.75 - 0.5 * pulse or 1, 1 - 0.7 * s.beat)
		local blink = ready and not s.lit and pulse or 0
		core.BackgroundColor3 = DARK:Lerp(glow, 0.55 * blink)
		core.BackgroundTransparency = 0.55 - 0.15 * s.beat - 0.25 * blink
		number.Position = UDim2.fromScale(0.5, hovered and 0.44 or 0.5)
		xp.Visible = hovered
		local out = now * 0.6 % 1
		waveStroke.Transparency = ready and not s.lit and not s.calm and 0.5 + 0.5 * out or 1
		wave.Size = UDim2.fromScale(1 + 0.4 * out, 1 + 0.4 * out)
	end

	-- Куда лететь шарикам опыта: конец дуги, смещение от середины круга в пикселях
	function M.tip(u)
		return arc.point(u)
	end

	function M.write(level, cur, need, count)
		number.Text = tostring(level)
		xp.Text = cur and string.format("%d/%d", cur, need) or "макс."
		badgeText.Text = tostring(count)
		local w = count > 9 and 18 or 10
		badgeText.Size = UDim2.fromOffset(w, 16)
		badge.Size = UDim2.fromOffset(24 + w, 19)
		badge.Visible = count > 0
	end

	return M
end

return LevelOrb
