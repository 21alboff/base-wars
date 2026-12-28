-- ModuleScript "CircusRules" -> ReplicatedStorage.Shared
-- Бой с цирковой труппой (арка «Горелый шатёр»): факир и два гоблина. Формы опасных зон, полёт бомбы, путь обруча и
-- очередь приёмов. Без Roblox-сервисов, проверяет tests/circusfight.py. Числа урона и темпа — в TrialRules.Monsters,
-- поведение на сервере — Server.Trials.Circus, огонь у игрока рисует CircusFx по этим же формулам.
--
--   струя (факир)     — клин огня: ведёт за героем с упреждением, за LOCK до удара замирает и вспыхивает; жжёт STREAM_TIME секунд;
--   круг (факир)      — метка едет за героем, замирает; внутри вырастает огонь: выбежать, пока он не вспыхнул;
--   бомба (жонглёр)   — летит в метку и лежит там с горящим фитилём. Ударить по ней — улетит обратно в труппу и оглушит;
--   обруч (барабанщик)— катится по песку и подруливает к герою: перепрыгнуть или отскочить вбок в последний миг;
--   барабан           — пока гоблин бьёт в него, остальные отдыхают между номерами втрое меньше: его бить первым;
--   последний номер   — оба гоблина упали: факир втягивает огонь, дальше струя и круг идут почти без пауз.
-- Перед −Z, правый бок +X, меры в стадах.

local C = {}

C.TOUCH = 0.7 -- насколько тело героя шире точки
C.JUMP = 1.2 -- ноги выше — перепрыгнул

C.STREAM_NEAR, C.STREAM_R, C.STREAM_HALF = 1.5, 22, 10 -- откуда до куда достаёт и половина угла, градусы
C.STREAM_TIME = 1.1
C.RING_R, C.RING_TIME, C.RING_REACH = 6, 1.2, 26 -- радиус, сколько горит, как далеко от факира
C.TORCH_X, C.MOUTH_Y = 0, 8.7 -- откуда идёт струя

C.LOCK = { stream = 0.85, ring = 1.0, bomb = 0.9, hoop = 0.8 } -- за сколько секунд до удара зона замирает
C.LEAD = { stream = 0.8, ring = 0.6, bomb = 0.7, hoop = 0.4 } -- на сколько секунд вперёд целит по бегущему
C.TURN = math.rad(260)

C.BOMB_R, C.BOMB_REACH = 5, 30
C.BOMB_FLY, C.BOMB_FUSE = 0.8, 0.8 -- летит и лежит с горящим фитилём
C.BOMB_BACK = 0.75 -- летит обратно
C.BOMB_HIT_FROM = 0.45 -- отбить можно с этой секунды полёта: раньше она высоко
C.BOMB_HURT, C.BOMB_STUN = 0.16, 2.4 -- доля здоровья артиста и на сколько он оглушён
C.BOMB_UP = 14 -- дуга

C.HOOP_SPEED, C.HOOP_R, C.HOOP_HALF = 16, 1.76, 1.1 -- скорость, радиус, половина толщины опасной полосы
C.HOOP_TURN = math.rad(48) -- столько градусов в секунду подруливает
C.HOOP_BLIND = 7 -- ближе этого уже не рулит
C.HOOP_LIFE = 3.4

C.BEAT_REST, C.BEAT_PACE = 0.35, 1.25 -- пока звучит барабан: доля отдыха и во сколько раз быстрее ходят
C.BEAT_FOR, C.BEAT_STILL = 7.5, 1.2 -- столько бьёт до обруча и столько молчит после него
C.BEAT_NEAR = 30
C.GAP = 0.9 -- два номера труппы не приходятся на один миг: между ударами не меньше стольких секунд

C.HOOP_PASS = 0.4 -- столько после встречи с героем обруч ещё мешает
-- Мешают ли друг другу два номера: удар в t1 приёмом move1 и в t2 приёмом move2. Кроме общего промежутка струя не горит,
-- пока обруч катится мимо героя: у стены от обоих сразу некуда деться (отчёт dot 435)
function C.clash(move1, t1, move2, t2)
	if math.abs(t1 - t2) < C.GAP then
		return true
	elseif move1 == "hoop" and move2 == "stream" then
		move1, t1, move2, t2 = move2, t2, move1, t1
	end
	return move1 == "stream" and move2 == "hoop" and t2 > t1 - C.GAP - C.HOOP_PASS and t2 < t1 + C.STREAM_TIME + C.HOOP_PASS
