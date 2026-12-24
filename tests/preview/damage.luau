-- Сценарий tests/preview/damage.py: настоящие HeroCombat, SkillsUI, CreepBars, ArmyBars, HealShow и цифры урона
-- на заглушке Roblox. Проверяет правила показа и печатает рамки по кадрам для картинки (SCENARIO: check, film, phone).
local clock = 100
local realClock = os.clock
os = setmetatable({ clock = function() return clock end }, { __index = os })

-- время двигает тест: ожидания просыпаются в свой срок
local sleepers = {}
local function resume(co, ...)
	local ok, err = coroutine.resume(co, ...)
	assert(ok, tostring(err) .. "\n" .. debug.traceback(co))
end
task.wait = function(t)
	table.insert(sleepers, { clock + (t or 0), coroutine.running() })
	coroutine.yield()
	return t or 0
end
task.spawn = function(f, ...) resume(coroutine.create(f), ...) end
task.delay = function(t, f, ...) table.insert(sleepers, { clock + t, coroutine.create(f), ... }) end
task.defer = function(f, ...) task.delay(0, f, ...) end

local RS, Run, Players = game:GetService("ReplicatedStorage"), game:GetService("RunService"), game:GetService("Players")
local UIS = game:GetService("UserInputService")
for _, name in ipairs({ "PreSimulation", "Stepped", "RenderStepped", "Changed", "PostSimulation", "TouchTap", "WindowFocusReleased", "PointerAction", "StateChanged", "FreeFalling", "Running", "Jumping", "TouchTapInWorld", "CharacterRemoving", "Completed" }) do
	__SIGNALS[name] = true
end
local priority = setmetatable({}, { __index = function() return { Value = 200 } end })
Enum = setmetatable({ RenderPriority = priority }, { __index = Enum })
rawset(Run, "BindToRenderStep", function() end)
local actions = game:GetService("ContextActionService")
for _, name in ipairs({ "BindAction", "UnbindAction", "SetTitle", "SetPosition", "GetButton" }) do
	rawset(actions, name, function() end)
end
local function folder(name, parent, kids)
	local f = Instance.new("Folder")
	f.Name, f.Parent = name, parent
	for _, k in ipairs(kids or {}) do
		local r = Instance.new("RemoteEvent")
		r.Name, r.Parent = k, f
	end
	return f
end
folder("Shared", RS)
local remotes = folder("HeroRemotes", RS, { "Skill", "ChooseClass", "Hit", "Attack", "Action", "Knock", "StaffBolt" })
local creeps = folder("Creeps", workspace)
local FILM = SCENARIO ~= "check"
local PHONE = SCENARIO == "phone"
local W, H = PHONE and 844 or 960, PHONE and 390 or 540
UIS.TouchEnabled, UIS.KeyboardEnabled, UIS.MouseEnabled = PHONE, not PHONE, not PHONE
-- камера за спиной героя: простая проекция, существо в 12 стадах от неё
local camera = { ViewportSize = Vector2.new(W, H), CFrame = CFrame.new(0, 9, 14), FieldOfView = 70 }
function camera:WorldToViewportPoint(p)
	local depth = 16 - p.Z
	local k = H * 0.9 / depth
	return Vector3.new(W / 2 + p.X * k, H * 0.45 - (p.Y - 6) * k, depth), true
end
workspace.CurrentCamera = camera

local function person(name, at, health)
	local m, r, h = Instance.new("Model"), Instance.new("Part"), Instance.new("Humanoid")
	m.Name = name
	r.Name, r.Size, r.CFrame, r.Parent = "HumanoidRootPart", Vector3.new(2, 2, 1), CFrame.new(at), m
	r.AssemblyLinearVelocity = Vector3.zero
	h.Name, h.MaxHealth, h.Health, h.DisplayName, h.WalkSpeed, h.Parent = "Humanoid", health, health, name, 16, m
	h.MoveDirection, h.CameraOffset, h.FloorMaterial = Vector3.zero, Vector3.zero, Enum.Material.Grass
	m.PrimaryPart = r
	return m, h, r
