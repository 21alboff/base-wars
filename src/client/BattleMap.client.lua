-- LocalScript "BattleMap" -> StarterPlayerScripts.Client
-- Мини-карта и сила армий в матче «Главнокомандующего».
--   * Полоса «мы против них»: чья армия на поле сейчас сильнее (что такое сила — Shared.ArmyPower).
--   * Мини-карта: линии, река, замки, башни, кэмпы, свои и вражеские бойцы, герои.
--   * Большая карта с графиком силы обеих армий за матч: тап по полосе (телефон), клик или клавиша M.
-- Данные приходят с сервера раз в секунду (событие Intel), рисуем только тогда: на слабом устройстве
-- это ~1 перестановка точек в секунду, а не каждый кадр. Своя база всегда слева: у стороны 2 карта
-- повёрнута на 180°, как она видна от своих ворот.
--
-- Где стоит (сверено с остальным интерфейсом, телефон 640×360 в ландшафте):
--   телефон  — полоса под плашкой хода (256,36), мини-карта слева под кнопкой «Графика» (8,128) 168×88;
--              мини-карта не ловит касания (джойстик под ней работает) и прячется, пока герой за пушкой;
--   планшет  — полоса под шапкой по центру, мини-карта (8,120) 240×126;
--   компьютер — панель в правом нижнем углу 300 шириной: полоса, карта, график.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local ArmyPower = require(Shared:WaitForChild("ArmyPower"))
local Sim = require(Shared:WaitForChild("BattleSim")).new(Config)
local UiFit = require(script.Parent:WaitForChild("UiFit"))
local Theme = require(script.Parent:WaitForChild("Theme")) -- рисованные иконки (Theme.Icons)
local remotes = ReplicatedStorage:WaitForChild("BattleRemotes")
local StateEvent = remotes:WaitForChild("State")
local IntelEvent = remotes:WaitForChild("Intel")

local Map = Config.Map
local HX, HZ = Map.HalfX, Map.HalfZ
local ASPECT = HX / HZ -- 648 : 340

local MINE = Color3.fromRGB(70, 150, 255)
local THEIRS = Color3.fromRGB(235, 70, 60)
local EVEN = Color3.fromRGB(200, 200, 200)
local PANEL = Color3.fromRGB(25, 25, 35)
local LANE_NAMES = { "Верхняя", "Центр", "Нижняя" }

local function make(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do
		o[k] = v
	end
	o.Parent = parent
	return o
end
local function corner(o, r)
	make("UICorner", { CornerRadius = UDim.new(0, r or 8) }, o)
end
local function text(parent, props)
	local t = make("TextLabel", {
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		TextSize = 13,
		TextColor3 = Color3.new(1, 1, 1),
		TextStrokeTransparency = 0.5,
		Text = "",
	}, parent)
	for k, v in pairs(props) do
		t[k] = v
	end
	return t
end

local gui = make("ScreenGui", { Name = "BattleMap", ResetOnSpawn = false, DisplayOrder = 1, Enabled = false }, player:WaitForChild("PlayerGui"))
-- большая карта поверх остального интерфейса матча (выбор бойца у BattleUI — DisplayOrder 2)
local bigGui = make("ScreenGui", { Name = "BattleMapBig", ResetOnSpawn = false, DisplayOrder = 4, Enabled = false }, player:WaitForChild("PlayerGui"))

------------------------------------------------------------------
-- Состояние матча
------------------------------------------------------------------
local mySide = 1
local matchId = nil
local inMatch = false
local intel = nil -- последняя сводка (ArmyPower.unpack)
local history = {} -- { мы, враг } раз в SAMPLE секунд
local SAMPLE = 2
local MAX_HISTORY = 900 -- 30 минут; дальше прореживаем вдвое
local lastSample = 0

-- Мировые X, Z -> доли карты (0..1). Своя база слева.
local function toMap(x, z)
	if mySide == 2 then
		x, z = -x, -z
	end
	return (x + HX) / (2 * HX), (z + HZ) / (2 * HZ)
end

-- Места построек и кэмпов считаем на клиенте теми же правилами, что и сервер
local bases = Sim.newMatch()
Sim.buildBases(bases)
local campSpots = {} -- в порядке Creeps.campList: сначала кэмпы стороны 1, потом стороны 2
for side = 1, 2 do
	local f = side == 1 and 1 or -1
	for _, def in ipairs(Config.Creeps.camps) do
		table.insert(campSpots, { x = -f * def.x, z = def.z, level = def.level })
	end
end

------------------------------------------------------------------
-- Вид карты: один рисовальщик для мини-карты и большой карты. Всё в долях рамки, поэтому
-- один и тот же вид растягивается под любой размер (пропорции рамки всегда 648:340).
------------------------------------------------------------------
local function segment(parent, u1, v1, u2, v2, thick, color, z)
	-- длина и угол в пикселях рамки с пропорцией ASPECT : 1 (ширина = ASPECT, высота = 1)
	local dx, dy = (u2 - u1) * ASPECT, (v2 - v1)
	local len = math.sqrt(dx * dx + dy * dy)
	return make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale((u1 + u2) / 2, (v1 + v2) / 2),
		Size = UDim2.new(len / ASPECT, 1, 0, thick),
		Rotation = math.deg(math.atan2(dy, dx)),
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		ZIndex = z or 2,
	}, parent)
