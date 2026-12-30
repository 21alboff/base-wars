-- LocalScript "TrialUI" -> StarterPlayerScripts.Client
-- Интерфейс Арены: оружие и полоска прокачки, печати, окно платформы (сбор группы), таймер до ярости с подсказкой,
-- итог боя, кнопка выхода.
-- Всё считает сервер (Server.Trials), сюда приходит только состояние (TrialRemotes.State).

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ArenaMap = require(Shared:WaitForChild("ArenaMap"))
local ArenaRules = require(Shared:WaitForChild("ArenaRules"))
local TrialBosses = require(Shared:WaitForChild("TrialBosses"))
local TrialRules = require(Shared:WaitForChild("TrialRules"))
local UiFit = require(script.Parent:WaitForChild("UiFit"))
local LiteMode = require(script.Parent:WaitForChild("LiteMode"))
local Glass = require(script.Parent:WaitForChild("Glass"))
local HintTip = require(script.Parent:WaitForChild("HintTip"))
local LevelOrb = require(script.Parent:WaitForChild("LevelOrb"))
local Theme = require(script.Parent:WaitForChild("Theme"))

local remotes = ReplicatedStorage:WaitForChild("TrialRemotes")
local StateEvent = remotes:WaitForChild("State")
local RequestEvent = remotes:WaitForChild("Request")

local player = Players.LocalPlayer

local function make(className, props, parent)
	local o = Instance.new(className)
	for k, v in pairs(props) do
		o[k] = v
	end
	o.Parent = parent
	return o
end

local function corner(o, r)
	make("UICorner", { CornerRadius = UDim.new(0, r or 10) }, o)
end

local gui = make("ScreenGui", {
	Name = "TrialUI",
	ResetOnSpawn = false,
	IgnoreGuiInset = false,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	Enabled = false,
}, player:WaitForChild("PlayerGui"))

------------------------------------------------------------------
-- Панель оружия (слева сверху)
------------------------------------------------------------------
-- Как у героя в бою: круг уровня оружия с дугой урона до следующего, рядом две строки и кнопки-иконки под палец.
-- Низ панели выше зоны джойстика телефона
local PANEL_H, PANEL_W = 62, 312
local panel = make("Frame", {
	Name = "Stick",
	Position = UDim2.new(0, 12, 0, 6),
	Size = UDim2.new(0, PANEL_W, 0, PANEL_H),
}, gui)
Glass.panel(panel, 18, 0.35)

local orb = LevelOrb.new(panel, Theme, { name = "WeaponLevel" })
orb.size(48)
orb.frame.Position = UDim2.new(0, 32, 0.5, 0)
local weaponNote = ""
HintTip.attach(orb.frame, function()
	return "Уровень оружия", weaponNote
end)

local function line(name, y, h, size, color, bold)
	return make("TextLabel", {
		Name = name,
		BackgroundTransparency = 1,
		Position = UDim2.new(0, 64, 0, y),
		Size = UDim2.new(1, -170, 0, h),
		Font = bold and Enum.Font.GothamBold or Enum.Font.Gotham,
		TextSize = size,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = color,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = "",
	}, panel)
end
local title = line("Title", 7, 18, 15, Glass.TEXT, true)
local sub = line("Sub", 25, 15, 12, Glass.TEXT)
-- сколько урона уже нанесено манекену и сколько нужно до следующего оружия
local barText = line("Need", 40, 15, 12, Glass.MUTED)

local function iconButton(name, icon, x, kind, head, text)
	local b = make("TextButton", {
		Name = name,
		Position = UDim2.new(1, x, 0.5, -23),
		Size = UDim2.fromOffset(46, 46),
		Text = "",
		AutoButtonColor = true,
	}, panel)
	Glass.button(b, kind)
	Theme.picture(b, "Icon", icon, 32, UDim2.fromScale(0.5, 0.5), { AnchorPoint = Vector2.new(0.5, 0.5) })
	local tip = HintTip.attach(b, function() -- пальцем — по удержанию: иначе ребёнок узнаёт, что это выход, когда уже вышел (отчёт dot 501)
		return head, text
	end, { hold = true })
	return b, tip
end
local exitButton, exitTip = iconButton("Exit", "exit", -54, "plain", "Выйти с Арены", "Вернуться в лобби.")
exitButton.Activated:Connect(function()
	if not exitTip.held() then
		RequestEvent:FireServer("leave")
	end
end)

