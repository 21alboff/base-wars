-- ModuleScript "ArmyScore" -> StarterPlayerScripts.Client
-- Очки трёх шкал армии, своей и вражеской, видны весь бой (просьба ilias, 27.12.2026). Иконки те же, что у шкал в окне
-- прокачки (ArmyAdvice.SCALES). Компьютер и планшет: по бокам от кружка хода, слева наши, справа врага.
-- Телефон: три значка под мини-картой, под каждым наши очки, черта и очки врага (просьба ilias).
-- Кто впереди, того число цветное: синее у нас, красное у врага, и чем больше отрыв, тем ярче. Поровну — оба белые.
-- Касание или наведение — описание шкалы (HintTip). Создаёт и ставит на место DraftUI, числа считает ArmyAdvice.scales.

local ArmyScore = {}

local DARK = Color3.fromRGB(11, 15, 18)
local LEAD = { Color3.fromRGB(60, 165, 255), Color3.fromRGB(255, 72, 60) } -- мы и враг: цвет при большом отрыве
local EVEN = Color3.fromRGB(236, 238, 240)
local BEHIND = Color3.fromRGB(176, 180, 186)
local FULL = 5 -- отрыв, при котором цвет самый яркий
local W, H, CELL = 204, 40, 64

-- Цвет числа стороны k (1 — мы, 2 — враг) при таком счёте
function ArmyScore.color(k, mine, theirs)
	local gap = (k == 1 and 1 or -1) * (mine - theirs)
	if gap == 0 then
		return EVEN
	elseif gap < 0 then
		return BEHIND
	end
	return EVEN:Lerp(LEAD[k], 0.4 + 0.6 * math.min(1, (gap - 1) / (FULL - 1)))
end

local function plate(gui, name)
	local f = Instance.new("Frame")
	f.Name = name
	f:SetAttribute("ThemeRole", "deco")
	f.BackgroundColor3, f.BackgroundTransparency, f.BorderSizePixel = DARK, 0.5, 0
	f.Active, f.Visible, f.ZIndex = false, false, 2
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0.5, 0)
	c.Parent = f
	f.Parent = gui
	return f
end

local function label(parent, name, size, color, x, y, w, h, align)
	local t = Instance.new("TextLabel")
	t.Name = name
	t.BackgroundTransparency = 1
	t.Font, t.TextSize, t.TextColor3 = Enum.Font.GothamBold, size, color
	t.TextXAlignment, t.TextYAlignment, t.TextWrapped = align or Enum.TextXAlignment.Left, Enum.TextYAlignment.Center, false
	t.Position, t.Size = UDim2.fromOffset(x, y), UDim2.fromOffset(w, h)
	t.ZIndex, t.Text = 3, ""
	t.Parent = parent
	return t
end

