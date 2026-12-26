-- ModuleScript "GiantPose" -> StarterPlayerScripts.Client
-- Шаг и рев великанов: голема и тролля (просьба ilias 23.12: естественнее походка, сильнее топот).
-- Зовут CreepLife (бой и лагеря) и TrialBoss (выход на Арену). Поза — { сустав = { x, y, z, rx, ry, rz } }, оси как в CreepLife.
-- Коленей у великанов нет: стопа держится за место на земле, а нога ходит в бедре и немного уходит в тело.
-- Медленно великан шагает вразвалку: переносит вес, таз и плечи идут навстречу; быстро — бежит тяжёлыми прыжками.

local sin, cos, abs, max, min, clamp, pi = math.sin, math.cos, math.abs, math.max, math.min, math.clamp, math.pi
local V3 = Vector3.new

local Giant = {}

-- бедро: в сторону и вниз от центра тела; носок и пятка стопы
local HIP = { golem = { 1.25, -2 }, troll = { 1, -1.8 }, forest = { 1.66, -2.07 } }
local TOE, HEEL = 1.3, 1.0

-- Точки сгиба подробной модели при scale 1: те же, что ставит tools/hdcloud/creep_sculpt.py. У старой модели
-- из них есть только голова, руки и ноги: тогда рука ходит от плеча целиком, а лицо не двигается.
local function skeleton(hip, at, up, elbow, wrist, fingers, thumb)
	at.LegL, at.LegR, up.LegL, up.LegR = V3(-hip[1], hip[2], 0), V3(hip[1], hip[2], 0), "Body", "Body"
	for lr, side in pairs({ L = -1, R = 1 }) do
		local function put(name, over, p)
			at[name .. lr], up[name .. lr] = V3(side * p[1], p[2], p[3]), over == "Body" and over or over .. lr
		end
		put("Arm", "Body", at.Arm)
		put("Fore", "Arm", elbow)
		put("Hand", "Fore", wrist)
		put("Thumb", "Hand", thumb)
		for name, f in pairs(fingers) do
			put(name, f[2], f[1])
		end
		if at.Eye then
			for _, name in ipairs({ "Eye", "LidU", "LidD" }) do
				at[name .. lr], up[name .. lr] = V3(side * at.Eye[1], at.Eye[2], at.Eye[3]), "Head"
			end
			at["Brow" .. lr], up["Brow" .. lr] = V3(side * at.Eye[1], 3.36, -1.6), "Head"
		end
	end
	at.Arm, at.Eye = nil, nil
	return { at = at, up = up }
end
local FZ = { -1.02, -0.47, 0.08 }
local PALM = {}
for i, z in ipairs(FZ) do
	PALM["F" .. i], PALM["T" .. i] = { { 3.44, -2.96, z }, "Hand" }, { { 3.33, -3.46, z }, "F" .. i }
end
local BONES = {
	golem = skeleton(HIP.golem, { Head = V3(0, 2.2, -0.3), Arm = { 3.3, 1.7, 0 }, Jaw = V3(0, 2.55, -0.85), Brow = V3(0, 3.32, -1.35) },
		{ Head = "Body", Jaw = "Head", Brow = "Head" }, { 3.8, -0.35, -0.05 }, { 4, -2.35, -0.3 },
		{ Fing = { { 4, -3.3, -0.35 }, "Hand" } }, { 3.35, -2.65, -1.05 }),
	troll = skeleton(HIP.troll, { Head = V3(0, 2, -0.5), Arm = { 2.6, 1.5, 0 }, Eye = { 0.46, 3.05, -1.66 }, Jaw = V3(0, 2.42, -0.55), Club = V3(2.8, -3.06, -0.47) },
		{ Head = "Body", Jaw = "Head", Club = "HandR" }, { 3.2, -0.55, -0.05 }, { 3.45, -1.95, -0.38 }, PALM, { 3.32, -2.36, -1.08 }),
}
-- Лагерный голем: точки из tools/hdcloud/golem_rig.py. Есть поясница и колени, движения ведёт ForestPose
do
	local at, up = { Chest = V3(0, -0.82, 0), Head = V3(0, 1.78, -0.68), Jaw = V3(0, 2, -0.86) }, { Chest = "Body", Head = "Chest", Jaw = "Head" }
	for name, b in pairs({
		Arm = { "Chest", 2.91, 1.72, 0.36 }, Fore = { "Arm", 3.28, -0.2, 0.16 }, Hand = { "Fore", 4.06, -2.57, 0 },
		Leg = { "Body", 1.25, -2.07, 0 }, Shin = { "Leg", 1.56, -3.42, 0 }, Foot = { "Shin", 1.66, -4.76, 0.1 },
	}) do
		for lr, side in pairs({ L = -1, R = 1 }) do
			at[name .. lr], up[name .. lr] = V3(side * b[2], b[3], b[4]), (b[1] == "Chest" or b[1] == "Body") and b[1] or b[1] .. lr
		end
	end
	BONES.forest = { at = at, up = up }
