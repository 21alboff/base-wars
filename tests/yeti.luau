-- Полный бой йети-рыбака шагами по 0,1 с. Собирает и запускает tests/yeti.py
local Yeti, R, Rules = require("Yeti"), require("YetiRules"), require("TrialRules")
local SPEC = Rules.Monsters.Yeti
local STEP, MOVES = 0.1, { "hook", "slap", "bite" }
local FLAT = Vector3.new(1, 0, 1)

local function check(ok, text)
	if not ok then
		error("ОШИБКА: " .. text, 0)
	end
end

-- Формы зон и выбор приёма
check(R.inHook(0, -26) and R.inHook(2.2, -10) and not R.inHook(3, -10) and not R.inHook(0, 3) and not R.inHook(0, -29), "форма полосы крюка")
check(R.inSlap(0, -9) and R.inSlap(6, -5) and not R.inSlap(8, -2) and not R.inSlap(0, 5) and not R.inSlap(0, -11), "форма веера")
check(R.inBite(3, 2) and not R.inBite(4, 2), "форма круга")
for _, dist in ipairs({ 4, 12, 20, 26 }) do
	local last
	for n = 1, 40 do
		local move = R.pick(dist, n, last)
		check(move ~= last or move == nil, "приём подряд на " .. dist)
		last = move
	end
end
check(R.pick(50, 1) == nil and R.pick(8, 1, "hook", true) == "slap", "выбор приёма")

