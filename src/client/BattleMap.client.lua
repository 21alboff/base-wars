-- LocalScript "BattleMap" -> StarterPlayerScripts.Client
-- Мини-карта и сила армий в матче «Главнокомандующего».
--   * Полоса «мы против них»: чья армия на поле сейчас сильнее (что такое сила — Shared.ArmyPower).
--   * Мини-карта (вид выбрал ilias, 23 декабря): нарисованное поле, линии закрашены до места боя — синее держим
--     мы, красное враг, встречные стрелки стоят на фронте (крупнее у сильного). Башни парами одной меткой:
--     свои квадратом, вражеские ромбом, поэтому стороны различимы и без цвета.
--   * Большая карта: то же поле почти во весь экран, бойцы точками, у места боя каждой линии — доли сил
--     в процентах (ArmyPower.percent, вместе 100). Открывается:
--     касание карты или полосы (телефон), клик или клавиша M.
-- Данные приходят с сервера раз в секунду (событие Intel), рисуем только тогда: на слабом устройстве
-- это ~1 перестановка точек в секунду, а не каждый кадр. Своя база всегда слева: у стороны 2 карта
-- повёрнута на 180°, как она видна от своих ворот.
--
-- Где стоит (сверено с остальным интерфейсом, телефон 640×360 в ландшафте):
--   телефон  — мини-карта в левом верхнем углу 138×72, под ней полоса (UiFit.phoneTop);
--   планшет  — полоса под шапкой по центру, мини-карта (8,120) 240×126;
--   компьютер — панель в правом нижнем углу 300 шириной: полоса, карта, график.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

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

local MINE = Color3.fromRGB(74, 155, 255)
local THEIRS = Color3.fromRGB(255, 90, 72)
local SHARE_MINE, SHARE_THEIRS = Color3.fromRGB(36, 104, 196), Color3.fromRGB(196, 52, 38) -- темнее: под белыми цифрами
local PANEL = Color3.fromRGB(25, 25, 35)

-- Картинки: поле рисует tools/minimap/make_field.py по настоящему рельефу и дорогам, значки — make_marks.py
local FIELD = "rbxassetid://73933519485441"
local MARKS = "rbxassetid://106908609142021"
local CELL = 64
local MARK = { -- столбец и ряд клетки
	towerMine = { 0, 0 }, towerTheirs = { 1, 0 }, downMine = { 2, 0 }, downTheirs = { 3, 2 }, -- разрушенная — пустой значок
	 me = { 3, 0 },
	frontMine = { 0, 1 }, frontTheirs = { 1, 1 }, ally = { 2, 1 }, foe = { 3, 1 },
	camp = { 0, 2 }, campCleared = { 1, 2 }, campUnknown = { 2, 2 },
}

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
-- Значок из общей картинки. size — вся клетка в пикселях, сам рисунок занимает около трёх четвертей
local function setMark(img, key)
	local c = MARK[key]
	img.ImageRectOffset = Vector2.new(c[1] * CELL, c[2] * CELL)
end
local function mark(parent, key, size, z)
	local img = make("ImageLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(size, size),
		BackgroundTransparency = 1,
		Image = MARKS,
		ImageRectSize = Vector2.new(CELL, CELL),
		ZIndex = z,
	}, parent)
	setMark(img, key)
	return img
end

-- Кусок линии: белая полоса из той же картинки (края сглажены и под углом), цвет даёт ImageColor3
local function segment(parent, u1, v1, u2, v2, thick, z)
	-- длина и угол в пикселях рамки с пропорцией ASPECT : 1 (ширина = ASPECT, высота = 1)
	local dx, dy = (u2 - u1) * ASPECT, (v2 - v1)
	local len = math.sqrt(dx * dx + dy * dy)
	return make("ImageLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale((u1 + u2) / 2, (v1 + v2) / 2),
		Size = UDim2.new(len / ASPECT, thick * 0.5, 0, thick * 2), -- полоса занимает половину высоты клетки
		Rotation = math.deg(math.atan2(dy, dx)),
		BackgroundTransparency = 1,
		Image = MARKS,
		ImageRectOffset = Vector2.new(8, 3 * CELL),
		ImageRectSize = Vector2.new(240, CELL),
		ZIndex = z,
	}, parent)
