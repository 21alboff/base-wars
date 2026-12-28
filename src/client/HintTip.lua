-- ModuleScript "HintTip" -> StarterPlayerScripts.Client
-- Всплывающее описание элемента боя (просьба ilias 27.12.2026): способности, Рог, зелье, реликвии, золото, очки армий.
-- Компьютер — наведение мыши. Сенсорный экран — касание; у кнопок, которые по касанию срабатывают, — удержание:
-- описание вместо срабатывания (tip.held() говорит кнопке, что нажатие уже ушло на описание).
-- На экране одно описание. Само ничего не ловит: палец и мышь проходят сквозь него.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local UiFit = require(script.Parent:WaitForChild("UiFit"))

local HintTip = {}

local HOLD = 0.35 -- столько держать кнопку
local TAP = 0.35 -- касание дольше или со сдвигом — это уже джойстик или камера
local SLIP = 14
local STAY, STAY_MAX, READ = 5, 10, 14 -- столько описание видно после касания: длинное дольше, по 14 букв в секунду
local AFTER_HOLD = 1.5 -- и столько после того, как палец отпустил кнопку
local PAD = 10

local player = Players.LocalPlayer
local gui, frame, title, body
local lifted = setmetatable({}, { __mode = "k" }) -- элементы панели героя: описание встаёт над всей панелью, а не на здоровье
local beside = setmetatable({}, { __mode = "k" }) -- маленькая часть целого (шкала армии): описание встаёт рядом со всем целым, а не с ней
local owner, untilT = nil, nil -- чьё описание на экране и до какого времени (nil — пока наведена мышь или держат)
local finger = nil -- касание, которое держит описание открытым

local function make(class, props, parent)
	local o = Instance.new(class)
	if o:IsA("GuiObject") then
		o:SetAttribute("ThemeRole", "deco")
	end
	for k, v in pairs(props) do
		o[k] = v
	end
	o.Parent = parent
	return o
end

local function build()
	gui = make("ScreenGui", { Name = "HintTip", ResetOnSpawn = false, DisplayOrder = 6 }, player:WaitForChild("PlayerGui"))
	frame = make("Frame", { Name = "Tip", BackgroundColor3 = Color3.fromRGB(11, 15, 18), BackgroundTransparency = 0.15, BorderSizePixel = 0, Active = false, Visible = false }, gui)
	make("UICorner", { CornerRadius = UDim.new(0, 12) }, frame)
	local function text(name, size, color)
		return make("TextLabel", { Name = name, BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextSize = size, TextColor3 = color, TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Text = "" }, frame)
	end
	title = text("Title", 14, Color3.new(1, 1, 1))
	body = text("Body", 12, Color3.fromRGB(206, 212, 218))
end

local function visible(o)
	while o and o:IsA("GuiObject") do
		if not o.Visible then
			return false
		end
		o = o.Parent
	end
	return o ~= nil and (not o:IsA("ScreenGui") or o.Enabled ~= false)
end

function HintTip.hide(target)
	if frame and (target == nil or owner == target) then
		owner, untilT, finger, frame.Visible = nil, nil, nil, false
	end
end

function HintTip.isAt(target)
	return owner == target and frame.Visible
end