end

local function dot(parent, size, color, z, round)
	local d = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(size, size),
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		ZIndex = z or 3,
		Visible = false,
	}, parent)
	if round ~= false then
		corner(d, size)
	end
	return d
end

-- opts: big (крупные значки и подписи), dotSize
local function newMapView(frame, opts)
	local view = { frame = frame, big = opts.big, dots = {}, towers = {}, camps = {}, laneChips = {} }
	local s = opts.big and 2 or 1
	frame.BackgroundColor3 = Color3.fromRGB(52, 78, 50)
	frame.BackgroundTransparency = opts.big and 0 or 0.15
	frame.ClipsDescendants = true
	frame:SetAttribute("NoTheme", true) -- поле карты зелёное: общая тема (Theme) его не перекрашивает
	corner(frame, 6)
	make("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 1, Transparency = 0.85 }, frame) -- тонкая светлая рамка темы
	view.static = make("Folder", { Name = "Static" }, frame)
	view.dyn = make("Folder", { Name = "Dynamic" }, frame)
	view.dotSize = opts.dotSize or (opts.big and 6 or 3)
	view.scale = s
	return view
end

-- Неподвижное: река, дороги, замки, башни, кэмпы. Перерисовывается при смене стороны.
local function drawStatic(view)
	view.static:ClearAllChildren()
	view.towers, view.camps, view.laneChips = {}, {}, {}
	local p = view.static
	local s = view.scale
	-- замки: свой синий слева, вражеский красный справа
	for side = 1, 2 do
		local cx = side == 1 and -Map.CastleX or Map.CastleX
		local u, v = toMap(cx, 0)
		local r = Map.CastleApothem * 1.08
		local c = make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(u, v),
			Size = UDim2.fromScale(2 * r / (2 * HX), 2 * r / (2 * HZ)),
			BackgroundColor3 = side == mySide and MINE or THEIRS,
			BackgroundTransparency = 0.6,
			BorderSizePixel = 0,
			ZIndex = 1,
		}, p)
		corner(c, 999)
		local cit = make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(u, v),
			Size = UDim2.fromOffset(5 * s + 2, 5 * s + 2),
			BackgroundColor3 = side == mySide and MINE or THEIRS,
			BorderSizePixel = 0,
			Rotation = 45,
			ZIndex = 4,
		}, p)
		make("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 1 }, cit)
	end
	-- река
	local prevU, prevV
	for z = -HZ, HZ, 17 do
		local u, v = toMap(9 * math.sin(z / 34) + 4 * math.sin(z / 13 + 1.3), z)
		if prevU then
			segment(p, prevU, prevV, u, v, 2 * s + 1, Color3.fromRGB(70, 130, 200), 1)
		end
		prevU, prevV = u, v
	end
	-- дороги линий от ворот до ворот
	for lane = 1, 3 do
		local gx = Map.GateX[lane]
		local pu, pv
		local steps = 16
		for i = 0, steps do
			local x = -gx + 2 * gx * i / steps
			local u, v = toMap(x, Sim.laneZ(lane, x))
			if pu then
				segment(p, pu, pv, u, v, s + 1, Color3.fromRGB(196, 176, 130), 2)
			end
			pu, pv = u, v
		end
		-- кружок у середины линии: кто сильнее на этой линии
		local u, v = toMap(0, Sim.laneZ(lane, 0))
		local chip = dot(p, 6 * s + 2, EVEN, 5)
		chip.Position = UDim2.fromScale(u, v)
		make("UIStroke", { Color = Color3.fromRGB(20, 20, 25), Thickness = 1 }, chip)
		chip.Visible = true
		view.laneChips[lane] = chip
		if view.big then
			text(p, {
				Text = LANE_NAMES[lane],
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.new(u, 0, v, -9),
				Size = UDim2.fromOffset(80, 14),
				TextSize = 11,
				ZIndex = 6,
			})
		end
	end
	-- башни
	for _, b in ipairs(bases.buildings) do
		if b.btype == "Tower" then
			local u, v = toMap(b.x, b.z)
			local t = dot(p, 3 * s + 1, b.side == mySide and MINE or THEIRS, 4, false)
			t.Position = UDim2.fromScale(u, v)
			t.Visible = true
			make("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 1, Transparency = 0.2 }, t)
			view.towers[b.side] = view.towers[b.side] or {}
			view.towers[b.side][b.lane] = view.towers[b.side][b.lane] or {}
			view.towers[b.side][b.lane][b.slot] = t
		end
	end
	-- кэмпы
	for i, c in ipairs(campSpots) do
		local u, v = toMap(c.x, c.z)
		local d = dot(p, 4 * s + 1, Color3.fromRGB(255, 190, 60), 3)
		d.Position = UDim2.fromScale(u, v)
		d.Visible = true
		if view.big then
			text(d, { Text = tostring(c.level), Size = UDim2.fromScale(1, 1), TextSize = 9, TextColor3 = Color3.fromRGB(40, 30, 10), TextStrokeTransparency = 1, ZIndex = 4 })
		end
		view.camps[i] = d
	end
	-- герои: вы — жёлтый с белой обводкой, напарник — синий с жёлтой, враг — красный ромб (только в обзоре)
	view.myHero = dot(p, 5 * s + 2, Color3.fromRGB(255, 225, 70), 8)
	make("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 1.5 }, view.myHero)
	view.heroDots = {}
end

local function heroDot(view, i)
	local h = view.heroDots[i]
	if not h then
		h = dot(view.static, 5 * view.scale + 1, THEIRS, 7, false)
		h.Rotation = 45
		make("UIStroke", { Color = Color3.fromRGB(255, 225, 70), Thickness = 1.5 }, h)
		view.heroDots[i] = h
	end
	return h
end

local function leaderColor(mine, theirs)
	local l = ArmyPower.leader(mine, theirs)
	if mine + theirs <= 0 then
		return Color3.fromRGB(110, 110, 110)
	end
	return (l == 1 and MINE) or (l == -1 and THEIRS) or EVEN
end

-- Подвижное: бойцы, герои, состояние башен и кэмпов. Раз в секунду, когда приходит сводка.
local function drawDynamic(view)
	if not intel then
		return
	end
	local enemy = 3 - mySide
	local n = 0
	for _, d in ipairs(intel.dots) do
		n += 1
		local f = view.dots[n]
		if not f then
			f = dot(view.dyn, view.dotSize, MINE, 3, false)
			view.dots[n] = f
		end
		f.BackgroundColor3 = d[1] == mySide and MINE or THEIRS
		f.Position = UDim2.fromScale(toMap(d[2], d[3]))
		f.Visible = true
	end
	for i = n + 1, #view.dots do
		view.dots[i].Visible = false
	end
	for side = 1, 2 do
		for lane = 1, 3 do
			for slot, t in pairs(view.towers[side] and view.towers[side][lane] or {}) do
				local alive = intel.towers[side][lane][slot]
				t.BackgroundColor3 = alive and (side == mySide and MINE or THEIRS) or Color3.fromRGB(60, 60, 60)
				t.BackgroundTransparency = alive and 0 or 0.4
			end
		end
	end
	for i, d in ipairs(view.camps) do
		local alive = intel.camps[i]
		if not intel.campsKnown[i] then
			-- чужой лагерь вне обзора: зачищен ли он, неизвестно
			d.BackgroundColor3 = Color3.fromRGB(150, 140, 120)
			d.BackgroundTransparency = 0.75
		else
			d.BackgroundColor3 = alive and Color3.fromRGB(255, 190, 60) or Color3.fromRGB(95, 95, 95)
			d.BackgroundTransparency = alive and 0 or 0.35
		end
	end
	for lane = 1, 3 do
		local l = intel.lanes[lane]
		view.laneChips[lane].BackgroundColor3 = leaderColor(l[mySide], l[enemy])
		view.laneChips[lane].Visible = true
	end
	-- свой герой — по своему персонажу (точнее и без задержки), остальные — по сводке:
	-- напарники и боты своей стороны всегда, враги — только в обзоре (сервер шлёт лишь видимых)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	-- своя метка только у живого героя; нет модели или Humanoid — метки нет (без запасной из сводки)
	local dead = not (hum and hum.Health > 0)
	local mine = root and hum and not dead and { root.Position.X, root.Position.Z } or nil
	local k = 0
	for _, h in ipairs(intel.heroes) do
		if h[4] then
			if not dead then -- мёртвый герой не получает запасную метку из сводки
				mine = mine or { h[2], h[3] }
			end
		else
			k += 1
			local f = heroDot(view, k)
			local ally = h[1] == mySide
			f.BackgroundColor3 = ally and MINE or THEIRS
			f.Rotation = ally and 0 or 45
			f.Position = UDim2.fromScale(toMap(h[2], h[3]))
			f.Visible = true
		end
	end
	for i = k + 1, #view.heroDots do
		view.heroDots[i].Visible = false
	end
	view.myHero.Visible = mine ~= nil
	if mine then
		view.myHero.Position = UDim2.fromScale(toMap(mine[1], mine[2]))
	end
end

------------------------------------------------------------------
-- Полоса «мы против них»
------------------------------------------------------------------
local function newStrip(parent)
	local st = {}
	st.button = make("TextButton", {
		Name = "PowerStrip",
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = PANEL,
		BackgroundTransparency = 0.2,
		BorderSizePixel = 0,
	}, parent)
	corner(st.button, 6)
	local bar = make("Frame", {
		Position = UDim2.fromOffset(4, 4),
		Size = UDim2.new(1, -8, 1, -8),
		BackgroundColor3 = THEIRS,
		BorderSizePixel = 0,
	}, st.button)
	corner(bar, 4)
	st.bar = bar
	st.fill = make("Frame", { Size = UDim2.fromScale(0.5, 1), BackgroundColor3 = MINE, BorderSizePixel = 0 }, bar)
	corner(st.fill, 4)
	-- риска посередине: видно, на сколько полоса ушла от равенства
	make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.new(0, 2, 1, 0),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.3,
		BorderSizePixel = 0,
		ZIndex = 2,
	}, bar)
	st.left = text(bar, { Size = UDim2.new(0.34, -6, 1, 0), Position = UDim2.fromOffset(6, 0), TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 3 })
	st.right = text(bar, { Size = UDim2.new(0.34, -6, 1, 0), Position = UDim2.fromScale(0.66, 0), TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 3 })
	st.mid = text(bar, { Size = UDim2.fromScale(0.32, 1), Position = UDim2.fromScale(0.34, 0), ZIndex = 3, TextSize = 12 })
	return st
end

local function drawStrip(st)
	if not intel then
		st.left.Text, st.right.Text, st.mid.Text = "Мы", "Враг", "…"
		return
	end
	local mine, theirs = intel.total[mySide], intel.total[3 - mySide]
	st.fill.Size = UDim2.fromScale(ArmyPower.share(mine, theirs), 1)
	st.left.Text = string.format("Мы %d", math.floor(mine + 0.5))
	st.right.Text = string.format("%d Враг", math.floor(theirs + 0.5))
	local l = ArmyPower.leader(mine, theirs)
	if mine + theirs <= 0 then
		st.mid.Text = "поле пусто"
	elseif l == 1 then
		st.mid.Text = "мы сильнее"
	elseif l == -1 then
		st.mid.Text = "враг сильнее"
	else
		st.mid.Text = "поровну"
	end
end

------------------------------------------------------------------
-- График силы за матч: две линии, наша синяя, вражеская красная
------------------------------------------------------------------
local GRAPH_POINTS = 40
local function newGraph(frame, big)
	local g = { frame = frame, big = big, segs = { {}, {} } }
	frame.BackgroundColor3 = Color3.fromRGB(18, 18, 26)
	frame.BackgroundTransparency = 0.1
	frame.ClipsDescendants = true
	corner(frame, 6)
	g.area = make("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(6, 18),
		Size = UDim2.new(1, -12, 1, -34),
	}, frame)
	g.title = text(frame, { Text = "Сила армий", Size = UDim2.new(0.5, -6, 0, 16), Position = UDim2.fromOffset(6, 1), TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left })
	g.maxText = text(frame, { Size = UDim2.new(0.5, -6, 0, 16), Position = UDim2.new(0.5, 0, 0, 1), TextSize = 11, TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = Color3.fromRGB(180, 180, 190) })
	g.startText = text(frame, { Text = "начало", AnchorPoint = Vector2.new(0, 1), Size = UDim2.new(0.5, 0, 0, 14), Position = UDim2.new(0, 6, 1, -1), TextSize = 10, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Color3.fromRGB(170, 170, 180) })
	g.nowText = text(frame, { Text = "сейчас", AnchorPoint = Vector2.new(1, 1), Size = UDim2.new(0.5, 0, 0, 14), Position = UDim2.new(1, -6, 1, -1), TextSize = 10, TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = Color3.fromRGB(170, 170, 180) })
	make("Frame", { -- нулевая линия
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 1),
		BackgroundColor3 = Color3.fromRGB(90, 90, 100),
		BorderSizePixel = 0,
	}, g.area)
	return g
