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

local function watch(gui)
	if bars[gui] then
		return
	end
	local b = { conns = {} }
	bars[gui] = b
	local back = gui:WaitForChild("Back", 10)
	local fill = back and back:WaitForChild("Fill", 10)
	if not fill or bars[gui] ~= b then
		return
	end
	local last = fill.Size.X.Scale
	table.insert(b.conns, fill:GetPropertyChangedSignal("Size"):Connect(function()
		local was
		was, last = last, fill.Size.X.Scale
		if not gui.Enabled then
			return
		end
		if not b.juice then
			b.juice = HealthJuice.new({ trail = copyOf(fill, "ShownTrail"), fill = copyOf(fill, "ShownFill"), frame = back, shake = 2 })
			b.juice:snap(was)
			fill.BackgroundTransparency = 1
		end
		b.juice:set(last)
	end))
	table.insert(b.conns, gui:GetPropertyChangedSignal("Enabled"):Connect(function()
		if b.juice and gui.Enabled then
			b.juice:snap(last) -- пока полоску не было видно, догонять нечего
		end
	end))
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
	if b.juice then
		b.juice:destroy()
	end
end

CollectionService:GetInstanceAddedSignal("HealthBar"):Connect(watch)
CollectionService:GetInstanceRemovedSignal("HealthBar"):Connect(forget)
for _, gui in ipairs(CollectionService:GetTagged("HealthBar")) do
	task.spawn(watch, gui)
end
