-- Бой огра-щёголя: настоящий сервер (Creeps, OgreFight) и настоящий клиент (CreepLife, OgrePose), герой — кукла.
-- Собирает и запускает tests/ogre.py.
local Config = require("Config")
local Rules = require("OgreRules")
local Fight = require("OgreFight")
Config.Creeps.packs = { wolves = { { "Troll", 0, 0 } } }
Config.Creeps.camps = { { kind = "wolves", level = 5, x = 150, z = -65 } }
Config.Creeps.levels[5].hazards = nil
local delayed = {}
task.delay = function(t, f)
	table.insert(delayed, { __NOW + t, f })
end
getmetatable(workspace).Emit = function() end

local hero = Instance.new("Player")
hero.Name, hero.UserId = "Герой", 7
local character = Instance.new("Model")
local root = Instance.new("Part")
root.Name, root.Size, root.Anchored = "HumanoidRootPart", Vector3.new(2, 2, 1), false
root.Parent = character
local hum = Instance.new("Humanoid")
hum.Health, hum.MaxHealth = 1e9, 1e9
hum.Parent = character
character.Parent = workspace
hero.Character = character
hero.Parent = game:GetService("Players")
rawset(game:GetService("Players"), "__players", { hero })
game:GetService("Players").GetPlayerByUserId = function()
	return hero
end

local log, labels = {}, {}
local Creeps = require("Creeps")
Creeps.init({
	damageHero = function(_, amount, _, from, opts)
		table.insert(log, { t = __NOW, amount = amount, knock = opts.knock, from = from })
		return "hit"
	end,
	broadcastHit = function(_, _, _, _, label)
		labels[label or "?"] = (labels[label or "?"] or 0) + 1
	end,
})
Creeps.spawnTrainingCamps()
local model
for _, m in ipairs(workspace:FindFirstChild("Creeps"):GetChildren()) do
	model = model or m:GetAttribute("Creep") and m or nil
end
local c = Creeps.get(model)
local ogre = assert(c.ogre, "у огра нет своего боя")
local body = c.root
workspace.CurrentCamera = { CFrame = body.CFrame, FieldOfView = 70, ViewportSize = Vector2.new(1280, 720) }
require("CreepLife")
local RunService = game:GetService("RunService")

local goal = nil
c.hum.MoveTo = function(_, p)
	goal = p
end
local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end
local DT = 0.05
-- where(t) — куда ведёт себя герой: точка относительно огра или nil (стоит, где стоял)
local function play(seconds, where)
	local from = __NOW
	while __NOW - from < seconds - 1e-6 do
		__NOW += DT
		for i = #delayed, 1, -1 do
			if __NOW >= delayed[i][1] then
				table.remove(delayed, i)[2]()
			end
		end
		local at = not root.Anchored and where and where(__NOW - from)
		if at then
			root.CFrame = CFrame.new(at)
		end
		if goal then
			local d = flat(goal - body.Position)
			if d.Magnitude > 0.3 then
				local run = math.min(d.Magnitude, c.hum.WalkSpeed * DT)
				body.CFrame = CFrame.lookAt(body.Position, body.Position + d) + d.Unit * run
			end
		end
		RunService.Heartbeat:__fire(DT)
		workspace.CurrentCamera.CFrame = CFrame.new(body.Position)
		RunService.PreSimulation:__fire(DT)
	end
end
local home = body.Position
local function near(gap)
	return function()
		local d = flat(root.Position - body.Position)
		d = d.Magnitude > 0.1 and d.Unit or Vector3.zAxis
		return body.Position + d * gap - Vector3.new(0, 2, 0)
	end
end
root.CFrame = CFrame.new(home + Vector3.new(0, -2, 5))

-- что огр сыграл и когда
local acts = {}
model:GetAttributeChangedSignal("ActAt"):Connect(function()
	table.insert(acts, { t = __NOW, act = model:GetAttribute("Act") })
end)
local function count(name)
	local n = 0
	for _, a in ipairs(acts) do
		n += a.act == name and 1 or 0
	end
	return n
end
local function clear()
	table.clear(log)
	table.clear(acts)
