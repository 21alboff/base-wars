-- ModuleScript "MapGeo" -> ReplicatedStorage.Shared
-- География карты как чистая математика: где идут дороги линий, где течёт река и какой высоты земля
-- в каждой точке. По этим функциям сервер лепит рельеф, ставит постройки и ведёт юнитов по склонам.
-- Без Instance, поэтому работает и в консольном Luau.

local MapGeo = {}

function MapGeo.new(Config)
	local Map = Config.Map
	local Geo = {}

	local function smooth(a, b, x)
		local t = math.clamp((x - a) / (b - a), 0, 1)
		return t * t * (3 - 2 * t)
	end
	Geo.smooth = smooth

	-- Z дороги линии в точке X: прямая в середине карты, у замков линии сходятся к воротам.
	function Geo.laneZ(lane, x)
		local off = Map.LaneOffset[lane]
		local ax = math.abs(x)
		local gz, gx = Map.GateZ[lane], Map.GateX[lane]
		if ax <= Map.LaneTurnX or gx <= Map.LaneTurnX then
			return (ax >= gx) and gz or off
		end
		if ax >= gx then
			return gz
		end
		local t = (ax - Map.LaneTurnX) / (gx - Map.LaneTurnX)
		return off + (gz - off) * t * t -- диагональ, которая становится круче у ворот
	end

	-- Фонари вдоль линий: { x, z, yaw, lane }, по очереди с разных сторон, лицом к дороге. Стоят в LAMP_OFF от оси дороги
	-- (по перпендикуляру: у ворот боковые линии идут наискось). Гигант, попугай, занимает 6,2 в каждую сторону и сходит
	-- с дороги к врагам и башням. У внешних башен он отходит дальше всего (LAMP_TOWER), а у ворот средней линии
	-- бойцы идут прямо на привратную башню (LAMP_GATE). Расчёт отходов: tests/bridges.luau
	local LAMP_OFF, LAMP_TOWER, LAMP_GATE = 14, 16, 24

	-- Сторона дороги e, а если там косогор (на 2 стада круче, чем напротив), то другая: столб не торчит высоко над дорогой
	local function gentle(lane, x, e, off)
		local z = Geo.laneZ(lane, x)
		return Geo.heightAt(x, z + e * off) > Geo.heightAt(x, z - e * off) + 2 and -e or e
	end

	function Geo.lamps()
		local list = {}
		local last = Map.WallX - 18
		for lane = 1, 3 do
			local rx = Geo.riverX(Map.LaneOffset[lane])
			for i = 1, 11 do
				local x = -last + (i - 1) * last / 5
				if math.abs(x - rx) > Map.RiverHalf + 14 then
					local off = (lane == 2 and (i == 1 or i == 11)) and LAMP_GATE
						or (math.abs(math.abs(x) - Map.OuterTowerX) < 20 and LAMP_TOWER or LAMP_OFF)
					local e = gentle(lane, x, (i % 2 == 0) and 1 or -1, off)
					local tilt = Geo.laneZ(lane, x + 0.5) - Geo.laneZ(lane, x - 0.5)
					local len = math.sqrt(1 + tilt * tilt)
					local nx, nz = -e * tilt / len, e / len
					table.insert(list, { x = x + nx * off, z = Geo.laneZ(lane, x) + nz * off, yaw = math.deg(math.atan2(nx, nz)), lane = lane })
				end
			end
		end
		return list
	end

	-- Знамёна сбора, указатели, верстовые камни и святилища у дорог: { kind, x, z, yaw, side }. Стоят там, куда гигант в бою не доходит:
	-- полотнище знамени висит в сторону от дороги, а указатель не у самой башни, а за ней, ближе к своему замку
	local SIGN_OFF = 14
	function Geo.roadSigns()
		local list = {}
		for lane = 1, 3 do
			for s = 1, 2 do
				local f = (s == 1) and 1 or -1 -- направление на врага
				local xb = -f * (Map.SpawnFrontX - 7)
				for _, e in ipairs({ -1, 1 }) do
					table.insert(list, { kind = "banner", x = xb, z = Geo.laneZ(lane, xb) + e * SIGN_OFF, yaw = e == 1 and 180 or 0, side = s })
				end
				local xs = -f * (Map.OuterTowerX + 26)
				local e = gentle(lane, xs, -1, SIGN_OFF)
				table.insert(list, { kind = "sign", x = xs, z = Geo.laneZ(lane, xs) + e * SIGN_OFF, yaw = f == 1 and 0 or 180, side = s })
			end
		end
		local lamps = Geo.lamps()
		for lane = 1, 3 do
			local rx = Geo.riverX(Map.LaneOffset[lane])
			for i = 1, 7 do
				local x = -200 + i * 50
				if math.abs(x - rx) > Map.RiverHalf + 16 then
					local e = gentle(lane, x, (i % 2 == 0) and -1 or 1, SIGN_OFF)
					for _, l in ipairs(lamps) do -- не вплотную к фонарю: тогда по другую сторону дороги
						if (l.x - x) ^ 2 + (l.z - Geo.laneZ(lane, x) - e * SIGN_OFF) ^ 2 < 36 then
							e = -e
							break
						end
					end
					table.insert(list, { kind = "milestone", x = x, z = Geo.laneZ(lane, x) + e * SIGN_OFF, yaw = 0, lane = lane, low = true })
				end
			end
		end
		for s = 1, 2 do -- святилища у средней дороги, по одному на сторону
			local f = (s == 1) and -1 or 1
			table.insert(list, { kind = "shrine", x = f * 42, z = f * 15, yaw = f == 1 and 180 or 0, side = s, low = true })
		end
		return list
	end

	-- Расстояние по Z до ближайшей дороги и номер этой линии
	function Geo.laneDist(x, z)
		local best, bestLane = math.huge, 1
		for lane = 1, 3 do
			local d = math.abs(z - Geo.laneZ(lane, x))
			if d < best then
				best, bestLane = d, lane
			end
		end
		return best, bestLane
	end

	-- Река петляет: X её середины зависит от Z
	function Geo.riverX(z)
		return 9 * math.sin(z / 34) + 4 * math.sin(z / 13 + 1.3)
	end

	-- Внутри ли точка замка стороны side (1 или 2) с запасом margin
	function Geo.inCastle(x, z, margin)
		margin = margin or 0
		return Geo.castleDist(x, z) < margin
	end

	-- Расстояние до стены замка-соты: меньше нуля внутри, больше нуля снаружи
	local COS60, SIN60 = 0.5, math.sin(math.rad(60))
	function Geo.castleDist(x, z)
		local u = Map.CastleX - math.abs(x) -- вперёд, к врагу
		local d = math.max(math.abs(u), math.abs(u * COS60 + z * SIN60), math.abs(u * COS60 - z * SIN60))
		return d - Map.CastleApothem
	end

	-- X, на котором дорога линии упирается в свои ворота
	function Geo.laneEndX(lane)
		return Map.GateX[lane]
	end

	-- Высота земли. Середина карты низкая (долина реки), замки стоят на плато,
	-- между линиями холмы, по краям поля горы. Дороги и замки ровные.
	local function rawHeight(x, z)
		local ax, az = math.abs(x), math.abs(z)
		-- холмы обеих сторон одинаковы: арены на той же высоте, подходы и укрытия те же (красная половина — отражение синей)
		local nx = Map.EvenHills and -ax or x

		-- Общий подъём от реки к плато замков
		local h = Map.BaseHeight * smooth(24, Map.PlateauX, ax)

		-- Холмы: чем дальше от дорог и замков, тем выше
		local laneD = Geo.laneDist(x, z)
		local roadMask = smooth(Map.RoadWidth * 0.5 + 4, 34, laneD)
		local castleD = Geo.castleDist(x, z) - 14
		local castleMask = smooth(0, 26, castleD) -- 0 внутри и рядом с замком
		local riverD = math.abs(x - Geo.riverX(z))
		local riverMask = smooth(Map.RiverHalf + 2, Map.RiverHalf + 30, riverD)
		local n1 = math.noise(nx / 61 + 11.3, z / 61 - 4.7) * 0.5 + 0.5
		local n2 = math.noise(nx / 23 - 7.1, z / 23 + 19.9)
		local hills = ((n1 ^ 1.4) * Map.HillHeight * 1.25 + n2 * 5) * roadMask * castleMask * (0.3 + 0.7 * riverMask)
		h += math.max(hills, 0)

		-- Мелкие неровности везде, кроме дорог и замка
		local rough = math.noise(nx / 9 + 3.3, z / 9 + 8.8) * 0.9
		h += rough * smooth(Map.RoadWidth * 0.5, Map.RoadWidth * 0.5 + 6, laneD) * castleMask

		-- Русло реки
		if riverD < Map.RiverHalf + 9 then
			local bank = smooth(Map.RiverHalf + 9, Map.RiverHalf - 1, riverD)
			h = h * (1 - bank) - Map.RiverDepth * bank
		end

		-- Горы за краем игрового поля
		local out = math.max(ax - Map.HalfX, az - Map.HalfZ)
		if out > -18 then
			local rise = smooth(-14, Map.TerrainMargin - 6, out)
			local ridge = math.noise(nx / 37 + 40.1, z / 37 + 2.2) * 0.35 + 0.8
			h += rise * rise * Map.BorderHeight * ridge * castleMask
		end
		return h
	end

	-- Арены кэмпов: в круге ArenaFlat от центра склоны холмов сглажены до ArenaRelief, к ArenaBlend земля плавно
	-- возвращается к своей форме. У обеих сторон одинаково: раньше у красных арены 3 и 6 лежали на обрыве.
	-- Дорогу и русло реки площадка не трогает.
	local arenas = {}
	for _, c in ipairs(Config.Creeps and Config.Creeps.camps or {}) do
		for _, s in ipairs({ -1, 1 }) do
			local sum, n = 0, 0
			for dx = -12, 12, 4 do
				for dz = -12, 12, 4 do
					if dx * dx + dz * dz <= 150 and math.abs(s * c.x + dx - Geo.riverX(c.z + dz)) > Map.RiverHalf + 9 then
						sum += rawHeight(s * c.x + dx, c.z + dz)
						n += 1
					end
				end
			end
			table.insert(arenas, { x = s * c.x, z = c.z, h = sum / math.max(n, 1) })
		end
		if Map.EvenHills then
			-- река извилистая, и у арен рядом с ней средняя высота сторон расходилась: ставим обе на одну
			local a, b = arenas[#arenas - 1], arenas[#arenas]
			local h = (a.h + b.h) / 2
			a.h, b.h = h, h
		end
	end

	function Geo.heightAt(x, z)
		local h = rawHeight(x, z)
		for _, a in ipairs(arenas) do
			local dx, dz = x - a.x, z - a.z
			local d2 = dx * dx + dz * dz
			if d2 < Map.ArenaBlend * Map.ArenaBlend then
				local k = 1 - smooth(Map.ArenaFlat, Map.ArenaBlend, math.sqrt(d2))
				k *= smooth(Map.RiverHalf + 4, Map.RiverHalf + 12, math.abs(x - Geo.riverX(z)))
				k *= smooth(Map.RoadWidth * 0.5, Map.RoadWidth * 0.5 + 10, (Geo.laneDist(x, z)))
				h += (a.h + (h - a.h) * Map.ArenaRelief - h) * k
			end
		end
		return h
	end

	-- Высота настила моста на линии lane (мост ровный, чуть выше берегов)
	function Geo.bridgeY()
		return 1.2
	end

	-- Полная ширина моста и его съездов (с бортиками). Высота ходьбы считает настилом ровно эту полосу,
	-- чтобы боец сбоку от моста не «висел» над водой на высоте настила.
	function Geo.bridgeWidth()
		return Map.RoadWidth + 7
	end

	-- Высота, по которой идут юниты: земля, а над рекой — настил моста
	function Geo.walkHeight(x, z)
		local h = Geo.heightAt(x, z)
		local laneD, lane = Geo.laneDist(x, z)
		if laneD < Geo.bridgeWidth() / 2 then -- вплоть до бортика: толчок к краю не роняет бойца в реку
			local riverD = math.abs(x - Geo.riverX(Map.LaneOffset[lane]))
			if riverD < Map.RiverHalf + 16 then
				-- на всём съезде не ниже настила: местами река шире расчёта, и бойцы на стыке моста проседали в воду
				-- (съезд моста тянется до сухого берега, облачная ветка 5d74ca5)
				h = math.max(h, Geo.bridgeY())
			end
		end
		return h
	end

	-- Сетка рельефа: TerrainGen льёт землю столбиками TerrainStep×TerrainStep с высотой heightAt в центре
	-- клетки. Вода стоит только в клетках русла ниже уровня воды, поэтому «мокро ли тут» — чистая математика.
	Geo.TerrainStep = 4
	local hx, hz = Map.HalfX + Map.TerrainMargin, Map.HalfZ + Map.TerrainMargin
	function Geo.cellCenter(x, z)
		local s = Geo.TerrainStep
		return -hx + (math.floor((x + hx) / s) + 0.5) * s, -hz + (math.floor((z + hz) / s) + 0.5) * s
	end
	function Geo.isWaterCell(cx, cz, h)
		return h < Map.WaterLevel and math.abs(cx - Geo.riverX(cz)) < Map.RiverHalf + 12
	end
	function Geo.isWet(x, z)
		local cx, cz = Geo.cellCenter(x, z)
		return Geo.isWaterCell(cx, cz, Geo.heightAt(cx, cz))
	end

	-- Герой (p — его центр, около 3 стадов над ногами) на том же этаже, где лежат метки ударов и опасностей:
	-- на земле или настиле моста, в прыжке тоже. Под мостом и на крыше или стене — нет (отчёт dot 140).
	function Geo.onFloor(p)
		local up = p.Y - Geo.walkHeight(p.X, p.Z)
		return up > -1.5 and up < 12
	end

	-- Наклон земли под кругом радиуса r: высота в центре, подъём по X и по Z на стад и насколько
	-- земля у края круга выступает над наклонной плоскостью. heightAt — чем мерить высоту, если нужна видимая земля (сервер: Ground.y)
	function Geo.groundTilt(x, z, r, heightAt)
		local height = heightAt or Geo.walkHeight
		local h = height(x, z)
		local sx = (height(x + r, z) - height(x - r, z)) / (2 * r)
		local sz = (height(x, z + r) - height(x, z - r)) / (2 * r)
		local bump = 0
		for i = 0, 7 do
			local a = i / 8 * math.pi * 2
			local dx, dz = math.cos(a) * r, math.sin(a) * r
			bump = math.max(bump, height(x + dx, z + dz) - (h + sx * dx + sz * dz))
		end
		return h, sx, sz, bump
	end

	-- Годится ли место под безопасный круг обвала: сухо, полого и до него можно дойти от центра кэмпа
	-- (без воды и обрывов по пути)
	function Geo.standable(cx, cz, x, z, r)
		if Geo.isWet(x, z) then
			return false
		end
		for i = 0, 7 do
			local a = i / 8 * math.pi * 2
			if Geo.isWet(x + math.cos(a) * r, z + math.sin(a) * r) then
				return false
			end
		end
		local _, sx, sz, bump = Geo.groundTilt(x, z, r)
		if sx * sx + sz * sz > 0.7 ^ 2 or bump > 1.5 then
			return false
		end
		local len = math.sqrt((x - cx) ^ 2 + (z - cz) ^ 2)
		local n = math.max(1, math.ceil(len / 2))
		local prev = Geo.walkHeight(cx, cz)
		for i = 1, n do
			local px, pz = cx + (x - cx) * i / n, cz + (z - cz) * i / n
			local h = Geo.walkHeight(px, pz)
			if Geo.isWet(px, pz) or math.abs(h - prev) > 2.4 then
				return false
			end
			prev = h
		end
		return true
	end

	-- count безопасных кругов радиуса r внутри круга area вокруг (cx, cz), подальше друг от друга.
	-- base — случайный поворот. Если годных мест меньше, возвращает сколько нашлось.
	function Geo.safeSpots(cx, cz, area, r, count, base)
		local all = {}
		for _, k in ipairs({ 0.65, 0.5, 0.35, 0.78 }) do
			for i = 0, 23 do
				local a = base + i / 24 * math.pi * 2
				local x, z = cx + math.cos(a) * area * k, cz + math.sin(a) * area * k
				if area * k + r <= area and Geo.standable(cx, cz, x, z, r) then
					table.insert(all, { x = x, z = z })
				end
			end
		end
		local spots = {}
		while #spots < count and #all > 0 do
			-- первое годное место, дальше каждый раз самое далёкое от уже выбранных
			local best, bestD = 1, -1
			if #spots > 0 then
				for i, p in ipairs(all) do
					local d = math.huge
					for _, q in ipairs(spots) do
						d = math.min(d, math.sqrt((p.x - q.x) ^ 2 + (p.z - q.z) ^ 2))
					end
					if d > bestD then
						best, bestD = i, d
					end
				end
				if bestD < 2 * r then
					break -- остались только места внахлёст
				end
			end
			table.insert(spots, table.remove(all, best))
		end
		return spots
	end

	-- Сколько стадов из len можно пробежать рывком по земле от (x, z) в сторону (dx, dz): до крутого подъёма
	-- (склон горы — стена, сквозь неё не бегают), обрыва или воды. dx, dz — единичное направление.
	function Geo.dashRun(x, z, dx, dz, len)
		local prev = Geo.walkHeight(x - dx, z - dz)
		local cur = Geo.walkHeight(x, z)
		local d = 0
		while d < len do
			local nx, nz = x + dx * (d + 1), z + dz * (d + 1)
			local h = Geo.walkHeight(nx, nz)
			local climb = h - prev -- на двух стадах, чтобы одна кочка не считалась стеной
			if h - cur > 1.4 or climb > 1.8 or climb < -3 or Geo.isWet(nx, nz) and h < Geo.bridgeY() then
				return d
			end
			prev, cur = cur, h
			d += 1
		end
		return len
	end

	-- Съезды моста линии lane. Мост идёт вдоль X через riverX(z0), настил шириной 2*bridgeHalf.
	-- Для каждого конца e (−1 запад, +1 восток): bank — через сколько стадов от края настила под всей
	-- шириной съезда уже сухая земля; reach — длина съезда; walkAt(xl) — высота верха съезда
	-- (xl от оси моста), по ней же сервер ставит ноги бойцов. groundY(x) — необязательная настоящая высота.
	function Geo.bridgeRamps(lane, width, groundY)
		local z0 = Map.LaneOffset[lane]
		local rx = Geo.riverX(z0)
		local bridgeHalf = Map.RiverHalf + 9
		local deckY = Geo.bridgeY()
		local smoothEnd = Map.RiverHalf + 16 - bridgeHalf
		local dry = Map.WaterLevel + 1.2
		local r = { rx = rx, z0 = z0, half = bridgeHalf, deckY = deckY, bank = {}, bankY = {}, reach = {} }
		for _, e in ipairs({ -1, 1 }) do
			local found = 40
			for d = 0, 40 do
				local ok = true
				for _, dd in ipairs({ 0, 2, 4 }) do -- и пара шагов дальше тоже сухая
					local x = rx + e * (bridgeHalf + d + dd)
					for zz = -width / 2, width / 2, 2 do
						if Geo.isWet(x, z0 + zz) or Geo.heightAt(x, z0 + zz) < dry then
							ok = false
						end
					end
				end
				if ok then
					found = d
					break
				end
			end
			local x = rx + e * (bridgeHalf + found)
			local y = Geo.heightAt(x, z0)
			if groundY then
				y = math.max(y, groundY(x) or y)
			end
			r.bank[e] = found
			r.bankY[e] = math.min(y, Geo.heightAt(x, z0) + 1)
			r.reach[e] = math.max(smoothEnd, found + 1.5)
		end
		function r.walkAt(xl)
			local e = xl < 0 and -1 or 1
			local h = Geo.walkHeight(rx + xl, z0)
			local run = r.bank[e] + 1.5
			local t = (math.abs(xl) - bridgeHalf) / run
			if t <= 1 then
				h = math.max(h, deckY + (r.bankY[e] - 0.4 - deckY) * math.max(t, 0))
			end
			return h
		end
		return r
	end

	return Geo
end

return MapGeo
