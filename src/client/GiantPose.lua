-- ModuleScript "GiantPose" -> StarterPlayerScripts.Client
-- Шаг и рев великанов: голема и тролля (просьба ilias 23.12: естественнее походка, сильнее топот).
-- Зовут CreepLife (бой и лагеря) и TrialBoss (выход на Арену). Поза — { сустав = { x, y, z, rx, ry, rz } }, оси как в CreepLife.
-- Коленей у великанов нет: стопа держится за место на земле, а нога ходит в бедре и немного уходит в тело.
-- Медленно великан шагает вразвалку: переносит вес, таз и плечи идут навстречу; быстро — бежит тяжёлыми прыжками.

local sin, cos, abs, max, min, clamp, pi = math.sin, math.cos, math.abs, math.max, math.min, math.clamp, math.pi
local V3 = Vector3.new

local Giant = {}

-- бедро: в сторону и вниз от центра тела; носок и пятка стопы
local HIP = { golem = { 1.25, -2 }, troll = { 1, -1.8 } }
local TOE, HEEL = 1.3, 1.0
local NAMES = { "Body", "Head", "ArmL", "ArmR", "LegL", "LegR" }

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

-- st: kind (golem или troll), height (центр тела над подошвой), phase, onStep(место, сила). cf — рамка корня.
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
-- Копия великана в показе Арены: moves — { Body = место тела от точки на полу, [сустав] = поворот }.
-- stomp — высота ноги 0..1 в топоте на месте, side — какой ногой (−1 левая)
function Giant.act(st, floor, now, dt, roar, stomp, side)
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
	Giant.roar(g, roar)
	local B = g.Body
	local body = CFrame.new(B[1], B[2], B[3]) * CFrame.Angles(B[4], B[5], B[6])
	local moves = { Body = CFrame.new(0, st.height, 0) * body }
	for _, name in ipairs({ "Head", "ArmL", "ArmR" }) do
		local p = g[name]
		moves[name] = CFrame.Angles(p[4], p[5], p[6])
	end
	Giant.legs(st, body, flat, function(name, move)
		moves[name] = move
	end)
	return moves
end

return Giant
