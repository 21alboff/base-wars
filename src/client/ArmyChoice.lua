-- ModuleScript "ArmyChoice" -> StarterPlayerScripts.Client
-- Окно прокачки армии. Отвечает на три вопроса сверху вниз:
--   1) как идёт бой — три линии, кто сильнее и сколько осталось от башен;
--   2) где главная проблема — одна строка;
--   3) что даст каждый боец — зачем он, против кого хорош, как показал себя в пробных боях («Советуем»).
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
local QUIET = Color3.fromRGB(38, 40, 56)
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
			towers = label(box, 11, { Name = "Towers", TextColor3 = SOFT, Font = Enum.Font.GothamMedium }),
		}
	end
	local problem = label(panel, 14, { Name = "Problem", TextColor3 = GOLD, TextXAlignment = Enum.TextXAlignment.Center })

	local cards = {}
	for i = 1, 2 do
		local b = make("TextButton", {
			Name = "Option" .. i, Text = "", BackgroundColor3 = CARD, AutoButtonColor = true, BorderSizePixel = 0, ZIndex = 11,
		}, panel)
		make("UICorner", { CornerRadius = UDim.new(0, 10) }, b)
		b.MouseButton1Click:Connect(function()
			deps.onPick(i)
		end)
		cards[i] = {
			button = b,
			icon = Theme.picture(b, "UnitIcon", nil, 56, nil, { ZIndex = 13 }),
			name = label(b, 15, { Name = "UnitName", TextYAlignment = Enum.TextYAlignment.Bottom }),
			amount = label(b, 12, { Name = "Amount", TextColor3 = SOFT, Font = Enum.Font.GothamMedium }),
			badge = label(b, 12, { Name = "Badge", TextXAlignment = Enum.TextXAlignment.Center, BackgroundTransparency = 0,
				BackgroundColor3 = Color3.fromRGB(38, 112, 54) }),
			role = label(b, 12, { Name = "Role", Font = Enum.Font.GothamMedium, TextYAlignment = Enum.TextYAlignment.Top }),
			versus = label(b, 12, { Name = "Versus", TextColor3 = GOLD, Font = Enum.Font.GothamMedium }),
		}
		make("UICorner", { CornerRadius = UDim.new(0, 6) }, cards[i].badge)
	end
	local foot = label(panel, 12, { Name = "Foot", TextColor3 = SOFT, Font = Enum.Font.GothamMedium, TextXAlignment = Enum.TextXAlignment.Center })

	-- compact — телефон: тот же порядок, строки плотнее, подвал убран (срок виден в шапке)
	function M.layout(compact)
		local W, pad, gap = 600, 12, 8
		local laneY, laneH = compact and 40 or 42, compact and 36 or 44
		local problemY = laneY + laneH + (compact and 3 or 6)
		local cardY, cardH = problemY + 24, 146
		local H = cardY + cardH + (compact and 10 or 30)
		panel.Size = UDim2.fromOffset(W, H)
		place(title, pad, 8, W - 200, 26)
		place(clock, W - 184 - (close.Visible and 48 or 0), 8, 172, 26)
		place(close, W - 50, 0, 50, 44)
		local lw = (W - 2 * pad - 2 * gap) / 3
		for i, l in ipairs(lanes) do
			place(l.box, pad + (i - 1) * (lw + gap), laneY, lw, laneH)
			place(l.name, 8, 2, 50, 16)
			place(l.who, 58, 2, lw - 66, 16)
			place(l.bar, 8, compact and 19 or 20, lw - 16, 5)
			place(l.towers, 8, compact and 25 or 28, lw - 16, compact and 11 or 14)
			l.towers.TextSize = compact and 10 or 11
		end
		place(problem, pad, problemY, W - 2 * pad, 20)
		local cw = (W - 2 * pad - gap) / 2
		for i, c in ipairs(cards) do
			place(c.button, pad + (i - 1) * (cw + gap), cardY, cw, cardH)
			c.icon.Position = UDim2.fromOffset(8, 8)
			local left = c.icon.Visible and 72 or 10
			place(c.name, left, 6, cw - left - 8, 36)
			place(c.badge, 8, cardH - 27, cw - 16, 20)
			place(c.amount, left, 43, cw - left - 8, 16)
			place(c.role, 10, 64, cw - 20, 30)
			place(c.versus, 10, 95, cw - 20, 18)
		end
		foot.Visible = not compact
		place(foot, pad, H - 25, W - 2 * pad, 18)
	end

	-- view: { preview, level, options, trialCount, lanes, problem, myTowers, enemyTowers, myVote, foot }
	function M.show(view)
		title.Text = view.preview and string.format("Впереди %d уровень армии", view.level)
			or string.format("Армия %d уровня: кого добавить?", view.level)
		close.Visible = view.preview == true
		foot.Text = view.foot or ""
		for n, l in ipairs(lanes) do
			local i = view.side == 2 and 4 - n or n -- верх, центр, низ на карте игрока (как Config.lanePlace)
			local s = view.lanes[i]
			local none = s.mine + s.theirs <= 0
			l.who.Text = none and "пусто" or s.leader > 0 and "мы сильнее" or s.leader < 0 and "враг сильнее" or "поровну"
			l.who.TextColor3 = none and SOFT or s.leader > 0 and GOOD or s.leader < 0 and BAD or EVEN
			l.mine.Size = UDim2.fromScale(s.share, 1)
			local function pct(t)
				return (t or 1) <= 0 and "нет" or math.floor((t or 1) * 100 + 0.5) .. "%"
			end
			l.towers.Text = "Башни " .. pct(view.myTowers and view.myTowers[i]) .. ", у врага " .. pct(view.enemyTowers and view.enemyTowers[i])
		end
		problem.Text = view.problem.text
		problem.TextColor3 = (view.problem.kind == "hold" or view.problem.kind == "open") and BAD or GOLD
		for i, c in ipairs(cards) do
			local o = view.options[i]
			c.button.Visible = o ~= nil
			if o then
				Theme.setPicture(c.icon, o.veterans and "veterans" or Theme.UnitIcons[o.class])
				c.name.Text = o.name
				c.amount.Text = o.amount
				c.role.Text = o.role
				c.versus.Text = o.versus or ""
				local picked = view.myVote == i
				-- итог пробных боёв; у совета плашка зелёная
				c.badge.Visible = picked or o.wins ~= nil
				c.badge.BackgroundColor3 = (picked or o.best) and CARD_PICKED or QUIET
				c.badge.Text = picked and "Выбрано"
					or o.wins and string.format("%s в %d из %d проверок", o.best and "Советуем: лучше" or "Лучше", o.wins, view.trialCount) or ""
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
