-- ModuleScript "LineIcon" -> StarterPlayerScripts.Client
-- Значки тонкой светящейся линией, как дуга круга уровня (ArcBar): реликвия и список покупок (просьба ilias 27.12.2026).
-- Собраны из рамок, готовая картинка не нужна.

local ArcBar = require(script.Parent:WaitForChild("ArcBar"))

local LineIcon = {}

local VIOLET = { Color3.fromRGB(245, 235, 255), Color3.fromRGB(196, 140, 255), Color3.fromRGB(138, 92, 255) }

local function make(class, props, parent)
	local o = Instance.new(class)
	if o:IsA("GuiObject") then
		o:SetAttribute("ThemeRole", "deco")
		o.BorderSizePixel = 0
		o.AnchorPoint = Vector2.new(0.5, 0.5)
	end
	for k, v in pairs(props) do
		o[k] = v
	end
	o.Parent = parent
	return o
end

local function root(parent, name, size, z)
	return make("Frame", { Name = name, BackgroundTransparency = 1, Size = UDim2.fromOffset(size, size), Position = UDim2.fromScale(0.5, 0.5), ZIndex = z }, parent)
end

-- Возвращает рамку и dim(k): k = 0 — яркий значок, 1 — погашенный
-- Реликвия: гранёный кристалл, два ромба один в другом
function LineIcon.relic(parent, size, z)
	local f = root(parent, "RelicLine", size, z)
	local side = size * 0.6
	local strokes = {}
	for i, k in ipairs({ 1, 0.42 }) do
		local d = make("Frame", { Name = "Facet" .. i, Size = UDim2.fromOffset(side * k, side * k), Position = UDim2.fromScale(0.5, 0.5), Rotation = 45,
			BackgroundColor3 = VIOLET[3], BackgroundTransparency = i == 1 and 0.7 or 0.25, ZIndex = z }, f)
		make("UICorner", { CornerRadius = UDim.new(0, 2) }, d)
		if i == 1 then
			local s = make("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = math.max(1.5, size / 13) }, d)
			make("UIGradient", { Rotation = 45, Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, VIOLET[1]),
				ColorSequenceKeypoint.new(0.5, VIOLET[2]), ColorSequenceKeypoint.new(1, VIOLET[3]) }) }, s)
			strokes[1] = s
		else
			d.BackgroundColor3 = VIOLET[1]
		end
	end
	return f, function(k)
		strokes[1].Transparency = 0.6 * k
		f.Facet1.BackgroundTransparency = 0.7 + 0.2 * k
		f.Facet2.BackgroundTransparency = 0.25 + 0.5 * k
	end
end

-- Список: три строки с точками, цвет сверху вниз как вдоль дуги уровня
function LineIcon.list(parent, size, z)
	local f = root(parent, "ListLine", size, z)
	local parts = {}
	local thick = math.max(2, math.floor(size / 9 + 0.5))
	for i = 1, 3 do
		local y = 0.2 + (i - 1) * 0.3
		local dot = make("Frame", { Name = "Dot" .. i, Size = UDim2.fromOffset(thick + 1, thick + 1), Position = UDim2.fromScale(0.12, y), ZIndex = z }, f)
		local line = make("Frame", { Name = "Line" .. i, Size = UDim2.new(i == 3 and 0.42 or 0.62, 0, 0, thick), AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0.32, y), ZIndex = z }, f)
		for _, p in ipairs({ dot, line }) do
			make("UICorner", { CornerRadius = UDim.new(1, 0) }, p)
			table.insert(parts, { p, ArcBar.cool((i - 1) / 2) })
		end
	end
	return f, function(k)
		for _, p in ipairs(parts) do
			p[1].BackgroundColor3 = p[2]:Lerp(Color3.fromRGB(150, 156, 166), k)
			p[1].BackgroundTransparency = 0.45 * k
		end
	end
end

return LineIcon
