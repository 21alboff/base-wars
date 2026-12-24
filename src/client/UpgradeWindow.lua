-- ModuleScript "UpgradeWindow" -> StarterPlayerScripts.Client
-- Окно уточнения прокачки (просьба ilias 24.12): какую способность взять. Картинка, название, описание и живой показ,
-- как способность выглядит со стороны (SkillDemo). «Прокачать» подтверждает, «Отменить» возвращает к подсвеченным
-- способностям. Если вариантов несколько, сверху кнопки: нажатие меняет показ, а не выбирает.
-- Создаёт и наполняет SkillsUI.
--
-- options: { { icon, name, tab, note, meta, demo, id } }; tab — короткое имя на кнопке варианта

local RunService = game:GetService("RunService")

local Window = {}

local WHITE = Color3.new(1, 1, 1)
local GOLD = Color3.fromRGB(255, 220, 120)
local TAB = Color3.fromRGB(45, 45, 58)
local TAB_ON = Color3.fromRGB(70, 96, 190)
local PAD = 10

local function make(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do
		o[k] = v
	end
	o.Parent = parent
	return o
end
local function place(o, x, y, w, h)
	o.Position, o.Size = UDim2.fromOffset(x, y), UDim2.fromOffset(w, h)
end

-- deps: Theme, UiFit, LiteMode, Demo (SkillDemo), onConfirm(option), onCancel()
function Window.new(gui, deps)
	local Theme, UiFit = deps.Theme, deps.UiFit
	local M = { selected = 1, options = {} }
	local frame = make("Frame", { Name = "Upgrade", BackgroundColor3 = Color3.fromRGB(28, 28, 36), BackgroundTransparency = 0.04, Active = true, Visible = false }, gui)
	make("UICorner", { CornerRadius = UDim.new(0, 12) }, frame)
	M.frame = frame
	local function label(name, size, props)
		local l = make("TextLabel", { Name = name, BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextSize = size, TextColor3 = WHITE, TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center, Text = "" }, nil)
		for k, v in pairs(props or {}) do
			l[k] = v
		end
		l.Parent = frame
		return l
	end
	local title = label("Title", 16)
	local tabs = {}
	for i = 1, 3 do
		local b = make("TextButton", { Name = "Variant" .. i, BackgroundColor3 = TAB, Font = Enum.Font.GothamBold, TextSize = 13, TextWrapped = true, TextColor3 = WHITE, Text = "", Visible = false }, frame)
		make("UICorner", { CornerRadius = UDim.new(0, 8) }, b)
		tabs[i] = b
	end
	-- сцена: небо градиентом, поверх сценка
	local sky = make("Frame", { Name = "Sky", BackgroundColor3 = WHITE, BorderSizePixel = 0, ClipsDescendants = true }, nil)
	sky:SetAttribute("ThemeRole", "deco")
	make("UICorner", { CornerRadius = UDim.new(0, 10) }, sky)
	make("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.fromRGB(46, 58, 104), Color3.fromRGB(128, 150, 186)) }, sky)
	make("UIStroke", { Color = Color3.fromRGB(198, 168, 104), Thickness = 2 }, sky)
	sky.Parent = frame
	local demo = deps.Demo.new(sky, { Size = UDim2.fromScale(1, 1), ZIndex = 2 })
	local icon = Theme.picture(frame, "SkillPicture", nil, 56)
	local name = label("SkillName", 17, { TextColor3 = GOLD })
	local note = label("SkillNote", 14, { Font = Enum.Font.GothamMedium, TextColor3 = Color3.fromRGB(226, 226, 236), TextYAlignment = Enum.TextYAlignment.Top })
	local meta = label("SkillMeta", 13, { TextColor3 = Color3.fromRGB(150, 200, 255) })
	local function button(nm, text, color)
		local b = make("TextButton", { Name = nm, BackgroundColor3 = color, Font = Enum.Font.GothamBold, TextSize = 16, TextColor3 = WHITE, Text = text }, frame)
		make("UICorner", { CornerRadius = UDim.new(0, 10) }, b)
		return b
	end
	local cancel = button("Cancel", "Отменить", Color3.fromRGB(78, 80, 104))
	local confirm = button("Confirm", "Прокачать", Color3.fromRGB(56, 150, 76))

	local function layout()
		local a = UiFit.area(gui)
		local small = UiFit.compact(gui)
		local upright = a.X < 560 and a.Y > a.X -- телефон стоймя: показ над описанием
		local low = a.Y < 300 -- ниже любого обычного телефона: поля и картинка меньше
		local edge = low and 4 or UiFit.MARGIN
		local w = math.min(a.X - 2 * edge, upright and 420 or 700)
		local h = math.min(a.Y - 2 * edge, upright and 560 or 420)
		frame.AnchorPoint = Vector2.new(0.5, 0.5)
		frame.Position = UDim2.fromScale(0.5, 0.5)
		frame.Size = UDim2.fromOffset(w, h)
		local y = low and 4 or 8
		title.TextSize = small and 14 or 16
		local rows = UiFit.textLines(title.Text, w - 2 * PAD, title.TextSize)
		local th = rows * (title.TextSize + 4)
		place(title, PAD, y, w - 2 * PAD, th)
		y += th + 6
		if #M.options > 1 then
			local tw = (w - 2 * PAD - (#M.options - 1) * 8) / #M.options
			for i, b in ipairs(tabs) do
				b.TextSize = small and 12 or 14
				place(b, PAD + (i - 1) * (tw + 8), y, tw, 44)
			end
			y += 44 + 8
		end
		local bottom = h - PAD
		local bh = 44
		local dw, dh, x, tx, tw
		if upright then
			dw = w - 2 * PAD
			dh = math.min(math.floor(dw * 0.62), bottom - y - bh - 130)
			place(sky, PAD, y, dw, dh)
			y += dh + 8
			tx, tw = PAD, dw
			x = PAD
		else
			dw = math.floor((w - 3 * PAD) * (small and 0.5 or 0.56))
			dh = bottom - y
			place(sky, PAD, y, dw, dh)
			x = PAD + dw + PAD
			tx, tw = x, w - x - PAD
		end
		local side = low and 40 or small and 48 or 60
		icon.Position, icon.Size = UDim2.fromOffset(tx, y), UDim2.fromOffset(side, side)
		name.TextSize = small and 15 or 18
		while name.TextSize > 11 and UiFit.textLines(name.Text, tw - side - 8, name.TextSize) * (name.TextSize + 3) > side do
			name.TextSize -= 1
		end
		place(name, tx + side + 8, y, tw - side - 8, side)
		y += side + 6
		local by = bottom - bh
		local hasMeta = meta.Text ~= "" and not low
		local mh = hasMeta and 18 or 0
		note.TextSize = small and 13 or 15
		meta.Visible = hasMeta
		-- на самом низком экране буквы мельче, но не меньше 11: описание важнее размера
		local room = by - 8 - mh - y
		while note.TextSize > 11 and UiFit.textLines(note.Text, tw, note.TextSize) * (note.TextSize + 3) > room do
			note.TextSize -= 1
		end
		place(note, tx, y, tw, room)
		place(meta, tx, by - 6 - mh, tw, mh)
		meta.TextSize = small and 12 or 13
		if cancel.Visible then
			local cw = math.floor((tw - 8) * 0.46)
			place(cancel, tx, by, cw, bh)
			place(confirm, tx + cw + 8, by, tw - 8 - cw, bh)
		else
			place(confirm, tx, by, tw, bh)
		end
		cancel.TextSize, confirm.TextSize = small and 14 or 16, small and 14 or 16
	end

	local function show()
		local o = M.options[M.selected]
		if not o then
			return
		end
		for i, b in ipairs(tabs) do
			local t = M.options[i]
			b.Visible = #M.options > 1 and t ~= nil
			if t then
				b.Text = t.tab or t.name
				b:SetAttribute("SignIcon", t.icon)
				b:SetAttribute("Selected", i == M.selected)
				b.BackgroundColor3 = i == M.selected and TAB_ON or TAB
			end
		end
		Theme.setPicture(icon, o.icon)
		name.Text, note.Text, meta.Text = o.name, o.note or "", o.meta or ""
		demo.set(o.demo, deps.LiteMode.isOn())
		layout()
	end

	-- opts: title, confirm (надпись), must — выбор обязателен, отменить нельзя (начало матча)
	function M.open(options, opts)
		M.options, M.selected, M.must = options, 1, opts.must == true
		title.Text = opts.title
		confirm.Text = opts.confirm or "Прокачать"
		cancel.Visible = not M.must
		frame.Visible = true
		show()
	end
	function M.setTitle(text)
		if title.Text ~= text then
			title.Text = text
		end
	end
	function M.close()
		if frame.Visible then
			frame.Visible = false
			demo.clear() -- модели в памяти не держим
		end
	end
	function M.current()
		return M.options[M.selected]
	end
	function M.confirm()
		if frame.Visible and M.current() then
			deps.onConfirm(M.current())
		end
	end
	function M.cancel()
		if frame.Visible and not M.must then
			deps.onCancel()
		end
	end

	for i, b in ipairs(tabs) do
		b.Activated:Connect(function()
			if M.options[i] and M.selected ~= i then
				M.selected = i
				show()
			end
		end)
	end
	confirm.Activated:Connect(M.confirm)
	cancel.Activated:Connect(M.cancel)
	M.confirmButton = confirm
	UiFit.onResize(gui, layout)
	RunService.RenderStepped:Connect(function()
		if frame.Visible then
			demo.step(os.clock())
		end
	end)
	return M
end

return Window