end
local function total()
	local sum, most = 0, 0
	for _, h in ipairs(log) do
		sum += h.amount
		most = math.max(most, h.amount)
	end
	return sum, most
end

-- 1. Герой стоит вплотную и не нажимает: идут все приёмы, кроме броска, сильные не подряд
play(120, near(5))
for _, name in ipairs({ "Hit", "Smash", "Spin", "Grab", "Bite" }) do
	assert(count(name) > 0, "вплотную огр ни разу не сделал " .. name)
end
assert(count("Throw") == 0, "вплотную огр бросил трость")
local last = nil
for _, a in ipairs(acts) do
	if a.act == "Smash" or a.act == "Grab" then
		assert(not last or a.t - last > 5, "сильные приёмы подряд")
		last = a.t
	end
end
assert(count("Smash") <= count("Hit") / 2 and count("Grab") <= count("Hit") / 2, "сильные приёмы не реже автоатак")
local mult = Config.Creeps.levels[5].dmgMult
local stand, most = total()
stand /= 120
print(string.format("стоит вплотную 120 с: ударов %d, замахов сверху %d, кругом %d, захватов %d; урон %.1f/с, самый сильный удар %d",
	count("Hit"), count("Smash"), count("Spin"), count("Grab"), stand, most))
-- прежний тролль: 16, 16, 25,6 урона раз в 2,4 с
local before = Config.Creeps.Troll.damage * mult * (1 + 1 + 1.6) / 3 / 2.4
print(string.format("прежний тролль: %.1f/с", before))
assert(stand < before * 1.1 and stand > before * 0.55, "урон огра далёк от прежнего")

-- 2. Захват: частые нажатия освобождают раньше, без нажатий огр откусит положенное и отпустит
local G = Rules.Moves.grab
local function untilHeld()
	for _ = 1, 100 do
		play(0.5, near(5))
		if hero:GetAttribute("Held") then
			return
		end
	end
	error("огр так и не схватил")
