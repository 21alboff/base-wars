-- Полный бой ходячего города шагами по 0,1 с. Собирает и запускает tests/cityfight.py
local City, R = require("City"), require("CityRules")
local SPEC = { damage = 28, cooldown = 1.4, speed = 8, stunnedMult = 1.5, punchMult = 1.2, waveMult = 0.7, beamMult = 0.9, rocketMult = 0.75, landMult = 1.2,
	windups = { punch = 1.35, stomp = 1.4, beam = 1.65 } }
local LEASH, STEP, RUN = 45, 0.1, 14 -- RUN: герой бежит чуть медленнее, чем может

local function check(ok, text)
	if not ok then
		error("ОШИБКА: " .. text, 0)
	end
end

-- Формы зон
check(R.inCircle(5, 0, R.FIST_R) and not R.inCircle(7, 0, R.FIST_R), "круг кулака")
check(R.beamAngle(0) == 70 and R.beamAngle(R.BEAM_TIME) == -70, "дуга луча")
check(R.inBeam(12, -5, 0, 0.1) and not R.inBeam(-12, -5, 0, 0.1) and R.inBeam(-12, -5, 2.3, 2.5) and not R.inBeam(0, 12, 0, 2.5), "форма луча")
for g = 0, R.GAPS - 1 do
	local a = math.rad(20 + g * 360 / R.GAPS)
	check(not R.onWave(math.sin(a) * R.wave(0.5), -math.cos(a) * R.wave(0.5), 0, 20, 0.45, 0.55), "разрыв закрыт")
	a += math.rad(180 / R.GAPS)
	local x, z = math.sin(a) * R.wave(0.5), -math.cos(a) * R.wave(0.5)
	check(R.onWave(x, z, 0, 20, 0.45, 0.55) and not R.onWave(x, z, 2, 20, 0.45, 0.55), "кольцо не бьёт или бьёт в прыжке")
end
for _, dist in ipairs({ 4, 12, 20, 29 }) do
	local last
	for n = 1, 40 do
		local move = R.pick(dist, n, last)
		check(move and move ~= last, "приём подряд на " .. dist)
		last = move
	end
end
check(R.pick(40, 1) == nil, "бьёт издалека")

