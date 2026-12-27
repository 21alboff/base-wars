-- LocalScript "GameFX" -> StarterPlayerScripts
-- Эффекты, которые показывают главное действие игрока и делают бой армий читаемым:
--   1. Золото в казну: пока герой сдаёт золото, монеты летят от героя в полосу казны на экране,
--      полоса вспыхивает, рядом растёт счётчик «+N в казну», над сундуком казны блестят искры.
--   2. Новый уровень армии: золотая вспышка экрана, крупная надпись с уровнем и новым бойцом,
--      столб света над казной и кольцо вокруг героя. Рост армии врага — короткая красная плашка.
--   3. Попадания в бою армий: искры и вспышка там, где удар или снаряд дошёл до цели,
--      пыль и каменная крошка при ударе по постройке.
--   4. Способности героя: волна от колец, искры вдоль лучей, след скачка и рывка, пыль костяной стены.
-- Скрипт только слушает события матча и ничего не шлёт на сервер: если его выключить, игра пойдёт так же.
-- Рассчитан на слабые телефоны и 6–9 кадров в секунду: частицы рождаются пачкой из нескольких
-- переиспользуемых излучателей (новых деталей на каждый удар нет), а каждый эффект живёт не меньше
-- 0,35 с, чтобы попасть хотя бы в 2–3 кадра.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local GuiService = game:GetService("GuiService")
local Debris = game:GetService("Debris")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local UiFit = require(script.Parent:WaitForChild("UiFit"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local remotes = ReplicatedStorage:WaitForChild("BattleRemotes")
local FxEvent = remotes:WaitForChild("Fx")
local StateEvent = remotes:WaitForChild("State")

local player = Players.LocalPlayer
local rng = Random.new()

local G = Config.Graphics or {}
-- Облегчённая графика (телефоны) уменьшает MaxFxParts: во столько же раз меньше и частиц здесь
local DENSITY = math.clamp((G.MaxFxParts or 180) / 180, 0.35, 1)
local HIT_DISTANCE = 260 -- дальше от камеры удары армий не рисуем: их всё равно не разглядеть
local HITS_PER_FRAME = 10 -- больше вспышек за один кадр не рождаем, остальные пропускаем

local GOLD = Color3.fromRGB(255, 205, 70)
local GOLD_LIGHT = Color3.fromRGB(255, 240, 170)

local SPARK_TEX = "rbxasset://textures/particles/sparkles_main.dds"
local SMOKE_TEX = "rbxasset://textures/particles/smoke_main.dds"

local function n(count)
	return math.max(1, math.floor(count * DENSITY + 0.5))
end

------------------------------------------------------------------
-- Излучатели частиц: несколько точек в Terrain, у каждой свой набор. Точку переносим к месту
-- эффекта и выпускаем пачку; частицы остаются в мире, поэтому точку сразу можно брать снова.
------------------------------------------------------------------
local function emitter(parent, props)
	local pe = Instance.new("ParticleEmitter")
	pe.Rate = 0
	pe.LockedToPart = false
	pe.LightInfluence = 0
	for k, v in pairs(props) do
		pe[k] = v
	end
	pe.Parent = parent
	return pe
end

local POOL_SIZE = 6
local pool = {}
for i = 1, POOL_SIZE do
	local a = Instance.new("Attachment")
	a.Name = "GameFX" .. i
	a.Parent = workspace.Terrain
	pool[i] = {
		at = a,
		-- искры от стали: яркие, летят во все стороны и падают
		spark = emitter(a, {
			Texture = SPARK_TEX,
			Color = ColorSequence.new(GOLD_LIGHT, Color3.fromRGB(255, 170, 60)),
			LightEmission = 1,
			Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.9), NumberSequenceKeypoint.new(1, 0) }),
			Transparency = NumberSequence.new(0, 0.3),
			Lifetime = NumberRange.new(0.35, 0.55),
			Speed = NumberRange.new(9, 18),
			SpreadAngle = Vector2.new(180, 180),
			Acceleration = Vector3.new(0, -38, 0),
			Drag = 3,
		}),
		-- короткая вспышка в точке удара: одна крупная частица
		flash = emitter(a, {
			Texture = SPARK_TEX,
			Color = ColorSequence.new(Color3.fromRGB(255, 250, 225)),
			LightEmission = 1,
			Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2.4), NumberSequenceKeypoint.new(0.4, 3.4), NumberSequenceKeypoint.new(1, 0.5) }),
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.05), NumberSequenceKeypoint.new(1, 1) }),
			Lifetime = NumberRange.new(0.35, 0.4),
			Speed = NumberRange.new(0, 0),
			Rotation = NumberRange.new(0, 360),
		}),
		-- пыль и крошка при ударе по камню и при падении ядра
		dust = emitter(a, {
			Texture = SMOKE_TEX,
			Color = ColorSequence.new(Color3.fromRGB(190, 176, 152)),
			Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.4), NumberSequenceKeypoint.new(1, 3.6) }),
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 1) }),
			Lifetime = NumberRange.new(0.6, 0.9),
			Speed = NumberRange.new(2, 5),
			SpreadAngle = Vector2.new(70, 70),
			EmissionDirection = Enum.NormalId.Top,
			Acceleration = Vector3.new(0, 2, 0),
			Rotation = NumberRange.new(0, 360),
			RotSpeed = NumberRange.new(-40, 40),
		}),
		-- золотые блёстки: казна и новый уровень армии
		glint = emitter(a, {
			Texture = SPARK_TEX,
			Color = ColorSequence.new(GOLD),
			LightEmission = 1,
			Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.1), NumberSequenceKeypoint.new(1, 0) }),
			Lifetime = NumberRange.new(0.5, 0.8),
			Speed = NumberRange.new(6, 12),
			SpreadAngle = Vector2.new(35, 35),
			EmissionDirection = Enum.NormalId.Top,
			Acceleration = Vector3.new(0, -16, 0),
			Rotation = NumberRange.new(0, 360),
		}),
	}
