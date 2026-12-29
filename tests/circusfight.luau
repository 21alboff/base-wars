-- Бой труппы шагами по 0,1 с. Собирает и запускает tests/circusfight.py
local Circus, R, TR = require("Circus"), require("CircusRules"), require("TrialRules")
local STEP = 0.1
local KINDS = { "Fakir", "Juggler", "Drummer" }

local function check(ok, text)
	if not ok then
		error("ОШИБКА: " .. text, 0)
	end
end

-- Формы зон
check(R.inStream(0, -10) and R.inStream(0, -22) and not R.inStream(0, -26) and not R.inStream(0, 6) and not R.inStream(7, -8), "форма струи")
check(R.inRing(3, 3) and not R.inRing(5, 5), "форма круга")
check(R.hoopHits(0, 0, 0, -3, 0.5, -2, 0) and not R.hoopHits(0, 0, 0, -3, 3, -2, 0) and not R.hoopHits(0, 0, 0, -3, 0.5, -2, 2), "обруч: задел, мимо, перепрыгнули")
do -- обруч находит стоящего и не разворачивается за проскочившим
	local x, z, a, near = 0, 0, 0, math.huge
	for _ = 1, 30 do
		x, z, a = R.roll(x, z, a, 5, -25, STEP)
		near = math.min(near, math.sqrt((x - 5) ^ 2 + (z + 25) ^ 2))
	end
	check(near < R.HOOP_HALF + R.TOUCH + 0.8 and z < -30, "обруч не докатился: " .. near)
end
-- Из зоны, замершей за LOCK, можно выбежать: реакция 0,35 с, сеть 0,3 с
for _, need in ipairs({ { "stream", math.tan(math.rad(R.STREAM_HALF)) * 14 + 0.9 }, { "bomb", R.BOMB_R } }) do
	check((R.LOCK[need[1]] - 0.35 - 0.3 + 0.12) * 16 > need[2] * 0.7, "не выбежать: " .. need[1])
end
for dist = 2, 26, 4 do -- факир чередует приёмы
	local last
	for n = 1, 20 do
		local move = R.pick(dist, n, last)
		check(dist > 20 or move and move ~= last, "приём подряд на " .. dist)
		last = move or last
	end
end

-- how(мир, t) двигает героя и бьёт артистов; возвращает журнал
local function fight(seconds, how)
	local folder = Instance.new("Folder")
	folder.Parent = workspace
	local pack, log = {}, { hits = {}, strikes = {}, moves = {}, beats = 0, finale = nil, stuns = 0, blasts = 0 }
	local hero = { player = { GetNetworkPing = function() return 0.03 end }, root = { Position = Vector3.new(0, 3, -8), AssemblyLinearVelocity = Vector3.zero } }
	local own = {}
	local spots = TR.Levels[3].pack
	for i, kind in ipairs(KINDS) do
		local spec = table.clone(TR.Monsters[kind])
		local model, root = Instance.new("Model"), Instance.new("Part")
		root.CFrame = CFrame.new(spots[i][2], 4, spots[i][3])
		root.Parent, model.Parent = model, folder
		local hum = { Health = 1000, MaxHealth = 1000, WalkSpeed = spec.speed }
		function hum:TakeDamage(n)
			self.Health -= n
		end
		local m = { kind = kind, spec = spec, root = root, hum = hum, folder = folder, model = model, floorY = 0, center = Vector3.zero, leash = 45, stunUntil = 0, attacks = 0, nextAttack = __NOW + 1.2, pack = pack }
		function hum:MoveTo(p)
			m.goal = p
		end
		pack[i] = m
	end
	local tools = {}
	function tools.caught(h, inside)
		return inside(h.root.Position)
	end
	function tools.show(m, name, value)
		m.model:SetAttribute(name, value)
		if name == "StrikeAt" then
			table.insert(log.strikes, { m.kind, m.move, __NOW, m.locked and m.lockAt })
			log.moves[m.move] = (log.moves[m.move] or 0) + 1
		elseif name == "FinaleAt" then
			log.finale = __NOW
		end
	end
	function tools.stun(m, now, s)
		m.stunUntil = now + s
		log.stuns += 1
	end
	function tools.windup(m, now, move, len)
		m.windupUntil = now + len
		m.model:SetAttribute("Move", move)
	end
	function tools.stopWindup(m)
		m.windupUntil = nil
	end
	function tools.clear(m)
		if m.telegraph then
			m.telegraph:Destroy()
			m.telegraph = nil
		end
	end
	function tools.hit(m, h, damage, _, from)
		check(damage > 0, "удар без урона")
		table.insert(log.hits, { m.kind, m.move, __NOW })
	end
	function tools.ahead(_, h, t)
		return h.root.Position + h.root.AssemblyLinearVelocity * t
	end
	local api = { broadcast = function() end }
	function api.credit(who, dealt)
		check(who == "Аня" and dealt > 0, "урон бомбы не тому")
		log.credit = (log.credit or 0) + dealt
	end
	function api.own(model, m, hit)
		table.insert(own, { model = model, hit = hit })
	end
	local start, was = __NOW, hero.root.Position
	while __NOW - start < seconds do
		__NOW += STEP
		how({ hero = hero, pack = pack, bombs = own, log = log }, __NOW - start)
		hero.root.AssemblyLinearVelocity = (hero.root.Position - was) / STEP * Vector3.new(1, 0, 1)
		was = hero.root.Position
		for i, m in ipairs(pack) do
			if m.hum.Health <= 0 and not m.dead then
				m.dead = true
				tools.stopWindup(m)
				tools.clear(m)
				Circus[m.kind].clear(m)
			end
			if not m.dead then
				if m.goal and not m.windupUntil then
					local d = (m.goal - m.root.Position) * Vector3.new(1, 0, 1)
					if d.Magnitude > 0.2 then
						m.root.CFrame += d.Unit * math.min(d.Magnitude, m.hum.WalkSpeed * STEP)
					end
				end
				check((m.root.Position * Vector3.new(1, 0, 1)).Magnitude < 46, m.kind .. " ушёл с арены")
				Circus[m.kind].think(m, __NOW, { hero }, hero, api, tools)
				log.beats += m.drumming and 1 or 0
				for _, b in ipairs(m.bombs or {}) do -- бомба вылетела: метка горит ярко, пора уходить
					for _, p in ipairs(b.marks and b.marks:GetChildren() or {}) do
						check(p.Transparency < 0.2, "метка бомбы не вспыхнула")
					end
				end
			end
		end
	end
	for _, m in ipairs(pack) do
		Circus[m.kind].clear(m)
		tools.clear(m)
	end
	local left = 0
	for _, d in ipairs(folder:GetDescendants()) do
		left += (d.Name == "CircusBomb" or d.Name == "CircusHoop" or d.Name == "BossMark") and 1 or 0
	end
	check(left == 0, "после боя остались вещи: " .. left)
	folder:Destroy()
	return log
