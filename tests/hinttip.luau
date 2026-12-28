-- Проверки всплывающего описания (src/client/HintTip.lua): запускает tests/hinttip.py, модуль приходит функцией loadTip.
local now, delayed = 0, {}
local function signal()
	local list = {}
	return {
		Connect = function(_, fn)
			table.insert(list, fn)
		end,
		fire = function(...)
			for _, fn in ipairs(list) do
				fn(...)
			end
		end,
	}
end
local function vec(x, y)
	return setmetatable({ X = x, Y = y }, {
		__sub = function(a, b)
			return { Magnitude = math.sqrt((a.X - b.X) ^ 2 + (a.Y - b.Y) ^ 2) }
		end,
	})
end
local function element(class)
	local o = { ClassName = class, Visible = true, AbsolutePosition = vec(500, 200), AbsoluteSize = vec(60, 60),
		InputBegan = signal(), MouseEnter = signal(), MouseLeave = signal(), Activated = signal(), attrs = {} }
	function o:IsA(c)
		return c == class or c == "GuiObject" and class ~= "ScreenGui"
	end
	function o:SetAttribute(k, v)
		self.attrs[k] = v
	end
	function o:GetAttribute(k)
		return self.attrs[k]
	end
	return o
end

local touch = true
local player = element("Player")
local screen = element("ScreenGui")
function player:WaitForChild()
	return player
end
local UIS, frameStep = { InputEnded = signal() }, signal()
local services = { Players = { LocalPlayer = player }, RunService = { RenderStepped = frameStep }, UserInputService = UIS }
local UiFit = {
	area = function() return vec(667, 375) end,
	isTouch = function() return touch end,
	isGestureInput = function() return false end,
	textLines = function() return 1 end,
	wheelLeft = function() return -200 end,
	heroPanel = function() return { y = -100 } end,
}
local tipFrame
local env = {
	game = { GetService = function(_, name) return services[name] end },
	script = { Parent = { WaitForChild = function() return UiFit end } },
	require = function(m) return m end,
	Instance = { new = function(class)
		local o = element(class)
		tipFrame = class == "Frame" and o or tipFrame
		return o
	end },
	Enum = { UserInputType = { Touch = "Touch" }, UserInputState = { Begin = "Begin", End = "End", Cancel = "Cancel" }, Font = {}, TextXAlignment = {}, TextYAlignment = {} },
	Color3 = { new = function() end, fromRGB = function() end },
	UDim = { new = function() end },
	UDim2 = { fromOffset = function() end },
	Vector2 = { new = vec },
	task = { delay = function(t, fn) table.insert(delayed, { now + t, fn }) end },
	os = { clock = function() return now end },
	typeof = type,
	utf8 = utf8,
}
local HintTip = loadTip(env)

local count = 0
local function check(name, ok)
	count += 1
	assert(ok, name)
end
local function pass(seconds)
	local till = now + seconds
	while now < till do
		now += 0.05
		for i = #delayed, 1, -1 do
			if now >= delayed[i][1] then
				table.remove(delayed, i)[2]()
			end
		end
		frameStep.fire()
	end
end
local function button(o)
	local b = element("TextButton")
	b.Parent = screen
	return b, HintTip.attach(b, function() return "Имя", "Описание" end, o)
end
local function down(b)
	local input = { UserInputType = "Touch", UserInputState = "Begin", Position = vec(520, 220) }
	b.InputBegan.fire(input)
	return input
end
local function shown()
	return tipFrame ~= nil and tipFrame.Visible
end

-- удержание: порядок событий Roblox не обещает, описание обязано пропасть при любом
for _, order in ipairs({ "Activated раньше InputEnded", "InputEnded раньше Activated", "палец ушёл с кнопки", "InputEnded не пришёл", "касание отменено" }) do
	local b, tip = button({ hold = true })
	local input = down(b)
	pass(0.2)
	check(order .. ": рано", not HintTip.isAt(b))
	pass(3)
	check(order .. ": держим, видно", HintTip.isAt(b) and shown())
	local swallowed = true
	input.UserInputState = order == "касание отменено" and "Cancel" or "End"
	if order == "Activated раньше InputEnded" then
		swallowed = tip.held()
		UIS.InputEnded.fire(input)
	elseif order == "InputEnded раньше Activated" then
		UIS.InputEnded.fire(input)
		swallowed = tip.held()
	elseif order == "палец ушёл с кнопки" then
		UIS.InputEnded.fire(input)
	end
	check(order .. ": способность не сработала", swallowed)
	pass(1)
	check(order .. ": ещё видно", HintTip.isAt(b))
	pass(1)
	check(order .. ": пропало", not HintTip.isAt(b) and not shown())
end

-- короткое нажатие способности: описания нет, кнопка срабатывает
local b, tip = button({ hold = true })
local input = down(b)
pass(0.1)
input.UserInputState = "End"
check("короткое нажатие срабатывает", not tip.held())
UIS.InputEnded.fire(input)
pass(1)
check("короткое нажатие без описания", not shown())

-- палец съехал с кнопки: это джойстик или камера, описание не нужно
b, tip = button({ hold = true })
input = down(b)
pass(0.1)
input.Position = vec(560, 220)
pass(1)
check("палец съехал: описания нет", not shown() and not tip.held())
UIS.InputEnded.fire(input)

-- второй палец не прячет описание, которое держит первый
b = button({ hold = true })
input = down(b)
pass(1)
UIS.InputEnded.fire({ UserInputType = "Touch", UserInputState = "End", Position = vec(10, 10) })
pass(3)
check("второй палец не мешает", HintTip.isAt(b))
UIS.InputEnded.fire(input)
pass(2)
check("и после него пропало", not shown())

-- касание обычного значка: 5 секунд, второе касание прячет
b = button()
input = down(b)
pass(0.1)
UIS.InputEnded.fire(input)
pass(4)
check("значок: видно", shown())
pass(1.5)
check("значок: пропало", not shown())
for i = 1, 2 do
	input = down(b)
	UIS.InputEnded.fire(input)
	check("значок: касание " .. i, shown() == (i == 1))
end

-- длинное описание видно дольше, но не больше 10 секунд
b = element("Frame")
b.Parent = screen
HintTip.attach(b, function() return "Имя", string.rep("б", 126) end)
UIS.InputEnded.fire(down(b))
pass(8.5)
check("длинное: ещё видно", shown())
pass(1)
check("длинное: пропало", not shown())

-- мышь: видно, пока наведена
touch = false
b.MouseEnter.fire()
pass(10)
check("мышь: видно", shown())
b.MouseLeave.fire()
check("мышь: пропало", not shown())
print("описание: проверок " .. count .. ", ошибок 0")