end

-- Средние по отрезкам истории: не больше GRAPH_POINTS точек на линию
local function bucketed()
	local n = #history
	local count = math.min(n, GRAPH_POINTS)
	local out = {}
	for i = 1, count do
		local a = math.floor((i - 1) * n / count) + 1
		local b = math.max(a, math.floor(i * n / count))
		local m, t = 0, 0
		for j = a, b do
			m += history[j][1]
			t += history[j][2]
		end
		local k = b - a + 1
		out[i] = { m / k, t / k }
	end
	return out
end

local function drawGraph(g)
	local pts = bucketed()
	local top = 1
	for _, p in ipairs(pts) do
		top = math.max(top, p[1], p[2])
	end
	top *= 1.1
	g.maxText.Text = #pts > 0 and string.format("до %d", math.floor(top + 0.5)) or "ждём бой"
	local w = g.area.AbsoluteSize.X
	local h = g.area.AbsoluteSize.Y
	local thick = g.big and 3 or 2
	for line = 1, 2 do
		local color = line == 1 and MINE or THEIRS
		local segs = g.segs[line]
		local used = 0
		for i = 2, #pts do
			local x1, x2 = (i - 2) / (#pts - 1) * w, (i - 1) / (#pts - 1) * w
			local y1 = h - pts[i - 1][line] / top * h
			local y2 = h - pts[i][line] / top * h
			local dx, dy = x2 - x1, y2 - y1
			used += 1
			local f = segs[used]
			if not f then
				f = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), BorderSizePixel = 0, ZIndex = 2 + line }, g.area)
				segs[used] = f
			end
			f.BackgroundColor3 = color
			f.Position = UDim2.fromOffset((x1 + x2) / 2, (y1 + y2) / 2)
			f.Size = UDim2.fromOffset(math.sqrt(dx * dx + dy * dy) + 1, thick)
			f.Rotation = math.deg(math.atan2(dy, dx))
			f.Visible = true
		end
		for i = used + 1, #segs do
			segs[i].Visible = false
		end
	end
	local minutes = #history * SAMPLE / 60
	g.nowText.Text = minutes >= 1 and string.format("сейчас · %d мин", math.floor(minutes)) or "сейчас"