end
local BASE = { Head = true, ArmL = true, ArmR = true, LegL = true, LegR = true }

function Giant.skeleton(kind)
	return BONES[kind]
end

-- Кости сверх суставов: есть только у новой модели
function Giant.extra(kind)
	local out = {}
	for name in pairs(BONES[kind].at) do
		out[name] = not BASE[name] or nil
	end
	return out
end

-- Чем управляет поза: у каждого имени шесть чисел. Curl — кулак: сжатие пальцев и большого (0..1), разведение, волна, её фаза, указательный;
-- Face — веки (0 как в покое, 1 закрыты), брови вверх, хмурость, разница бровей, взгляд вбок и вверх;
-- Jaw — на сколько открыта пасть
local NAMES = { "Body", "Head", "ArmL", "ArmR", "LegL", "LegR", "ForeL", "ForeR", "HandL", "HandR", "CurlL", "CurlR", "Jaw", "Face" }
Giant.NAMES = NAMES

-- Лицо, кулаки и дубина из позы p → повороты костей. set(имя, поворот)
function Giant.fine(kind, p, set)
	set("Jaw", CFrame.Angles(-p.Jaw[4], p.Jaw[5], 0))
	local f = p.Face
	local shut, up, frown, odd = f[1], f[2], f[3], f[4]
	if kind == "golem" then
		set("Brow", CFrame.new(odd * 0.1, up * 0.2 - max(shut * 0.42, frown * 0.07), -0.04 * max(shut, frown)) * CFrame.Angles(0, 0, odd * 0.2))
	end
	for lr, side in pairs({ L = -1, R = 1 }) do
		local c = p["Curl" .. lr]
		local hook, thumb, fan = clamp(c[1], -0.15, 1.15), clamp(c[2], -0.3, 1), c[3]
		set("Thumb" .. lr, CFrame.Angles(0, 0, -side * 0.75 * thumb))
		if kind == "golem" then
			set("Fing" .. lr, CFrame.Angles(0, 0, -side * 1.45 * hook))
			continue
		end
		for i = 1, 3 do -- пальцы сгибаются волной: мизинец раньше указательного
			local h = clamp(hook + c[4] * sin(c[5] + i * 1.1) + (i == 1 and c[6] or 0), -0.2, 1.15)
			set("F" .. i .. lr, CFrame.Angles((2 - i) * 0.22 * fan, 0, 0) * CFrame.Angles(0, 0, -side * 1.12 * h))
			set("T" .. i .. lr, CFrame.Angles(0, 0, -side * 1.3 * max(0, h)))
		end
		local own = up + odd * side
		set("LidU" .. lr, CFrame.Angles(max(0, own) * 0.55 * (1 - clamp(shut, 0, 1)) - clamp(shut, 0, 1) ^ 1.7 * 0.72, 0, 0))
		set("LidD" .. lr, CFrame.Angles(clamp(shut, 0, 1) * 0.12, 0, 0))
		set("Brow" .. lr, CFrame.new(0, own * 0.2 - frown * 0.1 - shut * 0.03, -0.03 * frown) * CFrame.Angles(0, 0, side * (own * 0.22 - frown * 0.3)))
		set("Eye" .. lr, CFrame.Angles(f[6], f[5], 0))
	end
end

-- Как держит кисти, когда ничем не занят: тролль сжимает дубину, у голема кулаки полусогнуты
function Giant.grip(kind, p)
	if kind == "troll" then
		p.CurlR[1] += 0.95
		p.CurlR[2] += 0.9
		p.CurlL[1] += 0.18
	else
		p.CurlL[1] += 0.3
		p.CurlR[1] += 0.3
	end
	p.ForeL[4] += 0.22
	p.ForeR[4] += 0.16
	p.ArmL[4] -= 0.08
	p.ArmR[4] -= 0.05
end