end

-- opts.big — большая карта: номера лагерей и точки бойцов
local function newMapView(frame, opts)
	local view = { frame = frame, big = opts.big, unit = nil, dots = {}, towers = {}, camps = {}, lanes = {}, heroDots = {} }
	frame.BackgroundColor3 = Color3.fromRGB(36, 82, 47) -- видно, только пока картинка поля грузится
	frame.ClipsDescendants = true
	frame:SetAttribute("NoTheme", true) -- общая тема (Theme) карту не перекрашивает
	corner(frame, 10)
	make("UIStroke", { Color = Color3.fromRGB(16, 18, 30), Thickness = 1.5 }, frame)
	view.field = make("ImageLabel", {
		Name = "Field",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Image = FIELD,
		-- на маленькой карте поле темнее: значки читаются с одного взгляда
		ImageColor3 = opts.big and Color3.new(1, 1, 1) or Color3.fromRGB(196, 200, 206),
		ZIndex = 1,
	}, frame)
	corner(view.field, 10)
	view.static = make("Folder", { Name = "Static" }, frame)
	view.dyn = make("Folder", { Name = "Dynamic" }, frame)
	return view
end

-- Неподвижное: линии, замки, башни, лагеря. Перерисовывается при смене стороны и размера (view.unit).
local function drawStatic(view)
	local LANE_STEPS = view.big and 48 or 24
	view.static:ClearAllChildren()
	view.towers, view.camps, view.lanes, view.heroDots = {}, {}, {}, {}
	local p, u1 = view.static, view.unit
	-- картинка нарисована для синих; у красных своя база тоже слева
	view.field.Rotation = mySide == 2 and 180 or 0
	for lane = 1, 3 do
		local gx = Map.GateX[lane]
		local segs = {}
		local pu, pv
		for i = 0, LANE_STEPS do
			local x = -gx + 2 * gx * i / LANE_STEPS
			local u, v = toMap(x, Sim.laneZ(lane, x))
			if pu then
				local seg = segment(p, pu, pv, u, v, 2.8 * u1, 2)
				local mid = (pu + u) / 2
				seg.ImageColor3 = mid <= 0.5 and MINE or THEIRS
				table.insert(segs, { mid, seg, seg.ImageColor3 }) -- место, картинка, нынешний цвет
			end
			pu, pv = u, v
		end
		view.lanes[lane] = {
			segs = segs,
			mine = mark(p, "frontMine", 14 * u1, 6),
			theirs = mark(p, "frontTheirs", 14 * u1, 6),
		}
		view.lanes[lane].mine.Visible, view.lanes[lane].theirs.Visible = false, false -- появятся со сводкой
		if view.big then
			-- доли сил у места боя: слева синяя наша, справа красная вражеская
			local chip = make("Frame", { Name = "Percent" .. lane, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(84, 20), BackgroundColor3 = Color3.fromRGB(16, 18, 30), BorderSizePixel = 0, Visible = false, ZIndex = 10 }, p)
			corner(chip, 6)
			local function half(name, x, color)
				local t = text(chip, { Name = name, Position = UDim2.fromOffset(x, 2), Size = UDim2.fromOffset(39, 16), BackgroundTransparency = 0, BackgroundColor3 = color, TextSize = 13, ZIndex = 11 }) -- поверх героев (8–9): цифры не закрываются
				corner(t, 4)
				return t
			end
			view.lanes[lane].chip = chip
			view.lanes[lane].chipMine, view.lanes[lane].chipTheirs = half("Mine", 2, SHARE_MINE), half("Theirs", 43, SHARE_THEIRS)
		end
	end
	-- замки: рисованный значок в кольце цвета стороны, свой слева
	for side = 1, 2 do
		local plate = make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(toMap(side == 1 and -Map.CastleX or Map.CastleX, 0)),
			Size = UDim2.fromOffset(20 * u1, 20 * u1),
			BackgroundColor3 = Color3.fromRGB(16, 18, 30),
			BorderSizePixel = 0,
			ZIndex = 4,
		}, p)
		corner(plate, 999)
		make("UIStroke", { Color = side == mySide and MINE or THEIRS, Thickness = 1.8 * u1 }, plate)
		make("ImageLabel", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.47),
			Size = UDim2.fromScale(0.88, 0.88),
			BackgroundTransparency = 1,
			Image = Theme.Icons.castle,
			ZIndex = 5,
		}, plate)
	end
	-- башни: пара — одна метка посередине (1–2 внешние, 3–4 у ворот)
	for side = 1, 2 do
		view.towers[side] = {}
		for lane = 1, 3 do
			local list = bases.towers[side][lane]
			local pairMarks = {}
			for k = 1, 2 do
				local a, b = list[2 * k - 1], list[2 * k]
				local t = mark(p, side == mySide and "towerMine" or "towerTheirs", 9.5 * u1, 5)
				t.Position = UDim2.fromScale(toMap((a.x + b.x) / 2, (a.z + b.z) / 2))
				pairMarks[k] = t
			end
			view.towers[side][lane] = pairMarks
		end
	end
	for i, c in ipairs(campSpots) do
		local d = mark(p, "camp", (view.big and 10.5 or 8.5) * u1, 3)
		d.Position = UDim2.fromScale(toMap(c.x, c.z))
		local level = view.big and text(d, {
			Text = tostring(c.level), Size = UDim2.fromScale(1, 1), TextSize = math.max(8, math.floor(5.6 * u1)),
			TextColor3 = Color3.fromRGB(58, 36, 8), TextStrokeTransparency = 1, ZIndex = 4,
		}) or nil
		view.camps[i] = { mark = d, level = level }
	end
	view.myHero = mark(p, "me", 15 * u1, 9)
	view.myHero.Visible = false
