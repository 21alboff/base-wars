-- ModuleScript "LevelOrb" -> StarterPlayerScripts.Client
-- Шар уровня героя (просьба ilias 24.12): кружок слева от полосы здоровья, в нём плещется жидкость. Она поднимается
-- вместе с опытом; в центре уровень, под ним опыт дробью. Есть что прокачать — шар сияет и ждёт нажатия.
-- Рисует и создаёт SkillsUI. Опыт считает XpShow: сюда же летят шарики за убитых существ (LevelUpFX).
--
-- Жидкость — круг с градиентом прозрачности: ниже поверхности она видна, выше нет. Наклон и сдвиг градиента
-- качаются, получается волна. Отсекать прямоугольник по кругу Roblox умеет только через CanvasGroup, а он дороже.

local LevelOrb = {}

local GOLD = Color3.fromRGB(255, 210, 90)
local DARK = Color3.fromRGB(16, 18, 32)
local READY = Color3.fromRGB(150, 104, 26) -- пустая часть шара, когда есть что прокачать
local WHITE = Color3.new(1, 1, 1)
local GLOW = "rbxassetid://89446272746723" -- мягкое пятно света (StrikeFx.TEX.glow)
local Z = 5 -- у экрана боя общий порядок слоёв: шар поверх полос

local function make(class, props, parent)
	local o = Instance.new(class)
	if o:IsA("GuiObject") then
		o:SetAttribute("ThemeRole", "deco") -- шар рисуем сами, тема его не перекрашивает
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

