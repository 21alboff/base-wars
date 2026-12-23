-- ModuleScript "ArmyPower" -> ReplicatedStorage.Shared
-- Сила армии для полосы «мы против них», графика силы и мини-карты (проверяет tests/power.luau).
--
-- Что считаем силой. У каждого живого бойца на поле два числа: сколько урона он выдержит (здоровье)
-- и сколько урона наносит за секунду (урон удара / перезарядка). Сила армии = корень из
-- (всё здоровье армии × весь урон армии в секунду). Так армия, которая и живуча, и больно бьёт,
-- сильнее той, у которой есть только одно из двух, а вдвое больше одинаковых бойцов дают вдвое больше силы.
-- В силу уже входят уровень армии и ранги: они поднимают здоровье и урон каждого бойца.
-- Шкалы армии: очки урона и прочности меняют урон стороны по бойцам врага (BattleSim.edge), это тоже входит.
-- Очки урона по зданиям не входят: сила говорит, кто победит в бою на линии, а не кто быстрее сломает башню.
-- Ополчение во дворе тоже считается: оно защищает базу.

local ArmyPower = {}

local function unitDps(u)
	local cd = u.cooldown or 1
	if cd <= 0 then
		cd = 1
	end
	return (u.dmg or 0) / cd
end

-- Сила по списку живых бойцов: корень из (сумма здоровья × сумма урона в секунду)
function ArmyPower.of(hpSum, dpsSum)
	if hpSum <= 0 or dpsSum <= 0 then
		return 0
	end
	return math.sqrt(hpSum * dpsSum)
end

-- units — список бойцов матча (m.units). Возвращает:
-- edge — { во сколько раз сторона 1 бьёт сторону 2, сторона 2 сторону 1 } от шкал армии; nil — поровну.
--   total = { сила стороны 1, сила стороны 2 }
--   lanes = { [линия] = { сила стороны 1, сила стороны 2 } } (ополчение без линии в линии не входит)
--   count = { живых бойцов стороны 1, стороны 2 }
function ArmyPower.compute(units, edge)
	local hp, dps = { 0, 0 }, { 0, 0 }
	local lhp = { { 0, 0 }, { 0, 0 }, { 0, 0 } }
	local ldps = { { 0, 0 }, { 0, 0 }, { 0, 0 } }
	local count = { 0, 0 }
	for _, u in ipairs(units) do
		local s = u.side
		if u.hp > 0 and (s == 1 or s == 2) then
			local d = unitDps(u) * (edge and edge[s] or 1)
			hp[s] += u.hp
			dps[s] += d
			count[s] += 1
			local lane = not u.isMilitia and u.lane
			if lane and lhp[lane] then
				lhp[lane][s] += u.hp
				ldps[lane][s] += d
			end
		end
	end
	local lanes = {}
	for lane = 1, 3 do
		lanes[lane] = {
			ArmyPower.of(lhp[lane][1], ldps[lane][1]),
			ArmyPower.of(lhp[lane][2], ldps[lane][2]),
		}
	end
	return {
		total = { ArmyPower.of(hp[1], dps[1]), ArmyPower.of(hp[2], dps[2]) },
		lanes = lanes,
		count = count,
	}
end

-- Доля «нашей» силы от суммы двух (0..1). Пустое поле — ровно половина.
function ArmyPower.share(mine, theirs)
	local sum = mine + theirs
	if sum <= 0 then
		return 0.5
	end
	return mine / sum
end

-- То же в процентах для надписей: наша и вражеская доля, вместе всегда 100. Поле пусто — nil.
-- Пока у стороны есть хоть кто-то, её доля не меньше 1%.
function ArmyPower.percent(mine, theirs)
	if mine + theirs <= 0 then
		return nil
	end
	local p = math.floor(ArmyPower.share(mine, theirs) * 100 + 0.5)
	p = math.clamp(p, mine > 0 and 1 or 0, theirs > 0 and 99 or 100)
	return p, 100 - p
end

