-- Полный бой паладина тьмы шагами по 0,1 с. Собирает и запускает tests/paladin.py
local Paladin, R = require("Paladin"), require("PaladinRules")
local SPEC = { damage = 30, cooldown = 1.1, speed = 10, slamMult = 1.2, throwMult = 0.9, eclipseMult = 1.25, rayMult = 0.6, burstMult = 1.1 }
local LEASH, STEP = 45, 0.1

local function check(ok, text)
	if not ok then
		error("ОШИБКА: " .. text, 0)
	end
end

-- 1. Правила: у каждого приёма есть клип не короче самого приёма, зоны бьют там, где нарисованы
for move, name in pairs(R.CLIP) do
	check(LEN[name], "нет клипа " .. name)
	check(not R.LEN[move] or R.LEN[move] <= LEN[name] + 0.01, "приём длиннее клипа: " .. move)
end
check(R.inSwing(0, -10) and R.inSwing(9, -9) and not R.inSwing(0, 6) and not R.inSwing(0, -17), "веер взмаха")
check(R.SLAM - R.SLAM_LOCK >= 0.8 * R.FURY - 0.05 and R.THROW - R.THROW_LOCK >= 0.8 * R.FURY - 0.05, "метка замирает поздно")
check(R.SWINGS[1] / R.FURY >= 1.1 and R.RAYS_FROM >= 1.2, "неподвижной метке мало времени")
for reach = 14, R.REACH, 8 do
	local last = R.hammer(R.THROW, reach)
	check(math.abs(last - R.HAND) < 1e-6 and math.abs(R.hammer(R.CATCH, reach) - R.HAND) < 1e-6, "молот вылетает не из руки")
	for t = R.THROW, R.FAR_FROM, 0.02 do
		local at = R.hammer(t, reach)
		check(at >= last - 1e-6 and at <= reach + 1e-6, "молот летит рывками")
		last = at
	end
