-- ModuleScript "CardScenes" -> ReplicatedStorage.Shared
-- Живые сценки на карточках прокачки армии: что даёт каждое решение, видно без чтения. Модуль только считает, где в
-- секунду t стоит каждый боец, что он делает и что летит; ставит модели клиент (CardStage). Проверяет tests/cardscenes.luau.
--
-- Сцена — это бой вдоль оси X: наши слева и смотрят вправо, враг или башня справа. Числа в стадах, пол — y = 0.
-- Три сюжета по шкалам: damage — наши добивают врага, building — орудие бьёт по башне, armor — удары врага
-- разбиваются о наш щит. Кто в кадре, задаёт Config.Army: scene = { us, foe, count }.

local CardScenes = {}

CardScenes.FADE = 0.25 -- в начале и в конце круга картинка проявляется и гаснет: повтор не бросается в глаза

local min, max, sin, pi = math.min, math.max, math.sin, math.pi

local function clamp01(x)
	return max(0, min(1, x))
end

-- Секунды с последнего момента из списка times (по возрастанию) и его номер; до первого — nil
local function since(t, times)
	local from, n = nil, 0
	for i, at in ipairs(times) do
		if t >= at then
			from, n = t - at, i
		end
	end
	return from, n
end

-- Подготовка к удару: растёт от 0 до 1 за lead секунд до каждого момента
local function drawFor(t, times, lead)
	for _, at in ipairs(times) do
		if t < at and t > at - lead then
			return 1 - (at - t) / lead
		end
	end
	return 0
end

local function mover(t, fromX, toX, from, to)
	local k = clamp01((t - from) / (to - from))
	return fromX + (toX - fromX) * k, (t > from and t < to) and 1 or 0
end

-- Снаряд между точками: по прямой или дугой высотой arc. Возвращает место и наклон или nil.
local function shot(t, at, flight, a, b, arc)
	local k = (t - at) / flight
	if k < 0 or k >= 1 then
		return nil
	end
	local x, y = a[1] + (b[1] - a[1]) * k, a[2] + (b[2] - a[2]) * k + arc * sin(k * pi)
	local slope = (b[2] - a[2]) + arc * pi * math.cos(k * pi)
	return x, y, math.atan2(slope, b[1] - a[1])
end

-- Вспышка: 0.3 секунды растёт и тает
local function flash(fx, t, at, x, y, z, size, tone)
	local k = (t - at) / 0.3
	if k >= 0 and k < 1 then
		table.insert(fx, { kind = "flash", x = x, y = y, z = z, size = size * (0.4 + 0.6 * k), alpha = 1 - k, tone = tone })
	end
end

local ROW = { 0, -2.6 } -- второй боец стоит глубже и чуть позади первого
local function depth(i)
	return ROW[i], -(i - 1) * 1.7
end

-- Наш удар по врагу. Два удара: от первого враг шатается, от второго падает.
local function damage(t, cast, out)
	local ranged = cast.us == "Archer"
	local mounted = cast.us == "Cavalry"
	local stop = ranged and -3.9 or mounted and -2.4 or -1.5
	local foeX = ranged and 3.6 or mounted and 2.8 or 1.9
	local strikes = { 1.2, 2.5 }
	local lag = ranged and 0.28 or 0.18 -- стрела летит, клинок доходит
	for i = 1, cast.count do
		local z, back = depth(i)
		local x, move = mover(t, stop + back - (ranged and 0 or 6), stop + back, 0, ranged and 0.01 or 0.85)
		local own = { strikes[1] + (i - 1) * 0.12, strikes[2] + (i - 1) * 0.12 }
		local atk, n = since(t, own)
		table.insert(out.actors, { side = "us", cls = cast.us, x = x, z = z, move = move, atk = atk, atkN = n,
			draw = drawFor(t, own, 0.45) })
		if ranged then
			for _, at in ipairs(own) do
				local px, py, tilt = shot(t, at, lag, { x + 1.4, 3.4 }, { foeX - 0.3, 2.9 }, 0.25)
				if px then
					table.insert(out.fx, { kind = "arrow", x = px, y = py, z = z * (1 - (px - x) / (foeX - x)), tilt = tilt, side = "us" })
				end
			end
		end
	end
	local hit = since(t, { strikes[1] + lag })
	local dead = strikes[2] + lag + (cast.count - 1) * 0.12
	local foe = { side = "foe", cls = cast.foe, x = foeX, z = 0, move = 0, hit = hit, atkN = 0 }
	if t >= dead then
		foe.die, foe.dieKind = t - dead, "shot" -- падает на спину: от «heavy» тело уходит в пол, а кадр мал
	end
	table.insert(out.actors, foe)
	for i, at in ipairs({ strikes[1] + lag, dead }) do
		flash(out.fx, t, at, foeX - 0.7, 3, 0.9, i == 1 and 1.6 or 2.6, "fire")
	end