end

------------------------------------------------------------------
-- Каркас: полоса и мини-карта (телефон, планшет) или панель справа внизу (компьютер)
------------------------------------------------------------------
local strip = newStrip(gui)
local miniFrame = make("Frame", { Name = "MiniMap", Active = false, BorderSizePixel = 0 }, gui)
local mini = newMapView(miniFrame, {})
local deskGraphFrame = make("Frame", { Name = "Graph", BorderSizePixel = 0, Visible = false }, gui)
local deskGraph = newGraph(deskGraphFrame, false)
-- на компьютере клик по мини-карте тоже открывает большую карту
local miniClick = make("TextButton", { Text = "", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 20, Visible = false }, miniFrame)

-- Большая карта с графиком
local big = make("Frame", { Name = "Big", BackgroundColor3 = PANEL, BackgroundTransparency = 0.05, Active = true, BorderSizePixel = 0 }, bigGui)
corner(big, 10)
local bigTitle = text(big, { Text = "Карта боя и сила армий", Position = UDim2.fromOffset(44, 0), Size = UDim2.new(1, -96, 0, 36), TextSize = 15, TextXAlignment = Enum.TextXAlignment.Left })
Theme.picture(big, "TitleIcon", "map", 30, UDim2.fromOffset(9, 3))
local closeButton = make("TextButton", {
	Text = "X", -- «✕» в шрифте Roblox нет: на экране был пустой квадрат
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -4, 0, 2),
	Size = UDim2.fromOffset(44, 34), -- под палец
	BackgroundColor3 = Color3.fromRGB(70, 60, 70),
	TextColor3 = Color3.new(1, 1, 1),
	Font = Enum.Font.GothamBold,
	TextSize = 18,
}, big)
corner(closeButton, 6)
local bigMapFrame = make("Frame", { Name = "Map", BorderSizePixel = 0 }, big)
local bigMap = newMapView(bigMapFrame, { big = true })
local bigGraphFrame = make("Frame", { Name = "Graph", BorderSizePixel = 0 }, big)
local bigGraph = newGraph(bigGraphFrame, true)
local laneText = text(big, { TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, RichText = true, TextStrokeTransparency = 1 })
local legend = text(big, {
	TextSize = 11,
	TextColor3 = Color3.fromRGB(200, 200, 210),
	TextXAlignment = Enum.TextXAlignment.Left,
	TextYAlignment = Enum.TextYAlignment.Top,
	TextWrapped = true,
	TextScaled = true,
	TextStrokeTransparency = 1,
	RichText = true,
	Text = '<font color="#4696FF">●</font> наши  <font color="#EB463C">●</font> враги (видны рядом с вашими)  <font color="#FFE146">●</font> вы  <font color="#FFBE3C">●</font> лагерь, серый — зачищен. '
		.. "Сила — здоровье бойцов на поле × их урон. Кружок на линии — кто там сильнее.",
})
make("UITextSizeConstraint", { MaxTextSize = 12, MinTextSize = 8 }, legend)