end

-- 1. Стоит на месте: достаётся ото всех, и два удара не приходятся на один миг
local log = fight(60, function() end)
local got = {}
for _, h in ipairs(log.hits) do
	got[h[2]] = (got[h[2]] or 0) + 1
end
print(string.format("стоит минуту: струя %d, круг %d, бомба %d, обруч %d попаданий", got.stream or 0, got.ring or 0, got.bomb or 0, got.hoop or 0))
for _, move in ipairs({ "stream", "ring", "bomb", "hoop" }) do
	check((got[move] or 0) >= 2, "по стоящему не попал: " .. move)
end
check(log.beats > 250, "барабан молчит: " .. log.beats)
check(not log.finale, "последний номер начался при живых гоблинах")
for _, s in ipairs(log.strikes) do
	if s[2] == "stream" or s[2] == "ring" then
		check(s[4] and s[3] - s[4] >= 0.75, "зона не замерла до удара: " .. s[2])
	end
end

-- 2. Прыгает через обруч: ни одного ожога от него
local hops = fight(60, function(w, _)
	local high = 3
	for _, h in ipairs(w.pack[3].hoops or {}) do
		local p = w.hero.root.Position
		if ((h.x - p.X) ^ 2 + (h.z - p.Z) ^ 2) ^ 0.5 < 7 then
			high = 7
		end
	end
	w.hero.root.Position = Vector3.new(0, high, -8)
end)
for _, h in ipairs(hops.hits) do
	check(h[2] ~= "hoop", "обруч задел в прыжке")
end
check((hops.moves.hoop or 0) >= 3, "мало обручей: " .. (hops.moves.hoop or 0))

-- 3. Отбивает бомбы: труппа оглушена, герой цел от бомб
local back = 0
local bat = fight(60, function(w, _)
	for _, b in ipairs(w.bombs) do
		if b.model.Parent and b.hit("Аня") == 0 then
			check(b.hit("Боря") == nil, "одну бомбу отбили двое")
			back += 1
		end
	end
end)
local hurt = 0
for _, h in ipairs(bat.hits) do
	hurt += h[2] == "bomb" and 1 or 0
end
print(string.format("отбил бомб: %d, оглушил: %d", back, bat.stuns))
check(back >= 3 and bat.stuns >= back - 1 and hurt == 0, "бомбу не отбить")
check((bat.credit or 0) > 0, "урон отбитой бомбы не засчитан")

-- Струя не горит, пока обруч катится мимо героя
check(R.clash("stream", 10, "hoop", 11) and R.clash("hoop", 11, "stream", 10) and not R.clash("stream", 10, "hoop", 12), "струя и обруч вместе")
check(R.clash("ring", 10, "bomb", 10.5) and not R.clash("ring", 10, "hoop", 11), "промежуток между номерами")

-- 4. Без барабанщика факир бьёт реже; без обоих — последний номер, почти без пауз
local function pace(l, from)
	local n = 0
	for _, s in ipairs(l.strikes) do
		n += s[1] == "Fakir" and s[3] >= from and 1 or 0
	end
	return n
end
local start = __NOW
local calm = fight(40, function(w)
	w.pack[3].hum.Health = 0
end)
local quick = pace(fight(40, function() end), 0)
start = __NOW
local last = fight(40, function(w)
	w.pack[2].hum.Health, w.pack[3].hum.Health = 0, 0
end)
print(string.format("ударов факира за 40 с: без барабана %d, с барабаном %d, последний номер %d", pace(calm, 0), quick, pace(last, 0)))
check(last.finale and last.finale - start < 1, "последний номер не начался")
check(pace(last, 0) > pace(calm, 0) * 1.2 and quick >= pace(calm, 0), "темп не растёт")

print("бой труппы: всё верно")
