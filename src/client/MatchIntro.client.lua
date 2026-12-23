-- LocalScript "MatchIntro" -> StarterPlayerScripts.Client
-- Заставка в начале матча: камера пролетает по карте и показывает предысторию и как победить (только картинка и звук).
-- Сцены, слова и время — Shared.MatchIntroRules. Начало даёт сервер (Server.MatchIntro): атрибут игрока MatchIntro
-- ("full" или "short") и бойцы-актёры в workspace.Arena (атрибут IntroCast). Кончилась или пропущена — шлём Intro.
-- Пока соперник ещё смотрит (workspace.MatchIntro), игрок уже ходит, а сверху висит «Ждём соперника».
--
-- Бойцов шагать заставляет BattleFX: он видит, что модель движется. Здесь их только переставляют.

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Rules = require(Shared:WaitForChild("MatchIntroRules"))
local Races = require(Shared:WaitForChild("Races"))
local Bank = require(Shared:WaitForChild("SoundBank"))
local Geo = require(Shared:WaitForChild("MapGeo")).new(Config)
local LiteMode = require(script.Parent:WaitForChild("LiteMode"))
local Punch = require(script.Parent:WaitForChild("HitPunch"))
local UiFit = require(script.Parent:WaitForChild("UiFit"))

local remotes = ReplicatedStorage:WaitForChild("BattleRemotes")
local IntroEvent = remotes:WaitForChild("Intro")

local player = Players.LocalPlayer

local GOLD = Color3.fromRGB(255, 205, 80)
local RELIC = Color3.fromRGB(110, 225, 255)
local OURS, THEIRS = Color3.fromRGB(108, 192, 255), Color3.fromRGB(255, 90, 60)
local AWAY = CFrame.new(0, -300, 0) -- сюда уходят актёры, которых нет в сцене
local BAR = 0.085 -- доля высоты экрана под каждой чёрной полосой

local smooth = Rules.smooth

------------------------------------------------------------------
-- Экран: полосы, слова, темнота, «Пропустить», «Ждём соперника»
------------------------------------------------------------------
local function make(className, props, parent)
	local o = Instance.new(className)
	for k, v in pairs(props) do
		o[k] = v
	end
	o.Parent = parent
	return o
end

local playerGui = player:WaitForChild("PlayerGui")
local film = make("ScreenGui", { Name = "MatchIntroFilm", ResetOnSpawn = false, DisplayOrder = 40, IgnoreGuiInset = true,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Enabled = false }, playerGui)
film:SetAttribute("NoTheme", true)
local gui = make("ScreenGui", { Name = "MatchIntro", ResetOnSpawn = false, DisplayOrder = 41, IgnoreGuiInset = false,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Enabled = false }, playerGui)
gui:SetAttribute("NoTheme", true)

local black = make("Frame", { Name = "Black", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0),
	BackgroundTransparency = 1, BorderSizePixel = 0 }, film)
for i = 0, 1 do
	make("Frame", { Name = "Stripe", AnchorPoint = Vector2.new(0, i), Position = UDim2.fromScale(0, i), Size = UDim2.fromScale(1, BAR),
		BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, ZIndex = 2 }, film)
end

local function caption(name, props)
	local label = make("TextLabel", { Name = name, AnchorPoint = Vector2.new(0.5, 1), BackgroundTransparency = 1, ZIndex = 3,
		Font = Enum.Font.GothamBlack, TextScaled = true, TextWrapped = true, TextColor3 = Color3.fromRGB(255, 248, 232), Text = "" }, film)
	for k, v in pairs(props) do
		label[k] = v
	end
	local line = make("UIStroke", { Color = Color3.fromRGB(20, 16, 12), Thickness = 3 }, label)
	return label, line
end
local words, wordsLine = caption("Words", {})
make("UITextSizeConstraint", { Name = "Limit", MaxTextSize = 44, MinTextSize = 16 }, words)
local over, overLine = caption("Race", { TextColor3 = GOLD }) -- название расы над словами
make("UITextSizeConstraint", { Name = "Limit", MaxTextSize = 34, MinTextSize = 14 }, over)

