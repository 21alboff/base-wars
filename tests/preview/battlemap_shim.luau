-- Заглушка 2D-интерфейса Roblox для превью мини-карты (tests/preview/battlemap.py склеивает её с
-- src/client/BattleMap.client.lua и сценарием). Считает настоящие пиксельные рамки элементов
-- по UDim2 и AnchorPoint, как Roblox, и печатает их; картинку рисует Python.
-- Переменные сценария задаёт battlemap.py: SCREEN_W, SCREEN_H, TOUCH, SIDE, BIG.

local Config = require("../../src/shared/Config")
local ArmyPowerReal = require("../../src/shared/ArmyPower")
local BattleSimReal = require("../../src/shared/BattleSim")
local ArmyReal = require("../../src/shared/Army")
local UiFitReal, ThemeReal, OneWindowReal, CoreCornerReal = nil, nil, nil, nil -- грузятся после того, как готов Instance

------------------------------------------------------------------
-- Типы данных
------------------------------------------------------------------
local Vector2 = {}
Vector2.__index = Vector2
function Vector2.new(x, y)
	return setmetatable({ X = x or 0, Y = y or 0 }, Vector2)
end
Vector2.zero = Vector2.new(0, 0)
Vector2.__sub = function(a, b)
	return Vector2.new(a.X - b.X, a.Y - b.Y)
end
Vector2.__add = function(a, b)
	return Vector2.new(a.X + b.X, a.Y + b.Y)
end
Vector2.__eq = function(a, b)
	return a.X == b.X and a.Y == b.Y
end

local Vector3 = {}
function Vector3.new(x, y, z)
	return { X = x or 0, Y = y or 0, Z = z or 0 }
end

local UDim = {}
function UDim.new(s, o)
	return { Scale = s or 0, Offset = o or 0 }
end
local UDim2mt = {}
UDim2mt.__index = UDim2mt
UDim2mt.__eq = function(a, b)
	return a.X.Scale == b.X.Scale and a.X.Offset == b.X.Offset and a.Y.Scale == b.Y.Scale and a.Y.Offset == b.Y.Offset
end
UDim2mt.__add = function(a, b)
	return setmetatable({ X = UDim.new(a.X.Scale + b.X.Scale, a.X.Offset + b.X.Offset), Y = UDim.new(a.Y.Scale + b.Y.Scale, a.Y.Offset + b.Y.Offset) }, UDim2mt)
end
local UDim2 = {}
function UDim2.new(xs, xo, ys, yo)
	return setmetatable({ X = UDim.new(xs, xo), Y = UDim.new(ys, yo) }, UDim2mt)
end
function UDim2.fromScale(x, y)
	return UDim2.new(x, 0, y, 0)
end
function UDim2.fromOffset(x, y)
	return UDim2.new(0, x, 0, y)
end

local Color3 = {}
function Color3.new(r, g, b)
	return { R = r, G = g, B = b }
end
function Color3.fromRGB(r, g, b)
	return Color3.new(r / 255, g / 255, b / 255)
end
function Color3.fromHSV(h, s, v)
	local function ch(n)
		local k = (n + h * 6) % 6
		return v - v * s * math.max(0, math.min(k, 4 - k, 1))
	end
	return Color3.new(ch(5), ch(3), ch(1))
end
local function fontOf(family, weight)
	return { Family = family, Weight = weight }
end
local Font = { new = fontOf, from = fontOf, fromEnum = fontOf }
local TweenInfo = { new = function(...)
	return { ... }
end }

local Enum = setmetatable({}, {
	__index = function(_, cat)
		return setmetatable({}, {
			__index = function(_, item)
				return cat .. "." .. item
			end,
		})
	end,
})

------------------------------------------------------------------
-- Сигналы и экземпляры
------------------------------------------------------------------
local function Signal()
	local s = { fns = {} }
	function s:Connect(fn)
		table.insert(self.fns, fn)
		return { Disconnect = function() end }
	end
	function s:Fire(...)
		for _, fn in ipairs(self.fns) do
			fn(...)
		end
	end
	return s
end

local all = {}
local SCREEN = Vector2.new(SCREEN_W, SCREEN_H)
local INSET = 36 -- верхняя полоса Roblox: ScreenGui с IgnoreGuiInset = false начинается ниже неё