end

local function heroDot(view, i)
	local h = view.heroDots[i]
	if not h then
		h = mark(view.static, "foe", 12 * view.unit, 8)
		view.heroDots[i] = h
	end
	return h
end

local UNIT_MINE, UNIT_THEIRS = Color3.fromRGB(205, 228, 255), Color3.fromRGB(255, 214, 206)
-- Поставить фронт линии в точку fu (доля ширины карты): закрасить линию, сдвинуть стрелки и проценты
local function placeFront(view, lane, fu)
	local L = view.lanes[lane]
	L.shown = fu
	for _, s in ipairs(L.segs) do
		local color = s[1] <= fu and MINE or THEIRS
		if s[3] ~= color then -- красим только куски, через которые прошёл фронт
			s[3] = color
			s[2].ImageColor3 = color
		end
	end
	local x = (fu * 2 - 1) * HX * (mySide == 1 and 1 or -1)
	local _, v = toMap(x, Sim.laneZ(lane, x))
	-- острия сходятся на фронте
	L.mine.Position = UDim2.new(fu, -0.34 * L.mine.Size.X.Offset, v, 0)
	L.theirs.Position = UDim2.new(fu, 0.34 * L.theirs.Size.X.Offset, v, 0)
	if L.chip then
		-- верхняя и нижняя линии: с внешней стороны, чтобы не закрывать лагеря и ворота; на телефоне у прямого
		-- участка места до края нет, там с внутренней. Центр — над стрелками
		local top = v < 0.5
		local place = Config.lanePlace(lane, mySide)
		local room = place ~= 2 and (top and v or 1 - v) * view.frame.AbsoluteSize.Y >= 9 * view.unit + 22
		local up = place == 2 and -1 or (top == room) and -1 or 1
		L.chip.Position = UDim2.new(fu, 0, v, up * (9 * view.unit + 11))
	end
