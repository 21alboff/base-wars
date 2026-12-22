-- LocalScript "CreepBars" -> StarterPlayerScripts
-- Полоски здоровья над существами лагерей (замечание ilias: здоровья не видно). Стандартную полоску Roblox рисует
-- только над видимой деталью Head, а под моделью со скелетом все детали-каркас невидимы, поэтому здесь свои.
-- Чтобы полоски не засоряли карту, видны только у существ рядом с героем (Config.Graphics.CreepBars.Near) и у раненых
-- чуть дальше (Fight), не больше Max сразу; раненые важнее целых. Полоска лежит поверх модели и листвы.
-- В Коридоре испытаний (метка TrialCreep) полоски есть только у стаи (атрибут OwnBar): у одиночного босса хватает
-- большой полосы вверху экрана (TrialBoss). Пока босс просыпается (Waking), полосок нет.
-- После удара красная часть сокращается сразу, а светлый след догоняет её: видно, сколько снял удар.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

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

local function ratioOf(hum)
	return math.clamp(hum.Health / math.max(hum.MaxHealth, 1), 0, 1)
end

local function refresh(b)
	local r = ratioOf(b.hum)
	local was = b.ratio
	b.ratio = r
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
	if b.gui and b.shown ~= on then
		b.gui.Enabled = on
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
