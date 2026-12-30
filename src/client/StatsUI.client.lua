-- LocalScript "StatsUI" -> StarterPlayerScripts.Client
-- Окно «Статистика» (З3): матчи и победы по режимам и по сложности бота, любимые раса и класс,
-- сколько всего золота сдано в казну, лагерей зачищено, башен снесено, и лучшее за один матч.
-- Всё считает сервер (Shared.PlayerStats), окно только читает профиль (ProfileClient).
-- Открыть из другого скрипта: PlayerGui.Stats.Open:Fire() — кнопки в лобби (DraftUI), на своей базе (HomeBaseUI)
-- и на карточке итога матча (MatchRewardUI). Окно помещается на телефон 640×360.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local PlayerStats = require(Shared:WaitForChild("PlayerStats"))
local Races = require(Shared:WaitForChild("Races"))
local Config = require(Shared:WaitForChild("Config"))
local UiFit = require(script.Parent:WaitForChild("UiFit"))
local OneWindow = require(script.Parent:WaitForChild("OneWindow"))
local Theme = require(script.Parent:WaitForChild("Theme")) -- рисованные иконки (Theme.Icons)
local ProfileClient = require(script.Parent:WaitForChild("ProfileClient"))
local LiteMode = require(script.Parent:WaitForChild("LiteMode"))

local player = Players.LocalPlayer

local function make(className, props, parent)
	local inst = Instance.new(className)
	for k, v in pairs(props) do
		inst[k] = v
	end
	inst.Parent = parent
	return inst
end

local GOLD = Color3.fromRGB(255, 214, 110)
local MUTED = Color3.fromRGB(176, 182, 198)
local PANEL = Color3.fromRGB(32, 38, 52)
local PAD, GAP, ROW = 15, 10, 20
local LEFT_W, RIGHT_W = 290, 270
local W = PAD * 2 + LEFT_W + GAP + RIGHT_W -- 600
local TOP = 62 -- под заголовком и строкой «всего»

local gui = make("ScreenGui", { Name = "Stats", ResetOnSpawn = false, DisplayOrder = 8, Enabled = false }, player:WaitForChild("PlayerGui"))
OneWindow.add(gui, "Enabled")
local openEvent = make("BindableEvent", { Name = "Open" }, gui)

local window = make("Frame", {
	Name = "Window",
	Size = UDim2.fromOffset(W, 280),
	BackgroundColor3 = Color3.fromRGB(22, 26, 36),
	BackgroundTransparency = 0.03,
	BorderSizePixel = 0,
}, gui)
make("UICorner", { CornerRadius = UDim.new(0, 10) }, window)
make("UIStroke", { Color = GOLD, Thickness = 2, Transparency = 0.3 }, window)
UiFit.fit(window, { margin = 8 })

local function text(parent, props)
	local t = make("TextLabel", {
		BackgroundTransparency = 1,
		TextColor3 = Color3.new(1, 1, 1),
		Font = Enum.Font.GothamBold,
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextWrapped = true,
		Text = "",
	}, parent)
	for k, v in pairs(props) do
		t[k] = v
	end
	return t
end

text(window, { Name = "Title", Text = "Статистика", Size = UDim2.fromOffset(300, 28), Position = UDim2.fromOffset(PAD + 52, 8), TextSize = 20, TextColor3 = GOLD })
Theme.picture(window, "TitleIcon", "stats", 46, UDim2.fromOffset(PAD - 2, 9))
local subtitle = text(window, { Name = "Total", Size = UDim2.fromOffset(W - 2 * PAD - 102 - 140, 18), Position = UDim2.fromOffset(PAD + 52, 38), TextScaled = true,
	Font = Enum.Font.GothamMedium, TextSize = 13, TextColor3 = MUTED })
local closeButton = make("TextButton", {
	Name = "Close",
	Size = UDim2.fromOffset(40, 32),
	Position = UDim2.fromOffset(W - PAD - 40, 10),
	BackgroundColor3 = Color3.fromRGB(110, 60, 60),
	TextColor3 = Color3.new(1, 1, 1),
	Font = Enum.Font.GothamBold,
	TextSize = 16,
	Text = "X",
}, window)
make("UICorner", { CornerRadius = UDim.new(0, 8) }, closeButton)
UiFit.keepCorner(closeButton, window, 44) -- закрытие под палец при любом масштабе окна

-- «Графика»: на телефоне это единственное место для неё в лобби и в своём замке
local graphicsButton = make("TextButton", {
	Name = "Graphics",
	Size = UDim2.fromOffset(134, 46),
	Position = UDim2.fromOffset(W - PAD - 52 - 134, 8),
	TextColor3 = Color3.new(1, 1, 1),
	Font = Enum.Font.GothamBold,
	TextSize = 13,
	TextWrapped = true,
}, window)
make("UICorner", { CornerRadius = UDim.new(0, 8) }, graphicsButton)
LiteMode.bind(graphicsButton, "\n")