local Inst = {}
local function new(class, name)
	local o = {
		ClassName = class,
		Name = name or class,
		_children = {},
		_props = {},
		_signals = {},
		_attrs = {},
	}
	o._props.Visible = true
	o._props.Position = UDim2.new(0, 0, 0, 0)
	o._props.Size = UDim2.new(0, 0, 0, 0)
	o._props.AnchorPoint = Vector2.zero
	o._props.Rotation = 0
	o._props.ZIndex = 1
	o._props.BackgroundTransparency = 0
	o._props.BackgroundColor3 = Color3.new(0.6, 0.6, 0.6)
	o._props.Enabled = true
	o._props.TextTransparency = 0
	o._props.IgnoreGuiInset = false
	o._props.DisplayOrder = 0
	o._order = #all + 1
	table.insert(all, o)
	return setmetatable(o, Inst)
end

local function absOf(o)
	if o.ClassName == "ScreenGui" then
		local top = o._props.IgnoreGuiInset and 0 or INSET
		return Vector2.new(0, top), Vector2.new(SCREEN.X, SCREEN.Y - top)
	end
	local parent = rawget(o, "_parent")
	if not parent or parent.ClassName == "Folder" and not rawget(parent, "_parent") then
		return Vector2.zero, Vector2.zero
	end
	local pp, ps
	if parent.ClassName == "Folder" then
		local p2 = parent
		while p2 and p2.ClassName == "Folder" do
			p2 = rawget(p2, "_parent")
		end
		if not p2 then
			return Vector2.zero, Vector2.zero
		end
		pp, ps = absOf(p2)
	else
		pp, ps = absOf(parent)
	end
	local P, S, A = o._props.Position, o._props.Size, o._props.AnchorPoint
	local sx = S.X.Scale * ps.X + S.X.Offset
	local sy = S.Y.Scale * ps.Y + S.Y.Offset
	-- UIScale уменьшает элемент вокруг точки привязки
	for _, c in ipairs(o._children) do
		if c.ClassName == "UIScale" then
			sx *= c._props.Scale or 1
			sy *= c._props.Scale or 1
		end
	end
	local px = pp.X + P.X.Scale * ps.X + P.X.Offset - A.X * sx
	local py = pp.Y + P.Y.Scale * ps.Y + P.Y.Offset - A.Y * sy
	return Vector2.new(px, py), Vector2.new(sx, sy)
end

Inst.__index = function(o, k)
	if k == "AbsoluteSize" then
		local _, s = absOf(o)
		return s
	elseif k == "AbsolutePosition" then
		local p = absOf(o)
		return p
	elseif k == "Parent" then
		return rawget(o, "_parent")
	end
	local v = rawget(o, "_props")[k]
	if v ~= nil then
		return v
	end
	if k == "MouseButton1Click" or k == "Activated" or k == "OnClientEvent" or k == "Changed" or k == "Event" then
		o._signals[k] = o._signals[k] or Signal()
		return o._signals[k]
	end
	return Inst[k]
end
Inst.__newindex = function(o, k, v)
	if k == "Parent" then
		local old = rawget(o, "_parent")
		if old then
			for i, c in ipairs(old._children) do
				if c == o then
					table.remove(old._children, i)
					break
				end
			end
		end
		rawset(o, "_parent", v)
		if v then
			table.insert(v._children, o)
		end
		return
	end
	o._props[k] = v
end
function Inst:GetPropertyChangedSignal(_)
	return Signal()
end
function Inst:FindFirstChild(name)
	for _, c in ipairs(self._children) do
		if c.Name == name then
			return c
		end
	end
	return nil
end
function Inst:FindFirstChildOfClass(class)
	for _, c in ipairs(self._children) do
		if c.ClassName == class then
			return c
		end
	end
	return nil
end
function Inst:Fire(...) -- BindableEvent
	local sig = rawget(self, "_signals").Event
	if sig then
		sig:Fire(...)
	end
end
function Inst:FireServer() end
function Inst:FindFirstAncestorOfClass(class)
	local p = rawget(self, "_parent")
	while p and p.ClassName ~= class do
		p = rawget(p, "_parent")
	end
	return p
end
function Inst:WaitForChild(name)
	local c = self:FindFirstChild(name)
	assert(c, "нет " .. name)
	return c
end
function Inst:GetChildren()
	return table.clone(self._children)
