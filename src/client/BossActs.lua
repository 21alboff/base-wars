-- ModuleScript "BossActs" -> StarterPlayerScripts.Client
-- Сценка каждого босса перед боем (просьба ilias 24.12: волк принюхивается, кабан рыпается, тролль спросонья разминает
-- пальцы). Играет её TrialBoss между выходом из ворот и рёвом, движения костей считают BeastPose и GiantPose.
-- На бой не влияет: босс в это время ещё ждёт на сервере.
--
-- Сценка: роли по номеру существа в бою (TrialRules.Levels, pack) и камера.
--   роль = Acts.role(кадры, { each =, cues =, len = }), len — длина сценки, если она не Acts.LEN
--   sign — имя кистью в кадре (BossSign), секунды от начала сценки
--   warp — сценка под музыку: { { секунда сценки, доля от выхода из ворот }, … }, между точками время идёт ровно. Удары
--   музыки стоят на этих долях (TrialBosses.Own, tools/music/boss_themes.py). После последней точки — крупный план с именем:
--   named = { from = секунда, roles =, shots = }, время там идёт с нуля.
--   кадр = { время, { канал = { числа } }, ход } — канал пишется только там, где меняется: между своими кадрами он
--   плавно идёт от числа к числу, после последнего держится, а к концу сценки сам возвращается в покой.
--   ход: "out" — рывком и гаснет, "in" — разгоняется, "line" — ровно, иначе мягко.
-- Каналы зверя — как в дорожках BeastPose: Body { x, y, z, rx, ry, rz }; Chest, Hips, Head, Jaw, Tail, TailTip, Ears
-- { rx, ry, rz }; лапы FL, FR, BL, BR { x, y, z, воздух, подгиб }.
-- Каналы великана: Body; Head, ArmL… { rx, ry, rz }; CurlL, CurlR { пальцы, большой, веер, волна, фаза, указательный }; Jaw { открыта };
-- Face { веки, брови вверх, хмурость, разница бровей, взгляд вбок, взгляд вверх }; GrabL, GrabR { x, y, z запястья,
-- куда смотрят пальцы x, y, z, куда ладонь x, y, z }; Plant { 1 } — дубина стоит на песке.
-- У всех: Root { вбок, вглубь, поворот } — куда отошёл от своего места.
-- Перед −Z, правый бок +X, верх +Y, поворот вокруг X положительный — перед вверх. Стороны написаны для того, кто стоит
-- слева от товарища: правого BossActs отражает сам.

local Bosses = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("TrialBosses"))

local Acts = {}
local sin, cos, max, min, clamp, pi = math.sin, math.cos, math.max, math.min, math.clamp, math.pi

Acts.LEN = 4.4 -- длина сценки, пока её не растянула музыка (warp)
local RISE = 0.45 -- за столько до своего первого кадра канал выходит из покоя
local BACK = 0.35 -- за столько до конца все каналы идут в покой

local function smooth(x)
	x = clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