-- Показать описание у элемента target; seconds = nil — пока не спрячут
function HintTip.show(target, head, text, seconds)
	if not gui then
		build()
	end
	local a, touch = UiFit.area(gui), UiFit.isTouch()
	local w = math.min(touch and 210 or 260, a.X - 16)
	local inner = w - 2 * PAD
	local th, bh = UiFit.textLines(head, inner, 14) * 17, UiFit.textLines(text, inner, 12) * 15
	title.Text, body.Text = head, text
	title.Position, title.Size = UDim2.fromOffset(PAD, PAD), UDim2.fromOffset(inner, th)
	body.Position, body.Size = UDim2.fromOffset(PAD, PAD + th + 3), UDim2.fromOffset(inner, bh)
	local real = body.TextBounds -- оценка строк с запасом; движок знает точную высоту
	if typeof(real) == "Vector2" and real.Y > 0 then
		bh = math.min(bh, math.ceil(real.Y) + 2)
	end
	local h = PAD + th + 3 + bh + PAD
	local p, s = target.AbsolutePosition, target.AbsoluteSize
	local x, y
	local whole, below = nil, false
	if beside[target] then
		whole, below = beside[target]()
	end
	if whole and touch then
		p = Vector2.new(whole.AbsolutePosition.X, p.Y)
		s = Vector2.new(whole.AbsoluteSize.X, s.Y)
	end
	if whole and touch and below then
		x, y = p.X + s.X / 2 - w / 2, p.Y + s.Y + 8
	elseif touch then -- сбоку, чтобы палец и соседние кнопки не закрывали
		if p.X + s.X / 2 > a.X / 2 then
			x = math.min(p.X, a.X + UiFit.wheelLeft(gui)) - 8 - w
		else
			x = p.X + s.X + 8
		end
		y = p.Y + s.Y / 2 - h / 2
	else
		x = p.X + s.X / 2 - w / 2
		local top = lifted[target] and math.min(p.Y, a.Y + UiFit.heroPanel(gui).y) or p.Y
		y = p.Y + s.Y / 2 > a.Y / 2 and top - 10 - h or p.Y + s.Y + 8
	end
	frame.Size = UDim2.fromOffset(w, h)
	frame.Position = UDim2.fromOffset(math.clamp(x, 8, math.max(8, a.X - 8 - w)), math.clamp(y, 6, math.max(6, a.Y - 6 - h)))
	frame.Visible = true
	owner, untilT, finger = target, seconds and os.clock() + seconds or nil, nil
end

-- Палец отпустил кнопку: описание ещё немного видно
local function letGo()
	finger, untilT = nil, os.clock() + AFTER_HOLD
end

-- text() -> заголовок, описание (nil — сейчас показывать нечего).
-- o.hold — кнопка срабатывает по касанию: описание по удержанию; o.mouse — только мышь;
-- o.panel — элемент панели героя; o.beside() -> целое, частью которого служит target, и true, если вставать под ним
function HintTip.attach(target, text, o)
	o = o or {}
	lifted[target], beside[target] = o.panel, o.beside
	local tip, press, held = {}, nil, false
	local function open(seconds)
		local head, note = text()
		if head then
			note = note or ""
			HintTip.show(target, head, note, seconds and math.clamp((utf8.len(note) or #note) / READ, seconds, STAY_MAX))
			return true
		end
		return false
	end
	target.MouseEnter:Connect(function()
		if not UiFit.isTouch() then
			open(nil)
		end
	end)
	target.MouseLeave:Connect(function()
		if not UiFit.isTouch() then
			HintTip.hide(target)
		end
	end)
	-- нажатие уже показало описание: кнопке срабатывать не нужно
	function tip.held()
		local was = held
		held = false
		return was
	end
	if o.mouse then
		return tip
	end
	target.InputBegan:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.Touch or UiFit.isGestureInput(input) then
			return
		end
		held = false
		local mine = { input = input, at = os.clock(), from = input.Position }
		press = mine
		if o.hold then
			task.delay(HOLD, function()
				if press == mine and (input.Position - mine.from).Magnitude <= SLIP and not UiFit.isGestureInput(input) and visible(target) then
					held = open(nil)
					finger = held and input or nil
				end
			end)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if not press or input ~= press.input then
			return
		end
		local mine = press
		press = nil
		if o.hold then
			-- по held судить нельзя: Activated кнопки приходит раньше и уже сбросил его через tip.held()
			if owner == target and finger == input then
				letGo()
			end
			return
		end
		if os.clock() - mine.at <= TAP and (input.Position - mine.from).Magnitude <= SLIP and visible(target) then
			if owner == target then
				HintTip.hide(target) -- второе касание прячет
			else
				open(STAY)
			end
		end
	end)
	return tip
end

RunService.RenderStepped:Connect(function()
	-- отпускание могло и не прийти (касание прервала система): состояние касания говорит само
	if finger and (finger.UserInputState == Enum.UserInputState.End or finger.UserInputState == Enum.UserInputState.Cancel) then
		letGo()
	end
	if owner and (untilT and os.clock() > untilT or not visible(owner) or player:GetAttribute("ArmyChoosing") or player:GetAttribute("SkillWindow")
		or player:GetAttribute("ShopOpen")) then
		HintTip.hide()
	end
end)

return HintTip
