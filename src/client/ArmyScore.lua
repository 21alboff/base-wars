-- ModuleScript "ArmyScore" -> StarterPlayerScripts.Client
-- Очки трёх шкал армии, своей и вражеской, видны весь бой (просьба ilias, 27.12.2026). Иконки те же, что у шкал в окне
-- прокачки (ArmyAdvice.SCALES). Компьютер и планшет: плашки по бокам от кружка хода, слева «Мы», справа «Враг», под числами
-- подписи. Телефон: одна строка под мини-картой, у каждой иконки «наши : врага».
-- Нажатий не ловит. Создаёт и ставит на место DraftUI, числа считает ArmyAdvice.scales.

local ArmyScore = {}

local PLATE = Color3.fromRGB(25, 25, 35)
local LINES = { Color3.fromRGB(74, 144, 226), Color3.fromRGB(224, 80, 60) } -- мы и враг, как на шкалах окна прокачки
local WORDS = { Color3.fromRGB(150, 200, 255), Color3.fromRGB(255, 150, 135) } -- светлее: текст на тёмной плашке
local SOFT = Color3.fromRGB(200, 198, 190)
local W, H, CELL, WHO = 264, 44, 72, 42

local function plate(gui, name)
	local f = Instance.new("Frame")
	f.Name = name
	f:SetAttribute("ThemeRole", "deco")
	f.BackgroundColor3, f.BackgroundTransparency, f.BorderSizePixel = PLATE, 0.2, 0
	f.Active, f.Visible, f.ZIndex = false, false, 2
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 8)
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
	for k, who in ipairs({ "Мы", "Враг" }) do
		local f = plate(gui, k == 1 and "ScoreMine" or "ScoreEnemy")
		f.AnchorPoint, f.Size = Vector2.new(k == 1 and 1 or 0, 0), UDim2.fromOffset(W, H)
		local stroke = Instance.new("UIStroke")
		stroke:SetAttribute("ThemeRole", "deco")
		stroke.Color, stroke.Thickness = LINES[k], 1.5
		stroke.Parent = f
		label(f, "Who", 13, WORDS[k], 6, 0, WHO, H).Text = who
		wide[k] = {}
		for i, s in ipairs(scales) do
			local x = 4 + WHO + (i - 1) * CELL
			Theme.picture(f, "Icon" .. i, s.icon, 24, UDim2.fromOffset(x + 11, 3), { ZIndex = 3 })
			wide[k][i] = label(f, "Points" .. i, 20, Color3.new(1, 1, 1), x + 39, 3, 26, 24)
			label(f, "Name" .. i, 11, SOFT, x, 27, CELL, 14, Enum.TextXAlignment.Center).Text = s.short
		end
		sides[k] = f
	end

	local row = plate(gui, "ScoreRow")
	local narrow = {}
	for i, s in ipairs(scales) do
		narrow[i] = {
			icon = Theme.picture(row, "Icon" .. i, s.icon, 18, nil, { ZIndex = 3 }),
			label(row, "Mine" .. i, 14, WORDS[1], 0, 0, 10, 20, Enum.TextXAlignment.Center),
			label(row, "Enemy" .. i, 14, WORDS[2], 0, 0, 10, 20, Enum.TextXAlignment.Center),
			colon = label(row, "Colon" .. i, 13, SOFT, 0, 0, 5, 20, Enum.TextXAlignment.Center),
		}
		narrow[i].colon.Text = ":"
	end

	function M.set(list)
		for i, s in ipairs(list) do
			for k, n in ipairs({ s.mine, s.theirs }) do
				wide[k][i].Text = tostring(n)
				narrow[i][k].Text = tostring(n)
			end
		end
	end

	-- mode: "wide" — плашки у кружка (place: кружок { d, y }), "row" — строка телефона (place: UiFit.phoneTop().scores), nil — спрятать
	function M.layout(mode, place)
		sides[1].Visible, sides[2].Visible, row.Visible = mode == "wide", mode == "wide", mode == "row"
		if mode == "wide" then
			local y = place.y + (place.d - H) / 2
			sides[1].Position = UDim2.new(0.5, -place.d / 2 - 10, 0, y)
			sides[2].Position = UDim2.new(0.5, place.d / 2 + 10, 0, y)
		elseif mode == "row" then
			row.Position, row.Size = UDim2.fromOffset(place.x, place.y), UDim2.fromOffset(place.w, place.h)
			local cell, y = place.w / #narrow, (place.h - 20) / 2
			for i, c in ipairs(narrow) do
				local x = math.floor((i - 1) * cell)
				c.icon.Position = UDim2.fromOffset(x + 2, (place.h - 18) / 2)
				c[1].Position = UDim2.fromOffset(x + 20, y)
				c.colon.Position = UDim2.fromOffset(x + 30, y)
				c[2].Position = UDim2.fromOffset(x + 35, y)
			end
		end
	end

	return M
end

return ArmyScore