-- Трещины не выходят за стены, и между ними есть где стоять
for turn = 0, 6 do
	local cx, cz = 6 * math.cos(turn), 30 * math.sin(turn)
	local list = R.cracks(cx, cz, turn)
	check(#list >= R.RAYS * 2 and #list <= R.RAYS * 5, "кусков трещин " .. #list)
	for _, c in ipairs(list) do
		for i = 1, 3, 2 do
			check((c[i] - cx) ^ 2 + (c[i + 1] - cz) ^ 2 <= (R.EDGE + 0.1) ^ 2, "трещина за стеной")
		end
	end
	local dry = 0
	for i = 0, 71 do
		local a = i / 72 * 2 * math.pi
		dry += R.onCrack(list, math.cos(a) * 10, math.sin(a) * 10, 0) and 0 or 1
	end
	check(dry >= 45, "у бура негде стоять: сухо " .. dry .. " из 72")
	check(not R.onCrack(list, list[1][3], list[1][4], 2) and R.onCrack(list, list[1][3], list[1][4], 0), "трещину не перепрыгнуть")
end

-- how(hero, m, t) двигает героя; возвращает журнал боя
local function fight(seconds, how, health, from)
	local folder = Instance.new("Folder")
	local root = Instance.new("Part")
	root.CFrame = CFrame.new(0, 5.6, 10)
	root.Parent = folder
	local hum = { Health = 1000 * (health or 1), MaxHealth = 1000, WalkSpeed = SPEC.speed }
	local m = { spec = SPEC, root = root, hum = hum, folder = folder, floorY = 0, center = Vector3.zero, stunUntil = 0, attacks = 0, nextAttack = __NOW + 1, goal = root.Position, log = {} }
	m.model = { Parent = folder }
	function hum:MoveTo(p)
		m.goal = p
	end
	local hero = { player = Instance.new("Folder"), root = { Position = from or Vector3.new(0, 3, -8) } }
	local log = { hits = {}, moves = {}, m = m, folder = folder, hero = hero, shut = nil }
	local tools = {}
	function tools.caught(h, inside)
		return inside(h.root.Position)
	end
	function tools.show(_, name, value)
		m.log[name] = value
	end
	function tools.windup(_, now, move, s)
		m.windupUntil = now + s
		table.insert(log.moves, { move = move, at = now })
	end
	function tools.ahead(_, h, s)
		local b, p, v = m.root.Position, h.root.Position, h.v or Vector3.zero
		local x, z = Rules.ahead(b.X, b.Z, p.X, p.Z, v.X, v.Z, s)
		return Vector3.new(x, p.Y, z)
	end
	function tools.stopWindup()
		m.windupUntil = nil
	end
	function tools.clear()
		if m.telegraph then
			m.telegraph:Destroy()
			m.telegraph = nil
		end
	end
	function tools.hit(_, _, damage, _, _, knock, drag)
		check(damage > 0 and damage <= 25, "странный урон " .. damage)
		if hero.safe then
			return false
		end
		table.insert(log.hits, { move = damage == SPEC.damage * SPEC.waterMult and "water" or m.move, damage = damage, at = __NOW })
		if drag then
			check(knock == "none" and drag.velocity.Magnitude * drag.time < 30, "тянет не туда")
			local p = hero.root.Position + drag.velocity * FLAT * drag.time
			check(((p - m.root.Position) * FLAT).Magnitude >= R.PULL_TO - 0.1, "затащил в себя")
			hero.root.Position = p
			log.pulls = (log.pulls or 0) + 1
		end
		return true
	end
	local api = { broadcast = function() end }
	local t = 0
	while t < seconds do
		t += STEP
		__NOW += STEP
		local was = hero.root.Position
		how(hero, m, t, log)
		hero.v = (hero.root.Position - was) * FLAT / STEP
		if not m.windupUntil then
			local d = (m.goal - root.Position) * FLAT
			if d.Magnitude > 0.1 then
				root.CFrame += d.Unit * math.min(d.Magnitude, hum.WalkSpeed * STEP)
			end
		end
		local wet = m.water ~= nil
		local heroes = hero.gone and {} or { hero }
		Yeti.think(m, __NOW, heroes, heroes[1], api, tools)
		log.shut = log.shut or wet and m.water == nil and t or nil
		check(root.Position.X == root.Position.X and (root.Position * FLAT).Magnitude < R.EDGE, "ушёл с арены")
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

-- 1. Стоит столбом: достают все приёмы; оплеух две; с крюка идёт под рыбу
local log = fight(60, function() end)
for _, move in ipairs(MOVES) do
	check(count(log.moves, move) >= 3 and count(log.hits, move) >= 3, "мало приёмов " .. move)
end
check(count(log.hits, "slap") >= 2 * count(log.moves, "slap") - 2, "вторая оплеуха не бьёт")
check(count(log.moves, "break") == 0 and log.m.log.BiteSpot, "бурит до срока")
print(string.format("стоит на месте: приёмов %d, попаданий %d", #log.moves, #log.hits))
local far = fight(12, function(hero, m, t)
	if t < 3 then
		hero.root.Position = Vector3.new(0, 3, -14)
	end
end)
check((far.pulls or 0) >= 1, "крюк не притянул")
local pulled
for i, x in ipairs(far.moves) do
	if pulled and x.move == "slap" then
		pulled = "slap"
	end
	pulled = pulled or x.move == "hook" and i
end
check(pulled == "slap", "после крюка не бьёт рыбой")

-- 2. Уходит, как велит подсказка: 0,35 с на раздумье и сеть, потом шаг. Урона нет
local function clever(hero, m)
	local p = hero.root.Position
	if m.windupUntil and m.locked and m.windupUntil - __NOW < R.LOCK[m.move] - 0.3 then
		if m.move == "bite" then
			local d = (p - m.biteAt) * FLAT
			p = d.Magnitude < R.BITE_R + 1 and p + (d.Magnitude > 0.1 and d.Unit or Vector3.xAxis) * 16 * STEP or p
		elseif m.move == "hook" then
			local q = m.strikeAt:PointToObjectSpace(p)
			p += (m.strikeAt.RightVector * FLAT).Unit * (q.X >= 0 and 1 or -1) * 16 * STEP
		else
			p += ((p - m.root.Position) * FLAT).Unit * 16 * STEP
		end
	elseif not m.windupUntil and not m.againAt and ((p - m.root.Position) * FLAT).Magnitude > 8.5 then
		p += ((m.root.Position - p) * FLAT).Unit * 16 * STEP
	end
	hero.root.Position = p
end
local good = fight(90, clever)
check(count(good.hits, "hook") == 0 and count(good.hits, "bite") == 0, string.format("умелый герой получил: крюк %d, рыбина %d", count(good.hits, "hook"), count(good.hits, "bite")))
check(count(good.hits, "slap") <= count(good.moves, "slap"), "от оплеух не отойти")
print(string.format("уходит от ударов: приёмов %d, задело рыбой %d из %d", #good.moves, count(good.hits, "slap"), count(good.moves, "slap")))

-- 2а. Кто просто бегает, не глядя на зоны, тот попадается (отзыв ilias 27.12)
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
	print(string.format("%s: приёмов %d, достали %d", name, #run.moves, #run.hits))
	check(#run.hits >= #run.moves * (name == "кружит" and 0.6 or 0.28), name .. ": слишком легко увернуться")
end

-- 3. Половина здоровья: бурит один раз, вода жжёт и вяжет, через CRACK_LIFE закрывается, рыбина бьёт дважды
local wet = fight(40, function(hero, m, t)
	if m.water then -- стоит в воде, но не под ударом
		local c = m.water.list[2]
		hero.root.Position = m.water.at + Vector3.new(c[3], 3, c[4])
	end
end, 0.45)
check(count(wet.moves, "break") == 1 and wet.moves[1].move == "break", "бурит не один раз")
local soaked = count(wet.hits, "water")
check(soaked >= 5 and soaked <= R.CRACK_LIFE / R.CRACK_AGAIN + 1, "вода бьёт " .. soaked)
check(wet.hero.player:GetAttribute("SlowMult") == R.SLOW and wet.m.log.WaterTill, "вода не вяжет")
check(wet.shut and math.abs(wet.shut - SPEC.windups["break"] - R.CRACK_LIFE) < 0.5, "вода не закрылась: " .. tostring(wet.shut))
local twice = false
for i = 2, #wet.moves do
	twice = twice or wet.moves[i].move == "bite" and wet.moves[i - 1].move == "bite"
end
check(twice, "рыбина не бьёт дважды")
for _, c in ipairs(wet.folder:GetChildren()) do
	check(c.Name ~= "BossMarks" or c == wet.m.telegraph, "вода осталась лежать")
end
local dry = fight(12, function(hero, m) -- между трещинами вода не достаёт
	if m.water then
		for i = 0, 71 do
			local a = i / 72 * 2 * math.pi
			local x, z = math.cos(a) * 12, math.sin(a) * 12
			if not R.onCrack(m.water.list, x, z, 0) then
				hero.root.Position = m.water.at + Vector3.new(x, 3, z)
				break
			end
		end
	end
end, 0.45)
check(count(dry.hits, "water") == 0, "между трещинами жжёт")

-- 3а. Урон не прошёл: ни крюка, ни вязкой воды
local safe = fight(30, function(hero)
	hero.safe = true
end, 0.45)
check(not safe.pulls and safe.hero.player:GetAttribute("SlowMult") == nil, "вяжет без урона")

-- 4. Герой пропал или йети пал: ни меток, ни воды
local gone = fight(30, function(hero, m, t)
	hero.gone = hero.gone or t > 10 and m.windupUntil ~= nil
end)
check(gone.m.telegraph == nil and gone.m.againAt == nil, "после ухода героя осталась опасность")
local dead = fight(5, function() end, 0.4)
check(dead.m.water, "воды нет")
if dead.m.telegraph then
	dead.m.telegraph:Destroy()
end
Yeti.clear(dead.m)
for _, c in ipairs(dead.folder:GetChildren()) do
	check(c.Name ~= "BossMarks", "после гибели осталась вода")
end
print("бой йети: всё верно")