end
local me, pg = Instance.new("Player"), Instance.new("PlayerGui")
pg.Name, pg.Parent = "PlayerGui", me
rawset(Players, "LocalPlayer", me)
local hero, heroHum, heroRoot = person("Hero", Vector3.new(0, 3, 0), 120)
hero.Parent = workspace
me.Character = hero
me:SetAttribute("HeroClass", "rogue")
me:SetAttribute("HeroLevel", 1)
local ally = Instance.new("Player")
ally:SetAttribute("HeroClass", "mage")
local allyBody, allyHum = person("Ally", Vector3.new(7, 3, -6), 120)
allyBody.Parent = workspace
ally.Character = allyBody
rawset(Players, "__players", { me, ally })
local battleUi, lobbyBox = Instance.new("ScreenGui"), Instance.new("Frame")
battleUi.Name, battleUi.Parent = "BattleUI", pg
lobbyBox.Name, lobbyBox.Visible, lobbyBox.Parent = "LobbyBox", false, battleUi

local boss, bossHum, bossRoot = person("Древний голем", Vector3.new(0, 4, -4), 400)
boss:SetAttribute("Creep", true)
boss:SetAttribute("BigBar", true)
boss:SetAttribute("Top", 5.4)
boss.Parent = creeps
-- боец с полоской сервера
local soldierPart, bar, back, fill = Instance.new("Part"), Instance.new("BillboardGui"), Instance.new("Frame"), Instance.new("Frame")
soldierPart.CFrame, soldierPart.Parent = CFrame.new(-7, 3, -6), workspace
bar.Name, bar.Enabled, bar.Parent = "HealthBar", true, soldierPart
back.Name, back.Parent = "Back", bar
fill.Name, fill.Size, fill.Parent = "Fill", UDim2.fromScale(1, 1), back
game:GetService("CollectionService"):AddTag(bar, "HealthBar")

local failed = 0
local function check(ok, text)
	if not ok then
		failed += 1
		print("-- НЕ ТАК: " .. text)
	end
end

require("UiFit")
task.spawn(function() require("SkillsUI") end)
me:SetAttribute("MatchSide", 1)
task.spawn(function() require("HeroCombatClient") end)
task.spawn(function() require("HealShow") end)
task.spawn(function() require("ArmyBars") end)
task.spawn(function() require("CreepBars") end)
local J, Numbers = require("DamageJuice"), require("DamageNumbers")

------------------------------------------------------------------
-- Рамки на экране
------------------------------------------------------------------
local function rect(obj)
	if obj.ClassName == "ScreenGui" then
		return 0, 0, W, H, 1
	elseif obj.ClassName == "BillboardGui" then
		local a = obj.Adornee or obj.Parent
		local at = (a.WorldPosition or a.Position) + (obj.StudsOffsetWorldSpace or Vector3.zero)
		local p = camera:WorldToViewportPoint(at)
		local w, h = obj.Size.X.Offset, obj.Size.Y.Offset
		local so = obj.SizeOffset or Vector2.zero
		return p.X - w / 2 + so.X * w, p.Y - h / 2 - so.Y * h, w, h, 1
	end
	local px, py, w0, h0, ps = rect(obj.Parent)
	local own = obj:FindFirstChildOfClass("UIScale")
	local s, S, P, A = own and own.Scale or 1, obj.Size, obj.Position or UDim2.new(), obj.AnchorPoint or Vector2.zero
	local w, h = (S.X.Scale * w0 + S.X.Offset * ps) * s, (S.Y.Scale * h0 + S.Y.Offset * ps) * s
	return px + P.X.Scale * w0 + P.X.Offset * ps - A.X * w, py + P.Y.Scale * h0 + P.Y.Offset * ps - A.Y * h, w, h, ps * s
end
local function numbers()
	local out = {}
	for _, g in ipairs(pg:GetChildren()) do
		if g.Name == "DamageNumber" and g.Enabled then
			table.insert(out, g:FindFirstChildOfClass("TextLabel"))
		end
	end
	return out