-- Спящий: глаза закрыты, пальцы на дубине, пасть чуть открыта. set как у Giant.fine
function Giant.asleep(kind, set)
	local p = {}
	for _, name in ipairs(NAMES) do
		p[name] = { 0, 0, 0, 0, 0, 0 }
	end
	Giant.grip(kind, p)
	p.Face[1], p.Jaw[4] = 1, 0.12
	Giant.fine(kind, p, set)
end

------------------------------------------------------------------
-- Кисть в заданном месте: плечо, локоть и запястье считаются от неё
------------------------------------------------------------------
local function frameOf(dir, axis) -- поворот, у которого вниз — dir, а вбок — axis
	local y = -dir.Unit
	local x = axis - y * axis:Dot(y)
	x = x.Magnitude > 1e-3 and x.Unit or V3(0, 0, -1):Cross(y).Unit
	return CFrame.fromMatrix(V3(0, 0, 0), x, y, x:Cross(y))
end
Giant.frameOf = frameOf
-- goal: x, y, z запястья в осях тела при scale 1, куда смотрят пальцы (4–6) и ладонь (7–9), вес (10).
-- turns помнит прошлый разворот кисти: без этого предплечье, дойдя до пол-оборота, перескакивает в другую сторону
local function reach(kind, scale, lr, goal, moves, turns)
	local w = goal and clamp(goal[10], 0, 1) or 0
	if w <= 0 then
		turns[lr] = nil
		return
	end
	local at, side = BONES[kind].at, lr == "L" and -1 or 1
	local shoulder, elbow0, wrist0 = at["Arm" .. lr], at["Fore" .. lr], at["Hand" .. lr]
	local a, b = (elbow0 - shoulder).Magnitude, (wrist0 - elbow0).Magnitude
	local d = V3(goal[1], goal[2], goal[3]) - shoulder
	local far = clamp(d.Magnitude, abs(a - b) + 0.35, (a + b) * 0.999)
	local dir = d.Unit
	local pole = V3(side * 0.75, -0.55, 0.45) -- локоть наружу, вниз и назад
	pole -= dir * pole:Dot(dir)
	local open = math.acos(clamp((a * a + far * far - b * b) / (2 * a * far), -1, 1))
	local elbow = (dir * cos(open) + pole.Unit * sin(open)) * a
	local fore = dir * far - elbow
	local hinge = elbow:Cross(fore)
	hinge = hinge.Magnitude > 1e-3 and hinge.Unit or V3(1, 0, 0)
	local X = V3(1, 0, 0)
	local arm = frameOf(elbow, hinge) * frameOf(elbow0 - shoulder, X):Inverse()
	local low = frameOf(fore, hinge) * frameOf(wrist0 - elbow0, X):Inverse()
	local fingers, palm = V3(goal[4], goal[5], goal[6]), V3(goal[7], goal[8], goal[9])
	local hand = frameOf(fingers, palm * -side)
	-- кисть повёрнута вокруг предплечья: больше половины поворота берёт на себя само предплечье
	local own = low:Inverse() * hand
	local bone = (wrist0 - elbow0).Unit
	local p0 = X - bone * X:Dot(bone)
	local p1 = own * p0
	p1 -= bone * p1:Dot(bone)
	local was = turns[lr]
	local twist = p1.Magnitude > 0.2 and math.atan2(bone:Dot(p0:Cross(p1)), p0:Dot(p1)) or was or 0
	if was then
		twist += math.round((was - twist) / (2 * pi)) * 2 * pi
		twist = was + clamp(twist - was, -turns.step, turns.step) -- кисть от этого не сдвинется: остаток берёт запястье
	end
	turns[lr] = twist
	low = low * CFrame.fromAxisAngle(bone, twist * 0.6)
	moves["Arm" .. lr] = moves["Arm" .. lr]:Lerp(arm, w)
	moves["Fore" .. lr] = moves["Fore" .. lr]:Lerp(arm:Inverse() * low, w)
	moves["Hand" .. lr] = moves["Hand" .. lr]:Lerp(low:Inverse() * hand, w)
	return moves
end

-- Место кости в осях тела при scale 1, вместе со старшими
local function placeOf(kind, name, moves)
	if name == "Body" then
		return CFrame.identity
	end
	local sk = BONES[kind]
	local pivot = CFrame.new(sk.at[name])
	return placeOf(kind, sk.up[name], moves) * pivot * (moves[name] or CFrame.identity) * pivot:Inverse()
end

local function smooth(x)
	x = clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

local function zero(t)
	for _, name in ipairs(NAMES) do
		local v = t[name]
		for i = 1, 6 do
			v[i] = 0
		end
	end
