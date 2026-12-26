-- ModuleScript "BossSign" -> StarterPlayerScripts.Client
-- Имя босса малярной кистью прямо в кадре сценки (просьба ilias 24.12). Буквы стоят в мире рядом с боссом, поэтому он
-- их заслоняет. Каждая появляется на своей ноте, потом все качаются в долю. Картинки — Shared.BossSigns.
--
-- Где, когда и как — таблица sign у сценки (BossActs): beat — доля в секундах, rows — когда начинается каждая строка,
-- step — сколько долей на букву (число или по строкам, обычно 0.5), swing — слабые восьмые свингуют, sag — с какой секунды буквы оплывают, out — когда гаснут, at { x, y, z } — середина надписи от места босса,
-- height — высота буквы первой строки в стадах, tilt — наклон в градусах.

local ContentProvider = game:GetService("ContentProvider")

local Sign = {}
local sin, exp, abs, max, clamp = math.sin, math.exp, math.abs, math.max, math.clamp

local ROW = { { 1.7 }, { 1, 1.2 } } -- размер строк: одна крупная или две, вторая крупнее (так же в tools/lettering/brush.py)
local LONG = 10 -- одна строка не шире, в высотах буквы: длинное имя мельче, иначе не влезает в холст
local GAP = 0.3 -- между строками, в высотах буквы
local POP = 0.17 -- за столько буква шлёпается на место

local function smooth(x)
	x = clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

-- Свинг: слабая восьмая приходится на две трети доли
function Sign.swing(beats)
	local whole = math.floor(beats)
	return whole + (beats - whole >= 0.5 and 2 / 3 or 0)
end

-- Когда ложится буква с номером i (с единицы) в строке row
function Sign.land(spec, row, i)
	local step = type(spec.step) == "table" and spec.step[row] or spec.step or 0.5
	local beats = (i - 1) * step
	return spec.rows[row] + (spec.swing and Sign.swing(beats) or beats) * spec.beat
end

-- Строки: размер, верх от середины; размер подложки
function Sign.layout(data)
	local size = #data.widths == 1 and { math.min(ROW[1][1], LONG / data.widths[1]) } or ROW[#data.widths]
	local high, wide = GAP * (#size - 1), 0
	for i, k in ipairs(size) do
		high += k
		wide = max(wide, data.widths[i] * k)
	end
	local top, y = {}, -high / 2 - 0.06
	for i, k in ipairs(size) do
		top[i] = y
		y += k + GAP
	end
	return size, top, { wide + 2.3, high + 1.2 }
end

-- Как надпись выглядит на секунде t: back { wipe, alpha }, letters { x, y (середина), w, h, rot (градусы), scale, alpha, wipe }.
-- Меры — высоты буквы, x вправо, y вниз от середины надписи. wipe: 0 ничего не нарисовано, 1 целиком
function Sign.state(spec, data, t, calm) -- calm: буквы проявляются на месте, без прыжков и качания
	local gone = 1 - smooth((t - spec.out) / 0.22)
	local sag = smooth((t - spec.sag) / 0.7)
	local start = spec.rows[1]
	local out = { back = { wipe = clamp((t - start + 0.04) / 0.34, 0, 1), alpha = gone }, letters = {} }
	local count = { 0, 0 }
	local size, top = Sign.layout(data)
	local beats = (t - start) / spec.beat
	local whole = math.floor(beats)
	local kick = exp(-5 * (beats - whole)) -- толчок на каждую долю
	for n, l in ipairs(data.letters) do
		local row = l.row
		count[row] += 1
		local i, k = count[row], size[row]
		local since = t - Sign.land(spec, row, i)
		local a = clamp(since / POP, 0, 1)
		local settle = since > POP and exp(-(since - POP) * 11) * sin((since - POP) * 34) or 0
		local odd = n % 2 == 0 and 1 or -1
		local sway = since > 0.3 and (whole % 2 == 0 and odd or -odd) * kick * (1 - sag) or 0
		local w, h = l.size[1] * k, l.size[2] * k
		out.letters[n] = {
			x = -data.widths[row] * k / 2 + l.at[1] * k + w / 2,
			y = top[row] + l.at[2] * k + h / 2 + sag * (0.10 + 0.13 * abs(sin(n * 2.4))) - max(0, sway) * 0.07,
			w = w, h = h,
			rot = odd * 14 * (1 - a) ^ 2 + sway * 2.4 + sag * odd * (3 + 4 * abs(sin(n * 1.7))),
			scale = 1 + 0.95 * (1 - a) ^ 2 - settle * 0.10 + kick * 0.025,
			alpha = (since > 0 and 1 or 0) * gone,
			wipe = clamp(since / 0.13 + 0.12, 0, 1),
		}
		if calm then
			local o = out.letters[n]
			o.y, o.rot, o.scale = top[row] + l.at[2] * k + h / 2, 0, 1
		end
	end
	return out
end

-- Середина надписи: лицом туда же, куда босс. stage — его место, k — размер
function Sign.place(spec, stage, k)
	return stage * CFrame.new(spec.at[1] * k, spec.at[2] * k, spec.at[3] * k) * CFrame.Angles(0, math.rad(spec.yaw or 0), 0)
end

------------------------------------------------------------------
-- Детали и картинки
------------------------------------------------------------------
local CELL = 150 -- пикселей холста на высоту буквы
local SIZE = { 12.6, 5.4 } -- холст в высотах буквы, с запасом на наклон и прыжки

local function plate(name, place, height, parent)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored, p.CanCollide, p.CanTouch, p.CanQuery, p.CastShadow = true, false, false, false, false
	p.Transparency = 1
	p.Size = Vector3.new(SIZE[1] * height, SIZE[2] * height, 0.05)
	p.CFrame = place
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(SIZE[1] * CELL, SIZE[2] * CELL)
	gui.LightInfluence = 0
	gui.Brightness = 1.15
	gui.Parent = p
	p.Parent = parent
	return p, gui
end

local function picture(image, parent)
	local l = Instance.new("ImageLabel")
	l.BackgroundTransparency = 1
	l.AnchorPoint = Vector2.new(0.5, 0.5)
	l.Image = image
	l.Parent = parent
	local wipe = Instance.new("UIGradient") -- край краски: левее (выше) видно, правее ещё нет
	wipe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.46, 0),
		NumberSequenceKeypoint.new(0.54, 1), NumberSequenceKeypoint.new(1, 1) })
	wipe.Parent = l
	return l, wipe
