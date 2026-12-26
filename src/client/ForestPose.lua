-- ModuleScript "ForestPose" -> StarterPlayerScripts.Client
-- Движения лагерного голема (лесной страж). Клипы поставлены в Blender (ForestClips, tools/hdcloud/golem_motion.py), здесь
-- они накладываются друг на друга: стойка, шаг, замах, удар, усталость. Зовёт CreepLife.
-- Стопы на ходу ставит GiantPose.move: они стоят на месте в мире и не скользят, а клип шага даёт подъём и перекат.
-- В ударе и броске стопа держится там, где стояла, клип добавляет к ней свой сдвиг. Колено считается от стопы.

local Giant = require(script.Parent:WaitForChild("GiantPose"))
local Clips = require(script.Parent:WaitForChild("ForestClips"))

local V3, abs, sin, cos, max, min, clamp = Vector3.new, math.abs, math.sin, math.cos, math.max, math.min, math.clamp
local AT, UP = Giant.skeleton("forest").at, Giant.skeleton("forest").up
local BONES = { "Chest", "Head", "Jaw", "ArmL", "ForeL", "HandL", "ArmR", "ForeR", "HandR" } -- порядок углов в кадре после Body
local FOOT = { L = 6 + #BONES * 3, R = 10 + #BONES * 3 }
local SIZE = FOOT.R + 4
local CHEST, HEAD, JAW = 6, 9, 12 -- столько чисел перед углами кости
local FLOOR = -5.4 -- подошва в покое от центра тела
local SOLE, TOE, HEEL = AT.FootL.Y - FLOOR, 1.15, -1.0 -- высота щиколотки, носок и пятка перед ней: те же, что в golem_motion.py
local MOVES = { slam = { "SlamWindup", "Slam" }, throw = { "ThrowWindup", "Throw" } }
local HURT = 0.35
local RISE = 0.45 -- за столько до конца усталости начинает вставать: к первому шагу кулаки уже подняты
local PALM = V3(AT.HandR.X, AT.HandR.Y - 3, AT.HandR.Z) -- середина валуна: за концом правого кулака

local Forest = {}

local function smooth(x)
	x = clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

-- row = смесь row и кадра клипа. t — секунды (у замаха доля), w — вес клипа. feet — как брать стопы: доля их сдвига
local function lay(row, name, t, w, feet)
	if w <= 0 then
		return
	end
	local clip = Clips[name]
	local n = #clip.frames
	local at = clip.loop and (t / clip.len % 1) * n or clamp(t / clip.len, 0, 1) * (n - 1)
	local i = math.floor(at)
	local k = at - i
	local a, b = clip.frames[i % n + 1], clip.frames[clip.loop and (i + 1) % n + 1 or min(i + 2, n)]
	for c = 1, FOOT.L do
		row[c] += (a[c] + (b[c] - a[c]) * k - row[c]) * w
	end
	for c = FOOT.L + 1, feet and SIZE or 0 do
		row[c] += (a[c] + (b[c] - a[c]) * k) * w * feet
	end
end

local function toward(st, name, on, dt, rise, fall)
	local w = st.weights[name] or 0
	w = on and min(1, w + dt * rise) or max(0, w - dt * fall)
	st.weights[name] = w
	return smooth(w)
end

-- Поза кадра: st.row. look — куда повернуть голову к герою (nil — героя рядом нет)
function Forest.pose(st, now, srv, dt, look)
	local m, row = st.model, st.row
	if not row then
		row = table.create(SIZE, 0)
		st.row, st.weights, st.blow, st.swing = row, {}, {}, {}
	end
	for c = FOOT.L + 1, SIZE do
		row[c] = 0
	end
	local function time(name)
		local v = m:GetAttribute(name)
		return type(v) == "number" and v or nil
	end
	local move = MOVES[m:GetAttribute("Move")]
	local wAt, sAt = time("WindupAt"), time("StrikeAt")
	local swing, blow = st.swing, st.blow -- замах и удар, которые сейчас видны: доигрывают и после отмены
	if wAt and move then
		swing.clip, swing.t = move[1], (srv - wAt) / max(0.2, time("WindupLen") or 1)
	end
	if sAt and move and sAt ~= blow.at and srv - sAt < 0.6 then
		blow.clip, blow.at = move[2], sAt
	end
	local since = blow.at and srv - blow.at or math.huge
	local striking = blow.clip ~= nil and since < Clips[blow.clip].len
	local tired = (time("ExposedUntil") or 0) - RISE > srv
	local stunned = (time("StunUntil") or 0) > srv

	-- стойка и шаг
	lay(row, "Idle", now + st.seed, 1)
	lay(row, "Guard", now + st.seed, toward(st, "guard", look and not wAt and not striking and not tired and not stunned, dt, 3, 3))
	local gait = st.gait
	local go = gait.go
	lay(row, "Walk", st.phase * Clips.Walk.len, go)
	if go > 0 then
		local clip = table.create(SIZE, 0)
		lay(clip, "Walk", st.phase * Clips.Walk.len, 1, 1)
		local ahead = clamp(-gait.v.Z / max(gait.v.Magnitude, 1), 0, 1) -- пятится и идёт боком на полной стопе
		for i, lr in ipairs({ "L", "R" }) do
			local c = FOOT[lr]
			local f = gait.foot[i]
			row[c + 2] = f.y + (clip[c + 2] - f.y) * go
			row[c + 4] = clip[c + 4] * go * ahead
		end
	else
		row[FOOT.L + 2], row[FOOT.R + 2] = gait.foot[1].y, gait.foot[2].y
	end
	-- голова следит за героем
	st.look += (clamp(look or 0, -0.8, 0.8) - st.look) * min(1, dt * 3)

	-- поверх: устал, оглушён, замах, удар
	local kTired = toward(st, "tired", tired and (striking or blow.clip ~= nil or since > 1), dt, striking and 1.4 or 4, 2.2)
	-- герой подошёл уже после удара: своего удара (blow) нет, а дышать голем должен
	local rest = blow.at and since or sAt and srv - sAt or 0
	lay(row, "Tired", max(0, rest - Clips.Slam.len), kTired, 1)
	local kStun = toward(st, "stun", stunned, dt, 7, 4)
	lay(row, "Stun", now, kStun, 1)
	local kSwing = toward(st, "swing", wAt ~= nil and move ~= nil, dt, 9, 5)
	if swing.clip then
		lay(row, swing.clip, swing.t, kSwing, 1)
	end
	local kBlow = toward(st, "blow", striking, dt, 40, tired and 3 or 5)
	if blow.clip then
		lay(row, blow.clip, since, kBlow, 1)
	end
	local free = (1 - kSwing) * (1 - kBlow) * (1 - kTired) * (1 - kStun)
	row[HEAD + 2] += st.look * free * (1 - 0.4 * go)

	-- вздрогнул от удара
	local hAt = time("HurtAt")
	local age = hAt and srv - hAt or HURT
	if age >= 0 and age < HURT then
		local k = (age < 0.06 and smooth(age / 0.06) or 1 - smooth((age - 0.06) / (HURT - 0.06))) * (1 - 0.6 * kTired)
		local side = st.seed % 2 < 1 and 1 or -1
		row[3] += 0.4 * k
		row[4] += 0.08 * k
		row[CHEST + 1] += 0.16 * k
		row[CHEST + 2] += 0.24 * side * k
		row[HEAD + 1] += 0.2 * k
		row[HEAD + 2] += 0.3 * side * k
		row[JAW + 1] = min(row[JAW + 1], -0.4 * k)
	end
end

-- Гибель: оседает на колени и падает ничком. since — секунды от гибели
function Forest.die(st, since)
	if not st.row then
		st.row = table.create(SIZE, 0)
	end
	st.deadFrom = st.deadFrom or table.clone(st.row)
	table.move(st.deadFrom, 1, SIZE, 1, st.row)
	local w = smooth(since / 0.12)
	for c = FOOT.L + 1, SIZE do
		st.row[c] *= 1 - w
	end
	lay(st.row, "Death", max(0, since), w, 1)
end

-- Тело кадра до посадки на землю
function Forest.body(st)
	local r = st.row
	return CFrame.new(r[1], r[2], r[3]) * CFrame.Angles(r[4], r[5], r[6])
end

-- Стопа перекатывается через носок (p < 0) или пятку: насколько сдвигается щиколотка
local function roll(p)
	local y, z = -SOLE, p < 0 and -TOE or -HEEL
	return V3(0, y - (cos(p) * y - sin(p) * z), z - (sin(p) * y + cos(p) * z))
end

-- Повороты костей. body — место тела в осях корня; ground(нога) — земля под стопой относительно подошвы в покое и её
-- наклоны вперёд и вбок. set(имя, поворот от старшей кости, место кости относительно туловища). Возвращает тело: оно
-- приседает, если нога не достаёт до земли
function Forest.solve(st, body, ground, set)
	local r = st.row
	local ankles = {}
	for i, lr in ipairs({ "L", "R" }) do
		local c, f = FOOT[lr], st.gait.foot[i]
		local g, pitch, bank = ground("Leg" .. lr)
		local rest, p = AT["Foot" .. lr], r[c + 4]
		local slope = CFrame.Angles(pitch, 0, bank)
		local sole = V3(rest.X + f.off.X + r[c + 1], FLOOR + g + r[c + 2], rest.Z + f.off.Z + r[c + 3])
		ankles[lr] = CFrame.new(sole + slope * (V3(0, SOLE, 0) + roll(p))) * slope * CFrame.Angles(p, 0, 0)
	end
	local thigh, shin = (AT.ShinL - AT.LegL).Magnitude, (AT.FootL - AT.ShinL).Magnitude
	local reach = (thigh + shin) * 0.995
	local drop = 0
	for lr, ankle in pairs(ankles) do
		local d = body * AT["Leg" .. lr] - ankle.Position
		drop = max(drop, d.Y - math.sqrt(max(0.5, reach * reach - d.X * d.X - d.Z * d.Z)))
	end
	body = CFrame.new(0, -min(drop, 2), 0) * body

	local whole = { Body = CFrame.identity }
	local function put(name, turn)
		local pivot = CFrame.new(AT[name])
		whole[name] = whole[UP[name]] * pivot * turn * pivot:Inverse()
		set(name, turn, whole[name])
	end
	for i, name in ipairs(BONES) do
		local c = 3 + i * 3
		put(name, CFrame.Angles(r[c + 1], r[c + 2], r[c + 3]))
	end
	local X = V3(1, 0, 0)
	for lr, side in pairs({ L = -1, R = 1 }) do
		local hip, knee, foot = AT["Leg" .. lr], AT["Shin" .. lr], AT["Foot" .. lr]
		local ankle = body:Inverse() * ankles[lr]
		local d = ankle.Position - hip
		local far = clamp(d.Magnitude, abs(thigh - shin) + 0.3, reach)
		local dir = d.Unit
		local pole = V3(side * 0.18, 0, -1) -- колено вперёд и чуть наружу
		pole -= dir * pole:Dot(dir)
		pole = pole.Magnitude > 0.05 and pole.Unit or V3(0, 1, 0)
		local open = math.acos(clamp((thigh * thigh + far * far - shin * shin) / (2 * thigh * far), -1, 1))
		local up = (dir * cos(open) + pole * sin(open)) * thigh
		local low = dir * far - up
		local axis = pole:Cross(dir) * -1 -- ось сустава: вправо
		if axis:Dot(X) < 0 then
			axis = -axis
		end
		local a = Giant.frameOf(up, axis) * Giant.frameOf(knee - hip, X):Inverse()
		local b = Giant.frameOf(low, axis) * Giant.frameOf(foot - knee, X):Inverse()
		put("Leg" .. lr, a)
		put("Shin" .. lr, a:Inverse() * b)
		put("Foot" .. lr, b:Inverse() * ankle.Rotation)
	end
	st.palm = body * whole.HandR * PALM
	return body
end

-- Где в мире валун, который голем держит в правой руке; nil — позы ещё не было
function Forest.hold(st)
	return st.palm and st.view * st.palm
end

return Forest
