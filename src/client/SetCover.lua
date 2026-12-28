-- ModuleScript "SetCover" -> StarterPlayerScripts.Client
-- Живая обложка платного набора в лавке гоблина: объёмные предметы парят перед нашими местами, а место за ними живёт
-- (просьба ilias, 28.12). Чем дороже набор, тем эпичнее фон:
--   arena — день на арене: огонь в чашах и пыль;
--   base  — свой замок на закате: солнце, облака в два слоя, искры в воздухе;
--   night — пещера Полуночи: лучи от призрака, летучие мыши, туман, зарницы и искры снизу вверх.
-- Для печатей фон без картинки: сияние сильнее от горсти к сундуку (seals1, seals2, seals3).
--   local cover = SetCover.new(card, "arena", { Size = ..., Position = ... }, { { stage = "Dummy", icon = "unit_spear" }, ... })
--   cover.step(now)   каждый кадр, пока карточка видна
--   cover.destroy()
-- Ничего не крутим через Rotation: повёрнутое рамка не обрезает. На лёгкой графике предметы стоят лицом к зрителю
-- (ItemStage), фон движется, но частиц вдвое меньше и зарниц нет.
-- Фоны: tools/covers/make_covers.py, номера вписывает tools/covers/upload_covers.py.

local ItemStage = require(script.Parent:WaitForChild("ItemStage"))
local LiteMode = require(script.Parent:WaitForChild("LiteMode"))

local SetCover = {}

SetCover.Images = {
	arena = "rbxassetid://85303978520445",
	base = "rbxassetid://129188899197038",
	night = "rbxassetid://79711278776167",
	clouds = "rbxassetid://133131292917506",
	rays = "rbxassetid://82443798255889",
	bat = "rbxassetid://97209061151130",
	glow = "rbxassetid://89446272746723", -- мягкое пятно света (StrikeFx.TEX.glow)
}
local IMG = SetCover.Images
local ART_W, ART_H = 768, 540 -- размер картинок места
local SEEN = 0.9 -- какая доля картинки видна: остальное — запас на движение камеры

local rgb = Color3.fromRGB
-- glows: пятна света, x и y в долях картинки места (с местом и едут), size в долях ширины обложки, flicker — дрожит, как огонь
-- motes: частицы: сколько, цвет, скорость вверх в долях высоты в секунду (минус — падают), размер
local KINDS = {
	arena = {
		art = "arena", drift = 0.25, zoom = 0.015,
		glows = {
			{ x = 0.361, y = 0.655, size = 0.34, color = rgb(255, 150, 60), alpha = 0.35, flicker = true },
			{ x = 0.664, y = 0.655, size = 0.34, color = rgb(255, 150, 60), alpha = 0.35, flicker = true },
		},
		motes = { n = 10, color = rgb(255, 214, 150), up = 0.05, size = 2 },
	},
	base = {
		art = "base", drift = 0.3, zoom = 0.03,
		sky = { rgb(92, 104, 176), rgb(244, 142, 92), rgb(255, 214, 140) },
		sun = { x = 0.5, y = 0.36, size = 1.15, color = rgb(255, 226, 150) },
		clouds = {
			{ y = 0.02, h = 0.34, speed = 0.018, color = rgb(255, 206, 170), alpha = 0.55 },
			{ y = 0.14, h = 0.44, speed = 0.035, color = rgb(255, 236, 214), alpha = 0.75 },
		},
		motes = { n = 16, color = rgb(255, 222, 130), up = 0.07, size = 3 },
		-- постройки ниже и мельче: за ними виден сам замок
		places = { { x = 0.2, y = 0.75, w = 0.42, h = 0.42, z = 8 }, { x = 0.52, y = 0.66, w = 0.46, h = 0.46, z = 6 }, { x = 0.82, y = 0.76, w = 0.38, h = 0.44, z = 8 } },
	},
	night = {
		art = "night", drift = 0.35, zoom = 0.05,
		glows = {
			{ x = 0.5, y = 0.24, size = 0.95, color = rgb(90, 220, 255), alpha = 0.45 },
			{ x = 0.305, y = 0.64, size = 0.24, color = rgb(190, 235, 255), alpha = 0.4, flicker = true },
			{ x = 0.69, y = 0.64, size = 0.24, color = rgb(190, 235, 255), alpha = 0.4, flicker = true },
		},
		rays = { x = 0.5, y = 0.24, size = 1.9, color = rgb(150, 235, 255), alpha = 0.6 },
		fog = { { y = 0.55, h = 0.5, speed = 0.03, color = rgb(120, 110, 230), alpha = 0.4 }, { y = 0.7, h = 0.45, speed = -0.05, color = rgb(90, 190, 240), alpha = 0.4 } },
		bats = 5,
		flash = rgb(190, 225, 255),
		halo = rgb(120, 220, 255),
		motes = { n = 26, color = rgb(140, 240, 255), up = 0.16, size = 3 },
		-- замок Полуночи сзади, перед ним сила и во всю ширину крылатая рамка
		places = { { x = 0.2, y = 0.42, w = 0.4, h = 0.46, z = 6 }, { x = 0.67, y = 0.36, w = 0.6, h = 0.6, z = 6 }, { x = 0.5, y = 0.76, w = 0.7, h = 0.46, z = 9 } },
	},
	seals1 = { fill = rgb(44, 26, 36), glows = { { x = 0.5, y = 0.6, size = 0.7, color = rgb(210, 60, 60), alpha = 0.35 } }, motes = { n = 4, color = rgb(255, 150, 130), up = 0.12, size = 2 } },
	seals2 = { fill = rgb(56, 30, 34), glows = { { x = 0.5, y = 0.6, size = 0.9, color = rgb(255, 120, 60), alpha = 0.5 } }, motes = { n = 9, color = rgb(255, 200, 120), up = 0.18, size = 2 } },
	seals3 = { fill = rgb(70, 36, 30), glows = { { x = 0.5, y = 0.55, size = 1.1, color = rgb(255, 190, 80), alpha = 0.6 } },
		rays = { x = 0.5, y = 0.55, size = 1.5, color = rgb(255, 220, 130), alpha = 0.55 }, motes = { n = 16, color = rgb(255, 226, 140), up = 0.26, size = 3 } },
}

