-- ModuleScript "PaladinRules" -> ReplicatedStorage.Shared
-- Бой с паладином тьмы, девятая арка: выбор приёма, когда что бьёт и форма опасных зон. Без Roblox-сервисов, проверяет
-- tests/paladin.py. Числа урона — в TrialRules.Monsters.Paladin, поведение на сервере — Server.Trials.Paladin, свет,
-- лучи и полёт молота у игрока рисует PaladinFx по этим же формулам. Приёмы одобрил ilias по ролику 28.12.2026.
--
-- Приём — это один клип целиком; секунды ниже отмерены от его начала.
--   серия     — два взмаха перед собой (веер стоит с самого начала), третий удар сверху: круг поворачивается за героем,
--               за SLAM_LOCK секунд до удара замирает. После него босс открыт;
--   бросок    — молот летит по полосе до REACH стадов и возвращается той же дорогой: бьёт дважды, а паладин стоит без оружия;
--   затмение  — темнеет, на песке остаются круги света: кто не встал в круг, того бьёт;
--   лучи      — молот воткнут в песок, четыре тёмных луча медленно кружат: ходить между ними и бить;
--   молитва   — один раз, на PRAY_AT здоровья: встаёт на колено. Сняли PRAY_BREAK здоровья — оглушён, не успели — вспышка
--               и дальше быстрее (FURY).
-- Перед −Z, правый бок +X, меры в стадах.

local P = {}

P.TOUCH = 0.7 -- насколько тело героя шире точки
P.CLIP = { combo = "Combo", throw = "Throw", eclipse = "Eclipse", rays = "Rays", kneel = "PrayIn", pray = "Pray", broken = "PrayBreak", burst = "PrayDone" }
P.LEN = { combo = 4.6, throw = 4.2, eclipse = 5.4, rays = 7.9, broken = 3.4, burst = 2.1 }

P.SWINGS, P.SWING_R, P.SWING_HALF = { 1.33, 2.10 }, 15, 70 -- когда бьёт, радиус веера и половина угла
P.SLAM_SHOW, P.SLAM_LOCK, P.SLAM = 2.10, 2.50, 3.39 -- круг показан, замер, удар
P.SLAM_X, P.SLAM_Z, P.SLAM_R = 0.4, -9.5, 7.5
P.TURN = math.rad(260) -- быстрее этого в секунду за героем не поворачивается

P.THROW_LOCK = 0.55 -- до этой секунды полоса идёт за героем
P.THROW, P.FAR_FROM, P.FAR_TO, P.CATCH = 1.46, 2.26, 2.56, 3.34 -- вылетел, долетел, пошёл назад, пойман
P.REACH, P.THROW_HALF, P.HEAD = 46, 2.8, 4.5 -- длина полосы, половина ширины и сколько места занимает летящий молот
P.HAND = 6 -- отсюда молот вылетает
P.THROW_ROOM = 24 -- до стены ближе — не бросает

P.HOLY, P.HOLY_R, P.ECLIPSE = 3, 5.5, 4.40 -- сколько кругов света, радиус, когда удар
P.HOLY_NEAR, P.HOLY_FAR = 9, 16 -- первый круг на таком расстоянии от героя

P.BEAMS, P.BEAM_LEN, P.BEAM_HALF = 4, 54, 1.7
P.RAYS_FROM, P.RAYS_TO = 1.25, 7.3 -- лучи жгут
P.RAYS_SPEED, P.RAYS_TURN = 0.42, 0.5 -- рад/с и угол первого луча от взгляда
P.RAYS_AGAIN = 1 -- одного героя луч бьёт не чаще

P.PRAY_AT, P.PRAY_BREAK = 0.4, 0.035 -- доля здоровья, на которой молится, и сколько надо снять
P.KNEEL, P.PRAY = 1.1, 2.7 -- опускается на колено, молится
P.BURST, P.BURST_R = 0.62, 15
P.STUN = 3.4
P.FURY = 1.15 -- во столько раз быстрее после молитвы

P.NEAR, P.FAR = 13, 40

local NEAR_LIST = { "combo", "throw", "rays", "combo", "eclipse", "combo", "throw", "combo", "rays", "eclipse" }
local FAR_LIST = { "throw", "eclipse", "throw", "rays" }

