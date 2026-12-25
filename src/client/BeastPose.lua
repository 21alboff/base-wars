-- ModuleScript "BeastPose" -> StarterPlayerScripts.Client
-- Движения зверей лагерей и Коридора: волка, вожака, кабана (просьба ilias 23.12: в атаке тело стояло в одной позе).
-- Зовёт CreepLife: pose ставит цели кадра, solve превращает сглаженную позу в повороты суставов и костей.
--   спина гнётся в груди (Chest) и в тазу (Hips), пасть открывается (Jaw), у хвоста есть кончик (TailTip);
--   лапе задаётся место стопы, а не поворот бедра: тело приседает и бросается, а стопы стоят на земле,
--   колено (Shin) и стопа (Paw) подгибаются сами.
-- Атаки — дорожки поз ниже: волк бросается с двух лап или бьёт одной с подъёмом на задние, кабан роет землю,
-- скачет и поддевает клыками. К приходу удара (конец замаха) зверь уже в прыжке, урон и время считает сервер.
-- У старой модели без этих костей спина не гнётся, а лапа поворачивается целиком.
--
-- Оси как в CreepLife: перед -Z, правый бок +X, верх +Y; поворот вокруг X положительный — перед вверх.
-- Все сдвиги в стадах при scale = 1.

local sin, cos, abs, max, min, clamp, pi = math.sin, math.cos, math.abs, math.max, math.min, math.clamp, math.pi
local V3 = Vector3.new

local Beast = {}

local Clips = require(script.Parent:WaitForChild("BeastClips"))

-- Точки сгиба: те же, что BEASTS в tools/hdcloud/creep_sculpt.py. Лапа — четыре звена, как у живого зверя:
-- у передней локоть назад и запястье, у задней колено вперёд и скакательный сустав назад
local function skeleton(at, legs)
	local up = { Chest = "Body", Hips = "Body", Neck = "Chest", Head = "Neck", Jaw = "Head" }
	local list = {}
	for lr, side in pairs({ L = -1, R = 1 }) do
		for fb, leg in pairs(legs) do
			local n, last = fb .. lr, fb == "F" and "Chest" or "Hips"
			for i, part in ipairs({ "Leg", "Shin", "Hock", "Paw" }) do
				at[part .. n] = V3(side * leg[i][1], leg[i][2], leg[i][3])
				up[part .. n], last = last, part .. n
			end
			table.insert(list, { name = n, front = fb == "F", bend = fb == "F" and -1 or 1 })
		end
	end
	return { at = at, up = up, legs = list }
end
local WOLF = skeleton({
	Chest = V3(0, -0.10, -0.19), Hips = V3(0, -0.30, 0.43), Neck = V3(0, 0.28, -1.22), Head = V3(0, 0.56, -1.65), Jaw = V3(0, 0.28, -2.15),
	Tail = V3(0, -0.48, 1.50), TailTip = V3(0, -0.99, 2.64), EarL = V3(-0.52, 0.94, -1.91), EarR = V3(0.52, 0.94, -1.91),
}, {
	F = { { 0.59, -0.41, -0.88 }, { 0.53, -1.17, -0.63 }, { 0.52, -1.61, -0.83 }, { 0.55, -1.92, -0.91 } },
	B = { { 0.40, -0.48, 0.78 }, { 0.50, -1.10, 0.71 }, { 0.46, -1.51, 1.26 }, { 0.55, -1.92, 1.19 } },
})
WOLF.up.Tail, WOLF.up.TailTip, WOLF.up.EarL, WOLF.up.EarR = "Hips", "Tail", "Head", "Head"
local BOAR = skeleton({
	Chest = V3(0, 0.30, -0.25), Hips = V3(0, 0.30, 0.50), Neck = V3(0, 0.35, -1.10), Head = V3(0, 0.30, -1.55), Jaw = V3(0, -0.15, -2),
}, {
	F = { { 0.58, -0.22, -1.02 }, { 0.63, -0.84, -0.88 }, { 0.64, -1.38, -1.06 }, { 0.64, -1.76, -1.09 } },
	B = { { 0.52, 0.05, 1.02 }, { 0.62, -0.60, 0.76 }, { 0.64, -1.18, 1.50 }, { 0.64, -1.76, 1.32 } },
})

-- Оси суставов невидимого каркаса (Heroes/Creeps): он остался прежним, а кости стоят по анатомии. Движение у них общее.
local FRAME = { Head = V3(0, 0.3, -1.5), Tail = V3(0, 0.5, 1.6), EarL = V3(-0.35, 1.05, -1.9), EarR = V3(0.35, 1.05, -1.9) }
local function hinge(name, boar)
	if FRAME[name] then
		return FRAME[name]
	end
	local front, left = string.sub(name, 4, 4) == "F", string.sub(name, 5) == "L"
	return V3((boar and 0.7 or 0.55) * (left and -1 or 1), -0.45, front and -1.2 or 1.2)
end

function Beast.skeleton(boar)
	return boar and BOAR or WOLF
end

-- Кости сверх суставов: есть у новой модели, у старой нет
function Beast.extra(boar)
	local out = {}
	for name in pairs(Beast.skeleton(boar).at) do
		if name == "Chest" or name == "Hips" or name == "Neck" or name == "Jaw" or name == "TailTip" or string.find(name, "^Shin") or string.find(name, "^Hock") or string.find(name, "^Paw") then
			out[name] = true
		end
	end
	return out
end

local function smooth(x)
	x = clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

------------------------------------------------------------------
-- Клипы художника (BeastClips)
------------------------------------------------------------------
-- Кадр клипа — 41 число подряд; по каналам: { имя, с какого числа, сколько }
local LAYOUT = { { "Body", 1, 6 }, { "Chest", 7, 3 }, { "Hips", 10, 3 }, { "Neck", 13, 3 }, { "Head", 16, 3 }, { "Tail", 19, 3 }, { "TailTip", 22, 3 } }
local LEG_AT = { FL = 25, FR = 30, BL = 35, BR = 40 }
-- u — доля клипа 0..1; два соседних кадра и доля между ними
local function frames(clip, u)
	local n = #clip.frames
	local x = clip.loop and (u % 1) * n or clamp(u, 0, 1) * (n - 1)
	local i = math.floor(x)
	return clip.frames[i % n + 1], clip.frames[clip.loop and (i + 1) % n + 1 or min(i + 2, n)], x - i
end
-- Тело, спина, шея, голова и хвост прибавляются к позе с весом w
local function spine(clip, u, w, want, s, skip)
	local a, b, k = frames(clip, u)
	for _, c in ipairs(LAYOUT) do
		if not (skip and skip[c[1]]) then
			local t = want(c[1])
			for i = 0, c[3] - 1 do
				local v = (a[c[2] + i] + (b[c[2] + i] - a[c[2] + i]) * k) * w
				if c[3] == 6 and i < 3 then
					v *= s
				end
				t[c[3] == 6 and i + 1 or i + 4] += v
			end
		end
	end
end
-- Место стопы (x, y, z), её наклон и наклон голени сверх того, что даёт сам вынос лапы
local HOCK = 0.5 -- вынесенная на стад вперёд лапа наклоняет нижнее звено на столько радиан
local function foot(clip, u, leg)
	local a, b, k = frames(clip, u)
	local at = LEG_AT[leg]
	local function v(i)
		return a[at + i] + (b[at + i] - a[at + i]) * k
	end
	return v(0), v(1), v(2), v(3), v(4) + HOCK * v(2)
end