local skip = make("TextButton", { Name = "Skip", Size = UDim2.fromOffset(170, 48), BackgroundColor3 = Color3.fromRGB(22, 26, 36),
	BackgroundTransparency = 0.2, Font = Enum.Font.GothamBold, TextSize = 16, TextColor3 = Color3.new(1, 1, 1), Text = "Пропустить",
	Visible = false }, gui)
make("UICorner", { CornerRadius = UDim.new(0, 8) }, skip)

local wait_ = make("TextLabel", { Name = "Waiting", AnchorPoint = Vector2.new(0.5, 0), Size = UDim2.fromOffset(300, 40),
	BackgroundColor3 = Color3.fromRGB(22, 26, 36), BackgroundTransparency = 0.2, Font = Enum.Font.GothamBold, TextSize = 16,
	TextColor3 = Color3.new(1, 1, 1), Text = "Ждём остальных игроков…", Visible = false }, gui)
make("UICorner", { CornerRadius = UDim.new(0, 8) }, wait_)

local function layout()
	local small = UiFit.compact(gui)
	-- на телефоне снизу справа кнопка прыжка и большой палец: «Пропустить» уходит наверх
	skip.AnchorPoint = small and Vector2.new(1, 0) or Vector2.new(1, 1)
	skip.Position = small and UDim2.new(1, -12, 0, 8) or UDim2.new(1, -16, 1, -16)
	skip.Size = UDim2.fromOffset(small and 130 or 170, 48)
	skip.Text = UiFit.isTouch() and "Пропустить" or "Пропустить · Enter"
	wait_.Position = UDim2.new(0.5, 0, 0, small and 64 or 120)
end
UiFit.onResize(gui, layout)

------------------------------------------------------------------
-- Предметы сцен: осколки, монеты, линии, луч, надписи. Всё живёт одну сцену.
------------------------------------------------------------------
local props = make("Folder", { Name = "MatchIntroProps" }, workspace)

local function part(name, size, cf, color, material, extra)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	p.Size, p.CFrame, p.Color = size, cf, color
	p.Material = material or Enum.Material.Neon
	for k, v in pairs(extra or {}) do
		p[k] = v
	end
	p.Parent = props
	return p
end

-- Высота, на которой стоят: дорога, мост или пол двора, как их видит луч сверху
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
local function floorAt(x, z)
	local base = Geo.walkHeight(x, z)
	local world = workspace:FindFirstChild("World")
	local roads = world and world:FindFirstChild("Roads")
	if not roads then
		return base
	end
	rayParams.FilterDescendantsInstances = { workspace.Terrain, roads }
	local hit = workspace:Raycast(Vector3.new(x, base + 30, z), Vector3.new(0, -60, 0), rayParams)
	return hit and math.clamp(hit.Position.Y, base, base + 8) or base
end

-- монета i из разлёта: из точки from вверх и в стороны, потом к точке to
local function coin(name)
	return part(name, Vector3.new(0.2, 1.1, 1.1), AWAY, GOLD, Enum.Material.Metal, { Shape = Enum.PartType.Cylinder })
end

local function sign(mark, f)
	local anchor = part("Mark", Vector3.new(1, 1, 1), CFrame.new(mark.at[1] * f, mark.at[2], mark.at[3]), GOLD, nil, { Transparency = 1 })
	local board = make("BillboardGui", { Name = "Mark", Size = UDim2.fromOffset(190, 44), AlwaysOnTop = true, Enabled = false, Adornee = anchor }, anchor)
	board:SetAttribute("NoTheme", true)
	local text = make("TextLabel", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = mark.goal and Color3.fromRGB(163, 40, 30) or Color3.fromRGB(22, 26, 36),
		BackgroundTransparency = 0.1, Font = Enum.Font.GothamBlack, TextSize = 20, TextColor3 = Color3.new(1, 1, 1), Text = mark.text }, board)
	make("UICorner", { CornerRadius = UDim.new(0, 8) }, text)
	return board
end

------------------------------------------------------------------
-- Актёры
------------------------------------------------------------------
local show = nil -- идущая заставка