end

-- Орудие бьёт по башне: ядро летит дугой, башня вздрагивает, летят камни
local CHUNKS = { { -3.4, 5.5, 0.9 }, { -2.2, 7, -0.6 }, { -4.6, 4, 0.2 }, { -1.4, 5, 1.6 }, { -3, 8, 1.2 }, { -5.4, 5.6, 1.4 } }
local function building(t, cast, out)
	local shots, flight, towerX = { 0.75, 2.45 }, 0.6, 5
	for i = 1, cast.count do
		local z, back = depth(i)
		local own = { shots[1] + (i - 1) * 0.15, shots[2] + (i - 1) * 0.15 }
		local atk, n = since(t, own)
		local x = -5 + back * 0.5
		table.insert(out.actors, { side = "us", cls = "Siege", x = x, z = z * 1.5, move = 0, atk = atk, atkN = n, draw = drawFor(t, own, 0.6) })
		for _, at in ipairs(own) do
			local px, py = shot(t, at, flight, { x + 1, 4.6 }, { towerX - 1.7, 6 }, 2.6)
			if px then
				table.insert(out.fx, { kind = "ball", x = px, y = py, z = z * (1 - (px - x) / (towerX - x)), size = 1.3 })
			end
		end
	end
	local tower = { side = "foe", cls = "Tower", x = towerX, z = 0, tilt = 0 }
	for i, at in ipairs({ shots[1] + flight, shots[2] + flight }) do
		local dt = t - at
		if dt >= 0 then
			tower.tilt += sin(dt * 34) * 0.05 * i * max(0, 1 - dt / 0.6)
			flash(out.fx, t, at, towerX - 1.7, 6, 1.4, 2.6 + i, "fire")
			if dt < 1.1 then
				for c = 1, i == 1 and 4 or #CHUNKS do
					local v = CHUNKS[c]
					local y = 6 + v[2] * dt - 16 * dt * dt
					if y > 0 then
						table.insert(out.fx, { kind = "chunk", x = towerX - 1.7 + v[1] * dt, y = y, z = 1 + v[3] * dt * 2, tilt = dt * (5 + c), size = 0.45 + (c % 3) * 0.18 })
					end
				end
			end
		end
	end
	table.insert(out.actors, tower)
end

