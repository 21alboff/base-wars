-- LocalScript "ArchitectUI" -> StarterPlayerScripts.Client
-- Редактор обликов зданий у стола архитектора (просьба ilias, 27.12.2026). Камера показывает здание крупно.
-- Экран фасада: стрелки листают здания замка, справа варианты облика. Экран интерьера: та же панель, но без стрелок,
-- к другому зданию переходят только через фасад. Вариант сначала примеряется, потом его ставят или покупают.
-- Герой стоит у стола, остальные окна спрятаны. Что куплено и что стоит, решает сервер (HomeBase.Architect, LobbyShopServer).

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Economy = require(Shared:WaitForChild("Economy"))
local HomeQuest = require(Shared:WaitForChild("HomeQuest"))
local Looks = require(Shared:WaitForChild("BuildingLooks"))
local Products = require(Shared:WaitForChild("ShopProducts"))
local Client = script.Parent
local Glass = require(Client:WaitForChild("Glass"))
local MatchRewards = require(Shared:WaitForChild("MatchRewards"))
local ItemStage = require(Client:WaitForChild("ItemStage"))
local LookDraw = require(Client:WaitForChild("LookDraw"))
local ProfileClient = require(Client:WaitForChild("ProfileClient"))
local SealPrice = require(Client:WaitForChild("SealPrice"))
local Theme = require(Client:WaitForChild("Theme"))
local CoreCorner = require(Client:WaitForChild("CoreCorner"))
local UiFit = require(Client:WaitForChild("UiFit"))
local HomeEvent = ReplicatedStorage:WaitForChild("HomeBaseRemotes"):WaitForChild("Request")
local ShopEvent = ReplicatedStorage:WaitForChild("LobbyShopRemotes"):WaitForChild("Request")

local player = Players.LocalPlayer
local FOV = 45 -- у фасада; у комнаты шире
local ROOM_FOV = 68
local CITADEL_FOV = 60
local WIDEST = 80 -- шире не раскрываем и на самом маленьком экране
local FLY = 0.55 -- секунд камера летит к следующему зданию

------------------------------------------------------------------
-- Окно
------------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name, gui.ResetOnSpawn, gui.DisplayOrder, gui.Enabled = "ArchitectUI", false, 30, false