end
local poolNext = 0

local function burst(pos, kinds)
	poolNext = poolNext % POOL_SIZE + 1
	local p = pool[poolNext]
	p.at.WorldPosition = pos
	for kind, count in pairs(kinds) do
		if count > 0 then
			p[kind]:Emit(count)
		end
	end
end

-- Видно ли место с камеры: за спиной и далеко эффекты не рождаем
local function visible(pos)
	local cam = workspace.CurrentCamera
	if not cam then
		return false
	end
	if (cam.CFrame.Position - pos).Magnitude > HIT_DISTANCE then
		return false
	end
	local _, onScreen = cam:WorldToViewportPoint(pos)
	return onScreen
end

------------------------------------------------------------------
-- 3. Попадания в бою армий
------------------------------------------------------------------
local hitsThisFrame = 0

local function impact(pos, kind)
	if hitsThisFrame >= HITS_PER_FRAME or not visible(pos) then
		return
	end
	hitsThisFrame += 1
	if kind == "melee" then
		burst(pos, { flash = 1 }) -- искры по ходу удара рисует HitPunch
	elseif kind == "arrow" then
		burst(pos, { flash = 1 })
	elseif kind == "building" then
		burst(pos, { spark = n(4), flash = 1, dust = n(2) })
	elseif kind == "heavy" then
		burst(pos, { spark = n(10), flash = 2, dust = n(4) })
	end
end

local handlers = {}

-- Удар в ближнем бою: доходит до цели в середине выпада (как в BattleFX)
function handlers.hit(e)
	local pos = e.pos
	if typeof(pos) ~= "Vector3" then
		return
	end
	local kind = e.target and "melee" or "building"
	local at = pos + Vector3.new(rng:NextNumber(-0.5, 0.5), rng:NextNumber(0.2, 1.2), rng:NextNumber(-0.5, 0.5))
	task.delay(e.cls == "Cavalry" and 0.2 or 0.18, impact, at, kind)
end

-- Выстрел: вспышка в момент прилёта (время полёта то же, что у снаряда в BattleFX)
function handlers.shot(e)
	if typeof(e.from) ~= "Vector3" or typeof(e.to) ~= "Vector3" then
		return
	end
	local dist = (e.to - e.from).Magnitude
	local dur = e.heavy and math.clamp(dist / 160, 0.2, 0.35) or math.clamp(dist / 220, 0.1, 0.28)
	task.delay(dur, impact, e.to, e.heavy and "heavy" or "arrow")
end

FxEvent.OnClientEvent:Connect(function(list)
	if type(list) ~= "table" then
		return
	end
	for _, e in ipairs(list) do
		local h = type(e) == "table" and handlers[e.k]
		if h then
			h(e)
		end
	end
end)

------------------------------------------------------------------
-- Экранный слой: монеты, вспышки, надписи
------------------------------------------------------------------
local playerGui = player:WaitForChild("PlayerGui")
local gui = Instance.new("ScreenGui")
gui.Name = "GameFX"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true -- координаты совпадают с WorldToViewportPoint
gui.DisplayOrder = 5
gui.Parent = playerGui

local function corner(parent, r)
	local c = Instance.new("UICorner")
	c.CornerRadius = r or UDim.new(0.5, 0)
	c.Parent = parent
end

local function stroke(parent, color, thickness)
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness or 2
	s.Parent = parent
	return s
end

local function textLabel(text, size, color)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.GothamBlack
	l.Text = text
	l.TextColor3 = color
	l.TextScaled = true
	l.TextStrokeTransparency = 0.15
	l.TextStrokeColor3 = Color3.fromRGB(40, 24, 0)
	l.Size = size
	l.AnchorPoint = Vector2.new(0.5, 0.5)
	return l
end