-- Враг бьёт, щит держит: стрелы отлетают, клинок отскакивает, наш боец стоит
local function armor(t, cast, out)
	local ranged = cast.foe == "Archer"
	local mounted = cast.foe == "Cavalry"
	local x0 = ranged and -3.4 or mounted and -3.6 or -2.4
	local wall = x0 + 1.9
	local stop = ranged and 4.2 or mounted and 4.4 or 1.8
	local blows = { 1.2, 2.5 }
	local lag = ranged and 0.28 or 0.18
	local foeX, move = mover(t, stop + (ranged and 0 or 6), stop, 0, ranged and 0.01 or 0.85)
	local atk, n = since(t, blows)
	-- удар о щит отбрасывает нападающего на полшага
	local push = 0
	local lands = { blows[1] + lag, blows[2] + lag }
	local landed = since(t, lands)
	if landed and not ranged then
		push = 1.1 * sin(clamp01(landed / 0.7) * pi)
	end
	table.insert(out.actors, { side = "foe", cls = cast.foe, x = foeX + push, z = 0, move = move, atk = atk, atkN = n,
		hit = not ranged and landed or nil, draw = drawFor(t, blows, 0.45) })
	for i = 1, cast.count do
		local z, back = depth(i)
		local braced = { lands[1] - 0.2, lands[2] - 0.2 } -- щит навстречу удару
		table.insert(out.actors, { side = "us", cls = cast.us, x = x0 + back, z = z, move = 0, block = since(t, braced) })
	end
	local glow = 0.28
	for _, at in ipairs(lands) do
		if t >= at then
			glow = max(glow, 0.28 + 0.5 * (1 - clamp01((t - at) / 0.5)))
		end
		flash(out.fx, t, at, wall + 0.2, 3, 0.8, 1.8, "steel")
	end
	table.insert(out.fx, { kind = "shield", x = wall, y = 2.8, z = cast.count > 1 and -1 or 0, size = cast.count > 1 and 7 or 5.6, alpha = glow })
	if ranged then
		for i, at in ipairs(blows) do
			local px, py, tilt = shot(t, at, lag, { stop - 1.4, 3.4 }, { wall + 0.4, 3 }, 0.25)
			if px then
				table.insert(out.fx, { kind = "arrow", x = px, y = py, z = 0, tilt = tilt, side = "foe" })
			end
			local dt = t - lands[i]
			local y = 3 + 6 * dt - 12 * dt * dt
			if dt >= 0 and y > 0.1 then
				-- отскочила и кувыркается
				table.insert(out.fx, { kind = "arrow", x = wall + 0.4 + 3.5 * dt, y = y, z = 0.5 + dt, tilt = dt * 14, side = "foe" })
			end
		end
	end
end

local PLOTS = { damage = damage, building = building, armor = armor }
CardScenes.LENGTH = 4.2 -- секунд в круге

local WIDE = 1.6 -- с гигантом в кадре бойцы стоят шире, а камера дальше

