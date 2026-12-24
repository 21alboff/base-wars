-- ModuleScript "UpgradeWindow" -> StarterPlayerScripts.Client
-- Окно прокачки (просьба ilias 24.12): до трёх карточек рядом, на каждой живой показ (SkillFilm), картинка, название и
-- описание, все показы играют сразу. Сначала не выбрано ничего (одна карточка — выбрана сразу). Нажатие на карточку подсвечивает её, и на ней вместо
-- цены появляется «Прокачать»: так способность не взять случайным нажатием. «Отменить» возвращает к подсвеченным
-- способностям. Создаёт и наполняет SkillsUI.
--
-- options: { { icon, name, note, short, meta, demo, id } }; short — описание покороче для низкого экрана

local RunService = game:GetService("RunService")

local Window = {}

local WHITE = Color3.new(1, 1, 1)
local GOLD = Color3.fromRGB(255, 220, 120)
local EDGE = Color3.fromRGB(84, 86, 118)
local CARD = Color3.fromRGB(38, 40, 58)
local CARD_ON = Color3.fromRGB(58, 62, 104)
local PAD, GAP = 10, 8
local BUTTON = 44
local GUARD = 0.35 -- второе нажатие подряд по той же карточке ещё не подтверждает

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

-- «пробивает всех» -> «Пробивает всех»: короткое описание начинается с маленькой буквы (string.upper русских букв не знает)
local function capital(text)
	local ok, code = pcall(utf8.codepoint, text, 1)
	if ok and code >= 0x430 and code <= 0x44F then
		return utf8.char(code - 32) .. string.sub(text, 3)
	end
	return text
end

