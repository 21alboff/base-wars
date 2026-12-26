-- ModuleScript "CityRules" -> ReplicatedStorage.Shared
-- Бой с ходячим городом, арка IX: выбор приёма и форма опасных зон. Без Roblox-сервисов, проверяет tests/cityfight.py.
-- Числа урона и темпа — в TrialRules.Monsters.City, поведение на сервере — Server.Trials.City, картинка — CityFx.
--
--   кулак    — красный круг, потом кулак вязнет в песке: время бить;
--   топот    — круг под ногой и кольцо волны: перепрыгнуть или стоять в одном из трёх разрывов;
--   луч      — маяк ведёт лучом справа налево: бежать по ходу луча или за спину;
--   взлёт    — на FLY_AT здоровья: в воздухе неуязвим, VOLLEYS залпов ракет по красным кругам. У каждого героя рядом есть
--              место без кругов. Сбили обоих наводчиков — последнего залпа нет. Потом посадка и перегрев: урон по нему выше;
--   ярость   — с последнего взлёта: купол треснул, отдых короче, ракет больше, после топота сразу кулак.
-- Углы в градусах от взгляда города, вправо от него — плюс. Секунды клипов — те же, что в BossClipData/city.

local R = {}

R.TOUCH = 0.9 -- насколько тело героя шире точки
R.FLY_AT = { 0.7, 0.35 } -- второй взлёт — уже в ярости

R.FIST_X, R.FIST_Z, R.FIST_R = 2.7, -7.8, 5.5 -- куда приходит кулак, в осях города
R.FIST_TURN = math.deg(math.atan2(R.FIST_X, -R.FIST_Z)) -- на столько он отворачивается, чтобы кулак пришёл в героя

R.FOOT_X, R.FOOT_Z, R.FOOT_R = -2.9, -1.6, 6
R.WAVE_SPEED, R.WAVE_R, R.WAVE_HALF = 16, 30, 0.7
R.WAVE_JUMP = 1.2 -- ноги выше — волна прошла под героем
-- Сервер видит прыжок позже игрока: пинг, сглаживание чужого движения и свой шаг 0,1 с. Столько ждём, прежде чем ударить кольцом
R.JUMP_LATE, R.JUMP_LATE_MAX = 0.35, 0.6
R.GAPS, R.GAP_HALF = 3, 16

R.BEAM_R, R.BEAM_W = 36, 2.4 -- длина и ширина полосы на песке: бьёт ровно там, где светит
R.BEAM_FROM, R.BEAM_TO, R.BEAM_TIME = 70, -70, 2.5

R.TAKEOFF, R.LEAVE = 2, 0.75 -- клип взлёта и когда ноги оторвались
R.VOLLEYS, R.VOLLEY = 4, 2.3
R.ROCKET_R, R.ROCKET_WARN = 5, 1.6
R.ROCKETS, R.ROCKETS_FURY, R.ROCKETS_MAX = 8, 11, 15
R.SAFE_NEAR, R.SAFE_FAR, R.SAFE_R = 7, 12, 2.5 -- свободное место: не дальше и какого радиуса
R.SHOTS = { 0.32, 0.48, 0.63, 0.78 } -- когда в клипе залпа стреляет каждая труба
R.LAND, R.LAND_HIT, R.LAND_WARN, R.LAND_R = 1.4, 0.55, 1.05, 9 -- круг посадки виден ещё за LAND_WARN до неё, всего 1,6 с
R.OVERHEAT, R.GETUP = 4, 1.2
R.UP, R.CLIP_UP = 8, 14 -- на столько стадов взлетает; в клипах из Blender выше, лишнее снимает CityFx
-- В воздухе отлетает от героя к краю арены: прямо над головой его не видно. К посадке возвращается туда, откуда взлетел
R.AWAY, R.AWAY_EDGE = 28, 37 -- не дальше от места взлёта и от середины арены
R.AWAY_FROM, R.AWAY_TIME, R.BACK_TIME = 0.75, 2, 1.7

R.DRONES, R.DRONE_HITS = 2, 2
R.DRONE_Y, R.DRONE_R, R.DRONE_TURN = 4, 12, 0.45 -- высота, радиус круга и рад/с: пешком догнать легко

R.NEAR, R.FAR = 13, 30

local function angle(x, z)
	return math.deg(math.atan2(x, -z))
end