-- Облик бойца на карточке такой же, каким он выйдет в бой на этом уровне армии (Config.Army.looks)
local function lookOf(looks, class, level)
	local t = looks and looks[class]
	return t and level and (t[level] or t[#t]) or 1
end

-- Кто в кадре у карточки: option — решение из Config.Army.levels, light — лёгкая графика (по одному бойцу),
-- level — уровень армии, за который решение, looks — Config.Army.looks (без них облики обычные)
function CardScenes.cast(option, light, level, looks)
	local s = option.scene or {}
	local us = s.us or (option.scale == "building" and "Siege" or "Spear")
	local cast = { plot = option.scale, us = us, foe = s.foe or "Spear", count = light and 1 or min(2, s.count or 1) }
	cast.look = { us = lookOf(looks, cast.us, level), foe = lookOf(looks, cast.foe, level) }
	if cast.look.us >= 3 then
		cast.count = 1 -- два гиганта рядом в кадр не помещаются
	end
	cast.wide = cast.plot ~= "building" and max(cast.look.us, cast.look.foe) >= 3
	return cast
end

-- Модели, которые нужны сцене: { { side = "us"|"foe", cls, look } }, в том же порядке, что и actors у CardScenes.at
function CardScenes.models(cast)
	local out = {}
	for _, a in ipairs(CardScenes.at(cast, 0).actors) do
		table.insert(out, { side = a.side, cls = a.cls, look = cast.look[a.side] })
	end
	return out
end

-- Кадр сцены в секунду time (круг за кругом). Возвращает actors, fx и show (1 — видно, 0 — погасло).
--   actors: { side, cls, x, z, move, atk, atkN, hit, die, dieKind, draw, block, tilt }, порядок не меняется;
--   fx: { kind = arrow|ball|chunk|flash|shield, x, y, z, tilt, size, alpha, tone, side }
function CardScenes.at(cast, time)
	local t = time % CardScenes.LENGTH
	local out = { actors = {}, fx = {}, t = t }
	out.show = clamp01(min(t, CardScenes.LENGTH - t) / CardScenes.FADE)
	PLOTS[cast.plot](t, cast, out)
	if cast.wide then
		for _, list in ipairs({ out.actors, out.fx }) do
			for _, a in ipairs(list) do
				a.x, a.z = a.x * WIDE, a.z * WIDE
			end
		end
		for _, f in ipairs(out.fx) do
			if f.kind == "shield" or f.kind == "flash" then
				f.y, f.size = f.y * 1.35, f.size * 1.35
			end
		end
	end
	return out
end

-- Габариты бойца по классу и облику для кадра: { полширины, рост, верх флага }, стады. Точность не нужна, нужен запас.
local BOX = {
	Spear = { { 1.5, 5.7, 7 }, { 2.1, 8.4, 10.4 } },
	Archer = { { 1.6, 5.7, 7 }, { 2.4, 8, 10 } },
	Cavalry = { { 2.8, 7.3, 9.1 }, { 3.4, 8.6, 10.7 }, { 5.8, 11.1, 13.9 } },
}
local EYE = { -9.2, 1.7, 17 } -- камера сбоку за спиной наших: смещение от цели при back = 1
local FOV, ASPECT = 22, 1.65 -- карточка чуть шире, кадр берём с запасом
local FILL = 0.94 -- какую долю кадра занимают бойцы с флагами

-- Кадр под бойцов: { x, y, back } — куда смотрит камера и насколько далеко стоит. Все помещаются с флагами,
-- когда стоят на своих местах (в секунду SETTLED); вбегают наши по-прежнему из-за края.
local SETTLED = 2
local function fit(cast)
	local eye = math.sqrt(EYE[1] ^ 2 + EYE[2] ^ 2 + EYE[3] ^ 2)
	local fx, fy, fz = -EYE[1] / eye, -EYE[2] / eye, -EYE[3] / eye -- взгляд
	local flat = math.sqrt(fx * fx + fz * fz)
	local rx, rz = -fz / flat, fx / flat -- вправо
	local ux, uy, uz = -rz * fy, rz * fx - rx * fz, rx * fy -- вверх
	local half = math.tan(math.rad(FOV / 2))
	local actors = CardScenes.at(cast, SETTLED).actors
	local x, y, back = 0.2, 3, 1.2
	for _ = 1, 12 do
		local left, right, low, high = math.huge, -math.huge, math.huge, -math.huge
		local function see(px, py, pz)
			local dx, dy, dz = px - x - EYE[1] * back, py - y - EYE[2] * back, pz - EYE[3] * back
			local far = (dx * fx + dy * fy + dz * fz) * half
			local h, v = (dx * rx + dz * rz) / far / ASPECT, (dx * ux + dy * uy + dz * uz) / far
			left, right, low, high = min(left, h), max(right, h), min(low, v), max(high, v)
		end
		for _, a in ipairs(actors) do
			local boxes = BOX[a.cls]
			local box = boxes[min(cast.look[a.side], #boxes)]
			for _, e in ipairs({ -1, 1 }) do
				see(a.x + e * box[1], 0, a.z + 1.2) -- ступни ближе к камере
				see(a.x + e * box[1], box[2] * 0.8, a.z)
			end
			see(a.x, box[3], a.z)
		end
		local reach = eye * back * half
		x += (left + right) / 2 * reach * ASPECT / rx
		y += (low + high) / 2 * reach / uy
		back *= max(right - left, high - low) / 2 / FILL
	end
	return { x = x, y = y, back = back }
end

-- Камера: место, цель и угол. Стоит сбоку за спиной наших и отходит так, чтобы все бойцы сценки были в кадре.
-- Чуть плывёт: кадр ViewportFrame обновляется, только когда что-то сдвинулось.
function CardScenes.camera(cast, time)
	local sway = sin(time * 0.6)
	if cast.plot == "building" then
		return { -10 + sway, 6.4, 25 }, { 0.3, 4.6, 0 }, 24
	end
	cast.frame = cast.frame or fit(cast)
	local f = cast.frame
	return { f.x + (EYE[1] + sway * 0.6) * f.back, f.y + EYE[2] * f.back, EYE[3] * f.back }, { f.x, f.y, 0 }, FOV
end

return CardScenes
