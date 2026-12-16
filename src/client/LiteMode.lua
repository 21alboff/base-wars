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
	on = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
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
local shadowsBefore = Lighting.GlobalShadows
local function applyShadows()
	if on and L.Shadows == false then
		Lighting.GlobalShadows = false
	else
		Lighting.GlobalShadows = shadowsBefore
	end
end

------------------------------------------------------------------
-- Мелкая трава, цветы и камыш: прячутся у этого игрока (детали остаются на сервере)
------------------------------------------------------------------
local small = {} -- список мелких деталей природы
local smallSet = {}
local natureConn = nil

local function isSmall(p)
	local limit = L.HideSmallNature or 0
	local s = p.Size
	return limit > 0 and math.max(s.X, s.Y, s.Z) < limit
end

local function addNature(d)
	if d:IsA("BasePart") and not smallSet[d] and isSmall(d) then
		smallSet[d] = true
		table.insert(small, d)
		if on then
			d.LocalTransparencyModifier = 1
		end
	end
end

-- Природа большая (тысячи деталей), поэтому проход разбит на куски, чтобы не было рывка
local function applyNature()
	local hide = on and 1 or 0
	task.spawn(function()
		for i, p in ipairs(small) do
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
	table.clear(smallSet)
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
	-- справа посередине высоты: верхний правый угол занят списком игроков Roblox, а он перехватывает нажатия
	b.AnchorPoint = Vector2.new(1, 0.5)
	b.Position = UDim2.new(1, -8, 0.4, 0)
	b.Size = UDim2.fromOffset(170, 30)
	b.ZIndex = 10
	b.Font = Enum.Font.GothamBold
	b.TextSize = 14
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
end

task.spawn(makeButton)
applyShadows()

return LiteMode