local bigOpen = false
local layoutMode = nil

local function setBig(open)
	bigOpen = open and inMatch
	bigGui.Enabled = bigOpen
	if bigOpen then
		drawDynamic(bigMap)
		drawGraph(bigGraph)
	end
end
strip.button.Activated:Connect(function()
	setBig(not bigOpen)
end)
miniClick.Activated:Connect(function()
	setBig(not bigOpen)
end)
closeButton.Activated:Connect(function()
	setBig(false)
end)
UserInputService.InputBegan:Connect(function(input, processed)
	if not processed and input.KeyCode == Enum.KeyCode.M and inMatch then
		setBig(not bigOpen)
	end
end)

local function layout()
	local a = UiFit.area(gui)
	local compact = UiFit.compact(gui)
	local touch = UiFit.isTouch()
	layoutMode = compact and "phone" or (touch and "tablet" or "desktop")
	-- на телефоне карта выше зоны джойстика: касание открывает большую карту (полоса силы под ней тоньше пальца)
	miniClick.Visible = layoutMode ~= "tablet"
	deskGraphFrame.Visible = layoutMode == "desktop"
	if layoutMode == "phone" then
		-- верхняя полоса телефона (UiFit.phoneTop): карта в левом верхнем углу, выше зоны джойстика;
		-- полоса силы под панелью армии, правее значка пассивного, до столбика умений
		local top = UiFit.phoneTop(gui)
		strip.button.AnchorPoint = Vector2.zero
		strip.button.Position = UDim2.fromOffset(top.strip.x, top.strip.y)
		strip.button.Size = UDim2.fromOffset(top.strip.w, top.strip.h)
		-- на узкой полосе без слов посередине: кто сильнее, видно по цвету и риске
		local narrow = top.strip.w < 300
		-- тонкая полоса (одна строка сверху): мелкие числа
		for _, t in ipairs({ strip.left, strip.right, strip.mid }) do
			t.TextSize = top.strip.h < 20 and 10 or 13
		end
		strip.mid.Visible = not narrow
		strip.bar.Position, strip.bar.Size = UDim2.fromOffset(1, 1), UDim2.new(1, -2, 1, -2)
		local words = top.strip.h >= 14 -- тонкая черта: только цвет, числа — на большой карте
		strip.left.Visible, strip.right.Visible = words, words
		strip.left.Size = narrow and UDim2.new(0.5, -6, 1, 0) or UDim2.new(0.34, -6, 1, 0)
		strip.right.Size = narrow and UDim2.new(0.5, -6, 1, 0) or UDim2.new(0.34, -6, 1, 0)
		strip.right.Position = narrow and UDim2.fromScale(0.5, 0) or UDim2.fromScale(0.66, 0)
		miniFrame.AnchorPoint = Vector2.zero
		miniFrame.Position = UDim2.fromOffset(top.minimap.x, top.minimap.y)
		miniFrame.Size = UDim2.fromOffset(top.minimap.w, math.floor(top.minimap.w / ASPECT + 0.5))
	else
		strip.bar.Position, strip.bar.Size = UDim2.fromOffset(4, 4), UDim2.new(1, -8, 1, -8)
		strip.mid.Visible, strip.left.Visible, strip.right.Visible = true, true, true
		strip.left.Size, strip.right.Size = UDim2.new(0.34, -6, 1, 0), UDim2.new(0.34, -6, 1, 0)
		strip.right.Position = UDim2.fromScale(0.66, 0)
	end
	if layoutMode == "tablet" then
		strip.button.AnchorPoint = Vector2.new(0.5, 0)
		strip.button.Position = UDim2.new(0.5, 0, 0, 116)
		-- между мини-картой слева (до x 248) и таким же полем справа: на 1024 полоса в 620 ложилась на карту
		strip.button.Size = UDim2.fromOffset(math.min(620, a.X - 2 * 258), 30)
		miniFrame.AnchorPoint = Vector2.zero
		miniFrame.Position = UDim2.fromOffset(8, 120)
		miniFrame.Size = UDim2.fromOffset(240, math.floor(240 / ASPECT + 0.5))
	elseif layoutMode == "desktop" then
		-- правый нижний угол: сверху вниз полоса 28, карта 300×157, график 80
		local W = 300
		local mapH = math.floor(W / ASPECT + 0.5)
		deskGraphFrame.AnchorPoint = Vector2.new(1, 1)
		deskGraphFrame.Position = UDim2.new(1, -10, 1, -10)
		deskGraphFrame.Size = UDim2.fromOffset(W, 80)
		miniFrame.AnchorPoint = Vector2.new(1, 1)
		miniFrame.Position = UDim2.new(1, -10, 1, -10 - 80 - 6)
		miniFrame.Size = UDim2.fromOffset(W, mapH)
		strip.button.AnchorPoint = Vector2.new(1, 1)
		strip.button.Position = UDim2.new(1, -10, 1, -10 - 80 - 6 - mapH - 6)
		strip.button.Size = UDim2.fromOffset(W, 28)
	end
	-- большая карта: в ландшафте карта слева, график и линии справа; иначе друг под другом
	local W, H = a.X - 16, a.Y - 16
	local title = 38
	local side = 180
	local mapH = math.floor(math.min(H - title - 10, (W - 24 - 10 - side) / ASPECT, 420))
	local mapW = math.floor(mapH * ASPECT)
	local colW = math.floor(math.min(320, W - 24 - 10 - mapW))
	local panelW = 12 + mapW + 10 + colW + 12
	local panelH = title + mapH + 12
	big.AnchorPoint = Vector2.new(0.5, 0.5)
	big.Position = UDim2.fromScale(0.5, 0.5)
	big.Size = UDim2.fromOffset(panelW, panelH)
	bigMapFrame.Position = UDim2.fromOffset(12, title)
	bigMapFrame.Size = UDim2.fromOffset(mapW, mapH)
	local colX = 12 + mapW + 10
	local graphH = math.max(70, math.floor(mapH * 0.45))
	bigGraphFrame.Position = UDim2.fromOffset(colX, title)
	bigGraphFrame.Size = UDim2.fromOffset(colW, graphH)
	laneText.Position = UDim2.fromOffset(colX, title + graphH + 6)
	laneText.Size = UDim2.fromOffset(colW, 50)
	legend.Position = UDim2.fromOffset(colX, title + graphH + 60)
	legend.Size = UDim2.fromOffset(colW, math.max(0, mapH - graphH - 60))
	legend.Visible = mapH - graphH - 60 >= 40
	bigTitle.Size = UDim2.new(1, -96, 0, title - 2)
