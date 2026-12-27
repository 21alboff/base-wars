-- ModuleScript "ArcBar" -> StarterPlayerScripts.Client
-- Полоска, согнутая в дугу с разрывом внизу: опыт героя (LevelOrb), здоровье и мана вокруг «Удара» на телефоне.
-- Дуга собрана из коротких прямых отрезков: у каждого свой цвет, поэтому переход цвета идёт вдоль дуги,
-- а готовая картинка не нужна. Отрезки меняются, только когда меняется доля.

local ArcBar = {}

local SWEEP = 2.36 -- от верха до конца дуги в каждую сторону, в радианах (135°)

local function make(class, props, parent)
	local o = Instance.new(class)
	if o:IsA("GuiObject") then
		o:SetAttribute("ThemeRole", "deco") -- тема интерфейса дугу не перекрашивает
		o.BorderSizePixel = 0
		o.AnchorPoint = Vector2.new(0.5, 0.5)
	end
	for k, v in pairs(props) do
		o[k] = v
	end
	o.Parent = parent
	return o
end

-- Цвет вдоль дуги опыта: мятный, голубой, сиреневый (выбор ilias 27.12.2026)
ArcBar.COOL = { Color3.fromRGB(124, 245, 196), Color3.fromRGB(76, 201, 255), Color3.fromRGB(165, 139, 255) }
function ArcBar.cool(u)
	local k = math.clamp(u, 0, 1) * 2
	return k < 1 and ArcBar.COOL[1]:Lerp(ArcBar.COOL[2], k) or ArcBar.COOL[2]:Lerp(ArcBar.COOL[3], k - 1)
end

-- o: name, z — слой, parts — сколько отрезков, color = f(место 0..1) -> Color3, track — прозрачность пустой части,
--    trackColor, dot — светлая точка на конце
function ArcBar.new(parent, o)
	local M = { sweep = SWEEP }
	local n, z = o.parts or 40, o.z or 1
	local root = make("Frame", { Name = o.name or "Arc", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Position = UDim2.fromScale(0.5, 0.5), ZIndex = z }, parent)
	M.frame = root
	-- пустая дуга одним кольцом, без стыков; низ кольца прозрачный — это разрыв
	local ring = make("Frame", { Name = "Track", BackgroundTransparency = 1, Position = UDim2.fromScale(0.5, 0.5), ZIndex = z }, root)
	make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, ring)
	local ringStroke = make("UIStroke", { Color = o.trackColor or Color3.new(1, 1, 1), Transparency = o.track or 0.8, Thickness = 4 }, ring)
	local cut = (1 - math.cos(SWEEP)) / 2
	make("UIGradient", { Rotation = 90, Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(cut - 0.01, 0),
		NumberSequenceKeypoint.new(cut, 1), NumberSequenceKeypoint.new(1, 1) }) }, ringStroke)
	local parts, caps = {}, {}
	for i = 1, n do
		parts[i] = make("Frame", { Name = "Part", ZIndex = z, Rotation = math.deg(-SWEEP + (i - 0.5) / n * 2 * SWEEP) }, root)
	end
	for i = 1, 2 do -- скруглённые концы
		caps[i] = make("Frame", { Name = "Cap", ZIndex = z }, root)
		make("UICorner", { CornerRadius = UDim.new(1, 0) }, caps[i])
	end
	local dot = o.dot and make("Frame", { Name = "Dot", BackgroundColor3 = Color3.new(1, 1, 1), ZIndex = z + 1 }, root)
	if dot then
		make("UICorner", { CornerRadius = UDim.new(1, 0) }, dot)
	end
	local radius, thick, chord = 0, 4, 0
	local shownFill, shownLead = nil, nil

	-- место на дуге: 0 — начало слева внизу, 1 — конец справа внизу; смещение от середины в пикселях
	function M.point(u)
		local a = -SWEEP + 2 * SWEEP * u
		return Vector2.new(radius * math.sin(a), -radius * math.cos(a))
	end
	local function put(f, u)
		local p = M.point(u)
		f.Position = UDim2.new(0.5, p.X, 0.5, p.Y)
	end

	local function paint(force)
		local fill, lead = M.value or 0, M.lead or 0
		-- шаг в четверть отрезка: мельче глаз не видит, а лишней работы меньше
		fill, lead = math.floor(fill * n * 4 + 0.5) / (n * 4), math.floor(lead * n * 4 + 0.5) / (n * 4)
		if not force and fill == shownFill and lead == shownLead then
			return
		end
		shownFill, shownLead = fill, lead
		local empty = o.trackColor or Color3.new(1, 1, 1)
		for i, p in ipairs(parts) do
			local u = (i - 0.5) / n
			local part = math.clamp(fill * n - (i - 1), 0, 1)
			local color = o.color(u)
			p.Size = UDim2.fromOffset(chord, thick)
			p.Visible = true
			if part > 0 then
				p.BackgroundColor3, p.BackgroundTransparency = color, 1 - part
			elseif lead * n > i - 0.5 then
				p.BackgroundColor3, p.BackgroundTransparency = color:Lerp(Color3.new(1, 1, 1), 0.6), 0.45 -- опыт уже летит сюда
			else
				p.Visible = false
			end
		end
		local left, right = fill > 0, fill >= 1
		caps[1].BackgroundColor3, caps[1].BackgroundTransparency = left and o.color(0) or empty, left and 0 or 1
		caps[2].BackgroundColor3, caps[2].BackgroundTransparency = right and o.color(1) or empty, right and 0 or 1
		if dot then
			put(dot, fill)
			dot.Visible = fill > 0
		end
	end

	-- d — диаметр дуги по внешнему краю, t — толщина
	function M.size(d, t)
		radius, thick = (d - t) / 2, t
		chord = math.ceil(2 * radius * math.tan(SWEEP / n)) + 1 -- размеры в целых пикселях, цветные отрезки чуть заходят друг на друга
		ring.Size = UDim2.fromOffset(d - 2 * t, d - 2 * t) -- обводка идёт наружу от кольца
		ringStroke.Thickness = t
		for i, p in ipairs(parts) do
			put(p, (i - 0.5) / n)
		end
		for i, c in ipairs(caps) do
			c.Size = UDim2.fromOffset(thick, thick)
			put(c, i - 1)
		end
		if dot then
			dot.Size = UDim2.fromOffset(thick + 3, thick + 3)
		end
		paint(true)
	end
	function M.set(fill, lead)
		M.value, M.lead = math.clamp(fill, 0, 1), math.clamp(lead or 0, 0, 1)
		paint(false)
	end
	function M.repaint()
		paint(true)
	end
	return M
end

return ArcBar