function LevelOrb.new(gui, Theme)
	local M = {}
	local orb = round(make("TextButton", {
		Name = "Level", -- это имя знают LevelUpFX, обучение и проверки
		Text = "", AutoButtonColor = false, BackgroundColor3 = DARK, BackgroundTransparency = 0.12, ZIndex = Z,
	}, gui))
	M.frame = orb
	-- сияние за шаром и вокруг него
	local halo = make("ImageLabel", { Name = "Halo", BackgroundTransparency = 1, Image = GLOW, ImageColor3 = GOLD, ImageTransparency = 1, Size = UDim2.fromScale(3, 3), ZIndex = Z - 1 }, orb)
	-- свет изнутри: поверх жидкости, под цифрами
	local shine = make("ImageLabel", { Name = "Shine", BackgroundTransparency = 1, Image = GLOW, ImageColor3 = Color3.fromRGB(255, 236, 170), ImageTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = Z + 3 }, orb)

	-- два слоя жидкости: дальняя волна темнее и качается навстречу ближней
	local function liquid(name, z)
		local f = round(make("Frame", { Name = name, Size = UDim2.new(1, -6, 1, -6), BackgroundColor3 = WHITE, ZIndex = z }, orb))
		local g = make("UIGradient", {
			Rotation = 90,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.49, 1), NumberSequenceKeypoint.new(0.51, 0), NumberSequenceKeypoint.new(1, 0),
			}),
		}, f)
		return f, g
	end
	local back, backWave = liquid("Back", Z + 1)
	local front, frontWave = liquid("Fill", Z + 2)
	local bubbles = {}
	for i = 1, 4 do
		bubbles[i] = round(make("Frame", { Name = "Bubble", BackgroundColor3 = WHITE, BackgroundTransparency = 0.5, Size = UDim2.fromOffset(3 + i % 2 * 2, 3 + i % 2 * 2), ZIndex = Z + 3 }, orb))
	end
	-- стекло: блик сверху и ободок
	round(make("Frame", { Name = "Shine", BackgroundColor3 = WHITE, BackgroundTransparency = 0.72, Size = UDim2.fromScale(0.46, 0.2), Position = UDim2.fromScale(0.42, 0.17), Rotation = -14, ZIndex = Z + 4 }, orb))
	local rim = make("UIStroke", { Color = GOLD, Thickness = 3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, orb)
	-- кольцо расходится от шара, пока он ждёт нажатия
	local wave = round(make("Frame", { Name = "Wave", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = Z - 1 }, orb))
	local waveStroke = make("UIStroke", { Color = GOLD, Thickness = 3, Transparency = 1 }, wave)

	local function label(name, props)
		local l = make("TextLabel", { Name = name, BackgroundTransparency = 1, Font = Enum.Font.GothamBlack, TextColor3 = WHITE, TextStrokeColor3 = Color3.fromRGB(10, 12, 24),
			TextStrokeTransparency = 0.15, Text = "", ZIndex = Z + 5 }, orb)
		for k, v in pairs(props) do
			l[k] = v
		end
		if Theme.Fonts and Theme.Fonts.Bold then
			l.FontFace = Theme.Fonts.Bold
		end
		return l
	end
	local number = label("Number", { Size = UDim2.fromScale(1, 0.5), Position = UDim2.fromScale(0.5, 0.4) })
	local xp = label("Xp", { Size = UDim2.new(1, 0, 0, 14), Position = UDim2.fromScale(0.5, 0.71) })
	-- сколько усилений накопилось: опыт идёт дальше, даже если прокачку отложили
	local badge = round(make("TextLabel", { Name = "Count", BackgroundColor3 = Color3.fromRGB(214, 66, 58), Font = Enum.Font.GothamBlack, TextColor3 = WHITE, TextSize = 13,
		Size = UDim2.fromOffset(22, 22), Position = UDim2.fromScale(0.88, 0.12), Visible = false, ZIndex = Z + 6 }, orb))

	function M.size(d)
		orb.Size = UDim2.fromOffset(d, d)
		number.TextSize = math.floor(d * 0.42)
		xp.TextSize = math.max(11, math.floor(d * 0.17))
	end

	-- Кадр. fill — опыт долетел и показан, lead — уже прибыл, beat 0..1 — толчки перед новым уровнем,
	-- count — сколько ждёт прокачки, lit — способности уже подсвечены, calm — лёгкая графика: без пузырей
	function M.step(now, s)
		local fill = math.clamp(s.fill, 0, 1)
		-- у самого дна и у края жидкость почти не качается
		local sway = 0.35 + 0.65 * math.sin(math.pi * fill) + s.beat * 1.5
		local level = 0.5 - (0.04 + 0.92 * fill)
		frontWave.Offset = Vector2.new(0, level + 0.012 * math.sin(now * 2.3) * sway)
		frontWave.Rotation = 90 + 7 * math.sin(now * 1.7) * sway
		backWave.Offset = Vector2.new(0, 0.5 - (0.06 + 0.92 * math.clamp(math.max(s.lead, fill), 0, 1)) + 0.014 * math.sin(now * 2.9 + 1) * sway)
		backWave.Rotation = 90 - 8 * math.sin(now * 1.4 + 0.7) * sway
		local c = s.color:Lerp(Color3.fromRGB(255, 225, 140), math.max(s.beat, s.count > 0 and 0.35 or 0))
		if c ~= M.color then
			M.color = c
			-- у поверхности светлая кромка, ко дну темнее
			frontWave.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, WHITE), ColorSequenceKeypoint.new(0.5, c:Lerp(WHITE, 0.75)), ColorSequenceKeypoint.new(0.56, c), ColorSequenceKeypoint.new(1, c:Lerp(Color3.new(0, 0, 0), 0.45)),
			})
			backWave.Color = ColorSequence.new(c:Lerp(WHITE, 0.45), c:Lerp(Color3.new(0, 0, 0), 0.3))
		end
		for i, b in ipairs(bubbles) do
			local k = (now * (0.22 + i * 0.05) + i * 0.27) % 1
			local y = 0.92 - k * 0.8
			b.Visible = not s.calm and y > 1 - fill + 0.06
			b.Position = UDim2.fromScale(0.5 + (i - 2.5) * 0.13 + 0.03 * math.sin(now * 3 + i), y)
		end
		local ready = s.count > 0
		local pulse = 0.5 + 0.5 * math.sin(now * 4.2)
		halo.ImageTransparency = ready and 0.35 * pulse or 1 - 0.8 * s.beat
		shine.ImageTransparency = ready and 0.3 + 0.4 * pulse or 1 - 0.5 * s.beat
		orb.BackgroundColor3 = ready and READY:Lerp(DARK, 0.6 * pulse) or DARK
		halo.Rotation = now * 20 % 360
		rim.Color = (ready or s.beat > 0) and GOLD:Lerp(WHITE, 0.5 * pulse) or Color3.fromRGB(198, 168, 104)
		rim.Thickness = ready and 3 + 1.5 * pulse or 2.5
		local out = now * 0.8 % 1
		waveStroke.Transparency = ready and not s.lit and 0.15 + 0.85 * out or 1
		wave.Size = UDim2.fromScale(1 + 0.75 * out, 1 + 0.75 * out)
	end

	function M.write(level, cur, need, count)
		number.Text = tostring(level)
		xp.Text = cur and string.format("%d/%d", cur, need) or "макс."
		badge.Text = tostring(count)
		badge.Visible = count > 1
	end

	return M
end

return LevelOrb
