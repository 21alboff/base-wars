-- LocalScript "ArenaGuide" -> StarterPlayerScripts.Client
-- Ведёт бойца по подземелью Арены. Новичку при первом входе короткая памятка и таблички над главными местами, всем
-- одна строка «что делать дальше» и светлая дорожка по полу к этой цели. Цель считает Shared.ArenaRules.goal, путь
-- вокруг колонн и по галерее — Shared.ArenaMap.path. Ещё включает хозяину места кнопку оружейной стойки.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Map = require(Shared:WaitForChild("ArenaMap"))
local ArenaRules = require(Shared:WaitForChild("ArenaRules"))
local Rules = require(Shared:WaitForChild("TrialRules"))
local LiteMode = require(script.Parent:WaitForChild("LiteMode"))
local UiFit = require(script.Parent:WaitForChild("UiFit"))

local player = Players.LocalPlayer
local StateEvent = ReplicatedStorage:WaitForChild("TrialRemotes"):WaitForChild("State")

local rgb = Color3.fromRGB
local DARK, GOLD, CREAM = rgb(30, 24, 20), rgb(255, 225, 150), rgb(255, 245, 225)
local GUIDED = 3 -- до этой арки дорожка и таблички горят всегда, дальше дорожка только PATH_TIME секунд после входа или новой цели
local PATH_TIME = 12
local NEAR = 9 -- ближе к цели дорожка не нужна

local state, goal = nil, nil
local pathUntil = 0
local introSeen = false

local function make(className, props, parent)
	local o = Instance.new(className)
	for k, v in pairs(props) do
		o[k] = v
	end
	o.Parent = parent
	return o
end

------------------------------------------------------------------
-- Экран: строка цели и памятка новичка
------------------------------------------------------------------
-- DisplayOrder 6: на телефоне памятка лежит поверх панели оружия (TrialUI 0) и кнопки «Графика» (LiteMode 5)
local gui = make("ScreenGui", { Name = "ArenaGuide", ResetOnSpawn = false, DisplayOrder = 6, IgnoreGuiInset = false,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Enabled = false }, player:WaitForChild("PlayerGui"))

local goalFrame = make("Frame", { Name = "Goal", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -12),
	Size = UDim2.new(0, 440, 0, 54), BackgroundColor3 = DARK, BackgroundTransparency = 0.2 }, gui)
make("UICorner", { CornerRadius = UDim.new(0, 10) }, goalFrame)
make("UIStroke", { Color = rgb(235, 190, 90), Thickness = 2, Transparency = 0.2 }, goalFrame)
local goalText = make("TextLabel", { Name = "Text", BackgroundTransparency = 1, Position = UDim2.new(0, 12, 0, 4), Size = UDim2.new(1, -24, 1, -8),
	Font = Enum.Font.GothamBold, TextSize = 16, TextWrapped = true, TextColor3 = CREAM, Text = "" }, goalFrame)

local INTRO_W, INTRO_H = 430, 218
local card = make("Frame", { Name = "Intro", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.45),
	Size = UDim2.new(0, INTRO_W, 0, INTRO_H), BackgroundColor3 = DARK, BackgroundTransparency = 0, Visible = false }, gui)
make("UICorner", { CornerRadius = UDim.new(0, 14) }, card)
make("UIStroke", { Color = rgb(235, 190, 90), Thickness = 2 }, card)
make("TextLabel", { Name = "Title", BackgroundTransparency = 1, Position = UDim2.new(0, 14, 0, 10), Size = UDim2.new(1, -28, 0, 24),
	Font = Enum.Font.GothamBlack, TextSize = 19, TextColor3 = GOLD, Text = "Арена гладиаторов" }, card)
for i, line in ipairs({
	"Станьте на платформу в арке I и победите волка",
	"Бейте свой манекен: оружие растёт и бьёт сильнее",
	"Победа открывает следующую арку. Всего их тринадцать",
}) do
	local y = 42 + (i - 1) * 38
	local dot = make("TextLabel", { Name = "Number" .. i, Position = UDim2.new(0, 14, 0, y + 3), Size = UDim2.new(0, 28, 0, 28), BackgroundColor3 = rgb(190, 120, 40),
		Font = Enum.Font.GothamBlack, TextSize = 16, TextColor3 = CREAM, Text = tostring(i) }, card)
	make("UICorner", { CornerRadius = UDim.new(1, 0) }, dot)
	make("TextLabel", { Name = "Line" .. i, BackgroundTransparency = 1, Position = UDim2.new(0, 52, 0, y), Size = UDim2.new(1, -66, 0, 34), Font = Enum.Font.GothamBold,
		TextSize = 15, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = CREAM, Text = line }, card)
end
local okButton = make("TextButton", { Name = "Ok", Position = UDim2.new(0, 14, 1, -56), Size = UDim2.new(1, -28, 0, 44), BackgroundColor3 = rgb(60, 120, 60),
	Font = Enum.Font.GothamBold, TextSize = 17, TextColor3 = CREAM, Text = "Понятно", AutoButtonColor = true }, card)
make("UICorner", { CornerRadius = UDim.new(0, 8) }, okButton)