end

local function hex(c)
	return string.format("#%02X%02X%02X", math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5))
end

local function drawLanes()
	if not intel then
		laneText.Text = ""
		return
	end
	local rows = {}
	for lane = 1, 3 do
		local l = intel.lanes[lane]
		local mine, theirs = l[mySide], l[3 - mySide]
		table.insert(rows, string.format('%s: <font color="%s">%d</font> против <font color="%s">%d</font>',
			LANE_NAMES[lane], hex(MINE), math.floor(mine + 0.5), hex(THEIRS), math.floor(theirs + 0.5)))
	end
	laneText.Text = table.concat(rows, "\n")
end

------------------------------------------------------------------
-- Видимость: только в матче, не на своей базе и не в Коридоре; мини-карта телефона прячется за пушкой
------------------------------------------------------------------
local function refreshVisible()
	local away = player:GetAttribute("InHomeBase") ~= nil or player:GetAttribute("InTrials") ~= nil
	gui.Enabled = inMatch and not away
	local gunner = player:GetAttribute("Gunner") ~= nil
	miniFrame.Visible = not (gunner and layoutMode ~= "desktop")
	-- планшет: у пушки под шапкой по центру стоят надпись и «Встать», полоса им не мешает
	strip.button.Visible = not (gunner and layoutMode == "tablet")
	if not gui.Enabled then
		setBig(false)
	end