end

C.FINALE_REST, C.FINALE_FAST = 0.22, 0.76 -- последний номер: доля отдыха и длины замаха
C.FINALE_TIME = 2 -- втягивает огонь
C.FINALE_LOCK = 0.8 -- не короче

-- Чем бить факиру: dist — до героя, n — который это приём, last — прошлый. nil — далеко, надо подойти
function C.pick(dist, n, last)
	if dist > C.STREAM_R - 2 then
		return dist <= C.RING_REACH and last ~= "ring" and "ring" or nil
	end
	local move = n % 2 == 1 and "stream" or "ring"
	if move == last then
		move = move == "ring" and "stream" or "ring"
	end
	return move
end

function C.lock(move, finale)
	return finale and math.min(C.LOCK[move], C.FINALE_LOCK) or C.LOCK[move]
end

function C.inStream(x, z)
	local d = math.sqrt(x * x + z * z)
	if d < C.STREAM_NEAR or d > C.STREAM_R + C.TOUCH or z > 0 then
		return false
	end
	local half = math.rad(C.STREAM_HALF)
	return math.abs(x) * math.cos(half) - -z * math.sin(half) <= C.TOUCH
end

function C.inCircle(dx, dz, r)
	return dx * dx + dz * dz <= r * r
end

-- Горящий круг: огонь выше прыжка, ни внутри, ни сквозь край не устоять — только выбежать до вспышки
function C.inRing(dx, dz)
	return C.inCircle(dx, dz, C.RING_R)
end

-- Доля пути k от 0 до 1: где бомба между a и b. Высота — дуга над прямой
function C.fly(ax, ay, az, bx, by, bz, k)
	k = math.clamp(k, 0, 1)
	return ax + (bx - ax) * k, ay + (by - ay) * k + C.BOMB_UP * 4 * 0.3 * k * (1 - k), az + (bz - az) * k
end

-- Обруч: место x, z и курс a (радианы, 0 — к −Z, плюс — к +X); цель tx, tz. Возвращает новое место и курс через dt секунд
function C.roll(x, z, a, tx, tz, dt)
	local dx, dz = tx - x, tz - z
	local far = math.sqrt(dx * dx + dz * dz)
	if far > C.HOOP_BLIND then
		local off = (math.atan2(dx, -dz) - a + math.pi) % (2 * math.pi) - math.pi
		if math.abs(off) < math.rad(75) then -- уже проскочил — назад не поворачивает
			a += math.clamp(off, -C.HOOP_TURN * dt, C.HOOP_TURN * dt)
		end
	end
	return x + math.sin(a) * C.HOOP_SPEED * dt, z - math.cos(a) * C.HOOP_SPEED * dt, a
end

-- Задел ли обруч: отрезок пути за шаг (x0, z0) → (x1, z1), герой в px, pz, ноги на высоте up
function C.hoopHits(x0, z0, x1, z1, px, pz, up)
	if up > C.JUMP then
		return false
	end
	local dx, dz = x1 - x0, z1 - z0
	local len = math.max(dx * dx + dz * dz, 1e-6)
	local k = math.clamp(((px - x0) * dx + (pz - z0) * dz) / len, 0, 1)
	return C.inCircle(px - x0 - dx * k, pz - z0 - dz * k, C.HOOP_HALF + C.TOUCH)
end

C.JUMP_LATE, C.JUMP_LATE_MAX = 0.35, 0.6 -- сервер видит прыжок позже игрока: столько ждём его, прежде чем обжечь (как в RobotRules)
function C.jumpLate(ping)
	return math.min(C.JUMP_LATE_MAX, C.JUMP_LATE + ping)
end

-- Где едет жонглёр: дуга вокруг середины арены, a — угол. Возвращает x, z от середины
C.RIDE_R = 17
function C.ride(a)
	return math.sin(a) * C.RIDE_R, math.cos(a) * C.RIDE_R * 0.8
end

return C
