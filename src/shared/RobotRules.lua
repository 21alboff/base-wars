-- ModuleScript "RobotRules" -> ReplicatedStorage.Shared
-- Бой с медным роботом, арка «Паровой громила»: выбор приёма и форма опасных зон. Без Roblox-сервисов, проверяет
-- tests/robotfight.py. Числа урона и темпа — в TrialRules.Monsters.Robot, поведение на сервере — Server.Trials.Robot,
-- волну, струю и брызги у игрока рисует RobotFx по этим же формулам.
--
--   пила   — дуга спереди и справа от робота, за спиной безопасно;
--   пар    — струя из шланга ведёт справа налево: уйти за спину или проскочить следом за струёй;
--   молот  — удар в пол и кольцо волны от него, волну перепрыгивают;
--   ковш   — брызги раскалённого металла: где упали, там несколько секунд горящая лужа;
--   перегрев — после SERIES приёмов стоит OVERHEAT секунд, пар из ушей: удары по нему сильнее;
--   ярость — с FURY_AT здоровья: паузы короче, вторая волна, больше луж.
-- Углы в градусах от взгляда робота, вправо от него — плюс.

local R = {}

R.TOUCH = 0.9 -- насколько тело героя шире точки
R.FURY_AT = 0.3
R.SERIES = 3
R.OVERHEAT = 3

R.SAW_R, R.SAW_MID, R.SAW_HALF = 13, 20, 65

R.JET_R, R.JET_HALF = 22, 11
R.JET_FROM, R.JET_TO, R.JET_TIME = 46, -38, 1.1 -- как в клипе AttackSteam: шланг ведёт справа налево

R.HIT_X, R.HIT_Z, R.HIT_R = -3.9, -5.3, 4.5 -- куда приходит молот, в осях робота
R.WAVE_SPEED, R.WAVE_R, R.WAVE_HALF = 18, 26, 0.7
R.WAVE_JUMP = 1.2 -- ноги выше — волна прошла под героем
-- Сервер видит прыжок позже игрока: пинг, сглаживание чужого движения и свой шаг 0,1 с. Столько ждём прыжка, прежде чем ударить волной
R.JUMP_LATE, R.JUMP_LATE_MAX = 0.35, 0.6
R.WAVE_NEXT = 0.75 -- в ярости вторая волна через столько

R.POOL_R, R.POOL_LIFE, R.POOL_TICK = 4.5, 5, 0.5
R.POOL_FLY = 0.45 -- столько металл летит из ковша
R.LADLE_X, R.LADLE_Z, R.LADLE_Y = -4, -5.5, 4.4 -- откуда летят брызги
R.POOL_MIN, R.POOL_MAX = 8, 34 -- ближе и дальше не льёт

R.NEAR, R.FAR = 13, 22

local function angle(x, z)
	return math.deg(math.atan2(x, -z))
end

-- Чем бить. dist — до героя, n — который это приём с начала боя, last — прошлый. Один приём дважды подряд не идёт
function R.pick(dist, n, last)
	local list = dist <= R.NEAR and { "saw", "hammer", "steam" } or dist <= R.FAR and { "steam", "ladle", "hammer" } or { "ladle", "hammer" }
	local move = list[(n - 1) % #list + 1]
	return move ~= last and move or list[n % #list + 1]
end

function R.inSaw(x, z)
	local d = math.sqrt(x * x + z * z)
	if d > R.SAW_R + R.TOUCH then
		return false
	end
	return math.abs(angle(x, z) - R.SAW_MID) <= R.SAW_HALF
end

-- Куда смотрит струя через t секунд после начала. nil — пара уже нет
function R.jetAngle(t)
	if t < 0 or t > R.JET_TIME then
		return nil
	end
	return R.JET_FROM + (R.JET_TO - R.JET_FROM) * t / R.JET_TIME
end

-- Струя прошла по герою между секундами t0 и t1
function R.inJet(x, z, t0, t1)
	local a0, a1 = R.jetAngle(math.clamp(t0, 0, R.JET_TIME)), R.jetAngle(math.clamp(t1, 0, R.JET_TIME))
	local d = math.sqrt(x * x + z * z)
	if t1 < 0 or t0 > R.JET_TIME or d > R.JET_R + R.TOUCH then
		return false
	end
	local a = angle(x, z)
	return a <= a0 + R.JET_HALF and a >= a1 - R.JET_HALF
end

function R.wave(t)
	return R.HIT_R + R.WAVE_SPEED * t
end

-- Через сколько секунд кольцо дойдёт до того, кто в dist от удара; since — сколько прошло после удара (до него — минус).
-- nil — не дойдёт: стоит под молотом, далеко или кольцо уже прошло
function R.waveIn(dist, since)
	if dist <= R.HIT_R + R.TOUCH or dist > R.WAVE_R then
		return nil
	end
	local left = (dist - R.HIT_R) / R.WAVE_SPEED - since
	return left > 0 and left or nil
end

-- Кольцо волны прошло под героем между секундами t0 и t1; dist — от места удара, up — высота ног над полом
function R.onWave(dist, up, t0, t1)
	if up > R.WAVE_JUMP or dist > R.WAVE_R then
		return false
	end
	return dist >= R.wave(t0) - R.WAVE_HALF and dist <= R.wave(t1) + R.WAVE_HALF
end

-- Сколько ждать прыжка героя с таким пингом
function R.jumpLate(ping)
	return math.min(R.JUMP_LATE_MAX, R.JUMP_LATE + ping)
end

-- Куда лить: { x, z } в осях робота. dist — до героя прямо спереди. Первая лужа под ним, остальные рядом: между ними можно уйти
function R.pools(dist, fury, turn)
	local d = math.clamp(dist, R.POOL_MIN, R.POOL_MAX)
	local side = turn % 2 == 0 and 1 or -1
	local out = { { 0, -d }, { side * 11, -d + 3 }, { -side * 7, -d - 9 } }
	if fury then
		table.insert(out, { -side * 13, -d + 1 })
		table.insert(out, { side * 8, -d - 11 })
	end
	return out
end

function R.inPool(dx, dz, up)
	return up <= R.WAVE_JUMP and dx * dx + dz * dz <= (R.POOL_R + R.TOUCH * 0.3) ^ 2
end

return R