-- Оружейная: какой вид держать в руке. Окно в ArmouryUI, открывает его и стойка на месте бойца
local armouryButton, armouryTip = iconButton("Armoury", "item_twinBlades", -104, "plain", "Оружейная", "Выбрать, какое оружие держать в руке.")
armouryButton.Activated:Connect(function()
	local window = not armouryTip.held() and player.PlayerGui:FindFirstChild("ArmouryUI")
	if window then
		window.Enabled = not window.Enabled
	end
end)

-- «Графика» на телефоне: справа от панели оружия, пока нет боя (на большом экране своя кнопка у LiteMode)
local graphicsButton = make("TextButton", {
	Name = "Graphics",
	Position = UDim2.new(0, 12 + PANEL_W + 6, 0, 6),
	Size = UDim2.fromOffset(120, 44),
	Font = Enum.Font.GothamBold,
	TextSize = 13,
	TextWrapped = true,
	TextColor3 = Glass.TEXT,
	AutoButtonColor = true,
	Visible = false,
}, gui)
Glass.panel(graphicsButton, 14, 0.4)
LiteMode.bind(graphicsButton, "\n")

-- 1234567 -> «1 234 567»
local function grouped(n)
	local s = tostring(math.floor(n))
	return (string.gsub(string.reverse(s), "(%d%d%d)", "%1 "):reverse():gsub("^ ", ""))
end

------------------------------------------------------------------
-- Таймер боя (сверху по центру) и подсказка
------------------------------------------------------------------
local timerFrame = make("Frame", {
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 10),
	Size = UDim2.new(0, 260, 0, 70),
	Visible = false,
}, gui)
Glass.panel(timerFrame, 16, 0.22) -- темнее прочих: красные секунды читаются и на снегу
local timerText = make("TextLabel", {
	BackgroundTransparency = 1,
	Size = UDim2.new(1, 0, 0, 44),
	Font = Enum.Font.GothamBlack,
	TextSize = 40,
	TextColor3 = Color3.fromRGB(255, 255, 255),
	Text = "0:45",
}, timerFrame)
local levelText = make("TextLabel", {
	BackgroundTransparency = 1,
	Position = UDim2.new(0, 0, 0, 44),
	Size = UDim2.new(1, 0, 0, 22),
	Font = Enum.Font.GothamBold,
	TextSize = 16,
	TextColor3 = Glass.TEXT,
	Text = "",
}, timerFrame)

local tipText = make("TextLabel", {
	Name = "Tip",
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -24), -- внизу, под героем: вверху стоит босс, и подсказка ложилась прямо на него
	TextYAlignment = Enum.TextYAlignment.Bottom,
	Size = UDim2.new(0.6, 0, 0, 50),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBold,
	TextSize = 18,
	TextWrapped = true,
	TextColor3 = Color3.fromRGB(255, 255, 255),
	TextStrokeTransparency = 0.3,
	Text = "",
	Visible = false,
}, gui)

------------------------------------------------------------------
-- Итог боя (по центру экрана)
------------------------------------------------------------------
local resultFrame = make("Frame", {
	Name = "Result",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.38),
	Size = UDim2.new(0, 420, 0, 150),
	Visible = false,
}, gui)
require(script.Parent:WaitForChild("CoreCorner")).follow(resultFrame) -- список игроков Roblox не лежит поверх
local resultStroke = Glass.panel(resultFrame, 18, 0.2)
resultStroke.Thickness, resultStroke.Transparency = 2, 0.1
make("UISizeConstraint", { MaxSize = Vector2.new(420, 220) }, resultFrame)
local resultText = make("TextLabel", {
	BackgroundTransparency = 1,
	Position = UDim2.new(0, 12, 0, 8),
	Size = UDim2.new(1, -24, 1, -16),
	Font = Enum.Font.GothamBold,
	TextSize = 20,
	TextWrapped = true,
	TextColor3 = Glass.TEXT,
	Text = "",
}, resultFrame)