end
check(R.onThrow(0, -30, 1.4, 2.3, 46) and R.onThrow(0, -30, 2.5, 3.4, 46) and not R.onThrow(5, -30, 1.4, 2.3, 46) and not R.onThrow(0, -30, 1.4, 2.3, 20), "полоса броска")
local rng = Random.new(5)
for i = 1, 400 do -- круг света всегда есть рядом с каждым героем и целиком на песке
	local heroes = {}
	for j = 1, i % 4 + 1 do
		local a, d = rng:NextNumber() * 6.28, 44 * math.sqrt(rng:NextNumber())
		heroes[j] = { math.cos(a) * d, math.sin(a) * d }
	end
	local list = R.holy(heroes, LEASH, function()
		return rng:NextNumber()
	end)
	check(#list >= 1, "нет кругов света")
	for _, h in ipairs(heroes) do
		local best = 99
		for _, p in ipairs(list) do
			best = math.min(best, math.sqrt((p[1] - h[1]) ^ 2 + (p[2] - h[2]) ^ 2))
			check(p[1] ^ 2 + p[2] ^ 2 <= (LEASH - R.HOLY_R) ^ 2 + 1e-6, "круг света за краем песка")
		end
		check(best <= 32, "до круга света не добежать: " .. best)
	end
end
for _, way in ipairs({ 1, -1 }) do -- между лучами можно ходить: в любой миг на расстоянии меча есть место шире героя
	for t = R.RAYS_FROM, R.RAYS_TO, 0.5 do
		local free = 0
		for a = 0, 359 do
			free += R.inRays(7 * math.sin(math.rad(a)), -7 * math.cos(math.rad(a)), t, way) and 0 or 1
		end
		check(free > 200, "между лучами тесно: " .. free)
	end
end

-- how(hero, m, t) двигает героя; возвращает журнал боя
local function fight(seconds, how, startAt)
	local folder = Instance.new("Folder")
	local root = Instance.new("Part")
	root.CFrame = CFrame.new(0, 8, 10)
	root.AssemblyLinearVelocity = Vector3.zero
	root.Parent = folder
	local hum = { Health = 1000, MaxHealth = 1000, WalkSpeed = SPEC.speed }
	local goal = root.Position
	function hum:MoveTo(p)
		goal = p
	end
	local m = { spec = SPEC, root = root, hum = hum, folder = folder, model = folder, floorY = 0, center = Vector3.zero, leash = LEASH, stunUntil = 0, attacks = 0, nextAttack = 101 }
	local hero = { player = {}, root = { Position = startAt or Vector3.new(0, 3, -4), AssemblyLinearVelocity = Vector3.zero } }
	local log = { hits = {}, moves = {}, far = 0, stuns = 0 }
	local tools = {}
	function tools.caught(h, inside)
		return inside(h.root.Position)
	end
	function tools.ahead(_, h)
		return h.root.Position
	end
	function tools.show(_, name, value)
		folder:SetAttribute(name, value)
	end
	function tools.stun(mm, now, s)
		mm.stunUntil = now + s
		log.stuns += 1
	end
	function tools.clear(mm)
		if mm.telegraph then
			mm.telegraph:Destroy()
			mm.telegraph = nil
		end
	end
	function tools.hit(mm, _, damage)
		check(damage > 0 and damage < 60, "странный урон " .. damage)
		table.insert(log.hits, { move = mm.act.move, at = __NOW, damage = damage })
		return true
	end
	local t, was = 0, nil
	while t < seconds do
		t += STEP
		__NOW += STEP
		how(hero, m, t)
		if not m.windupUntil and __NOW >= m.stunUntil then
			local d = Vector3.new(goal.X - root.Position.X, 0, goal.Z - root.Position.Z)
			if d.Magnitude > 0.1 then
				root.CFrame += d.Unit * math.min(d.Magnitude, hum.WalkSpeed * STEP)
			end
		end
		log.far = math.max(log.far, Vector3.new(root.Position.X, 0, root.Position.Z).Magnitude)
		Paladin.think(m, __NOW, hero.gone and {} or { hero }, not hero.gone and hero or nil, { broadcast = function() end }, tools)
		if m.act and m.act ~= was then
			table.insert(log.moves, m.act.move)
		end
		was = m.act
	end
	log.m, log.folder = m, folder
	return log
end
local function count(list, move)
	local n = 0
	for _, x in ipairs(list) do
		n += (x == move or type(x) == "table" and x.move == move) and 1 or 0
	end
	return n
end

-- 2. Стоящий на месте получает от каждого приёма
local log = fight(110, function() end)
for _, move in ipairs({ "combo", "throw", "eclipse", "rays" }) do
	check(count(log.moves, move) >= 2, "за бой мало приёмов " .. move)
	check(count(log.hits, move) >= 1, "не достал стоящего: " .. move)
end
for i = 2, #log.moves do
	check(log.moves[i] ~= log.moves[i - 1], "один приём подряд: " .. log.moves[i])
end
print(string.format("стоит на месте: приёмов %d, попаданий %d", #log.moves, #log.hits))

-- 3. Кто слушает подсказки, не получает ничего
local function clever(hero, m)
	local a = m.act
	if not a then
		return
	end
	local t, at = (__NOW - a.at) * a.rate, m.strikeAt
	if a.move == "combo" then
		hero.root.Position = (at * CFrame.new(0, 3, t < R.SLAM_LOCK and 6 or 9)).Position
	elseif a.move == "throw" and t > R.THROW_LOCK then
		hero.root.Position = (at * CFrame.new(6, 3, -10)).Position
	elseif a.move == "eclipse" then
		hero.root.Position = m.holy[1] + Vector3.new(0, 3, 0)
	elseif a.move == "rays" then
		local b = R.rays(t, m.way) + math.pi / R.BEAMS
		hero.root.Position = (at * CFrame.new(math.sin(b) * 8, 3, -math.cos(b) * 8)).Position
	elseif a.move == "burst" then
		hero.root.Position = m.root.Position + Vector3.new(18, -5, 0)
	end
end
log = fight(110, clever)
check(#log.hits == 0, "умелый герой получил урон: " .. (log.hits[1] and log.hits[1].move or ""))

-- 4. Молитва: сбили — оглушён, приёмы прежние; не успели — вспышка и дальше быстрее. Молится один раз
local function wound(speed)
	return function(hero, m, t)
		clever(hero, m)
		if t > 5 and m.hum.Health > 400 then
			m.hum.Health = 400
		elseif m.act and m.act.move == "pray" then
			m.hum.Health -= speed * STEP
		end
	end
end
local broken, failed = fight(60, wound(30)), fight(60, wound(2))
check(broken.stuns == 1 and not broken.m.fury and count(broken.moves, "kneel") == 1 and count(broken.moves, "burst") == 0, "молитва не сбивается")
check(broken.folder:GetAttribute("Act") ~= "pray", "клип молитвы остался")
check(failed.stuns == 0 and failed.m.fury and count(failed.moves, "burst") == 1 and count(failed.moves, "kneel") == 1, "после молитвы нет вспышки")

-- 5. Герой пропал посреди приёма: метка убрана, ошибок нет
log = fight(20, function(hero, m)
	hero.gone = hero.gone or m.act ~= nil
end)
check(#log.hits == 0 and log.m.telegraph == nil and not log.m.windupUntil, "после ухода героя осталась метка")
check(log.far <= LEASH + 0.5, "вышел за край арены")
print("бой паладина: всё верно")