local function shownNow()
	return state ~= nil and state.inside == true and not state.arena and not player:GetAttribute("BossIntro")
end

local function refresh()
	gui.Enabled = shownNow()
	-- на платформе говорит её собственное окно
	goalFrame.Visible = goal ~= nil and not card.Visible and not (state and (state.pad or state.missed))
end
okButton.Activated:Connect(function()
	card.Visible = false
	refresh()
end)
player:GetAttributeChangedSignal("BossIntro"):Connect(refresh)

UiFit.onResize(gui, function()
	local area = UiFit.area(gui)
	local small = area.Y < UiFit.COMPACT_HEIGHT or area.X < UiFit.COMPACT_WIDTH
	goalFrame.Size = UDim2.new(0, small and math.clamp(area.X * 0.46, 240, 440) or 440, 0, small and 62 or 54) -- по бокам джойстик и прыжок
	goalText.TextSize = small and 14 or 16
end)
UiFit.fit(card)

local function grouped(n) -- 12345 → «12 345»
	return (string.gsub(string.reverse(tostring(math.floor(n))), "(%d%d%d)", "%1 "):reverse():gsub("^ ", ""))
end
local MISSED_TIME = 5 -- столько же TrialUI объясняет, почему подъём отменён
local function goalLine()
	if goal.kind == "outdated" then
		return "Вышло обновление игры. Зайдите в игру заново, чтобы биться на Арене"
	end
	local name = Map.roman(goal.hall)
	if goal.kind == "dummy" then
		local text = string.format("Арка %s: лучше ур. %d, у вас %d. ", name, Rules.hallWeapon(goal.hall), state.weapon or 1)
		local left = state.weaponNeed and math.max(0, state.weaponNeed - (state.weaponXp or 0))
		if state.noSpot then
			return text .. "Манекены заняты, место дадут, когда кто-то выйдет"
		elseif left then
			return text .. "Бейте свой манекен: до нового уровня " .. grouped(left) .. " урона"
		end
		return text .. "Бейте свой манекен"
	elseif goal.hall == 1 then
		return "Первый бой в арке I: станьте на платформу и нажмите «Начать бой»"
	end
	return string.format("Дальше арка %s, %s. Станьте на платформу", name, Rules.Levels[goal.hall].name)
end

------------------------------------------------------------------
-- Подземелье: где что стоит
------------------------------------------------------------------
local function hub()
	local all = workspace:FindFirstChild("TrialCorridors")
	return all and all:FindFirstChild("Hypogeum")
end

local mySpot = nil
local function findSpot(h)
	if mySpot and mySpot.Parent and mySpot:GetAttribute("Owner") == player.UserId then
		return mySpot
	end
	mySpot = nil
	for _, m in ipairs(h:GetChildren()) do
		if m.Name == "Spot" and m:GetAttribute("Owner") == player.UserId then
			mySpot = m
		end
	end
	return mySpot
end

-- Кнопка стойки видна только хозяину и только вместе с окном выбора оружия (Shared.ArenaWeapons)
local function rackPrompts(h)
	local ready = ReplicatedStorage:FindFirstChild("ArenaWeapons", true) ~= nil
	local own = findSpot(h)
	for _, m in ipairs(h:GetChildren()) do
		local board = m.Name == "Spot" and m:FindFirstChild("RackBoard")
		local prompt = board and board:FindFirstChild("WeaponRack")
		if prompt then
			prompt.Enabled = ready and m == own
		end
	end
end

local function goalPoint(h, at) -- в осях подземелья
	if goal.kind == "outdated" then
		return nil
	elseif goal.kind == "pad" then
		return Map.pad(goal.hall).Position
	end
	local spot = findSpot(h)
	local dummy = spot and spot:FindFirstChild("Манекен бойца")
	local body = dummy and dummy.PrimaryPart
	return body and at:PointToObjectSpace(body.Position) or nil
end

------------------------------------------------------------------
-- Таблички над местами: видны сквозь стены
------------------------------------------------------------------
local fx = make("Folder", { Name = "ArenaGuide" }, workspace)
local function label(name, text, color)
	local spot = make("Part", { Name = name, Size = Vector3.one * 0.2, Transparency = 1, Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false }, fx)
	local board = make("BillboardGui", { Name = "Label", Size = UDim2.new(0, 176, 0, 30), AlwaysOnTop = true, LightInfluence = 0, MaxDistance = 260, Enabled = false, Adornee = spot }, spot)
	local text_ = make("TextLabel", { Name = "Text", Size = UDim2.fromScale(1, 1), BackgroundColor3 = DARK, BackgroundTransparency = 0.25, Font = Enum.Font.GothamBold,
		TextSize = 15, TextColor3 = color or CREAM, Text = text }, board)
	make("UICorner", { CornerRadius = UDim.new(0, 8) }, text_)
	return { part = spot, gui = board, text = text_ }
