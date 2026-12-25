-- ModuleScript "LiteMode" -> StarterPlayerScripts.Client
-- Режим «Лёгкая графика» для слабых телефонов. Всё меняется только у этого игрока, на бой и на других не влияет:
-- меньше бойцов полной моделью (дальние становятся простыми фигурками), короче дальность анимаций,
-- меньше обломков и искр, без теней, без мелкой травы и падающих листьев.
-- Выбор игрока: «Авто», «Лёгкая» или «Полная», хранится в профиле (settings.graphics) и действует во всех местах.
-- «Авто»: на телефоне и планшете лёгкая сразу, на компьютере — если кадров долго мало (Config.Graphics.Lite.AutoFps).
-- Кнопка «Графика» у правого края экрана (на компьютере ещё клавиша L) листает выбор. На телефоне такая же кнопка
-- в плашке хода (DraftUI), в окне «Статистика» (лобби и замок, StatsUI) и на Арене (TrialUI): LiteMode.bind.
--
-- Другие скрипты читают LiteMode.get("DetailUnits") и подписываются на LiteMode.Changed.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local G = Config.Graphics or {}
local L = G.Lite or {}

local LiteMode = {}

local changed = Instance.new("BindableEvent")
LiteMode.Changed = changed.Event

local NEXT = { auto = "light", light = "full", full = "auto" }
local choice = "auto"
-- «Авто» решает лёгкая: сенсорный экран — телефон или планшет, даже если к нему подключены мышь и клавиатура
local autoLight = L.AutoOnTouch ~= false and UserInputService.TouchEnabled == true
local on = autoLight

function LiteMode.isOn()
	return on
end

-- Значение настройки с учётом режима: в лёгком режиме берётся из Config.Graphics.Lite, если там оно есть
function LiteMode.get(name, default)
	if on and L[name] ~= nil then
		return L[name]
	end
	if G[name] ~= nil then
		return G[name]
	end
	return default
end

------------------------------------------------------------------
-- Тени: в лёгком режиме выключаются у этого игрока
------------------------------------------------------------------
-- Как было до лёгкого режима, запоминаем в момент включения: сервер выставляет свет уже после входа игрока
local shadowsBefore = nil
local function applyShadows()
	if on and L.Shadows == false then
		if shadowsBefore == nil then
			shadowsBefore = Lighting.GlobalShadows
		end
		Lighting.GlobalShadows = false
	elseif shadowsBefore ~= nil then
		Lighting.GlobalShadows = shadowsBefore
		shadowsBefore = nil
	end
end
-- сервер может выставить тени позже (когда строит мир): в лёгком режиме гасим их снова
Lighting:GetPropertyChangedSignal("GlobalShadows"):Connect(function()
	if on and L.Shadows == false and Lighting.GlobalShadows then
		shadowsBefore = true
		Lighting.GlobalShadows = false
	end
end)

------------------------------------------------------------------
-- Мелкая трава, цветы и камыш: прячутся у этого игрока (детали остаются на сервере)
------------------------------------------------------------------
-- Слабые ссылки: при подгрузке мира по частям выгруженные детали не должны держаться в памяти этим списком
local small = setmetatable({}, { __mode = "k" }) -- [мелкая деталь природы] = true
local natureConn = nil

local function isSmall(p)
	local limit = L.HideSmallNature or 0
	local s = p.Size
	return limit > 0 and math.max(s.X, s.Y, s.Z) < limit
end

local function addNature(d)
	if d:IsA("BasePart") and not small[d] and isSmall(d) then
		small[d] = true
		if on then
			d.LocalTransparencyModifier = 1
		end
	end
end

-- Природа большая (тысячи деталей), поэтому проход разбит на куски, чтобы не было рывка
local function applyNature()
	local hide = on and 1 or 0
	task.spawn(function()
		local list = {}
		for p in pairs(small) do
			table.insert(list, p)
		end
		for i, p in ipairs(list) do
			if p.Parent then
				p.LocalTransparencyModifier = hide
			end
			if i % 1500 == 0 then
				RunService.Heartbeat:Wait()
			end
		end
	end)
end

local function watchNature(folder)
	if natureConn then
		natureConn:Disconnect()
	end
	table.clear(small)
	natureConn = folder.DescendantAdded:Connect(addNature)
	task.spawn(function()
		for i, d in ipairs(folder:GetDescendants()) do
			addNature(d)
			if i % 3000 == 0 then
				RunService.Heartbeat:Wait()
			end
		end
	end)
end