end

-- st: kind (golem, troll или forest), height (центр тела над подошвой), phase, onStep(место, сила). cf — рамка корня.
-- Возвращает позу походки; живёт отдельно от сглаживания поз, чтобы стопа не ехала
function Giant.move(st, cf, dt)
	local g = st.gait
	if not g then
		g = { v = V3(0, 0, 0), yaw = 0, go = 0, was = cf, foot = { { off = V3(0, 0, 0) }, { off = V3(0, 0, 0) } } }
		for _, name in ipairs(NAMES) do
			g[name] = { 0, 0, 0, 0, 0, 0 }
		end
		st.gait = g
	end
	zero(g)
	dt = max(dt, 1e-3)
	local d = cf:VectorToObjectSpace(cf.Position - g.was.Position) / dt
	local look, was = cf.LookVector, g.was.LookVector
	local spin = math.atan2(was.X * look.Z - was.Z * look.X, was.X * look.X + was.Z * look.Z) / -dt
	g.was = cf
	if d.Magnitude > 70 or abs(spin) > 25 then -- перенесли разом
		d, spin = V3(0, 0, 0), 0
		for _, f in ipairs(g.foot) do
			f.plant, f.t, f.off = nil, nil, V3(0, 0, 0)
		end
	end
	local k = min(1, dt * 9)
	g.v = g.v:Lerp(V3(d.X, 0, d.Z), k)
	g.yaw += (spin - g.yaw) * k
	local speed = g.v.Magnitude + abs(g.yaw) * 1.6
	local moving = speed > (g.moving and 0.7 or 1.3)
	g.moving = moving
	g.go += ((moving and clamp(speed / 5, 0.35, 1) or 0) - g.go) * min(1, dt * 7)
	local run = clamp((speed - 10) / 6, 0, 1)
	local duty = 0.62 - 0.2 * run
	local len = 3.4 + 0.27 * min(speed, 10) + 0.55 * max(0, speed - 10) -- длина круга, два шага
	local cycle = len / max(speed, 1)
	if moving then
		st.phase = (st.phase + dt / cycle) % 1
	end
	local ph, hip = st.phase % 1, HIP[st.kind]
	local leg = st.height + hip[2] -- от бедра до подошвы

	-- тело
	local go = g.go
	local function wave(at)
		return cos((ph - at) * 2 * pi) * go
	end
	local B, H = g.Body, g.Head
	-- левая нога встаёт в 0, правая в 0,5; пока летит левая, вес на правой
	local up = 0.5 * (1 + duty) -- середина полёта левой
	B[2] = (cos((ph - duty / 2) * 4 * pi) * -(0.16 + 0.2 * run) - 0.18) * go
	B[1] = 0.28 * wave(up) * (1 - 0.5 * run)
	B[6] = 0.085 * wave(up)
	B[5] = -0.12 * wave(0)
	B[4] = -(0.05 + 0.11 * run) * go + 0.03 * cos(ph * 4 * pi) * go
	H[5] = 0.10 * wave(0)
	H[4] = 0.05 * cos((ph - 0.08) * 4 * pi) * go + 0.05 * run * go
	H[6] = -0.05 * wave(up)
	local arm = 0.42 + 0.35 * run
	g.ArmL[4], g.ArmR[4] = -arm * wave(0.06) + 0.12 * go, arm * wave(0.06) + 0.12 * go
	g.ArmL[6], g.ArmR[6] = -0.10 * go, 0.10 * go

	for i, f in ipairs(g.foot) do
		local side = i == 1 and -1 or 1
		local rest = V3(side * hip[1], 0, 0)
		local ground = g.v + V3(g.yaw * rest.Z, 0, -g.yaw * rest.X)
		local reach = ground * (cycle * duty / 2)
		if reach.Magnitude > leg * 0.72 then
			reach = reach.Unit * leg * 0.72
		end
		if f.plant then
			local at = cf:PointToObjectSpace(f.plant) - rest
			f.off = V3(at.X, 0, at.Z)
		end
		local function set(at)
			f.off, f.plant, f.from, f.t = at, cf:PointToWorldSpace(rest + at), nil, nil
		end
		local y = 0
		if moving then
			local u = (ph - (i == 1 and 0 or 0.5)) % 1
			if u < duty then
				if not f.plant or f.off.Magnitude > leg then
					set(reach * (1 - 2 * u / duty))
					if st.onStep then
						st.onStep(f.plant, clamp(speed / 14, 0.35, 1))
					end
				end
			else
				if f.plant or not f.from then
					f.from, f.plant = f.off, nil
				end
				f.t = nil
				local q = (u - duty) / (1 - duty)
				f.off = f.from:Lerp(reach, smooth(q * 1.05))
				y = sin(q ^ 0.75 * pi) * (0.75 + 0.45 * run) * min(1, speed / 4) -- нога поднимается и падает всем весом
			end
		else
			local other = g.foot[3 - i]
			if not f.plant and not f.t then
				f.from, f.t = f.off, f.from and 0.3 or 0.99
			elseif f.plant and f.off.Magnitude > 0.55 and not other.t then
				f.from, f.t, f.plant = f.off, 0, nil
			end
			if f.t then
				f.t = min(1, f.t + dt / 0.34)
				f.off = f.from:Lerp(ground * 0.1, smooth(f.t))
				y = sin(f.t * pi) * 0.5
				if f.t >= 1 then
					set(f.off)
				end
			end
		end
		f.y = y
	end
	return g