-- Итог прежнего боя, когда уже идёт новый (late): узкая карточка у правого края, босса не закрывает
local late = false
local function placeResult()
	local camera = workspace.CurrentCamera
	local w = camera and camera.ViewportSize.X or 1000
	local phone = TrialBosses.phoneTop(camera and camera.ViewportSize, GuiService:GetGuiInset().Y) ~= nil -- справа кнопка «Удар»
	local _, breaks = string.gsub(resultText.Text, "\n", "")
	resultFrame.AnchorPoint = Vector2.new(late and 1 or 0.5, 0.5)
	resultFrame.Position = late and UDim2.new(1, -12, 0.38, 0) or phone and UDim2.new(0.5, 0, 0, 6 + PANEL_H + 8 + 65) or UDim2.fromScale(0.5, 0.38) -- ниже кнопок панели
	resultFrame.Size = late and UDim2.new(0, math.min(230, w * 0.28), 0, 34 + breaks * 24) or UDim2.new(0, math.min(420, phone and w * 0.5 or w - 40), 0, phone and 130 or 150)
	resultText.TextSize = late and 13 or phone and 16 or 20
end

------------------------------------------------------------------
-- Платформа (снизу по центру): кто собрался, сколько мест, кого пускать. Кнопки только у старшего, под палец (44)
------------------------------------------------------------------
local PAD_W, PAD_H = 372, 172
local padFrame = make("Frame", {
	Name = "Platform",
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -10),
	Size = UDim2.new(0, PAD_W, 0, PAD_H),
	Visible = false,
}, gui)
Glass.panel(padFrame, 18)
local function padLabel(name, y, h, size, color)
	return make("TextLabel", {
		Name = name,
		BackgroundTransparency = 1,
		Position = UDim2.new(0, 12, 0, y),
		Size = UDim2.new(1, -24, 0, h),
		Font = Enum.Font.GothamBold,
		TextSize = size,
		TextColor3 = color,
		TextWrapped = h > 30,
		TextTruncate = h > 30 and Enum.TextTruncate.AtEnd or Enum.TextTruncate.SplitWord, -- AtEnd режет по словам: длинное имя пропадало целиком (Studio, 01be51c)
		Text = "",
	}, padFrame)
end
local padTitle = padLabel("Title", 6, 22, 17, Glass.TEXT)
local padWho = padLabel("Who", 28, 18, 14, Glass.TEXT)
local padPower = padLabel("Power", 46, 18, 13, Glass.MUTED)
local padWait = padLabel("Wait", 70, 92, 17, Glass.TEXT)
local function padButton(name, x, y, w, text)
	local b = make("TextButton", {
		Name = name,
		Position = UDim2.new(0, x, 0, y),
		Size = UDim2.new(0, w, 0, 44),
		Font = Enum.Font.GothamBold,
		TextSize = 16,
		TextColor3 = Glass.TEXT,
		Text = text,
		AutoButtonColor = true,
	}, padFrame)
	Glass.button(b)
	return b
end
local padSizes = {}
for n = 1, ArenaRules.MAX do
	padSizes[n] = padButton("Size" .. n, 12 + (n - 1) * 50, 70, 46, tostring(n))
	padSizes[n].Activated:Connect(function()
		RequestEvent:FireServer("pad", n)
	end)
end
local padFriends = padButton("Friends", 216, 70, PAD_W - 228, "Пускать всех")
local padStart = padButton("Start", 12, 120, PAD_W - 24, "Начать бой")
local pad = nil -- состояние платформы с сервера
padFriends.Activated:Connect(function()
	if pad then
		RequestEvent:FireServer("pad", nil, not pad.friends)
	end
end)
padStart.Activated:Connect(function()
	if pad then
		RequestEvent:FireServer(pad.startAt and "cancel" or "start")
	end
end)

