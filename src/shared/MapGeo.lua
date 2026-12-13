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
	function Geo.heightAt(x, z)
		local ax, az = math.abs(x), math.abs(z)

		-- Общий подъём от реки к плато замков
		local h = Map.BaseHeight * smooth(24, Map.PlateauX, ax)

		-- Холмы: чем дальше от дорог и замков, тем выше
		local laneD = Geo.laneDist(x, z)
		local roadMask = smooth(Map.RoadWidth * 0.5 + 4, 34, laneD)
		local castleD = Geo.castleDist(x, z) - 14
		local castleMask = smooth(0, 26, castleD) -- 0 внутри и рядом с замком
		local riverD = math.abs(x - Geo.riverX(z))
		local riverMask = smooth(Map.RiverHalf + 2, Map.RiverHalf + 30, riverD)
		local n1 = math.noise(x / 61 + 11.3, z / 61 - 4.7) * 0.5 + 0.5
		local n2 = math.noise(x / 23 - 7.1, z / 23 + 19.9)
		local hills = ((n1 ^ 1.4) * Map.HillHeight * 1.25 + n2 * 5) * roadMask * castleMask * (0.3 + 0.7 * riverMask)
		h += math.max(hills, 0)

		-- Мелкие неровности везде, кроме дорог и замка
		local rough = math.noise(x / 9 + 3.3, z / 9 + 8.8) * 0.9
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
			local ridge = math.noise(x / 37 + 40.1, z / 37 + 2.2) * 0.35 + 0.8
			h += rise * rise * Map.BorderHeight * ridge * castleMask
		end
		return h
	end

	-- Высота настила моста на линии lane (мост ровный, чуть выше берегов)
	function Geo.bridgeY()
		return 1.2
	end

	-- Высота, по которой идут юниты: земля, а над рекой — настил моста
	function Geo.walkHeight(x, z)
		local h = Geo.heightAt(x, z)
		local laneD, lane = Geo.laneDist(x, z)
		if laneD < Map.RoadWidth then
			local riverD = math.abs(x - Geo.riverX(Map.LaneOffset[lane]))
			if riverD < Map.RiverHalf + 16 then
				local deck = Geo.bridgeY()
				local t = smooth(Map.RiverHalf + 16, Map.RiverHalf + 9, riverD)
				h = h + (math.max(h, deck) - h) * t
				if riverD < Map.RiverHalf + 9 then
					h = math.max(h, deck)
				end
			end
		end
		return h
	end

	return Geo
end

return MapGeo