-- Мир строится сервером после запуска и может быть перестроен: следим за каждой новой папкой World
local function watchWorld(world)
	task.spawn(function()
		local nature = world:WaitForChild("Nature", 120)
		if nature and world.Parent then
			watchNature(nature)
		end
	end)
end
workspace.ChildAdded:Connect(function(child)
	if child.Name == "World" then
		watchWorld(child)
	end
end)
if workspace:FindFirstChild("World") then
	watchWorld(workspace.World)
end

------------------------------------------------------------------
-- Лобби: мелочь далёкого города (папки FarDetail в Visuals/LobbyCity) в лёгком режиме не рисуется
------------------------------------------------------------------
local function isFarDetail(d)
	-- картинка листвы (Decal) прячется отдельно: сама её деталь и так невидима
	return (d:IsA("BasePart") or d:IsA("Decal")) and d:FindFirstAncestor("FarDetail") ~= nil
end
-- Материалы площади с картинками в лёгком режиме становятся гладкими: по замеру это самая дорогая часть площади
-- на низком качестве (6,4 → 8,9 кадра). Цвета деталей те же. Светящиеся и стеклянные детали не трогаем.
local KEEP = { [Enum.Material.Neon] = true, [Enum.Material.Glass] = true, [Enum.Material.ForceField] = true, [Enum.Material.SmoothPlastic] = true }
local rough = setmetatable({}, { __mode = "k" }) -- [деталь] = { материал, вариант } до лёгкого режима
local function smooth(d)
	if d:IsA("BasePart") and not rough[d] and not KEEP[d.Material] then
		rough[d] = { d.Material, d.MaterialVariant }
		d.MaterialVariant = ""
		d.Material = Enum.Material.SmoothPlastic
	end
end
local function applyLobby()
	local lobby = workspace:FindFirstChild("LobbyCastle")
	local flat = on and L.LobbyMaterials == false
	if not flat then
		for d, was in pairs(rough) do
			d.Material, d.MaterialVariant = was[1], was[2]
		end
		table.clear(rough)
	end
	for _, d in ipairs(lobby and lobby:GetDescendants() or {}) do
		if flat then
			smooth(d)
		end
		if isFarDetail(d) then
			d.LocalTransparencyModifier = on and 1 or 0
		end
	end
end
-- площадь приходит по сети целиком, но деталь за деталью, и может прийти снова после боя
local function watchLobby(lobby)
	lobby.DescendantAdded:Connect(function(d)
		if on and L.LobbyMaterials == false then
			smooth(d)
		end
		if on and isFarDetail(d) then
			d.LocalTransparencyModifier = 1
		end
	end)
	applyLobby()
end
workspace.ChildAdded:Connect(function(child)
	if child.Name == "LobbyCastle" then
		watchLobby(child)
	end
end)
if workspace:FindFirstChild("LobbyCastle") then
	watchLobby(workspace.LobbyCastle)
end

------------------------------------------------------------------
-- Свет, огонь, дым и частицы в мире, послесвечение и лучи солнца, облака: в лёгком режиме гаснут у этого игрока.
-- Точечный свет при освещении Future дорогой, а у HD-построек его десятки (факелы, камины, окна).
-- Бойцов не трогаем: их эффекты гасит BattleFX вместе с моделью, когда боец далеко.
------------------------------------------------------------------
local EFFECTS = { "Light", "Fire", "Smoke", "Sparkles", "ParticleEmitter", "Beam", "Trail" }
local POST = { "BloomEffect", "SunRaysEffect", "DepthOfFieldEffect", "BlurEffect", "Clouds" }
local saved = {} -- [эффект] = как было до лёгкого режима
local effectConn, goneConn = nil, nil

local function isA(d, list)
	for _, c in ipairs(list) do
		if d:IsA(c) then
			return true
		end
	end
	return false
end

local function quiet(d)
	if saved[d] ~= nil or d:GetAttribute("KeepInLite") then
		return -- KeepInLite: ленты воды, их число в лёгком режиме уменьшает сам Water
	end
	-- эффекты бойцов и вспышки боя живут своей жизнью
	local arena = workspace:FindFirstChild("Arena")
	if arena and d:IsDescendantOf(arena) then
		local model = d:FindFirstAncestorOfClass("Model")
		while model and model.Parent ~= arena do
			model = model:FindFirstAncestorOfClass("Model")
		end
		if model and model:GetAttribute("UnitId") then
			return
		end
	end
	local fx = workspace:FindFirstChild("BattleFX")
	if fx and d:IsDescendantOf(fx) then
		return
	end
	saved[d] = d.Enabled
	d.Enabled = false