local REFUSED = {
	full = "На платформе уже полная группа. Подождите, пока она уедет",
	friends = "Сюда пускают только друзей старшего.\nНовая дружба видна через минуту или после перезахода",
	going = "Группа уже поднимается. Следующая платформа будет через миг",
	outdated = "Вышло обновление игры.\nЗайдите в игру заново, чтобы биться",
	soon = "Этот босс ещё в пути. Идите к следующей арке",
}
local missed = nil -- { hall, untilClock }: герой сошёл во время отсчёта, окно несколько секунд говорит почему боя нет
local MISSED_TIME = 5
local function showPad()
	padFrame.Visible = pad ~= nil or missed ~= nil
	if pad then
		missed = nil
	elseif missed then
		padTitle.Text = string.format("Арка %s · подъём отменён", ArenaMap.roman(missed.hall))
		padWho.Text, padPower.Text = "", ""
		padWait.Text = "Вы сошли с платформы до подъёма. Вернитесь на неё, нажмите «Начать бой» и стойте на месте"
		padWait.Visible, padFriends.Visible, padStart.Visible = true, false, false
		for _, b in ipairs(padSizes) do
			b.Visible = false
		end
		return
	else
		return
	end
	padTitle.Text = string.format("Арка %s · %s", ArenaMap.roman(pad.hall), TrialRules.Levels[pad.hall].name)
	local names, me, weak, over = {}, false, nil, nil -- over: босс выше уровнем
	for i, m in ipairs(pad.members) do
		names[i] = i == 1 and #pad.members > 1 and m.name .. " (старший)" or m.name
		me = me or m.id == player.UserId
		over = m.id == player.UserId and ArenaRules.hurtText(m.weapon, pad.hall) or over
		weak = (not weak or m.damage < weak.damage) and m or weak
	end
	padWho.Text = #names > 0 and string.format("%d из %d: %s", #names, pad.size, table.concat(names, ", ")) or ""
	padPower.Text = #names > 1 and string.format("Здоровье босса ×%s · сила %d, как у %s", (string.gsub(tostring(math.round(ArenaRules.bossScale(#names).hp * 10) / 10), "%.", ",")), weak.damage, weak.name) -- длинное имя обрежется последним
		or over or "Босс крепнет с группой, сила по слабейшему"
	padPower.TextColor3 = over and #names <= 1 and Glass.RED or Glass.MUTED
	local boss = me and pad.members[1].id == player.UserId
	for n, b in ipairs(padSizes) do
		b.Visible = boss
		Glass.button(b, n == pad.size and "on" or "plain")
	end
	padFriends.Visible, padStart.Visible = boss, boss
	padFriends.Text = pad.friends and "Только друзья" or "Пускать всех"
	Glass.button(padFriends, pad.friends and "on" or "plain")
	padWait.Visible = not boss
	local clock = pad.startAt or pad.autoAt
	local left = clock and math.max(0, math.ceil(clock - workspace:GetServerTimeNow()))
	if boss then
		padStart.Text = pad.startAt and string.format("Подъём через %d · отменить", left) or left and string.format("Начать бой (сам через %d)", left) or "Начать бой"
		Glass.button(padStart, pad.startAt and "stop" or "go")
	elseif me then
		padWait.Text = pad.startAt and string.format("Подъём через %d", left)
			or string.format("Ждём старшего%s\n%s", left and string.format(": подъём не позже чем через %d", left) or "", pad.friends and "Входят только его друзья" or "Войти может любой")
	else
		padWait.Text = pad.refused == "locked" and string.format("Эта арка ещё закрыта. Сначала победите босса арки %s", ArenaMap.roman((pad.reached or 1)))
			or REFUSED[pad.refused] or ""
	end
end

-- На узком экране телефона окна поуже, а панель оружия в бою не заходит под таймер
local fighting = false
local function fitToScreen()
	local camera = workspace.CurrentCamera
	local w = camera and camera.ViewportSize.X or 1000
	local low = TrialBosses.phoneTop(camera and camera.ViewportSize, GuiService:GetGuiInset().Y)
	if low then -- телефон боком: время и имя босса в одну строку
		timerFrame.Position = UDim2.new(0.5, 0, 0, low.timer)
		timerFrame.Size = UDim2.new(0, low.width, 0, 28)
		timerText.Size, timerText.TextSize = UDim2.new(0, 70, 1, 0), 22
		levelText.Position, levelText.Size, levelText.TextSize = UDim2.new(0, 70, 0, 0), UDim2.new(1, -74, 1, 0), low.width < 260 and 13 or 14
	else
		timerFrame.Position = UDim2.new(0.5, 0, 0, 10)
		timerFrame.Size = UDim2.new(0, 260, 0, 70)
		timerText.Size, timerText.TextSize = UDim2.new(1, 0, 0, 44), 40
		levelText.Position, levelText.Size, levelText.TextSize = UDim2.new(0, 0, 0, 44), UDim2.new(1, 0, 0, 22), 16
	end
	tipText.TextSize = low and 15 or 18
	placeResult()
	tipText.Size = UDim2.new(0, low and math.min(600, w * 0.5) or math.min(600, w - 40), 0, 60) -- по бокам джойстик и прыжок
	local PANEL_W = UiFit.compact(gui) and PANEL_W or 380 -- на большом экране строка с печатями целиком (Studio, 6940589)
	-- по ширине окна, а не экрана: на телефоне с вырезом окно уже, и панель заходила бы под полосу босса
	local wide = fighting and math.clamp(UiFit.area(gui).X / 2 - (low and low.width / 2 or 130) - 24, 150, PANEL_W) or PANEL_W
	panel.Size = UDim2.new(0, wide, 0, PANEL_H)
	-- в бою на узком экране остаются урон, кто в строю и выход
	local short = fighting and wide < PANEL_W
	orb.frame.Visible, title.Visible, barText.Visible = not short, not short, not short
	sub.Position, sub.Size = UDim2.new(0, short and 12 or 64, 0, short and 8 or 25), UDim2.new(1, short and -74 or fighting and -124 or -174, 0, short and 46 or 15)
	sub.TextWrapped, sub.TextSize = short, short and 14 or 12
	title.Size, barText.Size = UDim2.new(1, fighting and -124 or -174, 0, 18), UDim2.new(1, fighting and -124 or -174, 0, 15)
	armouryButton.Visible = not fighting -- в бою не до переодеваний
	graphicsButton.Visible = not fighting and UiFit.compact(gui)
