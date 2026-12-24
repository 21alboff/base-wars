-- LocalScript "MatchIntro" -> StarterPlayerScripts.Client
-- Заставка в начале матча (только картинка и звук): кадр, камера, подписи, «Пропустить» и сцены короткой заставки.
-- Сцены полной, истории двух королей, — в MatchIntroStory.
-- Сцены, слова и время — Shared.MatchIntroRules. Начало даёт сервер (Server.MatchIntro): атрибут игрока MatchIntro
-- ("full" или "short") и бойцы-актёры в workspace.Arena (атрибут IntroCast). Кончилась или пропущена — шлём Intro.
-- Пока соперник ещё смотрит (workspace.MatchIntro), игрок уже ходит, а сверху висит «Ждём соперника».
--
-- Бойцов шагать заставляет BattleFX: он видит, что модель движется. Здесь их только переставляют.

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CanopyRules = require(Shared:WaitForChild("CanopyRules"))
local Config = require(Shared:WaitForChild("Config"))
local Rules = require(Shared:WaitForChild("MatchIntroRules"))
local Races = require(Shared:WaitForChild("Races"))
local Bank = require(Shared:WaitForChild("SoundBank"))
local Geo = require(Shared:WaitForChild("MapGeo")).new(Config)
local Story = require(script.Parent:WaitForChild("MatchIntroStory"))
local UiFit = require(script.Parent:WaitForChild("UiFit"))

local remotes = ReplicatedStorage:WaitForChild("BattleRemotes")
local IntroEvent = remotes:WaitForChild("Intro")

local player = Players.LocalPlayer

local GOLD = Color3.fromRGB(255, 205, 80)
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
-- На телефоне с вырезом полосы и темнота тоже доходят до самых краёв. Отдельной строкой после IgnoreGuiInset:
-- тот меняет и это свойство, а порядок свойств в make случайный
film.ScreenInsets = Enum.ScreenInsets.None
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