-- scales — ArmyAdvice.scales: { key, icon, short, mine, theirs } по порядку
function ArmyScore.new(gui, Theme, scales)
	local M = {}
	local sides, wide = {}, {}
	for k = 1, 2 do
		local f = plate(gui, k == 1 and "ScoreMine" or "ScoreEnemy")
		f.AnchorPoint, f.Size = Vector2.new(k == 1 and 1 or 0, 0), UDim2.fromOffset(W, H)
		wide[k] = {}
		for i, s in ipairs(scales) do
			local x = 10 + (i - 1) * CELL
			Theme.picture(f, "Icon" .. i, s.icon, 26, UDim2.fromOffset(x, (H - 26) / 2), { ZIndex = 3 })
			wide[k][i] = label(f, "Points" .. i, 20, EVEN, x + 31, 0, 28, H)
		end
		sides[k] = f
	end

	local row = plate(gui, "ScoreRow")
	row.BackgroundTransparency = 1
	local narrow = {}
	for i, s in ipairs(scales) do
		local disc = plate(row, "Disc" .. i)
		disc.Visible, disc.Size = true, UDim2.fromOffset(26, 26)
		local line = plate(row, "Line" .. i)
		line.Visible, line.BackgroundColor3, line.BackgroundTransparency, line.ZIndex = true, EVEN, 0.3, 3
		narrow[i] = {
			disc = disc, line = line,
			icon = Theme.picture(row, "Icon" .. i, s.icon, 20, nil, { ZIndex = 3 }),
			label(row, "Mine" .. i, 14, EVEN, 0, 0, 30, 17, Enum.TextXAlignment.Center),
			label(row, "Enemy" .. i, 14, EVEN, 0, 0, 30, 17, Enum.TextXAlignment.Center),
		}
		for k = 1, 2 do -- плашки под числами нет: тёмная обводка букв держит их на траве и небе
			narrow[i][k].TextStrokeColor3, narrow[i][k].TextStrokeTransparency = DARK, 0.35
		end
	end

	function M.set(list)
		for i, s in ipairs(list) do
			for k, n in ipairs({ s.mine, s.theirs }) do
				local color = ArmyScore.color(k, s.mine, s.theirs)
				wide[k][i].Text, wide[k][i].TextColor3 = tostring(n), color
				narrow[i][k].Text, narrow[i][k].TextColor3 = tostring(n), color
			end
		end
	end

	-- Описания (HintTip): about(i) -> заголовок и текст шкалы i. Полем служит ячейка целиком: значок и числа.
	-- Ячейка не кнопка: палец сквозь неё достаётся джойстику
	local cells = {}
	local function cell(parent, name)
		local c = plate(parent, name)
		c.BackgroundTransparency, c.Visible = 1, true
		return c
	end
	for i = 1, #scales do
		for k = 1, 2 do
			local c = cell(sides[k], "Cell" .. i)
			c.Position, c.Size = UDim2.fromOffset(10 + (i - 1) * CELL, 0), UDim2.fromOffset(CELL, H)
			table.insert(cells, { c, i })
		end
		narrow[i].cell = cell(row, "Cell" .. i)
		table.insert(cells, { narrow[i].cell, i })
	end
	function M.hints(HintTip, about)
		for _, c in ipairs(cells) do
			HintTip.attach(c[1], function()
				return about(c[2])
			end, { beside = function() -- на телефоне сбоку от всех трёх шкал, на планшете под плашкой: соседние числа видны
				return c[1].Parent, c[1].Parent ~= row
			end })
		end
	end

	-- mode: "wide" — плашки у кружка (place: кружок { d, y }), "row" — значки телефона (place: UiFit.phoneTop().scores), nil — спрятать
	function M.layout(mode, place)
		sides[1].Visible, sides[2].Visible, row.Visible = mode == "wide", mode == "wide", mode == "row"
		if mode == "wide" then
			local y = place.y + (place.d - H) / 2
			sides[1].Position = UDim2.new(0.5, -place.d / 2 - 10, 0, y)
			sides[2].Position = UDim2.new(0.5, place.d / 2 + 10, 0, y)
		elseif mode == "row" then
			row.Position, row.Size = UDim2.fromOffset(place.x, place.y), UDim2.fromOffset(place.w, place.h)
			local step = place.w / #narrow
			for i, c in ipairs(narrow) do
				local mid = math.floor((i - 0.5) * step)
				c.cell.Position, c.cell.Size = UDim2.fromOffset(mid - 22, 0), UDim2.fromOffset(44, place.h)
				c.disc.Position = UDim2.fromOffset(mid - 13, 0)
				c.icon.Position = UDim2.fromOffset(mid - 10, 3)
				c[1].Position = UDim2.fromOffset(mid - 15, 26)
				c.line.Position, c.line.Size = UDim2.fromOffset(mid - 9, 42), UDim2.fromOffset(18, 1)
				c[2].Position = UDim2.fromOffset(mid - 15, 43)
			end
		end
	end

	return M
end

return ArmyScore
