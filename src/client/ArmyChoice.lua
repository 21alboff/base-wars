-- ModuleScript "ArmyChoice" -> StarterPlayerScripts.Client
-- Окно прокачки армии. Сверху три шкалы — урон по врагам, урон по зданиям, прочность: синяя полоса наша, красная
-- врага. Под каждой шкалой карточка решения, которое поднимает её на очко, и то, чему она противостоит у врага.
-- Два вида: выбор (казна набрала на уровень, идёт отсчёт) и просмотр следующего уровня заранее —
-- нажатие на панель армии или клавиша T. Считает всё Shared.ArmyAdvice, здесь только рисование.
-- Создаёт и ставит на место DraftUI.

local ArmyChoice = {}

local GOOD = Color3.fromRGB(120, 220, 130)
local GOLD = Color3.fromRGB(246, 205, 100)
local SOFT = Color3.fromRGB(200, 198, 190)
local CARD = Color3.fromRGB(52, 54, 74)
local CARD_PICKED = Color3.fromRGB(38, 112, 54)
local COLORS = { damage = Color3.fromRGB(255, 130, 115), building = Color3.fromRGB(246, 205, 100), armor = Color3.fromRGB(130, 185, 255) }
local US, THEM = Color3.fromRGB(74, 144, 226), Color3.fromRGB(224, 80, 60)
local FULL = 8 -- очков на полную полосу: столько решений в матче