------------------------------------------------------------------
-- Дорожки поз
------------------------------------------------------------------
-- Кадр: { время, поза, ход } — ход «in» разгоняется к кадру, «out» влетает и гаснет, «line» ровно, иначе мягко.
-- Поза: Body = { x, y, z, rx, ry, rz }; Chest, Hips, Head, Jaw, Tail, TailTip, Ears = { rx, ry, rz };
-- FL, FR, BL, BR = { x, y, z, воздух, подгиб } — сдвиг стопы от места в покое. Воздух 0 — стопа держится за землю,
-- 1 — летит вместе с телом. Правая сторона — ведущая; зеркально играет mirror.
local BODY = { Body = true, FL = true, FR = true, BL = true, BR = true }
local ZERO = { 0, 0, 0, 0, 0, 0 }
local function track(keys)
	local names = {}
	for _, k in ipairs(keys) do
		for name in pairs(k[2]) do
			names[name] = true
		end
	end
	for _, k in ipairs(keys) do
		for name in pairs(names) do
			local v = k[2][name] or ZERO
			k[2][name] = BODY[name] and { v[1] or 0, v[2] or 0, v[3] or 0, v[4] or 0, v[5] or 0, v[6] or 0 }
				or { 0, 0, 0, v[1] or 0, v[2] or 0, v[3] or 0 }
		end
	end
	return { keys = keys, names = names, len = keys[#keys][1] }
end

local MIRROR = { FL = "FR", FR = "FL", BL = "BR", BR = "BL" }
local function play(tr, t, weight, mirror, want, s)
	local keys = tr.keys
	local i = 1
	while i < #keys - 1 and t >= keys[i + 1][1] do
		i += 1
	end
	local a, b = keys[i], keys[i + 1]
	local k = clamp((t - a[1]) / max(1e-3, b[1] - a[1]), 0, 1)
	if b[3] == "in" then
		k = k * k
	elseif b[3] == "out" then
		k = 1 - (1 - k) * (1 - k)
	elseif b[3] ~= "line" then
		k = smooth(k)
	end
	for name in pairs(tr.names) do
		local p, q = a[2][name], b[2][name]
		local to = mirror and MIRROR[name] or name
		local paw = MIRROR[name] ~= nil
		local function add(out)
			for c = 1, 6 do
				local v = (p[c] + (q[c] - p[c]) * k) * weight
				if c <= 3 and BODY[name] then
					v *= s
				end
				if mirror and (c == 1 or not paw and c >= 5) then
					v = -v
				end
				out[c] += v
			end
		end
		if name == "Ears" then
			add(want("EarL"))
			add(want("EarR"))
		else
			add(want(paw and "Paw" .. to or to))
		end
	end
end

-- Волк: крадётся, припадает на грудь, переминается, складывается пружиной и прыгает с двух лап
local POUNCE_WINDUP = track({
	{ 0, {} },
	{ 0.28, { Body = { 0, -0.36, 0.35, -0.14 }, Chest = { -0.26 }, Hips = { -0.10 }, Head = { 0.36 }, Jaw = { -0.10 }, Ears = { -0.7 }, Tail = { -0.35 }, TailTip = { -0.2 } } },
	{ 0.44, { Body = { 0.14, -0.44, 0.48, -0.15, 0, 0.06 }, Chest = { -0.28, -0.10 }, Hips = { -0.06, 0.30, 0.16 }, Head = { 0.40, 0.08 }, Jaw = { -0.34 }, Ears = { -0.8 }, Tail = { -0.4, 0.4 }, TailTip = { -0.2, 0.5 }, BR = { 0, 0.40, -0.25 } } },
	{ 0.60, { Body = { -0.14, -0.48, 0.58, -0.13, 0, -0.06 }, Chest = { -0.28, 0.10 }, Hips = { -0.04, -0.30, -0.16 }, Head = { 0.40, -0.08 }, Jaw = { -0.04 }, Ears = { -0.9 }, Tail = { -0.4, -0.4 }, TailTip = { -0.2, -0.5 }, BL = { 0, 0.40, -0.25 }, BR = { 0, 0, -0.25 } } },
	{ 0.80, { Body = { 0, -0.52, 0.72, 0.08 }, Chest = { -0.24 }, Hips = { 0.26 }, Head = { 0.16 }, Jaw = { -0.80 }, Ears = { -1 }, Tail = { 0.1 }, TailTip = { 0.3 }, BL = { 0, 0, -0.25 }, BR = { 0, 0, -0.25 } } },
	{ 1.0, { Body = { 0, 0.42, -0.95, 0.34 }, Chest = { 0.26 }, Hips = { 0.10 }, Head = { -0.22 }, Jaw = { -1.00 }, Ears = { -0.6 }, Tail = { 0.5 }, TailTip = { 0.4 },
		FL = { -0.15, 0.50, -0.85, 1, 0.5 }, FR = { 0.15, 0.70, -1.00, 1, 0.6 }, BL = { 0, 0, -0.10, 0, -0.5 }, BR = { 0, 0, -0.10, 0, -0.5 } }, "in" },
})
local POUNCE = track({
	{ 0, { Body = { 0, 0.42, -0.95, 0.34 }, Chest = { 0.26 }, Hips = { 0.10 }, Head = { -0.22 }, Jaw = { -1.00 }, Ears = { -0.6 }, Tail = { 0.5 }, TailTip = { 0.4 },
		FL = { -0.15, 0.50, -0.85, 1, 0.5 }, FR = { 0.15, 0.70, -1.00, 1, 0.6 }, BL = { 0, 0, -0.10, 0, -0.5 }, BR = { 0, 0, -0.10, 0, -0.5 } } },
	{ 0.09, { Body = { 0, 0.55, -2.1, 0.04 }, Chest = { -0.26 }, Hips = { 0.28 }, Head = { -0.10 }, Jaw = { -1.05 }, Ears = { -0.8 }, Tail = { -0.2 }, TailTip = { -0.3 },
		FL = { 0.1, 0.10, -0.95, 1, -0.3 }, FR = { -0.1, -0.05, -1.10, 1, -0.5 }, BL = { 0, 0.25, 0.95, 1, -0.9 }, BR = { 0, 0.25, 0.80, 1, -0.9 } }, "out" },
	{ 0.16, { Body = { 0, -0.45, -2.45, -0.18 }, Chest = { -0.28 }, Hips = { -0.34 }, Head = { 0.12 }, Jaw = { 0 }, Ears = { -0.9 }, Tail = { -0.6 }, TailTip = { -0.5 },
		FL = { -0.2, 0, -2.75 }, FR = { 0.2, 0, -2.95 }, BL = { -0.1, 0.75, -0.70, 0.6, -0.4 }, BR = { 0.1, 0.60, -0.55, 0.6, -0.4 } } },
	{ 0.26, { Body = { 0.08, -0.40, -2.25, -0.08, 0.06, 0.06 }, Chest = { -0.14, 0.18, 0.14 }, Hips = { -0.14, -0.14 }, Head = { -0.08, 0.42, 0.34 }, Jaw = { 0 }, Ears = { -0.9 }, Tail = { -0.3, -0.4 }, TailTip = { -0.2, -0.4 },
		FL = { -0.2, 0, -2.75 }, FR = { 0.2, 0, -2.95 }, BL = { -0.15, 0, -2.0 }, BR = { 0.15, 0, -1.8 } } },
	-- упёрся передними и осаживает назад к своему месту: переступает парами крест-накрест, морда на герое. Без прыжка:
	-- корень отъезжает на экране позже, и волк отпрыгивал дважды
	{ 0.40, { Body = { 0, -0.36, -1.70, -0.02 }, Chest = { -0.14, 0.06 }, Hips = { 0.14, -0.06 }, Head = { 0.10 }, Jaw = { -0.60 }, Ears = { -0.9 }, Tail = { -0.3, 0.2 }, TailTip = { -0.3 },
		FL = { -0.15, 0, -2.10 }, FR = { 0.15, 0.32, -1.80, 0, -0.5 }, BL = { -0.12, 0.28, -1.20, 0, -0.4 }, BR = { 0.12, 0, -1.55 } } },
	{ 0.52, { Body = { 0, -0.30, -1.05, 0 }, Chest = { -0.14, -0.06 }, Hips = { 0.12, 0.06 }, Head = { 0.10 }, Jaw = { 0 }, Ears = { -0.9 }, Tail = { -0.3, -0.2 }, TailTip = { -0.3 },
		FL = { -0.12, 0.32, -1.25, 0, -0.5 }, FR = { 0.12, 0, -1.20 }, BL = { -0.10, 0, -0.70 }, BR = { 0.10, 0.28, -0.90, 0, -0.4 } } },
	{ 0.66, { Body = { 0, -0.26, -0.40, 0 }, Chest = { -0.12, 0.05 }, Hips = { 0.10, -0.05 }, Head = { 0.12 }, Jaw = { -0.32 }, Ears = { -0.9 }, Tail = { -0.2, 0.2 }, TailTip = { -0.3 },
		FL = { -0.1, 0, -0.50 }, FR = { 0.1, 0.26, -0.60, 0, -0.5 }, BL = { -0.05, 0.22, -0.35, 0, -0.4 }, BR = { 0.05, 0, -0.35 } } },
	{ 0.80, { Body = { 0, -0.20, 0, 0 }, Chest = { -0.10 }, Hips = { 0.06 }, Head = { 0.10 }, Jaw = { -0.08 }, Ears = { -0.8 }, Tail = { -0.1 } } },
	{ 1.05, {} },
})

-- Волк, второй удар: разворачивается боком, заносит лапу, встаёт на задние, рвёт наотмашь и кусает снизу
local HOOK_WINDUP = track({
	{ 0, {} },
	{ 0.30, { Body = { 0.25, -0.30, 0.35, -0.04, -0.28, 0.06 }, Chest = { -0.12, -0.18 }, Hips = { 0, 0.20 }, Head = { -0.05, 0.42, 0.10 }, Jaw = { -0.10 }, Ears = { -0.7 }, Tail = { -0.3, 0.4 }, TailTip = { 0, 0.4 }, FR = { 0.15, 0.55, -0.20, 0, -0.9 } } },
	{ 0.55, { Body = { 0.24, -0.36, 0.45, -0.02, -0.28, 0.08 }, Chest = { -0.10, -0.24, 0.10 }, Hips = { 0.10, 0.24 }, Head = { 0, 0.52, 0.16 }, Jaw = { -0.40 }, Ears = { -0.9 }, Tail = { -0.4, -0.4 }, TailTip = { 0, -0.5 }, FR = { 0.25, 0.80, -0.45, 0, -0.5 } } },
	{ 0.78, { Body = { 0.20, -0.48, 0.62, 0.10, -0.26, 0.10 }, Chest = { -0.14, -0.26, 0.12 }, Hips = { 0.32, 0.16 }, Head = { 0.05, 0.50, 0.12 }, Jaw = { -0.70 }, Ears = { -1 }, Tail = { 0.1, 0.2 }, TailTip = { 0.3 }, FR = { 0.30, 0.55, 0.10, 0, -1 } } },
	{ 1.0, { Body = { 0.22, 0.24, -0.45, 0.36, -0.18, 0.08 }, Chest = { 0.24, -0.28, 0.12 }, Hips = { 0.12 }, Head = { -0.45, 0.45 }, Jaw = { -1.00 }, Ears = { -0.6 }, Tail = { 0.7 }, TailTip = { 0.5 },
		FL = { -0.10, 0.45, -0.25, 1, -0.6 }, FR = { 0.60, 1.15, -0.65, 1, 0.9 }, BL = { -0.15, 0, -0.25 }, BR = { 0.20, 0, 0.10 } }, "in" },
})
local HOOK = track({
	{ 0, { Body = { 0.22, 0.24, -0.45, 0.36, -0.18, 0.08 }, Chest = { 0.24, -0.28, 0.12 }, Hips = { 0.12 }, Head = { -0.45, 0.45 }, Jaw = { -1.00 }, Ears = { -0.6 }, Tail = { 0.7 }, TailTip = { 0.5 },
		FL = { -0.10, 0.45, -0.25, 1, -0.6 }, FR = { 0.60, 1.15, -0.65, 1, 0.9 }, BL = { -0.15, 0, -0.25 }, BR = { 0.20, 0, 0.10 } } },
	{ 0.10, { Body = { -0.20, 0.30, -1.65, 0.20, 0.18, -0.18 }, Chest = { -0.14, 0.42, -0.24 }, Hips = { 0.16, -0.20 }, Head = { -0.20, 0.10, -0.20 }, Jaw = { -0.75 }, Ears = { -0.8 }, Tail = { 0.2, -0.7 }, TailTip = { 0.2, -0.7 },
		FL = { -0.10, 0.30, -0.50, 1, -0.4 }, FR = { -1.15, 0.15, -1.20, 1, -0.4 }, BL = { -0.15, 0, -0.45 }, BR = { 0.20, 0, -0.10, 0, -0.5 } }, "out" },
	{ 0.17, { Body = { -0.30, -0.45, -2.00, -0.14, 0.24, -0.12 }, Chest = { -0.26, 0.30, -0.16 }, Hips = { -0.16, -0.24 }, Head = { -0.30, -0.35, -0.20 }, Jaw = { -1.05 }, Ears = { -0.9 }, Tail = { -0.4, -0.4 }, TailTip = { -0.3, -0.5 },
		FL = { -0.30, 0, -2.40 }, FR = { -0.55, 0, -2.80 }, BL = { -0.15, 0, -0.90, 0, -0.4 }, BR = { 0.20, 0.45, -1.20, 0.3, -0.5 } } },
	{ 0.26, { Body = { -0.05, -0.10, -2.30, 0.12, 0.05, 0.14 }, Chest = { 0.14, -0.12, 0.18 }, Hips = { 0.06 }, Head = { 0.24, 0.10, 0.34 }, Jaw = { 0 }, Ears = { -0.9 }, Tail = { 0.2, 0.4 }, TailTip = { 0.2, 0.4 },
		FL = { -0.30, 0, -2.40 }, FR = { -0.40, 0.35, -2.80, 0, -0.5 }, BL = { -0.15, 0, -1.60 }, BR = { 0.20, 0, -1.80 } }, "out" },
	-- упёрся передними и осаживает назад к своему месту: переступает парами крест-накрест, морда на герое. Без прыжка:
	-- корень отъезжает на экране позже, и волк отпрыгивал дважды
	{ 0.40, { Body = { 0, -0.36, -1.70, -0.02 }, Chest = { -0.14, 0.06 }, Hips = { 0.14, -0.06 }, Head = { 0.10 }, Jaw = { -0.55 }, Ears = { -0.9 }, Tail = { -0.3, 0.2 }, TailTip = { -0.3 },
		FL = { -0.15, 0, -2.10 }, FR = { 0.15, 0.32, -1.80, 0, -0.5 }, BL = { -0.12, 0.28, -1.20, 0, -0.4 }, BR = { 0.12, 0, -1.55 } } },
	{ 0.52, { Body = { 0, -0.30, -1.05, 0 }, Chest = { -0.14, -0.06 }, Hips = { 0.12, 0.06 }, Head = { 0.10 }, Jaw = { 0 }, Ears = { -0.9 }, Tail = { -0.3, -0.2 }, TailTip = { -0.3 },
		FL = { -0.12, 0.32, -1.25, 0, -0.5 }, FR = { 0.12, 0, -1.20 }, BL = { -0.10, 0, -0.70 }, BR = { 0.10, 0.28, -0.90, 0, -0.4 } } },
	{ 0.66, { Body = { 0, -0.26, -0.40, 0 }, Chest = { -0.12, 0.05 }, Hips = { 0.10, -0.05 }, Head = { 0.12 }, Jaw = { -0.32 }, Ears = { -0.9 }, Tail = { -0.2, 0.2 }, TailTip = { -0.3 },
		FL = { -0.1, 0, -0.50 }, FR = { 0.1, 0.26, -0.60, 0, -0.5 }, BL = { -0.05, 0.22, -0.35, 0, -0.4 }, BR = { 0.05, 0, -0.35 } } },
	{ 0.80, { Body = { 0, -0.20, 0, 0 }, Chest = { -0.10 }, Hips = { 0.06 }, Head = { 0.10 }, Jaw = { -0.08 }, Ears = { -0.8 }, Tail = { -0.1 } } },
	{ 1.05, {} },
})

-- Кабан: опускает голову, трижды скребёт землю (PAW_AT), оседает назад и срывается
Beast.PAW_AT = { 0.16, 0.36, 0.56 } -- начало гребка, доли замаха; длится PAW_LEN
local PAW_LEN = 0.20
Beast.DIG_AT = {} -- когда копыто цепляет землю
for i, at in ipairs(Beast.PAW_AT) do
	Beast.DIG_AT[i] = at + PAW_LEN * 0.55
end
local CHARGE_WINDUP = track({
	{ 0, {} },
	{ 0.14, { Body = { 0, -0.10, 0.25, -0.10 }, Chest = { -0.16 }, Hips = { -0.08 }, Head = { -0.30 }, Jaw = { -0.10 } } },
	{ 0.76, { Body = { 0, -0.20, 0.45, -0.12 }, Chest = { -0.20 }, Hips = { -0.10 }, Head = { -0.36 }, Jaw = { -0.10 } } },
	{ 0.92, { Body = { 0, -0.55, 1.00, 0.10 }, Chest = { -0.14 }, Hips = { 0.26 }, Head = { -0.34 }, Jaw = { -0.30 } } },
	{ 1.0, { Body = { 0, -0.20, 0.10, 0.12 }, Chest = { 0.06 }, Hips = { 0.10 }, Head = { -0.42 }, FL = { 0, 0.5, -0.5, 1, 0 }, FR = { 0, 0.4, -0.3, 1, 0 } }, "in" },
})
-- Кабан добежал: тормозит всеми ногами, поддевает клыками снизу вверх, встаёт на дыбы и рушится на копыта
local GORE = track({
	{ 0, { Body = { 0, -0.26, -0.3, -0.12 }, Chest = { -0.22 }, Hips = { -0.18 }, Head = { -0.55 }, FL = { 0, 0, -0.65 }, FR = { 0, 0, -0.45 }, BL = { 0, 0, -0.55 }, BR = { 0, 0, -0.75 } } },
	{ 0.12, { Body = { 0, 0.12, -0.70, 0.20, 0.08, 0.06 }, Chest = { 0.22, 0.08, 0.06 }, Hips = { 0.14 }, Head = { 0.44, 0.14, 0.12 }, Jaw = { -0.40 },
		FL = { -0.1, 0.45, -0.35, 1, -0.4 }, FR = { 0.1, 0.65, -0.55, 1, -0.6 }, BL = { -0.1, 0, -0.55 }, BR = { 0.1, 0, -0.75 } }, "out" },
	{ 0.27, { Body = { 0, 0.16, -0.55, 0.22, -0.10, -0.08 }, Chest = { 0.18, -0.18, -0.10 }, Hips = { 0.16 }, Head = { 0.30, -0.26, -0.20 }, Jaw = { -0.50 },
		FL = { -0.1, 0.75, -0.55, 1, -0.6 }, FR = { 0.1, 0.40, -0.25, 1, -0.4 }, BL = { -0.1, 0, -0.55 }, BR = { 0.1, 0, -0.75 } } },
	{ 0.46, { Body = { 0, -0.18, -0.55, -0.07 }, Chest = { -0.16 }, Hips = { -0.20 }, Head = { -0.26 }, Jaw = { 0 }, FL = { -0.1, 0, -0.85 }, FR = { 0.1, 0, -0.70 }, BL = { -0.1, 0, -0.45 }, BR = { 0.1, 0, -0.60 } } },
	{ 0.60, { Body = { 0, 0.10, -0.35, 0.05 }, Chest = { 0.06, 0.18, 0.14 }, Hips = { 0.04, -0.12, -0.08 }, Head = { 0.05, 0.36, 0.24 }, Jaw = { -0.20 }, FL = { -0.1, 0, -0.60 }, FR = { 0.1, 0, -0.45 }, BL = { -0.1, 0, -0.30 }, BR = { 0.1, 0, -0.40 } } },
	{ 0.74, { Body = { 0, -0.10, -0.20 }, Chest = { 0, -0.18, -0.14 }, Hips = { 0, 0.12, 0.08 }, Head = { 0, -0.34, -0.22 }, Jaw = { -0.15 }, FL = { 0, 0, -0.30 }, FR = { 0, 0, -0.20 }, BL = { 0, 0, -0.15 }, BR = { 0, 0, -0.20 } } },
	{ 0.98, {} },
})
-- Попали: голову отбрасывает, зверь взвизгивает, заваливается вбок, ловит землю лапами и отряхивается
local HURT = track({
	{ 0, {} },
	{ 0.07, { Body = { 0.35, 0.18, 0.55, 0.24, 0.30, 0.26 }, Chest = { 0.18, 0.34, 0.20 }, Hips = { -0.16, -0.34, -0.10 }, Head = { 0.42, 0.62, 0.45 }, Jaw = { -0.75 }, Ears = { -1 }, Tail = { -0.7, -0.5 }, TailTip = { -0.5, -0.6 },
		FR = { 0.30, 0.60, -0.20, 1, -0.8 } }, "out" },
	{ 0.20, { Body = { 0.45, -0.62, 0.60, -0.12, 0.22, 0.14 }, Chest = { -0.26, -0.20 }, Hips = { 0.22, 0.24, 0.10 }, Head = { -0.40, -0.35, -0.20 }, Jaw = { -0.30 }, Ears = { -1 }, Tail = { -0.8, 0.4 }, TailTip = { -0.6, 0.5 },
		FL = { 0.10, 0, 0.25 }, FR = { 0.55, 0, 0.10 }, BL = { 0.25, 0, 0.45 }, BR = { 0.45, 0, 0.35 } }, "in" },
	{ 0.32, { Body = { 0.20, -0.42, 0.30, -0.04, 0.05, -0.08 }, Chest = { -0.16, 0.18, 0.18 }, Hips = { 0.10, -0.14 }, Head = { -0.05, 0.40, 0.45 }, Jaw = { -0.45 }, Ears = { -0.9 }, Tail = { -0.4, -0.4 },
		FR = { 0.25, 0, 0.05 }, BR = { 0.20, 0, 0.15 } } },
	{ 0.42, { Body = { 0.08, -0.32, 0.15, -0.04 }, Chest = { -0.12, -0.12, -0.14 }, Hips = { 0.06 }, Head = { 0.05, -0.28, -0.35 }, Jaw = { -0.40 }, Ears = { -0.8 }, Tail = { -0.2, 0.3 } } },
	{ 0.58, {} },
})
-- Рев в начале боя: приседает, встаёт на дыбы, бьёт передними лапами о землю (SLAM_AT) и ревёт, задрав пасть
Beast.SLAM_AT = 0.75
local ROAR = track({
	{ 0, {} },
	{ 0.26, { Body = { 0, -0.48, 0.60, -0.12 }, Chest = { -0.22 }, Hips = { 0.24 }, Head = { 0.05 }, Jaw = { -0.05 }, Ears = { -0.6 }, Tail = { -0.4 }, TailTip = { -0.3 } } },
	{ 0.54, { Body = { 0, 1.00, 0.35, 0.86, 0, 0.05 }, Chest = { 0.24, 0.10 }, Hips = { 0.20 }, Head = { -0.18, 0.10 }, Jaw = { -0.60 }, Ears = { -0.8 }, Tail = { 0.5 }, TailTip = { 0.5 },
		FL = { -0.20, 0.55, -0.35, 1, -1.0 }, FR = { 0.20, 0.80, -0.55, 1, -0.8 }, BL = { -0.20, 0, 0.05 }, BR = { 0.20, 0, 0.25 } }, "out" },
	{ 0.63, { Body = { 0, 1.10, 0.20, 0.92, 0, -0.03 }, Chest = { 0.28, -0.06 }, Hips = { 0.16 }, Head = { -0.30 }, Jaw = { -0.70 }, Ears = { -0.8 }, Tail = { 0.6 }, TailTip = { 0.5 },
		FL = { -0.25, 0.90, -0.60, 1, -0.6 }, FR = { 0.25, 1.00, -0.70, 1, -0.6 }, BL = { -0.20, 0, 0.05 }, BR = { 0.20, 0, 0.25 } } },
	{ 0.75, { Body = { 0, -0.62, -0.75, -0.24 }, Chest = { -0.34 }, Hips = { -0.22 }, Head = { -0.15 }, Jaw = { -0.15 }, Ears = { -1 }, Tail = { -0.6 }, TailTip = { -0.7 },
		FL = { -0.35, 0, -0.95 }, FR = { 0.35, 0, -0.95 }, BL = { -0.20, 0, -0.10 }, BR = { 0.20, 0, 0.05 } }, "in" },
	{ 0.92, { Body = { 0, -0.40, -0.55, -0.04 }, Chest = { 0.12 }, Hips = { -0.10 }, Head = { 0.42 }, Jaw = { -1.00 }, Ears = { -1 }, Tail = { 0.3 }, TailTip = { 0.4 },
		FL = { -0.35, 0, -0.95 }, FR = { 0.35, 0, -0.95 }, BL = { -0.20, 0, -0.10 }, BR = { 0.20, 0, 0.05 } }, "out" },
	{ 1.42, { Body = { 0, -0.34, -0.50, 0.02 }, Chest = { 0.16 }, Hips = { -0.08 }, Head = { 0.50 }, Jaw = { -0.90 }, Ears = { -1 }, Tail = { 0.4 }, TailTip = { 0.4 },
		FL = { -0.35, 0, -0.95 }, FR = { 0.35, 0, -0.95 }, BL = { -0.20, 0, -0.10 }, BR = { 0.20, 0, 0.05 } } },
	{ 1.68, {} },
})
Beast.ROAR_LEN = ROAR.len

Beast.GORE_AT = 0.04 -- клыки идут вверх через столько после конца разбега

------------------------------------------------------------------
-- Походка (просьба ilias 23.12: волк ходил как на ходулях)
------------------------------------------------------------------
-- Стопа, которая стоит, запоминает место на земле и держится за него, пока тело проходит над ней: скользить нечему,
-- какой бы неровной ни была скорость. Оторвавшись, она летит туда, где понадобится через половину опоры.
-- Порядок лап и посадка меняются со скоростью, как у живого зверя:
--   шаг — лапы по одной, таз и плечи качаются по очереди, голова кивает;
--   рысь — диагональные пары, тело пружинит дважды за круг, голова спокойна;
--   галоп — толкают задние, ловят передние, спина складывается и распрямляется.
-- На месте зверь переступает: разворачивается ногами, а не всем телом сразу, и иногда меняет опору.
-- Всё это лежит в st.gait отдельно от поз: сглаживание поз не должно тянуть стопу за телом.
local PAWS = { "BL", "FL", "BR", "FR" }
local STEP_TIME = 0.24 -- шаг на месте
local PACE = { -- скорости (в стадах на рост): где кончается шаг и рысь и начинается галоп
	wolf = { trot = 4.2, run = 7.5, gallop = 9.5 },
	boar = { trot = 2.6, run = 5.5, gallop = 7.5 },
}

local function turned(rate, p) -- чем дальше стопа от середины, тем быстрее она идёт в развороте
	return V3(rate * p.Z, 0, -rate * p.X)
end

-- cf — рамка корня; st.onStep(имя лапы, место, сила) — лапа встала на бегу
function Beast.move(st, cf, dt)
	local s, sk = st.scale, Beast.skeleton(st.boar)
	local g = st.gait
	if not g then
		g = { paw = {}, v = V3(0, 0, 0), a = 0, yaw = 0, go = 0, was = cf, wait = 3 }
		for _, name in ipairs({ "Body", "Chest", "Hips", "Neck", "Head", "Jaw", "Tail", "TailTip", "EarL", "EarR", "PawFL", "PawFR", "PawBL", "PawBR" }) do
			g[name] = { 0, 0, 0, 0, 0, 0 }
		end
		for _, n in ipairs(PAWS) do
			g.paw[n] = { off = V3(0, 0, 0) }
		end
		st.gait = g
	end
	for name, t in pairs(g) do
		if type(t) == "table" and name ~= "paw" then
			for i = 1, 6 do
				t[i] = 0
			end
		end
	end
	dt = max(dt, 1e-3)

	-- скорость и разворот в осях зверя, сглаженные: сервер двигает его рывками
	local d = cf:VectorToObjectSpace(cf.Position - g.was.Position) / dt
	local look, was = cf.LookVector, g.was.LookVector
	local spin = math.atan2(was.X * look.Z - was.Z * look.X, was.X * look.X + was.Z * look.Z) / -dt
	g.was = cf
	if d.Magnitude > 70 or abs(spin) > 25 then -- перенесли или развернули разом: ставим лапы заново
		d, spin = V3(0, 0, 0), 0
		for _, p in pairs(g.paw) do
			p.plant, p.off, p.t = nil, V3(0, 0, 0), nil
		end
	end
	local k = min(1, dt * 10)
	local before = g.v.Z
	g.v = g.v:Lerp(V3(d.X, 0, d.Z), k)
	g.yaw += (spin - g.yaw) * k
	g.a += (clamp((before - g.v.Z) / dt / s, -60, 60) - g.a) * min(1, dt * 8) -- плюс — разгоняется вперёд
	local forward = -g.v.Z / s
	local speed = g.v.Magnitude / s + abs(g.yaw) * 0.9
	-- замахивается или бьёт: шаг не примешивается к удару, лапы переступают на свои места. Вместе они скручивали волка
	local moving = not st.leap and not st.still and speed > (g.moving and 0.5 or 0.9)
	g.moving = moving
	g.go += ((moving and clamp(speed / 2.5, 0.35, 1) or 0) - g.go) * min(1, dt * (st.dashing and 30 or st.still and 16 or 9))
	local lib, pace = st.boar and Clips.boar or Clips.wolf, st.boar and PACE.boar or PACE.wolf
	local fast = smooth((speed - pace.run) / (pace.gallop - pace.run)) -- 1 — галоп
	local trot = smooth((speed - pace.trot * 0.7) / (pace.trot * 0.6)) * (1 - fast) -- рысь: те же лапы, но парами крест-накрест
	local walk = 1 - trot - fast
	-- шаг короче на малой скорости и длиннее на большой; частота такая, чтобы стоящая стопа не ехала по земле
	local base = lib.Walk.speed * lib.Walk.len * (1 + 0.25 * trot) * (1 - fast) + lib.Gallop.speed * lib.Gallop.len * fast
	local natural = lib.Walk.speed * (1 + 0.8 * trot) * (1 - fast) + lib.Gallop.speed * fast
	local long = clamp((speed / natural) ^ 0.5, 0.45, 1.25)
	local rate = min(speed / (base * long), st.boar and 3.4 or 2.7) -- кругов в секунду
	if moving then
		st.phase = (st.phase + dt * rate) % 1
	end
	local ph = st.phase % 1
	local dir = g.v.Magnitude > 0.3 * s and g.v.Unit or V3(0, 0, -1) -- куда идёт: лапы шагают в эту сторону, хоть боком

	local air = 0
	for _, p in pairs(g.paw) do
		air += p.t and 1 or 0
	end
	-- стоит давно: меняет опору одной лапой
	g.wait -= dt
	if moving then
		g.wait = 3
	end
	for i, n in ipairs(PAWS) do
		local p, rest = g.paw[n], sk.at["Paw" .. n] * s
		rest = V3(rest.X, 0, rest.Z)
		local ground = g.v + turned(g.yaw, rest) -- с какой скоростью тело проходит над этой стопой
		local function set(at) -- стопа встала
			p.off, p.plant, p.from, p.t = at, cf:PointToWorldSpace(rest + at), nil, nil
		end
		if p.plant then
			local at = cf:PointToObjectSpace(p.plant) - rest
			at = V3(at.X, 0, at.Z)
			p.off = at.Magnitude > 0.6 * s and at.Unit * 0.6 * s or at -- за скользящим телом стопа едет, а не вытягивается
		end
		local y, tuck, hock = 0, 0, 0
		if st.leap then
			p.plant, p.from, p.t, p.off = nil, nil, nil, p.off * (1 - min(1, dt * 20))
		elseif moving then
			local front = string.sub(n, 1, 1) == "F"
			local late = front and 0.24 * walk + 0.5 * trot or 0
			local x1, y1, z1, a1, h1 = foot(lib.Walk, ph - (front and late / max(0.01, 1 - fast) or 0), n)
			local x2, y2, z2, a2, h2 = foot(lib.Gallop, ph, n)
			local x, z = x1 + (x2 - x1) * fast, (z1 + (z2 - z1) * fast) * long
			y, tuck, hock = (y1 + (y2 - y1) * fast) * s, a1 + (a2 - a1) * fast, (h1 + (h2 - h1) * fast) * -dir.Z
			tuck *= 0.7 + 0.3 * abs(dir.Z)
			y = min(y, (front and 0.70 or 0.55) * s) -- пятка не задирается выше крупа
			local step = V3(x * s + clamp(-dir.X * z, -0.75, 0.75) * s + g.yaw * rest.Z * -z * 0.10, 0, dir.Z * -z * s)
			p.plant, p.t = nil, nil
			p.off = p.off:Lerp(step, min(1, dt * 26))
			local down = y < 0.05 * s
			if down and not p.down and st.onStep then
				st.onStep(n, cf:PointToWorldSpace(rest + p.off), fast)
			end
			p.down, p.from = down, p.off
		else
			if not p.plant and not p.t then
				p.from, p.t = p.off, p.from and 0.35 or 0.99 -- остановился с лапой в воздухе
				air += 1
			elseif p.plant and air < 1 then
				local tired = g.wait <= 0 and i == g.next
				if p.off.Magnitude > 0.2 * s or tired then
					p.from, p.t, p.plant = p.off, 0, nil
					p.to = tired and V3(sin(ph * 40 + i) * 0.05, 0, sin(st.seed + os.clock()) * 0.16) * s or V3(0, 0, 0)
					air += 1
					if tired then
						g.wait, g.next = 2.5 + (st.seed * 7 + os.clock()) % 3.5, nil
					end
				end
			end
			if p.t then
				p.t = min(1, p.t + dt / STEP_TIME)
				local to = (p.to or V3(0, 0, 0)) + ground * 0.08
				p.off = p.from:Lerp(to, smooth(p.t))
				y, tuck = sin(p.t * pi) * 0.24 * s, -0.7 * sin(p.t * pi)
				if p.t >= 1 then
					set(p.off)
					p.to = nil
				end
			end
		end
		if g.wait <= 0 and not g.next then
			g.next = math.floor(st.seed * 13 + os.clock()) % 4 + 1
		end
		local out = g["Paw" .. n]
		local e = min(1, dt * 26)
		p.y, p.tuck, p.hock = (p.y or 0) + (y - (p.y or 0)) * e, (p.tuck or 0) + (tuck - (p.tuck or 0)) * e, (p.hock or 0) + (hock - (p.hock or 0)) * e
		out[1], out[2], out[3], out[5], out[6] = p.off.X, p.y, p.off.Z, p.tuck, p.hock
	end

	-- тело: wave(at) — единица, когда круг доходит до at
	local go = g.go
	local function wave(at)
		return cos((ph - at) * 2 * pi) * go
	end
	local function twice(at)
		return cos((ph - at) * 4 * pi) * go
	end
	local B, C, U, H, J, T, E = g.Body, g.Chest, g.Hips, g.Head, g.Jaw, g.Tail, g.TailTip
	local wild = st.boar and 0.6 or 1 -- у кабана спина короче и жёстче
	-- чем быстрее, тем ниже и вытянутее
	local function into(name)
		return g[name]
	end
	local ahead = clamp(-dir.Z, 0, 1) * go
	spine(lib.Walk, ph, (1 - fast) * go, into, s, { Tail = true, TailTip = true })
	spine(lib.Gallop, ph, fast * go * (0.4 + 0.6 * ahead), into, s)
	-- шаг: вес переходит на ту сторону, где лапы стоят; таз и плечи опускаются за поднятой лапой
	B[1] += 0.075 * s * walk * wave(0.93)
	B[2] += (0.03 * walk * twice(0.1) + 0.085 * trot * twice(0)) * s
	U[6] += (0.085 * walk + 0.05 * trot) * wave(0.81)
	C[6] += 0.075 * walk * wave(0.06) + 0.05 * trot * wave(0.25)
	U[5] -= (0.12 * walk + 0.11 * trot) * wild * wave(0)
	C[5] -= 0.11 * walk * wild * wave(0.25) + 0.10 * trot * wild * wave(0.5)
	H[5] += 0.10 * walk * wave(0.25) + 0.09 * trot * wave(0.5) -- голова смотрит, куда идёт
	H[4] += 0.075 * walk * twice(0.05) - 0.03 * trot * twice(0)
	T[5] += (0.17 * walk + 0.10 * trot) * wave(0.2)
	E[5] += (0.20 * walk + 0.12 * trot) * wave(0.36)
	if st.boar then
		J[4] -= (0.16 * trot + 0.26 * fast + 0.06 * fast * wave(0.5)) * go
	else -- волк дышит пастью в такт бегу
		J[4] -= (0.09 * trot + 0.24 * fast) * go + 0.07 * trot * twice(0.1) + 0.18 * fast * wave(0.5)
	end
	for _, ear in ipairs({ "EarL", "EarR" }) do
		g[ear][4] -= (0.15 * trot + 0.55 * fast) * go
	end
	-- поворот: голова первой, спина дугой, корпус ложится внутрь; хвост уходит следом
	local yaw = clamp(g.yaw, -5, 5)
	B[6] += clamp(yaw * forward * 0.006, -0.24, 0.24)
	C[5] += clamp(yaw * 0.11, -0.30, 0.30)
	U[5] -= clamp(yaw * 0.09, -0.26, 0.26)
	H[5] += clamp(yaw * 0.16, -0.45, 0.45)
	T[5] -= clamp(yaw * 0.14, -0.6, 0.6)
	g.lag = (g.lag or 0) + (yaw - (g.lag or 0)) * min(1, dt * 4)
	E[5] -= clamp(g.lag * 0.2, -0.8, 0.8)
	-- разгон: садится на задние; тормозит: упирается передними, круп опускается
	local push = clamp(g.a * 0.006, -0.16, 0.13)
	B[4] += push
	B[3] -= push * 1.1 * s
	U[4] += abs(push) * 0.7
	H[4] -= push * 0.8
end

-- Поза кадра вместе с походкой
local NONE = { 0, 0, 0, 0, 0, 0 }
function Beast.full(st, name, c)
	return st.pose[name][c] + (st.gait and st.gait[name] or NONE)[c]
end

------------------------------------------------------------------
-- Цели кадра
------------------------------------------------------------------
local function attr(model, name)
	local v = model:GetAttribute(name)
	return type(v) == "number" and v or nil
end

-- Мчится ли кабан. На экране корень отстаёт от часов сервера: DashUntil уже прошёл, а тело ещё летит
function Beast.dashing(st, srv)
	local till = attr(st.model, "DashUntil") or 0
	return till > srv or (st.boar and srv < till + 0.45 and st.gait ~= nil and st.gait.v.Magnitude > 17 * st.scale) or false
end

-- yaw — куда смотреть; nil — героя рядом нет
function Beast.pose(st, now, srv, dt, want, yaw)
	local m, s = st.model, st.scale
	local rage = m:GetAttribute("Rage") == true
	local B, C, U, H, J, T, E = want("Body"), want("Chest"), want("Hips"), want("Head"), want("Jaw"), want("Tail"), want("TailTip")
	local EL, ER = want("EarL"), want("EarR")
	local paw = { FL = want("PawFL"), FR = want("PawFR"), BL = want("PawBL"), BR = want("PawBR") }
	local dashUntil = attr(m, "DashUntil") or 0
	local dash = Beast.dashing(st, srv)
	if dash then
		st.ran = srv -- таран кончается, когда тело остановилось
	end
	local move, wAt, wLen, sAt = m:GetAttribute("Move"), attr(m, "WindupAt"), attr(m, "WindupLen"), attr(m, "StrikeAt")
	local run = clamp(st.speed / (10 * s), 0, 1.6)
	local idle = 1 - (st.gait and not dash and st.gait.go or min(1, run))
	st.quick = dash
	local hAt = attr(m, "HurtAt")
	if hAt and st.hurtAt ~= hAt then
		st.hurtAt, st.hurts = hAt, (st.hurts or 0) + 1
	end
	local sore = hAt and srv - hAt or 9
	local pain = not dash and sore >= 0 and sore < HURT.len and 1 - smooth((sore - 0.3) / 0.28) or 0
	st.leap, st.still = false, false

	-- Стоя: дышит грудью, переносит вес с лапы на лапу, виляет хвостом, подёргивает ушами
	local breath = sin(now * (rage and 4 or 1.9) + st.seed)
	local sway = sin(now * 0.55 + st.seed * 2)
	B[1] += sway * 0.09 * s * idle
	B[2] += (breath * 0.05 - 0.03) * s * idle
	C[4] += breath * 0.035 * idle
	U[6] += sway * 0.05 * idle
	U[4] -= breath * 0.02 * idle
	T[5] += sin(now * (rage and 5 or 2.2) + st.seed) * (0.3 + 0.2 * idle)
	E[5] += sin(now * (rage and 5 or 2.2) + st.seed - 0.9) * 0.4
	local flick = max(0, sin(now * 0.9 + st.seed * 3) - 0.85) * 4
	EL[6] -= flick * 0.4
	ER[6] += flick * 0.3
	st.look += (clamp(yaw or sin(now * 0.4 + st.seed) * 0.4, -0.8, 0.8) - st.look) * min(1, dt * 3)
	H[5] += st.look * 0.75 * idle
	C[5] += st.look * 0.25 * idle
	-- Рядом с героем волк не стоит столбом: припал к земле, голова ниже холки, скалится и переступает
	st.stalk = (st.stalk or 0) + (((st.near and not wAt) and 1 or 0) - (st.stalk or 0)) * min(1, dt * 6)
	local calm = 1 - smooth((st.speed / s - 5) / 5) -- на бегу не припадает: галопу нужны лапы во всю длину
	local hunt = st.stalk * calm
	if hunt > 0.01 then
		B[2] -= ((st.boar and 0.08 or 0.20) + 0.05 * sin(now * 5.2 + st.seed)) * s * hunt
		B[1] += sin(now * 2.6 + st.seed) * 0.14 * s * hunt
		C[4] -= 0.20 * hunt
		C[5] += sin(now * 2.6 + st.seed) * 0.08 * hunt
		U[4] += 0.10 * hunt
		U[5] -= sin(now * 2.6 + st.seed) * 0.10 * hunt
		H[4] += (0.10 + 0.05 * sin(now * 5.2 + st.seed + 1)) * hunt
		if st.boar then
			J[4] -= (0.30 + 0.05 * sin(now * 31)) * hunt
		elseif not (sAt and srv - sAt < POUNCE.len) then -- рычит: скалится волнами и смыкает пасть; в укусе челюсть ведёт дорожка
			local snarl = max(0, sin(now * 2.3 + st.seed))
			J[4] -= snarl * (0.32 + 0.04 * sin(now * 31)) * hunt
		end
		EL[4] -= 0.6 * hunt
		ER[4] -= 0.6 * hunt
		T[4] += 0.15 * hunt
		if st.boar then -- мотает рылом, показывая клыки
			local toss = max(0, sin(now * 1.9 + st.seed)) ^ 4
			H[4] += (0.55 * toss - 0.15) * hunt
			H[6] += 0.35 * sin(now * 3.8 + st.seed) * toss * hunt
			C[4] += 0.16 * toss * hunt
			J[4] -= 0.25 * toss * hunt
		end
	end
	-- Подкрадывается (сервер ставит Stalk): брюхо у самого песка, лопатки ходят по очереди, морда не сходит с героя.
	-- Замирая, держит на весу переднюю лапу и не шевелится, дрожит одна губа
	local sneak = m:GetAttribute("Stalk") == true and not wAt
	st.sneak = (st.sneak or 0) + ((sneak and 1 or 0) - (st.sneak or 0)) * min(1, dt * (sneak and 9 or 22))
	local low = st.sneak * calm
	if low > 0.01 then
		local go = st.gait and st.gait.go or 0
		local still = 1 - min(1, go * 2.2)
		local a = st.phase * 2 * pi
		B[1] -= sway * 0.09 * s * idle * low + sin(now * 2.6 + st.seed) * 0.14 * s * hunt * low -- гасит переминание
		B[2] -= 0.22 * s * low
		B[3] += 0.18 * s * low
		B[4] -= 0.05 * low
		C[4] -= 0.10 * low
		C[6] += sin(a) * 0.17 * (1 - still) * low
		U[6] -= sin(a) * 0.12 * (1 - still) * low
		H[4] += 0.10 * low
		J[4] -= (0.16 + 0.05 * sin(now * 67)) * low
		H[6] += sin(now * 58) * 0.014 * low
		EL[4] -= 0.35 * low
		ER[4] -= 0.35 * low
		T[4] += 0.18 * low
		T[5] *= 1 - 0.8 * low
		paw.FR[2] += 0.28 * s * still * low
		paw.FR[3] -= 0.20 * s * still * low
		paw.FR[5] -= 0.7 * still * low
	end
	-- Рыпается вбок: проседает, заваливается в рывок, зад заносит, рыло смотрит на героя
	if st.boar and not dash and st.near then
		local side = st.gait and clamp(st.gait.v.X / (11 * s), -1, 1) or 0
		st.juke = (st.juke or 0) + (side - (st.juke or 0)) * min(1, dt * 16)
		local k = abs(st.juke)
		B[2] -= (0.06 + 0.14 * k) * s -- глубже нельзя: короткие ноги прячутся в туловище
		B[6] -= 0.24 * st.juke
		B[5] -= 0.10 * st.juke
		C[5] += 0.16 * st.juke
		U[5] -= 0.22 * st.juke
		H[5] -= 0.10 * st.juke
		H[6] += 0.22 * st.juke
		H[4] -= 0.10 * k
		J[4] -= 0.16 * k
		for name, p in pairs(paw) do
			p[1] += ((name == "FL" or name == "BL") and -0.16 or 0.16) * s
		end
	end
	if rage then
		H[4] -= 0.15
		J[4] -= 0.14
		B[6] += sin(now * 23) * 0.03
	end

	-- Замах
	if wAt and wLen then
		if st.windup ~= wAt then
			st.windup, st.calm = wAt, 0
			st.attacks = (st.attacks or 0) + 1
		end
		local u = clamp((srv - wAt) / max(0.2, wLen), 0, 1)
		st.quick = u > 0.8
		-- сервер уже замахнулся, а корень на экране ещё бежит: сперва добегает, потом припадает. Галоп вместе с
		-- припаданием заламывал лапы за голову
		st.calm += (max(1 - smooth((st.speed / s - 3) / 6), smooth((u - 0.68) / 0.18)) - st.calm) * min(1, dt * 14)
		st.still = st.calm > 0.35
		if move == "charge" then
			play(CHARGE_WINDUP, u, st.calm, false, want, s)
			for i, at in ipairs(Beast.PAW_AT) do
				local k = (u - at) / PAW_LEN
				if k > 0 and k < 1 then
					-- нога выносится вперёд и с силой гребёт назад; тело и голова идут вместе с ней
					local side = i % 2 == 1 and 1 or -1
					local p = side > 0 and paw.FR or paw.FL
					local reach = k < 0.4 and smooth(k / 0.4) or 1 - smooth((k - 0.4) / 0.45) * 1.9
					reach *= st.calm
					local lift = (k < 0.5 and sin(k / 0.5 * pi) or 0) * st.calm
					p[2] += (0.95 * lift + (k > 0.85 and sin((k - 0.85) / 0.15 * pi) * 0.25 or 0)) * s
					p[3] -= 1.0 * reach * s * (k > 0.85 and (1 - k) / 0.15 or 1)
					p[5] -= 0.8 * lift
					local swing = sin(k * pi) * st.calm
					B[1] -= 0.24 * side * swing * s
					B[3] += (0.25 - 0.45 * reach) * swing * s -- кланяется вперёд за ногой и откатывается с гребком
					B[4] += 0.16 * lift
					B[6] += 0.15 * side * swing
					C[5] += 0.16 * side * reach * swing
					U[5] -= 0.18 * side * swing
					H[4] += 0.36 * lift - 0.24 * swing * (k > 0.5 and 1 or 0)
					H[5] += 0.32 * side * swing
					H[6] += 0.22 * side * swing
					J[4] -= 0.25 * swing
				end
			end
		else
			play(st.attacks % 2 == 1 and POUNCE_WINDUP or HOOK_WINDUP, u, st.calm, st.attacks % 4 >= 2, want, s)
			B[6] += sin(srv * 34) * 0.012 * u -- рычит: мелкая дрожь
			J[4] += sin(srv * 34) * 0.03 * u
		end
	end

	-- Удар волка
	if sAt and move ~= "charge" then
		local age = srv - sAt
		local n = st.attacks or 1
		local tr = n % 2 == 1 and POUNCE or HOOK
		if age >= 0 and age < tr.len then
			-- на Арене сервер ведёт его назад, и картинка прыгает вместе с ним. В лагере волк сразу идёт на героя:
			-- остаток движения гаснет
			local forth = st.gait and max(0, -st.gait.v.Z) / (8 * s) or 0
			st.forth = age > 0.3 and (st.forth or 0) + (min(1, forth) - (st.forth or 0)) * min(1, dt * 4) or 0 -- гаснет, а не обрывается
			play(tr, age, (1 - st.forth) * (1 - pain), n % 4 >= 2, want, s)
			if s > 1 then -- крупному волку до героя ближе: бросок короче, чтобы не пролетал насквозь
				B[3] /= s * s
				for _, p in pairs(paw) do
					p[3] /= s * s
				end
			end
			st.still = age < 0.78 and st.speed < 7 * s
			st.quick = age < 0.8
		end
	end

	-- Дотягивается до бегущего (reachTo ставит CreepLife): тело и лапы сдвигаются вместе
	local reach = st.reachTo or 0
	st.reach = (st.reach or 0) + (reach - (st.reach or 0)) * min(1, dt * (reach > (st.reach or 0) and 22 or 7))
	if st.reach > 0.02 then
		B[3] -= st.reach
		for _, p in pairs(paw) do
			p[3] -= st.reach
		end
	end

	-- Разбег кабана: галоп играет походка, здесь только таран — морда вниз, клыки вперёд
	if dash then
		H[4] -= 0.34
		C[4] -= 0.08
		J[4] -= 0.22
	elseif dashUntil > 0 and st.boar then
		local age = srv - ((st.ran or 0) > dashUntil and st.ran < dashUntil + 1 and st.ran or dashUntil)
		if age < GORE.len then
			play(GORE, age, 1, false, want, s)
			st.quick = age < 0.5
			st.still = age < 0.6
		end
	end

	if pain > 0 then
		play(HURT, sore, pain * (st.boar and 0.8 or 1), st.hurts % 2 == 0, want, s)
		st.quick = sore < 0.3
	end

	-- Рев: пока воздух идёт из пасти, дрожат голова, грудь и челюсть
	if st.roar and st.roar > 0 and st.roar < ROAR.len then
		play(ROAR, st.roar, 1, false, want, s)
		local k = smooth((st.roar - 0.84) / 0.1) * (1 - smooth((st.roar - 1.35) / 0.2))
		H[5] += (sin(st.roar * 21) * 0.10 + sin(st.roar * 67) * 0.025) * k
		H[6] += sin(st.roar * 58) * 0.03 * k
		J[4] += sin(st.roar * 71) * 0.07 * k
		C[6] += sin(st.roar * 49) * 0.018 * k
		T[5] += sin(st.roar * 17) * 0.25 * k
	end

	-- Оглушён: шатается на расставленных лапах, голова болтается, пасть приоткрыта
	local stun = attr(m, "StunUntil") or 0
	if stun > srv then
		local k = st.boar and dashUntil > 0 and smooth((srv - dashUntil - 0.55) / 0.3) or 1
		local a, b = sin(srv * 4), sin(srv * 3.1)
		B[1] += a * 0.28 * s * k
		B[2] -= 0.22 * s * k
		B[6] += a * 0.13 * k
		C[5] += b * 0.16 * k
		C[6] += sin(srv * 4 - 0.6) * 0.12 * k
		U[6] -= sin(srv * 4 - 0.6) * 0.10 * k
		H[4] += (sin(srv * 6.2) * 0.12 - 0.32) * k
		H[5] += b * 0.45 * k
		H[6] += sin(srv * 3.1 - 0.7) * 0.35 * k
		J[4] -= 0.28 * k
		for name, p in pairs(paw) do
			p[1] += ((name == "FL" or name == "BL") and -0.22 or 0.22) * s * k
		end
	end
end

------------------------------------------------------------------
-- Поза → суставы и кости
------------------------------------------------------------------
local function about(at, r)
	return CFrame.new(at) * r * CFrame.new(-at)
end
-- угол отрезка в плоскости лапы: 0 — вниз, плюс — вперёд
local function lean(y, z)
	return math.atan2(-z, -y)
end
local function wrap(a)
	return (a + pi) % (2 * pi) - pi
end

-- Нижние точки груди и брюха в покое
local BELLY = { boar = { V3(0, -1.16, -0.6), V3(0, -0.90, 0.9) }, wolf = { V3(0, -1.13, -0.9), V3(0, -0.92, 0.5) } }
-- Тело не выше, чем достают стоящие лапы, и не ниже, чем они складываются: иначе зверь, привставший в позе, висел бы над землёй
function Beast.settle(st, body, slope, ground)
	if not st.knees then
		return body
	end
	local sk, s, drop, lift = Beast.skeleton(st.boar), st.scale, 0, 0
	for _, leg in ipairs(sk.legs) do
		local n = leg.name
		local under = ground(n)
		local name = "Paw" .. n
		if under and Beast.full(st, name, 4) < 0.3 and Beast.full(st, name, 2) < 0.06 * s then
			local foot, girdle = sk.at[name] * s, leg.front and "Chest" or "Hips"
			local x = Beast.full(st, girdle, 4)
			local hip = body * (about(sk.at[girdle] * s, CFrame.Angles(clamp(x, -0.42, 0.42), 0, 0)) * (sk.at["Leg" .. n] * s))
			local z = foot.Z + Beast.full(st, name, 3)
			local d = V3(foot.X + Beast.full(st, name, 1), foot.Y + under - math.tan(slope) * (z - foot.Z), z) - hip
			local len = ((sk.at["Shin" .. n] - sk.at["Leg" .. n]).Magnitude + (sk.at["Hock" .. n] - sk.at["Shin" .. n]).Magnitude + (sk.at[name] - sk.at["Hock" .. n]).Magnitude) * s * 0.985
			local flat = math.sqrt(d.X * d.X + d.Z * d.Z)
			if flat < len then
				drop = max(drop, -d.Y - math.sqrt(len * len - flat * flat))
				lift = max(lift, 0.56 * len + d.Y) -- и не ниже, чем складываются
			end
		end
	end
	body = CFrame.new(0, drop > 0 and -min(drop, 0.6 * s) or min(lift, 0.6 * s), 0) * body
	-- брюхо и грудь не ложатся на склон: припадающий зверь держится над землёй
	local rise = 0
	for _, at in ipairs(st.boar and BELLY.boar or BELLY.wolf) do
		local front = at.Z < 0
		local a, b = ground(front and "FL" or "BL"), ground(front and "FR" or "BR")
		if a and b then
			local girdle = front and "Chest" or "Hips"
			local p = body * (about(sk.at[girdle] * s, CFrame.Angles(clamp(Beast.full(st, girdle, 4), -0.42, 0.42), 0, 0)) * (at * s))
			local foot = sk.at[front and "PawFL" or "PawBL"]
			rise = max(rise, (foot.Y - 0.16) * s + (a + b) / 2 - math.tan(slope) * (p.Z - foot.Z * s) - p.Y)
		end
	end
	return CFrame.new(0, min(rise, 1.6 * s), 0) * body
end

-- Нижние точки волчьего хвоста в покое: первая на самом хвосте, остальные на кончике
local TAIL = { V3(0, -1.45, 2.4), V3(0, -1.55, 3.0), V3(0, -1.15, 3.7) }

-- body — место тела в осях корня; ground(name) — земля под лапой относительно подошвы в покое (nil — не знаем).
-- set(имя, own, whole): own — поворот от старшей кости, whole — он же от тела (для сустава и старой модели).
function Beast.solve(st, body, slope, ground, set)
	local sk, s = Beast.skeleton(st.boar), st.scale
	local function full(name, c)
		return Beast.full(st, name, c)
	end
	local function turn(name)
		return CFrame.new(full(name, 1), full(name, 2), full(name, 3)) * CFrame.Angles(full(name, 4), full(name, 5), full(name, 6))
	end
	local function back(name) -- спина живого зверя дальше этого не гнётся
		return CFrame.Angles(clamp(full(name, 4), -0.42, 0.42), clamp(full(name, 5), -0.34, 0.34), clamp(full(name, 6), -0.30, 0.30))
	end
	local function frameOf(name, motion) -- движение относительно тела → поворот сустава каркаса
		local at = hinge(name, st.boar) * s
		return CFrame.new(-at) * motion * CFrame.new(at)
	end
	local girdle = {}
	for _, name in ipairs({ "Chest", "Hips" }) do
		local r = st.knees and back(name) or CFrame.identity
		girdle[name] = about(sk.at[name] * s, r)
		set(name, r, r)
	end
	local function joint(name)
		local r, at = turn(name), sk.at[name] * s
		set(name, r, frameOf(name, girdle[name == "Tail" and "Hips" or "Chest"] * about(at, r)))
	end
	if st.knees then -- голову поворачивает вся шея, а не один затылок
		local h = {}
		for c = 4, 6 do
			h[c] = clamp(full("Head", c), -1.1, 1.1)
		end
		local a, b = sk.at.Neck * s, sk.at.Head * s
		local neck, head
		local floor, chin = ground("FL"), (st.boar and V3(0, -0.62, -3.0) or V3(0, 0.50, -3.2)) * s
		for _ = 1, 12 do
			neck = CFrame.Angles(h[4] * 0.45 + full("Neck", 4), h[5] * 0.45 + full("Neck", 5), h[6] * 0.35 + full("Neck", 6))
			head = CFrame.Angles(h[4] * 0.55, h[5] * 0.55, h[6] * 0.65)
			-- морда не уходит в пол: если достала, шея приподнимается
			local at = body * girdle.Chest * about(a, neck) * about(b, head) * chin
			if not floor or at.Y > (sk.at.PawFL.Y - 0.2) * s + floor - math.tan(slope) * (at.Z - sk.at.PawFL.Z * s) then
				break
			end
			h[4] += 0.09
		end
		set("Neck", neck, neck)
		set("Head", head, frameOf("Head", girdle.Chest * about(a, neck) * about(b, head)))
	else
		joint("Head")
	end
	if not st.boar then
		for _, name in ipairs({ "EarL", "EarR" }) do
			local r = turn(name)
			set(name, r, frameOf(name, about(sk.at[name] * s, r)))
		end
		-- хвост длинный: в прыжке и на задних лапах уходил бы в пол, поэтому приподнимается ровно настолько, чтобы лечь на него
		local tail, tip = turn("Tail"), turn("TailTip")
		local a, b, floor = sk.at.Tail * s, sk.at.TailTip * s, st.knees and (ground("BL") or ground("BR"))
		if floor then
			local rear = body * girdle.Hips
			local base = (sk.at.PawBL.Y - 0.25) * s + floor
			-- свисающий отвесно сначала отводится назад: иначе он поднимался бы под брюхо
			local hang = rear * about(a, tail) * b - rear * a
			local up = clamp(math.atan2(-hang.Y, hang.Z) - 0.9, 0, 1.4)
			for _ = 1, 8 do
				local whole = rear * about(a, CFrame.Angles(-up, 0, 0) * tail)
				local deep, far = 0, 1
				local last = whole * about(b, CFrame.Angles(-up * 0.4, 0, 0) * tip)
				for i, low in ipairs(TAIL) do
					local at = (i == 1 and whole or last) * (low * s)
					local d = base - math.tan(slope) * (at.Z - sk.at.PawBL.Z * s) - at.Y
					if d > deep then
						deep, far = d, max(1.2 * s, abs(at.Z - (rear * a).Z))
					end
				end
				if deep < 0.02 * s then
					break
				end
				up = min(up + deep / far, 2.2)
			end
			tail, tip = CFrame.Angles(-up, 0, 0) * tail, CFrame.Angles(-up * 0.4, 0, 0) * tip
		end
		set("Tail", tail, frameOf("Tail", girdle.Hips * about(a, tail)))
		set("TailTip", tip, tip)
	end
	local jaw = turn("Jaw")
	if not st.boar then -- в покое волк скалится сжатыми зубами: дальше челюсти вверх некуда
		jaw = CFrame.Angles(min(0, full("Jaw", 4)), 0, 0)
	end
	set("Jaw", jaw, jaw)

	for _, leg in ipairs(sk.legs) do
		local n = leg.name
		local g = girdle[leg.front and "Chest" or "Hips"]
		local frame = body * g
		local hip, knee, foot = sk.at["Leg" .. n] * s, sk.at["Shin" .. n] * s, sk.at["Paw" .. n] * s
		local p = {}
		for c = 1, 6 do
			p[c] = full("Paw" .. n, c)
		end
		local shift = V3(p[1], p[2], p[3])
		local fly = frame * (foot + shift)
		local to, air = fly, 1
		local under = ground(n)
		if under then
			air = clamp(p[4], 0, 1)
			local floor = foot.Y + under - math.tan(slope) * p[3]
			to = V3(foot.X + p[1], floor + p[2], foot.Z + p[3]):Lerp(fly, air)
			floor = foot.Y + under - math.tan(slope) * (to.Z - foot.Z) -- под самой лапой, куда бы она ни улетела
			if to.Y < floor then
				to = V3(to.X, floor, to.Z)
			end
		end
		local d = frame:PointToObjectSpace(to) - hip
		local d0 = foot - hip
		-- в сторону отводит бедро, вперёд-назад и вверх работает пара бедро — колено
		local roll = clamp(math.atan2(d.X, -d.Y) - math.atan2(d0.X, -d0.Y), -0.7, 0.7)
		if d.Y > -0.2 * s then
			roll = 0 -- лапа задрана к телу: отводить нечего
		end
		local side = CFrame.Angles(0, 0, roll)
		local e = side:PointToObjectSpace(d)
		local aim = lean(e.Y, e.Z)
		local far = max(0.05 * s, math.sqrt(e.Y ^ 2 + e.Z ^ 2))
		if st.knees then
			local ankle = sk.at["Hock" .. n] * s
			local ka, kb, kc = knee - hip, ankle - knee, foot - ankle
			local a, b, c = math.sqrt(ka.Y ^ 2 + ka.Z ^ 2), math.sqrt(kb.Y ^ 2 + kb.Z ^ 2), math.sqrt(kc.Y ^ 2 + kc.Z ^ 2)
			local pitch = math.asin(clamp(frame.LookVector.Y, -1, 1))
			-- нижнее звено: наклон в мире от выноса лапы и приседания; не дотягивается — распрямляется к стопе
			local away = clamp((d0.Z - d.Z) / s, -1.6, 1.6)
			local squat = clamp((d0.Magnitude - far) / s, 0, 1)
			local low0 = lean(kc.Y, kc.Z) + clamp(HOCK * away + p[6] + (leg.front and 0 or 0.35) * squat, -1.5, 1.5) - pitch
			local low, hy, hz, hd
			local full_, tight = (a + b) * 0.992, abs(a - b) + 0.12 * s
			for i = 0, 8 do
				low = low0 + wrap(aim - low0) * i / 8
				hy, hz = e.Y + cos(low) * c, e.Z + sin(low) * c
				hd = math.sqrt(hy * hy + hz * hz)
				if hd <= full_ then
					break
				end
			end
			local reach = clamp(hd, tight, full_)
			local to2 = lean(hy, hz)
			-- всё ещё не дотягивается или прижата к телу: плечо немного едет вслед, верх уходит в тело
			local slide = clamp(hd - reach, -0.5 * s, 0.22 * s)
			local open = math.acos(clamp((a * a + reach * reach - b * b) / (2 * a * reach), -1, 1))
			local thigh = to2 + leg.bend * open
			local r1 = wrap(thigh - lean(ka.Y, ka.Z))
			-- бедро дальше живого не проворачивается; упёрлось — остаётся на той же стороне, иначе лапа мечется
			st.thigh = st.thigh or {}
			if abs(r1) > 1.75 then
				r1 = ((st.thigh[n] or r1) < 0 and -1 or 1) * 1.75
				thigh = lean(ka.Y, ka.Z) + r1
			end
			local ky, kz = -cos(thigh) * a, -sin(thigh) * a
			local shin = lean(-cos(to2) * reach - ky, -sin(to2) * reach - kz)
			local r2, r3 = wrap(shin - lean(kb.Y, kb.Z)), wrap(low - lean(kc.Y, kc.Z))
			local bend, up = wrap(r3 - r2), 0
			-- Сколько гнётся запястье или скакательный сустав. Под весом лапа ниже локтя прямая, а скакательный чуть
			-- прямее, чем в покое: приседает зверь плечом и коленом. Поднятая лапа складывается свободно
			local high = under and to.Y - (foot.Y + under - math.tan(slope) * (to.Z - foot.Z)) or max(0, p[2]) -- земли не знаем (заставка матча): судим по самой позе
			local free = max(under and air or clamp(p[4], 0, 1), smooth(high / (0.7 * s)))
			local least, most = -1.3 * free - 0.75 * (1 - free), 0.35 * free - 0.50 * (1 - free)
			if leg.front then
				least, most = -1.75 * free - 0.06 * (1 - free), 1.75 * free + 0.26 * (1 - free)
			end
			if bend < least or bend > most then
				-- сустав упёрся: голень с пястью теперь одно звено, и лапа решается заново из двух
				bend = clamp(bend, least, most)
				local cy, cz = kc.Y * cos(bend) - kc.Z * sin(bend), kc.Y * sin(bend) + kc.Z * cos(bend)
				local ly, lz = kb.Y + cy, kb.Z + cz
				local l = math.sqrt(ly * ly + lz * lz)
				reach = clamp(far, abs(a - l) + 0.04 * s, (a + l) * 0.995)
				to2, slide = aim, clamp(far - reach, -0.5 * s, 0.22 * s)
				open = math.acos(clamp((a * a + reach * reach - l * l) / (2 * a * reach), -1, 1))
				thigh = to2 + leg.bend * open
				r1 = wrap(thigh - lean(ka.Y, ka.Z))
				if abs(r1) > 1.9 then
					r1 = (r1 < 0 and -1 or 1) * 1.9
					thigh = lean(ka.Y, ka.Z) + r1
				end
				ky, kz = -cos(thigh) * a, -sin(thigh) * a
				r2 = wrap(lean(-cos(to2) * reach - ky, -sin(to2) * reach - kz) - lean(ly, lz))
				r3 = r2 + bend
			end
			st.thigh[n] = r1
			-- стопа на земле лежит по склону, в воздухе свисает и подгибается
			local toe = clamp((slope - r3 - pitch) * (1 - 0.65 * air) + p[5], -1.4, 1.4)
			if under then -- пальцы свисают круче, чем стопа поднята: иначе уходят в пол
				up = clamp(up + 0.42 * s * max(0, -sin(toe + r3 + pitch - slope)) - high, up, 0.4 * s)
			end
			local own = side * CFrame.new(0, up - cos(to2) * slide, -sin(to2) * slide) * CFrame.Angles(r1, 0, 0)
			set("Leg" .. n, own, frameOf("Leg" .. n, g * CFrame.new(hip) * own * CFrame.new(-hip)))
			set("Shin" .. n, CFrame.Angles(wrap(r2 - r1), 0, 0))
			set("Hock" .. n, CFrame.Angles(bend, 0, 0))
			set("Paw" .. n, CFrame.Angles(toe, 0, 0))
		else
			local own = side * CFrame.new(V3(0, -cos(aim), -sin(aim)) * clamp(far - math.sqrt(d0.Y ^ 2 + d0.Z ^ 2), -1.1 * s, 0.4 * s))
				* CFrame.Angles(wrap(aim - lean(d0.Y, d0.Z)), 0, 0)
			set("Leg" .. n, own, frameOf("Leg" .. n, g * CFrame.new(hip) * own * CFrame.new(-hip)))
		end
	end
end

------------------------------------------------------------------
-- Копия зверя в показе Арены (TrialBoss): те же движения без суставов и сглаживания
------------------------------------------------------------------
-- bones — { [имя] = { кость, поворот в покое, обратный } } со всеми костями skeleton; model — откуда читать атрибуты
function Beast.actor(model, boar, scale, bones)
	local st = { model = model, boar = boar, scale = scale, bones = bones, knees = true, phase = 0, seed = 3.1, look = 0, speed = 0, pose = {}, goal = {} }
	for name in pairs(Beast.skeleton(boar).at) do
		st.pose[name] = { 0, 0, 0, 0, 0, 0 }
	end
	st.pose.Body = { 0, 0, 0, 0, 0, 0 }
	return st
end

local function flatFloor()
	return 0
end
-- cf — рамка корня, roar — сколько секунд идёт рев (nil — не ревёт), scene(want) — сценка перед боем (BossActs)
-- прибавляет своё к позе. Возвращает место тела в осях корня
function Beast.act(st, cf, now, dt, roar, scene)
	st.roar = roar
	Beast.move(st, cf, dt)
	st.speed = st.gait.v.Magnitude
	for _, p in pairs(st.pose) do
		for i = 1, 6 do
			p[i] = 0
		end
	end
	local spare = st.goal
	local function want(name)
		spare[name] = st.pose[name] or spare[name] or { 0, 0, 0, 0, 0, 0 } -- у кабана нет хвоста и ушей
		return spare[name]
	end
	Beast.pose(st, now, now, dt, want, 0)
	if scene then
		scene(want)
	end
	local function b(c)
		return Beast.full(st, "Body", c)
	end
	local body = CFrame.new(b(1), b(2), b(3)) * CFrame.Angles(b(4), b(5), b(6))
	body = Beast.settle(st, body, 0, flatFloor)
	Beast.solve(st, body, 0, flatFloor, function(name, own)
		local bone = st.bones[name]
		if bone then
			bone[1].Transform = bone[3] * own * bone[2]
		end
	end)
	return body
end

return Beast