local function make(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do
		o[k] = v
	end
	o.Parent = parent
	return o
end
local function text(parent, name, size, color, font)
	return make("TextLabel", { Name = name, BackgroundTransparency = 1, Font = font or Enum.Font.GothamBold, TextSize = size,
		TextColor3 = color or Glass.TEXT, Text = "", TextXAlignment = Enum.TextXAlignment.Left }, parent)
end
local function button(parent, name, kind, size)
	local b = make("TextButton", { Name = name, Font = Enum.Font.GothamBold, TextSize = size or 16, TextColor3 = Glass.TEXT, Text = "",
		AutoButtonColor = true }, parent)
	Glass.button(b, kind)
	return b
end

local head = make("Frame", { Name = "Head" }, gui)
Glass.panel(head, 14, 0.18)
local headIcon = Theme.picture(head, "Icon", "castle", 36, nil, { AnchorPoint = Vector2.new(0, 0.5) })
local title = text(head, "Title", 20)
local subtitle = text(head, "Subtitle", 13, Glass.GOLD, Enum.Font.GothamMedium)

local seals = make("Frame", { Name = "Seals" }, gui)
Glass.panel(seals, 14, 0.18)
local sealCount = SealPrice.new(seals, { text = 18, icon = 24 })
local closeButton = button(gui, "Close", "plain", 18)
closeButton.Text = "X"
Glass.panel(closeButton, 14, 0.18)

local left, right = button(gui, "Left", "plain", 40), button(gui, "Right", "plain", 40)
left.Text, right.Text = "‹", "›"
for _, b in ipairs({ left, right }) do
	Glass.panel(b, 14, 0.18)
end

local panel = make("Frame", { Name = "Panel" }, gui)
Glass.panel(panel, 16, 0.12)

local function card(name)
	local c = button(panel, name, "plain")
	local shelf = make("Frame", { Name = "Shelf", BackgroundTransparency = 1 }, c) -- здесь стоит 3D-модель варианта
	return { frame = c, shelf = shelf, name = text(c, "Label", 16), state = text(c, "State", 13, Glass.MUTED, Enum.Font.GothamMedium) }
end
local plain, extra = card("Plain"), card("Extra")
for _, c in ipairs({ plain, extra }) do -- длинное название мельчает, а не обрезается
	c.name.TextScaled = true
	make("UITextSizeConstraint", { MaxTextSize = 16, MinTextSize = 10 }, c.name)
end
local put = button(panel, "Put", "go", 17)
local buySeals = button(panel, "BuySeals", "go", 17)
local sealPrice = SealPrice.new(buySeals, { text = 18, icon = 24 })
local buyRobux = button(panel, "BuyRobux", "on", 17)
local note = text(panel, "Note", 13, Glass.MUTED, Enum.Font.GothamMedium)
note.TextWrapped, note.TextScaled = true, true -- длинный ответ сервера на телефоне мельчает, а не обрывается
make("UITextSizeConstraint", { MaxTextSize = 13, MinTextSize = 8 }, note)
local switch = button(panel, "Switch", "on", 16)

------------------------------------------------------------------
-- Состояние
------------------------------------------------------------------
local on = false
local race, houses, index = nil, {}, 1 -- houses: { info, model }
local part = "facade" -- какой экран открыт
local tried = nil -- примеряемый вариант: true — дополнительный, false — обычный; nil — тот, что стоит
local message = nil
local loading = false -- примерка ещё едет: под кнопками написано об этом
local pending, seq = nil, 0
local asking = nil -- какой вариант покупаем за печати
local paidFor = nil -- за какой вариант открыто окно оплаты Robux
local want = {} -- id -> { on, until }: нажато «Поставить», ответ сервера ещё не пришёл
local cleanup = {}
local hiddenParts = {}
local showing = nil -- дом, на котором стоит LookEditing
local fly = nil -- { from, fromFov, to, toFov, t }

local function house()
	return houses[index]
end
local function lookId()
	return Looks.id(part, race, house().info.id)
end
local function isOn(id)
	local w = want[id]
	if w and os.clock() < w[2] then
		return w[1]
	end
	return ProfileClient.profile ~= nil and Looks.isOn(ProfileClient.profile, id)
end

-- Свободная часть экрана слева от панели, долей ширины, и центр этой части
local panelShare = 0.3
local function layout()
	local compact = UiFit.compact(gui)
	local area = UiFit.area(gui)
	local low, tiny = area.Y < 340, area.Y < 300 -- низкий экран телефона
	local m = low and 8 or (compact and 12 or 24)
	local w = compact and 236 or 340
	local tall = tiny and 40 or (compact and 46 or 58) -- на самом низком экране каждый пиксель под панель
	head.Position, head.Size = UDim2.fromOffset(m, m), UDim2.fromOffset(compact and 236 or 300, compact and 50 or 66)
	headIcon.Position = UDim2.new(0, 10, 0.5, 0)
	headIcon.Size = UDim2.fromOffset(compact and 34 or 44, compact and 34 or 44)
	local tx = compact and 52 or 64
	title.Position, title.Size, title.TextSize = UDim2.fromOffset(tx, compact and 5 or 9), UDim2.new(1, -tx - 8, 0, compact and 22 or 26), compact and 17 or 22
	subtitle.Position, subtitle.Size = UDim2.fromOffset(tx, compact and 27 or 37), UDim2.new(1, -tx - 8, 0, 17)
	closeButton.Position, closeButton.Size = UDim2.new(1, -m - tall, 0, m), UDim2.fromOffset(tall, tall)
	seals.Position, seals.Size = UDim2.new(1, -m - tall - 8 - 112, 0, m), UDim2.fromOffset(112, tall)
	local top = m + tall + 8
	panel.Position, panel.Size = UDim2.new(1, -m - w, 0, top), UDim2.new(0, w, 1, -top - m)
	left.Size, right.Size = UDim2.fromOffset(tall, tall * 1.5), UDim2.fromOffset(tall, tall * 1.5)
	left.AnchorPoint, right.AnchorPoint = Vector2.new(0, 0.5), Vector2.new(1, 0.5)
	left.Position, right.Position = UDim2.new(0, m, 0.5, 0), UDim2.new(1, -m - w - 10, 0.5, 0)
	-- внутри панели: две карточки, кнопки, строка ответа, переход
	local p, btn = compact and 8 or 14, tiny and 36 or (compact and 44 or 54)
	local free = area.Y - top - m - 2 * p - 2 * btn - 24 - 2 * 6
	local ch = math.clamp(math.floor(free / 2), tiny and 36 or 44, compact and 66 or 150)
	local y = p
	for _, c in ipairs({ plain, extra }) do
		c.frame.Position, c.frame.Size = UDim2.fromOffset(p, y), UDim2.new(1, -2 * p, 0, ch)
		local side = math.min(ch - 8, compact and 60 or 138)
		c.shelf.Position, c.shelf.Size = UDim2.fromOffset(6, (ch - side) / 2), UDim2.fromOffset(side, side)
		c.name.Position, c.name.Size = UDim2.fromOffset(side + 18, ch / 2 - 20), UDim2.new(1, -side - 24, 0, 20)
		c.state.Position, c.state.Size = UDim2.fromOffset(side + 18, ch / 2 + 1), UDim2.new(1, -side - 24, 0, 18)
		y += ch + 6
	end
	put.Position, put.Size = UDim2.fromOffset(p, y), UDim2.new(1, -2 * p, 0, btn)
	buySeals:SetAttribute("Row", y)
	buySeals.Position, buySeals.Size = UDim2.fromOffset(p, y), UDim2.new(1, -2 * p, 0, btn)
	buyRobux.Position, buyRobux.Size = UDim2.new(0.5, 3, 0, y), UDim2.new(0.5, -p - 3, 0, btn)
	note.Position, note.Size = UDim2.fromOffset(p + 2, y + btn + 3), UDim2.new(1, -2 * p - 4, 0, 18)
	switch.Position, switch.Size = UDim2.new(0, p, 1, -p - btn), UDim2.new(1, -2 * p, 0, btn)
	panelShare = (w + m) / math.max(area.X, 1)
end

-- 3D-модель варианта в карточке: дом целиком или главный предмет комнаты. Меняется вместе со зданием и экраном
local function stageOf(c, model, look)
	local key = part .. "_" .. tostring(model:GetAttribute("Look")) .. (look and "" or "_plain")
	if c.stageKey == key then
		return
	elseif c.stage then
		c.stage.destroy()
	end
	local shown = part
	c.stageKey = key
	c.stage = ItemStage.new(c.shelf, key, "castle", { Size = UDim2.fromScale(1, 1) }, function()
		return LookDraw.sample(model, shown, look)
	end)
end

local BOUGHT, DONE = "Куплено, уже стоит", "Готово"
local LOADING = { [BOUGHT] = "Куплено. Облик загружается…", [DONE] = "Облик загружается…" } -- модель ещё едет, а на экране прежний дом
-- Сколько печатей не хватает и сколько это матчей, если все проиграть: обещать меньше нельзя
local function lackText(lack)
	local matches = math.ceil(lack / MatchRewards.SEALS.lose)
	return string.format("Ещё %d %s, до %d %s", lack, MatchRewards.plural(lack, "печать", "печати", "печатей"),
		matches, matches % 10 == 1 and matches % 100 ~= 11 and "матча" or "матчей")
end

local function refresh()
	if not on then
		return
	end
	local h, id = house(), lookId()
	local more = Looks.Extra[id]
	local now = isOn(id)
	local pick = more ~= nil and (tried == nil and now or tried == true)
	local data = ProfileClient.profile
	local owned = more ~= nil and data ~= nil and Looks.owns(data, id)
	local s = more and data and Economy.view(data, id, os.time())
	title.Text = h.info.name
	subtitle.Text = part == "facade" and string.format("Фасад · здание %d из %d", index, #houses) or "Интерьер"
	sealCount.set(tostring(data and data.currencies.seals or 0))
	left.Visible, right.Visible = part == "facade" and #houses > 1, part == "facade" and #houses > 1

	stageOf(plain, h.model, nil)
	plain.name.Text = "Обычный"
	plain.state.Text = not now and "Стоит сейчас" or (pick and "Можно вернуть" or "Примерка")
	Glass.button(plain.frame, pick and "plain" or "on")
	extra.frame.Visible = more ~= nil
	if more then
		stageOf(extra, h.model, h.model:GetAttribute("Look"))
		extra.name.Text = more.name
		extra.state.Text = now and "Стоит сейчас" or (pick and "Примерка" or (owned and "Куплен" or "Нажмите для примерки"))
		Glass.button(extra.frame, pick and "on" or "plain")
	end

	local canBuy = more ~= nil and pick and not owned and s ~= nil
	local robux = canBuy
	put.Visible = more ~= nil and not canBuy and pick ~= now
	put.Text = "Поставить"
	buySeals.Visible, buyRobux.Visible = canBuy, robux
	if canBuy then
		local enough = not s.locked and data.currencies.seals >= s.price
		Glass.button(buySeals, enough and not pending and "go" or "off")
		sealPrice.set(tostring(s.price), s.full and "было " .. s.full or nil)
		sealPrice.dim(not enough)
		local p = plain.frame.Position.X.Offset
		buySeals.Size = robux and UDim2.new(0.5, -p - 3, 0, buySeals.Size.Y.Offset) or UDim2.new(1, -2 * p, 0, buySeals.Size.Y.Offset)
		buyRobux.Text = "R$ " .. s.robux
		Glass.button(buyRobux, ProfileClient.test and "off" or "on")
	end
	LookDraw.set(h.model, part, pick and h.model:GetAttribute("Look") or nil)
	loading = pick and LookDraw.now(h.model, part) == nil
	note.Text = loading and (message == nil and "Облик загружается…" or LOADING[message]) or message or (more == nil and "Другой облик появится позже")
		or (canBuy and data.currencies.seals < s.price and lackText(s.price - data.currencies.seals))
		or (part == "interior" and "Осмотреться: ведите по экрану") or ""
	switch.Visible = part == "interior" or h.model:GetAttribute("InteriorFrame") ~= nil
	switch.Text = part == "interior" and "‹ Вернуться к фасаду" or "Посмотреть внутри"
end

------------------------------------------------------------------
-- Камера
------------------------------------------------------------------
-- Пересекает ли отрезок (from, to) коробку детали: по осям самой детали
local function crosses(p, from, to)
	local a, b = p.CFrame:PointToObjectSpace(from), p.CFrame:PointToObjectSpace(to)
	local d, half = b - a, p.Size / 2
	local t0, t1 = 0, 0.97 -- у самого конца отрезка стоит само здание
	for _, axis in ipairs({ "X", "Y", "Z" }) do
		if math.abs(d[axis]) < 1e-4 then
			if math.abs(a[axis]) > half[axis] then
				return false
			end
		else
			local u, v = (-half[axis] - a[axis]) / d[axis], (half[axis] - a[axis]) / d[axis]
			t0, t1 = math.max(t0, math.min(u, v)), math.min(t1, math.max(u, v))
			if t0 > t1 then
				return false
			end
		end
	end
	return true
end

-- Картинки на детали сами не исчезают: витражи «Королевского сада» висели в воздухе (Studio, 1d895275)
local function fade(p, gone)
	p.LocalTransparencyModifier = gone and 1 or 0
	if p:IsA("BasePart") then
		for _, d in ipairs(p:GetChildren()) do
			if d:IsA("Decal") then -- и Texture
				d.LocalTransparencyModifier = gone and 1 or 0
			elseif d:IsA("SurfaceGui") then
				d.Enabled = not gone
			end
		end
	end
end

local function unhide()
	for p in pairs(hiddenParts) do
		if p.Parent then
			fade(p, false)
		end
	end
	hiddenParts = {}
	if player.Character then
		player.Character:SetAttribute("EditorHidden", nil)
	end
end

-- Герой стоит у стола и посохом загораживал тронный зал. Оружие прячет WeaponLook по атрибуту
local function hideHero()
	local character = player.Character
	for _, p in ipairs(character and character:GetDescendants() or {}) do
		if p:IsA("BasePart") or p:IsA("Decal") then
			hiddenParts[p] = true
			p.LocalTransparencyModifier = 1
		end
	end
	if character then
		character:SetAttribute("EditorHidden", true)
	end
end

-- Точки на переднем боку здания: до каждой из них камера должна видеть
local function facePoints(frame, size)
	local ends = {}
	for _, x in ipairs({ -0.42, 0, 0.42 }) do
		for _, y in ipairs({ 0.12, 0.5, 0.9 }) do
			table.insert(ends, (frame * CFrame.new(x * size.X, y * size.Y, size.Z / 2 + 0.5)).Position)
		end
	end
	return ends
end

local function baseOf(model)
	local base = model
	while base.Parent and base.Parent.Name ~= "HomeBases" and base.Parent ~= workspace do
		base = base.Parent
	end
	return base
end

-- Что прячется целиком вместе с деталью: другой дом двора или мелкая вещь вроде жаровни. nil — стена замка, скала
local function groupOf(p, base)
	local m, small = p:FindFirstAncestorWhichIsA("Model"), nil
	while m and m ~= base do
		if m:GetAttribute("Look") then
			return m
		elseif not small and m:GetExtentsSize().Magnitude < 24 then
			small = m
		end
		m = m:FindFirstAncestorWhichIsA("Model")
	end
	return small
end

-- Крупные стены вокруг здания: сквозь них камера не смотрит, иначе в кадре вырезанный кусок (отзыв ilias, 28.12.2026)
local walls = {} -- дом -> список, пока редактор открыт
local function wallsOf(model)
	if not walls[model] then
		local base, at, list = baseOf(model), model:GetAttribute("LookFrame").Position, {}
		for _, p in ipairs(base:GetDescendants()) do
			if p:IsA("BasePart") and p.Transparency < 1 and p.Size.Magnitude > 6 and (p.Position - at).Magnitude < 150
				and not p:IsDescendantOf(model) and not groupOf(p, base) then
				table.insert(list, p)
			end
		end
		walls[model] = list
	end
	return walls[model]
end

local function clear(model, eye, ends)
	for _, p in ipairs(wallsOf(model)) do
		for _, to in ipairs(ends) do
			if crosses(p, eye, to) then
				return false
			end
		end
	end
	return true
end

-- Двор тесный: соседние дома, жаровни и деревья между камерой и зданием прячем, пока камера стоит здесь
local function clearView(model, cam, fov, aspect, frame, size)
	local eye = cam.Position
	unhide()
	local ends, base = facePoints(frame, size), baseOf(model)
	-- по краям кадра ближе здания торчат куски соседних домов (угол главной башни у «Пагоды», Studio, 9939dfec): прячем
	-- соседа целиком. Стены двора так не прячем: видна дыра. Вокруг самой главной башни двор остаётся, она далеко
	local wide = {}
	if not string.find(tostring(model:GetAttribute("Look")), "_Citadel$") then
		local deep = -cam:PointToObjectSpace(frame.Position).Z
		local tan = math.tan(math.rad(fov) / 2)
		for x = -1, 1, 0.2 do
			for y = -1, 1, 0.25 do
				table.insert(wide, cam * Vector3.new(x * deep * tan * aspect, y * deep * tan, -deep))
			end
		end
	end
	local whole = {}
	for _, p in ipairs(base:GetDescendants()) do
		if p:IsA("BasePart") and p.Transparency < 1 and not p:IsDescendantOf(model) then
			for _, to in ipairs(ends) do
				if crosses(p, eye, to) then
					local group = groupOf(p, base)
					if group then
						whole[group] = true
					else
						hiddenParts[p] = true
					end
					break
				end
			end
			for _, to in ipairs(wide) do
				if crosses(p, eye, to) then
					local group = groupOf(p, base)
					if group then
						whole[group] = true
					end
					break
				end
			end
		end
	end
	for group in pairs(whole) do
		for _, p in ipairs(group:GetDescendants()) do
			if p:IsA("BasePart") then
				hiddenParts[p] = true
			end
		end
	end
	for p in pairs(hiddenParts) do
		fade(p, true)
	end
end

-- Где стоять камере, чтобы здание целиком поместилось в свободной части экрана слева от панели
local function facadeView(model, aspect)
	local frame, size = model:GetAttribute("LookFrame"), model:GetAttribute("LookSize")
	local extra = Looks.Extra["facade_" .. tostring(model:GetAttribute("Look"))]
	if extra then -- другой дом бывает выше и шире: камера одна на оба, при примерке не прыгает
		size = size:Max(Vector3.new(extra.size[1], extra.size[2], extra.size[3]))
	end
	local function place(eye, target, fov)
		local cf = CFrame.lookAt(eye.Position, target.Position)
		local tan = math.tan(math.rad(fov) / 2)
		-- камера сдвинута вправо, чтобы дом встал в середину свободной части. Ближние углы дома уходят при этом сильнее
		-- середины и срезались («Коралловый дворец», 568×320), поэтому сдвиг не больше, чем они позволяют, а если тесно, угол шире
		local shift = (eye.Position - target.Position).Magnitude * tan * aspect * panelShare
		while true do
			local least, most = -math.huge, math.huge
			for _, x in ipairs({ -0.5, 0.5 }) do
				for _, y in ipairs({ 0, 1 }) do
					for _, z in ipairs({ -0.5, 0.5 }) do
						local p = cf:PointToObjectSpace((frame * CFrame.new(x * size.X, y * size.Y, z * size.Z)).Position)
						local reach = math.max(-p.Z, 1) * tan * aspect * 0.98
						least, most = math.max(least, p.X - reach * (1 - 2 * panelShare)), math.min(most, p.X + reach)
					end
				end
			end
			if least <= most or fov >= WIDEST then
				return cf * CFrame.new(math.min(math.max(shift, least), most), 0, 0), fov
			end
			fov = math.min(WIDEST, fov + 1)
			tan = math.tan(math.rad(fov) / 2)
			shift = (eye.Position - target.Position).Magnitude * tan * aspect * panelShare
		end
	end
	if string.find(tostring(model:GetAttribute("Look")), "_Citadel$") then
		-- Цитадель выше всех, а двор до ворот около 66 стадов: камера стоит во дворе почти у земли и смотрит снизу вверх
		local fov = math.max(CITADEL_FOV, math.deg(2 * math.atan(24 / 60 / (aspect * (1 - panelShare)))))
		return place(frame * CFrame.Angles(0, math.rad(-13), 0) * CFrame.new(0, 13, 59), frame * CFrame.new(0, 27, 0), fov)
	end
	local tan = math.tan(math.rad(FOV) / 2)
	local wide = size.X * 0.86 + size.Z * 0.5 -- дом виден под углом 30 градусов
	local dist = math.max(size.Y * 1.3 / (2 * tan), wide * 1.12 / (2 * tan * aspect * (1 - panelShare))) + size.Z * 0.35
	local target = frame * CFrame.new(0, size.Y * 0.5, 0)
	local ends = facePoints(frame, model:GetAttribute("LookSize"))
	-- ближний нижний край дома крупнее середины: если он не входит в кадр, угол шире (отчёт dot 426)
	local function fit(eye, fov)
		local view, need = CFrame.lookAt(eye.Position, target.Position), math.tan(math.rad(fov) / 2)
		for _, x in ipairs({ -0.5, 0.5 }) do
			for _, y in ipairs({ 0, 1 }) do
				for _, z in ipairs({ -0.5, 0.5 }) do
					local p = view:PointToObjectSpace((frame * CFrame.new(x * size.X, y * size.Y, z * size.Z)).Position)
					need = math.max(need, math.abs(p.Y) / math.max(-p.Z, 1) * 1.03)
				end
			end
		end
		return place(eye, target, math.deg(2 * math.atan(need)))
	end
	local first = nil
	for _, near in ipairs({ 1, 0.8, 0.66 }) do -- если отовсюду мешает стена, подходим ближе с более широким углом
		for _, turn in ipairs({ -30, 30, -14, 14 }) do
			local eye = frame * CFrame.Angles(0, math.rad(turn), 0) * CFrame.new(0, size.Y * 0.62, dist * near)
			first = first or eye
			if clear(model, eye.Position, ends) then
				return fit(eye, math.deg(2 * math.atan(tan / near)))
			end
		end
	end
	return fit(first, FOV)
end

-- Из угла у двери на всю комнату
local function roomView(model, aspect)
	local frame, size = model:GetAttribute("InteriorFrame"), model:GetAttribute("InteriorSize")
	local room = frame * CFrame.Angles(0, math.pi, 0)
	local eye = (room * CFrame.new(-size.X * 0.12, size.Y * 0.64, size.Z / 2 - 1.1)).Position
	local cf = CFrame.lookAt(eye, (room * CFrame.new(size.X * 0.14, size.Y * 0.36, -size.Z / 2)).Position)
	-- поворот вправо: середина комнаты встаёт в середину экрана, свободную от панели. Сдвинуть камеру нельзя, там стена
	local turn = math.atan(math.tan(math.rad(ROOM_FOV) / 2) * aspect * panelShare)
	return CFrame.new(eye) * CFrame.Angles(0, -turn, 0) * cf.Rotation, ROOM_FOV
end

-- В комнате можно осмотреться, ведя пальцем или мышью: на телефоне часть мебели закрывает панель (отчёт dot 427)
local LOOK_RATE, LOOK_YAW, LOOK_PITCH = 0.3, 60, 22 -- градусов на точку экрана и пределы в стороны и вверх-вниз
local look = nil -- { base, yaw, pitch } у экрана интерьера
local drag = nil -- { input, at }: чем ведут и откуда
local function lookAround(delta)
	look.yaw = math.clamp(look.yaw + delta.X * LOOK_RATE, -LOOK_YAW, LOOK_YAW)
	look.pitch = math.clamp(look.pitch + delta.Y * LOOK_RATE, -LOOK_PITCH, LOOK_PITCH)
	local base = look.base
	workspace.CurrentCamera.CFrame = CFrame.new(base.Position) * CFrame.Angles(0, math.rad(look.yaw), 0) * base.Rotation
		* CFrame.Angles(math.rad(look.pitch), 0, 0)
end

-- Между зданиями камера летит, но не сквозь дом или стену: тогда кадр просто сменяется (Studio, 9939dfec)
local function blocked(model, from, to)
	for _, h in ipairs(houses) do
		local frame, size = h.model:GetAttribute("LookFrame"), h.model:GetAttribute("LookSize")
		local other = LookDraw.now(h.model, "facade") and Looks.Extra["facade_" .. h.model:GetAttribute("Look")]
		if other then -- второй дом бывает больше обычного
			size = size:Max(Vector3.new(other.size[1], other.size[2], other.size[3]))
		end
		if crosses({ CFrame = frame * CFrame.new(0, size.Y / 2, 0), Size = size }, from, to) then
			return true
		end
	end
	return not clear(model, from, { to })
end

local function point(jump)
	local camera, m = workspace.CurrentCamera, house().model
	if showing and showing ~= m then
		showing:SetAttribute("LookEditing", nil)
	end
	showing = m
	m:SetAttribute("LookEditing", part)
	LookDraw.prepare(m)
	-- угол камеры Roblox считает по всему экрану, вместе с полосой под вырез, а не по месту для окон
	local screen = camera.ViewportSize
	local aspect = screen.X / math.max(screen.Y, 1)
	local to, fov
	if part == "interior" then
		unhide()
		hideHero()
		to, fov = roomView(m, aspect)
		look = { base = to, yaw = 0, pitch = 0 }
		jump = true -- сквозь стену не летаем
	else
		look = nil
		to, fov = facadeView(m, aspect)
		jump = jump or blocked(m, camera.CFrame.Position, to.Position)
		clearView(m, to, fov, aspect, m:GetAttribute("LookFrame"), m:GetAttribute("LookSize"))
	end
	if jump then
		fly = nil
		camera.CFrame, camera.FieldOfView = to, fov
	else
		fly = { from = camera.CFrame, fromFov = camera.FieldOfView, to = to, toFov = fov, t = 0 }
	end
end

------------------------------------------------------------------
-- Открыть и закрыть
------------------------------------------------------------------
local function close()
	if not on then
		return
	end
	on, fly, message = false, nil, nil
	look, drag = nil, nil
	want = {}
	unhide()
	-- примерка снята: дальше домом снова управляет HomeLooks по выбору хозяина
	for _, h in ipairs(houses) do
		h.model:SetAttribute("LookEditing", nil)
		LookDraw.set(h.model, "facade", h.model:GetAttribute("LookFacade") and h.model:GetAttribute("Look") or nil)
		LookDraw.set(h.model, "interior", nil)
	end
	showing = nil
	walls = {}
	for _, c in ipairs({ plain, extra }) do
		if c.stage then
			c.stage.destroy()
			c.stage, c.stageKey = nil, nil
		end
	end
	for i = #cleanup, 1, -1 do
		cleanup[i]()
	end
	cleanup = {}
end

local function housesOf()
	local found, list = {}, {}
	local origin = player:GetAttribute("HomeOrigin")
	for _, m in ipairs(CollectionService:GetTagged("LookHouse")) do
		local frame = m:GetAttribute("LookFrame")
		if m:IsDescendantOf(workspace) and typeof(frame) == "CFrame" and typeof(origin) == "CFrame"
			and (frame.Position - origin.Position).Magnitude < 500 then
			found[m:GetAttribute("Look")] = m
		end
	end
	for _, info in ipairs(Looks.Buildings[race] or {}) do
		local m = found[race .. "_" .. info.id]
		if m then
			table.insert(list, { info = info, model = m })
		end
	end
	return list
end

local function open()
	local root = player.Character and player.Character.PrimaryPart
	local camera = workspace.CurrentCamera
	-- ответ сервера мог опоздать: герой уже в матче, на Арене или по дороге из замка
	if on or not root or not camera or not player:GetAttribute("InHomeBase") or player:GetAttribute("HomeOrigin") == nil
		or player:GetAttribute("MatchSide") ~= nil or player:GetAttribute("InTrials") ~= nil then
		return
	end
	race = player:GetAttribute("HomeRace")
	houses = housesOf()
	if #houses == 0 then
		return
	end
	on, part, tried, message, index = true, "facade", nil, nil, 1
	for i, h in ipairs(houses) do -- открываем на здании, у которого уже есть второй облик
		if Looks.Extra[Looks.id("facade", race, h.info.id)] then
			index = i
			break
		end
	end
	-- джойстик и прыжок: Roblox сам включал их обратно, если выключить только окно (Studio, 9939dfec)
	local touch = GuiService.TouchControlsEnabled
	GuiService.TouchControlsEnabled = false
	table.insert(cleanup, function()
		GuiService.TouchControlsEnabled = touch
	end)
	-- надпись «Замок игрока …» над главной башней попадала в кадр
	local base = baseOf(houses[1].model)
	local function hideSign(g)
		if g:IsA("BillboardGui") and g.Enabled then
			g.Enabled = false
			table.insert(cleanup, function()
				g.Enabled = true
			end)
		end
	end
	for _, g in ipairs(base:GetDescendants()) do
		hideSign(g)
	end
	local late = base.DescendantAdded:Connect(hideSign) -- надпись могла приехать позже
	table.insert(cleanup, function()
		late:Disconnect()
	end)
	local hiddenGuis = {}
	for _, g in ipairs(player.PlayerGui:GetChildren()) do
		if g:IsA("ScreenGui") and g ~= gui and g.Enabled then
			g.Enabled = false
			table.insert(hiddenGuis, g)
		end
	end
	-- список игроков и чат Roblox лежат поверх любых окон: на ПК список закрывал крестик
	for _, name in ipairs({ "PlayerList", "Chat" }) do
		CoreCorner.hold(name, "architect", true)
		table.insert(cleanup, function()
			CoreCorner.hold(name, "architect", false)
		end)
	end
	local anchored, kind, fov, cf = root.Anchored, camera.CameraType, camera.FieldOfView, camera.CFrame
	root.Anchored = true
	ProximityPromptService.Enabled = false
	camera.CameraType = Enum.CameraType.Scriptable
	gui.Enabled = true
	player:SetAttribute("LookEditor", true) -- HomeQuestUI убирает пунктир и отметки: они попадали в кадр
	table.insert(cleanup, function()
		gui.Enabled = false
		player:SetAttribute("LookEditor", nil)
		for _, g in ipairs(hiddenGuis) do
			g.Enabled = true
		end
		ProximityPromptService.Enabled = true
		root.Anchored = anchored
		camera.CameraType = kind == Enum.CameraType.Scriptable and Enum.CameraType.Custom or kind
		camera.FieldOfView, camera.CFrame = fov, cf
	end)
	local function link(c)
		table.insert(cleanup, function()
			c:Disconnect()
		end)
	end
	link(RunService.RenderStepped:Connect(function(dt)
		for _, c in ipairs({ plain, extra }) do
			if c.stage and c.frame.Visible then
				c.stage.step(os.clock())
			end
		end
		if loading and LookDraw.now(house().model, part) then
			refresh()
		end
		if fly then
			fly.t = math.min(1, fly.t + math.min(dt, 0.1) / FLY)
			local a = fly.t * fly.t * (3 - 2 * fly.t)
			camera.CFrame = fly.from:Lerp(fly.to, a)
			camera.FieldOfView = fly.fromFov + (fly.toFov - fly.fromFov) * a
			if fly.t >= 1 then
				fly = nil
			end
		end
	end))
	-- матч забрал игрока, вышел из замка или герой переродился: редактор закрывается сам
	for _, name in ipairs({ "MatchSide", "HomeOrigin", "InTrials", "InHomeBase" }) do
		link(player:GetAttributeChangedSignal(name):Connect(close))
	end
	link(player.CharacterAdded:Connect(close))
	local humanoid = player.Character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		link(humanoid.Died:Connect(close))
	end
	for _, h in ipairs(houses) do -- замок перестроили: прежних домов больше нет
		link(h.model.AncestryChanged:Connect(function()
			if not h.model:IsDescendantOf(workspace) then
				close()
			end
		end))
	end
	layout()
	point(true)
	refresh()
end

local function step(by)
	if on and part == "facade" and #houses > 1 then
		-- примерка на прежнем здании снимается
		local m = house().model
		LookDraw.set(m, "facade", isOn(lookId()) and m:GetAttribute("Look") or nil)
		index = (index - 1 + by) % #houses + 1
		tried, message = nil, nil
		point(false)
		refresh()
	end
end

------------------------------------------------------------------
-- Кнопки
------------------------------------------------------------------
left.Activated:Connect(function()
	step(-1)
end)
right.Activated:Connect(function()
	step(1)
end)
closeButton.Activated:Connect(close)
switch.Activated:Connect(function()
	if not on then
		return
	end
	local m = house().model
	LookDraw.set(m, part, isOn(lookId()) and m:GetAttribute("Look") or nil)
	part = part == "facade" and "interior" or "facade"
	tried, message = nil, nil
	point(true)
	refresh()
end)
plain.frame.Activated:Connect(function()
	tried, message = false, nil
	refresh()
end)
extra.frame.Activated:Connect(function()
	tried, message = true, nil
	refresh()
end)
put.Activated:Connect(function()
	if not on or tried == nil then
		return
	end
	local id = lookId()
	want[id] = { tried, os.clock() + 4 } -- сразу показываем новым; не подтвердит сервер — вернётся само
	HomeEvent:FireServer("setLook", { id, tried })
	tried, message = nil, DONE
	refresh()
	task.delay(4.1, refresh)
end)
buySeals.Activated:Connect(function()
	local data = ProfileClient.profile
	local s = on and not pending and data and Economy.view(data, lookId(), os.time())
	if not s or s.owned or s.locked or data.currencies.seals < s.price then
		return
	end
	seq = seq % 99999 + 1
	asking = s.id
	pending = 900000 + seq -- у лавки свои номера с единицы, чужой ответ она не примет
	local asked = pending
	message = "Сохраняем…"
	refresh()
	ShopEvent:FireServer("buy", s.id, s.key, asked, s.price)
	task.delay(6, function()
		if pending == asked then
			pending, message = nil, "Ответ задерживается."
			refresh()
		end
	end)
end)
buyRobux.Activated:Connect(function()
	local product = on and Products[lookId()] or 0
	if on and ProfileClient.test then -- Roblox списал бы настоящие Robux, а покупка ушла бы в настоящий профиль (отчёт dot 441)
		message = "Тестовый режим: без Robux."
		refresh()
	elseif on and product == 0 then -- товар в кабинете Roblox создаёт владелец при публикации
		message = "Откроется с выходом игры."
		refresh()
	elseif product ~= 0 then
		paidFor = lookId()
		MarketplaceService:PromptProductPurchase(player, product)
	end
end)
ShopEvent.OnClientEvent:Connect(function(out)
	if type(out) ~= "table" or (not out.paid and out.request ~= pending) then
		return
	end
	local id = nil
	if out.paid then
		id, paidFor = paidFor, nil
	else
		id, pending, asking = asking, nil, nil
	end
	if on and id then
		message = out.ok and BOUGHT or tostring(out.text)
		tried = nil
		if out.ok then
			want[id] = { true, os.clock() + 4 } -- копия профиля может прийти позже ответа
			HomeEvent:FireServer("setLook", { id, true }) -- сервер обновит дом для гостей
		end
		refresh()
	end
end)
HomeEvent.OnClientEvent:Connect(function(s)
	if type(s) == "table" and s.popup and s.popup.kind == "architect" then
		open()
	end
end)
ProfileClient.onChanged(refresh)
UserInputService.InputBegan:Connect(function(input, taken)
	if not on or taken then
		return
	elseif input.KeyCode == Enum.KeyCode.Left or input.KeyCode == Enum.KeyCode.A or input.KeyCode == Enum.KeyCode.DPadLeft then
		step(-1)
	elseif input.KeyCode == Enum.KeyCode.Right or input.KeyCode == Enum.KeyCode.D or input.KeyCode == Enum.KeyCode.DPadRight then
		step(1)
	elseif input.KeyCode == Enum.KeyCode.ButtonB or input.KeyCode == Enum.KeyCode.X or input.KeyCode == Enum.KeyCode.Backspace then
		close()
	end
end)

-- Нажатие ловим сами, даже если его забрал джойстик Roblox: в комнате герой всё равно стоит
UserInputService.InputBegan:Connect(function(input)
	local touch = input.UserInputType == Enum.UserInputType.Touch
	if on and look and not drag and (touch or input.UserInputType == Enum.UserInputType.MouseButton1)
		and input.Position.X < panel.AbsolutePosition.X then
		drag = { input = touch and input or nil, at = input.Position }
	end
end)
UserInputService.InputChanged:Connect(function(input)
	if drag and look and (input == drag.input or not drag.input and input.UserInputType == Enum.UserInputType.MouseMovement) then
		lookAround(input.Position - drag.at)
		drag.at = input.Position
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if drag and (input == drag.input or not drag.input and input.UserInputType == Enum.UserInputType.MouseButton1) then
		drag = nil
	end
end)

gui.Parent = player:WaitForChild("PlayerGui")

------------------------------------------------------------------
-- Указатель над столом: виден хозяину сквозь стены от самой пристани, иначе редактор не найти (отзыв ilias, 28.12.2026)
------------------------------------------------------------------
local mark = make("BillboardGui", { Name = "ArchitectMark", ResetOnSpawn = false, Size = UDim2.fromOffset(176, 72), StudsOffset = Vector3.new(0, 3.4, 0),
	AlwaysOnTop = true, LightInfluence = 0, MaxDistance = 600, Enabled = false }, player.PlayerGui)
Theme.picture(mark, "Icon", "castle", 34, nil, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0) })
for i, line in ipairs({ "Облики домов", "Стол архитектора" }) do
	local l = text(mark, "Line" .. i, i == 1 and 17 or 13, i == 1 and Glass.GOLD or Glass.TEXT)
	l.Position, l.Size = UDim2.fromOffset(0, i == 1 and 34 or 54), UDim2.new(1, 0, 0, i == 1 and 20 or 16)
	l.Text, l.TextXAlignment, l.TextStrokeTransparency = line, Enum.TextXAlignment.Center, 0.2