------------------------------------------------------------------
-- 1. Золото в казну
------------------------------------------------------------------
-- Полоса казны в интерфейсе матча: ищем по надписи «Казна …», чтобы не трогать чужой скрипт
local bar = nil
local function findBar()
	if bar and bar.Parent and bar:IsDescendantOf(playerGui) then
		return bar
	end
	bar = nil
	local ui = playerGui:FindFirstChild("BattleUI")
	if not ui then
		return nil
	end
	for _, d in ipairs(ui:GetDescendants()) do
		if d:IsA("TextLabel") and string.sub(d.Text, 1, #"Казна") == "Казна" and d.Parent:IsA("Frame") then
			bar = d.Parent
			return bar
		end
	end
	return nil
end

local function barVisible(b)
	local g = b
	while g and g:IsA("GuiObject") do
		if not g.Visible then
			return false
		end
		g = g.Parent
	end
	return true
end

-- Куда летят монеты: полоса казны в панели армии, а на телефоне, где панели нет, — тонкая строка хода
-- (в ней «казна N/M»). Возвращает рамку, долю заливки и признак «это строка».
local function coinTarget()
	local b = findBar()
	if b and barVisible(b) then
		local fill = 0
		for _, f in ipairs(b:GetChildren()) do
			if f:IsA("Frame") then
				fill = f.Size.X.Scale
				break
			end
		end
		return b, fill, false
	end
	local ui = playerGui:FindFirstChild("BattleUI")
	local header = ui and ui:FindFirstChild("Header")
	if header and header:IsA("GuiObject") and barVisible(header) then
		return header, 0.5, true
	end
	return nil
end

-- Экранные координаты полосы в слое GameFX (BattleUI учитывает верхнюю полосу Roblox, наш слой — нет)
local function barRect(b)
	local inset = GuiService:GetGuiInset()
	local ui = b:FindFirstAncestorOfClass("ScreenGui")
	local shift = (ui and ui.IgnoreGuiInset) and Vector2.zero or inset
	return b.AbsolutePosition + shift, b.AbsoluteSize
end

-- Вспышка поверх полосы
local barGlow = Instance.new("Frame")
barGlow.BackgroundColor3 = GOLD_LIGHT
barGlow.BackgroundTransparency = 1
barGlow.BorderSizePixel = 0
barGlow.Visible = false
barGlow.Parent = gui
corner(barGlow, UDim.new(0, 6))
local glowStroke = stroke(barGlow, GOLD, 3)
glowStroke.Transparency = 1

local function pulseBar()
	local b = coinTarget()
	if not b then
		return
	end
	local pos, size = barRect(b)
	barGlow.Position = UDim2.fromOffset(pos.X - 3, pos.Y - 3)
	barGlow.Size = UDim2.fromOffset(size.X + 6, size.Y + 6)
	barGlow.Visible = true
	barGlow.BackgroundTransparency = 0.45
	glowStroke.Transparency = 0
	local info = TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(barGlow, info, { BackgroundTransparency = 1 }):Play()
	TweenService:Create(glowStroke, info, { Transparency = 1 }):Play()
end

-- Счётчик «+N в казну» (место — UiFit.depositPlace): копит сданное, гаснет через 1,5 с после последней монеты
local counter = textLabel("", UDim2.fromOffset(150, 30), GOLD)
counter.AnchorPoint = Vector2.new(0, 0.5)
counter.TextXAlignment = Enum.TextXAlignment.Left
counter.Name = "DepositCounter"
counter.Visible = false
counter.Parent = gui
local counterScale = Instance.new("UIScale")
counterScale.Parent = counter
local counterSum, counterUntil = 0, 0

local function bumpCounter(amount)
	local b, _, isLine = coinTarget()
	if not b then
		return
	end
	counterSum += amount
	counterUntil = os.clock() + 1.5
	local _, size = barRect(b)
	local x, y, w = UiFit.depositPlace(b:FindFirstAncestorOfClass("ScreenGui"), isLine and size.X or 0)
	if not x then
		counter.Visible = false -- плашка раскрыта сообщением: число в казне и так видно в ней
		return
	end
	counter.Position = UDim2.fromOffset(x, y + GuiService:GetGuiInset().Y)
	counter.Size = UDim2.fromOffset(w, 30)
	counter.Text = "+" .. counterSum .. " в казну"
	counter.TextTransparency = 0
	counter.TextStrokeTransparency = 0.15
	counter.Visible = true
	counterScale.Scale = 1.25
	TweenService:Create(counterScale, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
end

-- Монеты летят дугой от героя к концу заливки полосы
local coins = {} -- { gui, from, to, t, dur, arc }
local MAX_COINS = 14

local function spawnCoin(from, to)
	if #coins >= MAX_COINS then
		return
	end
	local c = Instance.new("Frame")
	c.AnchorPoint = Vector2.new(0.5, 0.5)
	c.Size = UDim2.fromOffset(22, 22)
	c.BackgroundColor3 = GOLD
	c.BorderSizePixel = 0
	c.Position = UDim2.fromOffset(from.X, from.Y)
	c.Parent = gui
	corner(c)
	stroke(c, Color3.fromRGB(150, 95, 10), 2)
	local shine = Instance.new("Frame")
	shine.AnchorPoint = Vector2.new(0.5, 0.5)
	shine.Position = UDim2.fromScale(0.38, 0.36)
	shine.Size = UDim2.fromScale(0.32, 0.32)
	shine.BackgroundColor3 = Color3.fromRGB(255, 250, 220)
	shine.BorderSizePixel = 0
	shine.Parent = c
	corner(shine)
	table.insert(coins, {
		gui = c,
		from = from,
		to = to,
		t = 0,
		dur = rng:NextNumber(0.5, 0.65),
		arc = rng:NextNumber(60, 130),
		side = rng:NextNumber(-40, 40),
	})
end

local function updateCoins(dt)
	for i = #coins, 1, -1 do
		local c = coins[i]
		c.t += dt
		local u = math.min(c.t / c.dur, 1)
		local e = u * u -- разгон к полосе
		local p = c.from:Lerp(c.to, e) + Vector2.new(c.side * math.sin(u * math.pi), -c.arc * math.sin(u * math.pi))
		c.gui.Position = UDim2.fromOffset(p.X, p.Y)
		local s = 22 * (1 - 0.45 * u)
		c.gui.Size = UDim2.fromOffset(s, s)
		if u >= 1 then
			c.gui:Destroy()
			table.remove(coins, i)
			pulseBar()
		end
	end
end

local coinAcc = 0
local glintAcc = 0
local lastPocket = player:GetAttribute("Pocket") or 0

-- Сданное золото считаем по убыли кармана, пока зажата кнопка «В казну»
player:GetAttributeChangedSignal("Pocket"):Connect(function()
	local now = player:GetAttribute("Pocket") or 0
	local delta = lastPocket - now
	lastPocket = now
	if delta > 0 and player:GetAttribute("Depositing") then
		bumpCounter(delta)
	end
end)

local function treasuryChest()
	local side = player:GetAttribute("MatchSide")
	local altars = workspace:FindFirstChild("HeroAltars")
	local chest = altars and side and altars:FindFirstChild("Treasury" .. side)
	return chest and chest.PrimaryPart and chest
end

local function updateDeposit(dt)
	local where = player:GetAttribute("Depositing")
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if where ~= "near" or not root then -- сдать можно только у сундука казны: в другом месте монеты не летят
		coinAcc = 0
		return
	end
	-- у сундука монеты сыплются чаще: там золото уходит вчетверо быстрее
	coinAcc += dt
	local every = where == "near" and 0.12 or 0.3
	local cam = workspace.CurrentCamera
	local b, fill = coinTarget()
	if coinAcc >= every and cam and b then
		coinAcc = 0
		local sp, onScreen = cam:WorldToViewportPoint(root.Position + Vector3.new(0, 2.5, 0))
		local from = onScreen and Vector2.new(sp.X, sp.Y) or (cam.ViewportSize / 2)
		local pos, size = barRect(b)
		local to = pos + Vector2.new(math.clamp(size.X * fill, 10, size.X - 6), size.Y / 2)
		spawnCoin(from + Vector2.new(rng:NextNumber(-12, 12), rng:NextNumber(-8, 8)), to)
	end
	-- над сундуком казны блестит золото, пока в него сдают
	if where == "near" then
		glintAcc += dt
		local chest = treasuryChest()
		if glintAcc >= 0.3 and chest then
			glintAcc = 0
			local top = chest.PrimaryPart.Position + Vector3.new(0, 3.5, 0)
			if visible(top) then
				burst(top, { glint = n(6) })
			end
		end
	end
end

------------------------------------------------------------------
-- 2. Новый уровень армии
------------------------------------------------------------------
local screenFlash = Instance.new("Frame")
screenFlash.Size = UDim2.fromScale(1, 1)
screenFlash.BackgroundColor3 = Color3.fromRGB(255, 214, 110)
screenFlash.BackgroundTransparency = 1
screenFlash.BorderSizePixel = 0
screenFlash.ZIndex = 0
screenFlash.Parent = gui

local function flashScreen(color, from)
	screenFlash.BackgroundColor3 = color
	screenFlash.BackgroundTransparency = from
	TweenService:Create(screenFlash, TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 1 }):Play()
end

-- Телефон: плашка под очками армий, в стиле ряда магазина: картинка решения, уровень и само решение
local function phonePlate(holder, title, sub, color, icon)
	holder.BackgroundColor3, holder.BackgroundTransparency, holder.BorderSizePixel = Color3.fromRGB(11, 15, 18), 0.4, 0
	holder:SetAttribute("ThemeRole", "deco")
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = holder
	local pic = Theme.picture(holder, "Icon", icon, 28, UDim2.new(0, 5, 0.5, 0), { AnchorPoint = Vector2.new(0, 0.5) })
	local out = { holder, pic }
	for i, text in ipairs({ title, sub }) do
		local l = Instance.new("TextLabel")
		l.Name = i == 1 and "Title" or "Decision"
		l.BackgroundTransparency = 1
		l.Font, l.TextSize, l.Text = Enum.Font.GothamBold, i == 1 and 13 or 11, text
		l.TextColor3 = i == 1 and color or Color3.fromRGB(236, 238, 240)
		l.TextXAlignment = Enum.TextXAlignment.Left
		l.Position, l.Size = UDim2.fromOffset(38, not sub and 0 or i == 1 and 3 or 18), UDim2.new(1, -42, 0, not sub and 36 or i == 1 and 16 or 14)
		l.Parent = holder
		table.insert(out, l)
	end
	return out
end

-- Надпись по центру сверху: вылетает крупной, держится и тает. Она одна: новая убирает прежнюю (два уровня подряд)
local dropBanner = nil
local function banner(title, sub, color, hold, big, icon)
	if dropBanner then
		dropBanner()
	end
	local holder = Instance.new("Frame")
	holder.BackgroundTransparency = 1
	holder.Name = big and "ArmyUp" or "EnemyArmy"
	holder.AnchorPoint = Vector2.new(0.5, 0) -- вылетает крупной и растёт вниз, не на верхнюю плашку
	local x, top, w, h, from = UiFit.bannerPlace(gui, big)
	holder.Position, holder.Size = UDim2.fromOffset(x, top), UDim2.fromOffset(w, h)
	holder.Parent = gui
	local scale = Instance.new("UIScale")
	scale.Scale = from
	scale.Parent = holder
	local parts = nil -- что тает в конце
	if UiFit.compact(gui) then
		parts = phonePlate(holder, title, sub, color, icon)
	else
		local t = textLabel(title, UDim2.new(1, 0, big and 0.62 or 1, 0), color)
		t.Position = UDim2.fromScale(0.5, big and 0.31 or 0.5)
		t.Parent = holder
		parts = { t }
		if sub and big then
			local s = textLabel(sub, UDim2.new(0.9, 0, 0.34, 0), Color3.fromRGB(255, 250, 235))
			s.Font = Enum.Font.GothamBold
			s.Position = UDim2.fromScale(0.5, 0.8)
			s.Parent = holder
			parts[2] = s
		end
	end
	TweenService:Create(scale, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	-- в тот же миг приходит новость, и плашка хода под неё подрастает: надпись уступает место, а обратно не прыгает
	local follow = RunService.RenderStepped:Connect(function()
		local _, now = UiFit.bannerPlace(gui, big)
		if holder.Parent and now > top then
			top = now
			holder.Position = UDim2.fromOffset(x, top)
		end
	end)
	local function drop()
		follow:Disconnect()
		holder:Destroy()
	end
	dropBanner = drop
	task.delay(hold, function()
		if dropBanner ~= drop then
			return -- её уже сменила другая
		end
		-- dropBanner остаётся: новая надпись убирает и ту, что ещё тает (отчёт dot 387); у снятой надписи он безвреден
		follow:Disconnect()
		local info = TweenInfo.new(0.5)
		for _, l in ipairs(parts) do
			local goal = l:IsA("TextLabel") and { TextTransparency = 1, TextStrokeTransparency = 1 } or l:IsA("ImageLabel") and { ImageTransparency = 1 } or { BackgroundTransparency = 1 }
			TweenService:Create(l, info, goal):Play()
		end
		Debris:AddItem(holder, 0.6)
	end)
end

-- Столб света и кольцо: видно издалека и на 6 кадрах в секунду
local partsFolder = Instance.new("Folder")
partsFolder.Name = "GameFXParts"
partsFolder.Parent = workspace

local function fxPart(shape, size, cf, color)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Shape = shape
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Size = size
	p.CFrame = cf
	p.Parent = partsFolder
	return p
end

local UPRIGHT = CFrame.Angles(0, 0, math.rad(90)) -- ось цилиндра по X, ставим её вертикально

local function pillar(ground)
	local h = 60
	local p = fxPart(Enum.PartType.Cylinder, Vector3.new(h, 5, 5), CFrame.new(ground + Vector3.new(0, h / 2, 0)) * UPRIGHT, GOLD)
	p.Transparency = 0.25
	local info = TweenInfo.new(1.3, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	TweenService:Create(p, info, { Transparency = 1, Size = Vector3.new(h, 1, 1) }):Play()
	Debris:AddItem(p, 1.4)
end

local function groundRing(ground, radius)
	local p = fxPart(Enum.PartType.Cylinder, Vector3.new(0.3, 3, 3), CFrame.new(ground + Vector3.new(0, 0.3, 0)) * UPRIGHT, GOLD_LIGHT)
	p.Transparency = 0.2
	local info = TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(p, info, { Transparency = 1, Size = Vector3.new(0.3, radius * 2, radius * 2) }):Play()
	Debris:AddItem(p, 0.9)
end

local function playPing()
	-- звук роста армии играет скрипт Audio (Shared.SoundBank.ArmyUp), чтобы не звучало два сигнала
end

local function optionName(level, pick)
	local lv = Config.Army and Config.Army.levels and Config.Army.levels[level]
	local opt = lv and lv.options and pick and lv.options[pick]
	return opt and opt.name, opt and opt.icon
end

local function celebrateArmy(level, pickName, pickIcon)
	local small = UiFit.compact(gui)
	flashScreen(Color3.fromRGB(255, 214, 110), small and 0.8 or 0.45)
	-- без процента силы: проценты ilias отверг, а новых бойцов называет новость, когда они выйдут
	banner(small and "Армия: " .. level .. " уровень" or "АРМИЯ · " .. level .. " УРОВЕНЬ", pickName and (small and pickName or "Решение: " .. pickName), GOLD, small and 4 or 2.2, true, pickIcon or "army")
	playPing()
	local chest = treasuryChest()
	if chest then
		local ground = chest.PrimaryPart.Position - Vector3.new(0, chest.PrimaryPart.Size.Y / 2, 0)
		pillar(ground)
		groundRing(ground, 16)
		burst(ground + Vector3.new(0, 4, 0), { glint = n(24), flash = 2 })
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and (not chest or (chest.PrimaryPart.Position - root.Position).Magnitude > 12) then
		local ground = root.Position - Vector3.new(0, 3, 0)
		groundRing(ground, 12)
		burst(root.Position + Vector3.new(0, 1, 0), { glint = n(14) })
	end
end

local function warnEnemyArmy(level)
	flashScreen(Color3.fromRGB(200, 40, 30), 0.8)
	local small = UiFit.compact(gui)
	banner(small and "Армия врага" or "Армия врага: " .. level .. " уровень", small and level .. " уровень" or nil, Color3.fromRGB(255, 110, 90), small and 3 or 1.8, false, "army")
end

local matchId, myLevel, enemyLevel = nil, nil, nil
-- Надпись об армии врага ждёт, пока догорит праздник своей: ownUntil — до какого времени он идёт
local ownUntil, enemyWaits = 0, nil
local function showEnemyArmy(ticket)
	if ticket ~= enemyWaits then
		return -- матч кончился или сменился
	end
	local left = ownUntil - os.clock()
	if left > 0 then
		task.delay(left, showEnemyArmy, ticket)
		return
	end
	enemyWaits = nil
	warnEnemyArmy(enemyLevel)
end
StateEvent.OnClientEvent:Connect(function(s)
	if type(s) ~= "table" then
		return
	end
	if s.matchId ~= matchId or s.phase == "ended" then
		-- новый матч или конец: уровни запоминаем заново, без праздника за стартовый уровень
		matchId = s.matchId
		myLevel = s.army and s.army.level
		enemyLevel = s.enemyArmyLevel
		counterSum = 0
		ownUntil, enemyWaits = 0, nil
		return
	end
	local a = s.army
	if a and type(a.level) == "number" then
		if myLevel and a.level > myLevel then
			ownUntil = os.clock() + (UiFit.compact(gui) and 4.4 or 2.6)
			-- решение берём из строки выборов: таблица picks доходит не всегда, а свой голос в споре мог проиграть (отчёт dot 374)
			local pick = type(a.pickLine) == "string" and tonumber(string.sub(a.pickLine, a.level - 1, a.level - 1)) or nil
			celebrateArmy(a.level, optionName(a.level, pick))
		end
		myLevel = a.level
	end
	if type(s.enemyArmyLevel) == "number" then
		if enemyLevel and s.enemyArmyLevel > enemyLevel then
			enemyLevel = s.enemyArmyLevel
			if not enemyWaits then -- уже ждёт: покажет самый свежий уровень
				enemyWaits = {}
				showEnemyArmy(enemyWaits)
			end
		end
		enemyLevel = s.enemyArmyLevel
	end
end)

------------------------------------------------------------------
-- 4. Способности героя. Сервер рисует их простыми светящимися деталями в workspace.SkillFx
-- (кольцо, луч, пузырь щита, облако дыма, костяная стена, скелеты). Мы дополняем каждую такую
-- деталь частицами её же цвета: ударная волна бежит от центра кольца, вдоль луча сыплются искры,
-- скачок и рывок оставляют след. Серверный код и правила не меняются.
------------------------------------------------------------------
local function oneShot(pos, color, props, count)
	local a = Instance.new("Attachment")
	a.WorldPosition = pos
	a.Parent = workspace.Terrain
	local base = {
		Texture = SPARK_TEX,
		Color = ColorSequence.new(color, color:Lerp(Color3.new(1, 1, 1), 0.6)),
		LightEmission = 1,
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 0) }),
		Transparency = NumberSequence.new(0, 0.4),
		Lifetime = NumberRange.new(0.45, 0.7),
		Speed = NumberRange.new(4, 10),
		SpreadAngle = Vector2.new(180, 180),
		Drag = 2,
		Rotation = NumberRange.new(0, 360),
	}
	for k, v in pairs(props or {}) do
		base[k] = v
	end
	emitter(a, base):Emit(n(count))
	Debris:AddItem(a, 1.5)