-- Места предметов: x, y — середина в долях обложки, w, h — размер, z — кто ближе. Средний стоит сзади и крупнее
local PLACES = {
	{ { x = 0.5, y = 0.53, w = 0.94, h = 0.92, z = 6 } },
	{ { x = 0.3, y = 0.6, w = 0.52, h = 0.62, z = 6 }, { x = 0.71, y = 0.6, w = 0.52, h = 0.62, z = 6 } },
	{ { x = 0.19, y = 0.71, w = 0.42, h = 0.5, z = 8 }, { x = 0.5, y = 0.53, w = 0.62, h = 0.72, z = 6 }, { x = 0.81, y = 0.71, w = 0.42, h = 0.5, z = 8 } },
}

local function make(className, props, parent)
	local inst = Instance.new(className)
	if inst:IsA("GuiObject") then
		inst:SetAttribute("ThemeRole", "deco") -- тема интерфейса обложку не перекрашивает
		inst.BorderSizePixel = 0
		inst.BackgroundTransparency = 1
	end
	for k, v in pairs(props) do
		inst[k] = v
	end
	inst.Parent = parent
	return inst
end

-- Постоянная случайность: у частицы и мыши свой путь, одинаковый при каждом открытии
local function noise(i, salt)
	local v = math.sin(i * 12.9898 + salt * 78.233) * 43758.5453
	return v - math.floor(v)
end

local function picture(parent, image, color, z, props)
	local img = make("ImageLabel", { Name = "Layer", Image = image, ImageColor3 = color, AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = z }, parent)
	for k, v in pairs(props or {}) do
		img[k] = v
	end
	return img
end