-- Кто сильнее на глаз: 1 — мы, -1 — враг, 0 — примерно поровну (разница меньше margin, по умолчанию 10%)
function ArmyPower.leader(mine, theirs, margin)
	margin = margin or 0.1
	local sum = mine + theirs
	if sum <= 0 then
		return 0
	end
	local diff = (mine - theirs) / sum
	if diff > margin / 2 then
		return 1
	elseif diff < -margin / 2 then
		return -1
	end
	return 0
end

-- Где на линии проходит фронт, глазами стороны side: отрицательное — ближе к своей базе, плюс — к вражеской.
-- Без бойцов это середина между ближайшими целыми башнями сторон; бойцы, вышедшие дальше, сдвигают его.
-- data — сводка клиента (unpack): в ней только видимые враги, поэтому фронт не выдаёт скрытых.
local LANE_WIDTH = 18 -- дальше от дороги — не бой линии
-- laneZ и inCastle — функции BattleSim: где идёт дорога и внутри ли стен замка точка.
function ArmyPower.front(side, lane, data, map, laneZ, inCastle)
	local gate, dir = map.GateX[lane], side == 1 and 1 or -1
	local function held(s)
		local t = data.towers[s][lane]
		return (t[1] or t[2]) and map.OuterTowerX or gate
	end
	-- бойцы, прорвавшиеся в чужой двор: относим к ближайшей линии, где ворота уже открыты
	local function yardLane(owner, z)
		local best, bestD
		for l = 1, 3 do
			local t = data.towers[owner][l]
			local d = math.abs(z - map.GateZ[l])
			if not (t[1] or t[2] or t[3] or t[4]) and (not best or d < bestD) then
				best, bestD = l, d
			end
		end
		return best
	end
	local front = (held(3 - side) - held(side)) / 2
	local mine, theirs
	for _, d in ipairs(data.dots) do
		local x, z = d[2], d[3]
		if math.abs(x) <= gate and math.abs(z - laneZ(lane, x)) <= LANE_WIDTH then
			if d[1] == side then
				mine = math.max(mine or -math.huge, x * dir)
			else
				theirs = math.min(theirs or math.huge, x * dir)
			end
		else
			local owner = 3 - d[1] -- двор считаем по стенам: боец сбоку от замка идёт по другой линии
			if inCastle(owner, x, z) and yardLane(owner, z) == lane then
				if d[1] == side then
					mine = gate
				else
					theirs = -gate
				end
			end
		end
	end
	if mine and theirs and mine >= theirs then
		front = (mine + theirs) / 2 -- строи смешались
	else
		if mine then
			front = math.max(front, mine)
		end
		if theirs then
			front = math.min(front, theirs)
		end
	end
	return math.clamp(front, -gate, gate)
end

------------------------------------------------------------------
-- Обзор (туман войны мини-карты). Сторона видит точку, если рядом с ней что-то своё:
-- боец, герой, живая башня или свой замок. Считает сервер для каждой стороны отдельно,
-- поэтому позиции скрытых врагов до клиента вообще не доходят.
------------------------------------------------------------------
ArmyPower.VISION = {
	unit = 35, -- радиусы по проверке dot (отчёт 62)
	hero = 55,
	tower = 65,
	castle = 50, -- сверх радиуса замка (CastleApothem)
}

-- Источники обзора стороны side: список { x, z, r² }
-- data: { units, heroes = { { side, x, z } ... }, towers = { [side] = { { x, z, alive } ... } } }
function ArmyPower.visionSources(side, data, map)
	local V = ArmyPower.VISION
	local list = {}
	local function add(x, z, r)
		table.insert(list, { x, z, r * r })
	end
	for _, u in ipairs(data.units or {}) do
		if u.side == side and u.hp > 0 then
			add(u.x, u.z, V.unit)
		end
	end
	for _, h in ipairs(data.heroes or {}) do
		if h[1] == side then
			add(h[2], h[3], V.hero)
		end
	end
	for _, t in ipairs(data.towers and data.towers[side] or {}) do
		if t[3] then
			add(t[1], t[2], V.tower)
		end
	end
	if map then
		add(side == 1 and -map.CastleX or map.CastleX, 0, map.CastleApothem + V.castle)
	end
	return list
