-- Полный бой робота шагами по 0,1 с. Собирает и запускает tests/robotfight.py
local Robot, R = require("Robot"), require("RobotRules")
local SPEC = { damage = 26, cooldown = 1.5, speed = 9, slamMult = 1.2, waveMult = 0.7, jetMult = 0.85, splashMult = 0.7, poolMult = 0.2,
	windups = { saw = 1.5, steam = 1.65, hammer = 1.3, ladle = 1.13 } }
local LEASH, STEP = 45, 0.1
local MOVES = { "saw", "steam", "hammer", "ladle" }

local function check(ok, text)
	if not ok then
		error("ОШИБКА: " .. text, 0)
	end
end

-- Формы зон
check(R.inSaw(0, -10) and R.inSaw(9, -4) and not R.inSaw(0, 6) and not R.inSaw(-10, 0) and not R.inSaw(0, -15), "форма пилы")
check(R.inJet(12, -14, 0, 0.1) and not R.inJet(-8, -14, 0, 0.1) and R.inJet(-8, -14, 0.8, 1.1) and not R.inJet(0, 12, 0, 1.1), "форма струи")
check(R.onWave(R.wave(0.5), 0, 0.45, 0.55) and not R.onWave(R.wave(0.5), 2, 0.45, 0.55) and not R.onWave(R.wave(0.5) + 5, 0, 0.45, 0.55), "форма волны")
check(math.abs(R.waveIn(R.wave(0.5), 0.2) - 0.3) < 1e-6 and R.waveIn(R.wave(0.5), -0.2) > 0.6 and not R.waveIn(R.wave(0.5), 0.6) and not R.waveIn(4, 0) and not R.waveIn(40, 0), "когда придёт волна")

-- От пилы и пара можно уйти шагом: реакция 0,65 с, задержка 0,12, запас 0,1
for move, inside in pairs({ saw = R.inSaw, steam = function(x, z)
	return R.inJet(x, z, 0, R.JET_TIME)
end }) do
	local reach, stuck, all = 16 * (SPEC.windups[move] - 0.87), 0, 0
	for x = -24, 24 do
		for z = -24, 24 do
			if inside(x, z) and x * x + z * z > 25 then
				all += 1
				local out = false
				for a = 0, 355, 5 do
					out = out or not inside(x + math.cos(math.rad(a)) * reach, z + math.sin(math.rad(a)) * reach)
				end
				stuck += out and 0 or 1
			end
		end
	end
	print(string.format("%s: мест без выхода %d из %d", move, stuck, all))
	check(stuck <= all * 0.02, "шагом не уйти: " .. move)
end
for _, dist in ipairs({ 4, 12, 18, 30, 60 }) do
	local last
	for n = 1, 40 do
		local move = R.pick(dist, n, last)
		check(move and move ~= last, "приём подряд на " .. dist)
		last = move
	end
	for turn = 0, 1 do
		local list = R.pools(dist, true, turn)
		for i, p in ipairs(list) do
			for j = i + 1, #list do
				check(((p[1] - list[j][1]) ^ 2 + (p[2] - list[j][2]) ^ 2) ^ 0.5 > R.POOL_R * 2 - 0.5, "лужи слились, пройти негде")
			end
		end
	end
end

-- how(hero, m, t) двигает героя; возвращает журнал боя
local function fight(seconds, how, health)
	local folder = Instance.new("Folder")
	local root = Instance.new("Part")
	root.CFrame = CFrame.new(0, 5.6, 10)
	root.Parent = folder
	local hum = { Health = 1000 * (health or 1), MaxHealth = 1000, WalkSpeed = SPEC.speed }
	local goal = root.Position
	function hum:MoveTo(p)
		goal = p
	end
	local m = { spec = SPEC, root = root, hum = hum, folder = folder, model = folder, floorY = 0, center = Vector3.zero, leash = LEASH, stunUntil = 0, attacks = 0, nextAttack = __NOW + 1 }
	local hero = { player = { GetNetworkPing = function() return 0.03 end }, root = { Position = Vector3.new(0, 3, -8) } }
	local log = { hits = {}, moves = {}, burns = 0, hot = 0, far = 0 }
	local tools = {}
	function tools.caught(h, inside)
		return inside(h.root.Position)
	end
	function tools.show(_, name, value)
		log[name] = value
	end
	function tools.stun(mm, now, s)
		mm.stunUntil = now + s
		log.hot += s
	end
	function tools.windup(mm, now, move, s)
		mm.windupUntil = now + s
		table.insert(log.moves, { move = move, at = now })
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
		check(damage > 0 and damage < 60, "странный урон " .. damage)
		table.insert(log.hits, { move = mm.move, damage = damage })
		return true
	end
	local api = { broadcast = function() end, damageHero = function()
		log.burns += 1
	end }
	local t = 0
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
		Robot.think(m, __NOW, hero.gone and {} or { hero }, not hero.gone and hero or nil, api, tools)
	end
	log.m, log.folder = m, folder
	return log
end

local function count(list, move)
	local n = 0
	for _, x in ipairs(list) do
		n += x.move == move and 1 or 0
	end
	return n
end

