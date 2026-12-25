-- LocalScript "LevelUpFX" -> StarterPlayerScripts.Client
-- Прокачка в бою по ролику ilias 22.12, пять шагов:
--   1. за убитых существ и башни в полоску опыта летят светящиеся шарики, каждый её наполняет;
--   2. полная полоска замирает и светится, герой вместе с ней;
--   3. взрыв: столб света, кольцо по земле, конфетти, толчок камеры;
--   4. крупная надпись «УРОВЕНЬ N!»;
--   5. прибавка: урон и здоровье досчитываются до своего числа, под ними новый меч или способность.
-- Уровень, взятый другим игроком рядом, виден столбом света и кольцом.
-- Только картинка и звук: ничего не шлёт на сервер, героя не останавливает. Когда что наступает,
-- решает XpShow (счёт — Shared.LevelUpRules), столб и кольца рисует LevelShow.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local GuiService = game:GetService("GuiService")

local Client = script.Parent
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local SoundBank = require(Shared:WaitForChild("SoundBank"))
local LevelUpRules = require(Shared:WaitForChild("LevelUpRules"))
local Rules = LevelUpRules.new(Config, require(Shared:WaitForChild("HeroLevels")))
local UiFit = require(Client:WaitForChild("UiFit"))
local Fx = require(Client:WaitForChild("StrikeFx"))
local LevelShow = require(Client:WaitForChild("LevelShow"))
local XpShow = require(Client:WaitForChild("XpShow"))
local HitEvent = ReplicatedStorage:WaitForChild("HeroRemotes"):WaitForChild("Hit")

local player = Players.LocalPlayer
local GOLD = Color3.fromRGB(255, 205, 70)
local WHITE = Color3.new(1, 1, 1)
local INK = Color3.fromRGB(40, 20, 0)
local HEALTH = Color3.fromRGB(130, 235, 130)
local CONFETTI = { GOLD, Color3.fromRGB(255, 120, 50), Color3.fromRGB(255, 245, 215), Color3.fromRGB(120, 170, 255) }
local SEE_OTHERS = 160 -- дальше от камеры чужой новый уровень не рисуем

local function make(class, props, parent)
	local inst = Instance.new(class)
	for k, v in pairs(props) do
		inst[k] = v
	end
	inst.Parent = parent
	return inst
end

local gui = make("ScreenGui", {
	Name = "LevelUpFX",
	ResetOnSpawn = false,
	IgnoreGuiInset = true, -- координаты совпадают с WorldToViewportPoint
	DisplayOrder = 5,
}, player:WaitForChild("PlayerGui"))

local function rootOf(who)
	local c = who.Character
	return c and c:FindFirstChild("HumanoidRootPart")
end

local function feet(root)
	return Fx.ground(root.Position - Vector3.new(0, 3, 0))
end

-- Где точка мира на экране; если её не видно — где герой, а без героя — середина экрана
local function onScreen(pos)
	local cam = workspace.CurrentCamera
	if pos and cam then
		local p, seen = cam:WorldToViewportPoint(pos)
		if seen then
			return Vector2.new(p.X, p.Y)
		end
	end
	local a = UiFit.area(gui)
	return Vector2.new(a.X / 2, a.Y / 2)
end

------------------------------------------------------------------
-- 1. Шарики опыта
------------------------------------------------------------------
local orbs, confetti = {}, {}
local origin = nil -- { pos, время }: где только что дали опыт

HitEvent.OnClientEvent:Connect(function(data)
	if type(data) == "table" and data.xp and typeof(data.position) == "Vector3" then
		origin = { data.position, os.clock() }
	end
end)

-- Край заливки полоски: туда летят шарики. Полоски нет на экране — в грудь героя.
local function barPoint()
	local bar = XpShow.frame
	local g = bar
	while g and g:IsA("GuiObject") do
		if not g.Visible then
			bar = nil
			break
		end
		g = g.Parent
	end
	local ui = bar and bar:FindFirstAncestorOfClass("ScreenGui")
	if not ui or ui.Enabled == false then
		local root = rootOf(player)
		return onScreen(root and root.Position)
	end
	local pos, size = bar.AbsolutePosition, bar.AbsoluteSize
	if not ui.IgnoreGuiInset then
		pos += GuiService:GetGuiInset()
	end
	local _, lead = XpShow.bar()
	return pos + Vector2.new(size.X / 2, size.Y * (1 - math.clamp(lead, 0.1, 0.9))) -- на поверхность жидкости в шаре