end

function ArmyPower.sees(sources, x, z)
	for _, s in ipairs(sources) do
		local dx, dz = x - s[1], z - s[2]
		if dx * dx + dz * dz <= s[3] then
			return true
		end
	end
	return false
end

-- Что видит сторона side. world: { units, heroes = { { side, x, z } ... },
--   towers = { [side] = { { x, z, alive } ... } }, camps = { { side, x, z } ... } }
-- Возвращает: units — свои все и видимые чужие; heroes — свои все (напарник виден всегда) и видимые
-- чужие; campsKnown[i] — свой лагерь или чужой в зоне обзора (иначе клиент не знает, зачищен ли он).
function ArmyPower.forSide(side, world, map)
	local sources = ArmyPower.visionSources(side, world, map)
	local units, heroes, known = {}, {}, {}
	for _, u in ipairs(world.units or {}) do
		if u.hp > 0 and (u.side == side or ArmyPower.sees(sources, u.x, u.z)) then
			table.insert(units, u)
		end
	end
	for _, h in ipairs(world.heroes or {}) do
		if h[1] == side or ArmyPower.sees(sources, h[2], h[3]) then
			table.insert(heroes, h)
		end
	end
	for i, c in ipairs(world.camps or {}) do
		known[i] = c[1] == side or ArmyPower.sees(sources, c[2], c[3])
	end
	return { units = units, heroes = heroes, campsKnown = known, sources = #sources }
end

------------------------------------------------------------------
-- Пачка для клиента (buffer): сила, башни, кэмпы, герои и точки бойцов для мини-карты.
-- Координаты поля сжаты в байт: X от -HalfX до HalfX, Z от -HalfZ до HalfZ, шаг ~2,5 стада.
------------------------------------------------------------------
local HEADER = 4 * 2 + 4 * 6 + 2 * 2 + 2 + 2 + 1 + 2 -- силы, линии, башни, кэмпы, известные кэмпы, число героев, число точек
local HERO = 5
ArmyPower.MAX_DOTS = 400
ArmyPower.MAX_HEROES = 8

local function qx(v, half)
	return math.clamp(math.floor((v / half + 1) * 127.5 + 0.5), 0, 255)
end
local function ux(b, half)
	return (b / 127.5 - 1) * half
end

-- data: { total, lanes, towers = { [side] = { [lane] = { alive bool x4 } } },
--         camps = { bool ... до 16 }, campsKnown = { bool ... } (nil — все известны),
--         heroes = { { side, x, z, isYou } ... }, units = список бойцов (уже отобранных по обзору) }
function ArmyPower.pack(data, halfX, halfZ)
	local dots = {}
	for _, u in ipairs(data.units or {}) do
		if u.hp > 0 and (u.side == 1 or u.side == 2) and #dots < ArmyPower.MAX_DOTS then
			table.insert(dots, u)
		end
	end
	local heroes = {}
	for _, h in ipairs(data.heroes or {}) do
		if #heroes < ArmyPower.MAX_HEROES then
			table.insert(heroes, h)
		end
	end
	local b = buffer.create(HEADER + #heroes * HERO + #dots * 3)
	local o = 0
	for s = 1, 2 do
		buffer.writef32(b, o, data.total[s])
		o += 4
	end
	for lane = 1, 3 do
		for s = 1, 2 do
			buffer.writef32(b, o, data.lanes[lane][s])
			o += 4
		end
	end
	-- башни: 12 бит на сторону (линия × 4 башни), бит стоит — башня жива
	for s = 1, 2 do
		local bits = 0
		for lane = 1, 3 do
			local list = data.towers and data.towers[s] and data.towers[s][lane] or {}
			for i = 1, 4 do
				if list[i] then
					bits = bit32.bor(bits, bit32.lshift(1, (lane - 1) * 4 + (i - 1)))
				end
			end
		end
		buffer.writeu16(b, o, bits)
		o += 2
	end
	-- кэмпы: бит стоит — в кэмпе есть живые существа; второе поле — про какие кэмпы сторона знает
	local cbits, kbits = 0, 0
	for i = 1, 16 do
		if data.camps and data.camps[i] then
			cbits = bit32.bor(cbits, bit32.lshift(1, i - 1))
		end
		if not data.campsKnown or data.campsKnown[i] then
			kbits = bit32.bor(kbits, bit32.lshift(1, i - 1))
		end
	end
	buffer.writeu16(b, o, cbits)
	buffer.writeu16(b, o + 2, kbits)
	o += 4
	-- герои: флаги (1 — сторона 2, 2 — это вы), X и Z с точностью 1/8
	buffer.writeu8(b, o, #heroes)
	o += 1
	for _, h in ipairs(heroes) do
		buffer.writeu8(b, o, (h[1] == 2 and 1 or 0) + (h[4] and 2 or 0))
		buffer.writei16(b, o + 1, math.clamp(math.floor(h[2] * 8), -32768, 32767))
		buffer.writei16(b, o + 3, math.clamp(math.floor(h[3] * 8), -32768, 32767))
		o += HERO
	end
	buffer.writeu16(b, o, #dots)
	o += 2
	for _, u in ipairs(dots) do
		buffer.writeu8(b, o, u.side)
		buffer.writeu8(b, o + 1, qx(u.x, halfX))
		buffer.writeu8(b, o + 2, qx(u.z, halfZ))
		o += 3
	end
	return b
end

-- Возвращает { total, lanes, towers, camps, campsKnown, heroes = { { side, x, z, isYou } }, dots = { { side, x, z } } }
function ArmyPower.unpack(b, halfX, halfZ)
	local r = { total = {}, lanes = {}, towers = { {}, {} }, camps = {}, campsKnown = {}, heroes = {}, dots = {} }
	if type(b) ~= "buffer" or buffer.len(b) < HEADER then
		return nil
	end
	local o = 0
	for s = 1, 2 do
		r.total[s] = buffer.readf32(b, o)
		o += 4
	end
	for lane = 1, 3 do
		r.lanes[lane] = {}
		for s = 1, 2 do
			r.lanes[lane][s] = buffer.readf32(b, o)
			o += 4
		end
	end
	for s = 1, 2 do
		local bits = buffer.readu16(b, o)
		o += 2
		for lane = 1, 3 do
			r.towers[s][lane] = {}
			for i = 1, 4 do
				r.towers[s][lane][i] = bit32.btest(bits, bit32.lshift(1, (lane - 1) * 4 + (i - 1)))
			end
		end
	end
	local cbits, kbits = buffer.readu16(b, o), buffer.readu16(b, o + 2)
	o += 4
	for i = 1, 16 do
		r.camps[i] = bit32.btest(cbits, bit32.lshift(1, i - 1))
		r.campsKnown[i] = bit32.btest(kbits, bit32.lshift(1, i - 1))
	end
	local nh = buffer.readu8(b, o)
	o += 1
	if buffer.len(b) < o + nh * HERO + 2 then
		return nil
	end
	for i = 1, nh do
		local f = buffer.readu8(b, o)
		r.heroes[i] = { bit32.btest(f, 1) and 2 or 1, buffer.readi16(b, o + 1) / 8, buffer.readi16(b, o + 3) / 8, bit32.btest(f, 2) }
		o += HERO
	end
	local n = buffer.readu16(b, o)
	o += 2
	if buffer.len(b) < o + n * 3 then
		return nil
	end
	for i = 1, n do
		r.dots[i] = { buffer.readu8(b, o), ux(buffer.readu8(b, o + 1), halfX), ux(buffer.readu8(b, o + 2), halfZ) }
		o += 3
	end
	return r
end

return ArmyPower