end

function Sign.new(spec, art, lang, stage, k, parent)
	local data = art[lang] or art.ru
	local s = { spec = spec, data = data, letters = {}, parts = {} }
	local place = Sign.place(spec, stage, k)
	local height = spec.height * k
	local backPart, backGui = plate("BossSignBack", place * CFrame.new(0, 0, 0.5 * k), height, parent)
	local part, gui = plate("BossSign", place, height, parent)
	s.parts = { backPart, part }
	s.back, s.backWipe = picture(art.back, backGui)
	local _, _, back = Sign.layout(data)
	s.back.Size = UDim2.fromOffset(back[1] * CELL, back[2] * CELL)
	s.back.Position = UDim2.fromScale(0.5, 0.5)
	s.back.Rotation = -(spec.tilt or 0)
	local board = Instance.new("Frame") -- наклон всей надписи разом
	board.BackgroundTransparency = 1
	board.Size = UDim2.fromScale(1, 1)
	board.Rotation = -(spec.tilt or 0)
	board.Parent = gui
	for n, l in ipairs(data.letters) do
		local label, wipe = picture(data.image, board)
		label.ImageRectOffset = Vector2.new(l.rect[1], l.rect[2])
		label.ImageRectSize = Vector2.new(l.rect[3], l.rect[4])
		label.ZIndex = n
		wipe.Rotation = 90 -- кисть ведут сверху вниз
		s.letters[n] = { label, wipe }
	end
	Sign.step(s, -1)
	return s
end

-- Качает обе картинки: буквы (она одна на все) и подложку. Ждёт, вызывать через task.spawn.
-- По ответу PreloadAsync, а не по IsLoaded: у спрятанной картинки IsLoaded остаётся false (проверка в Studio 26.12)
function Sign.load(s, try)
	try = try or 1
	local images, good = { s.back, s.letters[1][1] }, {}
	pcall(function()
		ContentProvider:PreloadAsync(images, function(content, status)
			good[string.match(tostring(content), "(%d+)%D*$") or ""] = status == Enum.AssetFetchStatus.Success
		end)
	end)
	local all = true
	for _, l in ipairs(images) do
		if not good[string.match(l.Image, "(%d+)%D*$") or "-"] then -- движок порой сообщает о неудаче, которой не было
			local asked, status = pcall(ContentProvider.GetAssetFetchStatus, ContentProvider, l.Image)
			all = all and asked and status == Enum.AssetFetchStatus.Success
		end
	end
	s.ready = all
	if not all and not s.gone and try < 4 then
		task.delay(try, Sign.load, s, try + 1)
	end
end

function Sign.loaded(s)
	return s.ready == true
end

function Sign.step(s, t, calm)
	local st = Sign.state(s.spec, s.data, t, calm)
	s.back.Visible = st.back.wipe > 0 and st.back.alpha > 0
	s.back.ImageTransparency = 1 - st.back.alpha
	s.backWipe.Offset = Vector2.new(st.back.wipe * 1.1 - 0.55, 0)
	for n, l in ipairs(st.letters) do
		local label, wipe = s.letters[n][1], s.letters[n][2]
		label.Visible = l.alpha > 0
		if label.Visible then
			label.Position = UDim2.fromOffset((SIZE[1] / 2 + l.x) * CELL, (SIZE[2] / 2 + l.y) * CELL)
			label.Size = UDim2.fromOffset(l.w * l.scale * CELL, l.h * l.scale * CELL)
			label.Rotation = l.rot
			label.ImageTransparency = 1 - l.alpha
			wipe.Offset = Vector2.new(0, l.wipe * 1.1 - 0.55)
		end
	end
end

function Sign.destroy(s)
	s.gone = true
	for _, p in ipairs(s.parts) do
		p:Destroy()
	end
end

return Sign