local function role(keys, more)
	more = more or {}
	local LEN = more.len or Acts.LEN
	local channels = {}
	for _, k in ipairs(keys) do
		for name, v in pairs(k[2]) do
			local list = channels[name]
			if not list then
				list = {}
				channels[name] = list
			end
			table.insert(list, { k[1], table.clone(v), k[3] })
		end
	end
	for name, list in pairs(channels) do
		local n = 0
		for _, k in ipairs(list) do
			n = max(n, #k[2])
		end
		local grab = name == "GrabL" or name == "GrabR"
		for _, k in ipairs(list) do
			for i = 1, n do
				k[2][i] = k[2][i] or 0
			end
			if grab then
				k[2][10] = 1 -- вес: кисть тянется к месту
			end
		end
		local function rest(near) -- покой: ноль, а кисть просто отпускает своё место
			local v = grab and table.clone(near) or table.create(n, 0)
			v[grab and 10 or n + 1] = 0
			return v
		end
		local first = list[1]
		if first[1] > 0 then
			local from = max(0, first[1] - RISE)
			table.insert(list, 1, { from, rest(first[2]) })
			if from > 0 then
				table.insert(list, 1, { 0, rest(first[2]) })
			end
		end
		local last = list[#list]
		if last[1] < LEN - BACK then
			table.insert(list, { LEN - BACK, last[2] })
		end
		if last[1] < LEN then
			table.insert(list, { LEN, rest(last[2]) })
		end
	end
	return { channels = channels, each = more.each, cues = more.cues or {} }
end

local function value(list, t, out)
	local i = 1
	while i < #list - 1 and t >= list[i + 1][1] do
		i += 1
	end
	local a, b = list[i], list[i + 1]
	local k = clamp((t - a[1]) / max(1e-3, b[1] - a[1]), 0, 1)
	if b[3] == "out" then
		k = 1 - (1 - k) * (1 - k)
	elseif b[3] == "in" then
		k = k * k
	elseif b[3] ~= "line" then
		k = smooth(k)
	end
	for c = 1, #a[2] do
		out[c] = a[2][c] + ((b[2][c] or 0) - a[2][c]) * k
	end
	return out
end

local SIX = { Body = true, CurlL = true, CurlR = true, Face = true }
local PAW = { FL = "FR", FR = "FL", BL = "BR", BR = "BL" }
local out = {}

-- Сдвиг и поворот от своего места: { x, z, yaw } в стадах при scale 1
function Acts.root(r, t, w, mirror)
	local list = r.channels.Root
	if not list then
		return 0, 0, 0
	end
	table.clear(out)
	local v = value(list, t, out)
	local side = mirror and -1 or 1
	return v[1] * w * side, v[2] * w, v[3] * w * side
end

-- Прибавляет сценку к позе. want(имя) — шесть чисел сустава; s — размер существа (сдвиги зверя в стадах).
-- w — вес (короткий показ начинает сценку с середины), mirror — зеркально
function Acts.beast(r, t, w, mirror, s, want)
	for name, list in pairs(r.channels) do
		if name == "Root" then
			continue
		end
		table.clear(out)
		local v = value(list, t, out)
		local paw = PAW[name] ~= nil
		local body = paw or name == "Body"
		local into = paw and { "Paw" .. (mirror and PAW[name] or name) } or name == "Ears" and { "EarL", "EarR" } or { name }
		for _, to in ipairs(into) do
			local p = want(to)
			for c = 1, body and #list[1][2] or 3 do
				local x = (v[c] or 0) * w
				local at = body and c or c + 3
				if c <= 3 and body then
					x *= s
				end
				if mirror and (at == 1 or not paw and at >= 5) then
					x = -x
				end
				p[at] = (p[at] or 0) + x
			end
		end
	end
	if r.each then
		r.each(t, w, want, mirror and -1 or 1)
	end
end

-- То же для великана: p — поза GiantPose. Возвращает места кистей и дубины
local PLANT = CFrame.new(3.75, 4.55, -1.15) * CFrame.Angles(math.rad(-68), 0, 0) -- рукоять вверху, шипы в песке
function Acts.giant(r, t, w, p)
	local held = {}
	for name, list in pairs(r.channels) do
		if name == "Root" then
			continue
		end
		table.clear(out)
		local v = value(list, t, out)
		if name == "GrabL" or name == "GrabR" then
			local goal = table.clone(v)
			goal[10] *= w
			held[string.sub(name, 5)] = goal
		elseif name == "Plant" then
			held.plant = { PLANT, v[1] * w }
		else
			local shift = SIX[name] and 0 or 3
			for c = 1, min(6 - shift, #v) do
				p[name][c + shift] += v[c] * w
			end
		end
	end
	if r.each then
		r.each(t, w, function(name)
			return p[name]
		end, 1)
	end
	return held
end

-- Доля сценки: t0 — сколько секунд она идёт, short — какой кусок играет короткий показ ({ с, по }).
-- Возвращает время внутри сценки, вес и роли; nil — не играет
local function scene(act, t0) -- время показа → время сценки, роли и планы: сама сценка или крупный план с именем
	local named = act.named
	if named and t0 >= named.from then
		return t0 - named.from, named
	end
	local warp = act.warp
	if not warp then
		return t0, act
	end
	local i = 1
	while i < #warp - 1 and t0 >= warp[i + 1][2] do
		i += 1
	end
	local a, b = warp[i], warp[i + 1]
	return a[1] + (b[1] - a[1]) * (t0 - a[2]) / (b[2] - a[2]), act
end
function Acts.at(act, t0, len, full)
	if not act or t0 <= 0 or t0 >= len then
		return nil
	end
	if full then
		local t, part = scene(act, t0)
		return t, 1, part.roles
	end
	local from, to = act.short[1], act.short[2]
	local t = from + t0 * (to - from) / len
	return t, smooth(t0 / 0.3) * (1 - smooth((t0 - len + 0.3) / 0.3)), act.roles
end

-- Кто в сценке отражён. order — номер существа, xs — где каждый стоит вбок от главного, в осях главного.
-- Сценка написана для того, кто стоит слева от товарища
function Acts.mirror(act, order, xs)
	local own, first, second = xs[order], xs[1], xs[2] or xs[1]
	if act.middle then
		if order <= 2 then
			return own > (order == 1 and second or first)
		end
		return own > (first + second) / 2
	elseif order == 1 then -- вожак сначала смотрит на второго
		return second > first
	end
	return own > first
end

-- Камера сценки: глаз, точка взгляда, угол и ширина кадра, под которую он поставлен. now — секунда от начала сценки, stage — место главного босса, k — его размер
local function shotAt(shots, now, calm)
	local shot = shots[1]
	for _, other in ipairs(shots) do
		shot = now >= other[1] and other or shot
	end
	return shot, calm and 1 or smooth((now - shot[1]) / (shot[2] - shot[1]))
end
local function fovOf(shot, a)
	return shot.fov + ((shot.fovTo or shot.fov) - shot.fov) * a
end
-- Планы до сценки (act.entry), пока босс идёт: now — секунды от выхода, away — сколько стадов ему осталось
function Acts.entry(act, now, stage, k, away, calm)
	local shot, a = shotAt(act.entry, now, calm)
	local function put(p, ahead)
		return stage * Vector3.new(p[1] * k, p[2] * k, p[3] * k + ahead)
	end
	local ahead = shot.follow and away or 0
	local ride = shot.ride and ahead or 0 -- ride: и сама камера едет вместе с боссом
	return put(shot.eye, ride):Lerp(put(shot.to, ride), a), put(shot.look, ahead):Lerp(put(shot.lookTo or shot.look, ahead), a), fovOf(shot, a), shot.wide
end
function Acts.camera(act, now, stage, k, xs, calm) -- calm: камера не едет, только меняются планы
	local part
	now, part = scene(act, now)
	local shot, a = shotAt(part.shots, now, calm)
	-- в общих планах x — от главного к середине пары (1), иначе в размерах босса
	local mid = act.middle and ((xs[2] or 0) - xs[1]) / 2 / act.middle
	local function put(p)
		return stage * Vector3.new(p[1] * (mid or k), p[2] * k, p[3] * k)
	end
	return put(shot.eye):Lerp(put(shot.to), a), put(shot.look):Lerp(put(shot.lookTo or shot.look), a), fovOf(shot, a), shot.wide
end

------------------------------------------------------------------
-- Общие куски
------------------------------------------------------------------
-- вес отрезка [a, b] с мягкими краями
local function span(t, a, b, soft)
	soft = soft or 0.12
	return smooth((t - a) / soft) * (1 - smooth((t - b + soft) / soft))
end
-- рычит: дрожат губа, голова и холка
local function snarl(t, k, want)
	want("Jaw")[4] += (sin(t * 71) * 0.045 + sin(t * 43) * 0.03) * k
	want("Head")[6] += sin(t * 58) * 0.016 * k
	want("Chest")[6] += sin(t * 49) * 0.012 * k
end
-- нюхает: короткие вдохи, нос и челюсть подёргиваются
local function sniff(t, k, want)
	local a = max(0, sin(t * 24))
	want("Head")[4] += (a * 0.09 - 0.03) * k
	want("Jaw")[4] -= a * 0.05 * k
	want("Chest")[4] += a * 0.035 * k
end
-- крадётся на месте: лопатки ходят по очереди
local function creep(t, k, want)
	want("Chest")[6] += sin(t * 7) * 0.11 * k
	want("Hips")[6] -= sin(t * 7) * 0.08 * k
	want("Body")[2] += sin(t * 14) * 0.03 * k
end

local LOW = { Body = { 0, -0.66, 0.15, 0.03 }, Chest = { -0.22 }, Head = { 0.10 }, Jaw = { -0.42 }, Ears = { -0.9 }, Tail = { 0.35 }, TailTip = { 0.2 } }

------------------------------------------------------------------
-- 1. Серый волк: идёт по следу носом, замирает, находит героя глазами, скалится и припадает к песку
------------------------------------------------------------------
local LEVELS = {}
LEVELS[1] = {
	short = { 1.75, 4.1 },
	roles = {
		role({
			{ 0.35, { Body = { 0, -0.42, 0, -0.16 }, Chest = { -0.34 }, Head = { -0.62, 0.30 }, Tail = { -0.3 }, Ears = { 0.1 }, Root = { 0, 0, 0 } } },
			{ 0.95, { Head = { -0.66, -0.36 }, Chest = { -0.36, -0.14 }, Root = { -0.9, -0.2, 0.42 } } },
			{ 1.45, { Head = { -0.60, 0.20 }, Chest = { -0.34, 0.10 }, Root = { -0.55, -0.35, 0.12 }, Body = { 0, -0.42, 0, -0.16 }, Ears = { 0.1 }, Tail = { -0.3 } } },
			{ 1.62, { Head = { -0.52, 0 }, Ears = { 0.35 }, Tail = { 0.25 } }, "out" }, -- замер: уши торчком
			{ 1.95, { Head = { -0.52, 0 }, Chest = { -0.34 }, Body = { 0, -0.42, 0, -0.16 }, Ears = { 0.35 }, Tail = { 0.25 } } },
			{ 2.12, { Head = { 0.06, 0 }, Chest = { 0.02 }, Body = { 0, -0.08, 0, 0 } }, "out" }, -- вскинул голову: вот он
			{ 2.55, { Head = { 0.05, 0, 0.18 }, Chest = { 0.02 }, Body = { 0, -0.08, 0, 0 }, Ears = { 0.3 }, Jaw = { 0 }, Tail = { 0.25 }, Root = { -0.55, -0.35, 0.12 } } },
			{ 2.75, { Head = { 0.04, 0, 0.05 }, Jaw = { -0.34 }, Ears = { -0.5 } } }, -- облизнулся и оскалился
			{ 2.92, { Jaw = { -0.10 } } },
			{ 3.30, LOW },
			{ 3.45, { Root = { -0.55, -0.35, 0.05 } } },
			{ 4.00, { Root = { 0, -1.5, 0 }, Body = { 0, -0.74, 0.1, 0.03 } } }, -- крадётся на героя
			{ 4.40, { Root = { 0, 0, 0 } } },
		}, { each = function(t, w, want)
			sniff(t, span(t, 0.3, 1.5) * w, want)
			snarl(t, span(t, 2.7, 4.3) * w, want)
			creep(t, span(t, 3.2, 4.2) * w, want)
			want("EarL")[5] += span(t, 2.2, 2.42, 0.06) * 0.5 * w -- дёрнул ухом
		end, cues = { { 0.45, "sniff" }, { 0.75, "sniff" }, { 1.15, "sniff" }, { 2.8, "snarl" } } }),
	},
	shots = {
		{ 0, 1.98, eye = { -4.6, 1.1, -5.6 }, to = { -3.5, 0.9, -5.0 }, look = { -0.6, 1.5, -2.2 }, fov = 46 },
		{ 1.98, 2.95, eye = { -0.1, 2.3, -7.2 }, to = { -0.4, 2.3, -6.0 }, look = { -0.5, 2.5, -1.5 }, fov = 42 },
		{ 2.95, 4.4, eye = { 1.6, 0.75, -7.6 }, to = { 0.7, 0.65, -7.2 }, look = { -0.2, 1.7, -1.6 }, fov = 46 },
	},
}

------------------------------------------------------------------
-- 2. Пара волков: рыкнули друг на друга из-за добычи, куснули воздух, и оба разом повернулись к герою
------------------------------------------------------------------
local function rival(first)
	local d = first and 0 or 0.45 -- второй огрызается в ответ
	return role({
		{ 0.30, { Head = { 0.05, 0 }, Root = { 0, 0, 0 } } },
		{ 0.70, { Root = { 0.9, 0, -0.85 }, Head = { 0.02, -0.45 }, Ears = { -0.4 } } }, -- косится на соседа
		{ 0.95 + d, { Body = { 0, -0.25, 0.25, 0 }, Jaw = { -0.15 }, Head = { 0.10, -0.40 }, FR = { 0, 0, 0, 0 } } },
		{ 1.12 + d, { Body = { 0, -0.05, -0.95, 0.05 }, Jaw = { -0.72 }, Head = { 0.12, -0.35 }, Ears = { -1 }, FR = { 0, 0.35, -0.6, 0.6 } }, "in" }, -- выпад
		{ 1.22 + d, { Jaw = { 0.05 } }, "in" }, -- щёлк зубами
		{ 1.50 + d, { Body = { 0, -0.40, 0.35, 0 }, Head = { 0.05, -0.35 }, Jaw = { -0.35 }, FR = { 0, 0, 0, 0 } } },
		{ 1.62 + 0.45 - d, { Body = { 0, -0.45, 0.65, 0.10 }, Head = { 0.25, -0.2 } }, "out" }, -- отдёрнулся от чужого выпада
		{ 2.20, { Body = { 0, -0.35, 0.1, 0 }, Head = { 0.05, -0.40 }, Jaw = { -0.40 }, Root = { 0.9, 0, -0.85 }, Ears = { -0.9 } } },
		{ 2.45, { Head = { 0.12, 0.72 }, Jaw = { -0.05 }, Ears = { 0.3 } }, "out" }, -- одновременно: голова к герою
		{ 2.80, { Head = { 0.12, 0.72 }, Root = { 0.9, 0, -0.85 }, Body = { 0, -0.35, 0.1, 0 }, Ears = { 0.3 }, Jaw = { -0.05 } } },
		{ 3.25, { Root = { 0.4, -0.3, -0.42 }, Head = LOW.Head, Body = LOW.Body, Chest = LOW.Chest, Jaw = LOW.Jaw, Ears = LOW.Ears, Tail = LOW.Tail } },
		{ 3.95, { Root = { 0.3, -1.3, -0.45 } } },
		{ 4.40, { Root = { 0, 0, 0 } } },
	}, { each = function(t, w, want)
		snarl(t, (span(t, 0.7, 2.4) + span(t, 3.0, 4.3)) * w, want)
		creep(t, span(t, 3.1, 4.2) * w, want)
	end, cues = { { 1.05 + d, "snarl" }, { 1.2 + d, "snap" } } })
end
LEVELS[3] = {
	short = { 2.0, 4.1 },
	roles = { rival(true), rival(false) },
	shots = {
		{ 0, 2.3, eye = { 6, 2.2, -11.5 }, to = { 6, 1.9, -9.8 }, look = { 6, 1.9, 0 }, fov = 52 }, -- между ними
		{ 2.3, 4.4, eye = { 6, 0.8, -10.6 }, to = { 6, 0.7, -9.6 }, look = { 6, 1.9, 0 }, fov = 56 },
	},
	middle = 6, -- столько от главного до середины пары: x камеры отмерен в стадах
}

------------------------------------------------------------------
-- 3. Кабан: фыркает, мотает рылом и топчется на месте, вбивая копыта в песок
------------------------------------------------------------------
-- переваливается на месте: вес на одну сторону, другое копыто бьёт в песок, рыло мотает навстречу
local function boarStamp(t0, side)
	local d, up = side, side > 0 and "FL" or "FR"
	local low = { 0.16 * d, -0.42, 0.05, -0.05, -0.05 * d, -0.10 * d }
	return {
		{ t0, { Body = low, Chest = { -0.08, 0.10 * d, 0 }, Hips = { 0, -0.08 * d, 0 }, Head = { 0.02, 0.30 * d, 0.24 * d }, [up] = { 0, 0.62, -0.35, 0, -0.5 }, Root = { 0, 0, 0 } } },
		{ t0 + 0.13, { Body = { 0.04 * d, -0.52, 0, -0.08, 0, 0.05 * d }, Chest = { -0.14 }, Head = { -0.24, -0.12 * d, -0.10 * d }, [up] = { 0, 0, -0.10, 0, 0 } }, "in" },
	}
end
local function snorter(d)
	return {
		{ 0.25 + d, { Head = { -0.30 }, Body = { 0, -0.15, 0, -0.04 }, Root = { 0, 0, 0 } } },
		{ 0.45 + d, { Head = { 0.22, 0.15 }, Jaw = { -0.30 }, Chest = { 0.08 } }, "out" },
		{ 0.62 + d, { Head = { -0.20, -0.35, 0.30 }, Jaw = { -0.10 } } }, -- отряхивает голову
		{ 0.76 + d, { Head = { -0.15, 0.35, -0.30 } } },
		{ 0.90 + d, { Head = { -0.20, -0.25, 0.22 }, Chest = { -0.08 } } },
		{ 1.10 + d, { Head = { -0.25, 0 }, Body = { 0, -0.45, 0.1, -0.05 }, Jaw = { -0.16 }, Root = { 0, 0, 0 } } },
	}
end
local function joined(...)
	local all = {}
	for _, list in ipairs({ ... }) do
		for _, k in ipairs(list) do
			table.insert(all, k)
		end
	end
	return all
end
local function grunt(t, w, want)
	local a = span(t, 1.0, 4.2)
	want("Head")[4] += sin(t * 31) * 0.02 * a * w
	want("Jaw")[4] += sin(t * 37) * 0.05 * a * w
	want("Body")[2] += sin(t * 12) * 0.03 * a * w
end
-- Сценка самого кабана (был третьей аркой до 25.12.2026) — в коммите 236e73f; эти движения берут «Два секача»

------------------------------------------------------------------
-- 4. Вожак и стая: оглянулся на одного, рыкнул, и волки прижались к песку; потом медленно поднял глаза на героя
------------------------------------------------------------------
local function cower(at, up)
	return {
		{ 0.4, { Head = { 0.05, -0.3 }, Root = { 0, 0, -0.4 } } },
		{ at - 0.15, { Head = { 0.12, -0.35 }, Ears = { 0.2 }, Tail = { 0.1 } } }, -- тянется вперёд вожака
		{ at + 0.12, { Body = { 0, -0.95, 0.45, 0.04 }, Chest = { -0.10 }, Head = { -0.30, -0.30, 0.25 }, Ears = { -1.1 }, Tail = { -0.75 }, TailTip = { -0.6 } }, "out" }, -- прижался, хвост поджал
		{ up, { Body = { 0, -0.95, 0.45, 0.04 }, Head = { -0.30, -0.25, 0.25 }, Ears = { -1.1 }, Tail = { -0.75 }, TailTip = { -0.6 }, Chest = { -0.10 }, Jaw = { 0 } } },
		{ up + 0.4, LOW }, { up + 0.41, { Root = { 0, 0, -0.4 } } },
		{ 4.0, { Root = { 0, -0.9, -0.4 } } }, { 4.4, { Root = { 0, 0, 0 } } },
	}
end
local function wolfEach(from)
	return function(t, w, want)
		snarl(t, span(t, from, 4.3) * w, want)
		creep(t, span(t, from, 4.2) * w, want)
	end
end
LEVELS[4] = {
	short = { 1.9, 4.1 },
	roles = {
		role({
			{ 0.35, { Head = { 0.10, 0 }, Body = { 0, 0.05, 0, 0.04 }, Tail = { 0.45 }, Ears = { 0.3 }, Root = { 0, 0, 0 } } },
			{ 0.75, { Head = { -0.05, 0.75 }, Chest = { 0, 0.32 }, Hips = { 0, -0.12 }, Ears = { -0.6 } } }, -- через левое плечо
			{ 0.95, { Jaw = { -0.62 }, Head = { 0.04, 0.95, 0.12 }, Body = { -0.25, -0.05, 0.1, 0.02 } }, "out" },
			{ 1.40, { Jaw = { -0.40 }, Head = { 0, 0.90, 0.10 }, Chest = { 0, 0.32 } } },
			{ 1.62, { Head = { 0.05, -0.85 }, Chest = { 0, -0.32 }, Hips = { 0, 0.12 }, Jaw = { -0.15 } }, "out" }, -- и через правое
			{ 1.78, { Jaw = { -0.66 }, Head = { 0.06, -0.95, -0.12 }, Body = { 0.25, -0.05, 0.1, 0.02 } }, "out" },
			{ 2.20, { Jaw = { -0.38 }, Head = { 0, -0.90, -0.10 }, Chest = { 0, -0.32 }, Hips = { 0, 0.12 }, Body = { 0.25, -0.05, 0.1, 0.02 } } },
			{ 2.70, { Head = { -0.42, 0 }, Chest = { -0.12, 0 }, Hips = { 0, 0 }, Jaw = { -0.05 }, Body = { 0, -0.10, 0, 0 } } }, -- голову вниз
			{ 3.30, { Head = { 0.02, 0 }, Ears = { -0.7 }, Jaw = { -0.45 }, Body = { 0, -0.20, 0, 0 } } }, -- и глаза на героя
			{ 3.45, { Root = { 0, 0, 0 }, Tail = { 0.45 } } },
			{ 4.00, { Root = { 0, -1.2, 0 }, Body = { 0, -0.40, 0, 0 }, Head = { 0.10, 0 } } }, { 4.40, { Root = { 0, 0, 0 } } },
		}, { each = function(t, w, want)
			snarl(t, (span(t, 0.8, 1.5) + span(t, 1.7, 2.3) + span(t, 3.0, 4.3)) * w, want)
		end, cues = { { 0.88, "snarl" }, { 1.72, "snarl" }, { 3.2, "snarl" } } }),
		role(cower(0.95, 3.0), { each = wolfEach(3.2) }),
		role(cower(1.78, 3.1), { each = wolfEach(3.3) }),
	},
	shots = {
		{ 0, 2.35, eye = { -1.6, 2.6, -10.4 }, to = { 1.6, 2.6, -10.4 }, look = { 0, 2.5, 0 }, fov = 58 },
		{ 2.35, 4.4, eye = { 0.9, 2.0, -7.6 }, to = { 0.5, 1.8, -6.6 }, look = { 0, 2.9, -1.5 }, fov = 42 },
	},
}

------------------------------------------------------------------
-- 5. Каменный голем: хрустит шеей, смотрит на свою ладонь, сжимает её в кулак и бьёт кулаком о ладонь
------------------------------------------------------------------
LEVELS[5] = {
	short = { 1.9, 4.15 },
	roles = {
		role({
			{ 0.30, { Face = { 0.75 }, Head = { -0.18 }, Body = { 0, -0.15, 0, -0.04 } } }, -- ещё спит
			{ 0.62, { Head = { -0.05, 0.15, 0.42 }, Face = { 0.55 } } }, -- шея влево: хрусть
			{ 0.90, { Head = { -0.05, 0.15, 0.42 } } },
			{ 1.12, { Head = { -0.05, -0.15, -0.44 }, Face = { 0.2, 0.3 } }, "out" }, -- вправо: хрусть
			{ 1.35, { Head = { 0, -0.10, -0.40 }, Face = { 0, 0.8 }, CurlR = { 0.2 } } }, -- глаза открылись
			{ 1.75, { Head = { -0.24, -0.30, 0 }, GrabR = { 2.0, 0.55, -3.0, 0.1, 0.9, -0.35, -0.35, 0.15, 1 }, CurlR = { -0.4, -0.3 }, Face = { 0, 0.4 }, Body = { 0, 0, 0, 0, 0.10 } } }, -- рассматривает ладонь
			{ 2.05, { CurlR = { 0.2, 0 } } }, { 2.20, { CurlR = { -0.4, -0.3 } } },
			{ 2.40, { CurlR = { -0.4, -0.3 }, Head = { -0.24, -0.30, 0.10 }, GrabR = { 2.0, 0.55, -3.0, 0.1, 0.9, -0.35, -0.35, 0.15, 1 }, Face = { 0, 0.4 } } },
			{ 2.62, { CurlR = { 0.8, 1 }, Face = { 0.1, 0, 1 }, Head = { -0.10, -0.2, 0 } }, "in" }, -- сжал в кулак
			{ 2.95, { GrabR = { 3.6, 0.7, -2.2, 0, 0.5, -0.8, -1, 0, 0 }, GrabL = { -1.7, 0.45, -3.2, 0.5, 0.6, -0.5, 0.9, 0, 0.3 }, CurlL = { -0.4, -0.3 }, Body = { 0, 0, 0.1, 0.04, -0.20 }, Head = { 0, 0, 0 } } },
			{ 3.12, { GrabR = { 0.95, 0.50, -3.25, -0.75, 0.25, -0.5, -0.4, -0.2, 0.8 }, Body = { 0, -0.10, -0.15, -0.05, 0.08 }, CurlL = { 0.35, 0 } }, "in" }, -- кулаком в ладонь
			{ 3.40, { GrabR = { 0.95, 0.50, -3.25, -0.75, 0.25, -0.5, -0.4, -0.2, 0.8 } } },
			{ 3.55, { GrabR = { 2.4, 0.6, -2.7, -0.4, 0.4, -0.7, -0.8, 0, 0.4 } } },
			{ 3.70, { GrabR = { 0.95, 0.50, -3.25, -0.75, 0.25, -0.5, -0.4, -0.2, 0.8 }, GrabL = { -1.7, 0.45, -3.2, 0.5, 0.6, -0.5, 0.9, 0, 0.3 } }, "in" },
			{ 3.95, { Face = { 0, 0, 1 }, Head = { 0.05, 0, 0 } } },
		}, { each = function(t, w, want)
			local jolt = (span(t, 3.12, 3.24, 0.05) + span(t, 3.7, 3.82, 0.05)) * w
			want("Body")[2] -= 0.18 * jolt
			want("Head")[4] -= 0.10 * jolt
		end, cues = { { 0.55, "grind" }, { 0.62, "crack" }, { 1.1, "crack" }, { 1.5, "grind" }, { 2.58, "crack" }, { 3.12, "thump" }, { 3.7, "thump" } } }),
	},
	shots = {
		{ 0, 1.5, eye = { -3.2, 7.0, -9.4 }, to = { -2.2, 7.4, -8.6 }, look = { 0, 7.4, -0.8 }, fov = 42 },
		{ 1.5, 2.8, eye = { -3.6, 7.2, -10.0 }, to = { -2.6, 7.2, -9.4 }, look = { 1.0, 6.7, -1.8 }, fov = 44 },
		{ 2.8, 4.4, eye = { 1.6, 4.4, -13.2 }, to = { 1.2, 4.2, -12.2 }, look = { 0, 6.2, -1 }, fov = 48 },
	},
}

------------------------------------------------------------------
-- 6. Стив: выезжает на троне. Движения — OgrePose, носилки и камера — ThroneShow; здесь имя и планы на случай, если трон не загрузился
------------------------------------------------------------------
local BEAT = 0.375
LEVELS[6] = {
	short = { 0, 9 },
	-- имя: с 20-й доли от выхода, по букве на долю, вместе с темой танца
	sign = { beat = BEAT, swing = true, rows = { 3 }, step = 1, sag = 5.6, out = 6, at = { 10.2, 7.9, 0.4 }, height = 1.5, tilt = 4, yaw = 0 },
	roles = {},
	shots = {
		{ 0, 3, eye = { -2.6, 6.6, -14 }, to = { -1.8, 6.8, -12.6 }, look = { 0, 6, 0 }, fov = 50 },
		-- Стив справа, имя слева; wide — на узком экране угол шире, чтобы надпись влезла
		{ 3, 9, eye = { 4.6, 5.8, -22 }, to = { 5.2, 6, -20.5 }, look = { 5.4, 6, 0 }, fov = 50, wide = 1.7 },
	},
}

------------------------------------------------------------------
-- 10. Два секача: сходятся лбами за место, один отлетает, фыркают и вместе опускают рыла на героя
------------------------------------------------------------------
local function shover(first)
	local w = first and 1 or 0.55
	return role(joined({
		{ 0.32, { Head = { -0.1, -0.35 }, Root = { 0.2, -0.1, -1.05 } } },
		{ 0.80, { Root = { 2.2, 0, -1.4 }, Head = { -0.15, 0, 0.1 }, Body = { 0, -0.2, 0, 0, 0, 0 } }, "in" }, -- разворачивается к соседу и идёт на него
		{ 0.92, { Root = { 2.75, 0, -1.45 }, Body = { 0, -0.3, 0, -0.08, 0, 0.06 }, Head = { 0.12, 0, -0.3 }, Jaw = { -0.3 } }, "in" }, -- лоб в лоб
		{ 1.22, { Root = { 2.7 - 0.9 * w, 0, -1.45 }, Body = { 0, -0.35, 0, 0.08 * w, 0, 0 } }, "out" }, -- пятится прямо назад
		{ 1.45, { Root = { 2.7 - 1.0 * w, 0, -1.45 }, Body = { 0, -0.25, 0.2, 0, 0, 0 }, Head = { -0.2, 0, 0 }, Jaw = { -0.1 } } },
		{ 1.70, { Root = { first and 3.2 or 2.3, 0, -1.45 }, Body = { 0, -0.3, 0, first and -0.08 or 0.12, 0, 0 }, Head = { 0.15, first and 0.2 or -0.1, -0.3 }, Jaw = { -0.35 } }, "in" }, -- второй раз сильнее
		{ first and 2.45 or 2.10, { Root = { first and 0.4 or 0, 0, -1.3 }, Body = { 0, -0.25, 0, first and 0 or 0.10, 0, 0 }, Head = { -0.05, -0.1, 0 } }, "out" }, -- отходят задом каждый на своё место
		{ 2.50, { Head = { 0.1, -0.5 }, Jaw = { -0.05 } } }, -- оба увидели героя
		{ 2.95, { Head = { 0.05, -0.1 }, Root = { 0, 0, -0.1 } } },
		{ 3.10, { Body = { 0, -0.55, 0.45, -0.10 }, Chest = { -0.16 }, Head = { -0.20, 0 }, Jaw = { -0.22 }, Root = { 0, 0, 0 } } },
		{ 3.25, { FR = { 0, 0.55, -0.85, 0, -0.6 } } }, { 3.45, { FR = { 0, -0.05, 0.75, 0, 0.3 } }, "in" }, { 3.6, { FR = { 0, 0, 0 } } },
		{ 3.74, { FR = { 0, 0.55, -0.85, 0, -0.6 } } }, { 3.94, { FR = { 0, -0.05, 0.75, 0, 0.3 } }, "in" }, { 4.1, { FR = { 0, 0, 0 } } },
		{ 4.40, { Root = { 0, 0, 0 } } },
	}), { each = grunt, cues = first and { { 0.9, "thump" }, { 0.95, "snort" }, { 1.7, "thump" }, { 2.4, "snort" }, { 3.38, "dig" }, { 3.86, "dig" } }
		or { { 1.75, "thump" }, { 3.38, "dig" }, { 3.86, "dig" } } })
end
LEVELS[11] = {
	short = { 2.15, 4.2 },
	roles = { shover(true), shover(false) },
	shots = {
		{ 0, 2.3, eye = { 7, 2.6, -13.0 }, to = { 7, 2.2, -10.8 }, look = { 7, 2.0, 0 }, fov = 52 },
		{ 2.3, 4.4, eye = { 7, 0.9, -11.4 }, to = { 7, 0.8, -10.4 }, look = { 7, 2.0, 0 }, fov = 56 },
	},
	middle = 7,
}

------------------------------------------------------------------
-- 11. Совет вожаков: два вожака спорят, кто первый, стая прижалась; потом кивают на героя, спор решён
------------------------------------------------------------------
local function chief(first)
	local d = first and 0 or 0.5
	return role({
		{ 0.35, { Root = { 0.6, 0, -0.75 }, Head = { 0.08, -0.4 }, Tail = { 0.5 }, Ears = { 0.2 } } }, -- встали нос к носу
		{ 0.70 + d, { Body = { 0, 0.10, 0.1, 0.10 }, Head = { 0.25, -0.35 }, Jaw = { -0.55 }, Chest = { 0.12 } }, "out" }, -- рявкнул, привстав
		{ 1.05 + d, { Body = { 0, -0.05, -0.35, 0 }, Head = { 0.02, -0.35, 0.15 }, Jaw = { -0.35 }, Chest = { 0 } } },
		{ 1.75, { Head = { 0.30, -0.40 }, Jaw = { -0.62 }, Body = { 0, 0.05, -0.55, 0.12 }, Ears = { -0.9 } }, "out" }, -- оба сразу, грудь в грудь
		{ 2.15, { Head = { 0.22, -0.42, 0.10 }, Jaw = { -0.55 }, Body = { 0, 0, -0.50, 0.08 }, Root = { 0.6, 0, -0.75 } } },
		{ 2.45, { Head = { 0.05, 0.62 }, Jaw = { -0.1 }, Ears = { 0.3 }, Body = { 0, 0, 0, 0 } }, "out" }, -- глянули на героя
		{ 2.80, { Head = { 0.05, 0.62 }, Root = { 0.6, 0, -0.75 } } },
		{ 3.20, { Root = { 0.3, -0.2, -0.36 }, Head = LOW.Head, Chest = LOW.Chest, Jaw = LOW.Jaw, Ears = LOW.Ears, Body = { 0, -0.45, 0.1, 0.02 }, Tail = { 0.5 } } },
		{ 4.00, { Root = { 0.2, -1.3, -0.38 } } }, { 4.40, { Root = { 0, 0, 0 } } },
	}, { each = function(t, w, want)
		snarl(t, (span(t, 0.6, 2.4) + span(t, 3, 4.3)) * w, want)
	end, cues = { { 0.68 + d, "snarl" }, first and { 1.72, "snarl" } or nil } })
end
LEVELS[12] = {
	short = { 2.0, 4.1 },
	roles = { chief(true), chief(false), role(cower(0.75, 2.6), { each = wolfEach(2.9) }), role(cower(1.25, 2.6), { each = wolfEach(2.9) }) },
	shots = {
		{ 0, 2.35, eye = { 5, 2.6, -11.0 }, to = { 5, 2.4, -9.6 }, look = { 5, 2.5, 0 }, fov = 60 },
		{ 2.35, 4.4, eye = { 5, 1.0, -12.2 }, to = { 5, 0.9, -11.4 }, look = { 5, 2.2, 0 }, fov = 62 },
	},
	middle = 5,
}

------------------------------------------------------------------
-- 12. Голем и его стая: стряхивает мох с плеча, показывает пальцем на героя, и волки по этому знаку припадают к песку
------------------------------------------------------------------
local function heel(at)
	return {
		{ 0.4, { Head = { 0.3, -0.4 }, Root = { 0, 0, -0.3 }, Tail = { 0.2 } } }, -- смотрит на хозяина
		{ at, { Head = { 0.3, -0.4 }, Root = { 0, 0, -0.3 }, Body = { 0, 0, 0, 0 }, Ears = { 0.2 } } },
		{ at + 0.2, { Head = { 0.05, 0 }, Ears = { 0.35 } }, "out" },
		{ at + 0.5, LOW }, { at + 0.6, { Root = { 0, 0, 0 } } },
		{ 4.0, { Root = { 0, -1.6, -0.3 } } }, { 4.4, { Root = { 0, 0, 0 } } },
	}
end
LEVELS[13] = {
	short = { 1.9, 4.15 },
	roles = {
		role({
			{ 0.30, { Face = { 0.5 }, Head = { -0.12 } } },
			{ 0.65, { Head = { -0.10, 0.55, 0 }, Face = { 0, 0.5 }, GrabR = { -0.5, 1.15, -3.0, -0.75, 0.75, 0.25, -0.2, 0.2, 1 }, CurlR = { -0.4 }, Body = { 0, 0, 0, 0, 0.14 } } }, -- косится на плечо
			{ 0.85, { GrabR = { 0.0, 1.35, -3.3, -0.75, 0.75, 0.05, -0.2, 0.2, 1 } }, "out" }, { 1.02, { GrabR = { -0.5, 1.15, -3.0, -0.75, 0.75, 0.25, -0.2, 0.2, 1 } } },
			{ 1.20, { GrabR = { 0.5, 1.45, -3.5, -0.65, 0.70, -0.3, -0.2, 0.2, 1 } }, "out" }, -- стряхнул
			{ 1.60, { Head = { 0.02, 0, 0 }, Body = { 0, 0, 0, 0, 0 }, Face = { 0, 0, 0.6 }, GrabR = { 2.9, 0.6, -2.0, 0, 0.2, -1, -1, 0, 0 }, CurlR = { 0.2 } } },
			{ 2.10, { GrabR = { 2.7, 0.95, -3.5, -0.10, 0.10, -1, -1, -0.2, 0 }, CurlR = { -0.35, 0.8 }, Body = { 0, 0, -0.3, -0.06, 0.16 }, Head = { -0.02, 0, 0 }, Face = { 0, 0, 1 } }, "out" }, -- вот этого
			{ 2.90, { GrabR = { 2.7, 0.95, -3.5, -0.10, 0.10, -1, -1, -0.2, 0 }, CurlR = { -0.35, 0.8 }, Head = { -0.02, 0, 0 }, Body = { 0, 0, -0.3, -0.06, 0.16 } } },
			{ 3.20, { CurlR = { 0.8, 1 } }, "in" }, -- палец в кулак
			{ 3.60, { GrabR = { 3.5, -0.6, -2.0, 0, -0.5, -0.9, -1, 0, 0 }, GrabL = { -3.5, -0.6, -2.0, 0, -0.5, -0.9, 1, 0, 0 }, CurlL = { 0.8, 1 }, Head = { -0.12, 0, 0 }, Body = { 0, -0.2, -0.1, -0.10, 0 } } },
			{ 4.00, { Face = { 0, 0, 1 } } },
		}, { cues = { { 0.5, "grind" }, { 1.15, "moss" }, { 2.0, "grind" }, { 2.12, "crack" }, { 3.18, "crack" } } }),
		role(heel(2.15), { each = wolfEach(2.7), cues = { { 2.7, "snarl" } } }),
		role(heel(2.25), { each = wolfEach(2.8) }),
	},
	shots = {
		{ 0, 1.5, eye = { -4.6, 7.8, -10.6 }, to = { -3.8, 7.8, -9.8 }, look = { -0.4, 7.0, -1 }, fov = 46 },
		{ 1.5, 2.6, eye = { -7.4, 5.4, -11.4 }, to = { -6.4, 5.4, -11.0 }, look = { 0.8, 6.4, -2 }, fov = 50 },
		{ 2.6, 4.4, eye = { 0, 1.6, -20.5 }, to = { 0, 1.5, -19.0 }, look = { 0, 4.0, 0 }, fov = 56 },
	},
}

------------------------------------------------------------------
-- 13. Король троллей: поправляет корону, разглядывает ногти, зевает и лениво манит героя пальцем; кабан сзади бесится
------------------------------------------------------------------
LEVELS[14] = {
	short = { 1.95, 4.15 },
	roles = {
		role({
			{ 0.20, { Plant = { 0 }, Face = { 0.35 } } },
			{ 0.45, { Plant = { 1 }, Head = { 0.06, 0, 0.12 } }, "in" },
			{ 0.55, { CurlR = { 0, 0 } } },
			{ 0.60, { GrabL = { -2.3, 3.2, -1.3, 0.75, 0.55, 0.1, 0.4, -0.3, 0.6 }, CurlL = { 0.25, 0.4 } } }, -- рука к короне
			{ 0.80, { Head = { 0.02, 0, -0.14 }, GrabL = { -2.2, 3.3, -1.3, 0.75, 0.55, 0.1, 0.4, -0.3, 0.6 }, Face = { 0.2, 0.5 } } }, -- сдвинул
			{ 1.05, { Head = { 0.08, 0, 0 }, GrabL = { -2.3, 3.2, -1.3, 0.75, 0.55, 0.1, 0.4, -0.3, 0.6 } } },
			{ 1.50, { GrabL = { -2.0, 0.30, -3.0, 0.30, 0.94, -0.10, 0.15, 0.1, 1 }, CurlL = { 0.42, 0.1, 0.4 }, Head = { -0.20, 0.22, 0.10 }, Face = { 0.42, 0, 0, 0.55, 0.15, -0.25 } } }, -- ногти
			{ 1.80, { GrabL = { -2.1, 0.35, -3.0, 0.25, 0.95, -0.10, -0.30, 0.1, 1 }, CurlL = { 0.42, 0.1, 0.4, 0.15 } } },
			{ 2.05, { GrabL = { -2.0, 0.30, -3.0, 0.30, 0.94, -0.10, 0.15, 0.1, 1 }, Head = { -0.18, 0.22, 0.10 }, Face = { 0.42, 0, 0, 0.55, 0.15, -0.25 }, Jaw = { 0 } } },
			{ 2.45, { Jaw = { 0.66 }, Head = { 0.28, 0.05, 0 }, Face = { 1, 0.9 }, GrabL = { -1.9, 0.75, -3.1, 0.75, 0.62, 0.1, 0.1, 0, 1 }, CurlL = { 0.1, 0.1 }, Body = { 0, 0.1, 0, 0.08 } } }, -- зевок в ладонь
			{ 2.75, { Jaw = { 0.62 }, Head = { 0.26, 0, 0 }, Face = { 1, 0.9 } } },
			{ 3.05, { Jaw = { 0.03 }, Head = { -0.02, 0, 0.12 }, Face = { 0.38, 0.2, 0, 0.8 }, GrabL = { -1.9, 0.70, -3.6, 0.10, 0.45, -0.90, 0.1, 0.9, 0.45 }, CurlL = { 0.75, 0.8 }, Body = { 0, 0, -0.1, 0 } } }, -- «иди сюда»
			{ 3.22, { CurlL = { 0.75, 0.8 } } }, { 3.95, { CurlL = { 0.75, 0.8 }, Head = { -0.02, 0, 0.12 }, Face = { 0.38, 0.2, 0, 0.8 }, GrabL = { -1.9, 0.70, -3.6, 0.10, 0.45, -0.90, 0.1, 0.9, 0.45 }, Plant = { 1 } } },
			{ 4.00, { CurlR = { 0, 0 } } },
			{ 4.40, { Plant = { 0 } } },
		}, { each = function(t, w, want) -- остальные пальцы сжаты, а указательный манит трижды
			local bend = 0.45 + 0.45 * cos((t - 3.1) * 2 * pi / 0.3)
			want("CurlL")[6] += (bend - 0.93) * span(t, 2.95, 4.05) * w
		end, cues = { { 0.45, "plant" }, { 0.85, "clink" }, { 2.2, "groan" }, { 3.1, "crack" } } }),
		role(joined(snorter(0.4), boarStamp(1.80, 1), boarStamp(2.25, -1), boarStamp(2.70, 1), boarStamp(3.15, -1), boarStamp(3.6, 1), {
			{ 4.0, { Root = { 0, 0, 0 }, Head = { -0.3 }, Body = { 0, -0.5, 0.3, -0.1 } } } }), { each = grunt, cues = { { 1.93, "thump" }, { 2.38, "thump" }, { 2.83, "thump" } } }),
	},
	shots = {
		{ 0, 1.2, eye = { -2.6, 6.2, -9.6 }, to = { -2.0, 6.6, -8.6 }, look = { -0.3, 7.9, -1 }, fov = 44 },
		{ 1.2, 2.9, eye = { 1.0, 7.0, -9.8 }, to = { 0.7, 7.1, -9.0 }, look = { -0.4, 7.2, -1.4 }, fov = 42 },
		{ 2.9, 4.4, eye = { -0.9, 5.4, -12.8 }, to = { -0.8, 5.6, -11.8 }, look = { -0.2, 6.6, -1.4 }, fov = 44 },
	},
}

------------------------------------------------------------------
-- Крупный план с именем: босс справа, буквы ложатся слева по ноте на букву, а он живёт в долю своей музыки
------------------------------------------------------------------
-- beats — сколько долей идёт план; kick(b) — толчок в начале каждой доли, гаснет к следующей; sway(b) — влево-вправо, доля на сторону
local function kick(b, every, sharp)
	local x = b / (every or 1)
	return math.exp(-(sharp or 3.4) * (x - math.floor(x)))
end
local function sway(b)
	return cos(b * pi)
end
local function on(b, list, soft) -- только что ударило на одной из этих долей
	local k = 0
	for _, at in ipairs(list) do
		if b >= at then
			k = max(k, math.exp(-(soft or 3) * (b - at)))
		end
	end
	return k
end

-- rows — на какой доле начинается каждая строка, sag — буквы оплывают, out — гаснут: доли от выхода из ворот, как в нотах.
-- roles(beat, len) → роли; у each вместо секунд — доли от начала плана
local function named(level, warp, spec)
	local act, own = LEVELS[level], Bosses.Own[level]
	local beat, from = own.beat, own.act[1] - own.walk[1]
	local len = own.act[2] - own.act[1] - own.title
	act.warp = {}
	for i, w in ipairs(warp) do
		act.warp[i] = { w[1], w[2] * beat - from }
	end
	local sign = { beat = beat, step = spec.step, swing = spec.swing, rows = {}, sag = spec.sag * beat - from, out = own.act[2] - own.act[1] - 0.2,
		at = spec.at, height = spec.height, tilt = spec.tilt, yaw = 0 }
	for i, b in ipairs(spec.rows) do
		sign.rows[i] = b * beat - from
	end
	act.sign = sign
	local roles = {}
	for i, r in ipairs(spec.roles) do
		local keys = {}
		for n, k in ipairs(r[1]) do
			keys[n] = { k[1] * beat, k[2], k[3] }
		end
		local cues = {}
		for n, c in ipairs(r.cues or {}) do
			cues[n] = { c[1] * beat, c[2], c[3] }
		end
		roles[i] = role(keys, { len = len, cues = cues, each = function(t, w, want, side)
			local edge = smooth(t / 0.3) * (1 - smooth((t - len + 0.4) / 0.35))
			r[2](t / beat, w * edge, want, side, t)
		end })
	end
	local shot = spec.shot
	act.named = { from = own.title, roles = roles, shots = { { 0, len, eye = shot[1], to = shot[2], look = shot[3], fov = shot[4], wide = 1.7 } } }
end

-- 1. Волк: дуэль. Лежит в засаде, смотрит исподлобья; уши и хвост отбивают галоп, на каждой строке щурится
named(1, { { 0, 6 }, { 1.62, 10 }, { 2.12, 11 }, { 2.75, 13 }, { 4.4, 16 } }, {
	rows = { 16, 19 }, sag = 22.5, at = { 3.35, 2.75, 0.8 }, height = 0.86, tilt = 5,
	shot = { { 1.3, 1.5, -7.6 }, { 1.6, 1.35, -7.0 }, { 1.65, 2.3, 0 }, 46 },
	roles = { { {
		{ 0.6, { Body = { 0, -0.62, 0, 0.02 }, Chest = { -0.24 }, Head = { -0.10, 0 }, Ears = { -0.5 }, Jaw = { -0.12 }, Tail = { 0.2 }, Root = { -0.5, 0, 0.12 } } },
		{ 2.8, { Head = { -0.06, 0 }, Jaw = { -0.12 } } },
		{ 3.2, { Head = { 0.02, -0.42, -0.12 }, Ears = { 0.35 } }, "out" }, -- покосился на буквы
		{ 5.2, { Head = { 0.02, -0.42, -0.12 }, Ears = { 0.35 }, Jaw = { -0.12 } } },
		{ 5.7, { Head = { 0.04, 0.05, 0.10 }, Jaw = { -0.50 }, Ears = { -0.9 } }, "out" }, -- и оскалился в камеру
		{ 7.2, { Head = { 0.04, 0.05, 0.10 }, Jaw = { -0.46 }, Body = { 0, -0.62, 0, 0.02 }, Chest = { -0.24 }, Tail = { 0.2 }, Root = { -0.5, 0, 0.12 } } },
	}, function(b, w, want, _, t)
		local k = kick(b)
		want("Body")[2] -= 0.12 * k * w
		want("Head")[4] -= 0.10 * k * w
		want("Chest")[6] += 0.10 * sway(b) * w
		want("Hips")[6] -= 0.10 * sway(b) * w
		want("Tail")[5] += 0.42 * sin(b * pi) * w
		want(math.floor(b) % 2 == 0 and "EarL" or "EarR")[5] += 0.45 * k * w -- уши по очереди
		snarl(t, span(b, 5.5, 7.8) * w, want)
	end, cues = { { 5.6, "snarl" } } } },
})

-- 2. Пара: танго. Держатся бок о бок лицом друг к другу, головы рубят вправо-влево разом, между ними имя
local function dancer(first)
	return { {
		{ 0.5, { Root = { 1.6, 0, -0.55 }, Body = { 0, 0.05, 0, 0.06 }, Head = { 0.14, -0.30 }, Chest = { 0.08 }, Ears = { 0.2 }, Tail = { 0.45 } } },
		{ 1.9, { Head = { 0.14, -0.30 } } }, { 2.0, { Head = { 0.14, 0.55 } }, "out" }, -- на вторую строку — резко к герою
		{ 4.4, { Head = { 0.14, 0.55 } } }, { 4.55, { Head = { 0.20, -0.45, first and 0.15 or 0.15 } }, "out" }, -- и снова друг на друга
		{ 6.3, { Head = { 0.20, -0.45, 0.15 } } }, { 6.5, { Head = { 0.05, 0.55, 0 }, Jaw = { -0.55 }, Ears = { -0.9 } }, "out" },
		{ 7.3, { Root = { 1.6, 0, -0.55 }, Body = { 0, 0.05, 0, 0.06 }, Chest = { 0.08 }, Tail = { 0.45 }, Head = { 0.05, 0.55, 0 }, Jaw = { -0.5 }, Ears = { -0.9 } } },
	}, function(b, w, want, side, t)
		-- «медленно, медленно, быстро-быстро-медленно»: припадание и подъём лапы
		local bar = b % 4
		local k = on(bar, { 0, 1, 2, 3, 3.5 }, 4.5) * w
		local lean = (math.floor(b) % 2 == 0 and 1 or -1) * kick(b, 1, 2) * w
		want("Body")[2] -= 0.16 * k
		want("Body")[6] += 0.10 * lean * side
		want("Chest")[5] += 0.12 * lean * side
		want("Hips")[5] -= 0.16 * lean * side
		want("Tail")[5] += 0.5 * lean * side
		local paw = want(side > 0 and "PawFR" or "PawFL") -- ближняя к соседу лапа отбивает такт
		local up = span(bar, 2.4, 3.05, 0.2) * w
		paw[2] += 0.75 * up
		paw[3] -= 0.35 * up
		snarl(t, span(b, 6.4, 7.8) * w, want)
	end, cues = first and { { 6.45, "snarl" } } or nil }
end
named(3, { { 0, 6 }, { 1.12, 9 }, { 1.57, 10 }, { 2.45, 12 }, { 3.25, 14 }, { 4.4, 16 } }, {
	rows = { 16, 18 }, sag = 22.5, at = { 6, 5.75, 1.2 }, height = 1.15, tilt = 3,
	shot = { { 6, 1.9, -11.8 }, { 6, 1.8, -11.1 }, { 6, 3.75, 0 }, 47 },
	roles = { dancer(true), dancer(false) },
})

-- Секачи трясут башкой под музыку, копыто бьёт слабую долю
local function headbang(b, w, want, side, power)
	local k = kick(b, 1, 2.6)
	want("Head")[4] += (0.18 - 0.52 * k) * power * w
	want("Body")[2] -= 0.16 * k * power * w
	want("Body")[4] -= 0.05 * k * power * w
	want("Chest")[4] -= 0.10 * k * power * w
	want("Jaw")[4] -= 0.28 * k * w
	want("Head")[6] += 0.16 * sway(b) * side * w
	want("Body")[6] += 0.05 * sway(b) * side * w
end
local function hoof(b, w, want, name)
	local up = clamp(sin((b % 2 - 1) * pi), 0, 1) * w -- поднял на второй и четвёртой, ударил в следующую
	local paw = want("Paw" .. name)
	paw[2] += 0.7 * up
	paw[3] -= 0.35 * up
end
-- 4. Вожак и стая: вожак гордо поднял голову, дышит с барабанами; волки по бокам по очереди запевают
local function singer(at) -- на какой доле задирает морду
	return { {
		{ 0.5, { Root = { 1.4, -0.4, -0.35 }, Body = { 0, -0.35, 0, 0 }, Head = { 0.05, -0.2 }, Ears = { 0.2 }, Tail = { 0.1 } } },
		{ at - 0.4, { Head = { -0.10, -0.2 }, Jaw = { -0.05 }, Chest = { -0.05 } } },
		{ at + 0.25, { Head = { 0.75, 0, 0.05 }, Jaw = { -0.42 }, Chest = { 0.20 }, Body = { 0, -0.10, 0, 0.12 }, Ears = { -0.9 }, Tail = { 0.45 } }, "out" }, -- воет
		{ at + 2.3, { Head = { 0.80, 0.08, 0 }, Jaw = { -0.38 }, Chest = { 0.22 }, Body = { 0, -0.08, 0, 0.13 }, Ears = { -0.9 }, Tail = { 0.45 } } },
		{ at + 2.9, { Head = { 0.05, 0.15 }, Jaw = { -0.1 }, Chest = { 0 }, Body = { 0, -0.35, 0, 0 }, Ears = { 0 }, Root = { 1.4, -0.4, -0.35 } } },
	}, function(b, w, want, side, t)
		local howl = span(b, at, at + 2.6, 0.3) * w
		want("Head")[5] += sin(t * 5) * 0.10 * howl
		want("Jaw")[4] += sin(t * 23) * 0.03 * howl
		want("Body")[2] -= 0.09 * kick(b) * w
		want("Chest")[6] += 0.08 * sway(b) * side * w
	end, cues = { { at, "snarl" } } }
end
named(4, { { 0, 6 }, { 0.95, 8 }, { 1.78, 10 }, { 2.7, 12 }, { 3.3, 13.5 }, { 4.4, 16 } }, {
	rows = { 16, 19 }, sag = 22.5, at = { 0, 7.0, 1.6 }, height = 1.2, tilt = 3,
	shot = { { -0.5, 1.7, -11.8 }, { 0.3, 1.6, -11.0 }, { 0, 4.2, 0 }, 51 },
	roles = {
		{ {
			{ 0.5, { Body = { 0, 0.10, 0, 0.10 }, Chest = { 0.10 }, Head = { 0.12, 0 }, Ears = { 0.3 }, Tail = { 0.55 }, Root = { 0, -0.5, 0 } } },
			{ 2.7, { Head = { 0.12, 0 } } }, { 3.1, { Head = { 0.02, 0, 0.12 }, Jaw = { -0.45 }, Ears = { -0.7 } }, "out" }, { 5.0, { Head = { 0.02, 0, 0.12 }, Jaw = { -0.45 } } },
			{ 5.4, { Head = { 0.18, 0, 0 }, Jaw = { -0.1 }, Ears = { 0.3 } } },
			{ 7.2, { Body = { 0, 0.10, 0, 0.10 }, Chest = { 0.10 }, Tail = { 0.55 }, Head = { 0.12, 0, 0 }, Root = { 0, -0.5, 0 } } },
		}, function(b, w, want, side, t)
			local k = on(b % 4, { 0, 1.5, 2, 3 }, 3.5) * w -- удары больших барабанов
			want("Body")[2] -= 0.15 * k
			want("Chest")[4] += 0.10 * k
			want("Head")[4] -= 0.10 * k
			want("Tail")[5] += 0.3 * sin(b * pi / 2) * w
			snarl(t, span(b, 2.9, 5.2) * w, want)
		end, cues = { { 3, "snarl" } } },
		singer(1), singer(3.5),
	},
})

-- 5. Голем: качает головой медленно и тяжело, на последних пяти ударах бьёт кулаками в такт
local FIST_R, FIST_L = { 3.4, 0.15, -2.6, -0.15, 0.75, -0.6, -0.9, 0, 0.35 }, { -3.4, 0.15, -2.6, 0.15, 0.75, -0.6, 0.9, 0, 0.35 }
named(5, { { 0, 4 }, { 0.62, 5 }, { 1.12, 6 }, { 2.62, 8 }, { 3.12, 9 }, { 3.70, 10.5 }, { 4.4, 12 } }, {
	rows = { 12, 14 }, step = { 0.25, 0.5 }, sag = 17, at = { 8.6, 7.4, 0.6 }, height = 1.35, tilt = 2,
	shot = { { 4.4, 5.2, -15.0 }, { 4.7, 5.0, -14.0 }, { 4.9, 6.4, 0 }, 47 },
	roles = { { {
		{ 0.35, { Face = { 0.1, 0, 0.8 }, CurlL = { 0.85, 1 }, CurlR = { 0.85, 1 }, Body = { 0, -0.1, 0, -0.04 }, Root = { -0.9, 0, 0.12 } } },
		{ 1.5, { GrabL = FIST_L, GrabR = FIST_R } },
		{ 4.2, { GrabL = FIST_L, GrabR = FIST_R, Head = { 0, 0, 0 } } },
		{ 4.5, { Head = { 0.05, -0.35, 0 }, Face = { 0, 0.5, 0 } }, "out" }, -- глянул на своё имя
		{ 5.2, { Head = { 0.05, -0.35, 0 }, Face = { 0, 0.5, 0.2 }, CurlL = { 0.85, 1 }, CurlR = { 0.85, 1 }, Root = { -0.9, 0, 0.12 }, Body = { 0, -0.1, 0, -0.04 } } },
	}, function(b, w, want)
		local k = kick(b, 1, 2.2) * w
		want("Head")[4] += 0.10 * w - 0.38 * k
		want("Body")[2] -= 0.16 * k
		want("Body")[4] -= 0.05 * k
		want("Body")[6] += 0.05 * sway(b) * w
		local hit = on(b, { 2, 2.5, 3, 3.5, 4 }, 5) * w
		want("Body")[2] -= 0.12 * hit
		want("Body")[5] += (math.floor(b * 2) % 2 == 0 and 0.10 or -0.10) * hit
	end, cues = { { 2, "crack" }, { 3, "crack" }, { 4, "thump" } } } },
})

-- 10. Два секача: пляшут под медь, один приседает на долю, другой между долями; имя посередине
local function stomper(first)
	return { {
		{ 0.5, { Root = { 1.5, 0, -0.25 }, Body = { 0, -0.1, 0, 0 }, Jaw = { -0.12 }, Head = { 0.05, -0.15 } } },
		{ 3.7, { Head = { 0.05, -0.15 } } }, { 4, { Head = { 0.12, 0.30 } }, "out" }, { 7.6, { Head = { 0.12, 0.30 } } }, { 8, { Head = { 0.02, -0.5, 0.1 } }, "out" }, -- косится на соперника
		{ 11, { Root = { 1.5, 0, -0.25 }, Body = { 0, -0.1, 0, 0 }, Jaw = { -0.12 }, Head = { 0.02, -0.5, 0.1 } } },
	}, function(b, w, want, side)
		local at = first and b or b + 0.5
		headbang(at, w, want, side, 0.55)
		want("Body")[2] += 0.30 * math.abs(sin(at * pi)) * w -- подпрыгивает
		want("Body")[6] += 0.12 * sin(at * pi / 2) * side * w
		want("Hips")[5] += 0.20 * sin(at * pi / 2) * side * w
		hoof(at, w, want, first and "FR" or "FL")
	end, cues = first and { { 4, "snort" }, { 8, "snort" } } or { { 8.5, "snort" } } }
end
named(11, { { 0, 8 }, { 0.92, 10 }, { 1.70, 12 }, { 2.4, 14 }, { 3.45, 17 }, { 3.94, 18 }, { 4.4, 20 } }, {
	rows = { 20, 24 }, step = { 1, 0.5 }, sag = 30, at = { 7, 6.3, 1.2 }, height = 1.3, tilt = 3,
	shot = { { 7, 2.0, -13.6 }, { 7, 1.9, -12.8 }, { 7, 4.1, 0 }, 47 },
	roles = { stomper(true), stomper(false) },
})

-- 11. Совет вожаков: вальс. Вожаки важно кивают на каждый такт, молодые волки по краям поворачивают головы за буквами
local function boss8(first)
	return { {
		{ 0.6, { Root = { 1.0, 0, -0.45 }, Body = { 0, 0.05, 0, 0.06 }, Head = { 0.12, -0.15 }, Ears = { 0.1 }, Tail = { 0.5 }, Chest = { 0.06 } } },
		{ 2.8, { Head = { 0.12, -0.15 } } }, { 3.2, { Head = { 0.10, 0.45 } } }, { 5.8, { Head = { 0.10, 0.45 } } }, -- на героя
		{ 6.3, { Head = { -0.05, -0.35, 0.08 }, Jaw = { -0.05 } } }, -- кивнули друг другу: решено
		{ 7.0, { Head = { 0.15, -0.35, 0.08 } } }, { 7.6, { Head = { 0.04, 0.45, 0 }, Jaw = { -0.45 }, Ears = { -0.8 } } },
		{ 8.3, { Root = { 1.0, 0, -0.45 }, Body = { 0, 0.05, 0, 0.06 }, Tail = { 0.5 }, Chest = { 0.06 }, Head = { 0.04, 0.45, 0 }, Jaw = { -0.45 }, Ears = { -0.8 } } },
	}, function(b, w, want, side, t)
		local k = kick(b, 3, 4) * w
		local turn = sin(b * pi / 3) * w * side -- такт влево, такт вправо
		want("Body")[2] -= 0.16 * k
		want("Head")[4] -= 0.14 * k
		want("Body")[1] += 0.16 * turn
		want("Body")[6] += 0.08 * turn
		want("Chest")[5] += 0.10 * turn
		want("Tail")[5] += 0.35 * turn
		snarl(t, span(b, 7.4, 8.8) * w, want)
	end, cues = first and { { 7.5, "snarl" } } or nil }
end
local function guard(late)
	return { {
		{ 0.5, { Body = { 0, -0.45, 0, 0 }, Head = { 0.02, -0.4 }, Ears = { -0.2 }, Root = { 0, -0.2, -0.3 } } },
		{ 3 + late, { Head = { 0.10, -0.4 }, Ears = { 0.3 } } }, { 6 + late, { Head = { 0.10, 0.1 } } },
		{ 8.3, { Body = { 0, -0.45, 0, 0 }, Head = { 0.10, 0.1 }, Ears = { 0.3 }, Root = { 0, -0.2, -0.3 } } },
	}, function(b, w, want, side)
		want("Body")[2] -= 0.10 * kick(b, 3, 4) * w
		want("Tail")[5] += 0.5 * sin(b * pi / 1.5) * w * side
	end }
end
named(12, { { 0, 6 }, { 0.70, 7.5 }, { 1.20, 9 }, { 1.75, 10.5 }, { 2.45, 12 }, { 3.2, 14.5 }, { 4.4, 18 } }, {
	rows = { 18, 21 }, sag = 26, at = { 5, 7.0, 1.6 }, height = 1.35, tilt = 3,
	shot = { { 5, 2.2, -15.6 }, { 5, 2.1, -14.8 }, { 5, 4.6, 0 }, 49 },
	roles = { boss8(true), boss8(false), guard(0), guard(0.4) },
})

-- 12. Голем и его стая: хозяин на прогулке. Плечи и голова ходят под фанк, палец показывает на буквы; волки кивают в долю
local function dog(late)
	return { {
		{ 0.5, { Body = { 0, -0.1, 0, 0 }, Head = { 0.15, 0 }, Ears = { 0.3 }, Tail = { 0.4 }, Root = { 0, -0.6, -0.2 } } },
		{ 9.0, { Body = { 0, -0.1, 0, 0 }, Head = { 0.15, 0 }, Ears = { 0.3 }, Tail = { 0.4 }, Root = { 0, -0.6, -0.2 } } },
	}, function(b, w, want, side)
		local k = kick(b + late, 1, 3) * w
		want("Head")[4] -= 0.26 * k
		want("Head")[6] += 0.20 * sin((b + late) * pi / 2) * w * side
		want("Body")[2] -= 0.12 * k
		want("Hips")[5] += 0.24 * sway(b + late) * w * side
		want("Tail")[5] += 0.7 * sway(b + late) * w * side
	end }
end
named(13, { { 0, 6 }, { 1.2, 8 }, { 2.1, 10 }, { 3.2, 12 }, { 4.4, 14 } }, {
	rows = { 14, 17 }, sag = 22.3, at = { 9.3, 7.9, 0.8 }, height = 1.25, tilt = 4,
	shot = { { 4.6, 4.6, -16.8 }, { 5.0, 4.5, -15.8 }, { 5.4, 6.2, 0 }, 48 },
	roles = {
		{ {
			{ 0.4, { Face = { 0.45, 0.2, 0, 0.4 }, CurlL = { 0.85, 0.9 }, CurlR = { 0.85, 0.9 }, Root = { -1.2, 0, 0.15 } } },
			{ 1.2, { GrabL = { -3.3, -0.35, -2.2, 0, 0.35, -0.95, 1, 0, 0.1 }, GrabR = { 3.3, -0.35, -2.2, 0, 0.35, -0.95, -1, 0, 0.1 } } },
			{ 2.7, { GrabR = { 3.3, -0.35, -2.2, 0, 0.35, -0.95, -1, 0, 0.1 }, CurlR = { 0.85, 0.9 }, Head = { 0, 0, 0 } } },
			{ 3.2, { GrabR = { 3.9, 0.95, -2.7, 0.75, 0.35, -0.5, -0.5, 0.1, -0.8 }, CurlR = { -0.2, 0.7 }, Head = { 0.05, -0.38, 0 }, Face = { 0.2, 0.6, 0, 0.6 } }, "out" }, -- вот, читай
			{ 6.6, { GrabR = { 3.9, 0.95, -2.7, 0.75, 0.35, -0.5, -0.5, 0.1, -0.8 }, CurlR = { -0.2, 0.7 }, Head = { 0.05, -0.38, 0 }, Face = { 0.2, 0.6, 0, 0.6 } } },
			{ 7.6, { GrabR = { 3.3, -0.35, -2.2, 0, 0.35, -0.95, -1, 0, 0.1 }, CurlR = { 0.85, 0.9 }, Head = { 0.04, 0, 0 }, Face = { 0.45, 0.2, 0, 0.4 } } },
			{ 9.0, { GrabL = { -3.3, -0.35, -2.2, 0, 0.35, -0.95, 1, 0, 0.1 }, GrabR = { 3.3, -0.35, -2.2, 0, 0.35, -0.95, -1, 0, 0.1 }, CurlL = { 0.85, 0.9 }, Root = { -1.2, 0, 0.15 } } },
		}, function(b, w, want)
			local k = kick(b, 1, 2.6) * w
			local s = sin(b * pi / 2) * w -- бедро на такт, плечо против
			want("Head")[4] += 0.05 * w - 0.20 * k
			want("Head")[6] -= 0.14 * s
			want("Body")[2] -= 0.18 * k
			want("Body")[1] += 0.20 * s
			want("Body")[6] += 0.09 * s
			want("Body")[5] += 0.10 * sin(b * pi) * w
		end },
		dog(0), dog(0.5),
	},
})

-- 13. Король: стоит, опершись на дубину, милостиво кивает, левой рукой дирижирует оркестром; кабан сзади скачет
local REST_R = { 3.5, -0.35, -0.85, 0.10, -0.25, -0.9, -1, 0, 0 }
named(14, { { 0, 6 }, { 0.45, 7 }, { 0.80, 8 }, { 1.50, 9 }, { 2.45, 11 }, { 3.05, 12 }, { 4.4, 14 } }, {
	rows = { 14, 17 }, sag = 20.8, at = { 8.3, 8.4, 0.6 }, height = 1.5, tilt = 3,
	shot = { { 4.4, 5.6, -14.6 }, { 4.6, 5.8, -13.8 }, { 4.7, 7.4, 0 }, 45 },
	roles = {
		{ {
			{ 0.35, { Plant = { 1 }, Body = { 0, 0.06, 0, 0.05 }, Head = { 0.08, 0, 0 }, Face = { 0.40, 0.4 } }, "in" },
			{ 0.6, { GrabR = REST_R, CurlR = { 0, 0 } } },
			{ 1.0, { GrabL = { -2.9, 0.75, -2.9, 0.15, 0.85, -0.5, 0.2, -0.4, -0.9 }, CurlL = { 0.15, 0, 0.3 } } },
			{ 2.8, { Head = { 0.08, 0, 0 } } }, { 3.3, { Head = { 0.06, -0.32, 0.06 }, Face = { 0.30, 0.5, 0, 0.7, -0.35, 0 } } }, { 5.6, { Head = { 0.06, -0.32, 0.06 } } },
			{ 6.1, { Head = { 0.12, 0.05, 0 }, Face = { 0.55, 0.6 } } }, -- доволен
			{ 6.9, { GrabL = { -2.9, 0.75, -2.9, 0.15, 0.85, -0.5, 0.2, -0.4, -0.9 }, GrabR = REST_R, CurlL = { 0.15, 0, 0.3 }, Body = { 0, 0.06, 0, 0.05 }, Head = { 0.12, 0.05, 0 }, Plant = { 1 } } },
			{ 8.0, { Plant = { 0 } } },
		}, function(b, w, want)
			local k = kick(b, 1, 2.4) * w
			want("Head")[4] -= 0.14 * k
			want("Body")[2] -= 0.09 * k
			want("Body")[6] += 0.04 * sway(b) * w
			want("Head")[6] -= 0.06 * sway(b) * w
			want("CurlL")[1] += 0.35 * k -- кисть отбивает долю
		end, cues = { { 0.35, "plant" } } },
		{ {
			{ 0.5, { Body = { 0, -0.1, 0, 0 }, Jaw = { -0.15 }, Root = { 0, 0, 0 } } }, { 7, { Body = { 0, -0.1, 0, 0 }, Jaw = { -0.15 } } },
		}, function(b, w, want, side)
			headbang(b, w, want, side, 0.7)
			want("Body")[2] += 0.35 * math.abs(sin(b * pi)) * w
			hoof(b, w, want, "FR")
		end },
	},
})

------------------------------------------------------------------
-- Боссы с клипами (BossClips): вместо каналов — clips = { { секунда сценки, клип, с какой его секунды, скорость, плавность } },
-- faces — так же для клипов лица
------------------------------------------------------------------
-- also(секунда) → { [кость] = поворот сверх клипа }: качание в долю на плане с именем
-- Минотавр: опускается на колено и нюхает песок, как след в лабиринте; поднимает голову, встаёт на секире и роет копытом
Acts.Looks = {
	minotaur = {
		maze = true, -- из ворот он проламывает стену лабиринта (BossMaze)
		short = { 1.9, 4.4 },
		roles = { { channels = {}, clips = {
			{ 0, "Rise", 2.0, -1.6, 0.3 }, -- вставание задом наперёд
			{ 1.25, "Kneel", 0, 1.6, 0.1 },
			{ 1.8, "Rise", 0, 1.6, 0.1 },
			{ 3.0, "ChargeWindup", 0, 1.05, 0.2 },
		}, cues = { { 0.95, "thump" }, { 1.35, "sniff" }, { 1.6, "sniff" }, { 2.05, "snort" }, { 2.75, "thump" }, { 3.5, "snort" }, { 3.52, "dig" }, { 3.95, "dig" } } } },
		shots = {
			{ 0, 1.75, eye = { -7.5, 3.4, -21 }, to = { -6, 3.0, -18 }, look = { 0, 7.2, -1 }, fov = 48 },
			{ 1.75, 3.0, eye = { 4.6, 6.4, -15.5 }, to = { 4.2, 8.6, -16.5 }, look = { 0, 10, -1.5 }, fov = 44 },
			{ 3.0, 4.4, eye = { 7.5, 1.3, -14.5 }, to = { 6.4, 1.1, -13.5 }, look = { -0.4, 6.4, -0.5 }, fov = 58 },
		},
	},
	-- Ходячий город: в темноте плывут огни городка под куполом, на каждом тяжёлом шаге загораются окна (CityFx). Дошёл — вспыхивает
	-- маяк, обводит лучом арену, находит игрока, и город бьёт кулаком о кулак: свет возвращается. Доли темы: маяк — 12-я, нашёл — 16-я, удар — 17-я
	city = {
		short = { 2.5, 4.6 },
		roles = { { channels = {}, clips = { { 0, "Awake", 0, 0.9, 0.3 }, { 3.333, "Awake", 3.0, 1.05, 0.1 }, { 4.95, "Idle", 0, 1, 0.3 } },
			cues = { { 0.1, "groan" }, { 0.667, "clink" }, { 3.33, "grind" }, { 3.95, "crack" }, { 3.95, "thump" }, { 3.97, "snort" } } } },
		shots = {
			{ 0, 2.0, eye = { -10, 2.2, -27 }, to = { -7, 2.6, -24 }, look = { 0, 11, 0 }, fov = 56 },
			{ 2.0, 3.45, eye = { 13, 3.4, -27 }, to = { 9, 4.4, -25.5 }, look = { 0, 9.6, -1 }, fov = 56 }, -- в темноте крупный купол не читается: город целиком
			{ 3.45, 4.7, eye = { 0, 5, -28 }, to = { 0, 6, -24.5 }, look = { 0, 10.5, -2 }, fov = 56 },
		},
	},
	-- Робот (просьба ilias 26.12 о своём выходе): выкатывается из ворот шаром (BossStyles.robot.roll), качается, как неваляшка, из шара
	-- выскакивают ноги и руки, он копит пар и просыпается. Дальше под именем подмигивает и пританцовывает. Всё движение —
	-- клип Unpack под свою музыку (доля — полсекунды), пар и искры сценки — RobotFx
	robot = {
		short = { 1.0, 3.9 },
		roles = { { channels = {}, clips = { { 0, "Unpack", 0, 1, 0.05 } },
			cues = { { 1.0, "thump" }, { 1.5, "clink" }, { 1.75, "clink" }, { 2.0, "clink" }, { 2.25, "clink" }, { 2.6, "sigh" }, { 3.5, "crack" }, { 3.52, "snort" } } } },
		shots = {
			{ 0, 1.0, eye = { 3.6, 2.4, -14 }, to = { 3, 2.4, -13 }, look = { 0, 4.6, 0 }, fov = 54 },
			{ 1.0, 2.75, eye = { -5, 3.4, -16 }, to = { -4, 3.4, -15 }, look = { 0, 5.4, 0 }, fov = 58 },
			{ 2.75, 4.0, eye = { 3, 1.5, -13 }, to = { 2, 1.7, -11.6 }, look = { 0, 6.4, 0 }, fov = 60 },
		},
	},
	-- Паладин тьмы, как в ролике, который одобрил ilias 28.12.2026: выходит героем в золотом свете, на 12-й доле затмение, латы
	-- трескаются, нимб ломается; поднимает голову, факелы лиловеют, имя, дальше идёт, волоча молот, и бьёт на 26-й. film — весь
	-- показ своими планами (секунды от выхода, доля 0,6 с), клипы по долям и свет — PaladinFx
	paladin = {
		film = true,
		short = { 0, 2.4 },
		hit = { 0.4, 0, -9.5 },
		entry = {
			{ -1.2, -0.75, eye = { 1.2, 3.2, 19.5 }, to = { 1, 3.2, 19 }, look = { 0, 8.6, 52 }, fov = 46, wide = 1.7 },
			{ -0.75, 2.4, follow = true, ride = true, eye = { 5.5, 2.6, -19 }, to = { 2.5, 2.6, -16.5 }, look = { 0, 8.6, 0 }, fov = 46, wide = 1.7 },
			{ 2.4, 4.8, follow = true, ride = true, eye = { -15, 5.2, -13 }, to = { -12, 5.2, -15 }, look = { 0.5, 9.2, -1 }, fov = 46, wide = 1.7 },
			{ 4.8, 7.2, follow = true, ride = true, eye = { -1.3, 2, -17.5 }, to = { -1.3, 2, -18.7 }, look = { 0.6, 12.2, 0 }, lookTo = { 0.6, 13.4, 0 }, fov = 50, wide = 1.7 },
			{ 7.2, 8.64, follow = true, ride = true, eye = { -8.5, 8.6, -13.5 }, to = { -7, 8.6, -13.5 }, look = { -0.4, 11.2, 0 }, lookTo = { -0.4, 10.2, 0 }, fov = 46, wide = 1.7 },
			{ 8.64, 9.3, follow = true, ride = true, eye = { -1.6, 8.7, -9.4 }, to = { -1.2, 8.9, -9.2 }, look = { 0, 10.46, -3.5 }, fov = 44, wide = 1.7 },
			{ 9.3, 10.2, follow = true, ride = true, eye = { -1.2, 8.9, -9.2 }, to = { -0.3, 11.84, -7.3 }, look = { 0, 10.46, -3.5 }, lookTo = { 0.1, 13.3, -2.1 }, fov = 44, wide = 1.7 },
			{ 10.2, 10.56, follow = true, ride = true, eye = { -0.3, 11.84, -7.3 }, to = { -0.3, 11.84, -7.2 }, look = { 0.1, 13.3, -2.1 }, fov = 44, wide = 1.7 },
			{ 10.56, 12, follow = true, ride = true, eye = { -7.5, 3.4, -25 }, to = { -6.5, 3.4, -26.5 }, look = { -6.4, 10.2, 0 }, fov = 48, wide = 1.7 },
			{ 12, 14.4, follow = true, ride = true, eye = { 15.5, 3.4, -20.5 }, to = { 13, 3.4, -20.5 }, look = { -3.2, 9, 1.5 }, fov = 50, wide = 1.7 },
			{ 14.4, 18, eye = { 6.5, 5.5, -35 }, to = { 5, 7.5, -39 }, look = { 1, 7.8, -3 }, lookTo = { 0, 7.8, -4 }, fov = 48, wide = 1.7 },
		},
		roles = { { channels = {}, cues = {}, clips = { { 0, "Verdict", 0, 1, 0.25 } } } },
		shots = { { 0, 2.4, eye = { 6.5, 5.5, -35 }, to = { 6, 5.7, -36 }, look = { 1, 7.8, -3 }, fov = 48 } },
		-- имя пишется, пока он стоит с горящими глазами: секунды от конца пути, поэтому меньше нуля
		sign = { beat = 0.6, step = 1 / 3, rows = { -3.84, -2.44 }, sag = -0.75, out = -0.35, at = { -13.2, 12.3, 16.3 }, height = 1.75, tilt = 3, yaw = 0 },
	},
	-- Могильщик, по раскадровке ilias (27.12): двери крупно; низ дверей, они открываются, видны его ноги; он медленно идёт, а
	-- камера поднимается от сапог до лица; встал — крупно лицо, гоняет слюну и плюёт, как ковбой перед дуэлью. Под именем втыкает
	-- лопату и светит на героя фонарём. Клип GraveSpit идёт 1:1 со временем, свет, плевок и комья — GravediggerFx. Планы — как в
	-- ролике (tripo/skripty/mog_gate.py)
	gravedigger = {
		short = { 0.9, 3.2 },
		-- планы до сценки, секунды от выхода; follow — камера стоит у порога, а смотрит на идущего
		entry = {
			{ -1.2, 0.45, eye = { -2.6, 6.3, 25.2 }, to = { -1.8, 6.5, 27 }, look = { -0.2, 8.3, 44 }, lookTo = { -0.2, 8, 44 }, fov = 36, wide = 1.7 },
			{ 0.45, 2.5, follow = true, eye = { -0.7, 0.9, 29.6 }, to = { -0.7, 0.9, 30.4 }, look = { 0, 1.75, -1.2 }, fov = 15.5, wide = 1.7 },
			{ 2.5, 5.5, follow = true, eye = { -0.7, 0.9, 30.4 }, to = { -1.5, 6.8, 29.4 }, look = { 0, 1.75, -1.2 }, lookTo = { 0, 7.35, -1.2 }, fov = 15.5, fovTo = 27, wide = 1.7 },
			{ 5.5, 6.2, follow = true, eye = { -1.5, 6.8, 29.4 }, to = { -1.5, 6.8, 29.4 }, look = { 0, 7.35, -1.2 }, fov = 27, wide = 1.7 },
		},
		roles = { { channels = {}, clips = { { 0, "GraveSpit", 0, 1, 0.2 } },
			cues = { { 0.78, "spit" } } } },
		shots = {
			{ 0, 1.42, eye = { -1, 6.9, -7.6 }, to = { -0.8, 6.9, -7.4 }, look = { 0, 7.6, -1.2 }, fov = 27, fovTo = 25, wide = 1.7 },
			{ 1.42, 1.65, eye = { -0.8, 6.9, -7.4 }, to = { -0.8, 6.9, -7.4 }, look = { 0, 7.6, -1.2 }, lookTo = { 0, 7.85, -1.2 }, fov = 25, wide = 1.7 },
			{ 1.65, 1.85, eye = { -0.8, 6.9, -7.4 }, to = { -0.8, 6.9, -7.3 }, look = { 0, 7.85, -1.2 }, lookTo = { -0.47, 7.15, -1.2 }, fov = 25, fovTo = 24, wide = 1.7 },
			{ 1.85, 2.1, eye = { -0.8, 6.9, -7.3 }, to = { -0.8, 6.9, -7.3 }, look = { -0.47, 7.15, -1.2 }, fov = 24, wide = 1.7 },
			{ 2.1, 2.7, eye = { -0.8, 6.9, -7.3 }, to = { -0.8, 6.9, -7.3 }, look = { -0.47, 7.15, -1.2 }, lookTo = { 0, 7.6, -1.2 }, fov = 24, wide = 1.7 },
			{ 2.7, 3, eye = { -0.8, 6.9, -7.3 }, to = { -0.8, 6.9, -7.3 }, look = { 0, 7.6, -1.2 }, fov = 24, wide = 1.7 },
			{ 3, 3.4, eye = { 4.9, 4.6, -22 }, to = { 4.9, 4.6, -22 }, look = { 5.2, 6.2, 0 }, fov = 44, wide = 1.7 },
		},
	},
	-- Йети-рыбак (ilias: «Да, ставь» на видео 28.12.2026): метель из ворот схватывает песок льдом, он проходит мимо игрока, сверлит лунку,
	-- садится и дремлет с удочкой; клюёт — вытащил ржавый шлем, бросил через плечо, только тут заметил героя и встал, крюк
	-- качается перед камерой. Клип IceFishing идёт 1:1, лёд, брызги, шлем и звук — YetiFx. Планы — как в ролике (tripo/skripty/yeti_film.py)
	yeti = {
		short = { 12.6, 15 },
		entry = {
			{ -1.2, 0.95, eye = { 0, 3, 5 }, to = { 0, 3, 8 }, look = { 0, 8.5, 36 }, fov = 42, wide = 1.4 },
			{ 0.95, 1.5, eye = { 0, 3, 8 }, to = { 0, 2.2, 12 }, look = { 0, 8.5, 36 }, lookTo = { 0, 6, 36 }, fov = 42, wide = 1.4 },
			{ 1.5, 3, eye = { 5.5, 1.2, 24 }, to = { 4, 2.8, 21 }, look = { 0, 1.8, 33 }, lookTo = { 0, 6.8, 31 }, fov = 36, fovTo = 44, wide = 1.4 },
			{ 3, 4.5, eye = { -9, 4.2, -15 }, to = { -8, 4.4, -16.5 }, look = { 0.5, 6.2, 1 }, lookTo = { 0.8, 6.3, -1.2 }, fov = 42, wide = 1.7 },
		},
		-- звук всего выхода записан одним файлом (YetiFx, YetiShow)
		roles = { { channels = {}, cues = {}, clips = { { 0, "IceFishing", 0, 1, 0.2 }, { 15.75, "Idle", 0, 1, 0.35 } } } },
		shots = {
			{ 0, 1.5, eye = { -8, 4.4, -16.5 }, to = { -6.5, 3.8, -15.5 }, look = { 0.8, 6.3, -1.2 }, lookTo = { 0.6, 6.4, -1.4 }, fov = 42, fovTo = 40, wide = 1.7 },
			{ 1.5, 4.1, eye = { 8.5, 2.6, -14.5 }, to = { 5, 2.8, -15 }, look = { 0.4, 4.6, -3 }, lookTo = { 0.4, 3, -3.6 }, fov = 44, fovTo = 40, wide = 1.7 },
			{ 4.1, 5.9, eye = { 10.5, 5.2, -14.5 }, to = { 9.5, 4.2, -13.8 }, look = { -0.6, 5.2, -0.6 }, lookTo = { -0.4, 4.2, -0.8 }, fov = 40, wide = 1.7 },
			{ 5.9, 7, eye = { -6.8, 3.4, -13.5 }, to = { -6, 2.8, -13 }, look = { 1.2, 5.8, -1.6 }, lookTo = { 1, 5, -2 }, fov = 44, fovTo = 42, wide = 1.7 },
			{ 7, 9.34, eye = { -6.4, 6.6, -44 }, to = { -5.2, 6.2, -41 }, look = { -0.3, 4.2, -8 }, lookTo = { -0.2, 4.4, -6 }, fov = 27, fovTo = 25, wide = 1.4 }, -- из-за плеча героя: спит
			{ 9.34, 10.86, eye = { -9.6, 4.6, -13.6 }, to = { -8.6, 4.2, -13.8 }, look = { 0.4, 5.6, -2.6 }, lookTo = { 0.5, 6.4, -2.8 }, fov = 50, fovTo = 52, wide = 1.7 },
			{ 10.86, 11.75, eye = { -4.6, 6.4, -13.2 }, to = { -4, 6.6, -11.8 }, look = { 0.5, 7, -2.2 }, lookTo = { 0.4, 6.6, -2.2 }, fov = 42, fovTo = 38, wide = 1.7 },
			{ 11.75, 12.62, eye = { 13, 5.2, -8.5 }, to = { 13.4, 5, -8.2 }, look = { -1.2, 6.2, 1.6 }, lookTo = { -1.6, 5.6, 3 }, fov = 42, wide = 1.7 },
			{ 12.62, 13.72, eye = { -1, 6, -13.5 }, to = { -0.6, 6.2, -9.8 }, look = { 0, 6.7, -0.2 }, lookTo = { 0, 7, -0.4 }, fov = 34, fovTo = 28, wide = 1.7 },
			{ 13.72, 14.9, eye = { -3.4, 1.2, -13.8 }, to = { -2.4, 1.3, -14.6 }, look = { -0.3, 5.4, -0.4 }, lookTo = { -0.1, 7.6, -0.6 }, fov = 46, fovTo = 48, wide = 1.7 },
			{ 14.9, 15.75, eye = { -0.6, 6.6, -16.6 }, to = { 0.1, 6.9, -15.4 }, look = { 0.6, 8.6, -2 }, lookTo = { 0.8, 8.6, -2 }, fov = 46, fovTo = 44, wide = 1.7 },
			{ 15.75, 19.4, eye = { 5.8, 4.8, -27 }, to = { 6.2, 4.6, -25 }, look = { 6, 7, 0 }, fov = 46, wide = 1.7 }, -- он справа, имя слева
		},
		-- имя с двенадцатой доли после поклёвки, по букве на четверть доли
		sign = { beat = 60 / 112, step = 0.25, rows = { 15.77, 16.31 }, sag = 18.65, out = 18.8, at = { 14.2, 8.8, 1.5 }, height = 1.5, tilt = 3, yaw = 0 },
	},
}

-- Труппа: сценку, камеру и огонь ведёт CircusShow, здесь только имя над факиром. Секунды — от конца шага (11,25 с музыки),
-- место — от рамки CircusShow.stage
Acts.Looks.fakir = { circus = true, short = { 0, 1 }, roles = {}, sign = { beat = 0.5, rows = { 3.85, 4.5 }, step = 0.2, sag = 6.6, out = 6.05,
	at = { 0, 12.2, 4 }, height = 1.3, tilt = 2, yaw = 0 } }

-- Имя кистью и доли музыки для сценки из клипов. warp: { секунда сценки, доля }; rows, sag — доли, как у named;
-- sway(доля, вес) → { [кость] = поворот }
local function namedClips(look, level, warp, spec)
	local act, own = Acts.Looks[look], Bosses.Own[level]
	local beat, from = own.beat, own.act[1] - own.walk[1]
	local len = own.act[2] - own.act[1] - own.title
	act.warp = {}
	for i, w in ipairs(warp) do
		act.warp[i] = { w[1], w[2] * beat - from }
	end
	act.sign = { beat = beat, step = spec.step, rows = {}, sag = spec.sag * beat - from, out = own.act[2] - own.act[1] - 0.2,
		at = spec.at, height = spec.height, tilt = spec.tilt, yaw = 0 }
	for i, b in ipairs(spec.rows) do
		act.sign.rows[i] = b * beat - from
	end
	local shot = spec.shot
	act.named = { from = own.title, shots = { { 0, len, eye = shot[1], to = shot[2], look = shot[3], fov = shot[4], wide = 1.7 } },
		roles = { { channels = {}, clips = spec.clips, cues = spec.cues or {}, also = function(t)
			return spec.sway(t / beat, smooth(t / 0.3) * (1 - smooth((t - len + 0.4) / 0.35)))
		end } } }
end

-- Греческий танец: плечи ходят из стороны в сторону, на каждую долю кивок, к концу поднимает морду
namedClips("minotaur", 8, { { 0, 6 }, { 0.95, 8 }, { 1.8, 10 }, { 2.75, 12 }, { 3.52, 14 }, { 3.95, 15 }, { 4.4, 16 } }, {
	rows = { 16 }, step = 0.5, sag = 22.5, at = { 14.2, 10.2, 1.5 }, height = 1.5, tilt = 3,
	shot = { { 6.6, 5.4, -27 }, { 6.9, 5.2, -25.6 }, { 7, 8.4, 0 }, 46 },
	clips = { { 0, "Idle", 0, 1, 0.35 } },
	sway = function(b, w)
		local k, s = kick(b, 1, 2.6) * w, sin(b * pi / 2) * w
		local up = span(b, 5.6, 8, 0.5) * w
		return {
			Spine = CFrame.Angles(0, 0.06 * s, 0.06 * s),
			Chest = CFrame.Angles(-0.05 * k, 0.08 * s, 0.08 * s),
			Neck = CFrame.Angles(-0.06 * k + 0.10 * up, 0, -0.08 * s),
			Head = CFrame.Angles(-0.14 * k + 0.16 * up, -0.10 * s, -0.10 * s),
		}
	end,
})

-- Крупно подмигивает под музыкальную шкатулку, потом камера отъезжает и открывает имя. Пританцовывает сам клип
namedClips("robot", 7, { { 0, 8 }, { 3.5, 15 }, { 4, 16 } }, {
	rows = { 18, 20 }, step = 0.25, sag = 22.5, at = { 15, 10.6, 1.5 }, height = 1.35, tilt = 3,
	shot = { { 5.4, 4.4, -24 }, { 5.8, 4.2, -22.8 }, { 5.8, 7, 0 }, 46 },
	clips = { { 0, "Unpack", 4, 1, 0.05 } },
	sway = function()
		return {}
	end,
})
table.insert(Acts.Looks.robot.named.shots, 1, { 0, 1, eye = { 0.9, 6.6, -11.5 }, to = { 0.3, 6.8, -9.6 }, look = { 0, 6.5, -2 }, fov = 42 })
Acts.Looks.robot.named.shots[2][1] = 1

-- Вбил лопату, выносит фонарь и разглядывает героя, потом забирает лопату
namedClips("gravedigger", 2, { { 0, 7.75 }, { 3.4, 12 } }, {
	rows = { 12.5 }, step = 0.25, sag = 15.2, at = { 12.6, 8.4, 1.5 }, height = 1.5, tilt = 3,
	shot = { { 4.9, 4.6, -22 }, { 5.2, 4.4, -20.8 }, { 5.2, 6.2, 0 }, 44 },
	clips = { { 0, "GraveSpit", 3.4, 1, 0 }, { 3, "Idle", 0, 1, 0.35 } },
	cues = { { 0.02, "thump" }, { 0.65, "clink" }, { 2.1, "clink" } },
	sway = function()
		return {}
	end,
})

-- Удар кулаков возвращает свет, и под орган рядом с городом пишут имя
namedClips("city", 10, { { 0, 11 }, { 4, 17 } }, {
	rows = { 17.5, 19 }, step = 0.25, sag = 21.1, at = { 17.5, 11, 1.5 }, height = 1.6, tilt = 3,
	shot = { { 7.6, 5, -31 }, { 8, 4.8, -29.6 }, { 8.2, 9.2, 0 }, 46 },
	clips = { { 0, "Awake", 3.7, 1.05, 0.1 }, { 0.95, "Idle", 0, 1, 0.3 } },
	sway = function()
		return {}
	end,
})

Acts.Levels = LEVELS
return Acts