-- Чем бить. dist — до героя, n — который это приём с начала боя, last — прошлый. nil — далеко, надо подойти
function R.pick(dist, n, last)
	if dist > R.FAR then
		return nil
	end
	local list = dist <= R.NEAR and { "punch", "stomp", "beam" } or { "beam", "stomp" }
	local move = list[(n - 1) % #list + 1]
	return move ~= last and move or list[n % #list + 1]
end

function R.wave(t)
	return R.FOOT_R + R.WAVE_SPEED * t
end

-- Направление от места удара попало в разрыв кольца. turn — куда смотрит первый разрыв, градусы
function R.inGap(dx, dz, turn)
	local step = 360 / R.GAPS
	local a = (angle(dx, dz) - turn + step / 2) % step - step / 2
	return math.abs(a) <= R.GAP_HALF
end

-- Кольцо прошло под героем между секундами t0 и t1; dx, dz — от места удара, up — высота ног над полом
function R.onWave(dx, dz, up, turn, t0, t1)
	local dist = math.sqrt(dx * dx + dz * dz)
	if up > R.WAVE_JUMP or dist > R.WAVE_R or R.inGap(dx, dz, turn) then
		return false
	end
	return dist >= R.wave(t0) - R.WAVE_HALF and dist <= R.wave(t1) + R.WAVE_HALF
end

-- Сколько ждать прыжка героя с таким пингом
function R.jumpLate(ping)
	return math.min(R.JUMP_LATE_MAX, R.JUMP_LATE + ping)
end

-- Куда светит луч через t секунд после начала. nil — луча уже нет
function R.beamAngle(t)
	if t < 0 or t > R.BEAM_TIME then
		return nil
	end
	return R.BEAM_FROM + (R.BEAM_TO - R.BEAM_FROM) * t / R.BEAM_TIME
end

function R.inBeam(x, z, t0, t1)
	local d = math.sqrt(x * x + z * z)
	if t1 < 0 or t0 > R.BEAM_TIME or d > R.BEAM_R + R.TOUCH then
		return false
	end
	local half = math.deg(math.atan2(R.BEAM_W / 2 + R.TOUCH * 0.3, math.max(d, 1)))
	local a = angle(x, z)
	return a <= R.beamAngle(math.clamp(t0, 0, R.BEAM_TIME)) + half and a >= R.beamAngle(math.clamp(t1, 0, R.BEAM_TIME)) - half
end

function R.inCircle(dx, dz, radius)
	return dx * dx + dz * dz <= (radius + R.TOUCH * 0.3) ^ 2
end

-- Залп: круги { x, z } и свободные места { x, z }. heroes — { x, z } от середины арены, rand() — от 0 до 1, limit — радиус арены.
-- Сначала для каждого героя выбирается место, куда он дойдёт, и только потом ставятся круги: первый под самим героем
function R.volley(heroes, fury, limit, rand)
	local safe, spots = {}, {}
	local function away(x, z, list, gap)
		for _, p in ipairs(list) do
			if (p[1] - x) ^ 2 + (p[2] - z) ^ 2 < gap * gap then
				return false
			end
		end
		return x * x + z * z <= limit * limit
	end
	for i, h in ipairs(heroes) do
		local a, d = rand() * 2 * math.pi, R.SAFE_NEAR + (R.SAFE_FAR - R.SAFE_NEAR) * rand()
		for try = 0, 11 do -- у стены поворачиваем, пока место не окажется на песке
			local x, z = h[1] + math.cos(a + try * 0.5236) * d, h[2] + math.sin(a + try * 0.5236) * d
			if x * x + z * z <= limit * limit then
				safe[i] = { x, z }
				break
			end
		end
		safe[i] = safe[i] or { h[1], h[2] }
	end
	local count = math.min(R.ROCKETS_MAX, (fury and R.ROCKETS_FURY or R.ROCKETS) + 2 * math.max(0, #heroes - 1))
	local clear = R.ROCKET_R + R.SAFE_R
	for _, h in ipairs(heroes) do
		if away(h[1], h[2], safe, clear - 0.6) and away(h[1], h[2], spots, R.ROCKET_R * 0.8) and #spots < count then
			table.insert(spots, { h[1], h[2] })
		end
	end
	for _ = 1, 160 do
		if #spots >= count or #heroes == 0 then
			break
		end
		local h = heroes[#spots % #heroes + 1]
		local a, d = rand() * 2 * math.pi, 5 + 21 * rand()
		local x, z = h[1] + math.cos(a) * d, h[2] + math.sin(a) * d
		if away(x, z, safe, clear) and away(x, z, spots, R.ROCKET_R * 1.7) then
			table.insert(spots, { x, z })
		end
	end
	return spots, safe
end

-- Куда отлететь: bx, bz — место взлёта, hx, hz — герой, от середины арены. Прочь от героя, у стены — вдоль неё
function R.away(bx, bz, hx, hz)
	local dx, dz = bx - hx, bz - hz
	local turn = dx * dx + dz * dz > 0.01 and math.atan2(dz, dx) or math.atan2(-bz, -bx)
	local best, x1, z1 = -math.huge, bx, bz
	for i = -5, 5 do
		local ux, uz = math.cos(turn + i * math.rad(15)), math.sin(turn + i * math.rad(15))
		local along = bx * ux + bz * uz
		local room = along * along - bx * bx - bz * bz + R.AWAY_EDGE ^ 2 -- сколько до края по этому лучу
		local len = room > 0 and math.clamp(math.sqrt(room) - along, 0, R.AWAY) or 0
		local x, z = bx + ux * len, bz + uz * len
		local score = math.sqrt((x - hx) ^ 2 + (z - hz) ^ 2) - math.abs(i) * 0.8
		if score > best then
			best, x1, z1 = score, x, z
		end
	end
	return x1, z1
end

-- Место наводчика от середины арены через t секунд после взлёта: вбок, высота, вглубь
function R.drone(i, t)
	local a = (i - 1) * 2 * math.pi / R.DRONES + t * R.DRONE_TURN
	return math.cos(a) * R.DRONE_R, R.DRONE_Y + 0.5 * math.sin(t * 2.1 + i), math.sin(a) * R.DRONE_R
end

-- Что показывать, пока город летает, садится и остывает: клип и его секунда. takeOff, down — сколько секунд назад это началось (nil — не было)
function R.flight(takeOff, down)
	if not takeOff then
		return nil
	elseif not down or down < 0 then
		if takeOff < R.TAKEOFF then
			return "TakeOff", takeOff
		end
		return "FlyVolley", (takeOff - R.TAKEOFF) % R.VOLLEY
	elseif down < R.LAND then
		return "Land", down
	elseif down < R.LAND + R.OVERHEAT then
		return "Overheat", down - R.LAND
	elseif down < R.LAND + R.OVERHEAT + R.GETUP then
		return "GetUp", down - R.LAND - R.OVERHEAT
	end
	return nil
end

return R