end
untilHeld()
assert(root.Anchored, "схваченный герой не закреплён")
clear()
play(G.catch + G.bite * G.bites + 0.6)
assert(not hero:GetAttribute("Held") and not root.Anchored, "огр не отпустил")
local ate = total()
print(string.format("укусы без сопротивления: %d раз, урон %d", #log, ate))
assert(#log == G.bites, "укусов не столько: " .. #log)
untilHeld()
clear()
local start = __NOW
while hero:GetAttribute("Held") do
	play(0.2)
	Fight.tap(hero)
	assert(__NOW - start < 3, "вырваться не вышло")
end
print(string.format("вырвался за %.1f с (5 нажатий в секунду), укусов %d", __NOW - start, #log))
assert(#log <= 1 and labels.freed == 1 and not root.Anchored, "вырвался неправильно")
-- два нажатия в секунду спасают хотя бы от последнего укуса
untilHeld()
clear()
while hero:GetAttribute("Held") do
	play(0.5)
	Fight.tap(hero)
end
assert(#log < G.bites, "редкие нажатия ничего не дают: укусов " .. #log)
-- героя переносят — огр разжимает руки сразу; унесло без спроса — на следующем шаге
untilHeld()
Fight.letGo(hero)
assert(not hero:GetAttribute("Held") and not root.Anchored, "перенос: герой остался в лапах")
play(2, near(5))
untilHeld()
root.CFrame = CFrame.new(home + Vector3.new(0, 0, 300))
ogre:chew(__NOW) -- прямо шаг сервера: на общей с клиентом заглушке CreepLife вернул бы героя в лапы
assert(not hero:GetAttribute("Held") and not root.Anchored, "героя унесло, а он закреплён")
root.CFrame = CFrame.new(body.Position + Vector3.new(0, -2, 5))
play(4, near(5))
-- обычный удар: зашёл за спину во время замаха — мимо
clear()
play(60, function()
	local windup = model:GetAttribute("Act") == "HitWindup"
	return windup and body.Position - body.CFrame.LookVector * 5 - Vector3.new(0, 2, 0) or near(5)()
end)
assert(count("Hit") > 3, "огр не бил")
for _, h in ipairs(log) do
	for _, a in ipairs(acts) do
		assert(a.act ~= "Hit" or math.abs(a.t - h.t) > 0.01, "обычный удар достал за спиной")
	end
end
-- оглушили огра — герой свободен
untilHeld()
Creeps.stun(model, 1)
assert(not hero:GetAttribute("Held") and not root.Anchored, "оглушённый огр держит")
play(1.5, near(5))
-- союзник бьёт — герой свободен
untilHeld()
Creeps.damage(model, 1, Instance.new("Player"), Vector3.xAxis, "weak")
__NOW += 0.4
Creeps.damage(model, 1, Instance.new("Player"), Vector3.xAxis, "weak")
assert(not hero:GetAttribute("Held"), "союзник не освободил")

-- 3. Издалека: бросок в круг. Стоишь — попал, шагнул в сторону — мимо. Без трости только кулак, потом она возвращается
play(12, near(16))
clear()
local far = home + Vector3.new(0, -2, 20)
local cane = model:GetAttribute("CaneAt")
for _ = 1, 80 do
	play(0.25, near(16))
	if model:GetAttribute("CaneAt") ~= cane then
		break
	end
end
assert(model:GetAttribute("CaneAt") ~= cane, "издалека огр не бросил трость")
assert(not ogre.brain.cane, "трость улетела, а он ею бьёт")
play(1, near(16))
assert(#log > 0 and log[#log].amount == math.floor(Config.Creeps.Troll.damage * mult * Rules.Moves.throw.mult + 0.5), "стоящего трость не задела")
clear()
play(3, near(5))
assert(count("PunchWindup") > 0 and count("HitWindup") + count("SmashWindup") + count("Spin") == 0, "без трости бьёт тростью")
play(6, near(5))
assert(ogre.brain.cane and count("Catch") == 1, "трость не вернулась")
-- пока трость летит, оглушение не стирает её круг, а упала — круга нет
for _ = 1, 400 do
	play(0.05, near(16))
	if ogre:throwing() then
		break
	end
end
assert(ogre:throwing() and ogre.cane.mark, "трость летит без круга")
local circle = ogre.cane.mark
Creeps.stun(model, 0.1)
assert(circle.Parent, "оглушение стёрло круг летящей трости")
play(1.5, near(16))
assert(not ogre:throwing() and not circle.Parent, "трость упала, а круг остался")
play(8, near(5))
-- шагает в сторону, как только появился круг
clear()
local side, hits = 0, 0
for _ = 1, 40 do
	local marked = model:GetAttribute("Act") == "ThrowWindup"
	side = marked and side + 1 or 0
	local at = near(16)()
	play(0.25, function(t)
		return at + Vector3.new(marked and t * 10 or 0, 0, 0)
	end)
end
for _, h in ipairs(log) do
	hits += h.knock == "medium" and 1 or 0
end
assert(count("Throw") > 0 and hits == 0, "от трости не увернуться: " .. hits)

-- 4. Герой не отходит от огра, но увёртывается: из красного круга замаха выходит, из захвата вырывается
clear()
play(60, function()
	local act = model:GetAttribute("Act")
	return near((act == "SmashWindup" or act == "GrabWindup") and 13 or 5)()
end)
local dodge = total() / 60
print(string.format("уходит от замаха и захвата: %.1f/с", dodge))
assert(dodge < stand * 0.75, "увёртываться невыгодно")

-- 5. Ни один приём не убивает героя 1 уровня с полного здоровья даже в самом злом логове на последних ходах
local S = Config.Creeps.scale
local worst = Config.Creeps.Troll.damage * Config.Creeps.levels[6].dmgMult * (1 + S.dmg * (S.maxTurn - S.fromTurn))
for name, m in pairs(Rules.Moves) do
	local hit = worst * m.mult * (m.bites or 1) + (m.bites and worst * 0.2 or 0)
	assert(hit < Config.Hero.hp, string.format("%s убивает с полного здоровья: %.0f", name, hit))
end

-- 6. Погиб — держать некого
untilHeld()
c.hum.Health = 0
c.hum.Died:__fire()
assert(not hero:GetAttribute("Held") and not root.Anchored, "мёртвый огр держит героя")
play(1.2)

-- 7. То же на Арене: свои числа, тот же бой. Герой стоит вплотную, потом далеко
local Monsters = require("Monsters")
local pack = {}
local floor = body.Position.Y - 5
local place = Vector3.new(body.Position.X, floor, body.Position.Z)
local m = Monsters.spawn("Troll", place, floor, workspace, pack, 0, 1500)
pack[1] = m
assert(m.ogre and m.model:GetAttribute("Look") == "ogre", "на Арене вышел не огр")
m.hum.MoveTo = function(_, p)
	goal = p
end
local seen, hurt = {}, 0
m.model:GetAttributeChangedSignal("ActAt"):Connect(function()
	seen[m.model:GetAttribute("Act")] = (seen[m.model:GetAttribute("Act")] or 0) + 1
end)
local arena = { damageHero = function(_, amount)
	hurt += amount
	return "hit"
end, broadcast = function() end }
body, goal = m.root, nil
root.Anchored = false
for i = 1, 900 do
	local gap = i <= 700 and 5 or 18
	play(0.1, near(gap))
	Monsters.think(m, __NOW, { { player = hero, root = root } }, arena)
end
for _, name in ipairs({ "Hit", "Smash", "Spin", "Bite", "Throw" }) do
	assert(seen[name], "на Арене огр ни разу не сделал " .. name)
end
print(string.format("Арена: урон %.1f/с, прежний тролль %.1f/с", hurt / 90, (16 + 16 + 30) / 7.2))
-- Замер — стоящий в 5 стадах успевает отойти с телефона: 0,25 с на раздумье и 0,1 с сети (отчёт dot 396)
for _, name in ipairs({ "hit", "punch", "grab" }) do
	local s = Rules.Sharp[name]
	assert(5 + (s.lock - 0.35) * 16 > s.reach + 1, "Арена: от удара не уйти с телефона: " .. name)
end
assert((Rules.Sharp.smash.lock - 0.35) * 16 > Rules.Sharp.smash.radius + 1, "Арена: из круга замаха сверху не выйти с телефона")
-- Кто бегает вокруг, не глядя на замах, тот попадается; кто уходит, когда круг замер и вспыхнул, цел (просьба ilias 27.12)
local function rush(seconds, way)
	hurt = 0
	table.clear(seen)
	local v = Vector3.zero
	for _ = 1, seconds * 20 do
		if hero:GetAttribute("Held") then
			Fight.tap(hero)
		end
		local was = root.Position
		play(0.05, function()
			return way(was)
		end)
		v = root.Anchored and Vector3.zero or (root.Position - was) / 0.05
		root.AssemblyLinearVelocity = v
		if _ % 2 == 0 then
			Monsters.think(m, __NOW, { { player = hero, root = root } }, arena)
		end
	end
	return hurt / seconds
end
local function around(was, gap, speed)
	local d = flat(was - body.Position)
	d = d.Magnitude > 0.1 and d.Unit or Vector3.zAxis
	return body.Position + (CFrame.Angles(0, speed / gap * 0.05, 0) * d) * gap - Vector3.new(0, 2, 0)
end
local circling = rush(60, function(was)
	return around(was, 6, 14)
end)
local smart = rush(60, function(was)
	local act = m.ogre.act
	local d = flat(was - body.Position)
	if act and act.locked and act.at - __NOW < m.ogre.moves[act.move].lock - 0.2 or m.ogre:throwing() then -- 0,2 с на раздумье
		local from = act and act.to or m.ogre.cane and m.ogre.cane.to or body.Position
		local out = flat(was - from)
		return was + (out.Magnitude > 0.1 and out.Unit or Vector3.xAxis) * 16 * 0.05
	end
	return d.Magnitude > 7 and was - d.Unit * 16 * 0.05 or was
end)
print(string.format("Арена: кружит %.1f урона/с, уходит вовремя %.1f/с", circling, smart))
assert(circling > 2.5 and smart < circling * 0.6, "Арена: от Стива слишком легко или невозможно увернуться")
Monsters.destroy(m)
assert(not hero:GetAttribute("Held") and not root.Anchored, "бой кончился, а герой в лапах")
print("огр: всё сошлось")