end
if workspace.CurrentCamera then
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fitToScreen)
end
UiFit.onResize(gui, fitToScreen)

------------------------------------------------------------------
-- Состояние
------------------------------------------------------------------
local run = nil -- { level, name, endsAt, tip, limit, intro }
local inside = false
-- Пока камера ведёт выход босса (атрибут BossIntro ставит TrialBoss), окна Арены спрятаны
local function applyShown()
	gui.Enabled = inside and not player:GetAttribute("BossIntro") and not player:GetAttribute("MatchSide") -- в матче окон Арены нет
end
player:GetAttributeChangedSignal("BossIntro"):Connect(applyShown)
player:GetAttributeChangedSignal("MatchSide"):Connect(applyShown)
-- Вошёл или вышел, а сводка сервера так и не пришла: просим ещё раз, иначе нет панели и кнопки выхода (отчёт dot 359)
player:GetAttributeChangedSignal("InTrials"):Connect(function()
	task.delay(1.5, function()
		if inside ~= (player:GetAttribute("InTrials") == true) then
			RequestEvent:FireServer("state")
		end
	end)
end)
local resultToken = nil
local tipToken = nil

local function showResult(res)
	resultText.Text = res.text or ""
	late = res.late == true
	placeResult()
	resultStroke.Color = res.win and Glass.MINT or Glass.RED
	resultFrame.Visible = true
	local token = {}
	resultToken = token
	task.delay(res.win and 6 or 8, function() -- после поражения надо успеть прочесть приём
		if resultToken == token then
			resultFrame.Visible = false
		end
	end)
end

local bossTip = nil -- подсказка боя, которую ещё не дочитали: { text, left — сколько ей осталось, from — с какого мига видна }
local function put(text, seconds, after)
	tipText.Text = text
	tipText.Visible = true
	tipText.TextTransparency = 0
	local token = {}
	tipToken = token
	task.delay(seconds, function()
		if tipToken == token then
			after()
		end
	end)
end
local function fade()
	bossTip = nil
	TweenService:Create(tipText, TweenInfo.new(0.6), { TextTransparency = 1 }):Play()
end
local function showTip(text)
	local _, words = string.gsub(text, "%S+", "")
	bossTip = { text = text, left = math.max(5, 3 + 0.4 * words), from = os.clock() } -- длинную ребёнок читает 8–9 секунд (отчёт dot 450)
	put(text, bossTip.left, fade)
end
-- Короткая строка поверх: недочитанная подсказка возвращается на оставшееся время (отчёт dot 462)
local function interrupt(text)
	local tip = bossTip
	if tip and tip.from then
		tip.left -= os.clock() - tip.from
		tip.from = nil
	end
	local back = tip and tip.left > 1
	put(text, back and 2.5 or 5, function()
		if back and run and tipText.Visible then
			tip.from = os.clock()
			put(tip.text, tip.left, fade)
		else
			fade()
		end
	end)
end