end

local function throwOrbs(xp)
	local from
	if origin and os.clock() - origin[2] < 0.6 then
		from = onScreen(origin[1])
	else
		local root = rootOf(player)
		from = onScreen(root and root.Position)
	end
	origin = nil
	local count = Rules.orbs(xp, Fx.isLite())
	local spread = UiFit.compact(gui) and 34 or 60
	for i = 1, count do
		local a = i / count * 2 * math.pi + Fx.rand(-0.4, 0.4)
		local ball = make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundColor3 = Color3.fromRGB(255, 214, 110),
			BorderSizePixel = 0,
			Size = UDim2.fromOffset(4, 4),
			Position = UDim2.fromOffset(from.X, from.Y),
			ZIndex = 2,
		}, gui)
		make("UICorner", { CornerRadius = UDim.new(1, 0) }, ball)
		make("UIStroke", { Color = Color3.fromRGB(255, 140, 40), Thickness = 2, Transparency = 0.2 }, ball)
		make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.38, 0.36), Size = UDim2.fromScale(0.4, 0.4),
			BackgroundColor3 = Color3.fromRGB(255, 252, 230), BorderSizePixel = 0, ZIndex = 3,
		}, ball)
		table.insert(orbs, {
			gui = ball, from = from, out = Vector2.new(math.cos(a), math.sin(a) * 0.7 - 0.5) * spread * Fx.rand(0.7, 1.2),
			t = 0, pop = 0.18 + i * 0.02, fly = Fx.rand(0.36, 0.5), xp = xp / count, pitch = 1 + 0.6 * i / count,
		})
	end
end

local function stepOrbs(dt)
	if #orbs == 0 then
		return
	end
	local to = barPoint()
	local size = UiFit.compact(gui) and 12 or 17
	for i = #orbs, 1, -1 do
		local o = orbs[i]
		o.t += dt
		local pop = Fx.out(o.t / o.pop)
		local k = math.clamp((o.t - o.pop) / o.fly, 0, 1)
		local p = (o.from + o.out * pop):Lerp(to, k * k) + Vector2.new(0, -40 * math.sin(k * math.pi))
		o.gui.Position = UDim2.fromOffset(p.X, p.Y)
		local s = size * (0.4 + 0.6 * pop) * (1 - 0.35 * k)
		o.gui.Size = UDim2.fromOffset(s, s)
		if k >= 1 then
			o.gui:Destroy()
			table.remove(orbs, i)
			XpShow.deliver(o.xp)
			SoundBank.ui("XpOrb", o.pitch)
		end
	end
end

local matchId = 0 -- растёт при каждом сбросе опыта
XpShow.on("gain", function(xp)
	-- атрибут опыта и место, где его дали, приходят порознь: ждём место мгновение
	local match = matchId
	task.delay(0.08, function()
		if match == matchId then -- за это мгновение матч мог кончиться
			throwOrbs(xp)
		end
	end)
end)

------------------------------------------------------------------
-- 2. Нарастание: герой светится вместе с полоской
------------------------------------------------------------------
local glow = make("Highlight", {
	Name = "LevelGlow", FillColor = GOLD, OutlineColor = Color3.fromRGB(255, 240, 190),
	FillTransparency = 1, OutlineTransparency = 1, DepthMode = Enum.HighlightDepthMode.Occluded, Enabled = false,
}, gui)
local glowTween = nil

local function glowTo(seconds, fill, outline)
	if glowTween then
		glowTween:Cancel()
	end
	glowTween = TweenService:Create(glow, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		FillTransparency = fill, OutlineTransparency = outline,
	})
	glowTween:Play()
end

XpShow.on("charge", function()
	SoundBank.ui("LevelCharge")
	local root = rootOf(player)
	if not root then
		return
	end
	glow.Adornee = player.Character
	glow.FillColor, glow.FillTransparency, glow.OutlineTransparency = GOLD, 1, 1
	glow.Enabled = true
	glowTo(LevelUpRules.CHARGE, 0.35, 0)
	LevelShow.charge(feet(root), LevelUpRules.CHARGE)
end)

