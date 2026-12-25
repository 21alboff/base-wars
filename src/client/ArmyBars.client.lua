-- LocalScript "ArmyBars" -> StarterPlayerScripts.Client
-- Полоски бойцов, башен и ворот: сервер ставит их и меняет ширину рывком (BattleServer, makeHealthBar), а здесь
-- поверх серверной рисуется живая (HealthJuice): плавный спад, белый кусок, вспышка, цвет по остатку.
-- Серверная остаётся прозрачной: по её ширине BattleFX узнаёт раненых и решает, чьи полоски видны.
-- Живую полоску заводим, только когда видимую полоску ранили: сотня бойцов вдали ничего не стоит.

local CollectionService = game:GetService("CollectionService")

local HealthJuice = require(script.Parent:WaitForChild("HealthJuice"))

local bars = {} -- [BillboardGui] = { conns, juice }

local function copyOf(fill, name)
	local f = Instance.new("Frame")
	f.Name = name
	f.Size = UDim2.fromScale(1, 1)
	f.BorderSizePixel = 0
	f.Parent = fill.Parent
	return f
end

-- Живая полоска вместе со своими деталями: подложка могла остаться, а на ней они закрыли бы новую полоску
local function dropJuice(juice)
	juice:destroy()
	juice.o.trail:Destroy()
	juice.o.fill:Destroy()
	if juice.scale then
		juice.scale:Destroy()
	end
	for _, s in pairs(juice.sparks) do
		s.f:Destroy()
	end
end

-- Слушаем полоску fill. Деталь могла замениться (часть мира ушла и приехала снова): старую живую полоску
-- убираем, новая заведётся при следующем ударе, а до него видна серверная — с верным здоровьем
local function bind(gui, b, back, fill)
	if b.fill == fill then
		return
	end
	if b.sizeConn then
		b.sizeConn:Disconnect()
	end
	if b.juice then
		dropJuice(b.juice)
		b.juice = nil
	end
	b.fill, b.last = fill, fill.Size.X.Scale
	b.sizeConn = fill:GetPropertyChangedSignal("Size"):Connect(function()
		local was
		was, b.last = b.last, fill.Size.X.Scale
		if not gui.Enabled then
			return
		end
		if not b.juice then
			b.juice = HealthJuice.new({ trail = copyOf(fill, "ShownTrail"), fill = copyOf(fill, "ShownFill"), frame = back, shake = 2 })
			b.juice:snap(was)
			fill.BackgroundTransparency = 1
		end
		b.juice:set(b.last)
	end)
end

local function watch(gui)
	if bars[gui] then
		return
	end
	local b = { conns = {} }
	bars[gui] = b
	table.insert(b.conns, gui.DescendantAdded:Connect(function(d)
		if d.Name == "Fill" and d.Parent and d.Parent.Name == "Back" then
			bind(gui, b, d.Parent, d)
		end
	end))
	table.insert(b.conns, gui:GetPropertyChangedSignal("Enabled"):Connect(function()
		if b.juice and gui.Enabled then
			b.juice:snap(b.last) -- пока полоску не было видно, догонять нечего
		end
	end))
	local back = gui:FindFirstChild("Back")
	local fill = back and back:FindFirstChild("Fill")
	if fill then
		bind(gui, b, back, fill)
	end
end

local function forget(gui)
	local b = bars[gui]
	if not b then
		return
	end
	bars[gui] = nil
	for _, c in ipairs(b.conns) do
		c:Disconnect()
	end
	if b.sizeConn then
		b.sizeConn:Disconnect()
	end
	if b.juice then
		b.juice:destroy()
	end
end

CollectionService:GetInstanceAddedSignal("HealthBar"):Connect(watch)
CollectionService:GetInstanceRemovedSignal("HealthBar"):Connect(forget)
for _, gui in ipairs(CollectionService:GetTagged("HealthBar")) do
	watch(gui)
end