end
for _, attr in ipairs({ "InHomeBase", "InTrials", "Gunner" }) do
	player:GetAttributeChangedSignal(attr):Connect(refreshVisible)
end

UiFit.onResize(gui, function()
	layout()
	refreshVisible()
	if bigOpen then
		task.defer(drawGraph, bigGraph)
	end
end)

-- Стереть всё подвижное с обеих карт (новый матч или конец матча)
local function clearDynamic()
	for _, view in ipairs({ mini, bigMap }) do
		for _, list in ipairs({ view.dots, view.heroDots or {} }) do
			for _, f in ipairs(list) do
				f.Visible = false
			end
		end
		view.myHero.Visible = false
	end
end

local intelFor = nil -- номер матча, для которого принимаем сводки
StateEvent.OnClientEvent:Connect(function(s)
	-- уведомление без фазы (только сообщение) не меняет, идёт ли матч
	local nowIn = inMatch
	if s.phase ~= nil then
		nowIn = s.phase ~= "ended"
	end
	if s.matchId and s.matchId ~= matchId then
		matchId = s.matchId
		history = {}
		intel = nil
		lastSample = 0
		intelFor = nil -- сводки прошлого матча, пришедшие с опозданием, отбрасываем до первой State нового
		clearDynamic()
	end
	if s.side and s.side ~= mySide then
		mySide = s.side
		drawStatic(mini)
		drawStatic(bigMap)
	end
	if nowIn and s.matchId then
		intelFor = s.matchId
	end
	if nowIn ~= inMatch then
		inMatch = nowIn
		if not nowIn then
			intel = nil -- после матча старые точки не показываем
			clearDynamic()
		end
		refreshVisible()
	end
end)

IntelEvent.OnClientEvent:Connect(function(b, forMatch)
	if not inMatch or intelFor ~= matchId or forMatch ~= matchId then
		return
	end
	local data = ArmyPower.unpack(b, HX, HZ)
	if not data then
		return
	end
	intel = data
	local now = os.clock()
	if now - lastSample >= SAMPLE - 0.05 then
		lastSample = now
		table.insert(history, { data.total[mySide], data.total[3 - mySide] })
		if #history > MAX_HISTORY then
			local thin = {}
			for i = 1, #history, 2 do
				table.insert(thin, history[i])
			end
			history = thin
		end
	end
	if not gui.Enabled then
		return
	end
	drawStrip(strip)
	if miniFrame.Visible then
		drawDynamic(mini)
	end
	if deskGraphFrame.Visible then
		drawGraph(deskGraph)
	end
	if bigOpen then
		drawDynamic(bigMap)
		drawGraph(bigGraph)
		drawLanes()
	end
end)

drawStatic(mini)
drawStatic(bigMap)
drawStrip(strip)
