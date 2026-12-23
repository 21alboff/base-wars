-- ModuleScript "ArmyChoice" -> StarterPlayerScripts.Client
-- Окно прокачки армии: на каждом уровне три решения — атака, ровно, оборона. Сверху вниз:
--   1) как идёт бой — доли силы на трёх линиях, как на большой карте (на телефоне только главная проблема);
--   2) где главная проблема — одна строка;
--   3) три карточки: название, суть, наша сила против врага «сейчас → станет» и надолго ли. Лучшее решение не
--      подсказываем: выбирает игрок. На выбор 15 секунд, поэтому подробности (урон, здоровье, удар по башням,
--      свои башни) показываем только в просмотре уровня заранее, где времени сколько угодно.
-- Два вида: выбор (казна набрала на уровень, идёт отсчёт) и просмотр следующего уровня заранее —
-- нажатие на панель армии или клавиша T. Считает всё Shared.ArmyAdvice, здесь только рисование.
-- Создаёт и ставит на место DraftUI.

local ArmyChoice = {}

local GOOD = Color3.fromRGB(120, 220, 130)
local BAD = Color3.fromRGB(255, 130, 115)
local EVEN = Color3.fromRGB(215, 210, 195)
local GOLD = Color3.fromRGB(246, 205, 100)
local SOFT = Color3.fromRGB(200, 198, 190)
local CARD = Color3.fromRGB(52, 54, 74)
local CARD_PICKED = Color3.fromRGB(38, 112, 54)
local STYLES = {
	attack = { text = "Атака", color = Color3.fromRGB(255, 130, 115) },
	balance = { text = "Ровно", color = Color3.fromRGB(246, 205, 100) },
	defence = { text = "Оборона", color = Color3.fromRGB(130, 185, 255) },
}
local ROWS = { { "near", "Урон вблизи" }, { "far", "Урон издали" }, { "hp", "Здоровье" }, { "siege", "По башням" }, { "towers", "Наши башни" } }
local LANES = { "Верх", "Центр", "Низ" }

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

	-- линии: название, кто сильнее, полоса «мы против них», башни
	local lanes = {}
	for i = 1, 3 do
		local box = make("Frame", { Name = "Lane" .. i, BackgroundColor3 = Color3.fromRGB(38, 40, 56), BorderSizePixel = 0, ZIndex = 11 }, panel)
		make("UICorner", { CornerRadius = UDim.new(0, 8) }, box)
		local bar = make("Frame", { Name = "Bar", BackgroundColor3 = Color3.fromRGB(224, 80, 60), BorderSizePixel = 0, ZIndex = 12 }, box)
		bar:SetAttribute("ThemeRole", "deco")
		local mine = make("Frame", { Name = "Mine", BackgroundColor3 = Color3.fromRGB(74, 144, 226), BorderSizePixel = 0,
			Size = UDim2.fromScale(0.5, 1), ZIndex = 13 }, bar)
		mine:SetAttribute("ThemeRole", "deco")
		lanes[i] = {
			box = box, bar = bar, mine = mine,
			name = label(box, 13, { Name = "LaneName", Text = LANES[i] }),
			who = label(box, 13, { Name = "Who", TextXAlignment = Enum.TextXAlignment.Right }),
		}
	end
	local problem = label(panel, 14, { Name = "Problem", TextColor3 = GOLD, TextXAlignment = Enum.TextXAlignment.Center })

	local cards = {}
	for i = 1, 3 do
		local b = make("TextButton", {
			Name = "Option" .. i, Text = "", BackgroundColor3 = CARD, AutoButtonColor = true, BorderSizePixel = 0, ZIndex = 11,
		}, panel)
		make("UICorner", { CornerRadius = UDim.new(0, 10) }, b)
		b.MouseButton1Click:Connect(function()
			deps.onPick(i)
		end)
		local c = {
			button = b,
			icon = Theme.picture(b, "UnitIcon", nil, 42, nil, { ZIndex = 13 }),
			style = label(b, 12, { Name = "Style" }),
			name = label(b, 15, { Name = "UnitName", TextYAlignment = Enum.TextYAlignment.Top }),
			text = label(b, 13, { Name = "Role", Font = Enum.Font.GothamMedium, TextYAlignment = Enum.TextYAlignment.Top }),
			caption = label(b, 12, { Name = "PowerCaption", Text = "Сила против врага", TextColor3 = SOFT, Font = Enum.Font.GothamMedium }),
			power = label(b, 25, { Name = "Power" }),
			term = label(b, 12, { Name = "Term", TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = GOLD }),
			rows = {},
		}
		for k, r in ipairs(ROWS) do
			c.rows[k] = {
				name = label(b, 12, { Name = "Row" .. k, Text = r[2], TextColor3 = SOFT, Font = Enum.Font.GothamMedium }),
				value = label(b, 12, { Name = "Value" .. k, TextXAlignment = Enum.TextXAlignment.Right }),
			}
		end
		c.term.TextSize = 13
		cards[i] = c
	end
	local foot = label(panel, 12, { Name = "Foot", TextColor3 = SOFT, Font = Enum.Font.GothamMedium, TextXAlignment = Enum.TextXAlignment.Center })

	-- compact — телефон: доли по линиям и подвал убраны (срок виден в шапке, линии — на карте)
	function M.layout(compact)
		local W, pad, gap = 600, 8, 8
		local laneY, laneH = 50, 34
		local problemY = compact and 31 or laneY + laneH + 4
		local cardY, cardH = problemY + 21, close.Visible and 246 or 178
		local H = cardY + cardH + (compact and 6 or 28)
		panel.Size = UDim2.fromOffset(W, H)
		place(title, pad + 2, 4, W - 210, 26)
		place(clock, W - 184 - (close.Visible and 52 or 0), 4, 172, 26)
		place(close, W - 54, 0, 54, 48)
		local cw = (W - 2 * pad - 2 * gap) / 3
		for i, l in ipairs(lanes) do
			l.box.Visible = not compact
			place(l.box, pad + (i - 1) * (cw + gap), laneY, cw, laneH)
			place(l.name, 8, 3, 60, 18)
			place(l.who, 68, 3, cw - 76, 18)
			place(l.bar, 8, 24, cw - 16, 5)
		end
		place(problem, pad, problemY, close.Visible and compact and W - 2 * pad - 54 or W - 2 * pad, 20)
		for i, c in ipairs(cards) do
			place(c.button, pad + (i - 1) * (cw + gap), cardY, cw, cardH)
			c.icon.Position = UDim2.fromOffset(8, 8)
			place(c.style, 56, 5, cw - 64, 14)
			place(c.name, 56, 20, cw - 62, 36)
			place(c.text, 10, 60, cw - 16, 34)
			place(c.caption, 10, 101, cw - 20, 16)
			place(c.power, 10, 116, cw - 16, 30)
			for k, r in ipairs(c.rows) do
				r.name.Visible, r.value.Visible = close.Visible, close.Visible -- подробности только в просмотре
				place(r.name, 10, 132 + k * 15, 106, 15)
				place(r.value, 100, 132 + k * 15, cw - 110, 15)
			end
			place(c.term, 6, cardH - 23, cw - 12, 18)
		end
		foot.Visible = not compact
		place(foot, pad, H - 24, W - 2 * pad, 18)
	end

	-- view: { preview, side, level, ask, options (ArmyAdvice.options), lanes, problem, myVote, foot }
	function M.show(view)
		title.Text = view.preview and string.format("Впереди %d уровень армии", view.level)
			or string.format("%d уровень. %s", view.level, view.ask or "")
		close.Visible = view.preview == true
		foot.Text = view.foot or ""
		for n, l in ipairs(lanes) do
			local s = view.lanes[view.side == 2 and 4 - n or n] -- верх, центр, низ на карте игрока (как Config.lanePlace)
			local none = s.percent == nil
			l.who.Text = none and "пусто" or string.format("%d%% | %d%%", s.percent, 100 - s.percent)
			l.who.TextColor3 = none and SOFT or s.leader > 0 and GOOD or s.leader < 0 and BAD or EVEN
			l.mine.Size = UDim2.fromScale(s.share, 1)
		end
		problem.Text = view.problem.text
		problem.TextColor3 = (view.problem.kind == "hold" or view.problem.kind == "open") and BAD or GOLD
		for i, c in ipairs(cards) do
			local o = view.options[i]
			c.button.Visible = o ~= nil
			if o then
				Theme.setPicture(c.icon, o.icon)
				local style = STYLES[o.style]
				local picked = view.myVote == i
				c.style.Text = picked and "Выбрано" or style.text
				c.style.TextColor3 = picked and Color3.new(1, 1, 1) or style.color
				c.name.Text = o.name
				c.text.Text = o.text
				c.power.Text = string.format("%d%% → %d%%", o.power[1], o.power[2])
				c.power.TextColor3 = o.power[2] > o.power[1] and GOOD or o.power[2] < o.power[1] and BAD or EVEN
				for k, r in ipairs(ROWS) do
					local v, key = c.rows[k].value, r[1]
					local d
					if key == "towers" then
						d = o.towers[2] - o.towers[1]
						v.Text = d == 0 and o.towers[1] .. "%" or string.format("%d%% → %d%%", o.towers[1], o.towers[2])
					else
						d = o[key]
						v.Text = (d >= 0 and "+" or "−") .. math.abs(d) .. "%"
					end
					v.TextColor3 = d > 0 and GOOD or d < 0 and BAD or SOFT
				end
				c.term.Text = o.term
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
