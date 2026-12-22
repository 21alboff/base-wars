-- Маленькая заглушка Roblox для проверок интерфейса без Studio (tests/theme.py склеивает её с модулем).
-- Есть: Color3 (с ToHSV), ColorSequence, UDim, UDim2, Vector2, Enum, Font, TweenInfo, game:GetService,
-- Instance.new с атрибутами, детьми, IsA и сигналами смены свойств. Твины применяются сразу.

local Color3 = {}
Color3.__index = Color3
Color3.__eq = function(a, b)
	return math.abs(a.R - b.R) < 1e-6 and math.abs(a.G - b.G) < 1e-6 and math.abs(a.B - b.B) < 1e-6
end
function Color3.new(r, g, b)
	return setmetatable({ R = r or 0, G = g or 0, B = b or 0 }, Color3)
end
function Color3.fromRGB(r, g, b)
	return Color3.new(r / 255, g / 255, b / 255)
end
function Color3.fromHSV(h, s, v)
	local i = math.floor(h * 6)
	local f = h * 6 - i
	local p, q, t = v * (1 - s), v * (1 - f * s), v * (1 - (1 - f) * s)
	i = i % 6
	if i == 0 then
		return Color3.new(v, t, p)
	elseif i == 1 then
		return Color3.new(q, v, p)
	elseif i == 2 then
		return Color3.new(p, v, t)
	elseif i == 3 then
		return Color3.new(p, q, v)
	elseif i == 4 then
		return Color3.new(t, p, v)
	end
	return Color3.new(v, p, q)
end
function Color3:ToHSV()
	local r, g, b = self.R, self.G, self.B
	local mx, mn = math.max(r, g, b), math.min(r, g, b)
	local d = mx - mn
	local h = 0
	if d > 0 then
		if mx == r then
			h = ((g - b) / d) % 6
		elseif mx == g then
			h = (b - r) / d + 2
		else
			h = (r - g) / d + 4
		end
		h /= 6
	end
	return h, mx > 0 and d / mx or 0, mx
end

local ColorSequence = {}
function ColorSequence.new(a, b)
	return { a = a, b = b or a }
end
local ColorSequenceKeypoint = {}
function ColorSequenceKeypoint.new(t, c)
	return { Time = t, Value = c }
end
local NumberSequence = {}
function NumberSequence.new(a, b)
	return { a = a, b = b or a }
end
local NumberSequenceKeypoint = {}
function NumberSequenceKeypoint.new(t, v)
	return { Time = t, Value = v }
end
local UDim = {}
function UDim.new(s, o)
	return { Scale = s or 0, Offset = o or 0 }
end
local UDim2 = {}
function UDim2.new(xs, xo, ys, yo)
	return { X = UDim.new(xs, xo), Y = UDim.new(ys, yo) }
end
function UDim2.fromOffset(x, y)
	return UDim2.new(0, x, 0, y)
end
function UDim2.fromScale(x, y)
	return UDim2.new(x, 0, y, 0)
end
local Vector2 = {}
function Vector2.new(x, y)
	return { X = x or 0, Y = y or 0 }
end

local function enumGroup(names)
	local g = {}
	for _, n in ipairs(names) do
		g[n] = { Name = n }
	end
	return g
end
local Enum = {
	Font = enumGroup({ "Gotham", "GothamBold", "GothamBlack", "GothamMedium", "Merriweather", "SourceSansBold" }),
	FontWeight = enumGroup({ "Medium", "Bold", "Heavy" }),
	ApplyStrokeMode = enumGroup({ "Border", "Contextual" }),
	EasingStyle = enumGroup({ "Quad" }),
	EasingDirection = enumGroup({ "Out" }),
	UserInputType = enumGroup({ "Touch" }),
	ZIndexBehavior = enumGroup({ "Sibling", "Global" }),
	TextXAlignment = enumGroup({ "Left", "Center", "Right" }),
	ScaleType = enumGroup({ "Stretch", "Slice", "Fit" }),
}
local Rect = {}
function Rect.new(a, b, c, d)
	return { Min = Vector2.new(a, b), Max = Vector2.new(c, d) }
end
local Font = {}
function Font.new(family, weight)
	return { Family = family, Weight = weight }
end
function Font.fromEnum(e)
	return { Family = "rbxasset://fonts/families/" .. e.Name .. ".json" }
end
local TweenInfo = {}
function TweenInfo.new()
	return {}
end

local GUI_CLASSES = {
	Frame = { "GuiObject" },
	ScrollingFrame = { "GuiObject" },
	TextLabel = { "GuiObject" },
	TextButton = { "GuiObject", "GuiButton" },
	ImageButton = { "GuiObject", "GuiButton" },
	ImageLabel = { "GuiObject" },
	TextBox = { "GuiObject" },
	ScreenGui = {},
	UICorner = {},
	UIStroke = {},
	UIGradient = {},
	UIListLayout = {},
	UIScale = {},
}