-- 1. Стоит вплотную, потом далеко: достают все приёмы
local log = fight(60, function() end)
local far = fight(60, function(hero, m)
	hero.root.Position = m.root.Position * Vector3.new(1, 0, 1) + Vector3.new(0, 3, -26)
end)
for _, move in ipairs(MOVES) do
	check(count(log.moves, move) + count(far.moves, move) >= 3, "мало приёмов " .. move)
	check(count(log.hits, move) + count(far.hits, move) > 0, "стоящего не достал " .. move)
end
check(log.hot > 6 and log.LandAt and log.OverheatAt, "не перегревается")
print(string.format("стоит на месте: приёмов %d, попаданий %d, перегрет %.0f с", #log.moves, #log.hits, log.hot))

-- 2. Уходит так, как велит подсказка: урона нет
local function clever(hero, m)
	local pos = m.root.Position
	local p = hero.root.Position
	local ground = Vector3.new(p.X, 3, p.Z)
	if m.windupUntil and (m.move == "saw" or m.move == "steam") then
		ground = (m.strikeAt * CFrame.new(0, 0, 6)).Position * Vector3.new(1, 0, 1) + Vector3.new(0, 3, 0)
	elseif m.windupUntil and m.move == "hammer" then
		ground = (m.strikeAt * CFrame.new(8, 0, -8)).Position * Vector3.new(1, 0, 1) + Vector3.new(0, 3, 0)
	elseif m.windupUntil then
		ground = (m.strikeAt * CFrame.new(0, 0, 8)).Position * Vector3.new(1, 0, 1) + Vector3.new(0, 3, 0)
	end
	local up = 0
	for _, w in ipairs(m.waves or {}) do -- прыгает, когда волна рядом
		local d = (ground - w.at) * Vector3.new(1, 0, 1)
		if math.abs(d.Magnitude - R.wave(__NOW - w.from)) < 4 then
			up = 4
		end
	end
	hero.root.Position = ground + Vector3.new(0, up, 0)
	check(pos.X == pos.X, "робот пропал")
end
for _, health in ipairs({ 1, 0.2 }) do
	local good = fight(90, clever, health)
	check(#good.hits == 0 and good.burns == 0, string.format("умелый герой получил урон: %d, %s, ожогов %d", #good.hits, good.hits[1] and good.hits[1].move or "", good.burns))
	check(good.MissAt and good.far <= LEASH, "не удивился или вышел за край")
	check((good.RoarAt ~= nil) == (health < 0.3), "ярость не вовремя")
	print(string.format("уходит от ударов, здоровье %d%%: приёмов %d, перегрет %.0f с", health * 100, #good.moves, good.hot))
end

-- 3. Лужа жжёт того, кто в ней стоит, и остывает
local burn = fight(40, function(hero, m)
	hero.root.Position = m.windupUntil and hero.root.Position or m.lava and hero.root.Position or m.root.Position * Vector3.new(1, 0, 1) + Vector3.new(0, 3, -26)
end)
check(burn.burns >= 6, "лужи не жгут: " .. burn.burns)

-- 4. Герой пропал или робот пал: меток и луж не остаётся
local gone = fight(60, function(hero, m, t)
	hero.gone = hero.gone or t > 20 and m.windupUntil ~= nil
end)
check(gone.m.telegraph == nil and #(gone.m.lava or {}) == 0, "после ухода героя осталась опасность")
local dead = fight(30, function() end, 0.2)
Robot.clear(dead.m)
dead.m.telegraph = dead.m.telegraph and dead.m.telegraph:Destroy()
for _, c in ipairs(dead.folder:GetChildren()) do
	check(c.Name ~= "BossMarks", "после гибели остались лужи")
end

-- 5. Волна и прыжок по картинке. lag — на сколько сервер отстаёт от экрана игрока, before — за сколько до кольца на экране прыгнул
local function jump(lag, before, dist)
	local log = fight(60, function(hero, m)
		local up = 0
		local w = m.waves and m.waves[1]
		if w then
			hero.at = hero.at or w.at + Vector3.new(0, 0, -dist)
			local s = __NOW - (w.from + (dist - R.HIT_R) / R.WAVE_SPEED + lag - before) -- столько герой в прыжке, как видит сервер
			up = math.max(0, 50 * s - 98.1 * s * s)
		else
			hero.at = nil
		end
		hero.root.Position = (hero.at or m.root.Position + Vector3.new(0, 0, -26)) * Vector3.new(1, 0, 1) + Vector3.new(0, 3 + up, 0)
	end)
	local struck = 0
	for _, x in ipairs(log.hits) do
		struck += x.move == "hammer" and x.damage < SPEC.damage and 1 or 0
	end
	return struck, count(log.moves, "hammer")
end
for _, dist in ipairs({ 10, 14, 19, 24 }) do
	for _, lag in ipairs({ 0.05, 0.2, 0.35 }) do
		for before = 0.1, 0.41, 0.05 do
			local struck, blows = jump(lag, before, dist)
			check(blows >= 2 and struck == 0, string.format("прыжок за %.2f с до кольца не спас: отставание %.2f, до удара %d", before, lag, dist))
		end
		local late, blows = jump(lag, -0.5, dist)
		check(late >= blows - 1, string.format("прыжок после кольца спас: отставание %.2f, до удара %d", lag, dist))
	end
end
print("бой робота: всё верно")