function SetCover.new(parent, kind, props, parts)
	local look = KINDS[kind]
	local w, h = props.Size.X.Offset, props.Size.Y.Offset
	local frame = make("Frame", { Name = "Cover", ClipsDescendants = true, ZIndex = 1 }, parent)
	for k, v in pairs(props) do
		frame[k] = v
	end
	local steps = {} -- что двигать каждый кадр: function(t, lite)

	-- Фон. Картинка ровно по рамке (углы скруглены), движется окно внутри неё: камера медленно ходит и дышит
	local backing = make("Frame", { Name = "Sky", Size = UDim2.fromScale(1, 1), ZIndex = 1, BackgroundTransparency = 0, BackgroundColor3 = look.fill or rgb(20, 24, 34) }, frame)
	make("UICorner", { CornerRadius = UDim.new(0, 6) }, backing)
	if look.sky then
		backing.BackgroundColor3 = Color3.new(1, 1, 1)
		make("UIGradient", { Rotation = 90, Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, look.sky[1]), ColorSequenceKeypoint.new(0.45, look.sky[2]), ColorSequenceKeypoint.new(1, look.sky[3]) }) }, backing)
	end
	-- точка картинки места (доли) -> точка обложки в пикселях
	local seenX, seenY, offX, offY = 1, 1, 0, 0
	local function onArt(x, y)
		return (x - offX) / seenX * w, (y - offY) / seenY * h
	end
	if look.art then
		local art = picture(frame, IMG[look.art], Color3.new(1, 1, 1), 3, { Name = "Art", Size = UDim2.fromScale(1, 1), AnchorPoint = Vector2.zero })
		make("UICorner", { CornerRadius = UDim.new(0, 6) }, art)
		table.insert(steps, function(t)
			local seen = SEEN - look.zoom * (1 + math.sin(t * 0.35)) / 2
			seenX, seenY = seen, math.min(1, seen * (h / w) * (ART_W / ART_H))
			offX = (1 - seenX) * (0.5 + 0.5 * math.sin(t * look.drift))
			offY = (1 - seenY) * (0.5 + 0.3 * math.sin(t * look.drift * 0.7 + 1))
			art.ImageRectOffset = Vector2.new(offX * ART_W, offY * ART_H)
			art.ImageRectSize = Vector2.new(seenX * ART_W, seenY * ART_H)
		end)
	end

	if look.sun then
		local s = look.sun
		local sun = picture(frame, IMG.glow, s.color, 2)
		table.insert(steps, function(t)
			local r = w * s.size * (1 + 0.06 * math.sin(t * 0.9))
			local x, y = onArt(s.x, s.y)
			sun.Size, sun.Position = UDim2.fromOffset(r, r), UDim2.fromOffset(x, y)
			sun.ImageTransparency = 0.12 + 0.08 * math.sin(t * 0.9 + 1)
		end)
	end

	-- Облака и туман: две одинаковые картинки в ряд, ряд сходится сам с собой
	local function band(c, z)
		local bw = math.ceil(math.max(h * c.h * 3, w))
		local a = picture(frame, IMG.clouds, c.color, z, { AnchorPoint = Vector2.zero, Size = UDim2.fromOffset(bw, h * c.h), ImageTransparency = 1 - c.alpha })
		local b = picture(frame, IMG.clouds, c.color, z, { AnchorPoint = Vector2.zero, Size = UDim2.fromOffset(bw, h * c.h), ImageTransparency = 1 - c.alpha })
		table.insert(steps, function(t)
			local x = -math.floor((t * c.speed * w) % bw) -- целые пиксели: иначе между картинками светится шов
			a.Position, b.Position = UDim2.fromOffset(x, h * c.y), UDim2.fromOffset(x + bw, h * c.y)
		end)
	end
	for _, c in ipairs(look.clouds or {}) do
		band(c, 2)
	end
	for i, c in ipairs(look.fog or {}) do
		band(c, i == 1 and 5 or 9) -- дальний туман за предметами, ближний перед ними
	end

	for i, g in ipairs(look.glows or {}) do
		local spot = picture(frame, IMG.glow, g.color, 4)
		table.insert(steps, function(t)
			local beat = g.flicker and 0.5 + 0.3 * math.sin(t * 9 + i * 2) + 0.2 * math.sin(t * 23 + i) or 0.5 + 0.5 * math.sin(t * 1.3 + i)
			local r = w * g.size * (0.92 + 0.12 * beat)
			local x, y = onArt(g.x, g.y)
			spot.Size, spot.Position = UDim2.fromOffset(r, r), UDim2.fromOffset(x, y)
			spot.ImageTransparency = 1 - g.alpha * (0.6 + 0.4 * beat)
		end)
	end

	-- Лучи: два веера, второй отражён; один гаснет, другой загорается, и кажется, что свет поворачивается
	if look.rays then
		local s = look.rays
		for i = 1, 2 do
			local fan = picture(frame, IMG.rays, s.color, 4, i == 2 and { ImageRectOffset = Vector2.new(512, 0), ImageRectSize = Vector2.new(-512, 512) } or nil)
			table.insert(steps, function(t)
				local beat = 0.5 + 0.5 * math.sin(t * 0.8 + i * math.pi)
				local r = w * s.size * (0.9 + 0.2 * beat)
				local x, y = onArt(s.x, s.y)
				fan.Size, fan.Position = UDim2.fromOffset(r, r), UDim2.fromOffset(x, y)
				fan.ImageTransparency = 1 - s.alpha * beat
			end)
		end
	end

	for i = 1, look.bats or 0 do
		local bat = picture(frame, IMG.bat, rgb(16, 12, 34), i % 2 == 0 and 5 or 10)
		local far = 0.6 + 0.7 * noise(i, 1)
		table.insert(steps, function(t)
			local p = (t * (0.07 + 0.05 * noise(i, 2)) + noise(i, 3)) % 1
			if i % 2 == 0 then
				p = 1 - p
			end
			local y = 0.12 + 0.4 * noise(i, 4) + 0.07 * math.sin(t * 1.7 + i * 2)
			local flap = 0.62 + 0.38 * math.sin(t * 13 + i * 1.7)
			bat.Size = UDim2.fromOffset(26 * far, 14 * far * flap)
			bat.Position = UDim2.fromOffset((p * 1.3 - 0.15) * w, y * h)
		end)
	end

	-- Частицы. Каждая идёт своей дорогой по кругу: появилась, поднялась, погасла
	if look.motes then
		local m = look.motes
		for i = 1, m.n do
			local r = m.size * (0.6 + 0.8 * noise(i, 5))
			local dot = make("Frame", { Name = "Mote", BackgroundColor3 = m.color, Size = UDim2.fromOffset(r, r), ZIndex = i % 3 == 0 and 10 or 5 }, frame)
			make("UICorner", { CornerRadius = UDim.new(1, 0) }, dot)
			table.insert(steps, function(t, lite)
				dot.Visible = not lite or i % 2 == 1
				local p = (t * m.up * (0.7 + 0.6 * noise(i, 6)) + noise(i, 7)) % 1
				local x = noise(i, 8) + 0.05 * math.sin(t * 1.1 + i)
				dot.Position = UDim2.fromOffset(x * w, (1.02 - p) * h)
				dot.BackgroundTransparency = 1 - 0.9 * math.sin(p * math.pi) * (0.7 + 0.3 * math.sin(t * 5 + i))
			end)
		end
	end

	-- Предметы: тень на земле, у дорогого набора ещё сияние позади; сами медленно парят навстречу движению фона
	local stages = {}
	local places = look.places and #look.places == #parts and look.places or PLACES[#parts]
	for i, part in ipairs(parts) do
		local at = places[i]
		if look.halo then
			local halo = picture(frame, IMG.glow, look.halo, at.z - 1)
			table.insert(steps, function(t)
				local r = w * at.w * (1.05 + 0.08 * math.sin(t * 2 + i))
				halo.Size, halo.Position = UDim2.fromOffset(r, r), UDim2.fromOffset(at.x * w, at.y * h)
				halo.ImageTransparency = 0.5 + 0.12 * math.sin(t * 2 + i)
			end)
		end
		local shadow = look.art and picture(frame, IMG.glow, Color3.new(), at.z - 1)
		local stage = ItemStage.new(frame, part.stage, part.icon, { Size = UDim2.fromOffset(at.w * w, at.h * h), AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = at.z })
		table.insert(stages, stage)
		table.insert(steps, function(t)
			local lift = math.sin(t * 1.5 + i * 2.1)
			local x = at.x * w - math.sin(t * (look.drift or 0)) * w * 0.012 * (at.z - 4)
			stage.view.Position = UDim2.fromOffset(x, at.y * h + lift * h * 0.018)
			if shadow then
				local r = at.w * w * (0.95 + 0.06 * lift)
				shadow.Size, shadow.Position = UDim2.fromOffset(r, r * 0.26), UDim2.fromOffset(x, (at.y + at.h * 0.46) * h)
				shadow.ImageTransparency = 0.25 - 0.1 * lift
			end
		end)
	end

	-- Зарница: раз в несколько секунд две короткие вспышки
	if look.flash then
		local sheet = make("Frame", { Name = "Flash", Size = UDim2.fromScale(1, 1), BackgroundColor3 = look.flash, ZIndex = 4 }, frame)
		make("UICorner", { CornerRadius = UDim.new(0, 6) }, sheet)
		table.insert(steps, function(t, lite)
			local p = t % 5.2 - 2.4
			local bright = (p > 0 and p < 0.5) and math.max(math.exp(-p * 14), p > 0.16 and 0.7 * math.exp(-(p - 0.16) * 11) or 0) or 0
			sheet.BackgroundTransparency = lite and 1 or 1 - 0.32 * bright
		end)
	end

	local cover = { frame = frame }
	local born = nil
	function cover.step(now)
		born = born or now
		local lite = LiteMode.isOn()
		for _, move in ipairs(steps) do
			move(now - born, lite)
		end
		for _, stage in ipairs(stages) do
			stage.step(now)
		end
	end
	function cover.destroy()
		frame:Destroy()
	end
	return cover
end

return SetCover