-- Залпы: у каждого есть свободное место, до него можно дойти, круг стоит под героем
local limit = LEASH - 6
for n = 1, 4 do
	for _ = 1, 300 do
		local heroes = {}
		for i = 1, n do
			local a, d = math.random() * 6.28, math.random() * (limit - 1)
			heroes[i] = { math.cos(a) * d, math.sin(a) * d }
		end
		local spots, safe = R.volley(heroes, n % 2 == 0, limit, math.random)
		check(#spots >= 6 and #spots <= R.ROCKETS_MAX, "кругов в залпе " .. #spots)
		for i, p in ipairs(safe) do
			check(p[1] ^ 2 + p[2] ^ 2 <= limit ^ 2 + 0.1, "свободное место за краем")
			check(((p[1] - heroes[i][1]) ^ 2 + (p[2] - heroes[i][2]) ^ 2) ^ 0.5 <= R.ROCKET_WARN * RUN, "до свободного места не успеть")
			for _, s in ipairs(spots) do
				check(not R.inCircle(p[1] - s[1], p[2] - s[2], R.ROCKET_R), "ракета в свободном месте")
			end
		end
	end
end

-- Герои стоят вместе: круги под ними не ложатся друг на друга. Полоса луча одной ширины вблизи и вдали
for _ = 1, 300 do
	local spots = R.volley({ { 0, 0 }, { 0.5, 0 }, { 0, 0.5 }, { 1, 1 } }, true, limit, math.random)
	for i, a in ipairs(spots) do
		for k = i + 1, #spots do
			check((a[1] - spots[k][1]) ^ 2 + (a[2] - spots[k][2]) ^ 2 >= (R.ROCKET_R * 0.79) ^ 2, "круги ракет друг на друге")
		end
	end
end
for _, d in ipairs({ 8, 20, 35 }) do
	local mid = R.BEAM_TIME / 2 -- смотрит прямо вперёд
	check(R.inBeam(1.3, -d, mid, mid) and not R.inBeam(1.7, -d, mid, mid), "луч шире своей полосы на " .. d)
end

-- Куда отлетает: остаётся над песком и дальше от героя, чем стоял
do
	local sum, short, n = 0, 0, 0
	for _ = 1, 3000 do
		local a, d, b = math.random() * 6.28, math.random() * 34, math.random() * 6.28
		local bx, bz = math.cos(a) * d, math.sin(a) * d
		local hx, hz = bx + math.cos(b) * 9, bz + math.sin(b) * 9
		if hx * hx + hz * hz < 40 * 40 then
			local x, z = R.away(bx, bz, hx, hz)
			local gap = math.sqrt((x - hx) ^ 2 + (z - hz) ^ 2)
			check(x * x + z * z <= R.AWAY_EDGE ^ 2 + 0.1 and math.sqrt((x - bx) ^ 2 + (z - bz) ^ 2) <= R.AWAY + 0.1, "улетел за край")
			sum, short, n = sum + gap, short + (gap < 24 and 1 or 0), n + 1
		end
	end
	print(string.format("в полёте до героя в среднем %.0f стадов, ближе 24 — %.0f%%", sum / n, short / n * 100))
	check(sum / n > 28, "висит слишком близко к герою")
end

-- how(hero, m, t, log) двигает героя; hp(t) — доля здоровья
local function fight(seconds, how, hp)
	local folder = Instance.new("Folder")
	local root = Instance.new("Part")
	root.CFrame = CFrame.new(0, 9, 10)
	root.Parent = folder
	local hum = { Health = 1000, MaxHealth = 1000, WalkSpeed = SPEC.speed }
	local goal = root.Position
	function hum:MoveTo(p)
		goal = p
	end
	local m = { spec = SPEC, root = root, hum = hum, folder = folder, model = folder, floorY = 0, center = Vector3.zero, leash = LEASH, stunUntil = 0, attacks = 0, nextAttack = __NOW + 1 }
	local hero = { player = { GetNetworkPing = function() return 0.03 end }, root = { Position = Vector3.new(0, 3, -8) } }
	local log = { hits = {}, moves = {}, hot = 0, far = 0, flights = 0, volleys = 0, air = 0, m = m, folder = folder, drones = {} }
	local tools = {}
	function tools.caught(h, inside)
		return inside(h.root.Position)
	end
	function tools.show(_, name, value)
		log[name] = value
		log.flights += name == "TakeOffAt" and 1 or 0
		log.volleys += name == "VolleyAt" and 1 or 0
	end
	function tools.stun(mm, now, s)
		mm.stunUntil = now + s
		log.hot += s
	end
	function tools.windup(mm, now, move, s)
		mm.windupUntil = now + s
		table.insert(log.moves, move)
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
		table.insert(log.hits, { move = mm.fly and (mm.fly.down and "land" or "rocket") or mm.move, damage = damage })
		return true
	end
	local api = { broadcast = function() end, own = function(model, _, hit)
		table.insert(log.drones, { model = model, hit = hit })
	end }
	local t = 0
	while t < seconds do
		t += STEP
		__NOW += STEP
		hum.Health = 1000 * (hp and hp(t) or 1)
		how(hero, m, t, log)
		if not m.windupUntil and __NOW >= m.stunUntil then
			local d = Vector3.new(goal.X - root.Position.X, 0, goal.Z - root.Position.Z)
			if d.Magnitude > 0.1 then
				root.CFrame += d.Unit * math.min(d.Magnitude, hum.WalkSpeed * STEP)
			end
		end
		log.air += m.immune and STEP or 0
		if m.fly and m.fly.shot > 0 and not m.fly.back then -- в полёте город впереди, а не над головой
			log.gap = math.max(log.gap or 0, m.fly.shot > 1 and Vector3.new(root.Position.X - m.fly.away.X, 0, root.Position.Z - m.fly.away.Z).Magnitude or 0)
		elseif m.fly and m.fly.down then
			log.home = math.max(log.home or 0, Vector3.new(root.Position.X - m.fly.home.X, 0, root.Position.Z - m.fly.home.Z).Magnitude)
		end
		log.far = math.max(log.far, Vector3.new(root.Position.X, 0, root.Position.Z).Magnitude)
		City.think(m, __NOW, hero.gone and {} or { hero }, not hero.gone and hero or nil, api, tools)
	end
	return log
end

local function count(list, move)
	local n = 0
	for _, x in ipairs(list) do
		n += (x == move or type(x) == "table" and x.move == move) and 1 or 0
	end
	return n
end
local function falling(t) -- здоровье тает за 100 секунд
	return math.max(0.05, 1 - t / 100)
end

-- 1. Стоит вплотную: достают все приёмы, ракеты и посадка
local log = fight(110, function() end, falling)
for _, move in ipairs({ "punch", "stomp", "beam", "rocket" }) do
	check(count(log.hits, move) > 0, "стоящего не достал " .. move)
end
check(log.flights == 2, "взлетал раз: " .. log.flights)
check(log.gap < 1 and log.home < 1.6, "не долетел до края или сел не там: " .. log.gap .. ", " .. log.home)
check(log.volleys == 2 * R.VOLLEYS, "залпов " .. log.volleys)
check(log.RoarAt and not log.m.immune and log.Immune == nil, "остался неуязвимым или не разозлился")
print(string.format("стоит на месте: приёмов %d, попаданий %d, в воздухе %.0f с, перегрет %.0f с", #log.moves, #log.hits, log.air, log.hot))

-- 2. Уходит так, как велит подсказка, пешком: урона нет
local function clever(hero, m, _, l)
	local p = hero.root.Position
	local ground = Vector3.new(p.X, 0, p.Z)
	local want = nil
	if m.beam then -- за спину
		want = m.strikeAt * Vector3.new(0, 0, 8)
	elseif m.windupUntil and m.move == "beam" then
		want = m.strikeAt * Vector3.new(0, 0, 8)
	elseif m.windupUntil and m.slamAt then
		local d = (ground - m.slamAt) * Vector3.new(1, 0, 1)
		want = m.slamAt + (d.Magnitude > 0.1 and d.Unit or Vector3.zAxis) * 9
	elseif m.volley then -- ближнее место без кругов
		local best = math.huge
		for i = 0, 60 do
			local a, r = i * 2.4, i * 0.27
			local at = ground + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
			local free = at.Magnitude < LEASH - 3
			for _, s in ipairs(m.volley.spots) do
				free = free and not R.inCircle(at.X - s.X, at.Z - s.Z, R.ROCKET_R + 0.5)
			end
			if free and r < best then
				want, best = at, r
			end
		end
		check(want, "в залпе некуда уйти")
	elseif m.fly and m.telegraph then
		local d = (ground - m.root.Position) * Vector3.new(1, 0, 1)
		want = m.root.Position + (d.Magnitude > 0.1 and d.Unit or Vector3.zAxis) * 13
	end
	if want then
		local d = (want - ground) * Vector3.new(1, 0, 1)
		ground += d.Magnitude > 0.05 and d.Unit * math.min(d.Magnitude, RUN * STEP) or Vector3.zero
	end
	local up = 0
	if m.ring then -- прыгает, когда кольцо рядом
		local d = (ground - m.ring.at) * Vector3.new(1, 0, 1)
		up = math.abs(d.Magnitude - R.wave(__NOW - m.ring.from)) < 4 and 4 or 0
	end
	hero.root.Position = Vector3.new(ground.X, 3 + up, ground.Z)
	check(l.far <= LEASH, "вышел за край")
end
for try = 1, 6 do
	local good = fight(110, clever, falling)
	check(#good.hits == 0, string.format("умелый герой получил урон: %d, %s", #good.hits, good.hits[1] and good.hits[1].move or ""))
	check(good.flights == 2 and #good.moves >= 8, "мало приёмов: " .. #good.moves)
	if try == 1 then
		print(string.format("уходит от ударов: приёмов %d, взлётов %d", #good.moves, good.flights))
	end
end

-- 3. Сбил обоих наводчиков: последнего залпа нет
local shot = fight(60, function(_, m, _, l)
	if m.fly and m.fly.shot == 2 then
		for _, d in ipairs(l.drones) do
			d.hit()
		end
	end
end, function(t)
	return t > 3 and 0.6 or 1
end)
check(shot.flights == 1 and shot.volleys == R.VOLLEYS - 1, "залпов без наводчиков " .. shot.volleys)
check(shot.drones[1].hit() == nil and shot.drones[1].model.Parent == nil, "сбитый наводчик ещё жив")

-- 4. Здоровье сразу упало за оба порога: ярость, один взлёт, не два подряд
local burst = fight(60, function() end, function(t)
	return t > 3 and 0.2 or 1
end)
check(burst.flights == 1 and burst.RoarAt, "после обвала здоровья взлётов " .. burst.flights)

-- 5. Герой пропал или город пал: меток и наводчиков не остаётся
local gone = fight(60, function(hero, m, t)
	hero.gone = hero.gone or t > 12 and m.windupUntil ~= nil
end)
check(gone.m.telegraph == nil, "после ухода героя осталась метка")
local dead = fight(12, function() end, function()
	return 0.6
end)
check(dead.m.fly, "не взлетел")
City.clear(dead.m)
dead.m.telegraph = dead.m.telegraph and dead.m.telegraph:Destroy()
for _, c in ipairs(dead.folder:GetChildren()) do
	check(c.Name ~= "BossMarks" and c.Name ~= "CityDrone", "после гибели осталось " .. c.Name)
end

-- Проходы видны в замахе топота, лежат в разрывах и начинаются за красным кругом
local seen = 0
fight(40, function(_, m)
	if m.lanes and m.windupUntil and m.move == "stomp" then
		seen += 1
		for _, p in ipairs(m.lanes:GetChildren()) do
			for _, x in ipairs({ -0.5, 0.5 }) do
				for _, y in ipairs({ -0.5, 0.5 }) do
					for _, z in ipairs({ -0.5, 0.5 }) do
						local d = p.CFrame * Vector3.new(x * p.Size.X, y * p.Size.Y, z * p.Size.Z) - m.slamAt
						local r = math.sqrt(d.X * d.X + d.Z * d.Z)
						check(r > R.FOOT_R + 0.3 and r <= R.WAVE_R + 0.3, "проход внутри круга топота: " .. r)
						check(p.Name ~= "LaneArrow" or R.inGap(d.X, d.Z, m.gapTurn), "стрелка мимо разрыва")
					end
				end
			end
		end
	end
end)
check(seen > 5, "проходов в замахе не видно")

-- Время вышло в полёте: залпы кончаются, он садится, и его снова можно бить
local late, aloft = nil, nil
fight(40, function(_, m, t)
	if m.fly and m.fly.shot == 2 and not m.raging then
		m.raging, late = true, t
	end
	if late and not aloft and not m.immune then
		aloft = t - late
	end
end, function(t)
	return t > 3 and 0.6 or 1
end)
check(aloft and aloft < 4, "время вышло, а город висит " .. tostring(aloft))

-- Город застрял на обратном пути: удар посадки приходит туда, где был круг
local stuck = fight(28, function(hero, m)
	if m.fly and m.fly.back and not m.fly.landed then
		if not m.fly.down then
			m.root.CFrame = CFrame.new(m.fly.away)
		end
		hero.root.Position = Vector3.new(m.fly.home.X, 3, m.fly.home.Z)
	end
end, function(t)
	return t > 3 and 0.6 or 1
end)
check(count(stuck.hits, "land") == 1, "посадка не задела героя в круге")

-- 6. Кольцо и прыжок по картинке. lag — на сколько сервер отстаёт от экрана игрока, before — за сколько до кольца на экране прыгнул
local function jump(lag, before, dist)
	local l = fight(60, function(hero, m)
		local up = 0
		local w = m.ring
		if w then
			local a = math.rad(w.turn + 180 / R.GAPS) -- посередине между разрывами
			hero.at = w.at + Vector3.new(math.sin(a), 0, -math.cos(a)) * dist
			local s = __NOW - (w.from + (dist - R.FOOT_R) / R.WAVE_SPEED + lag - before) -- столько герой в прыжке, как видит сервер
			up = math.max(0, 50 * s - 98.1 * s * s)
		else
			hero.at = m.root.Position + Vector3.new(0, 0, -20)
		end
		hero.root.Position = hero.at * Vector3.new(1, 0, 1) + Vector3.new(0, 3 + up, 0)
	end)
	local struck = 0
	for _, x in ipairs(l.hits) do
		struck += x.move == "stomp" and x.damage < SPEC.damage and 1 or 0
	end
	return struck, count(l.moves, "stomp")
end
for _, dist in ipairs({ 10, 14, 20, 27 }) do
	for _, lag in ipairs({ 0.05, 0.2, 0.35 }) do
		for before = 0.1, 0.41, 0.05 do
			local struck, blows = jump(lag, before, dist)
			check(blows >= 2 and struck == 0, string.format("прыжок за %.2f с до кольца не спас: отставание %.2f, до удара %d", before, lag, dist))
		end
		local late, blows = jump(lag, -0.5, dist)
		check(late >= blows - 1, string.format("прыжок после кольца спас: отставание %.2f, до удара %d", lag, dist))
	end
end
print("бой ходячего города: всё верно")