-- deps: Theme, UiFit, Film (SkillFilm), onConfirm(option), onCancel()
function Window.new(gui, deps)
	local Theme, UiFit, Film = deps.Theme, deps.UiFit, deps.Film
	local M = { selected = nil, options = {} }
	local selectedAt = -math.huge
	local frame = make("Frame", { Name = "Upgrade", BackgroundColor3 = Color3.fromRGB(28, 28, 36), BackgroundTransparency = 0.04, Active = true, Visible = false }, gui)
	make("UICorner", { CornerRadius = UDim.new(0, 12) }, frame)
	M.frame = frame
	local function label(name, parent, props)
		local l = make("TextLabel", { Name = name, BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextColor3 = WHITE, TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center, Text = "" }, nil)
		for k, v in pairs(props or {}) do
			l[k] = v
		end
		l.Parent = parent
		return l
	end
	local title = label("Title", frame)

	local cards = {}
	for i = 1, 3 do
		local c = {}
		-- карточка целиком — кнопка: палец не промахнётся
		c.root = make("TextButton", { Name = "Card" .. i, BackgroundColor3 = CARD, BorderSizePixel = 0, AutoButtonColor = false, Text = "", Visible = false }, nil)
		c.root:SetAttribute("ThemeRole", "deco")
		make("UICorner", { CornerRadius = UDim.new(0, 10) }, c.root)
		c.stroke = make("UIStroke", { Color = EDGE, Thickness = 1.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, c.root)
		c.root.Parent = frame
		c.sky = make("Frame", { Name = "Sky", BackgroundColor3 = Color3.fromRGB(58, 78, 52), BorderSizePixel = 0, ClipsDescendants = true }, nil)
		c.sky:SetAttribute("ThemeRole", "deco")
		make("UICorner", { CornerRadius = UDim.new(0, 8) }, c.sky)
		c.sky.Parent = c.root
		-- пока показ грузится, видна большая картинка способности
		c.wait = Theme.picture(c.sky, "Wait", nil, 0, UDim2.fromScale(0.5, 0.5), { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromScale(0.6, 0.6) })
		c.film = Film.new(c.sky, { Size = UDim2.fromScale(1, 1), ZIndex = 2 })
		c.strip = make("Frame", { Name = "Strip", BackgroundColor3 = Color3.fromRGB(16, 16, 26), BackgroundTransparency = 0.3, BorderSizePixel = 0, ZIndex = 3 }, nil)
		c.strip:SetAttribute("ThemeRole", "deco")
		c.strip.Parent = c.sky
		c.icon = Theme.picture(c.root, "SkillPicture", nil, 34, nil, { ZIndex = 4 })
		c.name = label("SkillName", c.root, { TextColor3 = GOLD, ZIndex = 4 })
		c.note = label("SkillNote", c.root, { Font = Enum.Font.GothamMedium, TextColor3 = Color3.fromRGB(226, 226, 236), TextYAlignment = Enum.TextYAlignment.Top })
		c.meta = label("SkillMeta", c.root, { TextColor3 = Color3.fromRGB(150, 200, 255), TextXAlignment = Enum.TextXAlignment.Center })
		cards[i] = c
	end
	local function button(nm, text, color)
		local b = make("TextButton", { Name = nm, BackgroundColor3 = color, Font = Enum.Font.GothamBold, TextSize = 16, TextColor3 = WHITE, Text = text }, frame)
		make("UICorner", { CornerRadius = UDim.new(0, 10) }, b)
		return b
	end
	local cancel = button("Cancel", "Отменить", Color3.fromRGB(78, 80, 104))
	-- одна на всё окно: встаёт на выбранную карточку
	local confirm = button("Confirm", "Прокачать", Color3.fromRGB(56, 150, 76))
	confirm.ZIndex = 5
	confirm.Visible = false

	-- Самый крупный шрифт, при котором текст помещается; nil — не помещается и самым мелким
	local function fit(l, text, w, h, from, to)
		for size = from, to, -1 do
			if UiFit.textLines(text, w, size) * (size + 3) <= h then
				l.Text, l.TextSize = text, size
				return true
			end
		end
		l.Text, l.TextSize = text, to
		return false
	end

	local function layout()
		local n = #M.options
		if n == 0 then
			return
		end
		local a = UiFit.area(gui)
		local small = UiFit.compact(gui)
		local upright = a.X < 560 and a.Y > a.X -- телефон стоймя: карточки друг под другом
		local beside = upright and n > 1 or small and n == 1 -- в карточке показ слева, слова справа
		local low = a.Y < 310
		local edge = low and 4 or UiFit.MARGIN
		local w = math.min(a.X - 2 * edge, upright and 460 or ({ 360, small and 510 or 620, 900 })[n] + (small and 0 or 40))
		local h = math.min(a.Y - 2 * edge, upright and 720 or 470)
		if n == 1 and small and not upright then
			w = math.min(a.X - 2 * edge, 540)
			h = math.min(h, 270)
		end
		frame.AnchorPoint = Vector2.new(0.5, 0.5)
		frame.Position = UDim2.fromScale(0.5, 0.5)
		frame.Size = UDim2.fromOffset(w, h)
		-- заголовок слева, «Отменить» справа от него
		local y = low and 3 or 6
		local cw = cancel.Visible and 104 or 0
		place(cancel, w - PAD - cw, y, cw, BUTTON)
		cancel.TextSize = 14
		local th = cancel.Visible and BUTTON or 32
		place(title, PAD, y, w - 2 * PAD - (cw > 0 and cw + GAP or 0), th)
		fit(title, title.Text, title.Size.X.Offset, th, small and 15 or 18, 11)
		y += th + (low and 3 or 6)
		local room = h - y - (low and 5 or PAD)
		local notes = 15 -- описания на всех карточках одним размером: по самому длинному
		for i, c in ipairs(cards) do
			if i <= n then
				local o = M.options[i]
				local cardW, cardH, x, top
				if upright then
					cardW, cardH = w - 2 * PAD, math.floor((room - (n - 1) * GAP) / n)
					x, top = PAD, y + (i - 1) * (cardH + GAP)
				else
					cardW, cardH = math.floor((w - 2 * PAD - (n - 1) * GAP) / n), room
					x, top = PAD + (i - 1) * (cardW + GAP), y
				end
				place(c.root, x, top, cardW, cardH)
				local P = 5
				local tx, tw, ty = P + 3, cardW - 2 * P - 6, P
				local by = cardH - P - BUTTON
				local big = small and 14 or 17
				local nx, ny, nw, nh = tx, ty, tw, 34
				if beside then -- показ слева, слова справа
					local side = math.floor(cardW * (upright and 0.48 or 0.56))
					local dh = math.min(cardH - 2 * P, math.floor(side * 0.72))
					place(c.sky, P, math.floor((cardH - dh) / 2), side, dh)
					tx, tw = side + 2 * P + 2, cardW - side - 3 * P - 4
					nx, nw = tx, tw
					ty += nh + 3
				else -- показ сверху, картинка и название на полосе по его низу: внизу кадра только трава
					local words = low and 44 or small and 58 or 72
					local dh = math.min(math.floor((cardW - 2 * P) * 0.62), by - P - words - 6)
					place(c.sky, P, P, cardW - 2 * P, dh)
					ny = P + dh - nh
					ty = P + dh + 4
				end
				c.strip.Visible = not beside
				c.strip.Position, c.strip.Size = UDim2.new(0, 0, 1, -nh), UDim2.new(1, 0, 0, nh)
				-- длинному названию на узком экране нужна вся ширина: картинка уступает место
				local pic = 28
				c.icon.Visible = c.icon.Image ~= "" and fit(c.name, o.name, nw - pic - 5, nh, big, 11)
				if not c.icon.Visible then
					pic = -5
					fit(c.name, o.name, nw, nh, big, 11)
				end
				c.icon.Position, c.icon.Size = UDim2.fromOffset(nx, ny + 3), UDim2.fromOffset(28, 28)
				place(c.name, nx + pic + 5, ny, nw - pic - 5, nh)
				local th2 = by - ty - 2
				place(c.note, tx, ty, tw, th2)
				if not fit(c.note, o.note or "", tw, th2, small and 13 or 15, 11) then
					fit(c.note, capital(o.short or o.note or ""), tw, th2, small and 13 or 15, 11)
				end
				notes = math.min(notes, c.note.TextSize)
				place(c.meta, tx, by, tw, BUTTON)
				fit(c.meta, o.meta or "", tw, BUTTON, small and 12 or 14, 11)
				if M.selected == i then
					place(confirm, x + tx - 3, top + by, tw + 6, BUTTON)
					confirm.TextSize = small and 15 or 17
				end
			end
		end
		for i = 1, n do
			cards[i].note.TextSize = notes
		end
	end

	local function paint()
		for i, c in ipairs(cards) do
			local on = M.selected == i
			c.root.Visible = M.options[i] ~= nil
			c.root:SetAttribute("Selected", on)
			c.root.BackgroundColor3 = on and CARD_ON or CARD
			c.stroke.Color, c.stroke.Thickness = on and GOLD or EDGE, on and 3 or 1.5
			c.meta.Visible = not on
		end
		confirm.Visible = M.selected ~= nil
		layout()
	end

	function M.select(i)
		if M.options[i] and M.selected ~= i then
			M.selected, selectedAt = i, os.clock()
			paint()
		end
	end
	-- с клавиатуры и геймпада: соседняя карточка
	function M.move(step)
		if frame.Visible and #M.options > 0 then
			M.select(((M.selected or (step > 0 and 0 or 1)) + step - 1) % #M.options + 1)
		end
	end

	-- opts: title, confirm (надпись), must — выбор обязателен, отменить нельзя (начало матча)
	function M.open(options, opts)
		M.options, M.selected, M.must = options, nil, opts.must == true
		title.Text = opts.title
		confirm.Text = opts.confirm or "Прокачать"
		cancel.Visible = not M.must
		for i, c in ipairs(cards) do
			local o = options[i]
			if o then
				Theme.setPicture(c.icon, o.icon)
				Theme.setPicture(c.wait, o.icon)
				c.film.set(o.demo)
			end
		end
		frame.Visible = true
		if #options == 1 and not M.must then -- выбирать не из чего: карточка сразу нажата, осталось подтвердить
			M.selected, selectedAt = 1, os.clock()
		end
		paint()
	end
	function M.setTitle(text)
		if title.Text ~= text then
			title.Text = text
		end
	end
	function M.close()
		if frame.Visible then
			frame.Visible = false
			for _, c in ipairs(cards) do
				c.film.clear()
			end
		end
	end
	function M.current()
		return M.selected and M.options[M.selected]
	end
	function M.confirm(hurry)
		if frame.Visible and M.current() and (hurry or os.clock() - selectedAt >= GUARD) then
			deps.onConfirm(M.current())
		end
	end
	function M.cancel()
		if frame.Visible and not M.must then
			deps.onCancel()
		end
	end

	for i, c in ipairs(cards) do
		-- палец, который ведёт «Удар» или камеру, карточку не нажимает
		c.root.Activated:Connect(function(input)
			if not UiFit.isGestureInput(input) then
				M.select(i)
			end
		end)
	end
	confirm.Activated:Connect(function(input)
		if not UiFit.isGestureInput(input) then
			M.confirm()
		end
	end)
	cancel.Activated:Connect(function(input)
		if not UiFit.isGestureInput(input) then
			M.cancel()
		end
	end)
	M.first = cards[1].root -- сюда встаёт выбор геймпада
	UiFit.onResize(gui, layout)
	RunService.RenderStepped:Connect(function()
		if frame.Visible then
			local now = os.clock()
			for i = 1, #M.options do
				cards[i].film.step(now)
			end
			if M.selected then -- рамка выбранной мягко дышит
				cards[M.selected].stroke.Color = GOLD:Lerp(WHITE, 0.25 + 0.25 * math.sin(now * 5))
			end
		end
	end)
	return M
end

return Window