end

-- Эффект кадра или облака: гаснет в лёгком режиме, если его класса нет в списке L.PostEffects
local function applyPost(d)
	if not isA(d, POST) then
		return
	end
	local keep = L.PostEffects
	local off = on and (keep == false or type(keep) == "table" and not keep[d.ClassName])
	if off then
		if saved[d] == nil then
			saved[d] = d.Enabled
		end
		d.Enabled = false
	elseif saved[d] ~= nil then
		d.Enabled = saved[d]
		saved[d] = nil
	end
end
-- эффекты и облака могут прийти с сервера позже, чем запустился этот скрипт
Lighting.ChildAdded:Connect(applyPost)
task.spawn(function()
	(workspace:FindFirstChildOfClass("Terrain") or workspace:WaitForChild("Terrain")).ChildAdded:Connect(applyPost)
end)

local function applyEffects()
	local wantOff = on and L.Lights == false
	if effectConn then
		effectConn:Disconnect()
		goneConn:Disconnect()
		effectConn, goneConn = nil, nil
	end
	if wantOff then
		effectConn = workspace.DescendantAdded:Connect(function(d)
			if isA(d, EFFECTS) then
				quiet(d)
			end
		end)
		-- эффект ушёл из мира: возвращаем как было и забываем, иначе список растёт весь матч.
		-- Если его только переставили, DescendantAdded погасит снова.
		goneConn = workspace.DescendantRemoving:Connect(function(d)
			local was = saved[d]
			if was ~= nil then
				saved[d] = nil
				d.Enabled = was
			end
		end)
		task.spawn(function()
			for i, d in ipairs(workspace:GetDescendants()) do
				if not on then
					return
				end
				if isA(d, EFFECTS) and d:IsDescendantOf(workspace) then -- за время обхода эффект мог исчезнуть
					quiet(d)
				end
				if i % 4000 == 0 then
					RunService.Heartbeat:Wait()
				end
			end
		end)
	else
		for d, was in pairs(saved) do
			if d.Parent then
				d.Enabled = was
			end
		end
		table.clear(saved)
	end
	-- послесвечение, лучи, облака
	for _, d in ipairs(Lighting:GetChildren()) do
		applyPost(d)
	end
	local terrain = workspace:FindFirstChildOfClass("Terrain")
	local clouds = terrain and terrain:FindFirstChildOfClass("Clouds")
	if clouds then
		applyPost(clouds)
	end
end

------------------------------------------------------------------
-- Кнопка
------------------------------------------------------------------
local bound = {} -- [кнопка] = чем разделены «Графика» и выбор

local function refreshButtons()
	local text = choice == "light" and "лёгкая" or choice == "full" and "полная" or on and "авто (лёгкая)" or "авто (полная)"
	for b, separator in pairs(bound) do
		b.Text = "Графика" .. separator .. text
		b.BackgroundColor3 = on and Color3.fromRGB(46, 110, 64) or Color3.fromRGB(40, 44, 56)
	end
end

-- Включает то, что следует из выбора и решения «Авто»
local function apply()
	local value = choice == "light" or (choice == "auto" and autoLight)
	local same = value == on
	on = value
	refreshButtons()
	if same then
		return
	end
	applyShadows()
	applyNature()
	applyLobby()
	applyEffects()
	changed:Fire(on)
end

-- "auto" | "light" | "full"
function LiteMode.choice()
	return choice
end

-- Выбор без записи в профиль (проверки): LiteMode.set(true) — лёгкая, false — полная
function LiteMode.set(value)
	choice = value and "light" or "full"
	apply()
end

-- Выбор игрока. Первое нажатие уходит в профиль сразу (игрок может тут же выйти или перенестись), при быстром
-- перелистывании — не чаще раза в SAVE_GAP: сервер берёт не больше 20 настроек за 10 секунд
local ProfileClient = nil
local chosenHere = false -- выбрал сам на этом сервере: профиль, пришедший позже, выбор не отменяет
local SAVE_GAP = 0.6
local savedAt, savePending = -math.huge, false
local function send()
	savedAt = os.clock()
	ProfileClient.setSetting("graphics", choice)
end
local function save()
	if not ProfileClient or savePending then
		return -- профиля ещё нет: отправим, когда придёт; отложенная отправка возьмёт последний выбор
	end
	local left = savedAt + SAVE_GAP - os.clock()
	if left <= 0 then
		send()
		return
	end
	savePending = true
	task.delay(left, function()
		savePending = false
		send()
	end)