-- { [1] = свои по номерам, [2] = чужие }: модель могла ещё не доехать, поэтому собираем каждый раз
local function castOf(side)
	local out = {}
	local arena = workspace:FindFirstChild("Arena")
	for _, m in ipairs(arena and arena:GetChildren() or {}) do
		local i = m:GetAttribute("IntroCast")
		if i and m.PrimaryPart and m:GetAttribute("Side") == side then
			out[i] = m
		end
	end
	return out
end

local function castReady()
	local n = 0
	for side = 1, 2 do
		for _ in pairs(castOf(side)) do
			n += 1
		end
	end
	return n >= 2 * #Rules.Cast
end

local function hideCast()
	for side = 1, 2 do
		for _, m in pairs(castOf(side)) do
			if m.PrimaryPart.CFrame ~= AWAY then
				m.PrimaryPart.CFrame = AWAY
			end
		end
	end
end

local function place(model, x, z, dir)
	if model then
		local root = model.PrimaryPart
		local pos = Vector3.new(x, floorAt(x, z) + root.Size.Y / 2, z)
		root.CFrame = CFrame.lookAt(pos, pos + Vector3.new(dir, 0, 0))
	end
end

-- Колонна вдоль X: ряд i отстаёт на 6, пехота по двое. x0 — где первый ряд в начале, dir — куда идут, z — вдоль чего
local ROWS = { { 1, 2 }, { 5, 6 }, { 7 }, { 3, 4 }, { 8 } }
local function march(cast, x0, dir, speed, t, rows, z)
	for i, row in ipairs(ROWS) do
		for j, n in ipairs(row) do
			if i <= (rows or #ROWS) then
				place(cast[n], x0 + dir * (speed * t - (i - 1) * 6), (z or 0) + (#row == 1 and 0 or (j == 1 and -2.4 or 2.4)), dir)
			end
		end
	end
end

-- Копия героя игрока: сам герой стоит у алтаря, а в сцене лагеря и казны нужен другой
local function heroCopy()
	local character = player.Character
	if not character then
		return nil
	end
	local was = character.Archivable
	character.Archivable = true
	local ok, copy = pcall(character.Clone, character)
	character.Archivable = was
	if not ok or not copy then
		return nil
	end
	copy.Name = "IntroHero"
	for _, d in ipairs(copy:GetDescendants()) do
		if d:IsA("LuaSourceContainer") or d:IsA("BillboardGui") or d:IsA("ForceField") or d:IsA("Sound") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			d.CanCollide, d.CanQuery, d.CanTouch = false, false, false
			d.LocalTransparencyModifier = 0
		elseif d:IsA("Humanoid") then
			d.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
			d.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
			d.EvaluateStateMachine = false -- двигаем сами
		end
	end
	local root = copy:FindFirstChild("HumanoidRootPart")
	if not root then
		copy:Destroy()
		return nil
	end
	root.Anchored = true
	copy.Parent = props
	local shoulder = copy:FindFirstChild("RightShoulder", true)
	return { model = copy, root = root, shoulder = shoulder and shoulder:IsA("Motor6D") and shoulder or nil,
		shoulderC0 = shoulder and shoulder:IsA("Motor6D") and shoulder.C0 or nil }
end

-- рост героя от земли до корня: как стоит настоящий
local function heroHeight(root)
	local character = root.Parent
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	return root.Size.Y / 2 + (hum and hum.HipHeight or 2)
end

local function putHero(hero, x, z, toX, toZ)
	if hero then
		local pos = Vector3.new(x, floorAt(x, z) + heroHeight(hero.root), z)
		hero.root.CFrame = CFrame.lookAt(pos, Vector3.new(toX, pos.Y, toZ))
	end
end

-- рука с мечом: подняли, ударили, вернули. Возвращает номер удара, который уже попал.
local SWING, HIT = 1.05, 0.5
local function swing(hero, t)
	local s = (t % SWING) / SWING
	local a = s < 0.35 and 0.4 + 2.4 * (s / 0.35) or s < 0.55 and 2.8 - 2.6 * ((s - 0.35) / 0.2) or 0.2 + 0.4 * (s - 0.55)
	if hero and hero.shoulder then
		hero.shoulder.C0 = hero.shoulderC0 * CFrame.Angles(a, 0, 0)
	end
	return math.floor(t / SWING) + (s >= HIT and 1 or 0)
end

-- вожак стаи ближайшего к точке лагеря
local function wolfNear(x, z)
	local folder = workspace:FindFirstChild("Creeps")
	local best, dist = nil, 16
	for _, m in ipairs(folder and folder:GetChildren() or {}) do
		if m:IsA("Model") and m:GetAttribute("Creep") and m.PrimaryPart then
			local d = m.PrimaryPart.Position - Vector3.new(x, m.PrimaryPart.Position.Y, z)
			if d.Magnitude < dist then
				best, dist = m, d.Magnitude
			end
		end
	end
	return best
end

------------------------------------------------------------------
-- Сцены. build возвращает покадровую функцию (t — секунда сцены). s — показ: side, f (зеркало), cast.
------------------------------------------------------------------
local function once(done, key, now, at, fn)
	if now >= at and not done[key] then
		done[key] = true
		fn()
	end
end

local Scenes = {}

function Scenes.clash(s)
	Bank.ui("Horn")
	return function(t)
		for side = 1, 2 do -- сцена общая: синие слева, красные справа
			local dir = side == 1 and 1 or -1
			march(s.cast[side], -26 * dir, dir, 4.4, t)
		end
	end
end

function Scenes.shards()
	local list = {}
	for i, g in ipairs({ { -47, 7, -66, 1.1 }, { -57, 8, -54, 0.9 }, { -51, 13.5, -61, 0.7 } }) do
		local x, z = g[1], g[3]
		local from = Vector3.new(x, Geo.heightAt(x, z) + g[2], z)
		local p = part("Shard", Vector3.new(1.1, 3.2, 1.1) * g[4], CFrame.new(from), RELIC)
		make("PointLight", { Color = RELIC, Range = 16, Brightness = 2 }, p)
		list[i] = { part = p, from = from }
	end
	Bank.ui("BossRumble")
	return function(t)
		for i, g in ipairs(list) do
			g.part.CFrame = CFrame.new(g.from + Vector3.new(0, math.sin(t * 1.6 + i) * 0.5, 0)) * CFrame.Angles(math.rad(12), t + i, math.rad(45))
		end
	end
end

function Scenes.lanes(s)
	-- линии растут от своего замка к вражескому: свои бойцы пойдут именно так
	local step = LiteMode.isOn() and 18 or 12
	local list = {}
	for lane = 1, 3 do
		local from = Config.Map.GateX[lane]
		for x = -from, from - step, step do
			local function point(px)
				return Vector3.new(px * s.f, Geo.walkHeight(px * s.f, Geo.laneZ(lane, px)) + 3, Geo.laneZ(lane, px))
			end
			local a, b = point(x), point(x + step)
			local p = part("Lane", Vector3.new(3.4, 0.6, (b - a).Magnitude + 0.5), CFrame.lookAt((a + b) / 2, b), OURS, nil, { Transparency = 1 })
			table.insert(list, { part = p, at = (x + from) / (2 * from) })
		end
	end
	return function(t)
		local k = 0.08 + t / 2.6
		for _, l in ipairs(list) do
			l.part.Transparency = l.at <= k and 0.15 or 1
		end
	end
end

function Scenes.camp(s)
	local f, done = s.f, {}
	local hx, hz = -154.3 * f, -68.5 -- сбоку от вожака: из камеры видны оба
	local wolf = wolfNear(-150 * f, -65)
	local at = wolf and wolf.PrimaryPart.Position or Vector3.new(-150 * f, Geo.heightAt(-150 * f, -65) + 2, -65)
	local hero = heroCopy()
	putHero(hero, hx, hz, at.X, at.Z)
	local coins = {}
	for i = 1, 10 do
		coins[i] = coin("Coin")
	end
	local floor = Geo.heightAt(at.X, at.Z)
	local chest = Vector3.new(hx, Geo.heightAt(hx, hz) + 4, hz)
	local fallen = nil -- { деталь или надпись = как было }
	local function fall()
		-- настоящий зверь остаётся на месте, только этот игрок его пока не видит
		fallen = {}
		for _, d in ipairs(wolf and wolf:GetDescendants() or {}) do
			if d:IsA("BasePart") then
				fallen[d] = d.LocalTransparencyModifier
				d.LocalTransparencyModifier = 1
			end
		end
		Punch.pop(Instance.new("Model"), at, 2.5, { Color3.fromRGB(110, 110, 120), Color3.fromRGB(70, 70, 80) })
		Bank.ui("GoldPickup")
	end
	return function(t)
		local n = swing(hero, math.min(t, 2.05))
		for i = 1, math.min(n, 2) do
			once(done, "hit" .. i, 1, 0, function()
				Punch.hit(wolf, at, { dir = at - chest, power = i == 2 and 2 or 1 })
			end)
		end
		once(done, "fall", t, 1.7, fall)
		for i, c in ipairs(coins) do
			local u = math.max(0, t - 1.75 - i * 0.04)
			local k = smooth((u - 0.9) / 0.7)
			if u <= 0 or k >= 1 then
				c.CFrame = AWAY
			else
				local a, out = i * 2.4, 3 * math.min(1, u * 1.8)
				local pos = Vector3.new(at.X + math.cos(a) * out, floor + math.max(0.6, 1 + 9 * u - 12 * u * u), at.Z + math.sin(a) * out)
				c.CFrame = CFrame.new(pos:Lerp(chest, k)) * CFrame.Angles(0, t * 6 + i, 0)
			end
		end
	end, function()
		for d, was in pairs(fallen or {}) do
			d.LocalTransparencyModifier = was
		end
	end
end

function Scenes.treasury(s)
	local f, done = s.f, {}
	local x, z = -(Config.Map.CitadelX - Config.Hero.altarForward) * f, Config.Army.treasuryOffset
	local floor = floorAt(x, z)
	local hero = heroCopy()
	putHero(hero, x + 7 * f, z + 4, x, z)
	if hero and hero.shoulder then
		hero.shoulder.C0 = hero.shoulderC0 * CFrame.Angles(1.3, 0, 0) -- протянул руку к сундуку
	end
	local coins = {}
	for i = 1, 14 do
		coins[i] = coin("Coin")
	end
	local cast = s.cast[s.side]
	local lane = z / 2 -- между алтарём и сундуком
	local newX = { -224, -231 } -- всадник и катапульта
	-- настоящий герой стоит тут же у алтаря: на эту сцену его прячем, иначе героев два
	local real = {}
	for _, d in ipairs(hero and player.Character:GetDescendants() or {}) do
		if d:IsA("BasePart") or d:IsA("Decal") then
			table.insert(real, d)
		end
	end
	return function(t)
		for _, d in ipairs(real) do
			d.LocalTransparencyModifier = 1
		end
		for i, c in ipairs(coins) do
			local u = (t - 0.2 - i * 0.12) / 0.7
			c.CFrame = (u <= 0 or u >= 1) and AWAY
				or CFrame.new(x + 6 * f * (1 - u), floor + 4.5 + math.sin(u * math.pi) * 3.4 - u * 1.5, z + 3 * (1 - u)) * CFrame.Angles(0, t * 7, 0)
		end
		march(cast, -216 * f, f, 3, t, 2, lane)
		once(done, "coins", t, 0.4, function()
			Bank.ui("GoldPickup")
		end)
		-- казна наполнилась: к колонне добавились всадник и катапульта
		once(done, "grow", t, 1.7, function()
			Bank.ui("Ready")
			for i, n in ipairs({ 7, 8 }) do
				if cast[n] then
					place(cast[n], newX[i] * f, lane, f)
					Punch.white(cast[n], false, GOLD)
				end
			end
		end)
		if t >= 1.7 then
			for i, n in ipairs({ 7, 8 }) do
				place(cast[n], (newX[i] + 3 * (t - 1.7)) * f, lane, f)
			end
		end
	end, function()
		for _, d in ipairs(real) do
			d.LocalTransparencyModifier = 0
		end
	end
end

function Scenes.goal(s, scene)
	local f = s.f
	local boards = {}
	for i, m in ipairs(scene.marks) do
		boards[i] = { board = sign(m, f), from = m.from }
	end
	local x = Config.Map.CitadelX * f
	local pillar = part("Goal", Vector3.new(120, 8, 8), CFrame.new(x, 60, 0) * CFrame.Angles(0, 0, math.rad(90)), THEIRS, nil,
		{ Shape = Enum.PartType.Cylinder, Transparency = 1 })
	local cast = s.cast[s.side]
	return function(t)
		march(cast, 120 * f, f, 7, t)
		for _, b in ipairs(boards) do
			b.board.Enabled = t >= b.from
		end
		pillar.Transparency = t >= 3.2 and 0.6 - math.sin((t - 3.2) * 4) * 0.1 or 1
	end
end

function Scenes.go(s)
	Bank.ui("Horn")
	local cast = s.cast[s.side]
	return function(t)
		march(cast, -204 * s.f, s.f, 5, t, 2)
	end
end

------------------------------------------------------------------
-- Показ
------------------------------------------------------------------
-- Окна, которые игрок открывает сам: после заставки они легли бы поверх начала боя
local OPENED_BY_PLAYER = { Collection = true, LobbyShop = true, Stats = true, MatchReward = true, BattleMapBig = true }
-- Эти сами включаются по состоянию матча: вышел из него посреди заставки — обратно не включаем
local OF_MATCH = { BattleMap = true, BattleMapBig = true }

local function endScene(s)
	if s.finish then
		pcall(s.finish)
	end
	s.step, s.finish = nil, nil
	props:ClearAllChildren()
	hideCast()
end

local function stop()
	local s = show
	if not s then
		return
	end
	show = nil
	endScene(s)
	for _, c in ipairs(s.links) do
		c:Disconnect()
	end
	film.Enabled, skip.Visible = false, false
	local fighting = player:GetAttribute("MatchSide") ~= nil
	for g in pairs(s.hidden) do
		if g.Parent and not OPENED_BY_PLAYER[g.Name] and (fighting or not OF_MATCH[g.Name]) then
			g.Enabled = true
		end
	end
	ProximityPromptService.Enabled = true
	if s.root and s.root.Parent then
		s.root.Anchored = false
	end
	local camera = workspace.CurrentCamera
	if camera then
		camera.FieldOfView = s.fov
		local root = s.root
		if root and root.Parent then -- камера возвращается за спину героя, лицом к врагу
			local look = Vector3.new(s.f, -0.25, 0).Unit
			local head = root.Position + Vector3.new(0, 1.5, 0)
			camera.CFrame = CFrame.lookAt(head - look * 12, head)
		end
		camera.CameraType = Enum.CameraType.Custom
	end
end

local function finish()
	if show then
		IntroEvent:FireServer()
		stop()
	end
end

-- Каждый кадр: окна, которые включились сами, снова прячем; герой, появившийся заново, тоже стоит
local function hold(s)
	for _, g in ipairs(playerGui:GetChildren()) do
		if g:IsA("ScreenGui") and g ~= film and g ~= gui and g.Enabled then
			g.Enabled = false
			s.hidden[g] = true
		end
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root ~= s.root then
		s.root = root
		root.Anchored = true
	end
end

local function start(kind)
	stop()
	local side = player:GetAttribute("MatchSide")
	local camera = workspace.CurrentCamera
	if not side or not camera then
		IntroEvent:FireServer() -- показать негде: остальных не держим
		return
	end
	show = { kind = kind, side = side, f = side == 2 and -1 or 1, t = 0, waited = 0, hidden = {}, links = {}, fov = camera.FieldOfView, cast = { {}, {} } }
	hold(show)
	ProximityPromptService.Enabled = false
	black.BackgroundTransparency = 0
	words.Text, over.Text = "", ""
	layout()
	gui.Enabled, film.Enabled, skip.Visible = true, true, true
	table.insert(show.links, player:GetAttributeChangedSignal("MatchSide"):Connect(stop)) -- вышел из матча
end

-- расы сторон шлёт сервер в метке матча: "Kingdom|Pirates"
local function raceName(s, which)
	local races = string.split(tostring(workspace:GetAttribute("MatchIntro") or ""), "|")
	local id = races[which == "own" and s.side or 3 - s.side]
	return id and Races.isValid(id) and Races.get(id).name or nil
end

-- слова сцены; появляются за треть секунды
local function showWords(s, scene, t)
	if s.worded ~= scene then
		s.worded = scene
		local race = scene.race and raceName(s, scene.race)
		words.Text = scene.text
		over.Text = race or ""
		local big = scene.big
		words.Limit.MaxTextSize = big and 72 or 44
		words.Size = UDim2.fromScale(0.84, big and 0.2 or 0.17)
		words.Position = UDim2.fromScale(0.5, big and 0.42 or 1 - BAR - 0.03)
		over.Size = UDim2.fromScale(0.84, 0.085)
		over.Position = UDim2.fromScale(0.5, 1 - BAR - 0.03 - 0.17)
	end
	local k = 1 - smooth(t / 0.35)
	words.TextTransparency, wordsLine.Transparency = k, k
	over.TextTransparency, overLine.Transparency = k, k
end

local function step(s, dt)
	local camera = workspace.CurrentCamera
	hold(s)
	camera.CameraType = Enum.CameraType.Scriptable
	if s.waited then
		-- чёрный экран, пока едут актёры
		s.waited += dt
		if not castReady() and s.waited < Rules.LOAD_WAIT then
			local eye, at = Rules.camera(Rules.scenes(s.kind)[1], 0, s.side, Geo.heightAt)
			camera.CFrame = CFrame.lookAt(Vector3.new(eye[1], eye[2], eye[3]), Vector3.new(at[1], at[2], at[3]))
			return
		end
		s.waited = nil
		s.cast = { castOf(1), castOf(2) }
	else
		s.t += dt
	end
	local scene, index, t = Rules.at(s.kind, s.t)
	if not scene then
		return finish()
	end
	if s.index ~= index then
		endScene(s)
		s.index = index
		local build = Scenes[scene.id]
		if build then
			local ok, stepScene, finishScene = pcall(build, s, scene)
			if ok then
				s.step, s.finish = stepScene, finishScene
			else
				warn("Заставка, сцена " .. scene.id .. ": " .. tostring(stepScene)) -- камера и слова идут дальше
				props:ClearAllChildren()
			end
		end
	end
	if s.step then
		local ok, err = pcall(s.step, t)
		if not ok then
			warn("Заставка, сцена " .. scene.id .. ": " .. tostring(err))
			s.step = nil
		end
	end
	local eye, at, fov = Rules.camera(scene, t, s.side, Geo.heightAt)
	camera.CFrame = CFrame.lookAt(Vector3.new(eye[1], eye[2], eye[3]), Vector3.new(at[1], at[2], at[3]))
	camera.FieldOfView = fov
	black.BackgroundTransparency = 1 - Rules.dark(scene, t)
	showWords(s, scene, t)
end

-- после камеры Roblox, как и показ босса
RunService:BindToRenderStep("MatchIntro", Enum.RenderPriority.Camera.Value + 1, function(dt)
	if show then
		step(show, math.min(dt, 0.25)) -- подвисание не съедает сцену
	end
end)

local function refreshWaiting()
	wait_.Visible = show == nil and workspace:GetAttribute("MatchIntro") ~= nil and player:GetAttribute("MatchIntro") == nil
		and player:GetAttribute("MatchSide") ~= nil
	gui.Enabled = show ~= nil or wait_.Visible
end

local function onIntro()
	local kind = player:GetAttribute("MatchIntro")
	if kind == "full" or kind == "short" then
		start(kind)
	else
		stop() -- сервер больше не ждёт
	end
	refreshWaiting()
end
player:GetAttributeChangedSignal("MatchIntro"):Connect(onIntro)
player:GetAttributeChangedSignal("MatchSide"):Connect(refreshWaiting)
workspace:GetAttributeChangedSignal("MatchIntro"):Connect(refreshWaiting)
skip.Activated:Connect(finish)
UserInputService.InputBegan:Connect(function(input, processed)
	if show and not processed and (input.KeyCode == Enum.KeyCode.Return or input.KeyCode == Enum.KeyCode.ButtonB) then
		finish()
	end
end)
onIntro()
