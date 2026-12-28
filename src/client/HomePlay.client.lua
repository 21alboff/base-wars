-- LocalScript "HomePlay" -> StarterPlayerScripts.Client
-- Занятия у зданий своего замка: у каждого построенного здания стоит работник, рядом кнопка «HomePlay».
-- Что за занятие, описывает поле work места в Shared.HomeWorlds.<Раса>Home, поэтому новая раса обходится без кода.
-- Виды: rest — посидеть, craft — поймать момент (весы, пресс), inspect — осмотреть оружие, view — вид с высоты,
-- race — скачка по кругу на время, repeat — запомнить порядок, mix — смешать два из четырёх, shoot — пушка по бочке. Всё идёт только на экране игрока: ни денег, ни силы в бою занятия не дают.

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local HomeWorlds = require(Shared:WaitForChild("HomeWorlds"))
local UiFit = require(script.Parent:WaitForChild("UiFit"))
local player = Players.LocalPlayer

local GOLD, GREEN, RED = Color3.fromRGB(255, 214, 110), Color3.fromRGB(46, 140, 80), Color3.fromRGB(110, 60, 60)

local function make(className, props, parent)
	local o = Instance.new(className)
	for k, v in pairs(props) do
		o[k] = v
	end
	o.Parent = parent
	return o
end