local function make(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do
		o[k] = v
	end
	o.Parent = parent
	return o
end

local function label(parent, size, props)
	local t = make("TextLabel", {
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		TextSize = size,
		TextColor3 = Color3.new(1, 1, 1),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextWrapped = true,
		ZIndex = 13,
		Text = "",
	}, nil)
	for k, v in pairs(props or {}) do
		t[k] = v
	end
	t.Parent = parent
	return t
end

local function place(o, x, y, w, h)
	o.Position, o.Size = UDim2.fromOffset(x, y), UDim2.fromOffset(w, h)
end

-- Слои явные (у экрана боя общий порядок ZIndex): окно 10, плашки 11, полосы 12, надписи и картинки 13 —
-- числа плашки хода и её кнопки под окном не просвечивают.
-- gui — экран боя; deps: Theme, onPick(номер), onClose()
function ArmyChoice.new(gui, deps)
	local Theme = deps.Theme
	local M = {}
	local panel = make("Frame", {
		Name = "ChoicePanel", -- обучение подсвечивает выбор бойца по этому имени
		BackgroundColor3 = Color3.fromRGB(25, 25, 35),
		BackgroundTransparency = 0.06,
		ZIndex = 10,
		Active = true, -- под окном нажатия не проходят
		Visible = false,
	}, gui)
	make("UICorner", { CornerRadius = UDim.new(0, 12) }, panel)
	M.panel = panel

	local title = label(panel, 18, { Name = "Title" })
	local clock = label(panel, 15, { Name = "Clock", TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = GOLD })
	local close = make("TextButton", {
		Name = "Close", Text = "X", Font = Enum.Font.GothamBold, TextSize = 16,
		TextColor3 = Color3.new(1, 1, 1), BackgroundColor3 = Color3.fromRGB(168, 71, 59), Visible = false, ZIndex = 13,
	}, panel)
	make("UICorner", { CornerRadius = UDim.new(0, 10) }, close)
	close.MouseButton1Click:Connect(function()
		deps.onClose()
	end)

	-- шкалы: название, наша полоса с числом и полоса врага
	local scales = {}
	for i = 1, 3 do
		local box = make("Frame", { Name = "Scale" .. i, BackgroundColor3 = Color3.fromRGB(38, 40, 56), BorderSizePixel = 0, ZIndex = 11 }, panel)
		make("UICorner", { CornerRadius = UDim.new(0, 8) }, box)
		local sc = { box = box, name = label(box, 13, { Name = "ScaleName" }), rows = {} }
		for k, who in ipairs({ "Мы", "Враг" }) do
			local back = make("Frame", { Name = "Bar" .. k, BackgroundColor3 = Color3.fromRGB(20, 21, 30), BorderSizePixel = 0, ZIndex = 12 }, box)
			back:SetAttribute("ThemeRole", "deco")
			local fill = make("Frame", { Name = "Fill", BackgroundColor3 = k == 1 and US or THEM, BorderSizePixel = 0,
				Size = UDim2.fromScale(0, 1), ZIndex = 13 }, back)
			fill:SetAttribute("ThemeRole", "deco")
			sc.rows[k] = {
				who = label(box, 12, { Name = "Who" .. k, Text = who, TextColor3 = SOFT, Font = Enum.Font.GothamMedium }),
				back = back, fill = fill,
				points = label(box, 13, { Name = "Points" .. k, TextXAlignment = Enum.TextXAlignment.Right }),
			}
		end
		scales[i] = sc
	end
	local focus = label(panel, 14, { Name = "Focus", TextColor3 = GOLD, TextXAlignment = Enum.TextXAlignment.Center })

	local cards = {}
	for i = 1, 3 do
		local b = make("TextButton", {
			Name = "Option" .. i, Text = "", BackgroundColor3 = CARD, AutoButtonColor = true, BorderSizePixel = 0, ZIndex = 11,
		}, panel)
		make("UICorner", { CornerRadius = UDim.new(0, 10) }, b)
		b.MouseButton1Click:Connect(function()
			deps.onPick(i)
		end)
		cards[i] = {
			button = b,
			icon = Theme.picture(b, "UnitIcon", nil, 42, nil, { ZIndex = 13 }),
			name = label(b, 15, { Name = "UnitName" }),
			text = label(b, 13, { Name = "Role", Font = Enum.Font.GothamMedium, TextYAlignment = Enum.TextYAlignment.Top }),
			scale = label(b, 13, { Name = "Scale" }),
			points = label(b, 25, { Name = "Points" }),
			facts = label(b, 13, { Name = "Facts", TextXAlignment = Enum.TextXAlignment.Center }),
		}
	end
	local foot = label(panel, 12, { Name = "Foot", TextColor3 = SOFT, Font = Enum.Font.GothamMedium, TextXAlignment = Enum.TextXAlignment.Center })

	-- compact — телефон: без подвала (срок виден в шапке)
	function M.layout(compact)
		local W, pad, gap = 600, 8, 8
		local scaleY = close.Visible and 52 or 34
		local focusY = scaleY + 58
		local cardY, cardH = focusY + 22, 172
		local H = cardY + cardH + (compact and 6 or 28)
		panel.Size = UDim2.fromOffset(W, H)
		place(title, pad + 2, 5, W - 210, 26)
		place(clock, W - 184 - (close.Visible and 56 or 0), 5, 172, 26)
		place(close, W - 58, 0, 58, 50)
		local cw = (W - 2 * pad - 2 * gap) / 3
		for i, s in ipairs(scales) do
			place(s.box, pad + (i - 1) * (cw + gap), scaleY, cw, 54)
			place(s.name, 10, 2, cw - 20, 18)
			for k, r in ipairs(s.rows) do
				local y = 4 + k * 16
				place(r.who, 10, y, 36, 15)
				place(r.back, 48, y + 4, cw - 78, 7)
				place(r.points, cw - 28, y, 18, 15)
			end
		end
		place(focus, pad, focusY, W - 2 * pad, 20)
		for i, c in ipairs(cards) do
			place(c.button, pad + (i - 1) * (cw + gap), cardY, cw, cardH)
			c.icon.Position = UDim2.fromOffset(8, 8)
			place(c.name, 56, 8, cw - 62, 40)
			place(c.text, 10, 56, cw - 16, 34)
			place(c.scale, 10, 94, cw - 16, 18)
			place(c.points, 10, 111, cw - 16, 30)
			place(c.facts, 6, cardH - 24, cw - 12, 18)
		end
		foot.Visible = not compact
		place(foot, pad, H - 24, W - 2 * pad, 18)
	end

	-- view: { preview, level, ask, scales, options, focus (ArmyAdvice.view), myVote, foot }
	function M.show(view)
		title.Text = view.preview and string.format("Впереди %d уровень армии", view.level)
			or string.format("%d уровень. %s", view.level, view.ask or "")
		close.Visible = view.preview == true
		foot.Text = view.foot or ""
		focus.Text = view.focus
		for i, s in ipairs(scales) do
			local v = view.scales[i]
			s.name.Text = v.name
			s.name.TextColor3 = COLORS[v.key]
			for k, n in ipairs({ v.mine, v.theirs }) do
				s.rows[k].points.Text = tostring(n)
				s.rows[k].fill.Size = UDim2.fromScale(math.min(1, n / FULL), 1)
			end
		end
		for i, c in ipairs(cards) do
			local o = view.options[i]
			c.button.Visible = o ~= nil
			if o then
				local picked = view.myVote == i
				Theme.setPicture(c.icon, o.icon)
				c.name.Text = o.name
				c.text.Text = o.text
				c.scale.Text = picked and "Выбрано" or o.scaleName
				c.scale.TextColor3 = picked and Color3.new(1, 1, 1) or COLORS[o.scale]
				c.points.Text = string.format("%d → %d", o.from, o.to)
				c.points.TextColor3 = GOOD
				c.facts.Text = o.facts
				c.facts.TextColor3 = o.alarm and GOLD or SOFT
				c.button.BackgroundColor3 = picked and CARD_PICKED or CARD
				c.button.AutoButtonColor = not view.preview
			end
		end
	end

	function M.setClock(text)
		if clock.Text ~= text then
			clock.Text = text
		end
	end

	return M
end

return ArmyChoice