end

-- Кольцо, которое растёт от центра до радиуса способности: удар читается как волна, а не как пятно
local function shockRing(center, radius, color)
	local p = fxPart(Enum.PartType.Cylinder, Vector3.new(0.4, 2, 2), CFrame.new(center + Vector3.new(0, 0.5, 0)) * UPRIGHT, color)
	p.Transparency = 0.1
	local info = TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(p, info, { Size = Vector3.new(0.4, radius * 2, radius * 2), Transparency = 0.85 }):Play()
	Debris:AddItem(p, 0.45)
end

-- Граница зоны по земле: кольцо из коротких светящихся отрезков, каждый лежит на рельефе (луч вниз),
-- и полупрозрачная заливка. Держится ZONE_HOLD секунд и тает ZONE_FADE: на 6–9 кадрах в секунду это
-- 10+ кадров, игрок успевает увидеть, куда попала способность.
local ZONE_HOLD, ZONE_FADE = 1.1, 0.5
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.IgnoreWater = true

local function groundAt(pos)
	local skip = { partsFolder }
	local skill = workspace:FindFirstChild("SkillFx")
	if skill then
		table.insert(skip, skill)
	end
	for _, pl in ipairs(Players:GetPlayers()) do
		if pl.Character then
			table.insert(skip, pl.Character)
		end
	end
	rayParams.FilterDescendantsInstances = skip
	local hit = workspace:Raycast(pos + Vector3.new(0, 12, 0), Vector3.new(0, -40, 0), rayParams)
	return hit and hit.Position or pos