end

-- Линии по свежей сводке: сила сторон и место, куда фронту двигаться (сам ход — glideFronts)
local function drawFronts(view)
	for lane = 1, 3 do
		local L = view.lanes[lane]
		local front = ArmyPower.front(mySide, lane, intel, Map, Sim.laneZ, Sim.inCastle)
		local l = intel.lanes[lane]
		local mine, theirs = l[mySide], l[3 - mySide]
		local lead = ArmyPower.leader(mine, theirs)
		for _, a in ipairs({ { L.mine, lead, mine }, { L.theirs, -lead, theirs } }) do
			local size = 14 * view.unit * (a[2] == 1 and 1.25 or a[2] == -1 and 0.85 or 1)
			a[1].Size = UDim2.fromOffset(size, size)
			a[1].Visible = a[3] > 0 -- на линии нет бойцов стороны — нет и её стрелки
		end
		if L.chip then
			local pm, pt = ArmyPower.percent(mine, theirs)
			L.chip.Visible = pm ~= nil
			if pm then
				L.chipMine.Text, L.chipTheirs.Text = pm .. "%", pt .. "%"
			end
		end
		L.target = (front + HX) / (2 * HX) -- своя база всегда слева
		L.at = L.at or L.target -- первая сводка ставит фронт сразу
		L.speed = math.abs(L.target - L.at) -- дойти за секунду, к следующей сводке
		placeFront(view, lane, L.shown or L.at)
	end
end

-- Ход фронта между сводками. Перерисовываем, только когда он сдвинулся хотя бы на полпикселя:
-- на маленькой карте это несколько раз в секунду, а не каждый кадр
local function glideFronts(view, dt)
	local width = view.frame.AbsoluteSize.X
	for lane, L in ipairs(view.lanes) do
		if L.target and L.shown ~= L.target then
			local step = L.speed * dt
			L.at = math.abs(L.target - L.at) <= step and L.target or L.at + math.sign(L.target - L.at) * step
			if L.at == L.target or math.abs(L.at - L.shown) * width >= 0.5 then
				placeFront(view, lane, L.at)
			end
		end
	end
end

-- Подвижное: фронт, герои, состояние башен и лагерей. Раз в секунду, когда приходит сводка.
local function drawDynamic(view)
	if not intel then
		return
	end
	local n = 0
	if view.big then -- на маленькой карте отдельные бойцы сливались в кашу: там их показывает фронт
		for _, d in ipairs(intel.dots) do
			n += 1
			local f = view.dots[n]
			if not f then
				f = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(3, 3), BorderSizePixel = 0, ZIndex = 3 }, view.dyn)
				view.dots[n] = f
			end
			f.BackgroundColor3 = d[1] == mySide and UNIT_MINE or UNIT_THEIRS
			f.Position = UDim2.fromScale(toMap(d[2], d[3]))
			f.Visible = true
		end
	end
	for i = n + 1, #view.dots do
		view.dots[i].Visible = false
	end
	drawFronts(view)
	for side = 1, 2 do
		for lane = 1, 3 do
			local alive = intel.towers[side][lane]
			for k, t in ipairs(view.towers[side][lane]) do
				local up = (alive[2 * k - 1] and 1 or 0) + (alive[2 * k] and 1 or 0)
				setMark(t, up == 0 and (side == mySide and "downMine" or "downTheirs") or side == mySide and "towerMine" or "towerTheirs")
				local size = (up == 1 and 7.5 or 9.5) * view.unit -- одна башня из пары пала — метка меньше
				t.Size = UDim2.fromOffset(size, size)
			end
		end
	end
	for i, c in ipairs(view.camps) do
		-- чужой лагерь вне обзора: зачищен ли он, неизвестно
		local key = not intel.campsKnown[i] and "campUnknown" or intel.camps[i] and "camp" or "campCleared"
		setMark(c.mark, key)
		c.mark.ImageTransparency = key == "campUnknown" and 0.3 or 0
		if c.level then
			c.level.Visible = key == "camp"
		end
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
			setMark(f, ally and "ally" or "foe")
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
		-- стрелка смотрит туда же, куда герой (картинка — остриём вверх, к -Z)
		local look = root and root.CFrame.LookVector
		if look then
			local turn = mySide == 2 and -1 or 1
			view.myHero.Rotation = math.deg(math.atan2(turn * look.X, -turn * look.Z))
		end
	end
