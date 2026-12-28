-- ModuleScript "OgreRules" -> ReplicatedStorage.Shared
-- Бой огра-щёголя (решение ilias 25.12.2026): числа приёмов и выбор следующего, без графики и без Roblox.
-- Ведёт бой Server/OgreFight, один и тот же в лагерях и на Арене; тест и баланс — tests/ogre.luau.
--
--   hit    — автоатака тростью наотмашь между приёмами: бьёт только перед собой, замах 1 с, от него успевают отойти;
--   smash  — замах тростью сверху по тому, кто совсем близко: самый сильный, отбрасывает от середины удара. Редкий;
--   spin   — мах тростью вокруг себя: сразу, без замаха, слабее. Предупреждение — ритм: он бывает не чаще cooldown
--            и только если герой уже постоял рядом;
--   grab   — герой долго не отходит: огр хватает двумя руками и кусает. Вырваться — часто нажимать. Редкий;
--   throw  — герой далеко: огр бросает трость в красный круг, от неё уходят. Пока трость лежит, он бьёт только кулаком;
--   punch  — автоатака без трости.
-- mult — урон в долях обычного удара (damage существа); hit, smash и grab сразу друг за другом не идут: после сильного
-- приёма (heavy) будет хотя бы LIGHT обычных ударов и HEAVY_GAP секунд.

local Ogre = {}

Ogre.Moves = {
	hit = { mult = 1, windup = 1, reach = 7.5, cos = 0.35, rest = 0.95 }, -- rest — столько доигрывает удар, потом снова ходит; cos — насколько в стороне от взгляда ещё достаёт
	punch = { mult = 0.7, windup = 1.1, reach = 7, cos = 0.35, rest = 0.85 },
	smash = { mult = 2.1, windup = 1.15, rest = 1.35, cooldown = 11, first = 4, from = 6.5, ahead = 6, radius = 5, heavy = true },
	spin = { mult = 0.6, radius = 9, rest = 1.05, cooldown = 10, first = 3.5, near = 1.2 },
	grab = { mult = 0.5, windup = 1.25, reach = 7, cos = 0.35, rest = 0.85, cooldown = 16, first = 7, near = 2.5, heavy = true,
		catch = 0.4, bite = 0.8, teeth = 0.4, bites = 4, taps = 5, tapGap = 0.07, allies = 2, drop = 1.15 },
	throw = { mult = 1, windup = 1.15, rest = 0.95, cooldown = 9, first = 2, from = 12, far = 36, radius = 4, leave = 0.06, speed = 45,
		lead = 0.35, stay = 4, catch = 0.8, back = 0.3 },
}
-- Арена (просьба ilias 27.12: от Стива слишком легко увернуться). Замахи короче, трость достаёт дальше, и до последних lock
-- секунд он поворачивается за героем и целит на lead секунд вперёд. Потом замирает и вспыхивает: тогда и уходить, успевают и с телефона (отчёт dot 396). В лагерях всё прежнее.
Ogre.TURN = math.rad(260) -- быстрее этого в секунду не поворачивается
Ogre.Sharp = {
	hit = { windup = 1.2, reach = 8, lock = 0.95, lead = 0.85 },
	punch = { windup = 1.2, reach = 7.5, lock = 0.95, lead = 0.85 },
	smash = { windup = 1.3, lock = 1, lead = 0.85, first = 3, cooldown = 9 },
	grab = { windup = 1.3, reach = 7.5, lock = 0.95, lead = 0.85 },
	throw = { windup = 1, lock = 0.3, lead = 0.8, from = 11, cooldown = 7 }, -- lead — доля времени от последнего прицела до падения трости
}
for name, base in pairs(Ogre.Moves) do
	local m = table.clone(base)
	for k, v in pairs(Ogre.Sharp[name] or {}) do
		m[k] = v
	end
	Ogre.Sharp[name] = m
end

Ogre.HEAVY_GAP, Ogre.LIGHT = 5, 2
Ogre.PAUSE = 0.55 -- столько стоит между концом одного удара и началом следующего замаха
Ogre.NEAR = 9 -- герой ближе — считается, что он не убегает

-- Состояние выбора. now — часы сервера, sharp — числа Арены
function Ogre.new(now, sharp)
	local M = sharp and Ogre.Sharp or Ogre.Moves
	return { moves = M, next = now + 1, smash = now + M.smash.first, spin = now + M.spin.first, grab = now + M.grab.first, throw = now + M.throw.first,
		heavy = now, light = Ogre.LIGHT, near = 0, cane = true }
end

-- Раз в шаг мысли: сколько секунд подряд герой рядом
function Ogre.watch(b, dt, dist)
	b.near = dist <= Ogre.NEAR and b.near + dt or 0
end

-- Чем бить сейчас: имя приёма или nil — идти к герою. canGrab — цель можно схватить (игрок, а не призванный скелет)
function Ogre.pick(b, now, dist, canGrab)
	local M = b.moves
	if now < b.next then
		return nil
	end
	local heavy = now >= b.heavy and b.light >= Ogre.LIGHT
	if dist <= M.hit.reach then
		if heavy and canGrab and now >= b.grab and b.near >= M.grab.near and dist <= M.grab.reach then
			return "grab"
		elseif heavy and b.cane and now >= b.smash and dist <= M.smash.from then
			return "smash"
		elseif b.cane and now >= b.spin and b.near >= M.spin.near then
			return "spin"
		elseif b.cane then
			return "hit"
		end
		return dist <= M.punch.reach and "punch" or nil
	elseif b.cane and dist >= M.throw.from and dist <= M.throw.far and now >= b.throw then
		return "throw"
	end
	return nil
end

-- Приём начат: когда снова можно. rage — множитель пауз в ярости (меньше 1 — чаще)
function Ogre.began(b, move, now, rage)
	local m, k = b.moves[move], rage or 1
	b.next = now + (m.windup or 0) + m.rest + Ogre.PAUSE * k
	if m.cooldown then
		b[move] = now + m.cooldown * k
	end
	if m.heavy then
		b.heavy, b.light = now + (m.windup or 0) + Ogre.HEAVY_GAP * k, 0
	else
		b.light += 1
	end
end

-- Нажатие «вырваться»: слишком частые (палец дрожит, чит) не считаются. true — вырвался
function Ogre.tap(hold, now)
	local g = Ogre.Moves.grab
	if now - (hold.tapAt or -1) < g.tapGap then
		return false
	end
	hold.tapAt = now
	hold.taps = (hold.taps or 0) + 1
	return hold.taps >= g.taps
end

return Ogre