end
local function dump(flash)
	print(string.format("-- FRAME %s", flash and "hit" or ""))
	for _, g in ipairs(pg:GetChildren()) do
		local on = g.Enabled ~= false and (g.Name == "SkillsUI" or g.Name == "CreepBar" or g.Name == "DamageNumber")
		for i, d in ipairs(on and g:GetDescendants() or {}) do
			local o, vis = d, d:IsA("GuiObject")
			if g.Name == "SkillsUI" and not (d.Name == "Health" or d:FindFirstAncestor("Health")) then
				vis = false
			end
			while vis and o ~= g do
				vis, o = o.Visible ~= false, o.Parent
			end
			if vis then
				local x, y, w, h, ps = rect(d)
				local c, tc = d.BackgroundColor3 or Color3.new(1, 1, 1), d.TextColor3 or Color3.new(1, 1, 1)
				local st = d:FindFirstChildOfClass("UIStroke")
				print("-- G\t" .. table.concat({ (d.ZIndex or 1) * 1000 + i, x, y, w, h, d.Rotation or 0, d.ClassName == "TextLabel" and (d.BackgroundTransparency or 0) or (d.ClassName == "Frame" and (d.BackgroundTransparency or 0) or 1),
					c.R, c.G, c.B, tc.R, tc.G, tc.B, (d.TextScaled and h * 0.78 or d.TextSize or 12) * ps, d:FindFirstChildOfClass("UICorner") and 1 or 0,
					st and st.Thickness or 0, d.TextTransparency or 0, tostring(d.Font) == "Enum.Font.LuckiestGuy" and 1 or 0, d.Text or "" }, "\t"))
			end
		end
	end
end
local hitAt = -1
local function pass(seconds, dt, each)
	dt = dt or 1 / 30
	local stop = clock + seconds
	while clock < stop - 1e-6 do
		clock += dt
		for i = #sleepers, 1, -1 do
			local s = sleepers[i]
			if s[1] <= clock then
				table.remove(sleepers, i)
				resume(s[2], table.unpack(s, 3))
			end
		end
		Run.RenderStepped:__fire(dt)
		if FILM then
			dump(clock - hitAt < 0.12)
		end
		if each then
			each()
		end
	end
end

local function strike(amount, label, o)
	o = o or {}
	hitAt = clock
	bossHum.Health = math.max(1, bossHum.Health - amount)
	remotes.Hit.OnClientEvent:__fire({ attacker = o.by or me, target = boss, position = bossRoot.Position, amount = amount, label = label or "light", crit = o.crit })
end
local function hurt(amount)
	heroHum.Health = math.max(1, heroHum.Health - amount)
	remotes.Hit.OnClientEvent:__fire({ target = hero, position = heroRoot.Position, amount = amount, label = "light" })
end

pass(0.4)
if FILM then
	for _, a in ipairs({ 12, 12, 18 }) do
		strike(a)
		pass(0.42)
	end
	strike(27, "crit")
	pass(0.9)
	strike(48, "skill")
	pass(0.7)
	hurt(34)
	pass(0.9)
	for i = 1, 6 do
		strike(i % 3 == 0 and 18 or 12)
		pass(0.17)
	end
	pass(0.5)
	strike(76, "skill", { crit = true })
	hurt(46)
	pass(1.1)
	heroHum.Health = math.min(120, heroHum.Health + 60)
	pass(1.6)
	return
end

