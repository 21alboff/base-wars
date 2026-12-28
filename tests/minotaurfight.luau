-- Полный бой минотавра шагами по 0,1 с. Собирает и запускает tests/minotaurfight.py
local Minotaur, R = require("Minotaur"), require("MinotaurRules")
local SPEC = { damage = 30, cooldown = 1.6, speed = 12, dashSpeed = 46, chargeMult = 1.25, slamMult = 1.1, windups = { charge = 1.5, sweep = 1.5, slam = 1.33 } }
local LEASH, STEP = 45, 0.1

local function check(ok, text)
	if not ok then
		error("ОШИБКА: " .. text, 0)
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
	local hero = { player = {}, root = { Position = startAt or Vector3.new(0, 3, -12) } }
	local log = { hits = {}, moves = {}, far = 0, stuck = 0, gaps = {} }
	local push
	local tools = {}
	function tools.caught(h, inside)
		return inside(h.root.Position)
	end
	function tools.show(_, name, value)
		log[name] = value
	end
	function tools.stun(mm, now, s)
		mm.stunUntil = now + s
		log.stuck += 1
		log.wall = (root.Position + mm.dashDir * R.NOSE).Magnitude
	end
	function tools.windup(mm, now, move, s)
		mm.windupUntil = now + s
		table.insert(log.moves, { move = move, at = now, len = s })
	end
	function tools.stopWindup(mm)
		mm.windupUntil = nil
	end
	function tools.push(_, v, s)
		push = { v = v, till = __NOW + s }
	end
	function tools.telegraph(mm, size, cf)
		local p = Instance.new("Part")
		p.Size, p.CFrame, p.Parent = size, cf, folder
		mm.telegraph = p
		return p
	end
	function tools.clear(mm)
		if mm.telegraph then
			mm.telegraph:Destroy()
			mm.telegraph = nil
		end
	end
	function tools.hit(mm, h, damage)
		check(damage > 0 and damage < 60, "странный урон " .. damage)
		table.insert(log.hits, { move = mm.dashUntil and "charge" or mm.move, at = __NOW, damage = damage })
	end
	local t = 0
	while t < seconds do
		t += STEP
		__NOW += STEP
		how(hero, m, t)
		if push and __NOW <= push.till + 1e-6 then
			root.CFrame += push.v * STEP
		elseif not m.windupUntil and __NOW >= m.stunUntil then
			local d = Vector3.new(goal.X - root.Position.X, 0, goal.Z - root.Position.Z)
			if d.Magnitude > 0.1 then
				root.CFrame += d.Unit * math.min(d.Magnitude, hum.WalkSpeed * STEP)
			end
		end
		log.far = math.max(log.far, Vector3.new(root.Position.X, 0, root.Position.Z).Magnitude)
		Minotaur.think(m, __NOW, hero.gone and {} or { hero }, not hero.gone and hero or nil, { broadcast = function() end }, tools)
	end
	log.m = m
	return log
end

local function count(list, move)
	local n = 0
	for _, x in ipairs(list) do
		n += x.move == move and 1 or 0
	end
	return n
end

-- 1. Герой стоит на месте: получает всеми тремя приёмами
local log = fight(60, function() end)
for _, move in ipairs({ "charge", "sweep", "slam" }) do
	check(count(log.moves, move) >= 2, "за минуту мало приёмов " .. move)
end
check(count(log.hits, "sweep") > 0, "взмах не достал стоящего")
check(log.far <= LEASH + 0.5, "вышел за край арены: " .. log.far)
check(math.abs(log.wall - LEASH - 3) < 6, "остановился не у стены: " .. log.wall)
print(string.format("стоит на месте: приёмов %d, попаданий %d, застрял %d раз", #log.moves, #log.hits, log.stuck))

-- 2. Герой уходит от каждого приёма так, как велит подсказка: урона нет совсем
local function clever(hero, m)
	if m.windupUntil then
		local at = m.strikeAt
		if m.move == "charge" then
			local s = at:PointToObjectSpace(hero.root.Position).X >= 0 and 1 or -1
			hero.root.Position = (at * CFrame.new(s * 7, 3, -8)).Position
		elseif m.move == "sweep" then
			hero.root.Position = (at * CFrame.new(0, 3, 6)).Position
		else
			hero.root.Position = (m.slamAt * CFrame.new(4.7, 3, 1)).Position
		end
	end
end
log = fight(90, clever)
check(#log.hits == 0, "умелый герой получил урон: " .. (log.hits[1] and log.hits[1].move or ""))
check(log.stuck >= 3, "мало окон для ударов")
for _, move in ipairs({ "sweep", "slam" }) do
	check(count(log.moves, move) >= 2, "от уворачивающегося нет приёма " .. move)
end
for i = 2, #log.moves do
	check(log.moves[i].move ~= "charge" or log.moves[i - 1].move ~= "charge", "два тарана подряд")
end
print(string.format("уходит от ударов: приёмов %d, застрял %d раз", #log.moves, log.stuck))

-- 3. Ярость: на FURY_AT ревёт один раз, дальше бьёт сериями: внутри серии паузы короче
local function near(hero, m) -- держится рядом и заходит за спину
	if not m.dashUntil then
		hero.root.Position = m.root.Position + Vector3.new(0, -5, 8)
	end
end
local calm = fight(60, near)
local fury = fight(60, function(hero, m, t)
	near(hero, m)
	if t > 1 then
		m.hum.Health = 300
	end
end)
check(fury.RoarAt and fury.m.fury and not calm.RoarAt, "ярости нет или она пришла рано")
local function gap(list) -- самая короткая пауза от удара до следующего замаха
	local best = 99
	for i = 2, #list do
		best = list[i - 1].move == "charge" and best or math.min(best, list[i].at - list[i - 1].at - list[i - 1].len)
	end
	return best
end
check(#fury.moves > #calm.moves * 1.15, "в ярости бьёт не чаще: " .. #fury.moves .. " и " .. #calm.moves)
check(gap(fury.moves) < gap(calm.moves) - 0.4, "в серии нет коротких пауз")
print(string.format("за минуту приёмов: спокойный %d, пауза %.1f с; в ярости %d, пауза %.1f с", #calm.moves, gap(calm.moves), #fury.moves, gap(fury.moves)))

-- 4. Герой пропал посреди замаха: метка убрана, ошибок нет
log = fight(20, function(hero, m)
	hero.gone = hero.gone or m.windupUntil ~= nil
end)
check(#log.hits == 0 and log.m.telegraph == nil, "после ухода героя осталась метка")
print("бой минотавра: всё верно")
