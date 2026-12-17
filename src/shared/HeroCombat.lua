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

	-- Урон удара и признак крита (удар в падении)
	function C.damage(base, kind, comboIndex, falling)
		local mult
		if kind == "heavy" then
			mult = H.heavy.mult
		else
			mult = H.light.mults[comboIndex] or 1
		end
		if falling then
			mult *= 1 + H.fallBonus
		end
		return math.floor(base * mult + 0.5), falling == true
	end

	-- Сила тычка у удара
	function C.knockKind(kind, comboIndex)
		if kind == "heavy" then
			return H.heavy.knock
		end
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
			return damage, false, H.block.breakStun -- сильный удар пробивает блок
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
	-- а палец, отведённый от места нажатия, поворачивает камеру, как джойстик (attackStick). Отпустил — перестал.
	-- Сильный удар удержанием остаётся мыши и геймпаду; в серии и так третий удар сильнее (light.mults).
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

	-- Поворот камеры пальцем, отведённым от места нажатия на «Удар»: как джойстик — чем дальше, тем быстрее.
	-- offset — смещение пальца в пикселях (X вправо, Y вниз). Возвращает скорость поворота вправо и вверх
	-- в градусах в секунду. Рядом с местом нажатия (мёртвая зона) камера стоит.
	-- (было 14 / 90 / 200 / 80 — ilias: «медленно и неповоротливо»; теперь резче и плюс поворот прямо за пальцем)
	local STICK_DEAD, STICK_FULL, YAW_SPEED, PITCH_SPEED = 24, 110, 300, 110
	C.AttackStick = { dead = STICK_DEAD, full = STICK_FULL, yaw = YAW_SPEED, pitch = PITCH_SPEED }
	function C.attackStick(offset)
		local function axis(v)
			local a = math.abs(v)
			if a <= STICK_DEAD then
				return 0
			end
			return math.sign(v) * math.min(1, (a - STICK_DEAD) / (STICK_FULL - STICK_DEAD))
		end
		return axis(offset.X) * YAW_SPEED, -axis(offset.Y) * PITCH_SPEED
	end

	-- Поворот прямо за пальцем, как обычный свайп камеры: сдвинул палец на delta пикселей за кадр —
	-- камера сразу повернулась на столько градусов (вправо, вверх). Вместе с attackStick: резкий поворот
	-- свайпом, а держишь палец в стороне — камера продолжает поворачиваться.
	local SWIPE_YAW, SWIPE_PITCH = 0.5, 0.35
	C.AttackSwipe = { yaw = SWIPE_YAW, pitch = SWIPE_PITCH }
	function C.attackSwipe(delta)
		return delta.X * SWIPE_YAW, -delta.Y * SWIPE_PITCH
	end

	-- Радиус джойстика Roblox на экране такого размера (примерно, в пикселях)
	function C.stickRadius(viewX, viewY)
		return math.clamp(math.min(viewX, viewY) * 0.12, 45, 90)
	end

	return C
end

return HeroCombat