------------------------------------------------------------------
-- 3–5. Взрыв, надпись, прибавка
------------------------------------------------------------------
local function throwConfetti(from)
	local h = UiFit.area(gui).Y
	for i = 1, Fx.n(36) do
		local size = Fx.rand(7, 13) * (UiFit.compact(gui) and 0.75 or 1)
		table.insert(confetti, {
			gui = make("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = CONFETTI[(i - 1) % #CONFETTI + 1], BorderSizePixel = 0,
				Size = UDim2.fromOffset(size, size * 0.6), Position = UDim2.fromOffset(from.X, from.Y), ZIndex = 2,
			}, gui),
			p = from, v = Vector2.new(Fx.rand(-0.65, 0.65), Fx.rand(-1.05, -0.35)) * h,
			w = size, turn = Fx.rand(-500, 500), t = 0, life = Fx.rand(1, 1.5), g = 1.5 * h,
		})
	end
end

local function stepConfetti(dt)
	for i = #confetti, 1, -1 do
		local c = confetti[i]
		c.t += dt
		if c.t >= c.life then
			c.gui:Destroy()
			table.remove(confetti, i)
		else
			c.v = c.v * math.max(0, 1 - 1.6 * dt) + Vector2.new(0, c.g * dt)
			c.p += c.v * dt
			c.gui.Position = UDim2.fromOffset(c.p.X, c.p.Y)
			c.gui.Rotation = c.turn * c.t
			c.gui.Size = UDim2.fromOffset(c.w, c.w * (0.15 + 0.5 * math.abs(math.sin(c.t * 9 + i)))) -- кувыркается
			c.gui.BackgroundTransparency = math.clamp((c.t / c.life - 0.7) / 0.3, 0, 1)
		end
	end
end

local card = nil -- надпись на экране: { holder, start, counts = { { label, word, value, at } } }

local function word(parent, props)
	local l = make("TextLabel", {
		BackgroundTransparency = 1, Font = Enum.Font.GothamBlack, TextScaled = true, TextColor3 = WHITE,
		TextStrokeTransparency = 1, ZIndex = 4,
	}, parent)
	for k, v in pairs(props) do
		l[k] = v
	end
	local edge = make("UIStroke", { Color = INK, Thickness = 2.5 }, l)
	return l, edge
end

local function clearCard()
	if card then
		card.holder:Destroy()
		card = nil
	end
end

-- Левый край столбика способностей на экране надписи. Берём сами кнопки: у телефона с вырезом их экран уже этого
local function skillsLeft()
	local skills = player:FindFirstChild("PlayerGui") and player.PlayerGui:FindFirstChild("SkillsUI")
	local slot = skills and skills:FindFirstChild("Slot_Q", true)
	if slot and slot.AbsoluteSize.X > 0 then
		return slot.AbsolutePosition.X + (skills.IgnoreGuiInset and 0 or GuiService:GetGuiInset().X)
	end
	return UiFit.area(gui).X + UiFit.skillColumn(gui).right - UiFit.skillColumn(gui).side
end

local function showCard(old, new)
	clearCard()
	local small = UiFit.compact(gui)
	local reward = Rules.reward(old, new, player:GetAttribute("HeroClass") or Config.HeroClasses.order[1], player:GetAttribute("SwordMult"))
	local w, titleH, rowH = small and 300 or 560, small and 42 or 78, small and 20 or 34
	-- надпись над головой героя: сам герой и кнопки боя остаются открыты
	-- и под верхней плашкой боя с полосой подсказки: их строки надпись не закрывает
	local under = UiFit.underHeader(gui)
	local top = small and math.max(math.floor(UiFit.area(gui).Y * 0.17), under + 4) or under + 46
	top = math.max(top, (UiFit.slotPlace(gui))) -- и под строками вожака и подсказок
	-- на телефоне надпись левее столбика способностей: «ЗДОРОВЬЕ +23» задевало кнопку (снимок из Studio)
	local middle = UiFit.area(gui).X / 2
	if small then
		local right = skillsLeft() - 10
		w = math.min(w, right - 4)
		middle = math.min(middle, right - w / 2)
	end
	local holder = make("Frame", {
		Name = "LevelUp", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(middle, top),
		Size = UDim2.fromOffset(w, titleH + rowH * 2 + 6),
	}, gui)
	local parts = {}
	local title, titleEdge = word(holder, {
		Name = "Title", Text = "УРОВЕНЬ " .. new .. "!", AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 0), Size = UDim2.fromOffset(w, titleH), Rotation = -7,
	})
	table.insert(parts, { title, titleEdge })
	-- вылетает крупной и растёт вниз, не на верхнюю плашку; и не за край экрана: на телефоне надпись стоит левее середины
	local scale = make("UIScale", { Scale = math.clamp(2 * (math.min(middle, UiFit.area(gui).X - middle) - 4) / w, 1, 2.4) }, title)
	TweenService:Create(scale, TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	TweenService:Create(title, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Rotation = 0, TextColor3 = GOLD }):Play()

	local counts = {}
	local function stat(name, text, value, color, side, at)
		local l, edge = word(holder, {
			Name = name, Text = "", TextColor3 = color, AnchorPoint = Vector2.new(side, 0), Position = UDim2.new(0.5, side == 1 and -8 or 8, 0, titleH + 3),
			Size = UDim2.fromOffset(w / 2 - 8, rowH), TextXAlignment = side == 1 and Enum.TextXAlignment.Right or Enum.TextXAlignment.Left,
		})
		table.insert(parts, { l, edge })
		table.insert(counts, { label = l, text = text, value = value, at = at })
	end
	stat("Damage", "УРОН", reward.damage, WHITE, 1, 0.25)
	stat("Health", "ЗДОРОВЬЕ", reward.hp, HEALTH, 0, 0.45)
	if reward.news then
		local l, edge = word(holder, {
			Name = "News", Text = "", TextColor3 = Color3.fromRGB(150, 220, 255), AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, titleH + rowH + 6), Size = UDim2.fromOffset(w, rowH * 0.9),
		})
		table.insert(parts, { l, edge })
		table.insert(counts, { label = l, text = "Новое: " .. reward.news, at = 0.45 })
	end
	card = { holder = holder, t = 0, counts = counts, parts = parts, hold = Rules.hold(old, new) }