end

local function fadeOut(part, delay)
	task.delay(delay, function()
		if part.Parent then
			TweenService:Create(part, TweenInfo.new(ZONE_FADE), { Transparency = 1 }):Play()
		end
	end)
	Debris:AddItem(part, delay + ZONE_FADE + 0.05)
end

local function zoneOutline(center, radius, color, hold, edgeOnly)
	hold = hold or ZONE_HOLD
	local count = math.clamp(math.floor(radius * 1.3), 16, 32)
	local seg = 2 * math.pi * radius / count * 1.08
	local edge = color:Lerp(Color3.new(1, 1, 1), 0.35)
	for i = 1, count do
		local a = (i - 0.5) / count * math.pi * 2
		local at = groundAt(center + Vector3.new(math.cos(a) * radius, 0, math.sin(a) * radius)) + Vector3.new(0, 0.35, 0)
		local p = fxPart(Enum.PartType.Block, Vector3.new(0.7, 0.5, seg), CFrame.new(at) * CFrame.Angles(0, -a, 0), edge)
		p.Transparency = 0
		fadeOut(p, hold)
	end
	if edgeOnly then
		return
	end
	local floor = groundAt(center)
	local fill = fxPart(Enum.PartType.Cylinder, Vector3.new(0.2, radius * 2, radius * 2), CFrame.new(floor + Vector3.new(0, 0.25, 0)) * UPRIGHT, color)
	fill.Transparency = 0.7
	fadeOut(fill, hold)