end
local function chooseNext()
	choice = NEXT[choice]
	chosenHere = true
	apply()
	save()
end

-- Кнопка другого окна: подпись, цвет и нажатие ведёт этот модуль. separator — между «Графика» и выбором
function LiteMode.bind(b, separator)
	bound[b] = separator or ": "
	b.Activated:Connect(chooseNext)
	refreshButtons()
end

task.spawn(function()
	if not ReplicatedStorage:WaitForChild("ProfileRemotes", 120) then
		return -- профилей на этом сервере нет: выбор живёт до выхода
	end
	ProfileClient = require(script.Parent:WaitForChild("ProfileClient"))
	ProfileClient.onChanged(function(profile, status)
		local saved = type(profile.settings) == "table" and profile.settings.graphics
		if chosenHere then
			-- выбрал раньше, чем загрузился профиль, или снимок ушёл до записи: повторяем
			if saved ~= choice and status ~= "readonly" then
				save()
			end
		elseif NEXT[saved] and saved ~= choice then
			choice = saved
			apply()
		end
	end)
end)

------------------------------------------------------------------
-- «Авто» на устройстве без сенсорного экрана: долго мало кадров — лёгкая до выхода с сервера
------------------------------------------------------------------
if not autoLight and L.AutoFps then
	local warmup, frames, seconds, slow = L.AutoWait or 20, 0, 0, 0
	local focused = true
	local conn
	-- свёрнутому окну Roblox сам режет частоту кадров: это не слабый компьютер
	UserInputService.WindowFocusReleased:Connect(function()
		focused = false
	end)
	UserInputService.WindowFocused:Connect(function()
		focused, frames, seconds, slow = true, 0, 0, 0
	end)
	conn = RunService.Heartbeat:Connect(function(dt)
		if warmup > 0 then
			warmup -= dt
			return
		end
		if not focused or on then
			frames, seconds, slow = 0, 0, 0
			return
		end
		if dt > 1 then
			return -- разовый рывок (перенос, подгрузка места)
		end
		frames += 1
		seconds += dt
		if seconds < 5 then
			return
		end
		-- отрезки по 5 секунд: один быстрый отрезок начинает счёт заново
		slow = frames / seconds < L.AutoFps and slow + seconds or 0
		frames, seconds = 0, 0
		if slow >= (L.AutoSeconds or 20) then
			conn:Disconnect()
			autoLight = true
			apply()
		end
	end)
end

local function makeButton()
	local player = Players.LocalPlayer
	local gui = Instance.new("ScreenGui")
	gui.Name = "LiteModeGui"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 5
	local b = Instance.new("TextButton")
	b.Name = "Toggle"
	-- справа посередине высоты: верхний правый угол занят списком игроков Roblox, а он перехватывает нажатия.
	-- На маленьком экране телефона справа стоят умения, поэтому кнопка слева, под панелью армии.
	b.ZIndex = 10
	local UiFit = require(script.Parent:WaitForChild("UiFit"))
	local function place()
		-- на телефоне своей кнопки нет, свободного места под неё нет: «Графика» лежит в плашке хода (DraftUI),
		-- в «Статистике» (StatsUI) и на Арене (TrialUI)
		b.Visible = not UiFit.compact(gui)
		if UiFit.compact(gui) then
			b.AnchorPoint = Vector2.zero
			b.Position = UDim2.fromOffset(8, 90)
			b.Size = UDim2.fromOffset(150, 32)
		else
			b.AnchorPoint = Vector2.new(1, 0.5)
			b.Position = UDim2.new(1, -8, 0.4, 0)
			b.Size = UDim2.fromOffset(204, 32) -- с иконкой темы слева надпись «Графика: авто (полная)» помещается целиком
		end
	end
	b.Font = Enum.Font.GothamBold
	b.TextSize = 13
	b.TextColor3 = Color3.new(1, 1, 1)
	b.BackgroundTransparency = 0.2
	b.AutoButtonColor = true
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = b
	b.Parent = gui
	LiteMode.bind(b, ": ")
	-- на компьютере то же самое делает клавиша L
	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == Enum.KeyCode.L then
			chooseNext()
		end
	end)
	gui.Parent = player:WaitForChild("PlayerGui")
	UiFit.onResize(gui, place)
	player:GetAttributeChangedSignal("MatchSide"):Connect(place)
end

task.spawn(makeButton)
applyShadows()
-- мир и свет сервер строит после запуска: если режим уже включён, гасим эффекты, когда они появятся
if on then
	applyEffects()
	task.delay(5, applyEffects)
end

return LiteMode
