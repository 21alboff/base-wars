-- ModuleScript "UiFit" -> StarterPlayerScripts.Client
-- Окна на маленьком экране телефона. Экран телефона в ландшафте — около 640×360 или 800×360 логических
-- пикселей, а без верхней полосы Roblox по высоте остаётся ~300. Окна интерфейса рассчитаны на компьютер,
-- поэтому здесь:
--   UiFit.compact(gui)        — маленький ли экран (тогда окна раскладываются по-телефонному);
--   UiFit.onResize(gui, fn)   — вызвать fn сейчас и при каждом изменении размера экрана;
--   UiFit.fit(frame, opts)    — окно целиком помещается на экран: по центру и, если нужно, уменьшено (UIScale).
--                               Под окном нажатия не проходят (Active), чтобы один тап был одним действием.
--   UiFit.scaleTo(frame, s)   — просто уменьшить элемент вокруг его точки привязки.

local UiFit = {}

-- Меньше этого по высоте или по ширине — телефонная раскладка
UiFit.COMPACT_HEIGHT = 480
UiFit.COMPACT_WIDTH = 760
UiFit.MARGIN = 12

-- Кнопки героя на сенсорном экране, справа внизу (отступы от правого нижнего угла, сторона квадрата).
-- Их ставит HeroCombat, умения Q и W встают слева от «Удара» (SkillsUI), проверка раскладки — тест ui.
UiFit.TOUCH_BUTTONS = {
	HeroAttack = { x = -170, y = -150, size = 72 },
	HeroPotion = { x = -160, y = -222, size = 56 }, -- над «Ударом»
	HeroDeposit = { x = -96, y = -222, size = 56 }, -- над прыжком
}
-- Прыжок Roblox на маленьком экране (ставит сам Roblox)
UiFit.TOUCH_JUMP = { x = -95, y = -90, size = 70 }
-- Иконки умений Q и W слева от «Удара»
UiFit.SKILL_ICON = 64
UiFit.SKILL_GAP = 6

local function areaOf(gui)
	local size = gui and gui.AbsoluteSize
	if typeof(size) ~= "Vector2" or size.X < 1 or size.Y < 1 then
		local cam = workspace.CurrentCamera
		size = cam and cam.ViewportSize
	end
	if typeof(size) ~= "Vector2" or size.X < 1 then
		return Vector2.new(1280, 720)
	end
	return size
end
UiFit.area = areaOf

function UiFit.compact(gui)
	local a = areaOf(gui)
	return a.Y < UiFit.COMPACT_HEIGHT or a.X < UiFit.COMPACT_WIDTH
end

function UiFit.onResize(gui, fn)
	fn()
	local ok, sig = pcall(function()
		return gui:GetPropertyChangedSignal("AbsoluteSize")
	end)
	if ok and sig then
		sig:Connect(fn)
	end
end

local function scaleOf(frame)
	local s = frame:FindFirstChildOfClass("UIScale")
	if not s then
		s = Instance.new("UIScale")
		s.Parent = frame
	end
	return s
end

function UiFit.scaleTo(frame, value)
	scaleOf(frame).Scale = value
end

-- opts: margin, top (сколько пикселей сверху занято), bottom, maxScale, minScale, x (доля ширины для центра),
--       when (функция: подгонять только когда она вернёт true, иначе окно остаётся как его расставил скрипт)
function UiFit.fit(frame, opts)
	opts = opts or {}
	local gui = frame:FindFirstAncestorOfClass("ScreenGui")
	local uiScale = scaleOf(frame)
	if not opts.when then
		frame.Active = true
	end
	-- как окно стояло до подгонки: вернуть, когда условие when выключится (телефон повернули, окно растянули)
	local before = nil
	local function apply()
		if opts.when and not opts.when() then
			if before then
				uiScale.Scale, frame.AnchorPoint, frame.Position = before.scale, before.anchor, before.position
				before = nil
			end
			return
		end
		before = before or { scale = uiScale.Scale, anchor = frame.AnchorPoint, position = frame.Position }
		local a = areaOf(gui)
		local m = opts.margin or UiFit.MARGIN
		local top, bottom = opts.top or 0, opts.bottom or 0
		local w = frame.Size.X.Offset + frame.Size.X.Scale * a.X
		local h = frame.Size.Y.Offset + frame.Size.Y.Scale * a.Y
		local availW, availH = a.X - 2 * m, a.Y - 2 * m - top - bottom
		local s = math.min(opts.maxScale or 1, availW / math.max(w, 1), availH / math.max(h, 1))
		s = math.max(s, opts.minScale or 0.5)
		uiScale.Scale = s
		frame.AnchorPoint = Vector2.new(0.5, 0.5)
		-- центр области между занятыми полосами
		local cy = m + top + availH / 2
		frame.Position = UDim2.new(opts.x or 0.5, 0, 0, cy)
	end
	UiFit.onResize(gui, apply)
	frame:GetPropertyChangedSignal("Size"):Connect(apply)
	return apply
end

return UiFit