local function panel(name, x, w)
	local p = make("Frame", { Name = name, Position = UDim2.fromOffset(x, TOP), Size = UDim2.fromOffset(w, 100),
		BackgroundColor3 = PANEL, BorderSizePixel = 0 }, window)
	make("UICorner", { CornerRadius = UDim.new(0, 8) }, p)
	return p
end

------------------------------------------------------------------
-- Слева: таблица «режим — матчи — победы — поражения — % побед»
------------------------------------------------------------------
local left = panel("Modes", PAD, LEFT_W)
local COLS = { { x = 8, w = 116 }, { x = 124, w = 38 }, { x = 162, w = 38 }, { x = 200, w = 38 }, { x = 238, w = 46 } }
local function tableRow(y, cells, color, font)
	local labels = {}
	for i, c in ipairs(COLS) do
		labels[i] = text(left, {
			Size = UDim2.fromOffset(c.w, ROW), Position = UDim2.fromOffset(c.x, y),
			TextSize = i == 1 and 13 or 13, Font = font or Enum.Font.GothamMedium,
			TextColor3 = (i == 1 and color) or Color3.new(1, 1, 1),
			TextXAlignment = i == 1 and Enum.TextXAlignment.Left or Enum.TextXAlignment.Center,
			Text = cells[i] or "",
		})
	end
	return labels
end
-- шапка таблицы: короткие слова, чтобы влезло в столбцы
local head = tableRow(4, { "Режим", "Игр", "Поб.", "Пор.", "%" }, MUTED, Enum.Font.GothamBold)
for i = 2, #head do
	head[i].TextColor3 = MUTED
end
local MODE_ROWS, BOT_ROWS = 5, 3
local modeRows, botRows = {}, {}
local y = 4 + ROW
for i = 1, MODE_ROWS do
	modeRows[i] = tableRow(y + (i - 1) * ROW, {}, Color3.new(1, 1, 1))
end
local botDivider = make("Frame", { Size = UDim2.fromOffset(LEFT_W - 16, 1), BackgroundColor3 = MUTED, BackgroundTransparency = 0.6,
	BorderSizePixel = 0 }, left)
for i = 1, BOT_ROWS do
	botRows[i] = tableRow(0, {}, Color3.new(1, 1, 1))
end
local leftRow = tableRow(0, { "Не доиграно" }, MUTED) -- сколько раз вышел до конца матча

local function fillRow(labels, line, y0)
	local cells = {
		line.name,
		tostring(line.matches),
		tostring(line.wins),
		tostring(line.losses),
		line.matches > 0 and (tostring(math.floor(line.wins / line.matches * 100 + 0.5)) .. "%") or "—",
	}
	for i, l in ipairs(labels) do
		l.Text = cells[i]
		l.Position = UDim2.fromOffset(COLS[i].x, y0)
		l.Visible = true
		-- несыгранный режим бледнее: видно, что его ещё можно попробовать
		l.TextTransparency = line.matches > 0 and 0 or 0.45
	end
end
local function hideRow(labels)
	for _, l in ipairs(labels) do
		l.Visible = false
	end
end

------------------------------------------------------------------
-- Справа: любимые раса и класс; таблица «всего за все матчи — рекорд одного матча»
------------------------------------------------------------------
local right = panel("Totals", PAD + LEFT_W + GAP, RIGHT_W)
local VAL_W = 62
local function header(y0, caption)
	return text(right, { Size = UDim2.fromOffset(RIGHT_W - 16, ROW), Position = UDim2.fromOffset(8, y0), TextSize = 13, TextColor3 = GOLD,
		Text = caption })
end
local function cell(x, y0, w, props)
	local t = text(right, { Size = UDim2.fromOffset(w, ROW), Position = UDim2.fromOffset(x, y0), TextSize = 13 })
	for k, v in pairs(props or {}) do
		t[k] = v
	end
	return t
end
local ry = 4
header(ry, "Любимые")
ry += ROW
-- название целиком справа: бывает длинным («Орден Нефритового Лотоса»)
cell(8, ry, 50, { Text = "Раса", Font = Enum.Font.GothamMedium, TextColor3 = MUTED })
local favRace = cell(58, ry, RIGHT_W - 66, { Name = "FavRace", TextXAlignment = Enum.TextXAlignment.Right })
cell(8, ry + ROW, 50, { Text = "Класс", Font = Enum.Font.GothamMedium, TextColor3 = MUTED })
local favClass = cell(58, ry + ROW, RIGHT_W - 66, { Name = "FavClass", TextXAlignment = Enum.TextXAlignment.Right })
ry += 2 * ROW + 4
local CAP_W = RIGHT_W - 16 - 2 * VAL_W
local TOTAL_X, BEST_X = 8 + CAP_W, 8 + CAP_W + VAL_W
cell(TOTAL_X, ry, VAL_W, { Text = "Всего", TextColor3 = GOLD, TextXAlignment = Enum.TextXAlignment.Right })
cell(BEST_X, ry, VAL_W, { Text = "Рекорд", TextColor3 = GOLD, TextXAlignment = Enum.TextXAlignment.Right })
ry += ROW
local function totalRow(caption)
	local row = {
		caption = cell(8, ry, CAP_W, { Text = caption, Font = Enum.Font.GothamMedium, TextColor3 = MUTED }),
		total = cell(TOTAL_X, ry, VAL_W, { TextXAlignment = Enum.TextXAlignment.Right }),
		best = cell(BEST_X, ry, VAL_W, { TextXAlignment = Enum.TextXAlignment.Right }),
	}
	ry += ROW
	return row