end

-- Повороты ног в бедре: как бы тело ни наклонилось и ни качнулось, стопа на своём месте, а нижняя её точка на полу.
-- body — место тела в осях корня; ground(имя ноги) — земля под ней относительно подошвы в покое
function Giant.legs(st, body, ground, set)
	local hip = HIP[st.kind]
	local leg = st.height + hip[2]
	local back = body.Rotation:Inverse()
	for i, name in ipairs({ "LegL", "LegR" }) do
		local f, x = st.gait.foot[i], (i == 1 and -1 or 1) * hip[1]
		local at = body * V3(x, hip[2], 0)
		local a = math.asin(clamp((at.Z - f.off.Z) / leg, -0.8, 0.8))
		local out = math.asin(clamp((x + f.off.X - at.X) / leg, -0.45, 0.45))
		local low = math.huge
		for _, z in ipairs({ -TOE, HEEL }) do
			low = min(low, -leg * cos(a) - z * sin(a))
		end
		local up = clamp(-st.height + ground(name) + f.y - at.Y - low, -0.5, 2.6)
		set(name, back * CFrame.new(0, up, 0) * CFrame.Angles(a, 0, 0) * CFrame.Angles(0, 0, out))
	end
end

------------------------------------------------------------------
-- Рев в начале боя: вдох с поднятыми руками, удар о землю (SLAM_AT), рев с раскинутыми руками
------------------------------------------------------------------
Giant.SLAM_AT = 0.75
-- { время, тело вверх, вперёд, наклон, голова, руки вперёд-вверх, руки в стороны }
local ROAR = {
	{ 0, 0, 0, 0, 0, 0, 0 },
	{ 0.34, 0.15, 0.15, 0.16, 0.15, 1.7, 0.30 },
	{ 0.58, 0.35, 0.25, 0.30, 0.30, 2.9, 0.18 },
	{ 0.65, 0.35, 0.25, 0.32, 0.32, 3.0, 0.16 },
	{ 0.75, -1.10, -0.70, -0.62, -0.05, 0.95, 0.10 },
	{ 0.88, -1.00, -0.65, -0.55, -0.10, 0.90, 0.10 },
	{ 1.04, 0.05, 0, 0.20, 0.45, 0.55, 1.25 },
	{ 1.42, 0.05, 0, 0.22, 0.50, 0.50, 1.35 },
	{ 1.72, 0, 0, 0, 0, 0, 0 },
}
Giant.ROAR_LEN = ROAR[#ROAR][1]
-- прибавляет рев к позе pose, t — сколько секунд он идёт
function Giant.roar(pose, t)
	if not t or t <= 0 or t >= Giant.ROAR_LEN then
		return
	end
	local i = 1
	while t >= ROAR[i + 1][1] do
		i += 1
	end
	local a, b = ROAR[i], ROAR[i + 1]
	local k = (t - a[1]) / (b[1] - a[1])
	k = i == 4 and k * k or smooth(k) -- удар с разгоном
	local function at(c)
		return a[c] + (b[c] - a[c]) * k
	end
	local shake = smooth((t - 0.95) / 0.1) * (1 - smooth((t - 1.35) / 0.2))
	local B, H, L, R = pose.Body, pose.Head, pose.ArmL, pose.ArmR
	B[1] += sin(t * 61) * 0.06 * shake
	B[2] += at(2)
	B[3] += at(3)
	B[4] += at(4)
	H[4] += at(5)
	H[5] += (sin(t * 23) * 0.12 + sin(t * 57) * 0.03) * shake
	L[4] += at(6)
	R[4] += at(6)
	L[6] -= at(7) + sin(t * 47) * 0.04 * shake
	R[6] += at(7) + sin(t * 47) * 0.04 * shake
end

local function flat()
	return 0
end
-- p — поза (NAMES) → повороты всех костей, кроме ног и тела
function Giant.solve(kind, p, moves)
	for _, name in ipairs({ "Head", "ArmL", "ArmR", "ForeL", "ForeR", "HandL", "HandR" }) do
		local v = p[name]
		moves[name] = CFrame.new(v[1], v[2], v[3]) * CFrame.Angles(v[4], v[5], v[6])
	end
	Giant.fine(kind, p, function(name, move)
		moves[name] = move
	end)
	return moves
end

-- Копия великана в показе Арены: moves — { Body = место тела от точки на полу, [сустав] = поворот }.
-- stomp — высота ноги 0..1 в топоте на месте, side — какой ногой (−1 левая).
-- scene(поза, st) — сценка перед боем (BossActs): добавляет своё и возвращает { L =, R = } места кистей и
-- plant — дубину, поставленную на песок: { место от точки на полу, вес }
function Giant.act(st, floor, now, dt, roar, stomp, side, scene)
	Giant.move(st, floor * CFrame.new(0, st.height, 0), dt)
	local g = st.gait
	local idle, breath = 1 - g.go, sin(now * 1.3)
	g.Body[4] += breath * 0.03 * idle
	g.ArmL[6] -= (0.08 + breath * 0.04) * idle
	g.ArmR[6] += (0.08 + breath * 0.04) * idle
	if stomp and stomp > 0 then
		g.foot[side < 0 and 1 or 2].y += stomp * 1.3
		g.Body[1] -= side * stomp * 0.45
		g.Body[6] += side * stomp * 0.12
		g.Body[4] += stomp * 0.05
	end
	Giant.grip(st.kind, g)
	if roar and roar > 0 and roar < Giant.ROAR_LEN then -- ревёт: пасть настежь, брови сдвинуты, кулаки сжаты
		local cry = smooth((roar - 0.9) / 0.12) * (1 - smooth((roar - 1.4) / 0.3))
		local angry = smooth(roar / 0.3) * (1 - smooth((roar - 1.5) / 0.2))
		g.Jaw[4] += (0.62 + 0.05 * sin(roar * 71)) * cry
		g.Face[3] += angry
		g.Face[2] += 0.3 * cry
		g.CurlL[1] += angry
		g.CurlL[2] += angry
		g.CurlR[1] += (st.kind == "golem" and 1 or 0) * angry
		g.ForeL[4] += 0.55 * angry
		g.ForeR[4] += 0.4 * angry
	end
	local held = scene and scene(g, st)
	Giant.roar(g, roar)
	local B = g.Body
	local s = st.scale or 1
	local body = CFrame.new(B[1] * s, B[2] * s, B[3] * s) * CFrame.Angles(B[4], B[5], B[6])
	local moves = { Body = CFrame.new(0, st.height, 0) * body }
	Giant.solve(st.kind, g, moves)
	if st.kind == "troll" then
		moves.Club = CFrame.identity -- дубина едет с кистью, пока сцена её не поставила
	end
	st.turns = st.turns or {}
	st.turns.step = 9 * dt
	if held then
		reach(st.kind, s, "L", held.L, moves, st.turns)
		reach(st.kind, s, "R", held.R, moves, st.turns)
		local w = held.plant and held.plant[2] or 0
		if w > 0 then -- дубина стоит на песке, пока хозяин занят
			local grip = CFrame.new(BONES.troll.at.Club)
			local own = placeOf("troll", "HandR", moves) * grip
			local at = held.plant[1] -- место рукояти от точки на полу
			local to = CFrame.new(0, st.height / s, 0) * CFrame.new(body.Position / s) * body.Rotation
			moves.Club = CFrame.identity:Lerp(own:Inverse() * to:Inverse() * at, w)
		end
	end
	Giant.legs(st, body, flat, function(name, move)
		moves[name] = move
	end)
	if s ~= 1 then -- сдвиги костей считались при scale 1
		for name, m in pairs(moves) do
			if name ~= "Body" and string.sub(name, 1, 3) ~= "Leg" then
				moves[name] = m.Rotation + m.Position * s
			end
		end
	end
	return moves
end

return Giant