end
function Inst:ClearAllChildren()
	for _, c in ipairs(table.clone(self._children)) do
		c.Parent = nil
	end
end
function Inst:Destroy()
	self.Parent = nil
end
function Inst:GetAttribute(k)
	return self._attrs[k]
end
function Inst:SetAttribute(k, v)
	local changed = self._attrs[k] ~= v
	self._attrs[k] = v
	local signal = (rawget(self, "_attrSignals") or {})[k]
	if changed and signal then
		signal:Fire()
	end
end
function Inst:GetAttributeChangedSignal(k)
	local all = rawget(self, "_attrSignals")
	if not all then
		all = {}
		rawset(self, "_attrSignals", all)
	end
	all[k] = all[k] or Signal()
	return all[k]
end
function Inst:IsA(c)
	return self.ClassName == c
end

local function typeof(v)
	local mt = type(v) == "table" and getmetatable(v)
	if mt == Vector2 then
		return "Vector2"
	elseif mt == Inst then
		return "Instance"
	elseif mt == UDim2mt then
		return "UDim2"
	end
	return type(v)
end

local Instance = {}
function Instance.new(class, parent)
	local o = new(class)
	if parent then
		o.Parent = parent
	end
	return o
end

------------------------------------------------------------------
-- Мир клиента
------------------------------------------------------------------
local playerGui = new("PlayerGui", "PlayerGui")
local player = new("Player", "Player")
playerGui.Parent = player
player.Character = nil

local replicated = new("ReplicatedStorage", "ReplicatedStorage")
local sharedFolder = new("Folder", "Shared")
sharedFolder.Parent = replicated
local MODULES = {}
for _, name in ipairs({ "Config", "ArmyPower", "BattleSim" }) do
	local m = new("ModuleScript", name)
	m.Parent = sharedFolder
	MODULES[m] = name
end
local remotes = new("Folder", "BattleRemotes")
remotes.Parent = replicated
local StateEvent = new("RemoteEvent", "State")
StateEvent.Parent = remotes
local IntelEvent = new("RemoteEvent", "Intel")
IntelEvent.Parent = remotes

local clientFolder = new("Folder", "Client")
local uiFitModule = new("ModuleScript", "UiFit")
uiFitModule.Parent = clientFolder
MODULES[uiFitModule] = "UiFit"
local themeModule = new("ModuleScript", "Theme")
themeModule.Parent = clientFolder
MODULES[themeModule] = "Theme"
local oneWindowModule = new("ModuleScript", "OneWindow")
oneWindowModule.Parent = clientFolder
MODULES[oneWindowModule] = "OneWindow"
local coreCornerModule = new("ModuleScript", "CoreCorner")
coreCornerModule.Parent = clientFolder
MODULES[coreCornerModule] = "CoreCorner"
local script = new("LocalScript", "BattleMap")
script.Parent = clientFolder

local UIS = { TouchEnabled = TOUCH, KeyboardEnabled = not TOUCH, MouseEnabled = not TOUCH, InputBegan = Signal() }
local services = {
	Players = { LocalPlayer = player },
	ReplicatedStorage = replicated,
	UserInputService = UIS,
	RunService = { Heartbeat = Signal() },
	ProximityPromptService = { PromptTriggered = Signal() }, -- лавка торговца открывает «Коллекцию»
	GuiService = { GetGuiInset = function()
		return Vector2.new(0, INSET)
	end },
}
local game = {}
function game:GetService(name)
	return services[name]
end
local workspace = { CurrentCamera = { ViewportSize = SCREEN }, GetServerTimeNow = function() return 0 end }

local fakeClock = 0
local os = { clock = function()
	return fakeClock
end, time = os.time }
local task = {
	defer = function(fn, ...)
		fn(...)
	end,
	delay = function() end,
	spawn = function(fn, ...)
		fn(...)
	end,
	wait = function() end,
}

local realRequire = require
local function require(x)
	local name = MODULES[x]
	if name == "Config" then
		return Config
	elseif name == "ArmyPower" then
		return ArmyPowerReal
	elseif name == "BattleSim" then
		return BattleSimReal
	elseif name == "UiFit" then
		return UiFitReal
	elseif name == "Theme" then
		return ThemeReal
	elseif name == "CoreCorner" then
		return CoreCornerReal
	elseif name == "OneWindow" then
		return OneWindowReal
	end
	error("неизвестный модуль")
end
