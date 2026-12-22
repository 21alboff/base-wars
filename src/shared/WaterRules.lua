-- ModuleScript "WaterRules" -> ReplicatedStorage.Shared
-- Где течёт вода: середина реки, её ширина и кромка берега в каждой точке. По этим числам клиент (Water.client.lua)
-- кладёт на воду ленты с глубиной, бликами, струями и пеной. Без Instance, проверяет tests/water.luau.

local WaterRules = {}

-- Кромка берега: от середины реки в сторону e (−1 или +1), пока земля ниже уровня воды
local function bank(heightAt, level, mid, z, e, limit)
	local d = 0
	while d < limit do
		if heightAt(mid + e * (d + 0.5), z) >= level then
			return d
		end
		d += 0.5
	end
	return limit
end

-- Точки реки поля боя через step стадов, от истока к устью: { z, x (середина воды), left, right (X кромок), width }
function WaterRules.river(Geo, Map, step)
	local function raw(z)
		local mid = Geo.riverX(z)
		return bank(Geo.heightAt, Map.WaterLevel, mid, z, -1, 24), bank(Geo.heightAt, Map.WaterLevel, mid, z, 1, 24)
	end
	-- концы реки: там, где русло уходит в горы
	local from, to = -Map.HalfZ, Map.HalfZ
	while Geo.heightAt(Geo.riverX(from - 1), from - 1) < Map.WaterLevel do
		from -= 1
	end
	while Geo.heightAt(Geo.riverX(to + 1), to + 1) < Map.WaterLevel do
		to += 1
	end
	local n = math.ceil((to - from) / step / 2) * 2 -- чётное: широкие ленты идут через точку
	local list = {}
	for i = 0, n do
		local z = from + (to - from) * i / n
		local l, r, k = 0, 0, 0
		for dz = -3, 3, 3 do -- среднее по соседям: кромка без зубцов
			if z + dz > from and z + dz < to then
				local a, b = raw(z + dz)
				l, r, k = l + a, r + b, k + 1
			end
		end
		l, r = l / math.max(k, 1), r / math.max(k, 1)
		local mid = Geo.riverX(z)
		list[i + 1] = { z = z, x = mid + (r - l) / 2, left = mid - l, right = mid + r, width = l + r, leftBank = true, rightBank = true }
	end
	return list
end

-- Каскад у истока: вода сбегает по руслу с гор. Точки сверху вниз: { x, y, z }
function WaterRules.cascade(Geo, Map, rise)
	local z = -Map.HalfZ
	while Geo.heightAt(Geo.riverX(z), z) < Map.WaterLevel do
		z -= 1
	end
	local list = {}
	for _, zz in ipairs({ z - rise, z - rise / 2, z + 5 }) do -- низ — уже над водой, за кромкой
		local x = Geo.riverX(zz)
		list[#list + 1] = { x = x, y = math.max(Geo.heightAt(x, zz) + 1.8, Map.WaterLevel + 0.1), z = zz }
	end
	return list
end

-- Река под обрывом лобби: сервер меряет её по своей форме земли (Visuals.LobbyCity.riverLine) и передаёт клиенту строкой
-- в атрибуте площади. Строка: "z,левая кромка,правая кромка,берег слева,берег справа;..." (берег 0 — там открытое море).
function WaterRules.encode(line)
	local out = {}
	for i, p in ipairs(line) do
		out[i] = string.format("%.1f,%.1f,%.1f,%d,%d", p.z, p.left, p.right, p.leftBank and 1 or 0, p.rightBank and 1 or 0)
	end
	return table.concat(out, ";")
end

function WaterRules.decode(text)
	local list = {}
	for z, l, r, a, b in string.gmatch(text, "([^,;]+),([^,;]+),([^,;]+),(%d),(%d)") do
		l, r = tonumber(l), tonumber(r)
		table.insert(list, { z = tonumber(z), x = (l + r) / 2, left = l, right = r, width = r - l, leftBank = a == "1", rightBank = b == "1" })
	end
	return list
end

-- Наклон линии key (x, left, right) в точке i: на сколько X уходит вбок за стад вдоль Z
function WaterRules.slope(list, i, key, hop)
	local a, b = list[math.max(i - hop, 1)], list[math.min(i + hop, #list)]
	return (b[key] - a[key]) / (b.z - a.z)
end

return WaterRules