end
local goldRow = totalRow("Золото в казну")
local campsRow = totalRow("Лагеря")
local towersRow = totalRow("Башни")
local armyRow = totalRow("Лучшая армия")
local winRow = totalRow("Быстрая победа")
ry += 4

local function refresh()
	local profile = ProfileClient.profile
	if not profile or type(profile.stats) ~= "table" then
		subtitle.Text = "Профиль ещё загружается..."
		left.Visible, right.Visible = false, false
		window.Size = UDim2.fromOffset(W, TOP + 12)
		return
	end
	left.Visible, right.Visible = true, true
	local v = PlayerStats.view(profile)
	local parts = { string.format("Матчей %d", v.matches), string.format("побед %d", v.wins) }
	if v.winRate then
		parts[2] = string.format("побед %d (%d%%)", v.wins, v.winRate)
	end
	table.insert(parts, string.format("поражений %d", v.losses))
	if v.draws > 0 then
		table.insert(parts, string.format("ничьих %d", v.draws))
	end
	subtitle.Text = table.concat(parts, " · ")
	if v.matches == 0 then
		subtitle.Text = "Матчей пока нет. Сыграйте первый, учебный тоже считается."
	end

	-- таблица режимов и сложностей бота
	local yy = 4 + ROW
	for i = 1, MODE_ROWS do
		local line = v.modes[i]
		if line then
			fillRow(modeRows[i], line, yy)
			yy += ROW
		else
			hideRow(modeRows[i])
		end
	end
	yy += 4
	botDivider.Position = UDim2.fromOffset(8, yy)
	yy += 5
	for i = 1, BOT_ROWS do
		local line = v.bots[i]
		if line then
			fillRow(botRows[i], line, yy)
			yy += ROW
		else
			hideRow(botRows[i])
		end
	end
	if v.left > 0 then
		for i, l in ipairs(leftRow) do
			l.Position = UDim2.fromOffset(COLS[i].x, yy)
			l.Visible = true
		end
		leftRow[2].Text = tostring(v.left)
		yy += ROW
	else
		hideRow(leftRow)
	end
	local leftH = yy + 4

	local race = v.favoriteRace and Races.List[v.favoriteRace]
	favRace.Text = race and race.name or "пока нет"
	local cls = v.favoriteClass and Config.HeroClasses[v.favoriteClass]
	favClass.Text = (type(cls) == "table" and cls.name) or "пока нет"
	local function best(n, fmt)
		return n > 0 and fmt(n) or "—"
	end
	goldRow.total.Text, goldRow.best.Text = PlayerStats.number(v.gold), best(v.best.gold, PlayerStats.number)
	campsRow.total.Text, campsRow.best.Text = PlayerStats.number(v.camps), best(v.best.camps, tostring)
	towersRow.total.Text, towersRow.best.Text = PlayerStats.number(v.towers), ""
	armyRow.total.Text = ""
	armyRow.best.Text = best(v.best.armyLevel, function(n)
		return "ур. " .. n
	end)
	winRow.total.Text = ""
	winRow.best.Text = best(v.best.fastestWin, PlayerStats.clock)
	local rightH = ry

	local h = math.max(leftH, rightH)
	left.Size = UDim2.fromOffset(LEFT_W, h)
	right.Size = UDim2.fromOffset(RIGHT_W, h)
	window.Size = UDim2.fromOffset(W, TOP + h + 10)
end

local function open()
	refresh()
	gui.Enabled = true
end
local function close()
	gui.Enabled = false
end
openEvent.Event:Connect(open)
-- встал в круг боя или группа ждёт «Готов» (метка LobbyPanel из DraftUI): окно не должно закрывать выбор замка
player:GetAttributeChangedSignal("LobbyPanel"):Connect(function()
	if player:GetAttribute("LobbyPanel") ~= nil then
		close()
	end
end)
closeButton.Activated:Connect(close)
ProfileClient.onChanged(function()
	if gui.Enabled then
		refresh()
	end
end)
UserInputService.InputBegan:Connect(function(input, processed)
	if not processed and gui.Enabled and input.KeyCode == Enum.KeyCode.Escape then
		close()
	end
end)
-- в бою окно не нужно: начался матч — закрываем
player:GetAttributeChangedSignal("MatchSide"):Connect(function()
	if player:GetAttribute("MatchSide") ~= nil then
		close()
	end
end)
