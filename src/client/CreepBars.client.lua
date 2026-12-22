-- LocalScript "CreepBars" -> StarterPlayerScripts
-- Полоски здоровья над существами лагерей (замечание ilias: здоровья не видно). Стандартную полоску Roblox рисует
-- только над видимой деталью Head, а под моделью со скелетом все детали-каркас невидимы, поэтому здесь свои.
-- Чтобы полоски не засоряли карту, видны только у существ рядом с героем (Config.Graphics.CreepBars.Near) и у раненых
-- чуть дальше (Fight), не больше Max сразу; раненые важнее целых. Полоска лежит поверх модели и листвы.
-- В Коридоре испытаний (метка TrialCreep) полоски есть только у стаи (атрибут OwnBar): у одиночного босса хватает
-- большой полосы вверху экрана (TrialBoss). Пока босс просыпается (Waking), полосок нет.
-- Вблизи макушка вожака уходит за верхнюю плашку боя или за край экрана, и его полоска с именем там не видна.
-- Тогда имя и здоровье стоят строкой под плашкой (место даёт UiFit.slotPlace), а полоска над головой спрятана.
-- После удара красная часть сокращается сразу, а светлый след догоняет её: видно, сколько снял удар.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local GuiService = game:GetService("GuiService")

local UiFit = require(script.Parent:WaitForChild("UiFit"))
local LiteMode = require(script.Parent:WaitForChild("LiteMode"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local DEFAULT = { Near = 38, Fight = 75, Max = 6 }
local STEP = 0.15
local KEEP = 1.15 -- уже показанной полоске даём запас расстояния, чтобы на границе она не мигала
local TRAIL_WAIT, TRAIL_TIME = 0.25, 0.35

local INK = Color3.fromRGB(11, 12, 18)
local TRACK = Color3.fromRGB(38, 30, 36)
local RED, TRAIL = Color3.fromRGB(232, 66, 54), Color3.fromRGB(255, 226, 170)

local bars = {} -- [модель] = { model, hum, root, conns, gui, back, fill, trail, label, ratio, big, shown }

local function corner(parent, r)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r)
	c.Parent = parent
end

local function box(parent, color, z)
	local f = Instance.new("Frame")
	f.Size = UDim2.fromScale(1, 1)
	f.BackgroundColor3 = color
	f.BorderSizePixel = 0
	f.ZIndex = z
	f.Parent = parent
	corner(f, 3)
	return f
end

-- Размеры в пикселях: { ширина, толщина полоски, высота имени }. Имя только у великанов и вожака.
local function sizes(big)
	if UiFit.compact() then
		return big and 108 or 72, big and 12 or 10, big and 13 or 0
	end
	return big and 140 or 88, big and 13 or 10, big and 17 or 0
end

local function layout(b)
	local w, h, name = sizes(b.big)
	b.gui.Size = UDim2.fromOffset(w, h + name)
	b.back.Size = UDim2.new(1, 0, 0, h)
	b.back.Position = UDim2.fromOffset(0, name)
	if b.label then
		b.label.Size = UDim2.new(1, 0, 0, name)
	end
end

-- Высота над корнем: сервер пишет макушку в атрибут Top и обновляет его, когда на существо надета модель
local function raise(b)
	b.gui.StudsOffsetWorldSpace = Vector3.new(0, (b.model:GetAttribute("Top") or b.root.Size.Y / 2 + 1) + 0.6, 0)
end

local function build(b)
	local gui = Instance.new("BillboardGui")
	b.gui = gui
	gui.Name = "CreepBar"
	gui:SetAttribute("NoTheme", true)
	gui.ResetOnSpawn = false
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.Enabled = false
	gui.Adornee = b.root
	raise(b)
	gui.SizeOffset = Vector2.new(0, 0.5) -- низ полоски стоит над макушкой на любом расстоянии
	b.back = box(gui, INK, 1)
	local inner = box(b.back, TRACK, 2)
	inner.Position = UDim2.fromOffset(2, 2)
	inner.Size = UDim2.new(1, -4, 1, -4)
	b.trail = box(inner, TRAIL, 3)
	b.fill = box(inner, RED, 4)
	if b.big then
		local t = Instance.new("TextLabel")
		t.BackgroundTransparency = 1
		t.Text = b.hum.DisplayName
		t.TextColor3 = Color3.new(1, 1, 1)
		t.TextStrokeColor3 = INK
		t.TextStrokeTransparency = 0.2
		t.Font = Enum.Font.GothamBold
		t.TextScaled = true
		t.Parent = gui
		b.label = t
	end
	layout(b)
	gui.Parent = playerGui
end

------------------------------------------------------------------
-- Строка вожака под верхней плашкой боя
------------------------------------------------------------------
local HEADER_HALF = 310 + 70 -- половина плашки компьютера и половина широкой полоски
local DOCK_NAME, DOCK_BAR = 18, 14
local dock = nil -- { gui, row, name, num, fill, trail }
local docked = nil -- чья строка на экране

local function buildDock()
	local gui = Instance.new("ScreenGui")
	gui.Name = "BossRow"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 1 -- под окном выбора бойца (BattleUI 2)
	gui:SetAttribute("NoTheme", true)
	local row = Instance.new("Frame")
	row.Name = "Row"
	row.BackgroundColor3 = INK
	row.BackgroundTransparency = 0.2
	row.BorderSizePixel = 0
	row.Visible = false
	row.Parent = gui
	corner(row, 8)
	local function text(name, align)
		local t = Instance.new("TextLabel")
		t.Name = name
		t.BackgroundTransparency = 1
		t.Position = UDim2.fromOffset(8, 2)
		t.Size = UDim2.new(1, -16, 0, DOCK_NAME)
		t.TextColor3 = Color3.new(1, 1, 1)
		t.TextStrokeColor3 = INK
		t.TextStrokeTransparency = 0.4
		t.Font = Enum.Font.GothamBold
		t.TextSize = 14
		t.TextXAlignment = align
		t.Text = ""
		t.Parent = row
		return t
	end
	local track = box(row, TRACK, 2)
	track.Position = UDim2.fromOffset(8, DOCK_NAME + 3)
	track.Size = UDim2.new(1, -16, 0, DOCK_BAR)
	dock = {
		gui = gui, row = row, trail = box(track, TRAIL, 3), fill = box(track, RED, 4),
		name = text("BossName", Enum.TextXAlignment.Left), num = text("BossHealth", Enum.TextXAlignment.Right),
	}
	gui.Parent = playerGui
end

local function fillDock(b, instant)
	local r = b.ratio
	dock.name.Text = b.hum.DisplayName
	dock.num.Text = string.format("%d / %d", math.ceil(b.hum.Health), math.ceil(b.hum.MaxHealth))
	dock.fill.Size = UDim2.fromScale(r, 1)
	dock.fill.Visible = r > 0
	if instant or r >= dock.trail.Size.X.Scale then
		dock.trail.Size = UDim2.fromScale(r, 1)
	else
		TweenService:Create(dock.trail, TweenInfo.new(TRAIL_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, false, TRAIL_WAIT),
			{ Size = UDim2.fromScale(r, 1) }):Play()
	end
end

-- Закрыта ли полоска над головой: выше края экрана, за спиной у камеры или под плашкой и строками боя.
-- Уже показанной строке даём запас, чтобы на границе она не мигала.
local function covered(b)
	local camera = workspace.CurrentCamera
	if not camera then
		return false
	end
	local top = (b.model:GetAttribute("Top") or b.root.Size.Y / 2 + 1) + 0.6
	local p = camera:WorldToViewportPoint(b.root.Position + Vector3.new(0, top, 0))
	local inset = GuiService:GetGuiInset().Y
	local _, h, name = sizes(true)
	local y = p.Y - h - name - inset -- верх полоски в координатах экрана без полосы Roblox
	local spare = docked == b and 14 or 0
	if p.Z <= 0 or y < spare then
		return true
	end
	if y >= (UiFit.slotPlace(dock.gui)) + spare then
		return false
	end
	-- на телефоне сверху заняты карта, плашка и кнопки почти во всю ширину
	return UiFit.compact(dock.gui) or math.abs(p.X - camera.ViewportSize.X / 2) < HEADER_HALF + spare
end

local function placeDock()
	local height = DOCK_NAME + DOCK_BAR + 9
	UiFit.setSlot("boss", docked and height or nil)
	dock.row.Visible = docked ~= nil
	if docked then
		local y, x, w = UiFit.slotPlace(dock.gui, "boss")
		dock.row.AnchorPoint = Vector2.new(x and 0 or 0.5, 0)
		dock.row.Position = x and UDim2.fromOffset(x, y) or UDim2.new(0.5, 0, 0, y)
		dock.row.Size = UDim2.fromOffset(w or 360, height)
	end
end

local function ratioOf(hum)
	return math.clamp(hum.Health / math.max(hum.MaxHealth, 1), 0, 1)
end

local function refresh(b)
	local r = ratioOf(b.hum)
	local was = b.ratio
	b.ratio = r
	if docked == b then
		fillDock(b)
	end
	if not b.gui then
		return
	end
	b.fill.Size = UDim2.fromScale(r, 1)
	b.fill.Visible = r > 0
	if r < was and b.shown then
		TweenService:Create(b.trail, TweenInfo.new(TRAIL_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, false, TRAIL_WAIT),
			{ Size = UDim2.fromScale(r, 1) }):Play()
	elseif r > was or not b.shown then
		b.trail.Size = UDim2.fromScale(r, 1) -- лечится или полоски не было видно: догонять нечего
	end
end

local function show(b, on)
	if on and not b.gui then
		build(b)
		b.ratio = ratioOf(b.hum)
		b.trail.Size = UDim2.fromScale(b.ratio, 1)
		refresh(b)
	end
	if b.gui then
		local over = on and docked ~= b
		if b.gui.Enabled ~= over then
			b.gui.Enabled = over
		end
	end
	b.shown = on
end

-- Мир подгружается частями: Humanoid и корень существа могут прийти позже модели, уйти и вернуться.
-- Поэтому их ищем при каждом обходе, а подписываемся один раз на каждый Humanoid.
local function ready(b)
	local hum = b.hum
	if not hum or hum.Parent ~= b.model then
		hum = b.model:FindFirstChildOfClass("Humanoid")
		if not hum then
			return false
		end
		for _, c in ipairs(b.conns) do
			c:Disconnect()
		end
		b.hum, b.ratio = hum, ratioOf(hum)
		b.conns = {
			hum.HealthChanged:Connect(function()
				refresh(b)
			end),
			hum:GetPropertyChangedSignal("MaxHealth"):Connect(function()
				refresh(b)
			end),
			b.model:GetAttributeChangedSignal("Top"):Connect(function()
				if b.gui then
					raise(b)
				end
			end),
		}
		refresh(b)
	end
	if not b.root or b.root.Parent ~= b.model then
		b.root = b.model:FindFirstChild("HumanoidRootPart")
		if b.gui and b.root then
			b.gui.Adornee = b.root
		end
	end
	return b.root ~= nil
end

local function track(model)
	if not bars[model] and model:IsA("Model") and (model:GetAttribute("Creep") or model:GetAttribute("TrialMonster")) == true then
		bars[model] = { model = model, conns = {}, ratio = 1, shown = false, big = model:GetAttribute("BigBar") == true }
	end
end

local function untrack(model)
	local b = bars[model]
	if not b then
		return
	end
	bars[model] = nil
	for _, c in ipairs(b.conns) do
		c:Disconnect()
	end
	if docked == b then
		docked = nil
		placeDock()
	end
	if b.gui then
		b.gui:Destroy()
	end
end

local list = {}
local compact = UiFit.compact()
local function step()
	if UiFit.compact() ~= compact then -- окно сменило размер: телефонные размеры полосок или обычные
		compact = not compact
		for _, b in pairs(bars) do
			if b.gui then
				layout(b)
			end
		end
	end
	local set = LiteMode.get("CreepBars", DEFAULT)
	local character = player.Character
	local hero = character and character:FindFirstChild("HumanoidRootPart")
	table.clear(list)
	for _, b in pairs(bars) do
		b.want = false
		-- павший лопается: полоска уходит вместе с ним
		if hero and ready(b) and b.hum.Health > 0 and b.model:GetAttribute("DieAt") == nil
			and (b.model:GetAttribute("Creep") or b.model:GetAttribute("OwnBar") and not b.model:GetAttribute("Waking")) then
			local d = (b.root.Position - hero.Position).Magnitude
			local hurt = b.ratio < 0.999
			if d <= (hurt and set.Fight or set.Near) * (b.shown and KEEP or 1) then
				b.order = d - (hurt and 1000 or 0)
				table.insert(list, b)
			end
		end
	end
	table.sort(list, function(x, y)
		return x.order < y.order
	end)
	for i = 1, math.min(#list, set.Max) do
		list[i].want = true
	end
	-- ближайший (раненый раньше) вожак матча, чью полоску закрыла плашка. В Коридоре плашки боя нет.
	local boss = nil
	for i = 1, math.min(#list, set.Max) do
		local b = list[i]
		if b.big and b.model:GetAttribute("Creep") then
			if not dock then
				buildDock()
			end
			if covered(b) then
				boss = b
				break
			end
		end
	end
	if boss ~= docked then
		docked = boss
		if boss then
			fillDock(boss, true)
		end
	end
	if dock then
		placeDock()
	end
	for _, b in pairs(bars) do
		show(b, b.want)
	end
end

local function watch(folder)
	folder.ChildAdded:Connect(track)
	folder.ChildRemoved:Connect(untrack)
	for _, m in ipairs(folder:GetChildren()) do
		track(m)
	end
end

CollectionService:GetInstanceAddedSignal("TrialCreep"):Connect(track)
CollectionService:GetInstanceRemovedSignal("TrialCreep"):Connect(untrack)
for _, m in ipairs(CollectionService:GetTagged("TrialCreep")) do
	track(m)
end

local folder = workspace:WaitForChild("Creeps", 120)
if not folder then
	return
end
watch(folder)
workspace.ChildAdded:Connect(function(c)
	if c.Name == "Creeps" and c:IsA("Folder") and c ~= folder then
		folder = c
		watch(c)
	end
end)

while true do
	step()
	task.wait(STEP)
end
