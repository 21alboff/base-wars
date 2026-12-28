-- Полный бой могильщика и его скелетов шагами по 0,1 с. Собирает и запускает tests/gravedigger.py
local Gravedigger, R, Rules = require("Gravedigger"), require("GravediggerRules"), require("TrialRules")
local SPEC, BONES = Rules.Monsters.Gravedigger, Rules.Monsters.Bones
local LEASH, STEP, MOVES = 45, 0.1, { "slap", "throw", "pit" }
local FLAT = Vector3.new(1, 0, 1)

local function check(ok, text)
	if not ok then
		error("ОШИБКА: " .. text, 0)
	end
end

-- Формы зон и выбор приёма
check(R.inSlap(-0.9, -8) and R.inSlap(1.9, -4) and not R.inSlap(2.5, -8) and not R.inSlap(-4.2, -8) and not R.inSlap(0, 3) and not R.inSlap(0, -13), "форма полосы")
check(R.inThrow(0, -15) and R.inThrow(8, -13) and not R.inThrow(12, -8) and not R.inThrow(0, 5) and not R.inThrow(0, -17.5), "форма веера")
check(R.inPit(2, 2, 0) and not R.inPit(3, 3, 0) and not R.inPit(0, 0, 2), "форма ямы")
for _, dist in ipairs({ 4, 12, 16, 22 }) do
	local last
	for n = 1, 40 do
		local move = R.pick(dist, n, last)
		check(move ~= last or move == nil, "приём подряд на " .. dist)
		last = move
	end
end
check(R.pick(40, 1) == nil, "копает яму через всю арену")

local function body(spec, folder, at, hp)
	local root = Instance.new("Part")
	root.CFrame = CFrame.new(at)
	root.Parent = folder
	local hum = { Health = hp, MaxHealth = hp, WalkSpeed = spec.speed }
	local m = { spec = spec, root = root, hum = hum, folder = folder, floorY = 0, center = Vector3.zero, leash = LEASH, stunUntil = 0, attacks = 0, nextAttack = __NOW + 1, goal = at, log = {} }
	m.model = { Parent = folder }
	function hum:MoveTo(p)
		m.goal = p
	end
	return m
end
local function walk(m)
	if not m.windupUntil then
		local d = (m.goal - m.root.Position) * FLAT
		if d.Magnitude > 0.1 then
			m.root.CFrame += d.Unit * math.min(d.Magnitude, m.hum.WalkSpeed * STEP)
		end
	end
end

-- how(hero, m, t) двигает героя; возвращает журнал боя
local function fight(seconds, how, health)
	local folder = Instance.new("Folder")
	local m = body(SPEC, folder, Vector3.new(0, 5.5, 10), 1000)
	m.hum.Health *= health or 1
	local hero = { player = Instance.new("Folder"), root = { Position = Vector3.new(0, 3, -8) } }
	local log = { hits = {}, moves = {}, falls = 0, far = 0, servants = {}, m = m, folder = folder, hero = hero }
	local tools = {}
	function tools.caught(h, inside)
		return inside(h.root.Position)
	end
	function tools.show(mm, name, value)
		mm.log[name] = value
	end
	function tools.windup(mm, now, move, s)
		mm.windupUntil = now + s
		table.insert(log.moves, { move = move, at = now })
	end
	function tools.ahead(mm, h, s)
		local b, p, v = mm.root.Position, h.root.Position, h.v or Vector3.zero
		local x, z = Rules.ahead(b.X, b.Z, p.X, p.Z, v.X, v.Z, s)
		return Vector3.new(x, p.Y, z)
	end
	function tools.stopWindup(mm)
		mm.windupUntil = nil
	end
	function tools.clear(mm)
		if mm.telegraph then
			mm.telegraph:Destroy()
			mm.telegraph = nil
		end
	end
	function tools.hit(mm, _, damage)
		check(damage > 0 and damage < 40, "странный урон " .. damage)
		table.insert(log.hits, { move = mm == m and mm.move or "bones", damage = damage })
		return true
	end
	local api = { broadcast = function() end, damageHero = function(_, damage)
		check(damage > 0 and damage < 20, "странный урон ямы")
		if hero.safe then
			return hero.safe
		end
		log.falls += 1
		return "hit"
	end, summon = function(_, kind, at, hp)
		check(kind == "Bones" and hp >= 1 and hp <= 60, "скелет не тот")
		local s = body(BONES, folder, at + Vector3.new(0, 3, 0), hp)
		table.insert(log.servants, s)
		return s
	end }
	local t = 0
	while t < seconds do
		t += STEP
		__NOW += STEP
		local was = hero.root.Position
		how(hero, m, t, log)
		hero.v = (hero.root.Position - was) * FLAT / STEP
		walk(m)
		log.far = math.max(log.far, (m.root.Position * FLAT).Magnitude)
		local heroes = hero.gone and {} or { hero }
		Gravedigger.think(m, __NOW, heroes, heroes[1], api, tools)
		for _, s in ipairs(log.servants) do
			walk(s)
			if s.hum.Health > 0 then
				Gravedigger.Bones.think(s, __NOW, heroes, heroes[1], api, tools)
			end
		end
	end
	return log
