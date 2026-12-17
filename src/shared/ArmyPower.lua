-- ModuleScript "ArmyPower" -> ReplicatedStorage.Shared
-- Сила армии для полосы «мы против них», графика силы и мини-карты (проверяет tests/power.luau).
--
-- Что считаем силой. У каждого живого бойца на поле два числа: сколько урона он выдержит (здоровье)
-- и сколько урона наносит за секунду (урон удара / перезарядка). Сила армии = корень из
-- (всё здоровье армии × весь урон армии в секунду). Так армия, которая и живуча, и больно бьёт,
-- сильнее той, у которой есть только одно из двух, а вдвое больше одинаковых бойцов дают вдвое больше силы.
-- В силу уже входят уровень армии и ранги: они поднимают здоровье и урон каждого бойца.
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
--   total = { сила стороны 1, сила стороны 2 }
--   lanes = { [линия] = { сила стороны 1, сила стороны 2 } } (ополчение без линии в линии не входит)
--   count = { живых бойцов стороны 1, стороны 2 }
function ArmyPower.compute(units)
	local hp, dps = { 0, 0 }, { 0, 0 }
	local lhp = { { 0, 0 }, { 0, 0 }, { 0, 0 } }
	local ldps = { { 0, 0 }, { 0, 0 }, { 0, 0 } }
	local count = { 0, 0 }
	for _, u in ipairs(units) do
		local s = u.side
		if u.hp > 0 and (s == 1 or s == 2) then
			local d = unitDps(u)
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

------------------------------------------------------------------
-- Пачка для клиента (buffer): сила, башни, кэмпы, герои и точки бойцов для мини-карты.
-- Координаты поля сжаты в байт: X от -HalfX до HalfX, Z от -HalfZ до HalfZ, шаг ~2,5 стада.
------------------------------------------------------------------
local HEADER = 4 * 2 + 4 * 6 + 2 * 2 + 2 + 5 * 2 + 2 -- силы, линии, башни, кэмпы, герои, число точек
ArmyPower.MAX_DOTS = 400

local function qx(v, half)
	return math.clamp(math.floor((v / half + 1) * 127.5 + 0.5), 0, 255)
end
local function ux(b, half)
	return (b / 127.5 - 1) * half
end

-- data: { total, lanes, towers = { [side] = { [lane] = { alive bool x4 } } },
--         camps = { bool ... до 16 }, heroes = { [side] = { x, z } или nil }, units = m.units }
function ArmyPower.pack(data, halfX, halfZ)
	local dots = {}
	for _, u in ipairs(data.units or {}) do
		if u.hp > 0 and (u.side == 1 or u.side == 2) and #dots < ArmyPower.MAX_DOTS then
			table.insert(dots, u)
		end
	end
	local b = buffer.create(HEADER + #dots * 3)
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
	-- кэмпы: бит стоит — в кэмпе есть живые существа
	local cbits = 0
	for i, alive in ipairs(data.camps or {}) do
		if alive and i <= 16 then
			cbits = bit32.bor(cbits, bit32.lshift(1, i - 1))
		end
	end
	buffer.writeu16(b, o, cbits)
	o += 2
	-- герои: флаг и две координаты
	for s = 1, 2 do
		local h = data.heroes and data.heroes[s]
		buffer.writeu8(b, o, h and 1 or 0)
		buffer.writei16(b, o + 1, h and math.clamp(math.floor(h[1] * 8), -32768, 32767) or 0)
		buffer.writei16(b, o + 3, h and math.clamp(math.floor(h[2] * 8), -32768, 32767) or 0)
		o += 5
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

function ArmyPower.unpack(b, halfX, halfZ)
	local r = { total = {}, lanes = {}, towers = { {}, {} }, camps = {}, heroes = {}, dots = {} }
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
	local cbits = buffer.readu16(b, o)
	o += 2
	for i = 1, 16 do
		r.camps[i] = bit32.btest(cbits, bit32.lshift(1, i - 1))
	end
	for s = 1, 2 do
		if buffer.readu8(b, o) == 1 then
			r.heroes[s] = { buffer.readi16(b, o + 1) / 8, buffer.readi16(b, o + 3) / 8 }
		end
		o += 5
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