local Instance = {}
local Obj = {}
local function signal()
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
Obj.__index = function(self, k)
	local method = rawget(Obj, k)
	if method then
		return method
	end
	local props = rawget(self, "_props")
	if k == "Parent" then
		return rawget(self, "_parent")
	end
	return props[k]
end
Obj.__newindex = function(self, k, v)
	if k == "Parent" then
		local old = rawget(self, "_parent")
		if old then
			local list = rawget(old, "_children")
			for i, c in ipairs(list) do
				if c == self then
					table.remove(list, i)
					break
				end
			end
		end
		rawset(self, "_parent", v)
		if v then
			table.insert(rawget(v, "_children"), self)
			local added = rawget(v, "ChildAdded")
			if added then
				added:Fire(self)
			end
		end
		return
	end
	local props = rawget(self, "_props")
	props[k] = v
	local writes = rawget(self, "_writes")
	writes[k] = (writes[k] or 0) + 1
	if k == "Font" then
		props.FontFace = Font.fromEnum(v)
	end
	local sig = rawget(self, "_signals")[k]
	if sig then
		sig:Fire()
	end
end
function Obj:IsA(class)
	if self.ClassName == class then
		return true
	end
	for _, base in ipairs(GUI_CLASSES[self.ClassName] or {}) do
		if base == class then
			return true
		end
	end
	return false
end
function Obj:GetAttribute(k)
	return rawget(self, "_attrs")[k]
end
function Obj:SetAttribute(k, v)
	rawget(self, "_attrs")[k] = v
	for _, fn in ipairs(rawget(self, "_attrSignals") and rawget(self, "_attrSignals")[k] or {}) do
		fn()
	end
end
function Obj:GetAttributeChangedSignal(k)
	local all = rawget(self, "_attrSignals")
	if not all then
		all = {}
		rawset(self, "_attrSignals", all)
	end
	all[k] = all[k] or {}
	return { Connect = function(_, fn)
		table.insert(all[k], fn)
	end }
end
function Obj:GetChildren()
	return table.clone(rawget(self, "_children"))
end
function Obj:FindFirstChildOfClass(class)
	for _, c in ipairs(rawget(self, "_children")) do
		if c.ClassName == class then
			return c
		end
	end
	return nil
end
function Obj:FindFirstChild(name)
	for _, c in ipairs(rawget(self, "_children")) do
		if c.Name == name then
			return c
		end
	end
	return nil
end
function Obj:GetPropertyChangedSignal(k)
	local sigs = rawget(self, "_signals")
	sigs[k] = sigs[k] or signal()
	return sigs[k]
end
-- сколько раз свойство писали после создания (для проверки «тема не трогает раскладку»)
function Obj:writes(k)
	return rawget(self, "_writes")[k] or 0
end
function Obj:resetWrites()
	rawset(self, "_writes", {})
end

function Instance.new(class, parent)
	local o = setmetatable({ _props = {}, _attrs = {}, _children = {}, _signals = {}, _writes = {}, ChildAdded = signal() }, Obj)
	local p = rawget(o, "_props")
	p.ClassName = class
	p.Name = class
	if class == "ScreenGui" then
		p.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	end
	if GUI_CLASSES[class] and GUI_CLASSES[class][1] == "GuiObject" then
		p.BackgroundColor3 = Color3.fromRGB(163, 162, 165)
		p.BackgroundTransparency = 0
		p.Size = UDim2.new(0, 100, 0, 100)
		p.Position = UDim2.new(0, 0, 0, 0)
		p.AnchorPoint = Vector2.new(0, 0)
		p.Visible = true
		p.ZIndex = 1
		p.AbsoluteSize = Vector2.new(0, 0)
		if class == "ImageLabel" or class == "ImageButton" then
			p.Image = ""
			p.ImageTransparency = 0
		end
		if class ~= "Frame" and class ~= "ScrollingFrame" and class ~= "ImageButton" and class ~= "ImageLabel" then
			p.Text = ""
			p.TextColor3 = Color3.new(0, 0, 0)
			p.TextSize = 14
			p.TextScaled = false
			p.TextStrokeTransparency = 1
			p.TextStrokeColor3 = Color3.new(0, 0, 0)
			p.Font = Enum.Font.Gotham
			p.TextXAlignment = Enum.TextXAlignment.Center
			p.TextBounds = Vector2.new(0, 0)
			p.FontFace = Font.fromEnum(Enum.Font.Gotham)
		end
	end
	if parent then
		o.Parent = parent
	end
	return o
end

local services = {
	TweenService = {
		Create = function(_, inst, _, goal)
			return {
				Play = function()
					for k, v in pairs(goal) do
						inst[k] = v
					end
				end,
			}
		end,
	},
}
local game = {
	GetService = function(_, name)
		return services[name]
	end,
}