end
local function count(list, move)
	local n = 0
	for _, x in ipairs(list) do
		n += x.move == move and 1 or 0
	end
	return n
end

-- 1. Стоит столбом: достают все приёмы, земля замедляет, яма держит
local log = fight(60, function() end)
for _, move in ipairs(MOVES) do
	check(count(log.moves, move) >= 3, "мало приёмов " .. move)
end
check(count(log.hits, "slap") > 0 and count(log.hits, "throw") > 0 and log.falls > 0, "стоящего не достал")
check(log.hero.player:GetAttribute("SlowMult") == R.SLOW and log.hero.player:GetAttribute("PitUntil") > 0 and log.m.log.FellAt, "нет замедления или ямы")
print(string.format("стоит на месте: приёмов %d, попаданий %d, провалился %d", #log.moves, #log.hits, log.falls))

-- 2. Уходит, как велит подсказка: шаг вбок от лопаты, из круга и от веера. Урона нет
local function clever(hero, m)
	local p = hero.root.Position
	if m.windupUntil and m.locked and m.windupUntil - __NOW < R.LOCK[m.move] - 0.3 then -- зона замерла, 0,3 с на раздумье, потом шаг
		if m.move == "pit" then
			local d = (p - m.pitAt) * FLAT
			p = d.Magnitude < R.PIT_R + 1 and p + (d.Magnitude > 0.1 and d.Unit or Vector3.xAxis) * 16 * STEP or p
		else
			local side = (m.strikeAt.RightVector * FLAT).Unit
			for _, pit in ipairs(m.pits or {}) do -- в сторону от открытой ямы
				if side:Dot(pit.at - p) > 0 then
					side = -side
				end
			end
			p += side * 16 * STEP
		end
	elseif not m.windupUntil and ((p - m.root.Position) * FLAT).Magnitude > 9 then
		local step = ((m.root.Position - p) * FLAT).Unit * 16 * STEP
		for _, pit in ipairs(m.pits or {}) do
			if ((p + step - pit.at) * FLAT).Magnitude < R.PIT_R + 0.8 then
				step = Vector3.zero -- ждёт у края
			end
		end
		p += step
	end
	hero.root.Position = p
end
local good = fight(90, clever)
-- 2а. Кто просто бегает, не глядя на зоны, тот попадается: раньше хватало кружить (отзыв ilias 27.12)
-- Прямой бег здесь через каждые 3,6 с поворачивает назад: метка, что уже замерла, при повороте мимо
for name, how in pairs({
	["кружит"] = function(hero, m, t)
		local a = t * 16 / 8
		hero.root.Position = m.root.Position * FLAT + Vector3.new(math.cos(a) * 8, 3, math.sin(a) * 8)
	end,
	["бежит прямо"] = function(hero, _, t)
		local x = (t * 14) % 100
		hero.root.Position = Vector3.new(x < 50 and x - 25 or 75 - x, 3, -8)
	end,
}) do
	local run = fight(90, how)
	local got = #run.hits + run.falls
	print(string.format("%s: приёмов %d, достали %d", name, #run.moves, got))
	check(got >= #run.moves * (name == "кружит" and 0.6 or 0.28), name .. ": слишком легко увернуться")
end
local wide = count(good.hits, "throw") -- вплотную от веера сразу не уйти: туда успевает только тот, кто шагнул сразу
check(count(good.hits, "slap") == 0 and good.falls == 0, string.format("умелый герой получил: лопата %d, яма %d", count(good.hits, "slap"), good.falls))
check(wide <= count(good.moves, "throw"), "веер попал дважды")
check(good.far <= LEASH and #good.servants == 0 and not good.m.log.RoarAt, "вышел за край или скелеты раньше времени")
print(string.format("уходит от ударов: приёмов %d, веером задело %d из %d", #good.moves, wide, count(good.moves, "throw")))

-- 3. Половина здоровья: один раз встают два скелета, сперва вылезают, потом бьют; в арене
local half = fight(40, function(hero, _, t)
	hero.root.Position = t < 1 and Vector3.new(0, 3, 40) or hero.root.Position
end, 0.45)
check(#half.servants == R.BONES and half.m.log.RoarAt, "скелетов " .. #half.servants)
check(count(half.hits, "bones") >= 3, "скелеты не бьют")
for _, s in ipairs(half.servants) do
	check((s.root.Position * FLAT).Magnitude <= LEASH + 1, "скелет за стеной")
end

-- 3а. Урон не прошёл: яма не держит. Бой кончился: ни ямы, ни земли в глазах
for _, result in ipairs({ "dodged", "immune" }) do
	local safe = fight(30, function(hero)
		hero.safe = result
	end)
	check(safe.falls == 0 and safe.hero.player:GetAttribute("PitUntil") == nil, "яма держит без урона: " .. result)
end
Gravedigger.release(log.hero.player)
for _, name in ipairs({ "PitUntil", "SlowUntil", "SlowMult" }) do
	check(log.hero.player:GetAttribute(name) == nil, name .. " остался после боя")
end

-- 3б. Уйти шагом (16 стадов/с) после раздумья 0,25 с и задержки сети 0,1 с от мига, когда зона замерла: из скольких мест
-- успевает герой. Круг скелета стоит с начала замаха
local function escapes(windup, inside, points)
	local free, reach = 0, 16 * windup
	for _, p in ipairs(points) do
		for i = 0, 35 do
			local a = math.rad(i * 10)
			if not inside(p[1] + math.cos(a) * reach, p[2] + math.sin(a) * reach) then
				free += 1
				break
			end
		end
	end
	return free / #points
end
local fanAt, biteAt = {}, {}
for i = -3, 3 do
	for r = 4, 16, 2 do
		local a = math.rad(i * 10)
		table.insert(fanAt, { math.sin(a) * r, -math.cos(a) * r })
	end
	for z = -3, 3 do
		if i * i + z * z <= 9 then
			table.insert(biteAt, { i, z })
		end
	end
end
local fan = escapes(R.LOCK.throw - 0.35, R.inThrow, fanAt)
local bite = escapes(BONES.windup - 0.85, function(x, z)
	return math.sqrt(x * x + z * z) <= R.BITE_R + R.TOUCH
end, biteAt)
print(string.format("уйти шагом: веер %.0f%%, скелет %.0f%% мест", fan * 100, bite * 100))
check(fan >= 0.95 and bite >= 0.6, "от удара не уйти шагом")

-- 4. Герой пропал или могильщик пал: ни меток, ни ям, ни скелетов
local gone = fight(60, function(hero, m, t)
	hero.gone = hero.gone or t > 20 and m.windupUntil ~= nil
end)
check(gone.m.telegraph == nil and #(gone.m.pits or {}) == 0, "после ухода героя осталась опасность")
local dead = fight(12, function() end, 0.4)
if dead.m.telegraph then
	dead.m.telegraph:Destroy()
end
Gravedigger.clear(dead.m)
for _, s in ipairs(dead.servants) do
	check(s.hum.Health == 0, "скелет пережил могильщика")
	if s.telegraph then
		s.telegraph:Destroy()
	end
end
for _, c in ipairs(dead.folder:GetChildren()) do
	check(c.Name ~= "BossMarks", "после гибели остались ямы")
end
print("бой могильщика: всё верно")