end

local COUNT = 0.4 -- за сколько прибавка досчитывается
local FADE = 0.25

local function stepCard(dt)
	if not card then
		return
	end
	card.t += dt
	for _, c in ipairs(card.counts) do
		if card.t >= c.at then
			local k = Fx.out((card.t - c.at) / COUNT)
			c.label.Text = c.value and string.format("%s +%d", c.text, math.floor(c.value * k + 0.5)) or c.text
		end
	end
	-- гаснет к моменту, когда откроется окно выбора усиления
	local fade = math.clamp((card.t - card.hold + FADE) / FADE, 0, 1)
	if fade > 0 then
		for _, p in ipairs(card.parts) do
			p[1].TextTransparency, p[2].Transparency = fade, fade
		end
	end
	if fade >= 1 then
		clearCard()
	end
end

local function feel(name, ...)
	local folder = workspace:FindFirstChild("CombatFeel")
	local event = folder and folder:FindFirstChild(name)
	if event then
		event:Fire(...)
	end
end

XpShow.on("burst", function(old, new)
	SoundBank.ui("LevelUp", 1.15)
	showCard(old, new)
	local root = rootOf(player)
	throwConfetti(onScreen(root and root.Position + Vector3.new(0, 2, 0)))
	if root then
		LevelShow.burst(feet(root))
		glow.FillColor, glow.FillTransparency = WHITE, 0
		glowTo(0.4, 1, 1)
		feel("Kick", 0, -0.5, 1.2)
		feel("Rumble", 0.25, 0.25)
	end
end)

XpShow.on("free", function()
	glow.Enabled = false
	glow.Adornee = nil
end)

XpShow.on("reset", function()
	matchId += 1
	origin = nil
	for _, list in ipairs({ orbs, confetti }) do
		for _, o in ipairs(list) do
			o.gui:Destroy()
		end
		table.clear(list)
	end
	clearCard()
	glow.Enabled = false
	glow.Adornee = nil
end)

RunService.RenderStepped:Connect(function(dt)
	stepOrbs(dt)
	stepConfetti(dt)
	stepCard(dt)
end)

------------------------------------------------------------------
-- Новый уровень другого игрока рядом
------------------------------------------------------------------
local function watch(other)
	if other == player then
		return
	end
	local last = other:GetAttribute("HeroLevel") or 1
	other:GetAttributeChangedSignal("HeroLevel"):Connect(function()
		local now = other:GetAttribute("HeroLevel") or 1
		local root, cam = rootOf(other), workspace.CurrentCamera
		if now > last and root and cam and (cam.CFrame.Position - root.Position).Magnitude < SEE_OTHERS then
			LevelShow.burst(feet(root), true)
		end
		last = now
	end)
end
Players.PlayerAdded:Connect(watch)
for _, other in ipairs(Players:GetPlayers()) do
	watch(other)
end