local fallen = nil -- товарищ, который только что выбыл
StateEvent.OnClientEvent:Connect(function(state)
	if typeof(state) ~= "table" then
		return
	end
	inside = state.inside == true
	applyShown()
	title.Text = state.weaponName or ""
	local left = state.stoneLeft or 0
	sub.Text = left > 0 and string.format("Урон %d · Камень %d мин", state.damage or 0, math.ceil(left / 60)) or string.format("Урон %d · Печати %d", state.damage or 0, state.seals or 0)
	weaponNote = state.weaponNeed and string.format("До следующего уровня осталось %s урона. Бейте свой манекен: удары по нему считаются ×%d.",
		grouped(math.max(0, state.weaponNeed - (state.weaponXp or 0))), state.dummyMult or 1) or "Последний уровень, сильнее оружия нет."
	barText.Text = state.weaponNeed and string.format("%s / %s", grouped(state.weaponXp or 0), grouped(state.weaponNeed))
		or "Последний уровень"
	orb.write(state.weapon or 1, state.weaponNeed and state.weaponXp or nil, state.weaponNeed or 0, 0)
	local fill = state.maxed and 1 or math.clamp(state.progress or 0, 0, 1)
	orb.step(0, { fill = fill, lead = fill, count = 0, beat = 0, calm = true })
	local wasRun = run
	run = state.run
	if run then -- в бою бьём силой группы, а не своей
		local up, was = 0, {}
		for _, m in ipairs(wasRun and wasRun.level == run.level and wasRun.group or {}) do
			was[m.id] = m.alive
		end
		for _, m in ipairs(run.group or {}) do
			up += m.alive and 1 or 0
			if was[m.id] and not m.alive and m.id ~= player.UserId then
				fallen = m.name
			end
		end
		sub.Text = string.format("Урон %d", run.damage or state.damage or 0) .. (#(run.group or {}) > 1 and string.format(" · В строю %d из %d", up, #run.group) or "")
	end
	pad = state.pad
	-- на платформе или в бою: лавка огра закрывается, зов в замок ждёт (LobbyShopUI, HomeBaseUI)
	player:SetAttribute("TrialBusy", inside and (run and "run" or pad and "pad") or nil)
	if pad then
		pad.reached = state.reached
	end
	if state.missed then
		local note = { hall = state.missed }
		missed = note
		task.delay(MISSED_TIME, function()
			if missed == note then
				missed = nil
				showPad()
			end
		end)
	elseif run or not inside then
		missed = nil
	end
	showPad()
	timerFrame.Visible = run ~= nil
	fighting = run ~= nil
	fitToScreen()
	if run and not wasRun then
		resultFrame.Visible = false -- начался новый бой: итог прошлого больше не нужен
	end
	if run then
		levelText.Text = run.enraged and "Ярость!" or timerFrame.Size.X.Offset < 260 and run.name -- узкий телефон: номер арки не влезает рядом с длинным именем
			or string.format("%s · %s", ArenaMap.roman(run.level), run.name)
		-- подсказка появляется, когда выход босса закончился и начался бой
		if not run.intro and (not wasRun or wasRun.intro or wasRun.level ~= run.level) then
			showTip(run.weakest and string.format("%s\nСила группы по самому слабому: %s", run.tip, run.weakest) or run.tip)
		end
	end
	if fallen and run then
		interrupt(fallen .. " выбывает из боя")
	end
	fallen = nil
	if state.result then
		tipText.Visible = tipText.Visible and state.result.late == true
		showResult(state.result)
	end
	if state.left then
		resultFrame.Visible = false
		tipText.Visible = false
	end
end)

-- Таймер тикает сам по серверному времени
local acc = 0
RunService.Heartbeat:Connect(function(dt)
	if not run and not pad then
		return
	end
	acc += dt
	if acc < 0.1 then
		return
	end
	acc = 0
	if pad and (pad.startAt or pad.autoAt) then
		showPad()
	end
	if not run then
		return
	end
	if not run.endsAt then
		return
	end
	-- во время выхода босса таймер стоит на полном времени боя
	local left = math.clamp(run.endsAt - workspace:GetServerTimeNow(), 0, run.limit or math.huge)
	timerText.Text = string.format("%d:%02d", math.floor(left / 60), math.floor(left % 60))
	timerText.TextColor3 = left <= 10 and Glass.RED or Color3.fromRGB(255, 255, 255)
end)

RequestEvent:FireServer("state")