local skip = make("TextButton", { Name = "Skip", Size = UDim2.fromOffset(260, 48), BackgroundColor3 = Color3.fromRGB(22, 26, 36),
	BackgroundTransparency = 0.2, Font = Enum.Font.GothamBold, TextSize = 16, TextColor3 = Color3.new(1, 1, 1), Text = "Пропустить историю",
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
	skip.Size = UDim2.fromOffset(UiFit.isTouch() and 200 or 260, 48)
	skip.Text = UiFit.isTouch() and "Пропустить историю" or "Пропустить историю · Enter"
	wait_.Position = UDim2.new(0.5, 0, 0, small and 64 or 120)
end
UiFit.onResize(gui, layout)

------------------------------------------------------------------
-- Предметы сцен: стол с картой, монеты, камни, дым. Всё живёт одну сцену.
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

local function castReady(kind)
	local lists = kind == "full" and Rules.StoryCast or { Rules.Cast, Rules.Cast }
	if kind == "full" and not Story.ready() then
		return false
	end
	local n = 0
	for side = 1, 2 do
		for _ in pairs(castOf(side)) do
			n += 1
		end
	end
	return n >= #lists[1] + #lists[2]
end

local function hideCast()
	for side = 1, 2 do
		for _, m in pairs(castOf(side)) do
			if m.PrimaryPart.CFrame ~= AWAY then
				m.PrimaryPart.CFrame = AWAY
			end
		end
	end
	Story.hide()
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

------------------------------------------------------------------
-- Сцены короткой заставки. build возвращает покадровую функцию (t — секунда сцены). s — показ: side, f (зеркало), cast.
------------------------------------------------------------------
local Scenes = {}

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
	Story.look(nil)
	props:ClearAllChildren()
	hideCast()
end

-- Герой того, кто пропустил, стоит на месте, пока не досмотрят остальные: бить ему всё равно нельзя
local held = nil
local function othersWatch()
	return workspace:GetAttribute("MatchIntro") ~= nil and player:GetAttribute("MatchSide") ~= nil
end
local function release()
	if held and (show or othersWatch()) then
		return
	end
	if held and held.Parent then
		held.Anchored = false
	end
	held = nil
end

-- Лагеря стоят на карте ещё до матча, и сцены истории снимаются прямо на них: настоящие звери закрывали бы
-- действующих лиц. Прячем их только у себя, вместе с тенью, огнями и надписью лагеря, и помним, что как было.
local function hideBeast(s, d)
	if s.beasts[d] then
		return
	end
	if d:IsA("BasePart") then
		s.beasts[d] = { LocalTransparencyModifier = d.LocalTransparencyModifier, CastShadow = d.CastShadow }
		d.LocalTransparencyModifier, d.CastShadow = 1, false
	elseif d:IsA("Decal") then
		s.beasts[d] = { LocalTransparencyModifier = d.LocalTransparencyModifier }
		d.LocalTransparencyModifier = 1
	elseif (d:IsA("Light") or d:IsA("ParticleEmitter") or d:IsA("Trail") or d:IsA("Beam") or d:IsA("Highlight") or d:IsA("BillboardGui"))
		and d.Enabled then
		s.beasts[d] = { Enabled = true }
		d.Enabled = false
	end
end

local function hideAll(s, root)
	for _, d in ipairs(root:GetDescendants()) do
		hideBeast(s, d)
	end
	-- карта подгружается вокруг камеры: деталь может приехать посреди сцены
	table.insert(s.links, root.DescendantAdded:Connect(function(d)
		hideBeast(s, d)
	end))
end

local function hideBeasts(s)
	local folder = workspace:FindFirstChild("Creeps")
	if not folder or folder == s.camps then
		return
	end
	s.camps = folder
	hideAll(s, folder)
end

-- Каменная рука у лагеря голема стоит у самой камеры и читается как второй голем: в истории её тоже нет
local function hideHands(s)
	local function hand(m)
		if m.Name == "Camp_StoneHand" then
			hideAll(s, m)
		end
	end
	for _, m in ipairs(CollectionService:GetTagged(CanopyRules.BLOCK_TAG)) do
		hand(m)
	end
	table.insert(s.links, CollectionService:GetInstanceAddedSignal(CanopyRules.BLOCK_TAG):Connect(hand))
end

local function showBeasts(s)
	for d, was in pairs(s.beasts) do
		if d.Parent then
			for k, v in pairs(was) do
				d[k] = v
			end
		end
	end
	table.clear(s.beasts)
end

local function stop()
	local s = show
	if not s then
		return
	end
	show = nil
	endScene(s)
	Story.finish()
	for _, c in ipairs(s.links) do
		c:Disconnect()
	end
	showBeasts(s)
	film.Enabled, skip.Visible = false, false
	player:SetAttribute("IntroMusic", nil)
	pcall(function()
		GuiService:SetGameplayPausedNotificationEnabled(true)
	end)
	local fighting = player:GetAttribute("MatchSide") ~= nil
	for g in pairs(s.hidden) do
		if g.Parent and not OPENED_BY_PLAYER[g.Name] and (fighting or not OF_MATCH[g.Name]) then
			g.Enabled = true
		end
	end
	ProximityPromptService.Enabled = true
	release() -- если другой ещё смотрит, герой пока стоит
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

-- Каждый кадр: окна, которые включились сами, снова прячем; герой, появившийся заново, тоже стоит
local function hold(s)
	if s.kind == "full" then
		hideBeasts(s)
	end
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
		held = root
		root.Anchored = true
	end
end

local function finish()
	if show then
		hold(show) -- герой мог возродиться в этом же кадре
		IntroEvent:FireServer()
		stop()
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
	show = { kind = kind, side = side, f = side == 2 and -1 or 1, t = 0, clock = 0, waited = 0, hidden = {}, beasts = {}, links = {}, fov = camera.FieldOfView, cast = { {}, {} } }
	hold(show)
	if kind == "full" then
		hideHands(show)
	end
	ProximityPromptService.Enabled = false
	black.BackgroundTransparency = 0
	words.Text, over.Text = "", ""
	layout()
	gui.Enabled, film.Enabled, skip.Visible = true, true, true
	pcall(function()
		GuiService:SetGameplayPausedNotificationEnabled(false) -- камера летает по всей карте, местами она ещё едет
	end)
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
		words.Text = scene.text or ""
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

local function aim(camera, scene, t, side)
	local eye, at, fov, roll = Rules.camera(scene, t, side, Geo.heightAt)
	camera.CFrame = CFrame.lookAt(Vector3.new(eye[1], eye[2], eye[3]), Vector3.new(at[1], at[2], at[3])) * CFrame.Angles(0, 0, math.rad(roll))
	camera.FieldOfView = fov
end

-- актёры, которые доехали уже во время показа
local function joinLate(s)
	for side = 1, 2 do
		for i, m in pairs(castOf(side)) do
			s.cast[side][i] = s.cast[side][i] or m
		end
	end
	if s.kind == "full" then
		Story.join()
	end
end

local function step(s, dt)
	local camera = workspace.CurrentCamera
	hold(s)
	camera.CameraType = Enum.CameraType.Scriptable
	s.clock += s.waited and 0 or dt
	if s.waited then
		-- чёрный экран, пока едут актёры
		s.waited += dt
		if not castReady(s.kind) and s.waited < Rules.LOAD_WAIT then
			aim(camera, Rules.scenes(s.kind)[1], 0, s.side)
			return
		end
		s.waited = nil
		s.late = not castReady(s.kind) and 0.5 or nil -- кто-то не доехал: ищем его и дальше
		s.cast = { castOf(1), castOf(2) }
		if s.kind == "full" then
			Story.begin({ part = part, floorAt = floorAt, cast = s.cast })
			hideCast()
		end
	else
		-- Подвисание не съедает сцену, но от часов показ отстаёт не больше чем на секунду: сервер ждёт по часам,
		-- и на медленном телефоне конец иначе не показался бы
		s.t = math.max(s.t + math.min(dt, 0.25), s.clock - Rules.LAG)
		if s.late then
			s.late -= dt
			if s.late <= 0 then
				s.late = not castReady(s.kind) and 0.5 or nil
				joinLate(s)
			end
		end
	end
	local scene, index, t = Rules.at(s.kind, s.t)
	if not scene then
		return finish()
	end
	if s.index ~= index then
		endScene(s)
		s.index = index
		if scene.music then
			player:SetAttribute("IntroMusic", scene.music) -- играет Audio.client.lua
		end
		Story.look(scene.look)
		local build = Scenes[scene.id] or Story.Scenes[scene.id]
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
	aim(camera, scene, t, s.side)
	black.BackgroundTransparency = 1 - Rules.dark(scene, t)
	showWords(s, scene, t)
end

-- после камеры Roblox, как и показ босса
RunService:BindToRenderStep("MatchIntro", Enum.RenderPriority.Camera.Value + 1, function(dt)
	if show then
		step(show, dt)
	end
end)

local function refreshWaiting()
	release()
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
-- сбросил персонажа, пока ждёт остальных: новый герой тоже стоит
player.CharacterAdded:Connect(function(character)
	local root = character:WaitForChild("HumanoidRootPart", 10)
	if root and character == player.Character and show == nil and othersWatch() then
		held = root
		root.Anchored = true
	end
end)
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