------------------------------------------------------------------
-- Проверки
------------------------------------------------------------------
local function only(text)
	local list = numbers()
	check(#list == 1, text .. ": цифр " .. #list)
	return list[1] or Instance.new("TextLabel")
end
local health = pg.SkillsUI.Health
-- обычный удар, крит, способность, камень, удар по себе
strike(12)
pass(0.2)
local plain = only("удар")
local usual = plain.TextSize
check(plain.Text == "12" and plain.TextColor3 == Numbers.COLORS.normal, "обычная цифра " .. tostring(plain.Text))
pass(1.5)
check(#numbers() == 0, "цифра не растаяла")
strike(12, "crit")
pass(0.2)
local c = only("крит")
check(c.TextColor3 == Numbers.COLORS.crit and c.TextSize > usual * 1.25 and c.Text == "12!", "крит не крупнее и не оранжевый")
pass(1.5)
strike(36, "skill")
pass(0.2)
c = only("способность")
check(c.TextColor3 ~= Numbers.COLORS.normal and c.TextColor3 ~= Numbers.COLORS.crit and c.TextSize > usual * 1.4, "способность без своего цвета или мелкая")
pass(1.5)
strike(36, "skill", { crit = true })
pass(0.1)
check(only("крит способности").TextColor3 == Numbers.COLORS.crit, "крит «Удачи» у способности не виден")
pass(1.5)
strike(4)
pass(0.2)
check(only("слабый удар").TextSize < usual, "слабый удар не мельче")
pass(1.5)
-- быстрые удары: цифры не лежат друг на друге и на полоске существа
do
	local worst, onBar = 0, 0
	for i = 1, 6 do
		strike(12)
		pass(0.16, 1 / 30, function()
			local list = numbers()
			for a = 1, #list do
				local ax, ay, aw, ah = rect(list[a])
				local x, y, w, h = rect(pg.CreepBar)
				local function lap(x1, y1, w1, h1)
					local ox, oy = math.min(ax + aw, x1 + w1) - math.max(ax, x1), math.min(ay + ah, y1 + h1) - math.max(ay, y1)
					return ox > 0 and oy > 0 and ox * oy / (aw * ah) or 0
				end
				-- первые 0,3 с цифра ещё летит из общей точки
				if list[a].Settled then
					onBar = math.max(onBar, lap(x, y, w, h))
					for b = a + 1, #list do
						if list[b].Settled then
							worst = math.max(worst, lap(rect(list[b])))
						end
					end
				end
			end
			for _, l in ipairs(list) do
				local same = l.LastText == l.Position
				l.LastText = l.Position
				l.Settled = same or (l.TextTransparency or 0) > 0
			end
		end)
	end
	check(worst < 0.12, string.format("цифры легли друг на друга на %.0f%%", worst * 100))
	check(onBar < 0.12, string.format("цифра закрыла полоску на %.0f%%", onBar * 100))
	pass(1.5)
end
-- белая вспышка цели: не чаще трёх в секунду, сколько бы ни били
do
	local Punch, n = require("HitPunch"), 0
	for _ = 1, 40 do
		n += Punch.white(allyBody, false) and 1 or 0
		pass(0.05, 0.05)
	end
	check(n >= 4 and n <= 6, "вспышек за 2 с: " .. n)
	pass(1)
end
-- слова остаются словами
remotes.Hit.OnClientEvent:__fire({ target = hero, position = heroRoot.Position, amount = 0, label = "dodge" })
check(#numbers() == 0, "уклон стал цифрой")
-- своя полоска: плавно, с числами, без лишней работы
hurt(60)
local jumped = false
pass(0.05, 1 / 60, function()
	jumped = jumped or string.find(health:FindFirstChildOfClass("TextLabel").Text, "60 / 120") ~= nil
end)
check(not jumped, "числа здоровья прыгнули")
pass(0.1)
check(only("удар по себе").TextColor3 == Numbers.COLORS.hurt, "удар по себе не красный")
pass(1.5)
check(string.find(health:FindFirstChildOfClass("TextLabel").Text, "60 / 120", 1, true) ~= nil, "числа здоровья: " .. health:FindFirstChildOfClass("TextLabel").Text)
check(not health.Chunk.Visible and health.Punch.Scale == 1, "полоска не вернулась на место")
local home = health.Position
-- лечение: цифра одна, искры есть и гаснут; новый уровень лечением не считается
heroHum.Health += 40
local sparks = 0
pass(0.4, 1 / 30, function()
	local n = 0
	for _, d in ipairs(health:GetChildren()) do
		n += d.Name == "Spark" and d.Visible and 1 or 0
	end
	sparks = math.max(sparks, n)
end)
check(only("лечение").Text == "+40" and sparks > 1, "лечение без цифры или искр: " .. sparks)
pass(2)
check(health.Position == home, "полоска съехала")
heroHum.Health += 15
heroHum.MaxHealth += 15
pass(0.5)
check(#numbers() == 0, "новый уровень показан как лечение")
-- предел вырос: полоска и числа сразу верные
do
	local text = health:FindFirstChildOfClass("TextLabel")
	local was = heroHum.MaxHealth
	heroHum.MaxHealth = was * 2
	check(string.find(text.Text, string.format("%d / %d", heroHum.Health, was * 2), 1, true) ~= nil, "новый предел здоровья: " .. text.Text)
	heroHum.MaxHealth = was
	pass(0.6)
end
-- вылечился и тут же перенесён: старая цифра на новом месте не появляется
heroHum.Health -= 40
pass(1.5)
heroHum.Health += 40
heroRoot.CFrame = CFrame.new(500, 3, 0)
pass(0.5)
check(#numbers() == 0, "лечение показано после переноса")
heroRoot.CFrame = CFrame.new(0, 3, 0)
for _ = 1, 5 do
	heroHum.Health -= 3
	pass(0.3)
	heroHum.Health += 1
	pass(1)
end
check(#numbers() == 0, "капли лечения сыплют цифрами")
-- полоска существа
local cb = pg.CreepBar
check(cb.Enabled, "у раненого существа нет полоски")
-- чужой герой: полоска только у раненого, стандартная выключена
check(#pg:GetChildren() > 0 and tostring(allyHum.HealthDisplayType) == "Enum.HumanoidHealthDisplayType.AlwaysOff", "две полоски над героем")
local function barsShown()
	local n = 0
	for _, g in ipairs(pg:GetChildren()) do
		n += g.Name == "CreepBar" and g.Enabled and 1 or 0
	end
	return n
end
check(barsShown() == 1, "полоска у целого героя")
allyHum.Health = 50
pass(0.4)
check(barsShown() == 2, "нет полоски у раненого героя")
-- боец: сервер меняет ширину рывком, видна живая полоска; BattleFX по-прежнему читает серверную
fill.Size = UDim2.fromScale(0.5, 1)
check(back:FindFirstChildOfClass("Frame") == fill and fill.BackgroundTransparency == 1, "живая полоска подменила серверную")
check(back.ShownFill.Size.X.Scale > 0.95 and back.ShownTrail.Visible == false, "полоска бойца прыгнула")
pass(0.2)
check(back.ShownFill.Size.X.Scale < 0.6 and back.ShownTrail.Size.X.Scale > 0.95, "у бойца нет белого куска")
pass(1.5)
check(back.ShownFill.Size.X.Scale == 0.5, "полоска бойца не дошла")

-- толпа: десять героев бьют без остановки, цифр не больше предела, своя всегда видна, новых деталей не прибавляется
local LiteMode = require("LiteMode")
for _, lite in ipairs({ false, true }) do
	LiteMode.set(lite)
	local set = LiteMode.get("DamageNumbers")
	local most, foreign, made, spent, steps, mine = 0, 0, nil, 0, 0, 0
	for i = 1, 240 do
		for k = 1, 5 do
			remotes.Hit.OnClientEvent:__fire({ attacker = ally, target = allyBody, position = Vector3.new(k * 2 - 6, 3, -6), amount = 10 + k, label = "light" })
		end
		if i % 5 == 0 then
			strike(1)
		end
		local t0 = realClock()
		pass(1 / 30)
		spent += realClock() - t0
		steps += 1
		local all, others = numbers(), 0
		for _, l in ipairs(all) do
			others += l.Text ~= "1" and 1 or 0
		end
		mine = math.max(mine, #all - others)
		most, foreign = math.max(most, #all), math.max(foreign, others)
		if i == 120 then
			made = #pg:GetChildren()
		end
	end
	check(most <= set.Max and foreign <= set.Others and mine >= 4, string.format("толпа: цифр %d, чужих %d, своих %d", most, foreign, mine))
	check(made == #pg:GetChildren(), "в толпе копятся новые окна")
	print(string.format("-- толпа, %s графика: цифр до %d (чужих до %d), кадр всех цифр и полосок %.3f мс", lite and "лёгкая" or "полная", most, foreign, spent / steps * 1000))
	pass(2)
end
-- существа бьют чужого героя: предел чужих цифр тот же, надписей мимо запаса нет
do
	local function words()
		local n = 0
		for _, a in ipairs(workspace.Terrain:GetChildren()) do
			n += a:FindFirstChildOfClass("BillboardGui") and 1 or 0
		end
		return n
	end
	local before = words()
	for _ = 1, 30 do
		remotes.Hit.OnClientEvent:__fire({ target = allyBody, position = Vector3.new(3, 3, -6), amount = 9, label = "light" })
	end
	check(#numbers() == LiteMode.get("DamageNumbers").Others, "удары существ по чужому герою: цифр " .. #numbers())
	check(words() == before, "надписи мимо запаса: " .. words() - before)
	pass(2)
end
-- графику облегчили посреди боя: лишние цифры уходят сразу
LiteMode.set(false)
for _ = 1, 16 do
	strike(1)
end
check(#numbers() == LiteMode.get("DamageNumbers").Max, "полный запас: " .. #numbers())
LiteMode.set(true)
check(#numbers() == LiteMode.get("DamageNumbers").Max, "после смены графики цифр " .. #numbers())
pass(2)
check(#numbers() == 0, "цифры остались после боя")
print("-- сочный урон на экране: ошибок " .. failed)
assert(failed == 0, "сочный урон")