end

local lastDash = nil -- { pos, t }: маленькое кольцо скачка; второе рядом по времени — конец скачка

local function onRing(part)
	local radius = part.Size.Y / 2
	local center = part.Position
	local color = part.Color
	if not visible(center) then
		return
	end
	if radius <= 3.5 then
		-- скачок мага и появление скелета: маленькие кольца. Два подряд — начало и конец переноса.
		local now = os.clock()
		local dash = radius > 2.8 -- у скачка кольцо радиусом 3, у скелета 2,5
		if not dash then
			lastDash = nil
		elseif lastDash and now - lastDash.t < 0.25 then
			local d = center - lastDash.pos
			if d.Magnitude > 4 and d.Magnitude < 60 then
				local steps = math.min(8, math.floor(d.Magnitude / 3))
				for i = 0, steps do
					oneShot(lastDash.pos + d * (i / steps) + Vector3.new(0, 2, 0), color, { Speed = NumberRange.new(1, 3), Acceleration = Vector3.new(0, 4, 0) }, 3)
				end
			end
			lastDash = nil
		else
			lastDash = { pos = center, t = now }
		end
		oneShot(center + Vector3.new(0, 1.5, 0), color, { EmissionDirection = Enum.NormalId.Top, SpreadAngle = Vector2.new(30, 30), Speed = NumberRange.new(8, 14), Acceleration = Vector3.new(0, -10, 0) }, 10)
		return
	end
	-- большое кольцо (взрыв, затмение, хватка, армия павших): чёткая граница зоны, волна, вспышка и искры по краю
	zoneOutline(center, radius, color)
	shockRing(center, radius, color)
	oneShot(center + Vector3.new(0, 1.5, 0), color, { Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 4), NumberSequenceKeypoint.new(1, 0.5) }), Speed = NumberRange.new(0, 0), Lifetime = NumberRange.new(0.35, 0.4) }, 1)
	local around = math.clamp(math.floor(radius / 2), 6, 12)
	for i = 1, around do
		local a = i / around * math.pi * 2
		oneShot(center + Vector3.new(math.cos(a) * radius, 1, math.sin(a) * radius), color,
			{ EmissionDirection = Enum.NormalId.Top, SpreadAngle = Vector2.new(25, 25), Speed = NumberRange.new(6, 12), Acceleration = Vector3.new(0, -14, 0) }, 2)
	end
