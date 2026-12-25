-- ModuleScript "HeroCombat" -> ReplicatedStorage.Shared
-- Правила боя героя без графики и без Roblox: урон удара, серия, тычок, блок.
-- Сервер и клиент считают по одним правилам, тесты гоняют их в обычном Luau (tests/hero.luau).
-- Векторы здесь — пары чисел x, z на плоскости земли.

local HeroCombat = {}

function HeroCombat.new(Config)
	local H = Config.Hero
	local C = {}

	-- Номер следующего удара серии: продолжается, если с прошлого удара прошло не больше comboWindow
	function C.nextCombo(prevIndex, sinceLast)
		if prevIndex and prevIndex > 0 and sinceLast <= H.light.comboWindow then
			return prevIndex % #H.light.mults + 1
		end
		return 1
	end

	-- Счёт серии у игрока. Замах, отменённый до попадания (меню, фокус, смерть), на сервер не уходит,
	-- поэтому cancel возвращает счёт назад: иначе здесь был бы третий удар, а на сервере второй (отчёт dot 199).
	function C.newSeries()
		local index, at = 0, -math.huge
		local prevIndex, prevAt = index, at
		local S = {}
		function S.swing(now)
			prevIndex, prevAt = index, at
			index, at = C.nextCombo(index, now - at), now
			return index
		end
		-- swungAt — время отменённого замаха: если после него уже был новый, счёт не трогаем
		function S.cancel(swungAt)
			if at == swungAt then
				index, at = prevIndex, prevAt
			end
		end
		return S
	end

	-- Урон удара и признак крита (удар в падении). Вид удара у героя один — "light" («Сильный удар» убран, решение ilias 23.12)
	function C.damage(base, _kind, comboIndex, falling)
		local mult = H.light.mults[comboIndex] or 1
		if falling then
			mult *= 1 + H.fallBonus
		end
		return math.floor(base * mult + 0.5), falling == true
	end

	-- Сила тычка у удара
	function C.knockKind(_kind, comboIndex)
		return H.light.knocks[comboIndex] or "weak"
	end

	-- Скорость отбрасывания вбок и вверх с учётом разбега, веса цели и блока
	function C.knockSpeed(knockKind, sprinting, weight, blocking)
		local k = H.knock[knockKind] or H.knock.weak
		local side, up = k[1], k[2]
		if sprinting then
			side *= 1 + H.sprintKnockBonus
		end
		local keep = 1 - math.clamp(weight or 0, 0, 1)
		if blocking then
			keep *= 1 - H.block.knockReduce
		end
		return side * keep, up * keep
	end

	-- Куда смотрит герой в миг удара, единичный вектор по земле. Поворот приходит на сервер позже самого удара, и удар
	-- с разворота пропадал, поэтому клиент шлёт взгляд вместе с ударом. Поворотом героя и так владеет клиент, лишнего это
	-- не даёт: взгляд один на все цели, а дальность, высоту и частоту по-прежнему считает сервер.
	-- sent — что прислали (что угодно), lookX, lookZ — взгляд героя на сервере: он в ходу, если прислали не взгляд
	function C.facing(sent, lookX, lookZ)
		if type(sent) == "table" then
			local x, z = sent[1], sent[2]
			if type(x) == "number" and type(z) == "number" then
				local l = math.sqrt(x * x + z * z)
				if l > 0.5 and l < 2 then -- NaN и бесконечность сюда не проходят
					return x / l, z / l
				end
			end
		end
		local l = math.sqrt(lookX * lookX + lookZ * lookZ)
		if l > 1e-3 then
			return lookX / l, lookZ / l
		end
		return 1, 0
	end

	-- Стоит ли атакующий перед лицом цели (блок держит только удары спереди)
	function C.inFront(lookX, lookZ, toAttackerX, toAttackerZ)
		local l = math.sqrt(lookX * lookX + lookZ * lookZ)
		local d = math.sqrt(toAttackerX * toAttackerX + toAttackerZ * toAttackerZ)
		if l < 1e-6 or d < 1e-6 then
			return true
		end
		return (lookX * toAttackerX + lookZ * toAttackerZ) / (l * d) >= H.block.frontCos
	end

	-- Что делает с ударом блок. Возвращает: урон, держит ли блок, оглушение
	function C.applyBlock(damage, kind, blocking, frontal)
		if not blocking or not frontal then
			return damage, false, 0
		end
		if kind == "heavy" then
			return damage, false, H.block.breakStun -- тяжёлый удар существа пробивает блок
		end
		return math.floor(damage * (1 - H.block.reduce) + 0.5), true, 0
	end

	-- Можно ли снова ранить цель тем же бойцом: после попадания у цели короткая неуязвимость к нему
	function C.canHitAgain(lastHitTime, now)
		return lastHitTime == nil or now - lastHitTime >= H.hitImmunity
	end

	-- Сколько ждать возрождения у алтаря на этом ходу
	function C.respawnDelay(turn)
		if not turn then
			return H.lobbyRespawn
		end
		return H.respawnBase + H.respawnPerTurn * math.max(0, turn - 1)
	end

	-- Спринт на телефоне: игрок зажал джойстик и увёл палец дальше от точки нажатия, чем радиус
	-- джойстика × touchPull, в любую сторону. Назад на шаг — когда палец вернулся ближе (запас touchRelease),
	-- чтобы бег не мигал на границе. offset — сдвиг пальца от точки нажатия (Vector2 или {X, Y}).
	function C.touchSprint(offset, radius, wasSprinting)
		local sp = H.sprint
		local dist = math.sqrt(offset.X * offset.X + offset.Y * offset.Y)
		local start = radius * sp.touchPull
		local stop = radius * (sp.touchRelease or sp.touchPull)
		return dist > (wasSprinting and stop or start)
	end

	-- Автоатака на телефоне (так придумал ilias): кнопка «Удар» справа работает вместо правого джойстика.
	-- Короткий тап по «Удару» — обычный удар. Зажал дольше AttackHold — автоатака: герой сам бьёт серию,
	-- а тот же палец ведёт камеру, как обычный свайп (attackSwipe). Отпустил — перестал.
	-- Мышь ведёт себя так же. Третий удар серии сильнее (light.mults).
	C.AttackHold = 0.2
	-- Ниже — прежнее правило двойного тапа: больше не управляет «Ударом», осталось для проверок.
	-- tap — прошлое касание «Удара»: { endedAt, x, y, duration, moved }; t, x, y — начало нового касания.
	-- Пороги по замерам dot (отчёт 45): тап до 0,2 с и до 16 px, второй тап через 0,28 с не дальше 50 px,
	-- первый удар — после 0,12 с удержания (иначе быстрый двойной тап по камере успевал ударить).
	local TAP_TIME, TAP_MOVE, GAP, NEAR = 0.2, 16, 0.28, 50
	C.DoubleTap = { tapTime = TAP_TIME, tapMove = TAP_MOVE, gap = GAP, near = NEAR, hold = 0.12 }
	function C.isTap(duration, moved)
		return duration <= TAP_TIME and moved <= TAP_MOVE
	end
	function C.startsAutoAttack(tap, t, x, y)
		if not tap or not C.isTap(tap.duration, tap.moved) then
			return false
		end
		local dx, dy = x - tap.x, y - tap.y
		return t - tap.endedAt <= GAP and dx * dx + dy * dy <= NEAR * NEAR
	end

	-- Поворот камеры пальцем, который держит «Удар»: ровно за пальцем, как обычный свайп камеры Roblox
	-- (1° на пиксель вбок, 0,66° по вертикали). Палец остановился — камера остановилась.
	-- Раньше сюда добавлялся поворот «как у джойстика», пока палец в стороне от места нажатия: камера уезжала
	-- сама и крутилась против пальца, когда его вели назад.
	-- delta — сдвиг пальца за кадр в пикселях (X вправо, Y вниз). Возвращает градусы вправо и вверх.
	local SWIPE_YAW, SWIPE_PITCH = 1, 0.66
	C.AttackSwipe = { yaw = SWIPE_YAW, pitch = SWIPE_PITCH, start = 8 } -- start: до 8 px это ещё тап, камера стоит
	function C.attackSwipe(delta)
		return delta.X * SWIPE_YAW, -delta.Y * SWIPE_PITCH
	end

	-- «Удар» стоит у правого края, и вести палец вправо почти некуда. Поэтому у самого края камера
	-- продолжает поворачиваться вправо сама, чем ближе к краю, тем быстрее. Отвёл палец от края — стоит.
	-- toEdge — сколько пикселей от пальца до правого края. Возвращает градусы в секунду.
	local EDGE_ZONE, EDGE_SPEED = 36, 200
	C.AttackEdge = { zone = EDGE_ZONE, speed = EDGE_SPEED }
	function C.attackEdge(toEdge)
		return EDGE_SPEED * math.clamp((EDGE_ZONE - toEdge) / (EDGE_ZONE / 2), 0, 1)
	end

	-- Радиус джойстика Roblox на экране такого размера (примерно, в пикселях)
	function C.stickRadius(viewX, viewY)
		return math.clamp(math.min(viewX, viewY) * 0.12, 45, 90)
	end

	-- Разбег кабана: метка на земле и попадание считаются по одним числам (отчёт dot 113: метка была 2,4 стада,
	-- а удар — шаром 4 стада вокруг кабана, и он доставал вышедшего из полосы).
	C.DASH_WIDTH = 6
	C.DASH_NOSE = 3 -- насколько морда впереди корня; на столько же полоса длиннее пути

	function C.dashLength(speed, time)
		return speed * time + C.DASH_NOSE
	end

	-- Игрок видит кабана там, где тот был на сервере DASH_SEEN секунд назад: движок сглаживает чужое движение. Попадание
	-- считаем по видимому месту, иначе урон приходит до касания: при 0,1 с голова была ещё в 8–10 стадах (Studio, 125f1d0).
	-- Сам урон идёт к игроку столько же, сколько и картинка, поэтому пинг сюда не входит.
	-- trail — { { t, done } } с начала разбега, done — сколько кабан уже пробежал к моменту now.
	C.DASH_SEEN = 0.16
	function C.dashSeen(trail, now, done)
		table.insert(trail, { t = now, done = done })
		local at = now - C.DASH_SEEN
		for i = #trail - 1, 1, -1 do
			local a, b = trail[i], trail[i + 1]
			if a.t <= at then
				return a.done + (b.done - a.done) * math.min(1, (at - a.t) / math.max(b.t - a.t, 1e-6))
			end
		end
		return 0
	end

	-- (dx, dz) — место от начала полосы, dy — разница высоты с кабаном, (lx, lz) — направление полосы,
	-- from..to — путь кабана вдоль неё за этот шаг (отрезок, а не точка: за 0,1 с он пробегает 5,5 стада),
	-- len — длина полосы.
	function C.inDash(dx, dz, dy, lx, lz, from, to, len)
		local along = dx * lx + dz * lz
		local side = math.abs(dx * lz - dz * lx)
		return side <= C.DASH_WIDTH / 2 and math.abs(dy) <= 4
			and along >= math.max(from - 1.5, 0) and along <= math.min(to + C.DASH_NOSE, len)
	end

	return C
end

return HeroCombat