end
local places = {
	{ Vector3.new(Map.HALL.x - 2, 12, Map.PASSAGE.z), label("Way", "Арки II – " .. Map.roman(Map.CELLS)) },
	{ Map.SELLER.Position + Vector3.new(6, 15.5, 0), label("Shop", "Лавка огра") },
	{ Map.EXIT.Position + Vector3.new(-1, 12, 0), label("Lobby", "Выход с Арены") },
}
local target = label("Goal", "", GOLD)

------------------------------------------------------------------
-- Дорожка: уголки бегут по полу к цели
------------------------------------------------------------------
local STEP, SPEED, FAR = 5, 7, 75
local chevrons, off = {}, CFrame.new(0, -500, 0)
local function build(n)
	for i = #chevrons + 1, n do
		local pair = {}
		for k = 1, 2 do
			pair[k] = make("Part", { Name = "Arrow", Size = Vector3.new(0.4, 0.06, 1.7), Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false,
				CastShadow = false, Material = Enum.Material.Neon, Color = rgb(255, 206, 110), Transparency = 0.15, CFrame = off }, fx)
		end
		chevrons[i] = pair
	end
end
local ARM = { CFrame.new(0.5, 0, 0) * CFrame.Angles(0, math.rad(42), 0), CFrame.new(-0.5, 0, 0) * CFrame.Angles(0, math.rad(-42), 0) }

local path, length = nil, 0
local function layPath(points)
	path, length = {}, 0
	for i = 1, #points - 1 do
		local d = points[i + 1] - points[i]
		if d.Magnitude > 0.05 then
			table.insert(path, { from = points[i], dir = d.Unit, start = length, len = d.Magnitude })
			length += d.Magnitude
		end
	end
end
local function clearPath()
	if path then
		path = nil
		for _, pair in ipairs(chevrons) do
			pair[1].CFrame, pair[2].CFrame = off, off
		end
	end
end
local function drawPath(at, now)
	local seg, stop = 1, math.min(length - 5, FAR)
	local s = 4 + (now * SPEED) % STEP
	for _, pair in ipairs(chevrons) do
		while path[seg] and s > path[seg].start + path[seg].len do
			seg += 1
		end
		local p = path[seg]
		if p and s < stop then
			local pos = at:PointToWorldSpace(p.from + p.dir * (s - p.start) + Vector3.new(0, 0.2, 0))
			local cf = CFrame.lookAt(pos, pos + at:VectorToWorldSpace(p.dir))
			pair[1].CFrame, pair[2].CFrame = cf * ARM[1], cf * ARM[2]
		else
			pair[1].CFrame, pair[2].CFrame = off, off
		end
		s += STEP
	end
end

local function hideWorld()
	clearPath()
	target.gui.Enabled = false
	for _, e in ipairs(places) do
		e[2].gui.Enabled = false
	end
end

local lookAt, lastAt = 0, nil
RunService.Heartbeat:Connect(function()
	local h = shownNow() and hub()
	local at = h and h:GetAttribute("At")
	if not at then
		if lastAt then
			lastAt = nil
			hideWorld()
		end
		return
	end
	local now = os.clock()
	if now >= lookAt or not lastAt then
		lookAt, lastAt = now + 0.25, at
		rackPrompts(h)
		local guided = (state.reached or 1) <= GUIDED
		for _, e in ipairs(places) do
			e[2].part.CFrame = at * CFrame.new(e[1])
			e[2].gui.Enabled = guided
		end
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local point = goal and root and goalPoint(h, at)
		local here = root and at:PointToObjectSpace(root.Position)
		target.gui.Enabled = point ~= nil and not state.pad
		if point then
			target.part.CFrame = at * CFrame.new(point.X, goal.kind == "pad" and 8 or 11.5, point.Z)
			target.text.Text = goal.kind == "pad" and "Арка " .. Map.roman(goal.hall) .. ": бой здесь" or "Ваш манекен"
			for _, e in ipairs(places) do -- табличка цели уже говорит то же самое
				if (e[1] - point).Magnitude < 14 then
					e[2].gui.Enabled = false
				end
			end
		end
		local away = point and Vector3.new(point.X - here.X, 0, point.Z - here.Z).Magnitude or 0
		if away > NEAR and not state.pad and here.Y > -3 and here.Y < Map.CEILING and (guided or now < pathUntil) then
			build(LiteMode.isOn() and 10 or 16)
			layPath(Map.path(here, point))
		else
			clearPath()
		end
	end
	if path then
		drawPath(at, now)
	end
end)

StateEvent.OnClientEvent:Connect(function(s)
	if typeof(s) ~= "table" then
		return
	end
	local before = goal
	state = s
	goal = s.inside and ArenaRules.goal(s) or nil
	if goal then
		goalText.Text = goalLine()
		if s.entered or not before or before.hall ~= goal.hall or before.kind ~= goal.kind then
			pathUntil = os.clock() + PATH_TIME
		end
	end
	if not s.inside or s.arena or s.pad then
		card.Visible = false
	elseif s.entered and not introSeen and goal and goal.hall == 1 and not (s.best and s.best[1]) then
		introSeen, card.Visible = true, true
	end
	refresh()
	if s.missed then
		task.delay(MISSED_TIME, function()
			s.missed = nil -- новой сводки может и не быть
			refresh()
		end)
	end
end)