-- Чем бить. dist — до героя, n — который это приём, last — прошлый, room — сколько места до стены за спиной героя.
-- nil — далеко, надо подойти
function P.pick(dist, n, last, room)
	if dist > P.FAR then
		return nil
	end
	local list = dist <= P.NEAR and NEAR_LIST or FAR_LIST
	for i = 0, #list - 1 do
		local move = list[(n - 1 + i) % #list + 1]
		if move ~= last and not (move == "throw" and room < P.THROW_ROOM) then
			return move
		end
	end
	return "combo"
end

function P.inSwing(x, z)
	local d = math.sqrt(x * x + z * z)
	return d <= P.SWING_R + P.TOUCH and d > 0.5 and math.abs(math.deg(math.atan2(x, -z))) <= P.SWING_HALF
end

function P.inSlam(x, z)
	return (x - P.SLAM_X) ^ 2 + (z - P.SLAM_Z) ^ 2 <= (P.SLAM_R + P.TOUCH * 0.5) ^ 2
end

-- Где молот на секунде t броска: сколько стадов от паладина. reach — докуда летит. nil — он в руке
function P.hammer(t, reach)
	if t < P.THROW or t > P.CATCH then
		return nil
	end
	local far = reach - P.HAND
	if t < P.FAR_FROM then
		return P.HAND + far * (1 - (1 - (t - P.THROW) / (P.FAR_FROM - P.THROW)) ^ 1.5)
	elseif t <= P.FAR_TO then
		return reach
	end
	return reach - far * ((t - P.FAR_TO) / (P.CATCH - P.FAR_TO)) ^ 1.5
end

-- Молот прошёл через точку между секундами t0 и t1
function P.onThrow(x, z, t0, t1, reach)
	if math.abs(x) > P.THROW_HALF + P.TOUCH then
		return false
	end
	local a, b = P.hammer(math.max(t0, P.THROW), reach), P.hammer(math.min(t1, P.CATCH), reach)
	if not a or not b then
		return false
	end
	return -z >= math.min(a, b) - P.HEAD and -z <= math.max(a, b) + P.HEAD
end

function P.inHoly(dx, dz)
	return dx * dx + dz * dz <= (P.HOLY_R + P.TOUCH * 0.5) ^ 2
end

-- Круги света. heroes — { x, z } от середины арены, rand() — от 0 до 1, limit — радиус арены. По кругу у каждого героя, не меньше HOLY
function P.holy(heroes, limit, rand)
	local list = {}
	local function free(x, z)
		for _, p in ipairs(list) do
			if (p[1] - x) ^ 2 + (p[2] - z) ^ 2 < (2 * P.HOLY_R + 3) ^ 2 then
				return false
			end
		end
		return x * x + z * z <= (limit - P.HOLY_R) ^ 2
	end
	for i = 1, math.max(P.HOLY, #heroes) do
		local h = heroes[(i - 1) % #heroes + 1]
		local near = i <= #heroes
		local a = rand() * 2 * math.pi
		for try = 0, 23 do
			local d = near and P.HOLY_NEAR + (P.HOLY_FAR - P.HOLY_NEAR) * rand() or 16 + 20 * rand()
			local x, z = h[1] + math.cos(a + try * 0.55) * d, h[2] + math.sin(a + try * 0.55) * d
			if free(x, z) then
				table.insert(list, { x, z })
				break
			end
		end
	end
	return list
end

-- Угол первого луча от взгляда паладина на секунде t; way — 1 или −1, куда кружат
function P.rays(t, way)
	return P.RAYS_TURN + way * P.RAYS_SPEED * math.max(0, t - P.RAYS_FROM)
end

-- Точка под одним из лучей на секунде t
function P.inRays(x, z, t, way, half)
	local a = P.rays(t, way)
	for i = 0, P.BEAMS - 1 do
		local b = a + i * 2 * math.pi / P.BEAMS
		local along, across = x * math.sin(b) - z * math.cos(b), x * math.cos(b) + z * math.sin(b)
		if along >= 0 and along <= P.BEAM_LEN and math.abs(across) <= (half or P.BEAM_HALF + P.TOUCH * 0.3) then
			return true
		end
	end
	return false
end

return P