end

------------------------------------------------------------------
-- Полоса «мы против них»
------------------------------------------------------------------
local function newStrip(parent, name)
	local st = {}
	st.button = make("TextButton", {
		Name = name,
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
	-- белая черта на границе сил
	st.edge = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.new(0, 2, 1, 0),
		BackgroundColor3 = Color3.new(1, 1, 1),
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
	local share = ArmyPower.share(mine, theirs)
	st.fill.Size = UDim2.fromScale(share, 1)
	st.edge.Position = UDim2.fromScale(share, 0)
	st.edge.Visible = not st.mid.Visible -- слова посередине черта перечёркивала бы
	local pm, pt = ArmyPower.percent(mine, theirs)
	st.left.Text = pm and string.format("Мы %d%%", pm) or "Мы"
	st.right.Text = pt and string.format("%d%% Враг", pt) or "Враг"
	-- кто сильнее, видно по процентам; слово говорит, что считаем: башни, герои и пушки сюда не входят
	st.mid.Text = mine + theirs <= 0 and "поле пусто" or "сила бойцов"
end

------------------------------------------------------------------
-- График силы за матч: две линии, наша синяя, вражеская красная
------------------------------------------------------------------
local GRAPH_POINTS = 40
local function newGraph(frame)
	local g = { frame = frame, segs = { {}, {} } }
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
	local thick = 2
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
local strip = newStrip(gui, "PowerStrip")
local miniFrame = make("Frame", { Name = "MiniMap", Active = false, BorderSizePixel = 0 }, gui)
local mini = newMapView(miniFrame, {})
local deskGraphFrame = make("Frame", { Name = "Graph", BorderSizePixel = 0, Visible = false }, gui)
local deskGraph = newGraph(deskGraphFrame)
-- на компьютере клик по мини-карте тоже открывает большую карту
local miniClick = make("TextButton", { Text = "", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 20, Visible = false }, miniFrame)

-- Большая карта с графиком
local big = make("Frame", { Name = "Big", BackgroundColor3 = PANEL, BackgroundTransparency = 0.05, Active = true, BorderSizePixel = 0 }, bigGui)
corner(big, 10)
local bigTitle = text(big, { Text = "Карта боя", Position = UDim2.fromOffset(44, 0), Size = UDim2.new(1, -96, 0, 36), TextSize = 15, TextXAlignment = Enum.TextXAlignment.Left })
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
local bigStrip = newStrip(big, "BigStrip")
-- откуда проценты: одна строка под картой
local note = text(big, {
	Text = "Проценты — доля силы на линии: здоровье бойцов × их урон",
	TextSize = 11,
	TextColor3 = Color3.fromRGB(200, 200, 210),
	TextXAlignment = Enum.TextXAlignment.Left,
	TextStrokeTransparency = 1,
})

local bigOpen = false
local layoutMode = nil

local function drawBig()
	drawDynamic(bigMap)
	drawStrip(bigStrip)
end

local function setBig(open)
	bigOpen = open and inMatch and not player:GetAttribute("ArmyCards") -- карта закрыла бы выбор армии, а у него идёт срок
	bigGui.Enabled = bigOpen
	if bigOpen then
		drawBig()
	end
end
player:GetAttributeChangedSignal("ArmyCards"):Connect(function()
	if bigOpen and player:GetAttribute("ArmyCards") then
		setBig(false)
	end
end)
strip.button.Activated:Connect(function()
	setBig(not bigOpen)
end)
miniClick.Activated:Connect(function()
	setBig(not bigOpen)
end)
closeButton.Activated:Connect(function()
	setBig(false)
end)
bigStrip.button.Activated:Connect(function()
	setBig(false)
end)
UserInputService.InputBegan:Connect(function(input, processed)
	if not processed and input.KeyCode == Enum.KeyCode.M and inMatch then
		setBig(not bigOpen)
	end
end)

-- Размер значков под размер карты: 1 — телефон (138 пикселей в ширину)
local function setUnit(view, unit)
	if view.unit ~= unit then
		view.unit = unit
		drawStatic(view)
		drawDynamic(view)
	end
end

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
	setUnit(mini, layoutMode == "phone" and 1 or layoutMode == "tablet" and 1.5 or 1.75)
	-- большая карта: в шапке название и полоса сил, ниже карта во всю ширину, под ней одна строка пояснения
	local W, H = a.X - 16, a.Y - 16
	local title, foot = 38, 20
	local mapH = math.floor(math.min(H - title - foot, (W - 24) / ASPECT, 460))
	local mapW = math.floor(mapH * ASPECT)
	local panelW = mapW + 24
	big.AnchorPoint = Vector2.new(0.5, 0.5)
	big.Position = UDim2.fromScale(0.5, 0.5)
	big.Size = UDim2.fromOffset(panelW, title + mapH + foot)
	bigMapFrame.Position = UDim2.fromOffset(12, title)
	bigMapFrame.Size = UDim2.fromOffset(mapW, mapH)
	setUnit(bigMap, math.clamp(mapW / 230, 1.5, 3.4))
	bigTitle.Size = UDim2.fromOffset(100, title - 2)
	bigStrip.button.Position = UDim2.fromOffset(150, 6)
	bigStrip.button.Size = UDim2.fromOffset(panelW - 150 - 56, 26)
	note.Position = UDim2.fromOffset(14, title + mapH + 2)
	note.Size = UDim2.fromOffset(mapW, foot - 4)
end

------------------------------------------------------------------
-- Видимость: только в матче, не на своей базе и не на Арене; за пушкой мини-карта остаётся
------------------------------------------------------------------
local function refreshVisible()
	local away = player:GetAttribute("InHomeBase") ~= nil or player:GetAttribute("InTrials") ~= nil
	gui.Enabled = inMatch and not away
	local gunner = player:GetAttribute("Gunner") ~= nil
	-- планшет: у пушки под шапкой по центру стоят надпись и «Встать» (LaneDefenseUI), полоса уступает им место.
	-- Мини-карта остаётся: стрелок видит другие линии, а касание открывает большую карту (джойстик ему не нужен)
	local tablet = layoutMode == "tablet"
	strip.button.Visible = not (gunner and tablet)
	miniClick.Visible = gunner or not tablet
	if tablet then
		-- на узком планшете надпись пушки (360 по центру) дошла бы до карты: карта встаёт под «Встать»
		local below = gunner and UiFit.area(gui).X / 2 - 180 < 8 + 240 + 8
		miniFrame.Position = UDim2.fromOffset(8, below and 208 or 120)
	end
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
end)

-- Стереть всё подвижное с обеих карт (новый матч или конец матча)
local function clearDynamic()
	for _, view in ipairs({ mini, bigMap }) do
		drawStatic(view)
		for _, f in ipairs(view.dots) do
			f.Visible = false
		end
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
		clearDynamic()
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
		drawBig()
	end
end)

RunService.Heartbeat:Connect(function(dt)
	if intel and gui.Enabled then
		if miniFrame.Visible then
			glideFronts(mini, dt)
		end
		if bigOpen then
			glideFronts(bigMap, dt)
		end
	end
end)

drawStrip(strip)
