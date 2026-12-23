-- ModuleScript "LiteMode" -> StarterPlayerScripts.Client
-- Режим «Лёгкая графика» для слабых телефонов. Всё меняется только у этого игрока, на бой и на других не влияет:
-- меньше бойцов полной моделью (дальние становятся простыми фигурками), короче дальность анимаций,
-- меньше обломков и искр, без теней, без мелкой травы и падающих листьев.
-- На телефоне и планшете включается сам; кнопка «Графика» у правого края экрана (на компьютере ещё клавиша L)
-- переключает режим.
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

local on = false
if L.AutoOnTouch ~= false then
	-- сенсорный экран — телефон или планшет, даже если к нему подключены мышь и клавиатура
	on = UserInputService.TouchEnabled == true
end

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
local button = nil

local function refreshButton()
	if button then
		local key = UserInputService.KeyboardEnabled and " (L)" or ""
		button.Text = (on and "Графика: лёгкая" or "Графика: полная") .. key
		button.BackgroundColor3 = on and Color3.fromRGB(46, 110, 64) or Color3.fromRGB(40, 44, 56)
	end
end

function LiteMode.set(value)
	value = value and true or false
	if value == on then
		return
	end
	on = value
	applyShadows()
	applyNature()
	applyLobby()
	applyEffects()
	refreshButton()
	changed:Fire(on)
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
		-- на телефоне своей кнопки нет: в лобби место занято карточками рас, в матче «Графика» лежит
		-- в раскрытой плашке хода (DraftUI); лёгкий режим на телефоне и так включается сам
		b.Visible = not UiFit.compact(gui)
		if UiFit.compact(gui) then
			b.AnchorPoint = Vector2.zero
			b.Position = UDim2.fromOffset(8, 90)
			b.Size = UDim2.fromOffset(150, 32)
		else
			b.AnchorPoint = Vector2.new(1, 0.5)
			b.Position = UDim2.new(1, -8, 0.4, 0)
			b.Size = UDim2.fromOffset(204, 32) -- с иконкой темы слева надпись «Графика: полная (L)» помещается целиком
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
	b.Activated:Connect(function()
		LiteMode.set(not on)
	end)
	-- на компьютере то же самое делает клавиша L
	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == Enum.KeyCode.L then
			LiteMode.set(not on)
		end
	end)
	button = b
	refreshButton()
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