------------------------------------------------------------------
-- Панель внизу по центру: название, строка, две кнопки, для craft ещё шкала
------------------------------------------------------------------
local W, H, BAR_H, PAD_H = 300, 122, 18, 52 -- со шкалой панель выше на BAR_H, с рядом из четырёх кнопок (repeat, mix) панель выше на PAD_H
local gui = make("ScreenGui", { Name = "HomePlay", ResetOnSpawn = false, DisplayOrder = 6 }, player:WaitForChild("PlayerGui"))
local panel = make("Frame", {
	Name = "Panel", Size = UDim2.fromOffset(W, H), AnchorPoint = Vector2.new(0.5, 1), BackgroundColor3 = Color3.fromRGB(22, 26, 36),
	BackgroundTransparency = 0.1, BorderSizePixel = 0, Visible = false,
}, gui)
make("UICorner", { CornerRadius = UDim.new(0, 8) }, panel)
UiFit.onResize(gui, function()
	-- на телефоне справа внизу кнопки героя и прыжок: панель держится левее них
	local w = UiFit.area(gui).X
	local right = UiFit.isTouch() and w + UiFit.touchLayout(gui).HeroAttack.x - 8 or w
	panel.Position = UDim2.new(0, math.max(W / 2 + 8, math.min(w / 2, right - W / 2)), 1, -10)
end)
local function text(name, y, h, size, color)
	return make("TextLabel", {
		Name = name, Size = UDim2.new(1, -20, 0, h), Position = UDim2.fromOffset(10, y), BackgroundTransparency = 1, Text = "",
		TextColor3 = color or Color3.new(1, 1, 1), Font = Enum.Font.GothamBold, TextSize = size, TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, panel)
end
local title, line = text("Title", 5, 20, 16, GOLD), text("Line", 26, 36, 14)
line.TextYAlignment = Enum.TextYAlignment.Top
local function button(name, x, w, color)
	local b = make("TextButton", {
		Name = name, Size = UDim2.fromOffset(w, 46), Position = UDim2.new(0, x, 1, -52), BackgroundColor3 = color, Text = "",
		TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.GothamBold, TextSize = 15,
	}, panel)
	make("UICorner", { CornerRadius = UDim.new(0, 8) }, b)
	return b
end
local act, leave = button("Act", 10, 160, GREEN), button("Leave", 178, 112, RED)
leave.Text = "Выйти"
-- Четыре кнопки в ряд: рычаги, свитки, ингредиенты
-- красный, синий, зелёный, янтарный: у «Порядка свитков» стихии стоят в этом же порядке (TempleHome)
local PAD_COLORS = { Color3.fromRGB(150, 60, 60), Color3.fromRGB(52, 96, 160), Color3.fromRGB(56, 122, 72), Color3.fromRGB(150, 108, 36) }
local pads = {}
for i = 1, 4 do
	pads[i] = button("Pad" .. i, 10 + (i - 1) * 71, 67, PAD_COLORS[i])
	pads[i].Position = UDim2.fromOffset(10 + (i - 1) * 71, 66)
	pads[i].TextSize = 13
end
local bar = make("Frame", { Name = "Bar", Size = UDim2.new(1, -20, 0, 12), Position = UDim2.fromOffset(10, 66), BackgroundColor3 = Color3.fromRGB(60, 66, 84), BorderSizePixel = 0 }, panel)
local zone = make("Frame", { Name = "Zone", BackgroundColor3 = Color3.fromRGB(80, 200, 110), BorderSizePixel = 0 }, bar)
local needle = make("Frame", { Name = "Needle", Size = UDim2.new(0, 4, 1, 6), BackgroundColor3 = GOLD, BorderSizePixel = 0 }, bar)

------------------------------------------------------------------
-- Начать и закончить занятие
------------------------------------------------------------------
local function body()
	local character = player.Character
	return character and character.PrimaryPart, character and character:FindFirstChildOfClass("Humanoid")
end

local current = nil -- { step = функция кадра, act = кнопка, stop = уборка }
local function stop()
	local c = current
	if not c then
		return
	end
	current = nil
	panel.Visible = false
	if c.stop then
		c.stop()
	end
	if c.died then
		c.died:Disconnect()
	end
	player:SetAttribute("HomeBusy", nil)
	if c.held and c.held.Parent then
		c.held.Anchored = false
	end
	if c.camera then
		workspace.CurrentCamera.CameraType = Enum.CameraType.Custom
		workspace.CurrentCamera.FieldOfView = c.fov or 70
	end
end
leave.Activated:Connect(stop)
act.Activated:Connect(function()
	if current and current.act then
		current.act()
	end
end)
for i, pad in ipairs(pads) do
	pad.Activated:Connect(function()
		if current and current.pad then
			current.pad(i)
		end
	end)
end

local function begin(c, caption, first, actText)
	stop()
	current = c
	title.Text, line.Text = caption, first
	act.Text, act.Visible = actText or "", actText ~= nil
	leave.Position = UDim2.new(0, actText and 178 or 10, 1, -52)
	leave.Size = UDim2.fromOffset(actText and 112 or W - 20, 46)
	bar.Visible = c.bar == true
	leave.Text = c.leave or "Выйти"
	panel.Size = UDim2.fromOffset(W, c.pads and H + PAD_H or c.bar and H + BAR_H or H)
	for i, pad in ipairs(pads) do
		pad.Visible = c.pads ~= nil
		pad.Text = c.pads and c.pads[i] or ""
		pad:SetAttribute("OwnColor", true) -- по цвету клавиши узнают в игре, палитра окон его не меняет
		pad.BackgroundColor3 = PAD_COLORS[i]
	end
	panel.Visible = true
	local _, humanoid = body()
	c.died = humanoid and humanoid.Died:Connect(stop) -- погиб: не ждём нового героя, камеру возвращаем сразу
	player:SetAttribute("HomeBusy", true) -- только у себя: плашка замка и карточка задания прячутся
	if c.camera then
		c.fov = workspace.CurrentCamera.FieldOfView
		workspace.CurrentCamera.CameraType = Enum.CameraType.Scriptable
		local root = body()
		if c.hold and root and not root.Anchored then -- пока камера не у героя, он стоит на месте
			c.held = root
			root.Anchored = true
		end
	end
end

local PLAY = {}

-- Посидеть: герой садится, камера медленно обходит его
function PLAY.rest(w, frame)
	local root, humanoid = body()
	if not root or not humanoid then
		return
	end
	local spot = frame * CFrame.new(w.use[1], 0, w.use[2]) * CFrame.Angles(0, math.rad(w.use[3]), 0)
	root.CFrame = spot + Vector3.new(0, 2.6, 0)
	humanoid.Sit = true
	local t = 0
	begin({
		camera = true,
		step = function(dt)
			t += dt
			if t > 0.6 and not humanoid.Sit then -- встал сам: прыжок или шаг
				return stop()
			end
			local a = math.rad(200 + t * 6)
			local eye = spot * Vector3.new(math.sin(a) * 13, 6, math.cos(a) * 13)
			workspace.CurrentCamera.CFrame = CFrame.lookAt(eye, spot * Vector3.new(0, 3, 0))
			line.Text = w.lines[math.min(#w.lines, 1 + math.floor(t / 5))]
		end,
		stop = function()
			humanoid.Sit = false
		end,
	}, w.title, w.lines[1])
	leave.Text = "Встать"
end

-- Поймать момент: стрелка ходит по шкале, нужно пять попаданий в зелёное
local HITS = 5
function PLAY.craft(w)
	local t, hits, tries, at, width = 0, 0, 0, 0.4, 0.26
	local function place()
		at = 0.05 + math.random() * (0.9 - width)
		zone.Position, zone.Size = UDim2.fromScale(at, 0), UDim2.fromScale(width, 1)
	end
	place()
	local pos = 0
	local c = { bar = true }
	function c.step(dt)
		if hits < HITS then
			t += math.min(dt, 0.1) -- на слабом компьютере стрелка не прыгает через шкалу
			pos = 0.5 - 0.5 * math.cos(t * 2.2)
			needle.Position = UDim2.new(pos, -2, 0, -3)
		end
	end
	function c.act()
		if hits >= HITS then
			hits, tries, width = 0, 0, 0.26
			act.Text, line.Text = "Жми!", w.text
			place()
			return
		end
		tries += 1
		if pos >= at - 0.02 and pos <= at + width + 0.02 then
			hits += 1
			width = math.max(0.16, width - 0.02)
			line.Text = string.format("%s %d из %d", w.hit, hits, HITS)
			if hits >= HITS then
				line.Text = tries == HITS and "Без единой ошибки! Мастер доволен." or string.format("Готово за %d попыток.", tries)
				act.Text = "Ещё раз"
				return
			end
			place()
		else
			line.Text = w.miss .. ". Попаданий " .. hits .. " из " .. HITS
		end
	end
	begin(c, w.title, w.text, "Жми!")
end

-- Осмотреть оружие: модели героев висят перед стойкой и медленно поворачиваются
local STEEL = Color3.fromRGB(196, 204, 216)
local CRYSTAL = Color3.fromRGB(158, 48, 245) -- как у посоха в бою (Config.HeroClasses.mage.weapon.gem)
local ARMS = {
	{ name = "Длинный меч", text = "Оружие Повелителя мёртвых. Клинок меняет цвет с уровнем.", middle = 2, parts = { "Longsword_Guard", "Longsword_Grip", "Longsword_Edge", "Longsword_Core" } },
	{ name = "Кинжал", text = "Оружие Лиходея: короткий, зато быстрый.", middle = 1, parts = { "Dagger_Guard", "Dagger_Grip", "Dagger_Edge", "Dagger_Core" } },
	{ name = "Посох", text = "Оружие мага. Удар посохом слабее, сила в умениях.", middle = 1.7, parts = { "Staff", "Staff_Gem", "Staff_Facet" } },
}
function PLAY.inspect(w, frame)
	local folder = ReplicatedStorage:FindFirstChild("WeaponModels")
	local center = frame * CFrame.new(w.show[1], w.show[2], w.show[3])
	local shown, holder, i, t = {}, nil, 0, 0
	local c = { camera = true, hold = true }
	local function nextArm()
		i = i % #ARMS + 1
		if holder then
			holder:Destroy()
		end
		table.clear(shown)
		holder = Instance.new("Model")
		holder.Name = "HomePlayWeapon"
		for _, name in ipairs(ARMS[i].parts) do
			local source = folder and folder:FindFirstChild("Weapon_" .. name)
			if source then
				local m = source:Clone()
				for _, p in ipairs(m:GetDescendants()) do
					if p:IsA("BasePart") then
						if string.match(name, "_Edge$") then
							p.Color, p.Material = STEEL, Enum.Material.Metal
						elseif string.match(name, "^Staff_") then
							p.Color, p.Material = CRYSTAL, name == "Staff_Gem" and Enum.Material.Neon or Enum.Material.Glass
						end
						p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
						table.insert(shown, { p, p.CFrame })
					end
				end
				m.Parent = holder
			end
		end
		holder.Parent = workspace
		title.Text, line.Text = ARMS[i].name, #shown > 0 and ARMS[i].text or "Оружие ещё не принесли, загляните через минуту."
	end
	c.act = nextArm
	function c.step(dt)
		t += dt
		local turn = center * CFrame.Angles(0, t * 0.8, 0) * CFrame.new(0, -ARMS[i].middle, 0)
		for _, s in ipairs(shown) do
			s[1].CFrame = turn * s[2]
		end
		workspace.CurrentCamera.CFrame = CFrame.lookAt(center * Vector3.new(0, 0.6, -9), center.Position)
	end
	function c.stop()
		if holder then
			holder:Destroy()
		end
	end
	begin(c, w.title, "", "Дальше")
	nextArm()
end

-- Вид с высоты: камера стоит наверху и медленно оглядывает остров
function PLAY.view(w, frame, land, origin)
	local eye = frame * Vector3.new(0, w.height, 0)
	local first = origin.Position - eye
	local start, t = math.atan2(first.X, first.Z), 0
	begin({
		camera = true,
		hold = true,
		leave = w.verb or "Спуститься",
		step = function(dt)
			t += dt
			local camera = workspace.CurrentCamera
			camera.FieldOfView = w.fov or 70
			if w.orbit then -- летим по кругу над замком, покачиваясь
				local a = start + math.pi + t * 0.22
				local at = Vector3.new(math.sin(a) * w.orbit, w.height + 5 * math.sin(t * 0.9), math.cos(a) * w.orbit)
				camera.CFrame = CFrame.lookAt(origin * at, origin * Vector3.new(0, 20, 0)) * CFrame.Angles(0, 0, 0.12 * math.sin(t * 0.9))
				return
			end
			local a = start + t * 0.16
			camera.CFrame = CFrame.lookAt(eye, eye + Vector3.new(math.sin(a), w.pitch or -0.3, math.cos(a)))
		end,
	}, w.title, w.text or "Весь остров как на ладони.")
end

-- Скачка: восемь ворот по кругу, герой бежит быстрее. Лучшее время помнится до выхода из игры
local best = {}
local GATE_REACH = 16 -- насколько герой может быть выше или ниже ворот: прыжок и бугры земли проходят, полёт над ними нет
function PLAY.race(w, _, land, origin)
	local root, humanoid = body()
	if not root or not humanoid then
		return
	end
	local n = #land.track
	local here = origin:PointToObjectSpace(root.Position)
	local first, firstD = 1, math.huge
	for i, p in ipairs(land.track) do
		local d = (p[1] - here.X) ^ 2 + (p[2] - here.Z) ^ 2
		if d < firstD then
			first, firstD = i, d
		end
	end
	local gate = make("Part", {
		Name = "HomePlayGate", Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false,
		Shape = Enum.PartType.Cylinder, Size = Vector3.new(14, 9, 9), Color = w.color and Color3.fromRGB(table.unpack(w.color)) or GOLD, Material = Enum.Material.Neon, Transparency = 0.6,
	}, workspace)
	local passed, t, done = 0, nil, false
	local function place()
		local p = land.track[(first - 1 + passed) % n + 1]
		gate.CFrame = origin * CFrame.new(p[1], land.height(p[1], p[2]) + 7, p[2]) * CFrame.Angles(0, 0, math.rad(90))
	end
	place()
	local speed = humanoid.WalkSpeed
	humanoid.WalkSpeed = speed * 1.7
	local function finish() -- круг пройден или время вышло: быстрый бег кончается сразу, а не по кнопке «Закончить»
		done = true
		gate.Transparency = 1
		if humanoid.Parent then
			humanoid.WalkSpeed = speed
		end
	end
	local key = tostring(player:GetAttribute("HomeRace"))
	begin({
		step = function(dt)
			if done then
				return
			end
			if t then
				t += dt
				line.Text = string.format("Ворота %d из %d · %.1f с", passed, n + 1, t)
				if t > w.seconds then
					finish()
					line.Text = "Время вышло. Попробуйте ещё раз!"
					return
				end
			end
			local d = gate.Position - root.Position
			if Vector3.new(d.X, 0, d.Z).Magnitude < 7.5 and math.abs(d.Y) < GATE_REACH then
				passed += 1
				t = t or 0 -- время идёт с первых ворот
				if passed > n then
					finish()
					local record = not best[key] or t < best[key]
					best[key] = record and t or best[key]
					line.Text = record and string.format("Круг за %.1f с, ваш рекорд!", t) or string.format("Круг за %.1f с. Рекорд %.1f с.", t, best[key])
					return
				end
				place()
			end
		end,
		stop = function()
			if not done then
				finish()
			end
			gate:Destroy()
		end,
	}, w.title, w.text or "Бегите в золотой столб. Время пойдёт с первых ворот.")
	leave.Text = "Закончить"
end

-- Запомнить порядок: кнопки вспыхивают по очереди, игрок повторяет. Раунды по три, четыре и пять вспышек
local FLASH, FIRST, LAST = 0.7, 3, 5
PLAY["repeat"] = function(w)
	local c = { pads = w.items }
	local order, shown, t, at = {}, 0, 0, 0 -- at — сколько уже повторено; пока показываем, shown < #order
	local function light(i)
		for j, pad in ipairs(pads) do
			pad.BackgroundColor3 = j == i and Color3.new(1, 1, 1) or PAD_COLORS[j]
			pad.TextColor3 = j == i and Color3.fromRGB(30, 34, 44) or Color3.new(1, 1, 1)
		end
	end
	local function round(length)
		table.clear(order)
		for i = 1, length do
			order[i] = math.random(1, 4)
		end
		shown, t, at = 0, -0.8, 0
	end
	function c.step(dt)
		t += math.min(dt, 0.1)
		if shown < #order and t >= 0 then
			local i = math.floor(t / FLASH) + 1
			if i > #order then
				shown = #order
				light(nil)
				line.Text = "Теперь вы: " .. #order .. " по порядку"
			else
				light(t % FLASH < FLASH * 0.7 and order[i] or nil) -- между вспышками пауза: видно два одинаковых подряд
			end
		elseif shown > 0 and t > 0.25 and at >= 0 then
			light(nil)
		end
	end
	function c.pad(i)
		if shown < #order or #order == 0 then
			return
		end
		light(i)
		t = 0
		at += 1
		if order[at] ~= i then
			line.Text = "Сбились! Смотрите ещё раз."
			round(#order)
		elseif at == #order then
			if #order >= LAST then
				line.Text = w.done
				table.clear(order)
				shown = 0
				act.Visible = true
			else
				line.Text = "Верно! Дальше длиннее."
				round(#order + 1)
			end
		end
	end
	function c.act()
		act.Visible = #order == 0
		if #order == 0 then
			line.Text = w.text
			round(FIRST)
			act.Visible = false
		end
	end
	c.stop = function()
		light(nil)
	end
	begin(c, w.title, w.text, "Ещё раз")
	act.Visible = false
	round(FIRST)
end

-- Смешать два из четырёх: у каждой пары свой итог. results по порядку пар 1-2, 1-3, 1-4, 2-3, 2-4, 3-4
local PAIR = { [12] = 1, [13] = 2, [14] = 3, [23] = 4, [24] = 5, [34] = 6 }
function PLAY.mix(w)
	local c = { pads = w.items }
	local first = nil
	function c.pad(i)
		if not first then
			first = i
			pads[i].BackgroundColor3 = Color3.fromRGB(90, 96, 116)
			line.Text = w.items[i] .. " и…"
		elseif i ~= first then
			line.Text = w.results[PAIR[math.min(i, first) * 10 + math.max(i, first)]]
			pads[first].BackgroundColor3 = PAD_COLORS[first]
			first = nil
		end
	end
	begin(c, w.title, w.text)
end

-- Пушка: бочка плывёт поперёк, ядро летит FLIGHT секунд, поэтому бить надо с упреждением
local FLIGHT, FAR, SWING = 0.8, 95, 30
function PLAY.shoot(w, frame, land, origin)
	local eye = frame * CFrame.new(0, 15, -10)
	local sea = origin.Position.Y + (land.water or 0) - eye.Position.Y
	local function thing(shape, size, color)
		return make("Part", {
			Name = "HomePlayShot", Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false,
			Shape = shape, Size = size, Color = color, Material = Enum.Material.SmoothPlastic,
		}, workspace)
	end
	local barrel = thing(Enum.PartType.Cylinder, Vector3.new(9, 6, 6), Color3.fromRGB(150, 96, 52))
	local ball = thing(Enum.PartType.Ball, Vector3.new(2, 2, 2), Color3.fromRGB(40, 42, 50))
	ball.Transparency = 1
	local t, shot, sunk, hits, shots = 0, nil, 0, 0, 0
	local function where(time)
		return SWING * math.sin(time * 0.8)
	end
	local c = { camera = true, hold = true }
	function c.act()
		if not shot and sunk <= 0 then
			shot = 0
			shots += 1
		end
	end
	function c.step(dt)
		dt = math.min(dt, 0.1)
		t += dt
		local x = where(t)
		if shot then
			shot += dt
			local k = math.min(shot / FLIGHT, 1)
			ball.Transparency = 0
			ball.CFrame = eye * CFrame.new(0, -4 + (sea + 4) * k + 14 * k * (1 - k), -FAR * k)
			if k >= 1 then
				shot = nil
				ball.Transparency = 1
				if math.abs(x) < 5.5 then
					hits += 1
					sunk = 1.2
					line.Text = string.format("В щепки! Попаданий %d из %d", hits, shots)
				else
					line.Text = string.format("Мимо, %s. Попаданий %d из %d", x > 0 and "бочка правее" or "бочка левее", hits, shots)
				end
			end
		end
		sunk = math.max(0, sunk - dt)
		barrel.CFrame = eye * CFrame.new(x, sea + 0.8 * math.sin(t * 2) - (sunk > 0 and 9 or 0), -FAR) * CFrame.Angles(0, 0.3, t * 0.6)
		workspace.CurrentCamera.CFrame = eye * CFrame.Angles(math.rad(-14), 0, 0)
	end
	function c.stop()
		barrel:Destroy()
		ball:Destroy()
	end
	begin(c, w.title, w.text, "Огонь!")
end

ProximityPromptService.PromptTriggered:Connect(function(prompt, who)
	if prompt.Name ~= "HomePlay" or (who ~= nil and who ~= player) or current then
		return
	end
	local origin = player:GetAttribute("HomeOrigin")
	local land = origin and HomeWorlds.get(player:GetAttribute("HomeRace"))
	local plot = land and HomeWorlds.plot(land, prompt:GetAttribute("Plot"))
	local w = plot and plot.work
	if w and PLAY[w.kind] then
		local frame = origin * CFrame.new(plot.x, plot.y or land.height(plot.x, plot.z), plot.z) * CFrame.Angles(0, math.rad(plot.yaw or 0), 0)
		PLAY[w.kind](w, frame, land, origin)
	end
end)

-- Ушёл из замка, хозяин сменил расу замка, переродился или начался матч: занятие заканчивается, камера возвращается
for _, name in ipairs({ "HomeOrigin", "HomeRace", "MatchSide", "InTrials" }) do
	player:GetAttributeChangedSignal(name):Connect(stop)
end
player.CharacterAdded:Connect(stop)

RunService.RenderStepped:Connect(function(dt)
	if current and current.step then
		current.step(dt)
	end
end)