end

-- Луч: искры вдоль всей длины и вспышка на конце. Луч связи и шары затмения повторяются часто,
-- поэтому у коротких лучей искр меньше.
local function onBolt(part)
	local len = part.Size.Z
	local cf = part.CFrame
	local from = (cf * CFrame.new(0, 0, len / 2)).Position
	local to = (cf * CFrame.new(0, 0, -len / 2)).Position
	if not visible(from) and not visible(to) then
		return
	end
	local steps = math.clamp(math.floor(len / 4), 1, 8)
	for i = 1, steps do
		oneShot(from:Lerp(to, i / steps), part.Color, { Speed = NumberRange.new(2, 6) }, len > 12 and 3 or 2)
	end
	oneShot(to, part.Color, { Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 3), NumberSequenceKeypoint.new(1, 0.4) }), Speed = NumberRange.new(0, 0), Lifetime = NumberRange.new(0.35, 0.4) }, 1)
end

local function onSkillPart(obj)
	if not obj.Parent then
		return
	end
	if obj:IsA("Model") then
		-- скелет встаёт из земли: пыль и фиолетовые искры
		local root = obj.PrimaryPart or obj:FindFirstChild("HumanoidRootPart")
		if root and visible(root.Position) then
			burst(root.Position - Vector3.new(0, 2.5, 0), { dust = n(4) })
			oneShot(root.Position, Color3.fromRGB(190, 110, 200), { EmissionDirection = Enum.NormalId.Top, SpreadAngle = Vector2.new(40, 40) }, 8)
		end
		return
	end
	if not obj:IsA("BasePart") then
		return
	end
	local size = obj.Size
	if obj:GetAttribute("Fx") then
		-- способность рисуют SkillAction и SkillShow; отсюда остаётся только чёткая граница зоны
		local zone = obj.Shape == Enum.PartType.Cylinder and size.Y / 2 > 5 or obj:GetAttribute("Fx") == "rogue.Q.B"
		if zone and visible(obj.Position) then
			zoneOutline(obj.Position, (obj.Shape == Enum.PartType.Cylinder and size.Y or size.X) / 2, obj.Color, nil, true)
		end
		return
	end
	if obj.Name == "BoneWall" then
		if visible(obj.Position) then
			local right = obj.CFrame.RightVector
			for i = -2, 2 do
				burst(obj.Position + right * (size.X / 5 * i) - Vector3.new(0, size.Y / 2, 0), { dust = n(3) })
			end
		end
	elseif obj.Shape == Enum.PartType.Cylinder and size.X < 1 then
		onRing(obj)
	elseif obj.Shape == Enum.PartType.Ball then
		if not visible(obj.Position) then
			return
		end
		if obj.Material == Enum.Material.Neon then
			-- щит мага: вспышка и искры по поверхности пузыря
			oneShot(obj.Position, obj.Color, { Speed = NumberRange.new(size.X * 1.2, size.X * 1.6), Drag = 6 }, 16)
		else
			-- дымовая шашка: густые клубы и граница облака, в котором мобы промахиваются
			burst(obj.Position, { dust = n(8) })
			zoneOutline(obj.Position, size.X / 2, Color3.fromRGB(150, 150, 165), 1.6)
		end
	elseif obj.Shape == Enum.PartType.Block and size.Z > 2 and size.X < 1 then
		onBolt(obj)
	elseif obj.Shape == Enum.PartType.Block and size.Y < 1 then
		-- удар веером перед героем
		local look = obj.CFrame.LookVector
		for i = 0, 3 do
			oneShot(obj.Position + look * (size.Z / 2 - i * size.Z / 4) + Vector3.new(0, 2.5, 0), obj.Color, { Speed = NumberRange.new(4, 9) }, 4)
		end
	end
end

task.spawn(function()
	local folder = workspace:WaitForChild("SkillFx", 60)
	if folder then
		-- свойства детали приходят вместе с ней, но на всякий случай смотрим на неё в конце кадра
		folder.ChildAdded:Connect(function(obj)
			task.defer(onSkillPart, obj)
		end)
	end
end)

------------------------------------------------------------------
-- Кадр
------------------------------------------------------------------
RunService.RenderStepped:Connect(function(dt)
	hitsThisFrame = 0
	dt = math.min(dt, 0.2) -- на 6 кадрах в секунду монета не перескакивает полпути за кадр
	updateDeposit(dt)
	updateCoins(dt)
	if counter.Visible and os.clock() > counterUntil then
		counterSum = 0
		counter.Visible = false
	end
end)