end
local MARK_NEAR = 9 -- ближе у стола уже видна его кнопка
-- вторым приходит кнопка стола управляющего: он стоит рядом в том же зале
local function deskHandle()
	local origin, bases = player:GetAttribute("HomeOrigin"), workspace:FindFirstChild("HomeBases")
	local base = origin and bases and bases:FindFirstChild("HomeBase_" .. player.UserId)
	local at = base and base:GetAttribute("Origin")
	if not at or (at.Position - origin.Position).Magnitude >= 1 then
		return nil -- в гостях: чужие дома не меняют
	end
	local desk, steward = base:FindFirstChild("ArchitectDesk", true), base:FindFirstChild("QuestDesk")
	return desk and desk:FindFirstChild("Handle"), steward and steward:FindFirstChild("DeskHandle")
end
local handle, stewardHandle = nil, nil
-- Столы в зале близко, и Roblox показывал кнопку дальнего. Работает кнопка только того, к которому герой ближе
local DESK_BIAS = 2 -- стол управляющего посередине зала и отбирал кнопку: вне заданий стол архитектора важнее
local function pickPrompt(at, step)
	local mine = handle and handle:FindFirstChild("ArchitectPrompt")
	local other = stewardHandle and stewardHandle:FindFirstChild("WorkPrompt")
	if mine and other then
		local near = (handle.Position - at).Magnitude < (stewardHandle.Position - at).Magnitude + (step and 0 or DESK_BIAS)
		mine.Enabled, other.Enabled = near, not near
	end
end
local function updateMark()
	local data, root = ProfileClient.profile, player.Character and player.Character.PrimaryPart
	local home = data and root and player:GetAttribute("InHomeBase") and player:GetAttribute("HomeRace")
	if home and (not handle or not handle:IsDescendantOf(workspace) or mark:GetAttribute("Race") ~= home) then
		handle, stewardHandle = deskHandle()
		mark:SetAttribute("Race", home)
	end
	local step = home and HomeQuest.step(data, home)
	if home then
		pickPrompt(root.Position, step)
	end
	-- пока идёт квест базы, к цели ведёт его пунктир, второй указатель только мешает
	if on or not home or step and step ~= "talk" then
		mark.Enabled = false
		return
	end
	mark.Adornee = handle
	mark.Enabled = handle ~= nil and (handle.Position - root.Position).Magnitude > MARK_NEAR
end
task.spawn(function()
	while true do
		updateMark()
		task.wait(0.2)
	end
end)
UiFit.onResize(gui, function()
	layout()
	if on then
		point(true)
		refresh()
	end
end)
